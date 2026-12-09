///|
/// Per-quantum / per-command hot-path regression tests and micro-benchmarks.

///|
fn hp_build_rich(base : BaseAudioContext) -> Unit raise {
  let sr = 48000.0
  let osc = base.create_oscillator()
  osc.frequency().set_value(220.0)
  let osc2 = base.create_oscillator()
  osc2.set_type(OscillatorType::Sawtooth)
  let g = base.create_gain()
  ignore(g.gain().set_value_at_time(0.0, 0.0))
  ignore(g.gain().linear_ramp_to_value_at_time(0.8, 0.05))
  ignore(g.gain().set_target_at_time(0.2, 0.1, 0.05))
  let bq = base.create_biquad_filter()
  // a-rate frequency ramp -> per-sample coefficient path.
  ignore(bq.frequency().exponential_ramp_to_value_at_time(4000.0, 0.2))
  let peq = base.create_biquad_filter()
  peq.set_type(BiquadFilterType::Peaking)
  peq.gain().set_value(6.0)
  ignore(peq.frequency().linear_ramp_to_value_at_time(2000.0, 0.15))
  let sp = base.create_stereo_panner()
  let pn = base.create_panner()
  let dl = base.create_delay(max_delay_time=0.5)
  dl.delay_time().set_value(0.0123)
  let ws = base.create_wave_shaper()
  ws.set_curve(Some([-1.0, -0.5, 0.0, 0.5, 1.0]))
  let comp = base.create_dynamics_compressor()
  let an = base.create_analyser()
  let ir = base.create_buffer(2, 700, sr)
  for c = 0; c < 2; c = c + 1 {
    let p = ir.get_channel_data(c)
    for i = 0; i < 700; i = i + 1 {
      p[i] = Float::from_double(
        @math.sin(i.to_double() * 0.3) * @math.exp(-i.to_double() / 100.0),
      )
    }
  }
  let conv = base.create_convolver()
  conv.set_buffer(Some(ir))
  let src = base.create_buffer_source()
  src.set_buffer(Some(ir))
  src.set_loop(true)
  let cs = base.create_constant_source()
  cs.offset().set_value(0.1)
  cs.connect_param(g.gain())
  osc.connect(g)
  osc2.connect(bq)
  bq.connect(peq)
  src.connect(g)
  peq.connect(g)
  g.connect(sp)
  sp.connect(pn)
  pn.connect(dl)
  dl.connect(ws)
  ws.connect(conv)
  conv.connect(comp)
  g.connect(comp)
  comp.connect(an)
  an.connect(base.destination())
  osc.start()
  osc2.start()
  src.start()
  cs.start()
}

///|
fn hp_render_rich(frames : Int32) -> FixedArray[Float] raise {
  let ctx = OfflineAudioContext::new(
    number_of_channels=2,
    length=frames,
    sample_rate=48000.0,
  )
  hp_build_rich(ctx.as_base())
  ctx.start_rendering_sync().get_channel_data(0)
}

///|
fn hp_checksum(d : FixedArray[Float]) -> UInt64 {
  let mut h = 1469598103934665603UL
  for i = 0; i < d.length(); i = i + 1 {
    h = (h ^ d[i].reinterpret_as_uint().to_uint64()) * 1099511628211UL
  }
  h
}

///|
fn hp_host_commands(quanta : Int32) -> Double {
  let reg = AudioSessionRegistry::new()
  let ctx = reg.create_context(48000.0, 2, 0)
  let osc = reg.create_node(ctx, 2, 440.0, 0.0, "")
  let gain = reg.create_node(ctx, 1, 0.5, 0.0, "")
  let bq = reg.create_node(ctx, 3, 1000.0, 0.0, "")
  let dest = reg.destination_node_id(ctx)
  ignore(reg.connect_node(ctx, osc, bq, 0, 0))
  ignore(reg.connect_node(ctx, bq, gain, 0, 0))
  ignore(reg.connect_node(ctx, gain, dest, 0, 0))
  ignore(reg.start_node(ctx, osc, 0.0, 0.0, -1.0))
  ignore(reg.set_state(ctx, 1))
  let dst = FixedArray::make(256, Float::from_double(0.0))
  let mut acc = 0.0
  for q = 0; q < quanta; q = q + 1 {
    ignore(
      reg.param_schedule(
        ctx,
        gain,
        "gain",
        0,
        0.5 + (q % 7).to_double() * 0.01,
        0.0,
        0.0,
        b""[:],
      ),
    )
    ignore(reg.set_node_prop_num(ctx, bq, "channelCount", 2.0))
    acc += reg.param_get_value(ctx, gain, "gain")
    ignore(reg.pump_quantum_f32(ctx, dst))
    acc += dst[7].to_double()
  }
  ignore(reg.destroy_context(ctx))
  acc
}

///|
test "hot path: rich graph render checksum (parity anchor)" {
  let d = hp_render_rich(48000)
  println("RICH_CHECKSUM \{hp_checksum(d)}")
  println("HOST_ACC \{hp_host_commands(400)}")
}

///|
test "bench: rich graph offline render 0.25 s" (b : @bench.T) {
  b.bench(() => b.keep(hp_render_rich(12000) catch { _ => [] }))
}

///|
test "bench: host command + pump loop x200" (b : @bench.T) {
  b.bench(() => b.keep(hp_host_commands(200)))
}

///|
/// Pre-optimization `compute_biquad_coeffs` (verbatim) used as a parity oracle.
fn ref_compute_biquad_coeffs(
  ty : BiquadFilterType,
  sample_rate : Double,
  freq_hz : Double,
  detune_cents : Double,
  q_val : Double,
  gain_db : Double,
) -> BiquadCoeffs {
  let nyquist = sample_rate * 0.5
  let safe_detune = if is_finite_d(detune_cents) {
    clamp_d(detune_cents, -120000.0, 120000.0)
  } else {
    0.0
  }
  let safe_gain_db = if is_finite_d(gain_db) {
    clamp_d(gain_db, -1200.0, 1200.0)
  } else {
    0.0
  }
  let safe_q_db = if is_finite_d(q_val) {
    clamp_d(q_val, -1200.0, 1200.0)
  } else {
    0.0
  }
  let computed_freq = if safe_detune == 0.0 {
    freq_hz
  } else {
    freq_hz * @math.pow(2.0, safe_detune / 1200.0)
  }
  let f = if is_finite_d(computed_freq) {
    clamp_d(computed_freq, 0.0, nyquist)
  } else {
    0.0
  }
  let norm_f = f / nyquist
  if norm_f <= 0.0 {
    return match ty {
      Lowpass => { b0: 0.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Highpass => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Bandpass => { b0: 0.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Notch => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Allpass => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Peaking => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Lowshelf => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Highshelf => {
        let a = @math.pow(10.0, safe_gain_db / 20.0)
        { b0: a, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      }
    }
  }
  if norm_f >= 1.0 {
    return match ty {
      Lowpass => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Highpass => { b0: 0.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Bandpass => { b0: 0.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Notch => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Allpass => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Peaking => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      Lowshelf => {
        let a = @math.pow(10.0, safe_gain_db / 20.0)
        { b0: a, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
      }
      Highshelf => { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, }
    }
  }
  let w0 = @math.PI * norm_f
  let cos_w0 = @math.cos(w0)
  let sin_w0 = @math.sin(w0)
  let a_amp = @math.pow(10.0, safe_gain_db / 40.0)
  let (b0, b1, b2, a0, a1, a2) = match ty {
    Lowpass => {
      let alpha = sin_w0 / (2.0 * @math.pow(10.0, safe_q_db / 20.0))
      let one_m = 1.0 - cos_w0
      (0.5 * one_m, one_m, 0.5 * one_m, 1.0 + alpha, -2.0 * cos_w0, 1.0 - alpha)
    }
    Highpass => {
      let alpha = sin_w0 / (2.0 * @math.pow(10.0, safe_q_db / 20.0))
      let one_p = 1.0 + cos_w0
      (
        0.5 * one_p,
        -one_p,
        0.5 * one_p,
        1.0 + alpha,
        -2.0 * cos_w0,
        1.0 - alpha,
      )
    }
    Bandpass => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      (alpha, 0.0, -alpha, 1.0 + alpha, -2.0 * cos_w0, 1.0 - alpha)
    }
    Notch => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      (1.0, -2.0 * cos_w0, 1.0, 1.0 + alpha, -2.0 * cos_w0, 1.0 - alpha)
    }
    Allpass => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      (
        1.0 - alpha,
        -2.0 * cos_w0,
        1.0 + alpha,
        1.0 + alpha,
        -2.0 * cos_w0,
        1.0 - alpha,
      )
    }
    Peaking => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      (
        1.0 + alpha * a_amp,
        -2.0 * cos_w0,
        1.0 - alpha * a_amp,
        1.0 + alpha / a_amp,
        -2.0 * cos_w0,
        1.0 - alpha / a_amp,
      )
    }
    Lowshelf => {
      let alpha = sin_w0 * 0.5 * 2.0.sqrt()
      let two_sq = 2.0 * a_amp.sqrt() * alpha
      (
        a_amp * (a_amp + 1.0 - (a_amp - 1.0) * cos_w0 + two_sq),
        2.0 * a_amp * (a_amp - 1.0 - (a_amp + 1.0) * cos_w0),
        a_amp * (a_amp + 1.0 - (a_amp - 1.0) * cos_w0 - two_sq),
        a_amp + 1.0 + (a_amp - 1.0) * cos_w0 + two_sq,
        -2.0 * (a_amp - 1.0 + (a_amp + 1.0) * cos_w0),
        a_amp + 1.0 + (a_amp - 1.0) * cos_w0 - two_sq,
      )
    }
    Highshelf => {
      let alpha = sin_w0 * 0.5 * 2.0.sqrt()
      let two_sq = 2.0 * a_amp.sqrt() * alpha
      (
        a_amp * (a_amp + 1.0 + (a_amp - 1.0) * cos_w0 + two_sq),
        -2.0 * a_amp * (a_amp - 1.0 + (a_amp + 1.0) * cos_w0),
        a_amp * (a_amp + 1.0 + (a_amp - 1.0) * cos_w0 - two_sq),
        a_amp + 1.0 - (a_amp - 1.0) * cos_w0 + two_sq,
        2.0 * (a_amp - 1.0 - (a_amp + 1.0) * cos_w0),
        a_amp + 1.0 - (a_amp - 1.0) * cos_w0 - two_sq,
      )
    }
  }
  let inv = if a0.abs() > 1.0e-18 { 1.0 / a0 } else { 1.0 }
  { b0: b0 * inv, b1: b1 * inv, b2: b2 * inv, a1: a1 * inv, a2: a2 * inv, }
}

///|
/// Pre-optimization FFT (verbatim) used as a parity oracle.
fn ref_fft_radix2_inplace(
  re : FixedArray[Double],
  im : FixedArray[Double],
) -> Unit {
  let n = re.length()
  if n <= 1 {
    return
  }
  let mut j = 0
  for i = 1; i < n; i = i + 1 {
    let mut bit = n >> 1
    while (j & bit) != 0 {
      j = j ^ bit
      bit = bit >> 1
    }
    j = j ^ bit
    if i < j {
      let tr = re[i]
      let ti = im[i]
      re[i] = re[j]
      im[i] = im[j]
      re[j] = tr
      im[j] = ti
    }
  }
  let mut len = 2
  let mut stage = 1
  while len <= n {
    let half = len >> 1
    let (wlen_r, wlen_i) = if stage < stage_cos.length() {
      (stage_cos[stage], stage_sin[stage])
    } else {
      let ang = -2.0 * @math.PI / len.to_double()
      (@math.cos(ang), @math.sin(ang))
    }
    let mut i = 0
    while i < n {
      let mut wr = 1.0
      let mut wi = 0.0
      for k = 0; k < half; k = k + 1 {
        let i0 = i + k
        let i1 = i0 + half
        let ur = re[i0]
        let ui = im[i0]
        let vr = re[i1] * wr - im[i1] * wi
        let vi = re[i1] * wi + im[i1] * wr
        re[i0] = ur + vr
        im[i0] = ui + vi
        re[i1] = ur - vr
        im[i1] = ui - vi
        let next_wr = wr * wlen_r - wi * wlen_i
        wi = wr * wlen_i + wi * wlen_r
        wr = next_wr
      }
      i += len
    }
    len = len << 1
    stage += 1
  }
}

///|
fn hp_bits(x : Double) -> UInt64 {
  x.reinterpret_as_uint64()
}

///|
test "hot path: dsp_ln is bit-identical to @math.ln" {
  let xs : Array[Double] = [
    0.0,
    -0.0,
    -1.0,
    1.0,
    0.5,
    2.0,
    0.7071067811865476,
    0.7071067811865475,
    1.0e-12,
    1.0e-300,
    5.0e-324,
    2.0e-310,
    1.0e300,
    1.7976931348623157e308,
    1.0 / 0.0,
    -1.0 / 0.0,
    0.0 / 0.0,
    3.0,
    10.0,
  ]
  let mut x = 1.0e-13
  while x < 1.0e3 {
    xs.push(x)
    x = x * 1.0137
  }
  for v in xs {
    let a = dsp_ln(v)
    let b = @math.ln(v)
    if a.is_nan() {
      assert_true(b.is_nan())
    } else {
      assert_eq(hp_bits(a), hp_bits(b))
    }
  }
}

///|
test "hot path: biquad coefficients are bit-identical to the reference" {
  let types : Array[BiquadFilterType] = [
    Lowpass,
    Highpass,
    Bandpass,
    Notch,
    Allpass,
    Peaking,
    Lowshelf,
    Highshelf,
  ]
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let freqs = [0.0, -5.0, 10.0, 350.0, 1234.5, 23999.0, 24000.0, 30000.0, nan]
  let detunes = [0.0, -0.0, 100.0, -1200.0, 1.0e6, nan]
  let qs = [1.0, -3.0, 0.0, 0.00001, 12.0, 2000.0, inf]
  let gains = [0.0, 6.0, -12.0, 40.0, nan]
  let scratch = BiquadScratch::new()
  let mut n = 0
  for ty in types {
    for f in freqs {
      for d in detunes {
        for q in qs {
          for g in gains {
            let r = ref_compute_biquad_coeffs(ty, 48000.0, f, d, q, g)
            let c = compute_biquad_coeffs(ty, 48000.0, f, d, q, g)
            // Memoized in-place path (shared scratch across all cases).
            scratch.update(ty, 48000.0, f, d, q, g)
            for
              pair in [
                (r.b0, c.b0, scratch.b0),
                (r.b1, c.b1, scratch.b1),
                (r.b2, c.b2, scratch.b2),
                (r.a1, c.a1, scratch.a1),
                (r.a2, c.a2, scratch.a2),
              ] {
              assert_eq(hp_bits(pair.1), hp_bits(pair.0))
              assert_eq(hp_bits(pair.2), hp_bits(pair.0))
            }
            n += 1
          }
        }
      }
    }
  }
  assert_true(n > 10000)
}

///|
test "hot path: radix-2 FFT is bit-identical to the reference" {
  for n in [2, 8, 256, 1024] {
    let re = FixedArray::makei(n, fn(i) { @math.sin(i.to_double() * 0.37) })
    let im = FixedArray::makei(n, fn(i) { @math.cos(i.to_double() * 0.11) })
    let re2 = re.copy()
    let im2 = im.copy()
    fft_radix2_inplace(re, im)
    ref_fft_radix2_inplace(re2, im2)
    for i = 0; i < n; i = i + 1 {
      assert_eq(hp_bits(re[i]), hp_bits(re2[i]))
      assert_eq(hp_bits(im[i]), hp_bits(im2[i]))
    }
  }
}

///|
test "hot path: f32 curve decode straight to Double matches two-step decode" {
  let vals : Array[Float] = [0.0, -0.0, 1.5, -2.25, 3.4028235e38, 1.0e-45]
  let bytes = encode_f32_le_bytes(FixedArray::from_array(vals))
  let two_step = decode_f32_le_bytes(bytes[:])
  let one_step = decode_f32_le_bytes_to_double(bytes[:])
  assert_eq(one_step.length(), two_step.length())
  for i = 0; i < vals.length(); i = i + 1 {
    assert_eq(hp_bits(one_step[i]), hp_bits(two_step[i].to_double()))
  }
  let bad = try {
    ignore(decode_f32_le_bytes_to_double(b"\x00\x01\x02"[:]))
    false
  } catch {
    RangeError(_) => true
    _ => false
  }
  assert_true(bad)
}

///|
test "hot path: registry unknown-context and analyser byte paths keep behaviour" {
  let reg = AudioSessionRegistry::new()
  assert_eq(reg.param_get_value(999, 1, "gain").is_nan(), true)
  assert_eq(reg.last_error(), "Unknown audio context id 999")
  let ctx = reg.create_context(48000.0, 1, 0)
  let an = reg.create_node(ctx, 13, 0.0, 0.0, "")
  let cs = reg.create_node(ctx, 9, 0.75, 0.0 / 0.0, "")
  ignore(reg.connect_node(ctx, cs, an, 0, 0))
  ignore(reg.connect_node(ctx, an, reg.destination_node_id(ctx), 0, 0))
  ignore(reg.start_node(ctx, cs, 0.0, 0.0, -1.0))
  ignore(reg.set_state(ctx, 1))
  let dst = FixedArray::make(128, Float::from_double(0.0))
  for _ in 0..<32 {
    ignore(reg.pump_quantum_f32(ctx, dst))
  }
  let bt = reg.analyser_get_byte_time(ctx, an, 64)
  let ft = reg.analyser_get_float_time(ctx, an, 64)
  assert_eq(reg.last_error(), "")
  assert_eq(bt.length(), 64)
  assert_eq(ft.length(), 64 * 4)
  ignore(reg.destroy_context(ctx))
}
