class_name Palette
extends RefCounted

## Global color theme configuration for Hexagon Shooter.
## Each scheme provides 3 distinct high-contrast neon ring colors,
## deep atmospheric background inner/outer tints, and a UI/core accent color.

const SCHEMES = {
	"cyberpunk": {
		"colors": [
			Color("ff2a6d"), # Neon Crimson
			Color("05d9e8"), # Electric Cyan
			Color("00ff9f")  # Hyper Emerald
		],
		"bg_inner": Color("110d24"),
		"bg_outer": Color("05040c"),
		"accent": Color("05d9e8")
	},
	"synthwave": {
		"colors": [
			Color("ff007f"), # Hot Magenta
			Color("00f0ff"), # Laser Cyan
			Color("ffe600")  # Arcade Gold
		],
		"bg_inner": Color("1e082b"),
		"bg_outer": Color("07020e"),
		"accent": Color("ff007f")
	},
	"pastel": {
		"colors": [
			Color("ff7eb9"), # Bright Pastel Pink
			Color("7afcff"), # Bright Ice Blue
			Color("feff9c")  # Luminous Lemon
		],
		"bg_inner": Color("141728"),
		"bg_outer": Color("070810"),
		"accent": Color("7afcff")
	}
}

static var current_scheme: String = "cyberpunk"

## Returns the 3 ring colors for the active scheme.
static func get_colors() -> Array:
	return SCHEMES[current_scheme]["colors"]

## Returns the deep inner radial background tint for the active scheme.
static func get_bg_inner() -> Color:
	return SCHEMES[current_scheme]["bg_inner"]

## Returns the deep outer void background color for the active scheme.
static func get_bg_outer() -> Color:
	return SCHEMES[current_scheme]["bg_outer"]

## Returns the UI/core accent color for the active scheme.
static func get_accent() -> Color:
	return SCHEMES[current_scheme]["accent"]

## Returns all available scheme keys.
static func get_scheme_names() -> Array:
	return SCHEMES.keys()
