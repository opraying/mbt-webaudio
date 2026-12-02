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
pub impl @WebAudio.AudioOutputStreamHandle for AndroidAudioStream with fn buffered_frames(
  self,
) {
  self.buffered_frames()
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
  priv mut last : AndroidAudioStream?
}

///|
/// Create an `AndroidAudioDriver`.
pub fn AndroidAudioDriver::new(
  low_latency~ : Bool = true,
) -> AndroidAudioDriver {
  { low_latency, last: None, }
}

///|
/// Return the most recently opened `AndroidAudioStream`, if any.
pub fn AndroidAudioDriver::last_stream(
  self : AndroidAudioDriver,
) -> AndroidAudioStream? {
  self.last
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
  self.last = Some(stream)
  stream
}

///|
/// Android multi-format audio codec driver decoding WAV natively and
/// MP3/AAC/M4A/FLAC/OGG/Opus via `MediaExtractor` + `MediaCodec` on Android JVM.
pub struct AndroidAudioCodec {}

///|
/// Create an `AndroidAudioCodec`.
pub fn AndroidAudioCodec::new() -> AndroidAudioCodec {
  AndroidAudioCodec::{ }
}

///|
pub impl @WebAudio.AudioCodecDriver for AndroidAudioCodec with fn codec_backend_name(
  _self,
) {
  "android-mediacodec"
}

///|
pub impl @WebAudio.AudioCodecDriver for AndroidAudioCodec with fn decode_audio_bytes(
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
  if !is_supported() {
    raise @WebAudio.AudioError::NotSupported(
      "Android MediaCodec decoding requires Android JVM runtime",
    )
  }
  let ext = if fmt_tag == "unknown" { ".dat" } else { ".\{fmt_tag}" }
  let tmp_file = @JavaIo.File::create_temp_file("mbt-webaudio-", Some(ext)) catch {
    err => raise android_jni_to_audio_error("create_temp_file", err)
  }
  defer ignore(tmp_file.delete())
  let jbytes = @JniRuntime.JByteArray::of_bytes(data) catch {
    err => raise android_jni_to_audio_error("JByteArray::of_bytes", err)
  }
  let fos = @JavaIo.FileOutputStream::new(tmp_file) catch {
    err => raise android_jni_to_audio_error("FileOutputStream::new", err)
  }
  fos.write(jbytes) catch {
    err => {
      fos.close() catch {
        _ => ()
      }
      raise android_jni_to_audio_error("FileOutputStream::write", err)
    }
  }
  fos.close() catch {
    err => raise android_jni_to_audio_error("FileOutputStream::close", err)
  }

  let extractor = @AndroidMedia.MediaExtractor::new()
  defer extractor.release()
  extractor.set_data_source_string(tmp_file.absolute_path()) catch {
    err =>
      raise android_jni_to_audio_error("MediaExtractor::setDataSource", err)
  }
  let track_count = extractor.track_count()
  let mut selected_fmt : @AndroidMedia.MediaFormat? = None
  let mut selected_mime = ""
  for i = 0; i < track_count; i = i + 1 {
    let tf = extractor.get_track_format(i)
    match tf.get_string("mime") {
      Some(m) if m.has_prefix("audio/") => {
        extractor.select_track(i)
        selected_fmt = Some(tf)
        selected_mime = m
        break
      }
      _ => ()
    }
  }
  let track_fmt = match selected_fmt {
    Some(f) => f
    None =>
      raise @WebAudio.AudioError::EncodingError(
        "MediaExtractor found no audio track",
      )
  }
  let mut dec_sr = if track_fmt.contains_key("sample-rate") {
    track_fmt.get_integer("sample-rate")
  } else {
    0
  }
  let mut dec_ch = if track_fmt.contains_key("channel-count") {
    track_fmt.get_integer("channel-count")
  } else {
    0
  }
  let mut pcm_enc = if track_fmt.contains_key(
      @AndroidMedia.MediaFormat_KEY_PCM_ENCODING,
    ) {
    track_fmt.get_integer(@AndroidMedia.MediaFormat_KEY_PCM_ENCODING)
  } else {
    2 // AudioFormat.ENCODING_PCM_16BIT
  }
  let codec = @AndroidMedia.MediaCodec::create_decoder_by_type(selected_mime) catch {
    err =>
      raise @WebAudio.AudioError::EncodingError(
        "MediaCodec createDecoderByType failed: \{err}",
      )
  }
  let mut started = false
  defer {
    if started {
      codec.stop()
      ignore(@JniRuntime.check_jni() catch { _ => () })
    }
    codec.release()
    ignore(@JniRuntime.check_jni() catch { _ => () })
  }
  codec.configure(
    Some(track_fmt),
    (None : @AndroidView.Surface?),
    (None : @AndroidMedia.MediaCrypto?),
    0,
  )
  @JniRuntime.check_jni() catch {
    err =>
      raise @WebAudio.AudioError::EncodingError(
        "MediaCodec configure failed: \{err}",
      )
  }
  codec.start()
  @JniRuntime.check_jni() catch {
    err =>
      raise @WebAudio.AudioError::EncodingError(
        "MediaCodec start failed: \{err}",
      )
  }
  started = true

  let info = @AndroidMedia.MediaCodec_BufferInfo::new()
  let pcm : Array[Float] = []
  let mut jbyte_scratch : @JniRuntime.JByteArray? = None
  let mut input_eos = false
  let mut output_eos = false
  let mut idle_iters = 0
  while !output_eos && idle_iters < 2000 {
    if !input_eos {
      let in_idx = codec.dequeue_input_buffer(10000L)
      if in_idx >= 0 {
        match codec.get_input_buffer(in_idx) {
          Some(in_buf) => {
            let sample_size = extractor.read_sample_data(in_buf, 0)
            if sample_size < 0 {
              codec.queue_input_buffer(
                in_idx,
                0,
                0,
                0L,
                @AndroidMedia.MediaCodec_BUFFER_FLAG_END_OF_STREAM,
              )
              input_eos = true
            } else {
              let pts = extractor.sample_time()
              codec.queue_input_buffer(in_idx, 0, sample_size, pts, 0)
              ignore(extractor.advance())
            }
          }
          None => ()
        }
      }
    }
    let out_idx = codec.dequeue_output_buffer(info, 10000L)
    if out_idx >= 0 {
      idle_iters = 0
      let sz = info.get_size()
      let off = info.get_offset()
      if sz > 0 {
        match codec.get_output_buffer(out_idx) {
          Some(out_buf) => {
            let jtmp_opt = match jbyte_scratch {
              Some(b) if b.length() >= sz => Some(b)
              _ =>
                match @JniRuntime.JByteArray::make(sz) {
                  Some(b) => {
                    jbyte_scratch = Some(b)
                    Some(b)
                  }
                  None => None
                }
            }
            if jtmp_opt is Some(jtmp) {
              ignore(out_buf.position_int(off))
              ignore(out_buf.get_array_byte_int_int(jtmp, 0, sz))
              let chunk = jtmp.clamped_view(start=0, end=sz)
              if pcm_enc == @AndroidMedia.AudioFormat_ENCODING_PCM_FLOAT {
                let samples = chunk.length() / 4
                for k = 0; k < samples; k = k + 1 {
                  let base = k * 4
                  let bits = chunk[base].to_uint() |
                    (chunk[base + 1].to_uint() << 8) |
                    (chunk[base + 2].to_uint() << 16) |
                    (chunk[base + 3].to_uint() << 24)
                  pcm.push(Float::reinterpret_from_uint(bits))
                }
              } else {
                let samples = chunk.length() / 2
                for k = 0; k < samples; k = k + 1 {
                  let base = k * 2
                  let b0 = chunk[base].to_int()
                  let b1 = chunk[base + 1].to_int()
                  let u = b0 | (b1 << 8)
                  let s = if u >= 32768 { u - 65536 } else { u }
                  pcm.push(Float::from_double(s.to_double() / 32768.0))
                }
              }
            }
          }
          None => ()
        }
      }
      codec.release_output_buffer(out_idx, false)
      if (info.get_flags() & @AndroidMedia.MediaCodec_BUFFER_FLAG_END_OF_STREAM) !=
        0 {
        output_eos = true
      }
    } else if out_idx == @AndroidMedia.MediaCodec_INFO_OUTPUT_FORMAT_CHANGED {
      let ofmt = codec.output_format()
      if ofmt.contains_key("sample-rate") {
        let sr2 = ofmt.get_integer("sample-rate")
        if sr2 > 0 {
          dec_sr = sr2
        }
      }
      if ofmt.contains_key("channel-count") {
        let ch2 = ofmt.get_integer("channel-count")
        if ch2 > 0 {
          dec_ch = ch2
        }
      }
      if ofmt.contains_key(@AndroidMedia.MediaFormat_KEY_PCM_ENCODING) {
        pcm_enc = ofmt.get_integer(@AndroidMedia.MediaFormat_KEY_PCM_ENCODING)
      }
    } else {
      idle_iters += 1
    }
  }
  if dec_sr <= 0 || dec_ch <= 0 || pcm.is_empty() {
    raise @WebAudio.AudioError::EncodingError(
      "MediaCodec decoded empty audio stream",
    )
  }
  let arr = FixedArray::makei(pcm.length(), fn(i) { pcm[i] })
  @WebAudio.AudioBuffer::from_interleaved_f32(
    arr[:],
    number_of_channels=dec_ch,
    sample_rate=dec_sr.to_double(),
  )
}

///|
pub extend AndroidAudioCodec with @WebAudio.AudioCodecDriver::{
  codec_backend_name,
  decode_audio_bytes,
}

///|
/// Android `AudioRecord` microphone capture stream (with deterministic offline
/// loopback mode for host tests off Android JVM).
pub struct AndroidAudioInputStream {
  priv recorder : @AndroidMedia.AudioRecord?
  priv loopback : @WebAudio.LoopbackAudioInputStream?
  priv sample_rate_hz : Double
  priv channel_count : Int32
  priv mut jscratch : @JniRuntime.JFloatArray?
  priv mut running : Bool
  priv mut closed : Bool
}

///|
/// Open a live Android `AudioRecord` float32 capture stream.
pub fn AndroidAudioInputStream::open(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
) -> AndroidAudioInputStream raise @WebAudio.AudioError {
  if !is_supported() {
    raise @WebAudio.AudioError::NotSupported(
      "WebAudioAndroid microphone input requires Android JVM runtime",
    )
  }
  let sr = if sample_rate < 8000.0 { 48000 } else { sample_rate.to_int() }
  let ch = if channels >= 2 { 2 } else { 1 }
  let ch_cfg = if ch == 2 {
    @AndroidMedia.AudioFormat_CHANNEL_IN_STEREO
  } else {
    @AndroidMedia.AudioFormat_CHANNEL_IN_MONO
  }
  let min_bytes = @AndroidMedia.AudioRecord::get_min_buffer_size(
    sr,
    ch_cfg,
    @AndroidMedia.AudioFormat_ENCODING_PCM_FLOAT,
  )
  let buf_bytes = if min_bytes > 0 { min_bytes * 2 } else { sr * ch * 4 / 10 }
  let recorder = @AndroidMedia.AudioRecord::new(
    @AndroidMedia.MediaRecorder_AudioSource_MIC,
    sr,
    ch_cfg,
    @AndroidMedia.AudioFormat_ENCODING_PCM_FLOAT,
    buf_bytes,
  )
  @JniRuntime.check_jni() catch {
    err =>
      raise @WebAudio.AudioError::InvalidState(
        "AudioRecord::new failed: \{err}",
      )
  }
  if recorder.state() != @AndroidMedia.AudioRecord_STATE_INITIALIZED {
    recorder.release()
    raise @WebAudio.AudioError::NotSupported(
      "AudioRecord failed to initialize (check RECORD_AUDIO permission)",
    )
  }
  {
    recorder: Some(recorder),
    loopback: None,
    sample_rate_hz: sr.to_double(),
    channel_count: ch,
    jscratch: None,
    running: false,
    closed: false,
  }
}

///|
/// Open a deterministic offline `AndroidAudioInputStream` backed by a loopback ring.
pub fn AndroidAudioInputStream::open_offline(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
) -> AndroidAudioInputStream {
  let lb = @WebAudio.LoopbackAudioInputStream::new(sample_rate~, channels~)
  {
    recorder: None,
    loopback: Some(lb),
    sample_rate_hz: sample_rate,
    channel_count: channels,
    jscratch: None,
    running: false,
    closed: false,
  }
}

///|
/// Inject interleaved float32 samples into an offline `AndroidAudioInputStream`.
pub fn AndroidAudioInputStream::inject_offline_samples(
  self : AndroidAudioInputStream,
  samples : FixedArray[Float],
  frame_count~ : Int32 = -1,
) -> Int32 {
  match self.loopback {
    Some(lb) => lb.inject_samples(samples, frame_count~)
    None => 0
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn start(
  self,
) {
  if self.closed {
    raise @WebAudio.AudioError::InvalidState(
      "AndroidAudioInputStream is closed",
    )
  }
  self.running = true
  match (self.recorder, self.loopback) {
    (Some(r), _) => r.start_recording()
    (_, Some(lb)) => lb.start()
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn suspend(
  self,
) {
  if self.closed {
    raise @WebAudio.AudioError::InvalidState(
      "AndroidAudioInputStream is closed",
    )
  }
  self.running = false
  match (self.recorder, self.loopback) {
    (Some(r), _) => r.stop()
    (_, Some(lb)) => lb.suspend()
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn resume_(
  self,
) {
  @WebAudio.AudioInputStreamHandle::start(self)
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn close(
  self,
) {
  if self.closed {
    return
  }
  let was_running = self.running
  self.closed = true
  self.running = false
  match (self.recorder, self.loopback) {
    (Some(r), _) => {
      if was_running {
        r.stop()
      }
      r.release()
    }
    (_, Some(lb)) => lb.close()
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn pull_f32_samples(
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
  match (self.recorder, self.loopback) {
    (_, Some(lb)) => lb.pull_f32_samples(out, max_frames)
    (Some(r), _) => {
      let ch = self.channel_count
      if ch <= 0 {
        return 0
      }
      let max_f = out.length() / ch
      let f = if max_frames < max_f { max_frames } else { max_f }
      let cap = f * ch
      if cap <= 0 {
        return 0
      }
      let jbuf = match self.jscratch {
        Some(b) if b.length() >= cap => b
        _ =>
          match @JniRuntime.JFloatArray::make(cap) {
            Some(b) => {
              self.jscratch = Some(b)
              b
            }
            None => return 0
          }
      }
      let got_samples = r.read_array_float_int_int_int(
        jbuf,
        0,
        cap,
        @AndroidMedia.AudioRecord_READ_NON_BLOCKING,
      )
      if got_samples == -6 || got_samples == -3 {
        return -1
      }
      if got_samples <= 0 {
        return 0
      }
      let arr = jbuf.to_array()
      let copy_n = if got_samples < out.length() {
        got_samples
      } else {
        out.length()
      }
      for i = 0; i < copy_n; i = i + 1 {
        out[i] = arr[i]
      }
      copy_n / ch
    }
    _ => 0
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn available_read_frames(
  self,
) {
  match self.loopback {
    Some(lb) => lb.available_read_frames()
    None => 0
  }
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn sample_rate(
  self,
) {
  self.sample_rate_hz
}

///|
pub impl @WebAudio.AudioInputStreamHandle for AndroidAudioInputStream with fn channels(
  self,
) {
  self.channel_count
}

///|
/// Android `AudioInputDriver` creating live `AudioRecord` or offline loopback capture streams.
pub struct AndroidAudioInputDriver {
  priv offline : Bool
  priv mut last : AndroidAudioInputStream?
}

///|
/// Create an `AndroidAudioInputDriver`.
pub fn AndroidAudioInputDriver::new(
  offline~ : Bool = false,
) -> AndroidAudioInputDriver {
  { offline, last: None, }
}

///|
/// Return the most recently opened `AndroidAudioInputStream`, if any.
pub fn AndroidAudioInputDriver::last_stream(
  self : AndroidAudioInputDriver,
) -> AndroidAudioInputStream? {
  self.last
}

///|
pub impl @WebAudio.AudioInputDriver for AndroidAudioInputDriver with fn is_input_supported(
  self,
) {
  self.offline || is_supported()
}

///|
pub impl @WebAudio.AudioInputDriver for AndroidAudioInputDriver with fn input_backend_name(
  self,
) {
  if self.offline {
    "audiorecord-offline"
  } else {
    "audiorecord"
  }
}

///|
pub impl @WebAudio.AudioInputDriver for AndroidAudioInputDriver with fn open_input_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let s = if self.offline {
    AndroidAudioInputStream::open_offline(sample_rate~, channels~)
  } else {
    AndroidAudioInputStream::open(sample_rate~, channels~)
  }
  self.last = Some(s)
  s
}

///|
pub extend AndroidAudioInputDriver with @WebAudio.AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}

///|
/// Android W3C Web Audio backend pairing `@WebAudio.SoftwareAudioBackend` with
/// `AndroidAudioDriver`, `AndroidAudioCodec`, and `AndroidAudioInputDriver`.
pub struct AndroidAudioBackend {
  priv driver : AndroidAudioDriver
  priv codec : AndroidAudioCodec
  priv input_driver : AndroidAudioInputDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create an `AndroidAudioBackend`.
pub fn AndroidAudioBackend::new(
  low_latency~ : Bool = true,
) -> AndroidAudioBackend {
  let driver = AndroidAudioDriver::new(low_latency~)
  let codec = AndroidAudioCodec::new()
  let input_driver = AndroidAudioInputDriver::new()
  let inner = @WebAudio.SoftwareAudioBackend::new(driver, codec~, input_driver~)
  { driver, codec, input_driver, inner, }
}

///|
/// Return the underlying `AndroidAudioCodec`.
pub fn AndroidAudioBackend::codec(
  self : AndroidAudioBackend,
) -> AndroidAudioCodec {
  self.codec
}

///|
/// Return the underlying `AndroidAudioInputDriver`.
pub fn AndroidAudioBackend::input_driver(
  self : AndroidAudioBackend,
) -> AndroidAudioInputDriver {
  self.input_driver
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
  @WebAudio.AudioContext::new(
    sample_rate~,
    channels~,
    driver~,
    codec=AndroidAudioCodec::new(),
    input_driver=AndroidAudioInputDriver::new(),
  )
}
