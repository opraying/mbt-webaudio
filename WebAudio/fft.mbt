///|
/// - **Overlay**: c-procedural
///
/// Iterative Radix-2 Cooley-Tukey FFT and W3C Blackman windowing kernels.

///|
/// `cos(-2*pi / 2^k)` for `k = 0..16` (stage lengths `2^1..2^16` use `k >= 1`).
let stage_cos : FixedArray[Double] = FixedArray::makei(17, fn(k) {
  @math.cos(-2.0 * @math.PI / (1 << k).to_double())
})

///|
/// `sin(-2*pi / 2^k)` for `k = 0..16` (stage lengths `2^1..2^16` use `k >= 1`).
let stage_sin : FixedArray[Double] = FixedArray::makei(17, fn(k) {
  @math.sin(-2.0 * @math.PI / (1 << k).to_double())
})

///|
fn fft_radix2_inplace(re : FixedArray[Double], im : FixedArray[Double]) -> Unit {
  let n = re.length()
  if n <= 1 {
    return
  }
  if im.length() < n {
    abort("fft_radix2_inplace: im shorter than re")
  }
  let mut j = 0
  for i = 1; i < n; i = i + 1 {
    let mut bit = n >> 1
    while (j & bit) != 0 {
      j = j ^ bit
      bit = bit >> 1
    }
    j = j ^ bit
    if i < j {
      let tr = re[i]
      let ti = im[i]
      re[i] = re[j]
      im[i] = im[j]
      re[j] = tr
      im[j] = ti
    }
  }
  let mut len = 2
  let mut stage = 1
  while len <= n {
    let half = len >> 1
    let mut wlen_r = 0.0
    let mut wlen_i = 0.0
    if stage < stage_cos.length() {
      wlen_r = stage_cos[stage]
      wlen_i = stage_sin[stage]
    } else {
      let ang = -2.0 * @math.PI / len.to_double()
      wlen_r = @math.cos(ang)
      wlen_i = @math.sin(ang)
    }
    let mut i = 0
    while i < n {
      let mut wr = 1.0
      let mut wi = 0.0
      // `i1 = i + k + half < i + len <= n` and `im.length() >= n` (checked
      // above): the butterfly indices are always in range.
      for k = 0; k < half; k = k + 1 {
        let i0 = i + k
        let i1 = i0 + half
        let ur = re.unsafe_get(i0)
        let ui = im.unsafe_get(i0)
        let r1 = re.unsafe_get(i1)
        let m1 = im.unsafe_get(i1)
        let vr = r1 * wr - m1 * wi
        let vi = r1 * wi + m1 * wr
        re.unsafe_set(i0, ur + vr)
        im.unsafe_set(i0, ui + vi)
        re.unsafe_set(i1, ur - vr)
        im.unsafe_set(i1, ui - vi)
        let next_wr = wr * wlen_r - wi * wlen_i
        wi = wr * wlen_i + wi * wlen_r
        wr = next_wr
      }
      i += len
    }
    len = len << 1
    stage += 1
  }
}

///|
fn ifft_radix2_inplace(
  re : FixedArray[Double],
  im : FixedArray[Double],
) -> Unit {
  let n = re.length()
  if n <= 1 {
    return
  }
  for i = 0; i < n; i = i + 1 {
    im[i] = -im[i]
  }
  fft_radix2_inplace(re, im)
  let inv_n = 1.0 / n.to_double()
  for i = 0; i < n; i = i + 1 {
    re[i] = re[i] * inv_n
    im[i] = -im[i] * inv_n
  }
}

///|
fn make_blackman_window(n : Int32) -> FixedArray[Double] {
  let a0 = 0.42
  let a1 = 0.5
  let a2 = 0.08
  let nf = n.to_double()
  FixedArray::makei(n, fn(i) {
    let phase = 2.0 * @math.PI * i.to_double() / nf
    a0 - a1 * @math.cos(phase) + a2 * @math.cos(2.0 * phase)
  })
}

///|
fn is_block_constant(buf : FixedArray[Double]) -> Bool {
  let v0 = buf[0]
  for i = 1; i < RENDER_QUANTUM_FRAMES; i = i + 1 {
    if buf[i] != v0 {
      return false
    }
  }
  true
}

///|
fn neg_inf_f32() -> Float {
  Float::reinterpret_from_uint(0xFF800000U)
}
