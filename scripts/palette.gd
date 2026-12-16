class_name Palette
extends RefCounted

## Global visual & procedural music theme loader for Hexagon Shooter.
## Loads theme definitions from `res://resources/themes/*.json` (with built-in
## fallback defaults so themes remain valid even if a JSON file or field is missing).

const THEMES_DIR: String = "res://resources/themes"
const BUILTIN_ORDER: Array[String] = ["cyberpunk", "synthwave", "pastel"]

const FALLBACK_SCHEMES: Dictionary = {
	"cyberpunk": {
		"colors": [
			Color("ff2a6d"), # Neon Crimson
			Color("05d9e8"), # Electric Cyan
			Color("00ff9f")  # Hyper Emerald
		],
		"bg_inner": Color("110d24"),
		"bg_outer": Color("05040c"),
		"accent": Color("05d9e8"),
		"music": {}
	},
	"synthwave": {
		"colors": [
			Color("ff007f"), # Hot Magenta
			Color("00f0ff"), # Laser Cyan
			Color("ffe600")  # Arcade Gold
		],
		"bg_inner": Color("1e082b"),
		"bg_outer": Color("07020e"),
		"accent": Color("ff007f"),
		"music": {}
	},
	"pastel": {
		"colors": [
			Color("ff7eb9"), # Bright Pastel Pink
			Color("7afcff"), # Bright Ice Blue
			Color("feff9c")  # Luminous Lemon
		],
		"bg_inner": Color("141728"),
		"bg_outer": Color("070810"),
		"accent": Color("7afcff"),
		"music": {}
	}
}

static var current_scheme: String = "cyberpunk"
static var _loaded: bool = false
static var _schemes: Dictionary = {}
static var _scheme_order: Array[String] = []

## Ensures theme JSON files from `res://resources/themes/` are loaded once.
static func _ensure_loaded() -> void:
	if _loaded:
		return
	reload_themes()

## Reloads all theme JSON definitions from `res://resources/themes/`, falling back to built-in palettes.
static func reload_themes() -> void:
	_schemes.clear()
	_scheme_order.clear()

	# Seed with built-in fallbacks first so required schemes always exist.
	for key in BUILTIN_ORDER:
		_schemes[key] = _clone_fallback(key)
		_scheme_order.append(key)

	# Load bundled JSON files (both built-in and any extra *.json dropped in resources/themes/).
	var discovered_files: Array[String] = []
	var dir := DirAccess.open(THEMES_DIR)
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".json"):
				discovered_files.append(fname)
			fname = dir.get_next()
		dir.list_dir_end()
	for key in BUILTIN_ORDER:
		var builtin_file: String = key + ".json"
		if not discovered_files.has(builtin_file):
			discovered_files.append(builtin_file)

	discovered_files.sort()
	for fname in discovered_files:
		var path: String = THEMES_DIR + "/" + fname
		if not FileAccess.file_exists(path):
			continue
		var parsed: Dictionary = _parse_theme_json(path)
		if parsed.is_empty():
			continue
		var theme_id: String = str(parsed.get("id", fname.get_basename())).strip_edges().to_lower()
		if theme_id.is_empty():
			continue
		var merged: Dictionary = _normalize_theme(theme_id, parsed)
		_schemes[theme_id] = merged
		if not _scheme_order.has(theme_id):
			_scheme_order.append(theme_id)

	if not _schemes.has(current_scheme) and not _scheme_order.is_empty():
		current_scheme = _scheme_order[0]
	_loaded = true

static func _clone_fallback(key: String) -> Dictionary:
	var src: Dictionary = FALLBACK_SCHEMES.get(key, FALLBACK_SCHEMES["cyberpunk"])
	return {
		"colors": src["colors"].duplicate(),
		"bg_inner": src["bg_inner"],
		"bg_outer": src["bg_outer"],
		"accent": src["accent"],
		"music": {}
	}

static func _parse_theme_json(path: String) -> Dictionary:
	var raw: String = FileAccess.get_file_as_string(path)
	if raw.is_empty():
		return {}
	var data: Variant = JSON.parse_string(raw)
	if data is Dictionary:
		return data
	return {}

static func _normalize_theme(theme_id: String, parsed: Dictionary) -> Dictionary:
	var base: Dictionary = _clone_fallback(theme_id)
	var visuals: Variant = parsed.get("visuals", {})
	if visuals is Dictionary:
		var raw_colors: Variant = visuals.get("colors", [])
		if raw_colors is Array and raw_colors.size() >= 3:
			base["colors"] = [
				Color(str(raw_colors[0])),
				Color(str(raw_colors[1])),
				Color(str(raw_colors[2]))
			]
		if visuals.has("bg_inner"):
			base["bg_inner"] = Color(str(visuals["bg_inner"]))
		if visuals.has("bg_outer"):
			base["bg_outer"] = Color(str(visuals["bg_outer"]))
		if visuals.has("accent"):
			base["accent"] = Color(str(visuals["accent"]))

	var music: Variant = parsed.get("music", {})
	if music is Dictionary:
		base["music"] = music.duplicate(true)
	return base

static func _active_theme() -> Dictionary:
	_ensure_loaded()
	if _schemes.has(current_scheme):
		return _schemes[current_scheme]
	return _schemes[_scheme_order[0]]

## Returns the 3 ring colors for the active scheme.
static func get_colors() -> Array:
	return _active_theme()["colors"]

## Returns the deep inner radial background tint for the active scheme.
static func get_bg_inner() -> Color:
	return _active_theme()["bg_inner"]

## Returns the deep outer void background color for the active scheme.
static func get_bg_outer() -> Color:
	return _active_theme()["bg_outer"]

## Returns the UI/core accent color for the active scheme.
static func get_accent() -> Color:
	return _active_theme()["accent"]

## Returns the procedural SynthEngine music profile dictionary for the active scheme (or named scheme).
static func get_music_profile(scheme_name: String = "") -> Dictionary:
	_ensure_loaded()
	var key: String = current_scheme if scheme_name.is_empty() else scheme_name
	if _schemes.has(key):
		var m: Variant = _schemes[key].get("music", {})
		if m is Dictionary:
			return m.duplicate(true)
	return {}

## Returns all available scheme keys in deterministic order (built-ins first, then extras alphabetically).
static func get_scheme_names() -> Array:
	_ensure_loaded()
	return _scheme_order.duplicate()
