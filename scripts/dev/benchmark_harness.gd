extends Node

## Dev-only deterministic benchmark & profiling autoload.
## Excluded from production/F-Droid exports; staged into /tmp by benchmark_android.sh.

var _main: Node = null
var _running: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_start_suite")

func _start_suite() -> void:
	if _running:
		return
	_running = true

	while true:
		_main = get_tree().root.get_node_or_null("MainScene")
		if _main and _main.get("arena_bg") != null and _main.get("hexagon") != null and _main.get("stage_3d") != null and _main.get("ui") != null:
			break
		await get_tree().process_frame

	await get_tree().create_timer(1.2).timeout

	SynthEngine.profiling_enabled = true
	_main.arena_bg.profiling_enabled = true
	_main.stage_3d.profiling_enabled = true

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var meta := {
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"processor_count": OS.get_processor_count(),
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"rendering_driver": "%s (%s)" % [
			DisplayServer.get_name(),
			str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"))
		],
		"godot_version": str(Engine.get_version_info().get("string", "unknown")),
		"debug_build": OS.is_debug_build(),
		"viewport": [int(vp_sz.x), int(vp_sz.y)]
	}
	print("BENCH_META:" + JSON.stringify(meta))

	var report := {"meta": meta, "phases": {}}

	# Phase 1: Menu Idle
	var p1: Dictionary = await _measure_phase("P1_MENU_IDLE", 1.0, 5.0, Callable())
	report["phases"]["P1_MENU_IDLE"] = p1
	print("BENCH_PHASE:" + JSON.stringify(p1))

	# Prepare active gameplay without Game Over risk
	_main.hexagon.core_area.monitoring = false
	_main.hexagon.core_area.monitorable = false
	_main.tutorial_completed = true
	_main._begin_run(false)
	_main.ui.hide_tutorial_banner()
	_main.combo = 4
	_main.combo_multiplier = 2
	SynthEngine.set_combo(4)
	_main.stage_3d.set_target_multiplier(2)

	# Phase 2: Pure 2D High-Density
	var p2_state := {"spawn_acc": 0.0, "heal_acc": 0.0}
	var p2_tick := func(delta: float) -> void:
		p2_state["spawn_acc"] += delta
		p2_state["heal_acc"] += delta
		if p2_state["heal_acc"] >= 1.5:
			p2_state["heal_acc"] = 0.0
			_main.hexagon.heal_all_faces()
		if p2_state["spawn_acc"] >= 0.28:
			p2_state["spawn_acc"] = 0.0
			if _main.projectile_container.get_child_count() < 14:
				_main.spawn_projectile(3.0, 1.5)
			_main.spawn_particles(Vector2(180.0, 0.0).rotated(randf() * TAU), Palette.get_accent(), 28)
			_main.arena_bg.trigger_shockwave(Palette.get_accent(), 420.0)

	var p2: Dictionary = await _measure_phase("P2_2D_INTENSE", 1.0, 5.0, p2_tick)
	report["phases"]["P2_2D_INTENSE"] = p2
	print("BENCH_PHASE:" + JSON.stringify(p2))

	# Phase 3: 3D Overdrive Transition Hitch (1.5s) + Sustained 3D (5.0s)
	_main.combo = 22
	_main.combo_multiplier = 5
	SynthEngine.set_combo(22)
	_main.stage_3d.set_target_multiplier(5)

	var p3_state := {"spawn_acc": 0.0, "heal_acc": 0.0}
	var p3_tick := func(delta: float) -> void:
		p3_state["spawn_acc"] += delta
		p3_state["heal_acc"] += delta
		if p3_state["heal_acc"] >= 1.5:
			p3_state["heal_acc"] = 0.0
			_main.hexagon.heal_all_faces()
		if p3_state["spawn_acc"] >= 0.28:
			p3_state["spawn_acc"] = 0.0
			if _main.projectile_container.get_child_count() < 14:
				_main.spawn_projectile(3.0, 2.5)
			_main.spawn_particles(Vector2(180.0, 0.0).rotated(randf() * TAU), Palette.get_accent(), 28)
			_main.arena_bg.trigger_shockwave(Palette.get_accent(), 420.0)

	var p3_hitch: Dictionary = await _measure_phase("P3_TRANSITION_HITCH", 0.0, 1.5, p3_tick)
	report["phases"]["P3_TRANSITION_HITCH"] = p3_hitch
	print("BENCH_PHASE:" + JSON.stringify(p3_hitch))

	var p3: Dictionary = await _measure_phase("P3_3D_OVERDRIVE", 0.5, 5.0, p3_tick)
	report["phases"]["P3_3D_OVERDRIVE"] = p3
	print("BENCH_PHASE:" + JSON.stringify(p3))

	# Phase 4: Synth Tier 4 Voice Saturation
	SynthEngine.set_danger(true)
	var p4_state := {"spawn_acc": 0.0, "heal_acc": 0.0, "sfx_acc": 0.0}
	var p4_tick := func(delta: float) -> void:
		p4_state["spawn_acc"] += delta
		p4_state["heal_acc"] += delta
		p4_state["sfx_acc"] += delta
		if p4_state["heal_acc"] >= 1.5:
			p4_state["heal_acc"] = 0.0
			_main.hexagon.heal_all_faces()
		if p4_state["spawn_acc"] >= 0.28:
			p4_state["spawn_acc"] = 0.0
			if _main.projectile_container.get_child_count() < 14:
				_main.spawn_projectile(3.0, 2.5)
		if p4_state["sfx_acc"] >= 0.12:
			p4_state["sfx_acc"] = 0.0
			SynthEngine.play_match_sfx(true)
			SynthEngine.play_damage_sfx()
			SynthEngine.play_shift_sfx(0)

	var p4: Dictionary = await _measure_phase("P4_SYNTH_SATURATION", 1.0, 5.0, p4_tick)
	report["phases"]["P4_SYNTH_SATURATION"] = p4
	print("BENCH_PHASE:" + JSON.stringify(p4))

	var f := FileAccess.open("user://benchmark_report.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	print("BENCH_DONE")
	# Keep process alive briefly so host runner can capture dumpsys gfxinfo before quit
	await get_tree().create_timer(2.0).timeout
	get_tree().quit(0)

func _measure_phase(phase_name: String, warmup_sec: float, measure_sec: float, tick_fn: Callable) -> Dictionary:
	var elapsed: float = 0.0
	while elapsed < warmup_sec:
		await get_tree().process_frame
		var dt: float = get_process_delta_time()
		elapsed += dt
		if tick_fn.is_valid():
			tick_fn.call(dt)

	var frame_ms_arr: Array[float] = []
	var proc_ms_arr: Array[float] = []
	var phys_ms_arr: Array[float] = []
	var draw_calls_arr: Array[float] = []
	var prims_arr: Array[float] = []
	var node_count_arr: Array[float] = []
	var audio_lat_arr: Array[float] = []
	var synth_us_arr: Array[float] = []
	var synth_voices_arr: Array[float] = []
	var arena_us_arr: Array[float] = []
	var stage3d_us_arr: Array[float] = []

	var max_mem_mb: float = 0.0
	var max_vram_mb: float = 0.0
	var underrun_start: int = SynthEngine.prof_underrun_count

	elapsed = 0.0
	while elapsed < measure_sec:
		await get_tree().process_frame
		var dt: float = get_process_delta_time()
		elapsed += dt
		if tick_fn.is_valid():
			tick_fn.call(dt)

		frame_ms_arr.append(dt * 1000.0)
		proc_ms_arr.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys_ms_arr.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		draw_calls_arr.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims_arr.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		node_count_arr.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		audio_lat_arr.append(Performance.get_monitor(Performance.AUDIO_OUTPUT_LATENCY) * 1000.0)

		max_mem_mb = max(max_mem_mb, Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0))
		max_vram_mb = max(max_vram_mb, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0))

		synth_us_arr.append(float(SynthEngine.prof_last_fill_usec))
		synth_voices_arr.append(float(SynthEngine.prof_last_active_voices))
		arena_us_arr.append(float(_main.arena_bg.prof_last_draw_usec))
		stage3d_us_arr.append(float(_main.stage_3d.prof_last_process_usec))

	var underruns: int = SynthEngine.prof_underrun_count - underrun_start
	var f_stats: Dictionary = _summarize(frame_ms_arr)
	var avg_frame: float = max(0.001, f_stats["avg"])
	var gt_16: int = 0
	var gt_33: int = 0
	var gt_50: int = 0
	for v in frame_ms_arr:
		if v > 16.67:
			gt_16 += 1
		if v > 33.33:
			gt_33 += 1
		if v > 50.0:
			gt_50 += 1
	var n: float = float(max(1, frame_ms_arr.size()))

	var p_stats: Dictionary = _summarize(proc_ms_arr)
	var ph_stats: Dictionary = _summarize(phys_ms_arr)
	var dc_stats: Dictionary = _summarize(draw_calls_arr)
	var pr_stats: Dictionary = _summarize(prims_arr)
	var nc_stats: Dictionary = _summarize(node_count_arr)
	var al_stats: Dictionary = _summarize(audio_lat_arr)
	var sy_stats: Dictionary = _summarize(synth_us_arr)
	var sv_stats: Dictionary = _summarize(synth_voices_arr)
	var ar_stats: Dictionary = _summarize(arena_us_arr)
	var s3_stats: Dictionary = _summarize(stage3d_us_arr)

	return {
		"phase": phase_name,
		"frames": frame_ms_arr.size(),
		"fps_avg": snapped(1000.0 / avg_frame, 0.1),
		"frame_ms": {
			"avg": snapped(f_stats["avg"], 0.01),
			"p50": snapped(f_stats["p50"], 0.01),
			"p95": snapped(f_stats["p95"], 0.01),
			"p99": snapped(f_stats["p99"], 0.01),
			"max": snapped(f_stats["max"], 0.01)
		},
		"jank_16_7_pct": snapped(float(gt_16) * 100.0 / n, 0.1),
		"jank_33_3_pct": snapped(float(gt_33) * 100.0 / n, 0.1),
		"frames_gt_33ms": gt_33,
		"frames_gt_50ms": gt_50,
		"process_ms": {"avg": snapped(p_stats["avg"], 0.01), "p95": snapped(p_stats["p95"], 0.01)},
		"physics_ms": {"avg": snapped(ph_stats["avg"], 0.01), "p95": snapped(ph_stats["p95"], 0.01)},
		"draw_calls": {"avg": snapped(dc_stats["avg"], 0.1), "max": int(dc_stats["max"])},
		"primitives": {"avg": int(pr_stats["avg"]), "max": int(pr_stats["max"])},
		"nodes": {"avg": int(nc_stats["avg"]), "max": int(nc_stats["max"])},
		"mem_static_mb": snapped(max_mem_mb, 0.1),
		"vram_mb": snapped(max_vram_mb, 0.1),
		"audio_latency_ms": snapped(al_stats["avg"], 0.1),
		"synth_us": {"avg": int(sy_stats["avg"]), "p95": int(sy_stats["p95"]), "max": int(sy_stats["max"])},
		"synth_voices": {"avg": snapped(sv_stats["avg"], 0.1), "max": int(sv_stats["max"])},
		"synth_underruns": underruns,
		"arena_draw_us": {"avg": int(ar_stats["avg"]), "p95": int(ar_stats["p95"]), "max": int(ar_stats["max"])},
		"stage3d_proc_us": {"avg": int(s3_stats["avg"]), "p95": int(s3_stats["p95"]), "max": int(s3_stats["max"])}
	}

func _summarize(arr: Array[float]) -> Dictionary:
	if arr.is_empty():
		return {"avg": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0}
	var sorted: Array[float] = arr.duplicate()
	sorted.sort()
	var total: float = 0.0
	for v in sorted:
		total += v
	var count: int = sorted.size()
	var p50_idx: int = clampi(int(floor(float(count - 1) * 0.50)), 0, count - 1)
	var p95_idx: int = clampi(int(floor(float(count - 1) * 0.95)), 0, count - 1)
	var p99_idx: int = clampi(int(floor(float(count - 1) * 0.99)), 0, count - 1)
	return {
		"avg": total / float(count),
		"p50": sorted[p50_idx],
		"p95": sorted[p95_idx],
		"p99": sorted[p99_idx],
		"max": sorted[count - 1]
	}
