///|
/// Linux real-audio E2E test (Ubuntu 24.04 + live PulseAudio daemon + module-null-sink):
/// 1. Runs all 14/14 W3C Web Audio 1.1 conformance suites on `NativeAudioBackend`.
/// 2. Opens a live `NativeAudioStream` over lazy-`dlopen` `libpulse-simple.so.0`,
///    verifies backend is `"pulseaudio"` when `MBT_WEBAUDIO_EXPECT_PULSE=1`,
///    pumps a 440 Hz sine wave, and verifies hardware-written monitor tap RMS > 0.08.

///|
test "Linux PulseAudio runs 14/14 W3C conformance and real pa_simple_write monitor tap" {
  let summary = @conf.run_conformance_blocking(fn() {
    @native.NativeAudioBackend::new()
  })
  println("linux-pulseaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    fail("Linux conformance failed: " + summary.to_json_string())
  }
  assert_eq(summary.passed, 14)
  assert_eq(summary.failed, 0)

  let backend = @native.NativeAudioBackend::new()
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    backend~,
  )
  assert_true(backend.enable_live_monitor(capacity_frames=48000))
  let osc = ctx.create_oscillator()
  osc.set_type(@WebAudio.OscillatorType::Sine)
  osc.frequency().set_value(440.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.25)
  osc.connect(gain)
  gain.connect(ctx.destination())
  osc.start(when=0.0)

  let pumped = ctx.pump(max_quanta=48)
  assert_eq(pumped, 48 * @WebAudio.RENDER_QUANTUM_FRAMES)
  @native.sleep_ms(160)

  let hw_name = backend.hardware_backend_name()
  let mon = FixedArray::make(8192, Float::from_int(0))
  let read = backend.read_live_monitored_f32(mon)
  let slice = FixedArray::makei(read, fn(i) { mon[i] })
  let mon_rms = @conf.rms_f32(slice)
  let rendered_frames = match backend.last_stream() {
    Some(s) => s.frames_rendered()
    None => 0L
  }
  println(
    "linux-pulseaudio-live: {\"backend\":\"\{hw_name}\",\"frames_rendered\":\{rendered_frames},\"monitored_samples\":\{read},\"monitored_rms\":\{mon_rms}}",
  )
  ctx.close_sync()

  if @env.get_env_var("MBT_WEBAUDIO_EXPECT_PULSE") == Some("1") {
    assert_eq(hw_name, "pulseaudio")
  }
  assert_true(rendered_frames > 0L)
  assert_true(read > 256)
  assert_true(mon_rms > 0.08)
}
