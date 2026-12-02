///|
/// - **Overlay**: higher-order
///
/// Browser W3C Web Audio 1.1 backend (`BrowserAudioBackend`) and live PCM
/// output driver (`BrowserAudioOutputDriver`) targeting `window.AudioContext`
/// and `window.OfflineAudioContext` on the JS target.

///|
#external
priv type JsHandle

///|
extern "js" fn js_webaudio_available() -> Bool =
  #|() => {
  #|  const g = globalThis;
  #|  return typeof (g.AudioContext || g.webkitAudioContext) === 'function'
  #|      || typeof (g.OfflineAudioContext || g.webkitOfflineAudioContext) === 'function';
  #|}

///|
extern "js" fn js_create_live_ctx(
  sample_rate : Double,
  channels : Int32,
) -> JsHandle =
  #|(sr, ch) => {
  #|  const Ctor = globalThis.AudioContext || globalThis.webkitAudioContext;
  #|  if (typeof Ctor !== 'function') throw new Error('AudioContext is not available');
  #|  let ctx;
  #|  try { ctx = new Ctor({ sampleRate: sr }); } catch (_) { ctx = new Ctor(); }
  #|  try {
  #|    if (ctx.destination && ch > 0 && ch <= (ctx.destination.maxChannelCount || 2)) {
  #|      ctx.destination.channelCount = ch;
  #|    }
  #|  } catch (_) {}
  #|  return ctx;
  #|}

///|
extern "js" fn js_create_offline_ctx(
  channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> JsHandle =
  #|(ch, len, sr) => {
  #|  const Ctor = globalThis.OfflineAudioContext || globalThis.webkitOfflineAudioContext;
  #|  if (typeof Ctor !== 'function') throw new Error('OfflineAudioContext is not available');
  #|  return new Ctor(ch, len, sr);
  #|}

///|
extern "js" fn js_ctx_sample_rate(ctx : JsHandle) -> Double =
  #|(ctx) => Number(ctx.sampleRate || 48000)

///|
extern "js" fn js_ctx_channels(ctx : JsHandle) -> Int32 =
  #|(ctx) => Number((ctx.destination && ctx.destination.channelCount) || 2) | 0

///|
extern "js" fn js_ctx_state(ctx : JsHandle) -> Int32 =
  #|(ctx) => {
  #|  const s = String(ctx.state || 'suspended');
  #|  if (s === 'running') return 1;
  #|  if (s === 'closed') return 2;
  #|  return 0;
  #|}

///|
extern "js" fn js_ctx_current_time(ctx : JsHandle) -> Double =
  #|(ctx) => Number(ctx.currentTime || 0)

///|
extern "js" fn js_ctx_base_latency(ctx : JsHandle) -> Double =
  #|(ctx) => Number(ctx.baseLatency || 0)

///|
extern "js" fn js_ctx_output_latency(ctx : JsHandle) -> Double =
  #|(ctx) => Number(ctx.outputLatency || 0)

///|
extern "js" fn js_ctx_destination(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.destination

///|
extern "js" fn js_ctx_set_state(
  ctx : JsHandle,
  target : Int32,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(ctx, target, onOk, onErr) => {
  #|  try {
  #|    let p;
  #|    if (target === 0 && typeof ctx.suspend === 'function') p = ctx.suspend();
  #|    else if (target === 1 && typeof ctx.resume === 'function') p = ctx.resume();
  #|    else if (target === 2 && typeof ctx.close === 'function') p = ctx.close();
  #|    else { onOk(); return; }
  #|    if (p && typeof p.then === 'function') {
  #|      p.then(() => onOk(), (e) => onErr(String(e && e.message ? e.message : e)));
  #|    } else {
  #|      onOk();
  #|    }
  #|  } catch (e) {
  #|    onErr(String(e && e.message ? e.message : e));
  #|  }
  #|}

///|
extern "js" fn js_ctx_start_rendering(
  ctx : JsHandle,
  on_ok : (JsHandle) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(ctx, onOk, onErr) => {
  #|  try {
  #|    const p = ctx.startRendering();
  #|    if (p && typeof p.then === 'function') {
  #|      p.then((buf) => onOk(buf), (e) => onErr(String(e && e.message ? e.message : e)));
  #|    } else {
  #|      ctx.oncomplete = (ev) => onOk(ev.renderedBuffer);
  #|    }
  #|  } catch (e) {
  #|    onErr(String(e && e.message ? e.message : e));
  #|  }
  #|}

///|
extern "js" fn js_ctx_decode_audio_data(
  ctx : JsHandle,
  bytes : Bytes,
  on_ok : (JsHandle) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(ctx, bytes, onOk, onErr) => {
  #|  try {
  #|    const u8 = new Uint8Array(bytes.length);
  #|    for (let i = 0; i < bytes.length; i++) u8[i] = bytes[i];
  #|    let settled = false;
  #|    const ok = (b) => { if (!settled) { settled = true; onOk(b); } };
  #|    const err = (e) => { if (!settled) { settled = true; onErr(String(e && e.message ? e.message : e)); } };
  #|    const p = ctx.decodeAudioData(u8.buffer, ok, err);
  #|    if (p && typeof p.then === 'function') p.then(ok, err);
  #|  } catch (e) {
  #|    onErr(String(e && e.message ? e.message : e));
  #|  }
  #|}

///|
extern "js" fn js_buf_channels(buf : JsHandle) -> Int32 =
  #|(b) => Number(b.numberOfChannels || 1) | 0

///|
extern "js" fn js_buf_length(buf : JsHandle) -> Int32 =
  #|(b) => Number(b.length || 0) | 0

///|
extern "js" fn js_buf_sample_rate(buf : JsHandle) -> Double =
  #|(b) => Number(b.sampleRate || 48000)

///|
extern "js" fn js_buf_copy_channel_out(
  buf : JsHandle,
  ch : Int32,
  dst : FixedArray[Float],
) -> Unit =
  #|(b, ch, dst) => {
  #|  const src = b.getChannelData(ch);
  #|  const n = Math.min(src.length, dst.length);
  #|  for (let i = 0; i < n; i++) dst[i] = Math.fround(src[i]);
  #|}

///|
extern "js" fn js_create_audio_buffer(
  ctx : JsHandle,
  channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> JsHandle =
  #|(ctx, ch, len, sr) => ctx.createBuffer(ch, len, sr)

///|
extern "js" fn js_buf_copy_channel_in(
  buf : JsHandle,
  ch : Int32,
  src : FixedArray[Float],
) -> Unit =
  #|(b, ch, src) => {
  #|  const dst = b.getChannelData(ch);
  #|  const n = Math.min(src.length, dst.length);
  #|  for (let i = 0; i < n; i++) dst[i] = src[i];
  #|}

///|
extern "js" fn js_create_gain(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createGain()

///|
extern "js" fn js_create_constant_source(ctx : JsHandle) -> JsHandle =
  #|(ctx) => typeof ctx.createConstantSource === 'function' ? ctx.createConstantSource() : new ConstantSourceNode(ctx)

///|
extern "js" fn js_create_oscillator(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createOscillator()

///|
extern "js" fn js_create_buffer_source(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createBufferSource()

///|
extern "js" fn js_create_biquad_filter(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createBiquadFilter()

///|
extern "js" fn js_create_iir_filter(
  ctx : JsHandle,
  ff : FixedArray[Double],
  fb : FixedArray[Double],
) -> JsHandle =
  #|(ctx, ff, fb) => {
  #|  const ffa = Array.from(ff);
  #|  const fba = Array.from(fb);
  #|  return typeof ctx.createIIRFilter === 'function'
  #|    ? ctx.createIIRFilter(ffa, fba)
  #|    : new IIRFilterNode(ctx, { feedforward: ffa, feedback: fba });
  #|}

///|
extern "js" fn js_create_delay(ctx : JsHandle, max_delay : Double) -> JsHandle =
  #|(ctx, m) => ctx.createDelay(m)

///|
extern "js" fn js_create_wave_shaper(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createWaveShaper()

///|
extern "js" fn js_create_convolver(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createConvolver()

///|
extern "js" fn js_create_stereo_panner(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createStereoPanner()

///|
extern "js" fn js_create_panner(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createPanner()

///|
extern "js" fn js_create_compressor(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createDynamicsCompressor()

///|
extern "js" fn js_create_analyser(ctx : JsHandle) -> JsHandle =
  #|(ctx) => ctx.createAnalyser()

///|
extern "js" fn js_create_splitter(ctx : JsHandle, outputs : Int32) -> JsHandle =
  #|(ctx, n) => ctx.createChannelSplitter(n)

///|
extern "js" fn js_create_merger(ctx : JsHandle, inputs : Int32) -> JsHandle =
  #|(ctx, n) => ctx.createChannelMerger(n)

///|
extern "js" fn js_connect_node(
  src : JsHandle,
  dst : JsHandle,
  output : Int32,
  input : Int32,
) -> Unit =
  #|(s, d, o, i) => { s.connect(d, o, i); }

///|
extern "js" fn js_connect_param(
  src : JsHandle,
  param : JsHandle,
  output : Int32,
) -> Unit =
  #|(s, p, o) => { s.connect(p, o); }

///|
extern "js" fn js_disconnect_all(src : JsHandle) -> Unit =
  #|(s) => { try { s.disconnect(); } catch (_) {} }

///|
extern "js" fn js_disconnect_output(src : JsHandle, output : Int32) -> Unit =
  #|(s, o) => { try { s.disconnect(o); } catch (_) {} }

///|
extern "js" fn js_disconnect_node(
  src : JsHandle,
  dst : JsHandle,
  output : Int32,
  input : Int32,
) -> Unit =
  #|(s, d, o, i) => { try { s.disconnect(d, o, i); } catch (_) {} }

///|
extern "js" fn js_disconnect_param(
  src : JsHandle,
  param : JsHandle,
  output : Int32,
) -> Unit =
  #|(s, p, o) => { try { s.disconnect(p, o); } catch (_) {} }

///|
extern "js" fn js_node_channel_count(node : JsHandle) -> Int32 =
  #|(n) => Number(n.channelCount || 2) | 0

///|
extern "js" fn js_node_set_channel_count(
  node : JsHandle,
  count : Int32,
) -> Unit =
  #|(n, c) => { n.channelCount = c; }

///|
extern "js" fn js_node_set_channel_count_mode(
  node : JsHandle,
  mode : String,
) -> Unit =
  #|(n, m) => { n.channelCountMode = m; }

///|
extern "js" fn js_node_set_channel_interpretation(
  node : JsHandle,
  interp : String,
) -> Unit =
  #|(n, v) => { n.channelInterpretation = v; }

///|
extern "js" fn js_get_node_param(node : JsHandle, name : String) -> JsHandle =
  #|(n, name) => {
  #|  const p = n[name];
  #|  if (p) return p;
  #|  return { value: 0, automationRate: 'a-rate',
  #|    setValueAtTime(){}, linearRampToValueAtTime(){}, exponentialRampToValueAtTime(){},
  #|    setTargetAtTime(){}, setValueCurveAtTime(){}, cancelScheduledValues(){}, cancelAndHoldAtTime(){} };
  #|}

///|
extern "js" fn js_get_listener_param(ctx : JsHandle, name : String) -> JsHandle =
  #|(ctx, name) => {
  #|  const l = ctx.listener;
  #|  if (l && l[name] && typeof l[name].setValueAtTime === 'function') return l[name];
  #|  const state = l.__mbtState || (l.__mbtState = {
  #|    positionX: 0, positionY: 0, positionZ: 0,
  #|    forwardX: 0, forwardY: 0, forwardZ: -1,
  #|    upX: 0, upY: 1, upZ: 0
  #|  });
  #|  const sync = () => {
  #|    if (typeof l.setPosition === 'function') l.setPosition(state.positionX, state.positionY, state.positionZ);
  #|    if (typeof l.setOrientation === 'function') l.setOrientation(state.forwardX, state.forwardY, state.forwardZ, state.upX, state.upY, state.upZ);
  #|  };
  #|  return {
  #|    get value() { return state[name] || 0; },
  #|    set value(v) { state[name] = v; sync(); },
  #|    automationRate: 'a-rate',
  #|    setValueAtTime(v) { state[name] = v; sync(); },
  #|    linearRampToValueAtTime(v) { state[name] = v; sync(); },
  #|    exponentialRampToValueAtTime(v) { state[name] = v; sync(); },
  #|    setTargetAtTime(v) { state[name] = v; sync(); },
  #|    setValueCurveAtTime(vs) { if (vs.length) { state[name] = vs[vs.length - 1]; sync(); } },
  #|    cancelScheduledValues() {},
  #|    cancelAndHoldAtTime() {}
  #|  };
  #|}

///|
extern "js" fn js_param_get_value(p : JsHandle) -> Double =
  #|(p) => Number(p.value)

///|
extern "js" fn js_param_set_value(p : JsHandle, v : Double) -> Unit =
  #|(p, v) => { p.value = v; }

///|
extern "js" fn js_param_get_rate(p : JsHandle) -> Int32 =
  #|(p) => String(p.automationRate || 'a-rate') === 'k-rate' ? 1 : 0

///|
extern "js" fn js_param_set_rate(p : JsHandle, rate : Int32) -> Unit =
  #|(p, r) => { try { p.automationRate = r === 1 ? 'k-rate' : 'a-rate'; } catch (_) {} }

///|
extern "js" fn js_param_set_value_at_time(
  p : JsHandle,
  v : Double,
  t : Double,
) -> String =
  #|(p, v, t) => { try { p.setValueAtTime(v, t); return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_param_linear_ramp(
  p : JsHandle,
  v : Double,
  t : Double,
) -> String =
  #|(p, v, t) => { try { p.linearRampToValueAtTime(v, t); return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_param_exp_ramp(
  p : JsHandle,
  v : Double,
  t : Double,
) -> String =
  #|(p, v, t) => { try { p.exponentialRampToValueAtTime(v, t); return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_param_set_target(
  p : JsHandle,
  v : Double,
  t : Double,
  tc : Double,
) -> String =
  #|(p, v, t, tc) => { try { p.setTargetAtTime(v, t, tc); return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_param_set_curve(
  p : JsHandle,
  vals : FixedArray[Double],
  t : Double,
  dur : Double,
) -> String =
  #|(p, vals, t, dur) => {
  #|  try {
  #|    const f32 = new Float32Array(vals.length);
  #|    for (let i = 0; i < vals.length; i++) f32[i] = vals[i];
  #|    p.setValueCurveAtTime(f32, t, dur);
  #|    return '';
  #|  } catch (e) { return String(e); }
  #|}

///|
extern "js" fn js_param_cancel(p : JsHandle, t : Double) -> String =
  #|(p, t) => { try { p.cancelScheduledValues(t); return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_param_cancel_and_hold(p : JsHandle, t : Double) -> String =
  #|(p, t) => {
  #|  try {
  #|    if (typeof p.cancelAndHoldAtTime === 'function') p.cancelAndHoldAtTime(t);
  #|    else p.cancelScheduledValues(t);
  #|    return '';
  #|  } catch (e) { return String(e); }
  #|}

///|
extern "js" fn js_source_start(
  node : JsHandle,
  is_buf_src : Bool,
  when : Double,
  offset : Double,
  has_duration : Bool,
  duration : Double,
) -> String =
  #|(n, isBuf, when, off, hasDur, dur) => {
  #|  try {
  #|    if (isBuf) {
  #|      if (hasDur) n.start(when, off, dur);
  #|      else if (off > 0) n.start(when, off);
  #|      else n.start(when);
  #|    } else {
  #|      n.start(when);
  #|    }
  #|    return '';
  #|  } catch (e) { return String(e); }
  #|}

///|
extern "js" fn js_source_stop(node : JsHandle, when : Double) -> String =
  #|(n, when) => { try { n.stop(when); return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_osc_get_type(node : JsHandle) -> String =
  #|(n) => String(n.type || 'sine')

///|
extern "js" fn js_osc_set_type(node : JsHandle, ty : String) -> Unit =
  #|(n, t) => { n.type = t; }

///|
extern "js" fn js_osc_set_periodic_wave(
  ctx : JsHandle,
  node : JsHandle,
  real : FixedArray[Double],
  imag : FixedArray[Double],
  disable_norm : Bool,
) -> String =
  #|(ctx, n, real, imag, dn) => {
  #|  try {
  #|    const r = new Float32Array(real.length);
  #|    const im = new Float32Array(imag.length);
  #|    for (let i = 0; i < real.length; i++) r[i] = real[i];
  #|    for (let i = 0; i < imag.length; i++) im[i] = imag[i];
  #|    const pw = ctx.createPeriodicWave(r, im, { disableNormalization: dn });
  #|    n.setPeriodicWave(pw);
  #|    return '';
  #|  } catch (e) { return String(e); }
  #|}

///|
extern "js" fn js_node_set_buffer(node : JsHandle, buf : JsHandle) -> Unit =
  #|(n, b) => { n.buffer = b; }

///|
extern "js" fn js_node_clear_buffer(node : JsHandle) -> Unit =
  #|(n) => { n.buffer = null; }

///|
extern "js" fn js_bufsrc_get_loop(node : JsHandle) -> Bool =
  #|(n) => Boolean(n.loop)

///|
extern "js" fn js_bufsrc_set_loop(node : JsHandle, v : Bool) -> Unit =
  #|(n, v) => { n.loop = v; }

///|
extern "js" fn js_bufsrc_get_loop_start(node : JsHandle) -> Double =
  #|(n) => Number(n.loopStart || 0)

///|
extern "js" fn js_bufsrc_set_loop_start(node : JsHandle, v : Double) -> Unit =
  #|(n, v) => { n.loopStart = v; }

///|
extern "js" fn js_bufsrc_get_loop_end(node : JsHandle) -> Double =
  #|(n) => Number(n.loopEnd || 0)

///|
extern "js" fn js_bufsrc_set_loop_end(node : JsHandle, v : Double) -> Unit =
  #|(n, v) => { n.loopEnd = v; }

///|
extern "js" fn js_biquad_get_type(node : JsHandle) -> String =
  #|(n) => String(n.type || 'lowpass')

///|
extern "js" fn js_biquad_set_type(node : JsHandle, ty : String) -> Unit =
  #|(n, t) => { n.type = t; }

///|
extern "js" fn js_filter_get_freq_resp(
  node : JsHandle,
  freqs : FixedArray[Float],
  mag : FixedArray[Float],
  phase : FixedArray[Float],
) -> String =
  #|(n, freqs, mag, phase) => {
  #|  try {
  #|    const len = freqs.length;
  #|    const f = new Float32Array(len);
  #|    const m = new Float32Array(len);
  #|    const p = new Float32Array(len);
  #|    for (let i = 0; i < len; i++) f[i] = freqs[i];
  #|    n.getFrequencyResponse(f, m, p);
  #|    for (let i = 0; i < len; i++) {
  #|      mag[i] = Math.fround(m[i]);
  #|      phase[i] = Math.fround(p[i]);
  #|    }
  #|    return '';
  #|  } catch (e) { return String(e); }
  #|}

///|
extern "js" fn js_ws_set_curve(
  node : JsHandle,
  curve : FixedArray[Float],
) -> String =
  #|(n, c) => {
  #|  try {
  #|    const f = new Float32Array(c.length);
  #|    for (let i = 0; i < c.length; i++) f[i] = c[i];
  #|    n.curve = f;
  #|    return '';
  #|  } catch (e) { return String(e); }
  #|}

///|
extern "js" fn js_ws_clear_curve(node : JsHandle) -> Unit =
  #|(n) => { n.curve = null; }

///|
extern "js" fn js_ws_get_oversample(node : JsHandle) -> String =
  #|(n) => String(n.oversample || 'none')

///|
extern "js" fn js_ws_set_oversample(node : JsHandle, mode : String) -> Unit =
  #|(n, m) => { n.oversample = m; }

///|
extern "js" fn js_conv_get_normalize(node : JsHandle) -> Bool =
  #|(n) => Boolean(n.normalize)

///|
extern "js" fn js_conv_set_normalize(node : JsHandle, v : Bool) -> Unit =
  #|(n, v) => { n.normalize = v; }

///|
extern "js" fn js_panner_get_model(node : JsHandle) -> String =
  #|(n) => String(n.panningModel || 'equalpower')

///|
extern "js" fn js_panner_set_model(node : JsHandle, m : String) -> Unit =
  #|(n, m) => { n.panningModel = m; }

///|
extern "js" fn js_panner_get_dist_model(node : JsHandle) -> String =
  #|(n) => String(n.distanceModel || 'inverse')

///|
extern "js" fn js_panner_set_dist_model(node : JsHandle, m : String) -> Unit =
  #|(n, m) => { n.distanceModel = m; }

///|
extern "js" fn js_panner_get_scalar(node : JsHandle, prop : String) -> Double =
  #|(n, p) => Number(n[p] || 0)

///|
extern "js" fn js_panner_set_scalar(
  node : JsHandle,
  prop : String,
  v : Double,
) -> String =
  #|(n, p, v) => { try { n[p] = v; return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_comp_reduction(node : JsHandle) -> Double =
  #|(n) => Number(n.reduction || 0)

///|
extern "js" fn js_analyser_get_int(node : JsHandle, prop : String) -> Int32 =
  #|(n, p) => Number(n[p] || 0) | 0

///|
extern "js" fn js_analyser_set_int(
  node : JsHandle,
  prop : String,
  v : Int32,
) -> String =
  #|(n, p, v) => { try { n[p] = v; return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_analyser_get_num(node : JsHandle, prop : String) -> Double =
  #|(n, p) => Number(n[p] || 0)

///|
extern "js" fn js_analyser_set_num(
  node : JsHandle,
  prop : String,
  v : Double,
) -> String =
  #|(n, p, v) => { try { n[p] = v; return ''; } catch (e) { return String(e); } }

///|
extern "js" fn js_analyser_float_time(
  node : JsHandle,
  out : FixedArray[Float],
) -> Unit =
  #|(n, out) => {
  #|  const a = new Float32Array(out.length);
  #|  n.getFloatTimeDomainData(a);
  #|  for (let i = 0; i < out.length; i++) out[i] = Math.fround(a[i]);
  #|}

///|
extern "js" fn js_analyser_byte_time(
  node : JsHandle,
  out : FixedArray[Byte],
) -> Unit =
  #|(n, out) => {
  #|  const a = new Uint8Array(out.length);
  #|  n.getByteTimeDomainData(a);
  #|  for (let i = 0; i < out.length; i++) out[i] = a[i];
  #|}

///|
extern "js" fn js_analyser_float_freq(
  node : JsHandle,
  out : FixedArray[Float],
) -> Unit =
  #|(n, out) => {
  #|  const a = new Float32Array(out.length);
  #|  n.getFloatFrequencyData(a);
  #|  for (let i = 0; i < out.length; i++) out[i] = Math.fround(a[i]);
  #|}

///|
extern "js" fn js_analyser_byte_freq(
  node : JsHandle,
  out : FixedArray[Byte],
) -> Unit =
  #|(n, out) => {
  #|  const a = new Uint8Array(out.length);
  #|  n.getByteFrequencyData(a);
  #|  for (let i = 0; i < out.length; i++) out[i] = a[i];
  #|}

///|
fn js_buf_to_mbt(
  js_buf : JsHandle,
) -> @WebAudio.AudioBuffer raise @WebAudio.AudioError {
  let ch = js_buf_channels(js_buf)
  let len = js_buf_length(js_buf)
  let sr = js_buf_sample_rate(js_buf)
  let out = @WebAudio.AudioBuffer::new(
    number_of_channels=ch,
    length=len,
    sample_rate=sr,
  )
  for c = 0; c < ch; c = c + 1 {
    let dst = out.get_channel_data(c)
    js_buf_copy_channel_out(js_buf, c, dst)
  }
  out
}

///|
fn mbt_buf_to_js(
  ctx : JsHandle,
  buf : @WebAudio.AudioBuffer,
) -> JsHandle raise @WebAudio.AudioError {
  let ch = buf.number_of_channels()
  let len = buf.length()
  let sr = buf.sample_rate()
  let js_buf = js_create_audio_buffer(ctx, ch, len, sr)
  for c = 0; c < ch; c = c + 1 {
    let src = buf.get_channel_data(c)
    js_buf_copy_channel_in(js_buf, c, src)
  }
  js_buf
}

///|
fn check_js_err(msg : String) -> Unit raise @WebAudio.AudioError {
  if msg.length() > 0 {
    raise @WebAudio.AudioError::InvalidState(msg)
  }
}

///|
/// Return `true` when browser W3C Web Audio API (`AudioContext` or `OfflineAudioContext`) is available.
pub fn is_available() -> Bool {
  @JsAudio.is_available() || js_webaudio_available()
}

///|
priv struct BrowserCtxSlot {
  ctx : JsHandle
  nodes : Array[JsHandle]
  is_buf_source : Array[Bool]
  node_buffers : Map[Int32, @WebAudio.AudioBuffer]
  params : Array[JsHandle]
  param_cache : Map[String, Int32]
}

///|
/// Browser W3C Web Audio 1.1 `AudioBackend` delegating directly to real browser
/// `AudioContext` and `OfflineAudioContext`.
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
  ctx : JsHandle,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  let dest = js_ctx_destination(ctx)
  self.contexts[id] = {
    ctx,
    nodes: [dest],
    is_buf_source: [false],
    node_buffers: {},
    params: [],
    param_cache: {},
  }
  id
}

///|
fn BrowserAudioBackend::add_node(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  node : JsHandle,
  is_buf_src~ : Bool = false,
) -> Int32 {
  match self.contexts.get(ctx_id) {
    None => -1
    Some(slot) => {
      let id = slot.nodes.length()
      slot.nodes.push(node)
      slot.is_buf_source.push(is_buf_src)
      id
    }
  }
}

///|
fn BrowserAudioBackend::get_node(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  node_id : Int32,
) -> JsHandle? {
  match self.contexts.get(ctx_id) {
    Some(slot) if node_id >= 0 && node_id < slot.nodes.length() =>
      Some(slot.nodes[node_id])
    _ => None
  }
}

///|
fn BrowserAudioBackend::get_param(
  self : BrowserAudioBackend,
  ctx_id : Int32,
  param_id : Int32,
) -> JsHandle? {
  match self.contexts.get(ctx_id) {
    Some(slot) if param_id >= 0 && param_id < slot.params.length() =>
      Some(slot.params[param_id])
    _ => None
  }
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
  let ctx = js_create_live_ctx(sample_rate, channels)
  self.register_ctx(ctx)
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
  let ctx = js_create_offline_ctx(channels, length, sample_rate)
  self.register_ctx(ctx)
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn destroy_context(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => {
      js_ctx_set_state(slot.ctx, 2, fn() { () }, fn(_) { () })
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
    Some(slot) => js_ctx_sample_rate(slot.ctx)
    None => 48000.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_channels(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => js_ctx_channels(slot.ctx)
    None => 2
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_state(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) =>
      match js_ctx_state(slot.ctx) {
        1 => @WebAudio.AudioContextState::Running
        2 => @WebAudio.AudioContextState::Closed
        _ => @WebAudio.AudioContextState::Suspended
      }
    None => @WebAudio.AudioContextState::Closed
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_current_time(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => js_ctx_current_time(slot.ctx)
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_base_latency(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => js_ctx_base_latency(slot.ctx)
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_output_latency(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => js_ctx_output_latency(slot.ctx)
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
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn context_set_state_cb(
  self,
  ctx_id,
  target,
  on_ok,
  on_err,
) {
  match self.contexts.get(ctx_id) {
    None => on_err(@WebAudio.AudioError::InvalidState("Unknown context"))
    Some(slot) => {
      let code = match target {
        @WebAudio.AudioContextState::Suspended => 0
        @WebAudio.AudioContextState::Running => 1
        @WebAudio.AudioContextState::Closed => 2
      }
      js_ctx_set_state(slot.ctx, code, on_ok, fn(msg) {
        on_err(@WebAudio.AudioError::InvalidState(msg))
      })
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
      js_ctx_start_rendering(
        slot.ctx,
        fn(js_buf) {
          try {
            let mbt = js_buf_to_mbt(js_buf)
            on_ok(mbt)
          } catch {
            e => on_err(e)
          }
        },
        fn(msg) { on_err(@WebAudio.AudioError::InvalidState(msg)) },
      )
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
    Some(slot) =>
      js_ctx_decode_audio_data(
        slot.ctx,
        data.to_owned(),
        fn(js_buf) {
          try {
            let mbt = js_buf_to_mbt(js_buf)
            on_ok(mbt)
          } catch {
            e => on_err(e)
          }
        },
        fn(msg) { on_err(@WebAudio.AudioError::EncodingError(msg)) },
      )
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_gain(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_gain(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_constant_source(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_constant_source(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_oscillator(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_oscillator(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_buffer_source(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) =>
      self.add_node(ctx_id, js_create_buffer_source(slot.ctx), is_buf_src=true)
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_biquad_filter(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_biquad_filter(slot.ctx))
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
      let ffa = FixedArray::makei(ff.length(), fn(i) { ff[i] })
      let fba = FixedArray::makei(fb.length(), fn(i) { fb[i] })
      self.add_node(ctx_id, js_create_iir_filter(slot.ctx, ffa, fba))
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
      self.add_node(ctx_id, js_create_delay(slot.ctx, max_delay_time))
    }
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_wave_shaper(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_wave_shaper(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_convolver(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_convolver(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_stereo_panner(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_stereo_panner(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_panner(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_panner(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_dynamics_compressor(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_compressor(slot.ctx))
    None => -1
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn create_analyser(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) => self.add_node(ctx_id, js_create_analyser(slot.ctx))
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
          "ChannelSplitter outputs out of range",
        )
      }
      self.add_node(ctx_id, js_create_splitter(slot.ctx, number_of_outputs))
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
          "ChannelMerger inputs out of range",
        )
      }
      self.add_node(ctx_id, js_create_merger(slot.ctx, number_of_inputs))
    }
  }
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
    (Some(s), Some(d)) => js_connect_node(s, d, output, input)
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
    (Some(s), Some(p)) => js_connect_param(s, p, output)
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
    Some(s) => js_disconnect_all(s)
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
    Some(s) => js_disconnect_output(s, output)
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
    (Some(s), Some(d)) => js_disconnect_node(s, d, output, input)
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
    (Some(s), Some(p)) => js_disconnect_param(s, p, output)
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
    Some(n) => js_node_channel_count(n)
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
    raise @WebAudio.AudioError::NotSupported("channel_count out of range")
  }
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_node_set_channel_count(n, count)
    None => ()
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
    Some(n) => {
      let s = match mode {
        @WebAudio.ChannelCountMode::Max => "max"
        @WebAudio.ChannelCountMode::ClampedMax => "clamped-max"
        @WebAudio.ChannelCountMode::Explicit => "explicit"
      }
      js_node_set_channel_count_mode(n, s)
    }
    None => ()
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
    Some(n) => {
      let s = match interp {
        @WebAudio.ChannelInterpretation::Speakers => "speakers"
        @WebAudio.ChannelInterpretation::Discrete => "discrete"
      }
      js_node_set_channel_interpretation(n, s)
    }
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
      let key = "n:\{node_id}:\{name}"
      match slot.param_cache.get(key) {
        Some(pid) => pid
        None =>
          if node_id >= 0 && node_id < slot.nodes.length() {
            let pid = slot.params.length()
            slot.params.push(js_get_node_param(slot.nodes[node_id], name))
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
      let key = "l:\{name}"
      match slot.param_cache.get(key) {
        Some(pid) => pid
        None => {
          let pid = slot.params.length()
          slot.params.push(js_get_listener_param(slot.ctx, name))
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
    Some(p) => js_param_get_value(p)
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
    Some(p) => js_param_set_value(p, value)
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
    Some(p) =>
      if js_param_get_rate(p) == 1 {
        @WebAudio.AutomationRate::KRate
      } else {
        @WebAudio.AutomationRate::ARate
      }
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
    Some(p) =>
      js_param_set_rate(
        p,
        match rate {
          @WebAudio.AutomationRate::KRate => 1
          @WebAudio.AutomationRate::ARate => 0
        },
      )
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
    Some(p) => check_js_err(js_param_set_value_at_time(p, value, start_time))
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
    Some(p) => check_js_err(js_param_linear_ramp(p, value, end_time))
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
    Some(p) => check_js_err(js_param_exp_ramp(p, value, end_time))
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
    Some(p) =>
      check_js_err(js_param_set_target(p, target, start_time, time_constant))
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
    Some(p) => {
      let arr = FixedArray::makei(values.length(), fn(i) { values[i] })
      check_js_err(js_param_set_curve(p, arr, start_time, duration))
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
    Some(p) => check_js_err(js_param_cancel(p, cancel_time))
    None => ()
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
    Some(p) => check_js_err(js_param_cancel_and_hold(p, cancel_time))
    None => ()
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
  match self.contexts.get(ctx_id) {
    Some(slot) if node_id >= 0 && node_id < slot.nodes.length() =>
      check_js_err(
        js_source_start(
          slot.nodes[node_id],
          slot.is_buf_source[node_id],
          when,
          offset,
          has_duration,
          duration,
        ),
      )
    _ => ()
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
    Some(n) => check_js_err(js_source_stop(n, when))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn osc_get_type(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      match js_osc_get_type(n) {
        "square" => @WebAudio.OscillatorType::Square
        "sawtooth" => @WebAudio.OscillatorType::Sawtooth
        "triangle" => @WebAudio.OscillatorType::Triangle
        "custom" => @WebAudio.OscillatorType::Custom
        _ => @WebAudio.OscillatorType::Sine
      }
    None => @WebAudio.OscillatorType::Sine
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
    Some(n) => {
      let s = match osc_type {
        @WebAudio.OscillatorType::Sine => "sine"
        @WebAudio.OscillatorType::Square => "square"
        @WebAudio.OscillatorType::Sawtooth => "sawtooth"
        @WebAudio.OscillatorType::Triangle => "triangle"
        @WebAudio.OscillatorType::Custom => return
      }
      js_osc_set_type(n, s)
    }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn osc_set_periodic_wave(
  self,
  ctx_id,
  node_id,
  wave,
) {
  match self.contexts.get(ctx_id) {
    Some(slot) if node_id >= 0 && node_id < slot.nodes.length() => {
      let rv = wave.real()
      let iv = wave.imag()
      let ra = FixedArray::makei(rv.length(), fn(i) { rv[i] })
      let ia = FixedArray::makei(iv.length(), fn(i) { iv[i] })
      check_js_err(
        js_osc_set_periodic_wave(
          slot.ctx,
          slot.nodes[node_id],
          ra,
          ia,
          wave.disable_normalization(),
        ),
      )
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
  match self.contexts.get(ctx_id) {
    Some(slot) if node_id >= 0 && node_id < slot.nodes.length() =>
      match buffer {
        None => {
          js_node_clear_buffer(slot.nodes[node_id])
          slot.node_buffers.remove(node_id)
        }
        Some(buf) => {
          let js_buf = mbt_buf_to_js(slot.ctx, buf)
          js_node_set_buffer(slot.nodes[node_id], js_buf)
          slot.node_buffers[node_id] = buf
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
    Some(n) => js_bufsrc_get_loop(n)
    None => false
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
    Some(n) => js_bufsrc_set_loop(n, enabled)
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_get_loop_start(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_bufsrc_get_loop_start(n)
    None => 0.0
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
    Some(n) => js_bufsrc_set_loop_start(n, sec)
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn buffer_source_get_loop_end(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_bufsrc_get_loop_end(n)
    None => 0.0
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
    Some(n) => js_bufsrc_set_loop_end(n, sec)
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn biquad_get_type(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      match js_biquad_get_type(n) {
        "highpass" => @WebAudio.BiquadFilterType::Highpass
        "bandpass" => @WebAudio.BiquadFilterType::Bandpass
        "lowshelf" => @WebAudio.BiquadFilterType::Lowshelf
        "highshelf" => @WebAudio.BiquadFilterType::Highshelf
        "peaking" => @WebAudio.BiquadFilterType::Peaking
        "notch" => @WebAudio.BiquadFilterType::Notch
        "allpass" => @WebAudio.BiquadFilterType::Allpass
        _ => @WebAudio.BiquadFilterType::Lowpass
      }
    None => @WebAudio.BiquadFilterType::Lowpass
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
    Some(n) => {
      let s = match ty {
        @WebAudio.BiquadFilterType::Lowpass => "lowpass"
        @WebAudio.BiquadFilterType::Highpass => "highpass"
        @WebAudio.BiquadFilterType::Bandpass => "bandpass"
        @WebAudio.BiquadFilterType::Lowshelf => "lowshelf"
        @WebAudio.BiquadFilterType::Highshelf => "highshelf"
        @WebAudio.BiquadFilterType::Peaking => "peaking"
        @WebAudio.BiquadFilterType::Notch => "notch"
        @WebAudio.BiquadFilterType::Allpass => "allpass"
      }
      js_biquad_set_type(n, s)
    }
    None => ()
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
  if freq_hz.length() != mag_out.length() ||
    freq_hz.length() != phase_out.length() {
    raise @WebAudio.AudioError::InvalidAccess(
      "frequency_response arrays must have equal length",
    )
  }
  match self.get_node(ctx_id, node_id) {
    Some(n) => {
      let f = FixedArray::makei(freq_hz.length(), fn(i) { freq_hz[i] })
      check_js_err(js_filter_get_freq_resp(n, f, mag_out, phase_out))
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
    Some(n) =>
      match curve {
        None => js_ws_clear_curve(n)
        Some(v) => {
          let arr = FixedArray::makei(v.length(), fn(i) { v[i] })
          check_js_err(js_ws_set_curve(n, arr))
        }
      }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn wave_shaper_get_oversample(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      match js_ws_get_oversample(n) {
        "2x" => @WebAudio.OverSampleType::TwoX
        "4x" => @WebAudio.OverSampleType::FourX
        _ => @WebAudio.OverSampleType::None_
      }
    None => @WebAudio.OverSampleType::None_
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
    Some(n) => {
      let s = match mode {
        @WebAudio.OverSampleType::None_ => "none"
        @WebAudio.OverSampleType::TwoX => "2x"
        @WebAudio.OverSampleType::FourX => "4x"
      }
      js_ws_set_oversample(n, s)
    }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn convolver_get_normalize(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_conv_get_normalize(n)
    None => true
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
    Some(n) => js_conv_set_normalize(n, normalize)
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_get_panning_model(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      match js_panner_get_model(n) {
        "HRTF" => @WebAudio.PanningModelType::HRTF
        _ => @WebAudio.PanningModelType::Equalpower
      }
    None => @WebAudio.PanningModelType::Equalpower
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
    Some(n) => {
      let s = match model {
        @WebAudio.PanningModelType::Equalpower => "equalpower"
        @WebAudio.PanningModelType::HRTF => "HRTF"
      }
      js_panner_set_model(n, s)
    }
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn panner_get_distance_model(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      match js_panner_get_dist_model(n) {
        "linear" => @WebAudio.DistanceModelType::Linear
        "exponential" => @WebAudio.DistanceModelType::Exponential
        _ => @WebAudio.DistanceModelType::Inverse
      }
    None => @WebAudio.DistanceModelType::Inverse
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
    Some(n) => {
      let s = match model {
        @WebAudio.DistanceModelType::Linear => "linear"
        @WebAudio.DistanceModelType::Inverse => "inverse"
        @WebAudio.DistanceModelType::Exponential => "exponential"
      }
      js_panner_set_dist_model(n, s)
    }
    None => ()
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
    Some(n) => js_panner_get_scalar(n, prop)
    None => 0.0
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
    Some(n) => check_js_err(js_panner_set_scalar(n, prop, value))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn compressor_reduction(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_comp_reduction(n)
    None => 0.0
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_fft_size(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_analyser_get_int(n, "fftSize")
    None => 2048
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_set_fft_size(
  self,
  ctx_id,
  node_id,
  size,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => check_js_err(js_analyser_set_int(n, "fftSize", size))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_min_decibels(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_analyser_get_num(n, "minDecibels")
    None => -100.0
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
    Some(n) => check_js_err(js_analyser_set_num(n, "minDecibels", value))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_max_decibels(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_analyser_get_num(n, "maxDecibels")
    None => -30.0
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
    Some(n) => check_js_err(js_analyser_set_num(n, "maxDecibels", value))
    None => ()
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_get_smoothing(
  self,
  ctx_id,
  node_id,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) => js_analyser_get_num(n, "smoothingTimeConstant")
    None => 0.8
  }
}

///|
pub impl @WebAudio.AudioBackend for BrowserAudioBackend with fn analyser_set_smoothing(
  self,
  ctx_id,
  node_id,
  value,
) {
  match self.get_node(ctx_id, node_id) {
    Some(n) =>
      check_js_err(js_analyser_set_num(n, "smoothingTimeConstant", value))
    None => ()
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
    Some(n) => js_analyser_float_time(n, out)
    None => ()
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
    Some(n) => js_analyser_byte_time(n, out)
    None => ()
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
    Some(n) => js_analyser_float_freq(n, out)
    None => ()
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
    Some(n) => js_analyser_byte_freq(n, out)
    None => ()
  }
}

// ============================================================================
// BrowserAudioOutputDriver (SoftwareAudioBackend -> Browser AudioContext PCM)
// ============================================================================

///|
extern "js" fn js_open_pcm_stream(
  sample_rate : Double,
  channels : Int32,
  frames_per_buffer : Int32,
) -> JsHandle =
  #|(sr, ch, fpb) => {
  #|  const Ctor = globalThis.AudioContext || globalThis.webkitAudioContext;
  #|  if (typeof Ctor !== 'function') throw new Error('AudioContext not available');
  #|  let ctx;
  #|  try { ctx = new Ctor({ sampleRate: sr }); } catch (_) { ctx = new Ctor(); }
  #|  const cap = Math.max(fpb * 16, 16384);
  #|  const ring = new Float32Array(cap * ch);
  #|  let rPos = 0, wPos = 0, closed = false;
  #|  let proc = null;
  #|  if (typeof ctx.createScriptProcessor === 'function') {
  #|    const bsz = 1024;
  #|    proc = ctx.createScriptProcessor(bsz, 0, ch);
  #|    proc.onaudioprocess = (ev) => {
  #|      const out = ev.outputBuffer;
  #|      const n = out.length;
  #|      for (let i = 0; i < n; i++) {
  #|        if (rPos < wPos && !closed) {
  #|          const base = (rPos % cap) * ch;
  #|          for (let c = 0; c < ch; c++) out.getChannelData(c)[i] = ring[base + c];
  #|          rPos++;
  #|        } else {
  #|          for (let c = 0; c < ch; c++) out.getChannelData(c)[i] = 0;
  #|        }
  #|      }
  #|    };
  #|    proc.connect(ctx.destination);
  #|  }
  #|  return {
  #|    ctx, ch, cap, ring, proc,
  #|    get queued() { return wPos - rPos; },
  #|    pushBytes(bytes) {
  #|      if (closed) return 0;
  #|      const fb = ch * 4;
  #|      const frames = (bytes.length / fb) | 0;
  #|      const free = cap - (wPos - rPos);
  #|      const n = Math.min(frames, free);
  #|      const dv = new DataView(bytes.buffer || new Uint8Array(bytes).buffer, bytes.byteOffset || 0, bytes.length);
  #|      for (let i = 0; i < n; i++) {
  #|        const base = (wPos % cap) * ch;
  #|        for (let c = 0; c < ch; c++) {
  #|          ring[base + c] = dv.getFloat32((i * ch + c) * 4, true);
  #|        }
  #|        wPos++;
  #|      }
  #|      return n;
  #|    },
  #|    start() { if (typeof ctx.resume === 'function') ctx.resume(); },
  #|    suspend() { if (typeof ctx.suspend === 'function') ctx.suspend(); },
  #|    close() {
  #|      closed = true;
  #|      if (proc) { try { proc.disconnect(); } catch (_) {} }
  #|      if (typeof ctx.close === 'function') ctx.close();
  #|    }
  #|  };
  #|}

///|
extern "js" fn js_pcm_stream_start(s : JsHandle) -> Unit =
  #|(s) => s.start()

///|
extern "js" fn js_pcm_stream_suspend(s : JsHandle) -> Unit =
  #|(s) => s.suspend()

///|
extern "js" fn js_pcm_stream_close(s : JsHandle) -> Unit =
  #|(s) => s.close()

///|
extern "js" fn js_pcm_stream_push(s : JsHandle, data : Bytes) -> Int32 =
  #|(s, data) => s.pushBytes(data)

///|
extern "js" fn js_pcm_stream_avail(s : JsHandle) -> Int32 =
  #|(s) => Math.max(0, s.cap - s.queued) | 0

///|
extern "js" fn js_pcm_stream_time(s : JsHandle) -> Double =
  #|(s) => Number((s.ctx && s.ctx.currentTime) || 0)

///|
extern "js" fn js_pcm_stream_latency(s : JsHandle) -> Double =
  #|(s) => Number((s.ctx && (s.ctx.outputLatency || s.ctx.baseLatency)) || 0.02)

///|
/// Browser live PCM stream handle implementing `@WebAudio.AudioOutputStreamHandle`.
pub struct BrowserAudioOutputStream {
  priv handle : JsHandle
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn start(
  self,
) {
  js_pcm_stream_start(self.handle)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn suspend(
  self,
) {
  js_pcm_stream_suspend(self.handle)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn resume_(
  self,
) {
  js_pcm_stream_start(self.handle)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn close(
  self,
) {
  js_pcm_stream_close(self.handle)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  js_pcm_stream_push(self.handle, pcm_le.to_owned())
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn available_write_frames(
  self,
) {
  js_pcm_stream_avail(self.handle)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn current_time_seconds(
  self,
) {
  js_pcm_stream_time(self.handle)
}

///|
pub impl @WebAudio.AudioOutputStreamHandle for BrowserAudioOutputStream with fn output_latency_seconds(
  self,
) {
  js_pcm_stream_latency(self.handle)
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
  { handle: js_open_pcm_stream(sample_rate, channels, frames_per_buffer), }
}
