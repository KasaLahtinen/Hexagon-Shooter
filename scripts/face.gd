#extends Area2D
#
#@export var face_color: Color = Color.WHITE
#
#func _ready():
	#$Polygon2D.color = face_color
#
#
#func set_face_points(p1,p2):
		#var thickness = 5 # Adjust this value for desired thickness
		#var normal = (p2-p1).rotated(deg_to_rad(90)).normalized() * thickness/2
		#$Polygon2D.polygon = [p1+normal,p2+normal,p2-normal,p1-normal]
		#$CollisionPolygon2D.polygon = $Polygon2D.polygon
		#area_entered.connect(_on_body_entered)
		#
#func get_color():
	#return face_color
#
#func _on_body_entered(body):
	#if body.is_in_group("projectiles"):
		#print("Projectile hit a face!")
##		print(get_parent())
		#get_parent().get_parent().remove_face(self)
		#body.queue_free()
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
		if projectile_data.projectile_color == face_color: # Color match
			print("Color Match! Projectile destroyed.")
			get_tree().root.get_node("MainScene").score += 10 # Increment score in main_scene
			print(get_tree().root.get_node("MainScene").score)
			body.queue_free()
		else: # Color mismatch
			print("Color Mismatch! Face takes damage.")
			face_health -= projectile_data.damage # Apply damage
			body.queue_free()
			if face_health <= 0:
				print("Face destroyed")
				get_parent().get_parent().remove_face(self)
		
func get_color():
	return face_color
