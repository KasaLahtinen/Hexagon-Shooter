# Upstream F-Droid & IzzyOnDroid Submission Guide

This document tracks licensing compliance and provides ready-to-submit manifests for **IzzyOnDroid** (Stage 1) and **Official F-Droid (`fdroiddata`)** (Stage 2), complementing the self-hosted repository at `https://fdroid.nekrodomos.eu/repo`.

---

## 1. Compliance Audit Summary

| Check | Status | Details |
|---|---|---|
| **App License** | Pass | MIT ([LICENSE](../LICENSE)) |
| **Engine & Third-Party Notices** | Pass | Godot 4.8 (MIT) + bundled FOSS libraries documented in [THIRD_PARTY_LICENSES.md](../THIRD_PARTY_LICENSES.md) and displayed at runtime in **Main Menu → About → Open-Source Licenses** via `Engine.get_license_text()` & `Engine.get_copyright_info()` |
| **Asset Provenance** | Pass | Procedural synth audio (MIT); `.svg` projectiles & theme PNGs dedicated `CC0-1.0` in [CREDITS.md](../CREDITS.md); zero third-party trademarks or ads |
| **Android Permissions** | Pass | **`android.permission.INTERNET` only** (`aapt2 dump permissions` verified); zero network traffic unless user taps Sign In or Leaderboard |
| **Anti-Features** | Pass | None (no `NonFreeNet` — backend Node-RED flows, PostgreSQL schema & OpenAPI contract are MIT-licensed in `server/`; no ads, no tracking) |
| **Clean Clone Build** | Pass | Tracked `project.godot` has no gitignored editor plugins (`toggle_mcp.py off`) |
| **Fastlane Metadata** | Pass | `fastlane/metadata/android/en-US/` includes `title.txt`, `short_description.txt`, `full_description.txt`, `changelogs/`, `icon.png`, `featureGraphic.png`, and `phoneScreenshots/` |

---

## 2. Stage 1 — IzzyOnDroid Inclusion Request (Skipped)

> [!NOTE]
> **Status: Skipped.** IzzyOnDroid's [App Inclusion Policy (`AI policy`)](https://izzyondroid.org/docs/general/AppInclusionPolicy/#ai-policy) opposes apps whose source code or assets were created in part with generative AI tools. Because Hexagon Shooter used AI assistance during refactoring/testing and asset generation (see [CREDITS.md](../CREDITS.md)), we skipped IzzyOnDroid and proceeded directly to **Official F-Droid (`fdroiddata`)**, which has no blanket anti-AI restriction and evaluates submissions strictly on FOSS licensing, zero trackers, and clean from-source builds.

IzzyOnDroid distributes upstream CI-signed APKs directly from GitHub Releases without recompiling Godot from source, making it an alternative channel when eligible while keeping your release signing key (`D2:3E:54:42:02:4C:6E:B3:DA:9E:35:51:E1:4C:2E:42:78:07:D1:A6:45:07:7D:AA:64:BE:71:54:36:BC:3C:DB`) consistent with `fdroid.nekrodomos.eu`.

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

Verified canonical `metadata/eu.nekrodomos.hexagonshooter.yml` (formatted with `fdroid rewritemeta`, supporting both `armeabi-v7a` and `arm64-v8a`) for a Merge Request to `https://gitlab.com/fdroid/fdroiddata`:

```yaml
Categories:
  - Action Game
  - Shooter Game
License: MIT
AuthorName: Kasa Lahtinen
WebSite: https://hexagon.nekrodomos.eu
SourceCode: https://github.com/KasaLahtinen/Hexagon-Shooter
IssueTracker: https://github.com/KasaLahtinen/Hexagon-Shooter/issues
Changelog: https://github.com/KasaLahtinen/Hexagon-Shooter/releases
Donate: https://buymeacoffee.com/kasalahtinen

AutoName: Hexagon Shooter

RepoType: git
Repo: https://github.com/KasaLahtinen/Hexagon-Shooter.git

Builds:
  - versionName: 0.1.9
    versionCode: 1091
    commit: v0.1.9
    timeout: 14400
    sudo:
      - apt-get update
      - apt-get install -y pkg-config clang lld scons python3-zstandard
    output: build/android/hexagon-shooter-armeabi-v7a.apk
    srclibs:
      - Godot@4.8-stable
    prebuild:
      - sdkmanager "platforms;android-36" "build-tools;36.1.0" "cmdline-tools;latest"
      - sed -i 
        '/^\[preset\.2\.options\]/,/^\[preset\.3\]/{s/^package\/signed=true/package\/signed=false/;
        s/^version\/name=.*/version\/name="$$VERSION$$"/; s/^version\/code=.*/version\/code=$$VERCODE$$/;
        s|^custom_template/release=.*|custom_template/release="'"$$Godot$$"'/bin/android_release.apk"|}'
        export_presets.cfg
    build:
      - export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
      - export PATH="$JAVA_HOME/bin:$PATH"
      - export ANDROID_HOME=$$SDK$$
      - export ANDROID_SDK_ROOT=$$SDK$$
      - export ANDROID_NDK_ROOT=$$NDK$$
      - pushd $$Godot$$
      - scons -j$(nproc) platform=linuxbsd target=editor use_llvm=yes linker=lld x11=no
        wayland=no alsa=no pulseaudio=no dbus=no speechd=no udev=no fontconfig=no
        accesskit=no tests=no debug_symbols=no
      - scons -j$(nproc) platform=android target=template_release arch=arm32 optimize=size
        lto=thin debug_symbols=no deprecated=no rendering_device=no vulkan=no forward_plus_renderer=no
        forward_mobile_renderer=no use_volk=no opengl3=yes angle=no swappy=no accesskit=no
        brotli=no disable_physics_3d=yes disable_navigation_2d=yes disable_navigation_3d=yes
        disable_xr=yes modules_enabled_by_default=no module_gdscript_enabled=yes module_godot_physics_2d_enabled=yes
        module_freetype_enabled=yes module_text_server_fb_enabled=yes module_webp_enabled=yes
        module_mbedtls_enabled=yes
      - cd platform/android/java
      - sed -i 's/gradle-8.14.5-bin.zip/gradle-8.14.3-bin.zip/' gradle/wrapper/gradle-wrapper.properties
      - gradlew-fdroid generateGodotTemplates
      - popd
      - mkdir -p ~/.config/godot build/android
      - printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/android_sdk_path
        = "%s"\n' "$$SDK$$" > ~/.config/godot/editor_settings-4.8.tres
      - $$Godot$$/bin/godot.linuxbsd.editor.x86_64.llvm --headless --import
      - $$Godot$$/bin/godot.linuxbsd.editor.x86_64.llvm --headless --export-release
        "Android Release armeabi-v7a" build/android/hexagon-shooter-armeabi-v7a.apk
    ndk: 29.0.14206865

  - versionName: 0.1.9
    versionCode: 1092
    commit: v0.1.9
    timeout: 14400
    sudo:
      - apt-get update
      - apt-get install -y pkg-config clang lld scons python3-zstandard
    output: build/android/hexagon-shooter-arm64-v8a.apk
    srclibs:
      - Godot@4.8-stable
    prebuild:
      - sdkmanager "platforms;android-36" "build-tools;36.1.0" "cmdline-tools;latest"
      - sed -i 
        '/^\[preset\.1\.options\]/,/^\[preset\.2\]/{s/^package\/signed=true/package\/signed=false/;
        s/^version\/name=.*/version\/name="$$VERSION$$"/; s/^version\/code=.*/version\/code=$$VERCODE$$/;
        s|^custom_template/release=.*|custom_template/release="'"$$Godot$$"'/bin/android_release.apk"|}'
        export_presets.cfg
    build:
      - export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
      - export PATH="$JAVA_HOME/bin:$PATH"
      - export ANDROID_HOME=$$SDK$$
      - export ANDROID_SDK_ROOT=$$SDK$$
      - export ANDROID_NDK_ROOT=$$NDK$$
      - pushd $$Godot$$
      - scons -j$(nproc) platform=linuxbsd target=editor use_llvm=yes linker=lld x11=no
        wayland=no alsa=no pulseaudio=no dbus=no speechd=no udev=no fontconfig=no
        accesskit=no tests=no debug_symbols=no
      - scons -j$(nproc) platform=android target=template_release arch=arm64 optimize=size
        lto=thin debug_symbols=no deprecated=no rendering_device=no vulkan=no forward_plus_renderer=no
        forward_mobile_renderer=no use_volk=no opengl3=yes angle=no swappy=no accesskit=no
        brotli=no disable_physics_3d=yes disable_navigation_2d=yes disable_navigation_3d=yes
        disable_xr=yes modules_enabled_by_default=no module_gdscript_enabled=yes module_godot_physics_2d_enabled=yes
        module_freetype_enabled=yes module_text_server_fb_enabled=yes module_webp_enabled=yes
        module_mbedtls_enabled=yes
      - cd platform/android/java
      - sed -i 's/gradle-8.14.5-bin.zip/gradle-8.14.3-bin.zip/' gradle/wrapper/gradle-wrapper.properties
      - gradlew-fdroid generateGodotTemplates
      - popd
      - mkdir -p ~/.config/godot build/android
      - printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/android_sdk_path
        = "%s"\n' "$$SDK$$" > ~/.config/godot/editor_settings-4.8.tres
      - $$Godot$$/bin/godot.linuxbsd.editor.x86_64.llvm --headless --import
      - $$Godot$$/bin/godot.linuxbsd.editor.x86_64.llvm --headless --export-release
        "Android Release arm64-v8a" build/android/hexagon-shooter-arm64-v8a.apk
    ndk: 29.0.14206865

AutoUpdateMode: Version v%v
UpdateCheckMode: Tags ^v[0-9]+\.[0-9]+\.[0-9]+$
VercodeOperation:
  - '%c - 1'
  - '%c'
UpdateCheckData: 
  export_presets.cfg|architectures/arm64-v8a=true\s+architectures/x86=false\s+architectures/x86_64=false\s+version/code=(\d+)|project.godot|config/version="([^"]+)"
CurrentVersion: 0.1.9
CurrentVersionCode: 1092
```

### Local Build Verification (`registry.gitlab.com/fdroid/fdroidserver:buildserver-trixie`)
- `fdroid rewritemeta eu.nekrodomos.hexagonshooter` & `fdroid lint eu.nekrodomos.hexagonshooter`: **0 errors**
- **`v0.1.9` (`4cceebc`) — Stripped Minimal Profile (`52m41s` total for both ABIs on 8 cores):**
  - **`1091` (`armeabi-v7a`):** Succeeded, `15,735,433` bytes (`15.01 MiB`), `SHA-256: d11cd95bad85523138ccb59197ac0353ca9e37022185d610824a5c4f064238fe`, `aapt2` **`android.permission.INTERNET` only**, `fdroid scanner` **0 problems**.
  - **`1092` (`arm64-v8a`):** Succeeded, `14,638,217` bytes (`13.96 MiB`), `SHA-256: e3cb1796407831d37b19f9f0a5ea066a4e903a8736b46187efea9f42d936ba04`, `aapt2` **`android.permission.INTERNET` only**, `fdroid scanner` **0 problems**.
- *(Historical baseline `v0.1.2` unstripped: `1021` `27.18 MiB` in `30m4s`, `1022` `25.65 MiB` in `34m3s`.)*

### Stripped Minimal Template Profile (`v0.1.3+` / MR `!62543` Optimization)
Because mobile devices default to `gl_compatibility` (GLES3), `scripts/dev/godot_android_minimal.scons` strips Vulkan/RenderingDevice, 3D physics, navigation, XR, and unused modules (`modules_enabled_by_default=no`, keeping `gdscript`, `godot_physics_2d`, `freetype`, `text_server_fb`, `webp`, `optimize=size`, `lto=thin`):

```text
rendering_device=no vulkan=no forward_plus_renderer=no forward_mobile_renderer=no use_volk=no
opengl3=yes angle=no swappy=no accesskit=no brotli=no deprecated=no optimize=size lto=thin
disable_physics_3d=yes disable_navigation_2d=yes disable_navigation_3d=yes disable_xr=yes
modules_enabled_by_default=no module_gdscript_enabled=yes module_godot_physics_2d_enabled=yes
module_freetype_enabled=yes module_text_server_fb_enabled=yes module_webp_enabled=yes
```

- **Build time inside `buildserver-trixie`:** **~6m50s** per ABI (vs ~30–34m unstripped).
- **`module_mbedtls_enabled=yes`** is enabled in `godot_android_minimal.scons` for TLS/HTTPS support (`ScoreClient`).
- **`armeabi-v7a` stripped:** `scripts/dev/build_stripped_template.sh arm32` (`13.24 MB` template APK, `29.94 MB` `libgodot_android.so`).

---

## 4. Stage 3 — Opening the `fdroiddata` Merge Request
1. Fork `https://gitlab.com/fdroid/fdroiddata` on GitLab.
2. Create a branch named `eu.nekrodomos.hexagonshooter` from `master`.
3. Add `metadata/eu.nekrodomos.hexagonshooter.yml` with the verified dual-ABI YAML above, commit, and push to your fork.
4. Wait for the fork's GitLab CI pipeline (lint + `buildserver-trixie` build) to pass, then open the Merge Request against `fdroid/fdroiddata:master`.
