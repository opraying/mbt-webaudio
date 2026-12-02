# opraying/webaudio

W3C Web Audio 1.1 for MoonBit, on `native` and `js`. The typed API is the same W3C object model on native hardware (`CoreAudio`, `PulseAudio`/`ALSA`, `WASAPI`, `AAudio`) and in the browser (`window.AudioContext` / `OfflineAudioContext`).

Tests and headless tools run deterministically in pure MoonBit with zero FFI and require no audio device.

## Scripts

`./scripts/webaudio-build.sh` is the entry point: `generate`, `check`, and `test`. `./scripts/ci.sh` is the full gate. `./scripts/test-platform-e2e.sh` runs the real hardware and browser W3C conformance suite. `./scripts/new-app.sh` scaffolds an example. Commands and invariants are in `AGENTS.md`.

## Design

`WebAudio` provides the W3C Web Audio 1.1 typed API (`AudioContext`, `OfflineAudioContext`, `AudioBuffer`, `AudioParam`, `PeriodicWave`, `AudioListener`, and all 16 standard nodes) together with a pure-MoonBit 128-frame DSP engine (`AudioGraph`, `SoftwareAudioBackend`) and an open `AudioBackend` / `AudioOutputDriver` contract. `WebAudioPcm` provides pure-MoonBit RIFF/WAVE PCM codecs and streaming cue transport. `WebAudioNative` provides lock-free SPSC hardware output streams over Apple `AudioUnit`, Linux PulseAudio/ALSA (lazy `dlopen`), Windows WASAPI (lazy `LoadLibraryExW`), and Android `AAudio` (lazy `dlopen`). `WebAudioBrowser` delegates directly to browser `window.AudioContext` and `window.OfflineAudioContext` through `opraying/js/WebAudio`.

## Example

`examples/hello` renders a filtered stereo chord offline and encodes a WAV buffer:

```moonbit
fn main {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=4800,
    sample_rate=48000.0,
  ) catch {
    err => abort("\{err}")
  }
  let osc = ctx.create_oscillator()
  osc.set_type(@WebAudio.OscillatorType::Sawtooth)
  osc.frequency().set_value(220.0)
  let filter = ctx.create_biquad_filter()
  filter.set_type(@WebAudio.BiquadFilterType::Lowpass)
  filter.frequency().set_value(1200.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.25)
  osc.connect_to(filter).connect_to(gain).connect(ctx.destination())
  osc.start(when=0.0) catch { err => abort("\{err}") }
  let rendered = ctx.start_rendering_sync() catch { err => abort("\{err}") }
  println("rendered frames=" + rendered.length().to_string())
}
```

## License

Apache-2.0. Copyright the opraying contributors.
