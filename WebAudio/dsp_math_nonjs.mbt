///|
/// Allocation-free natural log, bit-identical to `@math.ln` on non-JS
/// targets. `@math.ln` goes through a tuple-returning `frexp` helper that
/// heap-allocates on every call; this inlines the same fdlibm-derived
/// algorithm (same constants, same operation order) with scalar locals so the
/// compressor detector can call it per sample.
fn dsp_ln(x : Double) -> Double {
  let l1 = 6.666666666666735130e-01
  let l2 = 3.999999999940941908e-01
  let l3 = 2.857142874366239149e-01
  let l4 = 2.222219843214978396e-01
  let l5 = 1.818357216161805012e-01
  let l6 = 1.531383769920937332e-01
  let l7 = 1.479819860511658591e-01
  let ln2_hi = 6.93147180369123816490e-01
  let ln2_lo = 1.90821492927058770002e-10
  let sqrt2_half = 1.41421356237309504880168872420969807856967187537694807317667974 /
    2.0
  if x < 0.0 {
    return 0.0 / 0.0
  } else if !x.is_finite() {
    return x
  } else if x == 0.0 {
    return -1.0 / 0.0
  }
  // frexp(x) without the tuple: x = f1 * 2^ki, f1 in [0.5, 1).
  let mut norm = x
  let mut ki = 0
  if x.abs() < 2.2250738585072014e-308 {
    norm = x * (1L << 52).to_double()
    ki = -52
  }
  let u = norm.reinterpret_as_uint64()
  ki = ki + ((u >> 52) & 0x7FF).to_int() - 1022
  let f1 = ((u & (0x7FFUL << 52).lnot()) | (1022UL << 52)).reinterpret_as_double()
  let mut f = 0.0
  let mut k = 0.0
  if f1 < sqrt2_half {
    f = f1 * 2.0 - 1.0
    k = (ki - 1).to_double()
  } else {
    f = f1 - 1.0
    k = ki.to_double()
  }
  let s = f / (2.0 + f)
  let s2 = s * s
  let s4 = s2 * s2
  let t1 = s2 * (l1 + s4 * (l3 + s4 * (l5 + s4 * l7)))
  let t2 = s4 * (l2 + s4 * (l4 + s4 * l6))
  let r = t1 + t2
  let hfsq = 0.5 * f * f
  k * ln2_hi - (hfsq - (s * (hfsq + r) + k * ln2_lo) - f)
}
