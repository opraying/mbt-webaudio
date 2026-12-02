///|
/// - **Overlay**: raii-async
///
/// Pure-MoonBit Android AAudio/AudioTrack PCM stream, `AudioOutputDriver`, and
/// W3C `AudioBackend` adapter built directly over
/// `opraying/jni/AndroidMedia::AudioOutputStream` with zero custom C FFI.

///|
fn android_jni_to_audio_error(
  op : String,
  err : @JniRuntime.JniError,
) -> @WebAudio.AudioError {
  @WebAudio.AudioError::InvalidState("WebAudioAndroid \{op} failed: \{err}")
}

///|
/// Return `true` when Android native audio output (`AAudio` / `AudioTrack`) is supported on this runtime.
pub fn is_supported() -> Bool {
  @AndroidMedia.audio_output_supported()
}

///|
/// Android AAudio/AudioTrack float32 PCM output stream wrapping
/// `@AndroidMedia.AudioOutputStream`.
pub struct AndroidAudioStream {
  priv inner : @AndroidMedia.AudioOutputStream
}

///|
/// Open an Android float32 interleaved PCM output stream via `opraying/jni/AndroidMedia`.
pub fn AndroidAudioStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  ring_capacity_frames~ : Int32 = 16384,
  low_latency~ : Bool = true,
) -> AndroidAudioStream raise @WebAudio.AudioError {
  if !is_supported() {
    raise @WebAudio.AudioError::NotSupported(
      "WebAudioAndroid requires Android runtime (AAudio/AudioTrack)",
    )
  }
  let sr = if sample_rate < 8000.0 { 48000 } else { sample_rate.to_int() }
  let inner = @AndroidMedia.AudioOutputStream::open(
    sample_rate=sr,
    channels~,
    ring_capacity_frames~,
    low_latency~,
  ) catch {
    err => raise android_jni_to_audio_error("open", err)
  }
  { inner, }
}

///|
/// Configured sample rate in Hz.
pub fn AndroidAudioStream::sample_rate(self : AndroidAudioStream) -> Double {
  self.inner.sample_rate().to_double()
}

///|
/// Configured channel count.
pub fn AndroidAudioStream::channels(self : AndroidAudioStream) -> Int32 {
  self.inner.channels()
}

///|
/// Human-readable backend identifier (`"aaudio"`).
pub fn AndroidAudioStream::backend_name(_self : AndroidAudioStream) -> String {
  "aaudio"
}

///|
/// Push interleaved float32 samples directly into the Android audio ring.
pub fn AndroidAudioStream::push_f32_samples(
  self : AndroidAudioStream,
  samples : FixedArray[Float],
  frame_count? : Int32,
) -> Int32 raise @WebAudio.AudioError {
  match frame_count {
    Some(n) =>
      self.inner.push_f32_samples(samples, frame_count=n) catch {
        err => raise android_jni_to_audio_error("push_f32_samples", err)
      }
    None =>
      self.inner.push_f32_samples(samples) catch {
        err => raise android_jni_to_audio_error("push_f32_samples", err)
      }
  }
}

///|
/// Number of queued frames waiting in the Android audio ring.
pub fn AndroidAudioStream::buffered_frames(self : AndroidAudioStream) -> Int32 {
  self.inner.buffered_frames()
}

///|
/// Total frames rendered by the Android audio callback.
pub fn AndroidAudioStream::frames_rendered(self : AndroidAudioStream) -> Int64 {
  let clk = self.inner.frame_clock() catch { _ => return 0L }
  clk.frames_rendered
}

///|
/// Total buffer underruns (XRuns) reported by AAudio/AudioTrack.
pub fn AndroidAudioStream::xrun_count(self : AndroidAudioStream) -> Int32 {
  self.inner.xrun_count()
}

///|
/// Flush queued audio frames in the ring buffer.
pub fn AndroidAudioStream::flush(
  self : AndroidAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.flush() catch {
    err => raise android_jni_to_audio_error("flush", err)
  }
}

///|
/// Start Android audio playback.
pub fn AndroidAudioStream::start(
  self : AndroidAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.start() catch {
    err => raise android_jni_to_audio_error("start", err)
  }
}

///|
/// Suspend (pause) Android audio playback.
pub fn AndroidAudioStream::suspend(
  self : AndroidAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.pause() catch {
    err => raise android_jni_to_audio_error("suspend", err)
  }
}

///|
/// Resume Android audio playback.
pub fn AndroidAudioStream::resume_(
  self : AndroidAudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.resume_() catch {
    err => raise android_jni_to_audio_error("resume", err)
  }
}

///|
/// Permanently close the Android audio stream.
pub fn AndroidAudioStream::close(self : AndroidAudioStream) -> Unit {
  self.inner.close()
}

///|
/// Return the number of sample frames currently writable without blocking.
pub fn AndroidAudioStream::available_write_frames(
  self : AndroidAudioStream,
) -> Int32 {
  self.inner.available_write_frames()
}

///|
/// Return stream playback clock time in seconds.
pub fn AndroidAudioStream::current_time_seconds(
  self : AndroidAudioStream,
) -> Double {
  self.inner.current_time_seconds() catch {
    _ => 0.0
  }
}

///|
/// Return estimated Android output latency in seconds based on burst size.
pub fn AndroidAudioStream::output_latency_seconds(
  self : AndroidAudioStream,
) -> Double {
  let sr = self.inner.sample_rate().to_double()
  if sr <= 0.0 {
    0.0
  } else {
    self.inner.frames_per_burst().to_double() / sr
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn start(
  self,
) {
  self.start()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn suspend(
  self,
) {
  self.suspend()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn resume_(
  self,
) {
  self.resume_()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn close(
  self,
) {
  self.close()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  self.inner.push_f32_bytes(pcm_le.to_owned()) catch {
    _ => 0
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if frame_count <= 0 {
    return 0
  }
  self.inner.push_f32_samples(samples, frame_count~) catch {
    _ => 0
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn available_write_frames(
  self,
) {
  self.available_write_frames()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn current_time_seconds(
  self,
) {
  self.current_time_seconds()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn output_latency_seconds(
  self,
) {
  self.output_latency_seconds()
}

///|
/// Android `AudioOutputDriver` creating `AndroidAudioStream` instances.
pub struct AndroidAudioDriver {
  priv low_latency : Bool
  priv streams : Array[AndroidAudioStream]
}

///|
/// Create an `AndroidAudioDriver`.
pub fn AndroidAudioDriver::new(
  low_latency~ : Bool = true,
) -> AndroidAudioDriver {
  { low_latency, streams: [], }
}

///|
/// Return the most recently opened `AndroidAudioStream`, if any.
pub fn AndroidAudioDriver::last_stream(
  self : AndroidAudioDriver,
) -> AndroidAudioStream? {
  if self.streams.is_empty() {
    None
  } else {
    Some(self.streams[self.streams.length() - 1])
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for AndroidAudioDriver with fn is_supported(
  _self,
) {
  is_supported()
}

///|
pub impl @WebAudio.AudioOutputDriver for AndroidAudioDriver with fn backend_name(
  _self,
) {
  "aaudio"
}

///|
pub impl @WebAudio.AudioOutputDriver for AndroidAudioDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let stream = AndroidAudioStream::open(
    sample_rate~,
    channels~,
    low_latency=self.low_latency,
  )
  self.streams.push(stream)
  stream
}

///|
/// Android W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with `AndroidAudioDriver`.
pub struct AndroidAudioBackend {
  priv driver : AndroidAudioDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create an `AndroidAudioBackend`.
pub fn AndroidAudioBackend::new(
  low_latency~ : Bool = true,
) -> AndroidAudioBackend {
  let driver = AndroidAudioDriver::new(low_latency~)
  let inner = @WebAudio.SoftwareAudioBackend::new(driver)
  { driver, inner, }
}

///|
/// Return the underlying `AndroidAudioDriver`.
pub fn AndroidAudioBackend::driver(
  self : AndroidAudioBackend,
) -> AndroidAudioDriver {
  self.driver
}

///|
/// Return the most recently opened `AndroidAudioStream`, if any.
pub fn AndroidAudioBackend::last_stream(
  self : AndroidAudioBackend,
) -> AndroidAudioStream? {
  self.driver.last_stream()
}

///|
/// Human-readable hardware backend identifier (`"aaudio"`).
pub fn AndroidAudioBackend::hardware_backend_name(
  self : AndroidAudioBackend,
) -> String {
  @WebAudio.AudioOutputDriver::backend_name(self.driver)
}

///|
/// Borrow the underlying `@WebAudio.SoftwareAudioBackend`.
pub fn AndroidAudioBackend::software_backend(
  self : AndroidAudioBackend,
) -> @WebAudio.SoftwareAudioBackend {
  self.inner
}

///|
/// View this backend as a trait object `&@WebAudio.AudioBackend`.
pub fn AndroidAudioBackend::as_backend(
  self : AndroidAudioBackend,
) -> &@WebAudio.AudioBackend {
  self.inner
}

///|
/// Convenience helper creating a live `@WebAudio.AudioContext` backed by `AndroidAudioDriver`.
pub fn default_audio_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  low_latency~ : Bool = true,
) -> @WebAudio.AudioContext raise @WebAudio.AudioError {
  let driver = AndroidAudioDriver::new(low_latency~)
  @WebAudio.AudioContext::new(sample_rate~, channels~, driver~)
}
