///|
/// - **Overlay**: higher-order
///
/// W3C Web Audio 1.1 typed node handles (all 16 standard nodes + `AudioListener`)
/// backed by `&AudioBackend`.

///|
/// Destination sink node representing the context's final output bus.
pub struct AudioDestinationNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
}

///|
pub impl AudioNode for AudioDestinationNode with fn node_id(self) {
  self.id
}

///|
pub extend AudioDestinationNode with AudioNode::{node_id}

///|
/// Maximum supported output channel count of the owning context.
pub fn AudioDestinationNode::max_channel_count(
  self : AudioDestinationNode,
) -> Int32 {
  self.backend.context_channels(self.ctx_id)
}

///|
/// Current channel count configured on the destination node.
pub fn AudioDestinationNode::channel_count(
  self : AudioDestinationNode,
) -> Int32 {
  self.backend.node_channel_count(self.ctx_id, self.id)
}

///|
/// Configure the channel count on the destination node (`1..=max_channel_count`).
pub fn AudioDestinationNode::set_channel_count(
  self : AudioDestinationNode,
  count : Int32,
) -> Unit raise AudioError {
  self.backend.node_set_channel_count(self.ctx_id, self.id, count)
}

///|
/// 3D spatial listener belonging to a `BaseAudioContext` (`AudioListener`).
pub struct AudioListener {
  priv pos_x : AudioParam
  priv pos_y : AudioParam
  priv pos_z : AudioParam
  priv fwd_x : AudioParam
  priv fwd_y : AudioParam
  priv fwd_z : AudioParam
  priv up_x : AudioParam
  priv up_y : AudioParam
  priv up_z : AudioParam
}

///|
fn AudioListener::make(
  backend : &AudioBackend,
  ctx_id : Int32,
) -> AudioListener {
  let big = 3.4028234663852886e38
  {
    pos_x: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "positionX"),
      0.0,
      -big,
      big,
    ),
    pos_y: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "positionY"),
      0.0,
      -big,
      big,
    ),
    pos_z: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "positionZ"),
      0.0,
      -big,
      big,
    ),
    fwd_x: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "forwardX"),
      0.0,
      -big,
      big,
    ),
    fwd_y: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "forwardY"),
      0.0,
      -big,
      big,
    ),
    fwd_z: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "forwardZ"),
      -1.0,
      -big,
      big,
    ),
    up_x: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "upX"),
      0.0,
      -big,
      big,
    ),
    up_y: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "upY"),
      1.0,
      -big,
      big,
    ),
    up_z: AudioParam::make(
      backend,
      ctx_id,
      backend.listener_param_id(ctx_id, "upZ"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Listener X position `AudioParam`.
pub fn AudioListener::position_x(self : AudioListener) -> AudioParam {
  self.pos_x
}

///|
/// Listener Y position `AudioParam`.
pub fn AudioListener::position_y(self : AudioListener) -> AudioParam {
  self.pos_y
}

///|
/// Listener Z position `AudioParam`.
pub fn AudioListener::position_z(self : AudioListener) -> AudioParam {
  self.pos_z
}

///|
/// Listener forward vector X `AudioParam`.
pub fn AudioListener::forward_x(self : AudioListener) -> AudioParam {
  self.fwd_x
}

///|
/// Listener forward vector Y `AudioParam`.
pub fn AudioListener::forward_y(self : AudioListener) -> AudioParam {
  self.fwd_y
}

///|
/// Listener forward vector Z `AudioParam`.
pub fn AudioListener::forward_z(self : AudioListener) -> AudioParam {
  self.fwd_z
}

///|
/// Listener up vector X `AudioParam`.
pub fn AudioListener::up_x(self : AudioListener) -> AudioParam {
  self.up_x
}

///|
/// Listener up vector Y `AudioParam`.
pub fn AudioListener::up_y(self : AudioListener) -> AudioParam {
  self.up_y
}

///|
/// Listener up vector Z `AudioParam`.
pub fn AudioListener::up_z(self : AudioListener) -> AudioParam {
  self.up_z
}

///|
/// Convenience helper setting listener position `(x, y, z)`.
pub fn AudioListener::set_position(
  self : AudioListener,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  self.pos_x.set_value(x)
  self.pos_y.set_value(y)
  self.pos_z.set_value(z)
}

///|
/// Convenience helper setting listener forward `(fx, fy, fz)` and up `(ux, uy, uz)` vectors.
pub fn AudioListener::set_orientation(
  self : AudioListener,
  fx : Double,
  fy : Double,
  fz : Double,
  ux : Double,
  uy : Double,
  uz : Double,
) -> Unit {
  self.fwd_x.set_value(fx)
  self.fwd_y.set_value(fy)
  self.fwd_z.set_value(fz)
  self.up_x.set_value(ux)
  self.up_y.set_value(uy)
  self.up_z.set_value(uz)
}

// ============================================================================
// GainNode
// ============================================================================

///|
/// Linear gain multiplier node (`GainNode`).
pub struct GainNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv gain_p : AudioParam
}

///|
pub impl AudioNode for GainNode with fn node_id(self) {
  self.id
}

///|
pub extend GainNode with AudioNode::{node_id}

///|
/// Gain multiplier `AudioParam` (default `1.0`).
pub fn GainNode::gain(self : GainNode) -> AudioParam {
  self.gain_p
}

///|
/// Connect this `GainNode` to destination node `dst`.
pub fn[D : AudioNode] GainNode::connect(
  self : GainNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `GainNode` to `dst` and return `dst` for chaining.
pub fn[D : AudioNode] GainNode::connect_to(
  self : GainNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `GainNode` output to modulate `param`.
pub fn GainNode::connect_param(
  self : GainNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections from this `GainNode`.
pub fn GainNode::disconnect(self : GainNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect this `GainNode` from `dst`.
pub fn[D : AudioNode] GainNode::disconnect_from(
  self : GainNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect this `GainNode` from `param`.
pub fn GainNode::disconnect_param(
  self : GainNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

// ============================================================================
// ConstantSourceNode
// ============================================================================

///|
/// Constant DC offset source node (`ConstantSourceNode`).
pub struct ConstantSourceNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv offset_p : AudioParam
}

///|
pub impl AudioNode for ConstantSourceNode with fn node_id(self) {
  self.id
}

///|
pub extend ConstantSourceNode with AudioNode::{node_id}

///|
/// DC offset `AudioParam` (default `1.0`).
pub fn ConstantSourceNode::offset(self : ConstantSourceNode) -> AudioParam {
  self.offset_p
}

///|
/// Start emitting the constant offset at `when` seconds.
pub fn ConstantSourceNode::start(
  self : ConstantSourceNode,
  when~ : Double = 0.0,
) -> Unit raise AudioError {
  self.backend.source_start(self.ctx_id, self.id, when, 0.0, false, 0.0)
}

///|
/// Stop emitting at `when` seconds.
pub fn ConstantSourceNode::stop(
  self : ConstantSourceNode,
  when~ : Double = 0.0,
) -> Unit raise AudioError {
  self.backend.source_stop(self.ctx_id, self.id, when)
}

///|
/// Connect this `ConstantSourceNode` to `dst`.
pub fn[D : AudioNode] ConstantSourceNode::connect(
  self : ConstantSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `ConstantSourceNode` to `dst` and return `dst`.
pub fn[D : AudioNode] ConstantSourceNode::connect_to(
  self : ConstantSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `ConstantSourceNode` to modulate `param`.
pub fn ConstantSourceNode::connect_param(
  self : ConstantSourceNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn ConstantSourceNode::disconnect(self : ConstantSourceNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] ConstantSourceNode::disconnect_from(
  self : ConstantSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn ConstantSourceNode::disconnect_param(
  self : ConstantSourceNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

// ============================================================================
// OscillatorNode
// ============================================================================

///|
/// Periodic waveform generator (`OscillatorNode`).
pub struct OscillatorNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv freq_p : AudioParam
  priv detune_p : AudioParam
}

///|
pub impl AudioNode for OscillatorNode with fn node_id(self) {
  self.id
}

///|
pub extend OscillatorNode with AudioNode::{node_id}

///|
/// Frequency `AudioParam` in Hz (default `440.0`).
pub fn OscillatorNode::frequency(self : OscillatorNode) -> AudioParam {
  self.freq_p
}

///|
/// Detune `AudioParam` in cents (default `0.0`).
pub fn OscillatorNode::detune(self : OscillatorNode) -> AudioParam {
  self.detune_p
}

///|
/// Current waveform type.
pub fn OscillatorNode::osc_type(self : OscillatorNode) -> OscillatorType {
  self.backend.osc_get_type(self.ctx_id, self.id)
}

///|
/// Select waveform type (`Sine`, `Square`, `Sawtooth`, `Triangle`, `Custom`).
pub fn OscillatorNode::set_type(
  self : OscillatorNode,
  ty : OscillatorType,
) -> Unit {
  self.backend.osc_set_type(self.ctx_id, self.id, ty)
}

///|
/// Assign a `PeriodicWave` and switch waveform type to `Custom`.
pub fn OscillatorNode::set_periodic_wave(
  self : OscillatorNode,
  wave : PeriodicWave,
) -> Unit raise AudioError {
  self.backend.osc_set_periodic_wave(self.ctx_id, self.id, wave)
}

///|
/// Convenience helper assigning raw Fourier `(real, imag)` coefficients directly.
pub fn OscillatorNode::set_periodic_wave_coeffs(
  self : OscillatorNode,
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization~ : Bool = false,
) -> Unit raise AudioError {
  let wave = PeriodicWave::new(real, imag, disable_normalization~)
  self.backend.osc_set_periodic_wave(self.ctx_id, self.id, wave)
}

///|
/// Start oscillator playback at `when` seconds.
pub fn OscillatorNode::start(
  self : OscillatorNode,
  when~ : Double = 0.0,
) -> Unit raise AudioError {
  self.backend.source_start(self.ctx_id, self.id, when, 0.0, false, 0.0)
}

///|
/// Stop oscillator playback at `when` seconds.
pub fn OscillatorNode::stop(
  self : OscillatorNode,
  when~ : Double = 0.0,
) -> Unit raise AudioError {
  self.backend.source_stop(self.ctx_id, self.id, when)
}

///|
/// Connect this `OscillatorNode` to `dst`.
pub fn[D : AudioNode] OscillatorNode::connect(
  self : OscillatorNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `OscillatorNode` to `dst` and return `dst`.
pub fn[D : AudioNode] OscillatorNode::connect_to(
  self : OscillatorNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `OscillatorNode` to modulate `param`.
pub fn OscillatorNode::connect_param(
  self : OscillatorNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn OscillatorNode::disconnect(self : OscillatorNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] OscillatorNode::disconnect_from(
  self : OscillatorNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn OscillatorNode::disconnect_param(
  self : OscillatorNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

// ============================================================================
// AudioBufferSourceNode
// ============================================================================

///|
/// Memory-resident sample playback source (`AudioBufferSourceNode`).
pub struct AudioBufferSourceNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv playback_rate_p : AudioParam
  priv detune_p : AudioParam
}

///|
pub impl AudioNode for AudioBufferSourceNode with fn node_id(self) {
  self.id
}

///|
pub extend AudioBufferSourceNode with AudioNode::{node_id}

///|
/// Playback speed multiplier `AudioParam` (default `1.0`).
pub fn AudioBufferSourceNode::playback_rate(
  self : AudioBufferSourceNode,
) -> AudioParam {
  self.playback_rate_p
}

///|
/// Pitch detune `AudioParam` in cents (default `0.0`).
pub fn AudioBufferSourceNode::detune(
  self : AudioBufferSourceNode,
) -> AudioParam {
  self.detune_p
}

///|
/// Return the currently attached `AudioBuffer`, if any.
pub fn AudioBufferSourceNode::buffer(
  self : AudioBufferSourceNode,
) -> AudioBuffer? {
  self.backend.node_get_buffer(self.ctx_id, self.id)
}

///|
/// Attach or clear the `AudioBuffer` played by this source.
pub fn AudioBufferSourceNode::set_buffer(
  self : AudioBufferSourceNode,
  buf : AudioBuffer?,
) -> Unit raise AudioError {
  self.backend.node_set_buffer(self.ctx_id, self.id, buf)
}

///|
/// Return whether looping playback is enabled.
pub fn AudioBufferSourceNode::loop_(self : AudioBufferSourceNode) -> Bool {
  self.backend.buffer_source_get_loop(self.ctx_id, self.id)
}

///|
/// Enable or disable looping playback.
pub fn AudioBufferSourceNode::set_loop(
  self : AudioBufferSourceNode,
  enabled : Bool,
) -> Unit {
  self.backend.buffer_source_set_loop(self.ctx_id, self.id, enabled)
}

///|
/// Loop region start time in seconds.
pub fn AudioBufferSourceNode::loop_start(
  self : AudioBufferSourceNode,
) -> Double {
  self.backend.buffer_source_get_loop_start(self.ctx_id, self.id)
}

///|
/// Set loop region start time in seconds.
pub fn AudioBufferSourceNode::set_loop_start(
  self : AudioBufferSourceNode,
  sec : Double,
) -> Unit {
  self.backend.buffer_source_set_loop_start(self.ctx_id, self.id, sec)
}

///|
/// Loop region end time in seconds (`0.0` means end of buffer).
pub fn AudioBufferSourceNode::loop_end(self : AudioBufferSourceNode) -> Double {
  self.backend.buffer_source_get_loop_end(self.ctx_id, self.id)
}

///|
/// Set loop region end time in seconds.
pub fn AudioBufferSourceNode::set_loop_end(
  self : AudioBufferSourceNode,
  sec : Double,
) -> Unit {
  self.backend.buffer_source_set_loop_end(self.ctx_id, self.id, sec)
}

///|
/// Start buffer playback at `when`, beginning at buffer `offset`, optionally limited to `duration` seconds.
pub fn AudioBufferSourceNode::start(
  self : AudioBufferSourceNode,
  when~ : Double = 0.0,
  offset~ : Double = 0.0,
  duration? : Double,
) -> Unit raise AudioError {
  match duration {
    Some(d) =>
      self.backend.source_start(self.ctx_id, self.id, when, offset, true, d)
    None =>
      self.backend.source_start(self.ctx_id, self.id, when, offset, false, 0.0)
  }
}

///|
/// Stop buffer playback at `when` seconds.
pub fn AudioBufferSourceNode::stop(
  self : AudioBufferSourceNode,
  when~ : Double = 0.0,
) -> Unit raise AudioError {
  self.backend.source_stop(self.ctx_id, self.id, when)
}

///|
/// Connect this `AudioBufferSourceNode` to `dst`.
pub fn[D : AudioNode] AudioBufferSourceNode::connect(
  self : AudioBufferSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `AudioBufferSourceNode` to `dst` and return `dst`.
pub fn[D : AudioNode] AudioBufferSourceNode::connect_to(
  self : AudioBufferSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `AudioBufferSourceNode` to modulate `param`.
pub fn AudioBufferSourceNode::connect_param(
  self : AudioBufferSourceNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn AudioBufferSourceNode::disconnect(self : AudioBufferSourceNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] AudioBufferSourceNode::disconnect_from(
  self : AudioBufferSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn AudioBufferSourceNode::disconnect_param(
  self : AudioBufferSourceNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

// ============================================================================
// BiquadFilterNode & IIRFilterNode
// ============================================================================

///|
/// Second-order IIR biquad filter node (`BiquadFilterNode`).
pub struct BiquadFilterNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv freq_p : AudioParam
  priv detune_p : AudioParam
  priv q_p : AudioParam
  priv gain_p : AudioParam
}

///|
pub impl AudioNode for BiquadFilterNode with fn node_id(self) {
  self.id
}

///|
pub extend BiquadFilterNode with AudioNode::{node_id}

///|
/// Cutoff/center frequency `AudioParam` in Hz (default `350.0`).
pub fn BiquadFilterNode::frequency(self : BiquadFilterNode) -> AudioParam {
  self.freq_p
}

///|
/// Detune `AudioParam` in cents (default `0.0`).
pub fn BiquadFilterNode::detune(self : BiquadFilterNode) -> AudioParam {
  self.detune_p
}

///|
/// Resonance / quality factor `AudioParam` (default `1.0`).
pub fn BiquadFilterNode::q(self : BiquadFilterNode) -> AudioParam {
  self.q_p
}

///|
/// Boost/cut gain `AudioParam` in dB for shelf/peaking modes (default `0.0`).
pub fn BiquadFilterNode::gain(self : BiquadFilterNode) -> AudioParam {
  self.gain_p
}

///|
/// Return the active `BiquadFilterType`.
pub fn BiquadFilterNode::filter_type(
  self : BiquadFilterNode,
) -> BiquadFilterType {
  self.backend.biquad_get_type(self.ctx_id, self.id)
}

///|
/// Select the `BiquadFilterType`.
pub fn BiquadFilterNode::set_type(
  self : BiquadFilterNode,
  ty : BiquadFilterType,
) -> Unit {
  self.backend.biquad_set_type(self.ctx_id, self.id, ty)
}

///|
/// Compute linear magnitude and phase (radians) frequency response for `freq_hz`.
pub fn BiquadFilterNode::get_frequency_response(
  self : BiquadFilterNode,
  freq_hz : ArrayView[Float],
  mag_response : FixedArray[Float],
  phase_response : FixedArray[Float],
) -> Unit raise AudioError {
  self.backend.filter_get_frequency_response(
    self.ctx_id,
    self.id,
    freq_hz,
    mag_response,
    phase_response,
  )
}

///|
/// Connect this `BiquadFilterNode` to `dst`.
pub fn[D : AudioNode] BiquadFilterNode::connect(
  self : BiquadFilterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `BiquadFilterNode` to `dst` and return `dst`.
pub fn[D : AudioNode] BiquadFilterNode::connect_to(
  self : BiquadFilterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `BiquadFilterNode` to modulate `param`.
pub fn BiquadFilterNode::connect_param(
  self : BiquadFilterNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn BiquadFilterNode::disconnect(self : BiquadFilterNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] BiquadFilterNode::disconnect_from(
  self : BiquadFilterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn BiquadFilterNode::disconnect_param(
  self : BiquadFilterNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// General infinite-impulse-response filter node (`IIRFilterNode`).
pub struct IIRFilterNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
}

///|
pub impl AudioNode for IIRFilterNode with fn node_id(self) {
  self.id
}

///|
pub extend IIRFilterNode with AudioNode::{node_id}

///|
/// Compute magnitude and phase (radians) frequency response for `freq_hz`.
pub fn IIRFilterNode::get_frequency_response(
  self : IIRFilterNode,
  freq_hz : ArrayView[Float],
  mag_response : FixedArray[Float],
  phase_response : FixedArray[Float],
) -> Unit raise AudioError {
  self.backend.filter_get_frequency_response(
    self.ctx_id,
    self.id,
    freq_hz,
    mag_response,
    phase_response,
  )
}

///|
/// Connect this `IIRFilterNode` to `dst`.
pub fn[D : AudioNode] IIRFilterNode::connect(
  self : IIRFilterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `IIRFilterNode` to `dst` and return `dst`.
pub fn[D : AudioNode] IIRFilterNode::connect_to(
  self : IIRFilterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `IIRFilterNode` to modulate `param`.
pub fn IIRFilterNode::connect_param(
  self : IIRFilterNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn IIRFilterNode::disconnect(self : IIRFilterNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] IIRFilterNode::disconnect_from(
  self : IIRFilterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn IIRFilterNode::disconnect_param(
  self : IIRFilterNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

// ============================================================================
// DelayNode, WaveShaperNode, ConvolverNode
// ============================================================================

///|
/// Variable fractional delay line with feedback-cycle support (`DelayNode`).
pub struct DelayNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv delay_p : AudioParam
  priv max_delay_s : Double
}

///|
pub impl AudioNode for DelayNode with fn node_id(self) {
  self.id
}

///|
pub extend DelayNode with AudioNode::{node_id}

///|
/// Delay time `AudioParam` in seconds (default `0.0`).
pub fn DelayNode::delay_time(self : DelayNode) -> AudioParam {
  self.delay_p
}

///|
/// Maximum configured delay time in seconds.
pub fn DelayNode::max_delay_time(self : DelayNode) -> Double {
  self.max_delay_s
}

///|
/// Connect this `DelayNode` to `dst`.
pub fn[D : AudioNode] DelayNode::connect(
  self : DelayNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `DelayNode` to `dst` and return `dst`.
pub fn[D : AudioNode] DelayNode::connect_to(
  self : DelayNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `DelayNode` to modulate `param`.
pub fn DelayNode::connect_param(
  self : DelayNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn DelayNode::disconnect(self : DelayNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] DelayNode::disconnect_from(
  self : DelayNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn DelayNode::disconnect_param(
  self : DelayNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Non-linear wave-shaping distortion node (`WaveShaperNode`).
pub struct WaveShaperNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
}

///|
pub impl AudioNode for WaveShaperNode with fn node_id(self) {
  self.id
}

///|
pub extend WaveShaperNode with AudioNode::{node_id}

///|
/// Set or clear the float32 shaping transfer curve (`None` passes signal unchanged).
pub fn WaveShaperNode::set_curve(
  self : WaveShaperNode,
  curve : ArrayView[Float]?,
) -> Unit raise AudioError {
  self.backend.wave_shaper_set_curve(self.ctx_id, self.id, curve)
}

///|
/// Return the active oversampling mode (`None_`, `TwoX`, `FourX`).
pub fn WaveShaperNode::oversample(self : WaveShaperNode) -> OverSampleType {
  self.backend.wave_shaper_get_oversample(self.ctx_id, self.id)
}

///|
/// Set the oversampling mode (`None_`, `TwoX`, `FourX`).
pub fn WaveShaperNode::set_oversample(
  self : WaveShaperNode,
  mode : OverSampleType,
) -> Unit {
  self.backend.wave_shaper_set_oversample(self.ctx_id, self.id, mode)
}

///|
/// Connect this `WaveShaperNode` to `dst`.
pub fn[D : AudioNode] WaveShaperNode::connect(
  self : WaveShaperNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `WaveShaperNode` to `dst` and return `dst`.
pub fn[D : AudioNode] WaveShaperNode::connect_to(
  self : WaveShaperNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `WaveShaperNode` to modulate `param`.
pub fn WaveShaperNode::connect_param(
  self : WaveShaperNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn WaveShaperNode::disconnect(self : WaveShaperNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] WaveShaperNode::disconnect_from(
  self : WaveShaperNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn WaveShaperNode::disconnect_param(
  self : WaveShaperNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Linear convolution reverb / impulse-response node (`ConvolverNode`).
pub struct ConvolverNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
}

///|
pub impl AudioNode for ConvolverNode with fn node_id(self) {
  self.id
}

///|
pub extend ConvolverNode with AudioNode::{node_id}

///|
/// Return the currently loaded impulse-response `AudioBuffer`, if any.
pub fn ConvolverNode::buffer(self : ConvolverNode) -> AudioBuffer? {
  self.backend.node_get_buffer(self.ctx_id, self.id)
}

///|
/// Attach or clear the impulse-response `AudioBuffer`.
pub fn ConvolverNode::set_buffer(
  self : ConvolverNode,
  buf : AudioBuffer?,
) -> Unit raise AudioError {
  self.backend.node_set_buffer(self.ctx_id, self.id, buf)
}

///|
/// Return whether W3C equal-power IR normalization is enabled (default `true`).
pub fn ConvolverNode::normalize(self : ConvolverNode) -> Bool {
  self.backend.convolver_get_normalize(self.ctx_id, self.id)
}

///|
/// Enable or disable W3C equal-power IR normalization (applies when setting `buffer`).
pub fn ConvolverNode::set_normalize(
  self : ConvolverNode,
  normalize : Bool,
) -> Unit {
  self.backend.convolver_set_normalize(self.ctx_id, self.id, normalize)
}

///|
/// Connect this `ConvolverNode` to `dst`.
pub fn[D : AudioNode] ConvolverNode::connect(
  self : ConvolverNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `ConvolverNode` to `dst` and return `dst`.
pub fn[D : AudioNode] ConvolverNode::connect_to(
  self : ConvolverNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `ConvolverNode` to modulate `param`.
pub fn ConvolverNode::connect_param(
  self : ConvolverNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn ConvolverNode::disconnect(self : ConvolverNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] ConvolverNode::disconnect_from(
  self : ConvolverNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn ConvolverNode::disconnect_param(
  self : ConvolverNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

// ============================================================================
// StereoPannerNode, PannerNode, DynamicsCompressorNode, AnalyserNode,
// ChannelSplitterNode, ChannelMergerNode
// ============================================================================

///|
/// Equal-power stereo panner (`StereoPannerNode`, `pan` in `[-1.0, 1.0]`).
pub struct StereoPannerNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv pan_p : AudioParam
}

///|
pub impl AudioNode for StereoPannerNode with fn node_id(self) {
  self.id
}

///|
pub extend StereoPannerNode with AudioNode::{node_id}

///|
/// Stereo pan position `AudioParam` in `[-1.0, 1.0]` (default `0.0`).
pub fn StereoPannerNode::pan(self : StereoPannerNode) -> AudioParam {
  self.pan_p
}

///|
/// Connect this `StereoPannerNode` to `dst`.
pub fn[D : AudioNode] StereoPannerNode::connect(
  self : StereoPannerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `StereoPannerNode` to `dst` and return `dst`.
pub fn[D : AudioNode] StereoPannerNode::connect_to(
  self : StereoPannerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `StereoPannerNode` to modulate `param`.
pub fn StereoPannerNode::connect_param(
  self : StereoPannerNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn StereoPannerNode::disconnect(self : StereoPannerNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] StereoPannerNode::disconnect_from(
  self : StereoPannerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn StereoPannerNode::disconnect_param(
  self : StereoPannerNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// 3D spatializer node (`PannerNode`) with distance and cone attenuation.
pub struct PannerNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv pos_x : AudioParam
  priv pos_y : AudioParam
  priv pos_z : AudioParam
  priv ori_x : AudioParam
  priv ori_y : AudioParam
  priv ori_z : AudioParam
}

///|
pub impl AudioNode for PannerNode with fn node_id(self) {
  self.id
}

///|
pub extend PannerNode with AudioNode::{node_id}

///|
/// Source X coordinate `AudioParam`.
pub fn PannerNode::position_x(self : PannerNode) -> AudioParam {
  self.pos_x
}

///|
/// Source Y coordinate `AudioParam`.
pub fn PannerNode::position_y(self : PannerNode) -> AudioParam {
  self.pos_y
}

///|
/// Source Z coordinate `AudioParam`.
pub fn PannerNode::position_z(self : PannerNode) -> AudioParam {
  self.pos_z
}

///|
/// Source cone orientation X `AudioParam`.
pub fn PannerNode::orientation_x(self : PannerNode) -> AudioParam {
  self.ori_x
}

///|
/// Source cone orientation Y `AudioParam`.
pub fn PannerNode::orientation_y(self : PannerNode) -> AudioParam {
  self.ori_y
}

///|
/// Source cone orientation Z `AudioParam`.
pub fn PannerNode::orientation_z(self : PannerNode) -> AudioParam {
  self.ori_z
}

///|
/// Convenience helper setting 3D source position `(x, y, z)`.
pub fn PannerNode::set_position(
  self : PannerNode,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  self.pos_x.set_value(x)
  self.pos_y.set_value(y)
  self.pos_z.set_value(z)
}

///|
/// Convenience helper setting 3D source orientation `(x, y, z)`.
pub fn PannerNode::set_orientation(
  self : PannerNode,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  self.ori_x.set_value(x)
  self.ori_y.set_value(y)
  self.ori_z.set_value(z)
}

///|
/// Active panning algorithm (`Equalpower` or `HRTF`).
pub fn PannerNode::panning_model(self : PannerNode) -> PanningModelType {
  self.backend.panner_get_panning_model(self.ctx_id, self.id)
}

///|
/// Set panning algorithm (`Equalpower` or `HRTF`).
pub fn PannerNode::set_panning_model(
  self : PannerNode,
  model : PanningModelType,
) -> Unit {
  self.backend.panner_set_panning_model(self.ctx_id, self.id, model)
}

///|
/// Active distance attenuation model (`Linear`, `Inverse`, `Exponential`).
pub fn PannerNode::distance_model(self : PannerNode) -> DistanceModelType {
  self.backend.panner_get_distance_model(self.ctx_id, self.id)
}

///|
/// Set distance attenuation model (`Linear`, `Inverse`, `Exponential`).
pub fn PannerNode::set_distance_model(
  self : PannerNode,
  model : DistanceModelType,
) -> Unit {
  self.backend.panner_set_distance_model(self.ctx_id, self.id, model)
}

///|
/// Reference distance for attenuation (default `1.0`).
pub fn PannerNode::ref_distance(self : PannerNode) -> Double {
  self.backend.panner_get_scalar(self.ctx_id, self.id, "refDistance")
}

///|
/// Set reference distance (`>= 0.0`).
pub fn PannerNode::set_ref_distance(
  self : PannerNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.panner_set_scalar(self.ctx_id, self.id, "refDistance", v)
}

///|
/// Maximum distance for attenuation (default `10000.0`).
pub fn PannerNode::max_distance(self : PannerNode) -> Double {
  self.backend.panner_get_scalar(self.ctx_id, self.id, "maxDistance")
}

///|
/// Set maximum distance (`> 0.0`).
pub fn PannerNode::set_max_distance(
  self : PannerNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.panner_set_scalar(self.ctx_id, self.id, "maxDistance", v)
}

///|
/// Rolloff factor (default `1.0`).
pub fn PannerNode::rolloff_factor(self : PannerNode) -> Double {
  self.backend.panner_get_scalar(self.ctx_id, self.id, "rolloffFactor")
}

///|
/// Set rolloff factor (`>= 0.0`).
pub fn PannerNode::set_rolloff_factor(
  self : PannerNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.panner_set_scalar(self.ctx_id, self.id, "rolloffFactor", v)
}

///|
/// Directional inner cone angle in degrees (default `360.0`).
pub fn PannerNode::cone_inner_angle(self : PannerNode) -> Double {
  self.backend.panner_get_scalar(self.ctx_id, self.id, "coneInnerAngle")
}

///|
/// Set directional inner cone angle in degrees.
pub fn PannerNode::set_cone_inner_angle(
  self : PannerNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.panner_set_scalar(self.ctx_id, self.id, "coneInnerAngle", v)
}

///|
/// Directional outer cone angle in degrees (default `360.0`).
pub fn PannerNode::cone_outer_angle(self : PannerNode) -> Double {
  self.backend.panner_get_scalar(self.ctx_id, self.id, "coneOuterAngle")
}

///|
/// Set directional outer cone angle in degrees.
pub fn PannerNode::set_cone_outer_angle(
  self : PannerNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.panner_set_scalar(self.ctx_id, self.id, "coneOuterAngle", v)
}

///|
/// Gain outside outer cone in `[0.0, 1.0]` (default `0.0`).
pub fn PannerNode::cone_outer_gain(self : PannerNode) -> Double {
  self.backend.panner_get_scalar(self.ctx_id, self.id, "coneOuterGain")
}

///|
/// Set gain outside outer cone (`[0.0, 1.0]`).
pub fn PannerNode::set_cone_outer_gain(
  self : PannerNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.panner_set_scalar(self.ctx_id, self.id, "coneOuterGain", v)
}

///|
/// Connect this `PannerNode` to `dst`.
pub fn[D : AudioNode] PannerNode::connect(
  self : PannerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `PannerNode` to `dst` and return `dst`.
pub fn[D : AudioNode] PannerNode::connect_to(
  self : PannerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `PannerNode` to modulate `param`.
pub fn PannerNode::connect_param(
  self : PannerNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn PannerNode::disconnect(self : PannerNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] PannerNode::disconnect_from(
  self : PannerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn PannerNode::disconnect_param(
  self : PannerNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Soft-knee dynamics compressor node (`DynamicsCompressorNode`).
pub struct DynamicsCompressorNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv threshold_p : AudioParam
  priv knee_p : AudioParam
  priv ratio_p : AudioParam
  priv attack_p : AudioParam
  priv release_p : AudioParam
}

///|
pub impl AudioNode for DynamicsCompressorNode with fn node_id(self) {
  self.id
}

///|
pub extend DynamicsCompressorNode with AudioNode::{node_id}

///|
/// Compression threshold `AudioParam` in dB (default `-24.0`).
pub fn DynamicsCompressorNode::threshold(
  self : DynamicsCompressorNode,
) -> AudioParam {
  self.threshold_p
}

///|
/// Soft knee width `AudioParam` in dB (default `30.0`).
pub fn DynamicsCompressorNode::knee(
  self : DynamicsCompressorNode,
) -> AudioParam {
  self.knee_p
}

///|
/// Compression ratio `AudioParam` (default `12.0`).
pub fn DynamicsCompressorNode::ratio(
  self : DynamicsCompressorNode,
) -> AudioParam {
  self.ratio_p
}

///|
/// Attack time `AudioParam` in seconds (default `0.003`).
pub fn DynamicsCompressorNode::attack(
  self : DynamicsCompressorNode,
) -> AudioParam {
  self.attack_p
}

///|
/// Release time `AudioParam` in seconds (default `0.25`).
pub fn DynamicsCompressorNode::release(
  self : DynamicsCompressorNode,
) -> AudioParam {
  self.release_p
}

///|
/// Current gain reduction applied by the compressor in dB (`<= 0.0`).
pub fn DynamicsCompressorNode::reduction(
  self : DynamicsCompressorNode,
) -> Double {
  self.backend.compressor_reduction(self.ctx_id, self.id)
}

///|
/// Connect this `DynamicsCompressorNode` to `dst`.
pub fn[D : AudioNode] DynamicsCompressorNode::connect(
  self : DynamicsCompressorNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `DynamicsCompressorNode` to `dst` and return `dst`.
pub fn[D : AudioNode] DynamicsCompressorNode::connect_to(
  self : DynamicsCompressorNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `DynamicsCompressorNode` to modulate `param`.
pub fn DynamicsCompressorNode::connect_param(
  self : DynamicsCompressorNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn DynamicsCompressorNode::disconnect(
  self : DynamicsCompressorNode,
) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] DynamicsCompressorNode::disconnect_from(
  self : DynamicsCompressorNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn DynamicsCompressorNode::disconnect_param(
  self : DynamicsCompressorNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Real-time time-domain and FFT frequency-domain analyser (`AnalyserNode`).
pub struct AnalyserNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
}

///|
pub impl AudioNode for AnalyserNode with fn node_id(self) {
  self.id
}

///|
pub extend AnalyserNode with AudioNode::{node_id}

///|
/// Window size for FFT analysis (power of 2 in `32..=32768`, default `2048`).
pub fn AnalyserNode::fft_size(self : AnalyserNode) -> Int32 {
  self.backend.analyser_get_fft_size(self.ctx_id, self.id)
}

///|
/// Set FFT window size (power of 2 in `32..=32768`).
pub fn AnalyserNode::set_fft_size(
  self : AnalyserNode,
  size : Int32,
) -> Unit raise AudioError {
  self.backend.analyser_set_fft_size(self.ctx_id, self.id, size)
}

///|
/// Number of frequency bins (`fft_size / 2`).
pub fn AnalyserNode::frequency_bin_count(self : AnalyserNode) -> Int32 {
  self.fft_size() / 2
}

///|
/// Minimum dB scaling bound for byte frequency data (default `-100.0`).
pub fn AnalyserNode::min_decibels(self : AnalyserNode) -> Double {
  self.backend.analyser_get_min_decibels(self.ctx_id, self.id)
}

///|
/// Set minimum dB scaling bound (`< max_decibels`).
pub fn AnalyserNode::set_min_decibels(
  self : AnalyserNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.analyser_set_min_decibels(self.ctx_id, self.id, v)
}

///|
/// Maximum dB scaling bound for byte frequency data (default `-30.0`).
pub fn AnalyserNode::max_decibels(self : AnalyserNode) -> Double {
  self.backend.analyser_get_max_decibels(self.ctx_id, self.id)
}

///|
/// Set maximum dB scaling bound (`> min_decibels`).
pub fn AnalyserNode::set_max_decibels(
  self : AnalyserNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.analyser_set_max_decibels(self.ctx_id, self.id, v)
}

///|
/// Exponential temporal smoothing constant in `[0.0, 1.0]` (default `0.8`).
pub fn AnalyserNode::smoothing_time_constant(self : AnalyserNode) -> Double {
  self.backend.analyser_get_smoothing(self.ctx_id, self.id)
}

///|
/// Set temporal smoothing constant in `[0.0, 1.0]`.
pub fn AnalyserNode::set_smoothing_time_constant(
  self : AnalyserNode,
  v : Double,
) -> Unit raise AudioError {
  self.backend.analyser_set_smoothing(self.ctx_id, self.id, v)
}

///|
/// Copy float32 time-domain samples into `array`.
pub fn AnalyserNode::get_float_time_domain_data(
  self : AnalyserNode,
  array : FixedArray[Float],
) -> Unit {
  self.backend.analyser_get_float_time(self.ctx_id, self.id, array)
}

///|
/// Copy unsigned byte (`0..255`, 128=0.0) time-domain samples into `array`.
pub fn AnalyserNode::get_byte_time_domain_data(
  self : AnalyserNode,
  array : FixedArray[Byte],
) -> Unit {
  self.backend.analyser_get_byte_time(self.ctx_id, self.id, array)
}

///|
/// Copy float32 dB magnitude spectrum into `array`.
pub fn AnalyserNode::get_float_frequency_data(
  self : AnalyserNode,
  array : FixedArray[Float],
) -> Unit {
  self.backend.analyser_get_float_freq(self.ctx_id, self.id, array)
}

///|
/// Copy scaled unsigned byte (`0..255`) magnitude spectrum into `array`.
pub fn AnalyserNode::get_byte_frequency_data(
  self : AnalyserNode,
  array : FixedArray[Byte],
) -> Unit {
  self.backend.analyser_get_byte_freq(self.ctx_id, self.id, array)
}

///|
/// Connect this `AnalyserNode` to `dst`.
pub fn[D : AudioNode] AnalyserNode::connect(
  self : AnalyserNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `AnalyserNode` to `dst` and return `dst`.
pub fn[D : AudioNode] AnalyserNode::connect_to(
  self : AnalyserNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `AnalyserNode` to modulate `param`.
pub fn AnalyserNode::connect_param(
  self : AnalyserNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn AnalyserNode::disconnect(self : AnalyserNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] AnalyserNode::disconnect_from(
  self : AnalyserNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Disconnect from `param`.
pub fn AnalyserNode::disconnect_param(
  self : AnalyserNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Multi-output channel splitter (`ChannelSplitterNode`, `1..=32` mono outputs).
pub struct ChannelSplitterNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv num_outputs : Int32
}

///|
pub impl AudioNode for ChannelSplitterNode with fn node_id(self) {
  self.id
}

///|
pub extend ChannelSplitterNode with AudioNode::{node_id}

///|
/// Number of mono output ports (`1..=32`).
pub fn ChannelSplitterNode::number_of_outputs(
  self : ChannelSplitterNode,
) -> Int32 {
  self.num_outputs
}

///|
/// Connect output port `output` of this splitter to input port `input` of `dst`.
pub fn[D : AudioNode] ChannelSplitterNode::connect(
  self : ChannelSplitterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect output port `output` to `dst` and return `dst`.
pub fn[D : AudioNode] ChannelSplitterNode::connect_to(
  self : ChannelSplitterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect output port `output` to modulate `param`.
pub fn ChannelSplitterNode::connect_param(
  self : ChannelSplitterNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn ChannelSplitterNode::disconnect(self : ChannelSplitterNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect all edges originating from output port `output`.
pub fn ChannelSplitterNode::disconnect_output(
  self : ChannelSplitterNode,
  output : Int32,
) -> Unit {
  self.backend.disconnect_output(self.ctx_id, self.id, output)
}

///|
/// Disconnect `(output -> dst:input)`.
pub fn[D : AudioNode] ChannelSplitterNode::disconnect_from(
  self : ChannelSplitterNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Multi-input channel merger (`ChannelMergerNode`, `1..=32` mono inputs -> N-channel output).
pub struct ChannelMergerNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv num_inputs : Int32
}

///|
pub impl AudioNode for ChannelMergerNode with fn node_id(self) {
  self.id
}

///|
pub extend ChannelMergerNode with AudioNode::{node_id}

///|
/// Number of discrete input ports (`1..=32`).
pub fn ChannelMergerNode::number_of_inputs(self : ChannelMergerNode) -> Int32 {
  self.num_inputs
}

///|
/// Connect this `ChannelMergerNode` to `dst`.
pub fn[D : AudioNode] ChannelMergerNode::connect(
  self : ChannelMergerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `ChannelMergerNode` to `dst` and return `dst`.
pub fn[D : AudioNode] ChannelMergerNode::connect_to(
  self : ChannelMergerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `ChannelMergerNode` to modulate `param`.
pub fn ChannelMergerNode::connect_param(
  self : ChannelMergerNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn ChannelMergerNode::disconnect(self : ChannelMergerNode) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] ChannelMergerNode::disconnect_from(
  self : ChannelMergerNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}

///|
/// Live microphone / media stream source node (`MediaStreamAudioSourceNode`).
pub struct MediaStreamAudioSourceNode {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv input_sample_rate : Double
  priv input_channels : Int32
}

///|
pub impl AudioNode for MediaStreamAudioSourceNode with fn node_id(self) {
  self.id
}

///|
pub extend MediaStreamAudioSourceNode with AudioNode::{node_id}

///|
/// Sample rate of the attached capture stream in Hz.
pub fn MediaStreamAudioSourceNode::sample_rate(
  self : MediaStreamAudioSourceNode,
) -> Double {
  self.input_sample_rate
}

///|
/// Channel count of the attached capture stream.
pub fn MediaStreamAudioSourceNode::channels(
  self : MediaStreamAudioSourceNode,
) -> Int32 {
  self.input_channels
}

///|
/// W3C `AudioNode.numberOfInputs` (`0` for source nodes).
pub fn MediaStreamAudioSourceNode::number_of_inputs(
  _self : MediaStreamAudioSourceNode,
) -> Int32 {
  0
}

///|
/// W3C `AudioNode.numberOfOutputs` (`1`).
pub fn MediaStreamAudioSourceNode::number_of_outputs(
  _self : MediaStreamAudioSourceNode,
) -> Int32 {
  1
}

///|
/// W3C `AudioNode.channelCount`.
pub fn MediaStreamAudioSourceNode::channel_count(
  self : MediaStreamAudioSourceNode,
) -> Int32 {
  self.input_channels
}

///|
/// Connect this `MediaStreamAudioSourceNode` to `dst`.
pub fn[D : AudioNode] MediaStreamAudioSourceNode::connect(
  self : MediaStreamAudioSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
}

///|
/// Connect this `MediaStreamAudioSourceNode` to `dst` and return `dst`.
pub fn[D : AudioNode] MediaStreamAudioSourceNode::connect_to(
  self : MediaStreamAudioSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> D {
  self.backend.connect_node(self.ctx_id, self.id, dst.node_id(), output, input)
  dst
}

///|
/// Connect this `MediaStreamAudioSourceNode` to modulate `param`.
pub fn MediaStreamAudioSourceNode::connect_param(
  self : MediaStreamAudioSourceNode,
  param : AudioParam,
  output~ : Int32 = 0,
) -> Unit {
  self.backend.connect_param(self.ctx_id, self.id, param.id, output)
}

///|
/// Disconnect all outgoing connections.
pub fn MediaStreamAudioSourceNode::disconnect(
  self : MediaStreamAudioSourceNode,
) -> Unit {
  self.backend.disconnect_all(self.ctx_id, self.id)
}

///|
/// Disconnect from `dst`.
pub fn[D : AudioNode] MediaStreamAudioSourceNode::disconnect_from(
  self : MediaStreamAudioSourceNode,
  dst : D,
  output~ : Int32 = 0,
  input~ : Int32 = 0,
) -> Unit {
  self.backend.disconnect_node(
    self.ctx_id,
    self.id,
    dst.node_id(),
    output,
    input,
  )
}
