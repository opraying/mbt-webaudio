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
  mixed_silent : Bool,
) -> Unit {
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  if mixed_silent {
    if self.params[st.gain_param].inputs.length() > 0 {
      self.eval_param_block(st.gain_param, st.gain_buf)
    }
    node.silent_out = true
    return
  }
  node.silent_out = false
  self.eval_param_block(st.gain_param, st.gain_buf)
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
    node.silent_out = true
    return
  }
  let base_frame = self.current_frame
  if st.has_stop && base_frame >= st.stop_frame {
    st.ended = true
    self.queue_ended_source(node_id, node)
    node.silent_out = true
    return
  }
  node.silent_out = false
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
    self.queue_ended_source(node_id, node)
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
    node.silent_out = true
    return
  }
  let base_frame = self.current_frame
  if st.has_stop && base_frame >= st.stop_frame {
    st.ended = true
    self.queue_ended_source(node_id, node)
    node.silent_out = true
    return
  }
  node.silent_out = false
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
      self.queue_ended_source(node_id, node)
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
    self.queue_ended_source(node_id, node)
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
  mut entered_loop : Bool
  mut ended : Bool
}

///|
fn hermite_sample(
  ym1 : Double,
  y0 : Double,
  y1 : Double,
  y2 : Double,
  frac : Double,
) -> Double {
  let c1 = 0.5 * (y1 - ym1)
  let c2 = ym1 - 2.5 * y0 + 2.0 * y1 - 0.5 * y2
  let c3 = 0.5 * (y2 - ym1) + 1.5 * (y0 - y1)
  ((c3 * frac + c2) * frac + c1) * frac + y0
}

///|
fn clamp_buf_idx(k : Int32, buf_len : Int32) -> Int32 {
  if k < 0 {
    0
  } else if k >= buf_len {
    buf_len - 1
  } else {
    k
  }
}

///|
fn wrap_loop_idx(k : Int32, ls : Int32, span : Int32, buf_len : Int32) -> Int32 {
  let mut r = (k - ls) % span
  if r < 0 {
    r += span
  }
  clamp_buf_idx(ls + r, buf_len)
}

///|
fn safe_detune_mul(detune : Double) -> Double {
  if !is_finite_d(detune) || detune == 0.0 {
    1.0
  } else {
    let clamped = clamp_d(detune, -120000.0, 120000.0)
    @math.pow(2.0, clamped / 1200.0)
  }
}

///|
fn wrap_loop_pos(pos : Double, loop_s : Double, loop_len : Double) -> Double {
  let offset = pos - loop_s
  let wrapped = loop_s + offset - (offset / loop_len).floor() * loop_len
  if wrapped < loop_s {
    loop_s
  } else {
    wrapped
  }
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
      if st.started &&
        !st.ended &&
        st.has_stop &&
        self.current_frame + RENDER_QUANTUM_FRAMES.to_int64() >= st.stop_frame {
        st.ended = true
        self.queue_ended_source(node_id, node)
      }
      node.silent_out = true
      return
    }
  }
  let ch = buf.number_of_channels()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  if !st.started || st.ended {
    node.silent_out = true
    return
  }
  let base_frame = self.current_frame
  if st.has_stop && base_frame >= st.stop_frame {
    st.ended = true
    self.queue_ended_source(node_id, node)
    node.silent_out = true
    return
  }
  self.eval_param_block(st.playback_rate_param, st.rate_buf)
  self.eval_param_block(st.detune_param, st.detune_buf)
  let buf_sr = buf.sample_rate()
  let buf_len = buf.length()
  if buf_len <= 0 {
    st.ended = true
    self.queue_ended_source(node_id, node)
    node.silent_out = true
    return
  }
  node.silent_out = false
  let buf_len_d = buf_len.to_double()
  let ctx_sr = self.sample_rate
  let rate_ratio = buf_sr / ctx_sr
  let detune_const = is_block_constant(st.detune_buf)
  let detune_mul = if detune_const {
    safe_detune_mul(st.detune_buf[0])
  } else {
    1.0
  }

  let mut loop_s = st.loop_start_s * buf_sr
  let mut loop_e = if st.loop_end_s > 0.0 {
    st.loop_end_s * buf_sr
  } else {
    buf_len_d
  }
  if st.loop_enabled {
    if !is_finite_d(loop_s) || !is_finite_d(loop_e) {
      loop_s = 0.0
      loop_e = buf_len_d
    } else {
      if loop_s < 0.0 {
        loop_s = 0.0
      }
      if loop_e > buf_len_d {
        loop_e = buf_len_d
      }
      // W3C Web Audio 1.1: if loopStart >= loopEnd, fall back to full buffer loop.
      if loop_e <= loop_s {
        loop_s = 0.0
        loop_e = buf_len_d
      }
    }
  }
  let valid_loop = st.loop_enabled && loop_e > loop_s
  let loop_len = if valid_loop { loop_e - loop_s } else { 0.0 }
  let ls = if valid_loop {
    clamp_buf_idx(loop_s.floor().to_int(), buf_len)
  } else {
    0
  }
  let le = if valid_loop {
    let raw_le = loop_e.ceil().to_int()
    let clamped_le = if raw_le > buf_len { buf_len } else { raw_le }
    if clamped_le > ls {
      clamped_le
    } else {
      ls + 1
    }
  } else {
    buf_len
  }
  let span = if le > ls { le - ls } else { 1 }
  let start_offset_frames = st.start_offset_s * buf_sr

  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let f = base_frame + i.to_int64()
    if f < st.start_frame || (st.has_stop && f >= st.stop_frame) || st.ended {
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }
    if !st.offset_initialized {
      st.read_pos = start_offset_frames
      st.offset_initialized = true
    }
    if st.has_duration && st.elapsed_s >= st.duration_s {
      st.ended = true
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }
    if !is_finite_d(st.read_pos) {
      st.ended = true
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }
    if valid_loop {
      if st.read_pos >= loop_s {
        st.entered_loop = true
      }
      if st.read_pos >= loop_e {
        st.read_pos = wrap_loop_pos(st.read_pos, loop_s, loop_len)
      } else if st.read_pos < loop_s {
        if st.entered_loop {
          st.read_pos = wrap_loop_pos(st.read_pos, loop_s, loop_len)
        } else if st.read_pos < 0.0 {
          st.ended = true
          for c = 0; c < ch; c = c + 1 {
            node.out_buf[c][i] = 0.0
          }
          continue
        }
      }
    } else if st.read_pos < 0.0 || st.read_pos >= buf_len_d {
      st.ended = true
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = 0.0
      }
      continue
    }

    let pos = st.read_pos
    let idx0 = clamp_buf_idx(pos.floor().to_int(), buf_len)
    let frac = pos - pos.floor()
    if frac == 0.0 || buf_len == 1 {
      for c = 0; c < ch; c = c + 1 {
        node.out_buf[c][i] = buf.channels[c][idx0].to_double()
      }
    } else {
      let (idx_m1, idx1, idx2) = if valid_loop && pos >= loop_s {
        (
          wrap_loop_idx(idx0 - 1, ls, span, buf_len),
          wrap_loop_idx(idx0 + 1, ls, span, buf_len),
          wrap_loop_idx(idx0 + 2, ls, span, buf_len),
        )
      } else {
        (
          clamp_buf_idx(idx0 - 1, buf_len),
          clamp_buf_idx(idx0 + 1, buf_len),
          clamp_buf_idx(idx0 + 2, buf_len),
        )
      }
      for c = 0; c < ch; c = c + 1 {
        let plane = buf.channels[c]
        node.out_buf[c][i] = hermite_sample(
          plane[idx_m1].to_double(),
          plane[idx0].to_double(),
          plane[idx1].to_double(),
          plane[idx2].to_double(),
          frac,
        )
      }
    }

    let raw_pr = if detune_const {
      st.rate_buf[i] * detune_mul
    } else {
      st.rate_buf[i] * safe_detune_mul(st.detune_buf[i])
    }
    let pr = if is_finite_d(raw_pr) { raw_pr } else { 0.0 }
    st.read_pos += pr * rate_ratio
    st.elapsed_s += pr.abs() / ctx_sr
  }
  if st.ended ||
    (
      st.has_stop &&
      base_frame + RENDER_QUANTUM_FRAMES.to_int64() >= st.stop_frame
    ) {
    st.ended = true
    self.queue_ended_source(node_id, node)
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
  mut closed : Bool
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
  if st.closed {
    node.silent_out = true
    return
  }
  let eff_in_sr = if is_finite_d(st.in_sr) && st.in_sr > 0.0 {
    st.in_sr
  } else {
    self.sample_rate
  }
  let ratio = if is_finite_d(self.sample_rate) && self.sample_rate > 0.0 {
    eff_in_sr / self.sample_rate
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
  // Shed excess backlog on clock drift / stalls so capture latency stays bounded
  let target_backlog = need_in * 2
  let max_backlog_ms = (eff_in_sr * 0.040).to_int()
  let max_backlog = if need_in * 4 > max_backlog_ms {
    need_in * 4
  } else {
    max_backlog_ms
  }
  let avail_in = st.input.available_read_frames()
  if avail_in > 0 && avail_in + st.ring_frames > max_backlog {
    let mut excess = avail_in + st.ring_frames - target_backlog
    if excess > avail_in {
      excess = avail_in
    }
    let discard_chunk = 512
    let discard_samples = discard_chunk * ch
    if st.pull_scratch.length() < discard_samples {
      st.pull_scratch = FixedArray::make(
        discard_samples,
        Float::from_double(0.0),
      )
    }
    while excess > 0 {
      let n = if excess > discard_chunk { discard_chunk } else { excess }
      let dropped = st.input.pull_f32_samples(st.pull_scratch, n)
      if dropped < 0 {
        st.closed = true
        st.ring_frames = 0
        st.read_pos = 0.0
        node.silent_out = true
        return
      }
      if dropped == 0 {
        break
      }
      excess -= dropped
    }
  }
  let deficit = need_in - st.ring_frames
  if deficit > 0 {
    let want_samples = deficit * ch
    if st.pull_scratch.length() < want_samples {
      st.pull_scratch = FixedArray::make(want_samples, Float::from_double(0.0))
    }
    let got = st.input.pull_f32_samples(st.pull_scratch, deficit)
    if got < 0 {
      st.closed = true
      st.ring_frames = 0
      st.read_pos = 0.0
      node.silent_out = true
      return
    }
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
    node.silent_out = true
    return
  }
  node.silent_out = false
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
      if i0 < 0 || i0 >= avail {
        for c = 0; c < ch; c = c + 1 {
          node.out_buf[c][i] = 0.0
        }
        continue
      }
      let frac = pos - i0.to_double()
      if frac == 0.0 || max_idx <= 0 {
        let b0 = i0 * ch
        for c = 0; c < ch; c = c + 1 {
          node.out_buf[c][i] = st.ring[b0 + c].to_double()
        }
      } else {
        let im1 = if i0 > 0 { i0 - 1 } else { 0 }
        let i1 = if i0 + 1 <= max_idx { i0 + 1 } else { max_idx }
        let i2 = if i0 + 2 <= max_idx { i0 + 2 } else { max_idx }
        let bm1 = im1 * ch
        let b0 = i0 * ch
        let b1 = i1 * ch
        let b2 = i2 * ch
        for c = 0; c < ch; c = c + 1 {
          node.out_buf[c][i] = hermite_sample(
            st.ring[bm1 + c].to_double(),
            st.ring[b0 + c].to_double(),
            st.ring[b1 + c].to_double(),
            st.ring[b2 + c].to_double(),
            frac,
          )
        }
      }
      st.read_pos += ratio
    }
  }
}
