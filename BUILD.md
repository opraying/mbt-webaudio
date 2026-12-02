# Build, Test & Packaging Guide (`opraying/webaudio`)

How to check, test, run examples, verify real hardware/browser E2E, and package consumer SDKs for `opraying/webaudio` (`native + js`).
Invariants live in [`AGENTS.md`](AGENTS.md).

## 1. Prerequisites

- MoonBit toolchain (`moon` / `moonc` v0.10.22+).
- Native hardware audio backends require zero prebuilt third-party libraries: Apple links system `AudioToolbox` / `CoreFoundation` via `prebuild.mbtx`, Linux loads `libpulse-simple.so.0` / `libasound.so.2` lazily via `dlopen`, Windows loads `ole32.dll` / `avrt.dll` lazily via `LoadLibraryExW`, and Android loads `libaaudio.so` lazily via `dlopen`.

## 2. Unified CLI and Forced Recipes

| Command | Role |
| --- | --- |
| `./scripts/webaudio-build.sh generate [Pkg ...] [--with-deps] [-j N|--jobs N] [--force] [--check]` | Generate/stamp hook. |
| `./scripts/webaudio-build.sh check [Pkg ...]` | Run ONE `moon check --deny-warn --target native` and ONE `moon check --deny-warn --target js`. |
| `./scripts/webaudio-build.sh test [args...]` | Run `moon test` on both `native` and `js`. |
| `./scripts/webaudio-build.sh build <path>` / `run <path>` | `moon build` / `moon run` (`MOON_TARGET=native\|js`). |
| `./scripts/webaudio-build.sh pack [--generate] [--check]` | Stage consumer tarball `_release/webaudio-<version>.tar.gz`. |
| `./scripts/webaudio-build.sh publish-check` | Tree invariants, 0-warning dual-target check, and `.moonignore` archive check. |
| `./scripts/webaudio-build.sh fmt` / `fmt-check` | Format / check MoonBit sources via `moonfmt`. |
| `./scripts/test-platform-e2e.sh [--macos\|--ios-sim\|--linux-docker\|--windows\|--android\|--all]` | Run the shared 14-suite W3C Web Audio conformance suite across real native audio drivers and browser/WebView JS engines. |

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
