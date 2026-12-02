///|
/// Android arm64 E2E runner: runs 14/14 W3C Web Audio 1.1 conformance and opens
/// a live `NativeAudioStream` (lazy `dlopen("libaaudio.so")` or pacing fallback).

///|
fn main {
  let summary = @conf.run_conformance_blocking(fn() {
    @native.NativeAudioBackend::new()
  })
  println("android-webaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    abort("Android conformance failed: " + summary.to_json_string())
  }
  try {
    let backend = @native.NativeAudioBackend::new()
    let ctx = @WebAudio.AudioContext::new(
      sample_rate=48000.0,
      channels=2,
      backend~,
    )
    let _ = backend.enable_live_monitor(capacity_frames=48000)
    let osc = ctx.create_oscillator()
    osc.frequency().set_value(440.0)
    let gain = ctx.create_gain()
    gain.gain().set_value(0.25)
    osc.connect(gain)
    gain.connect(ctx.destination())
    osc.start(when=0.0)
    let _ = ctx.pump(max_quanta=32)
    @native.sleep_ms(120)
    let mon = FixedArray::make(4096, Float::from_int(0))
    let read = backend.read_live_monitored_f32(mon)
    println(
      "android-webaudio-live: backend=\{backend.hardware_backend_name()}, monitored=\{read}",
    )
    ctx.close_sync()
  } catch {
    err => abort("Android live audio failed: \{err}")
  }
}
