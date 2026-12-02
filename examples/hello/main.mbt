///|
/// - **Overlay**: higher-order
///
/// Cross-target (`native + js`) hello-world example synthesizing a stereo
/// C-major chord through a resonant lowpass filter sweep and stereo panner on
/// `OfflineAudioContext`, encoding a PCM16 RIFF/WAVE file, and roundtrip-verifying it.

///|
fn compute_rms(samples : FixedArray[Float]) -> Double {
  if samples.length() == 0 {
    return 0.0
  }
  let mut acc = 0.0
  for i = 0; i < samples.length(); i = i + 1 {
    let v = samples[i].to_double()
    acc += v * v
  }
  (acc / samples.length().to_double()).sqrt()
}

///|
fn main {
  try {
    let sample_rate = 48000.0
    let frames = 24000 // 0.5 seconds
    let ctx = @WebAudio.OfflineAudioContext::new(
      number_of_channels=2,
      length=frames,
      sample_rate~,
    )
    let master = ctx.create_gain()
    master.gain().set_value(0.001)
    let _ = master.gain().set_value_at_time(0.001, 0.0)
    let _ = master.gain().linear_ramp_to_value_at_time(0.35, 0.05)
    let _ = master.gain().exponential_ramp_to_value_at_time(0.01, 0.5)

    let filter = ctx.create_biquad_filter()
    filter.set_type(@WebAudio.BiquadFilterType::Lowpass)
    filter.frequency().set_value(3200.0)
    let _ = filter.frequency().set_value_at_time(3200.0, 0.0)
    let _ = filter.frequency().exponential_ramp_to_value_at_time(600.0, 0.5)

    let pan = ctx.create_stereo_panner()
    pan.pan().set_value(-0.2)

    let notes : Array[Double] = [261.63, 329.63, 392.0]
    for hz in notes {
      let osc = ctx.create_oscillator()
      osc.set_type(@WebAudio.OscillatorType::Sawtooth)
      osc.frequency().set_value(hz)
      osc.connect(filter)
      osc.start(when=0.0)
      osc.stop(when=0.5)
    }

    filter.connect(pan)
    pan.connect(master)
    master.connect(ctx.destination())

    let rendered = ctx.start_rendering_sync()
    let rms_l = compute_rms(rendered.get_channel_data(0))
    let rms_r = compute_rms(rendered.get_channel_data(1))
    let wav = @WebAudio.encode_audio_buffer_wav(rendered)
    let decoded = @WebAudioPcm.decode_wav(wav[:])
    if decoded.frames != frames || decoded.channels != 2 || rms_l <= 0.01 {
      abort("hello synthesis verification failed")
    }
    println(
      "webaudio-hello: ok (sr=\{decoded.sample_rate}, ch=\{decoded.channels}, frames=\{decoded.frames}, wav_bytes=\{wav.length()}, rms_l=\{rms_l}, rms_r=\{rms_r})",
    )
  } catch {
    err => abort("webaudio-hello failed: \{err}")
  }
}
