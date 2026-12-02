///|
/// Cross-Apple E2E suite (runs natively on macOS and cross-compiled on iOS Simulator):
/// 1. Executes all 14/14 W3C Web Audio 1.1 conformance suites on `AppleAudioBackend`.
/// 2. Verifies deterministic offline `AudioToolbox` ring buffer RMS via `render_offline_f32`.
/// 3. Opens a real CoreAudio `AudioUnit` (`DefaultOutput` on macOS, `RemoteIO` on iOS),
///    pumps a live 440 Hz tone from `@WebAudio.AudioContext`, runs the main run loop,
///    and verifies hardware-rendered frames (`frames_rendered() > 0UL`).

///|
test "Apple CoreAudio AudioUnit runs 14/14 W3C conformance, offline RMS, and live hardware playback" {
  let summary = @conf.run_conformance_blocking(fn() {
    @apple.AppleAudioBackend::new(offline=true).as_backend()
  })
  println("apple-coreaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    fail("Apple conformance failed: " + summary.to_json_string())
  }
  assert_eq(summary.passed, 14)
  assert_eq(summary.failed, 0)

  // Deterministic AudioToolbox offline render RMS proof
  let off_backend = @apple.AppleAudioBackend::new(offline=true)
  let off_ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    backend=off_backend.as_backend(),
  )
  let off_osc = off_ctx.create_oscillator()
  off_osc.set_type(@WebAudio.OscillatorType::Sine)
  off_osc.frequency().set_value(440.0)
  let off_gain = off_ctx.create_gain()
  off_gain.gain().set_value(0.25)
  off_osc.connect(off_gain)
  off_gain.connect(off_ctx.destination())
  off_osc.start(when=0.0)
  let off_pumped = off_ctx.pump(max_quanta=48)
  assert_eq(off_pumped, 48 * @WebAudio.RENDER_QUANTUM_FRAMES)
  let off_buf = FixedArray::make(4096 * 2, Float::from_int(0))
  let off_pulled = match off_backend.last_stream() {
    Some(s) => s.render_offline_f32(off_buf, frame_count=4096)
    None => fail("expected offline AppleAudioStream")
  }
  assert_eq(off_pulled, 4096)
  let off_rms = @conf.rms_f32(off_buf)
  off_ctx.close_sync()
  assert_true(off_rms > 0.08)

  // Live CoreAudio AudioUnit render callback proof
  let backend = @apple.AppleAudioBackend::new(offline=false)
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    backend=backend.as_backend(),
  )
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
  for _i = 0; _i < 40; _i = _i + 1 {
    @Objc2Runtime.run_async(async fn() { @Objc2Runtime.sleep_ms(25) })
    let cur = match backend.last_stream() {
      Some(s) => s.frames_rendered()
      None => 0UL
    }
    if cur > 0UL {
      break
    }
  }

  let hw_name = backend.hardware_backend_name()
  let rendered_frames = match backend.last_stream() {
    Some(s) => s.frames_rendered()
    None => 0UL
  }
  println(
    "apple-coreaudio-live: {\"backend\":\"\{hw_name}\",\"offline_rms\":\{off_rms},\"frames_rendered\":\{rendered_frames}}",
  )
  ctx.close_sync()

  assert_eq(hw_name, "coreaudio")
  assert_true(rendered_frames > 0UL)
}
