# Build, Test & Packaging Guide (`opraying/webaudio`)

How to check, test, run examples, verify real hardware/browser E2E, and package consumer SDKs for `opraying/webaudio` (`native + js`).
Invariants live in [`AGENTS.md`](AGENTS.md).

## 1. Prerequisites

- MoonBit toolchain (`moon` / `moonc` v0.10.22+).
- `opraying/webaudio` is 100% pure MoonBit with **zero custom C/ObjC/JS FFI**. Native hardware backends reuse the existing platform bindings (`opraying/objc2/AudioToolbox`, `opraying/linux/Audio`, `opraying/win32/Audioclient`, `opraying/jni/AndroidMedia`), and the browser backend reuses `opraying/js/WebAudio`.
- `./scripts/webaudio-build.sh` automatically sets `MBT_TARGET` (`macos`, `linux`, `windows`, `js`) so all platform bindings coexist cleanly in a single module.

## 2. Unified CLI and Forced Recipes

| Command | Role |
| --- | --- |
| `./scripts/webaudio-build.sh generate [Pkg ...] [--with-deps] [-j N|--jobs N] [--force] [--check]` | Generate/stamp hook (pure-MoonBit source tree). |
| `./scripts/webaudio-build.sh check [Pkg ...]` | Run ONE `moon check --deny-warn --target native` and ONE `moon check --deny-warn --target js`. |
| `./scripts/webaudio-build.sh test [args...]` | Run `moon test` on host-linkable `native` packages and all `js` packages. |
| `./scripts/webaudio-build.sh build <path>` / `run <path>` | `moon build` / `moon run` (`MOON_TARGET=native\|js`). |
| `./scripts/webaudio-build.sh pack [--generate] [--check]` | Stage consumer tarball `_release/webaudio-<version>.tar.gz`. |
| `./scripts/webaudio-build.sh publish-check` | Tree invariants, 0-warning dual-target check, and `.moonignore` archive check. |
| `./scripts/webaudio-build.sh fmt` / `fmt-check` | Format / check MoonBit sources via `moonfmt`. |
| `./scripts/test-platform-e2e.sh [--macos\|--ios-sim\|--linux-docker\|--windows\|--windows-cross\|--android\|--all]` | Run the shared 14-suite W3C Web Audio conformance suite across real native audio drivers and browser/WebView JS engines. |

| # | Situation | Command |
| --- | --- | --- |
| **R1** | Stamp one package | `./scripts/webaudio-build.sh generate <Pkg> --with-deps` then `check` |
| **R2** | Stamp all packages | `./scripts/webaudio-build.sh generate` then `check` |
| **R3** | 0-warning dual-target check | `./scripts/webaudio-build.sh check` |
| **R4** | Runtime tests | `./scripts/webaudio-build.sh test` or `test --release` |
| **R5** | Tree, fmt, publish check | `./scripts/check-tree.sh` and `./scripts/webaudio-build.sh publish-check` |
| **R6** | Full CI gate, once | `./scripts/ci.sh` |
| **R7** | Consumer tarball & workspace smoke | `./scripts/webaudio-build.sh pack --check` and `./scripts/test-sdk-consumer.sh` |
| **R14** | Force generate hook | `./scripts/webaudio-build.sh generate --force` |
| **R15** | Targeted generate hook | `./scripts/webaudio-build.sh generate <Pkg>` |
