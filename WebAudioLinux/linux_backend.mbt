///|
/// - **Overlay**: raii-async
///
/// Pure-MoonBit Linux PulseAudio/ALSA PCM stream, `AudioOutputDriver`, and W3C
/// `AudioBackend` adapter built directly over `opraying/linux/Audio::AudioOutputStream`
/// with zero custom C FFI.

///|
fn linux_audio_error(
  op : String,
  err : @LinuxAudio.AudioError,
) -> @WebAudio.AudioError {
  @WebAudio.AudioError::InvalidState("WebAudioLinux \{op} failed: \{err}")
}

///|
fn linux_backend_label(b : @LinuxAudio.AudioBackend) -> String {
  match b {
    @LinuxAudio.AudioBackend::PulseAudio => "pulseaudio"
    @LinuxAudio.AudioBackend::Alsa => "alsa"
    @LinuxAudio.AudioBackend::NullSink => "linux-null"
    @LinuxAudio.AudioBackend::Auto => "linux-audio"
  }
}

///|
/// Return `true` when PulseAudio client library (`libpulse-simple`) is available.
pub fn is_pulse_available() -> Bool {
  @LinuxAudio.is_pulse_available()
}

///|
/// Return `true` when ALSA (`libasound`) is available.
pub fn is_alsa_available() -> Bool {
  @LinuxAudio.is_alsa_available()
}

///|
/// Return `true` when Linux audio output (PulseAudio, ALSA, or fallback null sink) can open.
pub fn is_supported() -> Bool {
  true
}

///|
/// Linux PulseAudio/ALSA float32 PCM output stream wrapping
/// `@LinuxAudio.AudioOutputStream`.
pub struct LinuxAudioStream {
  priv inner : @LinuxAudio.AudioOutputStream
}

///|
/// Open a Linux float32 interleaved PCM output stream over PulseAudio or ALSA.
pub fn LinuxAudioStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  buffer_frames~ : Int32 = 2048,
  allow_null_fallback~ : Bool = true,
  app_name~ : String = "opraying-webaudio",
  stream_name~ : String = "playback",
) -> LinuxAudioStream raise @WebAudio.AudioError {
  let sr = if sample_rate < 8000.0 { 48000 } else { sample_rate.to_int() }
  let inner = @LinuxAudio.AudioOutputStream::open(
    sample_rate=sr,
    channels~,
    buffer_frames~,
    prefer_backend=@LinuxAudio.AudioBackend::Auto,
    allow_null_fallback~,
    app_name~,
    stream_name~,
  ) catch {
    err => raise linux_audio_error("open", err)
  }
  { inner, }
}

///|
/// Configured sample rate in Hz.
pub fn LinuxAudioStream::sample_rate(self : LinuxAudioStream) -> Double {
  self.inner.sample_rate().to_double()
}

///|
/// Configured channel count.
pub fn LinuxAudioStream::channels(self : LinuxAudioStream) -> Int32 {
  self.inner.channels()
}

///|
/// Human-readable active Linux audio backend name (`"pulseaudio"`, `"alsa"`, `"linux-null"`).
pub fn LinuxAudioStream::backend_name(self : LinuxAudioStream) -> String {
  linux_backend_label(self.inner.backend())
}

///|
/// Push interleaved float32 samples from an `ArrayView[Float]` and return frames accepted.
pub fn LinuxAudioStream::push_f32_array(
  self : LinuxAudioStream,
  samples : ArrayView[Float],
) -> Int32 {
  self.inner.push_f32_array(samples)
}

///|
/// Push interleaved float32 samples from a `FixedArray[Float]` and return frames accepted.
pub fn LinuxAudioStream::push_f32_samples(
  self : LinuxAudioStream,
  samples : FixedArray[Float],
  sample_count? : Int32,
) -> Int32 {
  match sample_count {
    Some(n) => self.inner.push_f32_samples(samples, sample_count=n)
    None => self.inner.push_f32_samples(samples)
  }
}

///|
/// Return the number of sample frames currently buffered in the stream ring.
pub fn LinuxAudioStream::buffered_frames(self : LinuxAudioStream) -> Int32 {
  self.inner.buffered_frames()
}

///|
/// Return total sample frames played by the Linux audio worker thread.
pub fn LinuxAudioStream::played_frames(self : LinuxAudioStream) -> UInt64 {
  self.inner.played_frames()
}

///|
/// Return total sample frames written into the stream ring.
pub fn LinuxAudioStream::written_frames(self : LinuxAudioStream) -> UInt64 {
  self.inner.written_frames()
}

///|
/// Start playback on the Linux audio stream.
pub fn LinuxAudioStream::start(
  self : LinuxAudioStream,
) -> Unit raise @WebAudio.AudioError {
  if !self.inner.start() {
    raise @WebAudio.AudioError::InvalidState("WebAudioLinux start failed")
  }
}

///|
/// Suspend playback without closing the stream.
pub fn LinuxAudioStream::suspend(
  self : LinuxAudioStream,
) -> Unit raise @WebAudio.AudioError {
  if !self.inner.suspend() {
    raise @WebAudio.AudioError::InvalidState("WebAudioLinux suspend failed")
  }
}

///|
/// Resume playback after suspension.
pub fn LinuxAudioStream::resume_(
  self : LinuxAudioStream,
) -> Unit raise @WebAudio.AudioError {
  if !self.inner.resume_() {
    raise @WebAudio.AudioError::InvalidState("WebAudioLinux resume failed")
  }
}

///|
/// Permanently close the stream and release PulseAudio/ALSA handles.
pub fn LinuxAudioStream::close(self : LinuxAudioStream) -> Unit {
  self.inner.close()
}

///|
/// Return the number of sample frames currently writable without blocking.
pub fn LinuxAudioStream::available_write_frames(
  self : LinuxAudioStream,
) -> Int32 {
  self.inner.available_frames()
}

///|
/// Return stream playback clock time in seconds.
pub fn LinuxAudioStream::current_time_seconds(
  self : LinuxAudioStream,
) -> Double {
  self.inner.current_time_sec()
}

///|
/// Return estimated output latency in seconds.
pub fn LinuxAudioStream::output_latency_seconds(
  self : LinuxAudioStream,
) -> Double {
  self.inner.clock().latency_us.to_double() / 1_000_000.0
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn start(
  self,
) {
  self.start()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn suspend(
  self,
) {
  self.suspend()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn resume_(
  self,
) {
  self.resume_()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn close(
  self,
) {
  self.close()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  self.inner.push_f32_bytes(pcm_le.to_owned())
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  let ch = self.inner.channels()
  if ch <= 0 || frame_count <= 0 {
    return 0
  }
  let max_f = samples.length() / ch
  let f = if frame_count < max_f { frame_count } else { max_f }
  if f <= 0 {
    return 0
  }
  let wrote = self.inner.push_f32_samples(samples, sample_count=f * ch)
  if wrote > 0 {
    wrote
  } else {
    0
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn available_write_frames(
  self,
) {
  self.available_write_frames()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn current_time_seconds(
  self,
) {
  self.current_time_seconds()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn output_latency_seconds(
  self,
) {
  self.output_latency_seconds()
}

///|
/// Linux `AudioOutputDriver` creating `LinuxAudioStream` instances.
pub struct LinuxAudioDriver {
  priv allow_null_fallback : Bool
  priv app_name : String
  priv streams : Array[LinuxAudioStream]
}

///|
/// Create a `LinuxAudioDriver`.
pub fn LinuxAudioDriver::new(
  allow_null_fallback~ : Bool = true,
  app_name~ : String = "opraying-webaudio",
) -> LinuxAudioDriver {
  { allow_null_fallback, app_name, streams: [], }
}

///|
/// Return the most recently opened `LinuxAudioStream`, if any.
pub fn LinuxAudioDriver::last_stream(
  self : LinuxAudioDriver,
) -> LinuxAudioStream? {
  if self.streams.is_empty() {
    None
  } else {
    Some(self.streams[self.streams.length() - 1])
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for LinuxAudioDriver with fn is_supported(
  _self,
) {
  is_supported()
}

///|
pub impl @WebAudio.AudioOutputDriver for LinuxAudioDriver with fn backend_name(
  self,
) {
  match self.last_stream() {
    Some(s) => s.backend_name()
    None =>
      if is_pulse_available() {
        "pulseaudio"
      } else if is_alsa_available() {
        "alsa"
      } else {
        "linux-null"
      }
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for LinuxAudioDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let buffer_frames = if frames_per_buffer * 4 < 2048 {
    2048
  } else {
    frames_per_buffer * 4
  }
  let stream = LinuxAudioStream::open(
    sample_rate~,
    channels~,
    buffer_frames~,
    allow_null_fallback=self.allow_null_fallback,
    app_name=self.app_name,
  )
  self.streams.push(stream)
  stream
}

///|
/// Linux W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with `LinuxAudioDriver`.
pub struct LinuxAudioBackend {
  priv driver : LinuxAudioDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create a `LinuxAudioBackend`.
pub fn LinuxAudioBackend::new(
  allow_null_fallback~ : Bool = true,
) -> LinuxAudioBackend {
  let driver = LinuxAudioDriver::new(allow_null_fallback~)
  let inner = @WebAudio.SoftwareAudioBackend::new(driver)
  { driver, inner, }
}

///|
/// Return the underlying `LinuxAudioDriver`.
pub fn LinuxAudioBackend::driver(self : LinuxAudioBackend) -> LinuxAudioDriver {
  self.driver
}

///|
/// Return the most recently opened `LinuxAudioStream`, if any.
pub fn LinuxAudioBackend::last_stream(
  self : LinuxAudioBackend,
) -> LinuxAudioStream? {
  self.driver.last_stream()
}

///|
/// Human-readable hardware backend identifier.
pub fn LinuxAudioBackend::hardware_backend_name(
  self : LinuxAudioBackend,
) -> String {
  @WebAudio.AudioOutputDriver::backend_name(self.driver)
}

///|
/// Borrow the underlying `@WebAudio.SoftwareAudioBackend`.
pub fn LinuxAudioBackend::software_backend(
  self : LinuxAudioBackend,
) -> @WebAudio.SoftwareAudioBackend {
  self.inner
}

///|
/// View this backend as a trait object `&@WebAudio.AudioBackend`.
pub fn LinuxAudioBackend::as_backend(
  self : LinuxAudioBackend,
) -> &@WebAudio.AudioBackend {
  self.inner
}

///|
/// Convenience helper creating a live `@WebAudio.AudioContext` backed by `LinuxAudioDriver`.
pub fn default_audio_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  allow_null_fallback~ : Bool = true,
) -> @WebAudio.AudioContext raise @WebAudio.AudioError {
  let driver = LinuxAudioDriver::new(allow_null_fallback~)
  @WebAudio.AudioContext::new(sample_rate~, channels~, driver~)
}
