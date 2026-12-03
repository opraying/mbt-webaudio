///|
/// v0.5.3 white-box regression tests: SPSC loopback ring, single-pass
/// Convolver IR FFT, AudioParam block cursor, ended BufferSource release, and
/// idle DSP wake-up.

///|
test "LoopbackAudioInputStream SPSC overflow drops newest without touching read_idx" {
  let lb = LoopbackAudioInputStream::new(channels=1, capacity_frames=256)
  lb.start()
  let mut seq = 0
  fn next_block(n : Int32, from : Int32) -> FixedArray[Float] {
    FixedArray::makei(n, fn(i) { Float::from_int(from + i) })
  }
  // Fill 200, drain 150 -> read_idx = 150, write_idx = 200.
  assert_eq(lb.inject_samples(next_block(200, seq)), 200)
  seq += 200
  let out = FixedArray::make(256, Float::from_double(0.0))
  assert_eq(lb.pull_f32_samples(out, 150), 150)
  assert_eq(lb.read_idx, 150L)
  assert_eq(lb.write_idx, 200L)
  // 206 free: 200 accepted, then only 6 of the next 10 (newest 4 dropped).
  assert_eq(lb.inject_samples(next_block(200, seq)), 200)
  seq += 200
  assert_eq(lb.inject_samples(next_block(10, seq)), 6)
  // Overflow must never move the consumer cursor.
  assert_eq(lb.read_idx, 150L)
  assert_eq(lb.write_idx, 406L)
  assert_eq(lb.available_read_frames(), 256)
  // Ring is full: further pushes are rejected outright.
  assert_eq(lb.inject_samples(next_block(4, 9999)), 0)
  // Drain everything: strictly increasing sequence 150..405 across the wrap.
  assert_eq(lb.pull_f32_samples(out, 256), 256)
  for i = 0; i < 256; i = i + 1 {
    assert_eq(out[i], Float::from_int(150 + i))
  }
  assert_eq(lb.available_read_frames(), 0)
  // Many wraparounds with odd sizes keep the stream contiguous.
  let mut expect = 0
  let mut produced = 0
  let block = FixedArray::make(97, Float::from_double(0.0))
  for _round = 0; _round < 200; _round = _round + 1 {
    for i = 0; i < 97; i = i + 1 {
      block[i] = Float::from_int(produced + i)
    }
    assert_eq(lb.inject_samples(block), 97)
    produced += 97
    let got = lb.pull_f32_samples(out, 97)
    assert_eq(got, 97)
    for i = 0; i < got; i = i + 1 {
      assert_eq(out[i], Float::from_int(expect))
      expect += 1
    }
  }
  assert_true(lb.write_idx > 256L * 50L)
  assert_eq(lb.write_idx - lb.read_idx, 0L)
  lb.close()
  assert_eq(lb.inject_samples(block), -1)
}

///|
test "ConvolverState::set_ir single FFT pass matches reference DFT" {
  let st : ConvolverState = {
    buffer: None,
    normalize: false,
    ir: [],
    ir_len: 0,
    scale: 1.0,
    hist: [],
    hist_pos: 0,
    use_fft: false,
    num_parts: 0,
    ir_spec_re: [],
    ir_spec_im: [],
    fdl_re: [],
    fdl_im: [],
    fdl_pos: 0,
    overlap: [],
    acc_re: FixedArray::make(CONVOLVER_FFT_SIZE, 0.0),
    acc_im: FixedArray::make(CONVOLVER_FFT_SIZE, 0.0),
    quiet_quanta: 0,
  }
  let len = 300
  let ir = AudioBuffer::new(
    number_of_channels=2,
    length=len,
    sample_rate=48000.0,
  )
  for c = 0; c < 2; c = c + 1 {
    let p = ir.get_channel_data(c)
    for i = 0; i < len; i = i + 1 {
      p[i] = Float::from_double(
        @math.sin(0.37 * i.to_double() + c.to_double()) *
        @math.exp(-i.to_double() / 90.0),
      )
    }
  }
  st.set_ir(Some(ir))
  assert_true(st.use_fft)
  assert_eq(st.num_parts, 3)
  assert_eq(st.quiet_quanta, CONVOLVER_QUIET_SATURATED)
  let n = CONVOLVER_FFT_SIZE
  for c = 0; c < 2; c = c + 1 {
    let plane = ir.get_channel_data(c)
    for p = 0; p < st.num_parts; p = p + 1 {
      let sr = st.ir_spec_re[c][p]
      let si = st.ir_spec_im[c][p]
      for k = 0; k < n; k = k + 7 {
        let mut ref_re = 0.0
        let mut ref_im = 0.0
        for j = 0; j < RENDER_QUANTUM_FRAMES; j = j + 1 {
          let idx = p * RENDER_QUANTUM_FRAMES + j
          if idx < len {
            let x = plane[idx].to_double()
            let ang = -2.0 * @math.PI * (k * j).to_double() / n.to_double()
            ref_re += x * @math.cos(ang)
            ref_im += x * @math.sin(ang)
          }
        }
        assert_true((sr[k] - ref_re).abs() < 1.0e-9)
        assert_true((si[k] - ref_im).abs() < 1.0e-9)
      }
    }
  }
}

///|
test "fft_radix2_inplace stage LUT round-trips up to 2^16" {
  let n = 1 << 16
  let re = FixedArray::makei(n, fn(i) { @math.sin(i.to_double() * 0.001) })
  let im = FixedArray::make(n, 0.0)
  let orig = re.copy()
  fft_radix2_inplace(re, im)
  ifft_radix2_inplace(re, im)
  for i = 0; i < n; i = i + 997 {
    assert_true((re[i] - orig[i]).abs() < 1.0e-9)
    assert_true(im[i].abs() < 1.0e-9)
  }
}

///|
test "eval_intrinsic_block is bit-identical to per-sample eval across a multi-event schedule" {
  let st = ParamState::new(0.25, -1000.0, 1000.0)
  let sr = 48000.0
  st.schedule_set_value_at_time(1.0, 0.001)
  st.schedule_linear_ramp(3.0, 0.004)
  st.schedule_exponential_ramp(0.5, 0.009)
  st.schedule_set_target(-2.0, 0.011, 0.002)
  st.schedule_set_value_at_time(4.0, 0.0175)
  st.schedule_set_value_curve([4.0, -1.0, 2.0, 0.0], 0.02, 0.0031)
  st.schedule_linear_ramp(7.0, 0.03)
  st.schedule_set_target(1.5, 0.035, 0.0)
  st.schedule_set_value_at_time(-3.0, 0.04)
  st.schedule_set_target(9.0, 0.042, 0.004)
  let out = FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0)
  for q = 0; q < 24; q = q + 1 {
    let frame0 = (q * RENDER_QUANTUM_FRAMES).to_double()
    eval_intrinsic_block(st, frame0, sr, out)
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let expected = eval_intrinsic_at(st, (frame0 + i.to_double()) / sr)
      assert_eq(out[i], expected)
    }
  }
  // Constant gap strictly between events (quantum fully before 1 s).
  let gap = ParamState::new(0.0, -10.0, 10.0)
  gap.schedule_set_value_at_time(2.0, 0.0)
  gap.schedule_set_value_at_time(5.0, 1.0)
  eval_intrinsic_block(gap, 1280.0, sr, out)
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    assert_eq(out[i], 2.0)
  }
}

///|
test "OfflineAudioContext AudioParam multi-event schedule renders sample-accurately" {
  let sr = 48000.0
  let ctx = OfflineAudioContext::new(
    number_of_channels=1,
    length=2048,
    sample_rate=sr,
  )
  let cs = ctx.create_constant_source()
  let off = cs.offset()
  off.set_value(0.0)
  ignore(off.set_value_at_time(0.5, 100.0 / sr))
  ignore(off.linear_ramp_to_value_at_time(1.0, 600.0 / sr))
  ignore(off.set_value_at_time(0.25, 1000.0 / sr))
  ignore(off.exponential_ramp_to_value_at_time(0.5, 1500.0 / sr))
  cs.connect(ctx.destination())
  cs.start()
  let out = ctx.start_rendering_sync().get_channel_data(0)
  assert_true(out[50].to_double().abs() < 1.0e-6)
  assert_true((out[100].to_double() - 0.5).abs() < 1.0e-6)
  // Linear ramp midpoint (frame 350 of 100..600).
  assert_true((out[350].to_double() - 0.75).abs() < 1.0e-4)
  assert_true((out[800].to_double() - 1.0).abs() < 1.0e-6)
  assert_true((out[1000].to_double() - 0.25).abs() < 1.0e-6)
  // Exponential midpoint: 0.25 * 2^0.5.
  assert_true((out[1250].to_double() - 0.25 * 2.0.sqrt()).abs() < 1.0e-4)
  assert_true((out[2000].to_double() - 0.5).abs() < 1.0e-6)
}

///|
test "ended BufferSource releases its AudioBuffer" {
  let ctx = OfflineAudioContext::new(
    number_of_channels=1,
    length=1024,
    sample_rate=48000.0,
  )
  let buf = AudioBuffer::new(
    number_of_channels=1,
    length=200,
    sample_rate=48000.0,
  )
  buf.get_channel_data(0)[0] = 1.0F
  let src = ctx.create_buffer_source()
  src.set_buffer(Some(buf))
  src.connect(ctx.destination())
  src.start()
  // A looping source never ends and keeps its buffer.
  let keep = ctx.create_buffer_source()
  keep.set_buffer(Some(buf))
  keep.set_loop(true)
  keep.connect(ctx.destination())
  keep.start()
  assert_true(src.buffer() is Some(_))
  let out = ctx.start_rendering_sync()
  assert_true(out.get_channel_data(0)[0].to_double() > 0.5)
  assert_true(src.buffer() is None)
  assert_true(keep.buffer() is Some(_))
}

///|
test "idle Biquad/IIR/Delay/Convolver/Compressor wake immediately from silence" {
  let sr = 48000.0
  let ctx = OfflineAudioContext::new(
    number_of_channels=1,
    length=4096,
    sample_rate=sr,
  )
  let cs = ctx.create_constant_source()
  cs.offset().set_value(0.5)
  let bq = ctx.create_biquad_filter()
  bq.set_type(BiquadFilterType::Allpass)
  let iir = ctx.create_iir_filter([1.0], [1.0])
  let dl = ctx.create_delay(max_delay_time=0.01)
  dl.delay_time().set_value(0.0)
  let ir = AudioBuffer::new(number_of_channels=1, length=300, sample_rate=sr)
  ir.get_channel_data(0)[0] = 1.0F
  let conv = ctx.create_convolver()
  conv.set_normalize(false)
  conv.set_buffer(Some(ir))
  let comp = ctx.create_dynamics_compressor()
  cs.connect(bq)
  bq.connect(iir)
  iir.connect(dl)
  dl.connect(conv)
  conv.connect(comp)
  comp.connect(ctx.destination())
  // 2048 frames (16 quanta) of pure silence first, then a sustained DC step.
  let start_frame = 2048
  cs.start(when=start_frame.to_double() / sr)
  let out = ctx.start_rendering_sync().get_channel_data(0)
  for i = 0; i < start_frame; i = i + 1 {
    assert_eq(out[i].to_double(), 0.0)
  }
  // The very first post-silence quantum is audible (no stale idle state).
  let mut audible = false
  for i = start_frame; i < start_frame + RENDER_QUANTUM_FRAMES; i = i + 1 {
    if out[i].to_double().abs() > 1.0e-3 {
      audible = true
    }
  }
  assert_true(audible)
  assert_true(out[4000].to_double().abs() > 1.0e-3)
  assert_true(comp.reduction() <= 0.0)
}

///|
test "Compressor reduction meter keeps releasing through silent input" {
  let sr = 48000.0
  let ctx = OfflineAudioContext::new(
    number_of_channels=1,
    length=48000,
    sample_rate=sr,
  )
  let cs = ctx.create_constant_source()
  cs.offset().set_value(1.0)
  let comp = ctx.create_dynamics_compressor()
  cs.connect(comp)
  comp.connect(ctx.destination())
  cs.start()
  cs.stop(when=0.1)
  let out = ctx.start_rendering_sync().get_channel_data(0)
  assert_true(out[2400].to_double() > 0.0)
  assert_eq(out[47000].to_double(), 0.0)
  // 0.9 s of silence with release = 0.25 s: the meter must have recovered
  // most of the way back toward 0 dB instead of freezing.
  let red = comp.reduction()
  assert_true(red <= 0.0 && red > -1.0)
}
