# opraying/webaudio

Pure-MoonBit W3C Web Audio 1.1 API, 128-frame DSP engine, RIFF/WAVE PCM codecs, and multi-platform audio runtime for `native` and `js`, with zero custom C, Objective-C, or JS FFI. All hardware backends are thin pure-MoonBit adapters built over `opraying/objc2`, `opraying/linux`, `opraying/win32`, `opraying/jni`, and `opraying/js`.

## Supported Targets & Environment

- **Targets**: `native+js` (`WebAudio` and `WebAudioPcm` run on both `native` and `js`; hardware backends target `native` or `js`).
- **Target selection**: Platform dependencies honor `MBT_TARGET` (`macos`, `ios-sim`, `linux`, `windows`, `android`, `js`) when resolving native link flags transitively.

## Packages

- `WebAudio` (`native+js`) — Complete W3C Web Audio 1.1 typed API (`AudioContext`, `OfflineAudioContext`, `BaseAudioContext`, `AudioBuffer`, `AudioParam`, `PeriodicWave`, `AudioListener`, and all 16 standard nodes), pure-MoonBit 128-frame DSP engine (`RENDER_QUANTUM_FRAMES = 128`, `SoftwareAudioBackend`), `AudioBackend` / `AudioOutputDriver` / `AudioInputDriver` traits, `AudioHost` / `AudioSessionRegistry`, and WAV helpers (`decode_wav_bytes`, `encode_audio_buffer_wav`).
- `WebAudioPcm` (`native+js`) — Pure-MoonBit RIFF/WAVE PCM codecs (`decode_wav`, `encode_wav_pcm16`, `encode_wav_f32`), `WavPcm`, `WavPlayer`, `AudioCuePort`, and `PcmError`.
- `WebAudioApple` (`native`) — Apple CoreAudio/AudioToolbox backend (`AppleAudioBackend`, `AppleAudioDriver`, `AppleAudioStream`, `default_audio_context`).
- `WebAudioLinux` (`native`) — Linux PulseAudio/ALSA backend (`LinuxAudioBackend`, `LinuxAudioDriver`, `LinuxAudioStream`, `default_audio_context`).
- `WebAudioWin32` (`native`) — Windows WASAPI backend (`Win32AudioBackend`, `Win32AudioDriver`, `Win32AudioStream`, `default_audio_context`).
- `WebAudioAndroid` (`native`) — Android AAudio/AudioTrack backend (`AndroidAudioBackend`, `AndroidAudioDriver`, `AndroidAudioStream`, `default_audio_context`).
- `WebAudioBrowser` (`js`) — Browser `AudioContext` / `OfflineAudioContext` backend (`BrowserAudioBackend`, `BrowserAudioOutputDriver`, `new_audio_context`, `new_offline_audio_context`, `open_microphone_stream`).

## Usage

Add `opraying/webaudio` to `moon.mod`:

```json
{
  "deps": {
    "opraying/webaudio": "0.5.14"
  }
}
```

Render an offline oscillator + filter + gain graph and encode/decode WAV in pure MoonBit:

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
  let wav = @WebAudio.encode_audio_buffer_wav(rendered) catch { err => abort("\{err}") }
  println("rendered frames=\{rendered.length()} wav_bytes=\{wav.length()}")
}
```

## Runtime & Platform Notes

- **Target Isolation**: Keep shared code on `WebAudio` and `WebAudioPcm` (`native+js`). Gate platform backend imports (`WebAudioApple`, `WebAudioLinux`, `WebAudioWin32`, `WebAudioAndroid`) behind `"native"` platform targets and `WebAudioBrowser` behind `"js"` targets.
- **Deterministic Headless Rendering**: `OfflineAudioContext::start_rendering_sync()` and `SoftwareAudioBackend` run 100% in pure MoonBit with no audio hardware required.
- **Real-Time Audio Safety**: Platform backends stream PCM over lock-free ring buffers to OS audio threads so MoonBit's runtime and GIL are never entered on real-time audio callbacks.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) for release notes and [LICENSE](LICENSE) for license details (Apache-2.0).
