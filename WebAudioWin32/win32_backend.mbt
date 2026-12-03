///|
/// - **Overlay**: raii-async
///
/// Pure-MoonBit Windows WASAPI PCM stream, `AudioOutputDriver`, and W3C
/// `AudioBackend` adapter built directly over
/// `opraying/win32/Audioclient::PcmOutputStream` with zero custom C FFI.

///|
fn win32_failure_to_audio_error(
  op : String,
  err : @Win32Runtime.Win32Failure,
) -> @WebAudio.AudioError {
  @WebAudio.AudioError::InvalidState("WebAudioWin32 \{op} failed: \{err}")
}

///|
/// Return `true` when Windows WASAPI or mock PCM output streams can be opened.
pub fn is_supported() -> Bool {
  true
}

///|
/// Windows WASAPI (or cross-platform mock) float32 PCM output stream wrapping
/// `@Audioclient.PcmOutputStream`.
pub struct Win32AudioStream {
  priv inner : @Audioclient.PcmOutputStream
  priv mut closed : Bool
}

///|
/// Open a live Windows WASAPI shared-mode float32 PCM output stream.
pub fn Win32AudioStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  buffer_ms~ : Int32 = 40,
  ring_frames~ : Int32 = 16384,
) -> Win32AudioStream raise @WebAudio.AudioError {
  let sr = if sample_rate < 8000.0 {
    48000U
  } else {
    sample_rate.to_int().reinterpret_as_uint()
  }
  let ch = if channels < 1 { 2U } else { channels.reinterpret_as_uint() }
  let ms = if buffer_ms < 10 { 40U } else { buffer_ms.reinterpret_as_uint() }
  let rf = if ring_frames < 1024 {
    16384U
  } else {
    ring_frames.reinterpret_as_uint()
  }
  let inner = @Audioclient.PcmOutputStream::open(
    sample_rate=sr,
    channels=ch,
    buffer_ms=ms,
    ring_frames=rf,
  ) catch {
    err => raise win32_failure_to_audio_error("open", err)
  }
  { inner, closed: false, }
}

///|
/// Open a deterministic mock `Win32AudioStream` (runs on all native hosts for CI/testing).
pub fn Win32AudioStream::open_mock(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  ring_frames~ : Int32 = 16384,
) -> Win32AudioStream raise @WebAudio.AudioError {
  let sr = if sample_rate < 8000.0 {
    48000U
  } else {
    sample_rate.to_int().reinterpret_as_uint()
  }
  let ch = if channels < 1 { 2U } else { channels.reinterpret_as_uint() }
  let rf = if ring_frames < 1024 {
    16384U
  } else {
    ring_frames.reinterpret_as_uint()
  }
  let inner = @Audioclient.PcmOutputStream::open_mock(
    sample_rate=sr,
    channels=ch,
    ring_frames=rf,
  ) catch {
    err => raise win32_failure_to_audio_error("open_mock", err)
  }
  { inner, closed: false, }
}

///|
/// Whether this stream is backed by the deterministic in-memory mock ring.
pub fn Win32AudioStream::is_mock(self : Win32AudioStream) -> Bool {
  self.inner.is_mock()
}

///|
/// Configured sample rate in Hz.
pub fn Win32AudioStream::sample_rate(self : Win32AudioStream) -> Double {
  self.inner.sample_rate().to_double()
}

///|
/// Configured channel count.
pub fn Win32AudioStream::channels(self : Win32AudioStream) -> Int32 {
  self.inner.channels().reinterpret_as_int()
}

///|
/// Human-readable backend name (`"wasapi"` or `"wasapi-mock"`).
pub fn Win32AudioStream::backend_name(self : Win32AudioStream) -> String {
  if self.inner.is_mock() {
    "wasapi-mock"
  } else {
    "wasapi"
  }
}

///|
/// Push interleaved float32 samples from an `ArrayView[Float]` and return frames written.
pub fn Win32AudioStream::push_f32_array(
  self : Win32AudioStream,
  samples : ArrayView[Float],
) -> Int32 raise @WebAudio.AudioError {
  self.inner.push_f32_array(samples) catch {
    err => raise win32_failure_to_audio_error("push_f32_array", err)
  }
}

///|
/// Push up to `frame_count` interleaved float32 frames directly from `samples` and return frames written.
pub fn Win32AudioStream::push_f32_samples(
  self : Win32AudioStream,
  samples : FixedArray[Float],
  frame_count? : Int32,
) -> Int32 {
  let ch = self.channels()
  if self.closed || ch <= 0 {
    return 0
  }
  let max_f = samples.length() / ch
  let f = match frame_count {
    Some(n) => if n < max_f { n } else { max_f }
    None => max_f
  }
  if f <= 0 {
    return 0
  }
  self.inner.push_f32_samples(samples, frame_count=f) catch {
    _ => 0
  }
}

///|
/// Drain up to `max_frames` interleaved float32 PCM bytes from a mock stream.
pub fn Win32AudioStream::drain_mock_f32_bytes(
  self : Win32AudioStream,
  max_frames : Int32,
) -> Bytes {
  self.inner.drain_mock_f32_bytes(max_frames)
}

///|
/// Total frames played according to the WASAPI frame clock.
pub fn Win32AudioStream::frames_played(self : Win32AudioStream) -> UInt64 {
  let clk = self.inner.clock() catch { _ => return 0UL }
  clk.frames_played
}

///|
/// Total frames written into the stream ring.
pub fn Win32AudioStream::frames_written(self : Win32AudioStream) -> UInt64 {
  let clk = self.inner.clock() catch { _ => return 0UL }
  clk.frames_written
}

///|
/// Start hardware or mock playback.
pub fn Win32AudioStream::start(
  self : Win32AudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.start() catch {
    err => raise win32_failure_to_audio_error("start", err)
  }
}

///|
/// Suspend playback without releasing the stream.
pub fn Win32AudioStream::suspend(
  self : Win32AudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.suspend() catch {
    err => raise win32_failure_to_audio_error("suspend", err)
  }
}

///|
/// Resume playback after suspension.
pub fn Win32AudioStream::resume_(
  self : Win32AudioStream,
) -> Unit raise @WebAudio.AudioError {
  self.inner.resume_stream() catch {
    err => raise win32_failure_to_audio_error("resume", err)
  }
}

///|
/// Permanently close the stream and release WASAPI resources.
pub fn Win32AudioStream::close(self : Win32AudioStream) -> Unit {
  self.closed = true
  self.inner.close()
}

///|
/// Return the number of sample frames currently writable without blocking.
pub fn Win32AudioStream::available_write_frames(
  self : Win32AudioStream,
) -> Int32 {
  if self.closed {
    return 0
  }
  let clk = self.inner.clock() catch { _ => return 0 }
  let ring_cap = self.inner.ring_frames()
  let cap = if ring_cap > 0U { ring_cap } else { clk.buffer_frames }
  if cap > clk.queued_frames {
    (cap - clk.queued_frames).reinterpret_as_int()
  } else {
    0
  }
}

///|
/// Return stream playback clock time in seconds.
pub fn Win32AudioStream::current_time_seconds(
  self : Win32AudioStream,
) -> Double {
  self.inner.current_time() catch {
    _ => 0.0
  }
}

///|
/// Return estimated WASAPI output latency in seconds.
pub fn Win32AudioStream::output_latency_seconds(
  self : Win32AudioStream,
) -> Double {
  let clk = self.inner.clock() catch { _ => return 0.0 }
  clk.output_latency_sec()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn start(
  self,
) {
  self.start()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn suspend(
  self,
) {
  self.suspend()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn resume_(
  self,
) {
  self.resume_()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn close(
  self,
) {
  self.close()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  let owned = if pcm_le.start_offset() == 0 &&
    pcm_le.length() == pcm_le.data().length() {
    pcm_le.data()
  } else {
    pcm_le.to_owned()
  }
  self.inner.push_f32_bytes(owned) catch {
    _ => 0
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  self.push_f32_samples(samples, frame_count~)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn available_write_frames(
  self,
) {
  self.available_write_frames()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn buffered_frames(
  self,
) {
  if self.closed {
    return 0
  }
  let q = self.inner.queued_frames() catch { _ => 0U }
  q.reinterpret_as_int()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn current_time_seconds(
  self,
) {
  self.current_time_seconds()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for Win32AudioStream with fn output_latency_seconds(
  self,
) {
  self.output_latency_seconds()
}

///|
/// Windows WASAPI `AudioOutputDriver` creating live or mock `Win32AudioStream` instances.
pub struct Win32AudioDriver {
  priv mock : Bool
  priv allow_mock_fallback : Bool
  priv mut last : Win32AudioStream?
}

///|
/// Create a `Win32AudioDriver` (pass `mock=true` for deterministic non-hardware ring output).
pub fn Win32AudioDriver::new(
  mock~ : Bool = false,
  allow_mock_fallback~ : Bool = false,
) -> Win32AudioDriver {
  { mock, allow_mock_fallback, last: None, }
}

///|
/// Return the most recently opened `Win32AudioStream`, if any.
pub fn Win32AudioDriver::last_stream(
  self : Win32AudioDriver,
) -> Win32AudioStream? {
  self.last
}

///|
pub impl @WebAudio.AudioOutputDriver for Win32AudioDriver with fn is_supported(
  _self,
) {
  is_supported()
}

///|
pub impl @WebAudio.AudioOutputDriver for Win32AudioDriver with fn backend_name(
  self,
) {
  if self.mock {
    "wasapi-mock"
  } else {
    "wasapi"
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for Win32AudioDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let stream = if self.mock {
    Win32AudioStream::open_mock(sample_rate~, channels~)
  } else {
    let live_res : Result[Win32AudioStream, @WebAudio.AudioError] = Ok(
      Win32AudioStream::open(sample_rate~, channels~),
    ) catch {
      err => Err(err)
    }
    match live_res {
      Ok(s) => s
      Err(err) =>
        if self.allow_mock_fallback {
          Win32AudioStream::open_mock(sample_rate~, channels~)
        } else {
          raise err
        }
    }
  }
  self.last = Some(stream)
  stream
}

///|
/// Windows audio codec driver decoding WAV natively and MP3/AAC/M4A/FLAC/WMA
/// via lazy-loaded Media Foundation in `opraying/win32/Audioclient`.
pub struct Win32AudioCodec {}

///|
/// Create a `Win32AudioCodec`.
pub fn Win32AudioCodec::new() -> Win32AudioCodec {
  Win32AudioCodec::{ }
}

///|
pub impl @WebAudio.AudioCodecDriver for Win32AudioCodec with fn codec_backend_name(
  _self,
) {
  "win32-mediafoundation"
}

///|
pub impl @WebAudio.AudioCodecDriver for Win32AudioCodec with fn decode_audio_bytes(
  _self,
  data,
) {
  let dec = @Audioclient.decode_audio_bytes(data) catch {
    err =>
      raise @WebAudio.AudioError::EncodingError(
        "WebAudioWin32 decode failed: \{err}",
      )
  }
  @WebAudio.AudioBuffer::from_interleaved_f32(
    dec.samples[:],
    number_of_channels=dec.channels.reinterpret_as_int(),
    sample_rate=dec.sample_rate.to_double(),
  )
}

///|
pub extend Win32AudioCodec with @WebAudio.AudioCodecDriver::{
  codec_backend_name,
  decode_audio_bytes,
}

///|
/// Windows WASAPI (or cross-platform mock) microphone capture stream wrapping
/// `@Audioclient.PcmInputStream`.
pub struct Win32AudioInputStream {
  priv inner : @Audioclient.PcmInputStream
  priv mut closed : Bool
}

///|
/// Open a live Windows WASAPI shared-mode float32 PCM capture stream.
pub fn Win32AudioInputStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
  buffer_ms~ : Int32 = 40,
  ring_frames~ : Int32 = 16384,
) -> Win32AudioInputStream raise @WebAudio.AudioError {
  let sr = if sample_rate < 8000.0 {
    48000U
  } else {
    sample_rate.to_int().reinterpret_as_uint()
  }
  let ch = if channels < 1 { 1U } else { channels.reinterpret_as_uint() }
  let ms = if buffer_ms < 10 { 40U } else { buffer_ms.reinterpret_as_uint() }
  let rf = if ring_frames < 1024 {
    16384U
  } else {
    ring_frames.reinterpret_as_uint()
  }
  let inner = @Audioclient.PcmInputStream::open(
    sample_rate=sr,
    channels=ch,
    buffer_ms=ms,
    ring_frames=rf,
  ) catch {
    err => raise win32_failure_to_audio_error("open_input", err)
  }
  { inner, closed: false, }
}

///|
/// Open a deterministic mock `Win32AudioInputStream` (cross-platform for CI/tests).
pub fn Win32AudioInputStream::open_mock(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
  ring_frames~ : Int32 = 16384,
) -> Win32AudioInputStream raise @WebAudio.AudioError {
  let sr = if sample_rate < 8000.0 {
    48000U
  } else {
    sample_rate.to_int().reinterpret_as_uint()
  }
  let ch = if channels < 1 { 1U } else { channels.reinterpret_as_uint() }
  let rf = if ring_frames < 1024 {
    16384U
  } else {
    ring_frames.reinterpret_as_uint()
  }
  let inner = @Audioclient.PcmInputStream::open_mock(
    sample_rate=sr,
    channels=ch,
    ring_frames=rf,
  ) catch {
    err => raise win32_failure_to_audio_error("open_input_mock", err)
  }
  { inner, closed: false, }
}

///|
/// Inject interleaved float32 samples into a mock `Win32AudioInputStream`.
pub fn Win32AudioInputStream::inject_mock_samples(
  self : Win32AudioInputStream,
  samples : FixedArray[Float],
  frame_count~ : Int32 = -1,
) -> Int32 raise @WebAudio.AudioError {
  self.inner.inject_mock_f32_samples(samples, frame_count~) catch {
    err => raise win32_failure_to_audio_error("inject_mock_samples", err)
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn start(
  self,
) {
  self.inner.start() catch {
    err => raise win32_failure_to_audio_error("input_start", err)
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn suspend(
  self,
) {
  self.inner.suspend() catch {
    err => raise win32_failure_to_audio_error("input_suspend", err)
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn resume_(
  self,
) {
  self.inner.resume_stream() catch {
    err => raise win32_failure_to_audio_error("input_resume", err)
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn close(
  self,
) {
  self.closed = true
  self.inner.close()
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn pull_f32_samples(
  self,
  out,
  max_frames,
) {
  if self.closed {
    return -1
  }
  let ch = self.inner.channels().reinterpret_as_int()
  if ch <= 0 || max_frames <= 0 {
    return 0
  }
  let max_f = out.length() / ch
  let f = if max_frames < max_f { max_frames } else { max_f }
  if f <= 0 {
    return 0
  }
  self.inner.pull_f32_samples(out, frame_count=f) catch {
    _ => -1
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn available_read_frames(
  self,
) {
  if self.closed {
    0
  } else {
    self.inner.available_read_frames().reinterpret_as_int()
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn sample_rate(
  self,
) {
  self.inner.sample_rate().to_double()
}

///|
pub impl @WebAudio.AudioInputStreamHandle for Win32AudioInputStream with fn channels(
  self,
) {
  self.inner.channels().reinterpret_as_int()
}

///|
/// Windows WASAPI `AudioInputDriver` creating live or mock `Win32AudioInputStream` instances.
pub struct Win32AudioInputDriver {
  priv mock : Bool
  priv allow_mock_fallback : Bool
  priv mut last : Win32AudioInputStream?
}

///|
/// Create a `Win32AudioInputDriver`.
pub fn Win32AudioInputDriver::new(
  mock~ : Bool = false,
  allow_mock_fallback~ : Bool = false,
) -> Win32AudioInputDriver {
  { mock, allow_mock_fallback, last: None, }
}

///|
/// Return the most recently opened `Win32AudioInputStream`, if any.
pub fn Win32AudioInputDriver::last_stream(
  self : Win32AudioInputDriver,
) -> Win32AudioInputStream? {
  self.last
}

///|
pub impl @WebAudio.AudioInputDriver for Win32AudioInputDriver with fn is_input_supported(
  _self,
) {
  true
}

///|
pub impl @WebAudio.AudioInputDriver for Win32AudioInputDriver with fn input_backend_name(
  self,
) {
  if self.mock {
    "wasapi-mock"
  } else {
    "wasapi"
  }
}

///|
pub impl @WebAudio.AudioInputDriver for Win32AudioInputDriver with fn open_input_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let s = if self.mock {
    Win32AudioInputStream::open_mock(sample_rate~, channels~)
  } else {
    let live_res : Result[Win32AudioInputStream, @WebAudio.AudioError] = Ok(
      Win32AudioInputStream::open(sample_rate~, channels~),
    ) catch {
      err => Err(err)
    }
    match live_res {
      Ok(st) => st
      Err(err) =>
        if self.allow_mock_fallback {
          Win32AudioInputStream::open_mock(sample_rate~, channels~)
        } else {
          raise err
        }
    }
  }
  self.last = Some(s)
  s
}

///|
pub extend Win32AudioInputDriver with @WebAudio.AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}

///|
/// Windows W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with
/// `Win32AudioDriver`, `Win32AudioCodec`, and `Win32AudioInputDriver`.
pub struct Win32AudioBackend {
  priv driver : Win32AudioDriver
  priv codec : Win32AudioCodec
  priv input_driver : Win32AudioInputDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create a `Win32AudioBackend` (pass `mock=true` for deterministic non-hardware output).
pub fn Win32AudioBackend::new(
  mock~ : Bool = false,
  allow_mock_fallback~ : Bool = false,
) -> Win32AudioBackend {
  let driver = Win32AudioDriver::new(mock~, allow_mock_fallback~)
  let codec = Win32AudioCodec::new()
  let input_driver = Win32AudioInputDriver::new(mock~, allow_mock_fallback~)
  let inner = @WebAudio.SoftwareAudioBackend::new(driver, codec~, input_driver~)
  { driver, codec, input_driver, inner, }
}

///|
/// Return the underlying `Win32AudioCodec`.
pub fn Win32AudioBackend::codec(self : Win32AudioBackend) -> Win32AudioCodec {
  self.codec
}

///|
/// Return the underlying `Win32AudioInputDriver`.
pub fn Win32AudioBackend::input_driver(
  self : Win32AudioBackend,
) -> Win32AudioInputDriver {
  self.input_driver
}

///|
/// Return the underlying `Win32AudioDriver`.
pub fn Win32AudioBackend::driver(self : Win32AudioBackend) -> Win32AudioDriver {
  self.driver
}

///|
/// Return the most recently opened `Win32AudioStream`, if any.
pub fn Win32AudioBackend::last_stream(
  self : Win32AudioBackend,
) -> Win32AudioStream? {
  self.driver.last_stream()
}

///|
/// Human-readable hardware backend identifier.
pub fn Win32AudioBackend::hardware_backend_name(
  self : Win32AudioBackend,
) -> String {
  @WebAudio.AudioOutputDriver::backend_name(self.driver)
}

///|
/// Borrow the underlying `@WebAudio.SoftwareAudioBackend`.
pub fn Win32AudioBackend::software_backend(
  self : Win32AudioBackend,
) -> @WebAudio.SoftwareAudioBackend {
  self.inner
}

///|
/// View this backend as a trait object `&@WebAudio.AudioBackend`.
pub fn Win32AudioBackend::as_backend(
  self : Win32AudioBackend,
) -> &@WebAudio.AudioBackend {
  self.inner
}

///|
/// Convenience helper creating a live `@WebAudio.AudioContext` backed by `Win32AudioDriver`.
pub fn default_audio_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  mock~ : Bool = false,
) -> @WebAudio.AudioContext raise @WebAudio.AudioError {
  let driver = Win32AudioDriver::new(mock~)
  @WebAudio.AudioContext::new(
    sample_rate~,
    channels~,
    driver~,
    codec=Win32AudioCodec::new(),
    input_driver=Win32AudioInputDriver::new(mock~),
  )
}
