extends Area2D

signal projectile_matched(face)
signal projectile_mismatched(face, damage)
signal face_destroyed(face)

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

		if projectile_data.projectile_color == face_color: # Color match
			emit_signal("projectile_matched", self)
			body.queue_free()
		else: # Color mismatch
			emit_signal("projectile_mismatched", self, projectile_data.damage)
			face_health -= projectile_data.damage # Apply damage
			body.queue_free()
			if face_health <= 0:
				print("Face destroyed")
				emit_signal("face_destroyed", self)
		
func get_color():
	return face_color
