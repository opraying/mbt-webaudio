///|
/// - **Overlay**: raii-async
///
/// Pure-MoonBit Apple CoreAudio (`AudioToolbox`) PCM stream,
/// `AudioOutputDriver`, and W3C `AudioBackend` adapter built directly over
/// `opraying/objc2/AudioToolbox::PcmOutputStream` with zero custom C/ObjC FFI.

///|
fn apple_status_to_audio_error(
  op : String,
  err : @Objc2Runtime.StatusError,
) -> @WebAudio.AudioError {
  @WebAudio.AudioError::InvalidState("WebAudioApple \{op} failed: \{err}")
}

///|
/// Apple CoreAudio / `AudioToolbox` float32 PCM output stream wrapping
/// `@AudioToolbox.PcmOutputStream` (supports both live hardware AudioUnit on
/// macOS/iOS and deterministic offline render mode).
pub struct AppleAudioStream {
  priv inner : @AudioToolbox.PcmOutputStream
  priv offline : Bool
}

///|
/// Return `true` when Apple `AudioToolbox` PCM output is available.
pub fn is_supported() -> Bool {
  true
}

///|
/// Open a live Apple CoreAudio (`AudioUnit`) float32 PCM output stream.
pub fn AppleAudioStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  frames_per_buffer~ : Int32 = 256,
  ring_capacity_frames~ : Int32 = 16384,
) -> AppleAudioStream raise @WebAudio.AudioError {
  // CoreAudio HAL (macOS DefaultOutput / iOS RemoteIO) commonly requests
  // 512–4096 frames per IO slice; clamp MaximumFramesPerSlice to >= 4096 so
  // AudioUnitRender never aborts with kAudioUnitErr_TooManyFramesToProcess.
  let slice_frames = if frames_per_buffer < 4096 {
    4096
  } else {
    frames_per_buffer
  }
  let ring_cap = if ring_capacity_frames < 32768 {
    32768
  } else {
    ring_capacity_frames
  }
  let inner = @AudioToolbox.PcmOutputStream::new(
    sample_rate~,
    channels~,
    frames_per_buffer=slice_frames,
    ring_capacity_frames=ring_cap,
  ) catch {
    err => raise apple_status_to_audio_error("open", err)
  }
  { inner, offline: false, }
}

///|
/// Open a deterministic offline `AudioToolbox` ring stream (no hardware
/// `AudioUnit` start; callers pull samples via `render_offline_f32`).
pub fn AppleAudioStream::open_offline(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  frames_per_buffer~ : Int32 = 256,
  ring_capacity_frames~ : Int32 = 16384,
) -> AppleAudioStream raise @WebAudio.AudioError {
  let inner = @AudioToolbox.PcmOutputStream::new_offline(
    sample_rate~,
    channels~,
    frames_per_buffer~,
    ring_capacity_frames~,
  ) catch {
    err => raise apple_status_to_audio_error("open_offline", err)
  }
  { inner, offline: true, }
}

///|
/// Whether this stream was opened in deterministic offline mode.
pub fn AppleAudioStream::is_offline(self : AppleAudioStream) -> Bool {
  self.offline
}

///|
/// Configured sample rate in Hz.
pub fn AppleAudioStream::sample_rate(self : AppleAudioStream) -> Double {
  self.inner.sample_rate()
}

///|
/// Configured channel count.
pub fn AppleAudioStream::channels(self : AppleAudioStream) -> Int32 {
  self.inner.channels()
}

///|
/// Human-readable backend identifier (`"coreaudio"` or `"coreaudio-offline"`).
pub fn AppleAudioStream::backend_name(self : AppleAudioStream) -> String {
  if self.offline {
    "coreaudio-offline"
  } else {
    "coreaudio"
  }
}

///|
/// Push interleaved float32 samples directly into the lock-free ring buffer.
pub fn AppleAudioStream::push_f32_samples(
  self : AppleAudioStream,
  samples : FixedArray[Float],
  frame_count? : Int32,
) -> Int32 {
  match frame_count {
    Some(n) => self.inner.push_f32_samples(samples, frame_count=n)
    None => self.inner.push_f32_samples(samples)
  }
}

///|
/// Pull interleaved float32 frames from an offline `AppleAudioStream`.
pub fn AppleAudioStream::render_offline_f32(
  self : AppleAudioStream,
  dst : FixedArray[Float],
  frame_count? : Int32,
) -> Int32 {
  match frame_count {
    Some(n) => self.inner.render_offline_f32(dst, frame_count=n)
    None => self.inner.render_offline_f32(dst)
  }
}

///|
/// Number of queued frames currently waiting in the ring buffer.
pub fn AppleAudioStream::buffered_frames(self : AppleAudioStream) -> Int32 {
  self.inner.buffered_frames()
}

///|
/// Total frames pulled by the CoreAudio render callback or `render_offline_f32`.
pub fn AppleAudioStream::frames_rendered(self : AppleAudioStream) -> UInt64 {
  self.inner.frames_rendered()
}

///|
/// Total underrun frames observed by the render callback.
pub fn AppleAudioStream::underrun_frames(self : AppleAudioStream) -> UInt64 {
  self.inner.underrun_frames()
}

///|
/// Start hardware or offline playback.
pub fn AppleAudioStream::start(
  self : AppleAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.start() catch {
    err => raise apple_status_to_audio_error("start", err)
  }
}

///|
/// Suspend playback without closing the stream.
pub fn AppleAudioStream::suspend(
  self : AppleAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.suspend() catch {
    err => raise apple_status_to_audio_error("suspend", err)
  }
}

///|
/// Resume playback after suspension.
pub fn AppleAudioStream::resume_(
  self : AppleAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.resume_() catch {
    err => raise apple_status_to_audio_error("resume", err)
  }
}

///|
/// Permanently close the stream and release the AudioUnit.
pub fn AppleAudioStream::close(self : AppleAudioStream) -> Unit {
  self.inner.close()
}

///|
/// Return the number of writable frames currently free in the ring buffer.
pub fn AppleAudioStream::available_write_frames(
  self : AppleAudioStream,
) -> Int32 {
  self.inner.available_write_frames()
}

///|
/// Return hardware/stream playback clock time in seconds.
pub fn AppleAudioStream::current_time_seconds(
  self : AppleAudioStream,
) -> Double {
  self.inner.current_time_seconds()
}

///|
/// Return estimated CoreAudio output latency in seconds.
pub fn AppleAudioStream::output_latency_seconds(
  self : AppleAudioStream,
) -> Double {
  self.inner.output_latency_seconds()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn start(
  self,
) {
  self.start()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn suspend(
  self,
) {
  self.suspend()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn resume_(
  self,
) {
  self.resume_()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn close(
  self,
) {
  self.close()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  let bytes = pcm_le.to_owned()
  self.inner.push_f32_bytes(bytes)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if frame_count <= 0 {
    return 0
  }
  self.inner.push_f32_samples(samples, frame_count~)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn available_write_frames(
  self,
) {
  self.available_write_frames()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn current_time_seconds(
  self,
) {
  self.current_time_seconds()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn output_latency_seconds(
  self,
) {
  self.output_latency_seconds()
}

///|
/// Apple CoreAudio `AudioOutputDriver` creating live or offline `AppleAudioStream`s.
pub struct AppleAudioDriver {
  priv offline : Bool
  priv allow_offline_fallback : Bool
  priv streams : Array[AppleAudioStream]
}

///|
/// Create a live Apple CoreAudio `AppleAudioDriver`.
pub fn AppleAudioDriver::new(
  offline~ : Bool = false,
  allow_offline_fallback~ : Bool = false,
) -> AppleAudioDriver {
  { offline, allow_offline_fallback, streams: [], }
}

///|
/// Return the most recently opened `AppleAudioStream`, if any.
pub fn AppleAudioDriver::last_stream(
  self : AppleAudioDriver,
) -> AppleAudioStream? {
  if self.streams.is_empty() {
    None
  } else {
    Some(self.streams[self.streams.length() - 1])
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for AppleAudioDriver with fn is_supported(
  _self,
) {
  is_supported()
}

///|
pub impl @WebAudio.AudioOutputDriver for AppleAudioDriver with fn backend_name(
  self,
) {
  if self.offline {
    "coreaudio-offline"
  } else {
    "coreaudio"
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for AppleAudioDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let stream = if self.offline {
    AppleAudioStream::open_offline(sample_rate~, channels~, frames_per_buffer~)
  } else {
    let live_res : Result[AppleAudioStream, @WebAudio.AudioError] = Ok(
      AppleAudioStream::open(sample_rate~, channels~, frames_per_buffer~),
    ) catch {
      err => Err(err)
    }
    match live_res {
      Ok(s) => s
      Err(err) =>
        if self.allow_offline_fallback {
          AppleAudioStream::open_offline(
            sample_rate~,
            channels~,
            frames_per_buffer~,
          )
        } else {
          raise err
        }
    }
  }
  self.streams.push(stream)
  stream
}

///|
/// Apple W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with `AppleAudioDriver`.
pub struct AppleAudioBackend {
  priv driver : AppleAudioDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create an `AppleAudioBackend` (pass `offline=true` for deterministic non-hardware ring rendering).
pub fn AppleAudioBackend::new(
  offline~ : Bool = false,
  allow_offline_fallback~ : Bool = false,
) -> AppleAudioBackend {
  let driver = AppleAudioDriver::new(offline~, allow_offline_fallback~)
  let inner = @WebAudio.SoftwareAudioBackend::new(driver)
  { driver, inner, }
}

///|
/// Return the underlying `AppleAudioDriver`.
pub fn AppleAudioBackend::driver(self : AppleAudioBackend) -> AppleAudioDriver {
  self.driver
}

///|
/// Return the most recently opened `AppleAudioStream`, if any.
pub fn AppleAudioBackend::last_stream(
  self : AppleAudioBackend,
) -> AppleAudioStream? {
  self.driver.last_stream()
}

///|
/// Human-readable hardware backend identifier.
pub fn AppleAudioBackend::hardware_backend_name(
  self : AppleAudioBackend,
) -> String {
  @WebAudio.AudioOutputDriver::backend_name(self.driver)
}

///|
/// Borrow the underlying `@WebAudio.SoftwareAudioBackend`.
pub fn AppleAudioBackend::software_backend(
  self : AppleAudioBackend,
) -> @WebAudio.SoftwareAudioBackend {
  self.inner
}

///|
/// View this backend as a trait object `&@WebAudio.AudioBackend`.
pub fn AppleAudioBackend::as_backend(
  self : AppleAudioBackend,
) -> &@WebAudio.AudioBackend {
  self.inner
}

///|
/// Convenience helper creating a live `@WebAudio.AudioContext` backed by `AppleAudioDriver`.
pub fn default_audio_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  offline~ : Bool = false,
) -> @WebAudio.AudioContext raise @WebAudio.AudioError {
  let driver = AppleAudioDriver::new(offline~)
  @WebAudio.AudioContext::new(sample_rate~, channels~, driver~)
}
