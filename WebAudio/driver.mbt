///|
/// - **Overlay**: raii-async
///
/// Cross-OS PCM output driver traits (`AudioOutputDriver` /
/// `AudioOutputStreamHandle`), headless `NullAudioOutputDriver` &
/// `CaptureAudioOutputDriver`, and `SoftwareAudioBackend` implementing
/// `AudioBackend` over `AudioGraph` + `&AudioOutputDriver`.

///|
/// Active hardware or software float32 interleaved PCM output stream.
pub(open) trait AudioOutputStreamHandle {
  /// Start hardware or software playback.
  fn start(Self) -> Unit raise AudioError
  /// Suspend playback without releasing the stream.
  fn suspend(Self) -> Unit raise AudioError
  /// Resume playback after suspension.
  fn resume_(Self) -> Unit raise AudioError
  /// Permanently close the output stream and release OS resources.
  fn close(Self) -> Unit
  /// Push interleaved little-endian float32 PCM bytes and return accepted frames.
  fn push_f32_bytes(Self, pcm_le : BytesView) -> Int32
  /// Push `frame_count` interleaved float32 frames directly from `samples` without byte encoding.
  fn push_f32_samples(Self, samples : FixedArray[Float], frame_count : Int32) -> Int32
  /// Return the number of sample frames that can currently be pushed without blocking.
  fn available_write_frames(Self) -> Int32
  /// Return the number of sample frames currently queued in the output buffer awaiting playback.
  fn buffered_frames(Self) -> Int32
  /// Return hardware/stream playback clock time in seconds.
  fn current_time_seconds(Self) -> Double
  /// Return estimated output latency in seconds.
  fn output_latency_seconds(Self) -> Double
}

///|
/// Platform audio output stream factory injected into `SoftwareAudioBackend` or `AudioHost`.
pub(open) trait AudioOutputDriver {
  /// Return `true` if real output streams can be opened on this host.
  fn is_supported(Self) -> Bool
  /// Human-readable backend name (e.g. `"coreaudio"`, `"pulseaudio"`, `"wasapi"`, `"aaudio"`, `"capture"`, `"null"`).
  fn backend_name(Self) -> String
  /// Open a float32 interleaved PCM output stream.
  fn open_stream(
    Self,
    sample_rate : Double,
    channels : Int32,
    frames_per_buffer : Int32,
  ) -> &AudioOutputStreamHandle raise AudioError
}

///|
/// Silent no-op `AudioOutputStreamHandle` for headless environments without hardware output.
pub struct NullAudioOutputStream {
  priv sample_rate : Double
  priv channels : Int32
  priv mut frames_written : Int32
  priv mut closed : Bool
}

///|
/// Create a `NullAudioOutputStream`.
pub fn NullAudioOutputStream::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> NullAudioOutputStream {
  { sample_rate, channels, frames_written: 0, closed: false, }
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn start(_self) {
  ()
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn suspend(
  _self,
) {
  ()
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn resume_(
  _self,
) {
  ()
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn close(self) {
  self.closed = true
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  if self.closed || self.channels <= 0 {
    return 0
  }
  let frame_bytes = self.channels * 4
  if frame_bytes <= 0 {
    return 0
  }
  let frames = pcm_le.length() / frame_bytes
  self.frames_written += frames
  frames
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if self.closed || self.channels <= 0 || frame_count <= 0 {
    return 0
  }
  let max_frames = samples.length() / self.channels
  let frames = if frame_count < max_frames { frame_count } else { max_frames }
  if frames <= 0 {
    return 0
  }
  self.frames_written += frames
  frames
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn available_write_frames(
  _self,
) {
  0
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn buffered_frames(
  _self,
) {
  0
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn current_time_seconds(
  self,
) {
  if self.sample_rate <= 0.0 {
    0.0
  } else {
    self.frames_written.to_double() / self.sample_rate
  }
}

///|
pub impl AudioOutputStreamHandle for NullAudioOutputStream with fn output_latency_seconds(
  _self,
) {
  0.0
}

///|
/// Headless no-op `AudioOutputDriver` (`is_supported() == false`).
pub struct NullAudioOutputDriver {}

///|
/// Create a `NullAudioOutputDriver`.
pub fn NullAudioOutputDriver::new() -> NullAudioOutputDriver {
  NullAudioOutputDriver::{ }
}

///|
pub impl AudioOutputDriver for NullAudioOutputDriver with fn is_supported(_self) {
  false
}

///|
pub impl AudioOutputDriver for NullAudioOutputDriver with fn backend_name(_self) {
  "null"
}

///|
pub impl AudioOutputDriver for NullAudioOutputDriver with fn open_stream(
  _self,
  _sample_rate,
  _channels,
  _frames_per_buffer,
) {
  raise NotSupported("null audio output driver")
}

///|
/// In-memory PCM capture stream that records every pushed float32 sample for deterministic testing.
pub struct CaptureAudioOutputStream {
  priv sample_rate : Double
  priv channels : Int32
  priv captured : Array[Float]
  priv mut frames_written : Int32
  priv mut running : Bool
  priv mut closed : Bool
}

///|
/// Create a `CaptureAudioOutputStream`.
pub fn CaptureAudioOutputStream::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> CaptureAudioOutputStream {
  {
    sample_rate,
    channels,
    captured: [],
    frames_written: 0,
    running: false,
    closed: false,
  }
}

///|
/// Return a snapshot of all captured interleaved float32 samples.
pub fn CaptureAudioOutputStream::captured_samples(
  self : CaptureAudioOutputStream,
) -> FixedArray[Float] {
  FixedArray::makei(self.captured.length(), fn(i) { self.captured[i] })
}

///|
/// Return total sample frames captured so far.
pub fn CaptureAudioOutputStream::captured_frames(
  self : CaptureAudioOutputStream,
) -> Int32 {
  self.frames_written
}

///|
/// Whether the capture stream is currently running.
pub fn CaptureAudioOutputStream::is_running(
  self : CaptureAudioOutputStream,
) -> Bool {
  self.running
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn start(
  self,
) {
  if self.closed {
    raise InvalidState("CaptureAudioOutputStream is closed")
  }
  self.running = true
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn suspend(
  self,
) {
  if self.closed {
    raise InvalidState("CaptureAudioOutputStream is closed")
  }
  self.running = false
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn resume_(
  self,
) {
  if self.closed {
    raise InvalidState("CaptureAudioOutputStream is closed")
  }
  self.running = true
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn close(
  self,
) {
  self.running = false
  self.closed = true
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  if self.closed || self.channels <= 0 {
    return 0
  }
  let frame_bytes = self.channels * 4
  let frames = pcm_le.length() / frame_bytes
  let samples = frames * self.channels
  for i = 0; i < samples; i = i + 1 {
    let off = i * 4
    let bits = pcm_le[off].to_uint() |
      (pcm_le[off + 1].to_uint() << 8) |
      (pcm_le[off + 2].to_uint() << 16) |
      (pcm_le[off + 3].to_uint() << 24)
    self.captured.push(Float::reinterpret_from_uint(bits))
  }
  self.frames_written += frames
  frames
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if self.closed || self.channels <= 0 || frame_count <= 0 {
    return 0
  }
  let max_frames = samples.length() / self.channels
  let frames = if frame_count < max_frames { frame_count } else { max_frames }
  if frames <= 0 {
    return 0
  }
  let total_samples = frames * self.channels
  for i = 0; i < total_samples; i = i + 1 {
    self.captured.push(samples[i])
  }
  self.frames_written += frames
  frames
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn available_write_frames(
  self,
) {
  if self.closed {
    0
  } else {
    4096
  }
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn buffered_frames(
  _self,
) {
  0
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn current_time_seconds(
  self,
) {
  if self.sample_rate <= 0.0 {
    0.0
  } else {
    self.frames_written.to_double() / self.sample_rate
  }
}

///|
pub impl AudioOutputStreamHandle for CaptureAudioOutputStream with fn output_latency_seconds(
  self,
) {
  if self.sample_rate <= 0.0 {
    0.0
  } else {
    RENDER_QUANTUM_FRAMES.to_double() / self.sample_rate
  }
}

///|
/// Headless `AudioOutputDriver` that records all pushed live audio frames in memory.
pub struct CaptureAudioOutputDriver {
  priv streams : Array[CaptureAudioOutputStream]
}

///|
/// Create a `CaptureAudioOutputDriver`.
pub fn CaptureAudioOutputDriver::new() -> CaptureAudioOutputDriver {
  { streams: [], }
}

///|
/// Return the most recently opened `CaptureAudioOutputStream`, if any.
pub fn CaptureAudioOutputDriver::last_stream(
  self : CaptureAudioOutputDriver,
) -> CaptureAudioOutputStream? {
  if self.streams.is_empty() {
    None
  } else {
    Some(self.streams[self.streams.length() - 1])
  }
}

///|
pub impl AudioOutputDriver for CaptureAudioOutputDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl AudioOutputDriver for CaptureAudioOutputDriver with fn backend_name(
  _self,
) {
  "capture"
}

///|
pub impl AudioOutputDriver for CaptureAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  let s = CaptureAudioOutputStream::new(sample_rate~, channels~)
  self.streams.push(s)
  s
}

// ============================================================================
// SoftwareAudioBackend (Pure-MoonBit AudioBackend over AudioGraph + Driver)
// ============================================================================

///|
priv struct AdaptiveWatermark {
  mut base_target_frames : Int32
  mut max_target_frames : Int32
  mut dyn_target_frames : Int32
  mut prev_buffered : Int32
  mut has_prev : Bool
}

///|
fn watermark_max_frames_for(sample_rate : Double) -> Int32 {
  let sr = if is_finite_d(sample_rate) && sample_rate > 0.0 {
    sample_rate
  } else {
    48000.0
  }
  let raw = (sr * 0.500).round().to_int()
  if raw < RENDER_QUANTUM_FRAMES * 4 {
    RENDER_QUANTUM_FRAMES * 4
  } else if raw > 192000 {
    192000
  } else {
    raw
  }
}

///|
fn AdaptiveWatermark::new(
  sample_rate : Double,
  target_sec : Double,
) -> AdaptiveWatermark {
  let base = watermark_frames_for(sample_rate, target_sec)
  let max_f = watermark_max_frames_for(sample_rate)
  {
    base_target_frames: base,
    max_target_frames: if max_f > base {
      max_f
    } else {
      base
    },
    dyn_target_frames: base,
    prev_buffered: 0,
    has_prev: false,
  }
}

///|
fn watermark_frames_for(sample_rate : Double, target_sec : Double) -> Int32 {
  let sr = if is_finite_d(sample_rate) && sample_rate > 0.0 {
    sample_rate
  } else {
    48000.0
  }
  let sec = clamp_d(
    if is_finite_d(target_sec) {
      target_sec
    } else {
      0.040
    },
    0.010,
    0.500,
  )
  let max_f = watermark_max_frames_for(sr)
  let raw = (sr * sec).round().to_int()
  if raw < RENDER_QUANTUM_FRAMES * 2 {
    RENDER_QUANTUM_FRAMES * 2
  } else if raw > max_f {
    max_f
  } else {
    raw
  }
}

///|
fn AdaptiveWatermark::set_target_seconds(
  self : AdaptiveWatermark,
  sample_rate : Double,
  target_sec : Double,
) -> Unit {
  let base = watermark_frames_for(sample_rate, target_sec)
  let max_f = watermark_max_frames_for(sample_rate)
  self.base_target_frames = base
  self.max_target_frames = if max_f > base { max_f } else { base }
  self.dyn_target_frames = base
}

///|
fn AdaptiveWatermark::reset(self : AdaptiveWatermark) -> Unit {
  self.has_prev = false
  self.prev_buffered = 0
  self.dyn_target_frames = self.base_target_frames
}

///|
fn AdaptiveWatermark::compute_quanta(
  self : AdaptiveWatermark,
  cur_buffered : Int32,
  avail_write : Int32,
  max_quanta : Int32,
) -> Int32 {
  if max_quanta <= 0 || avail_write < RENDER_QUANTUM_FRAMES {
    return 0
  }
  let cur = if cur_buffered < 0 { 0 } else { cur_buffered }
  if self.has_prev {
    let drained = if self.prev_buffered > cur {
      self.prev_buffered - cur
    } else {
      0
    }
    let spike_threshold = self.base_target_frames / 2
    if drained > spike_threshold ||
      (cur <= RENDER_QUANTUM_FRAMES * 2 && drained > 0) {
      let capped_drained = if drained > self.max_target_frames {
        self.max_target_frames
      } else {
        drained
      }
      let mut expanded = capped_drained * 2 + 512
      if expanded > self.max_target_frames {
        expanded = self.max_target_frames
      }
      if expanded > self.dyn_target_frames {
        self.dyn_target_frames = expanded
      }
    } else if self.dyn_target_frames > self.base_target_frames {
      let decayed = self.dyn_target_frames - 64
      self.dyn_target_frames = if decayed < self.base_target_frames {
        self.base_target_frames
      } else {
        decayed
      }
    }
  }
  let deficit = self.dyn_target_frames - cur
  if deficit <= 0 {
    self.prev_buffered = cur
    self.has_prev = true
    return 0
  }
  let want_quanta = (deficit + RENDER_QUANTUM_FRAMES - 1) /
    RENDER_QUANTUM_FRAMES
  let cap_quanta = avail_write / RENDER_QUANTUM_FRAMES
  let mut q = if want_quanta < max_quanta { want_quanta } else { max_quanta }
  if q > cap_quanta {
    q = cap_quanta
  }
  q
}

///|
fn AdaptiveWatermark::record_pushed(
  self : AdaptiveWatermark,
  cur_buffered : Int32,
  pushed_frames : Int32,
  post_buffered : Int32,
) -> Unit {
  let cur = if cur_buffered < 0 { 0 } else { cur_buffered }
  let post = if post_buffered < 0 { 0 } else { post_buffered }
  if pushed_frames > 0 && cur == 0 && post == 0 {
    // Stateless stream (e.g. Null/Capture): buffered_frames() always returns 0.
    // Do not arm drain tracking or expand dynamic watermark.
    self.has_prev = false
    self.prev_buffered = 0
    self.dyn_target_frames = self.base_target_frames
    return
  }
  self.prev_buffered = if post > 0 { post } else { cur + pushed_frames }
  self.has_prev = true
}

///|
priv struct SoftwareCtxSlot {
  graph : AudioGraph
  offline_length : Int32
  stream : &AudioOutputStreamHandle?
  mut rendered : Bool
  mut pump_buf : FixedArray[Float]
  watermark : AdaptiveWatermark
  mut watermark_enabled : Bool
}

///|
/// Pure-MoonBit W3C `AudioBackend` executing 128-frame DSP graphs (`AudioGraph`)
/// and pumping live contexts into any `&AudioOutputDriver`, decoding compressed
/// audio via `&AudioCodecDriver`, and capturing microphone input via `&AudioInputDriver`.
pub struct SoftwareAudioBackend {
  priv driver : &AudioOutputDriver
  priv codec : &AudioCodecDriver
  priv input_driver : &AudioInputDriver
  priv contexts : Map[Int32, SoftwareCtxSlot]
  priv mut next_id : Int32
}

///|
/// Create a `SoftwareAudioBackend` backed by `driver` (with optional `codec` and `input_driver`).
pub fn SoftwareAudioBackend::new(
  driver : &AudioOutputDriver,
  codec? : &AudioCodecDriver,
  input_driver? : &AudioInputDriver,
) -> SoftwareAudioBackend {
  let c : &AudioCodecDriver = match codec {
    Some(x) => x
    None => WavAudioCodecDriver::new()
  }
  let inp : &AudioInputDriver = match input_driver {
    Some(x) => x
    None => NullAudioInputDriver::new()
  }
  { driver, codec: c, input_driver: inp, contexts: Map([]), next_id: 1, }
}

///|
/// Create a headless `SoftwareAudioBackend` backed by `CaptureAudioOutputDriver`.
pub fn SoftwareAudioBackend::headless(
  codec? : &AudioCodecDriver,
  input_driver? : &AudioInputDriver,
) -> SoftwareAudioBackend {
  SoftwareAudioBackend::new(
    CaptureAudioOutputDriver::new(),
    codec?,
    input_driver?,
  )
}

///|
/// Return the injected codec driver backend name.
pub fn SoftwareAudioBackend::codec_backend_name(
  self : SoftwareAudioBackend,
) -> String {
  self.codec.codec_backend_name()
}

///|
/// Return the injected input driver backend name.
pub fn SoftwareAudioBackend::input_backend_name(
  self : SoftwareAudioBackend,
) -> String {
  self.input_driver.input_backend_name()
}

///|
/// Open a microphone / audio capture stream via the injected `AudioInputDriver`.
pub fn SoftwareAudioBackend::open_input_stream(
  self : SoftwareAudioBackend,
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 1,
  frames_per_buffer~ : Int32 = 256,
) -> &AudioInputStreamHandle raise AudioError {
  self.input_driver.open_input_stream(sample_rate, channels, frames_per_buffer)
}

///|
fn SoftwareAudioBackend::slot_of(
  self : SoftwareAudioBackend,
  ctx_id : Int32,
) -> SoftwareCtxSlot? {
  self.contexts.get(ctx_id)
}

///|
fn encode_f32_le_bytes(arr : FixedArray[Float]) -> Bytes {
  let count = arr.length()
  if count == 0 {
    return Bytes::make(0, b'\x00')
  }
  let out = FixedArray::make(count * 4, b'\x00')
  for i = 0; i < count; i = i + 1 {
    let bits = arr[i].reinterpret_as_uint()
    let off = i * 4
    out[off] = (bits & 0xFFU).to_byte()
    out[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
    out[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
    out[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
  }
  Bytes::from_array(out[:])
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn backend_name(self) {
  let drv = self.driver.backend_name()
  if drv == "null" || drv == "capture" {
    "software-" + drv
  } else {
    drv
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_live_context(
  self,
  sample_rate,
  channels,
) {
  let graph = AudioGraph::new(sample_rate~, channels~)
  let stream : &AudioOutputStreamHandle? = if self.driver.is_supported() {
    let opened : &AudioOutputStreamHandle? = try {
      let s = self.driver.open_stream(sample_rate, channels, 256)
      s.start()
      Some(s)
    } catch {
      _ => None
    }
    opened
  } else {
    None
  }
  let id = self.next_id
  self.next_id += 1
  self.contexts.set(id, {
    graph,
    offline_length: 0,
    stream,
    rendered: false,
    pump_buf: FixedArray::make(
      RENDER_QUANTUM_FRAMES * channels,
      Float::from_double(0.0),
    ),
    watermark: AdaptiveWatermark::new(sample_rate, 0.040),
    watermark_enabled: false,
  })
  id
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_offline_context(
  self,
  channels,
  length,
  sample_rate,
) {
  if length < 1 {
    raise NotSupported("OfflineAudioContext length must be >= 1")
  }
  let graph = AudioGraph::new(sample_rate~, channels~)
  graph.suspend_ctx()
  let id = self.next_id
  self.next_id += 1
  self.contexts.set(id, {
    graph,
    offline_length: length,
    stream: None,
    rendered: false,
    pump_buf: [],
    watermark: AdaptiveWatermark::new(sample_rate, 0.040),
    watermark_enabled: false,
  })
  id
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn destroy_context(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      if slot.stream is Some(s) {
        s.close()
      }
      slot.graph.close()
      self.contexts.remove(ctx_id)
    }
    None => ()
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_sample_rate(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => s.graph.sample_rate()
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_channels(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => s.graph.channels()
    None => 0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_state(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => s.graph.state()
    None => Closed
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_current_time(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      match s.stream {
        Some(st) => {
          let hw_t = st.current_time_seconds()
          if hw_t > 0.0 {
            hw_t
          } else {
            s.graph.current_time()
          }
        }
        None => s.graph.current_time()
      }
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_base_latency(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => RENDER_QUANTUM_FRAMES.to_double() / s.graph.sample_rate()
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_output_latency(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      match s.stream {
        Some(st) => st.output_latency_seconds()
        None => 0.0
      }
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_destination_id(
  _self,
  _ctx_id,
) {
  0
}

///|
fn SoftwareAudioBackend::pump_slot(
  slot : SoftwareCtxSlot,
  max_quanta : Int32,
  use_watermark : Bool,
) -> Int32 {
  if slot.graph.state() != Running {
    return 0
  }
  let mut total = 0
  let ch = slot.graph.channels()
  let needed = RENDER_QUANTUM_FRAMES * ch
  if slot.pump_buf.length() < needed {
    slot.pump_buf = FixedArray::make(needed, Float::from_double(0.0))
  }
  match slot.stream {
    Some(st) => {
      let cur_buf = st.buffered_frames()
      let limit_quanta = if use_watermark {
        slot.watermark.compute_quanta(
          cur_buf,
          st.available_write_frames(),
          max_quanta,
        )
      } else {
        max_quanta
      }
      let mut q = 0
      while q < limit_quanta &&
            st.available_write_frames() >= RENDER_QUANTUM_FRAMES {
        let rendered = slot.graph.render_quantum_interleaved_f32(slot.pump_buf) catch {
          _ => 0
        }
        if rendered <= 0 {
          break
        }
        let wrote = st.push_f32_samples(slot.pump_buf, rendered)
        if wrote <= 0 {
          break
        }
        total += wrote
        q += 1
      }
      if use_watermark {
        slot.watermark.record_pushed(cur_buf, total, st.buffered_frames())
      }
    }
    None =>
      for _q = 0; _q < max_quanta; _q = _q + 1 {
        match slot.graph.step_quantum() {
          Some(_) => total += RENDER_QUANTUM_FRAMES
          None => break
        }
      }
  }
  total
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_pump(
  self,
  ctx_id,
  max_quanta,
) {
  let slot = match self.slot_of(ctx_id) {
    Some(s) => s
    None => return 0
  }
  SoftwareAudioBackend::pump_slot(slot, max_quanta, slot.watermark_enabled)
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_pump_adaptive(
  self,
  ctx_id,
  max_quanta,
) {
  let slot = match self.slot_of(ctx_id) {
    Some(s) => s
    None => return 0
  }
  SoftwareAudioBackend::pump_slot(slot, max_quanta, true)
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_set_latency_hint(
  self,
  ctx_id,
  hint,
) {
  if self.slot_of(ctx_id) is Some(slot) {
    slot.watermark.set_target_seconds(
      slot.graph.sample_rate(),
      hint.target_latency_seconds(),
    )
    slot.watermark_enabled = true
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_decode_audio_data_sync(
  self,
  ctx_id,
  data,
) {
  let target_sr = match self.slot_of(ctx_id) {
    Some(s) => s.graph.sample_rate()
    None => 48000.0
  }
  let decoded = self.codec.decode_audio_bytes(data)
  decoded.conform_decoded(target_sr)
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_set_state_cb(
  self,
  ctx_id,
  target,
  on_ok,
  on_err,
) {
  let slot = match self.slot_of(ctx_id) {
    Some(s) => s
    None => {
      on_err(InvalidState("unknown AudioContext id \{ctx_id}"))
      return
    }
  }
  try {
    match target {
      Running => {
        slot.watermark.reset()
        slot.graph.resume_ctx()
        if slot.stream is Some(st) {
          st.resume_()
        }
      }
      Suspended => {
        slot.watermark.reset()
        slot.graph.suspend_ctx()
        if slot.stream is Some(st) {
          st.suspend()
        }
      }
      Closed => {
        if slot.graph.state() == Closed {
          raise InvalidState("AudioContext is already closed")
        }
        if slot.stream is Some(st) {
          st.close()
        }
        slot.graph.close()
      }
    }
    on_ok()
  } catch {
    e => on_err(e)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_start_rendering_cb(
  self,
  ctx_id,
  on_ok,
  on_err,
) {
  let slot = match self.slot_of(ctx_id) {
    Some(s) => s
    None => {
      on_err(InvalidState("unknown OfflineAudioContext id \{ctx_id}"))
      return
    }
  }
  if slot.offline_length < 1 {
    on_err(InvalidState("start_rendering requires an OfflineAudioContext"))
    return
  }
  if slot.rendered {
    on_err(
      InvalidState(
        "OfflineAudioContext::start_rendering may only be called once",
      ),
    )
    return
  }
  if slot.graph.state() == Closed {
    on_err(InvalidState("OfflineAudioContext is closed"))
    return
  }
  slot.rendered = true
  try {
    if slot.graph.state() == Suspended {
      slot.graph.resume_ctx()
    }
    let buf = slot.graph.render_offline_buffer(slot.offline_length)
    slot.graph.close()
    on_ok(buf)
  } catch {
    e => on_err(e)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn context_decode_audio_data_cb(
  self,
  ctx_id,
  data,
  on_ok,
  on_err,
) {
  let target_sr = match self.slot_of(ctx_id) {
    Some(s) => s.graph.sample_rate()
    None => 48000.0
  }
  try {
    let decoded = self.codec.decode_audio_bytes(data)
    let resampled = decoded.conform_decoded(target_sr)
    on_ok(resampled)
  } catch {
    e => on_err(e)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_gain(self, ctx_id) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_gain(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_constant_source(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_constant_source(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_oscillator(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_oscillator(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_buffer_source(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_buffer_source(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_biquad_filter(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_biquad_filter(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_iir_filter(
  self,
  ctx_id,
  ff,
  fb,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_iir_filter(s.graph, 0, ff, fb)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_delay(
  self,
  ctx_id,
  max_delay_time,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_delay(s.graph, 0, max_delay_time)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_wave_shaper(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_wave_shaper(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_convolver(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_convolver(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_stereo_panner(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_stereo_panner(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_panner(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_panner(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_dynamics_compressor(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_dynamics_compressor(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_analyser(
  self,
  ctx_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_analyser(s.graph, 0)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_channel_splitter(
  self,
  ctx_id,
  n,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_channel_splitter(s.graph, 0, n)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_channel_merger(
  self,
  ctx_id,
  n,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_channel_merger(s.graph, 0, n)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn create_media_stream_source(
  self,
  ctx_id,
  stream,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::create_media_stream_source(s.graph, 0, stream)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn connect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::connect_node(s.graph, 0, src_id, dst_id, output, input)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn connect_param(
  self,
  ctx_id,
  src_id,
  param_id,
  output,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::connect_param(s.graph, 0, src_id, param_id, output)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn disconnect_all(
  self,
  ctx_id,
  src_id,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::disconnect_all(s.graph, 0, src_id)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn disconnect_output(
  self,
  ctx_id,
  src_id,
  output,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::disconnect_output(s.graph, 0, src_id, output)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn disconnect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::disconnect_node(s.graph, 0, src_id, dst_id, output, input)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn disconnect_param(
  self,
  ctx_id,
  src_id,
  param_id,
  output,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::disconnect_param(s.graph, 0, src_id, param_id, output)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_channel_count(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_channel_count(s.graph, 0, node_id)
    None => 0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_set_channel_count(
  self,
  ctx_id,
  node_id,
  count,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_set_channel_count(s.graph, 0, node_id, count)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_channel_count_mode(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_channel_count_mode(s.graph, 0, node_id)
    None => Max
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_set_channel_count_mode(
  self,
  ctx_id,
  node_id,
  mode,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::node_set_channel_count_mode(s.graph, 0, node_id, mode)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_channel_interpretation(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_channel_interpretation(s.graph, 0, node_id)
    None => Speakers
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_set_channel_interpretation(
  self,
  ctx_id,
  node_id,
  interp,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::node_set_channel_interpretation(s.graph, 0, node_id, interp)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_param_id(
  self,
  ctx_id,
  node_id,
  name,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_param_id(s.graph, 0, node_id, name)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn listener_param_id(
  self,
  ctx_id,
  name,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::listener_param_id(s.graph, 0, name)
    None => -1
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_get_value(
  self,
  ctx_id,
  param_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::param_get_value(s.graph, 0, param_id)
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_set_value(
  self,
  ctx_id,
  param_id,
  value,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::param_set_value(s.graph, 0, param_id, value)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_get_automation_rate(
  self,
  ctx_id,
  param_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::param_get_automation_rate(s.graph, 0, param_id)
    None => ARate
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_set_automation_rate(
  self,
  ctx_id,
  param_id,
  rate,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::param_set_automation_rate(s.graph, 0, param_id, rate)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_set_value_at_time(
  self,
  ctx_id,
  param_id,
  value,
  start_time,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_set_value_at_time(
        s.graph,
        0,
        param_id,
        value,
        start_time,
      )
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_linear_ramp(
  self,
  ctx_id,
  param_id,
  value,
  end_time,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_linear_ramp(s.graph, 0, param_id, value, end_time)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_exponential_ramp(
  self,
  ctx_id,
  param_id,
  value,
  end_time,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_exponential_ramp(
        s.graph,
        0,
        param_id,
        value,
        end_time,
      )
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_set_target(
  self,
  ctx_id,
  param_id,
  target,
  start_time,
  time_constant,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_set_target(
        s.graph,
        0,
        param_id,
        target,
        start_time,
        time_constant,
      )
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_set_value_curve(
  self,
  ctx_id,
  param_id,
  values,
  start_time,
  duration,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_set_value_curve(
        s.graph,
        0,
        param_id,
        values,
        start_time,
        duration,
      )
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_cancel_scheduled(
  self,
  ctx_id,
  param_id,
  cancel_time,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_cancel_scheduled(s.graph, 0, param_id, cancel_time)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn param_cancel_and_hold(
  self,
  ctx_id,
  param_id,
  cancel_time,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::param_cancel_and_hold(s.graph, 0, param_id, cancel_time)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn source_start(
  self,
  ctx_id,
  node_id,
  when,
  offset,
  has_duration,
  duration,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::source_start(
        s.graph,
        0,
        node_id,
        when,
        offset,
        has_duration,
        duration,
      )
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn source_stop(
  self,
  ctx_id,
  node_id,
  when,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::source_stop(s.graph, 0, node_id, when)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn osc_get_type(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::osc_get_type(s.graph, 0, node_id)
    None => Sine
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn osc_set_type(
  self,
  ctx_id,
  node_id,
  osc_type,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::osc_set_type(s.graph, 0, node_id, osc_type)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn osc_set_periodic_wave(
  self,
  ctx_id,
  node_id,
  wave,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::osc_set_periodic_wave(s.graph, 0, node_id, wave)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_set_buffer(
  self,
  ctx_id,
  node_id,
  buffer,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_set_buffer(s.graph, 0, node_id, buffer)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn node_get_buffer(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::node_get_buffer(s.graph, 0, node_id)
    None => None
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn buffer_source_get_loop(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::buffer_source_get_loop(s.graph, 0, node_id)
    None => false
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn buffer_source_set_loop(
  self,
  ctx_id,
  node_id,
  enabled,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::buffer_source_set_loop(s.graph, 0, node_id, enabled)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn buffer_source_get_loop_start(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::buffer_source_get_loop_start(s.graph, 0, node_id)
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn buffer_source_set_loop_start(
  self,
  ctx_id,
  node_id,
  sec,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::buffer_source_set_loop_start(s.graph, 0, node_id, sec)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn buffer_source_get_loop_end(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::buffer_source_get_loop_end(s.graph, 0, node_id)
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn buffer_source_set_loop_end(
  self,
  ctx_id,
  node_id,
  sec,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::buffer_source_set_loop_end(s.graph, 0, node_id, sec)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn biquad_get_type(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::biquad_get_type(s.graph, 0, node_id)
    None => Lowpass
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn biquad_set_type(
  self,
  ctx_id,
  node_id,
  ty,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::biquad_set_type(s.graph, 0, node_id, ty)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn filter_get_frequency_response(
  self,
  ctx_id,
  node_id,
  freq_hz,
  mag_out,
  phase_out,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::filter_get_frequency_response(
        s.graph,
        0,
        node_id,
        freq_hz,
        mag_out,
        phase_out,
      )
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn wave_shaper_set_curve(
  self,
  ctx_id,
  node_id,
  curve,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::wave_shaper_set_curve(s.graph, 0, node_id, curve)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn wave_shaper_get_oversample(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::wave_shaper_get_oversample(s.graph, 0, node_id)
    None => None_
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn wave_shaper_set_oversample(
  self,
  ctx_id,
  node_id,
  mode,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::wave_shaper_set_oversample(s.graph, 0, node_id, mode)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn convolver_get_normalize(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::convolver_get_normalize(s.graph, 0, node_id)
    None => true
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn convolver_set_normalize(
  self,
  ctx_id,
  node_id,
  normalize,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::convolver_set_normalize(s.graph, 0, node_id, normalize)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn panner_get_panning_model(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::panner_get_panning_model(s.graph, 0, node_id)
    None => Equalpower
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn panner_set_panning_model(
  self,
  ctx_id,
  node_id,
  model,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::panner_set_panning_model(s.graph, 0, node_id, model)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn panner_get_distance_model(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::panner_get_distance_model(s.graph, 0, node_id)
    None => Inverse
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn panner_set_distance_model(
  self,
  ctx_id,
  node_id,
  model,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::panner_set_distance_model(s.graph, 0, node_id, model)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn panner_get_scalar(
  self,
  ctx_id,
  node_id,
  prop,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::panner_get_scalar(s.graph, 0, node_id, prop)
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn panner_set_scalar(
  self,
  ctx_id,
  node_id,
  prop,
  value,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::panner_set_scalar(s.graph, 0, node_id, prop, value)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn compressor_reduction(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::compressor_reduction(s.graph, 0, node_id)
    None => 0.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_fft_size(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::analyser_get_fft_size(s.graph, 0, node_id)
    None => 2048
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_set_fft_size(
  self,
  ctx_id,
  node_id,
  size,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::analyser_set_fft_size(s.graph, 0, node_id, size)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_min_decibels(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::analyser_get_min_decibels(s.graph, 0, node_id)
    None => -100.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_set_min_decibels(
  self,
  ctx_id,
  node_id,
  value,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::analyser_set_min_decibels(s.graph, 0, node_id, value)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_max_decibels(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::analyser_get_max_decibels(s.graph, 0, node_id)
    None => -30.0
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_set_max_decibels(
  self,
  ctx_id,
  node_id,
  value,
) {
  match self.slot_of(ctx_id) {
    Some(s) =>
      AudioBackend::analyser_set_max_decibels(s.graph, 0, node_id, value)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_smoothing(
  self,
  ctx_id,
  node_id,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::analyser_get_smoothing(s.graph, 0, node_id)
    None => 0.8
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_set_smoothing(
  self,
  ctx_id,
  node_id,
  value,
) {
  match self.slot_of(ctx_id) {
    Some(s) => AudioBackend::analyser_set_smoothing(s.graph, 0, node_id, value)
    None => raise InvalidState("unknown context \{ctx_id}")
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_float_time(
  self,
  ctx_id,
  node_id,
  out,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::analyser_get_float_time(s.graph, 0, node_id, out)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_byte_time(
  self,
  ctx_id,
  node_id,
  out,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::analyser_get_byte_time(s.graph, 0, node_id, out)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_float_freq(
  self,
  ctx_id,
  node_id,
  out,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::analyser_get_float_freq(s.graph, 0, node_id, out)
  }
}

///|
pub impl AudioBackend for SoftwareAudioBackend with fn analyser_get_byte_freq(
  self,
  ctx_id,
  node_id,
  out,
) {
  if self.slot_of(ctx_id) is Some(s) {
    AudioBackend::analyser_get_byte_freq(s.graph, 0, node_id, out)
  }
}
