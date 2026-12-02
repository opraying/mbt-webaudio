///|
/// - **Overlay**: higher-order
///
/// Native OS hardware `AudioOutputDriver` and `AudioBackend` integrating
/// `NativeAudioStream` with `opraying/webaudio/WebAudio`.

///|
/// Native OS hardware `AudioOutputDriver` creating `NativeAudioStream` instances.
pub struct NativeAudioDriver {
  priv streams : Array[NativeAudioStream]
}

///|
/// Create a `NativeAudioDriver`.
pub fn NativeAudioDriver::new() -> NativeAudioDriver {
  { streams: [], }
}

///|
/// Return the most recently opened `NativeAudioStream`, if any.
pub fn NativeAudioDriver::last_stream(
  self : NativeAudioDriver,
) -> NativeAudioStream? {
  if self.streams.length() == 0 {
    None
  } else {
    Some(self.streams[self.streams.length() - 1])
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for NativeAudioDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @WebAudio.AudioOutputDriver for NativeAudioDriver with fn backend_name(
  self,
) {
  match self.last_stream() {
    Some(s) => s.backend_name()
    None => "native-audio"
  }
}

///|
pub impl @WebAudio.AudioOutputDriver for NativeAudioDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let s = NativeAudioStream::open(sample_rate~, channels~, frames_per_buffer~)
  self.streams.push(s)
  s
}

///|
/// Native W3C `AudioBackend` pairing the pure-MoonBit 128-frame DSP engine
/// with `NativeAudioDriver` hardware audio streams.
pub struct NativeAudioBackend {
  priv driver : NativeAudioDriver
  priv inner : @WebAudio.SoftwareAudioBackend
}

///|
/// Create a `NativeAudioBackend`.
pub fn NativeAudioBackend::new() -> NativeAudioBackend {
  let driver = NativeAudioDriver::new()
  let inner = @WebAudio.SoftwareAudioBackend::new(driver)
  { driver, inner, }
}

///|
/// Return the underlying `NativeAudioDriver`.
pub fn NativeAudioBackend::driver(
  self : NativeAudioBackend,
) -> NativeAudioDriver {
  self.driver
}

///|
/// Return the most recently opened live hardware `NativeAudioStream`, if any.
pub fn NativeAudioBackend::last_stream(
  self : NativeAudioBackend,
) -> NativeAudioStream? {
  self.driver.last_stream()
}

///|
/// Name of the active native hardware backend (e.g. `"coreaudio"`, `"pulseaudio"`).
pub fn NativeAudioBackend::hardware_backend_name(
  self : NativeAudioBackend,
) -> String {
  @WebAudio.AudioOutputDriver::backend_name(self.driver)
}

///|
/// Enable the hardware-callback monitor tap on the most recently opened live stream.
pub fn NativeAudioBackend::enable_live_monitor(
  self : NativeAudioBackend,
  capacity_frames~ : Int32 = 48000,
) -> Bool {
  match self.driver.last_stream() {
    Some(s) => {
      s.enable_monitor(capacity_frames~)
      true
    }
    None => false
  }
}

///|
/// Read monitored float32 samples captured by the OS audio render callback.
pub fn NativeAudioBackend::read_live_monitored_f32(
  self : NativeAudioBackend,
  dst : FixedArray[Float],
) -> Int32 {
  match self.driver.last_stream() {
    Some(s) => s.read_monitored_f32(dst)
    None => 0
  }
}

///|
/// Convenience helper creating a live `@WebAudio.AudioContext` backed by `NativeAudioDriver`.
pub fn default_audio_context(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> @WebAudio.AudioContext raise @WebAudio.AudioError {
  let driver = NativeAudioDriver::new()
  @WebAudio.AudioContext::new(sample_rate~, channels~, driver~)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn backend_name(
  self,
) {
  self.hardware_backend_name()
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_live_context(
  self,
  sample_rate,
  channels,
) {
  @WebAudio.AudioBackend::create_live_context(self.inner, sample_rate, channels)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_offline_context(
  self,
  channels,
  length,
  sample_rate,
) {
  @WebAudio.AudioBackend::create_offline_context(
    self.inner,
    channels,
    length,
    sample_rate,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn destroy_context(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::destroy_context(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_sample_rate(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_sample_rate(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_channels(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_channels(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_state(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_state(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_current_time(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_current_time(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_base_latency(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_base_latency(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_output_latency(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_output_latency(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_destination_id(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::context_destination_id(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_pump(
  self,
  ctx_id,
  max_quanta,
) {
  @WebAudio.AudioBackend::context_pump(self.inner, ctx_id, max_quanta)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_set_state_cb(
  self,
  ctx_id,
  target,
  on_ok,
  on_err,
) {
  @WebAudio.AudioBackend::context_set_state_cb(
    self.inner,
    ctx_id,
    target,
    on_ok,
    on_err,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_start_rendering_cb(
  self,
  ctx_id,
  on_ok,
  on_err,
) {
  @WebAudio.AudioBackend::context_start_rendering_cb(
    self.inner,
    ctx_id,
    on_ok,
    on_err,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn context_decode_audio_data_cb(
  self,
  ctx_id,
  data,
  on_ok,
  on_err,
) {
  @WebAudio.AudioBackend::context_decode_audio_data_cb(
    self.inner,
    ctx_id,
    data,
    on_ok,
    on_err,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_gain(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_gain(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_constant_source(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_constant_source(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_oscillator(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_oscillator(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_buffer_source(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_buffer_source(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_biquad_filter(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_biquad_filter(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_iir_filter(
  self,
  ctx_id,
  ff,
  fb,
) {
  @WebAudio.AudioBackend::create_iir_filter(self.inner, ctx_id, ff, fb)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_delay(
  self,
  ctx_id,
  max_delay_time,
) {
  @WebAudio.AudioBackend::create_delay(self.inner, ctx_id, max_delay_time)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_wave_shaper(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_wave_shaper(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_convolver(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_convolver(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_stereo_panner(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_stereo_panner(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_panner(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_panner(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_dynamics_compressor(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_dynamics_compressor(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_analyser(
  self,
  ctx_id,
) {
  @WebAudio.AudioBackend::create_analyser(self.inner, ctx_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_channel_splitter(
  self,
  ctx_id,
  outputs,
) {
  @WebAudio.AudioBackend::create_channel_splitter(self.inner, ctx_id, outputs)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn create_channel_merger(
  self,
  ctx_id,
  inputs,
) {
  @WebAudio.AudioBackend::create_channel_merger(self.inner, ctx_id, inputs)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn connect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  @WebAudio.AudioBackend::connect_node(
    self.inner,
    ctx_id,
    src_id,
    dst_id,
    output,
    input,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn connect_param(
  self,
  ctx_id,
  src_id,
  param_id,
  output,
) {
  @WebAudio.AudioBackend::connect_param(
    self.inner,
    ctx_id,
    src_id,
    param_id,
    output,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn disconnect_all(
  self,
  ctx_id,
  src_id,
) {
  @WebAudio.AudioBackend::disconnect_all(self.inner, ctx_id, src_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn disconnect_output(
  self,
  ctx_id,
  src_id,
  output,
) {
  @WebAudio.AudioBackend::disconnect_output(self.inner, ctx_id, src_id, output)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn disconnect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output,
  input,
) {
  @WebAudio.AudioBackend::disconnect_node(
    self.inner,
    ctx_id,
    src_id,
    dst_id,
    output,
    input,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn disconnect_param(
  self,
  ctx_id,
  src_id,
  param_id,
  output,
) {
  @WebAudio.AudioBackend::disconnect_param(
    self.inner,
    ctx_id,
    src_id,
    param_id,
    output,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_channel_count(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::node_channel_count(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_set_channel_count(
  self,
  ctx_id,
  node_id,
  count,
) {
  @WebAudio.AudioBackend::node_set_channel_count(
    self.inner,
    ctx_id,
    node_id,
    count,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_set_channel_count_mode(
  self,
  ctx_id,
  node_id,
  mode,
) {
  @WebAudio.AudioBackend::node_set_channel_count_mode(
    self.inner,
    ctx_id,
    node_id,
    mode,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_set_channel_interpretation(
  self,
  ctx_id,
  node_id,
  interp,
) {
  @WebAudio.AudioBackend::node_set_channel_interpretation(
    self.inner,
    ctx_id,
    node_id,
    interp,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_param_id(
  self,
  ctx_id,
  node_id,
  name,
) {
  @WebAudio.AudioBackend::node_param_id(self.inner, ctx_id, node_id, name)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn listener_param_id(
  self,
  ctx_id,
  name,
) {
  @WebAudio.AudioBackend::listener_param_id(self.inner, ctx_id, name)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_get_value(
  self,
  ctx_id,
  param_id,
) {
  @WebAudio.AudioBackend::param_get_value(self.inner, ctx_id, param_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_set_value(
  self,
  ctx_id,
  param_id,
  value,
) {
  @WebAudio.AudioBackend::param_set_value(self.inner, ctx_id, param_id, value)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_get_automation_rate(
  self,
  ctx_id,
  param_id,
) {
  @WebAudio.AudioBackend::param_get_automation_rate(
    self.inner,
    ctx_id,
    param_id,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_set_automation_rate(
  self,
  ctx_id,
  param_id,
  rate,
) {
  @WebAudio.AudioBackend::param_set_automation_rate(
    self.inner,
    ctx_id,
    param_id,
    rate,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_set_value_at_time(
  self,
  ctx_id,
  param_id,
  value,
  start_time,
) {
  @WebAudio.AudioBackend::param_set_value_at_time(
    self.inner,
    ctx_id,
    param_id,
    value,
    start_time,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_linear_ramp(
  self,
  ctx_id,
  param_id,
  value,
  end_time,
) {
  @WebAudio.AudioBackend::param_linear_ramp(
    self.inner,
    ctx_id,
    param_id,
    value,
    end_time,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_exponential_ramp(
  self,
  ctx_id,
  param_id,
  value,
  end_time,
) {
  @WebAudio.AudioBackend::param_exponential_ramp(
    self.inner,
    ctx_id,
    param_id,
    value,
    end_time,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_set_target(
  self,
  ctx_id,
  param_id,
  target,
  start_time,
  time_constant,
) {
  @WebAudio.AudioBackend::param_set_target(
    self.inner,
    ctx_id,
    param_id,
    target,
    start_time,
    time_constant,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_set_value_curve(
  self,
  ctx_id,
  param_id,
  values,
  start_time,
  duration,
) {
  @WebAudio.AudioBackend::param_set_value_curve(
    self.inner,
    ctx_id,
    param_id,
    values,
    start_time,
    duration,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_cancel_scheduled(
  self,
  ctx_id,
  param_id,
  cancel_time,
) {
  @WebAudio.AudioBackend::param_cancel_scheduled(
    self.inner,
    ctx_id,
    param_id,
    cancel_time,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn param_cancel_and_hold(
  self,
  ctx_id,
  param_id,
  cancel_time,
) {
  @WebAudio.AudioBackend::param_cancel_and_hold(
    self.inner,
    ctx_id,
    param_id,
    cancel_time,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn source_start(
  self,
  ctx_id,
  node_id,
  when,
  offset,
  has_duration,
  duration,
) {
  @WebAudio.AudioBackend::source_start(
    self.inner,
    ctx_id,
    node_id,
    when,
    offset,
    has_duration,
    duration,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn source_stop(
  self,
  ctx_id,
  node_id,
  when,
) {
  @WebAudio.AudioBackend::source_stop(self.inner, ctx_id, node_id, when)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn osc_get_type(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::osc_get_type(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn osc_set_type(
  self,
  ctx_id,
  node_id,
  osc_type,
) {
  @WebAudio.AudioBackend::osc_set_type(self.inner, ctx_id, node_id, osc_type)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn osc_set_periodic_wave(
  self,
  ctx_id,
  node_id,
  wave,
) {
  @WebAudio.AudioBackend::osc_set_periodic_wave(
    self.inner,
    ctx_id,
    node_id,
    wave,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_set_buffer(
  self,
  ctx_id,
  node_id,
  buffer,
) {
  @WebAudio.AudioBackend::node_set_buffer(self.inner, ctx_id, node_id, buffer)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn node_get_buffer(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::node_get_buffer(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn buffer_source_get_loop(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::buffer_source_get_loop(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn buffer_source_set_loop(
  self,
  ctx_id,
  node_id,
  enabled,
) {
  @WebAudio.AudioBackend::buffer_source_set_loop(
    self.inner,
    ctx_id,
    node_id,
    enabled,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn buffer_source_get_loop_start(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::buffer_source_get_loop_start(
    self.inner,
    ctx_id,
    node_id,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn buffer_source_set_loop_start(
  self,
  ctx_id,
  node_id,
  sec,
) {
  @WebAudio.AudioBackend::buffer_source_set_loop_start(
    self.inner,
    ctx_id,
    node_id,
    sec,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn buffer_source_get_loop_end(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::buffer_source_get_loop_end(
    self.inner,
    ctx_id,
    node_id,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn buffer_source_set_loop_end(
  self,
  ctx_id,
  node_id,
  sec,
) {
  @WebAudio.AudioBackend::buffer_source_set_loop_end(
    self.inner,
    ctx_id,
    node_id,
    sec,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn biquad_get_type(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::biquad_get_type(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn biquad_set_type(
  self,
  ctx_id,
  node_id,
  ty,
) {
  @WebAudio.AudioBackend::biquad_set_type(self.inner, ctx_id, node_id, ty)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn filter_get_frequency_response(
  self,
  ctx_id,
  node_id,
  freq_hz,
  mag_out,
  phase_out,
) {
  @WebAudio.AudioBackend::filter_get_frequency_response(
    self.inner,
    ctx_id,
    node_id,
    freq_hz,
    mag_out,
    phase_out,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn wave_shaper_set_curve(
  self,
  ctx_id,
  node_id,
  curve,
) {
  @WebAudio.AudioBackend::wave_shaper_set_curve(
    self.inner,
    ctx_id,
    node_id,
    curve,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn wave_shaper_get_oversample(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::wave_shaper_get_oversample(
    self.inner,
    ctx_id,
    node_id,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn wave_shaper_set_oversample(
  self,
  ctx_id,
  node_id,
  mode,
) {
  @WebAudio.AudioBackend::wave_shaper_set_oversample(
    self.inner,
    ctx_id,
    node_id,
    mode,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn convolver_get_normalize(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::convolver_get_normalize(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn convolver_set_normalize(
  self,
  ctx_id,
  node_id,
  normalize,
) {
  @WebAudio.AudioBackend::convolver_set_normalize(
    self.inner,
    ctx_id,
    node_id,
    normalize,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn panner_get_panning_model(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::panner_get_panning_model(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn panner_set_panning_model(
  self,
  ctx_id,
  node_id,
  model,
) {
  @WebAudio.AudioBackend::panner_set_panning_model(
    self.inner,
    ctx_id,
    node_id,
    model,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn panner_get_distance_model(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::panner_get_distance_model(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn panner_set_distance_model(
  self,
  ctx_id,
  node_id,
  model,
) {
  @WebAudio.AudioBackend::panner_set_distance_model(
    self.inner,
    ctx_id,
    node_id,
    model,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn panner_get_scalar(
  self,
  ctx_id,
  node_id,
  prop,
) {
  @WebAudio.AudioBackend::panner_get_scalar(self.inner, ctx_id, node_id, prop)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn panner_set_scalar(
  self,
  ctx_id,
  node_id,
  prop,
  value,
) {
  @WebAudio.AudioBackend::panner_set_scalar(
    self.inner,
    ctx_id,
    node_id,
    prop,
    value,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn compressor_reduction(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::compressor_reduction(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_fft_size(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::analyser_get_fft_size(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_set_fft_size(
  self,
  ctx_id,
  node_id,
  size,
) {
  @WebAudio.AudioBackend::analyser_set_fft_size(
    self.inner,
    ctx_id,
    node_id,
    size,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_min_decibels(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::analyser_get_min_decibels(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_set_min_decibels(
  self,
  ctx_id,
  node_id,
  value,
) {
  @WebAudio.AudioBackend::analyser_set_min_decibels(
    self.inner,
    ctx_id,
    node_id,
    value,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_max_decibels(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::analyser_get_max_decibels(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_set_max_decibels(
  self,
  ctx_id,
  node_id,
  value,
) {
  @WebAudio.AudioBackend::analyser_set_max_decibels(
    self.inner,
    ctx_id,
    node_id,
    value,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_smoothing(
  self,
  ctx_id,
  node_id,
) {
  @WebAudio.AudioBackend::analyser_get_smoothing(self.inner, ctx_id, node_id)
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_set_smoothing(
  self,
  ctx_id,
  node_id,
  value,
) {
  @WebAudio.AudioBackend::analyser_set_smoothing(
    self.inner,
    ctx_id,
    node_id,
    value,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_float_time(
  self,
  ctx_id,
  node_id,
  out,
) {
  @WebAudio.AudioBackend::analyser_get_float_time(
    self.inner,
    ctx_id,
    node_id,
    out,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_byte_time(
  self,
  ctx_id,
  node_id,
  out,
) {
  @WebAudio.AudioBackend::analyser_get_byte_time(
    self.inner,
    ctx_id,
    node_id,
    out,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_float_freq(
  self,
  ctx_id,
  node_id,
  out,
) {
  @WebAudio.AudioBackend::analyser_get_float_freq(
    self.inner,
    ctx_id,
    node_id,
    out,
  )
}

///|
pub impl @WebAudio.AudioBackend for NativeAudioBackend with fn analyser_get_byte_freq(
  self,
  ctx_id,
  node_id,
  out,
) {
  @WebAudio.AudioBackend::analyser_get_byte_freq(
    self.inner,
    ctx_id,
    node_id,
    out,
  )
}
