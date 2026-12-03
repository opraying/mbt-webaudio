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

///|
test "WebAudio: DSP edge cases (negative rate intro, huge detune, WAV 0x7FFFFFFF, strict MP3 sniff, short resample)" {
  // 1. Crafted WAV with chunk_size = 0x7FFFFFFF must fail cleanly without Int32 wrap panic
  let bad_wav = Bytes::from_array([
    b'R', b'I', b'F', b'F', 44, 0, 0, 0, b'W', b'A', b'V', b'E', b'J', b'U', b'N',
    b'K', 0xFF, 0xFF, 0xFF, 0x7F, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
  ])
  let wav_err = try {
    ignore(@WebAudio.decode_wav_bytes(bad_wav[:]))
    false
  } catch {
    _ => true
  }
  assert_true(wav_err)

  // 2. Strict MP3 sync sniff rejects reserved MPEG version/layer (0xFF 0xE8)
  let bogus_sync = Bytes::from_array([0xFF, 0xE8, 0x90, 0x00])
  assert_eq(@WebAudio.sniff_audio_format(bogus_sync[:]), "unknown")
  let valid_mp3 = Bytes::from_array([0xFF, 0xFB, 0x90, 0x00])
  assert_eq(@WebAudio.sniff_audio_format(valid_mp3[:]), "mp3")

  // 3. Short buffer resample preserves exact rate ratio (24k -> 48k steps by 0.5, not 1/3)
  let short_buf = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=4,
    sample_rate=24000.0,
  )
  let sc = short_buf.get_channel_data(0)
  sc[0] = 0.0F
  sc[1] = 1.0F
  sc[2] = 2.0F
  sc[3] = 3.0F
  let up = short_buf.resample(48000.0)
  assert_eq(up.length(), 8)
  // Frame 2 at 48kHz corresponds to pos = 1.0 in 24kHz -> value 1.0 (not 0.857)
  assert_true((up.get_channel_data(0)[2].to_double() - 1.0).abs() < 0.01)

  // 4. BufferSource: negative playbackRate in pre-loop intro must not panic OOB
  let g1 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=128,
    sample_rate=48000.0,
  )
  let b1 = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  )
  let b1c = b1.get_channel_data(0)
  for i = 0; i < 256; i = i + 1 {
    b1c[i] = Float::from_double(if i < 100 { 0.25 } else { 0.75 })
  }
  let s1 = g1.create_buffer_source()
  s1.set_buffer(Some(b1))
  s1.set_loop(true)
  s1.set_loop_start(100.0 / 48000.0)
  s1.set_loop_end(200.0 / 48000.0)
  s1.playback_rate().set_value(-1.5)
  s1.connect(g1.destination())
  s1.start(offset=10.0 / 48000.0)
  let out1 = g1.start_rendering_sync()
  assert_true(out1.get_channel_data(0)[0].to_double().abs() <= 1.0)

  // 5. BufferSource: huge detune must not infinite-loop in loop wrap
  let g2 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=128,
    sample_rate=48000.0,
  )
  let s2 = g2.create_buffer_source()
  s2.set_buffer(Some(b1))
  s2.set_loop(true)
  s2.set_loop_start(0.0)
  s2.set_loop_end(100.0 / 48000.0)
  s2.detune().set_value(1.0e7)
  s2.connect(g2.destination())
  s2.start()
  let out2 = g2.start_rendering_sync()
  assert_true(!out2.get_channel_data(0)[0].to_double().is_nan())

  // 6. BufferSource: pre-loop fractional playback must not mix loop body samples into intro
  let g3 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=128,
    sample_rate=48000.0,
  )
  let s3 = g3.create_buffer_source()
  s3.set_buffer(Some(b1))
  s3.set_loop(true)
  s3.set_loop_start(100.0 / 48000.0)
  s3.set_loop_end(200.0 / 48000.0)
  s3.playback_rate().set_value(0.5)
  s3.connect(g3.destination())
  s3.start(offset=2.0 / 48000.0)
  let out3 = g3.start_rendering_sync()
  // First 20 samples are deep in intro (constant 0.25), must stay 0.25 (not pulled from 0.75 loop region)
  assert_true((out3.get_channel_data(0)[5].to_double() - 0.25).abs() < 1.0e-4)

  // 7. BufferSource: W3C loopStart >= loopEnd falls back to full buffer loop
  let g4 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=128,
    sample_rate=48000.0,
  )
  let s4 = g4.create_buffer_source()
  let short_loop = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=16,
    sample_rate=48000.0,
  )
  let slc = short_loop.get_channel_data(0)
  for i = 0; i < 16; i = i + 1 {
    slc[i] = 0.5F
  }
  s4.set_buffer(Some(short_loop))
  s4.set_loop(true)
  s4.set_loop_start(10.0 / 48000.0)
  s4.set_loop_end(5.0 / 48000.0)
  s4.connect(g4.destination())
  s4.start()
  let out4 = g4.start_rendering_sync()
  assert_true((out4.get_channel_data(0)[64].to_double() - 0.5).abs() < 1.0e-4)
}

///|
test "WebAudio v0.5.2 DSP hardening: NaN/Inf recovery, Convolver 2ch->1ch->2ch, entered loop, >8ch input, silent_out" {
  // 1. DynamicsCompressor & BiquadFilter survive +Inf/NaN impulse and extreme gain/Q
  let ctx1 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=512,
    sample_rate=48000.0,
  )
  let imp = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=512,
    sample_rate=48000.0,
  )
  let ic = imp.get_channel_data(0)
  for i = 0; i < 512; i = i + 1 {
    ic[i] = 0.25F
  }
  ic[10] = Float::from_double(1.0 / 0.0)
  ic[11] = Float::from_double(0.0 / 0.0)
  let src1 = ctx1.create_buffer_source()
  src1.set_buffer(Some(imp))
  let bq = ctx1.create_biquad_filter()
  bq.set_type(@WebAudio.BiquadFilterType::Lowpass)
  bq.q().set_value(20000.0)
  bq.gain().set_value(20000.0)
  let comp = ctx1.create_dynamics_compressor()
  src1.connect(bq)
  bq.connect(comp)
  comp.connect(ctx1.destination())
  src1.start()
  let out1 = ctx1.start_rendering_sync()
  let out1c = out1.get_channel_data(0)
  for i = 256; i < 512; i = i + 1 {
    let v = out1c[i].to_double()
    assert_true(!v.is_nan() && !v.is_inf())
  }

  // 2. ConvolverNode: 2ch -> 1ch -> 2ch leaves no stale R-channel ghost echo
  let ctx2 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=512,
    sample_rate=48000.0,
  )
  let ir = @WebAudio.AudioBuffer::new(
    number_of_channels=2,
    length=128,
    sample_rate=48000.0,
  )
  // Impulse at delay 64 on both channels
  ir.get_channel_data(0)[64] = 1.0F
  ir.get_channel_data(1)[64] = 1.0F
  let conv = ctx2.create_convolver()
  conv.set_normalize(false)
  conv.set_buffer(Some(ir))
  conv.connect(ctx2.destination())
  // Stereo source active only in quantum 0 (R channel loud = 1.0, L = 0.0)
  let st_buf = @WebAudio.AudioBuffer::new(
    number_of_channels=2,
    length=128,
    sample_rate=48000.0,
  )
  for i = 0; i < 128; i = i + 1 {
    st_buf.get_channel_data(1)[i] = 1.0F
  }
  let s_st = ctx2.create_buffer_source()
  s_st.set_buffer(Some(st_buf))
  s_st.connect(conv)
  s_st.start(when=0.0)
  // Silence stereo burst from 128..384 so R history flushes while mono runs
  let mono_buf = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  )
  let s_mono = ctx2.create_buffer_source()
  s_mono.set_buffer(Some(mono_buf))
  s_mono.connect(conv)
  s_mono.start(when=128.0 / 48000.0)
  // Quiet stereo source at quantum 3 (frames 384..512)
  let quiet_st = @WebAudio.AudioBuffer::new(
    number_of_channels=2,
    length=128,
    sample_rate=48000.0,
  )
  let s_st2 = ctx2.create_buffer_source()
  s_st2.set_buffer(Some(quiet_st))
  s_st2.connect(conv)
  s_st2.start(when=384.0 / 48000.0)
  let out2 = ctx2.start_rendering_sync()
  // By frame 384, R channel history must have been zeroed during mono phase
  for i = 384; i < 512; i = i + 1 {
    assert_true(out2.get_channel_data(1)[i].to_double().abs() < 1.0e-5)
  }

  // 3. BufferSource: entering loop from pre-loop intro then reversing playbackRate wraps in loop
  let ctx3 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=512,
    sample_rate=48000.0,
  )
  let lb = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  )
  let lbc = lb.get_channel_data(0)
  for i = 0; i < 256; i = i + 1 {
    lbc[i] = if i < 64 { 0.1F } else { 0.75F }
  }
  let s_loop = ctx3.create_buffer_source()
  s_loop.set_buffer(Some(lb))
  s_loop.set_loop(true)
  s_loop.set_loop_start(64.0 / 48000.0)
  s_loop.set_loop_end(160.0 / 48000.0)
  // Forward through intro (0..64) into loop (64..128), then reverse at frame 128
  ignore(s_loop.playback_rate().set_value_at_time(1.0, 0.0))
  ignore(s_loop.playback_rate().set_value_at_time(-1.0, 128.0 / 48000.0))
  s_loop.connect(ctx3.destination())
  s_loop.start(offset=0.0)
  // Also verify bufferless BufferSource start + stop retires cleanly without error
  let s_empty = ctx3.create_buffer_source()
  s_empty.connect(ctx3.destination())
  s_empty.start(when=0.0)
  s_empty.stop(when=64.0 / 48000.0)
  let out3 = ctx3.start_rendering_sync()
  // Frames 300..500 must still be looping inside [64, 160) (value 0.75), not ended at 0.0
  assert_true((out3.get_channel_data(0)[400].to_double() - 0.75).abs() < 1.0e-3)

  // 4. LoopbackAudioInputStream supports >8 channels (up to 32)
  let cap16 = @WebAudio.LoopbackAudioInputStream::new(
    sample_rate=48000.0,
    channels=16,
  )
  cap16.start()
  assert_eq(cap16.channels(), 16)
  let in16 = FixedArray::makei(16 * 4, fn(i) {
    Float::from_double((i % 16 + 1).to_double() * 0.05)
  })
  assert_eq(cap16.inject_samples(in16, frame_count=4), 4)
  let out16 = FixedArray::make(16 * 4, 0.0F)
  assert_eq(cap16.pull_f32_samples(out16, 4), 4)
  assert_true((out16[15].to_double() - 0.8).abs() < 1.0e-4)

  // 5. silent_out propagation across Gain -> StereoPanner -> Panner3D -> Analyser, waking on delayed start
  let ctx5 = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=512,
    sample_rate=48000.0,
  )
  let cs = ctx5.create_constant_source()
  cs.offset().set_value(0.5)
  let g = ctx5.create_gain()
  g.gain().set_value(0.5)
  let sp = ctx5.create_stereo_panner()
  sp.pan().set_value(0.0)
  let p3d = ctx5.create_panner()
  let an = ctx5.create_analyser()
  cs.connect(g)
  g.connect(sp)
  sp.connect(p3d)
  p3d.connect(an)
  an.connect(ctx5.destination())
  // Start in quantum 2 (frame 256): quanta 0..1 are silent, quanta 2..3 wake immediately
  cs.start(when=256.0 / 48000.0)
  let out5 = ctx5.start_rendering_sync()
  assert_eq(out5.get_channel_data(0)[10].to_double(), 0.0)
  assert_eq(out5.get_channel_data(1)[200].to_double(), 0.0)
  assert_true(out5.get_channel_data(0)[300].to_double().abs() > 0.05)
}
