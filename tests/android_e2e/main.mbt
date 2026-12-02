///|
/// Android arm64 E2E runner: runs 14/14 W3C Web Audio 1.1 conformance and opens
/// a live `AndroidAudioStream` via `opraying/jni/AndroidMedia` when running on Android.

///|
fn main {
  let summary = @conf.run_conformance_blocking(fn() {
    @android.AndroidAudioBackend::new().as_backend()
  })
  println("android-webaudio-conformance: " + summary.to_json_string())
  if !summary.is_ok() {
    abort("Android conformance failed: " + summary.to_json_string())
  }
  if @android.is_supported() {
    try {
      let backend = @android.AndroidAudioBackend::new()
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
      let rendered = match backend.last_stream() {
        Some(s) => s.frames_rendered()
        None => 0L
      }
      println(
        "android-webaudio-live: backend=\{backend.hardware_backend_name()}, pumped=\{pumped}, rendered=\{rendered}",
      )
      ctx.close_sync()
    } catch {
      err => abort("Android live audio failed: \{err}")
    }
  } else {
    println("android-webaudio-live: skipped (non-Android host)")
  }
}
