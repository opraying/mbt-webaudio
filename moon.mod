// Cross-target W3C Web Audio 1.1 stack for MoonBit (`native + js`):
// zero custom C/ObjC/JS FFI — 100% pure MoonBit over the opraying platform
// bindings:
// - `WebAudio`: W3C Web Audio 1.1 typed API & pure-MoonBit 128-frame DSP engine (`native+js`)
// - `WebAudioPcm`: RIFF/WAVE PCM codecs & streaming cue transport (`native+js`)
// - `WebAudioApple`: Apple CoreAudio/AudioToolbox backend over `opraying/objc2/AudioToolbox` (`native`)
// - `WebAudioLinux`: Linux PulseAudio/ALSA backend over `opraying/linux/Audio` (`native`)
// - `WebAudioWin32`: Windows WASAPI backend over `opraying/win32/Audioclient` (`native`)
// - `WebAudioAndroid`: Android AAudio/AudioTrack backend over `opraying/jni/AndroidMedia` (`native`)
// - `WebAudioBrowser`: Browser `AudioContext` / `OfflineAudioContext` over `opraying/js/WebAudio` (`js`)

name = "opraying/webaudio"

version = "0.4.0"

repository = "https://github.com/opraying/mbt-webaudio"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "webaudio",
  "audio",
  "dsp",
  "pcm",
  "wav",
  "synth",
  "w3c",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Pure-MoonBit W3C Web Audio 1.1 for native+js (zero custom FFI): typed W3C API, 128-frame DSP engine, PCM/WAV codecs, and thin backends over opraying/objc2, opraying/linux, opraying/win32, opraying/jni, and opraying/js"

import {
  "opraying/objc2@0.1.4",
  "opraying/linux@0.1.6",
  "opraying/win32@0.1.6",
  "opraying/jni@0.1.5",
  "opraying/js@0.2.0",
}
