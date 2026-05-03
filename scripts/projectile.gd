extends Area2D

@export var projectile_data: ProjectileData

var direction = Vector2.ZERO
var target_face: Node2D = null # For homing
var lifespan: float = 12.0 # Destroy after 12 seconds to prevent memory leaks

func _process(delta):
	lifespan -= delta
	if lifespan <= 0:
		queue_free()
		return
		
	if projectile_data:
		if projectile_data.movement_pattern == "curve":
			direction = direction.rotated(projectile_data.curve_strength * delta)
		elif projectile_data.movement_pattern == "homing" and is_instance_valid(target_face):
			var target_dir = global_position.direction_to(target_face.global_position)
			direction = direction.lerp(target_dir, projectile_data.homing_strength * delta).normalized()
			
		position += direction * projectile_data.speed_multiplier * 200 * delta

func set_direction(new_direction):
	direction = new_direction

func _ready():
	if projectile_data:
		set_color(projectile_data.projectile_color)
		_apply_shape()

func _apply_shape():
	if not has_node("Polygon2D"): return
	var poly = $Polygon2D
	
	if projectile_data.is_powerup:
		poly.polygon = PackedVector2Array([Vector2(0, -30), Vector2(30, 0), Vector2(0, 30), Vector2(-30, 0)])
	elif projectile_data.movement_pattern == "curve":
		poly.polygon = PackedVector2Array([Vector2(-15, -15), Vector2(0, -25), Vector2(15, -15), Vector2(25, 0), Vector2(15, 15), Vector2(0, 25), Vector2(-15, 15), Vector2(-5, 0)])
	elif projectile_data.movement_pattern == "homing":
		poly.polygon = PackedVector2Array([Vector2(0, -25), Vector2(5, -5), Vector2(25, -5), Vector2(10, 5), Vector2(15, 25), Vector2(0, 10), Vector2(-15, 25), Vector2(-10, 5), Vector2(-25, -5), Vector2(-5, -5)])
	else:
		poly.polygon = PackedVector2Array([Vector2(0, -20), Vector2(20, 0), Vector2(0, 20), Vector2(-20, 0)])

func set_color(color):
	projectile_data.projectile_color = color
	if has_node("Sprite"):
		$Sprite.modulate = color
	elif has_node("Polygon2D"):
		$Polygon2D.color = color
		
	if has_node("Trail"):
		$Trail.modulate = color
