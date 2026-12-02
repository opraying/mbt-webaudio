///|
test "WebAudio: ConstantSourceNode outputs scheduled DC level" {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=512,
    sample_rate=48000.0,
  )
  let cs = ctx.create_constant_source()
  cs.offset().set_value(0.375)
  cs.connect(ctx.destination())
  cs.start(when=0.0)
  cs.stop(when=256.0 / 48000.0)
  let buf = ctx.start_rendering_sync()
  let ch = buf.get_channel_data(0)
  assert_true((ch[10].to_double() - 0.375).abs() < 1.0e-4)
  assert_true(ch[300].to_double().abs() < 1.0e-5)
}

///|
test "WebAudio: BiquadFilterNode all 8 types and get_frequency_response" {
  let sr = 48000.0
  let types : Array[@WebAudio.BiquadFilterType] = [
    Lowpass,
    Highpass,
    Bandpass,
    Lowshelf,
    Highshelf,
    Peaking,
    Notch,
    Allpass,
  ]
  for ty in types {
    let ctx = @WebAudio.OfflineAudioContext::new(
      number_of_channels=1,
      length=1024,
      sample_rate=sr,
    )
    let osc = ctx.create_oscillator()
    osc.frequency().set_value(1000.0)
    let bq = ctx.create_biquad_filter()
    bq.set_type(ty)
    assert_eq(bq.filter_type(), ty)
    bq.frequency().set_value(1000.0)
    bq.q().set_value(2.0)
    bq.gain().set_value(6.0)
    osc.connect(bq)
    bq.connect(ctx.destination())
    osc.start(when=0.0)
    let buf = ctx.start_rendering_sync()
    let ch = buf.get_channel_data(0)
    // Verify finite output
    for i = 0; i < ch.length(); i = i + 1 {
      let v = ch[i].to_double()
      assert_true(v == v && v.abs() < 100.0)
    }
  }

  // Lowpass at 1000 Hz: passes 100 Hz (~1.0), strongly attenuates 10000 Hz (<0.05)
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=sr,
  )
  let lp = ctx.create_biquad_filter()
  lp.set_type(Lowpass)
  lp.frequency().set_value(1000.0)
  lp.q().set_value(0.0)
  let freqs : FixedArray[Float] = [
    Float::from_double(100.0),
    Float::from_double(1000.0),
    Float::from_double(10000.0),
  ]
  let mag = FixedArray::make(3, Float::from_int(0))
  let phase = FixedArray::make(3, Float::from_int(0))
  lp.get_frequency_response(freqs[:], mag, phase)
  assert_true(mag[0].to_double() > 0.95)
  assert_true(mag[1].to_double() > 0.9 && mag[1].to_double() < 1.1)
  assert_true(mag[2].to_double() < 0.05)
}

///|
test "WebAudio: IIRFilterNode filtering and frequency response" {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=512,
    sample_rate=sr,
  )
  let ff : FixedArray[Double] = [0.2, 0.2]
  let fb : FixedArray[Double] = [1.0, -0.6]
  let iir = ctx.create_iir_filter(ff[:], fb[:])
  let freqs : FixedArray[Float] = [
    Float::from_double(10.0),
    Float::from_double(20000.0),
  ]
  let mag = FixedArray::make(2, Float::from_int(0))
  let phase = FixedArray::make(2, Float::from_int(0))
  iir.get_frequency_response(freqs[:], mag, phase)
  // At DC: (0.2 + 0.2) / (1.0 - 0.6) = 1.0
  assert_true((mag[0].to_double() - 1.0).abs() < 0.05)
  // Near Nyquist: heavily attenuated
  assert_true(mag[1].to_double() < 0.2)

  let cs = ctx.create_constant_source()
  cs.offset().set_value(1.0)
  cs.connect(iir)
  iir.connect(ctx.destination())
  cs.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ch = out.get_channel_data(0)
  assert_true((ch[400].to_double() - 1.0).abs() < 0.01)
}

///|
test "WebAudio: DelayNode exact delay and W3C cycle-safe feedback loop" {
  let sr = 48000.0
  // Exact 64-sample delay of a single impulse
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=sr,
  )
  let imp = ctx.create_buffer(1, 256, sr)
  imp.get_channel_data(0)[0] = Float::from_int(1)
  let src = ctx.create_buffer_source()
  src.set_buffer(Some(imp))
  let delay = ctx.create_delay(max_delay_time=1.0)
  delay.delay_time().set_value(64.0 / sr)
  src.connect(delay)
  delay.connect(ctx.destination())
  src.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ch = out.get_channel_data(0)
  assert_true(ch[0].to_double().abs() < 1.0e-5)
  assert_true((ch[64].to_double() - 1.0).abs() < 1.0e-3)

  // Feedback cycle: src -> delay -> fb_gain(0.5) -> delay; delay -> destination
  let ctx2 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=1024,
    sample_rate=sr,
  )
  let imp2 = ctx2.create_buffer(1, 1024, sr)
  imp2.get_channel_data(0)[0] = Float::from_int(1)
  let src2 = ctx2.create_buffer_source()
  src2.set_buffer(Some(imp2))
  let d2 = ctx2.create_delay(max_delay_time=1.0)
  d2.delay_time().set_value(128.0 / sr)
  let fb = ctx2.create_gain()
  fb.gain().set_value(0.5)
  src2.connect(d2)
  d2.connect(fb)
  fb.connect(d2)
  d2.connect(ctx2.destination())
  src2.start(when=0.0)
  let out2 = ctx2.start_rendering_sync()
  let ch2 = out2.get_channel_data(0)
  // Must have decaying echoes and stay finite/bounded
  assert_true((ch2[128].to_double() - 1.0).abs() < 0.05)
  assert_true(
    ch2[384].to_double().abs() > 0.1 || ch2[256].to_double().abs() > 0.1,
  )
  assert_true(max_abs_f32(ch2) <= 1.1)
}

///|
test "WebAudio: WaveShaperNode with None_, TwoX, and FourX oversampling" {
  let curve : FixedArray[Float] = [
    Float::from_double(-0.5),
    Float::from_double(0.0),
    Float::from_double(0.5),
  ]
  let modes : Array[@WebAudio.OverSampleType] = [None_, TwoX, FourX]
  for m in modes {
    let ctx = @WebAudio.OfflineAudioContext::new(
      number_of_channels=1,
      length=512,
      sample_rate=48000.0,
    )
    let cs = ctx.create_constant_source()
    cs.offset().set_value(1.0)
    let ws = ctx.create_wave_shaper()
    ws.set_curve(Some(curve[:]))
    ws.set_oversample(m)
    assert_eq(ws.oversample(), m)
    cs.connect(ws)
    ws.connect(ctx.destination())
    cs.start(when=0.0)
    let out = ctx.start_rendering_sync()
    let ch = out.get_channel_data(0)
    assert_true((ch[300].to_double() - 0.5).abs() < 0.05)
  }
}

///|
test "WebAudio: ConvolverNode impulse response echo" {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=512,
    sample_rate=sr,
  )
  let sig = ctx.create_buffer(1, 512, sr)
  sig.get_channel_data(0)[0] = Float::from_int(1)
  let ir = ctx.create_buffer(1, 64, sr)
  ir.get_channel_data(0)[0] = Float::from_double(0.8)
  ir.get_channel_data(0)[32] = Float::from_double(0.4)

  let src = ctx.create_buffer_source()
  src.set_buffer(Some(sig))
  let conv = ctx.create_convolver()
  conv.set_normalize(false)
  assert_eq(conv.normalize(), false)
  conv.set_buffer(Some(ir))
  src.connect(conv)
  conv.connect(ctx.destination())
  src.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ch = out.get_channel_data(0)
  assert_true((ch[0].to_double() - 0.8).abs() < 0.02)
  assert_true((ch[32].to_double() - 0.4).abs() < 0.02)
}

///|
test "WebAudio: StereoPannerNode left/center/right panning" {
  let sr = 48000.0
  // Full left (-1.0)
  let ctx_l = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=sr,
  )
  let cs_l = ctx_l.create_constant_source()
  cs_l.offset().set_value(1.0)
  let pan_l = ctx_l.create_stereo_panner()
  pan_l.pan().set_value(-1.0)
  cs_l.connect(pan_l)
  pan_l.connect(ctx_l.destination())
  cs_l.start(when=0.0)
  let out_l = ctx_l.start_rendering_sync()
  assert_true(out_l.get_channel_data(0)[64].to_double() > 0.9)
  assert_true(out_l.get_channel_data(1)[64].to_double().abs() < 0.05)

  // Full right (+1.0)
  let ctx_r = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=sr,
  )
  let cs_r = ctx_r.create_constant_source()
  cs_r.offset().set_value(1.0)
  let pan_r = ctx_r.create_stereo_panner()
  pan_r.pan().set_value(1.0)
  cs_r.connect(pan_r)
  pan_r.connect(ctx_r.destination())
  cs_r.start(when=0.0)
  let out_r = ctx_r.start_rendering_sync()
  assert_true(out_r.get_channel_data(0)[64].to_double().abs() < 0.05)
  assert_true(out_r.get_channel_data(1)[64].to_double() > 0.9)
}

///|
test "WebAudio: 3D PannerNode and AudioListener spatialization and attenuation" {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=sr,
  )
  ctx.listener().set_position(0.0, 0.0, 0.0)
  ctx.listener().set_orientation(0.0, 0.0, -1.0, 0.0, 1.0, 0.0)
  let cs = ctx.create_constant_source()
  cs.offset().set_value(1.0)
  let p = ctx.create_panner()
  p.set_panning_model(Equalpower)
  p.set_distance_model(Inverse)
  p.set_ref_distance(1.0)
  p.set_rolloff_factor(1.0)
  // Source 5m to the right (+X)
  p.set_position(5.0, 0.0, 0.0)
  cs.connect(p)
  p.connect(ctx.destination())
  cs.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let l_val = out.get_channel_data(0)[64].to_double().abs()
  let r_val = out.get_channel_data(1)[64].to_double().abs()
  assert_true(r_val > l_val * 2.0)
  // Inverse distance gain at d=5, ref=1 -> ~0.2
  assert_true(r_val > 0.1 && r_val < 0.35)
}

///|
test "WebAudio: DynamicsCompressorNode compresses hot signal" {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=4800,
    sample_rate=sr,
  )
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let boost = ctx.create_gain()
  boost.gain().set_value(2.0)
  let comp = ctx.create_dynamics_compressor()
  comp.threshold().set_value(-24.0)
  comp.ratio().set_value(12.0)
  comp.attack().set_value(0.003)
  comp.release().set_value(0.1)
  osc.connect(boost)
  boost.connect(comp)
  comp.connect(ctx.destination())
  osc.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ch = out.get_channel_data(0)
  let tail = FixedArray::makei(2400, fn(i) { ch[2400 + i] })
  assert_true(comp.reduction() < -1.0)
  assert_true(rms_f32(tail) < 1.0)
}

///|
test "WebAudio: AnalyserNode detects sine wave peak frequency bin" {
  let sr = 48000.0
  let fft_size = 1024
  let target_hz = 1500.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=2048,
    sample_rate=sr,
  )
  let osc = ctx.create_oscillator()
  osc.set_type(Sine)
  osc.frequency().set_value(target_hz)
  let an = ctx.create_analyser()
  an.set_fft_size(fft_size)
  an.set_smoothing_time_constant(0.0)
  assert_eq(an.fft_size(), fft_size)
  assert_eq(an.frequency_bin_count(), fft_size / 2)
  osc.connect(an)
  an.connect(ctx.destination())
  osc.start(when=0.0)
  let _ = ctx.start_rendering_sync()

  let freq_f = FixedArray::make(an.frequency_bin_count(), Float::from_int(0))
  an.get_float_frequency_data(freq_f)
  let mut best_bin = 0
  let mut best_db = -1000.0
  for i = 0; i < freq_f.length(); i = i + 1 {
    let db = freq_f[i].to_double()
    if db > best_db {
      best_db = db
      best_bin = i
    }
  }
  let expected_bin = (target_hz * fft_size.to_double() / sr).round().to_int()
  assert_true((best_bin - expected_bin).abs() <= 1)

  let freq_b = FixedArray::make(an.frequency_bin_count(), b'\x00')
  an.get_byte_frequency_data(freq_b)
  assert_true(freq_b[best_bin].to_int() > 150)

  let time_f = FixedArray::make(fft_size, Float::from_int(0))
  an.get_float_time_domain_data(time_f)
  assert_true(rms_f32(time_f) > 0.5)
}

///|
test "WebAudio: ChannelSplitterNode and ChannelMergerNode swap stereo channels" {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=sr,
  )
  let buf = ctx.create_buffer(2, 256, sr)
  let l = buf.get_channel_data(0)
  let r = buf.get_channel_data(1)
  for i = 0; i < 256; i = i + 1 {
    l[i] = Float::from_double(0.75)
    r[i] = Float::from_double(-0.25)
  }
  let src = ctx.create_buffer_source()
  src.set_buffer(Some(buf))
  let splitter = ctx.create_channel_splitter(number_of_outputs=2)
  let merger = ctx.create_channel_merger(number_of_inputs=2)
  src.connect(splitter)
  splitter.connect(merger, output=0, input=1)
  splitter.connect(merger, output=1, input=0)
  merger.connect(ctx.destination())
  src.start(when=0.0)
  let out = ctx.start_rendering_sync()
  assert_true((out.get_channel_data(0)[64].to_double() + 0.25).abs() < 1.0e-4)
  assert_true((out.get_channel_data(1)[64].to_double() - 0.75).abs() < 1.0e-4)
}

///|
test "WebAudio: OfflineAudioContext starts Suspended and closes after render" {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  )
  assert_eq(ctx.state(), Suspended)
  let cs = ctx.create_constant_source()
  cs.offset().set_value(0.5)
  cs.connect(ctx.destination())
  cs.start(when=0.0)
  let out = ctx.start_rendering_sync()
  assert_eq(ctx.state(), Closed)
  assert_true((out.get_channel_data(0)[64].to_double() - 0.5).abs() < 1.0e-4)
  let second_ok = try {
    ignore(ctx.start_rendering_sync())
    true
  } catch {
    @WebAudio.AudioError::InvalidState(_) => false
    _ => true
  }
  assert_eq(second_ok, false)
}

///|
test "WebAudio: stop() before start() and BufferSource buffer reassignment raise InvalidState" {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  )
  let osc = ctx.create_oscillator()
  let osc_stop_threw = try {
    osc.stop(when=0.0)
    false
  } catch {
    @WebAudio.AudioError::InvalidState(_) => true
    _ => false
  }
  assert_true(osc_stop_threw)

  let cs = ctx.create_constant_source()
  let cs_stop_threw = try {
    cs.stop(when=0.0)
    false
  } catch {
    @WebAudio.AudioError::InvalidState(_) => true
    _ => false
  }
  assert_true(cs_stop_threw)

  let bs = ctx.create_buffer_source()
  let bs_stop_threw = try {
    bs.stop(when=0.0)
    false
  } catch {
    @WebAudio.AudioError::InvalidState(_) => true
    _ => false
  }
  assert_true(bs_stop_threw)

  let b1 = ctx.create_buffer(1, 64, 48000.0)
  let b2 = ctx.create_buffer(1, 64, 48000.0)
  bs.set_buffer(Some(b1))
  let reassign_threw = try {
    bs.set_buffer(Some(b2))
    false
  } catch {
    @WebAudio.AudioError::InvalidState(_) => true
    _ => false
  }
  assert_true(reassign_threw)
}

///|
test "WebAudio: AudioParam same-time replacement, curve exclusivity, unclamped modulation, and compaction" {
  let sr = 48000.0
  // 1. Same-time event replacement & SetValueCurve exclusivity
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=512,
    sample_rate=sr,
  )
  let cs = ctx.create_constant_source()
  let curve : FixedArray[Double] = [0.75, 0.5]
  ignore(
    cs
    .offset()
    .set_value_at_time(0.25, 0.0)
    .set_value_at_time(0.75, 0.0) // replaces 0.25 at t=0
    .set_value_curve_at_time(curve[:], 128.0 / sr, 128.0 / sr),
  )
  let overlap_threw = try {
    ignore(cs.offset().set_value_at_time(0.1, 192.0 / sr))
    false
  } catch {
    @WebAudio.AudioError::NotSupported(_) => true
    _ => false
  }
  assert_true(overlap_threw)
  cs.connect(ctx.destination())
  cs.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ch = out.get_channel_data(0)
  assert_true((ch[32].to_double() - 0.75).abs() < 1.0e-4)
  assert_true((ch[300].to_double() - 0.5).abs() < 1.0e-4)

  // 2. Unclamped intrinsic set_value + negative modulation sums before clamping
  let ctx2 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=sr,
  )
  let sig = ctx2.create_constant_source()
  sig.offset().set_value(1.0)
  let mod_src = ctx2.create_constant_source()
  mod_src.offset().set_value(-1.5)
  let pan = ctx2.create_stereo_panner()
  // pan range is [-1, 1]; set intrinsic to +1.5 and modulate by -1.5 => 0.0 (center)
  pan.pan().set_value(1.5)
  assert_true((pan.pan().value() - 1.0).abs() < 1.0e-6)
  mod_src.connect_param(pan.pan())
  sig.connect(pan)
  pan.connect(ctx2.destination())
  sig.start(when=0.0)
  mod_src.start(when=0.0)
  let out2 = ctx2.start_rendering_sync()
  let l = out2.get_channel_data(0)[64].to_double()
  let r = out2.get_channel_data(1)[64].to_double()
  assert_true((l - r).abs() < 1.0e-3 && l > 0.65)

  // 3. Long timeline compaction accuracy (300 historical events)
  let ctx3 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=4096,
    sample_rate=sr,
  )
  let cs3 = ctx3.create_constant_source()
  for k = 0; k < 300; k = k + 1 {
    let t = (k * 10).to_double() / sr
    ignore(cs3.offset().set_value_at_time(0.1 + 0.001 * k.to_double(), t))
  }
  ignore(cs3.offset().set_value_at_time(0.9, 3200.0 / sr))
  cs3.connect(ctx3.destination())
  cs3.start(when=0.0)
  let out3 = ctx3.start_rendering_sync()
  assert_true((out3.get_channel_data(0)[3500].to_double() - 0.9).abs() < 1.0e-4)
}

///|
test "WebAudio: ConvolverNode partitioned FFT (2048-tap), 4ch true-stereo, and dynamic normalize" {
  let sr = 48000.0
  // 1. Long 2048-tap IR triggers zero-latency uniform partitioned FFT convolution
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=2560,
    sample_rate=sr,
  )
  let sig = ctx.create_buffer(1, 2560, sr)
  sig.get_channel_data(0)[0] = Float::from_int(1)
  let ir = ctx.create_buffer(1, 2048, sr)
  ir.get_channel_data(0)[0] = Float::from_double(0.75)
  ir.get_channel_data(0)[128] = Float::from_double(-0.5)
  ir.get_channel_data(0)[512] = Float::from_double(0.25)
  ir.get_channel_data(0)[1500] = Float::from_double(0.125)
  let src = ctx.create_buffer_source()
  src.set_buffer(Some(sig))
  let conv = ctx.create_convolver()
  conv.set_buffer(Some(ir))
  // Dynamic normalize toggle after set_buffer must update scale immediately!
  conv.set_normalize(false)
  src.connect(conv)
  conv.connect(ctx.destination())
  src.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ch = out.get_channel_data(0)
  assert_true((ch[0].to_double() - 0.75).abs() < 1.0e-4)
  assert_true((ch[128].to_double() + 0.5).abs() < 1.0e-4)
  assert_true((ch[512].to_double() - 0.25).abs() < 1.0e-4)
  assert_true((ch[1500].to_double() - 0.125).abs() < 1.0e-4)
  assert_true(ch[200].to_double().abs() < 1.0e-4)

  // 2. True-stereo 4-channel IR matrixing: L = inL*ir0 + inR*ir2, R = inL*ir1 + inR*ir3
  let ctx4 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=512,
    sample_rate=sr,
  )
  let sig2 = ctx4.create_buffer(2, 512, sr)
  sig2.get_channel_data(0)[0] = Float::from_double(1.0)
  sig2.get_channel_data(1)[0] = Float::from_double(0.5)
  let ir4 = ctx4.create_buffer(4, 256, sr)
  ir4.get_channel_data(0)[10] = Float::from_double(0.4) // inL -> outL
  ir4.get_channel_data(1)[10] = Float::from_double(0.2) // inL -> outR
  ir4.get_channel_data(2)[10] = Float::from_double(0.6) // inR -> outL
  ir4.get_channel_data(3)[10] = Float::from_double(0.8) // inR -> outR
  let src4 = ctx4.create_buffer_source()
  src4.set_buffer(Some(sig2))
  let conv4 = ctx4.create_convolver()
  conv4.set_normalize(false)
  conv4.set_buffer(Some(ir4))
  src4.connect(conv4)
  conv4.connect(ctx4.destination())
  src4.start(when=0.0)
  let out4 = ctx4.start_rendering_sync()
  // L[10] = 1.0*0.4 + 0.5*0.6 = 0.7; R[10] = 1.0*0.2 + 0.5*0.8 = 0.6
  assert_true((out4.get_channel_data(0)[10].to_double() - 0.7).abs() < 1.0e-4)
  assert_true((out4.get_channel_data(1)[10].to_double() - 0.6).abs() < 1.0e-4)
}

///|
test "WebAudio: W3C AudioNode channel constraints and one-shot voice retirement" {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=1024,
    sample_rate=sr,
  )
  let base = ctx.as_base()
  let splitter = ctx.create_channel_splitter(number_of_outputs=2)
  assert_eq(base.channel_count(splitter), 2)
  assert_eq(base.channel_count_mode(splitter), Explicit)
  assert_eq(base.channel_interpretation(splitter), Discrete)
  let splitter_bad = try {
    base.set_channel_count(splitter, 4)
    false
  } catch {
    @WebAudio.AudioError::InvalidState(_) => true
    _ => false
  }
  assert_true(splitter_bad)

  let pan = ctx.create_stereo_panner()
  let pan_bad = try {
    base.set_channel_count_mode(pan, Max)
    false
  } catch {
    @WebAudio.AudioError::NotSupported(_) => true
    _ => false
  }
  assert_true(pan_bad)

  let dst_bad = try {
    ctx.destination().set_channel_count(4)
    false
  } catch {
    @WebAudio.AudioError::IndexSize(_) => true
    _ => false
  }
  assert_true(dst_bad)

  // Spawn 500 short one-shot oscillators that stop in quantum 0 + 1 sustained oscillator
  let bus = ctx.create_gain()
  bus.gain().set_value(0.5)
  bus.connect(ctx.destination())
  for _ in 0..<500 {
    let o = ctx.create_oscillator()
    o.frequency().set_value(440.0)
    o.connect(bus)
    o.start(when=0.0)
    o.stop(when=64.0 / sr)
  }
  let cs = ctx.create_constant_source()
  cs.offset().set_value(0.5)
  cs.connect(bus)
  cs.start(when=256.0 / sr)
  let out = ctx.start_rendering_sync()
  // After all 500 one-shots retire, only cs (0.5 * 0.5 = 0.25) remains cleanly
  assert_true((out.get_channel_data(0)[512].to_double() - 0.25).abs() < 1.0e-4)
}

///|
test "WebAudio: Zero-copy live AudioContext::pump into CaptureAudioOutputDriver" {
  let drv = @WebAudio.CaptureAudioOutputDriver::new()
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    driver=drv,
  )
  let cs = ctx.create_constant_source()
  cs.offset().set_value(0.25)
  cs.connect(ctx.destination())
  cs.start(when=0.0)
  let frames = ctx.pump(max_quanta=4)
  assert_eq(frames, 512)
  match drv.last_stream() {
    Some(s) => {
      assert_eq(s.captured_frames(), 512)
      let samples = s.captured_samples()
      assert_eq(samples.length(), 1024)
      assert_true((samples[100].to_double() - 0.25).abs() < 1.0e-5)
    }
    None => fail("expected CaptureAudioOutputStream")
  }
  ctx.close_sync()
}
