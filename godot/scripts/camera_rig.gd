class_name YpresCameraRig
extends Node3D
## RTS camera with cinematic FOV/shake/dutch for self-play director.

signal ground_clicked(pos: Vector3, shift: bool)
signal unit_clicked(unit, shift: bool)

@export var move_speed: float = 32.0
@export var zoom_min: float = 14.0
@export var zoom_max: float = 100.0
@export var pitch_min: float = -78.0
@export var pitch_max: float = -20.0

var _cam: Camera3D
var _distance: float = 42.0
var _yaw: float = 0.0
var _pitch: float = -46.0
var _target_pos: Vector3 = Vector3(0, 0, 10)
var _smooth_pos: Vector3 = Vector3(0, 0, 10)
var _smooth_dist: float = 42.0
var _touches: Dictionary = {}
var _dragging_pan: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _orbiting: bool = false
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 0.0
var _was_tap: bool = false
var cinematic_mode: bool = false
var _yaw_target: float = 0.0
var _pitch_target: float = -50.0
var _cine_lerp: float = 3.2
var _fov_target: float = 42.0
var _roll: float = 0.0
var _roll_target: float = 0.0
var _shake: float = 0.0
var _look_height: float = 1.0


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 42.0
	_cam.near = 0.3
	_cam.far = 450.0
	add_child(_cam)
	_smooth_pos = _target_pos
	_smooth_dist = _distance
	_yaw_target = _yaw
	_pitch_target = _pitch
	_apply_camera()


func focus_on(world_pos: Vector3) -> void:
	_target_pos = world_pos


func cine_look(world_pos: Vector3, dist: float, yaw_deg: float, pitch_deg: float, delta: float, fov: float = -1.0, roll_deg: float = 0.0, look_h: float = 1.0) -> void:
	_target_pos = world_pos
	_distance = clampf(dist, zoom_min, zoom_max)
	_yaw_target = yaw_deg
	_pitch_target = clampf(pitch_deg, pitch_min, pitch_max)
	if fov > 0.0:
		_fov_target = clampf(fov, 24.0, 70.0)
	_roll_target = clampf(roll_deg, -12.0, 12.0)
	_look_height = look_h
	var k := clampf(delta * _cine_lerp, 0.0, 1.0)
	_yaw = lerpf(_yaw, _yaw_target, k)
	_pitch = lerpf(_pitch, _pitch_target, k)
	_roll = lerpf(_roll, _roll_target, clampf(delta * 2.5, 0.0, 1.0))


func cine_cut(world_pos: Vector3, dist: float, yaw_deg: float, pitch_deg: float, fov: float = 42.0, roll_deg: float = 0.0) -> void:
	_target_pos = world_pos
	_smooth_pos = world_pos
	_distance = clampf(dist, zoom_min, zoom_max)
	_smooth_dist = _distance
	_yaw = yaw_deg
	_yaw_target = yaw_deg
	_pitch = clampf(pitch_deg, pitch_min, pitch_max)
	_pitch_target = _pitch
	_fov_target = fov
	if _cam:
		_cam.fov = fov
	_roll = roll_deg
	_roll_target = roll_deg
	_apply_camera()


func set_cine_lerp(speed: float) -> void:
	_cine_lerp = clampf(speed, 0.8, 14.0)


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	if not cinematic_mode:
		_handle_keyboard(delta)
		_roll = lerpf(_roll, 0.0, clampf(delta * 4.0, 0, 1))
	var pos_k := 4.0 if cinematic_mode else 6.0
	var dist_k := 4.2 if cinematic_mode else 8.0
	_smooth_pos = _smooth_pos.lerp(_target_pos, clampf(delta * pos_k, 0.0, 1.0))
	_smooth_dist = lerpf(_smooth_dist, _distance, clampf(delta * dist_k, 0.0, 1.0))
	if cinematic_mode and _cam:
		var breathe := sin(Time.get_ticks_msec() * 0.001) * 0.8
		_cam.fov = lerpf(_cam.fov, _fov_target + breathe, clampf(delta * 2.0, 0, 1))
	elif _cam:
		_cam.fov = lerpf(_cam.fov, 42.0, clampf(delta * 3.0, 0, 1))
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.5)
	_apply_camera()


func _apply_camera() -> void:
	var pitch_r := deg_to_rad(_pitch)
	var yaw_r := deg_to_rad(_yaw)
	var offset := Vector3(
		cos(pitch_r) * sin(yaw_r),
		-sin(pitch_r),
		cos(pitch_r) * cos(yaw_r)
	) * _smooth_dist
	var shake_off := Vector3.ZERO
	if _shake > 0.05:
		shake_off = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.3
	_cam.global_position = _smooth_pos + offset + shake_off
	_cam.look_at(_smooth_pos + Vector3(0, _look_height, 0), Vector3.UP)
	if absf(_roll) > 0.05:
		_cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(_roll))


func _handle_keyboard(delta: float) -> void:
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if v != Vector3.ZERO:
		v = v.normalized()
		var forward := Vector3(sin(deg_to_rad(_yaw)), 0, cos(deg_to_rad(_yaw)))
		var right := Vector3(forward.z, 0, -forward.x)
		_target_pos += (right * v.x + forward * -v.z) * move_speed * delta
		_clamp_target()


func _clamp_target() -> void:
	_target_pos.x = clampf(_target_pos.x, -60.0, 60.0)
	_target_pos.z = clampf(_target_pos.z, -55.0, 55.0)
	_target_pos.y = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if cinematic_mode:
		if event is InputEventMouseButton:
			var mb0 := event as InputEventMouseButton
			if mb0.pressed and mb0.button_index == MOUSE_BUTTON_WHEEL_UP:
				_distance = clampf(_distance - 2.5, zoom_min, zoom_max)
			elif mb0.pressed and mb0.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_distance = clampf(_distance + 2.5, zoom_min, zoom_max)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = clampf(_distance - 3.5, zoom_min, zoom_max)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = clampf(_distance + 3.5, zoom_min, zoom_max)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_on_pointer_down(mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_on_pointer_up(mb.position)
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			_yaw -= mm.relative.x * 0.25
			_pitch = clampf(_pitch - mm.relative.y * 0.2, pitch_min, pitch_max)
		elif _dragging_pan:
			_pan_from_screen_delta(mm.relative)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_on_pointer_down(st.position)
			elif _touches.size() == 2:
				_dragging_pan = false
				var pts: Array = _touches.values()
				_pinch_start_dist = pts[0].distance_to(pts[1])
				_pinch_start_zoom = _distance
		else:
			if _touches.size() == 1:
				_on_pointer_up(st.position)
			_touches.erase(st.index)
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var pts2: Array = _touches.values()
			var d: float = pts2[0].distance_to(pts2[1])
			if _pinch_start_dist > 1.0:
				_distance = clampf(_pinch_start_zoom * (_pinch_start_dist / maxf(d, 1.0)), zoom_min, zoom_max)
			_yaw -= sd.relative.x * 0.12
			_pitch = clampf(_pitch - sd.relative.y * 0.1, pitch_min, pitch_max)
		elif _dragging_pan:
			_pan_from_screen_delta(sd.relative)


func _pan_from_screen_delta(rel: Vector2) -> void:
	var scale: float = _smooth_dist * 0.0025
	var forward := Vector3(sin(deg_to_rad(_yaw)), 0, cos(deg_to_rad(_yaw)))
	var right := Vector3(forward.z, 0, -forward.x)
	_target_pos += (-right * rel.x + forward * rel.y) * scale
	_clamp_target()


func _on_pointer_down(screen_pos: Vector2) -> void:
	_drag_start = screen_pos
	_dragging_pan = true
	_was_tap = true


func _on_pointer_up(screen_pos: Vector2) -> void:
	var moved: float = screen_pos.distance_to(_drag_start)
	_dragging_pan = false
	if moved < 14.0 and _was_tap:
		_handle_tap(screen_pos)
	_was_tap = false


func _handle_tap(screen_pos: Vector2) -> void:
	var shift := Input.is_key_pressed(KEY_SHIFT)
	var result := _raycast(screen_pos)
	if result.is_empty():
		return
	var collider = result.get("collider")
	var n: Node = collider
	while n:
		if n.get_script() != null and n.has_method("is_alive") and n.has_method("issue_move"):
			unit_clicked.emit(n, shift)
			return
		n = n.get_parent()
	var pos: Vector3 = result.get("position", Vector3.ZERO)
	pos.y = 0.0
	ground_clicked.emit(pos, shift)


func _raycast(screen_pos: Vector2) -> Dictionary:
	if _cam == null:
		return {}
	var from := _cam.project_ray_origin(screen_pos)
	var dir := _cam.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 500.0)
	q.collision_mask = 1 | 2
	return space.intersect_ray(q)
