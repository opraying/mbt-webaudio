///|
test "WebAudio: AudioHost and AudioSessionRegistry live and offline workflow" {
  let driver = @WebAudio.CaptureAudioOutputDriver::new()
  let host = @WebAudio.AudioHost::new(driver)
  assert_true(host.is_native_output_supported())
  let ctx = host.create_context(48000.0, 2, 0)
  assert_true(ctx > 0)
  assert_eq(host.active_stream_count(), 1)
  assert_true(host.has_running_live_contexts())
  let osc = host.create_node(ctx, 2, 0.0, 0.0, "")
  let gain = host.create_node(ctx, 1, 0.0, 0.0, "")
  let dest = host.destination_node_id(ctx)
  assert_eq(
    host.param_schedule(ctx, osc, "frequency", 0, 440.0, 0.0, 0.0, b""[:]),
    0,
  )
  assert_eq(host.param_schedule(ctx, gain, "gain", 0, 0.5, 0.0, 0.0, b""[:]), 0)
  assert_eq(host.connect_node(ctx, osc, gain, 0, 0), 0)
  assert_eq(host.connect_node(ctx, gain, dest, 0, 0), 0)
  assert_eq(host.start_node(ctx, osc, 0.0, 0.0, -1.0), 0)
  let pushed = host.pump_running_streams(max_quanta_per_stream=4)
  assert_eq(pushed, 4 * @WebAudio.RENDER_QUANTUM_FRAMES)
  match driver.last_stream() {
    None => abort("expected capture stream")
    Some(stream) => assert_true(rms_f32(stream.captured_samples()) > 0.2)
  }
  assert_eq(host.destroy_context(ctx), 0)
  assert_eq(host.active_stream_count(), 0)
  host.close_all()
}

///|
test "WebAudio: global bridge_* functions render offline audio" {
  let nan = 0.0 / 0.0
  let ctx = @WebAudio.bridge_create_context(48000.0, 1, 512)
  assert_true(ctx > 0)
  assert_eq(@WebAudio.bridge_get_state(ctx), 0)
  let cs = @WebAudio.bridge_create_node(ctx, 9, 1.0, nan, "")
  let gain = @WebAudio.bridge_create_node(ctx, 1, 0.5, nan, "")
  assert_true(
    (@WebAudio.bridge_param_get_value(ctx, gain, "gain") - 0.5).abs() < 1.0e-6,
  )
  let dest = @WebAudio.bridge_destination_node_id(ctx)
  assert_eq(@WebAudio.bridge_connect_node(ctx, cs, gain, 0, 0), 0)
  assert_eq(@WebAudio.bridge_connect_node(ctx, gain, dest, 0, 0), 0)
  assert_eq(@WebAudio.bridge_start_node(ctx, cs, 0.0, 0.0, -1.0), 0)
  let pcm = @WebAudio.bridge_render_offline_f32_le(ctx, 512)
  assert_eq(pcm.length(), 512 * 4)
  assert_eq(@WebAudio.bridge_get_state(ctx), 2)
  assert_eq(@WebAudio.bridge_destroy_context(ctx), 0)
}

///|
test "WebAudio: AudioHost input stream, WaveShaper curve, and Panner model props" {
  let out_drv = @WebAudio.CaptureAudioOutputDriver::new()
  let in_drv = @WebAudio.LoopbackAudioInputDriver::new()
  let host = @WebAudio.AudioHost::new(out_drv, input_driver=in_drv)
  assert_true(host.is_input_supported())
  assert_eq(host.input_backend_name(), "loopback")
  assert_eq(host.codec_backend_name(), "wav")

  let ctx = host.create_context(48000.0, 1, 0)
  assert_eq(host.set_target_latency_seconds(ctx, 0.040), 0)

  // Open input stream and inject 256 samples of 0.5 DC
  let in_id = host.open_input_stream(48000.0, 1)
  assert_true(in_id > 0)
  match in_drv.last_stream() {
    Some(lb) => {
      let dc = FixedArray::make(256, Float::from_double(0.5))
      assert_eq(lb.inject_samples(dc), 256)
    }
    None => abort("expected loopback stream")
  }
  // Test kind=15 dispatch on AudioHost::create_node
  let mic_node = host.create_node(ctx, 15, in_id.to_double(), 0.0, "")
  assert_true(mic_node > 0)

  // Route through WaveShaper (inverting curve [-1, 1] -> [1, -1]) + Panner
  let shaper = host.create_node(ctx, 12, 0.0, 0.0, "")
  let curve_bytes = Bytes::from_array([
    0x00, 0x00, 0x80, 0x3F, // +1.0f
     0x00, 0x00, 0x80, 0xBF, // -1.0f
  ])
  assert_eq(host.set_wave_shaper_curve(ctx, shaper, curve_bytes[:]), 0)

  let panner = host.create_node(ctx, 14, 0.0, 0.0, "")
  assert_eq(host.set_node_prop_str(ctx, panner, "panningModel", "HRTF"), 0)
  assert_eq(host.get_node_prop_str(ctx, panner, "panningModel"), "HRTF")
  assert_eq(
    host.set_node_prop_str(ctx, panner, "distanceModel", "exponential"),
    0,
  )
  assert_eq(host.get_node_prop_str(ctx, panner, "distanceModel"), "exponential")

  let dest = host.destination_node_id(ctx)
  assert_eq(host.connect_node(ctx, mic_node, shaper, 0, 0), 0)
  assert_eq(host.connect_node(ctx, shaper, dest, 0, 0), 0)

  let pushed = host.pump_running_streams(max_quanta_per_stream=2)
  assert_eq(pushed, 256)
  match out_drv.last_stream() {
    Some(cap) => {
      let samples = cap.captured_samples()
      // Input +0.5 mapped linearly through [+1.0, -1.0] curve -> -0.5
      assert_true((samples[10].to_double() + 0.5).abs() < 0.05)
    }
    None => abort("expected capture output")
  }
  assert_eq(host.close_input_stream(in_id), 0)
  host.close_all()
}
