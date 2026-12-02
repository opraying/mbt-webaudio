#!/usr/bin/env bash
# Unpack a packed SDK tarball into a temporary workspace and verify a standalone
# consumer app via moon.work on both --target native and --target js.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

export PATH="${PATH}:${HOME}/.moon/bin"
ROOT="$(pwd)"
if [[ -z "${MOON_HOME:-}" && -d "${ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' moon.mod | head -1)"
if [[ -z "${VERSION}" ]]; then
  echo "error: could not parse version from moon.mod" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/mbt-webaudio-sdk-consumer.XXXXXX")"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p _release
TARBALL="${ROOT}/_release/webaudio-${VERSION}.tar.gz"
if [[ "${WEBAUDIO_SDK_REUSE:-0}" != 1 || ! -f "${TARBALL}" ]]; then
  echo "==> packing SDK (${VERSION})"
  ./scripts/pack-sdk.sh
fi

SDK="webaudio-${VERSION}"
tar -xzf "${TARBALL}" -C "${WORK}"

for excluded in examples bench tests scripts vendor node_modules flake.nix flake.lock .zed .envrc .mooncakes; do
  if [[ -e "${WORK}/${SDK}/${excluded}" ]]; then
    echo "error: packed SDK contains excluded path '${excluded}'" >&2
    exit 1
  fi
done

DEMO_NATIVE="${WORK}/hello-consumer-native"
DEMO_JS="${WORK}/hello-consumer-js"
mkdir -p "${DEMO_NATIVE}" "${DEMO_JS}"

cat > "${WORK}/moon.work" <<EOF
members = [
  "${SDK}",
  "hello-consumer-native",
  "hello-consumer-js",
]
EOF

cat > "${DEMO_NATIVE}/moon.mod" <<EOF
name = "demo/hello_webaudio_native"
version = "0.1.0"
import {
  "opraying/webaudio@${VERSION}",
}
preferred_target = "native"
supported_targets = "native"
EOF

cat > "${DEMO_NATIVE}/moon.pkg" <<'EOF'
import {
  "opraying/webaudio/WebAudio",
  "opraying/webaudio/WebAudioNative",
}

pkgtype(kind: "executable")

supported_targets = "native"
EOF

cat > "${DEMO_NATIVE}/main.mbt" <<'EOF'
///|
fn main {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=512,
    sample_rate=48000.0,
  ) catch {
    err => abort("\{err}")
  }
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.5)
  osc.connect_to(gain).connect(ctx.destination())
  osc.start(when=0.0) catch { err => abort("\{err}") }
  let rendered = ctx.start_rendering_sync() catch { err => abort("\{err}") }
  let stream = @WebAudioNative.NativeAudioStream::open(
    sample_rate=48000.0,
    channels=2,
  ) catch {
    err => abort("\{err}")
  }
  let samples = rendered.to_interleaved_f32()
  let pushed = stream.write_interleaved_f32(samples[:])
  stream.close()
  println("consumer-native: ok frames=" + rendered.length().to_string() + " pushed=" + pushed.to_string())
}
EOF

cat > "${DEMO_JS}/moon.mod" <<EOF
name = "demo/hello_webaudio_js"
version = "0.1.0"
import {
  "opraying/webaudio@${VERSION}",
}
preferred_target = "js"
supported_targets = "js"
EOF

cat > "${DEMO_JS}/moon.pkg" <<'EOF'
import {
  "opraying/webaudio/WebAudio",
  "opraying/webaudio/WebAudioBrowser",
}

pkgtype(kind: "executable")

supported_targets = "js"
EOF

cat > "${DEMO_JS}/main.mbt" <<'EOF'
///|
fn main {
  let _ = @WebAudioBrowser.is_available()
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  ) catch {
    err => abort("\{err}")
  }
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  osc.connect(ctx.destination())
  osc.start(when=0.0) catch { err => abort("\{err}") }
  let rendered = ctx.start_rendering_sync() catch { err => abort("\{err}") }
  println("consumer-js: ok frames=" + rendered.length().to_string())
}
EOF

(
  cd "${WORK}"
  echo "==> running standalone native consumer"
  moon run hello-consumer-native --target native --deny-warn
  echo "==> running standalone js consumer"
  moon run hello-consumer-js --target js --deny-warn
)
echo "test-sdk-consumer: ok"
