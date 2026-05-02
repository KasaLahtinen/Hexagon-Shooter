class_name Palette
extends RefCounted

const SCHEMES = {
	"cyberpunk": [
		Color("f43f5e"), # Rose
		Color("3b82f6"), # Blue
		Color("10b981")  # Emerald
	],
	"synthwave": [
		Color("00f0ff"), # Cyan
		Color("ff003c"), # Neon Pink
		Color("fae600")  # Neon Yellow
	],
	"pastel": [
		Color("ffb3ba"), # Pastel Pink
		Color("baffc9"), # Pastel Green
		Color("bae1ff")  # Pastel Blue
	]
}

static var current_scheme = "cyberpunk"

static func get_colors() -> Array:
	return SCHEMES[current_scheme]
