///|
/// Cross-Apple E2E suite (runs natively on macOS and cross-compiled on iOS Simulator):
/// 1. Executes all 14/14 W3C Web Audio 1.1 conformance suites on `NativeAudioBackend`.
/// 2. Opens a real CoreAudio `AudioUnit` (`DefaultOutput` on macOS, `RemoteIO` on iOS),
///    enables the lock-free hardware-callback monitor tap, pumps a live 440 Hz tone from
///    `@WebAudio.AudioContext`, waits for the OS render callback to pull frames, and
///    verifies non-silent hardware-rendered audio frames.

///|
test "Apple CoreAudio AudioUnit runs 14/14 W3C conformance and live hardware monitor tap" {
  let summary = @conf.run_conformance_blocking(fn() {
    @native.NativeAudioBackend::new()
  })
  println("apple-coreaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    fail("Apple conformance failed: " + summary.to_json_string())
  }
  assert_eq(summary.passed, 14)
  assert_eq(summary.failed, 0)

  // Live CoreAudio AudioUnit render callback + lock-free monitor tap proof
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
  @native.sleep_ms(140)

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
    "apple-coreaudio-live: {\"backend\":\"\{hw_name}\",\"frames_rendered\":\{rendered_frames},\"monitored_samples\":\{read},\"monitored_rms\":\{mon_rms}}",
  )
  ctx.close_sync()

  assert_true(rendered_frames > 0L)
  assert_true(read > 256)
  assert_true(mon_rms > 0.08)
}
