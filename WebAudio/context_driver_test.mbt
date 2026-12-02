///|
test "WebAudio: OfflineAudioContext async start_rendering and decode_audio_data" {
  let done : Ref[Bool] = { val: false, }
  let failed : Ref[String] = { val: "", }
  @WebAudio.run_async_task(async fn() noraise {
    try {
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=2,
        length=1024,
        sample_rate=48000.0,
      )
      let osc = ctx.create_oscillator()
      osc.frequency().set_value(440.0)
      osc.connect(ctx.destination())
      osc.start(when=0.0)
      let rendered = ctx.start_rendering()
      if rendered.length() != 1024 || rendered.number_of_channels() != 2 {
        failed.val = "unexpected rendered dimensions"
        return
      }
      let wav = @WebAudio.encode_audio_buffer_wav(rendered)
      let decoded = ctx.decode_audio_data(wav[:])
      if decoded.length() != 1024 || decoded.number_of_channels() != 2 {
        failed.val = "unexpected decoded dimensions"
        return
      }
      done.val = true
    } catch {
      err => failed.val = err.to_string()
    }
  })
  assert_eq(failed.val, "")
  assert_true(done.val)
}

///|
test "WebAudio: AudioContext with CaptureAudioOutputDriver captures live PCM" {
  let driver = @WebAudio.CaptureAudioOutputDriver::new()
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    driver~,
  )
  assert_eq(ctx.state(), @WebAudio.AudioContextState::Running)
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let g = ctx.create_gain()
  g.gain().set_value(0.5)
  osc.connect(g)
  g.connect(ctx.destination())
  osc.start(when=0.0)
  let pumped = ctx.pump(max_quanta=4)
  assert_eq(pumped, 4 * @WebAudio.RENDER_QUANTUM_FRAMES)
  match driver.last_stream() {
    None => abort("expected capture stream")
    Some(stream) => {
      assert_true(stream.is_running())
      assert_eq(stream.captured_frames(), 4 * @WebAudio.RENDER_QUANTUM_FRAMES)
      assert_true(rms_f32(stream.captured_samples()) > 0.2)
    }
  }
  ctx.suspend_sync()
  assert_eq(ctx.state(), @WebAudio.AudioContextState::Suspended)
  assert_eq(ctx.pump(max_quanta=2), 0)
  ctx.resume_sync()
  assert_eq(ctx.state(), @WebAudio.AudioContextState::Running)
  assert_eq(ctx.pump(max_quanta=2), 2 * @WebAudio.RENDER_QUANTUM_FRAMES)
  ctx.close_sync()
  assert_eq(ctx.state(), @WebAudio.AudioContextState::Closed)
}

///|
test "WebAudio: AudioContext async suspend/resume/close and NullAudioOutputDriver" {
  let null_driver = @WebAudio.NullAudioOutputDriver::new()
  assert_eq(@WebAudio.AudioOutputDriver::is_supported(null_driver), false)
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    driver=null_driver,
  )
  let done : Ref[Bool] = { val: false, }
  let failed : Ref[String] = { val: "", }
  @WebAudio.run_async_task(async fn() noraise {
    try {
      ctx.suspend()
      if ctx.state() != Suspended {
        failed.val = "expected Suspended"
        return
      }
      ctx.resume_()
      if ctx.state() != Running {
        failed.val = "expected Running"
        return
      }
      ctx.close()
      if ctx.state() != Closed {
        failed.val = "expected Closed"
        return
      }
      done.val = true
    } catch {
      err => failed.val = err.to_string()
    }
  })
  assert_eq(failed.val, "")
  assert_true(done.val)
}

///|
priv struct MockRingStream {
  cap : Int32
  mut buffered : Int32
  mut closed : Bool
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn start(_self) {
  ()
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn suspend(_self) {
  ()
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn resume_(_self) {
  ()
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn close(self) {
  self.closed = true
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn push_f32_bytes(
  self,
  pcm_le,
) {
  let frames = pcm_le.length() / 8
  let free = self.cap - self.buffered
  let take = if frames < free { frames } else { free }
  self.buffered += take
  take
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn push_f32_samples(
  self,
  _samples,
  frame_count,
) {
  let free = self.cap - self.buffered
  let take = if frame_count < free { frame_count } else { free }
  self.buffered += take
  take
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn available_write_frames(
  self,
) {
  if self.closed {
    0
  } else {
    self.cap - self.buffered
  }
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn buffered_frames(
  self,
) {
  self.buffered
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn current_time_seconds(
  _self,
) {
  0.0
}

///|
impl @WebAudio.AudioOutputStreamHandle for MockRingStream with fn output_latency_seconds(
  self,
) {
  self.buffered.to_double() / 48000.0
}

///|
priv struct MockRingDriver {
  stream : MockRingStream
}

///|
impl @WebAudio.AudioOutputDriver for MockRingDriver with fn is_supported(_self) {
  true
}

///|
impl @WebAudio.AudioOutputDriver for MockRingDriver with fn backend_name(_self) {
  "mock-ring"
}

///|
impl @WebAudio.AudioOutputDriver for MockRingDriver with fn open_stream(
  self,
  _sr,
  _ch,
  _fpb,
) {
  self.stream
}

///|
test "WebAudio: adaptive jitter-shield watermark caps steady latency and expands on UI stall" {
  let ring : MockRingStream = { cap: 32768, buffered: 0, closed: false, }
  let drv : MockRingDriver = { stream: ring, }
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=2,
    latency_hint=@WebAudio.AudioLatencyCategory::Interactive,
    driver=drv,
  )
  // Initial pump: Interactive target = 40ms @ 48kHz = 1920 frames (15 quanta), NOT full 32768 ring!
  let p1 = ctx.pump(max_quanta=64)
  assert_eq(p1, 1920)
  assert_eq(ring.buffered, 1920)

  // Immediate re-pump with 0 drain: already at target watermark -> 0 frames pumped
  assert_eq(ctx.pump(max_quanta=64), 0)

  // Normal 16ms frame drains 768 frames -> pumps exactly 768 frames back to 1920
  ring.buffered -= 768
  let p2 = ctx.pump(max_quanta=64)
  assert_eq(p2, 768)
  assert_eq(ring.buffered, 1920)

  // Simulated UI jank stall: hardware drains all 1920 frames -> watermark auto-expands (> 1920)
  ring.buffered = 0
  let p3 = ctx.pump(max_quanta=64)
  assert_true(p3 > 1920)
  assert_true(ring.buffered <= 24576)
  ctx.close_sync()
}

///|
test "WebAudio: 4-tap Hermite cubic resampling preserves smooth sine at fractional rate" {
  let sr = 48000.0
  let len = 512
  let buf = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=len,
    sample_rate=sr,
  )
  let ch0 = buf.get_channel_data(0)
  for i = 0; i < len; i = i + 1 {
    let phase = 2.0 * @math.PI * 1000.0 * i.to_double() / sr
    ch0[i] = Float::from_double(@math.sin(phase))
  }
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=sr,
  )
  let src = ctx.create_buffer_source()
  src.set_buffer(Some(buf))
  src.playback_rate().set_value(1.37)
  src.connect(ctx.destination())
  src.start(when=0.0)
  let out = ctx.start_rendering_sync()
  let out_ch = out.get_channel_data(0)
  // 4-tap Hermite error at 1kHz/48kHz is < 5e-4 (vs > 2e-3 for 2-tap linear)
  let mut max_err = 0.0
  for i = 8; i < 200; i = i + 1 {
    let expected = @math.sin(
      2.0 * @math.PI * 1000.0 * (i.to_double() * 1.37) / sr,
    )
    let err = (out_ch[i].to_double() - expected).abs()
    if err > max_err {
      max_err = err
    }
  }
  assert_true(max_err < 0.001)
}

///|
test "WebAudio: sniff_audio_format and LoopbackAudioInputDriver -> MediaStreamAudioSourceNode" {
  assert_eq(@WebAudio.sniff_audio_format(b"RIFF\x00\x00\x00\x00WAVE"[:]), "wav")
  assert_eq(@WebAudio.sniff_audio_format(b"fLaC\x00\x00"[:]), "flac")
  assert_eq(@WebAudio.sniff_audio_format(b"OggS\x00\x00"[:]), "ogg")
  assert_eq(@WebAudio.sniff_audio_format(b"ID3\x03\x00"[:]), "mp3")
  assert_eq(@WebAudio.sniff_audio_format(b"\x00\x00\x00\x18ftypM4A "[:]), "m4a")
  assert_eq(@WebAudio.sniff_audio_format(b"hello"[:]), "unknown")

  let in_drv = @WebAudio.LoopbackAudioInputDriver::new()
  let out_drv = @WebAudio.CaptureAudioOutputDriver::new()
  let ctx = @WebAudio.AudioContext::new(
    sample_rate=48000.0,
    channels=1,
    driver=out_drv,
    input_driver=in_drv,
  )
  let mic_stream = in_drv.open_input_stream(48000.0, 1, 256)
  mic_stream.start()
  match in_drv.last_stream() {
    Some(lb) => {
      let tone = FixedArray::makei(512, fn(i) {
        Float::from_double(
          @math.sin(2.0 * @math.PI * 440.0 * i.to_double() / 48000.0) * 0.5,
        )
      })
      assert_eq(lb.inject_samples(tone), 512)
    }
    None => abort("expected loopback input stream")
  }
  let mic_node = ctx.create_media_stream_source(mic_stream)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.5)
  mic_node.connect(gain)
  gain.connect(ctx.destination())
  assert_eq(ctx.pump(max_quanta=4), 512)
  match out_drv.last_stream() {
    Some(cap) => assert_true(rms_f32(cap.captured_samples()) > 0.1)
    None => abort("expected capture stream")
  }
  mic_stream.close()
  ctx.close_sync()
}
