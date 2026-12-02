///|
/// - **Overlay**: raii-async
///
/// W3C Web Audio 1.1 `BaseAudioContext`, live `AudioContext`, and deterministic
/// `OfflineAudioContext` backed by any `&AudioBackend`.

///|
/// Shared W3C `BaseAudioContext` handle implementing all 16 standard node factories,
/// `AudioListener`, `AudioBuffer`, `PeriodicWave`, and `decode_audio_data`.
pub struct BaseAudioContext {
  priv backend : &AudioBackend
  priv ctx_id : Int32
}

///|
/// Return the underlying backend identifier string.
pub fn BaseAudioContext::backend_name(self : BaseAudioContext) -> String {
  self.backend.backend_name()
}

///|
/// Sample rate of this context in Hz.
pub fn BaseAudioContext::sample_rate(self : BaseAudioContext) -> Double {
  self.backend.context_sample_rate(self.ctx_id)
}

///|
/// Output channel count of this context.
pub fn BaseAudioContext::channels(self : BaseAudioContext) -> Int32 {
  self.backend.context_channels(self.ctx_id)
}

///|
/// Current lifecycle state (`Suspended`, `Running`, `Closed`).
pub fn BaseAudioContext::state(self : BaseAudioContext) -> AudioContextState {
  self.backend.context_state(self.ctx_id)
}

///|
/// Current playback time in seconds.
pub fn BaseAudioContext::current_time(self : BaseAudioContext) -> Double {
  self.backend.context_current_time(self.ctx_id)
}

///|
/// Final destination sink node of this context.
pub fn BaseAudioContext::destination(
  self : BaseAudioContext,
) -> AudioDestinationNode {
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id: self.backend.context_destination_id(self.ctx_id),
  }
}

///|
/// 3D spatial `AudioListener` of this context.
pub fn BaseAudioContext::listener(self : BaseAudioContext) -> AudioListener {
  AudioListener::make(self.backend, self.ctx_id)
}

///|
/// Allocate a new `AudioBuffer`.
pub fn BaseAudioContext::create_buffer(
  self : BaseAudioContext,
  number_of_channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> AudioBuffer raise AudioError {
  ignore(self)
  AudioBuffer::new(number_of_channels~, length~, sample_rate~)
}

///|
/// Create a `PeriodicWave` for custom `OscillatorNode` waveforms.
pub fn BaseAudioContext::create_periodic_wave(
  self : BaseAudioContext,
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization~ : Bool = false,
) -> PeriodicWave raise AudioError {
  ignore(self)
  PeriodicWave::new(real, imag, disable_normalization~)
}

///|
/// Decode encoded audio bytes (WAV on software/native; WAV/MP3/AAC/Ogg/FLAC in browsers) asynchronously.
pub async fn BaseAudioContext::decode_audio_data(
  self : BaseAudioContext,
  data : BytesView,
) -> AudioBuffer raise AudioError {
  suspend_audio(fn(ok, err) {
    self.backend.context_decode_audio_data_cb(self.ctx_id, data, ok, err)
  })
}

///|
/// Synchronously decode encoded audio bytes (WAV or platform-codec formats) resampled to this context's sample rate.
pub fn BaseAudioContext::decode_audio_data_sync(
  self : BaseAudioContext,
  data : BytesView,
) -> AudioBuffer raise AudioError {
  self.backend.context_decode_audio_data_sync(self.ctx_id, data)
}

///|
/// Create a `GainNode`.
pub fn BaseAudioContext::create_gain(self : BaseAudioContext) -> GainNode {
  let id = self.backend.create_gain(self.ctx_id)
  let big = 3.4028234663852886e38
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    gain_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "gain"),
      1.0,
      -big,
      big,
    ),
  }
}

///|
/// Create a `ConstantSourceNode`.
pub fn BaseAudioContext::create_constant_source(
  self : BaseAudioContext,
) -> ConstantSourceNode {
  let id = self.backend.create_constant_source(self.ctx_id)
  let big = 3.4028234663852886e38
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    offset_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "offset"),
      1.0,
      -big,
      big,
    ),
  }
}

///|
/// Create an `OscillatorNode`.
pub fn BaseAudioContext::create_oscillator(
  self : BaseAudioContext,
) -> OscillatorNode {
  let id = self.backend.create_oscillator(self.ctx_id)
  let nyq = self.sample_rate() * 0.5
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    freq_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "frequency"),
      440.0,
      -nyq,
      nyq,
    ),
    detune_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "detune"),
      0.0,
      -153600.0,
      153600.0,
    ),
  }
}

///|
/// Create an `AudioBufferSourceNode`.
pub fn BaseAudioContext::create_buffer_source(
  self : BaseAudioContext,
) -> AudioBufferSourceNode {
  let id = self.backend.create_buffer_source(self.ctx_id)
  let big = 3.4028234663852886e38
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    playback_rate_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "playbackRate"),
      1.0,
      -big,
      big,
    ),
    detune_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "detune"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Create a `BiquadFilterNode`.
pub fn BaseAudioContext::create_biquad_filter(
  self : BaseAudioContext,
) -> BiquadFilterNode {
  let id = self.backend.create_biquad_filter(self.ctx_id)
  let nyq = self.sample_rate() * 0.5
  let big = 3.4028234663852886e38
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    freq_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "frequency"),
      350.0,
      0.0,
      nyq,
    ),
    detune_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "detune"),
      0.0,
      -big,
      big,
    ),
    q_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "Q"),
      1.0,
      -big,
      big,
    ),
    gain_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "gain"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Create an `IIRFilterNode`.
pub fn BaseAudioContext::create_iir_filter(
  self : BaseAudioContext,
  feedforward : ArrayView[Double],
  feedback : ArrayView[Double],
) -> IIRFilterNode raise AudioError {
  let id = self.backend.create_iir_filter(self.ctx_id, feedforward, feedback)
  { backend: self.backend, ctx_id: self.ctx_id, id, }
}

///|
/// Create a `DelayNode`.
pub fn BaseAudioContext::create_delay(
  self : BaseAudioContext,
  max_delay_time~ : Double = 1.0,
) -> DelayNode raise AudioError {
  let id = self.backend.create_delay(self.ctx_id, max_delay_time)
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    delay_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "delayTime"),
      0.0,
      0.0,
      max_delay_time,
    ),
    max_delay_s: max_delay_time,
  }
}

///|
/// Create a `WaveShaperNode`.
pub fn BaseAudioContext::create_wave_shaper(
  self : BaseAudioContext,
) -> WaveShaperNode {
  let id = self.backend.create_wave_shaper(self.ctx_id)
  { backend: self.backend, ctx_id: self.ctx_id, id, }
}

///|
/// Create a `ConvolverNode`.
pub fn BaseAudioContext::create_convolver(
  self : BaseAudioContext,
) -> ConvolverNode {
  let id = self.backend.create_convolver(self.ctx_id)
  { backend: self.backend, ctx_id: self.ctx_id, id, }
}

///|
/// Create a `StereoPannerNode`.
pub fn BaseAudioContext::create_stereo_panner(
  self : BaseAudioContext,
) -> StereoPannerNode {
  let id = self.backend.create_stereo_panner(self.ctx_id)
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    pan_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "pan"),
      0.0,
      -1.0,
      1.0,
    ),
  }
}

///|
/// Create a 3D `PannerNode`.
pub fn BaseAudioContext::create_panner(self : BaseAudioContext) -> PannerNode {
  let id = self.backend.create_panner(self.ctx_id)
  let big = 3.4028234663852886e38
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    pos_x: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "positionX"),
      0.0,
      -big,
      big,
    ),
    pos_y: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "positionY"),
      0.0,
      -big,
      big,
    ),
    pos_z: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "positionZ"),
      0.0,
      -big,
      big,
    ),
    ori_x: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "orientationX"),
      1.0,
      -big,
      big,
    ),
    ori_y: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "orientationY"),
      0.0,
      -big,
      big,
    ),
    ori_z: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "orientationZ"),
      0.0,
      -big,
      big,
    ),
  }
}

///|
/// Create a `DynamicsCompressorNode`.
pub fn BaseAudioContext::create_dynamics_compressor(
  self : BaseAudioContext,
) -> DynamicsCompressorNode {
  let id = self.backend.create_dynamics_compressor(self.ctx_id)
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    threshold_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "threshold"),
      -24.0,
      -100.0,
      0.0,
    ),
    knee_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "knee"),
      30.0,
      0.0,
      40.0,
    ),
    ratio_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "ratio"),
      12.0,
      1.0,
      20.0,
    ),
    attack_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "attack"),
      0.003,
      0.0,
      1.0,
    ),
    release_p: AudioParam::make(
      self.backend,
      self.ctx_id,
      self.backend.node_param_id(self.ctx_id, id, "release"),
      0.25,
      0.0,
      1.0,
    ),
  }
}

///|
/// Create an `AnalyserNode`.
pub fn BaseAudioContext::create_analyser(
  self : BaseAudioContext,
) -> AnalyserNode {
  let id = self.backend.create_analyser(self.ctx_id)
  { backend: self.backend, ctx_id: self.ctx_id, id, }
}

///|
/// Create a `ChannelSplitterNode`.
pub fn BaseAudioContext::create_channel_splitter(
  self : BaseAudioContext,
  number_of_outputs~ : Int32 = 6,
) -> ChannelSplitterNode raise AudioError {
  let id = self.backend.create_channel_splitter(self.ctx_id, number_of_outputs)
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    num_outputs: number_of_outputs,
  }
}

///|
/// Create a `ChannelMergerNode`.
pub fn BaseAudioContext::create_channel_merger(
  self : BaseAudioContext,
  number_of_inputs~ : Int32 = 6,
) -> ChannelMergerNode raise AudioError {
  let id = self.backend.create_channel_merger(self.ctx_id, number_of_inputs)
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    num_inputs: number_of_inputs,
  }
}

///|
/// Create a `MediaStreamAudioSourceNode` pulling captured audio from `stream`.
pub fn BaseAudioContext::create_media_stream_source(
  self : BaseAudioContext,
  stream : &AudioInputStreamHandle,
) -> MediaStreamAudioSourceNode raise AudioError {
  let id = self.backend.create_media_stream_source(self.ctx_id, stream)
  let raw_sr = stream.sample_rate()
  let input_sample_rate = if is_finite_d(raw_sr) && raw_sr > 0.0 {
    raw_sr
  } else {
    self.sample_rate()
  }
  let raw_ch = stream.channels()
  let input_channels = if raw_ch < 1 {
    1
  } else if raw_ch > 32 {
    32
  } else {
    raw_ch
  }
  {
    backend: self.backend,
    ctx_id: self.ctx_id,
    id,
    input_sample_rate,
    input_channels,
  }
}

///|
/// Query a node's channel count.
pub fn[N : AudioNode] BaseAudioContext::channel_count(
  self : BaseAudioContext,
  node : N,
) -> Int32 {
  self.backend.node_channel_count(self.ctx_id, node.node_id())
}

///|
/// Configure a node's channel count (`1..=32`).
pub fn[N : AudioNode] BaseAudioContext::set_channel_count(
  self : BaseAudioContext,
  node : N,
  count : Int32,
) -> Unit raise AudioError {
  self.backend.node_set_channel_count(self.ctx_id, node.node_id(), count)
}

///|
/// Query a node's `ChannelCountMode`.
pub fn[N : AudioNode] BaseAudioContext::channel_count_mode(
  self : BaseAudioContext,
  node : N,
) -> ChannelCountMode {
  self.backend.node_channel_count_mode(self.ctx_id, node.node_id())
}

///|
/// Configure a node's `ChannelCountMode`.
pub fn[N : AudioNode] BaseAudioContext::set_channel_count_mode(
  self : BaseAudioContext,
  node : N,
  mode : ChannelCountMode,
) -> Unit raise AudioError {
  self.backend.node_set_channel_count_mode(self.ctx_id, node.node_id(), mode)
}

///|
/// Query a node's `ChannelInterpretation`.
pub fn[N : AudioNode] BaseAudioContext::channel_interpretation(
  self : BaseAudioContext,
  node : N,
) -> ChannelInterpretation {
  self.backend.node_channel_interpretation(self.ctx_id, node.node_id())
}

///|
/// Configure a node's `ChannelInterpretation`.
pub fn[N : AudioNode] BaseAudioContext::set_channel_interpretation(
  self : BaseAudioContext,
  node : N,
  interp : ChannelInterpretation,
) -> Unit raise AudioError {
  self.backend.node_set_channel_interpretation(
    self.ctx_id,
    node.node_id(),
    interp,
  )
}

// ============================================================================
// Live W3C AudioContext
// ============================================================================

///|
/// Live real-time W3C `AudioContext`.
pub struct AudioContext {
  priv base : BaseAudioContext
}

///|
/// Create a live `AudioContext` over `backend`, `driver`, or the headless default `SoftwareAudioBackend`.
pub fn AudioContext::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
  latency_hint? : AudioLatencyCategory,
  driver? : &AudioOutputDriver,
  codec? : &AudioCodecDriver,
  input_driver? : &AudioInputDriver,
  backend? : &AudioBackend,
) -> AudioContext raise AudioError {
  let resolved : &AudioBackend = match backend {
    Some(b) => b
    None =>
      match driver {
        Some(d) => SoftwareAudioBackend::new(d, codec?, input_driver?)
        None => SoftwareAudioBackend::headless(codec?, input_driver?)
      }
  }
  let ctx_id = resolved.create_live_context(sample_rate, channels)
  if latency_hint is Some(h) {
    resolved.context_set_latency_hint(ctx_id, h)
  }
  { base: { backend: resolved, ctx_id, }, }
}

///|
/// Borrow the underlying `BaseAudioContext`.
pub fn AudioContext::as_base(self : AudioContext) -> BaseAudioContext {
  self.base
}

///|
/// Backend name backing this context.
pub fn AudioContext::backend_name(self : AudioContext) -> String {
  self.base.backend_name()
}

///|
/// Sample rate in Hz.
pub fn AudioContext::sample_rate(self : AudioContext) -> Double {
  self.base.sample_rate()
}

///|
/// Output channel count.
pub fn AudioContext::channels(self : AudioContext) -> Int32 {
  self.base.channels()
}

///|
/// Current `AudioContextState`.
pub fn AudioContext::state(self : AudioContext) -> AudioContextState {
  self.base.state()
}

///|
/// Current audio playback clock time in seconds.
pub fn AudioContext::current_time(self : AudioContext) -> Double {
  self.base.current_time()
}

///|
/// Estimated base processing latency in seconds.
pub fn AudioContext::base_latency(self : AudioContext) -> Double {
  self.base.backend.context_base_latency(self.base.ctx_id)
}

///|
/// Estimated hardware output latency in seconds.
pub fn AudioContext::output_latency(self : AudioContext) -> Double {
  self.base.backend.context_output_latency(self.base.ctx_id)
}

///|
/// Return the current `AudioTimestamp` snapshot.
pub fn AudioContext::get_output_timestamp(
  self : AudioContext,
) -> AudioTimestamp {
  let t = self.current_time()
  { context_time: t, performance_time: t * 1000.0, }
}

///|
/// Destination sink node.
pub fn AudioContext::destination(self : AudioContext) -> AudioDestinationNode {
  self.base.destination()
}

///|
/// 3D spatial `AudioListener`.
pub fn AudioContext::listener(self : AudioContext) -> AudioListener {
  self.base.listener()
}

///|
/// Pump up to `max_quanta` render quanta into the underlying live output stream.
pub fn AudioContext::pump(
  self : AudioContext,
  max_quanta~ : Int32 = 8,
) -> Int32 {
  self.base.backend.context_pump(self.base.ctx_id, max_quanta)
}

///|
/// Pump live output hardware guided by the adaptive jitter-shield watermark.
pub fn AudioContext::pump_adaptive(
  self : AudioContext,
  max_quanta~ : Int32 = 32,
) -> Int32 {
  self.base.backend.context_pump_adaptive(self.base.ctx_id, max_quanta)
}

///|
/// Configure the W3C latency hint category for adaptive output buffering.
pub fn AudioContext::set_latency_hint(
  self : AudioContext,
  hint : AudioLatencyCategory,
) -> Unit {
  self.base.backend.context_set_latency_hint(self.base.ctx_id, hint)
}

///|
/// Suspend playback asynchronously.
pub async fn AudioContext::suspend(
  self : AudioContext,
) -> Unit raise AudioError {
  suspend_audio(fn(ok, err) {
    self.base.backend.context_set_state_cb(
      self.base.ctx_id,
      Suspended,
      fn() { ok(()) },
      err,
    )
  })
}

///|
/// Resume playback asynchronously.
pub async fn AudioContext::resume_(
  self : AudioContext,
) -> Unit raise AudioError {
  suspend_audio(fn(ok, err) {
    self.base.backend.context_set_state_cb(
      self.base.ctx_id,
      Running,
      fn() { ok(()) },
      err,
    )
  })
}

///|
/// Permanently close this `AudioContext` asynchronously.
pub async fn AudioContext::close(self : AudioContext) -> Unit raise AudioError {
  suspend_audio(fn(ok, err) {
    self.base.backend.context_set_state_cb(
      self.base.ctx_id,
      Closed,
      fn() { ok(()) },
      err,
    )
  })
}

///|
/// Synchronously suspend this `AudioContext` (on synchronous backends).
pub fn AudioContext::suspend_sync(self : AudioContext) -> Unit raise AudioError {
  let err_box : Ref[AudioError?] = { val: None, }
  self.base.backend.context_set_state_cb(
    self.base.ctx_id,
    Suspended,
    fn() { () },
    fn(e) { err_box.val = Some(e) },
  )
  if err_box.val is Some(e) {
    raise e
  }
}

///|
/// Synchronously resume this `AudioContext` (on synchronous backends).
pub fn AudioContext::resume_sync(self : AudioContext) -> Unit raise AudioError {
  let err_box : Ref[AudioError?] = { val: None, }
  self.base.backend.context_set_state_cb(
    self.base.ctx_id,
    Running,
    fn() { () },
    fn(e) { err_box.val = Some(e) },
  )
  if err_box.val is Some(e) {
    raise e
  }
}

///|
/// Synchronously close and destroy this `AudioContext`.
pub fn AudioContext::close_sync(self : AudioContext) -> Unit {
  self.base.backend.destroy_context(self.base.ctx_id)
}

///|
/// Decode encoded audio bytes asynchronously.
pub async fn AudioContext::decode_audio_data(
  self : AudioContext,
  data : BytesView,
) -> AudioBuffer raise AudioError {
  self.base.decode_audio_data(data)
}

///|
/// Create an `AudioBuffer`.
pub fn AudioContext::create_buffer(
  self : AudioContext,
  number_of_channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> AudioBuffer raise AudioError {
  self.base.create_buffer(number_of_channels, length, sample_rate)
}

///|
/// Create a `PeriodicWave`.
pub fn AudioContext::create_periodic_wave(
  self : AudioContext,
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization~ : Bool = false,
) -> PeriodicWave raise AudioError {
  self.base.create_periodic_wave(real, imag, disable_normalization~)
}

///|
/// Create a `GainNode`.
pub fn AudioContext::create_gain(self : AudioContext) -> GainNode {
  self.base.create_gain()
}

///|
/// Create a `ConstantSourceNode`.
pub fn AudioContext::create_constant_source(
  self : AudioContext,
) -> ConstantSourceNode {
  self.base.create_constant_source()
}

///|
/// Create an `OscillatorNode`.
pub fn AudioContext::create_oscillator(self : AudioContext) -> OscillatorNode {
  self.base.create_oscillator()
}

///|
/// Create an `AudioBufferSourceNode`.
pub fn AudioContext::create_buffer_source(
  self : AudioContext,
) -> AudioBufferSourceNode {
  self.base.create_buffer_source()
}

///|
/// Create a `BiquadFilterNode`.
pub fn AudioContext::create_biquad_filter(
  self : AudioContext,
) -> BiquadFilterNode {
  self.base.create_biquad_filter()
}

///|
/// Create an `IIRFilterNode`.
pub fn AudioContext::create_iir_filter(
  self : AudioContext,
  feedforward : ArrayView[Double],
  feedback : ArrayView[Double],
) -> IIRFilterNode raise AudioError {
  self.base.create_iir_filter(feedforward, feedback)
}

///|
/// Create a `DelayNode`.
pub fn AudioContext::create_delay(
  self : AudioContext,
  max_delay_time~ : Double = 1.0,
) -> DelayNode raise AudioError {
  self.base.create_delay(max_delay_time~)
}

///|
/// Create a `WaveShaperNode`.
pub fn AudioContext::create_wave_shaper(self : AudioContext) -> WaveShaperNode {
  self.base.create_wave_shaper()
}

///|
/// Create a `ConvolverNode`.
pub fn AudioContext::create_convolver(self : AudioContext) -> ConvolverNode {
  self.base.create_convolver()
}

///|
/// Create a `StereoPannerNode`.
pub fn AudioContext::create_stereo_panner(
  self : AudioContext,
) -> StereoPannerNode {
  self.base.create_stereo_panner()
}

///|
/// Create a 3D `PannerNode`.
pub fn AudioContext::create_panner(self : AudioContext) -> PannerNode {
  self.base.create_panner()
}

///|
/// Create a `DynamicsCompressorNode`.
pub fn AudioContext::create_dynamics_compressor(
  self : AudioContext,
) -> DynamicsCompressorNode {
  self.base.create_dynamics_compressor()
}

///|
/// Create an `AnalyserNode`.
pub fn AudioContext::create_analyser(self : AudioContext) -> AnalyserNode {
  self.base.create_analyser()
}

///|
/// Create a `ChannelSplitterNode`.
pub fn AudioContext::create_channel_splitter(
  self : AudioContext,
  number_of_outputs~ : Int32 = 6,
) -> ChannelSplitterNode raise AudioError {
  self.base.create_channel_splitter(number_of_outputs~)
}

///|
/// Create a `ChannelMergerNode`.
pub fn AudioContext::create_channel_merger(
  self : AudioContext,
  number_of_inputs~ : Int32 = 6,
) -> ChannelMergerNode raise AudioError {
  self.base.create_channel_merger(number_of_inputs~)
}

///|
/// Create a `MediaStreamAudioSourceNode` pulling captured audio from `stream`.
pub fn AudioContext::create_media_stream_source(
  self : AudioContext,
  stream : &AudioInputStreamHandle,
) -> MediaStreamAudioSourceNode raise AudioError {
  self.base.create_media_stream_source(stream)
}

// ============================================================================
// Deterministic W3C OfflineAudioContext
// ============================================================================

///|
/// Deterministic offline rendering W3C `OfflineAudioContext`.
pub struct OfflineAudioContext {
  priv base : BaseAudioContext
  priv total_length : Int32
}

///|
/// Construct an `OfflineAudioContext` rendering `length` frames across `number_of_channels` at `sample_rate` Hz.
pub fn OfflineAudioContext::new(
  number_of_channels~ : Int32,
  length~ : Int32,
  sample_rate~ : Double,
  codec? : &AudioCodecDriver,
  backend? : &AudioBackend,
) -> OfflineAudioContext raise AudioError {
  let resolved : &AudioBackend = match backend {
    Some(b) => b
    None => SoftwareAudioBackend::headless(codec?)
  }
  let ctx_id = resolved.create_offline_context(
    number_of_channels, length, sample_rate,
  )
  { base: { backend: resolved, ctx_id, }, total_length: length, }
}

///|
/// Borrow the underlying `BaseAudioContext`.
pub fn OfflineAudioContext::as_base(
  self : OfflineAudioContext,
) -> BaseAudioContext {
  self.base
}

///|
/// Configured render length in sample frames.
pub fn OfflineAudioContext::length(self : OfflineAudioContext) -> Int32 {
  self.total_length
}

///|
/// Backend name backing this offline context.
pub fn OfflineAudioContext::backend_name(self : OfflineAudioContext) -> String {
  self.base.backend_name()
}

///|
/// Sample rate in Hz.
pub fn OfflineAudioContext::sample_rate(self : OfflineAudioContext) -> Double {
  self.base.sample_rate()
}

///|
/// Output channel count.
pub fn OfflineAudioContext::channels(self : OfflineAudioContext) -> Int32 {
  self.base.channels()
}

///|
/// Current lifecycle state.
pub fn OfflineAudioContext::state(
  self : OfflineAudioContext,
) -> AudioContextState {
  self.base.state()
}

///|
/// Current rendered clock time in seconds.
pub fn OfflineAudioContext::current_time(self : OfflineAudioContext) -> Double {
  self.base.current_time()
}

///|
/// Destination sink node.
pub fn OfflineAudioContext::destination(
  self : OfflineAudioContext,
) -> AudioDestinationNode {
  self.base.destination()
}

///|
/// 3D spatial `AudioListener`.
pub fn OfflineAudioContext::listener(
  self : OfflineAudioContext,
) -> AudioListener {
  self.base.listener()
}

///|
/// Render the entire offline audio graph asynchronously and return the resulting `AudioBuffer`.
pub async fn OfflineAudioContext::start_rendering(
  self : OfflineAudioContext,
) -> AudioBuffer raise AudioError {
  suspend_audio(fn(ok, err) {
    self.base.backend.context_start_rendering_cb(self.base.ctx_id, ok, err)
  })
}

///|
/// Synchronously render the offline audio graph (for synchronous/software backends).
pub fn OfflineAudioContext::start_rendering_sync(
  self : OfflineAudioContext,
) -> AudioBuffer raise AudioError {
  let out_box : Ref[AudioBuffer?] = { val: None, }
  let err_box : Ref[AudioError?] = { val: None, }
  self.base.backend.context_start_rendering_cb(
    self.base.ctx_id,
    fn(b) { out_box.val = Some(b) },
    fn(e) { err_box.val = Some(e) },
  )
  match (out_box.val, err_box.val) {
    (Some(buf), _) => buf
    (_, Some(e)) => raise e
    _ =>
      raise InvalidState(
        "start_rendering_sync requires a synchronous backend; use async start_rendering() on browser backends",
      )
  }
}

///|
/// Decode encoded audio bytes asynchronously.
pub async fn OfflineAudioContext::decode_audio_data(
  self : OfflineAudioContext,
  data : BytesView,
) -> AudioBuffer raise AudioError {
  self.base.decode_audio_data(data)
}

///|
/// Create an `AudioBuffer`.
pub fn OfflineAudioContext::create_buffer(
  self : OfflineAudioContext,
  number_of_channels : Int32,
  length : Int32,
  sample_rate : Double,
) -> AudioBuffer raise AudioError {
  self.base.create_buffer(number_of_channels, length, sample_rate)
}

///|
/// Create a `PeriodicWave`.
pub fn OfflineAudioContext::create_periodic_wave(
  self : OfflineAudioContext,
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization~ : Bool = false,
) -> PeriodicWave raise AudioError {
  self.base.create_periodic_wave(real, imag, disable_normalization~)
}

///|
/// Create a `GainNode`.
pub fn OfflineAudioContext::create_gain(self : OfflineAudioContext) -> GainNode {
  self.base.create_gain()
}

///|
/// Create a `ConstantSourceNode`.
pub fn OfflineAudioContext::create_constant_source(
  self : OfflineAudioContext,
) -> ConstantSourceNode {
  self.base.create_constant_source()
}

///|
/// Create an `OscillatorNode`.
pub fn OfflineAudioContext::create_oscillator(
  self : OfflineAudioContext,
) -> OscillatorNode {
  self.base.create_oscillator()
}

///|
/// Create an `AudioBufferSourceNode`.
pub fn OfflineAudioContext::create_buffer_source(
  self : OfflineAudioContext,
) -> AudioBufferSourceNode {
  self.base.create_buffer_source()
}

///|
/// Create a `BiquadFilterNode`.
pub fn OfflineAudioContext::create_biquad_filter(
  self : OfflineAudioContext,
) -> BiquadFilterNode {
  self.base.create_biquad_filter()
}

///|
/// Create an `IIRFilterNode`.
pub fn OfflineAudioContext::create_iir_filter(
  self : OfflineAudioContext,
  feedforward : ArrayView[Double],
  feedback : ArrayView[Double],
) -> IIRFilterNode raise AudioError {
  self.base.create_iir_filter(feedforward, feedback)
}

///|
/// Create a `DelayNode`.
pub fn OfflineAudioContext::create_delay(
  self : OfflineAudioContext,
  max_delay_time~ : Double = 1.0,
) -> DelayNode raise AudioError {
  self.base.create_delay(max_delay_time~)
}

///|
/// Create a `WaveShaperNode`.
pub fn OfflineAudioContext::create_wave_shaper(
  self : OfflineAudioContext,
) -> WaveShaperNode {
  self.base.create_wave_shaper()
}

///|
/// Create a `ConvolverNode`.
pub fn OfflineAudioContext::create_convolver(
  self : OfflineAudioContext,
) -> ConvolverNode {
  self.base.create_convolver()
}

///|
/// Create a `StereoPannerNode`.
pub fn OfflineAudioContext::create_stereo_panner(
  self : OfflineAudioContext,
) -> StereoPannerNode {
  self.base.create_stereo_panner()
}

///|
/// Create a 3D `PannerNode`.
pub fn OfflineAudioContext::create_panner(
  self : OfflineAudioContext,
) -> PannerNode {
  self.base.create_panner()
}

///|
/// Create a `DynamicsCompressorNode`.
pub fn OfflineAudioContext::create_dynamics_compressor(
  self : OfflineAudioContext,
) -> DynamicsCompressorNode {
  self.base.create_dynamics_compressor()
}

///|
/// Create an `AnalyserNode`.
pub fn OfflineAudioContext::create_analyser(
  self : OfflineAudioContext,
) -> AnalyserNode {
  self.base.create_analyser()
}

///|
/// Create a `ChannelSplitterNode`.
pub fn OfflineAudioContext::create_channel_splitter(
  self : OfflineAudioContext,
  number_of_outputs~ : Int32 = 6,
) -> ChannelSplitterNode raise AudioError {
  self.base.create_channel_splitter(number_of_outputs~)
}

///|
/// Create a `ChannelMergerNode`.
pub fn OfflineAudioContext::create_channel_merger(
  self : OfflineAudioContext,
  number_of_inputs~ : Int32 = 6,
) -> ChannelMergerNode raise AudioError {
  self.base.create_channel_merger(number_of_inputs~)
}
