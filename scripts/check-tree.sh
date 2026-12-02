#!/usr/bin/env bash
# Verify repository tree invariants for opraying/webaudio:
#   (a) Every @Pkg. reference in non-test *.mbt has a matching moon.pkg import.
#   (b) Zero custom FFI: 0 .c/.h/.m/.mm files, 0 prebuild.mbtx, and 0 `extern "C"` /
#       `extern "js"` declarations in all non-test *.mbt files.
#   (c) Zero stray .ts/.js/.mts/.cjs sources tracked/unignored in the repo (outside scripts/).
#   (d) Consumer neutrality: zero consumer-specific internal names in .mbt sources.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

python3 - <<'PY'
import glob
import os
import re
import subprocess
import sys

root = os.path.abspath(".")
errors = []

SKIP_SEGS = {"_build", "_cache", "_release", ".mooncakes", "node_modules", "vendor", ".git"}

if os.path.exists(os.path.join(root, "prebuild.mbtx")):
    errors.append("prebuild.mbtx: custom prebuild hook forbidden (zero-FFI pure-MoonBit module)")

for ext in ("*.c", "*.h", "*.m", "*.mm"):
    for path in sorted(glob.glob(f"**/{ext}", recursive=True)):
        parts = set(path.split(os.sep))
        if parts & SKIP_SEGS:
            continue
        errors.append(f"{path}: C/ObjC source file forbidden in opraying/webaudio (use opraying/* platform bindings)")

def parse_moon_pkg_non_test_imports(pkg_file):
    aliases = set()
    with open(pkg_file, "r", encoding="utf-8") as f:
        text = f.read()
    for m in re.finditer(r'import\s*\{(.*?)\}(\s*for\s*"[^"]+")?', text, re.S):
        if m.group(2):
            continue
        for line in m.group(1).splitlines():
            line = re.sub(r"//.*", "", line).strip()
            if not line:
                continue
            am = re.match(r'"([^"]+)"(?:\s+as)?\s+@([A-Za-z_][A-Za-z0-9_]*)', line)
            if am:
                aliases.add(am.group(2))
                continue
            am_as = re.match(r'"([^"]+)"\s+as\s+([A-Za-z_][A-Za-z0-9_]*)', line)
            if am_as:
                aliases.add(am_as.group(2))
                continue
            pm = re.match(r'"([^"]+)"', line)
            if pm:
                aliases.add(pm.group(1).rsplit("/", 1)[-1])
    return aliases, text

pkg_files = sorted(
    p for p in glob.glob("**/moon.pkg", recursive=True)
    if not (set(p.split(os.sep)) & (SKIP_SEGS | {"tests"}))
)

mbt_count = 0
for pkg_file in pkg_files:
    pkg_dir = os.path.dirname(pkg_file)
    aliases, _pkg_text = parse_moon_pkg_non_test_imports(pkg_file)
    for mbt in sorted(glob.glob(os.path.join(pkg_dir, "*.mbt"))):
        base = os.path.basename(mbt)
        if base.endswith("_test.mbt") or base.endswith("_wbtest.mbt"):
            continue
        mbt_count += 1
        src = open(mbt, encoding="utf-8").read()
        if re.search(r"\b(holt|frame-host)\b", src, re.I):
            errors.append(f"{mbt}: consumer-specific internal name forbidden in opraying/webaudio")
        for raw_line in src.splitlines():
            line = raw_line.split("//", 1)[0]
            if re.search(r'\bextern\s+"(?:C|js)"', line):
                errors.append(f"{mbt}: raw extern FFI declaration forbidden in pure-MoonBit opraying/webaudio")
            for m in re.finditer(r'(?<![A-Za-z0-9_])@([A-Za-z_][A-Za-z0-9_]*)\.', line):
                alias = m.group(1)
                if alias not in aliases and alias not in ("builtin", "json", "debug", "string"):
                    errors.append(f"{mbt}: @{alias}. referenced without import in {pkg_file}")

if os.path.isdir(os.path.join(root, ".git")):
    stray = subprocess.check_output(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "--", "*.ts", "*.js", "*.mts", "*.cjs"],
        cwd=root,
        text=True,
    ).splitlines()
    for f in stray:
        if os.path.exists(f) and not f.startswith("scripts/"):
            errors.append(f"{f}: unexpected TS/JS source file in MoonBit repo")

if errors:
    for e in errors:
        print(f"FAIL: {e}", file=sys.stderr)
    sys.exit(1)

print(f"check-tree: ok ({mbt_count} non-test .mbt files across {len(pkg_files)} packages, 0 C/ObjC files, 0 extern FFI, 0 stray TS/JS files)")
PY
