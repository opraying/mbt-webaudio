# Changelog

## [0.5.14] - 2026-12-12

_Changes since `df804d6958783774725a416fbae043d71a3fd137`_

### Bug Fixes

- fix(package): ship only packages and standard docs (#2) (`b8cb76b`)

## [0.5.13] - 2026-12-12

_Milestone m0: pin-update._

## [0.5.12] - 2026-12-12

_Milestone m0: pin-update, unpublished._

## Unreleased

- **Allocation-free DSP hot paths (`WebAudio`)**: bit-identical output (render checksum unchanged), ~29% faster on a mixed 14-node offline graph.
  - `BiquadFilterNode` a-rate path refills a per-node `BiquadScratch` in place instead of allocating a coefficients record per sample, memoizes unchanged inputs and `10^(Q/20)`, and only evaluates `10^(gain/40)` for peaking/shelf types.
  - `DynamicsCompressorNode` detector uses an allocation-free `ln` (bit-identical to `@math.ln` on native; JS keeps `Math.log`) instead of `@math.ln`, whose tuple-returning `frexp` allocated per sample.
  - Convolver spectral multiply-accumulate and the radix-2 FFT butterflies check lengths once per loop instead of per bin.
  - Multi-input mixing no longer allocates an empty array per node per quantum.
  - `AudioSessionRegistry`: context lookup no longer re-boxes the slot; `setValueCurveAtTime` decodes f32 LE straight to `Double` (one allocation); analyser byte getters copy once instead of per-byte closures.
- **Zero-GIL Apple microphone capture (`WebAudioApple`)**: `AppleAudioInputStream::open` now captures through `@AudioToolbox.PcmInputStream` (AUHAL / RemoteIO `AudioUnit` + lock-free SPSC ring) instead of an `AVAudioEngine` `installTapOnBus` MoonBit block. The old tap block (MainOnly) was hopped to the main queue by `objc2`, so every capture buffer re-entered MoonBit on main, allocated a `Bytes` copy per channel, and read the engine-owned `AVAudioPCMBuffer` after the tap had returned. The real-time I/O thread now never enters MoonBit or holds a GIL source; frames are pulled on the caller thread. `AVAudioEngine` is only used once at open to query the hardware input format. Offline loopback mode is unchanged.

## 0.2.0 (2026-12-02)

- **Zero custom FFI across the entire repository**: removed `WebAudioNative/` (`pcm_native.c`) and `prebuild.mbtx`. Every package in `opraying/webaudio` is now 100% pure MoonBit with zero `.c`/`.h`/`.m`/`.mm` files and zero `extern "C"` / `extern "js"` declarations in non-test code.
- **Dedicated platform hardware backend packages** reusing the existing `opraying/*` platform bindings directly:
  - `WebAudioApple`: Apple CoreAudio / `AudioToolbox` driver (`AppleAudioStream`, `AppleAudioDriver`, `AppleAudioBackend`) over `opraying/objc2/AudioToolbox`.
  - `WebAudioLinux`: Linux PulseAudio / ALSA driver (`LinuxAudioStream`, `LinuxAudioDriver`, `LinuxAudioBackend`) over `opraying/linux/Audio`.
  - `WebAudioWin32`: Windows WASAPI driver (`Win32AudioStream`, `Win32AudioDriver`, `Win32AudioBackend`) over `opraying/win32/Audioclient`.
  - `WebAudioAndroid`: Android AAudio / `AudioTrack` driver (`AndroidAudioStream`, `AndroidAudioDriver`, `AndroidAudioBackend`) over `opraying/jni/AndroidMedia`.
- **Typed `WebAudioBrowser` (`js`)**: refactored directly onto typed `opraying/js/WebAudio`, `opraying/js/ArrayBuffer`, and `opraying/js/JsRuntime` with zero `extern "js"` declarations in non-test code.
- **6-target real E2E verification**: macOS CoreAudio, macOS `WKWebView` JS (with numerical parity vs `SoftwareAudioBackend`), iOS Simulator `RemoteIO`, Linux Docker PulseAudio, Android NDK `arm64-v8a`, and Windows `PE32+ x86_64` cross-link.

## 0.1.1 (2026-12-02)

- `WebAudio`: Honor initial `param1`/`param2` values when finite in `AudioSessionRegistry::create_node` (`Gain`, `Oscillator`, `BiquadFilter`, `Delay`, `StereoPanner`, `Analyser`, `ConstantSource`) and start offline `AudioSessionRegistry` contexts in W3C `Suspended` (`0`) state transitioning to `Closed` (`2`) after `render_offline_f32_le`.

## 0.1.0 (2026-12-02)

- Initial standalone release of `opraying/webaudio` (`native + js`).
- `WebAudio`: Complete W3C Web Audio 1.1 typed API (`AudioContext`, `OfflineAudioContext`, `BaseAudioContext`, `AudioBuffer`, `AudioParam`, `PeriodicWave`, `AudioListener`, and all 16 standard nodes), pure-MoonBit 128-frame DSP engine (`AudioGraph`, `SoftwareAudioBackend`), `AudioOutputDriver`, and `AudioSessionRegistry` / `AudioHost`.
- `WebAudioPcm`: RIFF/WAVE PCM codecs (`decode_wav`, `encode_wav_pcm16`, `encode_wav_f32`), `WavPlayer`, and `AudioCuePort`.
- `WebAudioBrowser`: Browser `window.AudioContext` and `window.OfflineAudioContext` backend over `opraying/js/WebAudio`.



