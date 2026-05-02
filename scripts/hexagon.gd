extends Node2D

const NUM_FACES = 6
@export var radius = 0.0
@onready var faces = $Faces
@onready var face_scene = load("res://scenes/face.tscn")
signal game_over
signal projectile_matched
signal projectile_mismatched

var active_faces = NUM_FACES



@export var num_layers: int = 3
@export var layer_spacing: float = 15.0

func _ready():
	var screen_size = get_viewport().get_visible_rect().size
	var base_radius = min(screen_size.x, screen_size.y) * 0.1
	radius = base_radius + (num_layers - 1) * layer_spacing
	
	active_faces = NUM_FACES * num_layers
	
	var layer_colors = [Color.WHITE, Color.RED] # Match available projectile colors

	var core_area = $Core # Assuming you named the Area2D for the core "Area2D"
	core_area.area_entered.connect(_on_core_hit)

	for layer in range(num_layers):
		var current_radius = base_radius + layer * layer_spacing
		var hexagon_points = generate_hexagon_points(current_radius)
		var current_color = layer_colors[layer % layer_colors.size()]
		
		for i in range(NUM_FACES):
			var face_instance = face_scene.instantiate()
			face_instance.face_color = current_color
			$Faces.add_child(face_instance)
	
			var current_point = hexagon_points[i]
			var next_point = hexagon_points[(i + 1) % NUM_FACES]
			var midpoint = (current_point + next_point) / 2.0
			face_instance.position = midpoint
	
			face_instance.set_face_points(current_point - midpoint, next_point - midpoint)
			face_instance.add_to_group("faces")
			
			face_instance.face_destroyed.connect(_on_face_destroyed)
			face_instance.projectile_matched.connect(_on_face_projectile_matched)
			face_instance.projectile_mismatched.connect(_on_face_projectile_mismatched)
	

func generate_hexagon_points(size):
	var points = []
	for i in range(6):
		var angle = deg_to_rad(i * 60)
		var point = Vector2(size, 0).rotated(angle)
		points.append(point)
	return points
	

const ROTATION_ANGLE = 60.0
var target_rot: float = 0.0
var rotation_speed: float = 15.0

func _process(delta):
	if Input.is_action_just_pressed("rotate_left"):
		target_rot -= deg_to_rad(ROTATION_ANGLE)
	elif Input.is_action_just_pressed("rotate_right"):
		target_rot += deg_to_rad(ROTATION_ANGLE)
		
	rotation = lerp(rotation, target_rot, rotation_speed * delta)

func _input(event):
	if event is InputEventScreenTouch and event.pressed:
		var screen_width = get_viewport().get_visible_rect().size.x
		if event.position.x < screen_width / 2.0:
			target_rot -= deg_to_rad(ROTATION_ANGLE) # Tap left half
		else:
			target_rot += deg_to_rad(ROTATION_ANGLE) # Tap right half

func _on_core_hit(body):
	if body.is_in_group("projectiles"):
		body.queue_free()
		print("Core hit! Instant Game Over!")
		emit_signal("game_over")

func remove_face(face):
		face.queue_free()
		active_faces -= 1
		if active_faces <= 0:
				print("Core exposed")

func _on_face_destroyed(face):
	remove_face(face)

func _on_face_projectile_matched(face):
	emit_signal("projectile_matched")

func _on_face_projectile_mismatched(face, damage):
	emit_signal("projectile_mismatched")
