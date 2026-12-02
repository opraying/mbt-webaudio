///|
/// - **Overlay**: higher-order
///
/// Cross-platform audio codec driver trait (`AudioCodecDriver`) and default
/// built-in RIFF/WAVE fallback driver (`WavAudioCodecDriver`).

///|
/// Platform audio decoder contract converting encoded bytes (MP3, AAC, M4A,
/// FLAC, OGG, Opus, WAV, AIFF, ...) into a planar float32 `AudioBuffer`.
pub(open) trait AudioCodecDriver {
  /// Human-readable codec backend name (e.g. `"wav"`, `"apple-avfoundation"`, `"linux-gstreamer"`, `"win32-mf"`, `"android-mediacodec"`, `"browser-webaudio"`).
  fn codec_backend_name(Self) -> String
  /// Decode encoded audio bytes into a planar float32 `AudioBuffer`.
  fn decode_audio_bytes(Self, data : BytesView) -> AudioBuffer raise AudioError
}

///|
/// Built-in pure-MoonBit RIFF/WAVE `AudioCodecDriver` (`native + js`).
pub struct WavAudioCodecDriver {}

///|
/// Create a `WavAudioCodecDriver`.
pub fn WavAudioCodecDriver::new() -> WavAudioCodecDriver {
  WavAudioCodecDriver::{ }
}

///|
pub impl AudioCodecDriver for WavAudioCodecDriver with fn codec_backend_name(
  _self,
) {
  "wav"
}

///|
pub impl AudioCodecDriver for WavAudioCodecDriver with fn decode_audio_bytes(
  _self,
  data,
) {
  decode_wav_bytes(data)
}

///|
pub extend WavAudioCodecDriver with AudioCodecDriver::{
  codec_backend_name,
  decode_audio_bytes,
}
