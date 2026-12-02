///|
/// - **Overlay**: builder-values
///
/// W3C `PeriodicWave` Fourier coefficient table for `OscillatorNode`.

///|
/// Immutable Fourier-series harmonic specification (`real` cosine, `imag` sine).
pub struct PeriodicWave {
  priv real : FixedArray[Double]
  priv imag : FixedArray[Double]
  priv disable_normalization : Bool
}

///|
/// Construct a `PeriodicWave` from `real` (cosine) and `imag` (sine) Fourier coefficients.
/// Per W3C Web Audio §1.34, `real` and `imag` must have equal length `>= 2`.
pub fn PeriodicWave::new(
  real : ArrayView[Double],
  imag : ArrayView[Double],
  disable_normalization~ : Bool = false,
) -> PeriodicWave raise AudioError {
  if real.length() < 2 || real.length() != imag.length() {
    raise IndexSize(
      "PeriodicWave real/imag must have equal length >= 2 (got \{real.length()} and \{imag.length()})",
    )
  }
  let r = FixedArray::makei(real.length(), fn(i) { real[i] })
  let im = FixedArray::makei(imag.length(), fn(i) { imag[i] })
  { real: r, imag: im, disable_normalization, }
}

///|
/// Return a view of the cosine (`real`) Fourier coefficients.
pub fn PeriodicWave::real(self : PeriodicWave) -> ArrayView[Double] {
  self.real[:]
}

///|
/// Return a view of the sine (`imag`) Fourier coefficients.
pub fn PeriodicWave::imag(self : PeriodicWave) -> ArrayView[Double] {
  self.imag[:]
}

///|
/// Return whether peak normalization is disabled for this wave.
pub fn PeriodicWave::disable_normalization(self : PeriodicWave) -> Bool {
  self.disable_normalization
}
