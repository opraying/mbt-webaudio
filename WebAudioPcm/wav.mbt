///|
/// - **Overlay**: builder-values
///
/// Target-neutral RIFF/WAVE PCM codecs (`decode_wav`, `encode_wav_pcm16`,
/// `encode_wav_f32`) supporting 8/16/24/32-bit PCM and 32-bit IEEE float.

///|
/// Errors raised by RIFF/WAVE decoding and encoding helpers.
pub(all) suberror PcmError {
  InvalidWav(String)
  RangeError(String)
  NotSupported(String)
}

///|
pub impl Show for PcmError with fn output(self, logger) {
  match self {
    InvalidWav(msg) => logger.write_string("InvalidWav: \{msg}")
    RangeError(msg) => logger.write_string("RangeError: \{msg}")
    NotSupported(msg) => logger.write_string("NotSupported: \{msg}")
  }
}

///|
pub extend PcmError with Show::{output, to_string}

///|
/// Decoded interleaved signed-16-bit PCM clip (`-32768..32767` per sample).
pub(all) struct WavPcm {
  sample_rate : Int32
  channels : Int32
  /// Sample frames (samples per channel).
  frames : Int32
  /// Interleaved s16 samples stored as Int (`-32768..32767`).
  data : FixedArray[Int32]
}

///|
/// Convert interleaved s16 samples in `WavPcm` to normalized float32 (`[-1.0, 1.0]`).
pub fn WavPcm::to_f32_interleaved(self : WavPcm) -> FixedArray[Float] {
  let n = self.data.length()
  FixedArray::makei(n, fn(i) {
    Float::from_double(self.data[i].to_double() / 32768.0)
  })
}

///|
fn read_u16_le(bytes : BytesView, off : Int32) -> Int32 {
  bytes[off].to_int() | (bytes[off + 1].to_int() << 8)
}

///|
fn read_u32_le(bytes : BytesView, off : Int32) -> UInt32 {
  bytes[off].to_uint() |
  (bytes[off + 1].to_uint() << 8) |
  (bytes[off + 2].to_uint() << 16) |
  (bytes[off + 3].to_uint() << 24)
}

///|
fn tag_eq(
  bytes : BytesView,
  off : Int32,
  b0 : Byte,
  b1 : Byte,
  b2 : Byte,
  b3 : Byte,
) -> Bool {
  bytes[off] == b0 &&
  bytes[off + 1] == b1 &&
  bytes[off + 2] == b2 &&
  bytes[off + 3] == b3
}

///|
fn clamp_s16(v : Double) -> Int32 {
  let scaled = (v * 32768.0).round().to_int()
  if scaled < -32768 {
    -32768
  } else if scaled > 32767 {
    32767
  } else {
    scaled
  }
}

///|
/// Decode a RIFF/WAVE buffer (8/16/24/32-bit PCM or 32-bit IEEE float) into `WavPcm`.
pub fn decode_wav(bytes : BytesView) -> WavPcm raise PcmError {
  let len = bytes.length()
  if len < 44 {
    raise InvalidWav("WAV data too short (\{len} bytes)")
  }
  if !tag_eq(bytes, 0, b'R', b'I', b'F', b'F') ||
    !tag_eq(bytes, 8, b'W', b'A', b'V', b'E') {
    raise InvalidWav("Missing RIFF/WAVE header")
  }
  let mut has_fmt = false
  let mut audio_format = 0
  let mut channels = 0
  let mut sample_rate = 0
  let mut bits_per_sample = 0
  let mut has_data = false
  let mut data_off = 0
  let mut data_len = 0

  let mut off = 12
  while off + 8 <= len {
    let chunk_size = read_u32_le(bytes, off + 4).reinterpret_as_int()
    if chunk_size < 0 {
      raise InvalidWav("Invalid negative WAV chunk size")
    }
    let body = off + 8
    let avail = len - body
    let clamped = if chunk_size > avail { avail } else { chunk_size }
    if tag_eq(bytes, off, b'f', b'm', b't', b' ') {
      if clamped < 16 {
        raise InvalidWav("WAV fmt chunk shorter than 16 bytes")
      }
      audio_format = read_u16_le(bytes, body)
      channels = read_u16_le(bytes, body + 2)
      sample_rate = read_u32_le(bytes, body + 4).reinterpret_as_int()
      bits_per_sample = read_u16_le(bytes, body + 14)
      has_fmt = true
    } else if tag_eq(bytes, off, b'd', b'a', b't', b'a') {
      data_off = body
      data_len = clamped
      has_data = true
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
  if channels < 1 || channels > 32 {
    raise NotSupported("WAV channel count \{channels} out of range 1..=32")
  }
  if sample_rate <= 0 {
    raise InvalidWav("WAV sample_rate must be positive")
  }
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
    raise NotSupported(
      "Unsupported WAV format tag \{audio_format} with \{bits_per_sample}-bit samples",
    )
  }
  let bytes_per_sample = bits_per_sample / 8
  let frame_stride = channels * bytes_per_sample
  let frames = data_len / frame_stride
  if frames < 1 {
    raise InvalidWav("WAV data chunk contains zero complete frames")
  }
  let total_samples = frames * channels
  let data = FixedArray::make(total_samples, 0)
  for f = 0; f < frames; f = f + 1 {
    let base = data_off + f * frame_stride
    for ch = 0; ch < channels; ch = ch + 1 {
      let pos = base + ch * bytes_per_sample
      let s16 = if audio_format == 3 {
        let bits = read_u32_le(bytes, pos)
        clamp_s16(Float::reinterpret_from_uint(bits).to_double())
      } else if bits_per_sample == 8 {
        (bytes[pos].to_int() - 128) * 256
      } else if bits_per_sample == 16 {
        let u = read_u16_le(bytes, pos)
        if u >= 32768 {
          u - 65536
        } else {
          u
        }
      } else if bits_per_sample == 24 {
        let u = bytes[pos].to_int() |
          (bytes[pos + 1].to_int() << 8) |
          (bytes[pos + 2].to_int() << 16)
        let s24 = if u >= 8388608 { u - 16777216 } else { u }
        s24 >> 8
      } else {
        let s32 = read_u32_le(bytes, pos).reinterpret_as_int()
        s32 >> 16
      }
      data[f * channels + ch] = s16
    }
  }
  { sample_rate, channels, frames, data, }
}

///|
fn write_u16_le(out : FixedArray[Byte], off : Int32, v : Int32) -> Unit {
  out[off] = (v & 0xff).to_byte()
  out[off + 1] = ((v >> 8) & 0xff).to_byte()
}

///|
fn write_u32_le(out : FixedArray[Byte], off : Int32, v : UInt32) -> Unit {
  out[off] = (v & 0xffU).to_byte()
  out[off + 1] = ((v >> 8) & 0xffU).to_byte()
  out[off + 2] = ((v >> 16) & 0xffU).to_byte()
  out[off + 3] = ((v >> 24) & 0xffU).to_byte()
}

///|
fn write_wav_header(
  out : FixedArray[Byte],
  audio_format : Int32,
  channels : Int32,
  sample_rate : Int32,
  bits_per_sample : Int32,
  data_bytes : Int32,
) -> Unit {
  out[0] = b'R'
  out[1] = b'I'
  out[2] = b'F'
  out[3] = b'F'
  write_u32_le(out, 4, (36 + data_bytes).reinterpret_as_uint())
  out[8] = b'W'
  out[9] = b'A'
  out[10] = b'V'
  out[11] = b'E'
  out[12] = b'f'
  out[13] = b'm'
  out[14] = b't'
  out[15] = b' '
  write_u32_le(out, 16, 16U)
  write_u16_le(out, 20, audio_format)
  write_u16_le(out, 22, channels)
  write_u32_le(out, 24, sample_rate.reinterpret_as_uint())
  let block_align = channels * (bits_per_sample / 8)
  write_u32_le(out, 28, (sample_rate * block_align).reinterpret_as_uint())
  write_u16_le(out, 32, block_align)
  write_u16_le(out, 34, bits_per_sample)
  out[36] = b'd'
  out[37] = b'a'
  out[38] = b't'
  out[39] = b'a'
  write_u32_le(out, 40, data_bytes.reinterpret_as_uint())
}

///|
/// Encode interleaved float32 samples (`[-1.0, 1.0]`) into a RIFF/WAVE 16-bit PCM byte buffer.
pub fn encode_wav_pcm16(
  samples : ArrayView[Float],
  sample_rate~ : Int32,
  channels~ : Int32,
) -> Bytes raise PcmError {
  if channels < 1 || channels > 32 {
    raise RangeError("channels must be in 1..=32 (got \{channels})")
  }
  if sample_rate <= 0 {
    raise RangeError("sample_rate must be > 0 (got \{sample_rate})")
  }
  if samples.length() == 0 || samples.length() % channels != 0 {
    raise RangeError("sample count must be a positive multiple of channels")
  }
  let data_bytes = samples.length() * 2
  let out = FixedArray::make(44 + data_bytes, b'\x00')
  write_wav_header(out, 1, channels, sample_rate, 16, data_bytes)
  for i = 0; i < samples.length(); i = i + 1 {
    let s16 = clamp_s16(samples[i].to_double()) & 0xffff
    let off = 44 + i * 2
    out[off] = (s16 & 0xff).to_byte()
    out[off + 1] = ((s16 >> 8) & 0xff).to_byte()
  }
  Bytes::from_array(out[:])
}

///|
/// Encode interleaved float32 samples into a RIFF/WAVE 32-bit IEEE float byte buffer.
pub fn encode_wav_f32(
  samples : ArrayView[Float],
  sample_rate~ : Int32,
  channels~ : Int32,
) -> Bytes raise PcmError {
  if channels < 1 || channels > 32 {
    raise RangeError("channels must be in 1..=32 (got \{channels})")
  }
  if sample_rate <= 0 {
    raise RangeError("sample_rate must be > 0 (got \{sample_rate})")
  }
  if samples.length() == 0 || samples.length() % channels != 0 {
    raise RangeError("sample count must be a positive multiple of channels")
  }
  let data_bytes = samples.length() * 4
  let out = FixedArray::make(44 + data_bytes, b'\x00')
  write_wav_header(out, 3, channels, sample_rate, 32, data_bytes)
  for i = 0; i < samples.length(); i = i + 1 {
    let bits = samples[i].reinterpret_as_uint()
    let off = 44 + i * 4
    out[off] = (bits & 0xffU).to_byte()
    out[off + 1] = ((bits >> 8) & 0xffU).to_byte()
    out[off + 2] = ((bits >> 16) & 0xffU).to_byte()
    out[off + 3] = ((bits >> 24) & 0xffU).to_byte()
  }
  Bytes::from_array(out[:])
}
