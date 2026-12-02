# Changelog

## 0.1.1 (2026-12-02)

- `WebAudio`: Honor initial `param1`/`param2` values when finite in `AudioSessionRegistry::create_node` (`Gain`, `Oscillator`, `BiquadFilter`, `Delay`, `StereoPanner`, `Analyser`, `ConstantSource`) and start offline `AudioSessionRegistry` contexts in W3C `Suspended` (`0`) state transitioning to `Closed` (`2`) after `render_offline_f32_le`.

## 0.1.0 (2026-12-02)

- Initial standalone release of `opraying/webaudio` (`native + js`).
- `WebAudio`: Complete W3C Web Audio 1.1 typed API (`AudioContext`, `OfflineAudioContext`, `BaseAudioContext`, `AudioBuffer`, `AudioParam`, `PeriodicWave`, `AudioListener`, and all 16 standard nodes: `AudioDestinationNode`, `GainNode`, `ConstantSourceNode`, `OscillatorNode`, `AudioBufferSourceNode`, `BiquadFilterNode`, `IIRFilterNode`, `DelayNode`, `WaveShaperNode`, `ConvolverNode`, `StereoPannerNode`, `PannerNode`, `DynamicsCompressorNode`, `AnalyserNode`, `ChannelSplitterNode`, `ChannelMergerNode`), pure-MoonBit 128-frame DSP engine (`AudioGraph`, `SoftwareAudioBackend`), `AudioOutputDriver`, and `AudioSessionRegistry` / `AudioHost`.
- `WebAudioPcm`: RIFF/WAVE PCM codecs (`decode_wav`, `encode_wav_pcm16`, `encode_wav_f32`), `WavPlayer`, and `AudioCuePort`.
- `WebAudioNative`: Self-contained C11 hardware PCM output stream across Apple `AudioUnit`, Linux PulseAudio/ALSA, Windows WASAPI, and Android `AAudio`.
- `WebAudioBrowser`: Browser `window.AudioContext` and `window.OfflineAudioContext` backend over `opraying/js/WebAudio`.
- Shared 14-suite W3C Web Audio conformance harness verified end-to-end on macOS CoreAudio, macOS `WKWebView` JS, iOS Simulator `RemoteIO`, Linux Docker PulseAudio, and Android NDK arm64.
