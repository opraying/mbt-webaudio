///|
/// - **Overlay**: c-procedural
///
/// Pure-MoonBit W3C Web Audio 1.1 128-frame DSP graph engine (`AudioGraph`),
/// implementing `AudioBackend` directly with multi-port indexed routing and
/// W3C §1.4 cycle-safe feedback delay handling.

///|
priv struct NodeEdge {
  src_id : Int32
  src_output : Int32
  dst_id : Int32
  dst_input : Int32
}

///|
priv enum NodeKind {
  Dest
  Gain(GainState)
  Constant(ConstantSourceState)
  Osc(OscState)
  BufferSource(BufferSourceState)
  Biquad(BiquadState)
  Iir(IirState)
  Delay(DelayState)
  WaveShaper(WaveShaperState)
  Convolver(ConvolverState)
  StereoPanner(StereoPannerState)
  Panner3D(Panner3DState)
  Compressor(CompressorState)
  Analyser(AnalyserState)
  Splitter(SplitterState)
  Merger(MergerState)
  MediaStreamSource(MediaStreamSourceState)
}

///|
priv struct NodeRecord {
  kind : NodeKind
  inputs : Array[NodeEdge]
  outputs : Array[NodeEdge]
  param_outputs : Array[(Int32, Int32)] // (src_output, param_id)
  mut channel_count : Int32
  mut channel_count_mode : ChannelCountMode
  mut channel_interpretation : ChannelInterpretation
  mut mix_buf : Array[FixedArray[Double]]
  mut out_buf : Array[FixedArray[Double]]
  mut rendered_quantum : Int64
  mut in_progress : Bool
  mut silent_out : Bool
  mut retired_queued : Bool
  mut pruning : Bool
  mut needs_input_compact : Bool
}

///|
/// Pure-MoonBit W3C Web Audio 1.1 DSP graph engine (`native + js`, zero FFI).
pub struct AudioGraph {
  priv sample_rate : Double
  priv channels : Int32
  priv mut ctx_state : AudioContextState
  priv mut current_frame : Int64
  priv mut quantum_seq : Int64
  priv nodes : Array[NodeRecord]
  priv params : Array[ParamState]
  priv analyser_ids : Array[Int32]
  priv delay_ids : Array[Int32]
  priv ended_sources : Array[Int32]
  priv prune_dst_nodes : Array[Int32]
  priv prune_dst_params : Array[Int32]
  priv mono_scratch : FixedArray[Double]
  priv silent_channel : FixedArray[Double]
  priv silent_planar_cache : Array[Array[FixedArray[Double]]]
  priv listener_state : ListenerState
}

///|
/// Construct a new `AudioGraph` (`sample_rate` in `3000..=384000`, `channels` in `1..=32`).
pub fn AudioGraph::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> AudioGraph raise AudioError {
  if !is_finite_d(sample_rate) || sample_rate < 3000.0 || sample_rate > 384000.0 {
    raise NotSupported(
      "sample_rate must be in 3000..=384000 (got \{sample_rate})",
    )
  }
  if channels < 1 || channels > 32 {
    raise NotSupported("channels must be in 1..=32 (got \{channels})")
  }
  let big = 3.4028234663852886e38
  let params : Array[ParamState] = []
  let add_p = fn(def_v : Double) -> Int32 {
    let idx = params.length()
    params.push(ParamState::new(def_v, -big, big))
    idx
  }
  let listener_state : ListenerState = {
    pos_x: add_p(0.0),
    pos_y: add_p(0.0),
    pos_z: add_p(0.0),
    fwd_x: add_p(0.0),
    fwd_y: add_p(0.0),
    fwd_z: add_p(-1.0),
    up_x: add_p(0.0),
    up_y: add_p(1.0),
    up_z: add_p(0.0),
    lx_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    ly_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    lz_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    fx_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    fy_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    fz_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, -1.0),
    ux_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    uy_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 1.0),
    uz_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    listener_const: true,
    rendered_quantum: -1L,
  }
  let silent_channel = FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0)
  let silent_planar_cache = Array::makei(33, fn(_) { [] })
  let g : AudioGraph = {
    sample_rate,
    channels,
    ctx_state: Running,
    current_frame: 0L,
    quantum_seq: 0L,
    nodes: [],
    params,
    analyser_ids: [],
    delay_ids: [],
    ended_sources: [],
    prune_dst_nodes: [],
    prune_dst_params: [],
    mono_scratch: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    silent_channel,
    silent_planar_cache,
    listener_state,
  }
  ignore(
    g.alloc_node(
      Dest,
      channel_count=channels,
      channel_count_mode=Explicit,
      out_channels=channels,
    ),
  )
  g
}

///|
/// Sample rate of the graph in Hz.
pub fn AudioGraph::sample_rate(self : AudioGraph) -> Double {
  self.sample_rate
}

///|
/// Output channel count of the graph destination bus.
pub fn AudioGraph::channels(self : AudioGraph) -> Int32 {
  self.channels
}

///|
/// Current lifecycle state (`Suspended`, `Running`, `Closed`).
pub fn AudioGraph::state(self : AudioGraph) -> AudioContextState {
  self.ctx_state
}

///|
/// Transition from `Suspended` to `Running`.
pub fn AudioGraph::resume_ctx(self : AudioGraph) -> Unit raise AudioError {
  if self.ctx_state == Closed {
    raise InvalidState("cannot resume a Closed AudioGraph")
  }
  self.ctx_state = Running
}

///|
/// Transition from `Running` to `Suspended` (output becomes silence and clock pauses).
pub fn AudioGraph::suspend_ctx(self : AudioGraph) -> Unit raise AudioError {
  if self.ctx_state == Closed {
    raise InvalidState("cannot suspend a Closed AudioGraph")
  }
  self.ctx_state = Suspended
}

///|
/// Permanently close the graph.
pub fn AudioGraph::close(self : AudioGraph) -> Unit {
  self.ctx_state = Closed
}

///|
/// Total rendered sample frames since creation.
pub fn AudioGraph::current_frame(self : AudioGraph) -> Int64 {
  self.current_frame
}

///|
/// Current audio clock time in seconds (`current_frame / sample_rate`).
pub fn AudioGraph::current_time(self : AudioGraph) -> Double {
  self.current_frame.to_double() / self.sample_rate
}

///|
/// Return the destination sink node (`id = 0`).
pub fn AudioGraph::destination(self : AudioGraph) -> AudioDestinationNode {
  { backend: self, ctx_id: 0, id: 0, }
}

///|
/// Return the 3D spatial `AudioListener` belonging to this graph.
pub fn AudioGraph::listener(self : AudioGraph) -> AudioListener {
  AudioListener::make(self, 0)
}

///|
/// Allocate a new `AudioBuffer`.
pub fn AudioGraph::create_buffer(
  self : AudioGraph,
  number_of_channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> AudioBuffer raise AudioError {
  ignore(self)
  AudioBuffer::new(number_of_channels~, length~, sample_rate~)
}

///|
/// Construct a `PeriodicWave` for use with `OscillatorNode::set_periodic_wave`.
pub fn AudioGraph::create_periodic_wave(
  self : AudioGraph,
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization~ : Bool = false,
) -> PeriodicWave raise AudioError {
  ignore(self)
  PeriodicWave::new(real, imag, disable_normalization~)
}

///|
fn AudioGraph::alloc_param_id(
  self : AudioGraph,
  default_value : Double,
  min_value : Double,
  max_value : Double,
  rate~ : AutomationRate = ARate,
) -> Int32 {
  let id = self.params.length()
  self.params.push(ParamState::new(default_value, min_value, max_value, rate~))
  id
}

///|
fn AudioGraph::alloc_node(
  self : AudioGraph,
  kind : NodeKind,
  channel_count~ : Int32 = 2,
  channel_count_mode~ : ChannelCountMode = Max,
  channel_interpretation~ : ChannelInterpretation = Speakers,
  out_channels~ : Int32 = 2,
) -> Int32 {
  let id = self.nodes.length()
  self.nodes.push({
    kind,
    inputs: [],
    outputs: [],
    param_outputs: [],
    channel_count,
    channel_count_mode,
    channel_interpretation,
    mix_buf: [],
    out_buf: alloc_planar(out_channels),
    rendered_quantum: -1L,
    in_progress: false,
    silent_out: false,
    retired_queued: false,
    pruning: false,
    needs_input_compact: false,
  })
  id
}

///|
fn AudioGraph::queue_ended_source(
  self : AudioGraph,
  node_id : Int32,
  node : NodeRecord,
) -> Unit {
  if !node.retired_queued {
    node.retired_queued = true
    self.ended_sources.push(node_id)
  }
}

///|
fn AudioGraph::zero_planar(
  self : AudioGraph,
  ch : Int32,
) -> Array[FixedArray[Double]] {
  let n = if ch < 1 { 1 } else if ch > 32 { 32 } else { ch }
  let cached = self.silent_planar_cache[n]
  if cached.length() == n {
    return cached
  }
  let created = Array::makei(n, fn(_) { self.silent_channel })
  self.silent_planar_cache[n] = created
  created
}

///|
fn AudioGraph::eval_param_block(
  self : AudioGraph,
  param_id : Int32,
  out : FixedArray[Double],
) -> Unit {
  let st = self.params[param_id]
  let sr = self.sample_rate
  let frame0 = self.current_frame.to_double()
  let t0 = frame0 / sr
  if st.events.length() > 8 {
    st.compact_before(t0)
  }
  match st.rate {
    KRate => {
      let mut base = eval_intrinsic_at(st, t0)
      if st.inputs.length() > 0 {
        for edge in st.inputs {
          let src_planar = self.pull_node_output(edge.src_id, edge.src_output)
          let src_node = self.nodes[edge.src_id]
          if !(src_node.silent_out && !src_node.in_progress) {
            downmix_mono(src_planar, self.mono_scratch)
            base += self.mono_scratch[0]
          }
        }
      }
      let clamped = clamp_d(base, st.min_value, st.max_value)
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        out[i] = clamped
      }
      return
    }
    ARate => {
      let ev_len = st.events.length()
      let mut is_const = false
      let mut const_val = st.initial_value
      if ev_len == 0 {
        is_const = true
      } else {
        let t_end = (frame0 + (RENDER_QUANTUM_FRAMES - 1).to_double()) / sr
        let first_ev = st.events[0]
        let is_before_first = match first_ev {
          LinearRamp(_, _) | ExponentialRamp(_, _) => false
          _ => t_end < param_event_time(first_ev)
        }
        if is_before_first {
          is_const = true
        } else {
          let last_ev = st.events[ev_len - 1]
          let is_after_last = match last_ev {
            SetTarget(_, _, _) => false
            SetValue(_, et) => t0 >= et
            LinearRamp(_, et) => t0 >= et
            ExponentialRamp(_, et) => t0 >= et
            SetValueCurve(_, st_t, dur) => t0 >= st_t + dur
          }
          if is_after_last {
            is_const = true
            const_val = eval_intrinsic_at(st, t0)
          }
        }
      }
      if is_const && st.inputs.length() == 0 {
        let clamped = clamp_d(const_val, st.min_value, st.max_value)
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          out[i] = clamped
        }
        return
      }
      if is_const {
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          out[i] = const_val
        }
      } else {
        // Monotonic event cursor: O(E + 128) per quantum (O(1) per sample),
        // with a constant-gap fast path between scheduled events.
        eval_intrinsic_block(st, frame0, sr, out)
      }
      if st.inputs.length() > 0 {
        for edge in st.inputs {
          let src_planar = self.pull_node_output(edge.src_id, edge.src_output)
          let src_node = self.nodes[edge.src_id]
          if !(src_node.silent_out && !src_node.in_progress) {
            downmix_mono(src_planar, self.mono_scratch)
            for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
              out[i] += self.mono_scratch[i]
            }
          }
        }
      }
    }
  }
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    out[i] = clamp_d(out[i], st.min_value, st.max_value)
  }
}

///|
fn AudioGraph::pull_node_output(
  self : AudioGraph,
  node_id : Int32,
  output_idx : Int32,
) -> Array[FixedArray[Double]] {
  let pulled = self.pull_node(node_id)
  let node = self.nodes[node_id]
  if node.in_progress {
    return pulled
  }
  match node.kind {
    Splitter(st) =>
      if node.silent_out {
        self.zero_planar(1)
      } else if output_idx >= 0 && output_idx < st.out_ports.length() {
        st.out_ports[output_idx]
      } else {
        self.zero_planar(1)
      }
    _ =>
      if node.silent_out {
        self.zero_planar(node.out_buf.length())
      } else {
        node.out_buf
      }
  }
}

///|
fn AudioGraph::pull_node(
  self : AudioGraph,
  node_id : Int32,
) -> Array[FixedArray[Double]] {
  let node = self.nodes[node_id]
  if node.rendered_quantum == self.quantum_seq {
    return node.out_buf
  }
  if node.in_progress {
    match node.kind {
      Delay(st) => {
        if !st.in_cycle {
          st.in_cycle = true
          self.pre_read_delay(node, st)
        }
        return node.out_buf
      }
      _ => return self.zero_planar(node.out_buf.length())
    }
  }
  node.in_progress = true
  match node.kind {
    Osc(st) => self.process_osc(node_id, node, st)
    Constant(st) => self.process_constant_source(node_id, node, st)
    BufferSource(st) => self.process_buffer_source(node_id, node, st)
    MediaStreamSource(st) => self.process_media_stream_source(node, st)
    Merger(st) => self.process_merger(node, st)
    _ => {
      // Zero-allocation input mixing for single-input processing nodes
      let in_count = node.inputs.length()
      let mut mixed_silent = false
      let mixed : Array[FixedArray[Double]] = if in_count == 0 {
        mixed_silent = true
        let eff_ch = computed_channel_count(
          1,
          node.channel_count,
          node.channel_count_mode,
        )
        self.zero_planar(eff_ch)
      } else if in_count == 1 {
        let e0 = node.inputs[0]
        let buf = self.pull_node_output(e0.src_id, e0.src_output)
        let src_node = self.nodes[e0.src_id]
        let src_silent = if src_node.in_progress {
          match src_node.kind {
            Delay(_) => false
            _ => true
          }
        } else {
          src_node.silent_out
        }
        let max_in = if buf.length() > 1 { buf.length() } else { 1 }
        let eff_ch = computed_channel_count(
          max_in,
          node.channel_count,
          node.channel_count_mode,
        )
        if src_silent {
          mixed_silent = true
          self.zero_planar(eff_ch)
        } else if buf.length() == eff_ch {
          buf
        } else {
          if node.mix_buf.length() != eff_ch {
            node.mix_buf = alloc_planar(eff_ch)
          }
          clear_planar(node.mix_buf)
          mix_into(buf, node.mix_buf, node.channel_interpretation)
          node.mix_buf
        }
      } else {
        let mut max_in = 1
        let mut active_count = 0
        // Shared immutable sentinel: no per-quantum empty-array allocation.
        let mut active_buf = empty_planar
        for edge in node.inputs {
          let buf = self.pull_node_output(edge.src_id, edge.src_output)
          if buf.length() > max_in {
            max_in = buf.length()
          }
          let src_node = self.nodes[edge.src_id]
          let src_silent = if src_node.in_progress {
            match src_node.kind {
              Delay(_) => false
              _ => true
            }
          } else {
            src_node.silent_out
          }
          if !src_silent {
            active_count += 1
            active_buf = buf
          }
        }
        let eff_ch = computed_channel_count(
          max_in,
          node.channel_count,
          node.channel_count_mode,
        )
        if active_count == 0 {
          mixed_silent = true
          self.zero_planar(eff_ch)
        } else if active_count == 1 && active_buf.length() == eff_ch {
          active_buf
        } else {
          if node.mix_buf.length() != eff_ch {
            node.mix_buf = alloc_planar(eff_ch)
          }
          clear_planar(node.mix_buf)
          for edge in node.inputs {
            let src_node = self.nodes[edge.src_id]
            let src_silent = if src_node.in_progress {
              match src_node.kind {
                Delay(_) => false
                _ => true
              }
            } else {
              src_node.silent_out
            }
            if !src_silent {
              let buf = self.pull_node_output(edge.src_id, edge.src_output)
              mix_into(buf, node.mix_buf, node.channel_interpretation)
            }
          }
          node.mix_buf
        }
      }
      match node.kind {
        Dest => {
          node.out_buf = if mixed_silent {
            self.zero_planar(mixed.length())
          } else {
            mixed
          }
          node.silent_out = mixed_silent
        }
        Gain(st) => self.process_gain(node, st, mixed, mixed_silent)
        Biquad(st) => self.process_biquad(node, st, mixed, mixed_silent)
        Iir(st) => self.process_iir(node, st, mixed, mixed_silent)
        Delay(st) => self.process_delay(node, st, mixed, mixed_silent)
        WaveShaper(st) =>
          self.process_wave_shaper(node, st, mixed, mixed_silent)
        Convolver(st) => self.process_convolver(node, st, mixed, mixed_silent)
        StereoPanner(st) =>
          self.process_stereo_panner(node, st, mixed, mixed_silent)
        Panner3D(st) => self.process_panner_3d(node, st, mixed, mixed_silent)
        Compressor(st) => self.process_compressor(node, st, mixed, mixed_silent)
        Analyser(st) => self.process_analyser(node, st, mixed, mixed_silent)
        Splitter(st) => self.process_splitter(node, st, mixed, mixed_silent)
        _ => ()
      }
    }
  }
  node.in_progress = false
  node.rendered_quantum = self.quantum_seq
  node.out_buf
}

///|
fn AudioGraph::prune_ended_sources(self : AudioGraph) -> Unit {
  let ended_n = self.ended_sources.length()
  if ended_n == 0 {
    return
  }
  for i = 0; i < ended_n; i = i + 1 {
    let src_id = self.ended_sources[i]
    if src_id < 0 || src_id >= self.nodes.length() {
      continue
    }
    let src = self.nodes[src_id]
    src.pruning = true
    // Release the (possibly multi-MB) AudioBuffer held by an ended one-shot.
    if src.kind is BufferSource(bs) && bs.ended {
      bs.buffer = None
    }
    for edge in src.outputs {
      let dst = self.nodes[edge.dst_id]
      if !dst.needs_input_compact {
        dst.needs_input_compact = true
        self.prune_dst_nodes.push(edge.dst_id)
      }
    }
    src.outputs.clear()
    for pair in src.param_outputs {
      let p = self.params[pair.1]
      if !p.needs_input_compact {
        p.needs_input_compact = true
        self.prune_dst_params.push(pair.1)
      }
    }
    src.param_outputs.clear()
  }
  for i = 0; i < self.prune_dst_nodes.length(); i = i + 1 {
    let dst = self.nodes[self.prune_dst_nodes[i]]
    dst.needs_input_compact = false
    let inputs = dst.inputs
    let mut w = 0
    for j = 0; j < inputs.length(); j = j + 1 {
      let e = inputs[j]
      if !self.nodes[e.src_id].pruning {
        if w != j {
          inputs[w] = e
        }
        w += 1
      }
    }
    inputs.truncate(w)
  }
  self.prune_dst_nodes.clear()
  for i = 0; i < self.prune_dst_params.length(); i = i + 1 {
    let p = self.params[self.prune_dst_params[i]]
    p.needs_input_compact = false
    let p_inputs = p.inputs
    let mut w = 0
    for j = 0; j < p_inputs.length(); j = j + 1 {
      let e = p_inputs[j]
      if !self.nodes[e.src_id].pruning {
        if w != j {
          p_inputs[w] = e
        }
        w += 1
      }
    }
    p_inputs.truncate(w)
  }
  self.prune_dst_params.clear()
  for i = 0; i < ended_n; i = i + 1 {
    let src_id = self.ended_sources[i]
    if src_id >= 0 && src_id < self.nodes.length() {
      self.nodes[src_id].pruning = false
    }
  }
  self.ended_sources.clear()
}

///|
fn AudioGraph::step_quantum(self : AudioGraph) -> Array[FixedArray[Double]]? {
  if self.ctx_state != Running {
    return None
  }
  self.quantum_seq += 1L
  // Reset Delay cycle flags in O(num_delays)
  for did in self.delay_ids {
    match self.nodes[did].kind {
      Delay(st) => st.in_cycle = false
      _ => ()
    }
  }
  let dest_out = self.pull_node(0)
  // Also pull dangling AnalyserNodes so side-tap analysers stay updated
  for aid in self.analyser_ids {
    ignore(self.pull_node(aid))
  }
  self.prune_ended_sources()
  self.current_frame += RENDER_QUANTUM_FRAMES.to_int64()
  Some(dest_out)
}

///|
/// Render one 128-frame quantum as planar float32 channel arrays (`channels x 128`).
pub fn AudioGraph::render_quantum_planar(
  self : AudioGraph,
) -> Array[FixedArray[Float]] {
  let ch = self.channels
  match self.step_quantum() {
    None =>
      Array::makei(ch, _ => {
        FixedArray::make(RENDER_QUANTUM_FRAMES, Float::from_double(0.0))
      })
    Some(dest_out) =>
      Array::makei(ch, fn(c) {
        let src = if c < dest_out.length() { dest_out[c] } else { dest_out[0] }
        FixedArray::makei(RENDER_QUANTUM_FRAMES, fn(i) {
          Float::from_double(src[i])
        })
      })
  }
}

///|
/// Render one 128-frame quantum into an interleaved float32 destination buffer.
pub fn AudioGraph::render_quantum_interleaved_f32(
  self : AudioGraph,
  out : FixedArray[Float],
) -> Int32 raise AudioError {
  let ch = self.channels
  let needed = RENDER_QUANTUM_FRAMES * ch
  if out.length() < needed {
    raise RangeError("output buffer length \{out.length()} < needed \{needed}")
  }
  match self.step_quantum() {
    None => {
      let zero = Float::from_double(0.0)
      for idx = 0; idx < needed; idx = idx + 1 {
        out[idx] = zero
      }
    }
    Some(dest_out) => {
      let dlen = dest_out.length()
      for c = 0; c < ch; c = c + 1 {
        let src = if c < dlen { dest_out[c] } else { dest_out[0] }
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          out[i * ch + c] = Float::from_double(src[i])
        }
      }
    }
  }
  RENDER_QUANTUM_FRAMES
}

///|
/// Render `total_frames` offline into an interleaved float32 array.
pub fn AudioGraph::render_offline_interleaved(
  self : AudioGraph,
  total_frames : Int32,
) -> FixedArray[Float] raise AudioError {
  if total_frames < 1 {
    raise RangeError("total_frames must be >= 1")
  }
  let ch = self.channels
  let out = FixedArray::make(total_frames * ch, Float::from_double(0.0))
  let mut rendered = 0
  while rendered < total_frames {
    let rem = total_frames - rendered
    let take = if rem < RENDER_QUANTUM_FRAMES {
      rem
    } else {
      RENDER_QUANTUM_FRAMES
    }
    match self.step_quantum() {
      None => ()
      Some(dest_out) => {
        let dlen = dest_out.length()
        for c = 0; c < ch; c = c + 1 {
          let src = if c < dlen { dest_out[c] } else { dest_out[0] }
          for i = 0; i < take; i = i + 1 {
            out[(rendered + i) * ch + c] = Float::from_double(src[i])
          }
        }
      }
    }
    rendered += take
  }
  out
}

///|
/// Render `total_frames` offline into a multi-channel `AudioBuffer`.
pub fn AudioGraph::render_offline_buffer(
  self : AudioGraph,
  total_frames : Int32,
) -> AudioBuffer raise AudioError {
  if total_frames < 1 {
    raise RangeError("total_frames must be >= 1")
  }
  let ch = self.channels
  let buf = AudioBuffer::new(
    number_of_channels=ch,
    length=total_frames,
    sample_rate=self.sample_rate,
  )
  let mut rendered = 0
  while rendered < total_frames {
    let rem = total_frames - rendered
    let take = if rem < RENDER_QUANTUM_FRAMES {
      rem
    } else {
      RENDER_QUANTUM_FRAMES
    }
    match self.step_quantum() {
      None => ()
      Some(dest_out) => {
        let dlen = dest_out.length()
        for c = 0; c < ch; c = c + 1 {
          let dst = buf.channels[c]
          let src = if c < dlen { dest_out[c] } else { dest_out[0] }
          for i = 0; i < take; i = i + 1 {
            dst[rendered + i] = Float::from_double(src[i])
          }
        }
      }
    }
    rendered += take
  }
  buf
}

// ============================================================================
// Direct Typed Node Factory Helpers on AudioGraph
// ============================================================================

///|
/// Create a `GainNode` attached to this graph.
pub fn AudioGraph::create_gain(self : AudioGraph) -> GainNode {
  let id = AudioBackend::create_gain(self, 0)
  let big = 3.4028234663852886e38
  {
    backend: self,
    ctx_id: 0,
    id,
    gain_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "gain"),
      1.0,
      -big,
      big,
    ),
  }
}

///|
/// Create a `ConstantSourceNode` attached to this graph.
pub fn AudioGraph::create_constant_source(
  self : AudioGraph,
) -> ConstantSourceNode {
  let id = AudioBackend::create_constant_source(self, 0)
  let big = 3.4028234663852886e38
  {
    backend: self,
    ctx_id: 0,
    id,
    offset_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "offset"),
      1.0,
      -big,
      big,
    ),
  }
}

///|
/// Create an `OscillatorNode` attached to this graph.
pub fn AudioGraph::create_oscillator(self : AudioGraph) -> OscillatorNode {
  let id = AudioBackend::create_oscillator(self, 0)
  let nyq = self.sample_rate * 0.5
  {
    backend: self,
    ctx_id: 0,
    id,
    freq_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "frequency"),
      440.0,
      -nyq,
      nyq,
    ),
    detune_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "detune"),
      0.0,
      -153600.0,
      153600.0,
    ),
  }
}

///|
/// Create an `AudioBufferSourceNode` attached to this graph.
pub fn AudioGraph::create_buffer_source(
  self : AudioGraph,
) -> AudioBufferSourceNode {
  let id = AudioBackend::create_buffer_source(self, 0)
  let big = 3.4028234663852886e38
  {
    backend: self,
    ctx_id: 0,
    id,
    playback_rate_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "playbackRate"),
      1.0,
      -big,
      big,
    ),
    detune_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "detune"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Create a `BiquadFilterNode` attached to this graph.
pub fn AudioGraph::create_biquad_filter(self : AudioGraph) -> BiquadFilterNode {
  let id = AudioBackend::create_biquad_filter(self, 0)
  let nyq = self.sample_rate * 0.5
  let big = 3.4028234663852886e38
  {
    backend: self,
    ctx_id: 0,
    id,
    freq_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "frequency"),
      350.0,
      0.0,
      nyq,
    ),
    detune_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "detune"),
      0.0,
      -big,
      big,
    ),
    q_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "Q"),
      1.0,
      -big,
      big,
    ),
    gain_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "gain"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Create an `IIRFilterNode` attached to this graph.
pub fn AudioGraph::create_iir_filter(
  self : AudioGraph,
  feedforward : ArrayView[Double],
  feedback : ArrayView[Double],
) -> IIRFilterNode raise AudioError {
  let id = AudioBackend::create_iir_filter(self, 0, feedforward, feedback)
  { backend: self, ctx_id: 0, id, }
}

///|
/// Create a `DelayNode` attached to this graph.
pub fn AudioGraph::create_delay(
  self : AudioGraph,
  max_delay_time~ : Double = 1.0,
) -> DelayNode raise AudioError {
  let id = AudioBackend::create_delay(self, 0, max_delay_time)
  {
    backend: self,
    ctx_id: 0,
    id,
    delay_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "delayTime"),
      0.0,
      0.0,
      max_delay_time,
    ),
    max_delay_s: max_delay_time,
  }
}

///|
/// Create a `WaveShaperNode` attached to this graph.
pub fn AudioGraph::create_wave_shaper(self : AudioGraph) -> WaveShaperNode {
  let id = AudioBackend::create_wave_shaper(self, 0)
  { backend: self, ctx_id: 0, id, }
}

///|
/// Create a `ConvolverNode` attached to this graph.
pub fn AudioGraph::create_convolver(self : AudioGraph) -> ConvolverNode {
  let id = AudioBackend::create_convolver(self, 0)
  { backend: self, ctx_id: 0, id, }
}

///|
/// Create a `StereoPannerNode` attached to this graph.
pub fn AudioGraph::create_stereo_panner(self : AudioGraph) -> StereoPannerNode {
  let id = AudioBackend::create_stereo_panner(self, 0)
  {
    backend: self,
    ctx_id: 0,
    id,
    pan_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "pan"),
      0.0,
      -1.0,
      1.0,
    ),
  }
}

///|
/// Create a 3D `PannerNode` attached to this graph.
pub fn AudioGraph::create_panner(self : AudioGraph) -> PannerNode {
  let id = AudioBackend::create_panner(self, 0)
  let big = 3.4028234663852886e38
  {
    backend: self,
    ctx_id: 0,
    id,
    pos_x: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "positionX"),
      0.0,
      -big,
      big,
    ),
    pos_y: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "positionY"),
      0.0,
      -big,
      big,
    ),
    pos_z: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "positionZ"),
      0.0,
      -big,
      big,
    ),
    ori_x: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "orientationX"),
      1.0,
      -big,
      big,
    ),
    ori_y: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "orientationY"),
      0.0,
      -big,
      big,
    ),
    ori_z: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "orientationZ"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Create a `DynamicsCompressorNode` attached to this graph.
pub fn AudioGraph::create_dynamics_compressor(
  self : AudioGraph,
) -> DynamicsCompressorNode {
  let id = AudioBackend::create_dynamics_compressor(self, 0)
  {
    backend: self,
    ctx_id: 0,
    id,
    threshold_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "threshold"),
      -24.0,
      -100.0,
      0.0,
    ),
    knee_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "knee"),
      30.0,
      0.0,
      40.0,
    ),
    ratio_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "ratio"),
      12.0,
      1.0,
      20.0,
    ),
    attack_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "attack"),
      0.003,
      0.0,
      1.0,
    ),
    release_p: AudioParam::make(
      self,
      0,
      AudioBackend::node_param_id(self, 0, id, "release"),
      0.25,
      0.0,
      1.0,
    ),
  }
}

///|
/// Create an `AnalyserNode` attached to this graph.
pub fn AudioGraph::create_analyser(self : AudioGraph) -> AnalyserNode {
  let id = AudioBackend::create_analyser(self, 0)
  { backend: self, ctx_id: 0, id, }
}

///|
/// Create a `ChannelSplitterNode` (`number_of_outputs` 1..=32, default `6`).
pub fn AudioGraph::create_channel_splitter(
  self : AudioGraph,
  number_of_outputs~ : Int32 = 6,
) -> ChannelSplitterNode raise AudioError {
  let id = AudioBackend::create_channel_splitter(self, 0, number_of_outputs)
  { backend: self, ctx_id: 0, id, num_outputs: number_of_outputs, }
}

///|
/// Create a `ChannelMergerNode` (`number_of_inputs` 1..=32, default `6`).
pub fn AudioGraph::create_channel_merger(
  self : AudioGraph,
  number_of_inputs~ : Int32 = 6,
) -> ChannelMergerNode raise AudioError {
  let id = AudioBackend::create_channel_merger(self, 0, number_of_inputs)
  { backend: self, ctx_id: 0, id, num_inputs: number_of_inputs, }
}

///|
/// Create a `MediaStreamAudioSourceNode` pulling captured PCM from `stream`.
pub fn AudioGraph::create_media_stream_source(
  self : AudioGraph,
  stream : &AudioInputStreamHandle,
) -> MediaStreamAudioSourceNode raise AudioError {
  let id = AudioBackend::create_media_stream_source(self, 0, stream)
  let raw_sr = stream.sample_rate()
  let input_sample_rate = if is_finite_d(raw_sr) && raw_sr > 0.0 {
    raw_sr
  } else {
    self.sample_rate
  }
  let raw_ch = stream.channels()
  let input_channels = if raw_ch < 1 {
    1
  } else if raw_ch > 32 {
    32
  } else {
    raw_ch
  }
  { backend: self, ctx_id: 0, id, input_sample_rate, input_channels, }
}

///|
/// Connect source node `src` to destination node `dst`.
pub fn[S : AudioNode, D : AudioNode] AudioGraph::connect(
  self : AudioGraph,
  src : S,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  AudioBackend::connect_node(
    self,
    0,
    src.node_id(),
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Connect source node `src` to modulate `param`.
pub fn[S : AudioNode] AudioGraph::connect_param(
  self : AudioGraph,
  src : S,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  AudioBackend::connect_param(self, 0, src.node_id(), param.id, output)
}

///|
/// Disconnect all outgoing connections from `src`.
pub fn[S : AudioNode] AudioGraph::disconnect(
  self : AudioGraph,
  src : S,
) -> Unit {
  AudioBackend::disconnect_all(self, 0, src.node_id())
}

///|
/// Disconnect `src` from `dst`.
pub fn[S : AudioNode, D : AudioNode] AudioGraph::disconnect_from(
  self : AudioGraph,
  src : S,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  AudioBackend::disconnect_node(
    self,
    0,
    src.node_id(),
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect `src` from `param`.
pub fn[S : AudioNode] AudioGraph::disconnect_param(
  self : AudioGraph,
  src : S,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  AudioBackend::disconnect_param(self, 0, src.node_id(), param.id, output)
}

///|
/// Query a node's `channelCount`.
pub fn[N : AudioNode] AudioGraph::channel_count(
  self : AudioGraph,
  node : N,
) -> Int32 {
  AudioBackend::node_channel_count(self, 0, node.node_id())
}

///|
/// Set a node's `channelCount` (`1..=32`).
pub fn[N : AudioNode] AudioGraph::set_channel_count(
  self : AudioGraph,
  node : N,
  count : Int32,
) -> Unit raise AudioError {
  AudioBackend::node_set_channel_count(self, 0, node.node_id(), count)
}

///|
/// Query a node's `ChannelCountMode`.
pub fn[N : AudioNode] AudioGraph::channel_count_mode(
  self : AudioGraph,
  node : N,
) -> ChannelCountMode {
  AudioBackend::node_channel_count_mode(self, 0, node.node_id())
}

///|
/// Set a node's `ChannelCountMode`.
pub fn[N : AudioNode] AudioGraph::set_channel_count_mode(
  self : AudioGraph,
  node : N,
  mode : ChannelCountMode,
) -> Unit raise AudioError {
  AudioBackend::node_set_channel_count_mode(self, 0, node.node_id(), mode)
}

///|
/// Query a node's `ChannelInterpretation`.
pub fn[N : AudioNode] AudioGraph::channel_interpretation(
  self : AudioGraph,
  node : N,
) -> ChannelInterpretation {
  AudioBackend::node_channel_interpretation(self, 0, node.node_id())
}

///|
/// Set a node's `ChannelInterpretation`.
pub fn[N : AudioNode] AudioGraph::set_channel_interpretation(
  self : AudioGraph,
  node : N,
  interp : ChannelInterpretation,
) -> Unit raise AudioError {
  AudioBackend::node_set_channel_interpretation(self, 0, node.node_id(), interp)
}

// ============================================================================
// AudioBackend Implementation for AudioGraph
// ============================================================================

///|
pub impl AudioBackend for AudioGraph with fn backend_name(_self) {
  "software"
}

///|
pub impl AudioBackend for AudioGraph with fn create_live_context(
  _self,
  _sample_rate,
  _channels,
) {
  0
}

///|
pub impl AudioBackend for AudioGraph with fn create_offline_context(
  _self,
  _channels,
  _length,
  _sample_rate,
) {
  0
}

///|
pub impl AudioBackend for AudioGraph with fn destroy_context(self, _ctx_id) {
  self.close()
}

///|
pub impl AudioBackend for AudioGraph with fn context_sample_rate(self, _ctx_id) {
  self.sample_rate
}

///|
pub impl AudioBackend for AudioGraph with fn context_channels(self, _ctx_id) {
  self.channels
}

///|
pub impl AudioBackend for AudioGraph with fn context_state(self, _ctx_id) {
  self.ctx_state
}

///|
pub impl AudioBackend for AudioGraph with fn context_current_time(self, _ctx_id) {
  self.current_time()
}

///|
pub impl AudioBackend for AudioGraph with fn context_base_latency(self, _ctx_id) {
  RENDER_QUANTUM_FRAMES.to_double() / self.sample_rate
}

///|
pub impl AudioBackend for AudioGraph with fn context_output_latency(
  _self,
  _ctx_id,
) {
  0.0
}

///|
pub impl AudioBackend for AudioGraph with fn context_destination_id(
  _self,
  _ctx_id,
) {
  0
}

///|
pub impl AudioBackend for AudioGraph with fn context_pump(
  self,
  _ctx_id,
  max_quanta,
) {
  if self.ctx_state != Running {
    return 0
  }
  let mut frames = 0
  for _q = 0; _q < max_quanta; _q = _q + 1 {
    match self.step_quantum() {
      Some(_) => frames += RENDER_QUANTUM_FRAMES
      None => break
    }
  }
  frames
}

///|
pub impl AudioBackend for AudioGraph with fn context_pump_adaptive(
  self,
  ctx_id,
  max_quanta,
) {
  AudioBackend::context_pump(self, ctx_id, max_quanta)
}

///|
pub impl AudioBackend for AudioGraph with fn context_set_latency_hint(
  _self,
  _ctx_id,
  _hint,
) {
  ()
}

///|
pub impl AudioBackend for AudioGraph with fn context_decode_audio_data_sync(
  self,
  _ctx_id,
  data,
) {
  let decoded = decode_wav_bytes(data)
  decoded.conform_decoded(self.sample_rate)
}

///|
pub impl AudioBackend for AudioGraph with fn context_set_state_cb(
  self,
  _ctx_id,
  target,
  on_ok,
  on_err,
) {
  try {
    match target {
      Running => self.resume_ctx()
      Suspended => self.suspend_ctx()
      Closed => self.close()
    }
    on_ok()
  } catch {
    e => on_err(e)
  }
}

///|
pub impl AudioBackend for AudioGraph with fn context_start_rendering_cb(
  self,
  _ctx_id,
  on_ok,
  on_err,
) {
  try {
    let buf = self.render_offline_buffer(RENDER_QUANTUM_FRAMES)
    on_ok(buf)
  } catch {
    e => on_err(e)
  }
}

///|
pub impl AudioBackend for AudioGraph with fn context_decode_audio_data_cb(
  self,
  _ctx_id,
  data,
  on_ok,
  on_err,
) {
  try {
    let decoded = decode_wav_bytes(data)
    let resampled = decoded.conform_decoded(self.sample_rate)
    on_ok(resampled)
  } catch {
    e => on_err(e)
  }
}

///|
pub impl AudioBackend for AudioGraph with fn create_gain(self, _ctx_id) {
  let big = 3.4028234663852886e38
  let p = self.alloc_param_id(1.0, -big, big)
  self.alloc_node(
    Gain({
      gain_param: p,
      gain_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 1.0),
    }),
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_constant_source(
  self,
  _ctx_id,
) {
  let big = 3.4028234663852886e38
  let p = self.alloc_param_id(1.0, -big, big)
  self.alloc_node(
    Constant({
      offset_param: p,
      offset_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 1.0),
      started: false,
      start_frame: 0L,
      has_stop: false,
      stop_frame: 0L,
      ended: false,
    }),
    channel_count=1,
    channel_count_mode=Explicit,
    out_channels=1,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_oscillator(self, _ctx_id) {
  let nyq = self.sample_rate * 0.5
  let fp = self.alloc_param_id(440.0, -nyq, nyq)
  let dp = self.alloc_param_id(0.0, -153600.0, 153600.0)
  self.alloc_node(
    Osc({
      osc_type: Sine,
      freq_param: fp,
      detune_param: dp,
      freq_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 440.0),
      detune_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      phase: 0.0,
      started: false,
      start_frame: 0L,
      has_stop: false,
      stop_frame: 0L,
      ended: false,
      pw_table: [],
    }),
    channel_count=1,
    channel_count_mode=Explicit,
    out_channels=1,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_buffer_source(self, _ctx_id) {
  let big = 3.4028234663852886e38
  let rp = self.alloc_param_id(1.0, -big, big, rate=KRate)
  let dp = self.alloc_param_id(0.0, -big, big, rate=KRate)
  self.alloc_node(
    BufferSource({
      buffer: None,
      playback_rate_param: rp,
      detune_param: dp,
      rate_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 1.0),
      detune_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      loop_enabled: false,
      loop_start_s: 0.0,
      loop_end_s: 0.0,
      started: false,
      start_frame: 0L,
      has_stop: false,
      stop_frame: 0L,
      has_duration: false,
      duration_s: 0.0,
      elapsed_s: 0.0,
      read_pos: 0.0,
      offset_initialized: false,
      start_offset_s: 0.0,
      entered_loop: false,
      ended: false,
    }),
    out_channels=1,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_biquad_filter(self, _ctx_id) {
  let nyq = self.sample_rate * 0.5
  let big = 3.4028234663852886e38
  let fp = self.alloc_param_id(350.0, 0.0, nyq)
  let dp = self.alloc_param_id(0.0, -big, big)
  let qp = self.alloc_param_id(1.0, -big, big)
  let gp = self.alloc_param_id(0.0, -big, big)
  self.alloc_node(
    Biquad({
      filter_type: Lowpass,
      freq_param: fp,
      detune_param: dp,
      q_param: qp,
      gain_param: gp,
      freq_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 350.0),
      detune_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      q_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 1.0),
      gain_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      z1: FixedArray::make(2, 0.0),
      z2: FixedArray::make(2, 0.0),
      cached_valid: false,
      cached_type: Lowpass,
      cached_f: 0.0,
      cached_d: 0.0,
      cached_q: 0.0,
      cached_g: 0.0,
      cached_coeffs: { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0, },
      scratch: BiquadScratch::new(),
    }),
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_iir_filter(
  self,
  _ctx_id,
  feedforward,
  feedback,
) {
  let st = IirState::new(feedforward, feedback)
  self.alloc_node(Iir(st))
}

///|
pub impl AudioBackend for AudioGraph with fn create_delay(
  self,
  _ctx_id,
  max_delay_time,
) {
  if !is_finite_d(max_delay_time) ||
    max_delay_time <= 0.0 ||
    max_delay_time >= 180.0 {
    raise NotSupported(
      "max_delay_time must be in (0.0, 180.0) (got \{max_delay_time})",
    )
  }
  let dp = self.alloc_param_id(0.0, 0.0, max_delay_time)
  let max_samples = (max_delay_time * self.sample_rate).ceil().to_int() +
    RENDER_QUANTUM_FRAMES +
    4
  let ring = Array::makei(2, _ => FixedArray::make(max_samples, 0.0))
  let id = self.alloc_node(
    Delay({
      max_delay_time_s: max_delay_time,
      delay_param: dp,
      delay_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      ring_len: max_samples,
      ring,
      write_pos: 0,
      in_cycle: false,
      quiet_frames: max_samples,
    }),
  )
  self.delay_ids.push(id)
  id
}

///|
pub impl AudioBackend for AudioGraph with fn create_wave_shaper(self, _ctx_id) {
  self.alloc_node(
    WaveShaper({
      curve: None,
      oversample: None_,
      prev_sample: FixedArray::make(2, 0.0),
    }),
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_convolver(self, _ctx_id) {
  self.alloc_node(
    Convolver({
      buffer: None,
      normalize: true,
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
      quiet_quanta: CONVOLVER_QUIET_SATURATED,
    }),
    channel_count=2,
    channel_count_mode=ClampedMax,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_stereo_panner(self, _ctx_id) {
  let pp = self.alloc_param_id(0.0, -1.0, 1.0)
  self.alloc_node(
    StereoPanner({
      pan_param: pp,
      pan_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    }),
    channel_count=2,
    channel_count_mode=ClampedMax,
    out_channels=2,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_panner(self, _ctx_id) {
  let big = 3.4028234663852886e38
  let px = self.alloc_param_id(0.0, -big, big)
  let py = self.alloc_param_id(0.0, -big, big)
  let pz = self.alloc_param_id(0.0, -big, big)
  let ox = self.alloc_param_id(1.0, -big, big)
  let oy = self.alloc_param_id(0.0, -big, big)
  let oz = self.alloc_param_id(0.0, -big, big)
  self.alloc_node(
    Panner3D({
      pos_x: px,
      pos_y: py,
      pos_z: pz,
      ori_x: ox,
      ori_y: oy,
      ori_z: oz,
      panning_model: Equalpower,
      distance_model: Inverse,
      ref_distance: 1.0,
      max_distance: 10000.0,
      rolloff_factor: 1.0,
      cone_inner_angle: 360.0,
      cone_outer_angle: 360.0,
      cone_outer_gain: 0.0,
      px_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      py_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      pz_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      ox_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 1.0),
      oy_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      oz_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    }),
    channel_count=2,
    channel_count_mode=ClampedMax,
    out_channels=2,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_dynamics_compressor(
  self,
  _ctx_id,
) {
  let tp = self.alloc_param_id(-24.0, -100.0, 0.0, rate=KRate)
  let kp = self.alloc_param_id(30.0, 0.0, 40.0, rate=KRate)
  let rp = self.alloc_param_id(12.0, 1.0, 20.0, rate=KRate)
  let ap = self.alloc_param_id(0.003, 0.0, 1.0, rate=KRate)
  let relp = self.alloc_param_id(0.25, 0.0, 1.0, rate=KRate)
  self.alloc_node(
    Compressor({
      threshold_param: tp,
      knee_param: kp,
      ratio_param: rp,
      attack_param: ap,
      release_param: relp,
      threshold_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, -24.0),
      knee_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 30.0),
      ratio_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 12.0),
      attack_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.003),
      release_buf: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.25),
      env_db: -120.0,
      reduction_db: 0.0,
    }),
    channel_count=2,
    channel_count_mode=ClampedMax,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_analyser(self, _ctx_id) {
  let ring_len = 32768
  let fft_size = 2048
  let id = self.alloc_node(
    Analyser({
      fft_size,
      min_db: -100.0,
      max_db: -30.0,
      smoothing: 0.8,
      ring: FixedArray::make(ring_len, 0.0),
      ring_len,
      write_pos: 0,
      smoothed_mag: FixedArray::make(fft_size / 2, 0.0),
      last_fft_quantum: -1L,
      mono_tmp: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
      window: make_blackman_window(fft_size),
      fft_re: FixedArray::make(fft_size, 0.0),
      fft_im: FixedArray::make(fft_size, 0.0),
      silent_ring_frames: ring_len,
    }),
  )
  self.analyser_ids.push(id)
  id
}

///|
pub impl AudioBackend for AudioGraph with fn create_channel_splitter(
  self,
  _ctx_id,
  number_of_outputs,
) {
  if number_of_outputs < 1 || number_of_outputs > 32 {
    raise IndexSize(
      "ChannelSplitter number_of_outputs must be in 1..=32 (got \{number_of_outputs})",
    )
  }
  let out_ports = Array::makei(number_of_outputs, _ => alloc_planar(1))
  self.alloc_node(
    Splitter({ num_outputs: number_of_outputs, out_ports, }),
    channel_count=number_of_outputs,
    channel_count_mode=Explicit,
    channel_interpretation=Discrete,
    out_channels=1,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_channel_merger(
  self,
  _ctx_id,
  number_of_inputs,
) {
  if number_of_inputs < 1 || number_of_inputs > 32 {
    raise IndexSize(
      "ChannelMerger number_of_inputs must be in 1..=32 (got \{number_of_inputs})",
    )
  }
  self.alloc_node(
    Merger({
      num_inputs: number_of_inputs,
      mono_scratch: FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0),
    }),
    channel_count=1,
    channel_count_mode=Explicit,
    channel_interpretation=Speakers,
    out_channels=number_of_inputs,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn create_media_stream_source(
  self,
  _ctx_id,
  stream,
) {
  let in_ch = stream.channels()
  let ch = if in_ch < 1 { 1 } else if in_ch > 32 { 32 } else { in_ch }
  let raw_sr = stream.sample_rate()
  let in_sr = if is_finite_d(raw_sr) && raw_sr > 0.0 {
    raw_sr
  } else {
    self.sample_rate
  }
  self.alloc_node(
    MediaStreamSource({
      input: stream,
      in_sr,
      in_ch: ch,
      pull_scratch: FixedArray::make(256 * ch, Float::from_double(0.0)),
      ring: FixedArray::make(1024 * ch, Float::from_double(0.0)),
      ring_frames: 0,
      read_pos: 0.0,
      closed: false,
    }),
    channel_count=ch,
    channel_count_mode=Max,
    channel_interpretation=Speakers,
    out_channels=ch,
  )
}

///|
pub impl AudioBackend for AudioGraph with fn connect_node(
  self,
  _ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  if src_id < 0 ||
    src_id >= self.nodes.length() ||
    dst_id < 0 ||
    dst_id >= self.nodes.length() {
    return
  }
  let edge : NodeEdge = {
    src_id,
    src_output: output,
    dst_id,
    dst_input: input,
  }
  let dst = self.nodes[dst_id]
  let mut dup = false
  for e in dst.inputs {
    if e.src_id == src_id && e.src_output == output && e.dst_input == input {
      dup = true
      break
    }
  }
  if !dup {
    dst.inputs.push(edge)
  }
  let src = self.nodes[src_id]
  let mut sdup = false
  for e in src.outputs {
    if e.dst_id == dst_id && e.src_output == output && e.dst_input == input {
      sdup = true
      break
    }
  }
  if !sdup {
    src.outputs.push(edge)
  }
}

///|
pub impl AudioBackend for AudioGraph with fn connect_param(
  self,
  _ctx_id,
  src_id,
  param_id,
  output,
) {
  if src_id < 0 ||
    src_id >= self.nodes.length() ||
    param_id < 0 ||
    param_id >= self.params.length() {
    return
  }
  let p = self.params[param_id]
  let mut dup = false
  for e in p.inputs {
    if e.src_id == src_id && e.src_output == output {
      dup = true
      break
    }
  }
  if !dup {
    p.inputs.push({ src_id, src_output: output, })
  }
  let src = self.nodes[src_id]
  let mut sdup = false
  for pair in src.param_outputs {
    if pair.0 == output && pair.1 == param_id {
      sdup = true
      break
    }
  }
  if !sdup {
    src.param_outputs.push((output, param_id))
  }
}

///|
pub impl AudioBackend for AudioGraph with fn disconnect_all(
  self,
  _ctx_id,
  src_id,
) {
  if src_id < 0 || src_id >= self.nodes.length() {
    return
  }
  let src = self.nodes[src_id]
  for edge in src.outputs {
    let inputs = self.nodes[edge.dst_id].inputs
    let mut w = 0
    for i = 0; i < inputs.length(); i = i + 1 {
      let e = inputs[i]
      if e.src_id != src_id {
        if w != i {
          inputs[w] = e
        }
        w += 1
      }
    }
    inputs.truncate(w)
  }
  src.outputs.clear()
  for pair in src.param_outputs {
    let p_inputs = self.params[pair.1].inputs
    let mut w = 0
    for i = 0; i < p_inputs.length(); i = i + 1 {
      let e = p_inputs[i]
      if e.src_id != src_id {
        if w != i {
          p_inputs[w] = e
        }
        w += 1
      }
    }
    p_inputs.truncate(w)
  }
  src.param_outputs.clear()
}

///|
pub impl AudioBackend for AudioGraph with fn disconnect_output(
  self,
  _ctx_id,
  src_id,
  output,
) {
  if src_id < 0 || src_id >= self.nodes.length() {
    return
  }
  let src = self.nodes[src_id]
  let outputs = src.outputs
  let mut w_out = 0
  for i = 0; i < outputs.length(); i = i + 1 {
    let edge = outputs[i]
    if edge.src_output == output {
      let inputs = self.nodes[edge.dst_id].inputs
      let mut w_in = 0
      for j = 0; j < inputs.length(); j = j + 1 {
        let e = inputs[j]
        if !(e.src_id == src_id && e.src_output == output) {
          if w_in != j {
            inputs[w_in] = e
          }
          w_in += 1
        }
      }
      inputs.truncate(w_in)
    } else {
      if w_out != i {
        outputs[w_out] = edge
      }
      w_out += 1
    }
  }
  outputs.truncate(w_out)
}

///|
pub impl AudioBackend for AudioGraph with fn disconnect_node(
  self,
  _ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  if src_id < 0 ||
    src_id >= self.nodes.length() ||
    dst_id < 0 ||
    dst_id >= self.nodes.length() {
    return
  }
  let dst_inputs = self.nodes[dst_id].inputs
  let mut w_in = 0
  for i = 0; i < dst_inputs.length(); i = i + 1 {
    let e = dst_inputs[i]
    if !(e.src_id == src_id && e.src_output == output && e.dst_input == input) {
      if w_in != i {
        dst_inputs[w_in] = e
      }
      w_in += 1
    }
  }
  dst_inputs.truncate(w_in)
  let src_outputs = self.nodes[src_id].outputs
  let mut w_out = 0
  for i = 0; i < src_outputs.length(); i = i + 1 {
    let e = src_outputs[i]
    if !(e.dst_id == dst_id && e.src_output == output && e.dst_input == input) {
      if w_out != i {
        src_outputs[w_out] = e
      }
      w_out += 1
    }
  }
  src_outputs.truncate(w_out)
}

///|
pub impl AudioBackend for AudioGraph with fn disconnect_param(
  self,
  _ctx_id,
  src_id,
  param_id,
  output,
) {
  if src_id < 0 ||
    src_id >= self.nodes.length() ||
    param_id < 0 ||
    param_id >= self.params.length() {
    return
  }
  let p_inputs = self.params[param_id].inputs
  let mut w_in = 0
  for i = 0; i < p_inputs.length(); i = i + 1 {
    let e = p_inputs[i]
    if !(e.src_id == src_id && e.src_output == output) {
      if w_in != i {
        p_inputs[w_in] = e
      }
      w_in += 1
    }
  }
  p_inputs.truncate(w_in)
  let param_outputs = self.nodes[src_id].param_outputs
  let mut w_po = 0
  for i = 0; i < param_outputs.length(); i = i + 1 {
    let pair = param_outputs[i]
    if !(pair.0 == output && pair.1 == param_id) {
      if w_po != i {
        param_outputs[w_po] = pair
      }
      w_po += 1
    }
  }
  param_outputs.truncate(w_po)
}

///|
pub impl AudioBackend for AudioGraph with fn node_channel_count(
  self,
  _ctx_id,
  node_id,
) {
  if node_id >= 0 && node_id < self.nodes.length() {
    self.nodes[node_id].channel_count
  } else {
    0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn node_set_channel_count(
  self,
  _ctx_id,
  node_id,
  count,
) {
  if count < 1 || count > 32 {
    raise NotSupported("channel_count must be in 1..=32 (got \{count})")
  }
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  let node = self.nodes[node_id]
  match node.kind {
    Dest =>
      if count > self.channels {
        raise IndexSize(
          "AudioDestinationNode channel_count \{count} exceeds max_channel_count \{self.channels}",
        )
      }
    Splitter(st) =>
      if count != st.num_outputs {
        raise InvalidState(
          "ChannelSplitterNode channel_count is fixed to \{st.num_outputs}",
        )
      }
    Merger(_) =>
      if count != 1 {
        raise InvalidState("ChannelMergerNode channel_count is fixed to 1")
      }
    StereoPanner(_) | Panner3D(_) | Convolver(_) =>
      if count > 2 {
        raise NotSupported(
          "channel_count for StereoPanner/Panner/Convolver cannot exceed 2 (got \{count})",
        )
      }
    _ => ()
  }
  node.channel_count = count
}

///|
pub impl AudioBackend for AudioGraph with fn node_channel_count_mode(
  self,
  _ctx_id,
  node_id,
) {
  if node_id >= 0 && node_id < self.nodes.length() {
    self.nodes[node_id].channel_count_mode
  } else {
    Max
  }
}

///|
pub impl AudioBackend for AudioGraph with fn node_set_channel_count_mode(
  self,
  _ctx_id,
  node_id,
  mode,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  let node = self.nodes[node_id]
  match node.kind {
    Splitter(_) =>
      if mode != Explicit {
        raise InvalidState(
          "ChannelSplitterNode channel_count_mode is fixed to Explicit",
        )
      }
    Merger(_) =>
      if mode != Explicit {
        raise InvalidState(
          "ChannelMergerNode channel_count_mode is fixed to Explicit",
        )
      }
    StereoPanner(_) | Panner3D(_) | Convolver(_) =>
      if mode == Max {
        raise NotSupported(
          "StereoPanner/Panner/Convolver cannot use ChannelCountMode::Max",
        )
      }
    _ => ()
  }
  node.channel_count_mode = mode
}

///|
pub impl AudioBackend for AudioGraph with fn node_channel_interpretation(
  self,
  _ctx_id,
  node_id,
) {
  if node_id >= 0 && node_id < self.nodes.length() {
    self.nodes[node_id].channel_interpretation
  } else {
    Speakers
  }
}

///|
pub impl AudioBackend for AudioGraph with fn node_set_channel_interpretation(
  self,
  _ctx_id,
  node_id,
  interp,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  let node = self.nodes[node_id]
  match node.kind {
    Splitter(_) =>
      if interp != Discrete {
        raise InvalidState(
          "ChannelSplitterNode channel_interpretation is fixed to Discrete",
        )
      }
    _ => ()
  }
  node.channel_interpretation = interp
}

///|
pub impl AudioBackend for AudioGraph with fn node_param_id(
  self,
  _ctx_id,
  node_id,
  name,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return -1
  }
  match self.nodes[node_id].kind {
    Gain(st) => if name == "gain" { st.gain_param } else { -1 }
    Constant(st) => if name == "offset" { st.offset_param } else { -1 }
    Osc(st) =>
      match name {
        "frequency" => st.freq_param
        "detune" => st.detune_param
        _ => -1
      }
    BufferSource(st) =>
      match name {
        "playbackRate" => st.playback_rate_param
        "detune" => st.detune_param
        _ => -1
      }
    Biquad(st) =>
      match name {
        "frequency" => st.freq_param
        "detune" => st.detune_param
        "Q" | "q" => st.q_param
        "gain" => st.gain_param
        _ => -1
      }
    Delay(st) => if name == "delayTime" { st.delay_param } else { -1 }
    StereoPanner(st) => if name == "pan" { st.pan_param } else { -1 }
    Panner3D(st) =>
      match name {
        "positionX" => st.pos_x
        "positionY" => st.pos_y
        "positionZ" => st.pos_z
        "orientationX" => st.ori_x
        "orientationY" => st.ori_y
        "orientationZ" => st.ori_z
        _ => -1
      }
    Compressor(st) =>
      match name {
        "threshold" => st.threshold_param
        "knee" => st.knee_param
        "ratio" => st.ratio_param
        "attack" => st.attack_param
        "release" => st.release_param
        _ => -1
      }
    _ => -1
  }
}

///|
pub impl AudioBackend for AudioGraph with fn listener_param_id(
  self,
  _ctx_id,
  name,
) {
  let l = self.listener_state
  match name {
    "positionX" => l.pos_x
    "positionY" => l.pos_y
    "positionZ" => l.pos_z
    "forwardX" => l.fwd_x
    "forwardY" => l.fwd_y
    "forwardZ" => l.fwd_z
    "upX" => l.up_x
    "upY" => l.up_y
    "upZ" => l.up_z
    _ => -1
  }
}

///|
pub impl AudioBackend for AudioGraph with fn param_get_value(
  self,
  _ctx_id,
  param_id,
) {
  if param_id < 0 || param_id >= self.params.length() {
    return 0.0
  }
  let st = self.params[param_id]
  let raw = if st.events.length() == 0 {
    st.initial_value
  } else {
    eval_intrinsic_at(st, self.current_time())
  }
  clamp_d(raw, st.min_value, st.max_value)
}

///|
pub impl AudioBackend for AudioGraph with fn param_set_value(
  self,
  _ctx_id,
  param_id,
  value,
) {
  if param_id < 0 || param_id >= self.params.length() || !is_finite_d(value) {
    return
  }
  let st = self.params[param_id]
  st.initial_value = value
  if st.events.length() > 0 {
    insert_param_event(st.events, SetValue(value, self.current_time()))
  }
}

///|
pub impl AudioBackend for AudioGraph with fn param_get_automation_rate(
  self,
  _ctx_id,
  param_id,
) {
  if param_id < 0 || param_id >= self.params.length() {
    ARate
  } else {
    self.params[param_id].rate
  }
}

///|
pub impl AudioBackend for AudioGraph with fn param_set_automation_rate(
  self,
  _ctx_id,
  param_id,
  rate,
) {
  if param_id >= 0 && param_id < self.params.length() {
    self.params[param_id].rate = rate
  }
}

///|
pub impl AudioBackend for AudioGraph with fn param_set_value_at_time(
  self,
  _ctx_id,
  param_id,
  value,
  start_time,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_set_value_at_time(value, start_time)
}

///|
pub impl AudioBackend for AudioGraph with fn param_linear_ramp(
  self,
  _ctx_id,
  param_id,
  value,
  end_time,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_linear_ramp(value, end_time)
}

///|
pub impl AudioBackend for AudioGraph with fn param_exponential_ramp(
  self,
  _ctx_id,
  param_id,
  value,
  end_time,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_exponential_ramp(value, end_time)
}

///|
pub impl AudioBackend for AudioGraph with fn param_set_target(
  self,
  _ctx_id,
  param_id,
  target,
  start_time,
  time_constant,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_set_target(target, start_time, time_constant)
}

///|
pub impl AudioBackend for AudioGraph with fn param_set_value_curve(
  self,
  _ctx_id,
  param_id,
  values,
  start_time,
  duration,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_set_value_curve(values, start_time, duration)
}

///|
pub impl AudioBackend for AudioGraph with fn param_cancel_scheduled(
  self,
  _ctx_id,
  param_id,
  cancel_time,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_cancel(cancel_time)
}

///|
pub impl AudioBackend for AudioGraph with fn param_cancel_and_hold(
  self,
  _ctx_id,
  param_id,
  cancel_time,
) {
  if param_id < 0 || param_id >= self.params.length() {
    raise InvalidState("invalid AudioParam id")
  }
  self.params[param_id].schedule_cancel_and_hold(cancel_time)
}

///|
pub impl AudioBackend for AudioGraph with fn source_start(
  self,
  _ctx_id,
  node_id,
  when,
  offset,
  has_duration,
  duration,
) {
  if !is_finite_d(when) || when < 0.0 {
    raise RangeError("start(when) must be >= 0.0")
  }
  if !is_finite_d(offset) || offset < 0.0 {
    raise RangeError("start(offset) must be >= 0.0")
  }
  if has_duration && (!is_finite_d(duration) || duration < 0.0) {
    raise RangeError("start(duration) must be >= 0.0")
  }
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  let f = (when * self.sample_rate).round().to_int64()
  let start_f = if f < self.current_frame { self.current_frame } else { f }
  match self.nodes[node_id].kind {
    Osc(st) => {
      if st.started {
        raise InvalidState("OscillatorNode::start may only be called once")
      }
      st.started = true
      st.start_frame = start_f
    }
    Constant(st) => {
      if st.started {
        raise InvalidState("ConstantSourceNode::start may only be called once")
      }
      st.started = true
      st.start_frame = start_f
    }
    BufferSource(st) => {
      if st.started {
        raise InvalidState(
          "AudioBufferSourceNode::start may only be called once",
        )
      }
      st.started = true
      st.start_frame = start_f
      st.start_offset_s = offset
      st.has_duration = has_duration
      st.duration_s = duration
    }
    _ => raise InvalidState("node does not support start()")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn source_stop(
  self,
  _ctx_id,
  node_id,
  when,
) {
  if !is_finite_d(when) || when < 0.0 {
    raise RangeError("stop(when) must be >= 0.0")
  }
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  let f = (when * self.sample_rate).round().to_int64()
  let stop_f = if f < self.current_frame { self.current_frame } else { f }
  match self.nodes[node_id].kind {
    Osc(st) => {
      if !st.started {
        raise InvalidState(
          "cannot call stop() before start() on OscillatorNode",
        )
      }
      if !st.ended {
        st.has_stop = true
        st.stop_frame = stop_f
      }
    }
    Constant(st) => {
      if !st.started {
        raise InvalidState(
          "cannot call stop() before start() on ConstantSourceNode",
        )
      }
      if !st.ended {
        st.has_stop = true
        st.stop_frame = stop_f
      }
    }
    BufferSource(st) => {
      if !st.started {
        raise InvalidState(
          "cannot call stop() before start() on AudioBufferSourceNode",
        )
      }
      if !st.ended {
        st.has_stop = true
        st.stop_frame = stop_f
      }
    }
    _ => raise InvalidState("node does not support stop()")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn osc_get_type(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return Sine
  }
  match self.nodes[node_id].kind {
    Osc(st) => st.osc_type
    _ => Sine
  }
}

///|
pub impl AudioBackend for AudioGraph with fn osc_set_type(
  self,
  _ctx_id,
  node_id,
  osc_type,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Osc(st) => st.osc_type = osc_type
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn osc_set_periodic_wave(
  self,
  _ctx_id,
  node_id,
  wave,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Osc(st) => {
      st.pw_table = build_periodic_wave_table(
        wave.real[:],
        wave.imag[:],
        wave.disable_normalization,
      )
      st.osc_type = Custom
    }
    _ => raise InvalidState("node is not an OscillatorNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn node_set_buffer(
  self,
  _ctx_id,
  node_id,
  buffer,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => {
      if st.buffer is Some(_) && buffer is Some(_) {
        raise InvalidState(
          "AudioBufferSourceNode.buffer cannot be reassigned once set",
        )
      }
      st.buffer = buffer
    }
    Convolver(st) => {
      if buffer is Some(b) {
        let ch = b.number_of_channels()
        if ch != 1 && ch != 2 && ch != 4 {
          raise NotSupported(
            "ConvolverNode buffer must have 1, 2, or 4 channels (got \{ch})",
          )
        }
        if (b.sample_rate() - self.sample_rate).abs() > 1.0e-3 {
          raise NotSupported(
            "ConvolverNode buffer sample_rate (\{b.sample_rate()}) must match context sample_rate (\{self.sample_rate})",
          )
        }
      }
      st.set_ir(buffer)
    }
    _ => raise InvalidState("node does not accept an AudioBuffer")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn node_get_buffer(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return None
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.buffer
    Convolver(st) => st.buffer
    _ => None
  }
}

///|
pub impl AudioBackend for AudioGraph with fn buffer_source_get_loop(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return false
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.loop_enabled
    _ => false
  }
}

///|
pub impl AudioBackend for AudioGraph with fn buffer_source_set_loop(
  self,
  _ctx_id,
  node_id,
  enabled,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.loop_enabled = enabled
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn buffer_source_get_loop_start(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return 0.0
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.loop_start_s
    _ => 0.0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn buffer_source_set_loop_start(
  self,
  _ctx_id,
  node_id,
  sec,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.loop_start_s = sec
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn buffer_source_get_loop_end(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return 0.0
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.loop_end_s
    _ => 0.0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn buffer_source_set_loop_end(
  self,
  _ctx_id,
  node_id,
  sec,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    BufferSource(st) => st.loop_end_s = sec
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn biquad_get_type(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return Lowpass
  }
  match self.nodes[node_id].kind {
    Biquad(st) => st.filter_type
    _ => Lowpass
  }
}

///|
pub impl AudioBackend for AudioGraph with fn biquad_set_type(
  self,
  _ctx_id,
  node_id,
  ty,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Biquad(st) => st.filter_type = ty
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn filter_get_frequency_response(
  self,
  _ctx_id,
  node_id,
  freq_hz,
  mag_out,
  phase_out,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Biquad(st) =>
      eval_biquad_frequency_response(
        st,
        self.sample_rate,
        AudioBackend::param_get_value(self, 0, st.freq_param),
        AudioBackend::param_get_value(self, 0, st.detune_param),
        AudioBackend::param_get_value(self, 0, st.q_param),
        AudioBackend::param_get_value(self, 0, st.gain_param),
        freq_hz,
        mag_out,
        phase_out,
      )
    Iir(st) =>
      eval_iir_frequency_response(
        st,
        self.sample_rate,
        freq_hz,
        mag_out,
        phase_out,
      )
    _ => raise InvalidState("node does not support get_frequency_response")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn wave_shaper_set_curve(
  self,
  _ctx_id,
  node_id,
  curve,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    WaveShaper(st) =>
      match curve {
        None => st.curve = None
        Some(c) => {
          if c.length() < 2 {
            raise InvalidState("WaveShaper curve must have length >= 2")
          }
          st.curve = Some(
            FixedArray::makei(c.length(), fn(i) { c[i].to_double() }),
          )
        }
      }
    _ => raise InvalidState("node is not a WaveShaperNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn wave_shaper_get_oversample(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return None_
  }
  match self.nodes[node_id].kind {
    WaveShaper(st) => st.oversample
    _ => None_
  }
}

///|
pub impl AudioBackend for AudioGraph with fn wave_shaper_set_oversample(
  self,
  _ctx_id,
  node_id,
  mode,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    WaveShaper(st) => st.oversample = mode
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn convolver_get_normalize(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return true
  }
  match self.nodes[node_id].kind {
    Convolver(st) => st.normalize
    _ => true
  }
}

///|
pub impl AudioBackend for AudioGraph with fn convolver_set_normalize(
  self,
  _ctx_id,
  node_id,
  normalize,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Convolver(st) => {
      st.normalize = normalize
      if st.buffer is Some(b) {
        st.scale = compute_convolver_scale(b, normalize)
      }
    }
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn panner_get_panning_model(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return Equalpower
  }
  match self.nodes[node_id].kind {
    Panner3D(st) => st.panning_model
    _ => Equalpower
  }
}

///|
pub impl AudioBackend for AudioGraph with fn panner_set_panning_model(
  self,
  _ctx_id,
  node_id,
  model,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Panner3D(st) => st.panning_model = model
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn panner_get_distance_model(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return Inverse
  }
  match self.nodes[node_id].kind {
    Panner3D(st) => st.distance_model
    _ => Inverse
  }
}

///|
pub impl AudioBackend for AudioGraph with fn panner_set_distance_model(
  self,
  _ctx_id,
  node_id,
  model,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Panner3D(st) => st.distance_model = model
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn panner_get_scalar(
  self,
  _ctx_id,
  node_id,
  prop,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return 0.0
  }
  match self.nodes[node_id].kind {
    Panner3D(st) =>
      match prop {
        "refDistance" => st.ref_distance
        "maxDistance" => st.max_distance
        "rolloffFactor" => st.rolloff_factor
        "coneInnerAngle" => st.cone_inner_angle
        "coneOuterAngle" => st.cone_outer_angle
        "coneOuterGain" => st.cone_outer_gain
        _ => 0.0
      }
    _ => 0.0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn panner_set_scalar(
  self,
  _ctx_id,
  node_id,
  prop,
  value,
) {
  if !is_finite_d(value) {
    raise RangeError("PannerNode property \{prop} must be finite")
  }
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Panner3D(st) =>
      match prop {
        "refDistance" => {
          if value < 0.0 {
            raise RangeError("refDistance must be >= 0")
          }
          st.ref_distance = value
        }
        "maxDistance" => {
          if value <= 0.0 {
            raise RangeError("maxDistance must be > 0")
          }
          st.max_distance = value
        }
        "rolloffFactor" => {
          if value < 0.0 {
            raise RangeError("rolloffFactor must be >= 0")
          }
          st.rolloff_factor = value
        }
        "coneInnerAngle" => st.cone_inner_angle = value
        "coneOuterAngle" => st.cone_outer_angle = value
        "coneOuterGain" => {
          if value < 0.0 || value > 1.0 {
            raise RangeError("coneOuterGain must be in [0, 1]")
          }
          st.cone_outer_gain = value
        }
        _ => raise NotSupported("unknown PannerNode property \{prop}")
      }
    _ => raise InvalidState("node is not a PannerNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn compressor_reduction(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return 0.0
  }
  match self.nodes[node_id].kind {
    Compressor(st) => st.reduction_db
    _ => 0.0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_fft_size(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return 2048
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.fft_size
    _ => 2048
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_set_fft_size(
  self,
  _ctx_id,
  node_id,
  size,
) {
  if size < 32 || size > 32768 || (size & (size - 1)) != 0 {
    raise RangeError(
      "fft_size must be a power of 2 in 32..=32768 (got \{size})",
    )
  }
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Analyser(st) =>
      if st.fft_size != size {
        st.fft_size = size
        st.smoothed_mag = FixedArray::make(size / 2, 0.0)
        st.window = make_blackman_window(size)
        st.fft_re = FixedArray::make(size, 0.0)
        st.fft_im = FixedArray::make(size, 0.0)
        st.last_fft_quantum = -1L
      }
    _ => raise InvalidState("node is not an AnalyserNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_min_decibels(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return -100.0
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.min_db
    _ => -100.0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_set_min_decibels(
  self,
  _ctx_id,
  node_id,
  value,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Analyser(st) => {
      if !is_finite_d(value) || value >= st.max_db {
        raise RangeError("min_decibels must be < max_decibels")
      }
      st.min_db = value
    }
    _ => raise InvalidState("node is not an AnalyserNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_max_decibels(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return -30.0
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.max_db
    _ => -30.0
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_set_max_decibels(
  self,
  _ctx_id,
  node_id,
  value,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Analyser(st) => {
      if !is_finite_d(value) || value <= st.min_db {
        raise RangeError("max_decibels must be > min_decibels")
      }
      st.max_db = value
    }
    _ => raise InvalidState("node is not an AnalyserNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_smoothing(
  self,
  _ctx_id,
  node_id,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return 0.8
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.smoothing
    _ => 0.8
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_set_smoothing(
  self,
  _ctx_id,
  node_id,
  value,
) {
  if !is_finite_d(value) || value < 0.0 || value > 1.0 {
    raise RangeError("smoothing_time_constant must be in [0.0, 1.0]")
  }
  if node_id < 0 || node_id >= self.nodes.length() {
    raise InvalidState("invalid node id \{node_id}")
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.smoothing = value
    _ => raise InvalidState("node is not an AnalyserNode")
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_float_time(
  self,
  _ctx_id,
  node_id,
  out,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.copy_float_time(out)
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_byte_time(
  self,
  _ctx_id,
  node_id,
  out,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.copy_byte_time(out)
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_float_freq(
  self,
  _ctx_id,
  node_id,
  out,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.copy_float_freq(self.quantum_seq, out)
    _ => ()
  }
}

///|
pub impl AudioBackend for AudioGraph with fn analyser_get_byte_freq(
  self,
  _ctx_id,
  node_id,
  out,
) {
  if node_id < 0 || node_id >= self.nodes.length() {
    return
  }
  match self.nodes[node_id].kind {
    Analyser(st) => st.copy_byte_freq(self.quantum_seq, out)
    _ => ()
  }
}
