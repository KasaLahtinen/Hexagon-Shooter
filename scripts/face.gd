extends Area2D

@export var face_color: Color = Color.WHITE

func _ready():
	$Polygon2D.color = face_color


func set_face_points(p1,p2):
		var thickness = 5 # Adjust this value for desired thickness
		var normal = (p2-p1).rotated(deg_to_rad(90)).normalized() * thickness/2
		$Polygon2D.polygon = [p1+normal,p2+normal,p2-normal,p1-normal]
		$CollisionPolygon2D.polygon = $Polygon2D.polygon
		area_entered.connect(_on_body_entered)
		
func get_color():
	return face_color

func _on_body_entered(body):
	if body.is_in_group("projectiles"):
		print("Projectile hit a face!")
#		print(get_parent())
		get_parent().get_parent().remove_face(self)
		body.queue_free()
