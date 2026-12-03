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
  let owned = if pcm_le.start_offset() == 0 &&
    pcm_le.length() == pcm_le.data().length() {
    pcm_le.data()
  } else {
    pcm_le.to_owned()
  }
  self.inner.push_f32_bytes(owned)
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
pub impl @WebAudio.AudioOutputStreamHandle for LinuxAudioStream with fn buffered_frames(
  self,
) {
  self.buffered_frames()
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
  priv mut last : LinuxAudioStream?
}

///|
/// Create a `LinuxAudioDriver`.
pub fn LinuxAudioDriver::new(
  allow_null_fallback~ : Bool = true,
  app_name~ : String = "opraying-webaudio",
) -> LinuxAudioDriver {
  { allow_null_fallback, app_name, last: None, }
}

///|
/// Return the most recently opened `LinuxAudioStream`, if any.
pub fn LinuxAudioDriver::last_stream(
  self : LinuxAudioDriver,
) -> LinuxAudioStream? {
  self.last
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
  self.last = Some(stream)
  stream
}

///|
/// Linux audio codec driver decoding WAV natively and MP3/AAC/M4A/FLAC/OGG/Opus
/// via lazy-`dlopen` GStreamer 1.0 in `opraying/linux/Audio`.
pub struct LinuxAudioCodec {}

///|
/// Create a `LinuxAudioCodec`.
pub fn LinuxAudioCodec::new() -> LinuxAudioCodec {
  LinuxAudioCodec::{ }
}

///|
pub impl @WebAudio.AudioCodecDriver for LinuxAudioCodec with fn codec_backend_name(
  _self,
) {
  "linux-gstreamer"
}

///|
pub impl @WebAudio.AudioCodecDriver for LinuxAudioCodec with fn decode_audio_bytes(
  _self,
  data,
) {
  let dec = @LinuxAudio.decode_audio_bytes(data) catch {
    err =>
      raise @WebAudio.AudioError::EncodingError(
        "WebAudioLinux decode failed: \{err}",
      )
  }
  @WebAudio.AudioBuffer::from_interleaved_f32(
    dec.samples[:],
    number_of_channels=dec.channels,
    sample_rate=dec.sample_rate.to_double(),
  )
}

///|
pub extend LinuxAudioCodec with @WebAudio.AudioCodecDriver::{
  codec_backend_name,
  decode_audio_bytes,
}

///|
/// Linux PulseAudio/ALSA/NullSink microphone capture stream wrapping `@LinuxAudio.AudioInputStream`.
pub struct LinuxAudioInputStream {
  priv inner : @LinuxAudio.AudioInputStream
}

///|
/// Open a Linux float32 interleaved PCM audio capture stream.
pub fn LinuxAudioInputStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
  buffer_frames~ : Int32 = 4096,
  allow_null_fallback~ : Bool = true,
  app_name~ : String = "opraying-webaudio",
  stream_name~ : String = "capture",
) -> LinuxAudioInputStream raise @WebAudio.AudioError {
  let sr = if sample_rate < 8000.0 { 48000 } else { sample_rate.to_int() }
  let inner = @LinuxAudio.AudioInputStream::open(
    sample_rate=sr,
    channels~,
    buffer_frames~,
    prefer_backend=@LinuxAudio.AudioBackend::Auto,
    allow_null_fallback~,
    app_name~,
    stream_name~,
  ) catch {
    err => raise linux_audio_error("open_input", err)
  }
  { inner, }
}

///|
/// Inject interleaved float32 samples into the Linux capture ring (NullSink / testing).
pub fn LinuxAudioInputStream::inject_test_samples(
  self : LinuxAudioInputStream,
  samples : FixedArray[Float],
  sample_count~ : Int32 = -1,
) -> Int32 {
  self.inner.inject_test_samples(samples, sample_count~)
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn start(
  self,
) {
  if !self.inner.start() {
    raise @WebAudio.AudioError::InvalidState("WebAudioLinux input start failed")
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn suspend(
  self,
) {
  if !self.inner.suspend() {
    raise @WebAudio.AudioError::InvalidState(
      "WebAudioLinux input suspend failed",
    )
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn resume_(
  self,
) {
  if !self.inner.resume_() {
    raise @WebAudio.AudioError::InvalidState(
      "WebAudioLinux input resume failed",
    )
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn close(
  self,
) {
  self.inner.close()
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn pull_f32_samples(
  self,
  out,
  max_frames,
) {
  let ch = self.inner.channels()
  if ch <= 0 || max_frames <= 0 {
    return 0
  }
  let max_f = out.length() / ch
  let f = if max_frames < max_f { max_frames } else { max_f }
  if f <= 0 {
    return 0
  }
  self.inner.pull_f32_samples(out, max_samples=f * ch)
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn available_read_frames(
  self,
) {
  self.inner.available_frames()
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn sample_rate(
  self,
) {
  self.inner.sample_rate().to_double()
}

///|
pub impl @WebAudio.AudioInputStreamHandle for LinuxAudioInputStream with fn channels(
  self,
) {
  self.inner.channels()
}

///|
/// Linux `AudioInputDriver` creating `LinuxAudioInputStream` instances.
pub struct LinuxAudioInputDriver {
  priv allow_null_fallback : Bool
  priv app_name : String
  priv mut last : LinuxAudioInputStream?
}

///|
/// Create a `LinuxAudioInputDriver`.
pub fn LinuxAudioInputDriver::new(
  allow_null_fallback~ : Bool = true,
  app_name~ : String = "opraying-webaudio",
) -> LinuxAudioInputDriver {
  { allow_null_fallback, app_name, last: None, }
}

///|
/// Return the most recently opened `LinuxAudioInputStream`, if any.
pub fn LinuxAudioInputDriver::last_stream(
  self : LinuxAudioInputDriver,
) -> LinuxAudioInputStream? {
  self.last
}

///|
pub impl @WebAudio.AudioInputDriver for LinuxAudioInputDriver with fn is_input_supported(
  _self,
) {
  true
}

///|
pub impl @WebAudio.AudioInputDriver for LinuxAudioInputDriver with fn input_backend_name(
  _self,
) {
  if is_pulse_available() {
    "pulseaudio"
  } else if is_alsa_available() {
    "alsa"
  } else {
    "linux-null"
  }
}

///|
pub impl @WebAudio.AudioInputDriver for LinuxAudioInputDriver with fn open_input_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let buffer_frames = if frames_per_buffer * 4 < 4096 {
    4096
  } else {
    frames_per_buffer * 4
  }
  let s = LinuxAudioInputStream::open(
    sample_rate~,
    channels~,
    buffer_frames~,
    allow_null_fallback=self.allow_null_fallback,
    app_name=self.app_name,
  )
  self.last = Some(s)
  s
}

///|
pub extend LinuxAudioInputDriver with @WebAudio.AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}

///|
/// Linux W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with
/// `LinuxAudioDriver`, `LinuxAudioCodec`, and `LinuxAudioInputDriver`.
pub struct LinuxAudioBackend {
  priv driver : LinuxAudioDriver
  priv codec : LinuxAudioCodec
  priv input_driver : LinuxAudioInputDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create a `LinuxAudioBackend`.
pub fn LinuxAudioBackend::new(
  allow_null_fallback~ : Bool = true,
) -> LinuxAudioBackend {
  let driver = LinuxAudioDriver::new(allow_null_fallback~)
  let codec = LinuxAudioCodec::new()
  let input_driver = LinuxAudioInputDriver::new(allow_null_fallback~)
  let inner = @WebAudio.SoftwareAudioBackend::new(driver, codec~, input_driver~)
  { driver, codec, input_driver, inner, }
}

///|
/// Return the underlying `LinuxAudioCodec`.
pub fn LinuxAudioBackend::codec(self : LinuxAudioBackend) -> LinuxAudioCodec {
  self.codec
}

///|
/// Return the underlying `LinuxAudioInputDriver`.
pub fn LinuxAudioBackend::input_driver(
  self : LinuxAudioBackend,
) -> LinuxAudioInputDriver {
  self.input_driver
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
  @WebAudio.AudioContext::new(
    sample_rate~,
    channels~,
    driver~,
    codec=LinuxAudioCodec::new(),
    input_driver=LinuxAudioInputDriver::new(allow_null_fallback~),
  )
}
