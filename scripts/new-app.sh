#!/usr/bin/env bash
# Scaffold a minimal standalone MoonBit app importing opraying/webaudio.
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <target-dir> [module-name]" >&2
  exit 2
fi

DEST="$1"
MOD="${2:-demo/webaudio_app}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION="$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' "${SCRIPT_DIR}/../moon.mod" | head -1)"
VERSION="${VERSION:-0.1.0}"

mkdir -p "${DEST}"
cat > "${DEST}/moon.mod" <<EOF
name = "${MOD}"
version = "0.1.0"
preferred_target = "native"
supported_targets = "native+js"

import {
  "opraying/webaudio@${VERSION}",
}
EOF

cat > "${DEST}/moon.pkg" <<'EOF'
import {
  "opraying/webaudio/WebAudio",
}

pkgtype(kind: "executable")

supported_targets = "native+js"
EOF

cat > "${DEST}/main.mbt" <<'EOF'
///|
fn main {
  let ctx = @WebAudio.OfflineAudioContext::new(
    number_of_channels=2,
    length=1024,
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
  let buf = ctx.start_rendering_sync() catch { err => abort("\{err}") }
  println(
    "webaudio starter ok: version=" +
    @WebAudio.version() +
    " frames=" +
    buf.length().to_string(),
  )
}
EOF

echo "scaffolded ${MOD} in ${DEST} (opraying/webaudio@${VERSION})"
