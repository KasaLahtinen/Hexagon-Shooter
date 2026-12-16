#!/usr/bin/env bash
set -euo pipefail

# Staged Android benchmark builder & ADB runner for Hexagon Shooter.
# Builds a clean staged APK with BenchmarkHarness autoloaded, runs the 4-phase
# benchmark on a connected AVD or physical device, captures dumpsys gfxinfo
# before exit, and writes parsed JSON + summary tables.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/usr/bin/godot}"
SDK_ROOT="${ANDROID_HOME:-$HOME/Android/Sdk}"
DEBUG_KS="${DEBUG_KEYSTORE:-$HOME/.android/debug.keystore}"

DEVICE=""
ARCH=""
RENDERER="vulkan"
TEMPLATE="release"
PKG_ID="eu.nekrodomos.hexagonshooter"
CUSTOM_TEMPLATE=""
OUT_DIR="${BENCH_OUT_DIR:-$REPO_ROOT/build/bench}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device) DEVICE="$2"; shift 2 ;;
    --arch) ARCH="$2"; shift 2 ;;
    --renderer) RENDERER="$2"; shift 2 ;;
    --template) TEMPLATE="$2"; shift 2 ;;
    --pkg) PKG_ID="$2"; shift 2 ;;
    --custom-template) CUSTOM_TEMPLATE="$2"; shift 2 ;;
    --out) OUT_DIR="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--device <serial>] [--arch <x86_64|arm64|armv7>] [--renderer <vulkan|opengl3>] [--template <release|debug>] [--pkg <package_id>] [--custom-template <path>] [--out <dir>]"
      exit 0
      ;;
    *)
      echo "Unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$DEVICE" ]]; then
  mapfile -t ONLINE_DEVS < <(adb devices | awk 'NR>1 && $2=="device" {print $1}')
  if [[ ${#ONLINE_DEVS[@]} -ne 1 ]]; then
    echo "ERROR: Expected 1 online adb device, found ${#ONLINE_DEVS[@]}: ${ONLINE_DEVS[*]:-none}" >&2
    exit 1
  fi
  DEVICE="${ONLINE_DEVS[0]}"
fi

if [[ -z "$ARCH" ]]; then
  if [[ "$DEVICE" == emulator-* ]]; then
    ARCH="x86_64"
  else
    ARCH="arm64"
  fi
fi

case "$ARCH" in
  x86_64) ABI_KEY="x86_64" ;;
  arm64|arm64-v8a) ARCH="arm64"; ABI_KEY="arm64-v8a" ;;
  armv7|armeabi-v7a) ARCH="armv7"; ABI_KEY="armeabi-v7a" ;;
  *) echo "ERROR: Invalid --arch '$ARCH' (use x86_64|arm64|armv7)" >&2; exit 2 ;;
esac

case "$RENDERER" in
  vulkan|opengl3) ;;
  *) echo "ERROR: Invalid --renderer '$RENDERER' (use vulkan|opengl3)" >&2; exit 2 ;;
esac

case "$TEMPLATE" in
  release)
    PRESET_NAME="Android Release arm64-v8a"
    EXPORT_FLAG="--export-release"
    ;;
  debug)
    PRESET_NAME="Android Debug"
    EXPORT_FLAG="--export-debug"
    ;;
  *)
    echo "ERROR: Invalid --template '$TEMPLATE' (use release|debug)" >&2
    exit 2
    ;;
esac

mkdir -p "$OUT_DIR"
SAFE_DEV="${DEVICE//:/_}"
LABEL="${SAFE_DEV}_${ARCH}_${RENDERER}_${TEMPLATE}"
REPORT_JSON="$OUT_DIR/${LABEL}_report.json"
GFX_FILE="$OUT_DIR/${LABEL}_gfxinfo.txt"
LOG_FILE="$OUT_DIR/${LABEL}_logcat.txt"

STAGE_DIR="$(mktemp -d /tmp/hexagon-shooter-bench-XXXXXX)"
cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

echo "[bench] Staging clean project into $STAGE_DIR ($LABEL)..."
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
  -cf - . | tar -C "$STAGE_DIR" -xf -

mkdir -p "$STAGE_DIR/scripts/dev"
cp "$SCRIPT_DIR/benchmark_harness.gd" "$STAGE_DIR/scripts/dev/benchmark_harness.gd"

python3 "$SCRIPT_DIR/strip_dev_plugins.py" "$STAGE_DIR/project.godot"

python3 - "$STAGE_DIR/project.godot" "$STAGE_DIR/export_presets.cfg" "$PRESET_NAME" "$ABI_KEY" "$RENDERER" "$PKG_ID" "$CUSTOM_TEMPLATE" <<'PY'
import re
import sys
from pathlib import Path

proj_path = Path(sys.argv[1])
cfg_path = Path(sys.argv[2])
preset_name = sys.argv[3]
abi_key = sys.argv[4]
renderer = sys.argv[5]
pkg_id = sys.argv[6]
custom_tpl = sys.argv[7]

# 1. Inject BenchmarkHarness autoload & optional gl_compatibility renderer
proj_txt = proj_path.read_text(encoding="utf-8")
if 'BenchmarkHarness=' not in proj_txt:
    proj_txt = proj_txt.replace(
        "[autoload]\n",
        '[autoload]\n\nBenchmarkHarness="*res://scripts/dev/benchmark_harness.gd"\n',
        1,
    )

if renderer == "opengl3":
    if re.search(r'(?m)^renderer/rendering_method=', proj_txt):
        proj_txt = re.sub(r'(?m)^renderer/rendering_method=.*$', 'renderer/rendering_method="gl_compatibility"', proj_txt)
    else:
        proj_txt += '\nrenderer/rendering_method="gl_compatibility"\n'
    if re.search(r'(?m)^renderer/rendering_method\.mobile=', proj_txt):
        proj_txt = re.sub(r'(?m)^renderer/rendering_method\.mobile=.*$', 'renderer/rendering_method.mobile="gl_compatibility"', proj_txt)
    else:
        proj_txt += 'renderer/rendering_method.mobile="gl_compatibility"\n'

proj_path.write_text(proj_txt, encoding="utf-8")

# 2. Patch export_presets.cfg target preset
cfg_txt = cfg_path.read_text(encoding="utf-8")
sections = re.split(r"(?m)^(?=\[preset\.)", cfg_txt)
target_idx = None
for i, sec in enumerate(sections):
    if re.search(rf'(?m)^name="{re.escape(preset_name)}"\s*$', sec):
        target_idx = i
        break
if target_idx is None:
    raise SystemExit(f"Preset '{preset_name}' not found")

# Remove scripts/dev/* from exclude_filter so benchmark_harness.gd is packed
sec = sections[target_idx]
sec = re.sub(r'scripts/dev/\*,?', '', sec)
sec = sec.replace(',"', '"')
sections[target_idx] = sec

opt_idx = target_idx + 1
opts = sections[opt_idx]
for abi in ["armeabi-v7a", "arm64-v8a", "x86", "x86_64"]:
    val = "true" if abi == abi_key else "false"
    opts = re.sub(rf'(?m)^architectures/{re.escape(abi)}=.*$', f'architectures/{abi}={val}', opts)
opts = re.sub(r'(?m)^package/signed=.*$', 'package/signed=false', opts)
opts = re.sub(r'(?m)^package/unique_name=.*$', f'package/unique_name="{pkg_id}"', opts)
if pkg_id != "eu.nekrodomos.hexagonshooter":
    opts = re.sub(r'(?m)^package/name=.*$', 'package/name="Hexagon Shooter Bench"', opts)
if custom_tpl:
    if re.search(r'(?m)^custom_template/release=', opts):
        opts = re.sub(r'(?m)^custom_template/release=.*$', f'custom_template/release="{custom_tpl}"', opts)
    else:
        opts = opts.rstrip() + f'\ncustom_template/release="{custom_tpl}"\n'
sections[opt_idx] = opts
cfg_path.write_text("".join(sections), encoding="utf-8")
PY

UNSIGNED_APK="$STAGE_DIR/bench-unsigned.apk"
SIGNED_APK="$STAGE_DIR/bench-signed.apk"

echo "[bench] Importing & exporting $TEMPLATE ($ARCH, $RENDERER)..."
"$GODOT_BIN" --headless --path "$STAGE_DIR" --import >/dev/null
"$GODOT_BIN" --headless --path "$STAGE_DIR" "$EXPORT_FLAG" "$PRESET_NAME" "$UNSIGNED_APK" >/dev/null

APKSIGNER="$(find "$SDK_ROOT/build-tools" -maxdepth 2 -name apksigner | sort -V | tail -n1)"
if [[ -z "$APKSIGNER" || ! -f "$DEBUG_KS" ]]; then
  echo "ERROR: Missing apksigner ($APKSIGNER) or debug keystore ($DEBUG_KS)" >&2
  exit 1
fi

"$APKSIGNER" sign --ks "$DEBUG_KS" --ks-pass pass:android --key-pass pass:android --out "$SIGNED_APK" "$UNSIGNED_APK"
SIZE_MB=$(python3 -c "import os; print(f'{os.path.getsize(\"$SIGNED_APK\")/(1024*1024):.2f} MB')")
echo "[bench] Built & signed benchmark APK ($SIZE_MB)"

echo "[bench] Installing $PKG_ID on $DEVICE..."
if [[ "$DEVICE" == *:* ]]; then
  adb connect "$DEVICE" >/dev/null 2>&1 || true
fi
if ! adb -s "$DEVICE" install -r -d -t "$SIGNED_APK" >/dev/null 2>&1; then
  adb -s "$DEVICE" uninstall "$PKG_ID" >/dev/null 2>&1 || true
  adb -s "$DEVICE" install -t "$SIGNED_APK" >/dev/null
fi
adb -s "$DEVICE" shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
adb -s "$DEVICE" shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb -s "$DEVICE" logcat -c
adb -s "$DEVICE" shell dumpsys gfxinfo "$PKG_ID" reset >/dev/null 2>&1 || true

echo "[bench] Launching app & waiting for 4-phase benchmark (~30s)..."
LAUNCH_CMP="$(adb -s "$DEVICE" shell cmd package resolve-activity --brief "$PKG_ID" | tail -n 1 | tr -d '\r')"
if [[ -n "$LAUNCH_CMP" && "$LAUNCH_CMP" == */* ]]; then
  adb -s "$DEVICE" shell am start -W -n "$LAUNCH_CMP" >/dev/null
else
  adb -s "$DEVICE" shell monkey -p "$PKG_ID" -c android.intent.category.LAUNCHER 1 >/dev/null
fi

FOUND=0
for _ in $(seq 1 90); do
  if adb -s "$DEVICE" logcat -d -s godot:I | grep -q "BENCH_DONE"; then
    FOUND=1
    break
  fi
  sleep 1
done

# Capture gfxinfo BEFORE the 2.0s quit timer terminates the app process
adb -s "$DEVICE" shell dumpsys gfxinfo "$PKG_ID" > "$GFX_FILE" 2>&1 || true
adb -s "$DEVICE" logcat -d -s godot:I > "$LOG_FILE" 2>&1 || true

if [[ "$FOUND" -ne 1 ]]; then
  echo "ERROR: Benchmark timed out before BENCH_DONE. Tail of log:" >&2
  tail -n 30 "$LOG_FILE" >&2
  exit 1
fi

python3 - "$LOG_FILE" "$GFX_FILE" "$REPORT_JSON" <<'PY'
import json
import re
import sys
from pathlib import Path

log_lines = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace").splitlines()
gfx_txt = Path(sys.argv[2]).read_text(encoding="utf-8", errors="replace")
out_json = Path(sys.argv[3])

meta = {}
phases = {}
for line in log_lines:
    if "BENCH_META:" in line:
        payload = line.split("BENCH_META:", 1)[1].strip()
        meta = json.loads(payload)
    elif "BENCH_PHASE:" in line:
        payload = line.split("BENCH_PHASE:", 1)[1].strip()
        p = json.loads(payload)
        phases[p["phase"]] = p

gfx_summary = {}
for pat, key in [
    (r'Total frames rendered:\s*(\d+)', "total_frames"),
    (r'Janky frames:\s*(\d+\s*\([^)]+\))', "janky_frames"),
    (r'50th percentile:\s*(\d+ms)', "p50"),
    (r'90th percentile:\s*(\d+ms)', "p90"),
    (r'95th percentile:\s*(\d+ms)', "p95"),
    (r'99th percentile:\s*(\d+ms)', "p99"),
]:
    m = re.search(pat, gfx_txt)
    if m:
        gfx_summary[key] = m.group(1)

report = {"meta": meta, "phases": phases, "gfxinfo": gfx_summary}
out_json.write_text(json.dumps(report, indent=2), encoding="utf-8")

print(f"\n=== BENCHMARK SUMMARY: {meta.get('model','?')} | {meta.get('rendering_driver','?')} | {meta.get('video_adapter','?')} ===")
print(f"OS={meta.get('os')} CPUs={meta.get('processor_count')} Debug={meta.get('debug_build')} Viewport={meta.get('viewport')}")
if gfx_summary:
    print(f"Android gfxinfo: {gfx_summary}")
print(f"{'Phase':<22} {'FPS':>5} {'Avg':>6} {'p95':>6} {'Max':>7} {'Jank16':>7} {'SynthUs':>8} {'Undr':>4} {'ArenaUs':>8} {'3DUs':>7} {'DC':>4} {'Prim':>6} {'RAM':>6}")
for name in ["P1_MENU_IDLE", "P2_2D_INTENSE", "P3_TRANSITION_HITCH", "P3_3D_OVERDRIVE", "P4_SYNTH_SATURATION"]:
    if name not in phases:
        continue
    p = phases[name]
    fm = p["frame_ms"]
    print(
        f"{name:<22} {p['fps_avg']:>5.1f} {fm['avg']:>6.2f} {fm['p95']:>6.2f} {fm['max']:>7.2f} "
        f"{p['jank_16_7_pct']:>6.1f}% {p['synth_us']['avg']:>8d} {p['synth_underruns']:>4d} "
        f"{p['arena_draw_us']['avg']:>8d} {p['stage3d_proc_us']['avg']:>7d} {int(p['draw_calls']['avg']):>4d} "
        f"{p['primitives']['avg']:>6d} {p['mem_static_mb']:>5.1f}M"
    )
PY
