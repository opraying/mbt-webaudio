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
