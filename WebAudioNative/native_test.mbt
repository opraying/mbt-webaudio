///|
test "WebAudioNative: NativeAudioStream open, start, monitor tap, pause, close" {
  let stream = @WebAudioNative.NativeAudioStream::open(
    sample_rate=48000.0,
    channels=2,
    frames_per_buffer=256,
  )
  assert_true(stream.capacity_frames() >= 16384)
  assert_true(stream.backend_name().length() > 0)
  stream.enable_monitor(capacity_frames=48000)
  stream.start()
  // Push 4096 stereo frames of a low-volume 440Hz tone (quiet so host speakers stay gentle)
  let frames = 4096
  let samples = FixedArray::make(frames * 2, Float::from_int(0))
  for i = 0; i < frames; i = i + 1 {
    let v = Float::from_double(
      0.05 * @math.sin(2.0 * @math.PI * 440.0 * i.to_double() / 48000.0),
    )
    samples[i * 2] = v
    samples[i * 2 + 1] = v
  }
  let written = stream.write_interleaved_f32(samples[:])
  assert_eq(written, frames)
  @WebAudioNative.sleep_ms(120)
  assert_true(stream.frames_rendered() > 0L)
  let mon = FixedArray::make(4096, Float::from_int(0))
  let read = stream.read_monitored_f32(mon)
  assert_true(read > 0)
  let mut energy = 0.0
  for i = 0; i < read; i = i + 1 {
    let v = mon[i].to_double()
    energy += v * v
  }
  assert_true(energy > 0.01)
  stream.pause()
  stream.close()
}

///|
test "WebAudioNative: NativeAudioBackend and default_audio_context" {
  let backend = @WebAudioNative.NativeAudioBackend::new()
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    backend~,
  )
  assert_true(backend.enable_live_monitor(capacity_frames=48000))
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.05)
  osc.connect(gain)
  gain.connect(ctx.destination())
  osc.start(when=0.0)
  let pumped = ctx.pump(max_quanta=24)
  assert_eq(pumped, 24 * @WebAudio.RENDER_QUANTUM_FRAMES)
  @WebAudioNative.sleep_ms(100)
  let mon = FixedArray::make(4096, Float::from_int(0))
  let read = backend.read_live_monitored_f32(mon)
  assert_true(read > 0)
  ctx.close_sync()
}
