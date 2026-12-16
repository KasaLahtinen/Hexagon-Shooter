extends SceneTree

## Automated headless verification suite for Hexagon Shooter.
## Run with: godot --headless --path . --script res://tests/verify_game.gd

var _failures: Array[String] = []
var _steps_seen: int = 0
var _beats_seen: int = 0

func _assert(cond: bool, msg: String):
	if not cond:
		_failures.append(msg)
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)

func _initialize():
	call_deferred("_run_tests")

func _run_tests():
	var main_packed: PackedScene = load("res://scenes/main_scene.tscn")
	_assert(main_packed != null, "Main scene loads cleanly")
	if not main_packed:
		_finish()
		return

	var main = main_packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var hex = main.get_node("Hexagon")
	_assert(hex != null, "Hexagon node present")
	var faces = hex.get_all_faces()
	_assert(faces.size() == 18, "3 concentric rings x 6 faces = 18 faces")

	# Verify uniform color per ring and exactly 1 Focus Facet on Ring2
	var focus_count: int = 0
	var focus_face = null
	var colors = Palette.get_colors()
	for layer in range(3):
		var ring = hex.ring_nodes[layer]
		_assert(ring.get_child_count() == 6, "Ring%d has 6 faces" % layer)
		for f in ring.get_children():
			_assert(f.face_color.is_equal_approx(colors[layer]), "Ring%d face matches initial ring color" % layer)
			if f.is_focus:
				focus_count += 1
				focus_face = f
				_assert(layer == 2, "Focus Facet is on Ring2")
	_assert(focus_count == 1, "Exactly 1 Focus Facet exists initially")

	# Verify radial color shift Inside -> Outside: [0,1,2] -> [2,0,1] -> [1,2,0] -> [0,1,2]
	hex.shift_rings()
	_assert(hex.ring_color_indices == [2, 0, 1], "First shift cycles [0,1,2] -> [2,0,1]")
	_assert(hex.ring_nodes[2].get_child(0).face_color.is_equal_approx(colors[1]), "Ring2 updated to color 1 after shift")
	hex.shift_rings()
	_assert(hex.ring_color_indices == [1, 2, 0], "Second shift cycles [2,0,1] -> [1,2,0]")
	hex.shift_rings()
	_assert(hex.ring_color_indices == [0, 1, 2], "Third shift returns to [0,1,2]")

	# Start game via UI Play button so MainMenu hides cleanly
	main.tutorial_completed = false
	main.ui._on_play_pressed()
	await process_frame
	_assert(main._tutorial_active == true, "Warm-up tutorial activates on first run")
	main._tutorial_breather_steps = 0
	main._process_tutorial_step()
	_assert(main._tutorial_step == 1, "Tutorial Step 0 spawned cleanly")
	_assert(is_instance_valid(main._tutorial_shot), "Tutorial shot instantiated")
	if is_instance_valid(main._tutorial_shot):
		_assert(main._tutorial_shot.projectile_data.projectile_color.is_equal_approx(hex.get_outer_color()), "Tutorial Step 0 matches outer ring color")
		main._tutorial_shot.queue_free()
	main.skip_tutorial()
	_assert(main._tutorial_active == false, "skip_tutorial() exits warm-up cleanly")

	# Test desktop mouse clicks (L = rotate CCW, R = rotate CW, Middle = shift) and Android touch center tap
	var center_canvas_pos: Vector2 = hex.get_global_transform_with_canvas().origin
	var click_mid := InputEventMouseButton.new()
	click_mid.button_index = MOUSE_BUTTON_MIDDLE
	click_mid.pressed = true
	click_mid.position = center_canvas_pos
	hex._unhandled_input(click_mid)
	_assert(hex.ring_color_indices == [2, 0, 1], "Middle mouse click shifts rings [0,1,2] -> [2,0,1]")
	# Shift twice more to return to [0,1,2]
	hex.shift_rings()
	hex.shift_rings()

	# Test Android InputEventScreenTouch center tap shifts rings
	var touch_center_p := InputEventScreenTouch.new()
	touch_center_p.index = 0
	touch_center_p.pressed = true
	touch_center_p.position = center_canvas_pos
	hex._unhandled_input(touch_center_p)
	var touch_center_r := InputEventScreenTouch.new()
	touch_center_r.index = 0
	touch_center_r.pressed = false
	touch_center_r.position = center_canvas_pos
	hex._unhandled_input(touch_center_r)
	_assert(hex.ring_color_indices == [2, 0, 1], "Android touch center tap shifts rings [0,1,2] -> [2,0,1]")
	hex.shift_rings()
	hex.shift_rings()
	hex._last_touch_msec = -1000 # Reset touch debounce for desktop mouse tests

	var rot_before_click: float = hex.target_outer_rot
	var click_left_p := InputEventMouseButton.new()
	click_left_p.button_index = MOUSE_BUTTON_LEFT
	click_left_p.pressed = true
	click_left_p.position = center_canvas_pos
	hex._unhandled_input(click_left_p)
	_assert(abs((hex.target_outer_rot - rot_before_click) + (PI / 3.0)) < 0.001, "Left mouse click rotates outer ring -60 deg")

	var click_right_p := InputEventMouseButton.new()
	click_right_p.button_index = MOUSE_BUTTON_RIGHT
	click_right_p.pressed = true
	click_right_p.position = center_canvas_pos
	hex._unhandled_input(click_right_p)
	_assert(abs(hex.target_outer_rot - rot_before_click) < 0.001, "Right mouse button rotates outer ring +60 deg")

	# Regression: Android emulate_mouse_from_touch emits DEVICE_ID_EMULATION MOUSE_BUTTON_LEFT alongside ScreenTouch
	hex._last_touch_msec = -1000
	var rot_emu_base: float = hex.target_outer_rot
	var right_side_pos: Vector2 = center_canvas_pos + Vector2(220.0, 420.0)
	var emu_mouse_r := InputEventMouseButton.new()
	emu_mouse_r.button_index = MOUSE_BUTTON_LEFT
	emu_mouse_r.pressed = true
	emu_mouse_r.device = InputEvent.DEVICE_ID_EMULATION
	emu_mouse_r.position = right_side_pos
	hex._unhandled_input(emu_mouse_r)
	var touch_r_p := InputEventScreenTouch.new()
	touch_r_p.index = 0
	touch_r_p.pressed = true
	touch_r_p.position = right_side_pos
	hex._unhandled_input(touch_r_p)
	var touch_r_u := InputEventScreenTouch.new()
	touch_r_u.index = 0
	touch_r_u.pressed = false
	touch_r_u.position = right_side_pos
	hex._unhandled_input(touch_r_u)
	_assert(abs((hex.target_outer_rot - rot_emu_base) - (PI / 3.0)) < 0.001, "Android right-side tap with DEVICE_ID_EMULATION rotates exact +60 deg")

	hex._last_touch_msec = -1000
	var left_side_pos: Vector2 = center_canvas_pos + Vector2(-220.0, 420.0)
	var emu_mouse_l := InputEventMouseButton.new()
	emu_mouse_l.button_index = MOUSE_BUTTON_LEFT
	emu_mouse_l.pressed = true
	emu_mouse_l.device = InputEvent.DEVICE_ID_EMULATION
	emu_mouse_l.position = left_side_pos
	hex._unhandled_input(emu_mouse_l)
	var touch_l_p := InputEventScreenTouch.new()
	touch_l_p.index = 0
	touch_l_p.pressed = true
	touch_l_p.position = left_side_pos
	hex._unhandled_input(touch_l_p)
	var touch_l_u := InputEventScreenTouch.new()
	touch_l_u.index = 0
	touch_l_u.pressed = false
	touch_l_u.position = left_side_pos
	hex._unhandled_input(touch_l_u)
	_assert(abs(hex.target_outer_rot - rot_emu_base) < 0.001, "Android left-side tap with DEVICE_ID_EMULATION rotates exact -60 deg")

	hex.target_outer_rot = 0.42
	hex.outer_rot = 0.42
	main._begin_run(false)
	_assert(is_equal_approx(hex.target_outer_rot, 0.0) and is_equal_approx(hex.outer_rot, 0.0), "_begin_run() snaps idle menu rotation cleanly to 0.0")

	# Verify generated Hi-Res textures & vectorized SVG assets load cleanly
	for asset_path in [
		"res://assets/textures/bg_cyberpunk.png",
		"res://assets/textures/bg_synthwave.png",
		"res://assets/textures/bg_pastel.png",
		"res://assets/textures/app_icon.png",
		"res://assets/vectors/proj_dart.svg",
		"res://assets/vectors/proj_crescent.svg",
		"res://assets/vectors/proj_seeker.svg",
		"res://assets/vectors/proj_powerup.svg",
		"res://assets/projectile_3d_bevel.gdshader"
	]:
		_assert(ResourceLoader.exists(asset_path) and load(asset_path) != null, "Asset loads: " + asset_path)

	# Verify Hybrid 2D <-> 3D Stage3D lifecycle
	var stage_3d = main.get_node("Stage3D")
	_assert(stage_3d != null, "Stage3D node present")
	_assert(stage_3d.sub_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Stage3D starts asleep (UPDATE_DISABLED) at x1")
	_assert(stage_3d.has_method("_prewarm_3d_pipeline"), "Stage3D exposes _prewarm_3d_pipeline()")
	await stage_3d._prewarm_3d_pipeline()
	var pool_all_hidden: bool = true
	for item in stage_3d._proj_pool:
		if item["node"].visible:
			pool_all_hidden = false
			break
	_assert(not stage_3d.transition_ring.visible and not stage_3d.stage_texture.visible and pool_all_hidden and stage_3d.sub_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Stage3D _prewarm_3d_pipeline() warms invisibly and returns cleanly to UPDATE_DISABLED")
	_assert(stage_3d.orbit_light != null and stage_3d.transition_ring != null, "Stage3D OrbitLight and TransitionRing nodes present")
	var env_3d: Environment = stage_3d.get_node("SubViewport/World3D/WorldEnvironment").environment
	_assert(env_3d.ambient_light_energy <= 0.3, "3D ambient light energy kept low (<= 0.3) for metallic contrast")
	stage_3d.set_target_multiplier(3)
	_assert(is_equal_approx(stage_3d.target_blend, 1.0) and is_equal_approx(stage_3d.target_pitch_deg, 14.0), "Stage3D targets 14 deg tilt at x3")
	_assert(stage_3d._transition_flash > 0.5, "Stage3D triggers transformation light flash on 2D->3D")
	stage_3d.set_target_multiplier(4)
	_assert(is_equal_approx(stage_3d.target_pitch_deg, 20.0), "Stage3D targets 20 deg tilt at x4")
	stage_3d.set_target_multiplier(5)
	_assert(is_equal_approx(stage_3d.target_pitch_deg, 25.0), "Stage3D targets 25 deg Tactical Arcade Tilt at x5")
	for _f in range(15):
		stage_3d._process(0.05)
	_assert(stage_3d.sub_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Stage3D wakes up (UPDATE_ALWAYS) during 3D transition")
	_assert(stage_3d._face_mirrors.size() == 18, "Stage3D mirrors all 18 extruded 3D faces")
	_assert(abs(stage_3d.ring_nodes_3d[2].rotation.y - (-hex.outer_rot)) < 0.01, "Stage3D outer ring rotation mirrors 2D outer_rot")
	stage_3d.set_target_multiplier(5)
	for _f in range(15):
		stage_3d._process(0.05)
	stage_3d.set_target_multiplier(1, 1.15)
	stage_3d._process(0.20)
	_assert(stage_3d.blend_3d > 0.9, "Stage3D holds 3D blend briefly on mismatch so player sees broken-glass shatter")
	stage_3d.reset_2d_immediately()
	_assert(stage_3d.sub_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and is_equal_approx(stage_3d._exit_hold_timer, 0.0), "Stage3D returns cleanly to UPDATE_DISABLED on reset")

	# Verify projectile set_visual_alpha fades top_level Trail cleanly & Stage3D mirrors as bevel Sprite3D
	var p_trail_test = load("res://scenes/projectile.tscn").instantiate()
	var p_trail_data: ProjectileData = load("res://resources/BasicProjectileWhite.tres").duplicate()
	p_trail_test.projectile_data = p_trail_data
	p_trail_test.add_to_group("projectiles")
	main.projectile_container.add_child(p_trail_test)
	stage_3d.set_target_multiplier(3)
	stage_3d._sync_projectiles_3d(0.016)
	var mirrored = stage_3d._proj_mirrors.get(p_trail_test.get_instance_id(), {}).get("node", null)
	_assert(mirrored is Sprite3D and mirrored.material_override is ShaderMaterial, "Stage3D mirrors 2D projectile as bevel-shaded Sprite3D")
	stage_3d.reset_2d_immediately()
	p_trail_test.set_visual_alpha(0.0)
	_assert(is_equal_approx(p_trail_test.get_node("Trail").modulate.a, 0.0) and not p_trail_test.get_node("Trail").visible, "Projectile set_visual_alpha(0.0) hides top_level Trail in 3D mode")
	p_trail_test.queue_free()

	# Test multiplier-driven enemy color pool scaling
	main.combo_multiplier = main.compute_multiplier(0)
	_assert(main.combo_multiplier == 1 and main.get_active_enemy_colors().size() == 1, "Combo 0 -> x1 multiplier & 1 enemy color")
	main.combo_multiplier = main.compute_multiplier(3)
	_assert(main.combo_multiplier == 2 and main.get_active_enemy_colors().size() == 2, "Combo 3 -> x2 multiplier & 2 enemy colors")
	main.combo_multiplier = main.compute_multiplier(7)
	_assert(main.combo_multiplier == 3 and main.get_active_enemy_colors().size() == 3, "Combo 7 -> x3 multiplier & 3 enemy colors")
	main.combo_multiplier = main.compute_multiplier(13)
	_assert(main.combo_multiplier == 4, "Combo 13 -> x4 multiplier")
	main.combo_multiplier = main.compute_multiplier(21)
	_assert(main.combo_multiplier == 5, "Combo 21 -> x5 MAX multiplier")

	# Test 1-tier step-down on mismatch (x5 -> x4 -> x3 -> x2 -> x1)
	var synth_ref = root.get_node("SynthEngine")
	var sample_face_demote = hex.ring_nodes[2].get_child(0)
	main.combo = 25
	main.combo_multiplier = 5
	synth_ref.set_combo(main.combo)
	stage_3d.set_target_multiplier(5)
	for _f in range(15):
		stage_3d._process(0.05)

	main._on_projectile_mismatched(sample_face_demote, 1)
	_assert(main.combo == 13 and main.combo_multiplier == 4 and synth_ref.get_intensity_tier() == 3, "Mismatch at x5 steps down 1 tier to x4 (combo 13, tier 3)")
	_assert(is_equal_approx(stage_3d.target_blend, 1.0) and is_equal_approx(stage_3d.target_pitch_deg, 20.0), "Mismatch x5->x4 stays in 3D at 20 deg tilt")

	main._on_projectile_mismatched(sample_face_demote, 1)
	_assert(main.combo == 7 and main.combo_multiplier == 3 and synth_ref.get_intensity_tier() == 2, "Mismatch at x4 steps down 1 tier to x3 (combo 7, tier 2)")
	_assert(is_equal_approx(stage_3d.target_blend, 1.0) and is_equal_approx(stage_3d.target_pitch_deg, 14.0), "Mismatch x4->x3 stays in 3D at 14 deg tilt")

	main._on_projectile_mismatched(sample_face_demote, 1)
	_assert(main.combo == 3 and main.combo_multiplier == 2 and synth_ref.get_intensity_tier() == 1, "Mismatch at x3 steps down 1 tier to x2 (combo 3, tier 1)")
	_assert(stage_3d._exit_hold_timer > 0.5, "Mismatch x3->x2 triggers 3D exit hold before fading to 2D")

	main._on_projectile_mismatched(sample_face_demote, 1)
	_assert(main.combo == 0 and main.combo_multiplier == 1 and synth_ref.get_intensity_tier() == 0, "Mismatch at x2 steps down 1 tier to x1 (combo 0, tier 0)")

	stage_3d.reset_2d_immediately()
	main.combo = 0
	main.combo_multiplier = 1
	synth_ref.set_combo(0)

	await create_timer(0.25).timeout
	_assert(abs(hex.ring_nodes[0].rotation) < 0.0001, "Ring0 remains stationary on rotate")
	_assert(abs(hex.ring_nodes[1].rotation) < 0.0001, "Ring1 remains stationary on rotate")
	_assert(abs(hex.ring_nodes[2].rotation - hex.target_outer_rot) < 0.05, "Ring2 settled to target_outer_rot after -60 + +60")

	# Test Focus 2x scoring + overflow healing

	var damaged_face = hex.ring_nodes[0].get_child(0)
	damaged_face.face_health = 1
	damaged_face.update_visuals()

	var p_scene: PackedScene = load("res://scenes/projectile.tscn")
	var p_focus = p_scene.instantiate()
	var p_data: ProjectileData = load("res://resources/BasicProjectileWhite.tres").duplicate()
	p_data.projectile_color = focus_face.face_color
	p_focus.projectile_data = p_data
	p_focus.add_to_group("projectiles")
	main.projectile_container.add_child(p_focus)

	focus_face._on_area_entered(p_focus)
	_assert(main.score == 20, "Focus match awards 2x base points (20)")
	_assert(damaged_face.face_health == 3, "Focus match +2 overflow heal restored Ring0 damaged face to 3")

	# Test double-hit guard on consumed projectile
	var other_face = hex.ring_nodes[2].get_child(1)
	other_face._on_area_entered(p_focus)
	_assert(main.score == 20, "Double-hit guard prevents already-consumed projectile from scoring twice")

	# Test Focus promotion when Focus face is destroyed
	focus_face.face_health = 1
	var p_bad = p_scene.instantiate()
	var p_bad_data: ProjectileData = load("res://resources/BasicProjectileWhite.tres").duplicate()
	p_bad_data.projectile_color = colors[1] # Mismatch with Ring2 (color 2)
	p_bad.projectile_data = p_bad_data
	p_bad.add_to_group("projectiles")
	main.projectile_container.add_child(p_bad)
	focus_face._on_area_entered(p_bad)
	await process_frame

	var new_focus_count: int = 0
	for f in hex.ring_nodes[2].get_children():
		if f.is_focus:
			new_focus_count += 1
	_assert(new_focus_count == 1, "Focus Facet automatically promoted to surviving Ring2 face upon destruction")

	# Test theme switching after face destruction (must not crash)
	main._on_change_theme()
	_assert(Palette.current_scheme == "synthwave", "Theme switched safely after face destruction")

	# Test Slow-Mo keeps Engine.time_scale == 1.0 and resets cleanly
	main.activate_slow_motion(true)
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Slow-Mo keeps Engine.time_scale == 1.0")
	_assert(main.gameplay_time_scale < 0.6, "Slow-Mo reduces gameplay_time_scale")
	main.activate_slow_motion(false)
	_assert(is_equal_approx(main.gameplay_time_scale, 1.0), "Slow-Mo resets gameplay_time_scale to 1.0")

	# Test SynthEngine 64-step 4-bar cycle across Tiers 0..4
	var synth = root.get_node("SynthEngine")
	_assert(synth != null, "SynthEngine autoload is active")
	synth.reset_run()
	synth.step_triggered.connect(func(_sp, _sb, _b): _steps_seen += 1)
	synth.beat_triggered.connect(func(_bt, _b): _beats_seen += 1)

	var combos_to_test: Array[int] = [0, 3, 7, 13, 21]
	var prev_bpm: float = 0.0
	for t_idx in range(combos_to_test.size()):
		synth.set_combo(combos_to_test[t_idx])
		_assert(synth.get_intensity_tier() == t_idx, "Combo %d maps to Tier %d" % [combos_to_test[t_idx], t_idx])
		_assert(synth.target_bpm > prev_bpm, "Tier %d target BPM (%0.1f) scales upward" % [t_idx, synth.target_bpm])
		prev_bpm = synth.target_bpm

	var samples: Array[Vector2] = synth.step_sequencer_for_test(64)
	synth.play_dimension_shift_sfx(true)
	synth.play_dimension_shift_sfx(false)
	_assert(_steps_seen == 64, "64-step phrase emitted 64 step_triggered signals")
	_assert(_beats_seen == 16, "64-step phrase emitted 16 beat_triggered signals")
	var all_bounded: bool = true
	for s in samples:
		if is_nan(s.x) or is_nan(s.y) or abs(s.x) > 1.0 or abs(s.y) > 1.0:
			all_bounded = false
			break
	_assert(all_bounded, "SynthEngine DSP output stays bounded [-1, 1] and non-NaN across full 4-bar phrase")

	# Test JSON theme files (resources/themes/*.json) & per-theme SynthEngine music profiles
	var theme_names: Array = Palette.get_scheme_names()
	_assert(theme_names.has("cyberpunk") and theme_names.has("synthwave") and theme_names.has("pastel"), "All 3 built-in JSON themes loaded from resources/themes/")
	var seen_bass_roots: Dictionary = {}
	var expected_tier_bpm: float = synth.target_bpm
	for t_name in theme_names:
		var t_path: String = "res://resources/themes/%s.json" % t_name
		_assert(FileAccess.file_exists(t_path), "Theme JSON file exists: %s" % t_path)
		var m_prof: Dictionary = Palette.get_music_profile(t_name)
		_assert(not m_prof.is_empty(), "Theme '%s' provides a non-empty music profile" % t_name)
		synth.apply_music_profile(m_prof)
		var summary: Dictionary = synth.get_music_profile_summary()
		var bass_arr: Array = summary.get("bar_bass_hz", [])
		_assert(bass_arr.size() == 4, "Theme '%s' applied 4-bar bass progression" % t_name)
		seen_bass_roots[str(bass_arr)] = true
		_assert(is_equal_approx(synth.target_bpm, expected_tier_bpm), "Theme '%s' keeps gameplay BPM locked (%0.1f)" % [t_name, synth.target_bpm])
		var theme_samples: Array[Vector2] = synth.step_sequencer_for_test(16)
		var theme_bounded: bool = true
		for ts in theme_samples:
			if is_nan(ts.x) or is_nan(ts.y) or abs(ts.x) > 1.0 or abs(ts.y) > 1.0:
				theme_bounded = false
				break
		_assert(theme_bounded, "Theme '%s' SynthEngine DSP output stays bounded [-1, 1]" % t_name)
	_assert(seen_bass_roots.size() >= 3, "Each built-in theme defines a distinct bass/chord progression")
	# Fallback safety on empty/invalid profile
	synth.apply_music_profile({})
	_assert(synth.get_music_profile_summary().get("bar_bass_hz", []).size() == 4, "Empty music profile falls back cleanly to default 4-bar progression")
	# Restore active scheme profile
	synth.apply_music_profile(Palette.get_music_profile())

	# Test Android readiness: ProjectSettings, icons, metadata, audio suspend, safe area, and Back/pause lifecycle
	_assert(int(ProjectSettings.get_setting("display/window/handheld/orientation", -1)) == 1, "Portrait handheld orientation locked (1)")
	_assert(ProjectSettings.get_setting("application/config/quit_on_go_back", true) == false, "quit_on_go_back disabled for custom Android Back handling")
	_assert(ProjectSettings.get_setting("rendering/rendering_device/fallback_to_opengl3", false) == true, "GLES3 fallback enabled alongside mobile Vulkan renderer")

	for icon_path in [
		"res://assets/textures/android_icon_192.png",
		"res://assets/textures/android_icon_fg_432.png",
		"res://assets/textures/android_icon_bg_432.png"
	]:
		var tex = load(icon_path)
		_assert(tex is Texture2D, "Android launcher icon loads as Texture2D: %s" % icon_path)

	_assert(FileAccess.file_exists("res://LICENSE"), "MIT LICENSE file exists")
	_assert(FileAccess.file_exists("res://fastlane/metadata/android/en-US/title.txt"), "Fastlane Android metadata title.txt exists")

	synth.set_audio_suspended(true)
	_assert(synth.audio_suspended and AudioServer.is_bus_mute(0), "SynthEngine.set_audio_suspended(true) suspends sequencer and mutes master bus")
	synth.set_audio_suspended(false)
	_assert(not synth.audio_suspended and not AudioServer.is_bus_mute(0), "SynthEngine.set_audio_suspended(false) resumes sequencer and unmutes master bus")

	var base_score_top: float = main.ui.score_label.offset_top
	var base_pause_top: float = main.ui.pause_button.offset_top
	var base_hint_bottom: float = main.ui.touch_hint_label.offset_bottom
	main.ui.apply_safe_area_insets(48.0, 24.0)
	_assert(is_equal_approx(main.ui.score_label.offset_top, base_score_top + 48.0), "Safe-area shifts ScoreLabel down by +48px")
	_assert(is_equal_approx(main.ui.pause_button.offset_top, base_pause_top + 48.0), "Safe-area shifts PauseButton down by +48px")
	_assert(is_equal_approx(main.ui.touch_hint_label.offset_bottom, base_hint_bottom - 24.0), "Safe-area shifts TouchHintLabel up by -24px")
	main.ui.apply_safe_area_insets(0.0, 0.0)
	_assert(is_equal_approx(main.ui.score_label.offset_top, base_score_top), "Safe-area resets ScoreLabel cleanly to base offset")

	main._begin_run(false)
	_assert(main.game_active and not paused, "Run active before Android Back / pause lifecycle checks")
	main._last_back_msec = -1000
	main.handle_back_request()
	_assert(paused and main.ui.pause_menu.visible, "Android Back pauses active gameplay and opens PauseMenu")
	main._last_back_msec = -1000
	main.handle_back_request()
	_assert(not paused and not main.ui.pause_menu.visible, "Android Back resumes paused gameplay and closes PauseMenu")
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_assert(paused and main.ui.pause_menu.visible and synth.audio_suspended, "NOTIFICATION_APPLICATION_PAUSED auto-pauses active run and suspends audio")
	main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_assert(not synth.audio_suspended and paused, "NOTIFICATION_APPLICATION_RESUMED restores audio while keeping PauseMenu open")
	paused = false

	# Test clean project.godot, licensing/submission docs, About modal, diagnostics & Back closing About
	var pg_text: String = FileAccess.get_file_as_string("res://project.godot")
	_assert(pg_text.contains("config/version="), "project.godot defines application/config/version")
	_assert(not pg_text.contains("_mcp_game_helper="), "Tracked project.godot is free of gitignored _mcp_game_helper autoload")
	for doc_path in [
		"res://THIRD_PARTY_LICENSES.md",
		"res://CREDITS.md",
		"res://docs/FDROID_SUBMISSION.md",
		"res://.github/ISSUE_TEMPLATE/bug_report.yml",
		"res://.github/FUNDING.yml"
	]:
		_assert(FileAccess.file_exists(doc_path), "Compliance/issue file exists: %s" % doc_path)
	var funding_text: String = FileAccess.get_file_as_string("res://.github/FUNDING.yml")
	_assert(funding_text.contains("buy_me_a_coffee: kasalahtinen"), "FUNDING.yml configures buy_me_a_coffee: kasalahtinen")

	var diag: String = main.ui.build_diagnostics_text()
	_assert(diag.contains("eu.nekrodomos.hexagonshooter") and diag.contains("viewport_size="), "About diagnostics snapshot includes package_id and viewport_size")
	var bug_url: String = main.ui.build_bug_report_url()
	_assert(bug_url.begins_with("https://github.com/KasaLahtinen/Hexagon-Shooter/issues/new?template=bug_report.yml&environment="), "Bug report URL pre-fills GitHub bug_report.yml template")
	var face_script_text: String = FileAccess.get_file_as_string("res://scripts/face.gd")
	_assert(face_script_text.contains("Image.create_empty(") and not face_script_text.contains("Image.create("), "face.gd uses non-deprecated Image.create_empty() for deprecated=no stripped Android builds")
	var sample_uv_tex: Texture2D = hex.ring_nodes[2].get_child(0).get_node("Polygon2D").texture
	_assert(sample_uv_tex != null and Vector2i(sample_uv_tex.get_size()) == Vector2i(1, 1), "Face Polygon2D UV carrier texture is 1x1 so local UV (0..1) maps 1:1")

	var lic_text: String = main.ui.build_licenses_text()
	_assert(lic_text.contains("Godot Engine") and lic_text.contains("MIT"), "About licenses text includes Godot Engine MIT attribution")
	_assert(main.ui.support_button != null and main.ui.build_support_url() == "https://buymeacoffee.com/kasalahtinen", "About modal exposes Buy Me a Coffee support button and URL")

	main.game_active = false
	main.ui.set_about_visible(true)
	_assert(main.ui.is_about_visible(), "About modal opens cleanly")
	main._last_back_msec = -1000
	main.handle_back_request()
	_assert(not main.ui.is_about_visible(), "Android Back closes About modal instead of quitting")

	# Test v0.1.4 enhancements: seamless beveled 3D mesh, 3D physical hit bump, and dynamic outermost ring rotation
	var sample_mirror_id: int = stage_3d._face_mirrors.keys()[0]
	var sample_mesh_inst: MeshInstance3D = stage_3d._face_mirrors[sample_mirror_id]["mesh"]
	var sample_arrays: Array = sample_mesh_inst.mesh.surface_get_arrays(0)
	_assert(sample_arrays[Mesh.ARRAY_VERTEX].size() > 36, "Seamless beveled 3D facet mesh has multi-tier chamfered vertices (> 36)")
	_assert(sample_arrays[Mesh.ARRAY_TEX_UV] != null and sample_arrays[Mesh.ARRAY_TEX_UV].size() == sample_arrays[Mesh.ARRAY_VERTEX].size(), "Seamless beveled 3D facet mesh includes UVs matching vertex count")

	var sample_mat := sample_mesh_inst.material_override as ShaderMaterial
	_assert(sample_mat != null and sample_mat.shader != null and sample_mat.shader.resource_path.ends_with("facet_3d_glass.gdshader"), "3D facet uses facet_3d_glass.gdshader ShaderMaterial")

	var sample_face_2d = stage_3d._face_mirrors[sample_mirror_id]["face_2d"]
	sample_face_2d.impact_uv = Vector2(0.74, 0.81)
	sample_face_2d.face_health = 1
	sample_face_2d.update_visuals()
	stage_3d._sync_hexagon_3d(0.016)
	_assert(float(sample_mat.get_shader_parameter("damage_level")) > 0.3, "Damaging a face drives 3D broken-glass damage_level > 0.3")
	_assert((sample_mat.get_shader_parameter("impact_uv") as Vector2).distance_to(Vector2(0.74, 0.81)) < 0.01, "Damaging a face syncs impact_uv to 3D broken-glass shader")
	sample_face_2d.heal(sample_face_2d.max_health)
	stage_3d._sync_hexagon_3d(0.016)
	_assert(is_equal_approx(float(sample_mat.get_shader_parameter("damage_level")), 0.0), "Healing a face resets 3D broken-glass damage_level to 0.0")
	_assert(is_equal_approx(float(sample_face_2d._shader_mat.get_shader_parameter("health_ratio")), 1.0), "Healing a face resets 2D face_shader health_ratio to 1.0")
	stage_3d.set_target_multiplier(4)
	stage_3d.trigger_hit_bump(Vector2(180.0, 40.0), true, false, sample_face_2d)
	stage_3d._process(0.016)
	_assert(stage_3d.hexagon_3d_root.position.length() > 0.01 and stage_3d.hexagon_3d_root.rotation.length() > 0.005, "3D physical hit bump displaces and tilts Hexagon3D")
	_assert((sample_mesh_inst.position - stage_3d._face_mirrors[sample_mirror_id]["base_pos"]).length() > 0.005, "3D physical hit bump recoils struck facet")
	for _s in range(60):
		stage_3d._process(0.02)
	_assert(stage_3d.hexagon_3d_root.position.length() < 0.01 and stage_3d.hexagon_3d_root.rotation.length() < 0.01, "3D physical hit bump spring settles cleanly back to rest")

	# Destroy all faces on Ring2 -> Ring1 becomes outermost rotating ring + gets Focus Facet
	main.game_active = true
	for f in hex.ring_nodes[2].get_children():
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			hex._on_face_destroyed(f)
	await process_frame
	_assert(hex.active_outer_ring_index == 1, "Destroying Ring2 transfers outermost control to Ring1")
	var ring1_focus: int = 0
	for f in hex.ring_nodes[1].get_children():
		if is_instance_valid(f) and f.is_focus:
			ring1_focus += 1
	_assert(ring1_focus == 1, "Focus Facet promoted onto Ring1 after Ring2 destruction")
	var r1_before: float = hex.ring_nodes[1].rotation
	hex.rotate_outer(1)
	await create_timer(0.45).timeout
	_assert(abs((hex.ring_nodes[1].rotation - r1_before) - (PI / 3.0)) < 0.05, "rotate_outer(1) rotates Ring1 by +60 deg when Ring2 is gone")
	stage_3d._sync_hexagon_3d(0.016)
	_assert(abs(stage_3d.ring_nodes_3d[1].rotation.y - (-hex.ring_nodes[1].rotation)) < 0.01, "Stage3D Ring1 rotation mirrors 2D Ring1 rotation")

	# Destroy all faces on Ring1 -> Ring0 becomes outermost rotating ring + gets Focus Facet
	for f in hex.ring_nodes[1].get_children():
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			hex._on_face_destroyed(f)
	await process_frame
	_assert(hex.active_outer_ring_index == 0, "Destroying Ring1 transfers outermost control to Ring0")
	var r0_before: float = hex.ring_nodes[0].rotation
	hex.rotate_outer(-1)
	await create_timer(0.45).timeout
	_assert(abs((hex.ring_nodes[0].rotation - r0_before) + (PI / 3.0)) < 0.05, "rotate_outer(-1) rotates Ring0 by -60 deg when Ring2 and Ring1 are gone")

	# WebAssembly export & WebAudio regression checks
	_assert(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.web", "")) == "gl_compatibility", "Web renderer uses gl_compatibility (WebGL 2)")
	_assert(int(ProjectSettings.get_setting("audio/general/default_playback_type.web", -1)) == 0, "Web default audio playback type is Stream (0)")
	_assert(synth.player.playback_type == AudioServer.PLAYBACK_TYPE_STREAM, "SynthEngine player enforces PLAYBACK_TYPE_STREAM")
	_assert(synth.has_method("ensure_audio_started"), "SynthEngine exposes ensure_audio_started() for Web autoplay unlock")

	# Milestone 6: ScoreClient, anti-cheat math, run telemetry, modals, and TLS/INTERNET config
	var sc = root.get_node_or_null("ScoreClient")
	_assert(sc != null, "ScoreClient autoload is active")
	if sc != null:
		_assert(sc.process_mode == Node.PROCESS_MODE_ALWAYS, "ScoreClient uses PROCESS_MODE_ALWAYS for Game Over HTTP requests")
		_assert(sc.DEFAULT_API_BASE_URL == "https://scores.nekrodomos.eu", "ScoreClient defaults to https://scores.nekrodomos.eu")
		_assert(not sc.is_signed_in(), "ScoreClient starts signed out with zero startup network calls")

		var d1: String = sc.compute_run_digest("run-1", "nonce-1", 100, 5, 4, 5, 1, 1, 12.5)
		var d2: String = sc.compute_run_digest("run-1", "nonce-1", 100, 5, 4, 5, 1, 1, 12.5)
		var d3: String = sc.compute_run_digest("run-1", "nonce-1", 101, 5, 4, 5, 1, 1, 12.5)
		_assert(d1.length() == 64 and d1 == d2 and d1 != d3, "ScoreClient.compute_run_digest() produces deterministic 64-char SHA-256")

		_assert(sc.compute_score_upper_bound(1, 0) == 10, "Upper bound (1 match, 0 focus) == 10")
		_assert(sc.compute_score_upper_bound(1, 1) == 20, "Upper bound (1 match, 1 focus) == 20")
		_assert(sc.compute_score_upper_bound(5, 1) == 100, "Upper bound (5 matches, 1 focus) == 100")

		var valid_tel := {
			"score": 100, "max_combo": 5, "bars_survived": 4,
			"matches": 5, "focus_matches": 1, "mismatches": 1,
			"powerups_collected": 0, "duration_sec": 12.5,
		}
		_assert(sc.validate_telemetry_locally(valid_tel) == "", "Local anti-cheat accepts valid telemetry")
		var bad_score := valid_tel.duplicate()
		bad_score["score"] = 9999
		_assert(sc.validate_telemetry_locally(bad_score) == "score_outside_multiplier_bounds", "Local anti-cheat rejects impossible score")
		var bad_focus := valid_tel.duplicate()
		bad_focus["focus_matches"] = 6
		_assert(sc.validate_telemetry_locally(bad_focus) == "focus_exceeds_matches", "Local anti-cheat rejects focus_matches > matches")
		var bad_combo := valid_tel.duplicate()
		bad_combo["max_combo"] = 6
		_assert(sc.validate_telemetry_locally(bad_combo) == "max_combo_exceeds_matches", "Local anti-cheat rejects max_combo > matches")
		var bad_dur := valid_tel.duplicate()
		bad_dur["duration_sec"] = 0.0
		_assert(sc.validate_telemetry_locally(bad_dur) == "positive_score_requires_matches_and_duration", "Local anti-cheat rejects zero duration with positive score")
		var bad_rate := valid_tel.duplicate()
		bad_rate["matches"] = 500
		bad_rate["focus_matches"] = 0
		bad_rate["max_combo"] = 500
		bad_rate["score"] = 5000
		_assert(sc.validate_telemetry_locally(bad_rate) == "hits_exceed_bars_ceiling", "Local anti-cheat rejects excessive spawn rate")

	# Telemetry tracking & reset in main_scene.gd
	main._begin_run(false)
	var live_face = hex.ring_nodes[0].get_child(0)
	main._on_projectile_matched(live_face, true)
	main._on_projectile_mismatched(live_face, 1)
	var tel: Dictionary = main.build_run_telemetry()
	_assert(tel["matches"] == 1 and tel["focus_matches"] == 1 and tel["mismatches"] == 1, "build_run_telemetry() tracks matches, focus_matches, and mismatches")
	main._begin_run(false)
	var tel_reset: Dictionary = main.build_run_telemetry()
	_assert(tel_reset["matches"] == 0 and tel_reset["focus_matches"] == 0 and tel_reset["mismatches"] == 0, "_begin_run() resets run telemetry counters")

	# Account & Leaderboard UI modals, safe-area inset on account_button, and Back handling
	var base_acct_top: float = main.ui.account_button.offset_top
	main.ui.apply_safe_area_insets(32.0, 0.0)
	_assert(is_equal_approx(main.ui.account_button.offset_top, base_acct_top + 32.0), "Safe-area shifts AccountButton down by +32px")
	main.ui.apply_safe_area_insets(0.0, 0.0)

	main.game_active = false
	main.ui.set_account_visible(true)
	_assert(main.ui.is_account_visible(), "AccountModal opens cleanly")
	main._last_back_msec = -1000
	main.handle_back_request()
	_assert(not main.ui.is_account_visible(), "Android Back closes AccountModal instead of quitting")

	main.ui.set_leaderboard_visible(true)
	_assert(main.ui.is_leaderboard_visible(), "LeaderboardModal opens cleanly")
	main._last_back_msec = -1000
	main.handle_back_request()
	_assert(not main.ui.is_leaderboard_visible(), "Android Back closes LeaderboardModal instead of quitting")

	# Milestone 8: Cross-device pairing UI & unified in-app Bug Report / Feedback modal
	if sc != null:
		_assert(sc.validate_feedback_locally("bug", "Short summary", "Detailed reproduction steps here.") == "", "Feedback validation accepts valid bug report")
		_assert(sc.validate_feedback_locally("invalid", "Short summary", "Detailed reproduction steps here.") == "invalid_category", "Feedback validation rejects invalid category")
		_assert(sc.validate_feedback_locally("bug", "abc", "Detailed reproduction steps here.") == "title_length", "Feedback validation rejects short title")
		_assert(sc.validate_feedback_locally("feedback", "Good title", "Too short") == "message_length", "Feedback validation rejects short message")
		_assert(sc.get_pending_short_url().ends_with("/pair"), "Pending pairing short URL ends with /pair")

	main.ui.set_account_visible(true)
	main.ui._on_device_flow_started("HX7-K2M", "https://scores.nekrodomos.eu/auth/verify?code=HX7-K2M", 600)
	_assert(main.ui.pairing_code_label.visible and main.ui.pairing_code_label.text == "HX7-K2M", "AccountModal displays pairing code")
	_assert(main.ui.pairing_hint_label.visible and main.ui.pairing_hint_label.text.contains("/pair"), "AccountModal displays cross-device /pair URL hint")
	_assert(main.ui.open_browser_button.visible and main.ui.copy_code_button.visible and main.ui.new_code_button.visible, "AccountModal shows Open on This Device, Copy Code, and New Code buttons")
	main.ui.set_account_visible(false)

	main.ui.set_about_visible(true)
	main.ui._on_report_bug_pressed()
	_assert(main.ui.is_feedback_visible(), "About -> Bug / Feedback opens FeedbackModal")
	_assert(main.ui.include_diag_check.button_pressed == true, "Bug category defaults to attaching non-PII diagnostics")
	main.ui.set_feedback_category("feedback")
	_assert(main.ui.include_diag_check.button_pressed == false, "Feedback category defaults to diagnostics unchecked")
	main._last_back_msec = -1000
	main.handle_back_request()
	_assert(not main.ui.is_feedback_visible() and main.ui.is_about_visible(), "Android Back closes FeedbackModal before AboutModal")
	main.ui.set_about_visible(false)

	# Score-driven energized arena border tiers, surge, and reset
	var bg = main.arena_bg
	_assert(bg.compute_score_tier(0) == 0 and bg.compute_score_tier(499) == 0, "Arena border tier 0 below 500 score")
	_assert(bg.compute_score_tier(500) == 1 and bg.compute_score_tier(1500) == 2, "Arena border tiers 1 and 2 at 500 / 1500")
	_assert(bg.compute_score_tier(3500) == 3 and bg.compute_score_tier(7500) == 4, "Arena border tiers 3 and 4 at 3500 / 7500")
	bg.set_gameplay_active(true)
	bg.set_score(0)
	_assert(bg.get_score_tier() == 0 and bg.get_border_surge() == 0.0, "Arena border starts dormant at score 0")
	bg.set_score(500)
	_assert(bg.get_score_tier() == 1 and bg.get_border_surge() >= 0.99, "Crossing 500 triggers Tier 1 and border surge")
	bg.set_score(7500)
	_assert(bg.get_score_tier() == 4 and bg.get_border_surge() >= 0.99, "Crossing 7500 activates Tier 4 Overdrive border")
	main._begin_run(false)
	_assert(bg.get_score_tier() == 0 and bg.get_border_surge() == 0.0, "_begin_run() resets arena score border cleanly")

	# Core Heal powerup restores only inner rings strictly below the outermost surviving ring
	for rn in hex.ring_nodes:
		for c in rn.get_children():
			c.free()
	hex._build_rings()
	main._begin_run(false)
	var r0_face = hex.ring_nodes[0].get_child(0)
	var r1_face = hex.ring_nodes[1].get_child(0)
	var r2_face = hex.ring_nodes[2].get_child(0)
	r0_face.face_health = 1
	r1_face.face_health = 1
	r2_face.face_health = 1
	var inner_healed: int = hex.heal_inner_rings()
	_assert(inner_healed == 12, "Core Heal restores all 12 inner-ring faces (Ring0 + Ring1) while Ring2 survives")
	_assert(r0_face.face_health == r0_face.max_health and r1_face.face_health == r1_face.max_health, "Core Heal restores Ring0 and Ring1 to full health")
	_assert(r2_face.face_health == 1, "Core Heal never restores the outermost surviving ring (Ring2)")

	# Config & MIT server/ packaging checks
	var scons_text: String = FileAccess.get_file_as_string("res://scripts/dev/godot_android_minimal.scons")
	_assert(scons_text.contains("module_mbedtls_enabled=yes"), "godot_android_minimal.scons enables module_mbedtls_enabled=yes for HTTPS")
	var presets_text: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	_assert(presets_text.contains("permissions/internet=true") and presets_text.contains("server/*"), "export_presets.cfg enables permissions/internet=true and excludes server/*")
	for srv_path in [
		"res://server/schema.sql",
		"res://server/openapi.yaml",
		"res://server/nodered_flows.json",
		"res://server/nginx_scores.nekrodomos.eu.conf",
		"res://server/mock_server.py"
	]:
		_assert(FileAccess.file_exists(srv_path), "MIT backend file exists: %s" % srv_path)

	main.queue_free()
	await process_frame
	_finish()

func _finish():
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		printerr("FAILED COUNT: ", _failures.size())
		quit(1)
