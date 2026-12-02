///|
/// - **Overlay**: builder-values
///
/// Standard PCM ring buffer constants and Bresenham tick-frame timing helpers.

///|
/// Default PCM streaming ring capacity in sample frames.
pub const AUDIO_RING_FRAMES : Int32 = 16384

///|
/// Default maximum channels for credit-driven PCM streams.
pub const AUDIO_MAX_CHANNELS : Int32 = 2

///|
/// Default maximum concurrent PCM streams per player host.
pub const AUDIO_MAX_STREAMS : Int32 = 4

///|
/// Maximum events drained per host poll tick.
pub const AUDIO_EVENT_POLL_LIMIT : Int32 = 256

///|
/// Maximum frames written per credit-driven `WavPlayer::pump` chunk.
pub const WRITE_CHUNK_FRAMES : Int32 = 4096

///|
/// Supported PCM streaming sample rates (`48000`, `44100`, `22050`, `11025`).
pub fn audio_rates() -> FixedArray[Int32] {
  [48000, 44100, 22050, 11025]
}

///|
/// Return `true` when `rate` is one of the standard PCM streaming sample rates.
pub fn audio_rate_ok(rate : Int32) -> Bool {
  for r in audio_rates() {
    if r == rate {
      return true
    }
  }
  false
}

///|
/// Exact sample frames due on tick index `tick` at 60 ticks/sec (Bresenham floor difference).
pub fn audio_frames_for_tick(rate : Int32, tick : Int32) -> Int32 {
  (tick + 1) * rate / 60 - tick * rate / 60
}
