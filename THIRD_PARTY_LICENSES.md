# Third-Party Licenses & Attribution

## Hexagon Shooter
- **License:** MIT License (see [LICENSE](LICENSE))
- **Copyright:** © 2025–2026 Kasa Lahtinen (nekrodomos.eu)

## Godot Engine
- **Engine:** Godot Engine 4.8 (`https://godotengine.org`)
- **License:** MIT License
- **Copyright:** © 2014–present Godot Engine contributors; © 2007–2014 Juan Linietsky, Ariel Manzur.

Godot Engine binaries statically link open-source third-party libraries (including FreeType, HarfBuzz, MbedTLS, libpng, libwebp, zlib, ENet, Ogg/Vorbis, Vulkan headers, ICU, and others depending on the platform). Complete runtime license text and component copyright notices from the active Godot build are displayed directly inside the app under **Main Menu → About → Open-Source Licenses** (via `Engine.get_license_text()` and `Engine.get_copyright_info()`).

## Build & Vectorization Tooling (Not Bundled in Binaries)
- **Potrace** (GPL-2.0+): Used offline at authoring time to trace monochrome silhouettes into `.svg` vector sprites; only the resulting `.svg` assets are included in the repository.
- **Pillow / Python**: Used offline to resize/composite launcher icons and store graphics.
- **Android SDK / OpenJDK**: Standard Android toolchain used to package and sign APKs.
