///|
/// - **Overlay**: higher-order
///
/// Sample-accurate W3C `AudioParam` handle and pure-MoonBit timeline automation
/// evaluator (`ARate` / `KRate`, step, linear ramp, exponential ramp, setTarget,
/// value curve, cancel, cancelAndHold, and audio-rate modulation).

///|
/// Sample-accurate automatable W3C `AudioParam`.
pub struct AudioParam {
  priv backend : &AudioBackend
  priv ctx_id : Int32
  priv id : Int32
  priv default_val : Double
  priv min_val : Double
  priv max_val : Double
}

///|
fn AudioParam::make(
  backend : &AudioBackend,
  ctx_id : Int32,
  id : Int32,
  default_val : Double,
  min_val : Double,
  max_val : Double,
) -> AudioParam {
  { backend, ctx_id, id, default_val, min_val, max_val, }
}

///|
/// Return the current parameter value.
pub fn AudioParam::value(self : AudioParam) -> Double {
  self.backend.param_get_value(self.ctx_id, self.id)
}

///|
/// Set the intrinsic parameter value immediately.
pub fn AudioParam::set_value(self : AudioParam, v : Double) -> Unit {
  self.backend.param_set_value(self.ctx_id, self.id, v)
}

///|
/// Default nominal value of this parameter.
pub fn AudioParam::default_value(self : AudioParam) -> Double {
  self.default_val
}

///|
/// Minimum nominal value of this parameter.
pub fn AudioParam::min_value(self : AudioParam) -> Double {
  self.min_val
}

///|
/// Maximum nominal value of this parameter.
pub fn AudioParam::max_value(self : AudioParam) -> Double {
  self.max_val
}

///|
/// Current `AutomationRate` (`ARate` or `KRate`).
pub fn AudioParam::automation_rate(self : AudioParam) -> AutomationRate {
  self.backend.param_get_automation_rate(self.ctx_id, self.id)
}

///|
/// Set the parameter's `AutomationRate` (`ARate` or `KRate`).
pub fn AudioParam::set_automation_rate(
  self : AudioParam,
  rate : AutomationRate,
) -> Unit {
  self.backend.param_set_automation_rate(self.ctx_id, self.id, rate)
}

///|
/// Schedule an instant value change at `start_time` seconds (`setValueAtTime`).
pub fn AudioParam::set_value_at_time(
  self : AudioParam,
  value : Double,
  start_time : Double,
) -> AudioParam raise AudioError {
  self.backend.param_set_value_at_time(self.ctx_id, self.id, value, start_time)
  self
}

///|
/// Schedule a linear ramp ending at `end_time` seconds (`linearRampToValueAtTime`).
pub fn AudioParam::linear_ramp_to_value_at_time(
  self : AudioParam,
  value : Double,
  end_time : Double,
) -> AudioParam raise AudioError {
  self.backend.param_linear_ramp(self.ctx_id, self.id, value, end_time)
  self
}

///|
/// Schedule an exponential ramp ending at `end_time` seconds (`exponentialRampToValueAtTime`).
pub fn AudioParam::exponential_ramp_to_value_at_time(
  self : AudioParam,
  value : Double,
  end_time : Double,
) -> AudioParam raise AudioError {
  self.backend.param_exponential_ramp(self.ctx_id, self.id, value, end_time)
  self
}

///|
/// Schedule an exponential approach toward `target` starting at `start_time` with `time_constant`.
pub fn AudioParam::set_target_at_time(
  self : AudioParam,
  target : Double,
  start_time : Double,
  time_constant : Double,
) -> AudioParam raise AudioError {
  self.backend.param_set_target(
    self.ctx_id,
    self.id,
    target,
    start_time,
    time_constant,
  )
  self
}

///|
/// Schedule a piecewise-linear curve `values` over `[start_time, start_time + duration]`.
pub fn AudioParam::set_value_curve_at_time(
  self : AudioParam,
  values : ArrayView[Double],
  start_time : Double,
  duration : Double,
) -> AudioParam raise AudioError {
  self.backend.param_set_value_curve(
    self.ctx_id,
    self.id,
    values,
    start_time,
    duration,
  )
  self
}

///|
/// Cancel all scheduled parameter events at or after `cancel_time`.
pub fn AudioParam::cancel_scheduled_values(
  self : AudioParam,
  cancel_time : Double,
) -> AudioParam raise AudioError {
  self.backend.param_cancel_scheduled(self.ctx_id, self.id, cancel_time)
  self
}

///|
/// Cancel scheduled events after `cancel_time` while holding the evaluated value at `cancel_time`.
pub fn AudioParam::cancel_and_hold_at_time(
  self : AudioParam,
  cancel_time : Double,
) -> AudioParam raise AudioError {
  self.backend.param_cancel_and_hold(self.ctx_id, self.id, cancel_time)
  self
}

// ============================================================================
// Pure-MoonBit ParamState Automation Timeline Evaluator (for AudioGraph)
// ============================================================================

///|
priv enum ParamEvent {
  SetValue(Double, Double)
  LinearRamp(Double, Double)
  ExponentialRamp(Double, Double)
  SetTarget(Double, Double, Double)
  SetValueCurve(FixedArray[Double], Double, Double)
}

///|
priv struct ParamInputEdge {
  src_id : Int32
  src_output : Int32
}

///|
priv struct ParamState {
  min_value : Double
  max_value : Double
  mut initial_value : Double
  mut rate : AutomationRate
  events : Array[ParamEvent]
  inputs : Array[ParamInputEdge]
  mut needs_input_compact : Bool
}

///|
fn ParamState::new(
  default_value : Double,
  min_value : Double,
  max_value : Double,
  rate~ : AutomationRate = ARate,
) -> ParamState {
  {
    min_value,
    max_value,
    initial_value: default_value,
    rate,
    events: [],
    inputs: [],
    needs_input_compact: false,
  }
}

///|
fn param_event_time(ev : ParamEvent) -> Double {
  match ev {
    SetValue(_, t) => t
    LinearRamp(_, t) => t
    ExponentialRamp(_, t) => t
    SetTarget(_, t, _) => t
    SetValueCurve(_, t, _) => t
  }
}

///|
fn param_event_priority(ev : ParamEvent) -> Int32 {
  match ev {
    SetValue(_, _) => 0
    LinearRamp(_, _) => 1
    ExponentialRamp(_, _) => 2
    SetTarget(_, _, _) => 3
    SetValueCurve(_, _, _) => 4
  }
}

///|

///|
fn check_no_curve_at(
  events : Array[ParamEvent],
  t : Double,
) -> Unit raise AudioError {
  for ev in events {
    match ev {
      SetValueCurve(_, st_t, dur) =>
        if t > st_t && t < st_t + dur {
          raise NotSupported(
            "cannot schedule AudioParam event during an active setValueCurveAtTime interval",
          )
        }
      _ => ()
    }
  }
}

///|
fn check_curve_interval_free(
  events : Array[ParamEvent],
  start_time : Double,
  duration : Double,
) -> Unit raise AudioError {
  let end_t = start_time + duration
  for ev in events {
    match ev {
      SetValueCurve(_, os, od) => {
        let oe = os + od
        if start_time < oe && os < end_t {
          raise NotSupported(
            "setValueCurveAtTime overlaps an existing setValueCurveAtTime interval",
          )
        }
      }
      _ => {
        let et = param_event_time(ev)
        if et > start_time && et < end_t {
          raise NotSupported(
            "setValueCurveAtTime overlaps an existing scheduled AudioParam event",
          )
        }
      }
    }
  }
}

///|
fn insert_param_event(events : Array[ParamEvent], ev : ParamEvent) -> Unit {
  let t = param_event_time(ev)
  let p = param_event_priority(ev)
  let mut idx = events.length()
  for i = 0; i < events.length(); i = i + 1 {
    let et = param_event_time(events[i])
    let ep = param_event_priority(events[i])
    if t == et && p == ep {
      events[i] = ev
      return
    }
    if t < et || (t == et && p < ep) {
      idx = i
      break
    }
  }
  events.push(ev)
  let mut j = events.length() - 1
  while j > idx {
    events[j] = events[j - 1]
    j -= 1
  }
  events[idx] = ev
}

///|
fn ParamState::compact_before(self : ParamState, t0 : Double) -> Unit {
  let events = self.events
  let n = events.length()
  if n <= 8 {
    return
  }
  let mut v = self.initial_value
  let mut anchor_idx = -1
  let mut anchor_v = v
  let mut anchor_t = 0.0
  for i = 0; i < n; i = i + 1 {
    let ev = events[i]
    match ev {
      SetValue(val, st_t) => {
        if st_t > t0 {
          break
        }
        v = val
        anchor_idx = i
        anchor_v = v
        anchor_t = st_t
      }
      LinearRamp(val, end_t) => {
        if end_t > t0 {
          break
        }
        v = val
        anchor_idx = i
        anchor_v = v
        anchor_t = end_t
      }
      ExponentialRamp(val, end_t) => {
        if end_t > t0 {
          break
        }
        v = val
        anchor_idx = i
        anchor_v = v
        anchor_t = end_t
      }
      SetTarget(target, st_t, tc) => {
        if st_t > t0 {
          break
        }
        if i + 1 < n {
          let next_t = param_event_time(events[i + 1])
          if next_t <= t0 {
            v = if tc <= 0.0 {
              target
            } else {
              target + (v - target) * @math.exp(-(next_t - st_t) / tc)
            }
          } else {
            break
          }
        } else {
          break
        }
      }
      SetValueCurve(vals, st_t, dur) => {
        let end_t = st_t + dur
        if end_t > t0 {
          break
        }
        v = if vals.length() > 0 { vals[vals.length() - 1] } else { v }
        anchor_idx = i
        anchor_v = v
        anchor_t = end_t
      }
    }
  }
  if anchor_idx >= 8 {
    events[0] = SetValue(anchor_v, anchor_t)
    let mut dst = 1
    for j = anchor_idx + 1; j < n; j = j + 1 {
      events[dst] = events[j]
      dst += 1
    }
    while events.length() > dst {
      ignore(events.pop())
    }
  }
}

///|
fn eval_curve_at(
  values : FixedArray[Double],
  start_time : Double,
  duration : Double,
  t : Double,
) -> Double {
  let n = values.length()
  if n == 0 {
    return 0.0
  }
  if t <= start_time || duration <= 0.0 || n == 1 {
    return values[0]
  }
  let end_t = start_time + duration
  if t >= end_t {
    return values[n - 1]
  }
  let k = (n - 1).to_double() * (t - start_time) / duration
  let i0 = k.floor().to_int()
  let idx0 = if i0 < 0 { 0 } else if i0 >= n - 1 { n - 2 } else { i0 }
  let frac = k - idx0.to_double()
  values[idx0] + (values[idx0 + 1] - values[idx0]) * frac
}

///|
fn eval_intrinsic_at(st : ParamState, t : Double) -> Double {
  let events = st.events
  let n = events.length()
  if n == 0 {
    return st.initial_value
  }
  let mut v = st.initial_value
  let mut prev_t = 0.0
  let mut i = 0
  while i < n {
    let ev = events[i]
    match ev {
      SetValue(val, st_t) => {
        if t < st_t {
          return v
        }
        v = val
        prev_t = st_t
      }
      LinearRamp(val, end_t) => {
        if t <= end_t {
          if end_t <= prev_t {
            return val
          }
          let frac = clamp_d((t - prev_t) / (end_t - prev_t), 0.0, 1.0)
          return v + (val - v) * frac
        }
        v = val
        prev_t = end_t
      }
      ExponentialRamp(val, end_t) => {
        if t <= end_t {
          if end_t <= prev_t || v == 0.0 || (v > 0.0) != (val > 0.0) {
            return val
          }
          let frac = clamp_d((t - prev_t) / (end_t - prev_t), 0.0, 1.0)
          return v * @math.pow(val / v, frac)
        }
        v = val
        prev_t = end_t
      }
      SetTarget(target, st_t, tc) => {
        if t < st_t {
          return v
        }
        let next_t = if i + 1 < n {
          param_event_time(events[i + 1])
        } else {
          t + 1.0
        }
        if t < next_t {
          if tc <= 0.0 {
            return target
          }
          return target + (v - target) * @math.exp(-(t - st_t) / tc)
        }
        if tc <= 0.0 {
          v = target
        } else {
          v = target + (v - target) * @math.exp(-(next_t - st_t) / tc)
        }
        prev_t = next_t
      }
      SetValueCurve(vals, st_t, dur) => {
        if t < st_t {
          return v
        }
        let end_t = st_t + dur
        if t <= end_t {
          return eval_curve_at(vals, st_t, dur, t)
        }
        v = if vals.length() > 0 { vals[vals.length() - 1] } else { v }
        prev_t = end_t
      }
    }
    i += 1
  }
  v
}

///|
/// Whether time `t` lies strictly past event `i` (so `eval_intrinsic_at` would
/// fold it into the running value and continue). Monotonic in `t`.
fn param_event_passed(
  events : Array[ParamEvent],
  i : Int32,
  t : Double,
) -> Bool {
  match events[i] {
    SetValue(_, st_t) => !(t < st_t)
    LinearRamp(_, end_t) | ExponentialRamp(_, end_t) => !(t <= end_t)
    SetTarget(_, st_t, _) =>
      !(t < st_t) &&
      i + 1 < events.length() &&
      !(t < param_event_time(events[i + 1]))
    SetValueCurve(_, st_t, dur) => !(t < st_t) && !(t <= st_t + dur)
  }
}

///|
/// Fold passed event `i` into the running `(value, prev_time)` pair.
fn param_event_fold(
  events : Array[ParamEvent],
  i : Int32,
  v : Double,
  prev_t : Double,
) -> (Double, Double) {
  match events[i] {
    SetValue(val, st_t) => (val, st_t)
    LinearRamp(val, end_t) | ExponentialRamp(val, end_t) => (val, end_t)
    SetTarget(target, st_t, tc) => {
      let next_t = if i + 1 < events.length() {
        param_event_time(events[i + 1])
      } else {
        prev_t
      }
      let nv = if tc <= 0.0 {
        target
      } else {
        target + (v - target) * @math.exp(-(next_t - st_t) / tc)
      }
      (nv, next_t)
    }
    SetValueCurve(vals, st_t, dur) =>
      (if vals.length() > 0 { vals[vals.length() - 1] } else { v }, st_t + dur)
  }
}

///|
/// Value at `t` given the cursor sits on the first not-yet-passed event `i`.
fn param_event_value_at(
  events : Array[ParamEvent],
  i : Int32,
  v : Double,
  prev_t : Double,
  t : Double,
) -> Double {
  if i >= events.length() {
    return v
  }
  match events[i] {
    SetValue(_, _) => v
    LinearRamp(val, end_t) =>
      if end_t <= prev_t {
        val
      } else {
        let frac = clamp_d((t - prev_t) / (end_t - prev_t), 0.0, 1.0)
        v + (val - v) * frac
      }
    ExponentialRamp(val, end_t) =>
      if end_t <= prev_t || v == 0.0 || (v > 0.0) != (val > 0.0) {
        val
      } else {
        let frac = clamp_d((t - prev_t) / (end_t - prev_t), 0.0, 1.0)
        v * @math.pow(val / v, frac)
      }
    SetTarget(target, st_t, tc) =>
      if t < st_t {
        v
      } else if tc <= 0.0 {
        target
      } else {
        target + (v - target) * @math.exp(-(t - st_t) / tc)
      }
    SetValueCurve(vals, st_t, dur) =>
      if t < st_t {
        v
      } else {
        eval_curve_at(vals, st_t, dur, t)
      }
  }
}

///|
/// Evaluate one 128-frame quantum of the intrinsic automation timeline into
/// `out`, bit-identical to calling `eval_intrinsic_at` per sample but with a
/// single monotonic event cursor (O(E + 128) instead of O(128 * E)). When the
/// whole quantum falls strictly inside a constant gap before the next event,
/// it is filled in O(1) event work.
fn eval_intrinsic_block(
  st : ParamState,
  frame0 : Double,
  sr : Double,
  out : FixedArray[Double],
) -> Unit {
  let events = st.events
  let n = events.length()
  let mut v = st.initial_value
  let mut prev_t = 0.0
  let mut i = 0
  let frames = if out.length() < RENDER_QUANTUM_FRAMES {
    out.length()
  } else {
    RENDER_QUANTUM_FRAMES
  }
  for k = 0; k < frames; k = k + 1 {
    let t = (frame0 + k.to_double()) / sr
    while i < n && param_event_passed(events, i, t) {
      let (nv, np) = param_event_fold(events, i, v, prev_t)
      v = nv
      prev_t = np
      i += 1
    }
    if k == 0 {
      let t_last = (frame0 + (frames - 1).to_double()) / sr
      let holds = if i >= n {
        true
      } else {
        match events[i] {
          SetValue(_, st_t)
          | SetTarget(_, st_t, _)
          | SetValueCurve(_, st_t, _) => t_last < st_t
          _ => false
        }
      }
      if holds {
        for j = 0; j < frames; j = j + 1 {
          out[j] = v
        }
        return
      }
    }
    out[k] = param_event_value_at(events, i, v, prev_t, t)
  }
}

///|
fn ParamState::schedule_set_value_at_time(
  self : ParamState,
  value : Double,
  start_time : Double,
) -> Unit raise AudioError {
  if !is_finite_d(value) || !is_finite_d(start_time) || start_time < 0.0 {
    raise RangeError(
      "set_value_at_time requires finite value and start_time >= 0",
    )
  }
  check_no_curve_at(self.events, start_time)
  insert_param_event(self.events, SetValue(value, start_time))
}

///|
fn ParamState::schedule_linear_ramp(
  self : ParamState,
  value : Double,
  end_time : Double,
) -> Unit raise AudioError {
  if !is_finite_d(value) || !is_finite_d(end_time) || end_time < 0.0 {
    raise RangeError(
      "linear_ramp_to_value_at_time requires finite value and end_time >= 0",
    )
  }
  check_no_curve_at(self.events, end_time)
  insert_param_event(self.events, LinearRamp(value, end_time))
}

///|
fn ParamState::schedule_exponential_ramp(
  self : ParamState,
  value : Double,
  end_time : Double,
) -> Unit raise AudioError {
  if !is_finite_d(value) ||
    value == 0.0 ||
    !is_finite_d(end_time) ||
    end_time < 0.0 {
    raise RangeError(
      "exponential_ramp_to_value_at_time requires non-zero value and end_time >= 0",
    )
  }
  let start_v = eval_intrinsic_at(self, end_time)
  if start_v == 0.0 || (start_v > 0.0) != (value > 0.0) {
    raise RangeError(
      "exponential_ramp_to_value_at_time requires matching non-zero sign",
    )
  }
  check_no_curve_at(self.events, end_time)
  insert_param_event(self.events, ExponentialRamp(value, end_time))
}

///|
fn ParamState::schedule_set_target(
  self : ParamState,
  target : Double,
  start_time : Double,
  time_constant : Double,
) -> Unit raise AudioError {
  if !is_finite_d(target) ||
    !is_finite_d(start_time) ||
    start_time < 0.0 ||
    !is_finite_d(time_constant) ||
    time_constant < 0.0 {
    raise RangeError(
      "set_target_at_time requires finite target, start_time >= 0, time_constant >= 0",
    )
  }
  check_no_curve_at(self.events, start_time)
  insert_param_event(self.events, SetTarget(target, start_time, time_constant))
}

///|
fn ParamState::schedule_set_value_curve(
  self : ParamState,
  values : ArrayView[Double],
  start_time : Double,
  duration : Double,
) -> Unit raise AudioError {
  if values.length() < 2 {
    raise RangeError("set_value_curve_at_time requires >= 2 values")
  }
  if !is_finite_d(start_time) ||
    start_time < 0.0 ||
    !is_finite_d(duration) ||
    duration <= 0.0 {
    raise RangeError(
      "set_value_curve_at_time requires start_time >= 0 and duration > 0",
    )
  }
  check_curve_interval_free(self.events, start_time, duration)
  let copy = FixedArray::makei(values.length(), fn(i) { values[i] })
  insert_param_event(self.events, SetValueCurve(copy, start_time, duration))
}

///|
fn ParamState::schedule_cancel(
  self : ParamState,
  cancel_time : Double,
) -> Unit raise AudioError {
  if !is_finite_d(cancel_time) || cancel_time < 0.0 {
    raise RangeError("cancel_scheduled_values requires cancel_time >= 0")
  }
  let mut w = 0
  for i = 0; i < self.events.length(); i = i + 1 {
    let ev = self.events[i]
    if param_event_time(ev) < cancel_time {
      if w != i {
        self.events[w] = ev
      }
      w += 1
    }
  }
  self.events.truncate(w)
}

///|
fn ParamState::schedule_cancel_and_hold(
  self : ParamState,
  cancel_time : Double,
) -> Unit raise AudioError {
  if !is_finite_d(cancel_time) || cancel_time < 0.0 {
    raise RangeError("cancel_and_hold_at_time requires cancel_time >= 0")
  }
  let held = eval_intrinsic_at(self, cancel_time)
  let mut w = 0
  for i = 0; i < self.events.length(); i = i + 1 {
    let ev = self.events[i]
    if param_event_time(ev) < cancel_time {
      if w != i {
        self.events[w] = ev
      }
      w += 1
    }
  }
  self.events.truncate(w)
  insert_param_event(self.events, SetValue(held, cancel_time))
}
