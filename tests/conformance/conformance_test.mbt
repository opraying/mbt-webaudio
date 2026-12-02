///|
test "conformance: SoftwareAudioBackend passes 14/14 W3C Web Audio 1.1 suites" {
  let summary = @webaudio_conformance.run_conformance_blocking(fn() {
    @WebAudio.SoftwareAudioBackend::headless()
  })
  if !summary.is_ok() {
    fail("conformance failed: " + summary.to_json_string())
  }
  assert_eq(summary.passed, 14)
  assert_eq(summary.failed, 0)
}
