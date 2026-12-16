extends Node2D

## Central 3-ring hexagonal defender.
## Supports radial color shifting (Inside -> Outside) across all 3 rings,
## spring-snapped +-60 deg rotation of the outermost ring (Ring2) only,
## and a glowing Focus Facet on Ring2 for 2x score and overflow healing.

signal game_over
signal projectile_matched(face, is_focus)
signal projectile_mismatched(face, damage)
signal powerup_collected(powerup_type, hit_pos)
signal rings_shifted(outer_color)
signal player_interacted(action_type)
signal pointer_feedback(local_pos, action)

const NUM_FACES: int = 6
const ROTATION_STEP: float = PI / 3.0
const LAYER_THICKNESS: Array[float] = [18.0, 22.0, 28.0]
const RING_GAP: float = 6.0
const ANGLE_GAP: float = deg_to_rad(2.4)

@export var num_layers: int = 3

@onready var rings_root: Node2D = $Rings
@onready var ring_nodes: Array[Node2D] = [$Rings/Ring0, $Rings/Ring1, $Rings/Ring2]
@onready var core_area: Area2D = $Core
@onready var face_scene: PackedScene = preload("res://scenes/face.tscn")

var base_radius: float = 72.0
var outer_radius: float = 152.0
var ring_radii: Array[Vector2] = []
var active_faces: int = NUM_FACES * 3
var ring_color_indices: Array[int] = [0, 1, 2]
var ring_rotations: Array[float] = [0.0, 0.0, 0.0]
var active_outer_ring_index: int = 2
var input_enabled: bool = false

# Outer-ring-only spring rotation state
var outer_rot: float = 0.0
var target_outer_rot: float = 0.0
var outer_rot_vel: float = 0.0

# Recoil & Core visual state
var _recoil_offset: Vector2 = Vector2.ZERO
var _core_outer_poly: Polygon2D
var _core_inner_poly: Polygon2D
var _last_usec: int = 0

# Touch / Mouse gesture tracking
var _active_pointers: Dictionary = {} # pointer_id -> {start: Vector2, consumed: bool}
var _last_touch_msec: int = -1000
var _ring_tweens: Array = [null, null, null]

func _ready():
	_last_usec = Time.get_ticks_usec()
	_ensure_input_actions()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	base_radius = clamp(min(vp.x, vp.y) * 0.105, 58.0, 96.0)

	core_area.area_entered.connect(_on_core_hit)
	var core_shape = $Core/CollisionShape2D.shape as CircleShape2D
	if core_shape:
		core_shape.radius = base_radius * 0.78

	_build_core_visuals()
	_build_rings()

func _build_core_visuals():
	_core_outer_poly = Polygon2D.new()
	var outer_pts := PackedVector2Array()
	for j in range(32):
		var angle: float = (float(j) / 32.0) * TAU
		outer_pts.append(Vector2(base_radius * 0.74, 0.0).rotated(angle))
	_core_outer_poly.polygon = outer_pts
	_core_outer_poly.color = Color(1.10, 1.10, 1.18, 0.95)
	core_area.add_child(_core_outer_poly)

	_core_inner_poly = Polygon2D.new()
	var inner_pts := PackedVector2Array()
	for j in range(24):
		var angle: float = (float(j) / 24.0) * TAU
		inner_pts.append(Vector2(base_radius * 0.44, 0.0).rotated(angle))
	_core_inner_poly.polygon = inner_pts
	var colors: Array = Palette.get_colors()
	_core_inner_poly.color = colors[ring_color_indices[0]] * 1.4
	core_area.add_child(_core_inner_poly)

func _build_rings():
	var colors: Array = Palette.get_colors()
	var current_inner: float = base_radius
	active_faces = NUM_FACES * num_layers
	ring_radii.clear()
	ring_rotations = [0.0, 0.0, 0.0]
	active_outer_ring_index = num_layers - 1

	for layer in range(num_layers):
		var thickness: float = LAYER_THICKNESS[layer] if layer < LAYER_THICKNESS.size() else 22.0
		var current_outer: float = current_inner + thickness
		ring_radii.append(Vector2(current_inner, current_outer))
		var c_idx: int = ring_color_indices[layer % ring_color_indices.size()]
		var ring_color: Color = colors[c_idx % colors.size()]
		var ring_node: Node2D = ring_nodes[layer]

		for i in range(NUM_FACES):
			var a0: float = float(i) * ROTATION_STEP + ANGLE_GAP * 0.5
			var a1: float = float(i + 1) * ROTATION_STEP - ANGLE_GAP * 0.5
			var p1: Vector2 = Vector2(current_inner, 0.0).rotated(a0)
			var p2: Vector2 = Vector2(current_outer, 0.0).rotated(a0)
			var p3: Vector2 = Vector2(current_outer, 0.0).rotated(a1)
			var p4: Vector2 = Vector2(current_inner, 0.0).rotated(a1)
			var midpoint: Vector2 = (p1 + p2 + p3 + p4) * 0.25

			var face_instance = face_scene.instantiate()
			face_instance.layer_index = layer
			face_instance.sector_index = i
			face_instance.color_index = c_idx
			face_instance.face_color = ring_color
			ring_node.add_child(face_instance)
			face_instance.position = midpoint
			face_instance.set_face_points_polygon([
				p1 - midpoint,
				p2 - midpoint,
				p3 - midpoint,
				p4 - midpoint
			])
			face_instance.add_to_group("faces")

			if layer == num_layers - 1 and i == 0:
				face_instance.set_focus(true)
			var ring_emp: float = [0.65, 0.78, 1.0][min(layer, 2)]
			face_instance.set_ring_emphasis(ring_emp)

			face_instance.face_destroyed.connect(_on_face_destroyed)
			face_instance.projectile_matched.connect(_on_face_projectile_matched)
			face_instance.projectile_mismatched.connect(_on_face_projectile_mismatched)
			face_instance.powerup_collected.connect(_on_face_powerup_collected)

		outer_radius = current_outer
		current_inner = current_outer + RING_GAP

func _process(_delta: float):
	# Use unscaled wall-clock delta so Slow-Mo never makes rotation sluggish
	var now_usec: int = Time.get_ticks_usec()
	var real_delta: float = clamp(float(now_usec - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now_usec

	# Underdamped spring rotation on outer ring ONLY
	var diff: float = target_outer_rot - outer_rot
	if abs(diff) > 0.002 or abs(outer_rot_vel) > 0.05:
		outer_rot_vel += diff * 900.0 * real_delta
		outer_rot_vel *= exp(-24.0 * real_delta)
		outer_rot += outer_rot_vel * real_delta
	else:
		outer_rot = target_outer_rot
		outer_rot_vel = 0.0

	ring_rotations[active_outer_ring_index] = outer_rot
	for i in range(min(num_layers, ring_nodes.size())):
		ring_nodes[i].rotation = ring_rotations[i]

	# Smooth recoil decay
	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, min(1.0, real_delta * 16.0))
	rings_root.position = _recoil_offset
	core_area.position = _recoil_offset * 0.5

	# Beat-synced shader pulse & core heartbeat
	var pulse: float = SynthEngine.get_beat_pulse()
	for ring_node in ring_nodes:
		for face in ring_node.get_children():
			if face.has_method("set_beat_pulse"):
				face.set_beat_pulse(pulse)

	if _core_outer_poly:
		var s: float = 1.0 + pulse * 0.14
		_core_outer_poly.scale = Vector2(s, s)
	if _core_inner_poly:
		var colors: Array = Palette.get_colors()
		var inner_c: Color = colors[ring_color_indices[0] % colors.size()]
		_core_inner_poly.color = inner_c * (1.06 + pulse * 0.22)
		var s2: float = 1.0 + pulse * 0.22
		_core_inner_poly.scale = Vector2(s2, s2)

func _unhandled_input(event: InputEvent):
	if get_tree().paused or not input_enabled:
		return

	if event.is_action_pressed("rotate_left"):
		rotate_outer(-1)
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed("rotate_right"):
		rotate_outer(1)
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed("shift_rings"):
		shift_rings()
		get_viewport().set_input_as_handled()
		return

	# Touch input (mobile)
	if event is InputEventScreenTouch:
		_last_touch_msec = Time.get_ticks_msec()
		var local_pos: Vector2 = to_local(get_canvas_transform().affine_inverse() * event.position)
		_handle_pointer_touch(event.index, local_pos, event.pressed)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_last_touch_msec = Time.get_ticks_msec()
		var local_pos: Vector2 = to_local(get_canvas_transform().affine_inverse() * event.position)
		_handle_pointer_drag(event.index, local_pos)
		get_viewport().set_input_as_handled()
	# Desktop mouse clicks (L = rotate CCW, R = rotate CW, Middle = shift rings; ignore touch-emulated mouse)
	elif event is InputEventMouseButton and event.pressed:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if Time.get_ticks_msec() - _last_touch_msec > 450:
			var local_pos: Vector2 = to_local(get_canvas_transform().affine_inverse() * event.position)
			if event.button_index == MOUSE_BUTTON_LEFT:
				rotate_outer(-1)
				pointer_feedback.emit(local_pos, "rotate")
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				rotate_outer(1)
				pointer_feedback.emit(local_pos, "rotate")
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_MIDDLE:
				shift_rings()
				pointer_feedback.emit(local_pos, "shift")
				get_viewport().set_input_as_handled()

func _handle_pointer_touch(pointer_id: int, local_pos: Vector2, pressed: bool):
	var center_radius: float = outer_radius * 1.18

	if pressed:
		if local_pos.length() <= center_radius:
			shift_rings()
			pointer_feedback.emit(local_pos, "shift")
			_active_pointers[pointer_id] = {"start": local_pos, "consumed": true}
		else:
			_active_pointers[pointer_id] = {"start": local_pos, "consumed": false}
	else:
		if _active_pointers.has(pointer_id):
			var state: Dictionary = _active_pointers[pointer_id]
			_active_pointers.erase(pointer_id)
			if not state["consumed"]:
				rotate_outer(-1 if state["start"].x < 0.0 else 1)
				pointer_feedback.emit(local_pos, "rotate")

func _handle_pointer_drag(pointer_id: int, local_pos: Vector2):
	if not _active_pointers.has(pointer_id):
		return
	var state: Dictionary = _active_pointers[pointer_id]
	if state["consumed"]:
		return
	var delta_vec: Vector2 = local_pos - state["start"]
	if abs(delta_vec.y) >= 64.0 and abs(delta_vec.y) > abs(delta_vec.x) * 1.4:
		state["consumed"] = true
		shift_rings()
		pointer_feedback.emit(local_pos, "shift")

## Returns the highest ring index (num_layers - 1 down to 0) that still has surviving faces.
func get_outermost_surviving_ring_index(exclude_face: Node = null) -> int:
	for layer in range(num_layers - 1, -1, -1):
		for f in ring_nodes[layer].get_children():
			if is_instance_valid(f) and not f.is_queued_for_deletion() and f != exclude_face:
				return layer
	return 0

## Snaps all rings cleanly back to 0 radians so gameplay starts flush with inner rings and sector rails.
func reset_rotation_snap() -> void:
	ring_rotations = [0.0, 0.0, 0.0]
	outer_rot = 0.0
	target_outer_rot = 0.0
	outer_rot_vel = 0.0
	active_outer_ring_index = get_outermost_surviving_ring_index()
	for i in range(min(num_layers, ring_nodes.size())):
		if is_instance_valid(ring_nodes[i]):
			ring_nodes[i].rotation = 0.0

## Rotates ONLY the currently outermost surviving ring by dir * 60 degrees.
func rotate_outer(dir: int):
	target_outer_rot += float(dir) * ROTATION_STEP
	SynthEngine.play_rotate_sfx()
	player_interacted.emit("rotate")

## Shifts ring colors radially Inside -> Outside: Ring0 -> Ring1 -> Ring2 -> Ring0.
func shift_rings():
	ring_color_indices = [ring_color_indices[2], ring_color_indices[0], ring_color_indices[1]]
	update_colors(true)
	SynthEngine.play_shift_sfx(ring_color_indices[2])
	rings_shifted.emit(get_outer_color())
	player_interacted.emit("shift")

func update_colors(with_ripple: bool = false):
	var colors: Array = Palette.get_colors()
	for layer in range(num_layers):
		var c_idx: int = ring_color_indices[layer % ring_color_indices.size()]
		var c: Color = colors[c_idx % colors.size()]
		var ring_node: Node2D = ring_nodes[layer]
		for face in ring_node.get_children():
			if is_instance_valid(face) and face.has_method("set_color"):
				face.set_color(c, c_idx)
				if with_ripple:
					face.flash(c.lightened(0.35), 0.16)
		if with_ripple:
			if _ring_tweens[layer] and _ring_tweens[layer].is_valid():
				_ring_tweens[layer].kill()
			var tw = create_tween()
			_ring_tweens[layer] = tw
			var delay: float = float(layer) * 0.03
			tw.tween_interval(delay)
			tw.tween_property(ring_node, "scale", Vector2(1.07, 1.07), 0.06)
			tw.tween_property(ring_node, "scale", Vector2.ONE, 0.12)

func get_outer_color() -> Color:
	var colors: Array = Palette.get_colors()
	return colors[ring_color_indices[active_outer_ring_index % ring_color_indices.size()] % colors.size()]

func get_all_faces() -> Array:
	var result: Array = []
	for ring_node in ring_nodes:
		for face in ring_node.get_children():
			if is_instance_valid(face) and not face.is_queued_for_deletion():
				result.append(face)
	return result

## Heals the most-damaged surviving face (excluding `exclude_face`) by `amount`.
func heal_most_damaged(amount: int, exclude_face: Node = null):
	if amount <= 0:
		return
	var best_face: Node = null
	var lowest_hp: int = 999
	for face in get_all_faces():
		if face == exclude_face:
			continue
		if face.face_health < face.max_health and face.face_health < lowest_hp:
			lowest_hp = face.face_health
			best_face = face
	if best_face and best_face.has_method("heal"):
		best_face.heal(amount)
		best_face.flash(Color.CYAN, 0.22)

func heal_all_faces():
	for face in get_all_faces():
		face.face_health = face.max_health
		face.update_visuals()
		face.flash(Color.CYAN, 0.25)

## Core Heal: fully restores all surviving faces strictly below the outermost surviving ring
## (never heals the outermost surviving ring). Returns the number of inner faces healed.
func heal_inner_rings() -> int:
	var outer_idx: int = get_outermost_surviving_ring_index()
	if outer_idx <= 0:
		return 0
	var healed_count: int = 0
	for ring_idx in range(outer_idx):
		if ring_idx >= ring_nodes.size():
			continue
		for face in ring_nodes[ring_idx].get_children():
			if is_instance_valid(face) and not face.is_queued_for_deletion():
				face.face_health = face.max_health
				face.update_visuals()
				face.flash(Color.CYAN, 0.25)
				healed_count += 1
	return healed_count

func pulse_recoil(dir: Vector2, strength: float = 6.0):
	_recoil_offset += dir.normalized() * strength

func _on_core_hit(area: Area2D):
	if not area.is_in_group("projectiles"):
		return
	if area.get_meta("consumed", false):
		return
	area.set_meta("consumed", true)
	area.queue_free()
	game_over.emit()

func _ensure_input_actions():
	# Strip any legacy mouse-button bindings from rotate_left/rotate_right so left-clicks
	# are handled exclusively by _handle_pointer_touch (center shift vs side rotate).
	for action_name in ["rotate_left", "rotate_right"]:
		if InputMap.has_action(action_name):
			for ev in InputMap.action_get_events(action_name).duplicate():
				if ev is InputEventMouseButton:
					InputMap.action_erase_event(action_name, ev)
	if not InputMap.has_action("shift_rings"):
		InputMap.add_action("shift_rings")
		for keycode in [KEY_SPACE, KEY_W, KEY_UP]:
			var ev := InputEventKey.new()
			ev.keycode = keycode
			InputMap.action_add_event("shift_rings", ev)

func _on_face_destroyed(face):
	var was_focus: bool = face.is_focus
	face.queue_free()
	active_faces = max(0, active_faces - 1)

	var new_outer_idx: int = get_outermost_surviving_ring_index(face)
	if new_outer_idx != active_outer_ring_index:
		ring_rotations[active_outer_ring_index] = outer_rot
		active_outer_ring_index = new_outer_idx
		outer_rot = ring_rotations[active_outer_ring_index]
		target_outer_rot = outer_rot
		outer_rot_vel = 0.0
		for f in ring_nodes[active_outer_ring_index].get_children():
			if is_instance_valid(f) and not f.is_queued_for_deletion() and f != face and f.has_method("set_ring_emphasis"):
				f.set_ring_emphasis(1.0)

	# Promote next surviving outermost-ring face to Focus if needed
	var has_focus_on_outer: bool = false
	for f in ring_nodes[active_outer_ring_index].get_children():
		if is_instance_valid(f) and not f.is_queued_for_deletion() and f != face and f.is_focus:
			has_focus_on_outer = true
			break
	if was_focus or not has_focus_on_outer:
		for candidate in ring_nodes[active_outer_ring_index].get_children():
			if is_instance_valid(candidate) and not candidate.is_queued_for_deletion() and candidate != face:
				candidate.set_focus(true)
				break

	# Trigger danger tension audio if inner ring has a breach
	var inner_count: int = 0
	for f in ring_nodes[0].get_children():
		if is_instance_valid(f) and not f.is_queued_for_deletion() and f != face:
			inner_count += 1
	SynthEngine.set_danger(inner_count < NUM_FACES)

func _on_face_projectile_matched(face, is_focus: bool):
	pulse_recoil(-face.global_position.normalized(), 5.5 if is_focus else 3.0)
	projectile_matched.emit(face, is_focus)

func _on_face_projectile_mismatched(face, damage: int):
	pulse_recoil(-face.global_position.normalized(), 9.0)
	projectile_mismatched.emit(face, damage)

func _on_face_powerup_collected(powerup_type: String, hit_pos: Vector2):
	powerup_collected.emit(powerup_type, hit_pos)
