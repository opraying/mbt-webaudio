///|
test "WebAudioPcm WAV PCM16 and F32 encode/decode roundtrip" {
  let src : Array[Float] = [
    Float::from_double(0.0),
    Float::from_double(0.5),
    Float::from_double(-0.5),
    Float::from_double(0.25),
    Float::from_double(-0.25),
    Float::from_double(0.75),
  ]
  let wav16 = @WebAudioPcm.encode_wav_pcm16(
    src[:],
    sample_rate=44100,
    channels=2,
  )
  let dec16 = @WebAudioPcm.decode_wav(wav16[:])
  assert_eq(dec16.sample_rate, 44100)
  assert_eq(dec16.channels, 2)
  assert_eq(dec16.frames, 3)
  let f32_16 = dec16.to_f32_interleaved()
  assert_true((f32_16[1].to_double() - 0.5).abs() < 0.001)
  assert_true((f32_16[2].to_double() + 0.5).abs() < 0.001)

  let wav32 = @WebAudioPcm.encode_wav_f32(src[:], sample_rate=48000, channels=2)
  let dec32 = @WebAudioPcm.decode_wav(wav32[:])
  assert_eq(dec32.sample_rate, 48000)
  assert_eq(dec32.frames, 3)
  assert_true(@WebAudioPcm.audio_rate_ok(48000))
  assert_true(@WebAudioPcm.audio_rate_ok(44100))
  assert_true(!@WebAudioPcm.audio_rate_ok(12345))
  assert_eq(@WebAudioPcm.audio_frames_for_tick(48000, 0), 800)
}

///|
test "WebAudioPcm WavPlayer and AudioCuePort lifecycle" {
  let wav = @WebAudioPcm.encode_wav_pcm16(
    [Float::from_double(0.25), Float::from_double(-0.25)],
    sample_rate=44100,
    channels=1,
  )
  let cues = @WebAudioPcm.AudioCuePort::new()
  assert_true(!cues.has_cue("beep"))
  cues.register_wav("beep", wav[:])
  assert_true(cues.has_cue("beep"))
  assert_true(cues.play_cue("beep", volume=0.75))
  cues.stop_cue("beep")
  assert_true(!cues.play_cue("missing"))

  let p = @WebAudioPcm.WavPlayer::new()
  p.apply_event(@WebAudioPcm.AudioEvent::Underrun)
  assert_eq(p.stats().underruns, 1)
  p.apply_event(@WebAudioPcm.AudioEvent::Transport(true))
  assert_eq(p.take_transport(), Some(@WebAudioPcm.AudioTransport::Play))
  assert_eq(p.take_transport(), None)
}
