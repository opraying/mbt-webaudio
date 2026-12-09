///|
/// The live capture lane goes through `@AudioToolbox.PcmInputStream` (zero-GIL
/// real-time C ring). Its offline mode exercises the same handle/ring code path
/// without microphone hardware or permissions.
test "AppleAudioInputStream: PcmInputStream lane (offline) push/pull/suspend/close" {
  let pcm = @AudioToolbox.PcmInputStream::open(
    sample_rate=48000.0,
    channels=2,
    frames_per_buffer=256,
    ring_capacity_frames=4096,
    offline=true,
  )
  let s = AppleAudioInputStream::from_pcm(pcm)
  let h : &@WebAudio.AudioInputStreamHandle = s
  assert_eq(h.sample_rate(), 48000.0)
  assert_eq(h.channels(), 2)
  assert_eq(h.available_read_frames(), 0)
  h.start()
  let frames = 300
  let src = FixedArray::makei(frames * 2, fn(i) {
    Float::from_double(i.to_double() / 1024.0)
  })
  assert_eq(s.inject_offline_samples(src), frames)
  assert_eq(h.available_read_frames(), frames)
  // Partial pull bounded by max_frames, then the rest.
  let out = FixedArray::make(frames * 2, Float::from_double(-1.0))
  assert_eq(h.pull_f32_samples(out, 128), 128)
  for i = 0; i < 128 * 2; i = i + 1 {
    assert_eq(out[i], src[i])
  }
  let rest = FixedArray::make(frames * 2, Float::from_double(-1.0))
  assert_eq(h.pull_f32_samples(rest, 1000), frames - 128)
  for i = 0; i < (frames - 128) * 2; i = i + 1 {
    assert_eq(rest[i], src[128 * 2 + i])
  }
  assert_eq(h.available_read_frames(), 0)
  // frame_count clamps the injected slice.
  assert_eq(s.inject_offline_samples(src, frame_count=10), 10)
  assert_eq(h.available_read_frames(), 10)
  h.suspend()
  h.resume_()
  h.close()
  h.close()
  assert_eq(h.available_read_frames(), 0)
  assert_eq(h.pull_f32_samples(out, 10), 0)
  assert_eq(s.inject_offline_samples(src), -1)
  let mut raised = false
  h.start() catch {
    @WebAudio.AudioError::InvalidState(_) => raised = true
    _ => ()
  }
  assert_true(raised)
}

///|
test "AppleAudioInputStream: offline loopback lane unchanged" {
  let s = AppleAudioInputStream::open_offline(sample_rate=44100.0, channels=1)
  let h : &@WebAudio.AudioInputStreamHandle = s
  h.start()
  assert_eq(h.sample_rate(), 44100.0)
  assert_eq(
    s.inject_offline_samples(FixedArray::make(64, Float::from_double(0.5))),
    64,
  )
  let out = FixedArray::make(64, Float::from_double(0.0))
  assert_eq(h.pull_f32_samples(out, 64), 64)
  assert_eq(out[63], Float::from_double(0.5))
  h.close()
}
