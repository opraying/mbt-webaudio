///|
/// JS target: `@math.ln` is `Math.log` (no allocation); keep it for parity.
fn dsp_ln(x : Double) -> Double {
  @math.ln(x)
}
