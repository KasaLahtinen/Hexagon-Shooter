extends Node2D

## Procedural beat-reactive neon arena backdrop.
## Draws deep vignette atmosphere, 6 sector spawn-lane rails with edge telegraphs,
## concentric pulsing hexagonal radar rings, expanding shockwaves, tap ripples,
## and optional warm-up highlight cues.

const NUM_SECTORS: int = 6

var _bg_textures: Dictionary = {}
var _gameplay_active: bool = false
var _bg_brightness: float = 0.78

var _lane_flashes: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _lane_colors: Array[Color] = [
	Color.WHITE, Color.WHITE, Color.WHITE,
	Color.WHITE, Color.WHITE, Color.WHITE
]
var _shockwaves: Array[Dictionary] = []   # {radius, max_radius, alpha, color, speed}
var _tap_ripples: Array[Dictionary] = []  # {pos, radius, max_radius, alpha, color}
var _motes: Array[Dictionary] = []        # {pos, vel, size, alpha}
var _time: float = 0.0

var _tutorial_highlight: String = "" # "", "center", "sides"
var _tutorial_center_radius: float = 180.0
var _dimension_flash: float = 0.0
var _dimension_flash_color: Color = Color.CYAN

var profiling_enabled: bool = false
var prof_last_draw_usec: int = 0

var _vignette_tex: GradientTexture2D
var _glow_tex: GradientTexture2D
var _unit_hex: PackedVector2Array = PackedVector2Array()
var _hex_scratch: PackedVector2Array = PackedVector2Array()
var _sector_dirs: Array[Vector2] = []

func _ready():
	z_index = -10
	for scheme_name in ["cyberpunk", "synthwave", "pastel"]:
		var path := "res://assets/textures/bg_%s.png" % scheme_name
		if ResourceLoader.exists(path):
			_bg_textures[scheme_name] = load(path)
	for i in range(28):
		_motes.append({
			"pos": Vector2(randf_range(-500.0, 500.0), randf_range(-800.0, 800.0)),
			"vel": Vector2(randf_range(-12.0, 12.0), randf_range(-24.0, -6.0)),
			"size": randf_range(1.5, 3.5),
			"alpha": randf_range(0.08, 0.28)
		})

	_vignette_tex = _make_radial_tex(Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.0))
	_glow_tex = _make_radial_tex(Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.0))

	_unit_hex.resize(7)
	_hex_scratch.resize(7)
	for i in range(7):
		var angle: float = deg_to_rad(float(i % 6) * 60.0)
		_unit_hex[i] = Vector2(cos(angle), sin(angle))

	for i in range(NUM_SECTORS):
		var angle: float = deg_to_rad(float(i) * 60.0 + 30.0)
		_sector_dirs.append(Vector2.RIGHT.rotated(angle))

func _make_radial_tex(center_c: Color, edge_c: Color) -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.add_point(0.0, center_c)
	g.add_point(1.0, edge_c)
	tex.gradient = g
	return tex

func flash_lane(sector: int, color: Color):
	var idx: int = posmod(sector, NUM_SECTORS)
	_lane_flashes[idx] = 1.0
	_lane_colors[idx] = color

func trigger_shockwave(color: Color, max_radius: float = 420.0):
	_shockwaves.append({
		"radius": 65.0,
		"max_radius": max_radius,
		"alpha": 0.75,
		"color": color,
		"speed": max_radius * 1.8
	})

func trigger_tap_ripple(local_pos: Vector2, color: Color):
	_tap_ripples.append({
		"pos": local_pos,
		"radius": 12.0,
		"max_radius": 90.0,
		"alpha": 0.85,
		"color": color
	})

func set_tutorial_highlight(mode: String, center_radius: float = 180.0):
	_tutorial_highlight = mode
	_tutorial_center_radius = center_radius

func set_gameplay_active(active: bool):
	_gameplay_active = active

func trigger_dimension_flash(color: Color):
	_dimension_flash = 1.0
	_dimension_flash_color = color
	trigger_shockwave(color, 560.0)
	trigger_shockwave(color.lightened(0.3), 380.0)

func _process(delta: float):
	_time += delta
	if _dimension_flash > 0.0:
		_dimension_flash = max(0.0, _dimension_flash - delta * 2.0)
	var target_bright: float = 0.38 if _gameplay_active else 0.78
	_bg_brightness = lerp(_bg_brightness, target_bright, min(1.0, delta * 3.5))
	for i in range(NUM_SECTORS):
		if _lane_flashes[i] > 0.0:
			_lane_flashes[i] = max(0.0, _lane_flashes[i] - delta * 2.2)

	for i in range(_shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = _shockwaves[i]
		sw["radius"] += sw["speed"] * delta
		sw["alpha"] = clamp(1.0 - (sw["radius"] / sw["max_radius"]), 0.0, 1.0) * 0.75
		if sw["radius"] >= sw["max_radius"]:
			_shockwaves.remove_at(i)

	for i in range(_tap_ripples.size() - 1, -1, -1):
		var rp: Dictionary = _tap_ripples[i]
		rp["radius"] += delta * 260.0
		rp["alpha"] = clamp(1.0 - (rp["radius"] / rp["max_radius"]), 0.0, 1.0) * 0.85
		if rp["radius"] >= rp["max_radius"]:
			_tap_ripples.remove_at(i)

	for m in _motes:
		m["pos"] += m["vel"] * delta
		if m["pos"].y < -820.0:
			m["pos"].y = 820.0
			m["pos"].x = randf_range(-500.0, 500.0)

	queue_redraw()

func _draw():
	var prof_t0: int = Time.get_ticks_usec() if profiling_enabled else 0
	var vp: Vector2 = get_viewport_rect().size
	var bg_outer: Color = Palette.get_bg_outer()
	var bg_inner: Color = Palette.get_bg_inner()
	var accent: Color = Palette.get_accent()
	var pulse: float = SynthEngine.get_beat_pulse()

	# 1. Deep void base + Hi-Res theme backdrop (aspect cover, atmospheric contrast) + center vignette
	draw_rect(Rect2(-vp, vp * 2.0), bg_outer, true)
	var bg_tex: Texture2D = _bg_textures.get(Palette.current_scheme, null)
	if bg_tex:
		var tex_sz: Vector2 = bg_tex.get_size()
		var scale_f: float = max(vp.x / max(1.0, tex_sz.x), vp.y / max(1.0, tex_sz.y))
		var draw_sz: Vector2 = tex_sz * scale_f
		var draw_rect_area := Rect2(-draw_sz * 0.5, draw_sz)
		var tint := Color(_bg_brightness, _bg_brightness, _bg_brightness, 1.0)
		draw_texture_rect(bg_tex, draw_rect_area, false, tint)
		# Soft radial dark center vignette so neon rings and projectiles always pop
		var vig_r: float = min(vp.x, vp.y) * 0.45
		var vig_c: Color = bg_outer
		vig_c.a = 0.55 if _gameplay_active else 0.34
		draw_texture_rect(_vignette_tex, Rect2(-vig_r, -vig_r, vig_r * 2.0, vig_r * 2.0), false, vig_c)

	var max_bg_r: float = max(vp.x, vp.y) * 0.55
	var glow_c: Color = bg_inner
	glow_c.a = 0.22 + pulse * 0.14
	draw_texture_rect(_glow_tex, Rect2(-max_bg_r, -max_bg_r, max_bg_r * 2.0, max_bg_r * 2.0), false, glow_c)

	# 2. Ambient drifting motes
	for m in _motes:
		var mc: Color = accent
		mc.a = m["alpha"] * (0.7 + pulse * 0.5)
		draw_circle(m["pos"], m["size"], mc)

	# 3. 6 Sector lane rails (30 deg + i * 60 deg) + edge spawn telegraphs
	var rail_len: float = max(vp.x, vp.y) * 0.85
	var half_w: float = max(200.0, vp.x * 0.5)
	var half_h: float = max(200.0, vp.y * 0.5)
	for i in range(NUM_SECTORS):
		var dir: Vector2 = _sector_dirs[i]
		var base_c: Color = accent
		base_c.a = 0.07 + pulse * 0.04
		var flash_amt: float = _lane_flashes[i]
		if flash_amt > 0.01:
			var fc: Color = _lane_colors[i]
			fc.a = flash_amt * 0.60
			draw_line(dir * 75.0, dir * rail_len, fc, 2.5 + flash_amt * 3.0, true)

			# Inward-pointing telegraph chevron near viewport edge
			var tx: float = half_w / abs(dir.x) if abs(dir.x) > 0.0001 else INF
			var ty: float = half_h / abs(dir.y) if abs(dir.y) > 0.0001 else INF
			var edge_dist: float = min(tx, ty) - 24.0
			var tip: Vector2 = dir * (edge_dist - 18.0)
			var perp: Vector2 = dir.orthogonal()
			var wing_l: Vector2 = dir * edge_dist + perp * 14.0
			var wing_r: Vector2 = dir * edge_dist - perp * 14.0
			var chev_c: Color = _lane_colors[i] * 1.35
			chev_c.a = flash_amt * 0.95
			draw_polyline(PackedVector2Array([wing_l, tip, wing_r]), chev_c, 3.5, true)
		else:
			draw_line(dir * 75.0, dir * rail_len, base_c, 1.2, true)

	# 4. Concentric hexagonal radar rings pulsing to the beat
	var radar_radii: Array[float] = [210.0, 320.0, 440.0]
	for idx in range(radar_radii.size()):
		var r: float = radar_radii[idx] + pulse * (10.0 + float(idx) * 4.0)
		var rc: Color = accent
		rc.a = (0.09 - float(idx) * 0.02) + pulse * 0.08
		_draw_hex_outline(r, rc, 1.5)

	# 5. Expanding shockwave rings
	for sw in _shockwaves:
		var sc: Color = sw["color"]
		sc.a = sw["alpha"]
		_draw_hex_outline(sw["radius"], sc, 3.0)

	# 5b. 2D <-> 3D Dimension shift bloom flash
	if _dimension_flash > 0.01:
		var dc: Color = _dimension_flash_color
		dc.a = _dimension_flash * 0.28
		draw_circle(Vector2.ZERO, 260.0 * (1.0 - _dimension_flash * 0.3), dc)

	# 6. Pointer tap ripples
	for rp in _tap_ripples:
		var rc: Color = rp["color"]
		rc.a = rp["alpha"]
		draw_arc(rp["pos"], rp["radius"], 0.0, TAU, 28, rc, 2.5, true)

	# 7. Warm-up tutorial highlights
	if _tutorial_highlight == "center":
		var ring_alpha: float = 0.45 + 0.35 * sin(_time * 6.0)
		var hc: Color = accent * 1.35
		hc.a = ring_alpha
		draw_arc(Vector2.ZERO, _tutorial_center_radius, 0.0, TAU, 48, hc, 2.8, true)
	elif _tutorial_highlight == "sides":
		var side_alpha: float = 0.45 + 0.35 * sin(_time * 6.0)
		var sc: Color = Color(1.0, 0.92, 0.45, side_alpha)
		var edge_x: float = half_w * 0.72
		# Left arrow (<)
		draw_polyline(PackedVector2Array([
			Vector2(-edge_x + 18.0, -24.0),
			Vector2(-edge_x - 10.0, 0.0),
			Vector2(-edge_x + 18.0, 24.0)
		]), sc, 4.0, true)
		# Right arrow (>)
		draw_polyline(PackedVector2Array([
			Vector2(edge_x - 18.0, -24.0),
			Vector2(edge_x + 10.0, 0.0),
			Vector2(edge_x - 18.0, 24.0)
		]), sc, 4.0, true)

	if profiling_enabled:
		prof_last_draw_usec = Time.get_ticks_usec() - prof_t0

func _draw_hex_outline(radius: float, color: Color, width: float):
	for i in range(7):
		_hex_scratch[i] = _unit_hex[i] * radius
	draw_polyline(_hex_scratch, color, width, true)
