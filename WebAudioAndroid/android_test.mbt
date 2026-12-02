///|
test "WebAudioAndroid: driver metadata and offline AudioContext integration" {
  let backend = @WebAudioAndroid.AndroidAudioBackend::new()
  assert_eq(backend.hardware_backend_name(), "aaudio")
  let offline = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=256,
    sample_rate=48000.0,
    backend=backend.as_backend(),
  )
  let osc = offline.create_oscillator()
  osc.frequency().set_value(440.0)
  osc.connect(offline.destination())
  osc.start(when=0.0)
  let rendered = offline.start_rendering_sync()
  assert_eq(rendered.length(), 256)
  assert_eq(rendered.number_of_channels(), 2)
  if !@WebAudioAndroid.is_supported() {
    let mut raised = false
    ignore(
      @WebAudioAndroid.AndroidAudioStream::open() catch {
        _ => {
          raised = true
          return
        }
      },
    )
    assert_true(raised)
  }
}

///|
test "WebAudioAndroid: AndroidAudioCodec WAV fast-path and offline input driver" {
  let codec = @WebAudioAndroid.AndroidAudioCodec::new()
  assert_eq(codec.codec_backend_name(), "android-mediacodec")
  let buf = @WebAudio.AudioBuffer::new(
    number_of_channels=1,
    length=64,
    sample_rate=48000.0,
  )
  buf.get_channel_data(0)[0] = Float::from_double(0.5)
  let wav = @WebAudio.encode_audio_buffer_wav(buf)
  let dec = codec.decode_audio_bytes(wav[:])
  assert_eq(dec.length(), 64)

  let live_drv = @WebAudioAndroid.AndroidAudioInputDriver::new()
  assert_eq(live_drv.input_backend_name(), "aaudio")
  if !@WebAudioAndroid.is_input_supported() {
    let mut raised_in = false
    let _ = Some(@WebAudioAndroid.AndroidAudioInputStream::open()) catch {
      _ => {
        raised_in = true
        None
      }
    }
    assert_true(raised_in)
  }

  let in_drv = @WebAudioAndroid.AndroidAudioInputDriver::new(offline=true)
  assert_eq(in_drv.input_backend_name(), "aaudio-offline")
  assert_true(in_drv.is_input_supported())
  let mic = in_drv.open_input_stream(48000.0, 1, 256)
  mic.start()
  match in_drv.last_stream() {
    Some(s) => {
      let src = FixedArray::make(128, Float::from_double(0.4))
      assert_eq(s.inject_offline_samples(src), 128)
    }
    None => fail("expected AndroidAudioInputStream")
  }
  let out = FixedArray::make(128, Float::from_double(0.0))
  assert_eq(mic.pull_f32_samples(out, 128), 128)
  assert_true((out[0].to_double() - 0.4).abs() < 1.0e-5)
  mic.close()
}
