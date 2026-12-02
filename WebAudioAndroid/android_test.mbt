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
