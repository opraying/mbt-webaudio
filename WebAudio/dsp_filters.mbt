///|
/// - **Overlay**: c-procedural
///
/// Pure-MoonBit DSP state and render kernels for W3C `BiquadFilterNode`
/// (all 8 RBJ/W3C filter modes + exact `get_frequency_response`) and
/// `IIRFilterNode` (arbitrary order `1..=20` feedforward/feedback transfer).

///|
priv struct BiquadCoeffs {
  b0 : Double
  b1 : Double
  b2 : Double
  a1 : Double
  a2 : Double
}

///|
fn sanitize_filter_state(v : Double) -> Double {
  if !is_finite_d(v) || v.abs() < 1.0e-30 {
    0.0
  } else {
    v
  }
}

///|
/// Mutable biquad coefficients plus a memo of the inputs that produced them.
/// The a-rate path refills one of these in place per sample instead of
/// allocating a `BiquadCoeffs` record, and skips the transcendental math when
/// a sample's (type, f, detune, Q, gain) equals the previous one.
priv struct BiquadScratch {
  mut b0 : Double
  mut b1 : Double
  mut b2 : Double
  mut a1 : Double
  mut a2 : Double
  mut valid : Bool
  mut ty : BiquadFilterType
  mut f : Double
  mut d : Double
  mut q : Double
  mut g : Double
  // Memo of `10^(safe_q_db / 20)` (Lowpass / Highpass resonance).
  mut q_lin_valid : Bool
  mut q_lin_key : Double
  mut q_lin : Double
}

///|
fn BiquadScratch::new() -> BiquadScratch {
  {
    b0: 0.0,
    b1: 0.0,
    b2: 0.0,
    a1: 0.0,
    a2: 0.0,
    valid: false,
    ty: Lowpass,
    f: 0.0,
    d: 0.0,
    q: 0.0,
    g: 0.0,
    q_lin_valid: false,
    q_lin_key: 0.0,
    q_lin: 1.0,
  }
}

///|
fn BiquadScratch::set(
  self : BiquadScratch,
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
) -> Unit {
  self.b0 = b0
  self.b1 = b1
  self.b2 = b2
  self.a1 = a1
  self.a2 = a2
}

///|
/// `10^(safe_q_db / 20)`, memoized on `safe_q_db` (bit-identical to calling
/// `@math.pow` directly).
fn BiquadScratch::q_linear(self : BiquadScratch, safe_q_db : Double) -> Double {
  if self.q_lin_valid && self.q_lin_key == safe_q_db {
    self.q_lin
  } else {
    let v = @math.pow(10.0, safe_q_db / 20.0)
    self.q_lin_valid = true
    self.q_lin_key = safe_q_db
    self.q_lin = v
    v
  }
}

///|
/// Fill `out` with the normalized RBJ / W3C biquad coefficients. Arithmetic is
/// expression-for-expression identical to the previous tuple-returning
/// implementation; `A = 10^(gain/40)` is only evaluated for the shelf /
/// peaking types that use it.
fn biquad_coeffs_into(
  out : BiquadScratch,
  ty : BiquadFilterType,
  sample_rate : Double,
  freq_hz : Double,
  detune_cents : Double,
  q_val : Double,
  gain_db : Double,
) -> Unit {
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
    match ty {
      Lowpass | Bandpass => out.set(0.0, 0.0, 0.0, 0.0, 0.0)
      Highpass | Notch | Allpass | Peaking | Lowshelf =>
        out.set(1.0, 0.0, 0.0, 0.0, 0.0)
      Highshelf => {
        let a = @math.pow(10.0, safe_gain_db / 20.0)
        out.set(a, 0.0, 0.0, 0.0, 0.0)
      }
    }
    return
  }
  if norm_f >= 1.0 {
    match ty {
      Highpass | Bandpass => out.set(0.0, 0.0, 0.0, 0.0, 0.0)
      Lowpass | Notch | Allpass | Peaking | Highshelf =>
        out.set(1.0, 0.0, 0.0, 0.0, 0.0)
      Lowshelf => {
        let a = @math.pow(10.0, safe_gain_db / 20.0)
        out.set(a, 0.0, 0.0, 0.0, 0.0)
      }
    }
    return
  }
  let w0 = @math.PI * norm_f
  let cos_w0 = @math.cos(w0)
  let sin_w0 = @math.sin(w0)
  let mut b0 = 0.0
  let mut b1 = 0.0
  let mut b2 = 0.0
  let mut a0 = 0.0
  let mut a1 = 0.0
  let mut a2 = 0.0
  match ty {
    Lowpass => {
      let alpha = sin_w0 / (2.0 * out.q_linear(safe_q_db))
      let one_m = 1.0 - cos_w0
      b0 = 0.5 * one_m
      b1 = one_m
      b2 = 0.5 * one_m
      a0 = 1.0 + alpha
      a1 = -2.0 * cos_w0
      a2 = 1.0 - alpha
    }
    Highpass => {
      let alpha = sin_w0 / (2.0 * out.q_linear(safe_q_db))
      let one_p = 1.0 + cos_w0
      b0 = 0.5 * one_p
      b1 = -one_p
      b2 = 0.5 * one_p
      a0 = 1.0 + alpha
      a1 = -2.0 * cos_w0
      a2 = 1.0 - alpha
    }
    Bandpass => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      b0 = alpha
      b1 = 0.0
      b2 = -alpha
      a0 = 1.0 + alpha
      a1 = -2.0 * cos_w0
      a2 = 1.0 - alpha
    }
    Notch => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      b0 = 1.0
      b1 = -2.0 * cos_w0
      b2 = 1.0
      a0 = 1.0 + alpha
      a1 = -2.0 * cos_w0
      a2 = 1.0 - alpha
    }
    Allpass => {
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      b0 = 1.0 - alpha
      b1 = -2.0 * cos_w0
      b2 = 1.0 + alpha
      a0 = 1.0 + alpha
      a1 = -2.0 * cos_w0
      a2 = 1.0 - alpha
    }
    Peaking => {
      let a_amp = @math.pow(10.0, safe_gain_db / 40.0)
      let q_pos = if q_val > 1.0e-4 { q_val } else { 1.0e-4 }
      let alpha = sin_w0 / (2.0 * q_pos)
      b0 = 1.0 + alpha * a_amp
      b1 = -2.0 * cos_w0
      b2 = 1.0 - alpha * a_amp
      a0 = 1.0 + alpha / a_amp
      a1 = -2.0 * cos_w0
      a2 = 1.0 - alpha / a_amp
    }
    Lowshelf => {
      let a_amp = @math.pow(10.0, safe_gain_db / 40.0)
      let alpha = sin_w0 * 0.5 * 2.0.sqrt()
      let two_sq = 2.0 * a_amp.sqrt() * alpha
      b0 = a_amp * (a_amp + 1.0 - (a_amp - 1.0) * cos_w0 + two_sq)
      b1 = 2.0 * a_amp * (a_amp - 1.0 - (a_amp + 1.0) * cos_w0)
      b2 = a_amp * (a_amp + 1.0 - (a_amp - 1.0) * cos_w0 - two_sq)
      a0 = a_amp + 1.0 + (a_amp - 1.0) * cos_w0 + two_sq
      a1 = -2.0 * (a_amp - 1.0 + (a_amp + 1.0) * cos_w0)
      a2 = a_amp + 1.0 + (a_amp - 1.0) * cos_w0 - two_sq
    }
    Highshelf => {
      let a_amp = @math.pow(10.0, safe_gain_db / 40.0)
      let alpha = sin_w0 * 0.5 * 2.0.sqrt()
      let two_sq = 2.0 * a_amp.sqrt() * alpha
      b0 = a_amp * (a_amp + 1.0 + (a_amp - 1.0) * cos_w0 + two_sq)
      b1 = -2.0 * a_amp * (a_amp - 1.0 + (a_amp + 1.0) * cos_w0)
      b2 = a_amp * (a_amp + 1.0 + (a_amp - 1.0) * cos_w0 - two_sq)
      a0 = a_amp + 1.0 - (a_amp - 1.0) * cos_w0 + two_sq
      a1 = 2.0 * (a_amp - 1.0 - (a_amp + 1.0) * cos_w0)
      a2 = a_amp + 1.0 - (a_amp - 1.0) * cos_w0 - two_sq
    }
  }
  let inv = if a0.abs() > 1.0e-18 { 1.0 / a0 } else { 1.0 }
  out.set(b0 * inv, b1 * inv, b2 * inv, a1 * inv, a2 * inv)
}

///|
/// Memoized in-place refill: recompute only when an input differs from the
/// previous call (NaN inputs always recompute).
fn BiquadScratch::update(
  self : BiquadScratch,
  ty : BiquadFilterType,
  sample_rate : Double,
  freq_hz : Double,
  detune_cents : Double,
  q_val : Double,
  gain_db : Double,
) -> Unit {
  if self.valid &&
    self.ty == ty &&
    self.f == freq_hz &&
    self.d == detune_cents &&
    self.q == q_val &&
    self.g == gain_db {
    return
  }
  biquad_coeffs_into(
    self, ty, sample_rate, freq_hz, detune_cents, q_val, gain_db,
  )
  self.valid = true
  self.ty = ty
  self.f = freq_hz
  self.d = detune_cents
  self.q = q_val
  self.g = gain_db
}

///|
fn compute_biquad_coeffs(
  ty : BiquadFilterType,
  sample_rate : Double,
  freq_hz : Double,
  detune_cents : Double,
  q_val : Double,
  gain_db : Double,
) -> BiquadCoeffs {
  let s = BiquadScratch::new()
  biquad_coeffs_into(s, ty, sample_rate, freq_hz, detune_cents, q_val, gain_db)
  { b0: s.b0, b1: s.b1, b2: s.b2, a1: s.a1, a2: s.a2, }
}

///|
priv struct BiquadState {
  mut filter_type : BiquadFilterType
  freq_param : Int32
  detune_param : Int32
  q_param : Int32
  gain_param : Int32
  freq_buf : FixedArray[Double]
  detune_buf : FixedArray[Double]
  q_buf : FixedArray[Double]
  gain_buf : FixedArray[Double]
  mut z1 : FixedArray[Double]
  mut z2 : FixedArray[Double]
  mut cached_valid : Bool
  mut cached_type : BiquadFilterType
  mut cached_f : Double
  mut cached_d : Double
  mut cached_q : Double
  mut cached_g : Double
  mut cached_coeffs : BiquadCoeffs
  scratch : BiquadScratch
}

///|
fn eval_biquad_frequency_response(
  st : BiquadState,
  sample_rate : Double,
  freq_val : Double,
  detune_val : Double,
  q_val : Double,
  gain_val : Double,
  freq_hz : ArrayView[Float],
  mag_out : FixedArray[Float],
  phase_out : FixedArray[Float],
) -> Unit raise AudioError {
  let n = freq_hz.length()
  if mag_out.length() < n || phase_out.length() < n {
    raise InvalidAccess("frequency response output buffers too small")
  }
  let c = compute_biquad_coeffs(
    st.filter_type,
    sample_rate,
    freq_val,
    detune_val,
    q_val,
    gain_val,
  )
  let nyquist = sample_rate * 0.5
  for i = 0; i < n; i = i + 1 {
    let f = freq_hz[i].to_double()
    if !is_finite_d(f) || f < 0.0 || f > nyquist {
      mag_out[i] = Float::from_double(0.0 / 0.0)
      phase_out[i] = Float::from_double(0.0 / 0.0)
      continue
    }
    let w = -@math.PI * (f / nyquist)
    let c1 = @math.cos(w)
    let s1 = @math.sin(w)
    let c2 = @math.cos(2.0 * w)
    let s2 = @math.sin(2.0 * w)
    let num_r = c.b0 + c.b1 * c1 + c.b2 * c2
    let num_i = c.b1 * s1 + c.b2 * s2
    let den_r = 1.0 + c.a1 * c1 + c.a2 * c2
    let den_i = c.a1 * s1 + c.a2 * s2
    let den_mag2 = den_r * den_r + den_i * den_i
    let hr = (num_r * den_r + num_i * den_i) / den_mag2
    let hi = (num_i * den_r - num_r * den_i) / den_mag2
    mag_out[i] = Float::from_double((hr * hr + hi * hi).sqrt())
    phase_out[i] = Float::from_double(@math.atan2(hi, hr))
  }
}

///|
/// Whether every entry of `buf` is exactly `0.0` (decayed filter state).
fn all_zero_d(buf : FixedArray[Double]) -> Bool {
  for i = 0; i < buf.length(); i = i + 1 {
    if buf[i] != 0.0 {
      return false
    }
  }
  true
}

///|
fn AudioGraph::process_biquad(
  self : AudioGraph,
  node : NodeRecord,
  st : BiquadState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  self.eval_param_block(st.freq_param, st.freq_buf)
  self.eval_param_block(st.detune_param, st.detune_buf)
  self.eval_param_block(st.q_param, st.q_buf)
  self.eval_param_block(st.gain_param, st.gain_buf)
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  // Idle: silent input and fully decayed (flushed-to-zero) state -> y == 0.
  if mixed_silent && all_zero_d(st.z1) && all_zero_d(st.z2) {
    node.silent_out = true
    return
  }
  if st.z1.length() < ch {
    let old1 = st.z1
    let old2 = st.z2
    st.z1 = FixedArray::makei(ch, fn(i) {
      if i < old1.length() {
        old1[i]
      } else {
        0.0
      }
    })
    st.z2 = FixedArray::makei(ch, fn(i) {
      if i < old2.length() {
        old2[i]
      } else {
        0.0
      }
    })
  }
  let sr = self.sample_rate
  let f0 = st.freq_buf[0]
  let d0 = st.detune_buf[0]
  let q0 = st.q_buf[0]
  let g0 = st.gain_buf[0]
  let mut static_block = true
  for i = 1; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    if st.freq_buf[i] != f0 ||
      st.detune_buf[i] != d0 ||
      st.q_buf[i] != q0 ||
      st.gain_buf[i] != g0 {
      static_block = false
      break
    }
  }
  if static_block {
    let c0 = if st.cached_valid &&
      st.cached_type == st.filter_type &&
      st.cached_f == f0 &&
      st.cached_d == d0 &&
      st.cached_q == q0 &&
      st.cached_g == g0 {
      st.cached_coeffs
    } else {
      let computed = compute_biquad_coeffs(st.filter_type, sr, f0, d0, q0, g0)
      st.cached_valid = true
      st.cached_type = st.filter_type
      st.cached_f = f0
      st.cached_d = d0
      st.cached_q = q0
      st.cached_g = g0
      st.cached_coeffs = computed
      computed
    }
    node.silent_out = false
    for c = 0; c < ch; c = c + 1 {
      let s = mixed[c]
      let d = node.out_buf[c]
      let mut z1 = st.z1[c]
      let mut z2 = st.z2[c]
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let x = s[i]
        let y = c0.b0 * x + z1
        z1 = c0.b1 * x - c0.a1 * y + z2
        z2 = c0.b2 * x - c0.a2 * y
        d[i] = y
      }
      st.z1[c] = sanitize_filter_state(z1)
      st.z2[c] = sanitize_filter_state(z2)
    }
  } else {
    node.silent_out = false
    let cf = st.scratch
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      cf.update(
        st.filter_type,
        sr,
        st.freq_buf[i],
        st.detune_buf[i],
        st.q_buf[i],
        st.gain_buf[i],
      )
      for c = 0; c < ch; c = c + 1 {
        let x = mixed[c][i]
        let y = cf.b0 * x + st.z1[c]
        st.z1[c] = cf.b1 * x - cf.a1 * y + st.z2[c]
        st.z2[c] = cf.b2 * x - cf.a2 * y
        node.out_buf[c][i] = y
      }
    }
    for c = 0; c < ch; c = c + 1 {
      st.z1[c] = sanitize_filter_state(st.z1[c])
      st.z2[c] = sanitize_filter_state(st.z2[c])
    }
  }
}

// ============================================================================
// IIRFilterNode (W3C general order 1..=20)
// ============================================================================

///|
priv struct IirState {
  ff : FixedArray[Double]
  fb : FixedArray[Double]
  mut x_hist : Array[FixedArray[Double]]
  mut y_hist : Array[FixedArray[Double]]
}

///|
fn IirState::new(
  feedforward : ArrayView[Double],
  feedback : ArrayView[Double],
) -> IirState raise AudioError {
  if feedforward.length() < 1 || feedforward.length() > 20 {
    raise NotSupported(
      "IIRFilter feedforward length must be in 1..=20 (got \{feedforward.length()})",
    )
  }
  if feedback.length() < 1 || feedback.length() > 20 {
    raise NotSupported(
      "IIRFilter feedback length must be in 1..=20 (got \{feedback.length()})",
    )
  }
  let mut any_nonzero_ff = false
  for v in feedforward {
    if !is_finite_d(v) {
      raise RangeError("IIRFilter feedforward coefficients must be finite")
    }
    if v != 0.0 {
      any_nonzero_ff = true
    }
  }
  if !any_nonzero_ff {
    raise InvalidState("IIRFilter feedforward coefficients cannot all be zero")
  }
  for v in feedback {
    if !is_finite_d(v) {
      raise RangeError("IIRFilter feedback coefficients must be finite")
    }
  }
  let a0 = feedback[0]
  if a0 == 0.0 {
    raise InvalidState("IIRFilter feedback[0] cannot be zero")
  }
  let ff = FixedArray::makei(feedforward.length(), fn(i) { feedforward[i] / a0 })
  let fb = FixedArray::makei(feedback.length(), fn(i) { feedback[i] / a0 })
  let x_hist = Array::makei(2, _ => FixedArray::make(ff.length(), 0.0))
  let y_hist = Array::makei(2, _ => FixedArray::make(fb.length(), 0.0))
  { ff, fb, x_hist, y_hist, }
}

///|
fn eval_iir_frequency_response(
  st : IirState,
  sample_rate : Double,
  freq_hz : ArrayView[Float],
  mag_out : FixedArray[Float],
  phase_out : FixedArray[Float],
) -> Unit raise AudioError {
  let n = freq_hz.length()
  if mag_out.length() < n || phase_out.length() < n {
    raise InvalidAccess("IIR frequency response output buffers too small")
  }
  let nyquist = sample_rate * 0.5
  for i = 0; i < n; i = i + 1 {
    let f = freq_hz[i].to_double()
    if !is_finite_d(f) || f < 0.0 || f > nyquist {
      mag_out[i] = Float::from_double(0.0 / 0.0)
      phase_out[i] = Float::from_double(0.0 / 0.0)
      continue
    }
    let w = -@math.PI * (f / nyquist)
    let mut num_r = 0.0
    let mut num_i = 0.0
    for k = 0; k < st.ff.length(); k = k + 1 {
      let ang = w * k.to_double()
      num_r += st.ff[k] * @math.cos(ang)
      num_i += st.ff[k] * @math.sin(ang)
    }
    let mut den_r = 0.0
    let mut den_i = 0.0
    for k = 0; k < st.fb.length(); k = k + 1 {
      let ang = w * k.to_double()
      den_r += st.fb[k] * @math.cos(ang)
      den_i += st.fb[k] * @math.sin(ang)
    }
    let dm = den_r * den_r + den_i * den_i
    let hr = (num_r * den_r + num_i * den_i) / dm
    let hi = (num_i * den_r - num_r * den_i) / dm
    mag_out[i] = Float::from_double((hr * hr + hi * hi).sqrt())
    phase_out[i] = Float::from_double(@math.atan2(hi, hr))
  }
}

///|
fn AudioGraph::process_iir(
  _self : AudioGraph,
  node : NodeRecord,
  st : IirState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  if mixed_silent {
    let mut idle = true
    for h in st.x_hist {
      if !all_zero_d(h) {
        idle = false
        break
      }
    }
    if idle {
      for h in st.y_hist {
        if !all_zero_d(h) {
          idle = false
          break
        }
      }
    }
    if idle {
      node.silent_out = true
      return
    }
  }
  let n_ff = st.ff.length()
  let n_fb = st.fb.length()
  if st.x_hist.length() < ch {
    let old_x = st.x_hist
    let old_y = st.y_hist
    st.x_hist = Array::makei(ch, fn(i) {
      if i < old_x.length() {
        old_x[i]
      } else {
        FixedArray::make(n_ff, 0.0)
      }
    })
    st.y_hist = Array::makei(ch, fn(i) {
      if i < old_y.length() {
        old_y[i]
      } else {
        FixedArray::make(n_fb, 0.0)
      }
    })
  }
  node.silent_out = false
  for c = 0; c < ch; c = c + 1 {
    let xh = st.x_hist[c]
    let yh = st.y_hist[c]
    let src = mixed[c]
    let dst = node.out_buf[c]
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let mut k = n_ff - 1
      while k > 0 {
        xh[k] = xh[k - 1]
        k -= 1
      }
      xh[0] = src[i]
      let mut y = 0.0
      for j = 0; j < n_ff; j = j + 1 {
        y += st.ff[j] * xh[j]
      }
      for j = 1; j < n_fb; j = j + 1 {
        y -= st.fb[j] * yh[j - 1]
      }
      let mut ky = n_fb - 1
      while ky > 0 {
        yh[ky] = yh[ky - 1]
        ky -= 1
      }
      if n_fb > 0 {
        yh[0] = y
      }
      dst[i] = y
    }
    for j = 0; j < n_fb; j = j + 1 {
      yh[j] = sanitize_filter_state(yh[j])
    }
  }
}
