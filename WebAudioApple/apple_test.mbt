///|
test "WebAudioApple: offline AppleAudioStream push and render_offline_f32 round-trip" {
  let stream = @WebAudioApple.AppleAudioStream::open_offline(
    sample_rate=48000.0,
    channels=2,
    frames_per_buffer=128,
    ring_capacity_frames=4096,
  )
  stream.start()
  let frames = 256
  let src = FixedArray::makei(frames * 2, fn(i) {
    let f = i / 2
    let phase = 6.283185307179586 * 440.0 * f.to_double() / 48000.0
    Float::from_double(@math.sin(phase) * 0.5)
  })
  let pushed = stream.push_f32_samples(src)
  assert_eq(pushed, frames)
  assert_eq(stream.buffered_frames(), frames)
  let out = FixedArray::make(frames * 2, Float::from_double(0.0))
  let pulled = stream.render_offline_f32(out, frame_count=frames)
  assert_eq(pulled, frames)
  assert_true(stream.frames_rendered() >= frames.to_uint64())
  let mut diff_max = 0.0
  for i = 0; i < frames * 2; i = i + 1 {
    let d = (src[i].to_double() - out[i].to_double()).abs()
    if d > diff_max {
      diff_max = d
    }
  }
  assert_true(diff_max < 1.0e-6)
  stream.suspend()
  stream.resume_()
  stream.close()
}

///|
test "WebAudioApple: AppleAudioBackend and AudioContext offline driver pump" {
  let backend = @WebAudioApple.AppleAudioBackend::new(offline=true)
  assert_eq(backend.hardware_backend_name(), "coreaudio-offline")
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    backend=backend.as_backend(),
  )
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.25)
  osc.connect_to(gain).connect(ctx.destination())
  osc.start(when=0.0)
  let written = ctx.pump(max_quanta=8)
  assert_true(written >= 1024)
  match backend.last_stream() {
    Some(s) => {
      let out = FixedArray::make(1024 * 2, Float::from_double(0.0))
      let pulled = s.render_offline_f32(out, frame_count=1024)
      assert_eq(pulled, 1024)
      let mut energy = 0.0
      for i = 0; i < out.length(); i = i + 1 {
        let v = out[i].to_double()
        energy += v * v
      }
      assert_true(energy > 0.1)
    }
    None => fail("expected active AppleAudioStream")
  }
  ctx.close_sync()
}

///|
test "WebAudioApple: AppleAudioCodec decodes AIFF via AVAudioFile and offline mic capture" {
  // Build a minimal valid 4-frame mono 16-bit 44100 Hz AIFF (big-endian) to exercise
  // the real AVFoundation AVAudioFile non-WAV path on macOS!
  let aiff = Bytes::from_array([
    b'F', b'O', b'R', b'M', 0, 0, 0, 54, b'A', b'I', b'F', b'F',
    // COMM chunk (18 bytes)
     b'C', b'O', b'M', b'M', 0, 0, 0, 18, 0, 1, // 1 channel
     0, 0, 0, 4, // 4 sample frames
     0, 16, // 16 bits/sample
     0x40, 0x0E, 0xAC, 0x44, 0, 0, 0, 0, 0, 0, // 44100.0 in 80-bit extended
    // SSND chunk (16 bytes: 8 header + 8 PCM)
     b'S', b'S', b'N', b'D', 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0x00, 0x00, 0x40,
    0x00, 0xC0, 0x00, 0x7F, 0xFF,
  ])
  let codec = @WebAudioApple.AppleAudioCodec::new()
  assert_eq(codec.codec_backend_name(), "apple-avfoundation")
  let decoded = codec.decode_audio_bytes(aiff[:])
  assert_eq(decoded.number_of_channels(), 1)
  assert_eq(decoded.length(), 4)
  assert_true((decoded.sample_rate() - 44100.0).abs() < 1.0)
  let ch0 = decoded.get_channel_data(0)
  assert_true((ch0[1].to_double() - 0.5).abs() < 0.01)
  assert_true((ch0[2].to_double() + 0.5).abs() < 0.01)

  // Offline AppleAudioInputDriver -> MediaStreamAudioSourceNode
  let backend = @WebAudioApple.AppleAudioBackend::new(offline=true)
  let mic = backend.input_driver().open_input_stream(48000.0, 1, 256)
  mic.start()
  match backend.input_driver().last_stream() {
    Some(s) => {
      let dc = FixedArray::make(256, Float::from_double(0.4))
      assert_eq(s.inject_offline_samples(dc), 256)
    }
    None => fail("expected offline AppleAudioInputStream")
  }
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=1,
    backend=backend.as_backend(),
  )
  let src = ctx.create_media_stream_source(mic)
  src.connect(ctx.destination())
  assert_eq(ctx.pump(max_quanta=2), 256)
  mic.close()
  ctx.close_sync()
}
