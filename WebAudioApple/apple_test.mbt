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
