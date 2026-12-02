///|
/// Browser JS E2E client compiled with `--target js --release` and executed inside
/// real macOS WebKit `WKWebView` and Windows Microsoft Edge.
/// Installs `globalThis.__mbtWebAudioRunE2E() -> Promise<string>` returning JSON.

///|
extern "js" fn install_e2e_entrypoint(
  run : ((String) -> Unit, (String) -> Unit) -> Unit,
) -> Unit =
  #|(run) => {
  #|  globalThis.__mbtWebAudioRunE2E = () => new Promise((resolve, reject) => {
  #|    run(
  #|      (json) => resolve(json),
  #|      (err) => reject(new Error(err)),
  #|    );
  #|  });
  #|}

///|
async fn render_parity_patch(
  backend : &@WebAudio.AudioBackend,
) -> (Double, Double) raise @WebAudio.AudioError {
  let sr = 48000.0
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=4800,
    sample_rate=sr,
    backend~,
  )
  let osc = ctx.create_oscillator()
  osc.set_type(@WebAudio.OscillatorType::Sine)
  osc.frequency().set_value(440.0)
  let lp = ctx.create_biquad_filter()
  lp.set_type(@WebAudio.BiquadFilterType::Lowpass)
  lp.frequency().set_value(1800.0)
  lp.q().set_value(0.0)
  let pan = ctx.create_stereo_panner()
  pan.pan().set_value(-0.35)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.2)
  let _ = gain.gain().set_value_at_time(0.2, 0.0)
  let _ = gain.gain().linear_ramp_to_value_at_time(0.6, 0.1)
  osc.connect(lp)
  lp.connect(pan)
  pan.connect(gain)
  gain.connect(ctx.destination())
  osc.start(when=0.0)
  let rendered = ctx.start_rendering()
  (
    @conf.rms_f32(rendered.get_channel_data(0)),
    @conf.rms_f32(rendered.get_channel_data(1)),
  )
}

///|
fn main {
  install_e2e_entrypoint(fn(resolve, reject) {
    @WebAudio.run_async_task(async fn() noraise {
      try {
        if !@WebAudioBrowser.is_available() {
          reject("Browser Web Audio API is not available")
          return
        }
        // 1. Run full 14-suite W3C Web Audio 1.1 conformance on real browser WebAudio
        let summary = @conf.run_conformance_suite(fn() {
          @WebAudioBrowser.BrowserAudioBackend::new()
        })

        // 2. Live AudioContext smoke check
        let live_ctx = @WebAudioBrowser.new_audio_context(
          sample_rate=48000.0,
          channels=2,
        )
        let live_sr = live_ctx.sample_rate()
        let live_osc = live_ctx.create_oscillator()
        let live_gain = live_ctx.create_gain()
        live_gain.gain().set_value(0.001)
        live_osc.connect(live_gain)
        live_gain.connect(live_ctx.destination())
        live_ctx.close()
        let live_ok = live_sr > 0.0

        // 3. Differential parity check: BrowserAudioBackend vs SoftwareAudioBackend
        let (br_l, br_r) = render_parity_patch(
          @WebAudioBrowser.BrowserAudioBackend::new(),
        )
        let (sw_l, sw_r) = render_parity_patch(
          @WebAudio.SoftwareAudioBackend::headless(),
        )
        let diff_l = (br_l - sw_l).abs()
        let diff_r = (br_r - sw_r).abs()
        let parity_ok = diff_l < 0.08 && diff_r < 0.08 && br_l > br_r

        let ok = summary.is_ok() && live_ok && parity_ok
        let base_json = summary.to_json_string()
        // Inject live_ok, parity_ok, diff_l, diff_r right before closing '}'
        let prefix = base_json.unsafe_substring(
          start=0,
          end=base_json.length() - 1,
        )
        let extra = ",\"live_ok\":" +
          (if live_ok { "true" } else { "false" }) +
          ",\"parity_ok\":" +
          (if parity_ok { "true" } else { "false" }) +
          ",\"parity_diff_l\":" +
          diff_l.to_string() +
          ",\"parity_diff_r\":" +
          diff_r.to_string() +
          ",\"overall_ok\":" +
          (if ok { "true" } else { "false" }) +
          "}"
        resolve(prefix + extra)
      } catch {
        err => reject("webaudio_js_e2e_client error: " + err.to_string())
      }
    })
  })
}
