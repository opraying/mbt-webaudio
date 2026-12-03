#!/usr/bin/env bash
# Unified generate, check, test, build, run, publish-check, fmt, and pack CLI for mbt-webaudio.
#
# Usage:
#   ./scripts/webaudio-build.sh generate [Pkg ...] [--with-deps] [-j N|--jobs N] [--force] [--check]
#   ./scripts/webaudio-build.sh check [Pkg ...]
#   ./scripts/webaudio-build.sh test [moon test args...]
#   ./scripts/webaudio-build.sh build <path> [args...]
#   ./scripts/webaudio-build.sh run <path> [-- args...]
#   ./scripts/webaudio-build.sh pack [--generate] [--check] [-j N]
#   ./scripts/webaudio-build.sh publish-check
#   ./scripts/webaudio-build.sh fmt | fmt-check
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

export PATH="${PATH}:${HOME}/.moon/bin"

if [[ -z "${MOON_HOME:-}" && -d "${REPO_ROOT}/../../mbt-platforms/local-registry/moon-home" ]]; then
  export MOON_HOME="$(cd "${REPO_ROOT}/../../mbt-platforms/local-registry/moon-home" && pwd)"
fi
unset MOON_REGISTRY_API MOONCAKES_REGISTRY

host_mbt_target() {
  case "$(uname -s)" in
    Darwin) printf 'macos\n' ;;
    Linux) printf 'linux\n' ;;
    MINGW*|MSYS*|CYGWIN*|Windows_NT) printf 'windows\n' ;;
    *) printf 'macos\n' ;;
  esac
}

default_native_test_pkgs() {
  case "$(uname -s)" in
    Darwin) printf '%s\n' WebAudioPcm WebAudio WebAudioApple WebAudioWin32 WebAudioAndroid ;;
    Linux) printf '%s\n' WebAudioPcm WebAudio WebAudioLinux WebAudioWin32 WebAudioAndroid ;;
    MINGW*|MSYS*|CYGWIN*|Windows_NT) printf '%s\n' WebAudioPcm WebAudio WebAudioWin32 ;;
    *) printf '%s\n' WebAudioPcm WebAudio ;;
  esac
}

has_explicit_pkg_arg() {
  local prev=""
  for a in "$@"; do
    case "${prev}" in
      -p|--package|--target-dir|-f|--file|-i|--index)
        prev=""
        continue
        ;;
    esac
    case "$a" in
      -p|--package) return 0 ;;
      --package=*) return 0 ;;
      --target-dir|-f|--file|-i|--index) prev="$a" ;;
      -*) ;;
      *) return 0 ;;
    esac
  done
  return 1
}

usage() {
  cat <<'EOF'
Usage:
  ./scripts/webaudio-build.sh <command> [args...]

Core commands:
  generate [Pkg ...] [--with-deps] [-j N|--jobs N] [--force] [--check]
                           No-op stamp (100% pure-MoonBit source tree; no codegen required).
  check [Pkg ...]          Run ONE `moon check --deny-warn` per target (`native` and `js`, or `MOON_TARGET`).
  test [args...]           Run `moon test` on host-linkable `native` packages and `js` (or `MOON_TARGET`).
  build <path> [args...]   Run `moon build <path> --target <native|js>`.
  run <path> [-- args...]  Run `moon run <path> --target <native|js>`.
  pack [--generate] [--check] [-j N]
                           Stage consumer SDK tarball under _release/.

Quality commands:
  publish-check            Verify tree invariants, 0-warning check, and .moonignore archive.
  fmt                      Format tracked MoonBit sources via moonfmt.
  fmt-check                Verify MoonBit formatting without modifying files.
EOF
}

strip_pkg_prefix() {
  local p="$1"
  p="${p#opraying/webaudio/}"
  printf '%s\n' "${p}"
}

cmd="${1:-}"
[[ $# -gt 0 ]] && shift
case "${cmd}" in
  generate|generated)
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --check|--with-deps|--force) shift ;;
        -j|--jobs)
          if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
            echo "error: $1 requires a positive integer" >&2
            exit 1
          fi
          shift 2
          ;;
        -j*)
          jval="${1#-j}"
          if [[ ! "${jval}" =~ ^[1-9][0-9]*$ ]]; then
            echo "error: -j requires a positive integer" >&2
            exit 1
          fi
          shift
          ;;
        --jobs=*)
          jval="${1#--jobs=}"
          if [[ ! "${jval}" =~ ^[1-9][0-9]*$ ]]; then
            echo "error: --jobs requires a positive integer" >&2
            exit 1
          fi
          shift
          ;;
        -h|--help) usage; exit 0 ;;
        --*)
          echo "error: unknown flag for generate: $1" >&2
          exit 1
          ;;
        *) shift ;;
      esac
    done
    echo "webaudio-build: pure-MoonBit source tree (up to date)"
    ;;
  check)
    PKGS=()
    for a in "$@"; do
      case "$a" in
        -h|--help) usage; exit 0 ;;
        *) PKGS+=("$(strip_pkg_prefix "$a")") ;;
      esac
    done
    NATIVE_MBT="${MBT_TARGET:-$(host_mbt_target)}"
    if [[ -n "${MOON_TARGET:-}" ]]; then
      if [[ "${MOON_TARGET}" == "js" ]]; then
        MBT_TARGET="js" moon check --deny-warn --target js ${PKGS[@]+"${PKGS[@]}"}
      else
        MBT_TARGET="${NATIVE_MBT}" moon check --deny-warn --target "${MOON_TARGET}" ${PKGS[@]+"${PKGS[@]}"}
      fi
    else
      MBT_TARGET="${NATIVE_MBT}" moon check --deny-warn --target native ${PKGS[@]+"${PKGS[@]}"}
      MBT_TARGET="js" moon check --deny-warn --target js ${PKGS[@]+"${PKGS[@]}"}
    fi
    ;;
  test)
    export OBJC2_ABORT_ON_RT_GIL="${OBJC2_ABORT_ON_RT_GIL:-1}"
    export LINUX_ABORT_ON_RT_GIL="${LINUX_ABORT_ON_RT_GIL:-1}"
    export WIN32_ABORT_ON_RT_GIL="${WIN32_ABORT_ON_RT_GIL:-1}"
    export JNI_ABORT_ON_RT_GIL="${JNI_ABORT_ON_RT_GIL:-1}"
    NATIVE_MBT="${MBT_TARGET:-$(host_mbt_target)}"
    NATIVE_PKGS=()
    if ! has_explicit_pkg_arg "$@"; then
      while IFS= read -r p; do
        [[ -n "${p}" ]] && NATIVE_PKGS+=("${p}")
      done < <(default_native_test_pkgs)
    fi
    if [[ -n "${MOON_TARGET:-}" ]]; then
      if [[ "${MOON_TARGET}" == "js" ]]; then
        MBT_TARGET="js" moon test --target js "$@"
      else
        MBT_TARGET="${NATIVE_MBT}" moon test --target "${MOON_TARGET}" "$@" ${NATIVE_PKGS[@]+"${NATIVE_PKGS[@]}"}
      fi
    else
      MBT_TARGET="${NATIVE_MBT}" moon test --target native "$@" ${NATIVE_PKGS[@]+"${NATIVE_PKGS[@]}"}
      MBT_TARGET="js" moon test --target js "$@"
    fi
    ;;
  build)
    if [[ $# -eq 0 ]]; then
      echo "error: build requires <path>" >&2
      exit 1
    fi
    if [[ "$1" == "-h" || "$1" == "--help" ]]; then
      usage
      exit 0
    fi
    TGT="${MOON_TARGET:-native}"
    MBT_VAL="${MBT_TARGET:-$([[ "${TGT}" == "js" ]] && echo js || host_mbt_target)}"
    MBT_TARGET="${MBT_VAL}" moon build "$@" --target "${TGT}"
    ;;
  run)
    if [[ $# -eq 0 ]]; then
      echo "error: run requires <path>" >&2
      exit 1
    fi
    if [[ "$1" == "-h" || "$1" == "--help" ]]; then
      usage
      exit 0
    fi
    TGT="${MOON_TARGET:-native}"
    MBT_VAL="${MBT_TARGET:-$([[ "${TGT}" == "js" ]] && echo js || host_mbt_target)}"
    MBT_TARGET="${MBT_VAL}" moon run "$@" --target "${TGT}"
    ;;
  publish-check)
    ./scripts/check-tree.sh
    "$0" check
    list="$(MBT_TARGET="$(host_mbt_target)" moon package --list --target-dir _build/publish-check 2>&1)"
    if grep -E '^(examples|bench|tests|vendor|node_modules|scripts|\.zed|\.direnv|\.mooncakes|_build|_cache|_release|scratchpad)/|(^|/)pkg\.generated\.mbti$|(^|/)\.DS_Store$|^(flake\.nix|flake\.lock|\.envrc)$' <<<"${list}" >&2; then
      echo "error: archive would ship excluded files (see .moonignore)" >&2
      exit 1
    fi
    echo "publish-check: ok ($(awk '/^[A-Za-z_.\/-]+$/{n++} END{print n+0}' <<<"${list}") files in the archive)"
    ;;
  pack)
    ./scripts/pack-sdk.sh "$@"
    ;;
  fmt)
    ./scripts/check-fmt.sh write
    ;;
  fmt-check)
    ./scripts/check-fmt.sh check
    ;;
  -h|--help|"")
    usage
    [[ -n "${cmd}" ]] && exit 0 || exit 2
    ;;
  *)
    echo "error: unknown command '${cmd}'" >&2
    usage >&2
    exit 2
    ;;
esac
