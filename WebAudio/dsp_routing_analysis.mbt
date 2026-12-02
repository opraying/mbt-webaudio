///|
/// - **Overlay**: c-procedural
///
/// Pure-MoonBit DSP state and render kernels for AnalyserNode (Blackman + Radix-2
/// FFT), ChannelSplitterNode, and ChannelMergerNode.

// ============================================================================
// AnalyserNode
// ============================================================================

///|
priv struct AnalyserState {
  mut fft_size : Int32
  mut min_db : Double
  mut max_db : Double
  mut smoothing : Double
  ring : FixedArray[Double]
  ring_len : Int32
  mut write_pos : Int32
  mut smoothed_mag : FixedArray[Double]
  mut last_fft_quantum : Int64
  mono_tmp : FixedArray[Double]
  mut window : FixedArray[Double]
  mut fft_re : FixedArray[Double]
  mut fft_im : FixedArray[Double]
}

///|
fn AnalyserState::ensure_fft_updated(
  self : AnalyserState,
  quantum_seq : Int64,
) -> Unit {
  if self.last_fft_quantum == quantum_seq {
    return
  }
  let n = self.fft_size
  let rlen = self.ring_len
  let re = self.fft_re
  let im = self.fft_im
  let win = self.window
  let start = self.write_pos - n
  for i = 0; i < n; i = i + 1 {
    let mut idx = (start + i) % rlen
    if idx < 0 {
      idx += rlen
    }
    re[i] = self.ring[idx] * win[i]
    im[i] = 0.0
  }
  fft_radix2_inplace(re, im)

  let bins = n / 2
  let inv_n = 1.0 / n.to_double()
  let sm = self.smoothing
  let one_minus_sm = 1.0 - sm
  for k = 0; k < bins; k = k + 1 {
    let mag = (re[k] * re[k] + im[k] * im[k]).sqrt() * inv_n
    self.smoothed_mag[k] = sm * self.smoothed_mag[k] + one_minus_sm * mag
  }
  self.last_fft_quantum = quantum_seq
}

///|
fn AnalyserState::copy_float_time(
  self : AnalyserState,
  array : FixedArray[Float],
) -> Unit {
  let n = self.fft_size
  let take = if array.length() < n { array.length() } else { n }
  let rlen = self.ring_len
  let start = self.write_pos - n
  for i = 0; i < take; i = i + 1 {
    let mut idx = (start + i) % rlen
    if idx < 0 {
      idx += rlen
    }
    array[i] = Float::from_double(self.ring[idx])
  }
}

///|
fn AnalyserState::copy_byte_time(
  self : AnalyserState,
  array : FixedArray[Byte],
) -> Unit {
  let n = self.fft_size
  let take = if array.length() < n { array.length() } else { n }
  let rlen = self.ring_len
  let start = self.write_pos - n
  for i = 0; i < take; i = i + 1 {
    let mut idx = (start + i) % rlen
    if idx < 0 {
      idx += rlen
    }
    let b = (128.0 * (self.ring[idx] + 1.0)).floor().to_int()
    let clamped = if b < 0 { 0 } else if b > 255 { 255 } else { b }
    array[i] = clamped.to_byte()
  }
}

///|
fn AnalyserState::copy_float_freq(
  self : AnalyserState,
  quantum_seq : Int64,
  array : FixedArray[Float],
) -> Unit {
  self.ensure_fft_updated(quantum_seq)
  let bins = self.fft_size / 2
  let take = if array.length() < bins { array.length() } else { bins }
  let ninf = neg_inf_f32()
  for k = 0; k < take; k = k + 1 {
    let mag = self.smoothed_mag[k]
    array[k] = if mag > 0.0 {
      Float::from_double(20.0 * @math.log10(mag))
    } else {
      ninf
    }
  }
}

///|
fn AnalyserState::copy_byte_freq(
  self : AnalyserState,
  quantum_seq : Int64,
  array : FixedArray[Byte],
) -> Unit {
  self.ensure_fft_updated(quantum_seq)
  let bins = self.fft_size / 2
  let take = if array.length() < bins { array.length() } else { bins }
  let span = self.max_db - self.min_db
  let inv_span = if span > 0.0 { 255.0 / span } else { 0.0 }
  for k = 0; k < take; k = k + 1 {
    let mag = self.smoothed_mag[k]
    let db = if mag > 0.0 { 20.0 * @math.log10(mag) } else { self.min_db - 1.0 }
    let scaled = ((db - self.min_db) * inv_span).floor().to_int()
    let clamped = if scaled < 0 {
      0
    } else if scaled > 255 {
      255
    } else {
      scaled
    }
    array[k] = clamped.to_byte()
  }
}

///|
fn AudioGraph::process_analyser(
  _self : AudioGraph,
  node : NodeRecord,
  st : AnalyserState,
  mixed : Array[FixedArray[Double]],
) -> Unit {
  let ch = mixed.length()
  if node.out_buf.length() != ch {
    node.out_buf = alloc_planar(ch)
  }
  for c = 0; c < ch; c = c + 1 {
    let s = mixed[c]
    let d = node.out_buf[c]
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      d[i] = s[i]
    }
  }
  downmix_mono(mixed, st.mono_tmp)
  let rlen = st.ring_len
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    st.ring[st.write_pos] = st.mono_tmp[i]
    st.write_pos = (st.write_pos + 1) % rlen
  }
}

// ============================================================================
// ChannelSplitterNode & ChannelMergerNode
// ============================================================================

///|
priv struct SplitterState {
  num_outputs : Int32
  out_ports : Array[Array[FixedArray[Double]]]
}

///|
priv struct MergerState {
  num_inputs : Int32
  mono_scratch : FixedArray[Double]
}

///|
fn AudioGraph::process_splitter(
  _self : AudioGraph,
  node : NodeRecord,
  st : SplitterState,
  mixed : Array[FixedArray[Double]],
) -> Unit {
  let in_ch = mixed.length()
  for p = 0; p < st.num_outputs; p = p + 1 {
    let dst = st.out_ports[p][0]
    if p < in_ch {
      let src = mixed[p]
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        dst[i] = src[i]
      }
    } else {
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        dst[i] = 0.0
      }
    }
  }
  if st.num_outputs > 0 {
    node.out_buf = st.out_ports[0]
  }
}

///|
fn AudioGraph::process_merger(
  self : AudioGraph,
  node : NodeRecord,
  st : MergerState,
) -> Unit {
  let n = st.num_inputs
  if node.out_buf.length() != n {
    node.out_buf = alloc_planar(n)
  }
  clear_planar(node.out_buf)
  let mono_tmp = st.mono_scratch
  for edge in node.inputs {
    let port = edge.dst_input
    if port < 0 || port >= n {
      continue
    }
    let src_planar = self.pull_node_output(edge.src_id, edge.src_output)
    downmix_mono(src_planar, mono_tmp)
    let dst = node.out_buf[port]
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      dst[i] += mono_tmp[i]
    }
  }
}
