///|
/// - **Overlay**: c-procedural
///
/// Pure-MoonBit DSP state and render kernels for Gain, ConstantSource,
/// Oscillator (PolyBLEP + PeriodicWave), and AudioBufferSource nodes.

///|
priv struct GainState {
  gain_param : Int32
  gain_buf : FixedArray[Double]
}

///|
fn AudioGraph::process_gain(
  self : AudioGraph,
  node : NodeRecord,
  st : GainState,
  mixed : Array[FixedArray[Double]],
) -> Unit {
  self.eval_param_block(st.gain_param, st.gain_buf)
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  let g = st.gain_buf
  for c = 0; c < ch; c = c + 1 {
    let s = mixed[c]
    let d = node.out_buf[c]
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      d[i] = s[i] * g[i]
    }
  }
}

///|
priv struct ConstantSourceState {
  offset_param : Int32
  offset_buf : FixedArray[Double]
  mut started : Bool
  mut start_frame : Int64
  mut has_stop : Bool
  mut stop_frame : Int64
  mut ended : Bool
}

///|
fn AudioGraph::process_constant_source(
  self : AudioGraph,
  node_id : Int32,
  node : NodeRecord,
  st : ConstantSourceState,
) -> Unit {
  if node.out_buf.length() != 1 {
    node.out_buf = alloc_planar(1)
  }
  let out = node.out_buf[0]
  if !st.started || st.ended {
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = 0.0
    }
    return
  }
  let base_frame = self.current_frame
  if st.has_stop && base_frame >= st.stop_frame {
    st.ended = true
    self.ended_sources.push(node_id)
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = 0.0
    }
    return
  }
  self.eval_param_block(st.offset_param, st.offset_buf)
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let f = base_frame + i.to_int64()
    if f < st.start_frame || (st.has_stop && f >= st.stop_frame) {
      out[i] = 0.0
    } else {
      out[i] = st.offset_buf[i]
    }
  }
  if st.has_stop &&
    base_frame + RENDER_QUANTUM_FRAMES.to_int64() >= st.stop_frame {
    st.ended = true
    self.ended_sources.push(node_id)
  }
}

///|
priv struct OscState {
  mut osc_type : OscillatorType
  freq_param : Int32
  detune_param : Int32
  freq_buf : FixedArray[Double]
  detune_buf : FixedArray[Double]
  mut phase : Double
  mut started : Bool
  mut start_frame : Int64
  mut has_stop : Bool
  mut stop_frame : Int64
  mut ended : Bool
  mut pw_table : FixedArray[Double]
}

///|
fn polyblep(t : Double, dt : Double) -> Double {
  if dt <= 0.0 {
    return 0.0
  }
  if t < dt {
    let x = t / dt
    x + x - x * x - 1.0
  } else if t > 1.0 - dt {
    let x = (t - 1.0) / dt
    x * x + x + x + 1.0
  } else {
    0.0
  }
}

///|
fn polyblamp(t : Double, dt : Double) -> Double {
  if dt <= 0.0 {
    return 0.0
  }
  if t < dt {
    let u = 1.0 - t / dt
    dt * (1.0 / 6.0) * u * u * u
  } else if t > 1.0 - dt {
    let u = (t - 1.0 + dt) / dt
    dt * (1.0 / 6.0) * u * u * u
  } else {
    0.0
  }
}

///|
const PERIODIC_WAVE_TABLE_SIZE : Int32 = 4096

///|
fn build_periodic_wave_table(
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization : Bool,
) -> FixedArray[Double] {
  let n = PERIODIC_WAVE_TABLE_SIZE
  let table = FixedArray::make(n + 1, 0.0)
  let count = real.length()
  if count < 2 {
    let two_pi = 2.0 * @math.PI
    let inv_n = 1.0 / n.to_double()
    for i = 0; i < n; i = i + 1 {
      table[i] = @math.sin(two_pi * i.to_double() * inv_n)
    }
    table[n] = table[0]
    return table
  }
  let re = FixedArray::make(n, 0.0)
  let im = FixedArray::make(n, 0.0)
  let max_k = if count < n / 2 { count } else { n / 2 }
  let nf = n.to_double()
  for k = 1; k < max_k; k = k + 1 {
    re[k] = real[k] * nf
    im[k] = -imag[k] * nf
  }
  ifft_radix2_inplace(re, im)
  let mut scale = 1.0
  if !disable_normalization {
    let mut max_abs = 0.0
    for i = 0; i < n; i = i + 1 {
      let a = re[i].abs()
      if a > max_abs {
        max_abs = a
      }
    }
    if max_abs > 1.0e-12 {
      scale = 1.0 / max_abs
    }
  }
  for i = 0; i < n; i = i + 1 {
    table[i] = re[i] * scale
  }
  table[n] = table[0]
  table
}

///|
fn eval_periodic_wave_table(
  phase : Double,
  table : FixedArray[Double],
) -> Double {
  if table.length() <= PERIODIC_WAVE_TABLE_SIZE {
    return @math.sin(2.0 * @math.PI * phase)
  }
  let pos = phase * PERIODIC_WAVE_TABLE_SIZE.to_double()
  let mut idx = pos.to_int()
  if idx < 0 {
    idx = 0
  } else if idx >= PERIODIC_WAVE_TABLE_SIZE {
    idx = PERIODIC_WAVE_TABLE_SIZE - 1
  }
  let frac = pos - idx.to_double()
  table[idx] + (table[idx + 1] - table[idx]) * frac
}

///|
fn AudioGraph::process_osc(
  self : AudioGraph,
  node_id : Int32,
  node : NodeRecord,
  st : OscState,
) -> Unit {
  if node.out_buf.length() != 1 {
    node.out_buf = alloc_planar(1)
  }
  let out = node.out_buf[0]
  if !st.started || st.ended {
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = 0.0
    }
    return
  }
  let base_frame = self.current_frame
  if st.has_stop && base_frame >= st.stop_frame {
    st.ended = true
    self.ended_sources.push(node_id)
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = 0.0
    }
    return
  }
  self.eval_param_block(st.freq_param, st.freq_buf)
  self.eval_param_block(st.detune_param, st.detune_buf)
  let sr = self.sample_rate
  let two_pi = 2.0 * @math.PI
  let detune_const = is_block_constant(st.detune_buf)
  let detune_mul = if detune_const {
    let d0 = st.detune_buf[0]
    if d0 == 0.0 {
      1.0
    } else {
      @math.pow(2.0, d0 / 1200.0)
    }
  } else {
    1.0
  }
  let full_active = base_frame >= st.start_frame &&
    (
      !st.has_stop ||
      base_frame + RENDER_QUANTUM_FRAMES.to_int64() <= st.stop_frame
    )
  if full_active &&
    st.osc_type == Sine &&
    detune_const &&
    is_block_constant(st.freq_buf) {
    let dt = st.freq_buf[0] * detune_mul / sr
    let p0 = st.phase
    let mut s = @math.sin(two_pi * p0)
    let mut c = @math.cos(two_pi * p0)
    let sd = @math.sin(two_pi * dt)
    let cd = @math.cos(two_pi * dt)
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = s
      let ns = s * cd + c * sd
      c = c * cd - s * sd
      s = ns
    }
    let mut next_p = p0 + RENDER_QUANTUM_FRAMES.to_double() * dt
    next_p -= next_p.floor()
    if next_p < 0.0 {
      next_p += 1.0
    }
    st.phase = next_p
    if st.has_stop &&
      base_frame + RENDER_QUANTUM_FRAMES.to_int64() >= st.stop_frame {
      st.ended = true
      self.ended_sources.push(node_id)
    }
    return
  }
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let f = base_frame + i.to_int64()
    if f < st.start_frame || (st.has_stop && f >= st.stop_frame) {
      out[i] = 0.0
      continue
    }
    let freq = if detune_const {
      st.freq_buf[i] * detune_mul
    } else {
      let detune = st.detune_buf[i]
      if detune == 0.0 {
        st.freq_buf[i]
      } else {
        st.freq_buf[i] * @math.pow(2.0, detune / 1200.0)
      }
    }
    let dt = freq / sr
    let abs_dt = dt.abs()
    let p = st.phase
    let s = match st.osc_type {
      Sine => @math.sin(two_pi * p)
      Square => {
        let raw = if p < 0.5 { 1.0 } else { -1.0 }
        let p2 = if p + 0.5 >= 1.0 { p - 0.5 } else { p + 0.5 }
        raw + polyblep(p, abs_dt) - polyblep(p2, abs_dt)
      }
      Sawtooth => {
        let raw = 2.0 * p - 1.0
        raw - polyblep(p, abs_dt)
      }
      Triangle => {
        let raw = if p < 0.25 {
          4.0 * p
        } else if p < 0.75 {
          2.0 - 4.0 * p
        } else {
          4.0 * p - 4.0
        }
        let d1 = if p >= 0.25 { p - 0.25 } else { p + 0.75 }
        let d2 = if p >= 0.75 { p - 0.75 } else { p + 0.25 }
        raw - 8.0 * polyblamp(d1, abs_dt) + 8.0 * polyblamp(d2, abs_dt)
      }
      Custom => eval_periodic_wave_table(p, st.pw_table)
    }
    out[i] = s
    let mut next_p = p + dt
    next_p -= next_p.floor()
    if next_p < 0.0 {
      next_p += 1.0
    }
    st.phase = next_p
  }
  if st.has_stop &&
    base_frame + RENDER_QUANTUM_FRAMES.to_int64() >= st.stop_frame {
    st.ended = true
    self.ended_sources.push(node_id)
  }
}

///|
priv struct BufferSourceState {
  mut buffer : AudioBuffer?
  playback_rate_param : Int32
  detune_param : Int32
  rate_buf : FixedArray[Double]
  detune_buf : FixedArray[Double]
  mut loop_enabled : Bool
  mut loop_start_s : Double
  mut loop_end_s : Double
  mut started : Bool
  mut start_frame : Int64
  mut has_stop : Bool
  mut stop_frame : Int64
  mut has_duration : Bool
  mut duration_s : Double
  mut elapsed_s : Double
  mut read_pos : Double
  mut offset_initialized : Bool
  mut start_offset_s : Double
  mut ended : Bool
}

///|
fn AudioGraph::process_buffer_source(
  self : AudioGraph,
  node_id : Int32,
  node : NodeRecord,
  st : BufferSourceState,
) -> Unit {
  let buf = match st.buffer {
    Some(b) => b
    None => {
      if node.out_buf.length() != 1 {
        node.out_buf = alloc_planar(1)
      }
      clear_planar(node.out_buf)
      return
    }
  }
  let ch = buf.number_of_channels()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  if !st.started || st.ended {
    clear_planar(node.out_buf)
    return
  }
  let base_frame = self.current_frame
  if st.has_stop && base_frame >= st.stop_frame {
    st.ended = true
    self.ended_sources.push(node_id)
    clear_planar(node.out_buf)
    return
  }
  self.eval_param_block(st.playback_rate_param, st.rate_buf)
  self.eval_param_block(st.detune_param, st.detune_buf)
  let buf_sr = buf.sample_rate()
  let buf_len = buf.length()
  let ctx_sr = self.sample_rate
  let rate_ratio = buf_sr / ctx_sr
  let detune_const = is_block_constant(st.detune_buf)
  let detune_mul = if detune_const {
    let d0 = st.detune_buf[0]
    if d0 == 0.0 {
      1.0
    } else {
      @math.pow(2.0, d0 / 1200.0)
    }
  } else {
    1.0
  }

  let mut loop_s = st.loop_start_s * buf_sr
  let mut loop_e = if st.loop_end_s > 0.0 {
    st.loop_end_s * buf_sr
  } else {
    buf_len.to_double()
  }
  if loop_s < 0.0 {
    loop_s = 0.0
  }
  if loop_e > buf_len.to_double() {
    loop_e = buf_len.to_double()
  }
  let valid_loop = st.loop_enabled && loop_e > loop_s
  let loop_len = if valid_loop { loop_e - loop_s } else { 0.0 }

  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let f = base_frame + i.to_int64()
    if f < st.start_frame || (st.has_stop && f >= st.stop_frame) || st.ended {
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }
    if !st.offset_initialized {
      st.read_pos = st.start_offset_s * buf_sr
      st.offset_initialized = true
    }
    if st.has_duration && st.elapsed_s >= st.duration_s {
      st.ended = true
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }
    if valid_loop {
      while st.read_pos >= loop_e {
        st.read_pos -= loop_len
      }
      while st.read_pos < loop_s && st.start_offset_s * buf_sr >= loop_s {
        st.read_pos += loop_len
      }
    } else if st.read_pos < 0.0 || st.read_pos >= buf_len.to_double() {
      st.ended = true
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }

    let pos = st.read_pos
    let idx0 = pos.floor().to_int()
    let frac = pos - idx0.to_double()
    if frac == 0.0 {
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = buf.channels[c][idx0].to_double()
      }
    } else {
      let (idx_m1, idx1, idx2) = if valid_loop {
        let ls = loop_s.floor().to_int()
        let le_raw = loop_e.floor().to_int()
        let le = if le_raw > ls { le_raw } else { ls + 1 }
        let span = le - ls
        let wrap = fn(k : Int32) -> Int32 {
          let mut r = (k - ls) % span
          if r < 0 {
            r += span
          }
          let idx = ls + r
          if idx >= buf_len {
            buf_len - 1
          } else {
            idx
          }
        }
        (wrap(idx0 - 1), wrap(idx0 + 1), wrap(idx0 + 2))
      } else {
        let clamp_idx = fn(k : Int32) -> Int32 {
          if k < 0 {
            0
          } else if k >= buf_len {
            buf_len - 1
          } else {
            k
          }
        }
        (clamp_idx(idx0 - 1), clamp_idx(idx0 + 1), clamp_idx(idx0 + 2))
      }
      for c = 0; c < ch; c = c + 1 {
        let plane = buf.channels[c]
        let ym1 = plane[idx_m1].to_double()
        let y0 = plane[idx0].to_double()
        let y1 = plane[idx1].to_double()
        let y2 = plane[idx2].to_double()
        let c1 = 0.5 * (y1 - ym1)
        let c2 = ym1 - 2.5 * y0 + 2.0 * y1 - 0.5 * y2
        let c3 = 0.5 * (y2 - ym1) + 1.5 * (y0 - y1)
        node.out_buf[c][i] = ((c3 * frac + c2) * frac + c1) * frac + y0
      }
    }

    let pr = if detune_const {
      st.rate_buf[i] * detune_mul
    } else {
      let detune = st.detune_buf[i]
      if detune == 0.0 {
        st.rate_buf[i]
      } else {
        st.rate_buf[i] * @math.pow(2.0, detune / 1200.0)
      }
    }
    st.read_pos += pr * rate_ratio
    st.elapsed_s += pr.abs() / ctx_sr
  }
  if st.ended ||
    (
      st.has_stop &&
      base_frame + RENDER_QUANTUM_FRAMES.to_int64() >= st.stop_frame
    ) {
    st.ended = true
    self.ended_sources.push(node_id)
  }
}

///|
priv struct MediaStreamSourceState {
  input : &AudioInputStreamHandle
  in_sr : Double
  in_ch : Int32
  mut pull_scratch : FixedArray[Float]
  mut ring : FixedArray[Float]
  mut ring_frames : Int32
  mut read_pos : Double
}

///|
fn AudioGraph::process_media_stream_source(
  self : AudioGraph,
  node : NodeRecord,
  st : MediaStreamSourceState,
) -> Unit {
  let ch = if st.in_ch < 1 { 1 } else { st.in_ch }
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  let ratio = if self.sample_rate > 0.0 && st.in_sr > 0.0 {
    st.in_sr / self.sample_rate
  } else {
    1.0
  }
  let need_in = (RENDER_QUANTUM_FRAMES.to_double() * ratio).ceil().to_int() + 4
  // Compact already-consumed frames before pulling new capture frames
  let consumed = st.read_pos.floor().to_int()
  if consumed > 0 {
    if consumed >= st.ring_frames {
      st.ring_frames = 0
      st.read_pos = 0.0
    } else {
      let rem = st.ring_frames - consumed
      for f = 0; f < rem; f = f + 1 {
        let src_base = (consumed + f) * ch
        let dst_base = f * ch
        for c = 0; c < ch; c = c + 1 {
          st.ring[dst_base + c] = st.ring[src_base + c]
        }
      }
      st.ring_frames = rem
      st.read_pos -= consumed.to_double()
    }
  }
  let deficit = need_in - st.ring_frames
  if deficit > 0 {
    let want_samples = deficit * ch
    if st.pull_scratch.length() < want_samples {
      st.pull_scratch = FixedArray::make(want_samples, Float::from_double(0.0))
    }
    let got = st.input.pull_f32_samples(st.pull_scratch, deficit)
    if got > 0 {
      let new_total = st.ring_frames + got
      let req_cap = new_total * ch
      if st.ring.length() < req_cap {
        let next_cap = if req_cap < 1024 * ch { 1024 * ch } else { req_cap * 2 }
        let grown = FixedArray::make(next_cap, Float::from_double(0.0))
        let old_samples = st.ring_frames * ch
        for k = 0; k < old_samples; k = k + 1 {
          grown[k] = st.ring[k]
        }
        st.ring = grown
      }
      let dst_off = st.ring_frames * ch
      let got_samples = got * ch
      for k = 0; k < got_samples; k = k + 1 {
        st.ring[dst_off + k] = st.pull_scratch[k]
      }
      st.ring_frames = new_total
    }
  }
  let avail = st.ring_frames
  if avail <= 0 {
    clear_planar(node.out_buf)
    return
  }
  if (ratio - 1.0).abs() <= 1.0e-6 {
    let start_f = st.read_pos.floor().to_int()
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let idx = start_f + i
      if idx >= 0 && idx < avail {
        let base = idx * ch
        for c = 0; c < ch; c = c + 1 {
          node.out_buf[c][i] = st.ring[base + c].to_double()
        }
      } else {
        for c = 0; c < ch; c = c + 1 {
          node.out_buf[c][i] = 0.0
        }
      }
    }
    let adv = if RENDER_QUANTUM_FRAMES < avail - start_f {
      RENDER_QUANTUM_FRAMES
    } else {
      avail - start_f
    }
    if adv > 0 {
      st.read_pos += adv.to_double()
    }
  } else {
    let max_idx = avail - 1
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      let pos = st.read_pos
      let i0 = pos.floor().to_int()
      if i0 >= avail {
        for c = 0; c < ch; c = c + 1 {
          node.out_buf[c][i] = 0.0
        }
        continue
      }
      let frac = pos - i0.to_double()
      let i1 = if i0 + 1 <= max_idx { i0 + 1 } else { max_idx }
      let b0 = i0 * ch
      let b1 = i1 * ch
      for c = 0; c < ch; c = c + 1 {
        let s0 = st.ring[b0 + c].to_double()
        let s1 = st.ring[b1 + c].to_double()
        node.out_buf[c][i] = s0 + (s1 - s0) * frac
      }
      st.read_pos += ratio
    }
  }
}
