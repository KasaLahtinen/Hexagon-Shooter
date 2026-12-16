extends Node2D

## Procedural beat-reactive neon arena backdrop.
## Draws deep vignette atmosphere, 6 sector spawn-lane rails with edge telegraphs,
## concentric pulsing hexagonal radar rings, expanding shockwaves, tap ripples,
## and optional warm-up highlight cues.

const NUM_SECTORS: int = 6
const SCORE_TIER_THRESHOLDS: Array[int] = [500, 1500, 3500, 7500]

var _bg_textures: Dictionary = {}
var _gameplay_active: bool = false
var _bg_brightness: float = 0.78

var _score: int = 0
var _score_tier: int = 0
var _border_energy: float = 0.0
var _border_surge: float = 0.0
var _border_chase_phase: float = 0.0
var _border_outer_pts: PackedVector2Array = PackedVector2Array()
var _border_inner_pts: PackedVector2Array = PackedVector2Array()
var _border_corner_scratch: PackedVector2Array = PackedVector2Array()
var _border_pulse_scratch: PackedVector2Array = PackedVector2Array()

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

	_border_outer_pts.resize(9)
	_border_inner_pts.resize(9)
	_border_corner_scratch.resize(3)
	_border_pulse_scratch.resize(6)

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

## Maps a cumulative run score to its arena border intensity tier (0..4).
func compute_score_tier(score_val: int) -> int:
	var tier: int = 0
	for threshold in SCORE_TIER_THRESHOLDS:
		if score_val >= threshold:
			tier += 1
		else:
			break
	return tier

## Updates the score-driven arena border tier, triggering a surge on milestone crossings.
func set_score(score_val: int) -> void:
	var clamped_score: int = max(0, score_val)
	var new_tier: int = compute_score_tier(clamped_score)
	_score = clamped_score
	if new_tier > _score_tier:
		_score_tier = new_tier
		_border_surge = 1.0
		trigger_shockwave(_get_border_color(_score_tier, 0.0), 540.0)
	elif clamped_score == 0:
		_score_tier = 0
		_border_energy = 0.0
		_border_surge = 0.0
	else:
		_score_tier = new_tier

## Returns the active score-driven arena border tier (0..4).
func get_score_tier() -> int:
	return _score_tier

## Returns the remaining milestone level-up border surge intensity (0.0..1.0).
func get_border_surge() -> float:
	return _border_surge

func trigger_dimension_flash(color: Color):
	_dimension_flash = 1.0
	_dimension_flash_color = color
	trigger_shockwave(color, 560.0)
	trigger_shockwave(color.lightened(0.3), 380.0)

func _process(delta: float):
	_time += delta
	if _dimension_flash > 0.0:
		_dimension_flash = max(0.0, _dimension_flash - delta * 2.0)
	if _border_surge > 0.0:
		_border_surge = max(0.0, _border_surge - delta * 1.45)
	var target_border_energy: float = (float(_score_tier) / 4.0) if (_gameplay_active and _score_tier > 0) else 0.0
	_border_energy = lerp(_border_energy, target_border_energy, min(1.0, delta * 3.0))
	if _score_tier >= 2 and _border_energy > 0.01:
		var chase_speed: float = 0.14 + float(_score_tier - 2) * 0.07
		_border_chase_phase = fposmod(_border_chase_phase + delta * chase_speed, 1.0)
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

	if _border_energy > 0.005 or _border_surge > 0.005:
		_draw_score_border(vp, accent, pulse)

	if profiling_enabled:
		prof_last_draw_usec = Time.get_ticks_usec() - prof_t0

func _get_border_color(tier: int, phase_offset: float) -> Color:
	var accent: Color = Palette.get_accent()
	if tier <= 2:
		return accent
	if tier == 3:
		var colors: Array[Color] = Palette.get_colors()
		var secondary: Color = colors[0] if not colors.is_empty() else accent
		var blend: float = 0.35 + 0.25 * sin(_time * 2.5 + phase_offset * TAU)
		return accent.lerp(secondary, blend)
	# Tier 4 Overdrive (7,500+): gold + smooth prismatic shimmer
	var gold := Color(1.0, 0.88, 0.35, 1.0)
	var prism := Color.from_hsv(fposmod(_time * 0.16 + phase_offset, 1.0), 0.72, 1.0, 1.0)
	return gold.lerp(prism, 0.42)

func _fill_chamfer_rect(pts: PackedVector2Array, half_w: float, half_h: float, chamfer: float) -> void:
	var c: float = min(chamfer, min(half_w, half_h) * 0.45)
	pts[0] = Vector2(-half_w + c, -half_h)
	pts[1] = Vector2(half_w - c, -half_h)
	pts[2] = Vector2(half_w, -half_h + c)
	pts[3] = Vector2(half_w, half_h - c)
	pts[4] = Vector2(half_w - c, half_h)
	pts[5] = Vector2(-half_w + c, half_h)
	pts[6] = Vector2(-half_w, half_h - c)
	pts[7] = Vector2(-half_w, -half_h + c)
	pts[8] = pts[0]

func _sample_closed_loop(pts: PackedVector2Array, t: float) -> Vector2:
	var seg_count: int = pts.size() - 1
	var total_len: float = 0.0
	for i in range(seg_count):
		total_len += pts[i].distance_to(pts[i + 1])
	var target: float = fposmod(t, 1.0) * total_len
	var accum: float = 0.0
	for i in range(seg_count):
		var seg_len: float = pts[i].distance_to(pts[i + 1])
		if accum + seg_len >= target or i == seg_count - 1:
			var local_t: float = (target - accum) / max(0.0001, seg_len)
			return pts[i].lerp(pts[i + 1], clamp(local_t, 0.0, 1.0))
		accum += seg_len
	return pts[0]

func _draw_score_border(vp: Vector2, accent: Color, pulse: float) -> void:
	var min_dim: float = min(vp.x, vp.y)
	var inset: float = max(12.0, min_dim * 0.022)
	var chamfer: float = min_dim * 0.068
	var outer_hw: float = max(120.0, vp.x * 0.5 - inset)
	var outer_hh: float = max(120.0, vp.y * 0.5 - inset)
	_fill_chamfer_rect(_border_outer_pts, outer_hw, outer_hh, chamfer)

	var intensity: float = clamp(_border_energy + _border_surge * 0.65, 0.0, 1.25)
	var base_c: Color = _get_border_color(max(1, _score_tier), 0.0)
	if base_c == Color.BLACK:
		base_c = accent

	# Soft outer neon glow + crisp core perimeter rail
	var glow_c: Color = base_c
	glow_c.a = clamp((0.10 + 0.14 * intensity + pulse * 0.08 + _border_surge * 0.25), 0.0, 0.65)
	draw_polyline(_border_outer_pts, glow_c, 9.0 + pulse * 4.0 + _border_surge * 8.0, true)

	var core_c: Color = base_c.lightened(0.18 + _border_surge * 0.35)
	core_c.a = clamp(0.32 + 0.42 * intensity + pulse * 0.18 + _border_surge * 0.3, 0.0, 0.95)
	draw_polyline(_border_outer_pts, core_c, 2.2 + pulse * 1.1 + _border_surge * 2.0, true)

	# 4 chamfered corner brackets (plus beat-lit inner corner ticks at Tier 3+)
	var b_inset: float = inset + 7.0
	var b_hw: float = max(110.0, vp.x * 0.5 - b_inset)
	var b_hh: float = max(110.0, vp.y * 0.5 - b_inset)
	var b_c: float = chamfer * 0.85
	var b_arm: float = min_dim * 0.045
	var bracket_c: Color = base_c.lightened(0.3)
	bracket_c.a = clamp(0.45 + 0.35 * intensity + pulse * 0.20, 0.0, 0.95)
	var signs: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for s in signs:
		_border_corner_scratch[0] = Vector2(s.x * (b_hw - b_c - b_arm), s.y * b_hh)
		_border_corner_scratch[1] = Vector2(s.x * (b_hw - b_c), s.y * b_hh)
		_border_corner_scratch[2] = Vector2(s.x * b_hw, s.y * (b_hh - b_c))
		draw_polyline(_border_corner_scratch, bracket_c, 2.8 + pulse * 1.0, true)
		if _score_tier >= 3:
			var tick_c: Color = _get_border_color(_score_tier, 0.25).lightened(0.35)
			tick_c.a = clamp(0.30 + pulse * 0.55 + _border_surge * 0.25, 0.0, 0.95)
			var p0 := Vector2(s.x * (b_hw - b_c * 0.55), s.y * (b_hh - b_c * 0.55))
			var p1 := Vector2(s.x * (b_hw - b_c * 0.55 - 12.0), s.y * (b_hh - b_c * 0.55 - 12.0))
			draw_line(p0, p1, tick_c, 2.4, true)

	# Tier 2+: Secondary inner rail + traveling neon energy pulses
	if _score_tier >= 2:
		var inner_offset: float = 11.0
		_fill_chamfer_rect(_border_inner_pts, max(100.0, outer_hw - inner_offset), max(100.0, outer_hh - inner_offset), max(10.0, chamfer - inner_offset * 0.5))
		var inner_c: Color = base_c
		inner_c.a = clamp(0.14 + 0.20 * intensity + pulse * 0.10, 0.0, 0.55)
		draw_polyline(_border_inner_pts, inner_c, 1.3, true)

		var pulse_count: int = 2 if _score_tier == 2 else (4 if _score_tier == 3 else 6)
		var seg_span: float = 0.042 + float(_score_tier - 2) * 0.008
		var sample_count: int = _border_pulse_scratch.size()
		for p_idx in range(pulse_count):
			var phase_off: float = float(p_idx) / float(pulse_count)
			var head_t: float = fposmod(_border_chase_phase + phase_off, 1.0)
			for s_idx in range(sample_count):
				var frac: float = float(s_idx) / float(sample_count - 1)
				_border_pulse_scratch[s_idx] = _sample_closed_loop(_border_outer_pts, head_t - frac * seg_span)
			var pc: Color = _get_border_color(_score_tier, phase_off).lightened(0.35)
			pc.a = clamp(0.55 + pulse * 0.35, 0.0, 0.95)
			draw_polyline(_border_pulse_scratch, pc, 4.4 + pulse * 1.8, true)
			var white_core := Color(1.0, 1.0, 1.0, clamp(0.45 + pulse * 0.4, 0.0, 0.9))
			draw_polyline(_border_pulse_scratch, white_core, 1.6, true)

func _draw_hex_outline(radius: float, color: Color, width: float):
	for i in range(7):
		_hex_scratch[i] = _unit_hex[i] * radius
	draw_polyline(_hex_scratch, color, width, true)
