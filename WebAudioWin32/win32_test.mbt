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
