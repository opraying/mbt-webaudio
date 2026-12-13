# webaudio (`mbt-webaudio`)

Pure-MoonBit W3C Web Audio 1.1 API, 128-frame DSP engine, PCM/WAV codecs, and multi-platform runtime (`opraying/webaudio`) with **zero custom FFI**: zero `.c`/`.h`/`.m`/`.mm` files, zero `prebuild.mbtx`, and zero `extern "C"` / `extern "js"` in non-test `.mbt` files. Every platform hardware backend is a thin pure-MoonBit package delegating directly to `opraying/objc2`, `opraying/linux`, `opraying/win32`, `opraying/jni`, and `opraying/js`.

## Layout

| Path | Role |
| --- | --- |
| `WebAudio/` | Zero-FFI `native+js` W3C Web Audio 1.1 typed API (`AudioContext`, `OfflineAudioContext`, 16 standard nodes, `AudioParam`, `AudioBuffer`, `PeriodicWave`, `AudioListener`), `AudioBackend`, 128-frame DSP engine `AudioGraph`, `AudioOutputDriver`, `AudioSessionRegistry`, `AudioHost` |
| `WebAudioPcm/` | Zero-FFI `native+js` RIFF/WAVE PCM codecs (`decode_wav`, `encode_wav_pcm16`, `encode_wav_f32`), `WavPlayer`, `AudioCuePort` |
| `WebAudioApple/` | Pure-MoonBit Apple CoreAudio backend (`AppleAudioStream`, `AppleAudioDriver`, `AppleAudioBackend`) over `opraying/objc2/AudioToolbox` (`native`) |
| `WebAudioLinux/` | Pure-MoonBit Linux PulseAudio/ALSA backend (`LinuxAudioStream`, `LinuxAudioDriver`, `LinuxAudioBackend`) over `opraying/linux/Audio` (`native`) |
| `WebAudioWin32/` | Pure-MoonBit Windows WASAPI backend (`Win32AudioStream`, `Win32AudioDriver`, `Win32AudioBackend`) over `opraying/win32/Audioclient` (`native`) |
| `WebAudioAndroid/` | Pure-MoonBit Android AAudio/AudioTrack backend (`AndroidAudioStream`, `AndroidAudioDriver`, `AndroidAudioBackend`) over `opraying/jni/AndroidMedia` (`native`) |
| `WebAudioBrowser/` | Pure-MoonBit browser `AudioContext` / `OfflineAudioContext` backend (`BrowserAudioBackend`, `BrowserAudioOutputDriver`) over typed `opraying/js/WebAudio` (`js`) |
| `examples/`, `tests/` | `examples/hello`; isolated multi-platform real-hardware & browser W3C conformance suites (`tests/{conformance,js_e2e_client,apple_e2e,linux_e2e,win32_e2e,android_e2e}`) |
| `scripts/` | `webaudio-build.sh`, `ci.sh`, `check-tree.sh`, `check-fmt.sh`, `check-mbt-idioms.mjs`, `pack-sdk.sh`, `test-sdk-consumer.sh`, `test-platform-e2e.sh`, `api-snapshot.sh`, `new-app.sh` |
| `BUILD.md`, `README.md` | Build, hardware backend, and multi-platform E2E cookbook |

## Invariants

- **Zero custom FFI**: Zero `.c`/`.h`/`.m`/`.mm` files, zero `prebuild.mbtx`, and zero `extern "C"` / `extern "js"` in any non-test `.mbt` file (`scripts/check-tree.sh` enforces this). All OS audio FFI lives strictly in `opraying/objc2`, `opraying/linux`, `opraying/win32`, `opraying/jni`, and `opraying/js`.
- **Strict target isolation**: `WebAudio/` and `WebAudioPcm/` are `native+js`; `WebAudioApple/`, `WebAudioLinux/`, `WebAudioWin32/`, `WebAudioAndroid/` are `native`; `WebAudioBrowser/` is `js`.
- **`MBT_TARGET` coexistence**: Platform prebuild scripts in `opraying/{objc2,linux,win32,jni}` honor `MBT_TARGET` (`macos`, `ios-sim`, `linux`, `windows`, `android`, `js`). `./scripts/webaudio-build.sh` sets `MBT_TARGET` automatically for host checks and tests.
- **Consumer neutrality & tree hygiene**: Zero consumer-specific names; zero tracked `.ts`/`.js`/`.mts`/`.cjs` outside `scripts/` (`check-tree.sh`).
- **Single-process checking & loop bans**: `./scripts/webaudio-build.sh check` runs ONE `moon check --deny-warn` per target (`native`, `js`). Never loop `for p in ...; moon check`, never `rm -rf _build` first, and never run `ci.sh` per save.
- **No machine-local paths or credentials**: Resolve tools via `PATH`, `MOON_HOME`, `MBT_TARGET`, `MOON_TARGET`, and `API_BASELINE_DIR`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Regenerate / stamp one package | `./scripts/webaudio-build.sh generate <Pkg> --with-deps` then `check` | per-pkg loops; `ci.sh` |
| R2 | Regenerate / stamp all packages | `./scripts/webaudio-build.sh generate` then `check` | manual `_build` deletes |
| R3 | Whole-module 0-warning check (`native` + `js`) | `./scripts/webaudio-build.sh check` | `for p in ...; moon check` |
| R4 | Package unit tests (debug and release) | `./scripts/webaudio-build.sh test` / `test --release` | skipping either target |
| R5 | Tree, formatting, and packaging checks | `./scripts/check-tree.sh`, `./scripts/webaudio-build.sh fmt-check`, `./scripts/webaudio-build.sh publish-check` | skipping `--check` |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R7 | Consumer SDK tarball & standalone smoke | `./scripts/webaudio-build.sh pack --check` and `./scripts/test-sdk-consumer.sh` | packing without `--check` |
| R14 | Force generate hook | `./scripts/webaudio-build.sh generate --force` | `rm -rf _build` |
| R15 | Targeted generate hook | `./scripts/webaudio-build.sh generate <Pkg>` | ad-hoc scripts |

## Guardrails

- **Write-if-changed**: 100% pure-MoonBit source tree; keep `moon info` and `moonfmt` idempotent so warm `moon check` stays incremental.
- **Regression check**: After modifying build or packaging scripts, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace, Temp Artifacts & Release

- **Shared external workspace (`mbt-workspace`)**: Develop, check, and test this repo as a member of the shared external workspace (`source "$HOME/.cache/mbt/workspaces/core/env.sh"`, initialized via `mbt-workspace ws init`) so all 32 `opraying/*` modules and consumers share one external `_build/` + `ccache`. Do not create or commit in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene` enforces zero in-repo build artifacts); committed `moon.mod` keeps registry version pins only (never `path =` or machine-local paths).
- **Project-local temp & verification artifacts (`scratchpad/`)**: Place all agent-generated temporary files, verification logs, screenshots, recordings, and one-off scripts inside this repo's gitignored & `.moonignore`d `scratchpad/` directory — **never** write to `/tmp`, `$TMPDIR`, or `$HOME`. Never import from or commit `scratchpad/`.
- **Zero-bump daily dev & milestone releases**: Do **not** manually bump `version` in `moon.mod`, edit `pub fn version()`, tag `v*`, or run `moon publish` after edits. Use Conventional Commits (`feat:`, `fix:`, `feat!:` / `BREAKING CHANGE:` for public API removals or signature changes, `docs:`/`test:`/`chore:` for non-release commits) and keep `pkg.generated.mbti` synced (`moon info`). Versioning (`0.x`: breaking → minor, feat/fix → patch), `CHANGELOG.md`, downstream `moon work sync` pins, isolated `MOON_WORK=off` registry gate + `ci package-audit`, consumer acceptance (`holt`, `verx-studio`, `design-studio`), and publishing are automated at milestones via `mbt-workspace` (`milestone plan` → `milestone run` → `milestone remote`; see `mbt-workspace/RELEASE_FLOW.md`).
