///|
/// - **Overlay**: raii-async
///
/// Credit-driven streaming `WavPlayer` state machine and portable `AudioCuePort`.

///|
/// High-level transport command reported by remote media controls.
#derive(Eq, Debug)
pub(all) enum AudioTransport {
  Play
  Pause
}

///|
pub extend AudioTransport with Eq::{equal, not_equal}

///|
pub extend AudioTransport with @debug.Debug::{to_repr}

///|
pub impl Show for AudioTransport with fn output(self, logger) {
  match self {
    Play => logger.write_string("Play")
    Pause => logger.write_string("Pause")
  }
}

///|
pub extend AudioTransport with Show::{output, to_string}

///|
/// Host PCM stream sink contract used by `WavPlayer`.
pub(open) trait AudioOps {
  /// Open a PCM output stream for `(sample_rate, channels)` and return a handle (`< 0` on error).
  fn create_stream(Self, sample_rate : Int32, channels : Int32) -> Int32
  /// Destroy a previously opened stream handle.
  fn destroy_stream(Self, handle : Int32) -> Unit
  /// Write interleaved s16 PCM samples and return the number of accepted frames.
  fn write_pcm(Self, handle : Int32, interleaved : ArrayView[Int32]) -> Int32
  /// Start or resume playback on `handle`.
  fn play(Self, handle : Int32) -> Unit
  /// Pause playback on `handle`.
  fn pause(Self, handle : Int32) -> Unit
  /// Stop playback and flush queued samples on `handle`.
  fn stop(Self, handle : Int32) -> Unit
  /// Set linear gain volume in `[0.0, 1.0]`.
  fn set_volume(Self, handle : Int32, volume : Double) -> Unit
  /// Signal end-of-stream so playback finishes cleanly after draining.
  fn end_stream(Self, handle : Int32) -> Unit
  /// Poll one host event JSON line, or empty string when no events remain.
  fn poll(Self) -> String
  /// Update system Now Playing metadata.
  fn set_now_playing(Self, title : String, artist : String) -> Unit
}

///|
/// Playback health statistics reported by `WavPlayer`.
#derive(Eq, Debug)
pub(all) struct WavPlayerStats {
  underruns : Int32
}

///|
pub extend WavPlayerStats with Eq::{equal, not_equal}

///|
pub extend WavPlayerStats with @debug.Debug::{to_repr}

///|
pub impl Show for WavPlayerStats with fn output(self, logger) {
  logger.write_string("{underruns: ")
  Show::output(self.underruns, logger)
  logger.write_string("}")
}

///|
pub extend WavPlayerStats with Show::{output, to_string}

///|
/// Structured host event targeting a `WavPlayer` stream.
#derive(Eq, Debug)
pub(all) enum AudioEvent {
  Credit(Int32)
  Underrun
  Ended
  Transport(Bool)
}

///|
pub extend AudioEvent with Eq::{equal, not_equal}

///|
pub extend AudioEvent with @debug.Debug::{to_repr}

///|
pub impl Show for AudioEvent with fn output(self, logger) {
  match self {
    Credit(n) => logger.write_string("Credit(\{n})")
    Underrun => logger.write_string("Underrun")
    Ended => logger.write_string("Ended")
    Transport(p) => logger.write_string("Transport(\{p})")
  }
}

///|
pub extend AudioEvent with Show::{output, to_string}

///|
/// Portable credit-driven WAV stream player over any `AudioOps` sink.
pub(all) struct WavPlayer {
  mut pcm : WavPcm?
  mut handle : Int32
  mut cursor : Int32
  mut free : Int32
  mut is_playing : Bool
  mut pending_play : Bool
  mut ended : Bool
  mut volume : Double
  mut underruns : Int32
  mut transport : AudioTransport?
  mut loading : String?
}

///|
/// Create an idle `WavPlayer` with default volume `1.0`.
pub fn WavPlayer::new() -> WavPlayer {
  {
    pcm: None,
    handle: -1,
    cursor: 0,
    free: AUDIO_RING_FRAMES,
    is_playing: false,
    pending_play: false,
    ended: false,
    volume: 1.0,
    underruns: 0,
    transport: None,
    loading: None,
  }
}

///|
fn[T : AudioOps] WavPlayer::drop_stream(self : WavPlayer, ns : T?) -> Unit {
  match ns {
    Some(ops) => if self.handle >= 0 { ops.destroy_stream(self.handle) }
    None => ()
  }
  self.handle = -1
}

///|
/// Load decoded `WavPcm` into the player and open a stream on `ns` when present.
pub fn[T : AudioOps] WavPlayer::load_pcm(
  self : WavPlayer,
  ns : T?,
  next : WavPcm,
) -> Bool {
  self.drop_stream(ns)
  self.pcm = Some(next)
  self.cursor = 0
  self.free = AUDIO_RING_FRAMES
  self.ended = false
  self.pending_play = self.is_playing
  match ns {
    None => false
    Some(ops) => {
      let handle = ops.create_stream(next.sample_rate, next.channels)
      if handle < 0 {
        return false
      }
      self.handle = handle
      ops.set_volume(handle, self.volume)
      true
    }
  }
}

///|
/// Apply a single host `AudioEvent` targeting this player.
pub fn WavPlayer::apply_event(self : WavPlayer, event : AudioEvent) -> Unit {
  match event {
    Credit(free) => {
      let clamped = if free < 0 {
        0
      } else if free > AUDIO_RING_FRAMES {
        AUDIO_RING_FRAMES
      } else {
        free
      }
      self.free = clamped
    }
    Underrun => self.underruns = self.underruns + 1
    Ended => self.is_playing = false
    Transport(play_on) =>
      if play_on {
        self.is_playing = true
        if self.cursor == 0 {
          self.pending_play = true
        }
        self.transport = Some(Play)
      } else {
        self.is_playing = false
        self.pending_play = false
        self.transport = Some(Pause)
      }
  }
}

///|
/// Drain up to `AUDIO_EVENT_POLL_LIMIT` event lines from `ns`.
pub fn[T : AudioOps] drain_audio_events(
  ns : T,
  visit : (String) -> Unit,
) -> Unit {
  for _ in 0..<AUDIO_EVENT_POLL_LIMIT {
    let line = ns.poll()
    if line.length() == 0 {
      return
    }
    visit(line)
  }
}

///|
/// Start or resume playback.
pub fn[T : AudioOps] WavPlayer::play(self : WavPlayer, ns : T?) -> Unit {
  self.is_playing = true
  match ns {
    None => ()
    Some(ops) =>
      if self.handle >= 0 {
        if self.cursor > 0 {
          ops.play(self.handle)
        } else {
          self.pending_play = true
        }
      }
  }
}

///|
/// Pause playback while preserving cursor position.
pub fn[T : AudioOps] WavPlayer::pause(self : WavPlayer, ns : T?) -> Unit {
  self.is_playing = false
  self.pending_play = false
  match ns {
    None => ()
    Some(ops) => if self.handle >= 0 { ops.pause(self.handle) }
  }
}

///|
/// Toggle between playing and paused states.
pub fn[T : AudioOps] WavPlayer::toggle(self : WavPlayer, ns : T?) -> Unit {
  if self.is_playing {
    self.pause(ns)
  } else {
    self.play(ns)
  }
}

///|
/// Stop playback and reset cursor to frame 0.
pub fn[T : AudioOps] WavPlayer::stop(self : WavPlayer, ns : T?) -> Unit {
  self.is_playing = false
  self.pending_play = false
  self.cursor = 0
  self.free = AUDIO_RING_FRAMES
  self.ended = false
  match ns {
    None => ()
    Some(ops) => if self.handle >= 0 { ops.stop(self.handle) }
  }
}

///|
/// Clamp and apply playback volume in `[0.0, 1.0]`.
pub fn[T : AudioOps] WavPlayer::set_volume(
  self : WavPlayer,
  ns : T?,
  v : Double,
) -> Unit {
  let volume = if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v }
  self.volume = volume
  match ns {
    None => ()
    Some(ops) => if self.handle >= 0 { ops.set_volume(self.handle, volume) }
  }
}

///|
/// Pump up to `WRITE_CHUNK_FRAMES` into `ns` within the available credit budget.
pub fn[T : AudioOps] WavPlayer::pump(self : WavPlayer, ns : T?) -> Unit {
  match (ns, self.pcm) {
    (None, _) | (_, None) => ()
    (Some(ops), Some(pcm)) => {
      if self.handle < 0 {
        return
      }
      if !self.is_playing || self.cursor >= pcm.frames {
        return
      }
      let remain = pcm.frames - self.cursor
      let mut want = self.free
      if remain < want {
        want = remain
      }
      if WRITE_CHUNK_FRAMES < want {
        want = WRITE_CHUNK_FRAMES
      }
      if want > 0 {
        let ch = pcm.channels
        let start = self.cursor * ch
        let end = (self.cursor + want) * ch
        let slice = pcm.data[start:end]
        let accepted = ops.write_pcm(self.handle, slice)
        if accepted > 0 {
          self.cursor += accepted
          self.free = if self.free > accepted {
            self.free - accepted
          } else {
            0
          }
          if self.pending_play {
            self.pending_play = false
            ops.play(self.handle)
          }
        }
      }
      if self.cursor >= pcm.frames && !self.ended {
        self.ended = true
        ops.end_stream(self.handle)
      }
    }
  }
}

///|
/// Set system Now Playing metadata on `ns`.
pub fn[T : AudioOps] WavPlayer::set_now_playing(
  self : WavPlayer,
  ns : T?,
  title : String,
  artist : String,
) -> Unit {
  ignore(self)
  match ns {
    Some(ops) => ops.set_now_playing(title, artist)
    None => ()
  }
}

///|
/// Destroy the active stream and clear loaded PCM data.
pub fn[T : AudioOps] WavPlayer::dispose(self : WavPlayer, ns : T?) -> Unit {
  self.drop_stream(ns)
  self.pcm = None
  self.is_playing = false
  self.pending_play = false
  self.cursor = 0
  self.free = AUDIO_RING_FRAMES
  self.ended = false
}

///|
/// Return the active stream handle (`-1` if none).
pub fn WavPlayer::handle(self : WavPlayer) -> Int32 {
  self.handle
}

///|
/// Return whether the player is currently playing.
pub fn WavPlayer::playing(self : WavPlayer) -> Bool {
  self.is_playing
}

///|
/// Return the current playback cursor in frames.
pub fn WavPlayer::position_frames(self : WavPlayer) -> Int32 {
  self.cursor
}

///|
/// Return total duration of loaded PCM in frames (`0` when empty).
pub fn WavPlayer::duration_frames(self : WavPlayer) -> Int32 {
  match self.pcm {
    Some(p) => p.frames
    None => 0
  }
}

///|
/// Return playback statistics (`underruns`).
pub fn WavPlayer::stats(self : WavPlayer) -> WavPlayerStats {
  { underruns: self.underruns, }
}

///|
/// Take and clear the most recent remote transport command.
pub fn WavPlayer::take_transport(self : WavPlayer) -> AudioTransport? {
  let t = self.transport
  self.transport = None
  t
}

///|
/// Record an optional loading status identifier.
pub fn WavPlayer::set_loading(self : WavPlayer, loading : String?) -> Unit {
  self.loading = loading
}

///|
priv struct NullAudioOps {
  mut next_handle : Int32
  stream_channels : Map[Int32, Int32]
}

///|
impl AudioOps for NullAudioOps with fn create_stream(self, _rate, ch) {
  let id = self.next_handle
  self.next_handle = id + 1
  self.stream_channels.set(id, if ch > 0 { ch } else { 1 })
  id
}

///|
impl AudioOps for NullAudioOps with fn destroy_stream(self, h) {
  self.stream_channels.remove(h)
}

///|
impl AudioOps for NullAudioOps with fn write_pcm(self, h, pcm) {
  let ch = self.stream_channels.get(h).unwrap_or(1)
  if ch > 0 {
    pcm.length() / ch
  } else {
    pcm.length()
  }
}

///|
impl AudioOps for NullAudioOps with fn play(_self, _h) {
  ()
}

///|
impl AudioOps for NullAudioOps with fn pause(_self, _h) {
  ()
}

///|
impl AudioOps for NullAudioOps with fn stop(_self, _h) {
  ()
}

///|
impl AudioOps for NullAudioOps with fn set_volume(_self, _h, _vol) {
  ()
}

///|
impl AudioOps for NullAudioOps with fn end_stream(_self, _h) {
  ()
}

///|
impl AudioOps for NullAudioOps with fn poll(_self) {
  ""
}

///|
impl AudioOps for NullAudioOps with fn set_now_playing(_self, _title, _artist) {
  ()
}

///|
/// Portable named sound-cue registry and playback controller.
pub struct AudioCuePort {
  priv ops : NullAudioOps
  priv cues : Map[String, WavPcm]
  priv active_players : Map[String, WavPlayer]
}

///|
/// Create an empty `AudioCuePort`.
pub fn AudioCuePort::new() -> AudioCuePort {
  {
    ops: { next_handle: 1, stream_channels: Map([]), },
    cues: Map([]),
    active_players: Map([]),
  }
}

///|
/// Decode and register a named WAV cue.
pub fn AudioCuePort::register_wav(
  self : AudioCuePort,
  name : String,
  wav_bytes : BytesView,
) -> Unit raise PcmError {
  let pcm = decode_wav(wav_bytes)
  self.cues.set(name, pcm)
}

///|
/// Return `true` when cue `name` has been registered.
pub fn AudioCuePort::has_cue(self : AudioCuePort, name : String) -> Bool {
  self.cues.contains(name)
}

///|
/// Start playback of registered cue `name` at optional `volume` (`0.0..=1.0`).
pub fn AudioCuePort::play_cue(
  self : AudioCuePort,
  name : String,
  volume~ : Double = 1.0,
) -> Bool {
  let pcm = match self.cues.get(name) {
    Some(p) => p
    None => return false
  }
  match self.active_players.get(name) {
    Some(prev) => {
      prev.stop(Some(self.ops))
      prev.dispose(Some(self.ops))
    }
    None => ()
  }
  let player = WavPlayer::new()
  ignore(player.load_pcm(Some(self.ops), pcm))
  player.set_volume(Some(self.ops), volume)
  player.play(Some(self.ops))
  player.pump(Some(self.ops))
  self.active_players.set(name, player)
  true
}

///|
/// Stop and dispose any active playback of cue `name`.
pub fn AudioCuePort::stop_cue(self : AudioCuePort, name : String) -> Unit {
  match self.active_players.get(name) {
    Some(p) => {
      p.stop(Some(self.ops))
      p.dispose(Some(self.ops))
      self.active_players.remove(name)
    }
    None => ()
  }
}
