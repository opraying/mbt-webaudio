# opraying/webaudio — Consumer Guide

## Architecture

`opraying/webaudio` implements W3C Web Audio 1.1 in pure MoonBit with zero custom FFI. `WebAudio` provides the typed graph API, `AudioParam` automation, and a 128-frame (`RENDER_QUANTUM_FRAMES`) DSP engine (`SoftwareAudioBackend`), while `WebAudioPcm` handles WAV PCM coding and cue playback. Thin platform packages (`WebAudioApple`, `WebAudioLinux`, `WebAudioWin32`, `WebAudioAndroid`, `WebAudioBrowser`) plug into `AudioBackend` / `AudioOutputDriver` / `AudioInputDriver` over `opraying/{objc2,linux,win32,jni,js}`.

## Packages

- `WebAudio` (`native+js`): `AudioContext`, `OfflineAudioContext`, `AudioBuffer`, `AudioParam`, 16 standard nodes, `SoftwareAudioBackend`, `AudioHost`, `AudioError`
- `WebAudioPcm` (`native+js`): `decode_wav`, `encode_wav_pcm16`, `encode_wav_f32`, `WavPcm`, `WavPlayer`, `AudioCuePort`, `PcmError`
- `WebAudioApple` / `WebAudioLinux` / `WebAudioWin32` / `WebAudioAndroid` (`native`): `default_audio_context`, `*AudioBackend`, `*AudioDriver`, `*AudioStream`
- `WebAudioBrowser` (`js`): `BrowserAudioBackend`, `new_audio_context`, `new_offline_audio_context`, `open_microphone_stream`

## Common Usage Patterns

```moonbit
fn render_tone() -> Bytes raise @WebAudio.AudioError {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=4800,
    sample_rate=48000.0,
  )
  let osc = ctx.create_oscillator()
  let gain = ctx.create_gain()
  gain.gain().set_value(0.25)
  osc.connect_to(gain).connect(ctx.destination())
  osc.start(when=0.0)
  let buf = ctx.start_rendering_sync()
  @WebAudio.encode_audio_buffer_wav(buf)
}
```

- Live playback on native OSes: call `@WebAudioApple.default_audio_context()`, `@WebAudioLinux.default_audio_context()`, `@WebAudioWin32.default_audio_context()`, or `@WebAudioAndroid.default_audio_context()`.
- Browser live playback: call `@WebAudioBrowser.new_audio_context()` (inside a user gesture on browsers with autoplay policies).

## Consumer Invariants & Pitfalls

- **Strict target isolation**: Never import `WebAudioBrowser` in `native` files or `WebAudio{Apple,Linux,Win32,Android}` in `js` files. Keep cross-target logic in `WebAudio` + `WebAudioPcm`.
- **128-frame render quantum**: `OfflineAudioContext` and DSP graph rendering advance in `RENDER_QUANTUM_FRAMES` (128 frames) quanta; call `start_rendering_sync()` for deterministic offline output.
- **Close live contexts**: Call `ctx.close_sync()` (or `async ctx.close()`) when shutting down a live hardware `AudioContext` to stop and release OS audio streams.
- **Set `MBT_TARGET` on multi-platform builds**: Transitive platform dependencies inspect `MBT_TARGET` (`macos`, `ios-sim`, `linux`, `windows`, `android`, `js`) to select link flags cleanly.
