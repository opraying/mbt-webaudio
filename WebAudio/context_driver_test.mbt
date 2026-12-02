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
