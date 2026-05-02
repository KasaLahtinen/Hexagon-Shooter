extends Node2D

@onready var projectile_container = $Projectiles
@onready var projectile_timer = $ProjectileTimer
@onready var hexagon = $Hexagon
var score = 0
var combo = 0
var combo_multiplier = 1

func _ready():
	projectile_timer.timeout.connect(_on_projectile_timer_timeout)
	projectile_timer.start()
	hexagon.projectile_matched.connect(_on_projectile_matched)
	hexagon.projectile_mismatched.connect(_on_projectile_mismatched)
	hexagon.game_over.connect(_on_game_over)

func _on_projectile_timer_timeout():
		spawn_projectile()

func spawn_projectile():
	var projectile_scene = load("res://scenes/projectile.tscn")
	var projectile = projectile_scene.instantiate()
	projectile_container.add_child(projectile)
	var projectile_types = [
		load("res://resources/BasicProjectileWhite.tres"),
		load("res://resources/BasicProjectileRed.tres")
#		load("res://path/to/HeavyProjectile.tres"),
#		load("res://path/to/FastProjectile.tres")
	]
	var random_projectile_type = projectile_types[randi() % projectile_types.size()]
	projectile.projectile_data = random_projectile_type.duplicate()
	
	# Calculate spawn position around hexagon
	
	var hexagon_radius = hexagon.radius
	var random_angle = randf() * 360
	var spawn_position = hexagon.position + Vector2(hexagon_radius*5, 0).rotated(deg_to_rad(random_angle))#Spawn a bit outside the hexagon

	projectile.position = spawn_position
	var target_position
	if hexagon.get_node("Faces").get_child_count() > 0: # Check if faces exist
	# Find closest face
		var closest_face_index = find_closest_face(spawn_position)
		var target_face = hexagon.get_node("Faces").get_child(closest_face_index)
		target_position = target_face.global_position # Target the center of the face
	else:
		target_position = hexagon.global_position

	# Calculate direction towards closest face
	var direction = (target_position - spawn_position).normalized()
	projectile.set_direction(direction)
	projectile.set_color(projectile.projectile_data.projectile_color)
	projectile.add_to_group("projectiles")


func find_closest_face(spawn_position):
	var closest_face_index = 0
	var min_distance = INF
	for i in range(hexagon.get_node("Faces").get_child_count()):
		var face = hexagon.get_node("Faces").get_child(i)
		var distance = spawn_position.distance_to(face.global_position)
		if distance < min_distance:
			min_distance = distance
			closest_face_index = i
	return closest_face_index

func _on_projectile_matched():
	print("Color Match! Projectile destroyed.")
	combo += 1
	combo_multiplier = min(combo, 5)
	score += 10 * combo_multiplier
	print("Score: ", score, " Combo: ", combo, " Multiplier: ", combo_multiplier)

func _on_projectile_mismatched():
	print("Color Mismatch! Face takes damage.")
	combo = 0
	combo_multiplier = 1
	print("Score: ", score, " Combo: ", combo, " Multiplier: ", combo_multiplier)

func _on_game_over():
	print("Game Over Sequence Initiated!")
	projectile_timer.stop()
	get_tree().paused = true
