///|
/// - **Overlay**: higher-order
///
/// Flat integer-handle session registry (`AudioSessionRegistry`) and unified
/// `AudioHost` coordinator for driving multiple `AudioGraph` contexts and live
/// `&AudioOutputDriver` streams across embedded runtimes (e.g. Hermes / JS slots).

///|
priv struct RegistryCtxSlot {
  graph : AudioGraph
  offline_frames : Int32
  buffers : Map[Int32, AudioBuffer]
  mut next_buf_id : Int32
  mut pump_scratch : FixedArray[Float]
}

///|
/// Multi-context integer-ID session registry over pure-MoonBit `AudioGraph`.
pub struct AudioSessionRegistry {
  priv contexts : Map[Int32, RegistryCtxSlot]
  priv mut next_ctx_id : Int32
  priv mut last_err : String
}

///|
/// Create an empty `AudioSessionRegistry`.
pub fn AudioSessionRegistry::new() -> AudioSessionRegistry {
  { contexts: Map([]), next_ctx_id: 1, last_err: "", }
}

///|
let default_registry : AudioSessionRegistry = AudioSessionRegistry::new()

///|
/// Return the last error recorded by a registry operation (empty when ok).
pub fn AudioSessionRegistry::last_error(self : AudioSessionRegistry) -> String {
  self.last_err
}

///|
fn AudioSessionRegistry::fail(
  self : AudioSessionRegistry,
  msg : String,
) -> Unit {
  self.last_err = msg
}

///|
fn AudioSessionRegistry::ok(self : AudioSessionRegistry) -> Unit {
  self.last_err = ""
}

///|
fn AudioSessionRegistry::get_ctx(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> RegistryCtxSlot? {
  let found = self.contexts.get(ctx_id)
  if found is None {
    self.fail("Unknown audio context id \{ctx_id}")
  }
  found
}

///|
fn decode_f32_le_bytes(bytes : BytesView) -> FixedArray[Float] raise AudioError {
  if bytes.length() % 4 != 0 {
    raise RangeError("f32 byte length must be divisible by 4")
  }
  let n = bytes.length() / 4
  FixedArray::makei(n, fn(i) {
    let off = i * 4
    let bits = bytes[off].to_uint() |
      (bytes[off + 1].to_uint() << 8) |
      (bytes[off + 2].to_uint() << 16) |
      (bytes[off + 3].to_uint() << 24)
    Float::reinterpret_from_uint(bits)
  })
}

///|
/// `decode_f32_le_bytes(bytes).map(to_double)` in one pass / one allocation.
fn decode_f32_le_bytes_to_double(
  bytes : BytesView,
) -> FixedArray[Double] raise AudioError {
  if bytes.length() % 4 != 0 {
    raise RangeError("f32 byte length must be divisible by 4")
  }
  let n = bytes.length() / 4
  let out = FixedArray::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let off = i * 4
    let bits = bytes[off].to_uint() |
      (bytes[off + 1].to_uint() << 8) |
      (bytes[off + 2].to_uint() << 16) |
      (bytes[off + 3].to_uint() << 24)
    out[i] = Float::reinterpret_from_uint(bits).to_double()
  }
  out
}

///|
fn parse_osc_type_str(s : String) -> OscillatorType? {
  match s {
    "sine" => Some(Sine)
    "square" => Some(Square)
    "sawtooth" => Some(Sawtooth)
    "triangle" => Some(Triangle)
    "custom" => Some(Custom)
    _ => None
  }
}

///|
fn parse_biquad_type_str(s : String) -> BiquadFilterType? {
  match s {
    "lowpass" => Some(Lowpass)
    "highpass" => Some(Highpass)
    "bandpass" => Some(Bandpass)
    "lowshelf" => Some(Lowshelf)
    "highshelf" => Some(Highshelf)
    "peaking" => Some(Peaking)
    "notch" => Some(Notch)
    "allpass" => Some(Allpass)
    _ => None
  }
}

///|
/// Create a live (`offline_frames == 0`) or offline (`offline_frames > 0`) context.
pub fn AudioSessionRegistry::create_context(
  self : AudioSessionRegistry,
  sample_rate : Double,
  channels : Int32,
  offline_frames : Int32,
) -> Int32 {
  let sr = if sample_rate > 0.0 { sample_rate } else { 48000.0 }
  let ch = if channels > 0 { channels } else { 2 }
  try {
    let graph = AudioGraph::new(sample_rate=sr, channels=ch)
    if offline_frames > 0 {
      graph.suspend_ctx()
    }
    let id = self.next_ctx_id
    self.next_ctx_id += 1
    self.contexts.set(id, {
      graph,
      offline_frames,
      buffers: Map([]),
      next_buf_id: 1,
      pump_scratch: FixedArray::make(
        RENDER_QUANTUM_FRAMES * ch,
        Float::from_double(0.0),
      ),
    })
    self.ok()
    id
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Destroy a registered audio context.
pub fn AudioSessionRegistry::destroy_context(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> Int32 {
  match self.get_ctx(ctx_id) {
    None => -1
    Some(slot) => {
      slot.graph.close()
      self.contexts.remove(ctx_id)
      self.ok()
      0
    }
  }
}

///|
/// Close and clear all registered contexts.
pub fn AudioSessionRegistry::close_all(self : AudioSessionRegistry) -> Unit {
  self.contexts.each(fn(_k, slot) { slot.graph.close() })
  self.contexts.clear()
  self.ok()
}

///|
/// Set context state (`0` = Suspended, `1` = Running, `2` = Closed).
pub fn AudioSessionRegistry::set_state(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  state_code : Int32,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    match state_code {
      0 => slot.graph.suspend_ctx()
      1 => slot.graph.resume_ctx()
      2 => slot.graph.close()
      _ => raise RangeError("invalid AudioContext state code \{state_code}")
    }
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Query context state (`0` = Suspended, `1` = Running, `2` = Closed, `-1` = error).
pub fn AudioSessionRegistry::get_state(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> Int32 {
  match self.get_ctx(ctx_id) {
    None => -1
    Some(slot) => {
      self.ok()
      match slot.graph.state() {
        Suspended => 0
        Running => 1
        Closed => 2
      }
    }
  }
}

///|
/// Query current context playback time in seconds.
pub fn AudioSessionRegistry::get_current_time(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> Double {
  match self.get_ctx(ctx_id) {
    None => 0.0 / 0.0
    Some(slot) => {
      self.ok()
      slot.graph.current_time()
    }
  }
}

///|
/// Query context sample rate in Hz.
pub fn AudioSessionRegistry::get_sample_rate(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> Double {
  match self.get_ctx(ctx_id) {
    None => 0.0 / 0.0
    Some(slot) => {
      self.ok()
      slot.graph.sample_rate()
    }
  }
}

///|
/// Query context channel count.
pub fn AudioSessionRegistry::get_channels(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> Int32 {
  match self.get_ctx(ctx_id) {
    None => -1
    Some(slot) => {
      self.ok()
      slot.graph.channels()
    }
  }
}

///|
/// Return the destination node id (`0`) for `ctx_id`.
pub fn AudioSessionRegistry::destination_node_id(
  self : AudioSessionRegistry,
  ctx_id : Int32,
) -> Int32 {
  match self.get_ctx(ctx_id) {
    None => -1
    Some(_) => {
      self.ok()
      0
    }
  }
}

///|
/// Create a node by numeric kind code (`1=Gain, 2=Osc, 3=Biquad, 4=Delay, 5=StereoPanner,
/// 6=Compressor, 7=Analyser, 8=BufferSource, 9=ConstantSource, 10=Splitter, 11=Merger,
/// 12=WaveShaper, 13=Convolver, 14=Panner`).
pub fn AudioSessionRegistry::create_node(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  kind : Int32,
  param1 : Double,
  param2 : Double,
  str1 : String,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  let set_param = fn(nid : Int32, pname : String, v : Double) -> Unit {
    if !v.is_nan() {
      let pid = AudioBackend::node_param_id(slot.graph, 0, nid, pname)
      if pid >= 0 {
        AudioBackend::param_set_value(slot.graph, 0, pid, v)
      }
    }
  }
  try {
    let id = match kind {
      1 => {
        let nid = AudioBackend::create_gain(slot.graph, 0)
        set_param(nid, "gain", param1)
        nid
      }
      2 => {
        let nid = AudioBackend::create_oscillator(slot.graph, 0)
        if str1.length() > 0 {
          match parse_osc_type_str(str1) {
            Some(t) => AudioBackend::osc_set_type(slot.graph, 0, nid, t)
            None => raise NotSupported("Unknown oscillator type: \{str1}")
          }
        }
        set_param(nid, "frequency", param1)
        set_param(nid, "detune", param2)
        nid
      }
      3 => {
        let nid = AudioBackend::create_biquad_filter(slot.graph, 0)
        if str1.length() > 0 {
          match parse_biquad_type_str(str1) {
            Some(t) => AudioBackend::biquad_set_type(slot.graph, 0, nid, t)
            None => raise NotSupported("Unknown biquad filter type: \{str1}")
          }
        }
        set_param(nid, "frequency", param1)
        set_param(nid, "Q", param2)
        nid
      }
      4 => {
        let max_d = if !param1.is_nan() && param1 > 0.0 { param1 } else { 1.0 }
        let nid = AudioBackend::create_delay(slot.graph, 0, max_d)
        set_param(nid, "delayTime", param2)
        nid
      }
      5 => {
        let nid = AudioBackend::create_stereo_panner(slot.graph, 0)
        set_param(nid, "pan", param1)
        nid
      }
      6 => AudioBackend::create_dynamics_compressor(slot.graph, 0)
      7 => {
        let nid = AudioBackend::create_analyser(slot.graph, 0)
        if !param1.is_nan() && param1 > 0.0 {
          AudioBackend::analyser_set_fft_size(
            slot.graph,
            0,
            nid,
            param1.to_int(),
          )
        }
        nid
      }
      8 => AudioBackend::create_buffer_source(slot.graph, 0)
      9 => {
        let nid = AudioBackend::create_constant_source(slot.graph, 0)
        set_param(nid, "offset", param1)
        nid
      }
      10 => {
        let n = if !param1.is_nan() && param1 >= 1.0 {
          param1.to_int()
        } else {
          6
        }
        AudioBackend::create_channel_splitter(slot.graph, 0, n)
      }
      11 => {
        let n = if !param1.is_nan() && param1 >= 1.0 {
          param1.to_int()
        } else {
          6
        }
        AudioBackend::create_channel_merger(slot.graph, 0, n)
      }
      12 => AudioBackend::create_wave_shaper(slot.graph, 0)
      13 => AudioBackend::create_convolver(slot.graph, 0)
      14 => AudioBackend::create_panner(slot.graph, 0)
      _ => raise NotSupported("unknown audio node kind \{kind}")
    }
    self.ok()
    id
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Allocate an `AudioBuffer` inside `ctx_id` and return its buffer id.
pub fn AudioSessionRegistry::create_buffer(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    let buf = AudioBuffer::new(
      number_of_channels=channels,
      length~,
      sample_rate~,
    )
    let bid = slot.next_buf_id
    slot.next_buf_id += 1
    slot.buffers.set(bid, buf)
    self.ok()
    bid
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Write little-endian float32 samples into channel `channel` of buffer `buf_id`.
pub fn AudioSessionRegistry::set_buffer_channel_f32_le(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  buf_id : Int32,
  channel : Int32,
  data : BytesView,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  let buf = match slot.buffers.get(buf_id) {
    Some(b) => b
    None => {
      self.fail("Unknown buffer id \{buf_id}")
      return -1
    }
  }
  try {
    let f32s = decode_f32_le_bytes(data)
    buf.copy_to_channel(f32s[:], channel)
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Read little-endian float32 samples from channel `channel` of buffer `buf_id`.
pub fn AudioSessionRegistry::get_buffer_channel_f32_le(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  buf_id : Int32,
  channel : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  let buf = match slot.buffers.get(buf_id) {
    Some(b) => b
    None => {
      self.fail("Unknown buffer id \{buf_id}")
      return Bytes::make(0, b'\x00')
    }
  }
  try {
    let plane = buf.get_channel_data(channel)
    self.ok()
    encode_f32_le_bytes(plane)
  } catch {
    e => {
      self.fail("\{e}")
      Bytes::make(0, b'\x00')
    }
  }
}

///|
/// Query buffer channel count.
pub fn AudioSessionRegistry::get_buffer_channels(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  buf_id : Int32,
) -> Int32 {
  match self.get_ctx(ctx_id) {
    Some(slot) =>
      match slot.buffers.get(buf_id) {
        Some(b) => {
          self.ok()
          b.number_of_channels()
        }
        None => {
          self.fail("Unknown buffer id \{buf_id}")
          -1
        }
      }
    None => -1
  }
}

///|
/// Query buffer length in frames.
pub fn AudioSessionRegistry::get_buffer_length(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  buf_id : Int32,
) -> Int32 {
  match self.get_ctx(ctx_id) {
    Some(slot) =>
      match slot.buffers.get(buf_id) {
        Some(b) => {
          self.ok()
          b.length()
        }
        None => {
          self.fail("Unknown buffer id \{buf_id}")
          -1
        }
      }
    None => -1
  }
}

///|
/// Query buffer sample rate in Hz.
pub fn AudioSessionRegistry::get_buffer_sample_rate(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  buf_id : Int32,
) -> Double {
  match self.get_ctx(ctx_id) {
    Some(slot) =>
      match slot.buffers.get(buf_id) {
        Some(b) => {
          self.ok()
          b.sample_rate()
        }
        None => {
          self.fail("Unknown buffer id \{buf_id}")
          0.0 / 0.0
        }
      }
    None => 0.0 / 0.0
  }
}

///|
/// Bind buffer `buf_id` (`<= 0` clears) to `AudioBufferSourceNode` or `ConvolverNode`.
pub fn AudioSessionRegistry::bind_source_buffer(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  buf_id : Int32,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    if buf_id <= 0 {
      AudioBackend::node_set_buffer(slot.graph, 0, node_id, None)
    } else {
      match slot.buffers.get(buf_id) {
        Some(b) =>
          AudioBackend::node_set_buffer(slot.graph, 0, node_id, Some(b))
        None => raise RangeError("Unknown buffer id \{buf_id}")
      }
    }
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Register a pre-decoded `AudioBuffer` into `ctx_id` and return its buffer id.
pub fn AudioSessionRegistry::register_buffer(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  buf : AudioBuffer,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  let bid = slot.next_buf_id
  slot.next_buf_id += 1
  slot.buffers.set(bid, buf)
  self.ok()
  bid
}

///|
/// Create a `MediaStreamAudioSourceNode` in `ctx_id` pulling from `stream` and return its node id.
pub fn AudioSessionRegistry::create_media_stream_source_node(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  stream : &AudioInputStreamHandle,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    let nid = AudioBackend::create_media_stream_source(slot.graph, 0, stream)
    self.ok()
    nid
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Decode RIFF/WAVE bytes into a registered buffer and return its buffer id.
pub fn AudioSessionRegistry::decode_wav_to_buffer(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  wav_bytes : BytesView,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    let buf = decode_wav_bytes(wav_bytes)
    let bid = slot.next_buf_id
    slot.next_buf_id += 1
    slot.buffers.set(bid, buf)
    self.ok()
    bid
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Connect `(src_id, output_idx)` to `(dst_id, input_idx)`.
pub fn AudioSessionRegistry::connect_node(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  output_idx : Int32,
  input_idx : Int32,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  AudioBackend::connect_node(
    slot.graph,
    0,
    src_id,
    dst_id,
    output_idx,
    input_idx,
  )
  self.ok()
  0
}

///|
/// Connect `(src_id, output_idx)` to modulate `dst_id`'s named `AudioParam`.
pub fn AudioSessionRegistry::connect_param(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  param_name : String,
  output_idx : Int32,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  let pid = AudioBackend::node_param_id(slot.graph, 0, dst_id, param_name)
  if pid < 0 {
    self.fail("Unknown param \{param_name} on node \{dst_id}")
    return -1
  }
  AudioBackend::connect_param(slot.graph, 0, src_id, pid, output_idx)
  self.ok()
  0
}

///|
/// Disconnect `src_id` (`dst_id < 0` disconnects all outgoing connections).
pub fn AudioSessionRegistry::disconnect_node(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  output_idx : Int32,
  input_idx : Int32,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  if dst_id < 0 {
    AudioBackend::disconnect_all(slot.graph, 0, src_id)
  } else {
    AudioBackend::disconnect_node(
      slot.graph,
      0,
      src_id,
      dst_id,
      output_idx,
      input_idx,
    )
  }
  self.ok()
  0
}

///|
/// Disconnect `(src_id, output_idx)` from `dst_id`'s named `AudioParam`.
pub fn AudioSessionRegistry::disconnect_param(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  param_name : String,
  output_idx : Int32,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  let pid = AudioBackend::node_param_id(slot.graph, 0, dst_id, param_name)
  if pid < 0 {
    self.fail("Unknown param \{param_name} on node \{dst_id}")
    return -1
  }
  AudioBackend::disconnect_param(slot.graph, 0, src_id, pid, output_idx)
  self.ok()
  0
}

///|
/// Set a numeric node property (`fftSize`, `minDecibels`, `maxDecibels`, `smoothingTimeConstant`, `loop`, `loopStart`, `loopEnd`, `channelCount`, `normalize`, ...).
pub fn AudioSessionRegistry::set_node_prop_num(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
  val : Double,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    match prop {
      "fftSize" =>
        AudioBackend::analyser_set_fft_size(
          slot.graph,
          0,
          node_id,
          val.to_int(),
        )
      "minDecibels" =>
        AudioBackend::analyser_set_min_decibels(slot.graph, 0, node_id, val)
      "maxDecibels" =>
        AudioBackend::analyser_set_max_decibels(slot.graph, 0, node_id, val)
      "smoothingTimeConstant" =>
        AudioBackend::analyser_set_smoothing(slot.graph, 0, node_id, val)
      "loop" =>
        AudioBackend::buffer_source_set_loop(slot.graph, 0, node_id, val != 0.0)
      "loopStart" =>
        AudioBackend::buffer_source_set_loop_start(slot.graph, 0, node_id, val)
      "loopEnd" =>
        AudioBackend::buffer_source_set_loop_end(slot.graph, 0, node_id, val)
      "normalize" =>
        AudioBackend::convolver_set_normalize(
          slot.graph,
          0,
          node_id,
          val != 0.0,
        )
      "channelCount" =>
        AudioBackend::node_set_channel_count(
          slot.graph,
          0,
          node_id,
          val.to_int(),
        )
      _ => AudioBackend::panner_set_scalar(slot.graph, 0, node_id, prop, val)
    }
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Get a numeric node property.
pub fn AudioSessionRegistry::get_node_prop_num(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
) -> Double {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return 0.0 / 0.0
  }
  self.ok()
  match prop {
    "fftSize" =>
      AudioBackend::analyser_get_fft_size(slot.graph, 0, node_id).to_double()
    "frequencyBinCount" =>
      (AudioBackend::analyser_get_fft_size(slot.graph, 0, node_id) / 2).to_double()
    "minDecibels" =>
      AudioBackend::analyser_get_min_decibels(slot.graph, 0, node_id)
    "maxDecibels" =>
      AudioBackend::analyser_get_max_decibels(slot.graph, 0, node_id)
    "smoothingTimeConstant" =>
      AudioBackend::analyser_get_smoothing(slot.graph, 0, node_id)
    "reduction" => AudioBackend::compressor_reduction(slot.graph, 0, node_id)
    "loop" =>
      if AudioBackend::buffer_source_get_loop(slot.graph, 0, node_id) {
        1.0
      } else {
        0.0
      }
    "loopStart" =>
      AudioBackend::buffer_source_get_loop_start(slot.graph, 0, node_id)
    "loopEnd" =>
      AudioBackend::buffer_source_get_loop_end(slot.graph, 0, node_id)
    "normalize" =>
      if AudioBackend::convolver_get_normalize(slot.graph, 0, node_id) {
        1.0
      } else {
        0.0
      }
    "channelCount" =>
      AudioBackend::node_channel_count(slot.graph, 0, node_id).to_double()
    _ => AudioBackend::panner_get_scalar(slot.graph, 0, node_id, prop)
  }
}

///|
/// Set a string node property (`type`, `channelCountMode`, `channelInterpretation`, `oversample`, `panningModel`, `distanceModel`).
pub fn AudioSessionRegistry::set_node_prop_str(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
  val : String,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  if node_id < 0 || node_id >= slot.graph.nodes.length() {
    self.fail("invalid node id \{node_id}")
    return -1
  }
  match prop {
    "type" =>
      match slot.graph.nodes[node_id].kind {
        Osc(_) =>
          match parse_osc_type_str(val) {
            Some(t) => {
              AudioBackend::osc_set_type(slot.graph, 0, node_id, t)
              self.ok()
              0
            }
            None => {
              self.fail("Unknown oscillator type \{val}")
              -1
            }
          }
        Biquad(_) =>
          match parse_biquad_type_str(val) {
            Some(t) => {
              AudioBackend::biquad_set_type(slot.graph, 0, node_id, t)
              self.ok()
              0
            }
            None => {
              self.fail("Unknown biquad type \{val}")
              -1
            }
          }
        _ => {
          self.fail("Node does not support string property 'type'")
          -1
        }
      }
    "channelCountMode" => {
      let mode = match val {
        "max" => Max
        "clamped-max" => ClampedMax
        "explicit" => Explicit
        _ => {
          self.fail("Unknown channelCountMode \{val}")
          return -1
        }
      }
      try {
        AudioBackend::node_set_channel_count_mode(slot.graph, 0, node_id, mode)
        self.ok()
        0
      } catch {
        e => {
          self.fail("\{e}")
          -1
        }
      }
    }
    "channelInterpretation" => {
      let interp = match val {
        "speakers" => Speakers
        "discrete" => Discrete
        _ => {
          self.fail("Unknown channelInterpretation \{val}")
          return -1
        }
      }
      try {
        AudioBackend::node_set_channel_interpretation(
          slot.graph,
          0,
          node_id,
          interp,
        )
        self.ok()
        0
      } catch {
        e => {
          self.fail("\{e}")
          -1
        }
      }
    }
    "oversample" => {
      let mode = match val {
        "none" => None_
        "2x" => TwoX
        "4x" => FourX
        _ => {
          self.fail("Unknown oversample \{val}")
          return -1
        }
      }
      AudioBackend::wave_shaper_set_oversample(slot.graph, 0, node_id, mode)
      self.ok()
      0
    }
    "panningModel" => {
      let model = match val {
        "equalpower" => Equalpower
        "HRTF" => HRTF
        _ => {
          self.fail("Unknown panningModel \{val}")
          return -1
        }
      }
      AudioBackend::panner_set_panning_model(slot.graph, 0, node_id, model)
      self.ok()
      0
    }
    "distanceModel" => {
      let model = match val {
        "linear" => Linear
        "inverse" => Inverse
        "exponential" => Exponential
        _ => {
          self.fail("Unknown distanceModel \{val}")
          return -1
        }
      }
      AudioBackend::panner_set_distance_model(slot.graph, 0, node_id, model)
      self.ok()
      0
    }
    _ => {
      self.fail("Unsupported string property \{prop}")
      -1
    }
  }
}

///|
/// Get a string node property (`type`, `channelCountMode`, `channelInterpretation`, `oversample`, `panningModel`, `distanceModel`).
pub fn AudioSessionRegistry::get_node_prop_str(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
) -> String {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return ""
  }
  if node_id < 0 || node_id >= slot.graph.nodes.length() {
    self.fail("invalid node id \{node_id}")
    return ""
  }
  self.ok()
  match prop {
    "type" =>
      match slot.graph.nodes[node_id].kind {
        Osc(st) => "\{st.osc_type}"
        Biquad(st) => "\{st.filter_type}"
        _ => ""
      }
    "channelCountMode" =>
      "\{AudioBackend::node_channel_count_mode(slot.graph, 0, node_id)}"
    "channelInterpretation" =>
      "\{AudioBackend::node_channel_interpretation(slot.graph, 0, node_id)}"
    "oversample" =>
      "\{AudioBackend::wave_shaper_get_oversample(slot.graph, 0, node_id)}"
    "panningModel" =>
      "\{AudioBackend::panner_get_panning_model(slot.graph, 0, node_id)}"
    "distanceModel" =>
      "\{AudioBackend::panner_get_distance_model(slot.graph, 0, node_id)}"
    _ => ""
  }
}

///|
/// Set or clear a `WaveShaperNode` transfer curve encoded as little-endian float32 bytes (empty clears curve).
pub fn AudioSessionRegistry::set_wave_shaper_curve(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  curve_f32_le : BytesView,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    if curve_f32_le.length() == 0 {
      AudioBackend::wave_shaper_set_curve(slot.graph, 0, node_id, None)
    } else {
      let curve = decode_f32_le_bytes(curve_f32_le)
      AudioBackend::wave_shaper_set_curve(
        slot.graph,
        0,
        node_id,
        Some(curve[:]),
      )
    }
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Set `PeriodicWave` Fourier coefficients encoded as little-endian float32 byte arrays.
pub fn AudioSessionRegistry::set_periodic_wave_coeffs(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  real_f32_le : BytesView,
  imag_f32_le : BytesView,
  disable_normalization : Bool,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    let rf = decode_f32_le_bytes(real_f32_le)
    let imf = decode_f32_le_bytes(imag_f32_le)
    let rd = FixedArray::makei(rf.length(), fn(i) { rf[i].to_double() })
    let imd = FixedArray::makei(imf.length(), fn(i) { imf[i].to_double() })
    let wave = PeriodicWave::new(rd[:], imd[:], disable_normalization~)
    AudioBackend::osc_set_periodic_wave(slot.graph, 0, node_id, wave)
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Schedule an `AudioParam` automation operation (`0=set, 1=setValueAtTime, 2=linearRamp,
/// 3=exponentialRamp, 4=setTarget, 5=setValueCurve, 6=cancel, 7=cancelAndHold, 8=setAutomationRate`).
pub fn AudioSessionRegistry::param_schedule(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  param_name : String,
  op : Int32,
  val : Double,
  time_sec : Double,
  tc_or_dur : Double,
  curve_f32_le : BytesView,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  let pid = AudioBackend::node_param_id(slot.graph, 0, node_id, param_name)
  if pid < 0 {
    self.fail("Unknown param \{param_name} on node \{node_id}")
    return -1
  }
  try {
    match op {
      0 => AudioBackend::param_set_value(slot.graph, 0, pid, val)
      1 =>
        AudioBackend::param_set_value_at_time(slot.graph, 0, pid, val, time_sec)
      2 => AudioBackend::param_linear_ramp(slot.graph, 0, pid, val, time_sec)
      3 =>
        AudioBackend::param_exponential_ramp(slot.graph, 0, pid, val, time_sec)
      4 =>
        AudioBackend::param_set_target(
          slot.graph,
          0,
          pid,
          val,
          time_sec,
          tc_or_dur,
        )
      5 => {
        let cd = decode_f32_le_bytes_to_double(curve_f32_le)
        AudioBackend::param_set_value_curve(
          slot.graph,
          0,
          pid,
          cd[:],
          time_sec,
          tc_or_dur,
        )
      }
      6 => AudioBackend::param_cancel_scheduled(slot.graph, 0, pid, time_sec)
      7 => AudioBackend::param_cancel_and_hold(slot.graph, 0, pid, time_sec)
      8 =>
        AudioBackend::param_set_automation_rate(
          slot.graph,
          0,
          pid,
          if val != 0.0 {
            KRate
          } else {
            ARate
          },
        )
      _ => raise NotSupported("Unknown AudioParam op \{op}")
    }
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Read the current value of a named `AudioParam`.
pub fn AudioSessionRegistry::param_get_value(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  param_name : String,
) -> Double {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return 0.0 / 0.0
  }
  let pid = AudioBackend::node_param_id(slot.graph, 0, node_id, param_name)
  if pid < 0 {
    self.fail("Unknown param \{param_name} on node \{node_id}")
    return 0.0 / 0.0
  }
  self.ok()
  AudioBackend::param_get_value(slot.graph, 0, pid)
}

///|
/// Start a scheduled source node (`duration_sec < 0.0` means unset).
pub fn AudioSessionRegistry::start_node(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  when_sec : Double,
  offset_sec : Double,
  duration_sec : Double,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    AudioBackend::source_start(
      slot.graph,
      0,
      node_id,
      when_sec,
      offset_sec,
      duration_sec >= 0.0,
      if duration_sec >= 0.0 {
        duration_sec
      } else {
        0.0
      },
    )
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Stop a scheduled source node at `when_sec`.
pub fn AudioSessionRegistry::stop_node(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  when_sec : Double,
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return -1
  }
  try {
    AudioBackend::source_stop(slot.graph, 0, node_id, when_sec)
    self.ok()
    0
  } catch {
    e => {
      self.fail("\{e}")
      -1
    }
  }
}

///|
/// Read float32 time-domain samples from an `AnalyserNode` as little-endian bytes.
pub fn AudioSessionRegistry::analyser_get_float_time(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  let n = if len > 0 { len } else { 0 }
  let arr = FixedArray::make(n, Float::from_double(0.0))
  AudioBackend::analyser_get_float_time(slot.graph, 0, node_id, arr)
  self.ok()
  encode_f32_le_bytes(arr)
}

///|
/// Read byte time-domain samples from an `AnalyserNode`.
pub fn AudioSessionRegistry::analyser_get_byte_time(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  let n = if len > 0 { len } else { 0 }
  let arr = FixedArray::make(n, b'\x00')
  AudioBackend::analyser_get_byte_time(slot.graph, 0, node_id, arr)
  self.ok()
  Bytes::from_array(arr[:])
}

///|
/// Read float32 dB frequency-domain bins from an `AnalyserNode` as little-endian bytes.
pub fn AudioSessionRegistry::analyser_get_float_freq(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  let n = if len > 0 { len } else { 0 }
  let arr = FixedArray::make(n, Float::from_double(0.0))
  AudioBackend::analyser_get_float_freq(slot.graph, 0, node_id, arr)
  self.ok()
  encode_f32_le_bytes(arr)
}

///|
/// Read byte frequency-domain bins from an `AnalyserNode`.
pub fn AudioSessionRegistry::analyser_get_byte_freq(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  let n = if len > 0 { len } else { 0 }
  let arr = FixedArray::make(n, b'\x00')
  AudioBackend::analyser_get_byte_freq(slot.graph, 0, node_id, arr)
  self.ok()
  Bytes::from_array(arr[:])
}

///|
/// Evaluate `BiquadFilterNode` or `IIRFilterNode` frequency response (concatenated mag + phase f32 LE bytes).
pub fn AudioSessionRegistry::biquad_frequency_response(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  node_id : Int32,
  freq_f32_le : BytesView,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  try {
    let freqs = decode_f32_le_bytes(freq_f32_le)
    let n = freqs.length()
    let mag = FixedArray::make(n, Float::from_double(0.0))
    let phase = FixedArray::make(n, Float::from_double(0.0))
    AudioBackend::filter_get_frequency_response(
      slot.graph,
      0,
      node_id,
      freqs[:],
      mag,
      phase,
    )
    let combined = FixedArray::makei(n * 2, fn(i) {
      if i < n {
        mag[i]
      } else {
        phase[i - n]
      }
    })
    self.ok()
    encode_f32_le_bytes(combined)
  } catch {
    e => {
      self.fail("\{e}")
      Bytes::make(0, b'\x00')
    }
  }
}

///|
/// Render offline interleaved float32 little-endian bytes (`frames <= 0` uses context's `offline_frames`).
pub fn AudioSessionRegistry::render_offline_f32_le(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  frames : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  let total = if frames > 0 { frames } else { slot.offline_frames }
  try {
    if slot.graph.state() == Suspended {
      slot.graph.resume_ctx()
    }
    let interleaved = slot.graph.render_offline_interleaved(total)
    slot.graph.close()
    self.ok()
    encode_f32_le_bytes(interleaved)
  } catch {
    e => {
      self.fail("\{e}")
      Bytes::make(0, b'\x00')
    }
  }
}

///|
/// Pump one 128-frame render quantum directly into an interleaved float32 buffer (`dst`) with zero heap allocations.
/// Returns `128` on success or `0` if the context is missing, not running, or `dst` is too small.
pub fn AudioSessionRegistry::pump_quantum_f32(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  dst : FixedArray[Float],
) -> Int32 {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return 0
  }
  if slot.graph.state() != Running {
    return 0
  }
  try {
    let rendered = slot.graph.render_quantum_interleaved_f32(dst)
    self.ok()
    rendered
  } catch {
    e => {
      self.fail("\{e}")
      0
    }
  }
}

///|
/// Pump `frames` interleaved float32 little-endian bytes from a live context.
pub fn AudioSessionRegistry::pump_interleaved_f32_le(
  self : AudioSessionRegistry,
  ctx_id : Int32,
  frames : Int32,
) -> Bytes {
  let slot = match self.get_ctx(ctx_id) {
    Some(s) => s
    None => return Bytes::make(0, b'\x00')
  }
  if frames <= 0 {
    self.ok()
    return Bytes::make(0, b'\x00')
  }
  try {
    if frames == RENDER_QUANTUM_FRAMES {
      let needed = RENDER_QUANTUM_FRAMES * slot.graph.channels()
      if slot.pump_scratch.length() != needed {
        slot.pump_scratch = FixedArray::make(needed, Float::from_double(0.0))
      }
      ignore(slot.graph.render_quantum_interleaved_f32(slot.pump_scratch))
      self.ok()
      encode_f32_le_bytes(slot.pump_scratch)
    } else {
      let interleaved = slot.graph.render_offline_interleaved(frames)
      self.ok()
      encode_f32_le_bytes(interleaved)
    }
  } catch {
    e => {
      self.fail("\{e}")
      Bytes::make(0, b'\x00')
    }
  }
}

// ============================================================================
// Unified AudioHost Coordinator (Registry + Live AudioOutputDriver Streams)
// ============================================================================

///|
priv struct MuteableAudioInputStream {
  inner : &AudioInputStreamHandle
  mut muted : Bool
}

///|
fn MuteableAudioInputStream::close(self : MuteableAudioInputStream) -> Unit {
  self.inner.close()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn start(self) {
  self.inner.start()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn suspend(self) {
  self.inner.suspend()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn resume_(self) {
  self.inner.resume_()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn close(self) {
  self.inner.close()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn pull_f32_samples(
  self,
  out,
  max_frames,
) {
  let got = self.inner.pull_f32_samples(out, max_frames)
  if got > 0 && self.muted {
    let ch = self.inner.channels()
    let eff_ch = if ch < 1 { 1 } else { ch }
    let samples = got * eff_ch
    let n = if samples < out.length() { samples } else { out.length() }
    let zero = Float::from_double(0.0)
    for i = 0; i < n; i = i + 1 {
      out[i] = zero
    }
  }
  got
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn available_read_frames(
  self,
) {
  self.inner.available_read_frames()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn sample_rate(
  self,
) {
  self.inner.sample_rate()
}

///|
impl AudioInputStreamHandle for MuteableAudioInputStream with fn channels(self) {
  self.inner.channels()
}

///|
/// High-level multi-context audio host combining `AudioSessionRegistry` with a
/// platform `&AudioOutputDriver`, `&AudioCodecDriver`, and `&AudioInputDriver`.
pub struct AudioHost {
  priv registry : AudioSessionRegistry
  priv driver : &AudioOutputDriver
  priv codec : &AudioCodecDriver
  priv input_driver : &AudioInputDriver
  priv streams : Map[Int32, &AudioOutputStreamHandle]
  priv watermarks : Map[Int32, AdaptiveWatermark]
  priv input_streams : Map[Int32, MuteableAudioInputStream]
  priv mut next_input_id : Int32
  priv live_ctx_ids : Map[Int32, Bool]
  priv mut pump_buf : FixedArray[Float]
  priv pump_ids_scratch : Array[Int32]
}

///|
/// Create an `AudioHost` backed by `driver` (with optional `codec` and `input_driver`).
pub fn AudioHost::new(
  driver : &AudioOutputDriver,
  codec? : &AudioCodecDriver,
  input_driver? : &AudioInputDriver,
) -> AudioHost {
  AudioHost::new_with_registry(
    driver,
    AudioSessionRegistry::new(),
    codec?,
    input_driver?,
  )
}

///|
/// Create an `AudioHost` backed by `driver` and an existing `AudioSessionRegistry`.
pub fn AudioHost::new_with_registry(
  driver : &AudioOutputDriver,
  registry : AudioSessionRegistry,
  codec? : &AudioCodecDriver,
  input_driver? : &AudioInputDriver,
) -> AudioHost {
  let c : &AudioCodecDriver = match codec {
    Some(x) => x
    None => WavAudioCodecDriver::new()
  }
  let inp : &AudioInputDriver = match input_driver {
    Some(x) => x
    None => NullAudioInputDriver::new()
  }
  {
    registry,
    driver,
    codec: c,
    input_driver: inp,
    streams: Map([]),
    watermarks: Map([]),
    input_streams: Map([]),
    next_input_id: 1,
    live_ctx_ids: Map([]),
    pump_buf: FixedArray::make(
      RENDER_QUANTUM_FRAMES * 2,
      Float::from_double(0.0),
    ),
    pump_ids_scratch: [],
  }
}

///|
/// Return the underlying `AudioSessionRegistry`.
pub fn AudioHost::registry(self : AudioHost) -> AudioSessionRegistry {
  self.registry
}

///|
/// Return the last error recorded by the host registry.
pub fn AudioHost::last_error(self : AudioHost) -> String {
  self.registry.last_error()
}

///|
/// Return whether the injected `AudioOutputDriver` supports live streams.
pub fn AudioHost::is_native_output_supported(self : AudioHost) -> Bool {
  self.driver.is_supported()
}

///|
/// Return the backend name of the injected `AudioOutputDriver`.
pub fn AudioHost::backend_name(self : AudioHost) -> String {
  self.driver.backend_name()
}

///|
/// Return the backend name of the injected `AudioCodecDriver`.
pub fn AudioHost::codec_backend_name(self : AudioHost) -> String {
  self.codec.codec_backend_name()
}

///|
/// Return whether the injected `AudioInputDriver` supports microphone capture.
pub fn AudioHost::is_input_supported(self : AudioHost) -> Bool {
  self.input_driver.is_input_supported()
}

///|
/// Return the backend name of the injected `AudioInputDriver`.
pub fn AudioHost::input_backend_name(self : AudioHost) -> String {
  self.input_driver.input_backend_name()
}

///|
/// Return the count of currently open live output streams.
pub fn AudioHost::active_stream_count(self : AudioHost) -> Int32 {
  self.streams.length()
}

///|
/// Create a live or offline context and open a hardware stream when `offline_frames == 0`.
pub fn AudioHost::create_context(
  self : AudioHost,
  sample_rate : Double,
  channels : Int32,
  offline_frames : Int32,
) -> Int32 {
  let id = self.registry.create_context(sample_rate, channels, offline_frames)
  if id < 0 {
    return id
  }
  if offline_frames <= 0 {
    self.live_ctx_ids.set(id, true)
    let sr = self.registry.get_sample_rate(id)
    let ch = self.registry.get_channels(id)
    self.watermarks.set(id, AdaptiveWatermark::new(sr, 0.040))
    if self.driver.is_supported() {
      try {
        let stream = self.driver.open_stream(sr, ch, 256)
        stream.start()
        self.streams.set(id, stream)
      } catch {
        _ => ()
      }
    }
  }
  id
}

///|
/// Configure the target adaptive latency watermark (seconds, clamped `0.010..=0.500`) for `ctx_id`.
pub fn AudioHost::set_target_latency_seconds(
  self : AudioHost,
  ctx_id : Int32,
  seconds : Double,
) -> Int32 {
  let sr = self.registry.get_sample_rate(ctx_id)
  if !is_finite_d(sr) || sr <= 0.0 {
    return -1
  }
  match self.watermarks.get(ctx_id) {
    Some(wm) => wm.set_target_seconds(sr, seconds)
    None => self.watermarks.set(ctx_id, AdaptiveWatermark::new(sr, seconds))
  }
  0
}

///|
/// Destroy a context and close its live output stream if present.
pub fn AudioHost::destroy_context(self : AudioHost, ctx_id : Int32) -> Int32 {
  if self.streams.get(ctx_id) is Some(s) {
    s.close()
    self.streams.remove(ctx_id)
  }
  self.watermarks.remove(ctx_id)
  self.live_ctx_ids.remove(ctx_id)
  self.registry.destroy_context(ctx_id)
}

///|
/// Transition context state and mirror it onto the active output stream.
pub fn AudioHost::set_state(
  self : AudioHost,
  ctx_id : Int32,
  state_code : Int32,
) -> Int32 {
  let rc = self.registry.set_state(ctx_id, state_code)
  if rc < 0 {
    return rc
  }
  if self.watermarks.get(ctx_id) is Some(wm) {
    match state_code {
      0 | 1 => wm.reset()
      _ => ()
    }
  }
  if self.streams.get(ctx_id) is Some(s) {
    match state_code {
      0 => s.suspend() catch { _ => () }
      1 => s.resume_() catch { _ => () }
      2 => {
        s.close()
        self.streams.remove(ctx_id)
      }
      _ => ()
    }
  }
  if state_code == 2 {
    self.watermarks.remove(ctx_id)
    self.live_ctx_ids.remove(ctx_id)
  }
  0
}

///|
/// Query context state code.
pub fn AudioHost::get_state(self : AudioHost, ctx_id : Int32) -> Int32 {
  self.registry.get_state(ctx_id)
}

///|
/// Query current context time in seconds (preferring hardware stream clock when live).
pub fn AudioHost::get_current_time(self : AudioHost, ctx_id : Int32) -> Double {
  if self.streams.get(ctx_id) is Some(s) {
    let hw = s.current_time_seconds()
    if is_finite_d(hw) && hw > 0.0 {
      return hw
    }
  }
  self.registry.get_current_time(ctx_id)
}

///|
/// Query W3C `AudioContext.baseLatency` in seconds (`RENDER_QUANTUM_FRAMES / sample_rate`).
pub fn AudioHost::get_base_latency(self : AudioHost, ctx_id : Int32) -> Double {
  let sr = self.registry.get_sample_rate(ctx_id)
  if !is_finite_d(sr) || sr <= 0.0 {
    return 0.0
  }
  RENDER_QUANTUM_FRAMES.to_double() / sr
}

///|
/// Query W3C `AudioContext.outputLatency` in seconds from the active hardware stream
/// (falling back to the clamped adaptive watermark target when live, or `0.0` when offline/closed).
pub fn AudioHost::get_output_latency(
  self : AudioHost,
  ctx_id : Int32,
) -> Double {
  if self.streams.get(ctx_id) is Some(s) {
    let hw = s.output_latency_seconds()
    if is_finite_d(hw) && hw > 0.0 {
      return hw
    }
  }
  let sr = self.registry.get_sample_rate(ctx_id)
  if !is_finite_d(sr) || sr <= 0.0 {
    return 0.0
  }
  match self.watermarks.get(ctx_id) {
    Some(wm) => wm.base_target_frames.to_double() / sr
    None => 0.0
  }
}

///|
/// Query context sample rate in Hz.
pub fn AudioHost::get_sample_rate(self : AudioHost, ctx_id : Int32) -> Double {
  self.registry.get_sample_rate(ctx_id)
}

///|
/// Query context channel count.
pub fn AudioHost::get_channels(self : AudioHost, ctx_id : Int32) -> Int32 {
  self.registry.get_channels(ctx_id)
}

///|
/// Return destination node id.
pub fn AudioHost::destination_node_id(
  self : AudioHost,
  ctx_id : Int32,
) -> Int32 {
  self.registry.destination_node_id(ctx_id)
}

///|
/// Create a node inside `ctx_id` (`kind=15` dispatches to `create_media_stream_source_node` with `param1=input_id`).
pub fn AudioHost::create_node(
  self : AudioHost,
  ctx_id : Int32,
  kind : Int32,
  param1 : Double,
  param2 : Double,
  str1 : String,
) -> Int32 {
  if kind == 15 {
    return self.create_media_stream_source_node(ctx_id, param1.to_int())
  }
  self.registry.create_node(ctx_id, kind, param1, param2, str1)
}

///|
/// Create a buffer inside `ctx_id`.
pub fn AudioHost::create_buffer(
  self : AudioHost,
  ctx_id : Int32,
  channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> Int32 {
  self.registry.create_buffer(ctx_id, channels, length, sample_rate)
}

///|
/// Write buffer channel float32 little-endian bytes.
pub fn AudioHost::set_buffer_channel_f32_le(
  self : AudioHost,
  ctx_id : Int32,
  buf_id : Int32,
  channel : Int32,
  data : BytesView,
) -> Int32 {
  self.registry.set_buffer_channel_f32_le(ctx_id, buf_id, channel, data)
}

///|
/// Read buffer channel float32 little-endian bytes.
pub fn AudioHost::get_buffer_channel_f32_le(
  self : AudioHost,
  ctx_id : Int32,
  buf_id : Int32,
  channel : Int32,
) -> Bytes {
  self.registry.get_buffer_channel_f32_le(ctx_id, buf_id, channel)
}

///|
/// Query buffer channel count.
pub fn AudioHost::get_buffer_channels(
  self : AudioHost,
  ctx_id : Int32,
  buf_id : Int32,
) -> Int32 {
  self.registry.get_buffer_channels(ctx_id, buf_id)
}

///|
/// Query buffer length in frames.
pub fn AudioHost::get_buffer_length(
  self : AudioHost,
  ctx_id : Int32,
  buf_id : Int32,
) -> Int32 {
  self.registry.get_buffer_length(ctx_id, buf_id)
}

///|
/// Query buffer sample rate.
pub fn AudioHost::get_buffer_sample_rate(
  self : AudioHost,
  ctx_id : Int32,
  buf_id : Int32,
) -> Double {
  self.registry.get_buffer_sample_rate(ctx_id, buf_id)
}

///|
/// Bind a buffer to a source or convolver node.
pub fn AudioHost::bind_source_buffer(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  buf_id : Int32,
) -> Int32 {
  self.registry.bind_source_buffer(ctx_id, node_id, buf_id)
}

///|
/// Decode WAV bytes into a context buffer.
pub fn AudioHost::decode_wav_to_buffer(
  self : AudioHost,
  ctx_id : Int32,
  wav_bytes : BytesView,
) -> Int32 {
  self.decode_audio_to_buffer(ctx_id, wav_bytes)
}

///|
/// Decode encoded audio bytes (WAV, MP3, AAC, M4A, FLAC, OGG, Opus via platform codec driver)
/// resampled to `ctx_id`'s sample rate and return its registered buffer id.
pub fn AudioHost::decode_audio_to_buffer(
  self : AudioHost,
  ctx_id : Int32,
  audio_bytes : BytesView,
) -> Int32 {
  let target_sr = self.registry.get_sample_rate(ctx_id)
  if !is_finite_d(target_sr) || target_sr <= 0.0 {
    self.registry.fail("unknown audio context \{ctx_id}")
    return -1
  }
  try {
    let decoded = self.codec.decode_audio_bytes(audio_bytes)
    let resampled = decoded.conform_decoded(target_sr)
    self.registry.register_buffer(ctx_id, resampled)
  } catch {
    e => {
      self.registry.fail("\{e}")
      -1
    }
  }
}

///|
/// Open a microphone / audio capture stream via the injected `AudioInputDriver` and return its input stream id.
pub fn AudioHost::open_input_stream(
  self : AudioHost,
  sample_rate : Double,
  channels : Int32,
) -> Int32 {
  try {
    let stream = self.input_driver.open_input_stream(sample_rate, channels, 256)
    stream.start()
    let id = self.next_input_id
    self.next_input_id += 1
    self.input_streams.set(id, { inner: stream, muted: false, })
    self.registry.ok()
    id
  } catch {
    e => {
      self.registry.fail("\{e}")
      -1
    }
  }
}

///|
/// Mute or unmute a previously opened audio capture stream (`MediaStreamTrack.enabled`).
pub fn AudioHost::set_input_stream_muted(
  self : AudioHost,
  input_id : Int32,
  muted : Bool,
) -> Int32 {
  match self.input_streams.get(input_id) {
    Some(s) => {
      s.muted = muted
      self.registry.ok()
      0
    }
    None => {
      self.registry.fail("unknown audio input stream \{input_id}")
      -1
    }
  }
}

///|
/// Query whether an open audio capture stream is currently muted.
pub fn AudioHost::is_input_stream_muted(
  self : AudioHost,
  input_id : Int32,
) -> Bool {
  match self.input_streams.get(input_id) {
    Some(s) => s.muted
    None => false
  }
}

///|
/// Close and release a previously opened audio capture stream.
pub fn AudioHost::close_input_stream(
  self : AudioHost,
  input_id : Int32,
) -> Int32 {
  match self.input_streams.get(input_id) {
    Some(s) => {
      s.close()
      self.input_streams.remove(input_id)
      self.registry.ok()
      0
    }
    None => -1
  }
}

///|
/// Create a `MediaStreamAudioSourceNode` in `ctx_id` pulling from `input_id`.
pub fn AudioHost::create_media_stream_source_node(
  self : AudioHost,
  ctx_id : Int32,
  input_id : Int32,
) -> Int32 {
  match self.input_streams.get(input_id) {
    Some(stream) =>
      self.registry.create_media_stream_source_node(ctx_id, stream)
    None => {
      self.registry.fail("unknown audio input stream \{input_id}")
      -1
    }
  }
}

///|
/// Set or clear a `WaveShaperNode` transfer curve encoded as little-endian float32 bytes.
pub fn AudioHost::set_wave_shaper_curve(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  curve_f32_le : BytesView,
) -> Int32 {
  self.registry.set_wave_shaper_curve(ctx_id, node_id, curve_f32_le)
}

///|
/// Connect two nodes.
pub fn AudioHost::connect_node(
  self : AudioHost,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  output_idx : Int32,
  input_idx : Int32,
) -> Int32 {
  self.registry.connect_node(ctx_id, src_id, dst_id, output_idx, input_idx)
}

///|
/// Connect a node to an `AudioParam`.
pub fn AudioHost::connect_param(
  self : AudioHost,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  param_name : String,
  output_idx : Int32,
) -> Int32 {
  self.registry.connect_param(ctx_id, src_id, dst_id, param_name, output_idx)
}

///|
/// Disconnect two nodes.
pub fn AudioHost::disconnect_node(
  self : AudioHost,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  output_idx : Int32,
  input_idx : Int32,
) -> Int32 {
  self.registry.disconnect_node(ctx_id, src_id, dst_id, output_idx, input_idx)
}

///|
/// Disconnect a node from an `AudioParam`.
pub fn AudioHost::disconnect_param(
  self : AudioHost,
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  param_name : String,
  output_idx : Int32,
) -> Int32 {
  self.registry.disconnect_param(ctx_id, src_id, dst_id, param_name, output_idx)
}

///|
/// Set numeric node property.
pub fn AudioHost::set_node_prop_num(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
  val : Double,
) -> Int32 {
  self.registry.set_node_prop_num(ctx_id, node_id, prop, val)
}

///|
/// Get numeric node property.
pub fn AudioHost::get_node_prop_num(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
) -> Double {
  self.registry.get_node_prop_num(ctx_id, node_id, prop)
}

///|
/// Set string node property.
pub fn AudioHost::set_node_prop_str(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
  val : String,
) -> Int32 {
  self.registry.set_node_prop_str(ctx_id, node_id, prop, val)
}

///|
/// Get string node property.
pub fn AudioHost::get_node_prop_str(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
) -> String {
  self.registry.get_node_prop_str(ctx_id, node_id, prop)
}

///|
/// Set `PeriodicWave` Fourier coefficients.
pub fn AudioHost::set_periodic_wave_coeffs(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  real_f32_le : BytesView,
  imag_f32_le : BytesView,
  disable_normalization : Bool,
) -> Int32 {
  self.registry.set_periodic_wave_coeffs(
    ctx_id, node_id, real_f32_le, imag_f32_le, disable_normalization,
  )
}

///|
/// Schedule an `AudioParam` automation op.
pub fn AudioHost::param_schedule(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  param_name : String,
  op : Int32,
  val : Double,
  time_sec : Double,
  tc_or_dur : Double,
  curve_f32_le : BytesView,
) -> Int32 {
  self.registry.param_schedule(
    ctx_id, node_id, param_name, op, val, time_sec, tc_or_dur, curve_f32_le,
  )
}

///|
/// Get current `AudioParam` value.
pub fn AudioHost::param_get_value(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  param_name : String,
) -> Double {
  self.registry.param_get_value(ctx_id, node_id, param_name)
}

///|
/// Start a source node.
pub fn AudioHost::start_node(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  when_sec : Double,
  offset_sec : Double,
  duration_sec : Double,
) -> Int32 {
  self.registry.start_node(ctx_id, node_id, when_sec, offset_sec, duration_sec)
}

///|
/// Stop a source node.
pub fn AudioHost::stop_node(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  when_sec : Double,
) -> Int32 {
  self.registry.stop_node(ctx_id, node_id, when_sec)
}

///|
/// Read float time-domain samples from an analyser node.
pub fn AudioHost::analyser_get_float_time(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  self.registry.analyser_get_float_time(ctx_id, node_id, len)
}

///|
/// Read byte time-domain samples from an analyser node.
pub fn AudioHost::analyser_get_byte_time(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  self.registry.analyser_get_byte_time(ctx_id, node_id, len)
}

///|
/// Read float frequency-domain bins from an analyser node.
pub fn AudioHost::analyser_get_float_freq(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  self.registry.analyser_get_float_freq(ctx_id, node_id, len)
}

///|
/// Read byte frequency-domain bins from an analyser node.
pub fn AudioHost::analyser_get_byte_freq(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  self.registry.analyser_get_byte_freq(ctx_id, node_id, len)
}

///|
/// Evaluate biquad/IIR filter frequency response.
pub fn AudioHost::biquad_frequency_response(
  self : AudioHost,
  ctx_id : Int32,
  node_id : Int32,
  freq_f32_le : BytesView,
) -> Bytes {
  self.registry.biquad_frequency_response(ctx_id, node_id, freq_f32_le)
}

///|
/// Render offline interleaved float32 little-endian bytes.
pub fn AudioHost::render_offline_f32_le(
  self : AudioHost,
  ctx_id : Int32,
  frames : Int32,
) -> Bytes {
  self.registry.render_offline_f32_le(ctx_id, frames)
}

///|
/// Pump interleaved float32 little-endian bytes from a live context.
pub fn AudioHost::pump_interleaved_f32_le(
  self : AudioHost,
  ctx_id : Int32,
  frames : Int32,
) -> Bytes {
  self.registry.pump_interleaved_f32_le(ctx_id, frames)
}

///|
/// Pump up to `max_quanta_per_stream` quanta across all running live output streams,
/// governed by each stream's adaptive jitter-shield watermark.
pub fn AudioHost::pump_running_streams(
  self : AudioHost,
  max_quanta_per_stream~ : Int32 = 32,
) -> Int32 {
  let mut total_frames = 0
  self.pump_ids_scratch.clear()
  self.streams.each(fn(k, _v) { self.pump_ids_scratch.push(k) })
  for ctx_id in self.pump_ids_scratch {
    if self.registry.get_state(ctx_id) != 1 {
      continue
    }
    if self.streams.get(ctx_id) is Some(stream) {
      let ch = self.registry.get_channels(ctx_id)
      let sr = self.registry.get_sample_rate(ctx_id)
      let needed = RENDER_QUANTUM_FRAMES * (if ch > 0 { ch } else { 2 })
      if self.pump_buf.length() < needed {
        self.pump_buf = FixedArray::make(needed, Float::from_double(0.0))
      }
      let wm = match self.watermarks.get(ctx_id) {
        Some(w) => w
        None => {
          let w = AdaptiveWatermark::new(sr, 0.040)
          self.watermarks.set(ctx_id, w)
          w
        }
      }
      let cur_buf = stream.buffered_frames()
      let limit_quanta = wm.compute_quanta(
        cur_buf,
        stream.available_write_frames(),
        max_quanta_per_stream,
      )
      let mut pushed = 0
      let mut q = 0
      while q < limit_quanta &&
            stream.available_write_frames() >= RENDER_QUANTUM_FRAMES {
        let rendered = self.registry.pump_quantum_f32(ctx_id, self.pump_buf)
        if rendered <= 0 {
          break
        }
        let wrote = stream.push_f32_samples(self.pump_buf, rendered)
        if wrote <= 0 {
          break
        }
        pushed += wrote
        total_frames += wrote
        q += 1
      }
      wm.record_pushed(cur_buf, pushed, stream.buffered_frames())
    }
  }
  total_frames
}

///|
/// Return `true` if any live context is currently in `Running` state.
pub fn AudioHost::has_running_live_contexts(self : AudioHost) -> Bool {
  let mut running = false
  self.live_ctx_ids.each(fn(ctx_id, _v) {
    if !running && self.registry.get_state(ctx_id) == 1 {
      running = true
    }
  })
  running
}

///|
/// Close all active live streams and registered contexts.
pub fn AudioHost::close_all(self : AudioHost) -> Unit {
  let ids : Array[Int32] = []
  self.streams.each(fn(k, _v) { ids.push(k) })
  for id in ids {
    if self.streams.get(id) is Some(s) {
      s.close()
    }
    self.streams.remove(id)
  }
  let in_ids : Array[Int32] = []
  self.input_streams.each(fn(k, _v) { in_ids.push(k) })
  for id in in_ids {
    if self.input_streams.get(id) is Some(s) {
      s.close()
    }
    self.input_streams.remove(id)
  }
  self.watermarks.clear()
  self.live_ctx_ids.clear()
  self.registry.close_all()
}

// ============================================================================
// Default Singleton Bridge Convenience Functions
// ============================================================================

///|
/// Return last error from the default singleton `AudioSessionRegistry`.
pub fn bridge_last_error() -> String {
  default_registry.last_error()
}

///|
/// Create a context on the default singleton `AudioSessionRegistry`.
pub fn bridge_create_context(
  sample_rate : Double,
  channels : Int32,
  offline_frames : Int32,
) -> Int32 {
  default_registry.create_context(sample_rate, channels, offline_frames)
}

///|
/// Destroy a context on the default singleton `AudioSessionRegistry`.
pub fn bridge_destroy_context(ctx_id : Int32) -> Int32 {
  default_registry.destroy_context(ctx_id)
}

///|
/// Set context state on the default singleton `AudioSessionRegistry`.
pub fn bridge_set_state(ctx_id : Int32, state_code : Int32) -> Int32 {
  default_registry.set_state(ctx_id, state_code)
}

///|
/// Query context state on the default singleton `AudioSessionRegistry`.
pub fn bridge_get_state(ctx_id : Int32) -> Int32 {
  default_registry.get_state(ctx_id)
}

///|
/// Query current context time on the default singleton `AudioSessionRegistry`.
pub fn bridge_get_current_time(ctx_id : Int32) -> Double {
  default_registry.get_current_time(ctx_id)
}

///|
/// Query context sample rate on the default singleton `AudioSessionRegistry`.
pub fn bridge_get_sample_rate(ctx_id : Int32) -> Double {
  default_registry.get_sample_rate(ctx_id)
}

///|
/// Query context channel count on the default singleton `AudioSessionRegistry`.
pub fn bridge_get_channels(ctx_id : Int32) -> Int32 {
  default_registry.get_channels(ctx_id)
}

///|
/// Return destination node id on the default singleton `AudioSessionRegistry`.
pub fn bridge_destination_node_id(ctx_id : Int32) -> Int32 {
  default_registry.destination_node_id(ctx_id)
}

///|
/// Create a node on the default singleton `AudioSessionRegistry`.
pub fn bridge_create_node(
  ctx_id : Int32,
  kind : Int32,
  param1 : Double,
  param2 : Double,
  str1 : String,
) -> Int32 {
  default_registry.create_node(ctx_id, kind, param1, param2, str1)
}

///|
/// Create a buffer on the default singleton `AudioSessionRegistry`.
pub fn bridge_create_buffer(
  ctx_id : Int32,
  channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> Int32 {
  default_registry.create_buffer(ctx_id, channels, length, sample_rate)
}

///|
/// Write buffer channel float32 little-endian bytes on the default singleton registry.
pub fn bridge_set_buffer_channel_f32_le(
  ctx_id : Int32,
  buf_id : Int32,
  channel : Int32,
  data : BytesView,
) -> Int32 {
  default_registry.set_buffer_channel_f32_le(ctx_id, buf_id, channel, data)
}

///|
/// Read buffer channel float32 little-endian bytes on the default singleton registry.
pub fn bridge_get_buffer_channel_f32_le(
  ctx_id : Int32,
  buf_id : Int32,
  channel : Int32,
) -> Bytes {
  default_registry.get_buffer_channel_f32_le(ctx_id, buf_id, channel)
}

///|
/// Query buffer channels on the default singleton registry.
pub fn bridge_get_buffer_channels(ctx_id : Int32, buf_id : Int32) -> Int32 {
  default_registry.get_buffer_channels(ctx_id, buf_id)
}

///|
/// Query buffer length on the default singleton registry.
pub fn bridge_get_buffer_length(ctx_id : Int32, buf_id : Int32) -> Int32 {
  default_registry.get_buffer_length(ctx_id, buf_id)
}

///|
/// Query buffer sample rate on the default singleton registry.
pub fn bridge_get_buffer_sample_rate(ctx_id : Int32, buf_id : Int32) -> Double {
  default_registry.get_buffer_sample_rate(ctx_id, buf_id)
}

///|
/// Bind buffer to source/convolver node on the default singleton registry.
pub fn bridge_bind_source_buffer(
  ctx_id : Int32,
  node_id : Int32,
  buf_id : Int32,
) -> Int32 {
  default_registry.bind_source_buffer(ctx_id, node_id, buf_id)
}

///|
/// Decode WAV bytes to buffer on the default singleton registry.
pub fn bridge_decode_wav_to_buffer(
  ctx_id : Int32,
  wav_bytes : BytesView,
) -> Int32 {
  default_registry.decode_wav_to_buffer(ctx_id, wav_bytes)
}

///|
/// Connect two nodes on the default singleton registry.
pub fn bridge_connect_node(
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  output_idx : Int32,
  input_idx : Int32,
) -> Int32 {
  default_registry.connect_node(ctx_id, src_id, dst_id, output_idx, input_idx)
}

///|
/// Connect a node to an `AudioParam` on the default singleton registry.
pub fn bridge_connect_param(
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  param_name : String,
  output_idx : Int32,
) -> Int32 {
  default_registry.connect_param(ctx_id, src_id, dst_id, param_name, output_idx)
}

///|
/// Disconnect nodes on the default singleton registry.
pub fn bridge_disconnect_node(
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  output_idx : Int32,
  input_idx : Int32,
) -> Int32 {
  default_registry.disconnect_node(
    ctx_id, src_id, dst_id, output_idx, input_idx,
  )
}

///|
/// Disconnect node from `AudioParam` on the default singleton registry.
pub fn bridge_disconnect_param(
  ctx_id : Int32,
  src_id : Int32,
  dst_id : Int32,
  param_name : String,
  output_idx : Int32,
) -> Int32 {
  default_registry.disconnect_param(
    ctx_id, src_id, dst_id, param_name, output_idx,
  )
}

///|
/// Set numeric node property on the default singleton registry.
pub fn bridge_set_node_prop_num(
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
  val : Double,
) -> Int32 {
  default_registry.set_node_prop_num(ctx_id, node_id, prop, val)
}

///|
/// Get numeric node property on the default singleton registry.
pub fn bridge_get_node_prop_num(
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
) -> Double {
  default_registry.get_node_prop_num(ctx_id, node_id, prop)
}

///|
/// Set string node property on the default singleton registry.
pub fn bridge_set_node_prop_str(
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
  val : String,
) -> Int32 {
  default_registry.set_node_prop_str(ctx_id, node_id, prop, val)
}

///|
/// Get string node property on the default singleton registry.
pub fn bridge_get_node_prop_str(
  ctx_id : Int32,
  node_id : Int32,
  prop : String,
) -> String {
  default_registry.get_node_prop_str(ctx_id, node_id, prop)
}

///|
/// Set `PeriodicWave` coefficients on the default singleton registry.
pub fn bridge_set_periodic_wave_coeffs(
  ctx_id : Int32,
  node_id : Int32,
  real_f32_le : BytesView,
  imag_f32_le : BytesView,
  disable_normalization : Bool,
) -> Int32 {
  default_registry.set_periodic_wave_coeffs(
    ctx_id, node_id, real_f32_le, imag_f32_le, disable_normalization,
  )
}

///|
/// Schedule an `AudioParam` op on the default singleton registry.
pub fn bridge_param_schedule(
  ctx_id : Int32,
  node_id : Int32,
  param_name : String,
  op : Int32,
  val : Double,
  time_sec : Double,
  tc_or_dur : Double,
  curve_f32_le : BytesView,
) -> Int32 {
  default_registry.param_schedule(
    ctx_id, node_id, param_name, op, val, time_sec, tc_or_dur, curve_f32_le,
  )
}

///|
/// Read `AudioParam` value on the default singleton registry.
pub fn bridge_param_get_value(
  ctx_id : Int32,
  node_id : Int32,
  param_name : String,
) -> Double {
  default_registry.param_get_value(ctx_id, node_id, param_name)
}

///|
/// Start a source node on the default singleton registry.
pub fn bridge_start_node(
  ctx_id : Int32,
  node_id : Int32,
  when_sec : Double,
  offset_sec : Double,
  duration_sec : Double,
) -> Int32 {
  default_registry.start_node(
    ctx_id, node_id, when_sec, offset_sec, duration_sec,
  )
}

///|
/// Stop a source node on the default singleton registry.
pub fn bridge_stop_node(
  ctx_id : Int32,
  node_id : Int32,
  when_sec : Double,
) -> Int32 {
  default_registry.stop_node(ctx_id, node_id, when_sec)
}

///|
/// Read analyser float time-domain bytes on the default singleton registry.
pub fn bridge_analyser_get_float_time(
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  default_registry.analyser_get_float_time(ctx_id, node_id, len)
}

///|
/// Read analyser byte time-domain bytes on the default singleton registry.
pub fn bridge_analyser_get_byte_time(
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  default_registry.analyser_get_byte_time(ctx_id, node_id, len)
}

///|
/// Read analyser float frequency-domain bytes on the default singleton registry.
pub fn bridge_analyser_get_float_freq(
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  default_registry.analyser_get_float_freq(ctx_id, node_id, len)
}

///|
/// Read analyser byte frequency-domain bytes on the default singleton registry.
pub fn bridge_analyser_get_byte_freq(
  ctx_id : Int32,
  node_id : Int32,
  len : Int32,
) -> Bytes {
  default_registry.analyser_get_byte_freq(ctx_id, node_id, len)
}

///|
/// Evaluate biquad/IIR frequency response on the default singleton registry.
pub fn bridge_biquad_frequency_response(
  ctx_id : Int32,
  node_id : Int32,
  freq_f32_le : BytesView,
) -> Bytes {
  default_registry.biquad_frequency_response(ctx_id, node_id, freq_f32_le)
}

///|
/// Render offline interleaved float32 bytes on the default singleton registry.
pub fn bridge_render_offline_f32_le(ctx_id : Int32, frames : Int32) -> Bytes {
  default_registry.render_offline_f32_le(ctx_id, frames)
}

///|
/// Pump live interleaved float32 bytes on the default singleton registry.
pub fn bridge_pump_interleaved_f32_le(ctx_id : Int32, frames : Int32) -> Bytes {
  default_registry.pump_interleaved_f32_le(ctx_id, frames)
}
