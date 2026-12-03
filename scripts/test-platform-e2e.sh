#!/usr/bin/env bash
# Multi-platform real-hardware & real-browser W3C Web Audio 1.1 E2E runner for opraying/webaudio.
# Executes the shared 15-suite zero-FFI conformance suite (`tests/conformance`)
# across real native audio drivers and real browser/WebView JS engines.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
GITHUB_ROOT="$(cd "${REPO_ROOT}/.." && pwd)"
WS_ROOT="$(cd "${GITHUB_ROOT}/.." && pwd)"

export PATH="${PATH}:${HOME}/.moon/bin"
unset MOON_REGISTRY_API
unset MOONCAKES_REGISTRY
if [[ -z "${MOON_HOME:-}" && -d "${WS_ROOT}/mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="${WS_ROOT}/mbt-platforms/local-registry/moon-home"
fi
export OBJC2_ABORT_ON_RT_GIL="${OBJC2_ABORT_ON_RT_GIL:-1}"
export LINUX_ABORT_ON_RT_GIL="${LINUX_ABORT_ON_RT_GIL:-1}"
export WIN32_ABORT_ON_RT_GIL="${WIN32_ABORT_ON_RT_GIL:-1}"
export JNI_ABORT_ON_RT_GIL="${JNI_ABORT_ON_RT_GIL:-1}"

usage() {
  cat <<'EOF'
Usage: ./scripts/test-platform-e2e.sh [OPTIONS]

Run real-hardware and real-browser end-to-end W3C Web Audio 1.1 conformance
suites (15 suites + live audio hardware verification + JS/Software parity)
across native and JS targets.

Options:
  --macos          Build JS E2E bundle and run macOS CoreAudio (`WebAudioApple`) +
                   WebKit WKWebView (--target js `WebAudioBrowser`)
  --ios-sim        Cross-compile for ios-aarch64-simulator and run inside booted
                   iOS Simulator via `xcrun simctl spawn` (RemoteIO)
  --linux-docker   Build/run Ubuntu 24.04 Docker container with live PulseAudio
                   daemon (`module-null-sink`) and `WebAudioLinux` (`opraying/linux/Audio`)
  --windows-cross  Cross-compile & link Windows PE32+ x86_64 binary (`WebAudioWin32`)
                   using `mbt-win32/scripts/win32-cc`
  --windows        Run Windows MSVC native (`WebAudioWin32`) and Microsoft Edge (--target js)
                   via SSH (`WEBAUDIO_WIN_SSH`)
  --android        Cross-compile & link android-aarch64 ELF binary (`WebAudioAndroid`)
                   via `mbt-jni/scripts/android-cc` (and execute via `adb` if online)
  --all            Run every available target on this host
  -h, --help       Show this help and exit 0

Environment overrides:
  MOON_HOME            MoonBit registry cache home (auto-detected if present)
  WEBAUDIO_WIN_SSH     Remote Windows SSH target (e.g. user@host) for --windows
  WEBAUDIO_WIN_DIR     Remote Windows working dir (default: C:\Temp\mbt-webaudio-e2e)
  WEBAUDIO_WIN_VCVARS  Visual Studio vcvars64.bat path on Windows
  ANDROID_NDK_HOME     Android NDK root (auto-detected under ANDROID_HOME if unset)
  JNI_ANDROID_ENV      Optional shell file exporting ANDROID_HOME / PATH
EOF
}

RUN_MACOS=0
RUN_IOS_SIM=0
RUN_LINUX=0
RUN_WINDOWS=0
RUN_WINDOWS_CROSS=0
RUN_ANDROID=0
RUN_ALL=0

if [[ $# -eq 0 ]]; then
  usage
  exit 2
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --macos) RUN_MACOS=1 ;;
    --ios-sim) RUN_IOS_SIM=1 ;;
    --linux-docker) RUN_LINUX=1 ;;
    --windows) RUN_WINDOWS=1 ;;
    --windows-cross) RUN_WINDOWS_CROSS=1 ;;
    --android) RUN_ANDROID=1 ;;
    --all) RUN_ALL=1 ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ "${RUN_ALL}" -eq 1 ]]; then
  if [[ "$(uname -s)" == "Darwin" ]]; then
    RUN_MACOS=1
    RUN_IOS_SIM=1
  fi
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    RUN_LINUX=1
  fi
  if [[ -x "${GITHUB_ROOT}/mbt-win32/scripts/win32-cc/cc" ]]; then
    RUN_WINDOWS_CROSS=1
  fi
  if [[ -n "${WEBAUDIO_WIN_SSH:-}" ]]; then
    RUN_WINDOWS=1
  fi
  RUN_ANDROID=1
fi

build_js_bundle() {
  echo "==> Building tests/js_e2e_client (--target js --release)"
  (
    cd "${REPO_ROOT}/tests/js_e2e_client"
    MBT_TARGET=js moon build . --target js --release --deny-warn
  )
  JS_BUNDLE="${REPO_ROOT}/tests/js_e2e_client/_build/js/release/build/opraying/webaudio_js_e2e_client/webaudio_js_e2e_client.js"
  if [[ ! -f "${JS_BUNDLE}" ]]; then
    echo "error: expected JS bundle at ${JS_BUNDLE}" >&2
    exit 1
  fi
}

run_macos() {
  build_js_bundle
  echo "==> [macOS] Native CoreAudio (WebAudioApple) & WKWebView JS (15/15 + parity)"
  (
    cd "${REPO_ROOT}/tests/apple_e2e"
    export MBT_WEBAUDIO_JS_BUNDLE="${JS_BUNDLE}"
    MBT_TARGET=macos moon test -p opraying/webaudio_apple_e2e --target native --deny-warn -v
    MBT_TARGET=macos moon test -p opraying/webaudio_apple_e2e/macos_e2e --target native --deny-warn -v
  )
}

run_ios_sim() {
  echo "==> [iOS Simulator] Cross-compiling & running ios-aarch64-simulator AudioUnit E2E"
  local apple_cc="${GITHUB_ROOT}/mbt-objc2/scripts/apple-cc/cc"
  if [[ ! -x "${apple_cc}" ]]; then
    echo "error: missing Apple cross-compiler wrapper at ${apple_cc}" >&2
    exit 1
  fi
  (
    cd "${REPO_ROOT}/tests/apple_e2e"
    MOON_CC="${apple_cc}" \
      OBJC2_TARGET="ios-sim" \
      MBT_TARGET="ios-sim" \
      moon test --build-only -p opraying/webaudio_apple_e2e --target native --target-dir _build/ios-sim --deny-warn
  )
  local exe="${REPO_ROOT}/tests/apple_e2e/_build/ios-sim/native/debug/test/opraying/webaudio_apple_e2e/webaudio_apple_e2e.blackbox_test.exe"
  if [[ ! -f "${exe}" ]]; then
    exe="${REPO_ROOT}/tests/apple_e2e/_build/ios-sim/native/debug/test/opraying/webaudio_apple_e2e/webaudio_apple_e2e.internal_test.exe"
  fi
  if [[ ! -f "${exe}" ]]; then
    echo "error: iOS Simulator test binary not found under tests/apple_e2e/_build/ios-sim" >&2
    exit 1
  fi
  if ! otool -l "${exe}" | grep -Eq "platform (7|IOSSIMULATOR)$"; then
    echo "error: ${exe} is not an iOS Simulator Mach-O binary" >&2
    exit 1
  fi
  local udid
  udid="$(xcrun simctl list devices available -j | python3 -c '
import json, subprocess, sys
data = json.load(sys.stdin)["devices"]
booted, fallback = [], []
for rt, devs in data.items():
    if "SimRuntime.iOS-" not in rt:
        continue
    for d in devs:
        if not d.get("isAvailable"):
            continue
        if d.get("state") == "Booted":
            booted.append(d["udid"])
        elif "iPhone" in d.get("name", ""):
            fallback.append(d["udid"])
if booted:
    print(booted[0])
elif fallback:
    u = fallback[0]
    subprocess.check_call(["xcrun", "simctl", "boot", u])
    subprocess.call(["xcrun", "simctl", "bootstatus", u], stdout=subprocess.DEVNULL)
    print(u)
else:
    sys.exit("no available iOS Simulator device found")
')"
  echo "    Simulator UDID: ${udid}"
  local out
  out="$(SIMCTL_CHILD_OBJC2_ABORT_ON_RT_GIL="${OBJC2_ABORT_ON_RT_GIL:-1}" xcrun simctl spawn "${udid}" "${exe}" "apple_audio_test.mbt:0-1")"
  echo "${out}"
  if ! printf '%s\n' "${out}" | grep -q '"ok":true.*"passed":15.*"failed":0'; then
    echo "error: iOS Simulator E2E did not report 15/15 ok" >&2
    exit 1
  fi
}

run_linux_docker() {
  echo "==> [Linux Docker] Ubuntu 24.04 + live PulseAudio daemon (module-null-sink) E2E"
  local img="mbt-webaudio-linux-e2e:v2"
  if ! docker image inspect "${img}" >/dev/null 2>&1; then
    docker build -t "${img}" \
      -f "${REPO_ROOT}/scripts/docker/Dockerfile.linux-e2e" \
      "${REPO_ROOT}/scripts/docker"
  fi
  local moon_home_src="${MOON_HOME:-${HOME}/.moon}"
  docker run --rm \
    -v "${REPO_ROOT}:/work/github/mbt-webaudio" \
    -v "${moon_home_src}:/tmp/moon-home-src:ro" \
    -e "MBT_TARGET=linux" \
    -e "MBT_WEBAUDIO_EXPECT_PULSE=1" \
    -e "LINUX_ABORT_ON_RT_GIL=${LINUX_ABORT_ON_RT_GIL:-1}" \
    "${img}" \
    bash -lc 'set -euo pipefail
      cp -a /tmp/moon-home-src /tmp/moon-home
      export MOON_HOME=/tmp/moon-home
      unset MOON_REGISTRY_API MOONCAKES_REGISTRY
      export XDG_RUNTIME_DIR=/tmp/xdg-pulse
      mkdir -p "${XDG_RUNTIME_DIR}"
      chmod 700 "${XDG_RUNTIME_DIR}"
      pulseaudio --daemonize=yes --exit-idle-time=-1 --disallow-exit=yes --disable-shm=yes --fail=yes 2>/dev/null || \
        pulseaudio --system=false --daemonize=yes --exit-idle-time=-1 --disallow-exit=yes --disable-shm=yes || true
      sleep 0.5
      pactl load-module module-null-sink sink_name=ci_null >/dev/null 2>&1 || true
      pactl set-default-sink ci_null >/dev/null 2>&1 || true
      cd /work/github/mbt-webaudio/tests/linux_e2e
      MBT_TARGET=linux moon test -p opraying/webaudio_linux_e2e --target native --target-dir /tmp/build-linux-e2e --deny-warn -v
    '
}

run_windows_cross() {
  echo "==> [Windows Cross] Cross-compiling & linking PE32+ x86_64 binary (WebAudioWin32)"
  local win32_cc_dir="${WIN32_CC_DIR:-${GITHUB_ROOT}/mbt-win32/scripts/win32-cc}"
  if [[ ! -x "${win32_cc_dir}/cc" ]]; then
    echo "error: missing win32-cc wrapper at ${win32_cc_dir}/cc" >&2
    exit 1
  fi
  local arch="${WIN32_ARCH:-x86_64}"
  (
    cd "${REPO_ROOT}/tests/win32_e2e"
    MBT_TARGET=windows \
      WIN32_LINK_GNU=1 \
      WIN32_ARCH="${arch}" \
      MOON_CC="${win32_cc_dir}/cc" \
      MOON_AR="${win32_cc_dir}/ar" \
      moon build . --target native --target-dir _build/win32-cross --release --deny-warn
  )
  local exe="${REPO_ROOT}/tests/win32_e2e/_build/win32-cross/native/release/build/opraying/webaudio_win32_e2e/webaudio_win32_e2e.exe"
  if [[ ! -f "${exe}" ]]; then
    echo "error: expected Windows PE32+ binary at ${exe}" >&2
    exit 1
  fi
  local file_out
  file_out="$(file "${exe}")"
  echo "    ${file_out}"
  if ! printf '%s\n' "${file_out}" | grep -q "PE32+ executable"; then
    echo "error: unexpected Windows binary format: ${file_out}" >&2
    exit 1
  fi
}

run_windows() {
  local host="${WEBAUDIO_WIN_SSH:-}"
  if [[ -z "${host}" ]]; then
    echo "error: --windows requires WEBAUDIO_WIN_SSH=<user@host> on non-Windows hosts" >&2
    exit 1
  fi
  build_js_bundle
  echo "==> [Windows Remote: ${host}] Native MSVC + Edge Web Audio JS"
  local rdir="${WEBAUDIO_WIN_DIR:-C:\\Temp\\mbt-webaudio-e2e}"
  local rdir_posix="${rdir//\\//}"
  local vcvars="${WEBAUDIO_WIN_VCVARS:-C:\\Program Files (x86)\\Microsoft Visual Studio\\2022\\BuildTools\\VC\\Auxiliary\\Build\\vcvars64.bat}"
  local opts=(-o StrictHostKeyChecking=no -o BatchMode=yes)

  local tmp
  tmp="$(mktemp -d)"
  trap 'rm -rf "${tmp}"' RETURN

  mkdir -p "${tmp}/stage/github" \
    "${tmp}/stage/js_bundle" \
    "${tmp}/stage/moon_home/registry/cache/opraying"

  COPYFILE_DISABLE=1 tar -C "${GITHUB_ROOT}" \
    --exclude='mbt-webaudio/.git' \
    --exclude='mbt-webaudio/_build' \
    --exclude='mbt-webaudio/.mooncakes' \
    --exclude='mbt-webaudio/target' \
    --exclude='mbt-webaudio/tests/*/_build' \
    --exclude='mbt-webaudio/tests/*/.mooncakes' \
    -cf - mbt-webaudio | tar -C "${tmp}/stage/github" -xf -

  cp "${JS_BUNDLE}" "${tmp}/stage/js_bundle/webaudio_js_e2e_client.js"
  if [[ -d "${MOON_HOME:-}/registry/index" ]]; then
    cp -R "${MOON_HOME}/registry/index" "${tmp}/stage/moon_home/registry/"
  fi
  for dep in objc2 linux win32 jni js; do
    if [[ -d "${MOON_HOME:-}/registry/cache/opraying/${dep}" ]]; then
      cp -R "${MOON_HOME}/registry/cache/opraying/${dep}" "${tmp}/stage/moon_home/registry/cache/opraying/"
    fi
  done

  cat >"${tmp}/stage/run_edge_js_e2e.mjs" <<'JSEOF'
import http from "node:http";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";

const bundlePath = process.argv[2];
const bundleJs = fs.readFileSync(bundlePath);
const html = Buffer.from(`<!doctype html>
<html><body>
<script src="/bundle.js"></script>
<script>
(async () => {
  try {
    const out = await globalThis.__mbtWebAudioRunE2E();
    await fetch('/report', { method: 'POST', body: out });
  } catch (e) {
    await fetch('/report', { method: 'POST', body: JSON.stringify({ ok: false, error: String((e && e.stack) || e) }) });
  }
})();
</script>
</body></html>`);

let resolveReport;
const reportPromise = new Promise((res) => { resolveReport = res; });
const server = http.createServer((req, res) => {
  if (req.method === "GET" && req.url === "/bundle.js") {
    res.writeHead(200, { "Content-Type": "application/javascript" });
    res.end(bundleJs);
  } else if (req.method === "POST" && req.url === "/report") {
    const chunks = [];
    req.on("data", (c) => chunks.push(c));
    req.on("end", () => {
      res.writeHead(200);
      res.end("ok");
      resolveReport(Buffer.concat(chunks).toString("utf8"));
    });
  } else {
    res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
    res.end(html);
  }
});

await new Promise((res) => server.listen(0, "127.0.0.1", res));
const { port } = server.address();
const edge = [
  "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
  "C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe",
].find((p) => fs.existsSync(p));
if (!edge) {
  console.error("ERROR: msedge.exe not found");
  process.exit(1);
}

const profile = fs.mkdtempSync(path.join(os.tmpdir(), "mbt_edge_audio_"));
let stderr = "";
const child = spawn(
  edge,
  [
    "--headless=new",
    "--autoplay-policy=no-user-gesture-required",
    "--no-first-run",
    "--no-default-browser-check",
    `--user-data-dir=${profile}`,
    `http://127.0.0.1:${port}/`,
  ],
  { stdio: ["ignore", "pipe", "pipe"] },
);
child.stderr.on("data", (d) => { stderr += d.toString("utf8"); });
const timer = setTimeout(() => {
  try { child.kill(); } catch {}
  console.error("ERROR: Edge Web Audio E2E timed out:", stderr.slice(-1000));
  process.exit(1);
}, 60000);

const raw = await reportPromise;
clearTimeout(timer);
try { child.kill(); } catch {}
server.close();
try { fs.rmSync(profile, { recursive: true, force: true }); } catch {}

console.log("win32-edge-js:", raw);
const data = JSON.parse(raw);
if (!(data.ok === true && data.overall_ok === true && data.parity_ok === true && data.backend === "webaudio-browser" && data.passed === 15 && data.failed === 0)) {
  console.error("ERROR: Edge JS E2E failed:", raw);
  process.exit(1);
}
console.log("win32-edge-js: PASS (15/15 + parity)");
process.exit(0);
JSEOF

  cat >"${tmp}/stage/run_all.ps1" <<PSEOF
\$ErrorActionPreference = 'Stop'
\$root = '${rdir}'
\$env:MOON_HOME = "\$root\\moon_home"
\$env:MBT_TARGET = 'windows'
\$env:WIN32_ABORT_ON_RT_GIL = '1'

\$bat = "\$root\\run_native.cmd"
@"
@echo off
call "${vcvars}" >nul || exit /b 1
cd /d \$root\\github\\mbt-webaudio\\tests\\win32_e2e || exit /b 1
moon build . --target native --release --deny-warn || exit /b 1
_build\\native\\release\\build\\opraying\\webaudio_win32_e2e\\webaudio_win32_e2e.exe || exit /b 1
"@ | Set-Content -Encoding ASCII \$bat

Write-Host "=== 1. Windows Native WebAudio E2E ==="
cmd /c \$bat
if (\$LASTEXITCODE -ne 0) { exit \$LASTEXITCODE }

Write-Host "=== 2. Windows Edge Web Audio JS (--target js) ==="
node "\$root\\run_edge_js_e2e.mjs" "\$root\\js_bundle\\webaudio_js_e2e_client.js"
exit \$LASTEXITCODE
PSEOF

  COPYFILE_DISABLE=1 tar -C "${tmp}/stage" -czf "${tmp}/bundle.tar.gz" .
  ssh "${opts[@]}" "${host}" "powershell -NoProfile -Command \"if (Test-Path '${rdir}') { Remove-Item -Recurse -Force '${rdir}' }; New-Item -ItemType Directory -Force -Path '${rdir}' | Out-Null\""
  scp "${opts[@]}" -q "${tmp}/bundle.tar.gz" "${host}:${rdir_posix}/bundle.tar.gz"
  ssh "${opts[@]}" "${host}" "powershell -NoProfile -Command \"tar -xzf '${rdir}\\bundle.tar.gz' -C '${rdir}'; & powershell -NoProfile -ExecutionPolicy Bypass -File '${rdir}\\run_all.ps1'; exit \$LASTEXITCODE\""
}

run_android() {
  echo "==> [Android] Cross-compiling & linking android-aarch64 NDK binary (WebAudioAndroid)"
  local jni_cc_dir="${JNI_CC_DIR:-${GITHUB_ROOT}/mbt-jni/scripts/android-cc}"
  if [[ ! -x "${jni_cc_dir}/cc" ]]; then
    echo "error: missing android-cc wrapper at ${jni_cc_dir}/cc" >&2
    exit 1
  fi
  if [[ -n "${JNI_ANDROID_ENV:-}" && -f "${JNI_ANDROID_ENV}" ]]; then
    # shellcheck disable=SC1090
    source "${JNI_ANDROID_ENV}"
  fi
  local ndk_home="${ANDROID_NDK_HOME:-}"
  if [[ -z "${ndk_home}" ]]; then
    local sdk="${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}"
    if [[ -d "${sdk}/ndk" ]]; then
      ndk_home="$(ls -1d "${sdk}/ndk"/* 2>/dev/null | sort -V | tail -n 1 || true)"
    fi
  fi
  if [[ -z "${ndk_home}" || ! -d "${ndk_home}" ]]; then
    echo "error: Android NDK not found (set ANDROID_NDK_HOME or ANDROID_HOME)" >&2
    exit 1
  fi
  local sdk_root="${ANDROID_HOME:-$(dirname "$(dirname "${ndk_home}")")}"
  local java_root="${JAVA_HOME:-}"
  if [[ -z "${java_root}" ]] && command -v java >/dev/null 2>&1; then
    local java_bin
    java_bin="$(readlink -f "$(command -v java)" 2>/dev/null || command -v java)"
    java_root="$(dirname "$(dirname "${java_bin}")")"
  fi
  local host_tag="darwin-x86_64"
  if [[ "$(uname -s)" == "Linux" ]]; then
    host_tag="linux-x86_64"
  fi
  local ndk_bin="${ndk_home}/toolchains/llvm/prebuilt/${host_tag}/bin"
  local abi="${ANDROID_ABI:-arm64-v8a}"
  local min_api="${ANDROID_MIN_API:-28}"
  local ndk_build_dir="${REPO_ROOT}/tests/android_e2e/_build/android-arm64"
  mkdir -p "${ndk_build_dir}"
  cat > "${ndk_build_dir}/android-env.sh" <<EOF
export ANDROID_HOME="${sdk_root}"
export ANDROID_NDK_HOME="${ndk_home}"
export JAVA_HOME="${java_root}"
EOF

  (
    cd "${REPO_ROOT}/tests/android_e2e"
    MBT_TARGET=android \
      JNI_TARGET=android \
      ANDROID_ABI="${abi}" \
      ANDROID_MIN_API="${min_api}" \
      JNI_ANDROID_ENV="${ndk_build_dir}/android-env.sh" \
      MOON_CC="${jni_cc_dir}/cc" \
      MOON_AR="${jni_cc_dir}/ar" \
      moon build . --target native --target-dir _build/android-arm64 --release --deny-warn
  )
  local bin="${ndk_build_dir}/native/release/build/opraying/webaudio_android_e2e/webaudio_android_e2e.exe"
  local file_out
  file_out="$(file "${bin}")"
  echo "    ${file_out}"
  printf '%s\n' "${file_out}" | grep -q "ARM aarch64"
  "${ndk_bin}/llvm-readelf" -d "${bin}" | grep -q "liblog.so"
  "${ndk_bin}/llvm-readelf" -d "${bin}" | grep -q "libandroid.so"
  echo "    android-aarch64 binary ok: ${bin}"

  if command -v adb >/dev/null 2>&1; then
    local serial
    serial="$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')"
    if [[ -n "${serial}" ]]; then
      echo "    Running on connected Android device: ${serial}"
      adb -s "${serial}" push "${bin}" /data/local/tmp/webaudio_android_e2e >/dev/null
      adb -s "${serial}" shell "chmod +x /data/local/tmp/webaudio_android_e2e && JNI_ABORT_ON_RT_GIL=1 /data/local/tmp/webaudio_android_e2e"
    fi
  fi
}

[[ "${RUN_MACOS}" -eq 1 ]] && run_macos
[[ "${RUN_IOS_SIM}" -eq 1 ]] && run_ios_sim
[[ "${RUN_LINUX}" -eq 1 ]] && run_linux_docker
[[ "${RUN_WINDOWS_CROSS}" -eq 1 ]] && run_windows_cross
[[ "${RUN_WINDOWS}" -eq 1 ]] && run_windows
[[ "${RUN_ANDROID}" -eq 1 ]] && run_android

echo "test-platform-e2e: ok"
