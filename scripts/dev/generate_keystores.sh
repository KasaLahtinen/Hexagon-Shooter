#!/usr/bin/env bash
set -euo pipefail

# Generates persistent signing keystores OUTSIDE git for:
#   1) Hexagon Shooter Android Release APKs (hexagon-shooter-release.jks)
#   2) nekrodomos.eu F-Droid Repository index (fdroid-repo-signing.jks)
# Usage: ./scripts/dev/generate_keystores.sh [output_dir]

OUT_DIR="${1:-$HOME/.local/share/nekrodomos-keystores}"

if git -C "$OUT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "ERROR: Refusing to write keystores inside a git repository: $OUT_DIR" >&2
  exit 1
fi

if ! command -v keytool >/dev/null 2>&1; then
  echo "ERROR: keytool not found. Install JDK 17+ first." >&2
  exit 1
fi

umask 077
mkdir -p "$OUT_DIR"

APK_KS="$OUT_DIR/hexagon-shooter-release.jks"
APK_ALIAS="hexagon-release"
FDROID_KS="$OUT_DIR/fdroid-repo-signing.jks"
FDROID_ALIAS="nekrodomos-fdroid"

if [[ -e "$APK_KS" || -e "$FDROID_KS" ]]; then
  echo "ERROR: Keystore already exists in $OUT_DIR. Refusing to overwrite!" >&2
  exit 1
fi

gen_pass() {
  python3 -c "import secrets, string; alphabet = string.ascii_letters + string.digits + '!@#%^+='; print(''.join(secrets.choice(alphabet) for _ in range(28)))"
}

APK_PASS="$(gen_pass)"
FDROID_PASS="$(gen_pass)"

keytool -genkeypair -v \
  -keystore "$APK_KS" \
  -alias "$APK_ALIAS" \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -storepass "$APK_PASS" -keypass "$APK_PASS" \
  -dname "CN=Hexagon Shooter, O=nekrodomos.eu, C=FI" >/dev/null

keytool -genkeypair -v \
  -keystore "$FDROID_KS" \
  -alias "$FDROID_ALIAS" \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -storepass "$FDROID_PASS" -keypass "$FDROID_PASS" \
  -dname "CN=nekrodomos.eu F-Droid Repo, O=nekrodomos.eu, C=FI" >/dev/null

APK_B64="$(base64 -w0 "$APK_KS")"
FDROID_B64="$(base64 -w0 "$FDROID_KS")"

APK_FP="$(keytool -list -v -keystore "$APK_KS" -alias "$APK_ALIAS" -storepass "$APK_PASS" | awk '/SHA256:/ {print $2; exit}')"
FDROID_FP="$(keytool -list -v -keystore "$FDROID_KS" -alias "$FDROID_ALIAS" -storepass "$FDROID_PASS" | awk '/SHA256:/ {print $2; exit}')"

SUMMARY="$OUT_DIR/secrets-summary.txt"
cat > "$SUMMARY" <<EOF
=== nekrodomos.eu Signing Keystores (KEEP PRIVATE & BACKED UP OFFLINE) ===

APK Release Keystore:    $APK_KS
APK Alias:               $APK_ALIAS
APK SHA-256 Fingerprint: $APK_FP

F-Droid Repo Keystore:   $FDROID_KS
F-Droid Alias:           $FDROID_ALIAS
F-Droid SHA-256 (colon): $FDROID_FP

--- 1) Set secrets on KasaLahtinen/Hexagon-Shooter ---
gh secret set ANDROID_RELEASE_KEYSTORE_B64 --repo KasaLahtinen/Hexagon-Shooter --body "$APK_B64"
gh secret set ANDROID_RELEASE_KEYSTORE_PASS --repo KasaLahtinen/Hexagon-Shooter --body "$APK_PASS"
gh secret set ANDROID_RELEASE_KEY_ALIAS --repo KasaLahtinen/Hexagon-Shooter --body "$APK_ALIAS"
gh secret set ANDROID_RELEASE_KEY_PASS --repo KasaLahtinen/Hexagon-Shooter --body "$APK_PASS"
# Plus a fine-grained PAT (Contents: Read/Write on KasaLahtinen/fdroid-repo):
# gh secret set FDROID_DISPATCH_TOKEN --repo KasaLahtinen/Hexagon-Shooter --body "<PAT>"

--- 2) Set secrets on KasaLahtinen/fdroid-repo ---
gh secret set FDROID_KEYSTORE_B64 --repo KasaLahtinen/fdroid-repo --body "$FDROID_B64"
gh secret set FDROID_KEYSTORE_PASS --repo KasaLahtinen/fdroid-repo --body "$FDROID_PASS"
gh secret set FDROID_KEY_ALIAS --repo KasaLahtinen/fdroid-repo --body "$FDROID_ALIAS"
gh secret set FDROID_KEY_PASS --repo KasaLahtinen/fdroid-repo --body "$FDROID_PASS"

--- 3) Backup Checklist ---
[ ] Copy $OUT_DIR to an encrypted offline backup (USB / password manager).
[ ] Losing $APK_KS breaks in-place updates for existing APK installs.
[ ] Losing $FDROID_KS breaks F-Droid client trust for https://fdroid.nekrodomos.eu/repo.
EOF

chmod 600 "$APK_KS" "$FDROID_KS" "$SUMMARY"
echo "Generated keystores and summary in: $OUT_DIR"
echo "APK SHA-256:    $APK_FP"
echo "F-Droid SHA-256: $FDROID_FP"
echo "Run the gh secret commands in: $SUMMARY"
