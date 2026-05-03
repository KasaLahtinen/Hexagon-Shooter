extends Area2D

signal projectile_matched(face)
signal projectile_mismatched(face, damage)
signal face_destroyed(face)
signal powerup_collected(powerup_type)

@export var face_color: Color = Color.WHITE
@export var max_health: int = 3
@export var face_health: int = 3

var current_tween: Tween

func _ready():
	face_health = max_health
	update_visuals()
	area_entered.connect(_on_body_entered)

func get_target_color() -> Color:
	var health_ratio = float(face_health) / float(max_health)
	var c = face_color
	c.a = max(0.3, health_ratio)
	return c.darkened(0.5 * (1.0 - health_ratio))

func update_visuals():
	$Polygon2D.color = get_target_color()

func flash(flash_c: Color):
	if current_tween and current_tween.is_valid():
		current_tween.kill()
	current_tween = create_tween()
	$Polygon2D.color = flash_c
	current_tween.tween_property($Polygon2D, "color", get_target_color(), 0.2)

func set_face_points_polygon(polygon_points):
	$Polygon2D.polygon = polygon_points
	$CollisionPolygon2D.polygon = polygon_points

func _on_body_entered(body):
	if body.is_in_group("projectiles"):
		if body.projectile_data.is_powerup:
			emit_signal("powerup_collected", body.projectile_data.powerup_type)
			flash(Color.YELLOW)
			SynthEngine.play_match_sfx() # We can make a specific powerup sound later
			body.queue_free()
			return
			
		if face_color == body.projectile_data.projectile_color:
			if face_health < max_health:
				face_health += 1
				update_visuals()
			emit_signal("projectile_matched", self)
			flash(Color.WHITE)
			SynthEngine.play_match_sfx()
			body.queue_free()
		else:
			face_health -= body.projectile_data.damage
			flash(Color.RED)
			update_visuals()
			emit_signal("projectile_mismatched", self, body.projectile_data.damage)
			SynthEngine.play_damage_sfx()
			body.queue_free()
			
			if face_health <= 0:
				print("Face destroyed")
				emit_signal("face_destroyed", self)
				flash(Color.RED)
		
func get_color():
	return face_color
