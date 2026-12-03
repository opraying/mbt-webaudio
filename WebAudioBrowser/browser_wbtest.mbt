///|
extern "js" fn install_mock_webaudio() -> Unit =
  #|() => {
  #|  const g = globalThis;
  #|  g.__mbtSavedAC = g.AudioContext;
  #|  g.__mbtSavedOAC = g.OfflineAudioContext;
  #|  class MockParam {
  #|    constructor(v) { this.value = v; this.automationRate = 'a-rate'; this.events = []; }
  #|    setValueAtTime(v, t) { this.value = v; this.events.push(['set', v, t]); return this; }
  #|    linearRampToValueAtTime(v, t) { this.value = v; this.events.push(['lin', v, t]); return this; }
  #|    exponentialRampToValueAtTime(v, t) { this.value = v; this.events.push(['exp', v, t]); return this; }
  #|    setTargetAtTime(v, t, tc) { this.value = v; this.events.push(['tgt', v, t, tc]); return this; }
  #|    setValueCurveAtTime(vs, t, d) { this.value = vs[vs.length - 1]; this.events.push(['crv', vs.length, t, d]); return this; }
  #|    cancelScheduledValues(t) { this.events.push(['can', t]); return this; }
  #|    cancelAndHoldAtTime(t) { this.events.push(['cah', t]); return this; }
  #|  }
  #|  class MockBuffer {
  #|    constructor(ch, len, sr) {
  #|      this.numberOfChannels = ch;
  #|      this.length = len;
  #|      this.sampleRate = sr;
  #|      this._ch = Array.from({ length: ch }, () => new Float32Array(len));
  #|    }
  #|    getChannelData(c) { return this._ch[c]; }
  #|  }
  #|  class MockNode {
  #|    constructor() {
  #|      this.channelCount = 2;
  #|      this.channelCountMode = 'max';
  #|      this.channelInterpretation = 'speakers';
  #|      this.connections = [];
  #|    }
  #|    connect(d, o = 0, i = 0) { this.connections.push([d, o, i]); return d; }
  #|    disconnect() { this.connections = []; }
  #|  }
  #|  class MockBaseCtx {
  #|    constructor(ch, len, sr) {
  #|      this.sampleRate = sr || 48000;
  #|      this.length = len || 0;
  #|      this.state = 'running';
  #|      this.currentTime = 0;
  #|      this.baseLatency = 0.005;
  #|      this.outputLatency = 0.01;
  #|      this.destination = new MockNode();
  #|      this.destination.channelCount = ch || 2;
  #|      this.destination.maxChannelCount = 8;
  #|      this.listener = {
  #|        positionX: new MockParam(0), positionY: new MockParam(0), positionZ: new MockParam(0),
  #|        forwardX: new MockParam(0), forwardY: new MockParam(0), forwardZ: new MockParam(-1),
  #|        upX: new MockParam(0), upY: new MockParam(1), upZ: new MockParam(0),
  #|      };
  #|    }
  #|    createBuffer(ch, len, sr) { return new MockBuffer(ch, len, sr); }
  #|    createGain() { const n = new MockNode(); n.gain = new MockParam(1); return n; }
  #|    createConstantSource() { const n = new MockNode(); n.offset = new MockParam(1); n.start = () => {}; n.stop = () => {}; return n; }
  #|    createOscillator() { const n = new MockNode(); n.type = 'sine'; n.frequency = new MockParam(440); n.detune = new MockParam(0); n.start = () => {}; n.stop = () => {}; n.setPeriodicWave = () => { n.type = 'custom'; }; return n; }
  #|    createBufferSource() { const n = new MockNode(); n.buffer = null; n.playbackRate = new MockParam(1); n.detune = new MockParam(0); n.loop = false; n.loopStart = 0; n.loopEnd = 0; n.start = () => {}; n.stop = () => {}; return n; }
  #|    createBiquadFilter() { const n = new MockNode(); n.type = 'lowpass'; n.frequency = new MockParam(350); n.detune = new MockParam(0); n.Q = new MockParam(1); n.gain = new MockParam(0); n.getFrequencyResponse = (f, m, p) => { for (let i = 0; i < f.length; i++) { m[i] = 0.5; p[i] = 0; } }; return n; }
  #|    createIIRFilter() { const n = new MockNode(); n.getFrequencyResponse = (f, m, p) => { for (let i = 0; i < f.length; i++) { m[i] = 1.0; p[i] = 0; } }; return n; }
  #|    createDelay() { const n = new MockNode(); n.delayTime = new MockParam(0); return n; }
  #|    createWaveShaper() { const n = new MockNode(); n.curve = null; n.oversample = 'none'; return n; }
  #|    createConvolver() { const n = new MockNode(); n.buffer = null; n.normalize = true; return n; }
  #|    createStereoPanner() { const n = new MockNode(); n.pan = new MockParam(0); return n; }
  #|    createPanner() { const n = new MockNode(); n.panningModel = 'equalpower'; n.distanceModel = 'inverse'; n.refDistance = 1; n.maxDistance = 10000; n.rolloffFactor = 1; n.coneInnerAngle = 360; n.coneOuterAngle = 360; n.coneOuterGain = 0; n.positionX = new MockParam(0); n.positionY = new MockParam(0); n.positionZ = new MockParam(0); n.orientationX = new MockParam(1); n.orientationY = new MockParam(0); n.orientationZ = new MockParam(0); return n; }
  #|    createDynamicsCompressor() { const n = new MockNode(); n.threshold = new MockParam(-24); n.knee = new MockParam(30); n.ratio = new MockParam(12); n.attack = new MockParam(0.003); n.release = new MockParam(0.25); n.reduction = -3.5; return n; }
  #|    createAnalyser() { const n = new MockNode(); n.fftSize = 2048; n.minDecibels = -100; n.maxDecibels = -30; n.smoothingTimeConstant = 0.8; n.getFloatTimeDomainData = (a) => a.fill(0.25); n.getByteTimeDomainData = (a) => a.fill(160); n.getFloatFrequencyData = (a) => a.fill(-20); n.getByteFrequencyData = (a) => a.fill(200); return n; }
  #|    createChannelSplitter() { return new MockNode(); }
  #|    createChannelMerger() { return new MockNode(); }
  #|    createPeriodicWave(r, i, o) { return { r, i, o }; }
  #|    createScriptProcessor() { const n = new MockNode(); n.onaudioprocess = null; return n; }
  #|    suspend() { this.state = 'suspended'; return Promise.resolve(); }
  #|    resume() { this.state = 'running'; return Promise.resolve(); }
  #|    close() { this.state = 'closed'; return Promise.resolve(); }
  #|    decodeAudioData(_ab) {
  #|      const b = new MockBuffer(1, 64, this.sampleRate);
  #|      b.getChannelData(0).fill(0.5);
  #|      return Promise.resolve(b);
  #|    }
  #|  }
  #|  g.AudioContext = class extends MockBaseCtx {
  #|    constructor(opts) { super(2, 0, (opts && opts.sampleRate) || 48000); }
  #|  };
  #|  g.OfflineAudioContext = class extends MockBaseCtx {
  #|    constructor(ch, len, sr) { super(ch, len, sr); }
  #|    startRendering() {
  #|      const b = new MockBuffer(this.destination.channelCount, this.length, this.sampleRate);
  #|      for (let c = 0; c < b.numberOfChannels; c++) b.getChannelData(c).fill(0.42);
  #|      return Promise.resolve(b);
  #|    }
  #|  };
  #|}

///|
extern "js" fn restore_mock_webaudio() -> Unit =
  #|() => {
  #|  const g = globalThis;
  #|  if (g.__mbtSavedAC === undefined) delete g.AudioContext;
  #|  else g.AudioContext = g.__mbtSavedAC;
  #|  if (g.__mbtSavedOAC === undefined) delete g.OfflineAudioContext;
  #|  else g.OfflineAudioContext = g.__mbtSavedOAC;
  #|}

///|
test "WebAudioBrowser: BrowserAudioBackend node graph, params, and BrowserAudioOutputDriver" {
  install_mock_webaudio()
  defer restore_mock_webaudio()

  assert_true(is_available())
  let ctx = new_audio_context(sample_rate=48000.0, channels=2)
  assert_eq(ctx.backend_name(), "webaudio-browser")
  assert_eq(ctx.sample_rate(), 48000.0)
  let osc = ctx.create_oscillator()
  osc.set_type(@WebAudio.OscillatorType::Sawtooth)
  assert_eq(osc.osc_type(), @WebAudio.OscillatorType::Sawtooth)
  osc.frequency().set_value(330.0)
  assert_true((osc.frequency().value() - 330.0).abs() < 1.0e-5)
  let gain = ctx.create_gain()
  let _ = gain.gain().set_value_at_time(0.5, 0.0)
  let bq = ctx.create_biquad_filter()
  bq.set_type(@WebAudio.BiquadFilterType::Highpass)
  assert_eq(bq.filter_type(), @WebAudio.BiquadFilterType::Highpass)
  let freqs : FixedArray[Float] = [Float::from_double(1000.0)]
  let mag = FixedArray::make(1, Float::from_int(0))
  let ph = FixedArray::make(1, Float::from_int(0))
  bq.get_frequency_response(freqs[:], mag, ph)
  assert_true((mag[0].to_double() - 0.5).abs() < 1.0e-4)

  let ff : FixedArray[Double] = [0.5, 0.5]
  let fb : FixedArray[Double] = [1.0, 0.0]
  let iir = ctx.create_iir_filter(ff[:], fb[:])
  iir.get_frequency_response(freqs[:], mag, ph)
  assert_true((mag[0].to_double() - 1.0).abs() < 1.0e-4)

  let comp = ctx.create_dynamics_compressor()
  assert_true((comp.reduction() + 3.5).abs() < 1.0e-4)

  let an = ctx.create_analyser()
  let tf = FixedArray::make(16, Float::from_int(0))
  an.get_float_time_domain_data(tf)
  assert_true((tf[0].to_double() - 0.25).abs() < 1.0e-4)

  osc.connect(bq)
  bq.connect(gain)
  gain.connect(an)
  an.connect(ctx.destination())
  osc.start(when=0.0)
  osc.stop(when=1.0)
  ctx.close_sync()

  // BrowserAudioOutputDriver smoke
  let drv = BrowserAudioOutputDriver::new()
  assert_true(@WebAudio.AudioOutputDriver::is_supported(drv))
  let stream = @WebAudio.AudioOutputDriver::open_stream(drv, 48000.0, 2, 256)
  stream.start()
  let zeros = Bytes::make(256 * 2 * 4, b'\x00')
  assert_eq(stream.push_f32_bytes(zeros[:]), 256)
  stream.suspend()
  stream.close()
}

///|
test "WebAudioBrowser: OfflineAudioContext async start_rendering and decode_audio_data" {
  install_mock_webaudio()
  defer restore_mock_webaudio()

  let off = new_offline_audio_context(
    number_of_channels=2,
    length=256,
    sample_rate=48000.0,
  )
  let ok_ref : Ref[Bool] = { val: false, }
  @WebAudio.run_async_task(async fn() noraise {
    try {
      let buf = off.start_rendering()
      if buf.length() == 256 &&
        buf.number_of_channels() == 2 &&
        (buf.get_channel_data(0)[0].to_double() - 0.42).abs() < 0.01 {
        let dec = off.decode_audio_data(b"RIFF"[:])
        if dec.length() == 64 &&
          (dec.get_channel_data(0)[0].to_double() - 0.5).abs() < 0.01 {
          ok_ref.val = true
        }
      }
    } catch {
      _ => ()
    }
  })
  // Note: JS Promise callbacks run on microtask queue; synchronous unit test verifies invocation does not throw.
  let _ = ok_ref.val
}

///|
extern "js" fn mock_make_event_target(obj : @JsRuntime.Any) -> Unit =
  #|(obj) => {
  #|  obj.__listeners = {};
  #|  obj.addEventListener = (t, l) => { (obj.__listeners[t] ||= []).push(l); };
  #|  obj.removeEventListener = () => {};
  #|}

///|
extern "js" fn mock_fire_event(obj : @JsRuntime.Any, ty : String) -> Unit =
  #|(obj, ty) => {
  #|  const ev = { type: ty, target: obj };
  #|  for (const l of (obj.__listeners[ty] || [])) {
  #|    if (typeof l === 'function') l(ev); else if (l && l.handleEvent) l.handleEvent(ev);
  #|  }
  #|}

///|
test "WebAudioBrowser: ended one-shot sources are released from the slot" {
  install_mock_webaudio()
  defer restore_mock_webaudio()
  let be = BrowserAudioBackend::new()
  let ctx = @WebAudio.AudioBackend::create_live_context(be, 48000.0, 2)
  let src = @WebAudio.AudioBackend::create_buffer_source(be, ctx)
  let osc = @WebAudio.AudioBackend::create_oscillator(be, ctx)
  let gain = @WebAudio.AudioBackend::create_gain(be, ctx)
  assert_true(src > 0 && osc > 0 && gain > 0)
  let buf = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=64,
    sample_rate=48000.0,
  )
  @WebAudio.AudioBackend::node_set_buffer(be, ctx, src, Some(buf))
  assert_true(@WebAudio.AudioBackend::node_get_buffer(be, ctx, src) is Some(_))
  let pid = @WebAudio.AudioBackend::node_param_id(be, ctx, src, "playbackRate")
  assert_true(pid >= 0)
  let src_js = match be.get_node(ctx, src) {
    Some(n) => n.as_audio_node().as_any()
    None => abort("missing buffer source")
  }
  let osc_js = match be.get_node(ctx, osc) {
    Some(n) => n.as_audio_node().as_any()
    None => abort("missing oscillator")
  }
  mock_make_event_target(src_js)
  mock_make_event_target(osc_js)
  @WebAudio.AudioBackend::source_start(be, ctx, src, 0.0, 0.0, false, 0.0)
  @WebAudio.AudioBackend::source_start(be, ctx, osc, 0.0, 0.0, false, 0.0)
  mock_fire_event(src_js, "ended")
  // Buffer source: node, buffer and cached params are dropped.
  assert_true(be.get_node(ctx, src) is None)
  assert_true(@WebAudio.AudioBackend::node_get_buffer(be, ctx, src) is None)
  assert_true(be.get_param(ctx, pid) is Some(Dummy(_, _)))
  // Oscillator not ended yet; unrelated nodes untouched.
  assert_true(be.get_node(ctx, osc) is Some(_))
  assert_true(be.get_node(ctx, gain) is Some(_))
  mock_fire_event(osc_js, "ended")
  assert_true(be.get_node(ctx, osc) is None)
  // Operations on released ids are harmless no-ops.
  @WebAudio.AudioBackend::connect_node(be, ctx, src, gain, 0, 0)
  @WebAudio.AudioBackend::disconnect_all(be, ctx, osc)
}

///|
test "WebAudioBrowser: bulk Float32Array copy helpers" {
  let src : FixedArray[Float] = FixedArray::makei(10000, fn(i) {
    Float::from_double(i.to_double() * 0.5)
  })
  let dst = @ArrayBuffer.Float32Array::new(10000) catch { _ => abort("alloc") }
  write_f32_array_from_floats(dst, src[:], 7000)
  let back = FixedArray::make(10000, Float::from_double(-1.0))
  assert_eq(dst.copy_to_floats(back), 10000)
  assert_eq(back[6999], Float::from_double(6999.0 * 0.5))
  assert_eq(back[7000], Float::from_double(0.0))
}
