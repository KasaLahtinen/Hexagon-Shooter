extends Area2D

@export var projectile_data: ProjectileData

var direction = Vector2.ZERO

func _process(delta):
	position += direction * projectile_data.speed_multiplier * 200 * delta #Use the speed multiplier

func set_direction(new_direction):
	direction = new_direction

func set_color(color):
	projectile_data.projectile_color = color
	if has_node("Sprite"):
		$Sprite.modulate = color
	elif has_node("Polygon2D"):
		$Polygon2D.color = color
