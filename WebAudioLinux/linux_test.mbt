///|
test "WebAudioLinux: LinuxAudioStream open, push, suspend, resume, close" {
  let stream = @WebAudioLinux.LinuxAudioStream::open(
    sample_rate=48000.0,
    channels=2,
    buffer_frames=2048,
    allow_null_fallback=true,
  )
  stream.start()
  let frames = 256
  let pcm = FixedArray::makei(frames * 2, fn(i) {
    let f = i / 2
    let phase = 6.283185307179586 * 440.0 * f.to_double() / 48000.0
    Float::from_double(@math.sin(phase) * 0.25)
  })
  let pushed = stream.push_f32_array(pcm[:])
  assert_true(pushed > 0)
  assert_true(stream.written_frames() >= pushed.to_uint64())
  stream.suspend()
  stream.resume_()
  stream.close()
}

///|
test "WebAudioLinux: LinuxAudioBackend and AudioContext live pump" {
  let backend = @WebAudioLinux.LinuxAudioBackend::new(allow_null_fallback=true)
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    backend=backend.as_backend(),
  )
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.2)
  osc.connect_to(gain).connect(ctx.destination())
  osc.start(when=0.0)
  let pushed = ctx.pump(max_quanta=8)
  assert_true(pushed >= 512)
  assert_true(backend.last_stream() is Some(_))
  ctx.close_sync()
}

///|
test "WebAudioLinux: LinuxAudioCodec and LinuxAudioInputDriver loopback" {
  let codec = @WebAudioLinux.LinuxAudioCodec::new()
  assert_eq(codec.codec_backend_name(), "linux-gstreamer")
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

  let in_drv = @WebAudioLinux.LinuxAudioInputDriver::new(
    allow_null_fallback=true,
  )
  let mic = in_drv.open_input_stream(48000.0, 1, 256)
  mic.start()
  match in_drv.last_stream() {
    Some(s) => {
      let src = FixedArray::make(128, Float::from_double(0.25))
      assert_eq(s.inject_test_samples(src), 128)
    }
    None => fail("expected LinuxAudioInputStream")
  }
  let out = FixedArray::make(128, Float::from_double(0.0))
  assert_eq(mic.pull_f32_samples(out, 128), 128)
  assert_true((out[0].to_double() - 0.25).abs() < 1.0e-5)
  mic.close()
}
