extends Node2D

## Main game orchestrator: beat-locked projectile spawning, pooled particle bursts,
## camera trauma & beat zoom, scoring/combo multipliers, Slow-Mo time dilation, and highscore persistence.

const PARTICLE_POOL_SIZE: int = 10
const HIGHSCORE_PATH: String = "user://highscore.cfg"
const MULTIPLIER_THRESHOLDS: Array[int] = [0, 3, 7, 13, 21]

@onready var camera: Camera2D = $Camera2D
@onready var arena_bg: Node2D = $ArenaBackground
@onready var hexagon: Node2D = $Hexagon
@onready var projectile_container: Node2D = $Projectiles
@onready var effects_container: Node2D = $Effects
@onready var stage_3d: CanvasLayer = $Stage3D
@onready var ui: CanvasLayer = $UI

var projectile_scene: PackedScene = preload("res://scenes/projectile.tscn")
var base_projectile_data: ProjectileData = preload("res://resources/BasicProjectileWhite.tres")

var game_active: bool = false
var score: int = 0
var best_score: int = 0
var tutorial_completed: bool = false
var combo: int = 0
var max_combo: int = 0
var combo_multiplier: int = 1
var bars_survived: int = 0

var _tutorial_active: bool = false
var _tutorial_step: int = 0
var _tutorial_shot = null
var _tutorial_breather_steps: int = 0

var gameplay_time_scale: float = 1.0
var slow_mo_remaining: float = 0.0
const SLOW_MO_DURATION: float = 5.0

var _camera_trauma: float = 0.0
var _slow_mo_skip: bool = false
var _last_spawn_sector: int = -1
var _last_spawn_color: Color = Color.TRANSPARENT
var _steps_since_last_spawn: int = 99
var _has_rotated: bool = false
var _has_shifted: bool = false
var _last_back_msec: int = -1000

# Pre-warmed CPUParticles2D pool
var _particle_pool: Array[CPUParticles2D] = []
var _particle_cursor: int = 0
var _last_pill_tier: String = ""
var _last_pill_bpm: int = -1
var _last_rhythm_tier: int = 0
var _web_message_callback = null

var _run_matches: int = 0
var _run_focus_matches: int = 0
var _run_mismatches: int = 0
var _run_powerups: int = 0
var _run_active_sec: float = 0.0
var _run_was_tutorial: bool = false

func _ready():
	_load_highscore()
	_init_particle_pool()

	get_tree().paused = false
	Engine.time_scale = 1.0
	hexagon.input_enabled = false
	stage_3d.setup(hexagon, projectile_container)
	stage_3d.dimension_shifted.connect(_on_dimension_shifted)
	SynthEngine.set_menu_mode(true)

	ui.start_game.connect(_on_game_start)
	ui.change_theme.connect(_on_change_theme)
	ui.pause_toggled.connect(_on_pause_toggled)
	ui.restart_game.connect(_on_restart_game)
	ui.main_menu_requested.connect(_on_main_menu_requested)
	ui.skip_tutorial.connect(skip_tutorial)
	ui.replay_tutorial.connect(_on_replay_tutorial)

	ui.update_theme_button(Palette.current_scheme)
	ui.apply_theme_colors()
	SynthEngine.apply_music_profile(Palette.get_music_profile())
	ui.set_best_score(best_score)
	ui.update_hud(score, combo, combo_multiplier)

	hexagon.projectile_matched.connect(_on_projectile_matched)
	hexagon.projectile_mismatched.connect(_on_projectile_mismatched)
	hexagon.powerup_collected.connect(_on_powerup_collected)
	hexagon.game_over.connect(_on_game_over)
	hexagon.rings_shifted.connect(_on_rings_shifted)
	hexagon.player_interacted.connect(_on_player_interacted)
	hexagon.pointer_feedback.connect(_on_pointer_feedback)

	SynthEngine.step_triggered.connect(_on_synth_step)
	SynthEngine.beat_triggered.connect(_on_synth_beat)
	SynthEngine.tier_changed.connect(_on_synth_tier_changed)

	ScoreClient.score_submitted.connect(_on_score_submitted)
	ScoreClient.auth_state_changed.connect(_on_auth_state_changed)
	ui.update_account_state(
		ScoreClient.is_signed_in(),
		ScoreClient.get_handle(),
		ScoreClient.get_global_best(),
		ScoreClient.get_global_rank()
	)

	if OS.has_feature("web"):
		var js_window = JavaScriptBridge.get_interface("window")
		if js_window != null:
			_web_message_callback = JavaScriptBridge.create_callback(_on_web_window_message)
			js_window.addEventListener("message", _web_message_callback)

func _init_particle_pool():
	var soft_circle := GradientTexture2D.new()
	soft_circle.width = 32
	soft_circle.height = 32
	soft_circle.fill = GradientTexture2D.FILL_RADIAL
	soft_circle.fill_from = Vector2(0.5, 0.5)
	soft_circle.fill_to = Vector2(0.95, 0.5)
	var circle_grad := Gradient.new()
	circle_grad.add_point(0.0, Color(1, 1, 1, 1))
	circle_grad.add_point(1.0, Color(1, 1, 1, 0))
	soft_circle.gradient = circle_grad

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	for i in range(PARTICLE_POOL_SIZE):
		var p := CPUParticles2D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.92
		p.amount = 28
		p.lifetime = 0.45
		p.texture = soft_circle
		p.material = add_mat
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 10.0
		p.spread = 180.0
		p.gravity = Vector2.ZERO
		p.initial_velocity_min = 70.0
		p.initial_velocity_max = 220.0
		p.scale_amount_min = 0.25
		p.scale_amount_max = 0.65
		effects_container.add_child(p)
		_particle_pool.append(p)

func _process(delta: float):
	if game_active and not get_tree().paused:
		_run_active_sec += delta

	# Subtle idle rotation in Main Menu
	if not game_active and not get_tree().paused:
		hexagon.target_outer_rot += delta * 0.22

	# Slow-Mo countdown (independent of Engine.time_scale)
	if game_active and not get_tree().paused and slow_mo_remaining > 0.0:
		slow_mo_remaining -= delta
		if slow_mo_remaining <= 0.0:
			activate_slow_motion(false)
		else:
			ui.update_slow_mo_bar(slow_mo_remaining / SLOW_MO_DURATION)

	# Warm-up tutorial: gently slow incoming shot if player hasn't shifted yet in Steps 1/2
	if _tutorial_active and is_instance_valid(_tutorial_shot) and not _tutorial_shot.is_queued_for_deletion() and _tutorial_shot.projectile_data != null and (_tutorial_step == 2 or _tutorial_step == 3):
		var dist: float = _tutorial_shot.global_position.distance_to(hexagon.global_position)
		if dist <= hexagon.outer_radius + 110.0 and not hexagon.get_outer_color().is_equal_approx(_tutorial_shot.projectile_data.projectile_color):
			_tutorial_shot.gameplay_time_scale = 0.22
		else:
			_tutorial_shot.gameplay_time_scale = gameplay_time_scale

	# Camera beat zoom & trauma shake
	var beat_pulse: float = SynthEngine.get_beat_pulse()
	var target_zoom: float = 1.0 + beat_pulse * (0.018 if game_active else 0.008)
	camera.zoom = Vector2(target_zoom, target_zoom)

	if _camera_trauma > 0.0:
		_camera_trauma = max(0.0, _camera_trauma - delta * 2.8)
		var shake: float = _camera_trauma * _camera_trauma * 18.0
		camera.offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	else:
		camera.offset = Vector2.ZERO

	# Update HUD music pill only when tier or rounded BPM changes
	if game_active:
		var tier_name: String = SynthEngine.get_tier_name()
		var bpm_val: float = SynthEngine.get_bpm()
		var bpm_round: int = int(round(bpm_val))
		if tier_name != _last_pill_tier or bpm_round != _last_pill_bpm:
			_last_pill_tier = tier_name
			_last_pill_bpm = bpm_round
			ui.update_music_pill(tier_name, bpm_val)

func _on_game_start():
	_begin_run(not tutorial_completed)

func _on_replay_tutorial():
	_begin_run(true)

func _begin_run(start_with_tutorial: bool):
	score = 0
	combo = 0
	max_combo = 0
	combo_multiplier = 1
	bars_survived = 0
	_has_rotated = false
	_has_shifted = false
	_last_spawn_color = Color.TRANSPARENT
	_steps_since_last_spawn = 99
	_last_pill_tier = ""
	_last_pill_bpm = -1
	_last_rhythm_tier = 0
	_run_matches = 0
	_run_focus_matches = 0
	_run_mismatches = 0
	_run_powerups = 0
	_run_active_sec = 0.0
	_run_was_tutorial = start_with_tutorial
	if not start_with_tutorial and ScoreClient.is_signed_in():
		ScoreClient.start_run_session()
	activate_slow_motion(false)
	get_tree().paused = false
	Engine.time_scale = 1.0
	game_active = true
	hexagon.input_enabled = true
	hexagon.reset_rotation_snap()
	stage_3d.reset_2d_immediately()
	stage_3d.set_target_multiplier(1)
	if arena_bg.has_method("set_gameplay_active"):
		arena_bg.set_gameplay_active(true)
	if arena_bg.has_method("set_score"):
		arena_bg.set_score(0)
	SynthEngine.reset_run()
	ui.update_hud(score, combo, combo_multiplier)
	ui.show_touch_hints(true)

	_tutorial_active = start_with_tutorial
	_tutorial_step = 0
	_tutorial_shot = null
	_tutorial_breather_steps = 2
	if _tutorial_active:
		ui.show_tutorial_banner("MATCH INCOMING COLOR WITH THE OUTER RING", true)
		arena_bg.set_tutorial_highlight("", hexagon.outer_radius * 1.18)
	else:
		ui.hide_tutorial_banner()
		arena_bg.set_tutorial_highlight("", hexagon.outer_radius * 1.18)

func skip_tutorial():
	if not _tutorial_active:
		return
	_tutorial_active = false
	_tutorial_shot = null
	tutorial_completed = true
	_save_highscore()
	ui.hide_tutorial_banner()
	arena_bg.set_tutorial_highlight("", hexagon.outer_radius * 1.18)
	ui.show_popup_message("ARCADE MODE!", Palette.get_accent())

func _on_pause_toggled(paused: bool):
	get_tree().paused = paused

func _on_restart_game():
	activate_slow_motion(false)
	get_tree().paused = false
	Engine.time_scale = 1.0
	SynthEngine.reset_run()
	get_tree().reload_current_scene()

func _on_main_menu_requested():
	activate_slow_motion(false)
	get_tree().paused = false
	Engine.time_scale = 1.0
	SynthEngine.set_menu_mode(true)
	get_tree().reload_current_scene()

func _on_change_theme():
	var schemes: Array = Palette.get_scheme_names()
	var current_idx: int = schemes.find(Palette.current_scheme)
	var next_idx: int = (current_idx + 1) % schemes.size()
	Palette.current_scheme = schemes[next_idx]
	SynthEngine.apply_music_profile(Palette.get_music_profile())
	ui.update_theme_button(Palette.current_scheme)
	ui.apply_theme_colors()
	hexagon.update_colors(true)

func _on_rings_shifted(outer_color: Color):
	arena_bg.trigger_shockwave(outer_color, 340.0)

func _on_dimension_shifted(entering_3d: bool):
	arena_bg.trigger_dimension_flash(Palette.get_accent())
	SynthEngine.play_dimension_shift_sfx(entering_3d)

func _on_pointer_feedback(local_pos: Vector2, action: String):
	var ripple_color: Color = hexagon.get_outer_color() if action == "shift" else Palette.get_accent()
	arena_bg.trigger_tap_ripple(local_pos, ripple_color)

func _on_player_interacted(action_type: String):
	if action_type == "rotate":
		_has_rotated = true
	elif action_type == "shift":
		_has_shifted = true
	if _has_rotated and _has_shifted:
		ui.fade_touch_hints()

func _on_synth_beat(beat_in_bar: int, _bar_index: int):
	if beat_in_bar == 0:
		if game_active:
			bars_survived += 1
		arena_bg.trigger_shockwave(Palette.get_accent() * 0.7, 520.0)

func _on_synth_tier_changed(new_tier: int, tier_name: String):
	if game_active and new_tier > _last_rhythm_tier:
		ui.show_popup_message("RHYTHM: " + tier_name, Palette.get_accent())
		arena_bg.trigger_shockwave(Palette.get_accent(), 600.0)
	_last_rhythm_tier = new_tier

func _on_synth_step(_step_in_phrase: int, step_in_bar: int, _bar_index: int):
	if not game_active or get_tree().paused:
		return

	_steps_since_last_spawn += 1

	if _tutorial_active:
		_process_tutorial_step()
		return

	if slow_mo_remaining > 0.0:
		_slow_mo_skip = not _slow_mo_skip
		if _slow_mo_skip:
			return

	var difficulty: float = float(score) / 300.0 + float(bars_survived) * 0.10
	var should_spawn: bool = false
	var travel_beats: float = 5.0

	if score < 80:
		should_spawn = (step_in_bar == 0)
		travel_beats = 5.0
	elif score < 250:
		should_spawn = (step_in_bar == 0 or step_in_bar == 8)
		travel_beats = 4.0
	elif score < 600:
		should_spawn = (step_in_bar % 4 == 0) and not (step_in_bar == 12 and randf() < 0.25)
		travel_beats = 3.2
	else:
		if step_in_bar % 4 == 0:
			should_spawn = true
		elif step_in_bar % 2 == 0 and randf() < min(0.35, (difficulty - 2.0) * 0.15):
			should_spawn = true
		travel_beats = max(2.2, 2.8 - min(0.6, difficulty * 0.10))

	if should_spawn:
		spawn_projectile(travel_beats, difficulty)

func _process_tutorial_step():
	if is_instance_valid(_tutorial_shot) and not _tutorial_shot.is_queued_for_deletion():
		return
	if _tutorial_breather_steps > 0:
		_tutorial_breather_steps -= 1
		return

	if _tutorial_step >= 5:
		_tutorial_active = false
		tutorial_completed = true
		_save_highscore()
		ui.hide_tutorial_banner()
		arena_bg.set_tutorial_highlight("", hexagon.outer_radius * 1.18)
		ui.show_popup_message("READY! STAY ON THE BEAT!", Palette.get_accent())
		return

	var colors: Array = Palette.get_colors()
	var c1: int = hexagon.ring_color_indices[1] # Middle (1 shift away)
	var c2: int = hexagon.ring_color_indices[2] # Outer (0 shifts away)
	var chosen_color: Color = colors[c2]
	var chosen_sector: int = 4 # Top lane coming straight down

	match _tutorial_step:
		0:
			chosen_color = colors[c2]
			chosen_sector = 4
			arena_bg.set_tutorial_highlight("", hexagon.outer_radius * 1.18)
			ui.show_tutorial_banner("MATCH INCOMING COLOR WITH THE OUTER RING", true)
		1:
			chosen_color = colors[c1]
			chosen_sector = 4
			arena_bg.set_tutorial_highlight("center", hexagon.outer_radius * 1.18)
			var shift_msg: String = "TAP CENTER OR SWIPE TO SHIFT COLORS OUTWARD" if DisplayServer.is_touchscreen_available() else "MIDDLE-CLICK / SPACE (or TAP CENTER) TO SHIFT COLORS OUTWARD"
			ui.show_tutorial_banner(shift_msg, true)
		2:
			chosen_color = colors[c1]
			chosen_sector = 1
			arena_bg.set_tutorial_highlight("center", hexagon.outer_radius * 1.18)
			ui.show_tutorial_banner("SHIFT AGAIN TO MATCH THE NEXT COLOR!", true)
		3:
			chosen_color = colors[c2]
			var focus_sec: int = _get_focus_world_sector()
			chosen_sector = (focus_sec + 2) % 6
			arena_bg.set_tutorial_highlight("sides", hexagon.outer_radius * 1.18)
			var rot_msg: String = "TAP LEFT / RIGHT TO AIM GOLD 2× FACET" if DisplayServer.is_touchscreen_available() else "L / R CLICK (or A / D) TO AIM GOLD 2× FACET"
			ui.show_tutorial_banner(rot_msg, true)
		4:
			chosen_color = colors[c1]
			chosen_sector = 5
			arena_bg.set_tutorial_highlight("", hexagon.outer_radius * 1.18)
			ui.show_tutorial_banner("ONE MORE! SHIFT & CATCH ON THE BEAT", true)

	_tutorial_shot = _spawn_specific_projectile(chosen_sector, chosen_color, 6.2)
	_tutorial_step += 1
	_tutorial_breather_steps = 4

func _get_focus_world_sector() -> int:
	for f in hexagon.ring_nodes[hexagon.active_outer_ring_index].get_children():
		if is_instance_valid(f) and f.is_focus:
			var ang: float = f.global_position.angle()
			if ang < 0.0:
				ang += TAU
			return posmod(int(round((ang - deg_to_rad(30.0)) / (PI / 3.0))), 6)
	return 0

func compute_multiplier(c: int) -> int:
	for idx in range(MULTIPLIER_THRESHOLDS.size() - 1, -1, -1):
		if c >= MULTIPLIER_THRESHOLDS[idx]:
			return idx + 1
	return 1

## Steps combo down by one multiplier tier on mismatch (x5->x4->x3->x2->x1) instead of resetting to minimum.
func demote_combo_on_mismatch() -> void:
	if combo_multiplier <= 1:
		combo = 0
		combo_multiplier = 1
		return
	combo_multiplier -= 1
	combo = MULTIPLIER_THRESHOLDS[combo_multiplier - 1]

func get_active_enemy_colors() -> Array:
	var all_c: Array = Palette.get_colors()
	if combo_multiplier <= 1:
		return [all_c[2]]
	elif combo_multiplier == 2:
		return [all_c[2], all_c[1]]
	return [all_c[2], all_c[1], all_c[0]]

func spawn_projectile(travel_beats: float = 3.0, _difficulty: float = 0.0):
	var projectile = projectile_scene.instantiate()
	projectile_container.add_child(projectile)

	var pdata: ProjectileData = base_projectile_data.duplicate()
	projectile.projectile_data = pdata
	projectile.gameplay_time_scale = gameplay_time_scale

	var available_colors: Array = get_active_enemy_colors()
	var random_color: Color = available_colors[randi() % available_colors.size()]
	# Color-conflict fairness guard: avoid forcing rapid color switches on consecutive tight beats
	if available_colors.size() > 1 and _last_spawn_color != Color.TRANSPARENT and _last_spawn_color in available_colors:
		if _steps_since_last_spawn < 4:
			random_color = _last_spawn_color
		elif _steps_since_last_spawn < 8 and randf() < 0.70:
			random_color = _last_spawn_color

	# 4.5% chance to spawn a golden powerup once score >= 60 (Core Heal is rarer than Slow-Mo / Color Sync)
	if score >= 60 and randf() < 0.045:
		pdata.is_powerup = true
		var powerups: Array[String] = ["slow_motion", "color_change", "slow_motion", "color_change", "shield"]
		pdata.powerup_type = powerups[randi() % powerups.size()]
		projectile.set_color(Color.GOLD)
	else:
		projectile.set_color(random_color)

	# Unlock complex movement patterns strictly by multiplier tier (x4 curves, x5 curves + homing)
	if not pdata.is_powerup:
		if combo_multiplier == 4 and randf() < 0.25:
			pdata.movement_pattern = "curve"
			pdata.curve_strength = randf_range(0.18, 0.34) * (1.0 if randi() % 2 == 0 else -1.0)
		elif combo_multiplier >= 5 and randf() < 0.35:
			if randf() < 0.50:
				pdata.movement_pattern = "curve"
				pdata.curve_strength = randf_range(0.18, 0.36) * (1.0 if randi() % 2 == 0 else -1.0)
			else:
				pdata.movement_pattern = "homing"
				pdata.homing_strength = randf_range(1.6, 3.0)
				for face in hexagon.get_all_faces():
					if face.face_color.is_equal_approx(random_color):
						projectile.target_face = face
						break
				if not projectile.target_face:
					projectile.target_face = hexagon

	# Pick one of the 6 canonical sector lanes (avoiding immediate repeat when possible)
	var sector: int = randi() % 6
	if sector == _last_spawn_sector and randf() < 0.65:
		sector = (sector + 1 + (randi() % 5)) % 6
	_last_spawn_sector = sector

	var lane_angle: float = deg_to_rad(float(sector) * 60.0 + 30.0)
	var dir_from_center: Vector2 = Vector2.RIGHT.rotated(lane_angle)

	var vp: Vector2 = get_viewport_rect().size
	var half_w: float = max(200.0, vp.x * 0.5)
	var half_h: float = max(200.0, vp.y * 0.5)
	var t_x: float = half_w / abs(dir_from_center.x) if abs(dir_from_center.x) > 0.0001 else INF
	var t_y: float = half_h / abs(dir_from_center.y) if abs(dir_from_center.y) > 0.0001 else INF
	var spawn_dist: float = min(t_x, t_y) + 40.0

	var spawn_pos: Vector2 = hexagon.position + dir_from_center * spawn_dist
	projectile.position = spawn_pos

	var travel_dist: float = max(120.0, spawn_dist - hexagon.outer_radius)
	var beat_dur: float = SynthEngine.get_beat_duration()
	projectile.base_speed = travel_dist / max(0.25, travel_beats * beat_dur)
	pdata.speed_multiplier = 1.0

	projectile.set_direction((hexagon.global_position - spawn_pos).normalized())
	projectile.add_to_group("projectiles")
	projectile._apply_shape()
	projectile.set_visual_alpha(1.0 - stage_3d.blend_3d)

	if not pdata.is_powerup:
		_last_spawn_color = pdata.projectile_color
	_steps_since_last_spawn = 0

	arena_bg.flash_lane(sector, pdata.projectile_color)

func _spawn_specific_projectile(sector: int, color: Color, travel_beats: float) -> Node2D:
	var projectile = projectile_scene.instantiate()
	projectile_container.add_child(projectile)

	var pdata: ProjectileData = base_projectile_data.duplicate()
	projectile.projectile_data = pdata
	projectile.gameplay_time_scale = gameplay_time_scale
	projectile.set_color(color)

	var lane_angle: float = deg_to_rad(float(sector) * 60.0 + 30.0)
	var dir_from_center: Vector2 = Vector2.RIGHT.rotated(lane_angle)

	var vp: Vector2 = get_viewport_rect().size
	var half_w: float = max(200.0, vp.x * 0.5)
	var half_h: float = max(200.0, vp.y * 0.5)
	var t_x: float = half_w / abs(dir_from_center.x) if abs(dir_from_center.x) > 0.0001 else INF
	var t_y: float = half_h / abs(dir_from_center.y) if abs(dir_from_center.y) > 0.0001 else INF
	var spawn_dist: float = min(t_x, t_y) + 40.0

	var spawn_pos: Vector2 = hexagon.position + dir_from_center * spawn_dist
	projectile.position = spawn_pos

	var travel_dist: float = max(120.0, spawn_dist - hexagon.outer_radius)
	var beat_dur: float = SynthEngine.get_beat_duration()
	projectile.base_speed = travel_dist / max(0.25, travel_beats * beat_dur)
	pdata.speed_multiplier = 1.0

	projectile.set_direction((hexagon.global_position - spawn_pos).normalized())
	projectile.add_to_group("projectiles")
	projectile._apply_shape()
	projectile.set_visual_alpha(1.0 - stage_3d.blend_3d)

	arena_bg.flash_lane(sector, color)
	return projectile

func spawn_particles(pos: Vector2, color: Color, amount: int = 28):
	if _particle_pool.is_empty():
		return
	var p: CPUParticles2D = _particle_pool[_particle_cursor]
	_particle_cursor = (_particle_cursor + 1) % _particle_pool.size()
	p.global_position = pos
	p.color = color
	p.amount = amount
	p.restart()
	p.emitting = true

func _spawn_floating_text(pos: Vector2, text: String, color: Color):
	var lbl := Label.new()
	lbl.text = text
	lbl.modulate = color
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = pos - Vector2(70.0, 16.0)
	lbl.custom_minimum_size = Vector2(140.0, 32.0)
	effects_container.add_child(lbl)

	var tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 52.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.65)
	tw.chain().tween_callback(lbl.queue_free)

func _on_projectile_matched(face, is_focus: bool):
	_run_matches += 1
	if is_focus:
		_run_focus_matches += 1
	var fx_color: Color = Color(1.0, 0.92, 0.4) if is_focus else face.face_color
	spawn_particles(face.global_position, fx_color, 40 if is_focus else 24)
	var old_mult: int = combo_multiplier
	combo += 1
	max_combo = max(max_combo, combo)
	combo_multiplier = compute_multiplier(combo)
	var base_pts: int = 20 if is_focus else 10
	var gained: int = base_pts * combo_multiplier
	score += gained
	if arena_bg.has_method("set_score"):
		arena_bg.set_score(score)
	_camera_trauma = min(1.0, _camera_trauma + (0.28 if is_focus else 0.12))

	if combo_multiplier > old_mult and not _tutorial_active:
		match combo_multiplier:
			2:
				ui.show_popup_message("x2! +2ND COLOR", Palette.get_colors()[1])
			3:
				ui.show_popup_message("x3! ALL 3 COLORS", Palette.get_colors()[0])
			4:
				ui.show_popup_message("x4! CURVE SHOTS", Palette.get_accent())
			5:
				ui.show_popup_message("x5 MAX! HOMING SHOTS", Color(1.0, 0.88, 0.3))

	if is_focus:
		arena_bg.trigger_shockwave(Color(1.0, 0.9, 0.45), 380.0)
		_spawn_floating_text(face.global_position, "OVERDRIVE +" + str(gained), Color(1.0, 0.92, 0.4))
	else:
		_spawn_floating_text(face.global_position, "+" + str(gained), face.face_color.lightened(0.3))

	ui.update_hud(score, combo, combo_multiplier)
	SynthEngine.set_combo(combo)
	stage_3d.set_target_multiplier(combo_multiplier)
	stage_3d.trigger_hit_bump(face.global_position, false, is_focus, face)

func _on_projectile_mismatched(face, _damage: int):
	_run_mismatches += 1
	spawn_particles(face.global_position, Color(1.0, 0.15, 0.25), 26)
	var old_mult: int = combo_multiplier
	demote_combo_on_mismatch()
	_camera_trauma = min(1.0, _camera_trauma + 0.55)
	var breach_label: String = ("BREACH! x%d" % combo_multiplier) if old_mult > 1 else "BREACH!"
	_spawn_floating_text(face.global_position, breach_label, Color(1.0, 0.25, 0.3))
	ui.update_hud(score, combo, combo_multiplier)
	SynthEngine.set_combo(combo)
	var exit_hold: float = 1.15 if (old_mult >= 3 and combo_multiplier < 3) else 0.0
	stage_3d.set_target_multiplier(combo_multiplier, exit_hold)
	stage_3d.trigger_hit_bump(face.global_position, true, false, face)

func activate_slow_motion(active: bool):
	gameplay_time_scale = 0.48 if active else 1.0
	slow_mo_remaining = SLOW_MO_DURATION if active else 0.0
	Engine.time_scale = 1.0 # Never slow down player rotation or UI
	SynthEngine.set_slow_mo(active)
	ui.set_slow_mo_visible(active)
	for p in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(p):
			p.gameplay_time_scale = gameplay_time_scale

func _on_powerup_collected(powerup_type: String, hit_pos: Vector2):
	_run_powerups += 1
	spawn_particles(hit_pos, Color.GOLD, 36)
	arena_bg.trigger_shockwave(Color.GOLD, 420.0)
	stage_3d.trigger_hit_bump(hit_pos, false, true, null)

	if powerup_type == "slow_motion":
		ui.show_popup_message("SLOW MOTION!", Color.GOLD)
		activate_slow_motion(true)
	elif powerup_type == "color_change":
		var outer_c: Color = hexagon.get_outer_color()
		ui.show_popup_message("COLOR SYNC!", outer_c)
		for p in get_tree().get_nodes_in_group("projectiles"):
			if is_instance_valid(p) and p.projectile_data and not p.projectile_data.is_powerup:
				p.set_color(outer_c)
	elif powerup_type == "shield":
		var healed: int = hexagon.heal_inner_rings()
		if healed > 0:
			ui.show_popup_message("CORE HEAL!", Color.CYAN)
		else:
			ui.show_popup_message("OUTER RING EXPOSED!", Color(1.0, 0.55, 0.35))

func _on_game_over():
	if not game_active:
		return
	game_active = false
	hexagon.input_enabled = false
	activate_slow_motion(false)
	_camera_trauma = 0.9
	spawn_particles(hexagon.global_position, Color(1.0, 0.2, 0.3), 48)

	var is_new_best: bool = score > best_score
	if is_new_best:
		best_score = score
		_save_highscore()

	SynthEngine.set_menu_mode(true)
	stage_3d.set_target_multiplier(1)
	if arena_bg.has_method("set_gameplay_active"):
		arena_bg.set_gameplay_active(false)
	get_tree().paused = true
	ui.show_game_over(score, best_score, max_combo, is_new_best)

	if ScoreClient.is_signed_in():
		if _run_was_tutorial:
			ui.set_game_over_online_status("WARM-UP RUN · PLAY ARCADE TO SUBMIT", Color(0.7, 0.78, 0.92))
		elif score <= 0:
			ui.set_game_over_online_status("SCORE 0 · NOT SUBMITTED", Color(0.7, 0.78, 0.92))
		elif ScoreClient.has_active_run_session():
			ui.set_game_over_online_status("VERIFYING SCORE ON NEKRODOMOS.EU...", Palette.get_accent())
			ScoreClient.submit_run(build_run_telemetry())
		else:
			ui.set_game_over_online_status("OFFLINE AT RUN START · SAVED LOCALLY", Color(1.0, 0.82, 0.4))
	else:
		ui.set_game_over_online_status("LOCAL ONLY · SIGN IN ON MENU FOR GLOBAL RANKS", Color(0.68, 0.75, 0.88))

## Builds the verified run telemetry snapshot for anti-cheat score submission.
func build_run_telemetry() -> Dictionary:
	return {
		"score": score,
		"max_combo": max_combo,
		"bars_survived": bars_survived,
		"matches": _run_matches,
		"focus_matches": _run_focus_matches,
		"mismatches": _run_mismatches,
		"powerups_collected": _run_powerups,
		"duration_sec": snappedf(_run_active_sec, 0.1),
	}

func _on_score_submitted(accepted: bool, result: Dictionary) -> void:
	if not ui.is_game_over_visible():
		return
	if accepted:
		var rk: int = int(result.get("rank", 0))
		var tot: int = int(result.get("total_players", 0))
		if bool(result.get("is_new_best", false)):
			ui.set_game_over_online_status("NEW GLOBAL BEST! RANK #%d / %d ★" % [rk, tot], Color(1.0, 0.88, 0.3))
		elif rk > 0:
			ui.set_game_over_online_status("VERIFIED · GLOBAL RANK #%d / %d" % [rk, tot], Palette.get_accent())
		else:
			ui.set_game_over_online_status("VERIFIED ON NEKRODOMOS.EU", Palette.get_accent())
	else:
		var reason: String = str(result.get("reason", "offline"))
		if reason == "session_expired":
			ui.set_game_over_online_status("SESSION EXPIRED · PLEASE SIGN IN AGAIN", Color(1.0, 0.55, 0.45))
		elif reason == "network_error" or reason == "offline_no_session":
			ui.set_game_over_online_status("OFFLINE · BEST SAVED LOCALLY", Color(1.0, 0.82, 0.4))
		else:
			ui.set_game_over_online_status("REJECTED (%s)" % reason.to_upper(), Color(1.0, 0.45, 0.5))

func _on_auth_state_changed(signed_in: bool, handle: String) -> void:
	ui.update_account_state(signed_in, handle, ScoreClient.get_global_best(), ScoreClient.get_global_rank())

func _unhandled_input(event: InputEvent):
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		var next_mult: int = 5 if stage_3d.target_blend < 0.5 else 1
		stage_3d.set_target_multiplier(next_mult)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			SynthEngine.set_audio_suspended(true)
			if game_active and not get_tree().paused:
				ui.set_pause_menu_visible(true)
				_on_pause_toggled(true)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			SynthEngine.set_audio_suspended(false)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			handle_back_request()

func _on_web_window_message(args: Array) -> void:
	if args.is_empty():
		return
	var ev = args[0]
	if ev == null:
		return
	if str(ev.origin) != "https://human.nekrodomos.eu":
		return
	if ev.data == null:
		return
	if str(ev.data.type) == "nekrodomos:pause":
		SynthEngine.set_audio_suspended(true)
		if game_active and not get_tree().paused:
			ui.set_pause_menu_visible(true)
			_on_pause_toggled(true)

## Handles Android Back / Escape navigation across active gameplay, pause, game-over, and main menu.
func handle_back_request() -> void:
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_back_msec < 150:
		return
	_last_back_msec = now_msec
	if game_active:
		if not get_tree().paused:
			ui.set_pause_menu_visible(true)
			_on_pause_toggled(true)
		else:
			ui.set_pause_menu_visible(false)
			_on_pause_toggled(false)
	elif ui.is_game_over_visible():
		_on_main_menu_requested()
	elif ui.is_leaderboard_visible():
		ui.set_leaderboard_visible(false)
	elif ui.is_account_visible():
		ui.set_account_visible(false)
	elif ui.is_feedback_visible():
		ui.set_feedback_visible(false)
	elif ui.is_about_visible():
		ui.set_about_visible(false)
	elif ui.is_main_menu_visible():
		if not DisplayServer.get_name().to_lower().contains("headless") and not OS.has_feature("web"):
			get_tree().quit()

func _load_highscore():
	var cfg := ConfigFile.new()
	if cfg.load(HIGHSCORE_PATH) == OK:
		best_score = int(cfg.get_value("stats", "best_score", 0))
		tutorial_completed = bool(cfg.get_value("stats", "tutorial_completed", false))

func _save_highscore():
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_score", best_score)
	cfg.set_value("stats", "tutorial_completed", tutorial_completed)
	cfg.save(HIGHSCORE_PATH)
