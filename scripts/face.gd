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

var _flash_tween: Tween
var _shader_mat: ShaderMaterial

func _ready():
	face_health = max_health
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

	# Place FocusMarker chevron along the outer edge (p2 -> p3)
	if has_node("FocusMarker") and polygon_points.size() >= 4:
		var p_in_mid: Vector2 = (polygon_points[0] + polygon_points[3]) * 0.5
		var p2: Vector2 = polygon_points[1]
		var p3: Vector2 = polygon_points[2]
		var outer_mid: Vector2 = (p2 + p3) * 0.5
		var inward_dir: Vector2 = (p_in_mid - outer_mid).normalized()
		var left_pt: Vector2 = outer_mid.lerp(p2, 0.45) + inward_dir * 3.0
		var right_pt: Vector2 = outer_mid.lerp(p3, 0.45) + inward_dir * 3.0
		var tip_pt: Vector2 = outer_mid - inward_dir * 4.5
		$FocusMarker.points = PackedVector2Array([left_pt, tip_pt, right_pt])

func set_color(new_color: Color, new_color_index: int = -1):
	face_color = new_color
	if new_color_index >= 0:
		color_index = new_color_index
	update_visuals()

func _process(_delta: float):
	if is_focus and has_node("FocusBadge"):
		$FocusBadge.rotation = -global_rotation

func set_focus(enabled: bool):
	is_focus = enabled
	if _shader_mat:
		_shader_mat.set_shader_parameter("is_focus", 1.0 if enabled else 0.0)
	if has_node("FocusMarker"):
		$FocusMarker.visible = enabled
	if has_node("FocusBadge"):
		$FocusBadge.visible = enabled
		$FocusBadge.rotation = -global_rotation

func set_ring_emphasis(emp: float):
	if _shader_mat:
		_shader_mat.set_shader_parameter("ring_emphasis", emp)

func set_beat_pulse(pulse: float):
	if _shader_mat:
		_shader_mat.set_shader_parameter("beat_pulse", pulse)

func update_visuals():
	$Polygon2D.color = face_color
	if _shader_mat:
		var ratio: float = clamp(float(face_health) / float(max(1, max_health)), 0.0, 1.0)
		_shader_mat.set_shader_parameter("health_ratio", ratio)

func flash(flash_c: Color, duration: float = 0.22):
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	if _shader_mat:
		_shader_mat.set_shader_parameter("flash_color", flash_c)
		_shader_mat.set_shader_parameter("flash_amount", 1.0)
		_flash_tween = create_tween()
		_flash_tween.tween_method(
			func(val: float):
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
