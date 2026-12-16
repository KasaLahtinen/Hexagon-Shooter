extends CanvasLayer

## Hybrid 2D <-> 3D SubViewport stage.
## Sleeps (UPDATE_DISABLED) at x1-x2 for pure 2D speed, then wakes and crossfades
## seamlessly at x3-x5 into Tactical Arcade Tilt (up to 25 deg pitch) while
## mirroring 2D Hexagon faces, Core, and bevel-shaded SVG Projectiles 1:1.

signal dimension_shifted(entering_3d: bool)

const WORLD_SCALE: float = 0.01
const RING_HEIGHTS: Array[float] = [0.52, 0.36, 0.22]
const PROJ_VECTOR_PATHS := {
	"straight": "res://assets/vectors/proj_dart.svg",
	"curve": "res://assets/vectors/proj_crescent.svg",
	"homing": "res://assets/vectors/proj_seeker.svg",
	"powerup": "res://assets/vectors/proj_powerup.svg"
}
var PROJ_BEVEL_SHADER: Shader = preload("res://assets/projectile_3d_bevel.gdshader")
var FACET_GLASS_SHADER: Shader = preload("res://assets/facet_3d_glass.gdshader")

@onready var stage_texture: TextureRect = $Stage3DTexture
@onready var sub_viewport: SubViewport = $SubViewport
@onready var camera_pivot: Node3D = $SubViewport/World3D/CameraPivot
@onready var camera_3d: Camera3D = $SubViewport/World3D/CameraPivot/Camera3D
@onready var arena_floor: Node3D = $SubViewport/World3D/ArenaFloor3D
@onready var hexagon_3d_root: Node3D = $SubViewport/World3D/Hexagon3D
@onready var rings_3d_root: Node3D = $SubViewport/World3D/Hexagon3D/Rings3D
@onready var ring_nodes_3d: Array[Node3D] = [
	$SubViewport/World3D/Hexagon3D/Rings3D/Ring0,
	$SubViewport/World3D/Hexagon3D/Rings3D/Ring1,
	$SubViewport/World3D/Hexagon3D/Rings3D/Ring2
]
@onready var crystal_mesh: MeshInstance3D = $SubViewport/World3D/Hexagon3D/Core3D/CrystalMesh
@onready var containment_ring: MeshInstance3D = $SubViewport/World3D/Hexagon3D/Core3D/ContainmentRing
@onready var core_light: OmniLight3D = $SubViewport/World3D/Hexagon3D/Core3D/CoreLight
@onready var orbit_light: OmniLight3D = $SubViewport/World3D/OrbitLight
@onready var transition_ring: MeshInstance3D = $SubViewport/World3D/TransitionRing
@onready var projectiles_3d_root: Node3D = $SubViewport/World3D/Projectiles3D

var hexagon_2d: Node2D
var projectiles_2d: Node2D

var blend_3d: float = 0.0
var target_blend: float = 0.0
var current_pitch_deg: float = 0.0
var target_pitch_deg: float = 0.0
var current_sway_deg: float = 0.0
var target_sway_deg: float = 0.0
var _transition_flash: float = 0.0
var _time: float = 0.0
var _bump_offset: Vector3 = Vector3.ZERO
var _bump_vel: Vector3 = Vector3.ZERO
var _bump_tilt: Vector2 = Vector2.ZERO
var _bump_tilt_vel: Vector2 = Vector2.ZERO

var _face_mirrors: Dictionary = {}       # 2D Face instance_id -> {mesh, mat, crest}
var _proj_mirrors: Dictionary = {}       # 2D Projectile instance_id -> {node, mat, kind}
var _proj_pool: Array[Dictionary] = []   # Pooled {node: Sprite3D, mat: ShaderMaterial}
var _proj_textures: Dictionary = {}      # kind -> Texture2D
var _core_mat: StandardMaterial3D
var _floor_mat: StandardMaterial3D
var _last_applied_blend: float = -1.0
var _prewarming: bool = false
var _exit_hold_timer: float = 0.0

var profiling_enabled: bool = false
var prof_last_process_usec: int = 0

func _ready():
	stage_texture.texture = sub_viewport.get_texture()
	stage_texture.visible = false
	stage_texture.modulate.a = 0.0
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	_core_mat = StandardMaterial3D.new()
	_core_mat.metallic = 0.2
	_core_mat.roughness = 0.15
	_core_mat.emission_enabled = true
	_core_mat.emission_energy_multiplier = 1.25
	crystal_mesh.material_override = _core_mat

	_load_projectile_textures()
	_build_arena_floor()
	_prewarm_projectile_pool(8)

func setup(hex_node: Node2D, proj_container: Node2D):
	hexagon_2d = hex_node
	projectiles_2d = proj_container
	_build_3d_hexagon_faces()
	_sync_camera_projection()
	if not DisplayServer.get_name().to_lower().contains("headless"):
		call_deferred("_prewarm_3d_pipeline")

## Pre-warms 3D SubViewport FBO, PBR/bevel shaders, and projectile textures invisibly at boot.
func _prewarm_3d_pipeline() -> void:
	if blend_3d > 0.001 or not is_inside_tree():
		return
	_prewarming = true
	stage_texture.visible = false
	stage_texture.modulate.a = 0.0
	transition_ring.visible = true
	transition_ring.scale = Vector3.ONE

	var warmed: Array[Dictionary] = []
	var kinds: Array = PROJ_VECTOR_PATHS.keys()
	for i in range(kinds.size()):
		if _proj_pool.is_empty():
			break
		var item: Dictionary = _proj_pool.pop_back()
		var sp: Sprite3D = item["node"]
		var mat: ShaderMaterial = item["mat"]
		var tex: Texture2D = _proj_textures.get(kinds[i], _proj_textures.get("straight", null))
		sp.texture = tex
		var tex_w: float = max(1.0, tex.get_size().x) if tex else 256.0
		sp.pixel_size = 0.46 / tex_w
		sp.position = Vector3(0.5 * float(i) - 0.75, 0.14, 0.0)
		sp.visible = true
		mat.set_shader_parameter("icon_tex", tex)
		mat.set_shader_parameter("is_powerup", 1.0 if kinds[i] == "powerup" else 0.0)
		warmed.append(item)

	var prewarm_mat: ShaderMaterial = null
	var prewarm_prev_dmg: float = 0.0
	if not _face_mirrors.is_empty():
		var first_key = _face_mirrors.keys()[0]
		prewarm_mat = _face_mirrors[first_key]["mat"] as ShaderMaterial
		if prewarm_mat:
			prewarm_prev_dmg = float(prewarm_mat.get_shader_parameter("damage_level"))
			prewarm_mat.set_shader_parameter("damage_level", 0.67)

	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	if is_inside_tree() and blend_3d <= 0.001:
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await get_tree().process_frame

	if is_instance_valid(prewarm_mat):
		prewarm_mat.set_shader_parameter("damage_level", prewarm_prev_dmg)

	for item in warmed:
		var sp: Sprite3D = item["node"]
		if is_instance_valid(sp):
			sp.visible = false
		_proj_pool.append(item)

	if _transition_flash <= 0.01:
		transition_ring.visible = false
	_prewarming = false
	if blend_3d <= 0.001:
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_last_applied_blend = -1.0

func set_target_multiplier(mult: int, hold_exit_sec: float = 0.0):
	var was_3d: bool = target_blend > 0.5
	if mult <= 2:
		target_blend = 0.0
		target_pitch_deg = 0.0
		target_sway_deg = 0.0
		if blend_3d > 0.5 and hold_exit_sec > 0.0:
			_exit_hold_timer = maxf(_exit_hold_timer, hold_exit_sec)
	elif mult == 3:
		_exit_hold_timer = 0.0
		target_blend = 1.0
		target_pitch_deg = 14.0
		target_sway_deg = 1.5
	elif mult == 4:
		_exit_hold_timer = 0.0
		target_blend = 1.0
		target_pitch_deg = 20.0
		target_sway_deg = 2.5
	else:
		_exit_hold_timer = 0.0
		target_blend = 1.0
		target_pitch_deg = 25.0
		target_sway_deg = 3.5

	var will_be_3d: bool = target_blend > 0.5
	if was_3d != will_be_3d:
		_transition_flash = 1.0
		dimension_shifted.emit(will_be_3d)

func reset_2d_immediately():
	blend_3d = 0.0
	target_blend = 0.0
	_exit_hold_timer = 0.0
	current_pitch_deg = 0.0
	target_pitch_deg = 0.0
	current_sway_deg = 0.0
	target_sway_deg = 0.0
	_bump_offset = Vector3.ZERO
	_bump_vel = Vector3.ZERO
	_bump_tilt = Vector2.ZERO
	_bump_tilt_vel = Vector2.ZERO
	if is_instance_valid(hexagon_3d_root):
		hexagon_3d_root.position = Vector3.ZERO
		hexagon_3d_root.rotation = Vector3.ZERO
	for entry in _face_mirrors.values():
		entry["bump_r"] = 0.0
		entry["bump_r_vel"] = 0.0
		entry["bump_y"] = 0.0
		entry["bump_y_vel"] = 0.0
		if is_instance_valid(entry["mesh"]):
			entry["mesh"].position = entry["base_pos"]
	_last_applied_blend = -1.0
	_apply_blend_visibility()

## Applies a spring-damped 3D physical impact impulse (whole-hexagon knockback/tilt + per-facet recoil).
func trigger_hit_bump(hit_pos_2d: Vector2, is_mismatch: bool = false, is_focus: bool = false, face_node: Node = null) -> void:
	var hit_dir: Vector2 = hit_pos_2d.normalized() if hit_pos_2d.length_squared() > 0.0001 else Vector2.RIGHT
	var inward_3d := Vector3(-hit_dir.x, 0.0, -hit_dir.y)
	var lat: float = 1.6
	var vy: float = -0.7
	var tilt: float = 0.65
	var face_r: float = -0.9
	var face_y: float = -1.1
	if is_mismatch:
		lat = 3.6
		vy = -1.6
		tilt = 1.75
		face_r = -1.8
		face_y = -2.2
	elif is_focus:
		lat = 2.2
		vy = 1.4
		tilt = 0.95
		face_r = -1.1
		face_y = 1.6

	_bump_vel += inward_3d * lat + Vector3(0.0, vy, 0.0)
	_bump_tilt_vel += Vector2(hit_dir.y, -hit_dir.x) * tilt
	if face_node != null:
		var fid: int = face_node.get_instance_id()
		if _face_mirrors.has(fid):
			var entry: Dictionary = _face_mirrors[fid]
			entry["bump_r_vel"] += face_r
			entry["bump_y_vel"] += face_y

func _process(delta: float):
	var prof_t0: int = Time.get_ticks_usec() if profiling_enabled else 0
	_time += delta
	if _exit_hold_timer > 0.0 and target_blend < blend_3d:
		_exit_hold_timer = maxf(0.0, _exit_hold_timer - delta)
	else:
		var blend_speed: float = 2.8 if target_blend > blend_3d else 3.4
		blend_3d = move_toward(blend_3d, target_blend, delta * blend_speed)

	if _transition_flash > 0.0:
		_transition_flash = max(0.0, _transition_flash - delta * 1.65)

	# Keep pitch near 0 during initial crossfade, then tilt smoothly
	var desired_pitch: float = target_pitch_deg * blend_3d
	current_pitch_deg = lerp(current_pitch_deg, desired_pitch, min(1.0, delta * 3.8))
	current_sway_deg = lerp(current_sway_deg, target_sway_deg * blend_3d, min(1.0, delta * 3.8))

	_apply_blend_visibility()
	if blend_3d <= 0.001:
		if profiling_enabled:
			prof_last_process_usec = Time.get_ticks_usec() - prof_t0
		return

	_sync_camera_projection()
	_sync_hexagon_3d(delta)
	_sync_projectiles_3d(delta)
	_sync_transition_fx()
	if profiling_enabled:
		prof_last_process_usec = Time.get_ticks_usec() - prof_t0

func _sync_transition_fx():
	if _transition_flash > 0.01:
		transition_ring.visible = true
		var t: float = 1.0 - _transition_flash
		var s: float = lerp(0.4, 6.5, t)
		transition_ring.scale = Vector3(s, 1.0, s)
		var ring_mat := transition_ring.get_surface_override_material(0) as StandardMaterial3D
		if ring_mat:
			var ac: Color = Palette.get_accent()
			ac.a = _transition_flash * 0.95
			ring_mat.albedo_color = ac
	else:
		transition_ring.visible = false

func _apply_blend_visibility():
	if _prewarming and blend_3d <= 0.001:
		return
	if is_equal_approx(blend_3d, _last_applied_blend):
		return
	_last_applied_blend = blend_3d
	var active: bool = blend_3d > 0.001
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	stage_texture.visible = active
	stage_texture.modulate.a = blend_3d
	if is_instance_valid(hexagon_2d):
		hexagon_2d.modulate.a = 1.0 - blend_3d
	if is_instance_valid(projectiles_2d):
		projectiles_2d.modulate.a = 1.0 - blend_3d
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("projectiles"):
			if is_instance_valid(p) and p.has_method("set_visual_alpha"):
				p.set_visual_alpha(1.0 - blend_3d)

func _sync_camera_projection():
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var target_w: int = clampi(int(round(vp_size.x)), 360, 900)
	var target_h: int = clampi(int(round(vp_size.y)), 640, 1600)
	if sub_viewport.size != Vector2i(target_w, target_h):
		sub_viewport.size = Vector2i(target_w, target_h)

	var half_h_world: float = vp_size.y * WORLD_SCALE * 0.5
	var cam_dist: float = half_h_world / tan(deg_to_rad(camera_3d.fov * 0.5))
	var pulse: float = SynthEngine.get_beat_pulse()
	camera_3d.position = Vector3(0.0, cam_dist * (1.0 - pulse * 0.015), 0.0)
	camera_pivot.rotation_degrees = Vector3(
		current_pitch_deg,
		0.0,
		sin(_time * 1.8) * current_sway_deg
	)

func _build_3d_hexagon_faces():
	for rn in ring_nodes_3d:
		for c in rn.get_children():
			c.queue_free()
	_face_mirrors.clear()
	if not is_instance_valid(hexagon_2d):
		return

	for ring_idx in range(hexagon_2d.num_layers):
		var ring_2d: Node2D = hexagon_2d.ring_nodes[ring_idx]
		var ring_3d: Node3D = ring_nodes_3d[ring_idx]
		var height: float = RING_HEIGHTS[min(ring_idx, RING_HEIGHTS.size() - 1)]
		var radii: Vector2 = hexagon_2d.ring_radii[ring_idx] if ring_idx < hexagon_2d.ring_radii.size() else Vector2(72.0, 96.0)
		var r_in: float = radii.x * WORLD_SCALE
		var r_out: float = radii.y * WORLD_SCALE
		var facet_aspect: float = clampf((0.5 * (r_in + r_out) * (PI / 3.0)) / maxf(0.05, (r_out - r_in) + height * 0.4), 1.5, 6.0)

		for face_2d in ring_2d.get_children():
			var a0: float = float(face_2d.sector_index) * (PI / 3.0)
			var a1: float = float(face_2d.sector_index + 1) * (PI / 3.0)
			var base_pos := Vector3(face_2d.position.x * WORLD_SCALE, 0.0, face_2d.position.y * WORLD_SCALE)
			var mesh_inst := MeshInstance3D.new()
			mesh_inst.position = base_pos
			mesh_inst.mesh = _build_seamless_facet_mesh(r_in, r_out, a0, a1, face_2d.position, height)

			var mat := ShaderMaterial.new()
			mat.shader = FACET_GLASS_SHADER
			mat.set_shader_parameter("base_color", face_2d.face_color)
			mat.set_shader_parameter("damage_level", 0.0)
			mat.set_shader_parameter("crack_seed", face_2d.crack_seed)
			mat.set_shader_parameter("impact_uv", face_2d.impact_uv)
			mat.set_shader_parameter("facet_aspect", facet_aspect)
			mesh_inst.material_override = mat
			ring_3d.add_child(mesh_inst)

			# Extruded 3D gold Focus V-chevron crown aligned along the facet's outer edge
			var crest := MeshInstance3D.new()
			crest.mesh = _build_focus_chevron_mesh(r_out, a0, a1, base_pos, height)
			var crest_mat := StandardMaterial3D.new()
			crest_mat.albedo_color = Color(1.0, 0.92, 0.42)
			crest_mat.metallic = 0.35
			crest_mat.roughness = 0.25
			crest_mat.emission_enabled = true
			crest_mat.emission = Color(1.0, 0.85, 0.28)
			crest_mat.emission_energy_multiplier = 1.6
			crest_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			crest.material_override = crest_mat
			crest.visible = face_2d.is_focus
			mesh_inst.add_child(crest)

			var mid_a: float = (a0 + a1) * 0.5
			_face_mirrors[face_2d.get_instance_id()] = {
				"face_2d": face_2d,
				"mesh": mesh_inst,
				"mat": mat,
				"crest": crest,
				"base_pos": base_pos,
				"radial_dir": Vector3(cos(mid_a), 0.0, sin(mid_a)),
				"bump_r": 0.0,
				"bump_r_vel": 0.0,
				"bump_y": 0.0,
				"bump_y_vel": 0.0
			}

## Builds a crisp 3D extruded V-chevron crest perched on the outer edge of a facet,
## pointing radially outward to match the 2D FocusMarker silhouette during 2D <-> 3D transitions.
func _build_focus_chevron_mesh(r_out: float, a0: float, a1: float, base_pos: Vector3, height: float) -> ArrayMesh:
	var p2 := Vector3(cos(a0) * r_out - base_pos.x, 0.0, sin(a0) * r_out - base_pos.z)
	var p3 := Vector3(cos(a1) * r_out - base_pos.x, 0.0, sin(a1) * r_out - base_pos.z)
	var outer_mid: Vector3 = (p2 + p3) * 0.5
	var mid_a: float = (a0 + a1) * 0.5
	var out_dir := Vector3(cos(mid_a), 0.0, sin(mid_a))

	var w_l: Vector3 = outer_mid.lerp(p2, 0.62) + out_dir * (2.0 * WORLD_SCALE)
	var w_r: Vector3 = outer_mid.lerp(p3, 0.62) + out_dir * (2.0 * WORLD_SCALE)
	var tip: Vector3 = outer_mid + out_dir * (16.0 * WORLD_SCALE)
	var i_l: Vector3 = w_l - out_dir * (6.5 * WORLD_SCALE)
	var i_r: Vector3 = w_r - out_dir * (6.5 * WORLD_SCALE)
	var i_tip: Vector3 = tip - out_dir * (8.5 * WORLD_SCALE)

	var y_bot: float = height * 0.60
	var y_top: float = height + 0.085
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Helper closure via two arm quads (left arm: w_l -> tip -> i_tip -> i_l, right arm: tip -> w_r -> i_r -> i_tip)
	var arms: Array = [
		[w_l, tip, i_tip, i_l],
		[tip, w_r, i_r, i_tip],
	]
	for arm in arms:
		var a: Vector3 = arm[0]
		var b: Vector3 = arm[1]
		var c: Vector3 = arm[2]
		var d: Vector3 = arm[3]
		var ta := Vector3(a.x, y_top, a.z)
		var tb := Vector3(b.x, y_top, b.z)
		var tc := Vector3(c.x, y_top, c.z)
		var td := Vector3(d.x, y_top, d.z)
		var ba := Vector3(a.x, y_bot, a.z)
		var bb := Vector3(b.x, y_bot, b.z)
		var bc := Vector3(c.x, y_bot, c.z)
		var bd := Vector3(d.x, y_bot, d.z)
		# Top face (upward normal +Y)
		st.add_vertex(ta); st.add_vertex(tb); st.add_vertex(tc)
		st.add_vertex(ta); st.add_vertex(tc); st.add_vertex(td)
		# Outer rim wall (a -> b)
		st.add_vertex(ba); st.add_vertex(bb); st.add_vertex(tb)
		st.add_vertex(ba); st.add_vertex(tb); st.add_vertex(ta)
		# Inner notch wall (c -> d)
		st.add_vertex(bc); st.add_vertex(bd); st.add_vertex(td)
		st.add_vertex(bc); st.add_vertex(td); st.add_vertex(tc)
		# End caps (b -> c and d -> a)
		st.add_vertex(bb); st.add_vertex(bc); st.add_vertex(tc)
		st.add_vertex(bb); st.add_vertex(tc); st.add_vertex(tb)
		st.add_vertex(bd); st.add_vertex(ba); st.add_vertex(ta)
		st.add_vertex(bd); st.add_vertex(ta); st.add_vertex(td)

	st.generate_normals()
	return st.commit()

func _build_seamless_facet_mesh(r_in: float, r_out: float, a0: float, a1: float, midpoint_2d: Vector2, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bevel_h: float = minf(height * 0.28, 0.08)
	var bevel_r: float = minf((r_out - r_in) * 0.22, 0.055)
	var ox: float = midpoint_2d.x * WORLD_SCALE
	var oz: float = midpoint_2d.y * WORLD_SCALE

	var c0: float = cos(a0)
	var s0: float = sin(a0)
	var c1: float = cos(a1)
	var s1: float = sin(a1)

	# 6-point beveled cross-section profile along miter rays a0 and a1
	var profile_r: Array[float] = [r_out, r_out, r_out - bevel_r, r_in + bevel_r, r_in, r_in]
	var profile_y: Array[float] = [0.0, height - bevel_h, height, height, height - bevel_h, 0.0]
	var profile_v: Array[float] = [1.0, 0.86, 0.76, 0.24, 0.14, 0.0]

	var p0: Array[Vector3] = []
	var p1: Array[Vector3] = []
	var uv0: Array[Vector2] = []
	var uv1: Array[Vector2] = []
	for k in range(6):
		p0.append(Vector3(c0 * profile_r[k] - ox, profile_y[k], s0 * profile_r[k] - oz))
		p1.append(Vector3(c1 * profile_r[k] - ox, profile_y[k], s1 * profile_r[k] - oz))
		uv0.append(Vector2(0.0, profile_v[k]))
		uv1.append(Vector2(1.0, profile_v[k]))

	st.set_smooth_group(1)
	for k in range(6):
		var kn: int = (k + 1) % 6
		_add_quad_uv(st, p0[k], p1[k], p1[kn], p0[kn], uv0[k], uv1[k], uv1[kn], uv0[kn])

	# Flat-shaded sealed miter end-caps at a0 and a1 so broken gaps stay solid
	st.set_smooth_group(-1)
	_add_quad_uv(st, p0[0], p0[1], p0[2], p0[5], uv0[0], uv0[1], uv0[2], uv0[5])
	_add_quad_uv(st, p0[2], p0[3], p0[4], p0[5], uv0[2], uv0[3], uv0[4], uv0[5])
	_add_quad_uv(st, p1[5], p1[2], p1[1], p1[0], uv1[5], uv1[2], uv1[1], uv1[0])
	_add_quad_uv(st, p1[5], p1[4], p1[3], p1[2], uv1[5], uv1[4], uv1[3], uv1[2])

	st.generate_normals()
	return st.commit()

func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2):
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_uv(uv_b)
	st.add_vertex(b)
	st.set_uv(uv_c)
	st.add_vertex(c)
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_uv(uv_c)
	st.add_vertex(c)
	st.set_uv(uv_d)
	st.add_vertex(d)

func _load_projectile_textures():
	for kind in PROJ_VECTOR_PATHS.keys():
		var path: String = PROJ_VECTOR_PATHS[kind]
		if ResourceLoader.exists(path):
			_proj_textures[kind] = load(path)

func _build_arena_floor():
	_floor_mat = StandardMaterial3D.new()
	_floor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_floor_mat.vertex_color_use_as_albedo = true
	_floor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _floor_mat)
	var accent: Color = Palette.get_accent()
	accent.a = 0.35

	for r_px in [210.0, 320.0, 440.0]:
		var r: float = r_px * WORLD_SCALE
		for i in range(6):
			var a0: float = deg_to_rad(float(i) * 60.0)
			var a1: float = deg_to_rad(float((i + 1) % 6) * 60.0)
			im.surface_set_color(accent)
			im.surface_add_vertex(Vector3(cos(a0) * r, -0.02, sin(a0) * r))
			im.surface_set_color(accent)
			im.surface_add_vertex(Vector3(cos(a1) * r, -0.02, sin(a1) * r))

	for i in range(6):
		var angle: float = deg_to_rad(float(i) * 60.0 + 30.0)
		var dx: float = cos(angle)
		var dz: float = sin(angle)
		im.surface_set_color(accent)
		im.surface_add_vertex(Vector3(dx * 0.85, -0.02, dz * 0.85))
		im.surface_set_color(accent)
		im.surface_add_vertex(Vector3(dx * 7.5, -0.02, dz * 7.5))

	im.surface_end()
	var floor_inst := MeshInstance3D.new()
	floor_inst.mesh = im
	arena_floor.add_child(floor_inst)

func _sync_hexagon_3d(delta: float):
	if not is_instance_valid(hexagon_2d):
		return
	var dt: float = minf(delta, 0.033)
	var pulse: float = SynthEngine.get_beat_pulse()

	# Whole-hexagon physical bump spring (knockback + rocking tilt)
	_bump_vel += (-_bump_offset * 220.0 - _bump_vel * 14.0) * dt
	_bump_offset += _bump_vel * dt
	if _bump_offset.length() > 0.45:
		_bump_offset = _bump_offset.normalized() * 0.45
	_bump_tilt_vel += (-_bump_tilt * 220.0 - _bump_tilt_vel * 14.0) * dt
	_bump_tilt += _bump_tilt_vel * dt
	_bump_tilt.x = clampf(_bump_tilt.x, -0.24, 0.24)
	_bump_tilt.y = clampf(_bump_tilt.y, -0.24, 0.24)
	if is_instance_valid(hexagon_3d_root):
		hexagon_3d_root.position = _bump_offset
		hexagon_3d_root.rotation = Vector3(_bump_tilt.x, 0.0, _bump_tilt.y)

	for ring_idx in range(min(3, hexagon_2d.ring_nodes.size())):
		ring_nodes_3d[ring_idx].rotation.y = -hexagon_2d.ring_nodes[ring_idx].rotation
		var s2d: Vector2 = hexagon_2d.ring_nodes[ring_idx].scale
		ring_nodes_3d[ring_idx].scale = Vector3(s2d.x, 1.0, s2d.y)

	for key in _face_mirrors.keys():
		var entry: Dictionary = _face_mirrors[key]
		var face_2d = entry["face_2d"]
		var mesh_inst: MeshInstance3D = entry["mesh"]
		if not is_instance_valid(face_2d) or face_2d.is_queued_for_deletion():
			if is_instance_valid(mesh_inst):
				mesh_inst.visible = false
			_face_mirrors.erase(key)
			continue
		mesh_inst.visible = true

		# Per-facet radial + vertical bump spring
		var br: float = entry["bump_r"]
		var brv: float = entry["bump_r_vel"]
		brv += (-br * 300.0 - brv * 16.0) * dt
		br += brv * dt
		var by: float = entry["bump_y"]
		var byv: float = entry["bump_y_vel"]
		byv += (-by * 300.0 - byv * 16.0) * dt
		by += byv * dt
		entry["bump_r"] = br
		entry["bump_r_vel"] = brv
		entry["bump_y"] = by
		entry["bump_y_vel"] = byv
		mesh_inst.position = entry["base_pos"] + entry["radial_dir"] * br + Vector3(0.0, by, 0.0)

		var mat: ShaderMaterial = entry["mat"]
		var hp_ratio: float = clamp(float(face_2d.face_health) / float(max(1, face_2d.max_health)), 0.0, 1.0)
		mat.set_shader_parameter("base_color", face_2d.face_color)
		mat.set_shader_parameter("damage_level", 1.0 - hp_ratio)
		mat.set_shader_parameter("beat_pulse", pulse)
		mat.set_shader_parameter("is_focus", 1.0 if face_2d.is_focus else 0.0)
		mat.set_shader_parameter("impact_uv", face_2d.impact_uv)
		mat.set_shader_parameter("flash_amount", face_2d.flash_amount)
		mat.set_shader_parameter("flash_color", face_2d.flash_color)
		entry["crest"].visible = face_2d.is_focus

	# Orbiting metallic highlight light
	orbit_light.position = Vector3(cos(_time * 0.85) * 2.6, 1.45, sin(_time * 0.85) * 2.6)

	# Crystal Core 3D sync
	var colors: Array = Palette.get_colors()
	var inner_c: Color = colors[hexagon_2d.ring_color_indices[0] % colors.size()]
	_core_mat.albedo_color = inner_c * 0.65
	_core_mat.emission = inner_c
	_core_mat.emission_energy_multiplier = 0.55 + pulse * 0.35
	core_light.light_color = inner_c
	core_light.light_energy = 1.15 + _transition_flash * 3.8
	core_light.omni_range = 4.5 + _transition_flash * 4.0
	crystal_mesh.rotation.y += delta * 1.4
	var cs: float = 1.0 + pulse * 0.16
	crystal_mesh.scale = Vector3(cs, cs, cs)
	containment_ring.rotation.y -= delta * 0.9
	containment_ring.rotation.x = sin(_time * 1.5) * 0.28

func _prewarm_projectile_pool(count: int):
	for i in range(count):
		_proj_pool.append(_create_pooled_proj_mirror())

func _create_pooled_proj_mirror() -> Dictionary:
	var sp := Sprite3D.new()
	sp.axis = Vector3.AXIS_Y
	sp.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = PROJ_BEVEL_SHADER
	sp.material_override = mat
	projectiles_3d_root.add_child(sp)
	return {"node": sp, "mat": mat}

func _sync_projectiles_3d(delta: float):
	var pulse: float = SynthEngine.get_beat_pulse()
	var alive_ids: Dictionary = {}
	for p in get_tree().get_nodes_in_group("projectiles"):
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		var pid: int = p.get_instance_id()
		alive_ids[pid] = true
		if not _proj_mirrors.has(pid):
			var pooled: Dictionary = _proj_pool.pop_back() if not _proj_pool.is_empty() else _create_pooled_proj_mirror()
			var sp: Sprite3D = pooled["node"]
			var mat: ShaderMaterial = pooled["mat"]
			var pdata: ProjectileData = p.projectile_data
			var is_pwr: bool = pdata != null and pdata.is_powerup
			var kind: String = "powerup" if is_pwr else (pdata.movement_pattern if pdata else "straight")
			var tex: Texture2D = _proj_textures.get(kind, _proj_textures.get("straight", null))
			sp.texture = tex
			var tex_w: float = max(1.0, tex.get_size().x) if tex else 256.0
			sp.pixel_size = (0.54 if is_pwr else 0.46) / tex_w
			sp.rotation = Vector3.ZERO
			sp.visible = true

			mat.set_shader_parameter("icon_tex", tex)
			mat.set_shader_parameter("is_powerup", 1.0 if is_pwr else 0.0)

			_proj_mirrors[pid] = {"node": sp, "mat": mat, "kind": kind}

		var m_entry: Dictionary = _proj_mirrors[pid]
		var node_3d: Sprite3D = m_entry["node"]
		var mat_3d: ShaderMaterial = m_entry["mat"]
		node_3d.position = Vector3(p.global_position.x * WORLD_SCALE, 0.14, p.global_position.y * WORLD_SCALE)
		if m_entry["kind"] == "powerup":
			node_3d.rotation.y += delta * 3.2
		elif p.direction.length_squared() > 0.0001:
			node_3d.rotation.y = -(p.direction.angle() + PI * 0.5)
		var pc: Color = p.projectile_data.projectile_color if p.projectile_data else Color.WHITE
		mat_3d.set_shader_parameter("tint_color", pc)
		mat_3d.set_shader_parameter("beat_pulse", pulse)

	for pid in _proj_mirrors.keys():
		if not alive_ids.has(pid):
			var entry: Dictionary = _proj_mirrors[pid]
			var dead: Sprite3D = entry["node"]
			if is_instance_valid(dead):
				dead.visible = false
				_proj_pool.append({"node": dead, "mat": entry["mat"]})
			_proj_mirrors.erase(pid)
