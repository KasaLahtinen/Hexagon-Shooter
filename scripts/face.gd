extends Area2D

@export var face_color: Color = Color.WHITE
@export var face_health: int = 3 # Add face health

func _ready():
	$Polygon2D.color = face_color
	area_entered.connect(_on_body_entered)

func set_face_points(p1,p2):
	var thickness = 5
	var normal = (p2-p1).rotated(deg_to_rad(90)).normalized() * thickness/2
	var polygon_points = [p1+normal,p2+normal,p2-normal,p1-normal]
	$Polygon2D.polygon = polygon_points
	$CollisionPolygon2D.polygon = polygon_points

func _on_body_entered(body):
	if body.is_in_group("projectiles"):
		var projectile_data = body.projectile_data
		var main_scene = get_tree().root.get_node("MainScene") # Get a reference to main_scene

		if projectile_data.projectile_color == face_color: # Color match
			print("Color Match! Projectile destroyed.")
			main_scene.combo += 1 # Increment combo
			main_scene.combo_multiplier = min(main_scene.combo, 5) # Cap multiplier at 5 (adjust as needed)
			main_scene.score += 10 * main_scene.combo_multiplier # Increment score with multiplier
			print("Score: ", main_scene.score, " Combo: ", main_scene.combo, " Multiplier: ", main_scene.combo_multiplier)
			body.queue_free()
		else: # Color mismatch
			print("Color Mismatch! Face takes damage.")
			face_health -= projectile_data.damage # Apply damage
			body.queue_free()
			main_scene.combo = 0 # Reset combo
			main_scene.combo_multiplier = 1 # Reset multiplier
			print("Score: ", main_scene.score, " Combo: ", main_scene.combo, " Multiplier: ", main_scene.combo_multiplier)
			if face_health <= 0:
				print("Face destroyed")
				get_parent().get_parent().remove_face(self)
		
func get_color():
	return face_color
