#!/usr/bin/env bash
set -euo pipefail

# Cleanly stages Hexagon Shooter in /tmp, strips editor-only addons/godot_ai,
# applies optional staged version/keystore overrides, imports assets, and exports an Android APK.
# Usage: ./scripts/dev/export_android.sh [debug|release-arm64|release-armv7]
# Optional env vars: VERSION_NAME, VERSION_CODE, OUT_APK_OVERRIDE,
#                    CUSTOM_RELEASE_TEMPLATE,
#                    RELEASE_KEYSTORE_PATH, RELEASE_KEYSTORE_USER, RELEASE_KEYSTORE_PASS

MODE="${1:-debug}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/usr/bin/godot}"

case "$MODE" in
  debug)
    PRESET_NAME="Android Debug"
    EXPORT_FLAG="--export-debug"
    OUT_REL="build/android/hexagon-shooter-debug.apk"
    ;;
  release-arm64)
    PRESET_NAME="Android Release arm64-v8a"
    EXPORT_FLAG="--export-release"
    OUT_REL="build/android/hexagon-shooter-arm64-v8a.apk"
    ;;
  release-armv7)
    PRESET_NAME="Android Release armeabi-v7a"
    EXPORT_FLAG="--export-release"
    OUT_REL="build/android/hexagon-shooter-armeabi-v7a.apk"
    ;;
  *)
    echo "Usage: $0 [debug|release-arm64|release-armv7]" >&2
    exit 2
    ;;
esac

if [[ -n "${OUT_APK_OVERRIDE:-}" ]]; then
  if [[ "$OUT_APK_OVERRIDE" = /* ]]; then
    OUT_APK="$OUT_APK_OVERRIDE"
  else
    OUT_APK="$REPO_ROOT/$OUT_APK_OVERRIDE"
  fi
else
  OUT_APK="$REPO_ROOT/$OUT_REL"
fi
mkdir -p "$(dirname "$OUT_APK")"

STAGE_DIR="$(mktemp -d /tmp/hexagon-shooter-export-XXXXXX)"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

echo "[export_android] Staging clean project into $STAGE_DIR..."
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

# Inject VERSION_NAME into staged project.godot application/config/version when set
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

# Apply version / release keystore overrides ONLY inside $STAGE_DIR/export_presets.cfg
python3 - "$STAGE_DIR/export_presets.cfg" "$PRESET_NAME" <<'PY'
import os
import re
import sys
from pathlib import Path

cfg_path = Path(sys.argv[1])
target_preset = sys.argv[2]
version_name = os.environ.get("VERSION_NAME", "").strip()
version_code = os.environ.get("VERSION_CODE", "").strip()
ks_path = os.environ.get("RELEASE_KEYSTORE_PATH", "").strip()
ks_user = os.environ.get("RELEASE_KEYSTORE_USER", "").strip()
ks_pass = os.environ.get("RELEASE_KEYSTORE_PASS", "").strip()
custom_tpl = os.environ.get("CUSTOM_RELEASE_TEMPLATE", "").strip()

text = cfg_path.read_text(encoding="utf-8")
sections = re.split(r"(?m)^(?=\[preset\.)", text)

target_idx = None
for i, sec in enumerate(sections):
    if re.search(rf'(?m)^name="{re.escape(target_preset)}"\s*$', sec):
        target_idx = i
        break

if target_idx is None:
    raise SystemExit(f"ERROR: Preset '{target_preset}' not found in staged export_presets.cfg")

# Options live in the [preset.N.options] section immediately following [preset.N]
opt_idx = target_idx + 1
if opt_idx >= len(sections) or not sections[opt_idx].startswith("[preset.") or ".options]" not in sections[opt_idx]:
    raise SystemExit(f"ERROR: Options section missing for preset '{target_preset}'")

opts = sections[opt_idx]
if version_name:
    opts = re.sub(r'(?m)^version/name=.*$', f'version/name="{version_name}"', opts)
if version_code:
    opts = re.sub(r'(?m)^version/code=.*$', f'version/code={version_code}', opts)

if target_preset.startswith("Android Release"):
    def upsert(block: str, key: str, val: str) -> str:
        line = f'{key}="{val}"'
        if re.search(rf'(?m)^{re.escape(key)}=', block):
            return re.sub(rf'(?m)^{re.escape(key)}=.*$', line, block)
        return block.rstrip() + f"\n{line}\n"
    if custom_tpl:
        opts = upsert(opts, "custom_template/release", custom_tpl)
    if ks_path:
        opts = upsert(opts, "keystore/release", ks_path)
        if ks_user:
            opts = upsert(opts, "keystore/release_user", ks_user)
        if ks_pass:
            opts = upsert(opts, "keystore/release_password", ks_pass)

sections[opt_idx] = opts
cfg_path.write_text("".join(sections), encoding="utf-8")
PY

echo "[export_android] Importing resources in headless Godot..."
"$GODOT_BIN" --headless --path "$STAGE_DIR" --import >/dev/null

echo "[export_android] Exporting '$PRESET_NAME' -> $OUT_APK..."
mkdir -p "$(dirname "$STAGE_DIR/$OUT_REL")"
"$GODOT_BIN" --headless --path "$STAGE_DIR" "$EXPORT_FLAG" "$PRESET_NAME" "$OUT_APK"

if [[ ! -f "$OUT_APK" ]]; then
  echo "[export_android] ERROR: Expected APK not produced at $OUT_APK" >&2
  exit 1
fi

if unzip -l "$OUT_APK" | grep -q "godot_ai"; then
  echo "[export_android] ERROR: godot_ai leaked into exported APK!" >&2
  exit 1
fi

SDK_ROOT="${ANDROID_HOME:-$HOME/Android/Sdk}"
if [[ -x "$SDK_ROOT/build-tools/36.1.0/apksigner" ]]; then
  "$SDK_ROOT/build-tools/36.1.0/apksigner" verify "$OUT_APK"
fi

SIZE_BYTES=$(stat -c%s "$OUT_APK")
SIZE_MB=$(python3 -c "print(f'{$SIZE_BYTES / (1024*1024):.2f} MB')")
echo "[export_android] SUCCESS: $OUT_APK ($SIZE_MB)"
