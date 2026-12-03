///|
/// - **Overlay**: raii-async
///
/// Cross-platform microphone / PCM audio input traits (`AudioInputDriver` /
/// `AudioInputStreamHandle`), headless `NullAudioInputDriver`, and
/// deterministic `LoopbackAudioInputDriver` for testing and loopback graphs.

///|
/// Active hardware or software float32 interleaved PCM capture stream.
pub(open) trait AudioInputStreamHandle {
  /// Start microphone or loopback capture.
  fn start(Self) -> Unit raise AudioError
  /// Suspend capture without releasing the stream.
  fn suspend(Self) -> Unit raise AudioError
  /// Resume capture after suspension.
  fn resume_(Self) -> Unit raise AudioError
  /// Permanently close the capture stream and release OS resources.
  fn close(Self) -> Unit
  /// Pull up to `max_frames` captured interleaved float32 frames into `out` without blocking.
  fn pull_f32_samples(Self, out : FixedArray[Float], max_frames : Int32) -> Int32
  /// Return the number of captured sample frames currently ready to be pulled.
  fn available_read_frames(Self) -> Int32
  /// Configured capture sample rate in Hz.
  fn sample_rate(Self) -> Double
  /// Configured capture channel count.
  fn channels(Self) -> Int32
}

///|
/// Platform audio input stream factory injected into `SoftwareAudioBackend` or `AudioHost`.
pub(open) trait AudioInputDriver {
  /// Return `true` if real microphone/input streams can be opened on this host.
  fn is_input_supported(Self) -> Bool
  /// Human-readable input backend name (e.g. `"avfoundation"`, `"pulseaudio"`, `"wasapi"`, `"aaudio"`, `"loopback"`, `"null"`).
  fn input_backend_name(Self) -> String
  /// Open a float32 interleaved PCM audio capture stream.
  fn open_input_stream(
    Self,
    sample_rate : Double,
    channels : Int32,
    frames_per_buffer : Int32,
  ) -> &AudioInputStreamHandle raise AudioError
}

///|
/// Silent no-op `AudioInputStreamHandle` for headless hosts without microphone hardware.
pub struct NullAudioInputStream {
  priv sample_rate_hz : Double
  priv channel_count : Int32
  priv mut closed : Bool
}

///|
/// Create a `NullAudioInputStream`.
pub fn NullAudioInputStream::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
) -> NullAudioInputStream {
  { sample_rate_hz: sample_rate, channel_count: channels, closed: false, }
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn start(_self) {
  ()
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn suspend(_self) {
  ()
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn resume_(_self) {
  ()
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn close(self) {
  self.closed = true
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn pull_f32_samples(
  self,
  _out,
  _max_frames,
) {
  if self.closed {
    -1
  } else {
    0
  }
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn available_read_frames(
  _self,
) {
  0
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn sample_rate(
  self,
) {
  self.sample_rate_hz
}

///|
pub impl AudioInputStreamHandle for NullAudioInputStream with fn channels(self) {
  self.channel_count
}

///|
/// Headless no-op `AudioInputDriver` (`is_input_supported() == false`).
pub struct NullAudioInputDriver {}

///|
/// Create a `NullAudioInputDriver`.
pub fn NullAudioInputDriver::new() -> NullAudioInputDriver {
  NullAudioInputDriver::{ }
}

///|
pub impl AudioInputDriver for NullAudioInputDriver with fn is_input_supported(
  _self,
) {
  false
}

///|
pub impl AudioInputDriver for NullAudioInputDriver with fn input_backend_name(
  _self,
) {
  "null"
}

///|
pub impl AudioInputDriver for NullAudioInputDriver with fn open_input_stream(
  _self,
  _sample_rate,
  _channels,
  _frames_per_buffer,
) {
  raise NotSupported("null audio input driver")
}

///|
/// Deterministic in-memory ring-buffered `AudioInputStreamHandle` for loopback
/// capture, synthetic microphone feeds, and cross-platform testing.
///
/// The ring is a lock-free single-producer / single-consumer (SPSC) queue: the
/// producer (`inject_samples`, e.g. a realtime capture tap thread) only writes
/// ring slots and the monotonic `write_idx`, while the consumer
/// (`pull_f32_samples`, e.g. the `AudioGraph` render thread) only writes the
/// monotonic `read_idx`. No field is read-modify-written by both sides. On
/// overflow the producer drops the newest incoming frames instead of touching
/// the consumer's read cursor.
pub struct LoopbackAudioInputStream {
  priv sample_rate_hz : Double
  priv channel_count : Int32
  priv cap_frames : Int32
  priv ring : FixedArray[Float]
  priv mut write_idx : Int64
  priv mut read_idx : Int64
  priv mut running : Bool
  priv mut closed : Bool
}

///|
/// Create a `LoopbackAudioInputStream`.
pub fn LoopbackAudioInputStream::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
  capacity_frames~ : Int32 = 16384,
) -> LoopbackAudioInputStream {
  let ch = if channels < 1 { 1 } else if channels > 32 { 32 } else { channels }
  let cap = if capacity_frames < 256 { 256 } else { capacity_frames }
  {
    sample_rate_hz: if is_finite_d(sample_rate) && sample_rate > 0.0 {
      sample_rate
    } else {
      48000.0
    },
    channel_count: ch,
    cap_frames: cap,
    ring: FixedArray::make(cap * ch, Float::from_double(0.0)),
    write_idx: 0L,
    read_idx: 0L,
    running: false,
    closed: false,
  }
}

///|
/// Frames currently queued between the SPSC cursors, clamped to `[0, cap]`.
fn LoopbackAudioInputStream::queued_frames(
  self : LoopbackAudioInputStream,
) -> Int32 {
  let diff = self.write_idx - self.read_idx
  if diff <= 0L {
    0
  } else if diff >= self.cap_frames.to_int64() {
    self.cap_frames
  } else {
    diff.to_int()
  }
}

///|
/// Push interleaved float32 samples into the loopback capture ring buffer
/// (SPSC producer side). Returns the number of frames accepted (or `-1` if
/// closed); when the ring is full the newest incoming frames are dropped.
pub fn LoopbackAudioInputStream::inject_samples(
  self : LoopbackAudioInputStream,
  samples : FixedArray[Float],
  frame_count~ : Int32 = -1,
) -> Int32 {
  if self.closed {
    return -1
  }
  let ch = self.channel_count
  let max_frames = samples.length() / ch
  let frames = if frame_count < 0 || frame_count > max_frames {
    max_frames
  } else {
    frame_count
  }
  if frames <= 0 {
    return 0
  }
  let cap = self.cap_frames
  let w = self.write_idx
  let free_frames = cap - self.queued_frames()
  let accept = if frames < free_frames { frames } else { free_frames }
  if accept <= 0 {
    return 0
  }
  let mut slot = (w % cap.to_int64()).to_int()
  for i = 0; i < accept; i = i + 1 {
    let dst_base = slot * ch
    let src_base = i * ch
    for c = 0; c < ch; c = c + 1 {
      self.ring[dst_base + c] = samples[src_base + c]
    }
    slot += 1
    if slot >= cap {
      slot = 0
    }
  }
  // Publish only after the slots are written (single store, producer-owned).
  self.write_idx = w + accept.to_int64()
  accept
}

///|
/// Whether this loopback capture stream is currently running.
pub fn LoopbackAudioInputStream::is_running(
  self : LoopbackAudioInputStream,
) -> Bool {
  self.running
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn start(self) {
  if self.closed {
    raise InvalidState("LoopbackAudioInputStream is closed")
  }
  self.running = true
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn suspend(
  self,
) {
  if self.closed {
    raise InvalidState("LoopbackAudioInputStream is closed")
  }
  self.running = false
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn resume_(
  self,
) {
  if self.closed {
    raise InvalidState("LoopbackAudioInputStream is closed")
  }
  self.running = true
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn close(self) {
  self.running = false
  self.closed = true
  // Consumer-owned cursor only: drain everything queued so far.
  self.read_idx = self.write_idx
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn pull_f32_samples(
  self,
  out,
  max_frames,
) {
  if self.closed {
    return -1
  }
  if !self.running || max_frames <= 0 {
    return 0
  }
  let avail = self.queued_frames()
  if avail <= 0 {
    return 0
  }
  let ch = self.channel_count
  let cap = self.cap_frames
  let cap_out = out.length() / ch
  let want = if max_frames < cap_out { max_frames } else { cap_out }
  let take = if want < avail { want } else { avail }
  if take <= 0 {
    return 0
  }
  let r = self.read_idx
  let mut slot = (r % cap.to_int64()).to_int()
  for i = 0; i < take; i = i + 1 {
    let src_base = slot * ch
    let dst_base = i * ch
    for c = 0; c < ch; c = c + 1 {
      out[dst_base + c] = self.ring[src_base + c]
    }
    slot += 1
    if slot >= cap {
      slot = 0
    }
  }
  // Release the slots back to the producer (single store, consumer-owned).
  self.read_idx = r + take.to_int64()
  take
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn available_read_frames(
  self,
) {
  if self.closed || !self.running {
    0
  } else {
    self.queued_frames()
  }
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn sample_rate(
  self,
) {
  self.sample_rate_hz
}

///|
pub impl AudioInputStreamHandle for LoopbackAudioInputStream with fn channels(
  self,
) {
  self.channel_count
}

///|
/// Headless `AudioInputDriver` that opens `LoopbackAudioInputStream` instances.
pub struct LoopbackAudioInputDriver {
  priv streams : Array[LoopbackAudioInputStream]
}

///|
/// Create a `LoopbackAudioInputDriver`.
pub fn LoopbackAudioInputDriver::new() -> LoopbackAudioInputDriver {
  { streams: [], }
}

///|
/// Return the most recently opened `LoopbackAudioInputStream`, if any.
pub fn LoopbackAudioInputDriver::last_stream(
  self : LoopbackAudioInputDriver,
) -> LoopbackAudioInputStream? {
  if self.streams.is_empty() {
    None
  } else {
    Some(self.streams[self.streams.length() - 1])
  }
}

///|
pub impl AudioInputDriver for LoopbackAudioInputDriver with fn is_input_supported(
  _self,
) {
  true
}

///|
pub impl AudioInputDriver for LoopbackAudioInputDriver with fn input_backend_name(
  _self,
) {
  "loopback"
}

///|
pub impl AudioInputDriver for LoopbackAudioInputDriver with fn open_input_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let s = LoopbackAudioInputStream::new(sample_rate~, channels~)
  self.streams.push(s)
  s
}

///|
pub extend LoopbackAudioInputDriver with AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}

///|
pub extend LoopbackAudioInputStream with AudioInputStreamHandle::{
  start,
  suspend,
  resume_,
  close,
  pull_f32_samples,
  available_read_frames,
  sample_rate,
  channels,
}

///|
pub extend NullAudioInputDriver with AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}

///|
pub extend NullAudioInputStream with AudioInputStreamHandle::{
  start,
  suspend,
  resume_,
  close,
  pull_f32_samples,
  available_read_frames,
  sample_rate,
  channels,
}
