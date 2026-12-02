///|
test "WebAudioWin32: mock Win32AudioStream push and drain round-trip" {
  let stream = @WebAudioWin32.Win32AudioStream::open_mock(
    sample_rate=48000.0,
    channels=2,
    ring_frames=4096,
  )
  assert_true(stream.is_mock())
  assert_eq(stream.backend_name(), "wasapi-mock")
  stream.start()
  let frames = 256
  let src = FixedArray::makei(frames * 2, fn(i) {
    let f = i / 2
    let phase = 6.283185307179586 * 440.0 * f.to_double() / 48000.0
    Float::from_double(@math.sin(phase) * 0.5)
  })
  let pushed = stream.push_f32_array(src[:])
  assert_eq(pushed, frames)
  assert_true(stream.frames_written() >= frames.to_uint64())
  let drained = stream.drain_mock_f32_bytes(frames)
  assert_eq(drained.length(), frames * 2 * 4)
  assert_true(stream.frames_played() >= frames.to_uint64())
  stream.suspend()
  stream.resume_()
  stream.close()
}

///|
test "WebAudioWin32: Win32AudioBackend mock driver pumps AudioContext" {
  let backend = @WebAudioWin32.Win32AudioBackend::new(mock=true)
  assert_eq(backend.hardware_backend_name(), "wasapi-mock")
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
      let drained = s.drain_mock_f32_bytes(1024)
      assert_eq(drained.length(), 1024 * 2 * 4)
    }
    None => fail("expected active Win32AudioStream")
  }
  ctx.close_sync()
}

///|
test "WebAudioWin32: Win32AudioCodec and Win32AudioInputDriver mock capture" {
  let codec = @WebAudioWin32.Win32AudioCodec::new()
  assert_eq(codec.codec_backend_name(), "win32-mediafoundation")
  let buf = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=64,
    sample_rate=48000.0,
  )
  buf.get_channel_data(0)[0] = Float::from_double(0.5)
  let wav = @WebAudio.encode_audio_buffer_wav(buf)
  let dec = codec.decode_audio_bytes(wav[:])
  assert_eq(dec.length(), 64)
  assert_eq(dec.number_of_channels(), 1)

  let in_drv = @WebAudioWin32.Win32AudioInputDriver::new(mock=true)
  let mic = in_drv.open_input_stream(48000.0, 1, 256)
  mic.start()
  match in_drv.last_stream() {
    Some(s) => {
      let src = FixedArray::make(128, Float::from_double(0.3))
      assert_eq(s.inject_mock_samples(src), 128)
    }
    None => fail("expected Win32AudioInputStream")
  }
  let out = FixedArray::make(128, Float::from_double(0.0))
  assert_eq(mic.pull_f32_samples(out, 128), 128)
  assert_true((out[0].to_double() - 0.3).abs() < 1.0e-5)
  mic.close()
}
