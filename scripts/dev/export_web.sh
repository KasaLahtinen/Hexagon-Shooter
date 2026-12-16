#!/usr/bin/env bash
set -euo pipefail

# Cleanly stages Hexagon Shooter in /tmp, strips editor-only addons/godot_ai,
# applies optional VERSION_NAME, imports assets, and exports the single-threaded WebAssembly build.
# Usage: [GODOT_BIN=...] [VERSION_NAME=0.1.6] [OUT_DIR_OVERRIDE=build/web] ./scripts/dev/export_web.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/usr/bin/godot}"

if [[ -n "${OUT_DIR_OVERRIDE:-}" ]]; then
  if [[ "$OUT_DIR_OVERRIDE" = /* ]]; then
    OUT_DIR="$OUT_DIR_OVERRIDE"
  else
    OUT_DIR="$REPO_ROOT/$OUT_DIR_OVERRIDE"
  fi
else
  OUT_DIR="$REPO_ROOT/build/web"
fi
mkdir -p "$OUT_DIR"

STAGE_DIR="$(mktemp -d /tmp/hexagon-shooter-web-XXXXXX)"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

echo "[export_web] Staging clean project into $STAGE_DIR..."
tar -C "$REPO_ROOT" \
  --exclude='.git' \
  --exclude='.github' \
  --exclude='.godot' \
  --exclude='.idea' \
  --exclude='addons' \
  --exclude='tests' \
  --exclude='assets/sources' \
  --exclude='build' \
  --exclude='fastlane' \
  --exclude='scripts/dev' \
  --exclude='server' \
  --exclude='site' \
  --exclude='docs' \
  -cf - . | tar -C "$STAGE_DIR" -xf -

python3 "$SCRIPT_DIR/strip_dev_plugins.py" "$STAGE_DIR/project.godot"

if [[ -n "${VERSION_NAME:-}" ]]; then
  python3 - "$STAGE_DIR/project.godot" "$VERSION_NAME" <<'PY'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
ver = sys.argv[2]
txt = p.read_text(encoding="utf-8")
if re.search(r'(?m)^config/version=', txt):
    txt = re.sub(r'(?m)^config/version=.*$', f'config/version="{ver}"', txt)
else:
    txt = txt.replace("[application]\n", f'[application]\n\nconfig/version="{ver}"\n', 1)
p.write_text(txt, encoding="utf-8")
PY
fi

echo "[export_web] Importing resources in headless Godot..."
"$GODOT_BIN" --headless --path "$STAGE_DIR" --import >/dev/null

echo "[export_web] Exporting 'Web' -> $OUT_DIR/index.html..."
"$GODOT_BIN" --headless --path "$STAGE_DIR" --export-release "Web" "$OUT_DIR/index.html"

for f in index.html index.js index.wasm index.pck; do
  if [[ ! -f "$OUT_DIR/$f" ]]; then
    echo "[export_web] ERROR: Expected output file missing: $OUT_DIR/$f" >&2
    exit 1
  fi
done

if strings "$OUT_DIR/index.pck" | grep -q "godot_ai"; then
  echo "[export_web] ERROR: godot_ai leaked into exported index.pck!" >&2
  exit 1
fi

TOTAL_BYTES=$(du -sb "$OUT_DIR" | cut -f1)
TOTAL_MB=$(python3 -c "print(f'{$TOTAL_BYTES / (1024*1024):.2f} MB')")
echo "[export_web] SUCCESS: $OUT_DIR ($TOTAL_MB)"
