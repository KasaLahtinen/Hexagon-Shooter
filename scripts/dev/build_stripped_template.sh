#!/usr/bin/env bash
set -euo pipefail

# Builds a minimal, stripped Godot 4.8-stable Android release template inside
# the cached F-Droid Podman image (localhost/fdroid-godot-base:trixie).
# Usage: ./scripts/dev/build_stripped_template.sh [arm64|arm32]

ARCH="${1:-arm64}"
case "$ARCH" in
  arm64|arm32) ;;
  *) echo "Usage: $0 [arm64|arm32]" >&2; exit 2 ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCONS_FILE="$SCRIPT_DIR/godot_android_minimal.scons"
FDROID_TEST_ROOT="${FDROID_TEST_ROOT:-$HOME/projects/fdroid-build-test}"
UPSTREAM_GODOT="$FDROID_TEST_ROOT/build/srclib/Godot"
STRIPPED_SRC="$FDROID_TEST_ROOT/godot-stripped"
OUT_DIR="$FDROID_TEST_ROOT/stripped-templates"
LOG_DIR="${STRIPPED_LOG_DIR:-$REPO_ROOT/build/logs}"
LOG_FILE="$LOG_DIR/stripped_build_${ARCH}.log"

mkdir -p "$OUT_DIR" "$LOG_DIR"

if [[ ! -d "$UPSTREAM_GODOT/.git" ]]; then
  echo "ERROR: Upstream Godot clone not found at $UPSTREAM_GODOT" >&2
  exit 1
fi

if [[ ! -d "$STRIPPED_SRC/.git" ]]; then
  echo "[stripped] Creating clean shared clone at $STRIPPED_SRC..."
  git clone --shared --no-checkout "$UPSTREAM_GODOT" "$STRIPPED_SRC"
fi

echo "[stripped] Resetting $STRIPPED_SRC to clean 4.8-stable..."
git -C "$STRIPPED_SRC" checkout -f 4.8-stable >/dev/null 2>&1
git -C "$STRIPPED_SRC" clean -fdx >/dev/null 2>&1
rm -rf "$STRIPPED_SRC/bin"

mapfile -t SCONS_FLAGS < <(grep -vE '^\s*(#|$)' "$SCONS_FILE")
echo "[stripped] Building Godot 4.8-stable ($ARCH) with ${#SCONS_FLAGS[@]} minimal flags..."
echo "[stripped] Log: $LOG_FILE"

T_START=$(date +%s)
podman run --rm \
  -v "$STRIPPED_SRC:/src:Z" \
  localhost/fdroid-godot-base:trixie \
  bash -lc "
    set -euo pipefail
    export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
    export PATH=\"\$JAVA_HOME/bin:\$PATH\"
    export ANDROID_HOME=/opt/android-sdk
    export ANDROID_SDK_ROOT=/opt/android-sdk
    export ANDROID_NDK_ROOT=/opt/android-sdk/ndk/29.0.14206865
    cd /src
    scons -j\$(nproc) platform=android target=template_release arch=$ARCH ${SCONS_FLAGS[*]}
    cd platform/android/java
    sed -i 's/gradle-8.14.5-bin.zip/gradle-8.14.3-bin.zip/' gradle/wrapper/gradle-wrapper.properties
    gradlew-fdroid generateGodotTemplates
  " >"$LOG_FILE" 2>&1
T_END=$(date +%s)
ELAPSED=$((T_END - T_START))

OUT_APK="$OUT_DIR/android_release_${ARCH}.apk"
cp "$STRIPPED_SRC/bin/android_release.apk" "$OUT_APK"

APK_MB=$(python3 -c "import os; print(f'{os.path.getsize(\"$OUT_APK\")/(1024*1024):.2f} MB')")
SO_BYTES=$(unzip -l "$OUT_APK" | awk '/libgodot_android\.so$/ {sz=$1} END {print sz+0}')
SO_MB=$(python3 -c "print(f'{int(${SO_BYTES:-0})/(1024*1024):.2f} MB')")

echo "[stripped] SUCCESS in ${ELAPSED}s!"
echo "[stripped] Template APK: $OUT_APK ($APK_MB)"
echo "[stripped] libgodot_android.so (uncompressed): $SO_MB"
