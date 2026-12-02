///|
/// - **Overlay**: builder-values
///
/// Memory-resident multi-channel IEEE-754 float32 `AudioBuffer` and RIFF/WAVE
/// decode/encode helpers.

///|
/// Multi-channel planar float32 audio clip per W3C Web Audio `AudioBuffer`.
pub struct AudioBuffer {
  priv sample_rate_hz : Double
  priv frame_count : Int32
  priv channels : Array[FixedArray[Float]]
}

///|
/// Construct a zero-initialized `AudioBuffer` (`number_of_channels` 1..=32, `length >= 1`, `sample_rate > 0`).
pub fn AudioBuffer::new(
  number_of_channels~ : Int32,
  length~ : Int32,
  sample_rate~ : Double,
) -> AudioBuffer raise AudioError {
  if number_of_channels < 1 || number_of_channels > 32 {
    raise NotSupported(
      "number_of_channels must be in 1..=32 (got \{number_of_channels})",
    )
  }
  if length < 1 {
    raise NotSupported("AudioBuffer length must be >= 1 (got \{length})")
  }
  if !is_finite_d(sample_rate) || sample_rate <= 0.0 {
    raise NotSupported("AudioBuffer sample_rate must be > 0")
  }
  let channels = Array::makei(number_of_channels, _ => {
    FixedArray::make(length, Float::from_double(0.0))
  })
  { sample_rate_hz: sample_rate, frame_count: length, channels, }
}

///|
/// Construct an `AudioBuffer` from pre-populated planar float32 channel arrays.
pub fn AudioBuffer::from_planar(
  planes : ArrayView[FixedArray[Float]],
  sample_rate~ : Double,
) -> AudioBuffer raise AudioError {
  if planes.length() < 1 || planes.length() > 32 {
    raise NotSupported(
      "number_of_channels must be in 1..=32 (got \{planes.length()})",
    )
  }
  let length = planes[0].length()
  if length < 1 {
    raise NotSupported("AudioBuffer length must be >= 1")
  }
  if !is_finite_d(sample_rate) || sample_rate <= 0.0 {
    raise NotSupported("AudioBuffer sample_rate must be > 0")
  }
  let channels : Array[FixedArray[Float]] = []
  for plane in planes {
    if plane.length() != length {
      raise RangeError("All channel planes must have identical length")
    }
    let copy = FixedArray::makei(length, fn(i) { plane[i] })
    channels.push(copy)
  }
  { sample_rate_hz: sample_rate, frame_count: length, channels, }
}

///|
/// Construct a planar `AudioBuffer` by deinterleaving `[L0, R0, L1, R1, ...]` float32 samples.
pub fn AudioBuffer::from_interleaved_f32(
  samples : ArrayView[Float],
  number_of_channels~ : Int32,
  sample_rate~ : Double,
) -> AudioBuffer raise AudioError {
  if number_of_channels < 1 || number_of_channels > 32 {
    raise NotSupported(
      "number_of_channels must be in 1..=32 (got \{number_of_channels})",
    )
  }
  let frames = samples.length() / number_of_channels
  if frames < 1 {
    raise NotSupported("AudioBuffer length must be >= 1")
  }
  let buf = AudioBuffer::new(number_of_channels~, length=frames, sample_rate~)
  for f = 0; f < frames; f = f + 1 {
    let base = f * number_of_channels
    for c = 0; c < number_of_channels; c = c + 1 {
      buf.channels[c][f] = samples[base + c]
    }
  }
  buf
}

///|
/// Sniff the encoded audio container/codec format from leading magic bytes.
/// Returns one of `"wav"`, `"flac"`, `"ogg"`, `"mp3"`, `"m4a"`, `"aiff"`, `"aac"`, `"webm"`, or `"unknown"`.
pub fn sniff_audio_format(data : BytesView) -> String {
  let n = data.length()
  if n >= 12 &&
    wav_tag_eq(data, 0, b'R', b'I', b'F', b'F') &&
    wav_tag_eq(data, 8, b'W', b'A', b'V', b'E') {
    return "wav"
  }
  if n >= 4 && wav_tag_eq(data, 0, b'f', b'L', b'a', b'C') {
    return "flac"
  }
  if n >= 4 && wav_tag_eq(data, 0, b'O', b'g', b'g', b'S') {
    return "ogg"
  }
  if n >= 12 &&
    wav_tag_eq(data, 0, b'F', b'O', b'R', b'M') &&
    (
      wav_tag_eq(data, 8, b'A', b'I', b'F', b'F') ||
      wav_tag_eq(data, 8, b'A', b'I', b'F', b'C')
    ) {
    return "aiff"
  }
  if n >= 8 && wav_tag_eq(data, 4, b'f', b't', b'y', b'p') {
    return "m4a"
  }
  if n >= 4 && wav_tag_eq(data, 0, b'A', b'D', b'I', b'F') {
    return "aac"
  }
  if n >= 4 &&
    data[0] == b'\x1A' &&
    data[1] == b'\x45' &&
    data[2] == b'\xDF' &&
    data[3] == b'\xA3' {
    return "webm"
  }
  if n >= 3 && data[0] == b'I' && data[1] == b'D' && data[2] == b'3' {
    return "mp3"
  }
  if n >= 2 && data[0] == b'\xFF' {
    let b1 = data[1].to_int()
    if (b1 & 0xF6) == 0xF0 {
      return "aac"
    }
    if (b1 & 0xE0) == 0xE0 &&
      (b1 & 0x18) != 0x08 &&
      (b1 & 0x06) != 0x00 &&
      (n < 3 || (data[2].to_int() & 0xF0) != 0xF0) {
      return "mp3"
    }
  }
  "unknown"
}

///|
/// Sample rate of the audio buffer in Hz.
pub fn AudioBuffer::sample_rate(self : AudioBuffer) -> Double {
  self.sample_rate_hz
}

///|
/// Length of each channel in sample frames.
pub fn AudioBuffer::length(self : AudioBuffer) -> Int32 {
  self.frame_count
}

///|
/// Number of discrete audio channels (`1..=32`).
pub fn AudioBuffer::number_of_channels(self : AudioBuffer) -> Int32 {
  self.channels.length()
}

///|
/// Duration of the buffer in seconds (`length / sample_rate`).
pub fn AudioBuffer::duration(self : AudioBuffer) -> Double {
  self.frame_count.to_double() / self.sample_rate_hz
}

///|
/// Return the mutable float32 sample array for `channel`.
pub fn AudioBuffer::get_channel_data(
  self : AudioBuffer,
  channel : Int32,
) -> FixedArray[Float] raise AudioError {
  if channel < 0 || channel >= self.channels.length() {
    raise RangeError("channel index \{channel} out of bounds")
  }
  self.channels[channel]
}

///|
/// Copy samples from `channel` starting at `buffer_offset` into `destination`.
pub fn AudioBuffer::copy_from_channel(
  self : AudioBuffer,
  destination : FixedArray[Float],
  channel : Int32,
  buffer_offset~ : Int32 = 0,
) -> Unit raise AudioError {
  if channel < 0 || channel >= self.channels.length() {
    raise RangeError("channel index \{channel} out of bounds")
  }
  if buffer_offset < 0 {
    raise RangeError("buffer_offset must be >= 0")
  }
  let src = self.channels[channel]
  let n = destination.length()
  for i = 0; i < n; i = i + 1 {
    let idx = buffer_offset + i
    destination[i] = if idx < self.frame_count {
      src[idx]
    } else {
      Float::from_double(0.0)
    }
  }
}

///|
/// Copy samples from `source` into `channel` starting at `buffer_offset`.
pub fn AudioBuffer::copy_to_channel(
  self : AudioBuffer,
  source : ArrayView[Float],
  channel : Int32,
  buffer_offset~ : Int32 = 0,
) -> Unit raise AudioError {
  if channel < 0 || channel >= self.channels.length() {
    raise RangeError("channel index \{channel} out of bounds")
  }
  if buffer_offset < 0 {
    raise RangeError("buffer_offset must be >= 0")
  }
  let dst = self.channels[channel]
  let n = source.length()
  for i = 0; i < n; i = i + 1 {
    let idx = buffer_offset + i
    if idx < self.frame_count {
      dst[idx] = source[i]
    }
  }
}

///|
/// Interleave all channels into a single `[L0, R0, L1, R1, ...]` float32 array.
pub fn AudioBuffer::to_interleaved_f32(self : AudioBuffer) -> FixedArray[Float] {
  let ch = self.channels.length()
  let frames = self.frame_count
  let out = FixedArray::make(frames * ch, Float::from_double(0.0))
  for f = 0; f < frames; f = f + 1 {
    let base = f * ch
    for c = 0; c < ch; c = c + 1 {
      out[base + c] = self.channels[c][f]
    }
  }
  out
}

///|
/// Resample `self` to `target_sample_rate` using 4-tap Hermite cubic interpolation (returns a copy if unchanged).
pub fn AudioBuffer::resample(
  self : AudioBuffer,
  target_sample_rate : Double,
) -> AudioBuffer raise AudioError {
  if !is_finite_d(target_sample_rate) || target_sample_rate <= 0.0 {
    raise RangeError("target_sample_rate must be > 0")
  }
  if (self.sample_rate_hz - target_sample_rate).abs() <= 0.1 {
    return AudioBuffer::from_planar(
      self.channels[:],
      sample_rate=target_sample_rate,
    )
  }
  let ratio = target_sample_rate / self.sample_rate_hz
  let mut target_len = (self.frame_count.to_double() * ratio).ceil().to_int()
  if target_len < 1 {
    target_len = 1
  }
  let ch = self.channels.length()
  let out = AudioBuffer::new(
    number_of_channels=ch,
    length=target_len,
    sample_rate=target_sample_rate,
  )
  let src_max = self.frame_count - 1
  let src_max_d = src_max.to_double()
  let step = self.sample_rate_hz / target_sample_rate
  for c = 0; c < ch; c = c + 1 {
    let src = self.channels[c]
    let dst = out.channels[c]
    for i = 0; i < target_len; i = i + 1 {
      let pos = clamp_d(i.to_double() * step, 0.0, src_max_d)
      let i0 = pos.floor().to_int()
      let frac = pos - i0.to_double()
      if frac == 0.0 || src_max <= 0 {
        dst[i] = src[i0]
      } else {
        let im1 = if i0 > 0 { i0 - 1 } else { 0 }
        let i1 = if i0 + 1 <= src_max { i0 + 1 } else { src_max }
        let i2 = if i0 + 2 <= src_max { i0 + 2 } else { src_max }
        let ym1 = src[im1].to_double()
        let y0 = src[i0].to_double()
        let y1 = src[i1].to_double()
        let y2 = src[i2].to_double()
        let c1 = 0.5 * (y1 - ym1)
        let c2 = ym1 - 2.5 * y0 + 2.0 * y1 - 0.5 * y2
        let c3 = 0.5 * (y2 - ym1) + 1.5 * (y0 - y1)
        dst[i] = Float::from_double(((c3 * frac + c2) * frac + c1) * frac + y0)
      }
    }
  }
  out
}

///|
fn wav_u16_le(data : BytesView, off : Int32) -> Int32 {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn wav_u32_le(data : BytesView, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn wav_tag_eq(
  data : BytesView,
  off : Int32,
  b0 : Byte,
  b1 : Byte,
  b2 : Byte,
  b3 : Byte,
) -> Bool {
  data[off] == b0 &&
  data[off + 1] == b1 &&
  data[off + 2] == b2 &&
  data[off + 3] == b3
}

///|
/// Decode a RIFF/WAVE file (8/16/24/32-bit PCM or 32-bit IEEE float) into an `AudioBuffer`.
pub fn decode_wav_bytes(data : BytesView) -> AudioBuffer raise AudioError {
  let len = data.length()
  if len < 44 {
    raise InvalidWav("WAV data too short (\{len} bytes)")
  }
  if !wav_tag_eq(data, 0, b'R', b'I', b'F', b'F') ||
    !wav_tag_eq(data, 8, b'W', b'A', b'V', b'E') {
    raise InvalidWav("Not a RIFF/WAVE file")
  }
  let mut has_fmt = false
  let mut audio_format = 0
  let mut num_channels = 0
  let mut sample_rate = 0
  let mut bits_per_sample = 0
  let mut has_data = false
  let mut data_off = 0
  let mut data_len = 0

  let mut off = 12
  while off + 8 <= len {
    let chunk_size = wav_u32_le(data, off + 4).reinterpret_as_int()
    if chunk_size < 0 {
      raise InvalidWav("Negative WAV chunk size")
    }
    let body = off + 8
    let avail = len - body
    let clamped = if chunk_size > avail { avail } else { chunk_size }
    if wav_tag_eq(data, off, b'f', b'm', b't', b' ') {
      if clamped < 16 {
        raise InvalidWav("WAV fmt chunk shorter than 16 bytes")
      }
      audio_format = wav_u16_le(data, body)
      num_channels = wav_u16_le(data, body + 2)
      sample_rate = wav_u32_le(data, body + 4).reinterpret_as_int()
      bits_per_sample = wav_u16_le(data, body + 14)
      has_fmt = true
    } else if wav_tag_eq(data, off, b'd', b'a', b't', b'a') {
      data_off = body
      data_len = clamped
      has_data = true
    }
    if chunk_size >= avail {
      break
    }
    let padded = if (chunk_size & 1) == 1 { chunk_size + 1 } else { chunk_size }
    if padded > avail {
      break
    }
    off = body + padded
  }

  if !has_fmt {
    raise InvalidWav("WAV missing fmt chunk")
  }
  if !has_data {
    raise InvalidWav("WAV missing data chunk")
  }
  if num_channels < 1 || num_channels > 32 {
    raise InvalidWav("WAV channel count \{num_channels} out of range 1..=32")
  }
  if sample_rate <= 0 {
    raise InvalidWav("WAV sample_rate must be positive")
  }
  let bytes_per_sample = bits_per_sample / 8
  let valid_fmt = (
      audio_format == 1 &&
      (
        bits_per_sample == 8 ||
        bits_per_sample == 16 ||
        bits_per_sample == 24 ||
        bits_per_sample == 32
      )
    ) ||
    (audio_format == 3 && bits_per_sample == 32)
  if !valid_fmt {
    raise InvalidWav(
      "unsupported WAV format tag \{audio_format} with \{bits_per_sample}-bit samples",
    )
  }
  let frame_stride = num_channels * bytes_per_sample
  let frames = data_len / frame_stride
  if frames < 1 {
    raise InvalidWav("WAV data chunk contains zero complete frames")
  }
  let buf = AudioBuffer::new(
    number_of_channels=num_channels,
    length=frames,
    sample_rate=sample_rate.to_double(),
  )
  for f = 0; f < frames; f = f + 1 {
    let base = data_off + f * frame_stride
    for ch = 0; ch < num_channels; ch = ch + 1 {
      let pos = base + ch * bytes_per_sample
      let sample_f64 = if audio_format == 3 {
        Float::reinterpret_from_uint(wav_u32_le(data, pos)).to_double()
      } else if bits_per_sample == 8 {
        (data[pos].to_int() - 128).to_double() / 128.0
      } else if bits_per_sample == 16 {
        let u = wav_u16_le(data, pos)
        let s = if u >= 32768 { u - 65536 } else { u }
        s.to_double() / 32768.0
      } else if bits_per_sample == 24 {
        let u = data[pos].to_int() |
          (data[pos + 1].to_int() << 8) |
          (data[pos + 2].to_int() << 16)
        let s = if u >= 8388608 { u - 16777216 } else { u }
        s.to_double() / 8388608.0
      } else {
        let s = wav_u32_le(data, pos).reinterpret_as_int()
        s.to_double() / 2147483648.0
      }
      buf.channels[ch][f] = Float::from_double(sample_f64)
    }
  }
  buf
}

///|
/// Encode an `AudioBuffer` into a 16-bit PCM RIFF/WAVE byte array.
pub fn encode_audio_buffer_wav(buf : AudioBuffer) -> Bytes raise AudioError {
  let interleaved = buf.to_interleaved_f32()
  @pcm.encode_wav_pcm16(
    interleaved[:],
    sample_rate=buf.sample_rate_hz.round().to_int(),
    channels=buf.channels.length(),
  ) catch {
    err => raise EncodingError("\{err}")
  }
}

///|
/// Encode an `AudioBuffer` into a 32-bit IEEE float RIFF/WAVE byte array.
pub fn encode_audio_buffer_wav_f32(buf : AudioBuffer) -> Bytes raise AudioError {
  let interleaved = buf.to_interleaved_f32()
  @pcm.encode_wav_f32(
    interleaved[:],
    sample_rate=buf.sample_rate_hz.round().to_int(),
    channels=buf.channels.length(),
  ) catch {
    err => raise EncodingError("\{err}")
  }
}
