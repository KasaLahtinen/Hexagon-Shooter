extends Area2D

## Incoming neon projectile with beat-locked base speed, directional orientation,
## procedural Line2D comet trail, and local-UV HDR shader.

const MAX_TRAIL_POINTS: int = 10
const VECTOR_PATHS := {
	"straight": "res://assets/vectors/proj_dart.svg",
	"curve": "res://assets/vectors/proj_crescent.svg",
	"homing": "res://assets/vectors/proj_seeker.svg",
	"powerup": "res://assets/vectors/proj_powerup.svg"
}

@export var projectile_data: ProjectileData

var direction: Vector2 = Vector2.ZERO
var target_face = null
var base_speed: float = 260.0
var gameplay_time_scale: float = 1.0
var lifespan: float = 12.0

var _trail_points: PackedVector2Array = PackedVector2Array()
var _shader_mat: ShaderMaterial

func _ready():
	if has_node("IconSprite") and $IconSprite.material:
		_shader_mat = $IconSprite.material.duplicate()
		$IconSprite.material = _shader_mat
		if has_node("Polygon2D"):
			$Polygon2D.material = _shader_mat
	elif has_node("Polygon2D") and $Polygon2D.material:
		_shader_mat = $Polygon2D.material.duplicate()
		$Polygon2D.material = _shader_mat
	_setup_trail()
	if projectile_data:
		set_color(projectile_data.projectile_color)
		_apply_shape()

func _setup_trail():
	if not has_node("Trail"):
		return
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.15))
	curve.add_point(Vector2(1.0, 1.0))
	$Trail.width_curve = curve

func _process(delta: float):
	var scaled_delta: float = delta * gameplay_time_scale
	lifespan -= scaled_delta
	if lifespan <= 0.0:
		queue_free()
		return

	if projectile_data:
		if projectile_data.movement_pattern == "curve":
			direction = direction.rotated(projectile_data.curve_strength * scaled_delta)
		elif projectile_data.movement_pattern == "homing" and is_instance_valid(target_face) and not target_face.is_queued_for_deletion():
			var target_dir: Vector2 = global_position.direction_to(target_face.global_position)
			direction = direction.lerp(target_dir, projectile_data.homing_strength * scaled_delta).normalized()

		position += direction * base_speed * projectile_data.speed_multiplier * scaled_delta

		if has_node("IconSprite") and $IconSprite.visible:
			if projectile_data.is_powerup:
				$IconSprite.rotation += scaled_delta * 3.2
			elif direction.length_squared() > 0.0001:
				$IconSprite.rotation = direction.angle() + PI * 0.5
		elif has_node("Polygon2D"):
			if projectile_data.is_powerup:
				$Polygon2D.rotation += scaled_delta * 3.2
			elif direction.length_squared() > 0.0001:
				$Polygon2D.rotation = direction.angle() + PI * 0.5

	if _shader_mat:
		_shader_mat.set_shader_parameter("beat_pulse", SynthEngine.get_beat_pulse())

	# Update procedural comet ribbon trail
	if has_node("Trail"):
		_trail_points.append(global_position)
		if _trail_points.size() > MAX_TRAIL_POINTS:
			_trail_points.remove_at(0)
		$Trail.points = _trail_points

func set_direction(new_direction: Vector2):
	direction = new_direction.normalized()
	if direction.length_squared() > 0.0001 and not (projectile_data and projectile_data.is_powerup):
		var rot: float = direction.angle() + PI * 0.5
		if has_node("IconSprite"):
			$IconSprite.rotation = rot
		if has_node("Polygon2D"):
			$Polygon2D.rotation = rot

func _apply_shape():
	if not projectile_data:
		return

	var kind: String = "powerup" if projectile_data.is_powerup else projectile_data.movement_pattern
	var svg_path: String = VECTOR_PATHS.get(kind, VECTOR_PATHS["straight"])
	if has_node("IconSprite") and ResourceLoader.exists(svg_path):
		var tex: Texture2D = load(svg_path)
		if tex:
			$IconSprite.texture = tex
			var target_px: float = 52.0 if projectile_data.is_powerup else 44.0
			var tex_max: float = max(1.0, max(tex.get_size().x, tex.get_size().y))
			var s: float = target_px / tex_max
			$IconSprite.scale = Vector2(s, s)
			$IconSprite.visible = true
			if has_node("Polygon2D"):
				$Polygon2D.visible = false
			if _shader_mat:
				_shader_mat.set_shader_parameter("is_powerup", 1.0 if projectile_data.is_powerup else 0.0)
			return

	if not has_node("Polygon2D"):
		return
	$Polygon2D.visible = true
	if has_node("IconSprite"):
		$IconSprite.visible = false
	var poly: Polygon2D = $Polygon2D
	var pts: PackedVector2Array

	if projectile_data.is_powerup:
		# Glowing 8-point star
		pts = PackedVector2Array()
		for i in range(8):
			var angle: float = float(i) * (TAU / 8.0)
			var r: float = 26.0 if (i % 2 == 0) else 12.0
			pts.append(Vector2(r, 0.0).rotated(angle))
		if _shader_mat:
			_shader_mat.set_shader_parameter("is_powerup", 1.0)
	elif projectile_data.movement_pattern == "curve":
		# Sleek crescent arc
		pts = PackedVector2Array([
			Vector2(0, -24), Vector2(18, -2), Vector2(12, 16),
			Vector2(0, 6), Vector2(-12, 16), Vector2(-18, -2)
		])
	elif projectile_data.movement_pattern == "homing":
		# 4-point seeker
		pts = PackedVector2Array([
			Vector2(0, -24), Vector2(7, -7), Vector2(22, 0), Vector2(7, 7),
			Vector2(0, 20), Vector2(-7, 7), Vector2(-22, 0), Vector2(-7, -7)
		])
	else:
		# Sleek directional dart
		pts = PackedVector2Array([
			Vector2(0, -22), Vector2(14, 6), Vector2(0, 14), Vector2(-14, 6)
		])

	poly.polygon = pts
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(Vector2(clamp(p.x / 52.0 + 0.5, 0.0, 1.0), clamp(p.y / 52.0 + 0.5, 0.0, 1.0)))
	poly.uv = uvs

func set_visual_alpha(a: float):
	modulate.a = a
	if has_node("Trail"):
		$Trail.modulate.a = a
		$Trail.visible = a > 0.02

func set_color(color: Color):
	if projectile_data:
		projectile_data.projectile_color = color
	if has_node("IconSprite"):
		$IconSprite.modulate = color
	if has_node("Polygon2D"):
		$Polygon2D.color = color
	if has_node("Trail"):
		var grad := Gradient.new()
		var tail_c := color
		tail_c.a = 0.0
		var head_c := color
		head_c.a = 0.78
		grad.add_point(0.0, tail_c)
		grad.add_point(1.0, head_c)
		$Trail.gradient = grad
