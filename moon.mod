// Cross-target W3C Web Audio 1.1 stack for MoonBit (`native + js`):
// backend-independent W3C Web Audio 1.1 API & pure-MoonBit 128-frame DSP engine
// (`WebAudio`), RIFF/WAVE PCM codecs & streaming transport (`WebAudioPcm`),
// native CoreAudio/PulseAudio/ALSA/WASAPI/AAudio hardware driver (`WebAudioNative`),
// and browser `window.AudioContext` / `OfflineAudioContext` backend (`WebAudioBrowser`).

name = "opraying/webaudio"

version = "0.1.0"

repository = "https://github.com/opraying/mbt-webaudio"

readme = "README.md"

license = "Apache-2.0"

keywords = [ "webaudio", "audio", "dsp", "pcm", "wav", "synth", "w3c", "moonbit" ]

preferred_target = "native"

supported_targets = "native+js"

description = "Cross-target W3C Web Audio 1.1 for MoonBit (native CoreAudio/PulseAudio/ALSA/WASAPI/AAudio + browser AudioContext): typed W3C API, 128-frame DSP engine, PCM/WAV codecs, and native/JS backends"

import {
  "opraying/js@0.2.0",
}

options(
  "--moonbit-unstable-prebuild": "prebuild.mbtx",
)
