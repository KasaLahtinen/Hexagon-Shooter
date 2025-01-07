extends Area2D

@export var face_color: Color = Color.WHITE

func _ready():
	$Polygon2D.color = face_color

func set_face_points(p1,p2):
		var thickness = 5 # Adjust this value for desired thickness
		var normal = (p2-p1).rotated(deg_to_rad(90)).normalized() * thickness/2
		$Polygon2D.polygon = [p1+normal,p2+normal,p2-normal,p1-normal]

func get_color():
	return face_color

func is_projectile():
	return true
