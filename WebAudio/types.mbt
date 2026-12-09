///|
/// - **Overlay**: builder-values
///
/// Core W3C Web Audio 1.1 types, enumerations, errors, and speaker/discrete
/// channel up-mixing / down-mixing kernels.

///|
/// Standard W3C Web Audio API render quantum length in sample frames (`128`).
pub const RENDER_QUANTUM_FRAMES : Int32 = 128

///|
/// Return the `opraying/webaudio` module version string.
pub fn version() -> String {
  "0.5.10"
}

///|
/// Structured errors raised by W3C Web Audio contexts, nodes, params, buffers,
/// and PCM drivers.
pub(all) suberror AudioError {
  InvalidState(String)
  NotSupported(String)
  IndexSize(String)
  InvalidAccess(String)
  EncodingError(String)
  RangeError(String)
  InvalidWav(String)
}

///|
pub impl Show for AudioError with fn output(self, logger) {
  match self {
    InvalidState(msg) => logger.write_string("InvalidState: \{msg}")
    NotSupported(msg) => logger.write_string("NotSupported: \{msg}")
    IndexSize(msg) => logger.write_string("IndexSize: \{msg}")
    InvalidAccess(msg) => logger.write_string("InvalidAccess: \{msg}")
    EncodingError(msg) => logger.write_string("EncodingError: \{msg}")
    RangeError(msg) => logger.write_string("RangeError: \{msg}")
    InvalidWav(msg) => logger.write_string("InvalidWav: \{msg}")
  }
}

///|
pub extend AudioError with Show::{output, to_string}

///|
/// Lifecycle state of an `AudioContext`, `OfflineAudioContext`, or `AudioGraph`.
#derive(Eq, Debug)
pub(all) enum AudioContextState {
  Suspended
  Running
  Closed
}

///|
pub extend AudioContextState with Eq::{equal, not_equal}

///|
pub extend AudioContextState with @debug.Debug::{to_repr}

///|
pub impl Show for AudioContextState with fn output(self, logger) {
  let name = match self {
    Suspended => "suspended"
    Running => "running"
    Closed => "closed"
  }
  logger.write_string(name)
}

///|
pub extend AudioContextState with Show::{output, to_string}

///|
/// Sample-rate (`ARate`) vs block-rate (`KRate`) `AudioParam` evaluation mode.
#derive(Eq, Debug)
pub(all) enum AutomationRate {
  ARate
  KRate
}

///|
pub extend AutomationRate with Eq::{equal, not_equal}

///|
pub extend AutomationRate with @debug.Debug::{to_repr}

///|
pub impl Show for AutomationRate with fn output(self, logger) {
  match self {
    ARate => logger.write_string("a-rate")
    KRate => logger.write_string("k-rate")
  }
}

///|
pub extend AutomationRate with Show::{output, to_string}

///|
/// Standard `OscillatorNode` periodic waveform shapes.
#derive(Eq, Debug)
pub(all) enum OscillatorType {
  Sine
  Square
  Sawtooth
  Triangle
  Custom
}

///|
pub extend OscillatorType with Eq::{equal, not_equal}

///|
pub extend OscillatorType with @debug.Debug::{to_repr}

///|
pub impl Show for OscillatorType with fn output(self, logger) {
  let s = match self {
    Sine => "sine"
    Square => "square"
    Sawtooth => "sawtooth"
    Triangle => "triangle"
    Custom => "custom"
  }
  logger.write_string(s)
}

///|
pub extend OscillatorType with Show::{output, to_string}

///|
/// Standard W3C `BiquadFilterNode` transfer function types.
#derive(Eq, Debug)
pub(all) enum BiquadFilterType {
  Lowpass
  Highpass
  Bandpass
  Lowshelf
  Highshelf
  Peaking
  Notch
  Allpass
}

///|
pub extend BiquadFilterType with Eq::{equal, not_equal}

///|
pub extend BiquadFilterType with @debug.Debug::{to_repr}

///|
pub impl Show for BiquadFilterType with fn output(self, logger) {
  let s = match self {
    Lowpass => "lowpass"
    Highpass => "highpass"
    Bandpass => "bandpass"
    Lowshelf => "lowshelf"
    Highshelf => "highshelf"
    Peaking => "peaking"
    Notch => "notch"
    Allpass => "allpass"
  }
  logger.write_string(s)
}

///|
pub extend BiquadFilterType with Show::{output, to_string}

///|
/// Channel count computation mode per W3C Web Audio §1.5.
#derive(Eq, Debug)
pub(all) enum ChannelCountMode {
  Max
  ClampedMax
  Explicit
}

///|
pub extend ChannelCountMode with Eq::{equal, not_equal}

///|
pub extend ChannelCountMode with @debug.Debug::{to_repr}

///|
pub impl Show for ChannelCountMode with fn output(self, logger) {
  let s = match self {
    Max => "max"
    ClampedMax => "clamped-max"
    Explicit => "explicit"
  }
  logger.write_string(s)
}

///|
pub extend ChannelCountMode with Show::{output, to_string}

///|
/// Channel up-mix / down-mix interpretation per W3C Web Audio §1.5.
#derive(Eq, Debug)
pub(all) enum ChannelInterpretation {
  Speakers
  Discrete
}

///|
pub extend ChannelInterpretation with Eq::{equal, not_equal}

///|
pub extend ChannelInterpretation with @debug.Debug::{to_repr}

///|
pub impl Show for ChannelInterpretation with fn output(self, logger) {
  match self {
    Speakers => logger.write_string("speakers")
    Discrete => logger.write_string("discrete")
  }
}

///|
pub extend ChannelInterpretation with Show::{output, to_string}

///|
/// Oversampling factor for `WaveShaperNode`.
#derive(Eq, Debug)
pub(all) enum OverSampleType {
  None_
  TwoX
  FourX
}

///|
pub extend OverSampleType with Eq::{equal, not_equal}

///|
pub extend OverSampleType with @debug.Debug::{to_repr}

///|
pub impl Show for OverSampleType with fn output(self, logger) {
  match self {
    None_ => logger.write_string("none")
    TwoX => logger.write_string("2x")
    FourX => logger.write_string("4x")
  }
}

///|
pub extend OverSampleType with Show::{output, to_string}

///|
/// Spatialization algorithm for 3D `PannerNode`.
#derive(Eq, Debug)
pub(all) enum PanningModelType {
  Equalpower
  HRTF
}

///|
pub extend PanningModelType with Eq::{equal, not_equal}

///|
pub extend PanningModelType with @debug.Debug::{to_repr}

///|
pub impl Show for PanningModelType with fn output(self, logger) {
  match self {
    Equalpower => logger.write_string("equalpower")
    HRTF => logger.write_string("HRTF")
  }
}

///|
pub extend PanningModelType with Show::{output, to_string}

///|
/// Distance attenuation model for 3D `PannerNode`.
#derive(Eq, Debug)
pub(all) enum DistanceModelType {
  Linear
  Inverse
  Exponential
}

///|
pub extend DistanceModelType with Eq::{equal, not_equal}

///|
pub extend DistanceModelType with @debug.Debug::{to_repr}

///|
pub impl Show for DistanceModelType with fn output(self, logger) {
  match self {
    Linear => logger.write_string("linear")
    Inverse => logger.write_string("inverse")
    Exponential => logger.write_string("exponential")
  }
}

///|
pub extend DistanceModelType with Show::{output, to_string}

///|
/// Output timestamp pair reported by `AudioContext::get_output_timestamp`.
#derive(Eq, Debug)
pub(all) struct AudioTimestamp {
  context_time : Double
  performance_time : Double
}

///|
pub extend AudioTimestamp with Eq::{equal, not_equal}

///|
pub extend AudioTimestamp with @debug.Debug::{to_repr}

///|
pub impl Show for AudioTimestamp with fn output(self, logger) {
  logger.write_string(
    "{context_time: \{self.context_time}, performance_time: \{self.performance_time}}",
  )
}

///|
pub extend AudioTimestamp with Show::{output, to_string}

///|
/// W3C Web Audio `AudioContextLatencyCategory` controlling adaptive jitter-shield
/// output buffering targets (`Interactive` ~40 ms, `Balanced` ~85 ms, `Playback` ~180 ms,
/// or `Exact(seconds)` clamped to `10 ms .. 500 ms`).
#derive(Eq, Debug)
pub(all) enum AudioLatencyCategory {
  Interactive
  Balanced
  Playback
  Exact(Double)
}

///|
pub extend AudioLatencyCategory with Eq::{equal, not_equal}

///|
pub extend AudioLatencyCategory with @debug.Debug::{to_repr}

///|
pub impl Show for AudioLatencyCategory with fn output(self, logger) {
  match self {
    Interactive => logger.write_string("interactive")
    Balanced => logger.write_string("balanced")
    Playback => logger.write_string("playback")
    Exact(s) => logger.write_string("\{s}")
  }
}

///|
pub extend AudioLatencyCategory with Show::{output, to_string}

///|
/// Return the steady-state target output buffer watermark in seconds for this latency hint.
pub fn AudioLatencyCategory::target_latency_seconds(
  self : AudioLatencyCategory,
) -> Double {
  match self {
    Interactive => 0.040
    Balanced => 0.085
    Playback => 0.180
    Exact(sec) => {
      let s = if is_finite_d(sec) { sec } else { 0.040 }
      clamp_d(s, 0.010, 0.500)
    }
  }
}

///|
/// Common trait implemented by every W3C `AudioNode` type.
pub(open) trait AudioNode {
  /// Return the integer node identifier within its owning audio context.
  fn node_id(Self) -> Int32
}

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v.is_nan() || v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn is_finite_d(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Empty planar sentinel (never mutated); see `AudioGraph::pull_node`.
let empty_planar : Array[FixedArray[Double]] = []

///|
fn alloc_planar(channels : Int32) -> Array[FixedArray[Double]] {
  let ch = if channels < 1 { 1 } else { channels }
  Array::makei(ch, _ => FixedArray::make(RENDER_QUANTUM_FRAMES, 0.0))
}

///|
fn clear_planar(buf : Array[FixedArray[Double]]) -> Unit {
  for c in buf {
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      c[i] = 0.0
    }
  }
}

///|
fn computed_channel_count(
  max_in : Int32,
  channel_count : Int32,
  mode : ChannelCountMode,
) -> Int32 {
  let effective_in = if max_in < 1 { 1 } else { max_in }
  match mode {
    Max => effective_in
    ClampedMax =>
      if effective_in > channel_count {
        channel_count
      } else {
        effective_in
      }
    Explicit => channel_count
  }
}

///|
fn mix_into(
  src : Array[FixedArray[Double]],
  dst : Array[FixedArray[Double]],
  interp : ChannelInterpretation,
) -> Unit {
  let sc = src.length()
  let dc = dst.length()
  if sc == 0 || dc == 0 {
    return
  }
  if sc == dc {
    for ch = 0; ch < dc; ch = ch + 1 {
      let s = src[ch]
      let d = dst[ch]
      for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
        d[i] += s[i]
      }
    }
    return
  }
  match interp {
    Discrete => {
      let n = if sc < dc { sc } else { dc }
      for ch = 0; ch < n; ch = ch + 1 {
        let s = src[ch]
        let d = dst[ch]
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          d[i] += s[i]
        }
      }
    }
    Speakers =>
      if sc == 1 && dc == 2 {
        let s = src[0]
        let d0 = dst[0]
        let d1 = dst[1]
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          let v = s[i]
          d0[i] += v
          d1[i] += v
        }
      } else if sc == 2 && dc == 1 {
        let s0 = src[0]
        let s1 = src[1]
        let d = dst[0]
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          d[i] += 0.5 * (s0[i] + s1[i])
        }
      } else if sc == 1 && dc >= 4 {
        let s = src[0]
        if dc == 4 {
          let d0 = dst[0]
          let d1 = dst[1]
          for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
            let v = s[i]
            d0[i] += v
            d1[i] += v
          }
        } else {
          let d2 = dst[2]
          for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
            d2[i] += s[i]
          }
        }
      } else if sc == 4 && dc == 2 {
        let s0 = src[0]
        let s1 = src[1]
        let s2 = src[2]
        let s3 = src[3]
        let d0 = dst[0]
        let d1 = dst[1]
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          d0[i] += 0.5 * (s0[i] + s2[i])
          d1[i] += 0.5 * (s1[i] + s3[i])
        }
      } else if sc == 6 && dc == 2 {
        let s0 = src[0]
        let s1 = src[1]
        let s2 = src[2]
        let s4 = src[4]
        let s5 = src[5]
        let d0 = dst[0]
        let d1 = dst[1]
        let c_gain = 0.7071067811865476
        for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
          d0[i] += s0[i] + c_gain * (s2[i] + s4[i])
          d1[i] += s1[i] + c_gain * (s2[i] + s5[i])
        }
      } else {
        let n = if sc < dc { sc } else { dc }
        for ch = 0; ch < n; ch = ch + 1 {
          let s = src[ch]
          let d = dst[ch]
          for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
            d[i] += s[i]
          }
        }
      }
  }
}

///|
fn downmix_mono(
  src : Array[FixedArray[Double]],
  out : FixedArray[Double],
) -> Unit {
  let sc = src.length()
  if sc == 0 {
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = 0.0
    }
    return
  }
  if sc == 1 {
    let s = src[0]
    for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
      out[i] = s[i]
    }
    return
  }
  let scale = 1.0 / sc.to_double()
  for i = 0; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    let mut sum = 0.0
    for ch = 0; ch < sc; ch = ch + 1 {
      sum += src[ch][i]
    }
    out[i] = sum * scale
  }
}
