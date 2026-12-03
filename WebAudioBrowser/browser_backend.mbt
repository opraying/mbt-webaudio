///|
/// - **Overlay**: higher-order
///
/// Pure-MoonBit browser W3C Web Audio 1.1 backend (`BrowserAudioBackend`) and
/// live PCM output driver (`BrowserAudioOutputDriver`) built directly over
/// typed `opraying/js/WebAudio`, `opraying/js/ArrayBuffer`, and
/// `opraying/js/JsRuntime` with zero `extern "js"` declarations.

///|
fn js_err_to_audio_error(err : @JsRuntime.JsError) -> @WebAudio.AudioError {
  @WebAudio.AudioError::InvalidState(err.to_string())
}

///|
fn js_buf_to_mbt(
  js_buf : @JsAudio.AudioBuffer,
) -> @WebAudio.AudioBuffer raise @WebAudio.AudioError {
  let ch = js_buf.number_of_channels()
  let len = js_buf.length()
  let sr = js_buf.sample_rate()
  let out = @WebAudio.AudioBuffer::new(
    number_of_channels=ch,
    length=len,
    sample_rate=sr,
  )
  for c = 0; c < ch; c = c + 1 {
    let dst = out.get_channel_data(c)
    let src = js_buf.get_channel_data(c) catch {
      err => raise js_err_to_audio_error(err)
    }
    // One bulk FFI crossing per channel (no per-sample `get`).
    ignore(src.copy_to_floats(dst))
  }
  out
}

///|
/// Bulk-copy `count` floats from `src` into `dst` with one FFI crossing.
fn write_f32_array_from_floats(
  dst : @ArrayBuffer.Float32Array,
  src : ArrayView[Float],
  count : Int32,
) -> Unit {
  let n = if count < src.length() { count } else { src.length() }
  if n <= 0 {
    return
  }
  dst.copy_from_floats(src[0:n])
}

///|
fn mbt_buf_to_js(
  base : @JsAudio.BaseAudioContext,
  buf : @WebAudio.AudioBuffer,
) -> @JsAudio.AudioBuffer raise @WebAudio.AudioError {
  let ch = buf.number_of_channels()
  let len = buf.length()
  let sr = buf.sample_rate()
  let js_buf = base.create_buffer(ch, len, sr) catch {
    err => raise js_err_to_audio_error(err)
  }
  for c = 0; c < ch; c = c + 1 {
    let src = buf.get_channel_data(c)
    let dst = js_buf.get_channel_data(c) catch {
      err => raise js_err_to_audio_error(err)
    }
    let n = if src.length() < dst.length() {
      src.length()
    } else {
      dst.length()
    }
    write_f32_array_from_floats(dst, src[:], n)
  }
  js_buf
}

///|
fn map_ctx_state(s : @JsAudio.AudioContextState) -> @WebAudio.AudioContextState {
  match s {
    @JsAudio.AudioContextState::Running => @WebAudio.AudioContextState::Running
    @JsAudio.AudioContextState::Closed => @WebAudio.AudioContextState::Closed
    @JsAudio.AudioContextState::Suspended =>
      @WebAudio.AudioContextState::Suspended
    @JsAudio.AudioContextState::Interrupted =>
      @WebAudio.AudioContextState::Suspended
  }
}

///|
fn map_chan_mode_from_js(
  m : @JsAudio.ChannelCountMode,
) -> @WebAudio.ChannelCountMode {
  match m {
    @JsAudio.ChannelCountMode::Max => @WebAudio.ChannelCountMode::Max
    @JsAudio.ChannelCountMode::ClampedMax =>
      @WebAudio.ChannelCountMode::ClampedMax
    @JsAudio.ChannelCountMode::Explicit => @WebAudio.ChannelCountMode::Explicit
  }
}

///|
fn map_chan_interp_from_js(
  v : @JsAudio.ChannelInterpretation,
) -> @WebAudio.ChannelInterpretation {
  match v {
    @JsAudio.ChannelInterpretation::Speakers =>
      @WebAudio.ChannelInterpretation::Speakers
    @JsAudio.ChannelInterpretation::Discrete =>
      @WebAudio.ChannelInterpretation::Discrete
  }
}

///|
fn map_chan_mode_to_js(
  m : @WebAudio.ChannelCountMode,
) -> @JsAudio.ChannelCountMode {
  match m {
    @WebAudio.ChannelCountMode::Max => @JsAudio.ChannelCountMode::Max
    @WebAudio.ChannelCountMode::ClampedMax =>
      @JsAudio.ChannelCountMode::ClampedMax
    @WebAudio.ChannelCountMode::Explicit => @JsAudio.ChannelCountMode::Explicit
  }
}

///|
fn map_chan_interp_to_js(
  v : @WebAudio.ChannelInterpretation,
) -> @JsAudio.ChannelInterpretation {
  match v {
    @WebAudio.ChannelInterpretation::Speakers =>
      @JsAudio.ChannelInterpretation::Speakers
    @WebAudio.ChannelInterpretation::Discrete =>
      @JsAudio.ChannelInterpretation::Discrete
  }
}

///|
fn map_rate_from_js(r : @JsAudio.AutomationRate) -> @WebAudio.AutomationRate {
  match r {
    @JsAudio.AutomationRate::KRate => @WebAudio.AutomationRate::KRate
    @JsAudio.AutomationRate::ARate => @WebAudio.AutomationRate::ARate
  }
}

///|
fn map_rate_to_js(r : @WebAudio.AutomationRate) -> @JsAudio.AutomationRate {
  match r {
    @WebAudio.AutomationRate::KRate => @JsAudio.AutomationRate::KRate
    @WebAudio.AutomationRate::ARate => @JsAudio.AutomationRate::ARate
  }
}

///|
fn map_osc_from_js(t : @JsAudio.OscillatorType) -> @WebAudio.OscillatorType {
  match t {
    @JsAudio.OscillatorType::Sine => @WebAudio.OscillatorType::Sine
    @JsAudio.OscillatorType::Square => @WebAudio.OscillatorType::Square
    @JsAudio.OscillatorType::Sawtooth => @WebAudio.OscillatorType::Sawtooth
    @JsAudio.OscillatorType::Triangle => @WebAudio.OscillatorType::Triangle
    @JsAudio.OscillatorType::Custom => @WebAudio.OscillatorType::Custom
  }
}

///|
fn map_osc_to_js(t : @WebAudio.OscillatorType) -> @JsAudio.OscillatorType {
  match t {
    @WebAudio.OscillatorType::Sine => @JsAudio.OscillatorType::Sine
    @WebAudio.OscillatorType::Square => @JsAudio.OscillatorType::Square
    @WebAudio.OscillatorType::Sawtooth => @JsAudio.OscillatorType::Sawtooth
    @WebAudio.OscillatorType::Triangle => @JsAudio.OscillatorType::Triangle
    @WebAudio.OscillatorType::Custom => @JsAudio.OscillatorType::Custom
  }
}

///|
fn map_biquad_from_js(
  t : @JsAudio.BiquadFilterType,
) -> @WebAudio.BiquadFilterType {
  match t {
    @JsAudio.BiquadFilterType::Lowpass => @WebAudio.BiquadFilterType::Lowpass
    @JsAudio.BiquadFilterType::Highpass => @WebAudio.BiquadFilterType::Highpass
    @JsAudio.BiquadFilterType::Bandpass => @WebAudio.BiquadFilterType::Bandpass
    @JsAudio.BiquadFilterType::Lowshelf => @WebAudio.BiquadFilterType::Lowshelf
    @JsAudio.BiquadFilterType::Highshelf =>
      @WebAudio.BiquadFilterType::Highshelf
    @JsAudio.BiquadFilterType::Peaking => @WebAudio.BiquadFilterType::Peaking
    @JsAudio.BiquadFilterType::Notch => @WebAudio.BiquadFilterType::Notch
    @JsAudio.BiquadFilterType::Allpass => @WebAudio.BiquadFilterType::Allpass
  }
}

///|
fn map_biquad_to_js(
  t : @WebAudio.BiquadFilterType,
) -> @JsAudio.BiquadFilterType {
  match t {
    @WebAudio.BiquadFilterType::Lowpass => @JsAudio.BiquadFilterType::Lowpass
    @WebAudio.BiquadFilterType::Highpass => @JsAudio.BiquadFilterType::Highpass
    @WebAudio.BiquadFilterType::Bandpass => @JsAudio.BiquadFilterType::Bandpass
    @WebAudio.BiquadFilterType::Lowshelf => @JsAudio.BiquadFilterType::Lowshelf
    @WebAudio.BiquadFilterType::Highshelf =>
      @JsAudio.BiquadFilterType::Highshelf
    @WebAudio.BiquadFilterType::Peaking => @JsAudio.BiquadFilterType::Peaking
    @WebAudio.BiquadFilterType::Notch => @JsAudio.BiquadFilterType::Notch
    @WebAudio.BiquadFilterType::Allpass => @JsAudio.BiquadFilterType::Allpass
  }
}

///|
fn map_oversample_from_js(
  m : @JsAudio.OverSampleType,
) -> @WebAudio.OverSampleType {
  match m {
    @JsAudio.OverSampleType::None_ => @WebAudio.OverSampleType::None_
    @JsAudio.OverSampleType::TwoX => @WebAudio.OverSampleType::TwoX
    @JsAudio.OverSampleType::FourX => @WebAudio.OverSampleType::FourX
  }
}

///|
fn map_oversample_to_js(
  m : @WebAudio.OverSampleType,
) -> @JsAudio.OverSampleType {
  match m {
    @WebAudio.OverSampleType::None_ => @JsAudio.OverSampleType::None_
    @WebAudio.OverSampleType::TwoX => @JsAudio.OverSampleType::TwoX
    @WebAudio.OverSampleType::FourX => @JsAudio.OverSampleType::FourX
  }
}

///|
fn map_panning_from_js(
  m : @JsAudio.PanningModelType,
) -> @WebAudio.PanningModelType {
  match m {
    @JsAudio.PanningModelType::Hrtf => @WebAudio.PanningModelType::HRTF
    @JsAudio.PanningModelType::EqualPower =>
      @WebAudio.PanningModelType::Equalpower
  }
}

///|
fn map_panning_to_js(
  m : @WebAudio.PanningModelType,
) -> @JsAudio.PanningModelType {
  match m {
    @WebAudio.PanningModelType::HRTF => @JsAudio.PanningModelType::Hrtf
    @WebAudio.PanningModelType::Equalpower =>
      @JsAudio.PanningModelType::EqualPower
  }
}

///|
fn map_distance_from_js(
  m : @JsAudio.DistanceModelType,
) -> @WebAudio.DistanceModelType {
  match m {
    @JsAudio.DistanceModelType::Linear => @WebAudio.DistanceModelType::Linear
    @JsAudio.DistanceModelType::Exponential =>
      @WebAudio.DistanceModelType::Exponential
    @JsAudio.DistanceModelType::Inverse => @WebAudio.DistanceModelType::Inverse
  }
}

///|
fn map_distance_to_js(
  m : @WebAudio.DistanceModelType,
) -> @JsAudio.DistanceModelType {
  match m {
    @WebAudio.DistanceModelType::Linear => @JsAudio.DistanceModelType::Linear
    @WebAudio.DistanceModelType::Exponential =>
      @JsAudio.DistanceModelType::Exponential
    @WebAudio.DistanceModelType::Inverse => @JsAudio.DistanceModelType::Inverse
  }
}

///|
/// Return `true` when browser W3C Web Audio API (`AudioContext` or `OfflineAudioContext`) is available.
pub fn is_available() -> Bool {
  if @JsAudio.is_available() {
    return true
  }
  let g = @JsRuntime.global_this()
  @JsRuntime.js_typeof(g.get("OfflineAudioContext")) == "function" ||
  @JsRuntime.js_typeof(g.get("webkitOfflineAudioContext")) == "function"
}

///|
priv enum BrowserCtxKind {
  Live(@JsAudio.AudioContext)
  Offline(@JsAudio.OfflineAudioContext)
}

///|
fn BrowserCtxKind::as_base(self : BrowserCtxKind) -> @JsAudio.BaseAudioContext {
  match self {
    Live(c) => c.as_base_audio_context()
    Offline(c) => c.as_base_audio_context()
  }
}

///|
priv enum BrowserNodeKind {
  Destination(@JsAudio.AudioDestinationNode)
  Gain(@JsAudio.GainNode)
  ConstantSource(@JsRuntime.Any)
  Oscillator(@JsAudio.OscillatorNode)
  BufferSource(@JsAudio.AudioBufferSourceNode)
  BiquadFilter(@JsAudio.BiquadFilterNode)
  IIRFilter(@JsRuntime.Any)
  Delay(@JsAudio.DelayNode)
  WaveShaper(@JsAudio.WaveShaperNode)
  Convolver(@JsAudio.ConvolverNode)
  StereoPanner(@JsAudio.StereoPannerNode)
  Panner(@JsAudio.PannerNode)
  Compressor(@JsAudio.DynamicsCompressorNode)
  Analyser(@JsAudio.AnalyserNode)
  Splitter(@JsAudio.ChannelSplitterNode)
  Merger(@JsAudio.ChannelMergerNode)
}

///|
fn BrowserNodeKind::as_audio_node(self : BrowserNodeKind) -> @JsAudio.AudioNode {
  match self {
    Destination(n) => n.as_audio_node()
    Gain(n) => n.as_audio_node()
    ConstantSource(a) => @JsRuntime.from_any(a)
    Oscillator(n) => n.as_audio_node()
    BufferSource(n) => n.as_audio_node()
    BiquadFilter(n) => n.as_audio_node()
    IIRFilter(a) => @JsRuntime.from_any(a)
    Delay(n) => n.as_audio_node()
    WaveShaper(n) => n.as_audio_node()
    Convolver(n) => n.as_audio_node()
    StereoPanner(n) => n.as_audio_node()
    Panner(n) => n.as_audio_node()
    Compressor(n) => n.as_audio_node()
    Analyser(n) => n.as_audio_node()
    Splitter(n) => n.as_audio_node()
    Merger(n) => n.as_audio_node()
  }
}

///|
priv struct ListenerFallbackState {
  listener : @JsAudio.AudioListener
  mut position_x : Double
  mut position_y : Double
  mut position_z : Double
  mut forward_x : Double
  mut forward_y : Double
  mut forward_z : Double
  mut up_x : Double
  mut up_y : Double
  mut up_z : Double
}

///|
fn ListenerFallbackState::sync(self : ListenerFallbackState) -> Unit {
  self.listener.set_position(self.position_x, self.position_y, self.position_z) catch {
    _ => ()
  }
  self.listener.set_orientation(
    self.forward_x,
    self.forward_y,
    self.forward_z,
    self.up_x,
    self.up_y,
    self.up_z,
  ) catch {
    _ => ()
  }
}

///|
fn ListenerFallbackState::get(
  self : ListenerFallbackState,
  name : String,
) -> Double {
  match name {
    "positionX" => self.position_x
    "positionY" => self.position_y
    "positionZ" => self.position_z
    "forwardX" => self.forward_x
    "forwardY" => self.forward_y
    "forwardZ" => self.forward_z
    "upX" => self.up_x
    "upY" => self.up_y
    "upZ" => self.up_z
    _ => 0.0
  }
}

///|
fn ListenerFallbackState::set(
  self : ListenerFallbackState,
  name : String,
  v : Double,
) -> Unit {
  match name {
    "positionX" => self.position_x = v
    "positionY" => self.position_y = v
    "positionZ" => self.position_z = v
    "forwardX" => self.forward_x = v
    "forwardY" => self.forward_y = v
    "forwardZ" => self.forward_z = v
    "upX" => self.up_x = v
    "upY" => self.up_y = v
    "upZ" => self.up_z = v
    _ => ()
  }
  self.sync()
}

///|
priv enum BrowserParamKind {
  Native(@JsAudio.AudioParam)
  ListenerLegacy(ListenerFallbackState, String)
  Dummy(Ref[Double], Ref[@WebAudio.AutomationRate])
}

///|
priv struct BrowserCtxSlot {
  kind : BrowserCtxKind
  base : @JsAudio.BaseAudioContext
  nodes : Array[BrowserNodeKind?]
  node_buffers : Map[Int32, @WebAudio.AudioBuffer]
  params : Array[BrowserParamKind]
  param_cache : Map[String, Int32]
  listener_fallback : ListenerFallbackState
}

///|
/// Browser W3C Web Audio 1.1 `AudioBackend` delegating directly to real browser
/// `AudioContext` and `OfflineAudioContext` via typed `opraying/js/WebAudio`.
pub struct BrowserAudioBackend {
  priv contexts : Map[Int32, BrowserCtxSlot]
  priv mut next_id : Int32
}

///|
/// Create a `BrowserAudioBackend`.
pub fn BrowserAudioBackend::new() -> BrowserAudioBackend {
  { contexts: {}, next_id: 1, }
}

///|
/// Create a live `@WebAudio.AudioContext` backed by browser `window.AudioContext`.
pub fn new_audio_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> @WebAudio.AudioContext raise @WebAudio.AudioError {
  let backend = BrowserAudioBackend::new()
  @WebAudio.AudioContext::new(sample_rate~, channels~, backend~)
}

///|
/// Create an `@WebAudio.OfflineAudioContext` backed by browser `window.OfflineAudioContext`.
pub fn new_offline_audio_context(
  number_of_channels~ : Int32,
  length~ : Int32,
  sample_rate~ : Double,
) -> @WebAudio.OfflineAudioContext raise @WebAudio.AudioError {
  let backend = BrowserAudioBackend::new()
  @WebAudio.OfflineAudioContext::new(
    number_of_channels~,
    length~,
    sample_rate~,
    backend~,
  )
}

///|
fn BrowserAudioBackend::register_ctx(
  self : BrowserAudioBackend,
  kind : BrowserCtxKind,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  let base = kind.as_base()
  let dest = base.destination()
  let listener = base.listener()
  self.contexts[id] = {
    kind,
    base,
    nodes: [Some(Destination(dest))],
    node_buffers: {},
    params: [],
    param_cache: {},
    listener_fallback: {
      listener,
      position_x: 0.0,
      position_y: 0.0,
      position_z: 0.0,
      forward_x: 0.0,
      forward_y: 0.0,
      forward_z: -1.0,
      up_x: 0.0,
      up_y: 1.0,
      up_z: 0.0,
    },
  }
  id
}

///|
fn BrowserAudioBackend::add_node(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  node : BrowserNodeKind,
) -> Int32 {
  match self.contexts.get(ctx_id) {
    None => -1
    Some(slot) => {
      let id = slot.nodes.length()
      slot.nodes.push(Some(node))
      id
    }
  }
}

///|
fn BrowserAudioBackend::get_node(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  node_id : Int32,
) -> BrowserNodeKind? {
  match self.contexts.get(ctx_id) {
    Some(slot) if node_id >= 0 && node_id < slot.nodes.length() =>
      slot.nodes[node_id]
    _ => None
  }
}

///|
/// Release a browser one-shot source node once its `ended` event fires:
/// disconnect it, drop it from `slot.nodes` / `slot.node_buffers`, and retire
/// its cached `AudioParam` handles so finished SFX do not leak until
/// `destroy_context`.
fn BrowserAudioBackend::release_ended_source(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  node_id : Int32,
) -> Unit {
  guard self.contexts.get(ctx_id) is Some(slot) else { return }
  guard node_id > 0 && node_id < slot.nodes.length() else { return }
  guard slot.nodes[node_id] is Some(node) else { return }
  node.as_audio_node().disconnect() catch {
    _ => ()
  }
  slot.nodes[node_id] = None
  slot.node_buffers.remove(node_id)
  let prefix = "n:" + node_id.to_string() + ":"
  let stale : Array[String] = []
  for key, _ in slot.param_cache {
    if key.has_prefix(prefix) {
      stale.push(key)
    }
  }
  for key in stale {
    if slot.param_cache.get(key) is Some(pid) &&
      pid >= 0 &&
      pid < slot.params.length() {
      slot.params[pid] = Dummy({ val: 0.0, }, {
        val: @WebAudio.AutomationRate::ARate,
      })
    }
    slot.param_cache.remove(key)
  }
}

///|
/// Attach a one-shot `ended` listener that releases `node_id` from the slot.
fn BrowserAudioBackend::watch_source_ended(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  node_id : Int32,
  node : BrowserNodeKind,
) -> Unit {
  let sched : @JsAudio.AudioScheduledSourceNode? = match node {
    BufferSource(n) => Some(@JsRuntime.from_any(n.as_audio_node().as_any()))
    Oscillator(n) => Some(@JsRuntime.from_any(n.as_audio_node().as_any()))
    ConstantSource(a) => Some(@JsRuntime.from_any(a))
    _ => None
  }
  if sched is Some(src) {
    ignore(src.on_ended(fn(_ev) { self.release_ended_source(ctx_id, node_id) }))
  }
}

///|
fn BrowserAudioBackend::get_param(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  param_id : Int32,
) -> BrowserParamKind? {
  match self.contexts.get(ctx_id) {
    Some(slot) if param_id >= 0 && param_id < slot.params.length() =>
      Some(slot.params[param_id])
    _ => None
  }
}

///|
fn resolve_node_param(
  node : BrowserNodeKind,
  name : String,
) -> BrowserParamKind {
  let opt : @JsAudio.AudioParam? = match (node, name) {
    (Gain(n), "gain") => Some(n.gain())
    (Oscillator(n), "frequency") => Some(n.frequency())
    (Oscillator(n), "detune") => Some(n.detune())
    (BufferSource(n), "playbackRate") => Some(n.playback_rate())
    (BufferSource(n), "detune") => Some(n.detune())
    (BiquadFilter(n), "frequency") => Some(n.frequency())
    (BiquadFilter(n), "detune") => Some(n.detune())
    (BiquadFilter(n), "Q") => Some(n.q())
    (BiquadFilter(n), "gain") => Some(n.gain())
    (Delay(n), "delayTime") => Some(n.delay_time())
    (StereoPanner(n), "pan") => Some(n.pan())
    (Panner(n), "positionX") => Some(n.position_x())
    (Panner(n), "positionY") => Some(n.position_y())
    (Panner(n), "positionZ") => Some(n.position_z())
    (Panner(n), "orientationX") => Some(n.orientation_x())
    (Panner(n), "orientationY") => Some(n.orientation_y())
    (Panner(n), "orientationZ") => Some(n.orientation_z())
    (Compressor(n), "threshold") => Some(n.threshold())
    (Compressor(n), "knee") => Some(n.knee())
    (Compressor(n), "ratio") => Some(n.ratio())
    (Compressor(n), "attack") => Some(n.attack())
    (Compressor(n), "release") => Some(n.release())
    (ConstantSource(a), "offset") => {
      let raw = a.get("offset")
      if @JsRuntime.is_nullish(raw) {
        None
      } else {
        Some(@JsRuntime.from_any(raw))
      }
    }
    _ => {
      let raw = node.as_audio_node().as_any().get(name)
      if @JsRuntime.is_nullish(raw) {
        None
      } else {
        Some(@JsRuntime.from_any(raw))
      }
    }
  }
  match opt {
    Some(p) => Native(p)
    None => Dummy({ val: 0.0, }, { val: @WebAudio.AutomationRate::ARate, })
  }
}

///|
fn resolve_listener_param(
  slot : BrowserCtxSlot,
  name : String,
) -> BrowserParamKind {
  let l_any = slot.listener_fallback.listener.as_any()
  let raw = l_any.get(name)
  if !@JsRuntime.is_nullish(raw) &&
    @JsRuntime.js_typeof(raw.get("setValueAtTime")) == "function" {
    Native(@JsRuntime.from_any(raw))
  } else {
    ListenerLegacy(slot.listener_fallback, name)
  }
}

///|
fn doubles_to_js_array(xs : ArrayView[Double]) -> @JsRuntime.Any {
  let arr = @JsRuntime.new_array()
  for i = 0; i < xs.length(); i = i + 1 {
    ignore(arr.call("push", [@JsRuntime.any(xs[i])]))
  }
  arr
}

///|
fn create_constant_source_any(
  base : @JsAudio.BaseAudioContext,
) -> @JsRuntime.Any raise @JsRuntime.JsError {
  let base_any = base.as_any()
  if @JsRuntime.js_typeof(base_any.get("createConstantSource")) == "function" {
    base_any.call_method("createConstantSource", [])
  } else {
    let ctor = @JsRuntime.global_this().get("ConstantSourceNode")
    @JsRuntime.js_new(ctor, [base_any])
  }
}

///|
fn create_iir_filter_any(
  base : @JsAudio.BaseAudioContext,
  ff : ArrayView[Double],
  fb : ArrayView[Double],
) -> @JsRuntime.Any raise @JsRuntime.JsError {
  let base_any = base.as_any()
  let ffa = doubles_to_js_array(ff)
  let fba = doubles_to_js_array(fb)
  if @JsRuntime.js_typeof(base_any.get("createIIRFilter")) == "function" {
    base_any.call_method("createIIRFilter", [ffa, fba])
  } else {
    let ctor = @JsRuntime.global_this().get("IIRFilterNode")
    let opts = @JsRuntime.from_entries([("feedforward", ffa), ("feedback", fba)])
    @JsRuntime.js_new(ctor, [base_any, opts])
  }
}

///|
fn create_live_js_ctx(
  sample_rate : Double,
  channels : Int32,
) -> @JsAudio.AudioContext raise @WebAudio.AudioError {
  let ctx = @JsAudio.AudioContext::new(sample_rate~) catch {
    _ =>
      @JsAudio.AudioContext::new() catch {
        err => raise js_err_to_audio_error(err)
      }
  }
  let dest = ctx.destination()
  let max_ch = dest.max_channel_count()
  if channels > 0 && channels <= max_ch {
    dest.set_channel_count(channels)
  }
  ctx
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn backend_name(
  _self,
) {
  "webaudio-browser"
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_live_context(
  self,
  sample_rate,
  channels,
) {
  if !is_available() {
    raise @WebAudio.AudioError::NotSupported(
      "Browser Web Audio API is not available",
    )
  }
  let ctx = create_live_js_ctx(sample_rate, channels)
  self.register_ctx(Live(ctx))
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_offline_context(
  self,
  channels,
  length,
  sample_rate,
) {
  if !is_available() {
    raise @WebAudio.AudioError::NotSupported(
      "Browser OfflineAudioContext is not available",
    )
  }
  if channels < 1 || length < 1 || sample_rate < 3000.0 {
    raise @WebAudio.AudioError::NotSupported(
      "Invalid OfflineAudioContext parameters",
    )
  }
  let ctx = @JsAudio.OfflineAudioContext::create(channels, length, sample_rate) catch {
    err => raise js_err_to_audio_error(err)
  }
  self.register_ctx(Offline(ctx))
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn destroy_context(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      match slot.kind {
        Live(c) =>
          @JsRuntime.run_async(async fn() { c.close() catch { _ => () } })
        Offline(_) => ()
      }
      self.contexts.remove(ctx_id)
    }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_sample_rate(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => slot.base.sample_rate()
    None => 48000.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_channels(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let ch = slot.base.destination().channel_count()
      if ch > 0 {
        ch
      } else {
        2
      }
    }
    None => 2
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_state(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => map_ctx_state(slot.base.state_enum())
    None => @WebAudio.AudioContextState::Closed
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_current_time(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => slot.base.current_time()
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_base_latency(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) =>
      match slot.kind {
        Live(c) =>
          match c.base_latency_opt() {
            Some(v) => v
            None => 0.0
          }
        Offline(_) => 0.0
      }
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_output_latency(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) =>
      match slot.kind {
        Live(c) =>
          match c.output_latency_opt() {
            Some(v) => v
            None => 0.0
          }
        Offline(_) => 0.0
      }
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_destination_id(
  _self,
  _ctx_id,
) {
  0
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_pump(
  _self,
  _ctx_id,
  _max_quanta,
) {
  0
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_pump_adaptive(
  _self,
  _ctx_id,
  _max_quanta,
) {
  0
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_set_latency_hint(
  _self,
  _ctx_id,
  _hint,
) {
  ()
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_decode_audio_data_sync(
  self,
  ctx_id,
  data,
) {
  let sr = match self.contexts.get(ctx_id) {
    Some(slot) => slot.base.sample_rate()
    None =>
      raise @WebAudio.AudioError::InvalidState("Unknown AudioContext \{ctx_id}")
  }
  let decoded = @WebAudio.decode_wav_bytes(data)
  decoded.resample(sr)
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_set_state_cb(
  self,
  ctx_id,
  target,
  on_ok,
  on_err,
) {
  match self.contexts.get(ctx_id) {
    None => on_err(@WebAudio.AudioError::InvalidState("Unknown context"))
    Some(slot) =>
      match slot.kind {
        Live(c) =>
          @JsRuntime.run_async(async fn() {
            try {
              match target {
                @WebAudio.AudioContextState::Suspended => c.suspend()
                @WebAudio.AudioContextState::Running => c.resume_()
                @WebAudio.AudioContextState::Closed => c.close()
              }
              on_ok()
            } catch {
              err => on_err(js_err_to_audio_error(err))
            }
          })
        Offline(_) => on_ok()
      }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_start_rendering_cb(
  self,
  ctx_id,
  on_ok,
  on_err,
) {
  match self.contexts.get(ctx_id) {
    None => on_err(@WebAudio.AudioError::InvalidState("Unknown context"))
    Some(slot) =>
      match slot.kind {
        Offline(off) =>
          @JsRuntime.run_async(async fn() {
            try {
              let js_buf = off.start_rendering()
              let mbt = js_buf_to_mbt(js_buf) catch {
                e => {
                  on_err(e)
                  return
                }
              }
              on_ok(mbt)
            } catch {
              err => on_err(js_err_to_audio_error(err))
            }
          })
        Live(_) =>
          on_err(
            @WebAudio.AudioError::InvalidState(
              "start_rendering requires an OfflineAudioContext",
            ),
          )
      }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_decode_audio_data_cb(
  self,
  ctx_id,
  data,
  on_ok,
  on_err,
) {
  match self.contexts.get(ctx_id) {
    None => on_err(@WebAudio.AudioError::InvalidState("Unknown context"))
    Some(slot) => {
      let bytes = if data.start_offset() == 0 &&
        data.length() == data.data().length() {
        data.data()
      } else {
        data.to_owned()
      }
      @JsRuntime.run_async(async fn() {
        try {
          let js_buf = slot.base.decode_audio_bytes(bytes)
          let mbt = js_buf_to_mbt(js_buf) catch {
            e => {
              on_err(e)
              return
            }
          }
          on_ok(mbt)
        } catch {
          err => on_err(@WebAudio.AudioError::EncodingError(err.to_string()))
        }
      })
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_gain(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_gain() catch { _ => return -1 }
      self.add_node(ctx_id, Gain(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_constant_source(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = create_constant_source_any(slot.base) catch { _ => return -1 }
      self.add_node(ctx_id, ConstantSource(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_oscillator(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_oscillator() catch { _ => return -1 }
      self.add_node(ctx_id, Oscillator(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_buffer_source(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_buffer_source() catch { _ => return -1 }
      self.add_node(ctx_id, BufferSource(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_biquad_filter(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_biquad_filter() catch { _ => return -1 }
      self.add_node(ctx_id, BiquadFilter(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_iir_filter(
  self,
  ctx_id,
  ff,
  fb,
) {
  match self.contexts.get(ctx_id) {
    None => raise @WebAudio.AudioError::InvalidState("Unknown context")
    Some(slot) => {
      if ff.length() == 0 || fb.length() == 0 {
        raise @WebAudio.AudioError::NotSupported(
          "IIRFilter requires non-empty coefficients",
        )
      }
      let n = create_iir_filter_any(slot.base, ff, fb) catch {
        err => raise js_err_to_audio_error(err)
      }
      self.add_node(ctx_id, IIRFilter(n))
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_delay(
  self,
  ctx_id,
  max_delay_time,
) {
  match self.contexts.get(ctx_id) {
    None => raise @WebAudio.AudioError::InvalidState("Unknown context")
    Some(slot) => {
      if max_delay_time <= 0.0 || max_delay_time >= 180.0 {
        raise @WebAudio.AudioError::NotSupported(
          "max_delay_time must be in (0, 180)",
        )
      }
      let n = slot.base.create_delay(max_delay_time~) catch {
        err => raise js_err_to_audio_error(err)
      }
      self.add_node(ctx_id, Delay(n))
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_wave_shaper(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_wave_shaper() catch { _ => return -1 }
      self.add_node(ctx_id, WaveShaper(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_convolver(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_convolver() catch { _ => return -1 }
      self.add_node(ctx_id, Convolver(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_stereo_panner(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_stereo_panner() catch { _ => return -1 }
      self.add_node(ctx_id, StereoPanner(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_panner(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_panner() catch { _ => return -1 }
      self.add_node(ctx_id, Panner(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_dynamics_compressor(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_dynamics_compressor() catch { _ => return -1 }
      self.add_node(ctx_id, Compressor(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_analyser(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      let n = slot.base.create_analyser() catch { _ => return -1 }
      self.add_node(ctx_id, Analyser(n))
    }
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_channel_splitter(
  self,
  ctx_id,
  number_of_outputs,
) {
  match self.contexts.get(ctx_id) {
    None => raise @WebAudio.AudioError::InvalidState("Unknown context")
    Some(slot) => {
      if number_of_outputs < 1 || number_of_outputs > 32 {
        raise @WebAudio.AudioError::IndexSize(
          "ChannelSplitter numberOfOutputs must be in 1..=32",
        )
      }
      let n = slot.base.create_channel_splitter(number_of_outputs~) catch {
        err => raise js_err_to_audio_error(err)
      }
      self.add_node(ctx_id, Splitter(n))
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_channel_merger(
  self,
  ctx_id,
  number_of_inputs,
) {
  match self.contexts.get(ctx_id) {
    None => raise @WebAudio.AudioError::InvalidState("Unknown context")
    Some(slot) => {
      if number_of_inputs < 1 || number_of_inputs > 32 {
        raise @WebAudio.AudioError::IndexSize(
          "ChannelMerger numberOfInputs must be in 1..=32",
        )
      }
      let n = slot.base.create_channel_merger(number_of_inputs~) catch {
        err => raise js_err_to_audio_error(err)
      }
      self.add_node(ctx_id, Merger(n))
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_media_stream_source(
  _self,
  _ctx_id,
  _stream,
) {
  raise @WebAudio.AudioError::NotSupported(
    "Use open_microphone_stream() with browser AudioContext::create_media_stream_source on JS browser backend",
  )
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn connect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  match (self.get_node(ctx_id, src_id), self.get_node(ctx_id, dst_id)) {
    (Some(s), Some(d)) =>
      ignore(
        s.as_audio_node().connect(d.as_audio_node(), output~, input~) catch {
          _ => return
        },
      )
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn connect_param(
  self,
  ctx_id,
  src_id,
  param_id,
  output,
) {
  match (self.get_node(ctx_id, src_id), self.get_param(ctx_id, param_id)) {
    (Some(s), Some(Native(p))) =>
      s.as_audio_node().connect_audio_param(p, output~) catch {
        _ => ()
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn disconnect_all(
  self,
  ctx_id,
  src_id,
) {
  match self.get_node(ctx_id, src_id) {
    Some(s) => s.as_audio_node().disconnect() catch { _ => () }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn disconnect_output(
  self,
  ctx_id,
  src_id,
  output,
) {
  match self.get_node(ctx_id, src_id) {
    Some(s) => s.as_audio_node().disconnect_int(output) catch { _ => () }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn disconnect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  match (self.get_node(ctx_id, src_id), self.get_node(ctx_id, dst_id)) {
    (Some(s), Some(d)) =>
      s
      .as_audio_node()
      .disconnect_audio_node_destination_node_output(
        d.as_audio_node(),
        output,
        input,
      ) catch {
        _ => ()
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn disconnect_param(
  self,
  ctx_id,
  src_id,
  param_id,
  output,
) {
  match (self.get_node(ctx_id, src_id), self.get_param(ctx_id, param_id)) {
    (Some(s), Some(Native(p))) =>
      s.as_audio_node().disconnect_audio_param_destination_param(p, output) catch {
        _ => ()
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_channel_count(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => n.as_audio_node().channel_count()
    None => 2
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_set_channel_count(
  self,
  ctx_id,
  node_id,
  count,
) {
  if count < 1 || count > 32 {
    raise @WebAudio.AudioError::NotSupported("channelCount must be in 1..=32")
  }
  match self.get_node(ctx_id, node_id) {
    Some(n) => n.as_audio_node().set_channel_count(count)
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_channel_count_mode(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => map_chan_mode_from_js(n.as_audio_node().channel_count_mode())
    None => @WebAudio.ChannelCountMode::Max
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_set_channel_count_mode(
  self,
  ctx_id,
  node_id,
  mode,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      n.as_audio_node().set_channel_count_mode(map_chan_mode_to_js(mode))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_channel_interpretation(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      map_chan_interp_from_js(n.as_audio_node().channel_interpretation())
    None => @WebAudio.ChannelInterpretation::Speakers
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_set_channel_interpretation(
  self,
  ctx_id,
  node_id,
  interp,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      n
      .as_audio_node()
      .set_channel_interpretation(map_chan_interp_to_js(interp))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_param_id(
  self,
  ctx_id,
  node_id,
  name,
) {
  match self.contexts.get(ctx_id) {
    None => -1
    Some(slot) => {
      let key = "n:" + node_id.to_string() + ":" + name
      match slot.param_cache.get(key) {
        Some(pid) => pid
        None =>
          if node_id >= 0 &&
            node_id < slot.nodes.length() &&
            slot.nodes[node_id] is Some(node) {
            let p = resolve_node_param(node, name)
            let pid = slot.params.length()
            slot.params.push(p)
            slot.param_cache[key] = pid
            pid
          } else {
            -1
          }
      }
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn listener_param_id(
  self,
  ctx_id,
  name,
) {
  match self.contexts.get(ctx_id) {
    None => -1
    Some(slot) => {
      let key = "l:" + name
      match slot.param_cache.get(key) {
        Some(pid) => pid
        None => {
          let p = resolve_listener_param(slot, name)
          let pid = slot.params.length()
          slot.params.push(p)
          slot.param_cache[key] = pid
          pid
        }
      }
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_get_value(
  self,
  ctx_id,
  param_id,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) => p.value()
    Some(ListenerLegacy(st, name)) => st.get(name)
    Some(Dummy(v, _)) => v.val
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_set_value(
  self,
  ctx_id,
  param_id,
  value,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) => p.set_value(value)
    Some(ListenerLegacy(st, name)) => st.set(name, value)
    Some(Dummy(v, _)) => v.val = value
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_get_automation_rate(
  self,
  ctx_id,
  param_id,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) =>
      match p.automation_rate_enum() {
        Some(r) => map_rate_from_js(r)
        None => @WebAudio.AutomationRate::ARate
      }
    Some(ListenerLegacy(_, _)) => @WebAudio.AutomationRate::ARate
    Some(Dummy(_, r)) => r.val
    None => @WebAudio.AutomationRate::ARate
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_set_automation_rate(
  self,
  ctx_id,
  param_id,
  rate,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) => p.set_automation_rate_enum(map_rate_to_js(rate))
    Some(ListenerLegacy(_, _)) => ()
    Some(Dummy(_, r)) => r.val = rate
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_set_value_at_time(
  self,
  ctx_id,
  param_id,
  value,
  start_time,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) =>
      ignore(
        p.set_value_at_time(value, start_time) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    Some(ListenerLegacy(st, name)) => st.set(name, value)
    Some(Dummy(v, _)) => v.val = value
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_linear_ramp(
  self,
  ctx_id,
  param_id,
  value,
  end_time,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) =>
      ignore(
        p.linear_ramp_to_value_at_time(value, end_time) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    Some(ListenerLegacy(st, name)) => st.set(name, value)
    Some(Dummy(v, _)) => v.val = value
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_exponential_ramp(
  self,
  ctx_id,
  param_id,
  value,
  end_time,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) =>
      ignore(
        p.exponential_ramp_to_value_at_time(value, end_time) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    Some(ListenerLegacy(st, name)) => st.set(name, value)
    Some(Dummy(v, _)) => v.val = value
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_set_target(
  self,
  ctx_id,
  param_id,
  target,
  start_time,
  time_constant,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) =>
      ignore(
        p.set_target_at_time(target, start_time, time_constant) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    Some(ListenerLegacy(st, name)) => st.set(name, target)
    Some(Dummy(v, _)) => v.val = target
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_set_value_curve(
  self,
  ctx_id,
  param_id,
  values,
  start_time,
  duration,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) => {
      let f32 = @ArrayBuffer.Float32Array::from_array(values) catch {
        err => raise js_err_to_audio_error(err)
      }
      ignore(
        p.set_value_curve_f32(f32, start_time, duration) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    }
    Some(ListenerLegacy(st, name)) =>
      if values.length() > 0 {
        st.set(name, values[values.length() - 1])
      }
    Some(Dummy(v, _)) =>
      if values.length() > 0 {
        v.val = values[values.length() - 1]
      }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_cancel_scheduled(
  self,
  ctx_id,
  param_id,
  cancel_time,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) =>
      ignore(
        p.cancel_scheduled_values(cancel_time) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn param_cancel_and_hold(
  self,
  ctx_id,
  param_id,
  cancel_time,
) {
  match self.get_param(ctx_id, param_id) {
    Some(Native(p)) => {
      let p_any = p.as_any()
      if @JsRuntime.js_typeof(p_any.get("cancelAndHoldAtTime")) == "function" {
        ignore(
          p.cancel_and_hold_at_time(cancel_time) catch {
            err => raise js_err_to_audio_error(err)
          },
        )
      } else {
        ignore(
          p.cancel_scheduled_values(cancel_time) catch {
            err => raise js_err_to_audio_error(err)
          },
        )
      }
    }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn source_start(
  self,
  ctx_id,
  node_id,
  when,
  offset,
  has_duration,
  duration,
) {
  let started = self.get_node(ctx_id, node_id)
  match started {
    Some(BufferSource(n)) =>
      if has_duration {
        n.start(when~, offset~, duration~) catch {
          err => raise js_err_to_audio_error(err)
        }
      } else if offset > 0.0 {
        n.start(when~, offset~) catch {
          err => raise js_err_to_audio_error(err)
        }
      } else {
        n.start(when~) catch {
          err => raise js_err_to_audio_error(err)
        }
      }
    Some(Oscillator(n)) =>
      n.start(when~) catch {
        err => raise js_err_to_audio_error(err)
      }
    Some(ConstantSource(a)) =>
      ignore(
        a.call_method("start", [@JsRuntime.any(when)]) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    _ => ()
  }
  if started is Some(node) {
    self.watch_source_ended(ctx_id, node_id, node)
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn source_stop(
  self,
  ctx_id,
  node_id,
  when,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) =>
      n.stop(when~) catch {
        err => raise js_err_to_audio_error(err)
      }
    Some(Oscillator(n)) =>
      n.stop(when~) catch {
        err => raise js_err_to_audio_error(err)
      }
    Some(ConstantSource(a)) =>
      ignore(
        a.call_method("stop", [@JsRuntime.any(when)]) catch {
          err => raise js_err_to_audio_error(err)
        },
      )
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn osc_get_type(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Oscillator(n)) =>
      match n.oscillator_type() {
        Some(t) => map_osc_from_js(t)
        None => @WebAudio.OscillatorType::Sine
      }
    _ => @WebAudio.OscillatorType::Sine
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn osc_set_type(
  self,
  ctx_id,
  node_id,
  osc_type,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Oscillator(n)) => n.set_oscillator_type(map_osc_to_js(osc_type))
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn osc_set_periodic_wave(
  self,
  ctx_id,
  node_id,
  wave,
) {
  match (self.contexts.get(ctx_id), self.get_node(ctx_id, node_id)) {
    (Some(slot), Some(Oscillator(n))) => {
      let r_f32 = @ArrayBuffer.Float32Array::from_array(wave.real()) catch {
        err => raise js_err_to_audio_error(err)
      }
      let i_f32 = @ArrayBuffer.Float32Array::from_array(wave.imag()) catch {
        err => raise js_err_to_audio_error(err)
      }
      let pw = slot.base.create_periodic_wave_f32(
        r_f32,
        i_f32,
        disable_normalization=wave.disable_normalization(),
      ) catch {
        err => raise js_err_to_audio_error(err)
      }
      n.set_periodic_wave(pw) catch {
        err => raise js_err_to_audio_error(err)
      }
    }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_set_buffer(
  self,
  ctx_id,
  node_id,
  buffer,
) {
  match (self.contexts.get(ctx_id), self.get_node(ctx_id, node_id)) {
    (Some(slot), Some(node)) =>
      match buffer {
        Some(b) => {
          let js_b = mbt_buf_to_js(slot.base, b)
          slot.node_buffers[node_id] = b
          match node {
            BufferSource(n) => n.set_buffer(js_b)
            Convolver(n) => n.set_buffer(js_b)
            _ => ()
          }
        }
        None => {
          slot.node_buffers.remove(node_id)
          match node {
            BufferSource(n) => n.set_buffer_opt(None)
            Convolver(n) => n.set_buffer_opt(None)
            _ => ()
          }
        }
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn node_get_buffer(
  self,
  ctx_id,
  node_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => slot.node_buffers.get(node_id)
    None => None
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_get_loop(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) => n.is_looping()
    _ => false
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_set_loop(
  self,
  ctx_id,
  node_id,
  enabled,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) => n.set_looping(enabled)
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_get_loop_start(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) => n.loop_start()
    _ => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_set_loop_start(
  self,
  ctx_id,
  node_id,
  sec,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) => n.set_loop_start(sec)
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_get_loop_end(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) => n.loop_end()
    _ => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_set_loop_end(
  self,
  ctx_id,
  node_id,
  sec,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BufferSource(n)) => n.set_loop_end(sec)
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn biquad_get_type(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BiquadFilter(n)) =>
      match n.filter_type() {
        Some(t) => map_biquad_from_js(t)
        None => @WebAudio.BiquadFilterType::Lowpass
      }
    _ => @WebAudio.BiquadFilterType::Lowpass
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn biquad_set_type(
  self,
  ctx_id,
  node_id,
  ty,
) {
  match self.get_node(ctx_id, node_id) {
    Some(BiquadFilter(n)) => n.set_filter_type(map_biquad_to_js(ty))
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn filter_get_frequency_response(
  self,
  ctx_id,
  node_id,
  freq_hz,
  mag_out,
  phase_out,
) {
  let len = freq_hz.length()
  if mag_out.length() < len || phase_out.length() < len {
    raise @WebAudio.AudioError::InvalidAccess(
      "frequency response output arrays are smaller than frequency_hz",
    )
  }
  match self.get_node(ctx_id, node_id) {
    Some(node) => {
      let f_arr = @ArrayBuffer.Float32Array::from_floats(freq_hz[0:len]) catch {
        err => raise js_err_to_audio_error(err)
      }
      let m_arr = @ArrayBuffer.Float32Array::new(len) catch {
        err => raise js_err_to_audio_error(err)
      }
      let p_arr = @ArrayBuffer.Float32Array::new(len) catch {
        err => raise js_err_to_audio_error(err)
      }
      match node {
        BiquadFilter(n) =>
          n.get_frequency_response_f32(f_arr, m_arr, p_arr) catch {
            err => raise js_err_to_audio_error(err)
          }
        IIRFilter(a) =>
          ignore(
            a.call_method("getFrequencyResponse", [
              f_arr.as_any(),
              m_arr.as_any(),
              p_arr.as_any(),
            ]) catch {
              err => raise js_err_to_audio_error(err)
            },
          )
        _ => return
      }
      // One bulk FFI crossing per output array (no per-bin `get`).
      ignore(m_arr.copy_to_floats(mag_out))
      ignore(p_arr.copy_to_floats(phase_out))
    }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn wave_shaper_set_curve(
  self,
  ctx_id,
  node_id,
  curve,
) {
  match self.get_node(ctx_id, node_id) {
    Some(WaveShaper(n)) =>
      match curve {
        Some(c) => {
          if c.length() < 2 {
            raise @WebAudio.AudioError::InvalidState(
              "WaveShaper curve length must be >= 2",
            )
          }
          let f32 = @ArrayBuffer.Float32Array::from_floats(c) catch {
            err => raise js_err_to_audio_error(err)
          }
          n.set_curve_f32(Some(f32))
        }
        None => n.set_curve_f32(None)
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn wave_shaper_get_oversample(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(WaveShaper(n)) =>
      match n.oversample() {
        Some(m) => map_oversample_from_js(m)
        None => @WebAudio.OverSampleType::None_
      }
    _ => @WebAudio.OverSampleType::None_
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn wave_shaper_set_oversample(
  self,
  ctx_id,
  node_id,
  mode,
) {
  match self.get_node(ctx_id, node_id) {
    Some(WaveShaper(n)) => n.set_oversample(map_oversample_to_js(mode))
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn convolver_get_normalize(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Convolver(n)) => n.normalize()
    _ => true
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn convolver_set_normalize(
  self,
  ctx_id,
  node_id,
  normalize,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Convolver(n)) => n.set_normalize(normalize)
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_get_panning_model(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Panner(n)) =>
      match n.panning_model() {
        Some(m) => map_panning_from_js(m)
        None => @WebAudio.PanningModelType::Equalpower
      }
    _ => @WebAudio.PanningModelType::Equalpower
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_set_panning_model(
  self,
  ctx_id,
  node_id,
  model,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Panner(n)) => n.set_panning_model(map_panning_to_js(model))
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_get_distance_model(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Panner(n)) =>
      match n.distance_model() {
        Some(m) => map_distance_from_js(m)
        None => @WebAudio.DistanceModelType::Inverse
      }
    _ => @WebAudio.DistanceModelType::Inverse
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_set_distance_model(
  self,
  ctx_id,
  node_id,
  model,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Panner(n)) => n.set_distance_model(map_distance_to_js(model))
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_get_scalar(
  self,
  ctx_id,
  node_id,
  prop,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Panner(n)) =>
      match prop {
        "refDistance" => n.ref_distance()
        "maxDistance" => n.max_distance()
        "rolloffFactor" => n.rolloff_factor()
        "coneInnerAngle" => n.cone_inner_angle()
        "coneOuterAngle" => n.cone_outer_angle()
        "coneOuterGain" => n.cone_outer_gain()
        _ => 0.0
      }
    _ => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_set_scalar(
  self,
  ctx_id,
  node_id,
  prop,
  value,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Panner(n)) =>
      match prop {
        "refDistance" => {
          if value < 0.0 {
            raise @WebAudio.AudioError::RangeError("refDistance must be >= 0")
          }
          n.set_ref_distance(value)
        }
        "maxDistance" => {
          if value <= 0.0 {
            raise @WebAudio.AudioError::RangeError("maxDistance must be > 0")
          }
          n.set_max_distance(value)
        }
        "rolloffFactor" => {
          if value < 0.0 {
            raise @WebAudio.AudioError::RangeError("rolloffFactor must be >= 0")
          }
          n.set_rolloff_factor(value)
        }
        "coneInnerAngle" => n.set_cone_inner_angle(value)
        "coneOuterAngle" => n.set_cone_outer_angle(value)
        "coneOuterGain" => {
          if value < 0.0 || value > 1.0 {
            raise @WebAudio.AudioError::InvalidState(
              "coneOuterGain must be in 0..=1",
            )
          }
          n.set_cone_outer_gain(value)
        }
        _ => ()
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn compressor_reduction(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Compressor(n)) => n.reduction()
    _ => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_fft_size(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.fft_size()
    _ => 2048
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_set_fft_size(
  self,
  ctx_id,
  node_id,
  size,
) {
  if size < 32 || size > 32768 || (size & (size - 1)) != 0 {
    raise @WebAudio.AudioError::IndexSize(
      "AnalyserNode fftSize must be a power of 2 in 32..=32768",
    )
  }
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.set_fft_size(size)
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_min_decibels(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.min_decibels()
    _ => -100.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_set_min_decibels(
  self,
  ctx_id,
  node_id,
  value,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => {
      if value >= n.max_decibels() {
        raise @WebAudio.AudioError::IndexSize(
          "minDecibels must be < maxDecibels",
        )
      }
      n.set_min_decibels(value)
    }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_max_decibels(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.max_decibels()
    _ => -30.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_set_max_decibels(
  self,
  ctx_id,
  node_id,
  value,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => {
      if value <= n.min_decibels() {
        raise @WebAudio.AudioError::IndexSize(
          "maxDecibels must be > minDecibels",
        )
      }
      n.set_max_decibels(value)
    }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_smoothing(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.smoothing_time_constant()
    _ => 0.8
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_set_smoothing(
  self,
  ctx_id,
  node_id,
  value,
) {
  if value < 0.0 || value > 1.0 {
    raise @WebAudio.AudioError::IndexSize(
      "smoothingTimeConstant must be in 0..=1",
    )
  }
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.set_smoothing_time_constant(value)
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_float_time(
  self,
  ctx_id,
  node_id,
  out,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) =>
      n.get_float_time_domain_data_floats(out) catch {
        _ => ()
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_byte_time(
  self,
  ctx_id,
  node_id,
  out,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.get_byte_time_domain_data(out) catch { _ => () }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_float_freq(
  self,
  ctx_id,
  node_id,
  out,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) =>
      n.get_float_frequency_data_floats(out) catch {
        _ => ()
      }
    _ => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_byte_freq(
  self,
  ctx_id,
  node_id,
  out,
) {
  match self.get_node(ctx_id, node_id) {
    Some(Analyser(n)) => n.get_byte_frequency_data(out) catch { _ => () }
    _ => ()
  }
}

// ============================================================================
// BrowserAudioOutputDriver (SoftwareAudioBackend -> Browser AudioContext PCM)
// ============================================================================

///|
priv struct BrowserPcmRing {
  channels : Int32
  cap : Int32
  ring : FixedArray[Float]
  mut read_pos : Int32
  mut write_pos : Int32
  mut buffered : Int32
  mut closed : Bool
}

///|
/// Browser live PCM stream handle implementing `@WebAudio.AudioOutputStreamHandle`.
pub struct BrowserAudioOutputStream {
  priv ctx : @JsAudio.AudioContext
  priv proc : @JsRuntime.Any?
  priv state : BrowserPcmRing
}

///|
fn open_browser_pcm_stream(
  sample_rate : Double,
  channels : Int32,
  frames_per_buffer : Int32,
) -> BrowserAudioOutputStream raise @WebAudio.AudioError {
  let ctx = create_live_js_ctx(sample_rate, channels)
  let ch = if channels < 1 { 2 } else { channels }
  let cap = if frames_per_buffer * 16 > 16384 {
    frames_per_buffer * 16
  } else {
    16384
  }
  let state : BrowserPcmRing = {
    channels: ch,
    cap,
    ring: FixedArray::make(cap * ch, Float::from_double(0.0)),
    read_pos: 0,
    write_pos: 0,
    buffered: 0,
    closed: false,
  }
  let ctx_any = ctx.as_any()
  let proc : @JsRuntime.Any? = if @JsRuntime.js_typeof(
      ctx_any.get("createScriptProcessor"),
    ) ==
    "function" {
    let p = ctx_any.call_method("createScriptProcessor", [
      @JsRuntime.any(1024),
      @JsRuntime.any(0),
      @JsRuntime.any(ch),
    ]) catch {
      _ => @JsRuntime.undefined()
    }
    if !@JsRuntime.is_nullish(p) {
      let ch_scratch_ref : Ref[Array[FixedArray[Float]]] = { val: [], }
      let on_proc = @JsRuntime.from_fn1(fn(ev : @JsRuntime.Any) {
        let out_any = ev.get("outputBuffer")
        if @JsRuntime.is_nullish(out_any) {
          return
        }
        let out : @JsAudio.AudioBuffer = @JsRuntime.from_any(out_any)
        let n = out.length()
        let out_ch = out.number_of_channels()
        if out_ch <= 0 || n <= 0 {
          return
        }
        let mut scratch = ch_scratch_ref.val
        if scratch.length() != out_ch || scratch[0].length() != n {
          scratch = Array::makei(out_ch, fn(_) {
            FixedArray::make(n, Float::from_double(0.0))
          })
          ch_scratch_ref.val = scratch
        }
        let ch_data : Array[@ArrayBuffer.Float32Array] = []
        for c = 0; c < out_ch; c = c + 1 {
          let arr = out.get_channel_data(c) catch { _ => return }
          ch_data.push(arr)
        }
        for i = 0; i < n; i = i + 1 {
          if state.buffered > 0 && !state.closed {
            let base = state.read_pos * state.channels
            for c = 0; c < out_ch; c = c + 1 {
              scratch[c][i] = if c < state.channels {
                state.ring[base + c]
              } else {
                Float::from_double(0.0)
              }
            }
            state.read_pos = (state.read_pos + 1) % state.cap
            state.buffered -= 1
          } else {
            for c = 0; c < out_ch; c = c + 1 {
              scratch[c][i] = Float::from_double(0.0)
            }
          }
        }
        for c = 0; c < out_ch; c = c + 1 {
          @JsRuntime.float32_array_copy_from_floats(
            ch_data[c].as_any(),
            scratch[c],
            0,
          )
        }
      })
      p.set("onaudioprocess", on_proc)
      ignore(
        p.call_method("connect", [ctx.destination().as_any()]) catch {
          _ => @JsRuntime.undefined()
        },
      )
      Some(p)
    } else {
      None
    }
  } else {
    None
  }
  { ctx, proc, state, }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn start(
  self,
) {
  @JsRuntime.run_async(async fn() { self.ctx.resume_() catch { _ => () } })
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn suspend(
  self,
) {
  @JsRuntime.run_async(async fn() { self.ctx.suspend() catch { _ => () } })
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn resume_(
  self,
) {
  @JsRuntime.run_async(async fn() { self.ctx.resume_() catch { _ => () } })
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn close(
  self,
) {
  self.state.closed = true
  match self.proc {
    Some(p) => {
      p.set("onaudioprocess", @JsRuntime.null())
      ignore(
        p.call_method("disconnect", []) catch {
          _ => @JsRuntime.undefined()
        },
      )
    }
    None => ()
  }
  @JsRuntime.run_async(async fn() { self.ctx.close() catch { _ => () } })
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  if self.state.closed || self.state.channels <= 0 {
    return 0
  }
  let ch = self.state.channels
  let frame_bytes = ch * 4
  let frames = pcm_le.length() / frame_bytes
  let free = self.state.cap - self.state.buffered
  let n = if frames < free { frames } else { free }
  for i = 0; i < n; i = i + 1 {
    let base = self.state.write_pos * ch
    for c = 0; c < ch; c = c + 1 {
      let off = (i * ch + c) * 4
      let bits = pcm_le[off].to_uint() |
        (pcm_le[off + 1].to_uint() << 8) |
        (pcm_le[off + 2].to_uint() << 16) |
        (pcm_le[off + 3].to_uint() << 24)
      self.state.ring[base + c] = Float::reinterpret_from_uint(bits)
    }
    self.state.write_pos = (self.state.write_pos + 1) % self.state.cap
    self.state.buffered += 1
  }
  n
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if self.state.closed || self.state.channels <= 0 || frame_count <= 0 {
    return 0
  }
  let ch = self.state.channels
  let max_frames = samples.length() / ch
  let frames = if frame_count < max_frames { frame_count } else { max_frames }
  let free = self.state.cap - self.state.buffered
  let n = if frames < free { frames } else { free }
  if n <= 0 {
    return 0
  }
  for i = 0; i < n; i = i + 1 {
    let base = self.state.write_pos * ch
    let src_base = i * ch
    for c = 0; c < ch; c = c + 1 {
      self.state.ring[base + c] = samples[src_base + c]
    }
    self.state.write_pos = (self.state.write_pos + 1) % self.state.cap
    self.state.buffered += 1
  }
  n
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn available_write_frames(
  self,
) {
  if self.state.closed {
    return 0
  }
  let free = self.state.cap - self.state.buffered
  if free > 0 {
    free
  } else {
    0
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn buffered_frames(
  self,
) {
  if self.state.closed {
    return 0
  }
  if self.state.buffered > 0 {
    self.state.buffered
  } else {
    0
  }
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn current_time_seconds(
  self,
) {
  self.ctx.current_time()
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn output_latency_seconds(
  self,
) {
  match self.ctx.output_latency_opt() {
    Some(v) if v > 0.0 => v
    _ =>
      match self.ctx.base_latency_opt() {
        Some(v) if v > 0.0 => v
        _ => 0.02
      }
  }
}

///|
/// Browser PCM output driver implementing `@WebAudio.AudioOutputDriver`.
pub struct BrowserAudioOutputDriver {}

///|
/// Create a `BrowserAudioOutputDriver`.
pub fn BrowserAudioOutputDriver::new() -> BrowserAudioOutputDriver {
  BrowserAudioOutputDriver::{ }
}

///|
pub impl @WebAudio.AudioOutputDriver for BrowserAudioOutputDriver with fn is_supported(
  _self,
) {
  is_available()
}

///|
pub impl @WebAudio.AudioOutputDriver for BrowserAudioOutputDriver with fn backend_name(
  _self,
) {
  "webaudio-browser"
}

///|
pub impl @WebAudio.AudioOutputDriver for BrowserAudioOutputDriver with fn open_stream(
  _self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  if !is_available() {
    raise @WebAudio.AudioError::NotSupported(
      "Browser Web Audio API is not available",
    )
  }
  open_browser_pcm_stream(sample_rate, channels, frames_per_buffer)
}

///|
/// Request a browser microphone `@Media.MediaStream` via `navigator.mediaDevices.getUserMedia({ audio: true })`.
pub async fn open_microphone_stream() -> @Media.MediaStream raise @WebAudio.AudioError {
  let nav = @Window.navigator() catch {
    err => raise js_err_to_audio_error(err)
  }
  let devices = @Media.navigator_media_devices(nav) catch {
    err => raise js_err_to_audio_error(err)
  }
  if @JsRuntime.is_nullish(devices.as_any()) {
    raise @WebAudio.AudioError::NotSupported(
      "navigator.mediaDevices is unavailable (requires secure context)",
    )
  }
  devices.get_user_media(audio=@JsRuntime.as_any(true)) catch {
    err => raise js_err_to_audio_error(err)
  }
}

///|
/// Browser `AudioCodecDriver` decoding WAV synchronously (use async `AudioContext::decode_audio_data` for MP3/AAC/OGG/FLAC in browsers).
pub struct BrowserAudioCodec {}

///|
/// Create a `BrowserAudioCodec`.
pub fn BrowserAudioCodec::new() -> BrowserAudioCodec {
  BrowserAudioCodec::{ }
}

///|
pub impl @WebAudio.AudioCodecDriver for BrowserAudioCodec with fn codec_backend_name(
  _self,
) {
  "browser-webaudio"
}

///|
pub impl @WebAudio.AudioCodecDriver for BrowserAudioCodec with fn decode_audio_bytes(
  _self,
  data,
) {
  @WebAudio.decode_wav_bytes(data)
}

///|
pub extend BrowserAudioCodec with @WebAudio.AudioCodecDriver::{
  codec_backend_name,
  decode_audio_bytes,
}

///|
/// Browser microphone `AudioInputDriver` descriptor (browser microphone capture is async via `open_microphone_stream()`).
pub struct BrowserAudioInputDriver {}

///|
/// Create a `BrowserAudioInputDriver`.
pub fn BrowserAudioInputDriver::new() -> BrowserAudioInputDriver {
  BrowserAudioInputDriver::{ }
}

///|
pub impl @WebAudio.AudioInputDriver for BrowserAudioInputDriver with fn is_input_supported(
  _self,
) {
  false
}

///|
pub impl @WebAudio.AudioInputDriver for BrowserAudioInputDriver with fn input_backend_name(
  _self,
) {
  "browser-mediadevices"
}

///|
pub impl @WebAudio.AudioInputDriver for BrowserAudioInputDriver with fn open_input_stream(
  _self,
  _sample_rate,
  _channels,
  _frames_per_buffer,
) {
  raise @WebAudio.AudioError::NotSupported(
    "Browser microphone capture requires async open_microphone_stream()",
  )
}

///|
pub extend BrowserAudioInputDriver with @WebAudio.AudioInputDriver::{
  is_input_supported,
  input_backend_name,
  open_input_stream,
}
