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

///|
fn apple_bytes_f32_le(raw : Bytes, offset : Int32) -> Float {
  let bits = raw[offset].to_uint() |
    (raw[offset + 1].to_uint() << 8) |
    (raw[offset + 2].to_uint() << 16) |
    (raw[offset + 3].to_uint() << 24)
  Float::reinterpret_from_uint(bits)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  let ch = self.inner.channels()
  if ch <= 0 || pcm_le.length() <= 0 {
    return 0
  }
  let frames = pcm_le.length() / (ch * 4)
  if frames <= 0 {
    return 0
  }
  self.inner.push_f32_bytes(
    pcm_le.data(),
    offset=pcm_le.start_offset(),
    frame_count=frames,
  )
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
pub impl @WebAudio.AudioOutputStreamHandle for AppleAudioStream with fn buffered_frames(
  self,
) {
  self.buffered_frames()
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
  priv mut last : AppleAudioStream?
}

///|
/// Create a live Apple CoreAudio `AppleAudioDriver`.
pub fn AppleAudioDriver::new(
  offline~ : Bool = false,
  allow_offline_fallback~ : Bool = false,
) -> AppleAudioDriver {
  { offline, allow_offline_fallback, last: None, }
}

///|
/// Return the most recently opened `AppleAudioStream`, if any.
pub fn AppleAudioDriver::last_stream(
  self : AppleAudioDriver,
) -> AppleAudioStream? {
  self.last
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
  self.last = Some(stream)
  stream
}

///|
let apple_temp_seq : Ref[Int32] = { val: 0, }

///|
/// Apple `AVFoundation` (`AVAudioFile`) multi-format audio codec driver
/// decoding WAV, MP3, AAC, M4A, FLAC, AIFF, CAF, and ALAC into planar float32 `AudioBuffer`.
pub struct AppleAudioCodec {}

///|
/// Create an `AppleAudioCodec`.
pub fn AppleAudioCodec::new() -> AppleAudioCodec {
  AppleAudioCodec::{ }
}

///|
pub impl @WebAudio.AudioCodecDriver for AppleAudioCodec with fn codec_backend_name(
  _self,
) {
  "apple-avfoundation"
}

///|
pub impl @WebAudio.AudioCodecDriver for AppleAudioCodec with fn decode_audio_bytes(
  _self,
  data,
) {
  let fmt_tag = @WebAudio.sniff_audio_format(data)
  if fmt_tag == "wav" {
    return @WebAudio.decode_wav_bytes(data)
  }
  if data.length() == 0 {
    raise @WebAudio.AudioError::EncodingError("empty audio data")
  }
  let ext = if fmt_tag == "unknown" { "dat" } else { fmt_tag }
  apple_temp_seq.val += 1
  let seq = apple_temp_seq.val
  let uuid = @Foundation.NSUUID::random().to_str()
  let tmp_dir = @Foundation.ns_temporary_directory()
  let path = "\{tmp_dir}mbt-webaudio-dec-\{uuid}-\{seq}.\{ext}"
  let owned = if data.start_offset() == 0 &&
    data.length() == data.data().length() {
    data.data()
  } else {
    data.to_owned()
  }
  let ns_data = @Foundation.NSData::data_with_bytes(
    owned,
    length=owned.length().to_uint64(),
  )
  if !ns_data.write_to_file(path, atomically=true) {
    raise @WebAudio.AudioError::EncodingError(
      "WebAudioApple failed to stage temporary audio file",
    )
  }
  defer (@Foundation.NSFileManager::default_manager().remove_item_at_path(path) catch {
    _ => ()
  })
  let url = @Foundation.NSURL::file_url_with_path(path)
  let file = @AVFAudio.AVAudioFile::alloc().init_for_reading_common_format(
    url,
    @AVFAudio.AVAudioCommonFormat::pcm_format_float32(),
    interleaved=false,
  ) catch {
    err =>
      raise @WebAudio.AudioError::EncodingError(
        "AVAudioFile decode failed: \{err}",
      )
  }
  let proc_fmt = file.processing_format()
  let sr = proc_fmt.sample_rate()
  let ch = proc_fmt.channel_count().reinterpret_as_int()
  if ch < 1 || ch > 32 || sr <= 0.0 || proc_fmt.is_interleaved() {
    raise @WebAudio.AudioError::EncodingError(
      "AVAudioFile reported invalid audio format",
    )
  }
  let chunk_cap : UInt32 = 16384U
  let pcm_buf = match
    @AVFAudio.AVAudioPCMBuffer::alloc().init_with_pcm_format(
      proc_fmt,
      frame_capacity=chunk_cap,
    ) {
    Some(b) => b
    None =>
      raise @WebAudio.AudioError::EncodingError(
        "Failed to allocate AVAudioPCMBuffer",
      )
  }
  // Preallocate the planar output from `AVAudioFile.length` when known so the
  // common case decodes straight into the final buffer (no growth, no copy).
  let est_len = file.length()
  let prealloc : @WebAudio.AudioBuffer? = if est_len > 0L &&
    est_len <= 0x3FFFFFFFL {
    Some(
      @WebAudio.AudioBuffer::new(
        number_of_channels=ch,
        length=est_len.to_int(),
        sample_rate=sr,
      ),
    )
  } else {
    None
  }
  let pre_planes : Array[FixedArray[Float]] = match prealloc {
    Some(b) =>
      Array::makei(ch, fn(c) { b.get_channel_data(c) catch { _ => [] } })
    None => []
  }
  let pre_cap = match prealloc {
    Some(b) => b.length()
    None => 0
  }
  // Growable fallback (unknown length or VBR estimate exceeded).
  let planes : Array[Array[Float]] = Array::makei(ch, fn(_c) { [] })
  let mut use_pre = prealloc is Some(_)
  let mut written = 0
  let mut read_err : String? = None
  for ;; {
    let ok = try {
      file.read_into_buffer_frame_count(pcm_buf, chunk_cap)
      true
    } catch {
      err => {
        read_err = Some("\{err}")
        false
      }
    }
    if !ok {
      break
    }
    let got = pcm_buf.frame_length().reinterpret_as_int()
    if got <= 0 {
      break
    }
    let ch_ptrs = pcm_buf.float_channel_data()
    if ch_ptrs.is_null() {
      read_err = Some("AVAudioPCMBuffer returned null floatChannelData")
      break
    }
    if use_pre && written + got > pre_cap {
      // Estimate was short: migrate what we have into the growable planes.
      for c = 0; c < ch; c = c + 1 {
        let src = pre_planes[c]
        let dst = planes[c]
        let n = if written < src.length() { written } else { src.length() }
        for f = 0; f < n; f = f + 1 {
          dst.push(src[f])
        }
      }
      use_pre = false
    }
    for c = 0; c < ch; c = c + 1 {
      let cptr = ch_ptrs.read_ptr((c * 8).to_int64())
      if cptr.is_null() {
        if !use_pre {
          let dst = planes[c]
          for f = 0; f < got; f = f + 1 {
            dst.push(Float::from_double(0.0))
          }
        }
        continue
      }
      let raw = cptr.read_bytes(got * 4)
      let avail = raw.length() / 4
      let count = if avail < got { avail } else { got }
      if use_pre {
        let dst = pre_planes[c]
        for f = 0; f < count; f = f + 1 {
          dst[written + f] = apple_bytes_f32_le(raw, f * 4)
        }
      } else {
        let dst = planes[c]
        for f = 0; f < count; f = f + 1 {
          dst.push(apple_bytes_f32_le(raw, f * 4))
        }
        for f = count; f < got; f = f + 1 {
          dst.push(Float::from_double(0.0))
        }
      }
    }
    written += got
  }
  if written <= 0 {
    let detail = match read_err {
      Some(msg) => "AVAudioFile decoded zero audio frames: \{msg}"
      None => "AVAudioFile decoded zero audio frames"
    }
    raise @WebAudio.AudioError::EncodingError(detail)
  }
  if use_pre && written == pre_cap {
    match prealloc {
      Some(b) => return b
      None => ()
    }
  }
  let out = @WebAudio.AudioBuffer::new(
    number_of_channels=ch,
    length=written,
    sample_rate=sr,
  )
  for c = 0; c < ch; c = c + 1 {
    let dst = out.get_channel_data(c)
    if use_pre {
      let src = pre_planes[c]
      let n = if src.length() < written { src.length() } else { written }
      for f = 0; f < n; f = f + 1 {
        dst[f] = src[f]
      }
    } else {
      let src = planes[c]
      let n = if src.length() < written { src.length() } else { written }
      for f = 0; f < n; f = f + 1 {
        dst[f] = src[f]
      }
    }
  }
  out
}

///|
pub extend AppleAudioCodec with @WebAudio.AudioCodecDriver::{
  codec_backend_name,
  decode_audio_bytes,
}

///|
/// Apple microphone capture stream.
///
/// Live mode captures through `@AudioToolbox.PcmInputStream` (AUHAL / RemoteIO
/// `AudioUnit` + lock-free SPSC ring): the CoreAudio I/O callback renders
/// straight into a C ring on the real-time thread and never enters MoonBit,
/// allocates, or takes a GIL source. MoonBit only pulls frames on the caller
/// thread. Offline mode uses a deterministic `LoopbackAudioInputStream` for
/// headless CI/testing.
pub struct AppleAudioInputStream {
  priv ring : @WebAudio.LoopbackAudioInputStream?
  priv pcm : @AudioToolbox.PcmInputStream?
  priv mut closed : Bool
}

///|
/// Hardware input format (`sample_rate`, `channels`) reported by the default
/// input device. AUHAL does not sample-rate-convert on its input bus, so the
/// capture unit is opened at the device rate.
fn apple_hw_input_format() -> (Double, Int32) {
  let engine = @AVFAudio.AVAudioEngine::new()
  let hw_fmt = engine.input_node().as_avaudionode().input_format_for_bus(0UL)
  (hw_fmt.sample_rate(), hw_fmt.channel_count().reinterpret_as_int())
}

///|
/// Wrap an already-open `@AudioToolbox.PcmInputStream` (live or offline).
fn AppleAudioInputStream::from_pcm(
  pcm : @AudioToolbox.PcmInputStream,
) -> AppleAudioInputStream {
  { ring: None, pcm: Some(pcm), closed: false, }
}

///|
/// Open a live macOS/iOS microphone capture stream on the default input device.
pub fn AppleAudioInputStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
) -> AppleAudioInputStream raise @WebAudio.AudioError {
  if sample_rate <= 0.0 || channels < 1 || channels > 32 {
    raise @WebAudio.AudioError::NotSupported(
      "invalid AppleAudioInputStream format",
    )
  }
  let (hw_sr, hw_ch) = apple_hw_input_format()
  if hw_sr <= 0.0 || hw_ch <= 0 || hw_ch > 32 {
    raise @WebAudio.AudioError::NotSupported(
      "Apple microphone input unavailable or has zero channels",
    )
  }
  let pcm = @AudioToolbox.PcmInputStream::open(
    sample_rate=hw_sr,
    channels=hw_ch,
    frames_per_buffer=256,
    ring_capacity_frames=32768,
  ) catch {
    err =>
      raise @WebAudio.AudioError::NotSupported(
        "WebAudioApple PcmInputStream::open failed: \{err}",
      )
  }
  AppleAudioInputStream::from_pcm(pcm)
}

///|
/// Open a deterministic offline `AppleAudioInputStream` backed by a loopback ring.
pub fn AppleAudioInputStream::open_offline(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
) -> AppleAudioInputStream {
  let ring = @WebAudio.LoopbackAudioInputStream::new(
    sample_rate~,
    channels~,
    capacity_frames=32768,
  )
  { ring: Some(ring), pcm: None, closed: false, }
}

///|
/// Inject interleaved float32 samples into an offline `AppleAudioInputStream`.
pub fn AppleAudioInputStream::inject_offline_samples(
  self : AppleAudioInputStream,
  samples : FixedArray[Float],
  frame_count~ : Int32 = -1,
) -> Int32 {
  match (self.ring, self.pcm) {
    (Some(ring), _) => ring.inject_samples(samples, frame_count~)
    (None, Some(pcm)) =>
      if self.closed {
        -1
      } else if frame_count < 0 {
        pcm.push_offline_f32(samples)
      } else {
        pcm.push_offline_f32(samples, frame_count~)
      }
    (None, None) => -1
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn start(
  self,
) {
  if self.closed {
    raise @WebAudio.AudioError::InvalidState("AppleAudioInputStream is closed")
  }
  if self.ring is Some(ring) {
    ring.start()
  }
  if self.pcm is Some(pcm) {
    pcm.start() catch {
      err => raise apple_status_to_audio_error("PcmInputStream::start", err)
    }
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn suspend(
  self,
) {
  if self.closed {
    raise @WebAudio.AudioError::InvalidState("AppleAudioInputStream is closed")
  }
  if self.ring is Some(ring) {
    ring.suspend()
  }
  if self.pcm is Some(pcm) {
    pcm.suspend() catch {
      err => raise apple_status_to_audio_error("PcmInputStream::suspend", err)
    }
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn resume_(
  self,
) {
  if self.closed {
    raise @WebAudio.AudioError::InvalidState("AppleAudioInputStream is closed")
  }
  match self.pcm {
    Some(pcm) if pcm.state() == @AudioToolbox.PcmOutputState::Suspended =>
      pcm.resume_() catch {
        err => raise apple_status_to_audio_error("PcmInputStream::resume", err)
      }
    _ => @WebAudio.AudioInputStreamHandle::start(self)
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn close(
  self,
) {
  if self.closed {
    return
  }
  self.closed = true
  if self.pcm is Some(pcm) {
    pcm.close()
  }
  if self.ring is Some(ring) {
    ring.close()
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn pull_f32_samples(
  self,
  out,
  max_frames,
) {
  match (self.ring, self.pcm) {
    (Some(ring), _) => ring.pull_f32_samples(out, max_frames)
    (None, Some(pcm)) =>
      if self.closed {
        0
      } else {
        pcm.pull_f32_samples(out, max_frames~)
      }
    (None, None) => 0
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn available_read_frames(
  self,
) {
  match (self.ring, self.pcm) {
    (Some(ring), _) => ring.available_read_frames()
    (None, Some(pcm)) => if self.closed { 0 } else { pcm.available_frames() }
    (None, None) => 0
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn sample_rate(
  self,
) {
  match (self.ring, self.pcm) {
    (Some(ring), _) => ring.sample_rate()
    (None, Some(pcm)) => pcm.sample_rate()
    (None, None) => 0.0
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AppleAudioInputStream with fn channels(
  self,
) {
  match (self.ring, self.pcm) {
    (Some(ring), _) => ring.channels()
    (None, Some(pcm)) => pcm.channels()
    (None, None) => 0
  }
}

///|
/// Apple `AudioInputDriver` opening live `AVAudioEngine` or offline loopback capture streams.
pub struct AppleAudioInputDriver {
  priv offline : Bool
  priv mut last : AppleAudioInputStream?
}

///|
/// Create an `AppleAudioInputDriver`.
pub fn AppleAudioInputDriver::new(
  offline~ : Bool = false,
) -> AppleAudioInputDriver {
  { offline, last: None, }
}

///|
/// Return the most recently opened `AppleAudioInputStream`, if any.
pub fn AppleAudioInputDriver::last_stream(
  self : AppleAudioInputDriver,
) -> AppleAudioInputStream? {
  self.last
}

///|
pub impl @WebAudio.AudioInputDriver for AppleAudioInputDriver with fn is_input_supported(
  _self,
) {
  true
}

///|
pub impl @WebAudio.AudioInputDriver for AppleAudioInputDriver with fn input_backend_name(
  self,
) {
  if self.offline {
    "avfoundation-offline"
  } else {
    "avfoundation"
  }
}

///|
pub impl @WebAudio.AudioInputDriver for AppleAudioInputDriver with fn open_input_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let s = if self.offline {
    AppleAudioInputStream::open_offline(sample_rate~, channels~)
  } else {
    AppleAudioInputStream::open(sample_rate~, channels~)
  }
  self.last = Some(s)
  s
}

///|
pub extend AppleAudioInputDriver with @WebAudio.AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}

///|
/// Apple W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with
/// `AppleAudioDriver`, `AppleAudioCodec`, and `AppleAudioInputDriver`.
pub struct AppleAudioBackend {
  priv driver : AppleAudioDriver
  priv codec : AppleAudioCodec
  priv input_driver : AppleAudioInputDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create an `AppleAudioBackend` (pass `offline=true` for deterministic non-hardware ring rendering).
pub fn AppleAudioBackend::new(
  offline~ : Bool = false,
  allow_offline_fallback~ : Bool = false,
) -> AppleAudioBackend {
  let driver = AppleAudioDriver::new(offline~, allow_offline_fallback~)
  let codec = AppleAudioCodec::new()
  let input_driver = AppleAudioInputDriver::new(offline~)
  let inner = @WebAudio.SoftwareAudioBackend::new(driver, codec~, input_driver~)
  { driver, codec, input_driver, inner, }
}

///|
/// Return the underlying `AppleAudioCodec`.
pub fn AppleAudioBackend::codec(self : AppleAudioBackend) -> AppleAudioCodec {
  self.codec
}

///|
/// Return the underlying `AppleAudioInputDriver`.
pub fn AppleAudioBackend::input_driver(
  self : AppleAudioBackend,
) -> AppleAudioInputDriver {
  self.input_driver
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
  @WebAudio.AudioContext::new(
    sample_rate~,
    channels~,
    driver~,
    codec=AppleAudioCodec::new(),
    input_driver=AppleAudioInputDriver::new(offline~),
  )
}
