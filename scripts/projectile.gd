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

@onready var _icon_sprite: Sprite2D = get_node_or_null("IconSprite")
@onready var _poly: Polygon2D = get_node_or_null("Polygon2D")
@onready var _trail: Line2D = get_node_or_null("Trail")

static var _shared_trail_curve: Curve
static var _shared_vector_textures: Dictionary = {}
static var _shared_trail_gradients: Dictionary = {}
static var _shared_materials: Dictionary = {}
static var _last_pulse_frame: int = -1

func _ready():
	var is_pwr: bool = projectile_data != null and projectile_data.is_powerup
	var base_mat: Material = _icon_sprite.material if (_icon_sprite and _icon_sprite.material) else (_poly.material if (_poly and _poly.material) else null)
	if base_mat is ShaderMaterial:
		if not _shared_materials.has(is_pwr):
			var sm: ShaderMaterial = base_mat.duplicate()
			sm.set_shader_parameter("is_powerup", 1.0 if is_pwr else 0.0)
			_shared_materials[is_pwr] = sm
		_shader_mat = _shared_materials[is_pwr]
		if _icon_sprite:
			_icon_sprite.material = _shader_mat
		if _poly:
			_poly.material = _shader_mat
	_setup_trail()
	if projectile_data:
		set_color(projectile_data.projectile_color)
		_apply_shape()

func _setup_trail():
	if not _trail:
		return
	if _shared_trail_curve == null:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.15))
		curve.add_point(Vector2(1.0, 1.0))
		_shared_trail_curve = curve
	_trail.width_curve = _shared_trail_curve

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

		if _icon_sprite and _icon_sprite.visible:
			if projectile_data.is_powerup:
				_icon_sprite.rotation += scaled_delta * 3.2
			elif direction.length_squared() > 0.0001:
				_icon_sprite.rotation = direction.angle() + PI * 0.5
		elif _poly:
			if projectile_data.is_powerup:
				_poly.rotation += scaled_delta * 3.2
			elif direction.length_squared() > 0.0001:
				_poly.rotation = direction.angle() + PI * 0.5

	var frame_id: int = Engine.get_process_frames()
	if frame_id != _last_pulse_frame:
		_last_pulse_frame = frame_id
		var bp: float = SynthEngine.get_beat_pulse()
		for sm in _shared_materials.values():
			if is_instance_valid(sm):
				sm.set_shader_parameter("beat_pulse", bp)

	# Update procedural comet ribbon trail
	if _trail:
		_trail_points.append(global_position)
		if _trail_points.size() > MAX_TRAIL_POINTS:
			_trail_points.remove_at(0)
		_trail.points = _trail_points

func set_direction(new_direction: Vector2):
	direction = new_direction.normalized()
	if direction.length_squared() > 0.0001 and not (projectile_data and projectile_data.is_powerup):
		var rot: float = direction.angle() + PI * 0.5
		if _icon_sprite:
			_icon_sprite.rotation = rot
		if _poly:
			_poly.rotation = rot

func _apply_shape():
	if not projectile_data:
		return

	var is_pwr: bool = projectile_data.is_powerup
	var kind: String = "powerup" if is_pwr else projectile_data.movement_pattern
	var svg_path: String = VECTOR_PATHS.get(kind, VECTOR_PATHS["straight"])
	if _icon_sprite and ResourceLoader.exists(svg_path):
		var tex: Texture2D = _shared_vector_textures.get(svg_path, null)
		if tex == null:
			tex = load(svg_path)
			if tex:
				_shared_vector_textures[svg_path] = tex
		if tex:
			_icon_sprite.texture = tex
			var target_px: float = 52.0 if is_pwr else 44.0
			var tex_max: float = max(1.0, max(tex.get_size().x, tex.get_size().y))
			var s: float = target_px / tex_max
			_icon_sprite.scale = Vector2(s, s)
			_icon_sprite.visible = true
			if _poly:
				_poly.visible = false
			if _shared_materials.has(is_pwr):
				_shader_mat = _shared_materials[is_pwr]
				_icon_sprite.material = _shader_mat
			return

	if not _poly:
		return
	_poly.visible = true
	if _icon_sprite:
		_icon_sprite.visible = false
	var poly: Polygon2D = _poly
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
	if _trail:
		_trail.modulate.a = a
		_trail.visible = a > 0.02

func set_color(color: Color):
	if projectile_data:
		projectile_data.projectile_color = color
	if _icon_sprite:
		_icon_sprite.modulate = color
	if _poly:
		_poly.color = color
	if _trail:
		var key: int = color.to_rgba32()
		var grad: Gradient = _shared_trail_gradients.get(key, null)
		if grad == null:
			grad = Gradient.new()
			var tail_c := color
			tail_c.a = 0.0
			var head_c := color
			head_c.a = 0.78
			grad.add_point(0.0, tail_c)
			grad.add_point(1.0, head_c)
			_shared_trail_gradients[key] = grad
		_trail.gradient = grad
