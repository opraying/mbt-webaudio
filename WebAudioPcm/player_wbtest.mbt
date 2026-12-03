///|
test "NullAudioOps stereo frame cursor and AudioCuePort overwrite pump" {
  let samples : Array[Float] = [
    Float::from_double(0.25),
    Float::from_double(-0.25),
    Float::from_double(0.5),
    Float::from_double(-0.5),
    Float::from_double(0.75),
    Float::from_double(-0.75),
  ]
  let wav = encode_wav_pcm16(samples[:], sample_rate=48000, channels=2)
  let cues = AudioCuePort::new()
  cues.register_wav("stereo", wav[:])
  assert_true(cues.play_cue("stereo", volume=0.8))
  let first = cues.active_players.get("stereo").unwrap()
  let first_handle = first.handle()
  assert_eq(first.duration_frames(), 3)
  assert_eq(first.position_frames(), 3)
  assert_true(cues.ops.stream_channels.contains(first_handle))
  // Re-playing the same cue must dispose the previous stream and pump the new one.
  assert_true(cues.play_cue("stereo", volume=0.5))
  assert_true(!cues.ops.stream_channels.contains(first_handle))
  let second = cues.active_players.get("stereo").unwrap()
  assert_eq(second.position_frames(), 3)
  assert_true(second.handle() != first_handle)
  cues.stop_cue("stereo")
  assert_true(!cues.ops.stream_channels.contains(second.handle()))
}
