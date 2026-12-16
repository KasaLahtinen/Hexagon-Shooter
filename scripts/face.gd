extends Area2D

## Individual hexagonal armor facet belonging to one concentric ring.
## Handles color matching, Focus Overdrive 2x/heal bonuses, damage, and neon shader uniforms.

signal projectile_matched(face, is_focus)
signal projectile_mismatched(face, damage)
signal face_destroyed(face)
signal powerup_collected(powerup_type, hit_pos)

@export var face_color: Color = Color.WHITE
@export var max_health: int = 3
@export var face_health: int = 3

var layer_index: int = 0
var sector_index: int = 0
var color_index: int = 0
var is_focus: bool = false

var crack_seed: float = 0.0
var impact_uv: Vector2 = Vector2(0.5, 0.72)
var facet_aspect: float = 3.2
var flash_amount: float = 0.0
var flash_color: Color = Color.WHITE

var _flash_tween: Tween
var _shader_mat: ShaderMaterial
static var _white_uv_tex: ImageTexture
var _uv_center: Vector2 = Vector2.ZERO
var _uv_u_dir: Vector2 = Vector2.RIGHT
var _uv_v_dir: Vector2 = Vector2.DOWN
var _uv_width: float = 80.0
var _uv_depth: float = 25.0

func _ready():
	face_health = max_health
	crack_seed = float(layer_index * 6 + sector_index) * 1.37 + 0.42
	impact_uv = _default_impact_uv()
	if _white_uv_tex == null:
		var img := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_uv_tex = ImageTexture.create_from_image(img)
	$Polygon2D.texture = _white_uv_tex
	if $Polygon2D.material:
		_shader_mat = $Polygon2D.material.duplicate()
		$Polygon2D.material = _shader_mat
	update_visuals()
	area_entered.connect(_on_area_entered)

func set_face_points_polygon(polygon_points: Array):
	var packed = PackedVector2Array(polygon_points)
	$Polygon2D.polygon = packed
	$Polygon2D.uv = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(1.0, 1.0),
		Vector2(1.0, 0.0)
	])
	$CollisionPolygon2D.polygon = packed

	if polygon_points.size() >= 4:
		var p1: Vector2 = polygon_points[0]
		var p2: Vector2 = polygon_points[1]
		var p3: Vector2 = polygon_points[2]
		var p4: Vector2 = polygon_points[3]
		var inner_mid: Vector2 = (p1 + p4) * 0.5
		var outer_mid: Vector2 = (p2 + p3) * 0.5
		var u_vec: Vector2 = (p3 - p2) * 0.5 + (p4 - p1) * 0.5
		var v_vec: Vector2 = outer_mid - inner_mid
		_uv_width = maxf(1.0, u_vec.length())
		_uv_u_dir = u_vec / _uv_width
		_uv_depth = maxf(1.0, v_vec.length())
		_uv_v_dir = v_vec / _uv_depth
		_uv_center = (inner_mid + outer_mid) * 0.5
		facet_aspect = clampf(_uv_width / _uv_depth, 1.5, 6.0)
		if _shader_mat:
			_shader_mat.set_shader_parameter("facet_aspect", facet_aspect)

	# Place bold outward-pointing double Focus chevron crown along the outer edge (p2 -> p3)
	if has_node("FocusMarker") and polygon_points.size() >= 4:
		var p_in_mid: Vector2 = (polygon_points[0] + polygon_points[3]) * 0.5
		var p2: Vector2 = polygon_points[1]
		var p3: Vector2 = polygon_points[2]
		var outer_mid: Vector2 = (p2 + p3) * 0.5
		var outward_dir: Vector2 = (outer_mid - p_in_mid).normalized()
		var left_pt: Vector2 = outer_mid.lerp(p2, 0.62) + outward_dir * 2.0
		var right_pt: Vector2 = outer_mid.lerp(p3, 0.62) + outward_dir * 2.0
		var tip_pt: Vector2 = outer_mid + outward_dir * 16.0
		$FocusMarker.points = PackedVector2Array([left_pt, tip_pt, right_pt])
		if has_node("FocusMarkerInner"):
			var in_left: Vector2 = outer_mid.lerp(p2, 0.42) - outward_dir * 2.5
			var in_right: Vector2 = outer_mid.lerp(p3, 0.42) - outward_dir * 2.5
			var in_tip: Vector2 = outer_mid + outward_dir * 8.0
			$FocusMarkerInner.points = PackedVector2Array([in_left, in_tip, in_right])

func set_color(new_color: Color, new_color_index: int = -1):
	face_color = new_color
	if new_color_index >= 0:
		color_index = new_color_index
	update_visuals()

func set_focus(enabled: bool):
	is_focus = enabled
	if _shader_mat:
		_shader_mat.set_shader_parameter("is_focus", 1.0 if enabled else 0.0)
	if has_node("FocusMarker"):
		$FocusMarker.visible = enabled
	if has_node("FocusMarkerInner"):
		$FocusMarkerInner.visible = enabled

func set_ring_emphasis(emp: float):
	if _shader_mat:
		_shader_mat.set_shader_parameter("ring_emphasis", emp)

func set_beat_pulse(pulse: float):
	if _shader_mat:
		_shader_mat.set_shader_parameter("beat_pulse", pulse)
	if is_focus and has_node("FocusMarker"):
		$FocusMarker.width = 5.5 + pulse * 2.0

func _default_impact_uv() -> Vector2:
	return Vector2(0.32 + fposmod(crack_seed * 0.29, 0.36), 0.72)

## Maps a global impact position into this facet's local UV space (u: a0->a1, v: inner->outer).
func compute_local_impact_uv(global_hit_pos: Vector2) -> Vector2:
	var rel: Vector2 = to_local(global_hit_pos) - _uv_center
	var u: float = clampf(0.5 + rel.dot(_uv_u_dir) / _uv_width, 0.14, 0.86)
	var v: float = clampf(0.5 + rel.dot(_uv_v_dir) / _uv_depth, 0.18, 0.90)
	return Vector2(u, v)

func update_visuals():
	$Polygon2D.color = face_color
	if face_health >= max_health:
		impact_uv = _default_impact_uv()
	if _shader_mat:
		var ratio: float = clamp(float(face_health) / float(max(1, max_health)), 0.0, 1.0)
		_shader_mat.set_shader_parameter("health_ratio", ratio)
		_shader_mat.set_shader_parameter("crack_seed", crack_seed)
		_shader_mat.set_shader_parameter("impact_uv", impact_uv)
		_shader_mat.set_shader_parameter("facet_aspect", facet_aspect)

func flash(flash_c: Color, duration: float = 0.22):
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	flash_color = flash_c
	flash_amount = 1.0
	if _shader_mat:
		_shader_mat.set_shader_parameter("flash_color", flash_c)
		_shader_mat.set_shader_parameter("flash_amount", 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_method(
			func(val: float):
				flash_amount = val
				if is_instance_valid(_shader_mat):
					_shader_mat.set_shader_parameter("flash_amount", val),
			1.0,
			0.0,
			duration
		)

## Heals this face by `amount` up to `max_health`, returning any overflow amount.
func heal(amount: int) -> int:
	if amount <= 0:
		return 0
	var missing: int = max_health - face_health
	var applied: int = min(amount, missing)
	face_health += applied
	update_visuals()
	return amount - applied

func _on_area_entered(area: Area2D):
	if not area.is_in_group("projectiles"):
		return
	if area.get_meta("consumed", false):
		return
	area.set_meta("consumed", true)

	var pdata: ProjectileData = area.projectile_data
	if pdata and pdata.is_powerup:
		var hit_pos: Vector2 = area.global_position
		area.queue_free()
		flash(Color.GOLD, 0.25)
		SynthEngine.play_powerup_sfx()
		powerup_collected.emit(pdata.powerup_type, hit_pos)
		return

	var proj_color: Color = pdata.projectile_color if pdata else Color.WHITE
	if face_color.is_equal_approx(proj_color):
		var heal_amount: int = 2 if is_focus else 1
		var overflow: int = heal(heal_amount)
		if overflow > 0:
			var p: Node = get_parent()
			while p and not p.has_method("heal_most_damaged"):
				p = p.get_parent()
			if p:
				p.heal_most_damaged(overflow, self)
		flash(Color.WHITE if not is_focus else Color(1.0, 0.95, 0.55), 0.20)
		SynthEngine.play_match_sfx(is_focus)
		area.queue_free()
		projectile_matched.emit(self, is_focus)
	else:
		var dmg: int = pdata.damage if pdata else 1
		impact_uv = compute_local_impact_uv(area.global_position)
		face_health -= dmg
		update_visuals()
		area.queue_free()
		projectile_mismatched.emit(self, dmg)
		if face_health <= 0:
			SynthEngine.play_face_break_sfx()
			face_destroyed.emit(self)
		else:
			flash(Color(1.0, 0.15, 0.2), 0.25)
			SynthEngine.play_damage_sfx()

func get_color() -> Color:
	return face_color
