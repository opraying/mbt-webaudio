///|
/// - **Overlay**: raii-async
///
/// Perceus-managed native OS audio output stream (`AudioUnit` on macOS/iOS,
/// lazy `dlopen` PulseAudio/ALSA on Linux, lazy `dlopen` AAudio on Android,
/// monotonic pacing fallback when headless).

///|
/// Opaque Perceus-managed external object wrapping `MbtNativeAudioStream`.
priv type NativeStreamBox

///|
extern "C" fn c_stream_open(
  sample_rate : Double,
  channels : Int32,
  frames_per_buffer : Int32,
) -> NativeStreamBox = "mbt_webaudio_stream_open"

///|
#borrow(box)
extern "C" fn c_stream_start(box : NativeStreamBox) -> Int32 = "mbt_webaudio_stream_start"

///|
#borrow(box)
extern "C" fn c_stream_pause(box : NativeStreamBox) -> Int32 = "mbt_webaudio_stream_pause"

///|
#borrow(box)
extern "C" fn c_stream_close(box : NativeStreamBox) -> Unit = "mbt_webaudio_stream_close"

///|
#borrow(box, samples)
extern "C" fn c_stream_write_f32(
  box : NativeStreamBox,
  samples : FixedArray[Float],
  offset_floats : Int32,
  frame_count : Int32,
) -> Int32 = "mbt_webaudio_stream_write_f32"

///|
#borrow(box, data)
extern "C" fn c_stream_write_f32_bytes(
  box : NativeStreamBox,
  data : Bytes,
  byte_offset : Int32,
  byte_len : Int32,
) -> Int32 = "mbt_webaudio_stream_write_f32_bytes"

///|
#borrow(box)
extern "C" fn c_stream_queued_frames(box : NativeStreamBox) -> Int32 = "mbt_webaudio_stream_queued_frames"

///|
#borrow(box)
extern "C" fn c_stream_capacity_frames(box : NativeStreamBox) -> Int32 = "mbt_webaudio_stream_capacity_frames"

///|
#borrow(box)
extern "C" fn c_stream_frames_rendered(box : NativeStreamBox) -> Int64 = "mbt_webaudio_stream_frames_rendered"

///|
#borrow(box)
extern "C" fn c_stream_underrun_count(box : NativeStreamBox) -> Int64 = "mbt_webaudio_stream_underrun_count"

///|
#borrow(box)
extern "C" fn c_stream_backend_kind(box : NativeStreamBox) -> Int32 = "mbt_webaudio_stream_backend_kind"

///|
#borrow(box)
extern "C" fn c_stream_sample_rate(box : NativeStreamBox) -> Double = "mbt_webaudio_stream_sample_rate"

///|
#borrow(box)
extern "C" fn c_stream_channels(box : NativeStreamBox) -> Int32 = "mbt_webaudio_stream_channels"

///|
#borrow(box)
extern "C" fn c_stream_enable_monitor(
  box : NativeStreamBox,
  cap_frames : Int32,
) -> Unit = "mbt_webaudio_stream_enable_monitor"

///|
#borrow(box, dst)
extern "C" fn c_stream_read_monitored_f32(
  box : NativeStreamBox,
  dst : FixedArray[Float],
  max_samples : Int32,
) -> Int32 = "mbt_webaudio_stream_read_monitored_f32"

///|
extern "C" fn c_sleep_ms(ms : Int32) -> Unit = "mbt_webaudio_sleep_ms"

///|
fn backend_kind_to_name(kind : Int32) -> String {
  match kind {
    1 => "coreaudio"
    2 => "coreaudio-remoteio"
    3 => "coreaudio-null"
    4 => "pulseaudio"
    5 => "alsa"
    6 => "linux-null"
    7 => "wasapi"
    8 => "win32-null"
    9 => "aaudio"
    10 => "android-null"
    11 => "watchos-null"
    _ => "null"
  }
}

///|
/// Sleep the current OS thread for `ms` milliseconds (useful for hardware callback E2E verification).
pub fn sleep_ms(ms : Int32) -> Unit {
  c_sleep_ms(ms)
}

///|
/// Native OS hardware PCM output stream backed by a lock-free C11 SPSC ring buffer.
pub struct NativeAudioStream {
  priv box : NativeStreamBox
  priv sample_rate : Double
  priv channels : Int32
}

///|
/// Open a native OS hardware PCM output stream.
pub fn NativeAudioStream::open(
  sample_rate~ : Double,
  channels~ : Int32,
  frames_per_buffer~ : Int32 = 256,
) -> NativeAudioStream raise @WebAudio.AudioError {
  if sample_rate < 8000.0 || sample_rate > 384000.0 {
    raise @WebAudio.AudioError::NotSupported(
      "sample_rate out of range: \{sample_rate}",
    )
  }
  if channels < 1 || channels > 8 {
    raise @WebAudio.AudioError::NotSupported(
      "channels out of range: \{channels}",
    )
  }
  let box = c_stream_open(sample_rate, channels, frames_per_buffer)
  { box, sample_rate, channels, }
}

///|
/// Start hardware audio playback on this stream.
pub fn NativeAudioStream::start(
  self : NativeAudioStream,
) -> Unit raise @WebAudio.AudioError {
  if c_stream_start(self.box) != 0 {
    raise @WebAudio.AudioError::InvalidState("NativeAudioStream is closed")
  }
}

///|
/// Pause hardware audio playback on this stream.
pub fn NativeAudioStream::pause(
  self : NativeAudioStream,
) -> Unit raise @WebAudio.AudioError {
  if c_stream_pause(self.box) != 0 {
    raise @WebAudio.AudioError::InvalidState("NativeAudioStream is closed")
  }
}

///|
/// Permanently close this hardware audio stream and release OS audio resources.
pub fn NativeAudioStream::close(self : NativeAudioStream) -> Unit {
  c_stream_close(self.box)
}

///|
/// Push interleaved float32 samples into the lock-free ring buffer; returns sample frames accepted.
pub fn NativeAudioStream::write_interleaved_f32(
  self : NativeAudioStream,
  samples : ArrayView[Float],
) -> Int32 {
  if self.channels <= 0 {
    return 0
  }
  let frames = samples.length() / self.channels
  if frames <= 0 {
    return 0
  }
  let buf = FixedArray::makei(frames * self.channels, fn(i) { samples[i] })
  c_stream_write_f32(self.box, buf, 0, frames)
}

///|
/// Push little-endian interleaved float32 PCM bytes into the lock-free ring buffer; returns frames accepted.
pub fn NativeAudioStream::push_f32_bytes(
  self : NativeAudioStream,
  pcm_le : BytesView,
) -> Int32 {
  if self.channels <= 0 || pcm_le.length() <= 0 {
    return 0
  }
  let raw = pcm_le.to_owned()
  c_stream_write_f32_bytes(self.box, raw, 0, raw.length())
}

///|
/// Available ring buffer write space in sample frames.
pub fn NativeAudioStream::available_write_frames(
  self : NativeAudioStream,
) -> Int32 {
  let cap = self.capacity_frames()
  let used = self.queued_frames()
  if cap > used {
    cap - used
  } else {
    0
  }
}

///|
/// Hardware playback clock time in seconds based on frames rendered.
pub fn NativeAudioStream::current_time_seconds(
  self : NativeAudioStream,
) -> Double {
  let sr = self.sample_rate()
  if sr > 0.0 {
    self.frames_rendered().to_double() / sr
  } else {
    0.0
  }
}

///|
/// Estimated hardware output latency in seconds.
pub fn NativeAudioStream::output_latency_seconds(
  self : NativeAudioStream,
) -> Double {
  let sr = self.sample_rate()
  if sr > 0.0 {
    let q = self.queued_frames()
    let lat_frames = if q > 256 { q } else { 256 }
    lat_frames.to_double() / sr
  } else {
    0.0
  }
}

///|
/// Number of queued sample frames currently waiting in the ring buffer.
pub fn NativeAudioStream::queued_frames(self : NativeAudioStream) -> Int32 {
  c_stream_queued_frames(self.box)
}

///|
/// Total ring buffer capacity in sample frames.
pub fn NativeAudioStream::capacity_frames(self : NativeAudioStream) -> Int32 {
  c_stream_capacity_frames(self.box)
}

///|
/// Total sample frames consumed by the OS audio render callback so far.
pub fn NativeAudioStream::frames_rendered(self : NativeAudioStream) -> Int64 {
  c_stream_frames_rendered(self.box)
}

///|
/// Total callback underruns observed so far.
pub fn NativeAudioStream::underrun_count(self : NativeAudioStream) -> Int64 {
  c_stream_underrun_count(self.box)
}

///|
/// Name of the active OS audio backend (e.g. `"coreaudio"`, `"pulseaudio"`, `"aaudio"`).
pub fn NativeAudioStream::backend_name(self : NativeAudioStream) -> String {
  backend_kind_to_name(c_stream_backend_kind(self.box))
}

///|
/// Negotiated stream sample rate in Hz.
pub fn NativeAudioStream::sample_rate(self : NativeAudioStream) -> Double {
  let sr = c_stream_sample_rate(self.box)
  if sr > 0.0 {
    sr
  } else {
    self.sample_rate
  }
}

///|
/// Negotiated stream channel count.
pub fn NativeAudioStream::channels(self : NativeAudioStream) -> Int32 {
  let ch = c_stream_channels(self.box)
  if ch > 0 {
    ch
  } else {
    self.channels
  }
}

///|
/// Enable the lock-free hardware-callback monitor tap for real-output verification.
pub fn NativeAudioStream::enable_monitor(
  self : NativeAudioStream,
  capacity_frames~ : Int32 = 48000,
) -> Unit {
  c_stream_enable_monitor(self.box, capacity_frames)
}

///|
/// Drain interleaved float32 samples captured by the hardware render callback into `dst`; returns samples read.
pub fn NativeAudioStream::read_monitored_f32(
  self : NativeAudioStream,
  dst : FixedArray[Float],
) -> Int32 {
  c_stream_read_monitored_f32(self.box, dst, dst.length())
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn start(
  self,
) {
  self.start()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn suspend(
  self,
) {
  self.pause()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn resume_(
  self,
) {
  self.start()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn close(
  self,
) {
  self.close()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  self.push_f32_bytes(pcm_le)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn available_write_frames(
  self,
) {
  self.available_write_frames()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn current_time_seconds(
  self,
) {
  self.current_time_seconds()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for NativeAudioStream with fn output_latency_seconds(
  self,
) {
  self.output_latency_seconds()
}
