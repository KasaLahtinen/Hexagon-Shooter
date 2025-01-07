extends Node2D

const NUM_FACES = 6
@export var radius = 0.0

@onready var face_scene = load("res://scenes/face.tscn")

func _ready():
	var screen_size = get_viewport().get_visible_rect().size
	var hexagon_radius = min(screen_size.x, screen_size.y) * 0.1
	var hexagon_points = generate_hexagon_points(hexagon_radius)
	radius = hexagon_radius
	for i in range(NUM_FACES):
		var face_instance = face_scene.instantiate()
		$Faces.add_child(face_instance)

		var current_point = hexagon_points[i]
		var next_point = hexagon_points[(i + 1) % NUM_FACES]

		face_instance.set_face_points(current_point, next_point)
		face_instance.get_node("Polygon2D").color = Color.from_hsv(float(i) / NUM_FACES, 1, 1)
		face_instance.add_to_group("faces")

func generate_hexagon_points(radius):
	var points = []
	for i in range(6):
		var angle = deg_to_rad(i * 60)
		var point = Vector2(radius, 0).rotated(angle)
		points.append(point)
	return points
	

const ROTATION_ANGLE = 60.0

func _process(delta):
	if Input.is_action_just_pressed("rotate_left"):
		rotate(deg_to_rad(-ROTATION_ANGLE))
	elif Input.is_action_just_pressed("rotate_right"):
		rotate(deg_to_rad(ROTATION_ANGLE))
