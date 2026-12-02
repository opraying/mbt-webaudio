///|
/// macOS-specific E2E test:
/// Native WebKit `WKWebView` executing the compiled `--target js` MoonBit
/// `BrowserAudioBackend` bundle against real Apple WebKit Web Audio API
/// (14/14 W3C conformance + live AudioContext + differential parity vs SoftwareAudioBackend).

///|
test "macOS WKWebView runs compiled --target js BrowserAudioBackend 15/15 W3C conformance and parity" {
  let bundle_path = match @env.get_env_var("MBT_WEBAUDIO_JS_BUNDLE") {
    Some(p) if p.length() > 0 => p
    _ =>
      fail(
        "MBT_WEBAUDIO_JS_BUNDLE env var must point to compiled webaudio_js_e2e_client.js",
      )
  }
  let js_src = @Foundation.NSString::string_with_contents_of_file_encoding(
    bundle_path,
    @Foundation.NSUTF8StringEncoding,
  )
  @Objc2Runtime.run_async(async fn() {
    let cfg = @WebKit.WKWebViewConfiguration::non_persistent(
      application_name="mbt-webaudio-e2e",
      allows_content_javascript=true,
    )
    cfg.set_media_types_requiring_user_action_for_playback(
      @WebKit.WKAudiovisualMediaTypes::none(),
    )
    let _ = cfg.add_user_script(js_src, at_end=true)
    let view = match
      @WebKit.WKWebView::with_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, 128.0, 128.0),
        configuration=cfg,
      ) {
      Some(v) => v
      None => fail("WKWebView::with_frame returned None")
    }
    let _ = view.load_html(
      "<!doctype html><html><body><p>mbt-webaudio-e2e</p></body></html>",
      base_url="https://localhost/",
    )
    let mut ready = false
    for _i = 0; _i < 100 && !ready; _i = _i + 1 {
      @Objc2Runtime.pump_main_run_loop_ms(30)
      let probe = view.evaluate_js_string_async(
        "typeof globalThis.__mbtWebAudioRunE2E",
      ) catch {
        _ => None
      }
      if probe == Some("function") {
        ready = true
      }
    }
    assert_true(ready)
    let res_obj = view.call_async_java_script_async(
      "return await globalThis.__mbtWebAudioRunE2E();",
      arguments=None,
      in_frame=None,
      in_content_world=@WebKit.WKContentWorld::page_world(),
    )
    let json_str = match res_obj {
      Some(obj) =>
        @Foundation.NSString::from_object(obj.as_object()).to_string()
      None => fail("WKWebView __mbtWebAudioRunE2E returned None")
    }
    println("macos-wkwebview-js: " + json_str)
    let parsed = @json.parse(json_str)
    match parsed {
      Object(map) => {
        assert_eq(map.get("ok"), Some(Json::boolean(true)))
        assert_eq(map.get("overall_ok"), Some(Json::boolean(true)))
        assert_eq(map.get("parity_ok"), Some(Json::boolean(true)))
        assert_eq(map.get("backend"), Some(Json::string("webaudio-browser")))
        assert_eq(map.get("passed"), Some(Json::number(15.0)))
        assert_eq(map.get("failed"), Some(Json::number(0.0)))
      }
      _ => fail("unexpected WKWebView JSON: " + json_str)
    }
  })
}
