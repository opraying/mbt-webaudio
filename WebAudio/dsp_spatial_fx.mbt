///|
/// - **Overlay**: c-procedural
///
/// Pure-MoonBit DSP state and render kernels for DelayNode, WaveShaperNode,
/// ConvolverNode, StereoPannerNode, 3D PannerNode + AudioListener, and
/// DynamicsCompressorNode.

// ============================================================================
// DelayNode (circular ring buffer + linear interpolation + cycle safe)
// ============================================================================

///|
priv struct DelayState {
  max_delay_time_s : Double
  delay_param : Int32
  delay_buf : FixedArray[Double]
  ring_len : Int32
  mut ring : Array[FixedArray[Double]]
  mut write_pos : Int32
  mut in_cycle : Bool
  /// Consecutive frames of exact-zero input written into `ring` (saturates at
  /// `ring_len`, at which point the whole ring is zero).
  mut quiet_frames : Int32
}

///|
fn delay_read_sample(
  ring : FixedArray[Double],
  rlen : Int32,
  wp : Int32,
  delay_samples : Double,
) -> Double {
  let idx_floor = delay_samples.floor().to_int()
  let frac = delay_samples - idx_floor.to_double()
  let mut rp0 = wp - idx_floor
  while rp0 < 0 {
    rp0 += rlen
  }
  rp0 = rp0 % rlen
  let mut rp1 = rp0 - 1
  if rp1 < 0 {
    rp1 += rlen
  }
  let s0 = ring[rp0]
  let s1 = ring[rp1]
  s0 + (s1 - s0) * frac
}

///|
fn AudioGraph::pre_read_delay(
  self : AudioGraph,
  node : NodeRecord,
  st : DelayState,
) -> Unit {
  self.eval_param_block(st.delay_param, st.delay_buf)
  let ch = node.out_buf.length()
  let sr = self.sample_rate
  let rlen = st.ring_len
  let max_d = st.max_delay_time_s
  let min_cycle_samples = RENDER_QUANTUM_FRAMES.to_double()
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let dt_s = clamp_d(st.delay_buf[i], 0.0, max_d)
    let raw_samples = dt_s * sr
    let delay_samples = if raw_samples < min_cycle_samples {
      min_cycle_samples
    } else {
      raw_samples
    }
    let wp = (st.write_pos + i) % rlen
    for c = 0; c < ch; c = c + 1 {
      let v = if c < st.ring.length() {
        delay_read_sample(st.ring[c], rlen, wp, delay_samples)
      } else {
        0.0
      }
      node.out_buf[c][i] = v
    }
  }
}

///|
fn AudioGraph::process_delay(
  self : AudioGraph,
  node : NodeRecord,
  st : DelayState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  if !st.in_cycle {
    self.eval_param_block(st.delay_param, st.delay_buf)
  }
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  if mixed_silent {
    if st.quiet_frames < st.ring_len {
      st.quiet_frames += RENDER_QUANTUM_FRAMES
    }
  } else {
    st.quiet_frames = 0
  }
  // Idle: silent input and the whole ring already holds zeros -> output 0.
  if mixed_silent && !st.in_cycle && st.quiet_frames >= st.ring_len {
    st.quiet_frames = st.ring_len
    st.write_pos = (st.write_pos + RENDER_QUANTUM_FRAMES) % st.ring_len
    node.silent_out = true
    return
  }
  if st.ring.length() < ch {
    let old = st.ring
    st.ring = Array::makei(ch, fn(i) {
      if i < old.length() {
        old[i]
      } else {
        FixedArray::make(st.ring_len, 0.0)
      }
    })
  }
  node.silent_out = false
  let sr = self.sample_rate
  let rlen = st.ring_len
  let max_d = st.max_delay_time_s
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let wp = st.write_pos
    for c = 0; c < ch; c = c + 1 {
      let raw = mixed[c][i]
      st.ring[c][wp] = if !is_finite_d(raw) || raw.abs() < 1.0e-30 {
        0.0
      } else {
        raw
      }
    }
    if !st.in_cycle {
      let dt_s = clamp_d(st.delay_buf[i], 0.0, max_d)
      let delay_samples = dt_s * sr
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = delay_read_sample(
          st.ring[c],
          rlen,
          wp,
          delay_samples,
        )
      }
    }
    st.write_pos = (wp + 1) % rlen
  }
}

// ============================================================================
// WaveShaperNode (W3C transfer curve + 2x / 4x oversampling)
// ============================================================================

///|
priv struct WaveShaperState {
  mut curve : FixedArray[Double]?
  mut oversample : OverSampleType
  mut prev_sample : FixedArray[Double]
}

///|
fn eval_shaper_curve(curve : FixedArray[Double], x : Double) -> Double {
  let n = curve.length()
  if n < 2 {
    return x
  }
  let v = (n - 1).to_double() * 0.5 * (x + 1.0)
  if v <= 0.0 {
    return curve[0]
  }
  let max_idx = (n - 1).to_double()
  if v >= max_idx {
    return curve[n - 1]
  }
  let k = v.floor().to_int()
  let f = v - k.to_double()
  curve[k] * (1.0 - f) + curve[k + 1] * f
}

///|
fn AudioGraph::process_wave_shaper(
  _self : AudioGraph,
  node : NodeRecord,
  st : WaveShaperState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  let curve = match st.curve {
    Some(c) if c.length() >= 2 => c
    _ => {
      if mixed_silent {
        node.silent_out = true
        return
      }
      node.silent_out = false
      for c = 0; c < ch; c = c + 1 {
        let s = mixed[c]
        let d = node.out_buf[c]
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          d[i] = s[i]
        }
      }
      return
    }
  }
  node.silent_out = false
  if st.prev_sample.length() < ch {
    let old = st.prev_sample
    st.prev_sample = FixedArray::makei(ch, fn(i) {
      if i < old.length() {
        old[i]
      } else {
        0.0
      }
    })
  }
  let factor = match st.oversample {
    None_ => 1
    TwoX => 2
    FourX => 4
  }
  for c = 0; c < ch; c = c + 1 {
    let s = mixed[c]
    let d = node.out_buf[c]
    let mut prev = st.prev_sample[c]
    if factor == 1 {
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let x = s[i]
        d[i] = eval_shaper_curve(curve, x)
        prev = x
      }
    } else {
      let inv_f = 1.0 / factor.to_double()
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let cur = s[i]
        let mut acc = 0.0
        for sub = 1; sub <= factor; sub = sub + 1 {
          let frac = sub.to_double() * inv_f
          let interp = prev + (cur - prev) * frac
          acc += eval_shaper_curve(curve, interp)
        }
        d[i] = acc * inv_f
        prev = cur
      }
    }
    st.prev_sample[c] = prev
  }
}

// ============================================================================
// ConvolverNode (W3C equal-power IR normalization + FIR / Partitioned FFT)
// ============================================================================

///|
const CONVOLVER_FFT_SIZE : Int32 = 256

///|
priv struct ConvolverState {
  mut buffer : AudioBuffer?
  mut normalize : Bool
  mut ir : Array[FixedArray[Double]]
  mut ir_len : Int32
  mut scale : Double
  mut hist : Array[FixedArray[Double]]
  mut hist_pos : Int32
  mut use_fft : Bool
  mut num_parts : Int32
  mut ir_spec_re : Array[Array[FixedArray[Double]]]
  mut ir_spec_im : Array[Array[FixedArray[Double]]]
  mut fdl_re : Array[Array[FixedArray[Double]]]
  mut fdl_im : Array[Array[FixedArray[Double]]]
  mut fdl_pos : Int32
  mut overlap : Array[FixedArray[Double]]
  acc_re : FixedArray[Double]
  acc_im : FixedArray[Double]
  /// Consecutive silent input quanta processed since the last audible one
  /// (saturating); once it covers the IR length all internal state is zero.
  mut quiet_quanta : Int32
}

///|
/// Saturation value for `ConvolverState::quiet_quanta` (state known all-zero).
const CONVOLVER_QUIET_SATURATED : Int32 = 0x3FFFFFFF

///|
fn compute_convolver_scale(buf : AudioBuffer, normalize : Bool) -> Double {
  if !normalize {
    return 1.0
  }
  let gain_calibration = 0.00125
  let gain_calibration_sample_rate = 44100.0
  let min_power = 0.000125
  let ch = buf.number_of_channels()
  let len = buf.length()
  let mut power = 0.0
  for c = 0; c < ch; c = c + 1 {
    let plane = buf.channels[c]
    for i = 0; i < len; i = i + 1 {
      let s = plane[i].to_double()
      power += s * s
    }
  }
  power = (power / (ch * len).to_double()).sqrt()
  if !is_finite_d(power) || power < min_power {
    power = min_power
  }
  let mut scale = 1.0 / power * gain_calibration
  scale = scale * (gain_calibration_sample_rate / buf.sample_rate()).sqrt()
  scale
}

///|
fn ConvolverState::set_ir(self : ConvolverState, buf : AudioBuffer?) -> Unit {
  self.buffer = buf
  // All history / FDL / overlap state is rebuilt as zeros below.
  self.quiet_quanta = CONVOLVER_QUIET_SATURATED
  match buf {
    None => {
      self.ir = []
      self.ir_len = 0
      self.scale = 1.0
      self.hist = []
      self.hist_pos = 0
      self.use_fft = false
      self.num_parts = 0
      self.ir_spec_re = []
      self.ir_spec_im = []
      self.fdl_re = []
      self.fdl_im = []
      self.fdl_pos = 0
      self.overlap = []
    }
    Some(b) => {
      let ch = b.number_of_channels()
      let len = b.length()
      self.ir_len = len
      self.scale = compute_convolver_scale(b, self.normalize)
      if len <= 64 {
        self.use_fft = false
        self.num_parts = 0
        self.ir_spec_re = []
        self.ir_spec_im = []
        self.fdl_re = []
        self.fdl_im = []
        self.fdl_pos = 0
        self.overlap = []
        self.ir = Array::makei(ch, fn(c) {
          FixedArray::makei(len, fn(i) { b.channels[c][i].to_double() })
        })
        self.hist = Array::makei(2, _ => FixedArray::make(len, 0.0))
        self.hist_pos = 0
      } else {
        self.use_fft = true
        self.ir = []
        self.hist = []
        self.hist_pos = 0
        let block = RENDER_QUANTUM_FRAMES
        let fft_n = CONVOLVER_FFT_SIZE
        let num_parts = (len + block - 1) / block
        self.num_parts = num_parts
        // One forward FFT per (channel, partition) fills both the real and
        // imaginary spectra.
        let spec_re : Array[Array[FixedArray[Double]]] = Array(capacity=ch)
        let spec_im : Array[Array[FixedArray[Double]]] = Array(capacity=ch)
        for c = 0; c < ch; c = c + 1 {
          let plane = b.channels[c]
          let parts_re : Array[FixedArray[Double]] = Array(capacity=num_parts)
          let parts_im : Array[FixedArray[Double]] = Array(capacity=num_parts)
          for p = 0; p < num_parts; p = p + 1 {
            let re = FixedArray::make(fft_n, 0.0)
            let im = FixedArray::make(fft_n, 0.0)
            let base = p * block
            for i = 0; i < block; i = i + 1 {
              if base + i < len {
                re[i] = plane[base + i].to_double()
              }
            }
            fft_radix2_inplace(re, im)
            parts_re.push(re)
            parts_im.push(im)
          }
          spec_re.push(parts_re)
          spec_im.push(parts_im)
        }
        self.ir_spec_re = spec_re
        self.ir_spec_im = spec_im
        self.fdl_re = Array::makei(2, _ => {
          Array::makei(num_parts, _ => FixedArray::make(fft_n, 0.0))
        })
        self.fdl_im = Array::makei(2, _ => {
          Array::makei(num_parts, _ => FixedArray::make(fft_n, 0.0))
        })
        self.fdl_pos = 0
        self.overlap = Array::makei(2, _ => FixedArray::make(block, 0.0))
      }
    }
  }
}

///|
fn convolver_accum_spec(
  fdl_re : Array[FixedArray[Double]],
  fdl_im : Array[FixedArray[Double]],
  ir_re : Array[FixedArray[Double]],
  ir_im : Array[FixedArray[Double]],
  fdl_pos : Int32,
  num_parts : Int32,
  acc_re : FixedArray[Double],
  acc_im : FixedArray[Double],
) -> Unit {
  let fft_n = CONVOLVER_FFT_SIZE
  for p = 0; p < num_parts; p = p + 1 {
    let mut slot = fdl_pos - p
    if slot < 0 {
      slot += num_parts
    }
    let xr = fdl_re[slot]
    let xi = fdl_im[slot]
    let hr = ir_re[p]
    let hi = ir_im[p]
    if xr.length() >= fft_n &&
      xi.length() >= fft_n &&
      hr.length() >= fft_n &&
      hi.length() >= fft_n &&
      acc_re.length() >= fft_n &&
      acc_im.length() >= fft_n {
      // Lengths checked once above: skip the six per-bin bounds checks.
      for k = 0; k < fft_n; k = k + 1 {
        let a = xr.unsafe_get(k)
        let b = xi.unsafe_get(k)
        let c = hr.unsafe_get(k)
        let d = hi.unsafe_get(k)
        acc_re.unsafe_set(k, acc_re.unsafe_get(k) + (a * c - b * d))
        acc_im.unsafe_set(k, acc_im.unsafe_get(k) + (a * d + b * c))
      }
    } else {
      for k = 0; k < fft_n; k = k + 1 {
        acc_re[k] += xr[k] * hr[k] - xi[k] * hi[k]
        acc_im[k] += xr[k] * hi[k] + xi[k] * hr[k]
      }
    }
  }
}

///|
fn AudioGraph::process_convolver(
  _self : AudioGraph,
  node : NodeRecord,
  st : ConvolverState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  let in_ch = mixed.length()
  let ir_ch = if st.use_fft { st.ir_spec_re.length() } else { st.ir.length() }
  if st.ir_len == 0 || ir_ch == 0 {
    let out_ch = if in_ch < 1 { 1 } else { in_ch }
    if node.out_buf.length() != out_ch {
      node.out_buf = alloc_planar(out_ch)
    }
    node.silent_out = true
    return
  }
  let out_ch = if in_ch == 1 && ir_ch == 1 { 1 } else { 2 }
  if node.out_buf.length() != out_ch {
    node.out_buf = alloc_planar(out_ch)
  }
  // Idle: silent input for longer than the IR tail -> every history / FDL /
  // overlap slot is exactly zero, so skip the per-quantum FFT work.
  if mixed_silent {
    let tail_quanta = if st.use_fft {
      st.num_parts + 1
    } else {
      (st.ir_len + RENDER_QUANTUM_FRAMES - 1) / RENDER_QUANTUM_FRAMES + 1
    }
    if st.quiet_quanta >= tail_quanta {
      node.silent_out = true
      return
    }
    st.quiet_quanta += 1
  } else {
    st.quiet_quanta = 0
  }
  node.silent_out = false
  let scale = st.scale
  if !st.use_fft {
    let ir_len = st.ir_len
    let in_l = mixed[0]
    let in_r = if in_ch >= 2 { mixed[1] } else { mixed[0] }
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let wp = st.hist_pos
      st.hist[0][wp] = in_l[i]
      if in_ch >= 2 || ir_ch == 4 {
        st.hist[1][wp] = in_r[i]
      } else if st.hist.length() > 1 {
        st.hist[1][wp] = 0.0
      }
      if ir_ch == 4 {
        let mut acc_l = 0.0
        let mut acc_r = 0.0
        let mut idx = wp
        let ir0 = st.ir[0]
        let ir1 = st.ir[1]
        let ir2 = st.ir[2]
        let ir3 = st.ir[3]
        for k = 0; k < ir_len; k = k + 1 {
          let xl = st.hist[0][idx]
          let xr = st.hist[1][idx]
          acc_l += xl * ir0[k] + xr * ir2[k]
          acc_r += xl * ir1[k] + xr * ir3[k]
          idx = if idx == 0 { ir_len - 1 } else { idx - 1 }
        }
        node.out_buf[0][i] = acc_l * scale
        node.out_buf[1][i] = acc_r * scale
      } else {
        for c = 0; c < out_ch; c = c + 1 {
          let h_ch = if c < in_ch { c } else { 0 }
          let ir_plane = if c < ir_ch { st.ir[c] } else { st.ir[0] }
          let hist_c = st.hist[h_ch]
          let mut acc = 0.0
          let mut idx = wp
          for k = 0; k < ir_len; k = k + 1 {
            acc += hist_c[idx] * ir_plane[k]
            idx = if idx == 0 { ir_len - 1 } else { idx - 1 }
          }
          node.out_buf[c][i] = acc * scale
        }
      }
      st.hist_pos = (wp + 1) % ir_len
    }
    return
  }
  // Zero-latency uniform partitioned overlap-add FFT convolution (B = 128, N = 256)
  let block = RENDER_QUANTUM_FRAMES
  let fft_n = CONVOLVER_FFT_SIZE
  let num_parts = st.num_parts
  let pos = st.fdl_pos
  let need_in2 = in_ch >= 2 || ir_ch == 4
  let in_active = if need_in2 { 2 } else { 1 }
  for c = 0; c < in_active; c = c + 1 {
    let src = if c < in_ch { mixed[c] } else { mixed[0] }
    let xr = st.fdl_re[c][pos]
    let xi = st.fdl_im[c][pos]
    for i = 0; i < block; i = i + 1 {
      xr[i] = src[i]
      xi[i] = 0.0
    }
    for i = block; i < fft_n; i = i + 1 {
      xr[i] = 0.0
      xi[i] = 0.0
    }
    fft_radix2_inplace(xr, xi)
  }
  if in_active == 1 && st.fdl_re.length() > 1 {
    let xr1 = st.fdl_re[1][pos]
    let xi1 = st.fdl_im[1][pos]
    for i = 0; i < fft_n; i = i + 1 {
      xr1[i] = 0.0
      xi1[i] = 0.0
    }
  }
  let acc_re = st.acc_re
  let acc_im = st.acc_im
  if ir_ch == 4 {
    // True-stereo: L = inL * ir0 + inR * ir2, R = inL * ir1 + inR * ir3
    for out_c = 0; out_c < 2; out_c = out_c + 1 {
      for k = 0; k < fft_n; k = k + 1 {
        acc_re[k] = 0.0
        acc_im[k] = 0.0
      }
      convolver_accum_spec(
        st.fdl_re[0],
        st.fdl_im[0],
        st.ir_spec_re[out_c],
        st.ir_spec_im[out_c],
        pos,
        num_parts,
        acc_re,
        acc_im,
      )
      convolver_accum_spec(
        st.fdl_re[1],
        st.fdl_im[1],
        st.ir_spec_re[out_c + 2],
        st.ir_spec_im[out_c + 2],
        pos,
        num_parts,
        acc_re,
        acc_im,
      )
      ifft_radix2_inplace(acc_re, acc_im)
      let dst = node.out_buf[out_c]
      let ov = st.overlap[out_c]
      for i = 0; i < block; i = i + 1 {
        dst[i] = (acc_re[i] + ov[i]) * scale
        ov[i] = acc_re[block + i]
      }
    }
  } else {
    for out_c = 0; out_c < out_ch; out_c = out_c + 1 {
      let in_idx = if out_c < in_ch { out_c } else { 0 }
      let ir_idx = if out_c < ir_ch { out_c } else { 0 }
      for k = 0; k < fft_n; k = k + 1 {
        acc_re[k] = 0.0
        acc_im[k] = 0.0
      }
      convolver_accum_spec(
        st.fdl_re[in_idx],
        st.fdl_im[in_idx],
        st.ir_spec_re[ir_idx],
        st.ir_spec_im[ir_idx],
        pos,
        num_parts,
        acc_re,
        acc_im,
      )
      ifft_radix2_inplace(acc_re, acc_im)
      let dst = node.out_buf[out_c]
      let ov = st.overlap[out_c]
      for i = 0; i < block; i = i + 1 {
        dst[i] = (acc_re[i] + ov[i]) * scale
        ov[i] = acc_re[block + i]
      }
    }
  }
  st.fdl_pos = (pos + 1) % num_parts
}

// ============================================================================
// StereoPannerNode (W3C Equal-Power Panning)
// ============================================================================

///|
priv struct StereoPannerState {
  pan_param : Int32
  pan_buf : FixedArray[Double]
}

///|
fn AudioGraph::process_stereo_panner(
  self : AudioGraph,
  node : NodeRecord,
  st : StereoPannerState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  if node.out_buf.length() != 2 {
    node.out_buf = alloc_planar(2)
  }
  if mixed_silent {
    if self.params[st.pan_param].inputs.length() > 0 {
      self.eval_param_block(st.pan_param, st.pan_buf)
    }
    node.silent_out = true
    return
  }
  node.silent_out = false
  self.eval_param_block(st.pan_param, st.pan_buf)
  let out_l = node.out_buf[0]
  let out_r = node.out_buf[1]
  let half_pi = 0.5 * @math.PI
  let pan_const = is_block_constant(st.pan_buf)
  if mixed.length() <= 1 {
    let in_m = mixed[0]
    if pan_const {
      let p = clamp_d(st.pan_buf[0], -1.0, 1.0)
      let x = (p + 1.0) * 0.5
      let gl = @math.cos(x * half_pi)
      let gr = @math.sin(x * half_pi)
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let s = in_m[i]
        out_l[i] = s * gl
        out_r[i] = s * gr
      }
    } else {
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let p = clamp_d(st.pan_buf[i], -1.0, 1.0)
        let x = (p + 1.0) * 0.5
        let gl = @math.cos(x * half_pi)
        let gr = @math.sin(x * half_pi)
        let s = in_m[i]
        out_l[i] = s * gl
        out_r[i] = s * gr
      }
    }
  } else {
    let in_l = mixed[0]
    let in_r = mixed[1]
    if pan_const {
      let p = clamp_d(st.pan_buf[0], -1.0, 1.0)
      let x = if p <= 0.0 { p + 1.0 } else { p }
      let gl = @math.cos(x * half_pi)
      let gr = @math.sin(x * half_pi)
      if p <= 0.0 {
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          let sr = in_r[i]
          out_l[i] = in_l[i] + sr * gl
          out_r[i] = sr * gr
        }
      } else {
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          let sl = in_l[i]
          out_l[i] = sl * gl
          out_r[i] = in_r[i] + sl * gr
        }
      }
    } else {
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let p = clamp_d(st.pan_buf[i], -1.0, 1.0)
        let x = if p <= 0.0 { p + 1.0 } else { p }
        let gl = @math.cos(x * half_pi)
        let gr = @math.sin(x * half_pi)
        let sl = in_l[i]
        let sr = in_r[i]
        if p <= 0.0 {
          out_l[i] = sl + sr * gl
          out_r[i] = sr * gr
        } else {
          out_l[i] = sl * gl
          out_r[i] = sr + sl * gr
        }
      }
    }
  }
}

// ============================================================================
// 3D PannerNode + AudioListener
// ============================================================================

///|
priv struct ListenerState {
  pos_x : Int32
  pos_y : Int32
  pos_z : Int32
  fwd_x : Int32
  fwd_y : Int32
  fwd_z : Int32
  up_x : Int32
  up_y : Int32
  up_z : Int32
  lx_buf : FixedArray[Double]
  ly_buf : FixedArray[Double]
  lz_buf : FixedArray[Double]
  fx_buf : FixedArray[Double]
  fy_buf : FixedArray[Double]
  fz_buf : FixedArray[Double]
  ux_buf : FixedArray[Double]
  uy_buf : FixedArray[Double]
  uz_buf : FixedArray[Double]
  mut listener_const : Bool
  mut rendered_quantum : Int64
}

///|
priv struct Panner3DState {
  pos_x : Int32
  pos_y : Int32
  pos_z : Int32
  ori_x : Int32
  ori_y : Int32
  ori_z : Int32
  mut panning_model : PanningModelType
  mut distance_model : DistanceModelType
  mut ref_distance : Double
  mut max_distance : Double
  mut rolloff_factor : Double
  mut cone_inner_angle : Double
  mut cone_outer_angle : Double
  mut cone_outer_gain : Double
  px_buf : FixedArray[Double]
  py_buf : FixedArray[Double]
  pz_buf : FixedArray[Double]
  ox_buf : FixedArray[Double]
  oy_buf : FixedArray[Double]
  oz_buf : FixedArray[Double]
}

///|
fn compute_distance_gain(
  model : DistanceModelType,
  dist : Double,
  ref_d : Double,
  max_d : Double,
  rolloff : Double,
) -> Double {
  match model {
    Linear => {
      let clamped = clamp_d(dist, ref_d, max_d)
      let denom = max_d - ref_d
      if denom <= 1.0e-12 {
        1.0
      } else {
        let g = 1.0 - rolloff * (clamped - ref_d) / denom
        if g < 0.0 {
          0.0
        } else {
          g
        }
      }
    }
    Inverse => {
      let d = if dist < ref_d { ref_d } else { dist }
      let denom = ref_d + rolloff * (d - ref_d)
      if denom <= 1.0e-12 {
        1.0
      } else {
        ref_d / denom
      }
    }
    Exponential => {
      let d = if dist < ref_d { ref_d } else { dist }
      let base = if ref_d > 1.0e-12 { d / ref_d } else { 1.0 }
      @math.pow(base, -rolloff)
    }
  }
}

///|
fn compute_cone_gain(
  st : Panner3DState,
  ox : Double,
  oy : Double,
  oz : Double,
  s2l_x : Double,
  s2l_y : Double,
  s2l_z : Double,
) -> Double {
  if st.cone_inner_angle >= 360.0 && st.cone_outer_angle >= 360.0 {
    return 1.0
  }
  let olen = (ox * ox + oy * oy + oz * oz).sqrt()
  let dlen = (s2l_x * s2l_x + s2l_y * s2l_y + s2l_z * s2l_z).sqrt()
  if olen <= 1.0e-12 || dlen <= 1.0e-12 {
    return 1.0
  }
  let dot = clamp_d(
    (ox * s2l_x + oy * s2l_y + oz * s2l_z) / (olen * dlen),
    -1.0,
    1.0,
  )
  let angle_deg = 2.0 * @math.acos(dot) * (180.0 / @math.PI)
  if angle_deg <= st.cone_inner_angle {
    1.0
  } else if angle_deg >= st.cone_outer_angle {
    st.cone_outer_gain
  } else {
    let span = st.cone_outer_angle - st.cone_inner_angle
    let x = if span > 1.0e-9 {
      (angle_deg - st.cone_inner_angle) / span
    } else {
      1.0
    }
    1.0 - x + st.cone_outer_gain * x
  }
}

///|
fn AudioGraph::ensure_listener_evaluated(self : AudioGraph) -> ListenerState {
  let l = self.listener_state
  if l.rendered_quantum != self.quantum_seq {
    self.eval_param_block(l.pos_x, l.lx_buf)
    self.eval_param_block(l.pos_y, l.ly_buf)
    self.eval_param_block(l.pos_z, l.lz_buf)
    self.eval_param_block(l.fwd_x, l.fx_buf)
    self.eval_param_block(l.fwd_y, l.fy_buf)
    self.eval_param_block(l.fwd_z, l.fz_buf)
    self.eval_param_block(l.up_x, l.ux_buf)
    self.eval_param_block(l.up_y, l.uy_buf)
    self.eval_param_block(l.up_z, l.uz_buf)
    l.listener_const = is_block_constant(l.lx_buf) &&
      is_block_constant(l.ly_buf) &&
      is_block_constant(l.lz_buf) &&
      is_block_constant(l.fx_buf) &&
      is_block_constant(l.fy_buf) &&
      is_block_constant(l.fz_buf) &&
      is_block_constant(l.ux_buf) &&
      is_block_constant(l.uy_buf) &&
      is_block_constant(l.uz_buf)
    l.rendered_quantum = self.quantum_seq
  }
  l
}

///|
fn AudioGraph::process_panner_3d(
  self : AudioGraph,
  node : NodeRecord,
  st : Panner3DState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  if node.out_buf.length() != 2 {
    node.out_buf = alloc_planar(2)
  }
  if mixed_silent {
    if self.params[st.pos_x].inputs.length() > 0 {
      self.eval_param_block(st.pos_x, st.px_buf)
    }
    if self.params[st.pos_y].inputs.length() > 0 {
      self.eval_param_block(st.pos_y, st.py_buf)
    }
    if self.params[st.pos_z].inputs.length() > 0 {
      self.eval_param_block(st.pos_z, st.pz_buf)
    }
    if self.params[st.ori_x].inputs.length() > 0 {
      self.eval_param_block(st.ori_x, st.ox_buf)
    }
    if self.params[st.ori_y].inputs.length() > 0 {
      self.eval_param_block(st.ori_y, st.oy_buf)
    }
    if self.params[st.ori_z].inputs.length() > 0 {
      self.eval_param_block(st.ori_z, st.oz_buf)
    }
    node.silent_out = true
    return
  }
  node.silent_out = false
  self.eval_param_block(st.pos_x, st.px_buf)
  self.eval_param_block(st.pos_y, st.py_buf)
  self.eval_param_block(st.pos_z, st.pz_buf)
  self.eval_param_block(st.ori_x, st.ox_buf)
  self.eval_param_block(st.ori_y, st.oy_buf)
  self.eval_param_block(st.ori_z, st.oz_buf)
  let l = self.ensure_listener_evaluated()

  let out_l = node.out_buf[0]
  let out_r = node.out_buf[1]
  let half_pi = 0.5 * @math.PI
  let is_mono = mixed.length() <= 1
  let all_const = l.listener_const &&
    is_block_constant(st.px_buf) &&
    is_block_constant(st.py_buf) &&
    is_block_constant(st.pz_buf) &&
    is_block_constant(st.ox_buf) &&
    is_block_constant(st.oy_buf) &&
    is_block_constant(st.oz_buf)
  if all_const {
    let dx = st.px_buf[0] - l.lx_buf[0]
    let dy = st.py_buf[0] - l.ly_buf[0]
    let dz = st.pz_buf[0] - l.lz_buf[0]
    let dist = (dx * dx + dy * dy + dz * dz).sqrt()
    let dist_gain = compute_distance_gain(
      st.distance_model,
      dist,
      st.ref_distance,
      st.max_distance,
      st.rolloff_factor,
    )
    let cone_gain = compute_cone_gain(
      st,
      st.ox_buf[0],
      st.oy_buf[0],
      st.oz_buf[0],
      -dx,
      -dy,
      -dz,
    )
    let total_gain = dist_gain * cone_gain
    let fx = l.fx_buf[0]
    let fy = l.fy_buf[0]
    let fz = l.fz_buf[0]
    let ux = l.ux_buf[0]
    let uy = l.uy_buf[0]
    let uz = l.uz_buf[0]
    let rx = fy * uz - fz * uy
    let ry = fz * ux - fx * uz
    let rz = fx * uy - fy * ux
    let rlen = (rx * rx + ry * ry + rz * rz).sqrt()
    let flen = (fx * fx + fy * fy + fz * fz).sqrt()
    let mut pan = 0.0
    if dist > 1.0e-12 && rlen > 1.0e-12 && flen > 1.0e-12 {
      let proj_r = (dx * rx + dy * ry + dz * rz) / rlen
      let proj_f = (dx * fx + dy * fy + dz * fz) / flen
      let az = @math.atan2(proj_r, proj_f)
      let folded = if az > half_pi {
        @math.PI - az
      } else if az < -half_pi {
        -@math.PI - az
      } else {
        az
      }
      pan = clamp_d(folded / half_pi, -1.0, 1.0)
    }
    if is_mono {
      let x = (pan + 1.0) * 0.5
      let gl = @math.cos(x * half_pi) * total_gain
      let gr = @math.sin(x * half_pi) * total_gain
      let in_m = mixed[0]
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let s = in_m[i]
        out_l[i] = s * gl
        out_r[i] = s * gr
      }
    } else {
      let x = if pan <= 0.0 { pan + 1.0 } else { pan }
      let gl = @math.cos(x * half_pi)
      let gr = @math.sin(x * half_pi)
      let in_l = mixed[0]
      let in_r = mixed[1]
      if pan <= 0.0 {
        let gl_t = gl * total_gain
        let gr_t = gr * total_gain
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          let sl = in_l[i] * total_gain
          let sr = in_r[i]
          out_l[i] = sl + sr * gl_t
          out_r[i] = sr * gr_t
        }
      } else {
        let gl_t = gl * total_gain
        let gr_t = gr * total_gain
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          let sl = in_l[i]
          let sr = in_r[i] * total_gain
          out_l[i] = sl * gl_t
          out_r[i] = sr + sl * gr_t
        }
      }
    }
    return
  }
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let dx = st.px_buf[i] - l.lx_buf[i]
    let dy = st.py_buf[i] - l.ly_buf[i]
    let dz = st.pz_buf[i] - l.lz_buf[i]
    let dist = (dx * dx + dy * dy + dz * dz).sqrt()
    let dist_gain = compute_distance_gain(
      st.distance_model,
      dist,
      st.ref_distance,
      st.max_distance,
      st.rolloff_factor,
    )
    let cone_gain = compute_cone_gain(
      st,
      st.ox_buf[i],
      st.oy_buf[i],
      st.oz_buf[i],
      -dx,
      -dy,
      -dz,
    )
    let total_gain = dist_gain * cone_gain

    // Listener right = forward x up
    let fx = l.fx_buf[i]
    let fy = l.fy_buf[i]
    let fz = l.fz_buf[i]
    let ux = l.ux_buf[i]
    let uy = l.uy_buf[i]
    let uz = l.uz_buf[i]
    let rx = fy * uz - fz * uy
    let ry = fz * ux - fx * uz
    let rz = fx * uy - fy * ux
    let rlen = (rx * rx + ry * ry + rz * rz).sqrt()
    let flen = (fx * fx + fy * fy + fz * fz).sqrt()
    let mut pan = 0.0
    if dist > 1.0e-12 && rlen > 1.0e-12 && flen > 1.0e-12 {
      let proj_r = (dx * rx + dy * ry + dz * rz) / rlen
      let proj_f = (dx * fx + dy * fy + dz * fz) / flen
      let az = @math.atan2(proj_r, proj_f) // -pi..pi
      let folded = if az > half_pi {
        @math.PI - az
      } else if az < -half_pi {
        -@math.PI - az
      } else {
        az
      }
      pan = clamp_d(folded / half_pi, -1.0, 1.0)
    }

    if is_mono {
      let x = (pan + 1.0) * 0.5
      let gl = @math.cos(x * half_pi) * total_gain
      let gr = @math.sin(x * half_pi) * total_gain
      let s = mixed[0][i]
      out_l[i] = s * gl
      out_r[i] = s * gr
    } else {
      let x = if pan <= 0.0 { pan + 1.0 } else { pan }
      let gl = @math.cos(x * half_pi)
      let gr = @math.sin(x * half_pi)
      let sl = mixed[0][i] * total_gain
      let sr = mixed[1][i] * total_gain
      if pan <= 0.0 {
        out_l[i] = sl + sr * gl
        out_r[i] = sr * gr
      } else {
        out_l[i] = sl * gl
        out_r[i] = sr + sl * gr
      }
    }
  }
}

// ============================================================================
// DynamicsCompressorNode (soft-knee envelope compressor + reduction dB meter)
// ============================================================================

///|
priv struct CompressorState {
  threshold_param : Int32
  knee_param : Int32
  ratio_param : Int32
  attack_param : Int32
  release_param : Int32
  threshold_buf : FixedArray[Double]
  knee_buf : FixedArray[Double]
  ratio_buf : FixedArray[Double]
  attack_buf : FixedArray[Double]
  release_buf : FixedArray[Double]
  mut env_db : Double
  mut reduction_db : Double
}

///|
fn AudioGraph::process_compressor(
  self : AudioGraph,
  node : NodeRecord,
  st : CompressorState,
  mixed : Array[FixedArray[Double]],
  mixed_silent : Bool,
) -> Unit {
  self.eval_param_block(st.threshold_param, st.threshold_buf)
  self.eval_param_block(st.knee_param, st.knee_buf)
  self.eval_param_block(st.ratio_param, st.ratio_buf)
  self.eval_param_block(st.attack_param, st.attack_buf)
  self.eval_param_block(st.release_param, st.release_buf)
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  let sr = self.sample_rate
  let mut env = if is_finite_d(st.env_db) { st.env_db } else { -120.0 }
  if mixed_silent {
    // Silent input: output is exactly zero for any gain; the detector only
    // releases toward -120 dB. Advance it in closed form (no per-sample
    // ln/exp) and recompute the reduction meter from the final envelope.
    if env <= -120.0 + 1.0e-9 {
      st.env_db = -120.0
      st.reduction_db = 0.0
      node.silent_out = true
      return
    }
    let last = RENDER_QUANTUM_FRAMES - 1
    let thresh = st.threshold_buf[last]
    let knee = st.knee_buf[last]
    let ratio = if st.ratio_buf[last] > 1.0 { st.ratio_buf[last] } else { 1.0 }
    if is_block_constant(st.release_buf) {
      let rel = if st.release_buf[0] > 0.001 {
        st.release_buf[0]
      } else {
        0.001
      }
      let decay = @math.exp(-RENDER_QUANTUM_FRAMES.to_double() / (rel * sr))
      env = -120.0 + (env + 120.0) * decay
    } else {
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        let rel = if st.release_buf[i] > 0.001 {
          st.release_buf[i]
        } else {
          0.001
        }
        let alpha_r = @math.exp(-1.0 / (rel * sr))
        env = alpha_r * env + (1.0 - alpha_r) * -120.0
      }
    }
    if !is_finite_d(env) || env < -120.0 {
      env = -120.0
    }
    let over = env - thresh
    let half_knee = 0.5 * knee
    let gr_db = if knee > 0.0 && over > -half_knee && over < half_knee {
      let x = over + half_knee
      (1.0 / ratio - 1.0) * (x * x) / (2.0 * knee)
    } else if over >= half_knee {
      (1.0 / ratio - 1.0) * over
    } else {
      0.0
    }
    st.env_db = env
    st.reduction_db = if is_finite_d(gr_db) { gr_db } else { 0.0 }
    node.silent_out = true
    return
  }
  node.silent_out = false
  let mut last_red = 0.0
  let db_per_ln = 8.685889638065035
  let ln_per_db = 0.11512925464970229
  let params_const = is_block_constant(st.threshold_buf) &&
    is_block_constant(st.knee_buf) &&
    is_block_constant(st.ratio_buf) &&
    is_block_constant(st.attack_buf) &&
    is_block_constant(st.release_buf)
  if params_const {
    let thresh = st.threshold_buf[0]
    let knee = st.knee_buf[0]
    let ratio = if st.ratio_buf[0] > 1.0 { st.ratio_buf[0] } else { 1.0 }
    let atk = if st.attack_buf[0] > 0.0005 { st.attack_buf[0] } else { 0.0005 }
    let rel = if st.release_buf[0] > 0.001 { st.release_buf[0] } else { 0.001 }
    let alpha_a = @math.exp(-1.0 / (atk * sr))
    let one_m_a = 1.0 - alpha_a
    let alpha_r = @math.exp(-1.0 / (rel * sr))
    let one_m_r = 1.0 - alpha_r
    let half_knee = 0.5 * knee
    let slope = 1.0 / ratio - 1.0
    let inv_2knee = if knee > 0.0 { 1.0 / (2.0 * knee) } else { 0.0 }
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let mut peak = 0.0
      for c = 0; c < ch; c = c + 1 {
        let a = mixed[c][i].abs()
        if is_finite_d(a) && a > peak {
          peak = a
        }
      }
      let in_db = if peak > 1.0e-12 { db_per_ln * dsp_ln(peak) } else { -120.0 }
      if in_db > env {
        env = alpha_a * env + one_m_a * in_db
      } else {
        env = alpha_r * env + one_m_r * in_db
      }
      if !is_finite_d(env) {
        env = -120.0
      }
      let over = env - thresh
      let gr_db = if knee > 0.0 && over > -half_knee && over < half_knee {
        let x = over + half_knee
        slope * (x * x) * inv_2knee
      } else if over >= half_knee {
        slope * over
      } else {
        0.0
      }
      last_red = if is_finite_d(gr_db) { gr_db } else { 0.0 }
      let gain = if last_red == 0.0 {
        1.0
      } else {
        @math.exp(last_red * ln_per_db)
      }
      for c = 0; c < ch; c = c + 1 {
        let sample = mixed[c][i]
        node.out_buf[c][i] = if is_finite_d(sample) {
          sample * gain
        } else {
          0.0
        }
      }
    }
  } else {
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let mut peak = 0.0
      for c = 0; c < ch; c = c + 1 {
        let a = mixed[c][i].abs()
        if is_finite_d(a) && a > peak {
          peak = a
        }
      }
      let in_db = if peak > 1.0e-12 { db_per_ln * dsp_ln(peak) } else { -120.0 }
      let thresh = st.threshold_buf[i]
      let knee = st.knee_buf[i]
      let ratio = if st.ratio_buf[i] > 1.0 { st.ratio_buf[i] } else { 1.0 }
      let atk = if st.attack_buf[i] > 0.0005 {
        st.attack_buf[i]
      } else {
        0.0005
      }
      let rel = if st.release_buf[i] > 0.001 {
        st.release_buf[i]
      } else {
        0.001
      }
      let alpha_a = @math.exp(-1.0 / (atk * sr))
      let alpha_r = @math.exp(-1.0 / (rel * sr))
      if in_db > env {
        env = alpha_a * env + (1.0 - alpha_a) * in_db
      } else {
        env = alpha_r * env + (1.0 - alpha_r) * in_db
      }
      if !is_finite_d(env) {
        env = -120.0
      }
      let over = env - thresh
      let half_knee = 0.5 * knee
      let gr_db = if knee > 0.0 && over > -half_knee && over < half_knee {
        let x = over + half_knee
        let slope = 1.0 / ratio - 1.0
        slope * (x * x) / (2.0 * knee)
      } else if over >= half_knee {
        (1.0 / ratio - 1.0) * over
      } else {
        0.0
      }
      last_red = if is_finite_d(gr_db) { gr_db } else { 0.0 }
      let gain = if last_red == 0.0 {
        1.0
      } else {
        @math.exp(last_red * ln_per_db)
      }
      for c = 0; c < ch; c = c + 1 {
        let sample = mixed[c][i]
        node.out_buf[c][i] = if is_finite_d(sample) {
          sample * gain
        } else {
          0.0
        }
      }
    }
  }
  st.env_db = env
  st.reduction_db = last_red
}
