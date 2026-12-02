///|
/// Shared zero-FFI 14-suite W3C Web Audio 1.1 conformance runner parameterized by
/// `make_backend : () -> &@WebAudio.AudioBackend` so identical DSP & API checks run
/// on `SoftwareAudioBackend`, `NativeAudioBackend`, and real browser `BrowserAudioBackend`.

///|
/// Outcome of one conformance test case.
pub struct CaseResult {
  name : String
  ok : Bool
  detail : String
}

///|
/// Aggregate result of the 14-suite conformance run.
pub struct ConformanceSummary {
  backend : String
  total : Int32
  passed : Int32
  failed : Int32
  cases : Array[CaseResult]
}

///|
/// Return `true` when every conformance suite passed.
pub fn ConformanceSummary::is_ok(self : ConformanceSummary) -> Bool {
  self.failed == 0 && self.passed == self.total && self.total == 15
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 {
      sb.write_string("\\\"")
    } else if cu == 92 {
      sb.write_string("\\\\")
    } else if cu == 10 {
      sb.write_string("\\n")
    } else if cu == 13 {
      sb.write_string("\\r")
    } else if cu == 9 {
      sb.write_string("\\t")
    } else if cu >= 32 && cu < 127 {
      sb.write_char(Int32::unsafe_to_char(cu))
    } else {
      sb.write_char(' ')
    }
  }
  sb.to_string()
}

///|
/// Serialize this `ConformanceSummary` to compact JSON.
pub fn ConformanceSummary::to_json_string(self : ConformanceSummary) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"ok\":")
  sb.write_string(if self.is_ok() { "true" } else { "false" })
  sb.write_string(",\"backend\":\"")
  sb.write_string(json_escape(self.backend))
  sb.write_string("\",\"total\":")
  sb.write_string(self.total.to_string())
  sb.write_string(",\"passed\":")
  sb.write_string(self.passed.to_string())
  sb.write_string(",\"failed\":")
  sb.write_string(self.failed.to_string())
  sb.write_string(",\"cases\":[")
  for i = 0; i < self.cases.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let c = self.cases[i]
    sb.write_string("{\"name\":\"")
    sb.write_string(json_escape(c.name))
    sb.write_string("\",\"ok\":")
    sb.write_string(if c.ok { "true" } else { "false" })
    sb.write_string(",\"detail\":\"")
    sb.write_string(json_escape(c.detail))
    sb.write_string("\"}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
pub fn rms_f32(samples : FixedArray[Float]) -> Double {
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
fn max_abs_f32(samples : FixedArray[Float]) -> Double {
  let mut peak = 0.0
  for i = 0; i < samples.length(); i = i + 1 {
    let v = samples[i].to_double().abs()
    if v > peak {
      peak = v
    }
  }
  peak
}

///|
fn zero_crossings(samples : FixedArray[Float]) -> Int32 {
  let mut n = 0
  for i = 1; i < samples.length(); i = i + 1 {
    if samples[i - 1].to_double() <= 0.0 && samples[i].to_double() > 0.0 {
      n += 1
    }
  }
  n
}

///|
fn expect(cond : Bool, msg : String) -> Unit raise @WebAudio.AudioError {
  if !cond {
    raise @WebAudio.AudioError::InvalidState(msg)
  }
}

///|
async fn run_one(name : String, f : async () -> Unit) -> CaseResult noraise {
  try {
    f()
    { name, ok: true, detail: "ok", }
  } catch {
    err => { name, ok: false, detail: err.to_string(), }
  }
}

///|
/// Execute all 14 W3C Web Audio 1.1 conformance suites asynchronously against `make_backend`.
pub async fn run_conformance_suite(
  make_backend : () -> &@WebAudio.AudioBackend,
) -> ConformanceSummary noraise {
  let backend_name = make_backend().backend_name()
  let cases : Array[CaseResult] = []

  // 01: Offline sine synthesis
  cases.push(
    run_one("01_offline_sine_synthesis", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=4800,
        sample_rate=sr,
        backend=make_backend(),
      )
      let osc = ctx.create_oscillator()
      osc.set_type(@WebAudio.OscillatorType::Sine)
      osc.frequency().set_value(440.0)
      osc.connect(ctx.destination())
      osc.start(when=0.0)
      let buf = ctx.start_rendering()
      let ch = buf.get_channel_data(0)
      let r = rms_f32(ch)
      let zc = zero_crossings(ch)
      expect(r > 0.65 && r < 0.76, "sine rms out of range: \{r}")
      expect(zc >= 41 && zc <= 47, "sine zero crossings out of range: \{zc}")
    }),
  )

  // 02: Gain AudioParam automation
  cases.push(
    run_one("02_gain_param_automation", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=4800,
        sample_rate=sr,
        backend=make_backend(),
      )
      let cs = ctx.create_constant_source()
      cs.offset().set_value(1.0)
      let g = ctx.create_gain()
      g.gain().set_value(0.2)
      let _ = g.gain().set_value_at_time(0.2, 0.0)
      let _ = g.gain().linear_ramp_to_value_at_time(0.8, 0.05)
      let _ = g.gain().exponential_ramp_to_value_at_time(0.1, 0.1)
      cs.connect(g)
      g.connect(ctx.destination())
      cs.start(when=0.0)
      let buf = ctx.start_rendering()
      let ch = buf.get_channel_data(0)
      expect((ch[0].to_double() - 0.2).abs() < 0.04, "t=0 mismatch: \{ch[0]}")
      expect(
        (ch[1200].to_double() - 0.5).abs() < 0.04,
        "t=0.025 mismatch: \{ch[1200]}",
      )
      expect(
        (ch[2400].to_double() - 0.8).abs() < 0.04,
        "t=0.05 mismatch: \{ch[2400]}",
      )
      expect(
        (ch[4799].to_double() - 0.1).abs() < 0.04,
        "t=0.1 mismatch: \{ch[4799]}",
      )
    }),
  )

  // 03: Audio-rate modulation
  cases.push(
    run_one("03_audio_rate_modulation", async fn() {
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=512,
        sample_rate=48000.0,
        backend=make_backend(),
      )
      let carrier = ctx.create_constant_source()
      carrier.offset().set_value(1.0)
      let mod_src = ctx.create_constant_source()
      mod_src.offset().set_value(0.25)
      let g = ctx.create_gain()
      g.gain().set_value(0.5)
      mod_src.connect_param(g.gain())
      carrier.connect(g)
      g.connect(ctx.destination())
      carrier.start(when=0.0)
      mod_src.start(when=0.0)
      let buf = ctx.start_rendering()
      let v = buf.get_channel_data(0)[256].to_double()
      expect(
        (v - 0.75).abs() < 0.03,
        "a-rate modulation expected 0.75, got \{v}",
      )
    }),
  )

  // 04: BufferSource loop and offset/duration slice
  cases.push(
    run_one("04_buffer_source_loop_and_slice", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=512,
        sample_rate=sr,
        backend=make_backend(),
      )
      let src_buf = ctx.create_buffer(1, 128, sr)
      let plane = src_buf.get_channel_data(0)
      for i = 0; i < 128; i = i + 1 {
        plane[i] = Float::from_double((i + 1).to_double() / 128.0)
      }
      let bs = ctx.create_buffer_source()
      bs.set_buffer(Some(src_buf))
      bs.set_loop(true)
      bs.set_loop_start(0.0)
      bs.set_loop_end(128.0 / sr)
      bs.connect(ctx.destination())
      bs.start(when=0.0)
      let out = ctx.start_rendering()
      let ch = out.get_channel_data(0)
      expect(
        (ch[0].to_double() - 1.0 / 128.0).abs() < 0.03,
        "loop[0] mismatch: \{ch[0]}",
      )
      expect(
        (ch[128].to_double() - 1.0 / 128.0).abs() < 0.03,
        "loop[128] mismatch: \{ch[128]}",
      )
      expect(
        (ch[320].to_double() - 65.0 / 128.0).abs() < 0.03,
        "loop[320] mismatch: \{ch[320]}",
      )

      // Slice with offset and duration
      let ctx2 = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=256,
        sample_rate=sr,
        backend=make_backend(),
      )
      let bs2 = ctx2.create_buffer_source()
      bs2.set_buffer(Some(src_buf))
      bs2.connect(ctx2.destination())
      bs2.start(when=0.0, offset=32.0 / sr, duration=32.0 / sr)
      let out2 = ctx2.start_rendering()
      let ch2 = out2.get_channel_data(0)
      expect(
        (ch2[0].to_double() - 33.0 / 128.0).abs() < 0.04,
        "slice[0] mismatch: \{ch2[0]}",
      )
      expect(
        ch2[96].to_double().abs() < 1.0e-4,
        "slice post-duration not silent: \{ch2[96]}",
      )
    }),
  )

  // 05: PeriodicWave custom oscillator
  cases.push(
    run_one("05_periodic_wave_custom_osc", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=4800,
        sample_rate=sr,
        backend=make_backend(),
      )
      let real : FixedArray[Double] = [0.0, 0.0, 0.0]
      let imag : FixedArray[Double] = [0.0, 0.0, 1.0]
      let pw = ctx.create_periodic_wave(real[:], imag[:])
      let osc = ctx.create_oscillator()
      osc.set_periodic_wave(pw)
      osc.frequency().set_value(220.0)
      osc.connect(ctx.destination())
      osc.start(when=0.0)
      let out = ctx.start_rendering()
      let ch = out.get_channel_data(0)
      let r = rms_f32(ch)
      let zc = zero_crossings(ch)
      expect(r > 0.5, "periodic wave rms too low: \{r}")
      expect(zc >= 41 && zc <= 47, "2nd harmonic crossings out of range: \{zc}")
    }),
  )

  // 06: BiquadFilterNode lowpass + frequency response
  cases.push(
    run_one("06_biquad_lowpass_and_response", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=2048,
        sample_rate=sr,
        backend=make_backend(),
      )
      let osc_hi = ctx.create_oscillator()
      osc_hi.frequency().set_value(8000.0)
      let lp = ctx.create_biquad_filter()
      lp.set_type(@WebAudio.BiquadFilterType::Lowpass)
      lp.frequency().set_value(1000.0)
      lp.q().set_value(0.0)
      let freqs : FixedArray[Float] = [
        Float::from_double(100.0),
        Float::from_double(10000.0),
      ]
      let mag = FixedArray::make(2, Float::from_int(0))
      let ph = FixedArray::make(2, Float::from_int(0))
      lp.get_frequency_response(freqs[:], mag, ph)
      expect(mag[0].to_double() > 0.9, "LP mag[100Hz] too low: \{mag[0]}")
      expect(mag[1].to_double() < 0.08, "LP mag[10kHz] too high: \{mag[1]}")
      osc_hi.connect(lp)
      lp.connect(ctx.destination())
      osc_hi.start(when=0.0)
      let out_hi = ctx.start_rendering()
      let r_hi = rms_f32(out_hi.get_channel_data(0))
      expect(r_hi < 0.12, "8kHz through 1kHz LP not attenuated: \{r_hi}")
    }),
  )

  // 07: IIRFilterNode + frequency response
  cases.push(
    run_one("07_iir_filter_and_response", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=512,
        sample_rate=sr,
        backend=make_backend(),
      )
      let ff : FixedArray[Double] = [0.2, 0.2]
      let fb : FixedArray[Double] = [1.0, -0.6]
      let iir = ctx.create_iir_filter(ff[:], fb[:])
      let freqs : FixedArray[Float] = [
        Float::from_double(10.0),
        Float::from_double(20000.0),
      ]
      let mag = FixedArray::make(2, Float::from_int(0))
      let ph = FixedArray::make(2, Float::from_int(0))
      iir.get_frequency_response(freqs[:], mag, ph)
      expect(
        (mag[0].to_double() - 1.0).abs() < 0.05,
        "IIR DC mag mismatch: \{mag[0]}",
      )
      expect(mag[1].to_double() < 0.25, "IIR Nyquist mag too high: \{mag[1]}")
      let cs = ctx.create_constant_source()
      cs.offset().set_value(1.0)
      cs.connect(iir)
      iir.connect(ctx.destination())
      cs.start(when=0.0)
      let out = ctx.start_rendering()
      let v = out.get_channel_data(0)[400].to_double()
      expect((v - 1.0).abs() < 0.03, "IIR steady state expected 1.0, got \{v}")
    }),
  )

  // 08: DelayNode exact delay + W3C cycle-safe feedback loop
  cases.push(
    run_one("08_delay_and_feedback_cycle", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=256,
        sample_rate=sr,
        backend=make_backend(),
      )
      let imp = ctx.create_buffer(1, 256, sr)
      imp.get_channel_data(0)[0] = Float::from_int(1)
      let src = ctx.create_buffer_source()
      src.set_buffer(Some(imp))
      let delay = ctx.create_delay(max_delay_time=1.0)
      delay.delay_time().set_value(64.0 / sr)
      src.connect(delay)
      delay.connect(ctx.destination())
      src.start(when=0.0)
      let out = ctx.start_rendering()
      let ch = out.get_channel_data(0)
      expect(ch[0].to_double().abs() < 0.01, "delay[0] expected 0")
      expect(
        (ch[64].to_double() - 1.0).abs() < 0.05,
        "delay[64] expected 1.0, got \{ch[64]}",
      )

      // Feedback loop: delay(128/sr) -> fb(0.5) -> delay
      let ctx2 = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=1024,
        sample_rate=sr,
        backend=make_backend(),
      )
      let imp2 = ctx2.create_buffer(1, 1024, sr)
      imp2.get_channel_data(0)[0] = Float::from_int(1)
      let src2 = ctx2.create_buffer_source()
      src2.set_buffer(Some(imp2))
      let d2 = ctx2.create_delay(max_delay_time=1.0)
      d2.delay_time().set_value(128.0 / sr)
      let fb = ctx2.create_gain()
      fb.gain().set_value(0.5)
      src2.connect(d2)
      d2.connect(fb)
      fb.connect(d2)
      d2.connect(ctx2.destination())
      src2.start(when=0.0)
      let out2 = ctx2.start_rendering()
      let ch2 = out2.get_channel_data(0)
      expect(
        (ch2[128].to_double() - 1.0).abs() < 0.08,
        "feedback primary echo missing: \{ch2[128]}",
      )
      expect(
        max_abs_f32(ch2) <= 1.2,
        "feedback cycle blew up: \{max_abs_f32(ch2)}",
      )
      let has_echo = ch2[256].to_double().abs() > 0.2 ||
        ch2[384].to_double().abs() > 0.2
      expect(has_echo, "feedback secondary echo missing")
    }),
  )

  // 09: WaveShaperNode + 2x oversampling
  cases.push(
    run_one("09_waveshaper_and_oversample", async fn() {
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=512,
        sample_rate=48000.0,
        backend=make_backend(),
      )
      let cs = ctx.create_constant_source()
      cs.offset().set_value(1.0)
      let ws = ctx.create_wave_shaper()
      let curve : FixedArray[Float] = [
        Float::from_double(-0.5),
        Float::from_double(0.0),
        Float::from_double(0.5),
      ]
      ws.set_curve(Some(curve[:]))
      ws.set_oversample(@WebAudio.OverSampleType::TwoX)
      cs.connect(ws)
      ws.connect(ctx.destination())
      cs.start(when=0.0)
      let out = ctx.start_rendering()
      let v = out.get_channel_data(0)[300].to_double()
      expect((v - 0.5).abs() < 0.06, "waveshaper expected 0.5, got \{v}")
    }),
  )

  // 10: ConvolverNode impulse echo
  cases.push(
    run_one("10_convolver_impulse_echo", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=512,
        sample_rate=sr,
        backend=make_backend(),
      )
      let sig = ctx.create_buffer(1, 512, sr)
      sig.get_channel_data(0)[0] = Float::from_int(1)
      let ir = ctx.create_buffer(1, 64, sr)
      ir.get_channel_data(0)[0] = Float::from_double(0.8)
      ir.get_channel_data(0)[32] = Float::from_double(0.4)
      let src = ctx.create_buffer_source()
      src.set_buffer(Some(sig))
      let conv = ctx.create_convolver()
      conv.set_normalize(false)
      conv.set_buffer(Some(ir))
      src.connect(conv)
      conv.connect(ctx.destination())
      src.start(when=0.0)
      let out = ctx.start_rendering()
      let ch = out.get_channel_data(0)
      expect(
        (ch[0].to_double() - 0.8).abs() < 0.05,
        "convolver tap0 mismatch: \{ch[0]}",
      )
      expect(
        (ch[32].to_double() - 0.4).abs() < 0.05,
        "convolver tap32 mismatch: \{ch[32]}",
      )
    }),
  )

  // 11: StereoPannerNode L/R isolation
  cases.push(
    run_one("11_stereo_panner", async fn() {
      let sr = 48000.0
      let ctx_l = @WebAudio.OfflineAudioContext::new(
        number_of_channels=2,
        length=256,
        sample_rate=sr,
        backend=make_backend(),
      )
      let cs_l = ctx_l.create_constant_source()
      cs_l.offset().set_value(1.0)
      let pan_l = ctx_l.create_stereo_panner()
      pan_l.pan().set_value(-1.0)
      cs_l.connect(pan_l)
      pan_l.connect(ctx_l.destination())
      cs_l.start(when=0.0)
      let out_l = ctx_l.start_rendering()
      expect(
        out_l.get_channel_data(0)[128].to_double() > 0.9,
        "stereo pan left L too low",
      )
      expect(
        out_l.get_channel_data(1)[128].to_double().abs() < 0.05,
        "stereo pan left R not silent",
      )

      let ctx_r = @WebAudio.OfflineAudioContext::new(
        number_of_channels=2,
        length=256,
        sample_rate=sr,
        backend=make_backend(),
      )
      let cs_r = ctx_r.create_constant_source()
      cs_r.offset().set_value(1.0)
      let pan_r = ctx_r.create_stereo_panner()
      pan_r.pan().set_value(1.0)
      cs_r.connect(pan_r)
      pan_r.connect(ctx_r.destination())
      cs_r.start(when=0.0)
      let out_r = ctx_r.start_rendering()
      expect(
        out_r.get_channel_data(0)[128].to_double().abs() < 0.05,
        "stereo pan right L not silent",
      )
      expect(
        out_r.get_channel_data(1)[128].to_double() > 0.9,
        "stereo pan right R too low",
      )
    }),
  )

  // 12: 3D PannerNode + AudioListener spatialization
  cases.push(
    run_one("12_spatial_panner_3d", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=2,
        length=512,
        sample_rate=sr,
        backend=make_backend(),
      )
      ctx.listener().set_position(0.0, 0.0, 0.0)
      ctx.listener().set_orientation(0.0, 0.0, -1.0, 0.0, 1.0, 0.0)
      let cs = ctx.create_constant_source()
      cs.offset().set_value(1.0)
      let p = ctx.create_panner()
      p.set_panning_model(@WebAudio.PanningModelType::Equalpower)
      p.set_distance_model(@WebAudio.DistanceModelType::Inverse)
      p.set_ref_distance(1.0)
      p.set_rolloff_factor(1.0)
      p.set_position(5.0, 0.0, 0.0)
      cs.connect(p)
      p.connect(ctx.destination())
      cs.start(when=0.0)
      let out = ctx.start_rendering()
      let l = out.get_channel_data(0)[256].to_double().abs()
      let r = out.get_channel_data(1)[256].to_double().abs()
      expect(r > l * 2.0, "3D panner right (\{r}) not > 2x left (\{l})")
      expect(r > 0.08 && r < 0.4, "3D panner distance gain out of range: \{r}")
    }),
  )

  // 13: DynamicsCompressorNode
  cases.push(
    run_one("13_dynamics_compressor", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=4800,
        sample_rate=sr,
        backend=make_backend(),
      )
      let osc = ctx.create_oscillator()
      osc.frequency().set_value(440.0)
      let boost = ctx.create_gain()
      boost.gain().set_value(2.0)
      let comp = ctx.create_dynamics_compressor()
      comp.threshold().set_value(-24.0)
      comp.ratio().set_value(12.0)
      comp.attack().set_value(0.003)
      comp.release().set_value(0.1)
      osc.connect(boost)
      boost.connect(comp)
      comp.connect(ctx.destination())
      osc.start(when=0.0)
      let out = ctx.start_rendering()
      let ch = out.get_channel_data(0)
      let tail = FixedArray::makei(2400, fn(i) { ch[2400 + i] })
      let r = rms_f32(tail)
      expect(r > 0.05 && r < 1.15, "compressor output RMS out of range: \{r}")
    }),
  )

  // 14: ChannelSplitter + ChannelMerger + AnalyserNode FFT + WAV decode_audio_data
  cases.push(
    run_one("14_splitter_merger_analyser_wav", async fn() {
      let sr = 48000.0
      // 14a: Stereo channel swap
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=2,
        length=256,
        sample_rate=sr,
        backend=make_backend(),
      )
      let src_buf = ctx.create_buffer(2, 256, sr)
      for i = 0; i < 256; i = i + 1 {
        src_buf.get_channel_data(0)[i] = Float::from_double(0.75)
        src_buf.get_channel_data(1)[i] = Float::from_double(-0.25)
      }
      let src = ctx.create_buffer_source()
      src.set_buffer(Some(src_buf))
      let splitter = ctx.create_channel_splitter(number_of_outputs=2)
      let merger = ctx.create_channel_merger(number_of_inputs=2)
      src.connect(splitter)
      splitter.connect(merger, output=0, input=1)
      splitter.connect(merger, output=1, input=0)
      merger.connect(ctx.destination())
      src.start(when=0.0)
      let swapped = ctx.start_rendering()
      expect(
        (swapped.get_channel_data(0)[64].to_double() + 0.25).abs() < 0.02,
        "splitter/merger ch0 mismatch",
      )
      expect(
        (swapped.get_channel_data(1)[64].to_double() - 0.75).abs() < 0.02,
        "splitter/merger ch1 mismatch",
      )

      // 14b: AnalyserNode peak bin on 1500 Hz sine
      let ctx_a = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=2048,
        sample_rate=sr,
        backend=make_backend(),
      )
      let osc = ctx_a.create_oscillator()
      osc.frequency().set_value(1500.0)
      let an = ctx_a.create_analyser()
      an.set_fft_size(1024)
      an.set_smoothing_time_constant(0.0)
      osc.connect(an)
      an.connect(ctx_a.destination())
      osc.start(when=0.0)
      let rendered = ctx_a.start_rendering()
      let bins = FixedArray::make(an.frequency_bin_count(), Float::from_int(0))
      an.get_float_frequency_data(bins)
      let mut best_bin = 0
      let mut best_db = -1000.0
      for i = 0; i < bins.length(); i = i + 1 {
        let db = bins[i].to_double()
        if db > best_db {
          best_db = db
          best_bin = i
        }
      }
      let expected_bin = (1500.0 * 1024.0 / sr).round().to_int()
      expect(
        (best_bin - expected_bin).abs() <= 2,
        "analyser peak bin \{best_bin} != expected \{expected_bin}",
      )

      // 14c: WAV encode + async decode_audio_data roundtrip
      let wav = @WebAudio.encode_audio_buffer_wav(rendered)
      let decoded = ctx_a.decode_audio_data(wav[:])
      expect(
        decoded.length() == rendered.length(),
        "decoded wav length mismatch: \{decoded.length()}",
      )
      let dec_rms = rms_f32(decoded.get_channel_data(0))
      expect(dec_rms > 0.5, "decoded wav rms too low: \{dec_rms}")
    }),
  )

  // 15: Offline initial Suspended state + long 1024-tap ConvolverNode
  cases.push(
    run_one("15_spec_edge_cases_and_fft_convolver", async fn() {
      let sr = 48000.0
      let ctx = @WebAudio.OfflineAudioContext::new(
        number_of_channels=1,
        length=1536,
        sample_rate=sr,
        backend=make_backend(),
      )
      expect(
        ctx.state() == @WebAudio.AudioContextState::Suspended,
        "OfflineAudioContext must start Suspended",
      )
      let sig = ctx.create_buffer(1, 1536, sr)
      sig.get_channel_data(0)[0] = Float::from_int(1)
      let ir = ctx.create_buffer(1, 1024, sr)
      ir.get_channel_data(0)[0] = Float::from_double(0.75)
      ir.get_channel_data(0)[256] = Float::from_double(-0.5)
      ir.get_channel_data(0)[768] = Float::from_double(0.25)
      let src = ctx.create_buffer_source()
      src.set_buffer(Some(sig))
      let conv = ctx.create_convolver()
      conv.set_normalize(false)
      conv.set_buffer(Some(ir))
      src.connect(conv)
      conv.connect(ctx.destination())
      src.start(when=0.0)
      let out = ctx.start_rendering()
      let ch = out.get_channel_data(0)
      expect(
        (ch[0].to_double() - 0.75).abs() < 0.05,
        "fft convolver tap0 mismatch: \{ch[0]}",
      )
      expect(
        (ch[256].to_double() + 0.5).abs() < 0.05,
        "fft convolver tap256 mismatch: \{ch[256]}",
      )
      expect(
        (ch[768].to_double() - 0.25).abs() < 0.05,
        "fft convolver tap768 mismatch: \{ch[768]}",
      )
    }),
  )

  let mut passed = 0
  let mut failed = 0
  for c in cases {
    if c.ok {
      passed += 1
    } else {
      failed += 1
    }
  }
  { backend: backend_name, total: cases.length(), passed, failed, cases, }
}

///|
/// Run all 14 conformance suites asynchronously and deliver the `ConformanceSummary` to `on_done`.
pub fn run_conformance_callback(
  make_backend : () -> &@WebAudio.AudioBackend,
  on_done : (ConformanceSummary) -> Unit,
) -> Unit {
  @WebAudio.run_async_task(async fn() noraise {
    let summary = run_conformance_suite(make_backend)
    on_done(summary)
  })
}

///|
/// Run all 14 conformance suites synchronously (for synchronous software/native backends).
pub fn run_conformance_blocking(
  make_backend : () -> &@WebAudio.AudioBackend,
) -> ConformanceSummary {
  let out : Ref[ConformanceSummary?] = { val: None, }
  run_conformance_callback(make_backend, fn(s) { out.val = Some(s) })
  match out.val {
    Some(s) => s
    None =>
      {
        backend: make_backend().backend_name(),
        total: 15,
        passed: 0,
        failed: 15,
        cases: [
          {
            name: "runner",
            ok: false,
            detail: "conformance suite did not complete synchronously",
          },
        ],
      }
  }
}
