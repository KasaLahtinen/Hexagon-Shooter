extends Node2D

@onready var projectile_container = $Projectiles
@onready var projectile_timer = $ProjectileTimer
@onready var hexagon = $Hexagon
var score = 0
var combo = 0
var combo_multiplier = 1
@onready var ui = $UI

func _ready():
	get_tree().paused = true # Start paused for Main Menu
	
	ui.start_game.connect(_on_game_start)
	ui.change_theme.connect(_on_change_theme)
	ui.update_theme_button(Palette.current_scheme)
	ui.update_hud(score, combo, combo_multiplier)
	
	projectile_timer.timeout.connect(_on_projectile_timer_timeout)
	# Start at 2.0 seconds, will decrease as score increases
	projectile_timer.wait_time = 2.0 
	projectile_timer.start()
	hexagon.projectile_matched.connect(_on_projectile_matched)
	hexagon.projectile_mismatched.connect(_on_projectile_mismatched)
	hexagon.powerup_collected.connect(_on_powerup_collected)
	hexagon.game_over.connect(_on_game_over)

func _on_game_start():
	get_tree().paused = false

func _on_change_theme():
	var schemes = Palette.SCHEMES.keys()
	var current_idx = schemes.find(Palette.current_scheme)
	var next_idx = (current_idx + 1) % schemes.size()
	Palette.current_scheme = schemes[next_idx]
	ui.update_theme_button(Palette.current_scheme)
	hexagon.update_colors()

func _on_projectile_timer_timeout():
		spawn_projectile()

func spawn_projectile():
	var projectile_scene = load("res://scenes/projectile.tscn")
	var projectile = projectile_scene.instantiate()
	projectile_container.add_child(projectile)
	var available_colors = Palette.get_colors()
	var random_color = available_colors[randi() % available_colors.size()]
	
	var base_data = load("res://resources/BasicProjectileWhite.tres")
	projectile.projectile_data = base_data.duplicate()
	
	# 5% chance to spawn a powerup instead of a regular projectile
	if randf() < 0.05:
		projectile.projectile_data.is_powerup = true
		var powerups = ["shield", "slow_motion", "color_change"]
		projectile.projectile_data.powerup_type = powerups[randi() % powerups.size()]
		projectile.set_color(Color.GOLD) # Gold signifies a powerup
	else:
		projectile.set_color(random_color)
	
	# Difficulty Scaling based on score
	# Drastically lowered the divisor so the difficulty ramps up much more quickly
	var difficulty_level = score / 400.0
	
	# Increase spawn rate (minimum 0.4 seconds)
	projectile_timer.wait_time = max(0.4, 2.0 - (difficulty_level * 0.25))
	
	# Increase global speed multiplier
	projectile.projectile_data.speed_multiplier = 1.0 + min(difficulty_level * 0.3, 2.0)
	
	# Introduce complex patterns randomly after score 100
	if difficulty_level > 1.0 and randf() < 0.3:
		if randf() < 0.5:
			projectile.projectile_data.movement_pattern = "curve"
			# Greatly reduced curve strength so it's a gentle arc that actually hits the center
			# rather than a tight circle that orbits forever
			projectile.projectile_data.curve_strength = randf_range(0.15, 0.4) * (1 if randi() % 2 == 0 else -1)
		else:
			projectile.projectile_data.movement_pattern = "homing"
			projectile.projectile_data.homing_strength = randf_range(1.5, 3.5)
			# Attempt to home directly into the face that matches its color!
			var faces = hexagon.get_node("Faces").get_children()
			for face in faces:
				if face.face_color == random_color:
					projectile.target_face = face
					break
			# If no matching face exists, home to the center
			if not projectile.target_face:
				projectile.target_face = hexagon
	
	# Calculate spawn position on a perfect circle inside the screen bounds
	# We want to spawn outside the screen, but normalize the speed so the time to reach the center is constant.
	var screen_size = get_viewport_rect().size
	var half_width = screen_size.x / 2.0
	var half_height = screen_size.y / 2.0
	
	var random_angle = randf() * 360
	var dir = Vector2.RIGHT.rotated(deg_to_rad(random_angle))
	
	var t_x = INF
	if abs(dir.x) > 0.0001:
		t_x = half_width / abs(dir.x)
	var t_y = INF
	if abs(dir.y) > 0.0001:
		t_y = half_height / abs(dir.y)
		
	# Spawn 60px outside the screen bounds
	var distance_to_edge = min(t_x, t_y) + 60.0
	var spawn_position = hexagon.position + dir * distance_to_edge
	
	# Adjust speed multiplier so that time to reach center is constant regardless of spawn distance
	var standard_distance = min(half_width, half_height)
	var speed_compensation = distance_to_edge / standard_distance
	projectile.projectile_data.speed_multiplier *= speed_compensation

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
	
	# Apply the shape after all properties (like movement pattern and powerup status) are set
	projectile._apply_shape()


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

func spawn_particles(pos: Vector2, color: Color, is_match: bool):
	var particles = GPUParticles2D.new()
	var particle_material = ParticleProcessMaterial.new()
	
	particle_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	particle_material.emission_sphere_radius = 15.0
	particle_material.direction = Vector3(0, 0, 0)
	particle_material.spread = 180.0
	particle_material.initial_velocity_min = 50.0
	particle_material.initial_velocity_max = 120.0 if is_match else 180.0
	particle_material.gravity = Vector3(0, 0, 0)
	particle_material.scale_min = 0.2
	particle_material.scale_max = 0.6
	
	var gradient = Gradient.new()
	gradient.add_point(0.0, color) 
	var fade_color = color
	fade_color.a = 0.0
	gradient.add_point(1.0, fade_color)
	
	var grad_texture = GradientTexture1D.new()
	grad_texture.gradient = gradient
	particle_material.color_ramp = grad_texture
	
	particles.process_material = particle_material
	
	# Create performant fake glow via Additive Blending and a soft radial texture
	var canvas_mat = CanvasItemMaterial.new()
	canvas_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	particles.material = canvas_mat
	
	var soft_circle = GradientTexture2D.new()
	soft_circle.width = 32
	soft_circle.height = 32
	soft_circle.fill = GradientTexture2D.FILL_RADIAL
	soft_circle.fill_from = Vector2(0.5, 0.5)
	soft_circle.fill_to = Vector2(0.9, 0.5)
	var circle_grad = Gradient.new()
	circle_grad.add_point(0.0, Color(1, 1, 1, 1))
	circle_grad.add_point(1.0, Color(1, 1, 1, 0))
	soft_circle.gradient = circle_grad
	particles.texture = soft_circle
	
	particles.position = pos
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 40 if is_match else 20
	particles.lifetime = 0.5
	
	add_child(particles)
	get_tree().create_timer(1.0).timeout.connect(particles.queue_free)

func _on_projectile_matched(face):
	spawn_particles(face.global_position, face.face_color, true)
	print("Color Match! Projectile destroyed.")
	combo += 1
	combo_multiplier = min(combo, 5)
	score += 10 * combo_multiplier
	print("Score: ", score, " Combo: ", combo, " Multiplier: ", combo_multiplier)
	ui.update_hud(score, combo, combo_multiplier)
	SynthEngine.set_combo(combo)

func _on_projectile_mismatched(face):
	spawn_particles(face.global_position, Color.RED, false)
	print("Color Mismatch! Face takes damage.")
	combo = 0
	combo_multiplier = 1
	print("Score: ", score, " Combo: ", combo, " Multiplier: ", combo_multiplier)
	ui.update_hud(score, combo, combo_multiplier)
	SynthEngine.set_combo(combo)

func _on_powerup_collected(powerup_type):
	if powerup_type == "slow_motion":
		ui.show_popup_message("SLOW MOTION!", Color.GOLD)
		Engine.time_scale = 0.5
		# Ignore time scale for the reset timer so it lasts 5 real-life seconds
		get_tree().create_timer(5.0, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
	elif powerup_type == "color_change":
		# Change all incoming projectiles to match a specific face color
		var faces = hexagon.get_node("Faces").get_children()
		if faces.size() > 0:
			var random_face_color = faces[randi() % faces.size()].face_color
			ui.show_popup_message("COLOR SYNC!", random_face_color)
			var active_projectiles = get_tree().get_nodes_in_group("projectiles")
			for p in active_projectiles:
				# Don't change other powerups
				if not p.projectile_data.is_powerup:
					p.set_color(random_face_color)
	elif powerup_type == "shield":
		ui.show_popup_message("SHIELD RESTORED!", Color.CYAN)
		# Fully heal all faces
		var faces = hexagon.get_node("Faces").get_children()
		for face in faces:
			if is_instance_valid(face):
				face.face_health = face.max_health
				face.update_visuals()
				face.flash(Color.CYAN)

func _on_game_over():
	print("Game Over Sequence Initiated!")
	projectile_timer.stop()
	get_tree().paused = true
	ui.show_game_over(score)
