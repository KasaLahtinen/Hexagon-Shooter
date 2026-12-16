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

@onready var stage_texture: TextureRect = $Stage3DTexture
@onready var sub_viewport: SubViewport = $SubViewport
@onready var camera_pivot: Node3D = $SubViewport/World3D/CameraPivot
@onready var camera_3d: Camera3D = $SubViewport/World3D/CameraPivot/Camera3D
@onready var arena_floor: Node3D = $SubViewport/World3D/ArenaFloor3D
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

var _face_mirrors: Dictionary = {}       # 2D Face instance_id -> {mesh, mat, crest}
var _proj_mirrors: Dictionary = {}       # 2D Projectile instance_id -> {node, mat, kind}
var _proj_pool: Array[Dictionary] = []   # Pooled {node: Sprite3D, mat: ShaderMaterial}
var _proj_textures: Dictionary = {}      # kind -> Texture2D
var _core_mat: StandardMaterial3D
var _floor_mat: StandardMaterial3D
var _last_applied_blend: float = -1.0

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

func set_target_multiplier(mult: int):
	var was_3d: bool = target_blend > 0.5
	if mult <= 2:
		target_blend = 0.0
		target_pitch_deg = 0.0
		target_sway_deg = 0.0
	elif mult == 3:
		target_blend = 1.0
		target_pitch_deg = 14.0
		target_sway_deg = 1.5
	elif mult == 4:
		target_blend = 1.0
		target_pitch_deg = 20.0
		target_sway_deg = 2.5
	else:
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
	current_pitch_deg = 0.0
	target_pitch_deg = 0.0
	current_sway_deg = 0.0
	target_sway_deg = 0.0
	_last_applied_blend = -1.0
	_apply_blend_visibility()

func _process(delta: float):
	var prof_t0: int = Time.get_ticks_usec() if profiling_enabled else 0
	_time += delta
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

		for face_2d in ring_2d.get_children():
			var poly_2d: PackedVector2Array = face_2d.get_node("Polygon2D").polygon
			var mesh_inst := MeshInstance3D.new()
			mesh_inst.position = Vector3(face_2d.position.x * WORLD_SCALE, 0.0, face_2d.position.y * WORLD_SCALE)
			mesh_inst.mesh = _extrude_quad_mesh(poly_2d, height)

			var mat := StandardMaterial3D.new()
			mat.metallic = 0.62
			mat.roughness = 0.28
			mat.emission_enabled = true
			mat.emission_energy_multiplier = 0.22
			mesh_inst.material_override = mat
			ring_3d.add_child(mesh_inst)

			# Gold Focus chevron crest on top of the facet
			var crest := MeshInstance3D.new()
			var crest_mesh := PrismMesh.new()
			crest_mesh.size = Vector3(0.24, 0.10, 0.14)
			crest.mesh = crest_mesh
			crest.position = Vector3(0.0, height + 0.06, 0.0)
			var crest_mat := StandardMaterial3D.new()
			crest_mat.albedo_color = Color(1.0, 0.9, 0.4)
			crest_mat.emission_enabled = true
			crest_mat.emission = Color(1.0, 0.85, 0.3)
			crest_mat.emission_energy_multiplier = 1.3
			crest.material_override = crest_mat
			crest.visible = face_2d.is_focus
			mesh_inst.add_child(crest)

			_face_mirrors[face_2d.get_instance_id()] = {
				"face_2d": face_2d,
				"mesh": mesh_inst,
				"mat": mat,
				"crest": crest
			}

func _extrude_quad_mesh(pts_2d: PackedVector2Array, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if pts_2d.size() < 4:
		return st.commit()

	var b: Array[Vector3] = []
	var t: Array[Vector3] = []
	for p in pts_2d:
		var x: float = p.x * WORLD_SCALE
		var z: float = p.y * WORLD_SCALE
		b.append(Vector3(x, 0.0, z))
		t.append(Vector3(x, height, z))

	# Top cap
	_add_quad(st, t[0], t[1], t[2], t[3])
	# Bottom cap
	_add_quad(st, b[3], b[2], b[1], b[0])
	# 4 side walls
	for i in range(4):
		var j: int = (i + 1) % 4
		_add_quad(st, b[i], b[j], t[j], t[i])

	st.generate_normals()
	return st.commit()

func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3):
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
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
	var pulse: float = SynthEngine.get_beat_pulse()
	ring_nodes_3d[0].rotation.y = 0.0
	ring_nodes_3d[1].rotation.y = 0.0
	ring_nodes_3d[2].rotation.y = -hexagon_2d.outer_rot

	for ring_idx in range(min(3, hexagon_2d.ring_nodes.size())):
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
		var mat: StandardMaterial3D = entry["mat"]
		var hp_ratio: float = clamp(float(face_2d.face_health) / float(max(1, face_2d.max_health)), 0.0, 1.0)
		var c: Color = face_2d.face_color
		mat.albedo_color = c * lerp(0.28, 0.55, hp_ratio)
		mat.emission = c
		mat.emission_energy_multiplier = (0.16 + pulse * 0.12) * lerp(0.45, 1.0, hp_ratio) + (0.28 if face_2d.is_focus else 0.0)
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
