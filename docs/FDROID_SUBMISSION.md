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

File an inclusion issue at `https://codeberg.org/IzzyOnDroid/repodata/issues` (IzzyOnDroid migrated from the archived GitLab tracker to Codeberg):

- **Issue Title:** `Include eu.nekrodomos.hexagonshooter (Hexagon Shooter)`

```markdown
## App submission: Hexagon Shooter

* **App name:** Hexagon Shooter
* **Package / App ID:** `eu.nekrodomos.hexagonshooter`
* **License:** MIT (artwork & audio assets CC0-1.0 / MIT in `CREDITS.md`; Godot Engine MIT + bundled notices documented in `THIRD_PARTY_LICENSES.md` and viewable in-app via Main Menu -> About -> Open-Source Licenses)
* **Source code:** https://github.com/KasaLahtinen/Hexagon-Shooter
* **Releases page:** https://github.com/KasaLahtinen/Hexagon-Shooter/releases

### Release URL pattern
Signed per-ABI APKs attached to each GitHub Release tag (`v*.*.*`):
```
https://github.com/KasaLahtinen/Hexagon-Shooter/releases/download/v%v/hexagon-shooter-%v-arm64-v8a.apk
https://github.com/KasaLahtinen/Hexagon-Shooter/releases/download/v%v/hexagon-shooter-%v-armeabi-v7a.apk
```
*(Both single-ABI APKs are under IzzyOnDroid's 30 MB limit.)*

### Signing key SHA-256 fingerprint
```
D2:3E:54:42:02:4C:6E:B3:DA:9E:35:51:E1:4C:2E:42:78:07:D1:A6:45:07:7D:AA:64:BE:71:54:36:BC:3C:DB
```
*(Identical release signing key used on GitHub Releases and `https://fdroid.nekrodomos.eu/repo`, enabling seamless in-place updates.)*

### Metadata & Fastlane
* Fastlane metadata (`title.txt`, `short_description.txt`, `full_description.txt`, `changelogs/`, `icon.png`, `featureGraphic.png`, `phoneScreenshots/`) is maintained in-repo at `fastlane/metadata/android/en-US/`.

### Additional Details / Policies
* **Permissions & Trackers:** Zero Android permissions, zero ads, zero analytics/telemetry, completely offline-only.
* **AI Assistance Disclosure:** AI coding/tooling assistants were used during development and refactoring; all source code is human-reviewed MIT-licensed code, and all game artwork assets are dedicated `CC0-1.0` in `CREDITS.md`.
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
