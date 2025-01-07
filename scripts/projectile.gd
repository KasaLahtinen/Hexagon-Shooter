extends Area2D

@export var projectile_data: ProjectileData

var direction = Vector2.ZERO

#func _ready():
#	if has_node("Sprite"):
#		pass
#		$Sprite.modulate = projectile_data.projectile_color
#	elif has_node("Polygon2D"):
#		$Polygon2D.color = projectile_data.projectile_color

func _process(delta):
	position += direction * projectile_data.speed_multiplier * 200 * delta #Use the speed multiplier

func set_direction(new_direction):
	direction = new_direction


#@export var speed = 200.0
#var direction = Vector2.ZERO
#var projectile_color = Color.WHITE

#func _ready():
#	if has_node("Sprite"):
#		$Sprite.modulate = projectile_color
#	elif has_node("Polygon2D"):
#		$Polygon2D.color = projectile_color

#func _process(delta):
#	position += direction * speed * delta

#func set_direction(new_direction):
#	direction = new_direction

func set_color(color):
	projectile_data.projectile_color = color
	if has_node("Sprite"):
		$Sprite.modulate = color
	elif has_node("Polygon2D"):
		$Polygon2D.color = color
		
