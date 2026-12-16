# Upstream F-Droid & IzzyOnDroid Submission Guide

This document tracks licensing compliance and provides ready-to-submit manifests for **IzzyOnDroid** (Stage 1) and **Official F-Droid (`fdroiddata`)** (Stage 2), complementing the self-hosted repository at `https://fdroid.nekrodomos.eu/repo`.

---

## 1. Compliance Audit Summary

| Check | Status | Details |
|---|---|---|
| **App License** | Pass | MIT ([LICENSE](../LICENSE)) |
| **Engine & Third-Party Notices** | Pass | Godot 4.8 (MIT) + bundled FOSS libraries documented in [THIRD_PARTY_LICENSES.md](../THIRD_PARTY_LICENSES.md) and displayed at runtime in **Main Menu → About → Open-Source Licenses** via `Engine.get_license_text()` & `Engine.get_copyright_info()` |
| **Asset Provenance** | Pass | Procedural synth audio (MIT); `.svg` projectiles & theme PNGs dedicated `CC0-1.0` in [CREDITS.md](../CREDITS.md); zero third-party trademarks or ads |
| **Android Permissions** | Pass | **0 permissions** declared (`aapt2 dump permissions` verified) |
| **Anti-Features** | Pass | None (no `NonFreeNet`, no ads, no tracking) |
| **Clean Clone Build** | Pass | Tracked `project.godot` has no gitignored editor plugins (`toggle_mcp.py off`) |
| **Fastlane Metadata** | Pass | `fastlane/metadata/android/en-US/` includes `title.txt`, `short_description.txt`, `full_description.txt`, `changelogs/`, `icon.png`, `featureGraphic.png`, and `phoneScreenshots/` |

---

## 2. Stage 1 — IzzyOnDroid Inclusion Request

IzzyOnDroid distributes upstream CI-signed APKs directly from GitHub Releases without recompiling Godot from source, making it the fastest mainstream F-Droid channel while keeping your release signing key (`D2:3E:54:42:02:4C:6E:B3:DA:9E:35:51:E1:4C:2E:42:78:07:D1:A6:45:07:7D:AA:64:BE:71:54:36:BC:3C:DB`) consistent with `fdroid.nekrodomos.eu`.

File an **App Inclusion Request** at `https://codeberg.org/IzzyOnDroid/repodata/issues/new/choose` (matches `.forgejo/issue_template/app-inclusion-request.yaml`):

- **Issue Title:** `[AppRequest] Hexagon Shooter`
- **Guidelines (check all 4):**
  - `[x]` I am the developer of the app.
  - `[x]` The app complies with the App Inclusion Policy.
  - `[x]` The app is not already listed in the repo or issue tracker.
  - `[x]` The Fastlane folder is available in the app's repo.

### App meta-data
- **Link to the source code:** `https://github.com/KasaLahtinen/Hexagon-Shooter`
- **Link to app in another app store:** `https://fdroid.nekrodomos.eu/`
- **License used:** `MIT`
- **Categories:** `Games`
- **Summary:**
  ```text
  Rhythm-driven arcade hexagon defender with evolving procedural synth and hybrid 2D/3D overdrive.
  ```
- **Description:**
  ```text
  Hexagon Shooter is an offline, ad-free, rhythm-driven arcade defense game built with Godot.

  Features:
  - Radial 3-Ring Shifting: Tap the center or swipe vertically to cycle your 3 concentric hexagonal rings (Inside -> Outside).
  - Outer-Ring Spring Rotation: Tap Left or Right to snap-rotate the outermost ring by 60 degrees and line up the glowing Focus Facet for 2x score and overflow healing.
  - Evolving 5-Tier Procedural Synth: A sample-accurate 64-step sequencer (Am -> F -> C -> G) evolves across 5 intensity tiers (PULSE to OVERDRIVE) as your combo climbs, locking enemy spawns to the beat.
  - Hybrid 2D/3D Overdrive Stage: At x3-x5 multipliers, the arena smoothly shifts into a tilted 3D neon stage while keeping all hitboxes crisp in 2D.
  - Privacy-First: Zero ads, zero trackers, and zero Android permissions required.
  ```

### Technical instructions
- **Build instructions:**
  ```text
  Requires Godot 4.8-stable (Linux headless editor + Android export templates) and Android SDK (build-tools;36.1.0, platforms;android-36, cmdline-tools;latest):

  1. git clone https://github.com/KasaLahtinen/Hexagon-Shooter.git && cd Hexagon-Shooter
  2. VERSION_NAME=0.1.2 VERSION_CODE=1022 ./scripts/dev/export_android.sh release-arm64
  3. VERSION_NAME=0.1.2 VERSION_CODE=1021 ./scripts/dev/export_android.sh release-armv7

  CI Release Workflow: https://github.com/KasaLahtinen/Hexagon-Shooter/blob/main/.github/workflows/release.yml
  ```

### AI Tools Usage
- **Assistance Level:** `Substantial – Used throughout development` *(adjust to `Moderate` if preferred)*
- **"AI" Tool(s):** `Google Antigravity (Gemini), Nano Banana`
- **What did the tools help with, and how?:**
  ```text
  Refactored the existing Godot prototype for Android (safe-area UI insets, touch rotation fixes, hybrid 2D/3D overdrive stage, headless verification test suite, About/Licenses modal), generated backdrop/icon assets (dedicated CC0-1.0 in CREDITS.md), and configured GitHub Actions CI/CD and Fastlane metadata.
  ```
- **AI Accountability (check both if applicable):**
  - `[x]` The human developer(s) reviewed and edited all "AI"-generated outputs
  - `[x]` The human developer(s) ran manual tests and manually verified all changes

### Further Notices
```text
Package ID: eu.nekrodomos.hexagonshooter

GitHub Releases (signed per-ABI APKs, both under 30 MB):
- https://github.com/KasaLahtinen/Hexagon-Shooter/releases/download/v%v/hexagon-shooter-%v-arm64-v8a.apk (27.31 MB in v0.1.2)
- https://github.com/KasaLahtinen/Hexagon-Shooter/releases/download/v%v/hexagon-shooter-%v-armeabi-v7a.apk (28.89 MB in v0.1.2)

Release signing key SHA-256 fingerprint (same key as https://fdroid.nekrodomos.eu/repo):
D2:3E:54:42:02:4C:6E:B3:DA:9E:35:51:E1:4C:2E:42:78:07:D1:A6:45:07:7D:AA:64:BE:71:54:36:BC:3C:DB

Licensing & Privacy:
- App code: MIT (LICENSE)
- Engine & bundled FOSS notices: Godot Engine 4.8 (MIT) + THIRD_PARTY_LICENSES.md, viewable at runtime in Main Menu -> About -> Open-Source Licenses
- Artwork & audio: CC0-1.0 / MIT documented in CREDITS.md
- Zero Android permissions, zero ads, zero trackers, offline-only.
```

---

## 3. Stage 2 — Official F-Droid (`fdroiddata`) Recipe

Official F-Droid requires building **both Godot `4.8-stable` headless editor and Android export templates from source** inside the F-Droid build VM (`scons` + `gradlew generateGodotTemplates`). Note that Official F-Droid signs APKs with F-Droid's own key (different signature from GitHub Releases / `fdroid.nekrodomos.eu`).

Draft `metadata/eu.nekrodomos.hexagonshooter.yml` for a Merge Request to `https://gitlab.com/fdroid/fdroiddata`:

```yaml
Categories:
  - Games
License: MIT
AuthorName: Kasa Lahtinen
WebSite: https://nekrodomos.eu
SourceCode: https://github.com/KasaLahtinen/Hexagon-Shooter
IssueTracker: https://github.com/KasaLahtinen/Hexagon-Shooter/issues
Changelog: https://github.com/KasaLahtinen/Hexagon-Shooter/releases

AutoName: Hexagon Shooter

RepoType: git
Repo: https://github.com/KasaLahtinen/Hexagon-Shooter.git

Builds:
  - versionName: 0.1.2
    versionCode: 1022
    commit: v0.1.2
    timeout: 14400
    sudo:
      - apt-get update
      - apt-get install -y pkgconf clang scons openjdk-17-jdk-headless
    srclibs:
      - Godot@4.8-stable
    prebuild:
      - sed -i 's/use_gradle_build=false/use_gradle_build=true/' export_presets.cfg
    build:
      - export JAVA_HOME=$(dirname $(dirname $(readlink -f $(which javac))))
      - export ANDROID_HOME=$$SDK$$
      - export ANDROID_SDK_ROOT=$$SDK$$
      - export ANDROID_NDK_ROOT=$$NDK$$
      - pushd $$Godot$$
      - scons -j`nproc` platform=linuxbsd target=editor use_llvm=yes tools=yes
      - scons -j`nproc` platform=android arch=arm64v8 production=yes target=template_release
      - cd platform/android/java
      - ./gradlew generateGodotTemplates
      - popd
      - mkdir -p ~/.config/godot
      - printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/android_sdk_path = "%s"\n' "$$SDK$$" > ~/.config/godot/editor_settings-4.8.tres
      - sed -i '/custom_template\/release/s|=.*|="'"$$Godot$$"'/bin/android_release.apk"|' export_presets.cfg
      - $$Godot$$/bin/godot.linuxbsd.editor.x86_64.llvm --headless --import
      - $$Godot$$/bin/godot.linuxbsd.editor.x86_64.llvm --headless --export-release "Android Release arm64-v8a" ../hexagon-shooter-0.1.2-arm64-v8a.apk
    output: ../hexagon-shooter-0.1.2-arm64-v8a.apk

AutoUpdateMode: Version
UpdateCheckMode: Tags ^v[0-9]+\.[0-9]+\.[0-9]+$
CurrentVersion: 0.1.2
CurrentVersionCode: 1022
```

### Before Opening the `fdroiddata` MR
1. Test the recipe locally with `fdroid build -v -l eu.nekrodomos.hexagonshooter` (needs Docker/QEMU + ~30 GB disk for Godot compilation).
2. Add a second `Builds` entry (or `armeabi-v7a` preset block) if submitting both ABIs to `fdroiddata`.
