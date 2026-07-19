class_name YpresUnit
extends CharacterBody3D
## WWI unit: rifles, MG, guns, tanks, gas teams, biplanes.

signal died(unit)
signal cry(unit, text: String)
signal fired(unit, target, kind: String)

var side: String = "allies"
var kind: String = "infantry"
var display_name: String = ""
var max_hp: float = 100.0
var hp: float = 100.0
var damage: float = 10.0
var attack_range: float = 20.0
var attack_cd: float = 1.0
var move_speed: float = 5.0
var radius: float = 0.5
var armor: float = 0.0
var cover_use: float = 1.0
var wire_factor: float = 0.3
var projectile_kind: String = "bullet"
var splash: float = 0.0
var crush_wire: bool = false
var flying: bool = false
var fly_height: float = 0.0
var gas_radius: float = 0.0

var selected: bool = false
var order: String = "idle"
var move_target: Vector3 = Vector3.ZERO
var attack_target = null
var _attack_timer: float = 0.0
var _anim_t: float = 0.0
var _alive: bool = true
var _spawn_pos: Vector3 = Vector3.ZERO
var _vel_smooth: Vector3 = Vector3.ZERO
var _moving: bool = false
var _suppressed: float = 0.0
var _gas_dot: float = 0.0

var battlefield = null
var world = null

var _visual: Node3D
var _select_ring: MeshInstance3D
var _hp_bar: MeshInstance3D
var _cry_label: Label3D
var _cry_timer: float = 0.0
var _prop: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _tracks: Node3D
var _barrel: Node3D
var _variant: float = 0.5
var _muzzle_flash: MeshInstance3D
var _muzzle_t: float = 0.0

const Defs = preload("res://scripts/unit_defs.gd")
const Visuals = preload("res://scripts/unit_visuals.gd")


func setup(p_side: String, p_kind: String, pos: Vector3, p_name: String = "") -> void:
	side = p_side
	kind = p_kind
	var def: Dictionary = Defs.get_def(kind)
	display_name = p_name if p_name != "" else str(def.get("label", kind))
	max_hp = float(def["hp"])
	hp = max_hp
	damage = float(def["damage"])
	attack_range = float(def["range"])
	attack_cd = float(def["attack_cd"])
	move_speed = float(def["speed"])
	radius = float(def["radius"])
	armor = float(def.get("armor", 0.0))
	cover_use = float(def.get("cover_use", 1.0))
	wire_factor = float(def.get("wire_factor", 0.3))
	projectile_kind = str(def.get("projectile", "bullet"))
	splash = float(def.get("splash", 0.0))
	crush_wire = bool(def.get("crush_wire", false))
	flying = bool(def.get("flying", false))
	fly_height = float(def.get("fly_height", 0.0))
	gas_radius = float(def.get("gas_radius", 0.0))
	_spawn_pos = pos
	_anim_t = randf() * TAU
	_variant = randf()
	_build_visual()
	collision_layer = 2
	collision_mask = 1 | 2
	if flying:
		collision_mask = 0
		collision_layer = 0
	# physics body
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	col.position.y = radius if not flying else 0.0
	add_child(col)


func place(pos: Vector3) -> void:
	_spawn_pos = pos
	if is_inside_tree():
		global_position = pos
		if flying:
			global_position.y = fly_height
	else:
		position = pos


func _enter_tree() -> void:
	global_position = _spawn_pos
	if flying:
		global_position.y = fly_height


func _mat(c: Color) -> StandardMaterial3D:
	return Visuals.mat(c)


func _count_meshes(n: Node) -> int:
	var c := 0
	if n is MeshInstance3D:
		c = 1
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


func _build_visual() -> void:
	# Call static builder on the preloaded script (web-safe).
	var built: Dictionary = Visuals.build(kind, side, _variant)
	_visual = built["root"] as Node3D
	if _visual == null:
		push_error("YpresUnit: visual root missing for %s" % kind)
		_visual = Node3D.new()
	add_child(_visual)
	# RTS camera is high — scale models so helmets/tracks/wings actually read
	var sc := 1.55
	if kind == "tank":
		sc = 1.7
	elif kind == "biplane":
		sc = 1.65
	elif kind == "artillery":
		sc = 1.5
	elif kind == "mg":
		sc = 1.45
	_visual.scale = Vector3(sc, sc, sc)
	var limbs: Dictionary = built.get("limbs", {})
	_leg_l = limbs.get("leg_l")
	_leg_r = limbs.get("leg_r")
	_arm_l = limbs.get("arm_l")
	_arm_r = limbs.get("arm_r")
	_prop = limbs.get("prop")
	_tracks = limbs.get("tracks")
	_barrel = limbs.get("barrel")
	# Fail-loud if detailed mesh tree did not attach (old box pack / broken export)
	var meshes := _count_meshes(_visual)
	if meshes < 8:
		push_warning("YpresUnit %s only has %d meshes — expected detailed model" % [kind, meshes])

	# muzzle flash (hidden)
	_muzzle_flash = MeshInstance3D.new()
	var flash := SphereMesh.new()
	flash.radius = 0.18
	_muzzle_flash.mesh = flash
	var fm := Visuals.mat(Color(1.0, 0.85, 0.35), 0.3, 0.0, 2.5)
	_muzzle_flash.material_override = fm
	_muzzle_flash.visible = false
	_muzzle_flash.position = Vector3(0.6, 1.2, 0) if kind != "biplane" else Vector3(0.8, 0.2, 0)
	if kind == "tank":
		_muzzle_flash.position = Vector3(1.2, 1.05, 1.0)
	elif kind == "artillery":
		_muzzle_flash.position = Vector3(2.2, 1.1, 0)
	elif kind == "mg":
		_muzzle_flash.position = Vector3(0.9, 0.9, 0)
	_visual.add_child(_muzzle_flash)

	_select_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = radius + 0.15
	tor.outer_radius = radius + 0.4
	_select_ring.mesh = tor
	_select_ring.position = Vector3(0, 0.05, 0)
	var rm := Visuals.mat(Color(0.95, 0.85, 0.3, 0.85), 0.4)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_select_ring.material_override = rm
	_select_ring.visible = false
	add_child(_select_ring)

	_hp_bar = MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(1.25, 0.09, 0.09)
	_hp_bar.mesh = bar
	var hp_y := 2.15
	if flying:
		hp_y = 1.1
	elif kind == "tank":
		hp_y = 2.45
	elif kind == "artillery":
		hp_y = 1.85
	_hp_bar.position = Vector3(0, hp_y, 0)
	_hp_bar.material_override = Visuals.mat(Color(0.3, 0.75, 0.3))
	add_child(_hp_bar)

	_cry_label = Label3D.new()
	_cry_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cry_label.font_size = 32
	_cry_label.modulate = Color(0.98, 0.92, 0.7) if side == "allies" else Color(0.85, 0.95, 0.8)
	_cry_label.outline_modulate = Color(0.05, 0.05, 0.04)
	_cry_label.position = Vector3(0, hp_y + 0.45, 0)
	_cry_label.visible = false
	_cry_label.outline_size = 10
	_cry_label.no_depth_test = true
	add_child(_cry_label)


func set_selected(on: bool) -> void:
	selected = on
	if _select_ring:
		_select_ring.visible = on


func is_alive() -> bool:
	return _alive and hp > 0.0


func get_strength() -> float:
	return hp if _alive else 0.0


func show_cry(text: String) -> void:
	if text == "" or _cry_label == null:
		return
	_cry_label.text = text
	_cry_label.visible = true
	_cry_timer = 2.2 if text.length() > 14 else 1.2
	cry.emit(self, text)


func issue_move(target: Vector3) -> void:
	if not _alive:
		return
	order = "move"
	move_target = target
	attack_target = null


func issue_attack_move(target: Vector3) -> void:
	if not _alive:
		return
	order = "attack_move"
	move_target = target
	attack_target = null


func issue_attack(target) -> void:
	if not _alive or target == null or not target.is_alive():
		return
	order = "attack"
	attack_target = target


func issue_hold() -> void:
	order = "hold"
	attack_target = null


func issue_stop() -> void:
	order = "idle"
	attack_target = null


func apply_suppression(amount: float) -> void:
	_suppressed = clampf(_suppressed + amount, 0.0, 1.5)


func apply_gas(dps: float) -> void:
	_gas_dot = maxf(_gas_dot, dps)


func take_damage(amount: float, from = null, is_splash: bool = false) -> void:
	if not _alive:
		return
	var cover := 0.0
	if battlefield and not flying:
		cover = battlefield.cover_at(global_position, side) * cover_use
	# armor vs small arms
	var arm := armor
	if from and from.projectile_kind == "shell":
		arm *= 0.35
	if from and from.kind == "mg" and kind == "tank":
		arm = maxf(arm, 0.85)
	var mult := (1.0 - cover * 0.75) * (1.0 - arm)
	if is_splash:
		mult *= 0.85
	if _suppressed > 0.3:
		mult *= 1.1 # heads down but shells still kill
	hp -= amount * mult
	_update_hp_bar()
	if from and from.kind in ["artillery", "mg"]:
		apply_suppression(0.15 if from.kind == "mg" else 0.45)
	if hp <= 0.0:
		_die()


func _update_hp_bar() -> void:
	if _hp_bar == null:
		return
	var t := clampf(hp / max_hp, 0.0, 1.0)
	_hp_bar.scale.x = maxf(t, 0.05)
	var m := _hp_bar.material_override as StandardMaterial3D
	if m:
		m.albedo_color = Color(0.75, 0.2, 0.15).lerp(Color(0.3, 0.75, 0.3), t)


func _die() -> void:
	_alive = false
	order = "idle"
	set_selected(false)
	var am = _audio()
	if am:
		am.play_death(kind)
	died.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.2, 0.08, 0.2), 0.45)
	if not flying:
		tw.parallel().tween_property(self, "global_position:y", global_position.y - 0.35, 0.45)
	tw.tween_callback(queue_free)


func _audio():
	var tree := get_tree()
	if tree == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


func _physics_process(delta: float) -> void:
	if not _alive:
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_suppressed = maxf(0.0, _suppressed - delta * 0.35)
	if _gas_dot > 0.0:
		take_damage(_gas_dot * delta, null, true)
		_gas_dot = maxf(0.0, _gas_dot - delta * 2.0)
	if _cry_timer > 0.0:
		_cry_timer -= delta
		if _cry_timer <= 0.0 and _cry_label:
			_cry_label.visible = false

	if flying:
		_fly_process(delta)
		return

	var desired := Vector3.ZERO
	match order:
		"move", "attack_move":
			desired = _steer_to(move_target)
			if global_position.distance_to(move_target) < 1.2:
				if order == "move":
					order = "idle"
					desired = Vector3.ZERO
				else:
					_acquire_local()
		"attack":
			if attack_target == null or not is_instance_valid(attack_target) or not attack_target.is_alive():
				order = "hold"
				attack_target = null
			else:
				var d: float = global_position.distance_to(attack_target.global_position)
				if d > attack_range * 0.92:
					desired = _steer_to(attack_target.global_position)
				else:
					desired = Vector3.ZERO
					_try_fire(attack_target)
		"hold", "idle":
			desired = Vector3.ZERO
			_acquire_local()

	# separation
	var sep := Vector3.ZERO
	for i in range(get_slide_collision_count()):
		var c := get_slide_collision(i)
		var n := c.get_normal()
		n.y = 0.0
		sep += n
	if sep.length() > 0.01:
		desired += sep.normalized() * move_speed * 0.3

	var spd_mul := 1.0
	if battlefield:
		spd_mul = battlefield.speed_multiplier(global_position, kind, crush_wire)
	if _suppressed > 0.4:
		spd_mul *= 0.55

	_vel_smooth = _vel_smooth.lerp(desired * spd_mul, clampf(delta * 7.0, 0.0, 1.0))
	velocity.x = _vel_smooth.x
	velocity.z = _vel_smooth.z
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	if battlefield:
		global_position = battlefield.clamp_pos(global_position)

	_moving = Vector2(velocity.x, velocity.z).length() > 0.35
	_anim_t += delta * (10.0 if _moving else 2.8)
	_animate_limbs(delta)

	var face := _vel_smooth
	if order == "attack" and attack_target and is_instance_valid(attack_target):
		face = attack_target.global_position - global_position
	face.y = 0.0
	if face.length() > 0.15:
		look_at(global_position + face.normalized(), Vector3.UP)
		rotation.x = 0.0
		rotation.z = 0.0


func _animate_limbs(delta: float) -> void:
	if _muzzle_t > 0.0:
		_muzzle_t -= delta
		if _muzzle_flash:
			_muzzle_flash.visible = _muzzle_t > 0.0
			_muzzle_flash.scale = Vector3.ONE * (0.6 + _muzzle_t * 4.0)
	elif _muzzle_flash:
		_muzzle_flash.visible = false
	if kind == "tank":
		if _tracks and _moving:
			_tracks.rotate_z(delta * 2.5 * signf(_vel_smooth.length()))
		if _visual:
			_visual.position.y = absf(sin(_anim_t * 1.2)) * (0.03 if _moving else 0.01)
		return
	if kind == "artillery" or kind == "mg":
		if _barrel and attack_target and is_instance_valid(attack_target):
			var to: Vector3 = attack_target.global_position - global_position
			to.y = 0.0
			if to.length() > 0.2:
				# subtle aim
				pass
		return
	# infantry limbs
	var swing := sin(_anim_t) * (0.65 if _moving else 0.06)
	if _leg_l:
		_leg_l.rotation.x = swing
	if _leg_r:
		_leg_r.rotation.x = -swing
	if _arm_l:
		_arm_l.rotation.x = -swing * 0.55
	if _arm_r:
		_arm_r.rotation.x = swing * 0.45 if _moving else -0.15
	if _visual:
		_visual.position.y = absf(sin(_anim_t * 2.0)) * (0.035 if _moving else 0.01)


func _flash_muzzle() -> void:
	_muzzle_t = 0.08
	if _muzzle_flash:
		_muzzle_flash.visible = true


func _fly_process(delta: float) -> void:
	_anim_t += delta * 12.0
	if _muzzle_t > 0.0:
		_muzzle_t -= delta
		if _muzzle_flash:
			_muzzle_flash.visible = _muzzle_t > 0.0
	elif _muzzle_flash:
		_muzzle_flash.visible = false
	if _prop:
		_prop.rotate_x(delta * 32.0)
	if _visual:
		_visual.position.y = sin(_anim_t * 0.8) * 0.08
		_visual.rotation.z = sin(_anim_t * 0.5) * 0.04
	# patrol / attack orbit
	if order == "idle" or order == "hold":
		move_target = Vector3(sin(_anim_t * 0.15) * 40.0, fly_height, cos(_anim_t * 0.12) * 25.0 + (12.0 if side == "allies" else -12.0))
		order = "attack_move"
	var to := move_target - global_position
	to.y = 0.0
	if to.length() < 3.0 and order == "attack_move":
		# new pass over enemy lines
		var ez := -22.0 if side == "allies" else 22.0
		move_target = Vector3(randf_range(-40, 40), fly_height, ez + randf_range(-8, 8))
	var dir := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
	global_position += dir * move_speed * delta
	global_position.y = fly_height
	if dir.length() > 0.1:
		look_at(global_position + dir, Vector3.UP)
	_acquire_local()
	if attack_target and is_instance_valid(attack_target) and attack_target.is_alive():
		if global_position.distance_to(attack_target.global_position) < attack_range:
			_try_fire(attack_target)


func _steer_to(target: Vector3) -> Vector3:
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 0.25:
		return Vector3.ZERO
	var speed := move_speed
	if dist < 3.0:
		speed *= dist / 3.0
	return to.normalized() * speed


func _acquire_local() -> void:
	if world == null or _attack_timer > 0.05:
		return
	if order == "move":
		return
	var best = null
	var best_d := attack_range
	for u in world.units:
		if not u.is_alive() or u.side == side:
			continue
		var d: float = global_position.distance_to(u.global_position)
		# flying targets harder for ground except AA-ish MG/arty partial
		if u.flying and kind not in ["mg", "biplane"]:
			continue
		if not flying and u.flying:
			if kind != "mg":
				continue
			d *= 1.2
		if d < best_d:
			best_d = d
			best = u
	if best:
		attack_target = best
		if order == "idle" or order == "hold" or order == "attack_move":
			_try_fire(best)


func _try_fire(target) -> void:
	if _attack_timer > 0.0 or not target.is_alive():
		return
	if global_position.distance_to(target.global_position) > attack_range + 0.5:
		return
	if _suppressed > 0.9 and kind != "artillery" and kind != "tank":
		return # pinned
	_attack_timer = attack_cd * randf_range(0.9, 1.1)
	if kind == "gas":
		_release_gas(target.global_position)
		return
	_flash_muzzle()
	fired.emit(self, target, projectile_kind)
	var am = _audio()
	if am:
		am.play_fire(kind)
		# more speech during fight
		var cry_chance := 0.32 if kind in ["infantry", "officer"] else 0.18
		var cry_t: String = am.random_cry(side)
		if cry_t != "" and randf() < cry_chance:
			show_cry(cry_t)
			am.play_speech(side, cry_t)
	var dmg := damage * randf_range(0.85, 1.15)
	if kind == "artillery":
		_shell_impact(target.global_position, dmg)
	else:
		target.take_damage(dmg, self)
		if splash > 0.0 and world:
			for u in world.units:
				if u != target and u.is_alive() and u.global_position.distance_to(target.global_position) < splash:
					u.take_damage(dmg * 0.35, self, true)


func _shell_impact(pos: Vector3, dmg: float) -> void:
	if world == null:
		return
	# slight scatter
	var impact := pos + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
	if battlefield and randf() < 0.35:
		battlefield.add_crater(impact)
	for u in world.units:
		if not u.is_alive():
			continue
		var d: float = u.global_position.distance_to(impact)
		var rad := maxf(splash, 6.0)
		if d < rad:
			var falloff := 1.0 - d / rad
			u.take_damage(dmg * falloff, self, true)
			u.apply_suppression(0.5 * falloff)
	var am = _audio()
	if am:
		am.play_explosion()


func _release_gas(aim: Vector3) -> void:
	if world and world.has_method("spawn_gas"):
		var dir := aim - global_position
		dir.y = 0.0
		if dir.length() < 0.1:
			dir = Vector3(0, 0, -1 if side == "allies" else 1)
		world.spawn_gas(global_position + dir.normalized() * 6.0, side, gas_radius)
	var am = _audio()
	if am:
		am.play_gas()
		var gline := "Gas! Gas!" if side == "allies" else "Gasangriff!"
		show_cry(gline)
		am.play_speech(side, gline)
