///|
/// Windows WASAPI E2E runner:
/// 1. Runs 14/14 W3C Web Audio 1.1 conformance over `Win32AudioBackend`.
/// 2. Verifies deterministic mock WASAPI ring pump + drain.
/// 3. Opens a live WASAPI stream via `opraying/win32/Audioclient`, pumps a
///    440 Hz sine wave, sleeps 140 ms, and verifies `frames_played > 0UL`.

///|
fn main {
  let summary = @conf.run_conformance_blocking(fn() {
    @win32.Win32AudioBackend::new(mock=true).as_backend()
  })
  println("win32-webaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    abort("Windows conformance failed: " + summary.to_json_string())
  }
  try {
    let mock_backend = @win32.Win32AudioBackend::new(mock=true)
    let mock_ctx = @WebAudio.AudioContext::new(
      sample_rate=48000.0,
      channels=2,
      backend=mock_backend.as_backend(),
    )
    let mosc = mock_ctx.create_oscillator()
    mosc.frequency().set_value(440.0)
    let mgain = mock_ctx.create_gain()
    mgain.gain().set_value(0.25)
    mosc.connect(mgain)
    mgain.connect(mock_ctx.destination())
    mosc.start(when=0.0)
    let mock_pumped = mock_ctx.pump(max_quanta=16)
    let drained_len = match mock_backend.last_stream() {
      Some(s) => s.drain_mock_f32_bytes(mock_pumped).length()
      None => 0
    }
    mock_ctx.close_sync()
    if drained_len <= 0 {
      abort("Windows mock WASAPI ring drain returned 0 bytes")
    }

    let backend = @win32.Win32AudioBackend::new(mock=false)
    let ctx = @WebAudio.AudioContext::new(
      sample_rate=48000.0,
      channels=2,
      backend=backend.as_backend(),
    )
    let osc = ctx.create_oscillator()
    osc.frequency().set_value(440.0)
    let gain = ctx.create_gain()
    gain.gain().set_value(0.25)
    osc.connect(gain)
    gain.connect(ctx.destination())
    osc.start(when=0.0)
    let pumped = ctx.pump(max_quanta=32)
    @Win32Runtime.sleep_gil_released(140U)
    let played = match backend.last_stream() {
      Some(s) => s.frames_played()
      None => 0UL
    }
    println(
      "win32-webaudio-live: backend=\{backend.hardware_backend_name()}, pumped=\{pumped}, frames_played=\{played}, mock_drained_bytes=\{drained_len}",
    )
    ctx.close_sync()
    if played == 0UL {
      abort("Windows WASAPI stream did not report played frames")
    }
  } catch {
    err => abort("Windows live audio failed: \{err}")
  }
}
