///|
/// - **Overlay**: higher-order
///
/// Object-safe W3C Web Audio 1.1 `AudioBackend` trait unifying pure-MoonBit DSP
/// (`AudioGraph`, `SoftwareAudioBackend`), platform hardware drivers
/// (`WebAudioApple`, `WebAudioLinux`, `WebAudioWin32`, `WebAudioAndroid`),
/// and browser Web Audio (`WebAudioBrowser`).

///|
/// Object-safe backend contract backing `AudioContext`, `OfflineAudioContext`,
/// and all W3C `AudioNode` / `AudioParam` handles.
pub(open) trait AudioBackend {
  /// Human-readable backend identifier (e.g. `"software"`, `"coreaudio"`, `"webaudio-browser"`).
  fn backend_name(Self) -> String
  /// Create a live audio context and return its `ctx_id`.
  fn create_live_context(Self, sample_rate : Double, channels : Int32) -> Int32 raise AudioError
  /// Create an offline audio context rendering `length` frames and return its `ctx_id`.
  fn create_offline_context(
    Self,
    channels : Int32,
    length : Int32,
    sample_rate : Double,
  ) -> Int32 raise AudioError
  /// Destroy a context and release backend resources.
  fn destroy_context(Self, ctx_id : Int32) -> Unit
  /// Return the context's sample rate in Hz.
  fn context_sample_rate(Self, ctx_id : Int32) -> Double
  /// Return the context's output channel count.
  fn context_channels(Self, ctx_id : Int32) -> Int32
  /// Return the context's current `AudioContextState`.
  fn context_state(Self, ctx_id : Int32) -> AudioContextState
  /// Return the context's current playback time in seconds.
  fn context_current_time(Self, ctx_id : Int32) -> Double
  /// Return estimated base processing latency in seconds.
  fn context_base_latency(Self, ctx_id : Int32) -> Double
  /// Return estimated hardware output latency in seconds.
  fn context_output_latency(Self, ctx_id : Int32) -> Double
  /// Return the `AudioDestinationNode` id for `ctx_id`.
  fn context_destination_id(Self, ctx_id : Int32) -> Int32
  /// Pump up to `max_quanta` render quanta to live output hardware (returns frames written).
  fn context_pump(Self, ctx_id : Int32, max_quanta : Int32) -> Int32
  /// Pump live output hardware guided by the adaptive jitter-shield watermark (returns frames written).
  fn context_pump_adaptive(Self, ctx_id : Int32, max_quanta : Int32) -> Int32
  /// Configure the W3C latency hint category for adaptive jitter-shield buffering.
  fn context_set_latency_hint(Self, ctx_id : Int32, hint : AudioLatencyCategory) -> Unit
  /// Synchronously decode encoded audio bytes into an `AudioBuffer` resampled to context sample rate.
  fn context_decode_audio_data_sync(Self, ctx_id : Int32, data : BytesView) -> AudioBuffer raise AudioError
  /// Transition a context to `Suspended`, `Running`, or `Closed` (async callback).
  fn context_set_state_cb(
    Self,
    ctx_id : Int32,
    target : AudioContextState,
    on_ok : () -> Unit,
    on_err : (AudioError) -> Unit,
  ) -> Unit
  /// Render an offline context to an `AudioBuffer` (async callback).
  fn context_start_rendering_cb(
    Self,
    ctx_id : Int32,
    on_ok : (AudioBuffer) -> Unit,
    on_err : (AudioError) -> Unit,
  ) -> Unit
  /// Decode encoded audio bytes into an `AudioBuffer` (async callback).
  fn context_decode_audio_data_cb(
    Self,
    ctx_id : Int32,
    data : BytesView,
    on_ok : (AudioBuffer) -> Unit,
    on_err : (AudioError) -> Unit,
  ) -> Unit

  // Node factories
  /// Create a `GainNode` and return its `node_id`.
  fn create_gain(Self, ctx_id : Int32) -> Int32
  /// Create a `ConstantSourceNode` and return its `node_id`.
  fn create_constant_source(Self, ctx_id : Int32) -> Int32
  /// Create an `OscillatorNode` and return its `node_id`.
  fn create_oscillator(Self, ctx_id : Int32) -> Int32
  /// Create an `AudioBufferSourceNode` and return its `node_id`.
  fn create_buffer_source(Self, ctx_id : Int32) -> Int32
  /// Create a `BiquadFilterNode` and return its `node_id`.
  fn create_biquad_filter(Self, ctx_id : Int32) -> Int32
  /// Create an `IIRFilterNode` and return its `node_id`.
  fn create_iir_filter(
    Self,
    ctx_id : Int32,
    feedforward : ArrayView[Double],
    feedback : ArrayView[Double],
  ) -> Int32 raise AudioError
  /// Create a `DelayNode` with `max_delay_time` seconds and return its `node_id`.
  fn create_delay(Self, ctx_id : Int32, max_delay_time : Double) -> Int32 raise AudioError
  /// Create a `WaveShaperNode` and return its `node_id`.
  fn create_wave_shaper(Self, ctx_id : Int32) -> Int32
  /// Create a `ConvolverNode` and return its `node_id`.
  fn create_convolver(Self, ctx_id : Int32) -> Int32
  /// Create a `StereoPannerNode` and return its `node_id`.
  fn create_stereo_panner(Self, ctx_id : Int32) -> Int32
  /// Create a 3D `PannerNode` and return its `node_id`.
  fn create_panner(Self, ctx_id : Int32) -> Int32
  /// Create a `DynamicsCompressorNode` and return its `node_id`.
  fn create_dynamics_compressor(Self, ctx_id : Int32) -> Int32
  /// Create an `AnalyserNode` and return its `node_id`.
  fn create_analyser(Self, ctx_id : Int32) -> Int32
  /// Create a `ChannelSplitterNode` with `number_of_outputs` and return its `node_id`.
  fn create_channel_splitter(Self, ctx_id : Int32, number_of_outputs : Int32) -> Int32 raise AudioError
  /// Create a `ChannelMergerNode` with `number_of_inputs` and return its `node_id`.
  fn create_channel_merger(Self, ctx_id : Int32, number_of_inputs : Int32) -> Int32 raise AudioError
  /// Create a `MediaStreamAudioSourceNode` pulling from `stream` and return its `node_id`.
  fn create_media_stream_source(
    Self,
    ctx_id : Int32,
    stream : &AudioInputStreamHandle,
  ) -> Int32 raise AudioError

  // Graph routing & AudioNode config
  /// Connect `(src_id, output)` to `(dst_id, input)`.
  fn connect_node(
    Self,
    ctx_id : Int32,
    src_id : Int32,
    dst_id : Int32,
    output : Int32,
    input : Int32,
  ) -> Unit
  /// Connect `(src_id, output)` to modulate `param_id`.
  fn connect_param(
    Self,
    ctx_id : Int32,
    src_id : Int32,
    param_id : Int32,
    output : Int32,
  ) -> Unit
  /// Disconnect all outgoing edges from `src_id`.
  fn disconnect_all(Self, ctx_id : Int32, src_id : Int32) -> Unit
  /// Disconnect all outgoing edges from output port `output` of `src_id`.
  fn disconnect_output(Self, ctx_id : Int32, src_id : Int32, output : Int32) -> Unit
  /// Disconnect edges from `(src_id, output)` to `(dst_id, input)`.
  fn disconnect_node(
    Self,
    ctx_id : Int32,
    src_id : Int32,
    dst_id : Int32,
    output : Int32,
    input : Int32,
  ) -> Unit
  /// Disconnect modulation edges from `(src_id, output)` to `param_id`.
  fn disconnect_param(
    Self,
    ctx_id : Int32,
    src_id : Int32,
    param_id : Int32,
    output : Int32,
  ) -> Unit
  /// Query a node's channel count.
  fn node_channel_count(Self, ctx_id : Int32, node_id : Int32) -> Int32
  /// Set a node's channel count.
  fn node_set_channel_count(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    count : Int32,
  ) -> Unit raise AudioError
  /// Query a node's `ChannelCountMode`.
  fn node_channel_count_mode(Self, ctx_id : Int32, node_id : Int32) -> ChannelCountMode
  /// Set a node's `ChannelCountMode`.
  fn node_set_channel_count_mode(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    mode : ChannelCountMode,
  ) -> Unit raise AudioError
  /// Query a node's `ChannelInterpretation`.
  fn node_channel_interpretation(Self, ctx_id : Int32, node_id : Int32) -> ChannelInterpretation
  /// Set a node's `ChannelInterpretation`.
  fn node_set_channel_interpretation(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    interp : ChannelInterpretation,
  ) -> Unit raise AudioError

  // AudioParam lookup & automation
  /// Resolve an `AudioParam` id belonging to `node_id` by W3C name (`"gain"`, `"frequency"`, ...).
  fn node_param_id(Self, ctx_id : Int32, node_id : Int32, name : String) -> Int32
  /// Resolve an `AudioParam` id belonging to the context's `AudioListener` (`"positionX"`, ...).
  fn listener_param_id(Self, ctx_id : Int32, name : String) -> Int32
  /// Query the current value of `param_id`.
  fn param_get_value(Self, ctx_id : Int32, param_id : Int32) -> Double
  /// Set the intrinsic value of `param_id`.
  fn param_set_value(Self, ctx_id : Int32, param_id : Int32, value : Double) -> Unit
  /// Query the `AutomationRate` of `param_id`.
  fn param_get_automation_rate(Self, ctx_id : Int32, param_id : Int32) -> AutomationRate
  /// Set the `AutomationRate` of `param_id`.
  fn param_set_automation_rate(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    rate : AutomationRate,
  ) -> Unit
  /// Schedule `setValueAtTime(value, start_time)`.
  fn param_set_value_at_time(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    value : Double,
    start_time : Double,
  ) -> Unit raise AudioError
  /// Schedule `linearRampToValueAtTime(value, end_time)`.
  fn param_linear_ramp(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    value : Double,
    end_time : Double,
  ) -> Unit raise AudioError
  /// Schedule `exponentialRampToValueAtTime(value, end_time)`.
  fn param_exponential_ramp(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    value : Double,
    end_time : Double,
  ) -> Unit raise AudioError
  /// Schedule `setTargetAtTime(target, start_time, time_constant)`.
  fn param_set_target(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    target : Double,
    start_time : Double,
    time_constant : Double,
  ) -> Unit raise AudioError
  /// Schedule `setValueCurveAtTime(values, start_time, duration)`.
  fn param_set_value_curve(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    values : ArrayView[Double],
    start_time : Double,
    duration : Double,
  ) -> Unit raise AudioError
  /// Schedule `cancelScheduledValues(cancel_time)`.
  fn param_cancel_scheduled(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    cancel_time : Double,
  ) -> Unit raise AudioError
  /// Schedule `cancelAndHoldAtTime(cancel_time)`.
  fn param_cancel_and_hold(
    Self,
    ctx_id : Int32,
    param_id : Int32,
    cancel_time : Double,
  ) -> Unit raise AudioError

  // Source node scheduling & properties
  /// Start a scheduled source (`OscillatorNode`, `ConstantSourceNode`, `AudioBufferSourceNode`).
  fn source_start(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    when : Double,
    offset : Double,
    has_duration : Bool,
    duration : Double,
  ) -> Unit raise AudioError
  /// Stop a scheduled source at `when` seconds.
  fn source_stop(Self, ctx_id : Int32, node_id : Int32, when : Double) -> Unit raise AudioError
  /// Get `OscillatorNode` waveform type.
  fn osc_get_type(Self, ctx_id : Int32, node_id : Int32) -> OscillatorType
  /// Set `OscillatorNode` waveform type.
  fn osc_set_type(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    osc_type : OscillatorType,
  ) -> Unit
  /// Set a custom `PeriodicWave` on an `OscillatorNode`.
  fn osc_set_periodic_wave(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    wave : PeriodicWave,
  ) -> Unit raise AudioError
  /// Attach or clear an `AudioBuffer` on `AudioBufferSourceNode` or `ConvolverNode`.
  fn node_set_buffer(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    buffer : AudioBuffer?,
  ) -> Unit raise AudioError
  /// Read the attached `AudioBuffer` on `AudioBufferSourceNode` or `ConvolverNode`.
  fn node_get_buffer(Self, ctx_id : Int32, node_id : Int32) -> AudioBuffer?
  /// Get/set `AudioBufferSourceNode` loop flag.
  fn buffer_source_get_loop(Self, ctx_id : Int32, node_id : Int32) -> Bool
  /// Set `AudioBufferSourceNode` loop flag.
  fn buffer_source_set_loop(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    enabled : Bool,
  ) -> Unit
  /// Get `AudioBufferSourceNode` `loopStart` in seconds.
  fn buffer_source_get_loop_start(Self, ctx_id : Int32, node_id : Int32) -> Double
  /// Set `AudioBufferSourceNode` `loopStart` in seconds.
  fn buffer_source_set_loop_start(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    sec : Double,
  ) -> Unit
  /// Get `AudioBufferSourceNode` `loopEnd` in seconds.
  fn buffer_source_get_loop_end(Self, ctx_id : Int32, node_id : Int32) -> Double
  /// Set `AudioBufferSourceNode` `loopEnd` in seconds.
  fn buffer_source_set_loop_end(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    sec : Double,
  ) -> Unit

  // Filter, FX, Spatial, Dynamics, Analyser properties
  /// Get `BiquadFilterNode` filter type.
  fn biquad_get_type(Self, ctx_id : Int32, node_id : Int32) -> BiquadFilterType
  /// Set `BiquadFilterNode` filter type.
  fn biquad_set_type(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    ty : BiquadFilterType,
  ) -> Unit
  /// Evaluate magnitude & phase response for `BiquadFilterNode` or `IIRFilterNode`.
  fn filter_get_frequency_response(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    freq_hz : ArrayView[Float],
    mag_out : FixedArray[Float],
    phase_out : FixedArray[Float],
  ) -> Unit raise AudioError
  /// Set `WaveShaperNode` shaping transfer curve (`None` clears curve).
  fn wave_shaper_set_curve(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    curve : ArrayView[Float]?,
  ) -> Unit raise AudioError
  /// Get `WaveShaperNode` oversampling mode.
  fn wave_shaper_get_oversample(Self, ctx_id : Int32, node_id : Int32) -> OverSampleType
  /// Set `WaveShaperNode` oversampling mode.
  fn wave_shaper_set_oversample(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    mode : OverSampleType,
  ) -> Unit
  /// Get `ConvolverNode` `normalize` flag.
  fn convolver_get_normalize(Self, ctx_id : Int32, node_id : Int32) -> Bool
  /// Set `ConvolverNode` `normalize` flag.
  fn convolver_set_normalize(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    normalize : Bool,
  ) -> Unit
  /// Get `PannerNode` panning model.
  fn panner_get_panning_model(Self, ctx_id : Int32, node_id : Int32) -> PanningModelType
  /// Set `PannerNode` panning model.
  fn panner_set_panning_model(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    model : PanningModelType,
  ) -> Unit
  /// Get `PannerNode` distance model.
  fn panner_get_distance_model(Self, ctx_id : Int32, node_id : Int32) -> DistanceModelType
  /// Set `PannerNode` distance model.
  fn panner_set_distance_model(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    model : DistanceModelType,
  ) -> Unit
  /// Get a scalar numeric property on `PannerNode` (`refDistance`, `maxDistance`, `rolloffFactor`, `coneInnerAngle`, `coneOuterAngle`, `coneOuterGain`).
  fn panner_get_scalar(Self, ctx_id : Int32, node_id : Int32, prop : String) -> Double
  /// Set a scalar numeric property on `PannerNode`.
  fn panner_set_scalar(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    prop : String,
    value : Double,
  ) -> Unit raise AudioError
  /// Return current gain reduction in dB for `DynamicsCompressorNode`.
  fn compressor_reduction(Self, ctx_id : Int32, node_id : Int32) -> Double
  /// Get `AnalyserNode` `fftSize`.
  fn analyser_get_fft_size(Self, ctx_id : Int32, node_id : Int32) -> Int32
  /// Set `AnalyserNode` `fftSize` (power of 2 in `32..=32768`).
  fn analyser_set_fft_size(Self, ctx_id : Int32, node_id : Int32, size : Int32) -> Unit raise AudioError
  /// Get `AnalyserNode` `minDecibels`.
  fn analyser_get_min_decibels(Self, ctx_id : Int32, node_id : Int32) -> Double
  /// Set `AnalyserNode` `minDecibels`.
  fn analyser_set_min_decibels(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    value : Double,
  ) -> Unit raise AudioError
  /// Get `AnalyserNode` `maxDecibels`.
  fn analyser_get_max_decibels(Self, ctx_id : Int32, node_id : Int32) -> Double
  /// Set `AnalyserNode` `maxDecibels`.
  fn analyser_set_max_decibels(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    value : Double,
  ) -> Unit raise AudioError
  /// Get `AnalyserNode` `smoothingTimeConstant`.
  fn analyser_get_smoothing(Self, ctx_id : Int32, node_id : Int32) -> Double
  /// Set `AnalyserNode` `smoothingTimeConstant`.
  fn analyser_set_smoothing(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    value : Double,
  ) -> Unit raise AudioError
  /// Copy float32 time-domain samples from `AnalyserNode`.
  fn analyser_get_float_time(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    out : FixedArray[Float],
  ) -> Unit
  /// Copy unsigned byte time-domain samples from `AnalyserNode`.
  fn analyser_get_byte_time(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    out : FixedArray[Byte],
  ) -> Unit
  /// Copy float32 dB frequency-domain bins from `AnalyserNode`.
  fn analyser_get_float_freq(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    out : FixedArray[Float],
  ) -> Unit
  /// Copy unsigned byte frequency-domain bins from `AnalyserNode`.
  fn analyser_get_byte_freq(
    Self,
    ctx_id : Int32,
    node_id : Int32,
    out : FixedArray[Byte],
  ) -> Unit
}
