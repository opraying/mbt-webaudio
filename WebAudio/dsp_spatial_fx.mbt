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
) -> Unit {
  if !st.in_cycle {
    self.eval_param_block(st.delay_param, st.delay_buf)
  }
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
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
  let sr = self.sample_rate
  let rlen = st.ring_len
  let max_d = st.max_delay_time_s
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let wp = st.write_pos
    for c = 0; c < ch; c = c + 1 {
      st.ring[c][wp] = mixed[c][i]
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
) -> Unit {
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  let curve = match st.curve {
    Some(c) if c.length() >= 2 => c
    _ => {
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
// ConvolverNode (W3C equal-power IR normalization + FIR convolution)
// ============================================================================

///|
priv struct ConvolverState {
  mut buffer : AudioBuffer?
  mut normalize : Bool
  mut ir : Array[FixedArray[Double]]
  mut ir_len : Int32
  mut scale : Double
  mut hist : Array[FixedArray[Double]]
  mut hist_pos : Int32
}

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
  scale = scale * (gain_calibration_sample_rate / buf.sample_rate())
  // Match W3C ConvolverNode normalization constant scaling
  scale * 40.0
}

///|
fn ConvolverState::set_ir(self : ConvolverState, buf : AudioBuffer?) -> Unit {
  self.buffer = buf
  match buf {
    None => {
      self.ir = []
      self.ir_len = 0
      self.scale = 1.0
      self.hist = []
      self.hist_pos = 0
    }
    Some(b) => {
      let ch = b.number_of_channels()
      let raw_len = b.length()
      let len = if raw_len > 32768 { 32768 } else { raw_len }
      let ir = Array::makei(ch, fn(c) {
        FixedArray::makei(len, fn(i) { b.channels[c][i].to_double() })
      })
      self.ir = ir
      self.ir_len = len
      self.scale = compute_convolver_scale(b, self.normalize)
      let out_ch = if ch >= 2 { 2 } else { 1 }
      self.hist = Array::makei(out_ch, _ => FixedArray::make(len, 0.0))
      self.hist_pos = 0
    }
  }
}

///|
fn AudioGraph::process_convolver(
  _self : AudioGraph,
  node : NodeRecord,
  st : ConvolverState,
  mixed : Array[FixedArray[Double]],
) -> Unit {
  let in_ch = mixed.length()
  if st.ir_len == 0 || st.ir.length() == 0 {
    let out_ch = if in_ch < 1 { 1 } else { in_ch }
    if node.out_buf.length() != out_ch {
      node.out_buf = alloc_planar(out_ch)
    }
    clear_planar(node.out_buf)
    return
  }
  let ir_ch = st.ir.length()
  let out_ch = if in_ch == 1 && ir_ch == 1 { 1 } else { 2 }
  if node.out_buf.length() != out_ch {
    node.out_buf = alloc_planar(out_ch)
  }
  if st.hist.length() < out_ch {
    st.hist = Array::makei(out_ch, _ => FixedArray::make(st.ir_len, 0.0))
    st.hist_pos = 0
  }
  let ir_len = st.ir_len
  let scale = st.scale
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let wp = st.hist_pos
    for c = 0; c < out_ch; c = c + 1 {
      let in_sample = if c < in_ch { mixed[c][i] } else { mixed[0][i] }
      st.hist[c][wp] = in_sample
      let ir_plane = if c < ir_ch { st.ir[c] } else { st.ir[0] }
      let mut acc = 0.0
      let mut idx = wp
      for k = 0; k < ir_len; k = k + 1 {
        acc += st.hist[c][idx] * ir_plane[k]
        idx = if idx == 0 { ir_len - 1 } else { idx - 1 }
      }
      node.out_buf[c][i] = acc * scale
    }
    st.hist_pos = (wp + 1) % ir_len
  }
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
) -> Unit {
  self.eval_param_block(st.pan_param, st.pan_buf)
  if node.out_buf.length() != 2 {
    node.out_buf = alloc_planar(2)
  }
  let out_l = node.out_buf[0]
  let out_r = node.out_buf[1]
  let half_pi = 0.5 * @math.PI
  if mixed.length() <= 1 {
    let in_m = mixed[0]
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let p = clamp_d(st.pan_buf[i], -1.0, 1.0)
      let x = (p + 1.0) * 0.5
      let gl = @math.cos(x * half_pi)
      let gr = @math.sin(x * half_pi)
      let s = in_m[i]
      out_l[i] = s * gl
      out_r[i] = s * gr
    }
  } else {
    let in_l = mixed[0]
    let in_r = mixed[1]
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
  lx_buf : FixedArray[Double]
  ly_buf : FixedArray[Double]
  lz_buf : FixedArray[Double]
  fx_buf : FixedArray[Double]
  fy_buf : FixedArray[Double]
  fz_buf : FixedArray[Double]
  ux_buf : FixedArray[Double]
  uy_buf : FixedArray[Double]
  uz_buf : FixedArray[Double]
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
fn AudioGraph::process_panner_3d(
  self : AudioGraph,
  node : NodeRecord,
  st : Panner3DState,
  mixed : Array[FixedArray[Double]],
) -> Unit {
  self.eval_param_block(st.pos_x, st.px_buf)
  self.eval_param_block(st.pos_y, st.py_buf)
  self.eval_param_block(st.pos_z, st.pz_buf)
  self.eval_param_block(st.ori_x, st.ox_buf)
  self.eval_param_block(st.ori_y, st.oy_buf)
  self.eval_param_block(st.ori_z, st.oz_buf)
  let l = self.listener_state
  self.eval_param_block(l.pos_x, st.lx_buf)
  self.eval_param_block(l.pos_y, st.ly_buf)
  self.eval_param_block(l.pos_z, st.lz_buf)
  self.eval_param_block(l.fwd_x, st.fx_buf)
  self.eval_param_block(l.fwd_y, st.fy_buf)
  self.eval_param_block(l.fwd_z, st.fz_buf)
  self.eval_param_block(l.up_x, st.ux_buf)
  self.eval_param_block(l.up_y, st.uy_buf)
  self.eval_param_block(l.up_z, st.uz_buf)

  if node.out_buf.length() != 2 {
    node.out_buf = alloc_planar(2)
  }
  let out_l = node.out_buf[0]
  let out_r = node.out_buf[1]
  let half_pi = 0.5 * @math.PI
  let is_mono = mixed.length() <= 1
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let dx = st.px_buf[i] - st.lx_buf[i]
    let dy = st.py_buf[i] - st.ly_buf[i]
    let dz = st.pz_buf[i] - st.lz_buf[i]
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
    let fx = st.fx_buf[i]
    let fy = st.fy_buf[i]
    let fz = st.fz_buf[i]
    let ux = st.ux_buf[i]
    let uy = st.uy_buf[i]
    let uz = st.uz_buf[i]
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
  let mut env = st.env_db
  let mut last_red = 0.0
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let mut peak = 0.0
    for c = 0; c < ch; c = c + 1 {
      let a = mixed[c][i].abs()
      if a > peak {
        peak = a
      }
    }
    let in_db = if peak > 1.0e-12 { 20.0 * @math.log10(peak) } else { -120.0 }
    let thresh = st.threshold_buf[i]
    let knee = st.knee_buf[i]
    let ratio = if st.ratio_buf[i] > 1.0 { st.ratio_buf[i] } else { 1.0 }
    let atk = if st.attack_buf[i] > 0.0005 { st.attack_buf[i] } else { 0.0005 }
    let rel = if st.release_buf[i] > 0.001 { st.release_buf[i] } else { 0.001 }
    let alpha_a = @math.exp(-1.0 / (atk * sr))
    let alpha_r = @math.exp(-1.0 / (rel * sr))
    if in_db > env {
      env = alpha_a * env + (1.0 - alpha_a) * in_db
    } else {
      env = alpha_r * env + (1.0 - alpha_r) * in_db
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
    last_red = gr_db
    let gain = @math.pow(10.0, gr_db / 20.0)
    for c = 0; c < ch; c = c + 1 {
      node.out_buf[c][i] = mixed[c][i] * gain
    }
  }
  st.env_db = env
  st.reduction_db = last_red
}
