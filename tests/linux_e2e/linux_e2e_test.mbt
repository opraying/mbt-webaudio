///|
/// Linux real-audio E2E test (Ubuntu 24.04 + live PulseAudio daemon + module-null-sink):
/// 1. Runs all 14/14 W3C Web Audio 1.1 conformance suites on `LinuxAudioBackend`.
/// 2. Opens a live `LinuxAudioStream` via `opraying/linux/Audio` against PulseAudio,
///    verifies backend is `"pulseaudio"` when `MBT_WEBAUDIO_EXPECT_PULSE=1`,
///    pumps a 440 Hz sine wave, and verifies `played_frames > 0UL`.

///|
test "Linux PulseAudio runs 15/15 W3C conformance and live playback via opraying/linux/Audio" {
  let summary = @conf.run_conformance_blocking(fn() {
    @linux_audio.LinuxAudioBackend::new(allow_null_fallback=true).as_backend()
  })
  println("linux-pulseaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    fail("Linux conformance failed: " + summary.to_json_string())
  }
  assert_eq(summary.passed, 15)
  assert_eq(summary.failed, 0)

  let expect_pulse = @env.get_env_var("MBT_WEBAUDIO_EXPECT_PULSE") == Some("1")
  let backend = @linux_audio.LinuxAudioBackend::new(
    allow_null_fallback=!expect_pulse,
  )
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
  assert_true(pumped >= 1024)
  @GLib.usleep(180000UL)

  let hw_name = backend.hardware_backend_name()
  let played_frames = match backend.last_stream() {
    Some(s) => s.played_frames()
    None => 0UL
  }
  println(
    "linux-pulseaudio-live: {\"backend\":\"\{hw_name}\",\"pumped_frames\":\{pumped},\"played_frames\":\{played_frames}}",
  )
  ctx.close_sync()

  if expect_pulse {
    assert_eq(hw_name, "pulseaudio")
  }
  assert_true(played_frames > 0UL)
}
