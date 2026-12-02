///|
fn rms_f32(samples : FixedArray[Float]) -> Double {
  if samples.length() == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for i = 0; i < samples.length(); i = i + 1 {
    let v = samples[i].to_double()
    sum += v * v
  }
  (sum / samples.length().to_double()).sqrt()
}

///|
fn max_abs_f32(samples : FixedArray[Float]) -> Double {
  let mut peak = 0.0
  for i = 0; i < samples.length(); i = i + 1 {
    let v = samples[i].to_double().abs()
    if v > peak {
      peak = v
    }
  }
  peak
}

///|
fn count_zero_crossings(samples : FixedArray[Float]) -> Int32 {
  let mut count = 0
  for i = 1; i < samples.length(); i = i + 1 {
    let a = samples[i - 1].to_double()
    let b = samples[i].to_double()
    if a <= 0.0 && b > 0.0 {
      count += 1
    }
  }
  count
}

///|
test "WebAudio: AudioGraph lifecycle and current_time progression" {
  let g = @WebAudio.AudioGraph::new(sample_rate=48000.0, channels=2)
  assert_eq(g.state(), @WebAudio.AudioContextState::Running)
  assert_eq(g.sample_rate(), 48000.0)
  assert_eq(g.channels(), 2)
  assert_eq(g.current_frame(), 0L)
  let _ = g.render_quantum_planar()
  assert_eq(g.current_frame(), 128L)
  assert_true((g.current_time() - 128.0 / 48000.0).abs() < 1.0e-9)
  g.suspend_ctx()
  assert_eq(g.state(), @WebAudio.AudioContextState::Suspended)
  let _ = g.render_quantum_planar()
  assert_eq(g.current_frame(), 128L)
  g.resume_ctx()
  assert_eq(g.state(), @WebAudio.AudioContextState::Running)
  let _ = g.render_quantum_planar()
  assert_eq(g.current_frame(), 256L)
  g.close()
  assert_eq(g.state(), @WebAudio.AudioContextState::Closed)
}

///|
test "WebAudio: AudioParam automation timeline and audio-rate modulation" {
  let sr = 48000.0
  let len = 4800
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=len,
    sample_rate=sr,
  )
  let cs = ctx.create_constant_source()
  cs.offset().set_value(1.0)
  let g = ctx.create_gain()
  g.gain().set_value(0.0)
  let _ = g.gain().set_value_at_time(0.2, 0.0)
  let _ = g.gain().linear_ramp_to_value_at_time(0.8, 0.05)
  let _ = g.gain().exponential_ramp_to_value_at_time(0.1, 0.1)
  cs.connect(g)
  g.connect(ctx.destination())
  cs.start(when=0.0)
  let buf = ctx.start_rendering_sync()
  let ch = buf.get_channel_data(0)
  assert_true((ch[0].to_double() - 0.2).abs() < 0.02)
  // Midpoint of linear ramp at t=0.025s (frame 1200) -> ~0.5
  assert_true((ch[1200].to_double() - 0.5).abs() < 0.03)
  // End of linear ramp at t=0.05s (frame 2400) -> ~0.8
  assert_true((ch[2400].to_double() - 0.8).abs() < 0.03)
  // End of exponential ramp at t=0.1s (frame 4799) -> ~0.1
  assert_true((ch[4799].to_double() - 0.1).abs() < 0.03)

  // Test set_target_at_time, set_value_curve_at_time, cancel_and_hold, and a-rate modulation
  let ctx2 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=2048,
    sample_rate=sr,
  )
  let src = ctx2.create_constant_source()
  src.offset().set_value(1.0)
  let mod_src = ctx2.create_constant_source()
  mod_src.offset().set_value(0.25)
  let gain2 = ctx2.create_gain()
  gain2.gain().set_value(0.5)
  let curve : FixedArray[Double] = [0.2, 0.6, 0.4]
  let _ = gain2.gain().set_value_curve_at_time(curve[:], 0.0, 0.02)
  let _ = gain2.gain().set_target_at_time(1.0, 0.03, 0.01)
  let _ = gain2.gain().cancel_and_hold_at_time(0.02)
  mod_src.connect_param(gain2.gain())
  src.connect(gain2)
  gain2.connect(ctx2.destination())
  src.start(when=0.0)
  mod_src.start(when=0.0)
  let buf2 = ctx2.start_rendering_sync()
  let ch2 = buf2.get_channel_data(0)
  // At t=0: curve[0]=0.2 + mod 0.25 = 0.45
  assert_true((ch2[0].to_double() - 0.45).abs() < 0.03)
  // After t=0.02 (frame > 960): held at 0.4 + mod 0.25 = 0.65
  assert_true((ch2[1800].to_double() - 0.65).abs() < 0.03)
}

///|
test "WebAudio: OscillatorNode waveforms, detune, and PeriodicWave" {
  let sr = 48000.0
  let len = 4800 // 0.1s -> 440Hz = 44 cycles
  let types : Array[@WebAudio.OscillatorType] = [
    Sine,
    Square,
    Sawtooth,
    Triangle,
  ]
  for ty in types {
    let ctx = @WebAudio.OfflineAudioContext::new(
      number_of_channels=1,
      length=len,
      sample_rate=sr,
    )
    let osc = ctx.create_oscillator()
    osc.set_type(ty)
    osc.frequency().set_value(440.0)
    osc.connect(ctx.destination())
    osc.start(when=0.0)
    osc.stop(when=0.08)
    let buf = ctx.start_rendering_sync()
    let ch = buf.get_channel_data(0)
    assert_true(rms_f32(ch) > 0.3)
    // Stopped after 0.08s (frame 3840)
    assert_true(ch[4200].to_double().abs() < 1.0e-5)
  }

  // Detune +1200 cents doubles 220Hz -> 440Hz (~44 crossings in 0.1s)
  let ctx_d = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=len,
    sample_rate=sr,
  )
  let osc_d = ctx_d.create_oscillator()
  osc_d.set_type(Sine)
  osc_d.frequency().set_value(220.0)
  osc_d.detune().set_value(1200.0)
  osc_d.connect(ctx_d.destination())
  osc_d.start(when=0.0)
  let buf_d = ctx_d.start_rendering_sync()
  let zc = count_zero_crossings(buf_d.get_channel_data(0))
  assert_true(zc >= 42 && zc <= 46)

  // PeriodicWave with 2nd harmonic
  let ctx_pw = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=len,
    sample_rate=sr,
  )
  let real : FixedArray[Double] = [0.0, 0.0, 0.0]
  let imag : FixedArray[Double] = [0.0, 0.0, 1.0]
  let pw = ctx_pw.create_periodic_wave(real[:], imag[:])
  let osc_pw = ctx_pw.create_oscillator()
  osc_pw.set_periodic_wave(pw)
  assert_eq(osc_pw.osc_type(), @WebAudio.OscillatorType::Custom)
  osc_pw.frequency().set_value(220.0)
  osc_pw.connect(ctx_pw.destination())
  osc_pw.start(when=0.0)
  let buf_pw = ctx_pw.start_rendering_sync()
  let zc_pw = count_zero_crossings(buf_pw.get_channel_data(0))
  assert_true(zc_pw >= 42 && zc_pw <= 46)
}

///|
test "WebAudio: AudioBufferSourceNode playback, offset, duration, rate, and looping" {
  let sr = 48000.0
  let src_buf = @WebAudio.AudioBuffer::new(
    number_of_channels=2,
    length=100,
    sample_rate=sr,
  )
  let l = src_buf.get_channel_data(0)
  let r = src_buf.get_channel_data(1)
  for i = 0; i < 100; i = i + 1 {
    l[i] = Float::from_double((i + 1).to_double() / 100.0)
    r[i] = Float::from_double(-((i + 1).to_double() / 100.0))
  }

  // Loop 100-sample ramp over 512 samples
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=512,
    sample_rate=sr,
  )
  let node = ctx.create_buffer_source()
  node.set_buffer(Some(src_buf))
  node.set_loop(true)
  node.set_loop_start(0.0)
  node.set_loop_end(100.0 / sr)
  node.connect(ctx.destination())
  node.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let ol = out.get_channel_data(0)
  let or_ = out.get_channel_data(1)
  assert_true((ol[0].to_double() - 0.01).abs() < 0.02)
  assert_true((ol[100].to_double() - 0.01).abs() < 0.02)
  assert_true((ol[250].to_double() - 0.51).abs() < 0.02)
  assert_true((or_[250].to_double() + 0.51).abs() < 0.02)

  // Offset + duration + 2x playback_rate
  let ctx2 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=sr,
  )
  let node2 = ctx2.create_buffer_source()
  node2.set_buffer(Some(src_buf))
  node2.playback_rate().set_value(2.0)
  node2.connect(ctx2.destination())
  node2.start(when=0.0, offset=20.0 / sr, duration=20.0 / sr)
  let out2 = ctx2.start_rendering_sync()
  let o2 = out2.get_channel_data(0)
  assert_true((o2[0].to_double() - 0.21).abs() < 0.02)
  assert_true((o2[5].to_double() - 0.31).abs() < 0.02)
  // After duration=20 samples at rate 2.0 (10 output frames), must be silent
  assert_true(o2[30].to_double().abs() < 1.0e-5)
}

///|
test "WebAudio: WAV encode/decode roundtrip and AudioBuffer resample" {
  let buf = @WebAudio.AudioBuffer::new(
    number_of_channels=2,
    length=256,
    sample_rate=44100.0,
  )
  let l = buf.get_channel_data(0)
  let r = buf.get_channel_data(1)
  for i = 0; i < 256; i = i + 1 {
    let phase = 2.0 * @math.PI * 440.0 * i.to_double() / 44100.0
    l[i] = Float::from_double(@math.sin(phase) * 0.5)
    r[i] = Float::from_double(@math.cos(phase) * 0.25)
  }
  let wav16 = @WebAudio.encode_audio_buffer_wav(buf)
  let dec16 = @WebAudio.decode_wav_bytes(wav16[:])
  assert_eq(dec16.number_of_channels(), 2)
  assert_eq(dec16.length(), 256)
  assert_eq(dec16.sample_rate(), 44100.0)
  assert_true(
    (dec16.get_channel_data(0)[10].to_double() - l[10].to_double()).abs() <
    0.002,
  )

  let wav32 = @WebAudio.encode_audio_buffer_wav_f32(buf)
  let dec32 = @WebAudio.decode_wav_bytes(wav32[:])
  assert_true(
    (dec32.get_channel_data(1)[20].to_double() - r[20].to_double()).abs() <
    1.0e-5,
  )

  let resampled = buf.resample(48000.0)
  assert_eq(resampled.sample_rate(), 48000.0)
  assert_eq(resampled.number_of_channels(), 2)
  assert_true(resampled.length() > 256)
  assert_true(max_abs_f32(resampled.get_channel_data(0)) > 0.4)
}
