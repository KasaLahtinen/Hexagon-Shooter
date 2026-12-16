#!/usr/bin/env bash
set -euo pipefail

# Cleanly stages Hexagon Shooter in /tmp, strips editor-only addons/godot_ai,
# imports assets, exports the Linux x86_64 release build, and creates a tar.gz archive.
# Usage: VERSION_NAME=0.1.0 ./scripts/dev/export_linux.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/usr/bin/godot}"
VERSION_TAG="${VERSION_NAME:-dev}"

OUT_DIR="$REPO_ROOT/build/linux"
ARCHIVE_PATH="$OUT_DIR/hexagon-shooter-${VERSION_TAG}-linux-x86_64.tar.gz"
mkdir -p "$OUT_DIR"

STAGE_DIR="$(mktemp -d /tmp/hexagon-shooter-linux-XXXXXX)"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

echo "[export_linux] Staging clean project into $STAGE_DIR..."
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

echo "[export_linux] Importing resources in headless Godot..."
"$GODOT_BIN" --headless --path "$STAGE_DIR" --import >/dev/null

EXPORT_BIN_DIR="$STAGE_DIR/dist"
mkdir -p "$EXPORT_BIN_DIR"
EXPORT_BIN="$EXPORT_BIN_DIR/hexagon-shooter.x86_64"

echo "[export_linux] Exporting 'Linux' -> $EXPORT_BIN..."
"$GODOT_BIN" --headless --path "$STAGE_DIR" --export-release "Linux" "$EXPORT_BIN"

if [[ ! -f "$EXPORT_BIN" || ! -f "$EXPORT_BIN_DIR/hexagon-shooter.pck" ]]; then
  echo "[export_linux] ERROR: Expected binary or .pck missing in $EXPORT_BIN_DIR" >&2
  exit 1
fi

if strings "$EXPORT_BIN_DIR/hexagon-shooter.pck" | grep -q "godot_ai"; then
  echo "[export_linux] ERROR: godot_ai leaked into exported .pck!" >&2
  exit 1
fi

cp "$REPO_ROOT/LICENSE" "$REPO_ROOT/README.md" "$EXPORT_BIN_DIR/"
tar -C "$EXPORT_BIN_DIR" -czf "$ARCHIVE_PATH" .

SIZE_BYTES=$(stat -c%s "$ARCHIVE_PATH")
SIZE_MB=$(python3 -c "print(f'{$SIZE_BYTES / (1024*1024):.2f} MB')")
echo "[export_linux] SUCCESS: $ARCHIVE_PATH ($SIZE_MB)"
