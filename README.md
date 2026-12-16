# Hexagon Shooter

**Beat-synced 3-ring arcade defense**

[![License: MIT](https://img.shields.io/badge/License-MIT-38f2ff?style=for-the-badge)](LICENSE)
[![Website](https://img.shields.io/badge/Website-hexagon.nekrodomos.eu-ff3e7f?style=for-the-badge)](https://hexagon.nekrodomos.eu/)
[![F-Droid Repo](https://img.shields.io/badge/F--Droid-fdroid.nekrodomos.eu-1976D2?style=for-the-badge&logo=f-droid&logoColor=white)](https://fdroid.nekrodomos.eu/)
[![Buy Me A Beer](https://img.shields.io/badge/Buy_Me_A_Beer-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/kasalahtinen)

## About

**Hexagon Shooter** is a fast-paced, beat-synced neon arcade game built with Godot 4.8. This repository contains the playable game, Android, Linux, and Web export tooling, the supporting website, and an optional leaderboard server. Players defend a central core surrounded by three concentric hexagonal armor rings (`Ring0` inner, `Ring1` middle, `Ring2` outer) against incoming projectiles arriving on the musical beat.

## Gameplay

* **Radial Ring Color Shift (Inside → Outside):** Each concentric ring holds one solid palette color. Tapping the center of the arena, swiping vertically, or pressing `Space` / `W` / `Up` shifts all ring colors outward from the core (`Inner → Middle → Outer → Inner`).
* **Outermost-Ring-Only Rotation:** Only the currently outermost surviving ring (`Ring2`, automatically transferring inward to `Ring1` → `Ring0` if outer rings are completely destroyed) rotates in snappy, spring-damped `±60°` increments (using unscaled delta so Slow-Mo never makes controls sluggish). Inner rings remain stationary.
* **Focus / Overdrive Facet:** One facet on `Ring2` carries a glowing HDR rim and chevron (`FocusMarker`). Matching a projectile on the Focus Facet awards **2x base score** (`20 * multiplier`) and **+2 heal** (excess heal overflows to the most-damaged surviving face on any ring). If the Focus Facet is destroyed, Focus automatically promotes to the next surviving `Ring2` face.
* **5-Shot Interactive Warm-Up & Gentle Onboarding:** First-time runs guide the player through 5 single-shot stages (match outer ring, click/tap center or `Space` to shift outward, shift again, aim the `2×` Focus Facet, and catch on-beat), with a `SKIP` button during warm-up and a `REPLAY TUTORIAL` button on the Main Menu. Early arcade pacing starts at 1 shot per bar (`5.0` beats travel) with a color-conflict fairness guard.
* **Mobile & Desktop Controls:**
  * **Mobile Touch (Android):** Tap the center circle (within `outer_radius * 1.18`) to shift rings Inside → Outside; swipe vertically outside the center to shift rings; tap the left or right half to rotate the outer ring `-60°` / `+60°`.
  * **Desktop:** `A` / `Left` and `D` / `Right` (or **Left-Click** / **Right-Click**) rotate the outer ring `∓60°`; `Space` / `W` / `Up` (or **Middle-Click**) shifts rings Inside → Outside (`F9` toggles a 3D tilt preview).
* **Multiplier-Driven Color & Pattern Progression:** Combo multipliers (`x1..x5`, aligned with `SynthEngine`'s 5 intensity tiers at combos `0, 3, 7, 13, 21`) progressively unlock enemy variety: `x1` spawns 1 color, `x2` introduces the 2nd color, `x3` unlocks all 3 colors, `x4` unlocks `curve` shots, and `x5` unlocks `homing` seekers. A mismatch steps down **one multiplier/tempo tier** (`x5 → x4 → x3 → x2 → x1`) with smooth downward BPM easing instead of resetting straight to `x1`.
* **Beat-Locked Spawns & Patterns:** Projectiles spawn on 16th/quarter subdivisions from `SynthEngine.step_triggered` along 6 canonical sector lanes (`30° + sector * 60°`), with speeds calculated so straight shots reach `Ring2` on-beat. Higher scores introduce curved arcs, homing seekers, and golden power-up stars (`Core Heal` — restores inner rings strictly below the outermost surviving ring, `Slow-Mo`, `Color Sync`).
* **Core Breach:** Destroying faces opens physical gaps into inner rings; a projectile hitting the central `Core` triggers Game Over.
* **Opt-In Verified Global High Scores & Cross-Device Pairing (`scripts/global/score_client.gd`, `server/`):** 100% offline-by-default with zero background network calls. Players can optionally tap **Sign In** on the Main Menu to generate a pairing code and approve either on the same device (**Open on This Device**) or from any other browser at `https://scores.nekrodomos.eu/pair` (RFC 8628 GitHub OAuth device-code flow via `https://scores.nekrodomos.eu`). Signed-in arcade runs receive a single-use server `run_id` + `nonce` at start and auto-submit telemetry + SHA-256 digest on Game Over for server-side multiplier/physics anti-cheat verification. Anyone can inspect the **Global Leaderboard** (Top 20 all-time) from the Main Menu.

## Visuals & Audio

* **Hybrid 2D ↔ 3D `SubViewport` Stage (`scenes/stage_3d.tscn`, `scripts/stage_3d.gd`):** All `Area2D` hitbox math stays strictly in 2D. At `x1–x2`, the 3D `SubViewport` sleeps (`UPDATE_DISABLED`, zero 3D GPU cost) after an invisible 2-frame boot-time pipeline pre-warm (`_prewarm_3d_pipeline()`, preventing first-transition stutter). At `x3–x5`, it triggers a **2D ↔ 3D transformation light wave** (`TransitionRing`, `CoreLight` surge, 2D bloom flash, and `SynthEngine.play_dimension_shift_sfx()`), crossfades seamlessly, and tilts into **Tactical Arcade Tilt** (`14°` → `20°` → `25°` pitch + gentle beat sway) with seamless miter-joined beveled metallic 3D rings, a procedural 3D broken-glass damage shader (`assets/facet_3d_glass.gdshader`) driven by per-facet `impact_uv`, spring-damped 3D physical impact bumps (whole-hexagon knockback/tilt + per-facet recoil), an orbiting specular `OrbitLight`, a floating crystal core, bevel-shaded SVG `Sprite3D` projectiles (`assets/projectile_3d_bevel.gdshader`), and 3D floor rails. In 2D (`assets/face_shader.gdshader`), damaged faces show subtle neon cues (hairline stress fractures, local rim energy notch, and critical micro-flicker).
* **Hi-Res Theme Backdrops & Vectorized `.svg` Sprites:** Theme backdrops (`assets/textures/bg_*.png`, dimmed during gameplay with a dark center vignette for contrast) and `app_icon.png` are paired with `potrace`-vectorized `.svg` projectile/powerup sprites (`assets/vectors/proj_*.svg`, traced from `assets/sources/proj_*.png`) for scalable, low-footprint mobile assets.
* **Procedural Beat-Reactive Arena (`scripts/arena_bg.gd`):** Renders a themed radial vignette, 6 sector spawn-lane rails with per-spawn flashes, pulsing hexagonal radar rings, expanding shockwaves, and a **score-driven energized perimeter border** that escalates permanently across 4 run milestones (`500` → `1,500` → `3,500` → `7,500+` Overdrive gold/prismatic) with chamfered corner brackets, beat-synced pulse breathing, traveling neon chase arcs, and milestone level-up surges.
* **5-Tier Evolving Procedural Synth & JSON Theme Soundtracks (`scripts/global/synth_engine.gd`, `scripts/palette.gd`, `resources/themes/*.json`):** Sample-accurate 64-step 4-bar sequencer with a 24-voice 22.05 kHz chunked LUT DSP pool (`push_buffer`), 1-pole LP/HP filters, stereo panning, and soft-clip saturation. Each JSON theme file (`cyberpunk.json`, `synthwave.json`, `pastel.json`) bundles both visual palette and a customizable procedural music profile (4-bar bass & chord progression, arpeggio contour, lead/drum step patterns, oscillator waveforms, and filter character) while keeping the 5-tier BPM curve (`PULSE` 118 BPM → `GROOVE` → `DRIVE` → `SURGE` → `OVERDRIVE` 150+ BPM) and gameplay SFX timbres locked for fairness and muscle memory.

## Project Structure

```
Hexagon-Shooter/
├── scenes/
│   ├── main_scene.tscn        # WorldEnvironment (HDR 2D), Camera2D, ArenaBackground, Hexagon, Projectiles, Effects, UI
│   ├── hexagon.tscn           # Rings (Ring0, Ring1, Ring2) + Core Area2D
│   ├── face.tscn              # Area2D facet with unique ShaderMaterial & FocusMarker Line2D
│   ├── projectile.tscn        # Area2D projectile with procedural Line2D comet trail
│   └── ui.tscn                # Neon glass HUD, MainMenu, PauseMenu, GameOverMenu
├── scripts/
│   ├── main_scene.gd          # Beat-locked spawning, pooled CPUParticles2D, Slow-Mo, camera trauma, highscore
│   ├── hexagon.gd             # Ring generation, Inside->Outside shift, outer-ring spring rotation, Focus promotion
│   ├── face.gd                # Match/mismatch, double-hit guard, Focus 2x & overflow heal
│   ├── projectile.gd          # Beat-locked velocity, curve/homing steering, Line2D trail
│   ├── arena_bg.gd            # Procedural neon backdrop, lane flashes, radar rings, shockwaves
│   ├── ui.gd                  # Neon glass styling, score pop, music pill, Slow-Mo bar, touch hints
│   ├── palette.gd             # Theme palettes (Cyberpunk, Synthwave, Pastel) with bg/accent tints
│   └── global/
│       ├── synth_engine.gd    # 24-voice 22.05 kHz DSP synth, 4-bar 5-tier sequencer, beat/step/tier signals
│       └── score_client.gd    # Opt-in RFC 8628 browser sign-in, run-session nonce, anti-cheat digest & leaderboard
├── assets/
│   ├── face_shader.gdshader   # Local-UV neon glass, subtle 2D damage cues & Focus rim shader
│   ├── facet_3d_glass.gdshader # 3D Voronoi broken-glass damage shader for beveled hexagon facets
│   └── projectile_shader.gdshader # White-hot core + HDR neon edge shader
├── tests/
│   └── verify_game.gd         # Automated headless verification suite (156 assertions)
├── fastlane/metadata/android/ # F-Droid store metadata & changelogs
├── scripts/dev/
│   ├── benchmark_android.sh   # Staged Android APK benchmark & dumpsys gfxinfo runner
│   ├── benchmark_harness.gd   # Dev-only 4-phase deterministic profiling autoload
│   ├── build_stripped_template.sh # Podman minimal Godot 4.8 Android template builder
│   ├── export_android.sh      # Clean staging APK export script
│   ├── export_linux.sh        # Clean staging Linux x86_64 export script
│   ├── export_web.sh          # Clean staging single-threaded WebAssembly export script
│   ├── generate_keystores.sh  # Offline release/repo keystore generator
│   ├── godot_android_minimal.scons # Minimal GLES3-only SCons flags (~13-14 MiB APK/ABI)
│   └── toggle_mcp.py          # Enable/disable local godot_ai MCP in project.godot
├── server/                    # MIT-licensed Node-RED flows, PostgreSQL schema, OpenAPI 3.1, Nginx gatekeeper & mock server
├── site/                      # GitHub Pages showcase + lazy-loaded WebAssembly preview (`hexagon.nekrodomos.eu`)
├── docs/
│   └── FDROID_SUBMISSION.md   # IzzyOnDroid & Official F-Droid (fdroiddata) submission guide
├── export_presets.cfg         # Android Debug/Release, Linux, and single-threaded Web presets
├── THIRD_PARTY_LICENSES.md    # Godot Engine (MIT) & bundled FOSS library notices
├── CREDITS.md                 # Code, procedural audio & asset provenance (MIT / CC0-1.0)
├── LICENSE                    # MIT License
└── project.godot            # 720x1280 portrait mobile config, HDR 2D, GLES3 fallback, Back/lifecycle handling
```

## Verification

Run the automated headless verification suite and boot check:

```bash
python3 server/test_anticheat.py
godot --headless --path . --script res://tests/verify_game.gd
godot --headless --path . --quit-after 60
```

## Android Build, AVD & Live Device Debugging

* **Package ID:** `eu.nekrodomos.hexagonshooter` · **License:** MIT · **Permissions:** `android.permission.INTERNET` only (zero network calls unless you tap Sign In or Leaderboard)
* **Rendering:** Android mobile defaults to `gl_compatibility` (OpenGL ES 3.0) for locked 60 FPS on mobile GPUs; desktop uses `mobile` (Vulkan, `hdr_2d=true`) with automatic OpenGL ES 3.0 fallback (`fallback_to_opengl3=true`).
* **Mobile Lifecycle:** Portrait orientation lock, display cutout / gesture-bar safe-area HUD padding, automatic pause + `SynthEngine` suspension when backgrounded, Android Back (`KEY_BACK` / `ui_cancel` / `NOTIFICATION_WM_GO_BACK_REQUEST`) navigation, and a zero-permission **Main Menu → About** modal with an in-app **Bug / Feedback** modal (`POST /v1/feedback` to GitHub Issues when signed in, plus **Open on GitHub** fallback), **Copy Diagnostics**, **Buy Me a Beer** support link, and runtime **Open-Source Licenses** (`Engine.get_license_text()`).

### Exporting APKs Locally

Requires Godot `4.8.stable` export templates (`~/.local/share/godot/export_templates/4.8.stable/`) and Android SDK (`build-tools/36.1.0`, `platforms/android-36`, `cmdline-tools/latest`):

```bash
./scripts/dev/export_android.sh debug          # x86_64 + arm64-v8a -> build/android/hexagon-shooter-debug.apk
./scripts/dev/export_android.sh release-arm64  # arm64-v8a split  -> build/android/hexagon-shooter-arm64-v8a.apk
./scripts/dev/export_android.sh release-armv7  # armeabi-v7a split -> build/android/hexagon-shooter-armeabi-v7a.apk
```

### Exporting WebAssembly Preview Locally

Requires Godot `4.8.stable` export templates (`web_nothreads_release.zip` in `~/.local/share/godot/export_templates/4.8.stable/`):

```bash
./scripts/dev/export_web.sh    # Single-threaded WebGL 2 WASM -> build/web/index.html
```

The showcase site ([https://hexagon.nekrodomos.eu/](https://hexagon.nekrodomos.eu/), deployed by `.github/workflows/pages.yml`) builds `_site/play/` dynamically at deploy time and lazy-loads it inside the hero phone bezel when visitors click **Try Now!**.

### Android Virtual Device (AVD)

```bash
emulator -avd <AVD_NAME>
adb -s emulator-5554 install -r build/android/hexagon-shooter-debug.apk
adb -s emulator-5554 shell monkey -p eu.nekrodomos.hexagonshooter -c android.intent.category.LAUNCHER 1
adb -s emulator-5554 logcat -s godot:* AndroidRuntime:E
```

### Physical Android Device (USB & Wireless ADB)

1. **USB:** Enable *Developer options → USB debugging* on your phone, plug in via USB, accept the RSA prompt, then run:
   ```bash
   adb devices
   adb -s <SERIAL> install -r build/android/hexagon-shooter-debug.apk
   adb -s <SERIAL> logcat -s godot:* AndroidRuntime:E
   ```
2. **Wireless Debugging (Android 11+):** Enable *Wireless debugging*, pair once, then connect:
   ```bash
   adb pair <PHONE_IP>:<PAIR_PORT>
   adb connect <PHONE_IP>:<CONNECT_PORT>
   adb -s <PHONE_IP>:<CONNECT_PORT> install -r build/android/hexagon-shooter-debug.apk
   ```

## CI/CD & Self-Hosted F-Droid Repository (`fdroid.nekrodomos.eu`)

* **CI (`.github/workflows/ci.yml`):** Runs on every push to `main` and pull request (skipping docs/metadata-only changes via `paths-ignore`, with `concurrency` cancellation) in a single consolidated Node 24 job: strips editor-only `addons/godot_ai`, runs `server/test_anticheat.py`, `verify_game.gd` + `--quit-after 60`, exports `Android Debug` using a slim Godot template cache, verifies only `android.permission.INTERNET` is declared, and uploads the APK artifact.
* **Release (`.github/workflows/release.yml`):** Runs on SemVer tags (`v*.*.*`) using Node 24 actions (`checkout@v7`, `cache@v6`, `setup-java@v6`, `upload-artifact@v7`, `download-artifact@v8`, `action-gh-release@v3`):
  * Computes `versionName` (`M.m.p`) and ABI-offset `versionCode` (`M*100000 + m*1000 + p*10 + abi`, where `armeabi-v7a = 1`, `arm64-v8a = 2`) via `scripts/dev/semver_version.py`.
  * Reuses pre-compiled stripped minimal Godot `4.8-stable` Android templates (`arm64`, `arm32`) from a permanent prerelease (`templates-godot-<ver>-<scons_hash>`, skipping the ~18 min C++ SCons rebuild unless `scripts/dev/godot_android_minimal.scons` changes), exports ~13.6 MiB / ~14.6 MiB APKs (asserted `< 20 MiB`), signs split APKs with the production RSA-4096 release keystore (`ANDROID_RELEASE_KEYSTORE_B64`), exports `hexagon-shooter-<ver>-linux-x86_64.tar.gz` via `scripts/dev/export_linux.sh`, verifies signatures (`apksigner verify`) and zero permissions, generates `SHA256SUMS.txt`, and publishes a GitHub Release.
  * Dispatches `publish-apk` to `KasaLahtinen/fdroid-repo` (using `FDROID_DISPATCH_TOKEN` in the `FDROID_DISPATCH` GitHub Environment), which updates `repo/index-v2.json`, syncs `fastlane/metadata/android/`, renders `index.html`, and deploys `gh-pages` for `https://fdroid.nekrodomos.eu/repo`.
* **Keystore Generation (run once outside git):**
  ```bash
  ./scripts/dev/generate_keystores.sh
  ```
  This creates `hexagon-shooter-release.jks` and `fdroid-repo-signing.jks` under `~/.local/share/nekrodomos-keystores/` (`0600`) and prints the exact `gh secret set` commands.

## Support

Hexagon Shooter is 100% free, open-source, ad-free, and offline. If you enjoy playing it, you can support development here:

[![Buy Me A Beer](https://img.shields.io/badge/Buy_Me_A_Beer-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/kasalahtinen)
