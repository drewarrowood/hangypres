class_name YpresWorld
extends Node3D
## Battle logic: phases, orders, gas clouds, victory.

signal selection_changed(units: Array)
signal strength_changed(allies: float, german: float)
signal battle_log(text: String)
signal victory(side: String, reason: String)
signal unit_count_changed(allies_n: int, german_n: int)
signal phase_changed(phase: String, detail: String)
signal unit_fallen(side: String, kind: String, pos: Vector3, display_name: String)

const PHASE_BOMBARD := "bombard"
const PHASE_ASSAULT := "assault"
const PHASE_BATTLE := "battle"

const UnitScript = preload("res://scripts/unit.gd")

var scenario: Dictionary = {}
var units: Array = []
var selected: Array = []
var battlefield = null
var learning_ai = null
var control_mode: String = "human" ## human | selfplay
var player_side: String = "allies"
var paused: bool = true
var game_over: bool = false
var elapsed: float = 0.0
var time_scale: float = 1.0
var time_limit: float = 720.0
var phase: String = PHASE_BOMBARD
var phase_time: float = 0.0
var bombard_seconds: float = 22.0
var assault_seconds: float = 18.0
var hold_need: float = 24.0
var collapse_frac: float = 0.3
var _hold_allies: float = 0.0
var _hold_german: float = 0.0
var _start_str: Dictionary = {"allies": 1.0, "german": 1.0}
var gas_clouds: Array = [] ## {pos, side, radius, life, dps}
var _allies_root: Node3D
var _german_root: Node3D
var _fx_root: Node3D


func setup(scen: Dictionary) -> void:
	scenario = scen
	player_side = str(scen.get("player_side", "allies"))
	var ph: Dictionary = scen.get("phases", {})
	bombard_seconds = float(ph.get("bombard_seconds", 22))
	assault_seconds = float(ph.get("assault_seconds", 18))
	var vic: Dictionary = scen.get("victory", {})
	hold_need = float(vic.get("hold_enemy_trench_seconds", 24))
	collapse_frac = float(vic.get("enemy_strength_collapse", 0.3))
	time_limit = float(vic.get("time_limit_seconds", 720))
	# clear old
	for u in units:
		if is_instance_valid(u):
			u.queue_free()
	units.clear()
	selected.clear()
	gas_clouds.clear()
	game_over = false
	elapsed = 0.0
	phase = PHASE_BOMBARD
	phase_time = 0.0
	_hold_allies = 0.0
	_hold_german = 0.0
	if _allies_root:
		_allies_root.queue_free()
	if _german_root:
		_german_root.queue_free()
	if _fx_root:
		_fx_root.queue_free()
	_allies_root = Node3D.new()
	_allies_root.name = "Allies"
	add_child(_allies_root)
	_german_root = Node3D.new()
	_german_root.name = "German"
	add_child(_german_root)
	_fx_root = Node3D.new()
	_fx_root.name = "FX"
	add_child(_fx_root)
	_spawn_side("allies", scen.get("allies", {}))
	_spawn_side("german", scen.get("german", {}))
	_start_str = {"allies": total_strength("allies"), "german": total_strength("german")}
	_emit_strength()
	phase_changed.emit(phase, "Preliminary bombardment — guns open")
	battle_log.emit("Ypres Salient, 1917. Guns begin the conversation.")


func restart_battle() -> void:
	setup(scenario)
	if control_mode == "selfplay" and learning_ai:
		learning_ai.begin_selfplay()


func _spawn_side(side: String, data: Dictionary) -> void:
	var parent: Node3D = _allies_root if side == "allies" else _german_root
	for group in data.get("units", []):
		var kind: String = str(group.get("kind", "infantry"))
		var count: int = int(group.get("count", 1))
		var off: Array = group.get("offset", [0, 0])
		var base := Vector3(float(off[0]), 0.0, float(off[1]))
		var uname: String = str(group.get("name", ""))
		var form: String = str(group.get("formation", "line"))
		for i in range(count):
			var u = UnitScript.new()
			var pos := base + _spawn_slot(i, count, form)
			pos.y = 0.0
			if battlefield:
				pos = battlefield.clamp_pos(pos)
			var nm := uname if (uname != "" and i == 0) else ""
			u.setup(side, kind, pos, nm)
			u.battlefield = battlefield
			u.world = self
			u.died.connect(_on_unit_died)
			u.cry.connect(_on_unit_cry)
			u.fired.connect(_on_unit_fired)
			parent.add_child(u)
			u.place(pos)
			units.append(u)


func _spawn_slot(i: int, n: int, form: String) -> Vector3:
	match form:
		"column":
			return Vector3((float(i % 2) - 0.5) * 1.6, 0.0, float(i) * 1.4)
		_:
			return Vector3((float(i) - float(n) * 0.5) * 2.1, 0.0, float(i % 3) * 1.1)


func _on_unit_died(u) -> void:
	if selected.has(u):
		selected.erase(u)
		selection_changed.emit(selected.duplicate())
	var death_pos: Vector3 = u.global_position if is_instance_valid(u) else Vector3.ZERO
	var side: String = u.side
	var kind: String = u.kind
	var dname: String = u.display_name
	units.erase(u)
	_emit_strength()
	unit_fallen.emit(side, kind, death_pos, dname)
	if side == "german":
		battle_log.emit("German %s knocked out." % dname)
	else:
		battle_log.emit("Allied %s down!" % dname)


func _on_unit_cry(u, text: String) -> void:
	if text == "":
		return
	var chance := 0.5 if control_mode == "selfplay" else 0.3
	if text.length() > 12:
		chance += 0.2
	if randf() < chance:
		var lang := "Tommy" if u.side == "allies" else "Feldgrau"
		battle_log.emit("%s %s: «%s»" % [lang, u.display_name, text])


func _on_unit_fired(_u, _t, kind: String) -> void:
	# muzzle flash / tracer could go here
	pass


func spawn_gas(pos: Vector3, side: String, radius: float) -> void:
	gas_clouds.append({
		"pos": pos,
		"side": side,
		"radius": radius,
		"life": 16.0,
		"dps": 14.0,
	})
	battle_log.emit("Gas cloud released — wind carrying it across the Salient.")
	# visual blob
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius * 0.55
	sph.height = radius * 0.9
	mi.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.55, 0.28, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.4, 0.1)
	mat.emission_energy_multiplier = 0.4
	mi.material_override = mat
	mi.position = pos + Vector3(0, 1.2, 0)
	_fx_root.add_child(mi)
	mi.set_meta("gas_visual", true)


func _process_gas(delta: float) -> void:
	if battlefield == null:
		return
	var wind: Vector3 = battlefield.wind
	var i := 0
	while i < gas_clouds.size():
		var g: Dictionary = gas_clouds[i]
		g["life"] = float(g["life"]) - delta
		g["pos"] = g["pos"] + wind * 6.0 * delta
		g["radius"] = float(g["radius"]) + delta * 0.35
		gas_clouds[i] = g
		# damage everyone in cloud (own side reduced — masks imperfect)
		for u in units:
			if not u.is_alive() or u.flying:
				continue
			if u.global_position.distance_to(g["pos"]) < float(g["radius"]):
				var dps: float = float(g["dps"])
				if u.side == str(g["side"]):
					dps *= 0.35
				if battlefield.cover_at(u.global_position, u.side) > 0.5:
					dps *= 0.7 # some trench protection
				u.apply_gas(dps)
		if float(g["life"]) <= 0.0:
			gas_clouds.remove_at(i)
		else:
			i += 1
	# sync simple visuals
	var vi := 0
	for c in _fx_root.get_children():
		if c.has_meta("gas_visual"):
			if vi < gas_clouds.size():
				c.position = gas_clouds[vi]["pos"] + Vector3(0, 1.2, 0)
				c.scale = Vector3.ONE * (1.0 + (16.0 - float(gas_clouds[vi]["life"])) * 0.04)
				vi += 1
			else:
				c.queue_free()


func _emit_strength() -> void:
	strength_changed.emit(total_strength("allies"), total_strength("german"))
	unit_count_changed.emit(count_side("allies"), count_side("german"))


func total_strength(side: String) -> float:
	var s := 0.0
	for u in units:
		if u.side == side and u.is_alive():
			s += u.get_strength()
	return s


func count_side(side: String) -> int:
	var n := 0
	for u in units:
		if u.side == side and u.is_alive():
			n += 1
	return n


func select_unit(u, add: bool = false) -> void:
	if u.side != player_side and control_mode == "human":
		# attack order if selection exists
		if not selected.is_empty() and u.side != player_side:
			for s in selected:
				if is_instance_valid(s) and s.is_alive():
					s.issue_attack(u)
			battle_log.emit("Fire mission: engage %s" % u.display_name)
		return
	if not add:
		for s in selected:
			if is_instance_valid(s):
				s.set_selected(false)
		selected.clear()
	if not selected.has(u):
		selected.append(u)
		u.set_selected(true)
	selection_changed.emit(selected.duplicate())


func select_all_player() -> void:
	for s in selected:
		if is_instance_valid(s):
			s.set_selected(false)
	selected.clear()
	for u in units:
		if u.is_alive() and u.side == player_side and not u.flying:
			selected.append(u)
			u.set_selected(true)
	selection_changed.emit(selected.duplicate())


func order_move(pos: Vector3) -> void:
	if battlefield:
		pos = battlefield.clamp_pos(pos)
	for u in selected:
		if is_instance_valid(u) and u.is_alive():
			u.issue_move(pos)
	battle_log.emit("Advance ordered.")


func order_attack_move(pos: Vector3) -> void:
	if battlefield:
		pos = battlefield.clamp_pos(pos)
	for u in selected:
		if is_instance_valid(u) and u.is_alive():
			u.issue_attack_move(pos)
	battle_log.emit("Attack — move through and fire.")


func order_hold() -> void:
	for u in selected:
		if is_instance_valid(u) and u.is_alive():
			u.issue_hold()
	battle_log.emit("Hold the trench line.")


func order_stop() -> void:
	for u in selected:
		if is_instance_valid(u) and u.is_alive():
			u.issue_stop()


func get_hold_progress() -> float:
	return maxf(_hold_allies, _hold_german) / maxf(hold_need, 1.0)


func _physics_process(delta: float) -> void:
	if paused or game_over:
		return
	var d := delta * time_scale
	elapsed += d
	phase_time += d
	_update_phase()
	_process_gas(d)
	if control_mode == "selfplay" and learning_ai:
		learning_ai.tick(self, d)
	elif control_mode == "human" and learning_ai:
		learning_ai.tick_enemy_only(self, d)
	_check_victory(d)


func _update_phase() -> void:
	if phase == PHASE_BOMBARD and phase_time >= bombard_seconds:
		phase = PHASE_ASSAULT
		phase_time = 0.0
		phase_changed.emit(phase, "Assault wave — over the top")
		battle_log.emit("Whistles. Over the top — into the wire.")
	elif phase == PHASE_ASSAULT and phase_time >= assault_seconds:
		phase = PHASE_BATTLE
		phase_time = 0.0
		phase_changed.emit(phase, "Battle of attrition on the Salient")
		battle_log.emit("The assault is general. Take their support line.")


func _check_victory(d: float) -> void:
	if game_over:
		return
	var a := total_strength("allies")
	var g := total_strength("german")
	if a <= 1.0:
		_win("german", "Allied fighting power broken.")
		return
	if g <= 1.0:
		_win("allies", "German line collapses.")
		return
	if a < _start_str["allies"] * collapse_frac:
		_win("german", "Allied strength shattered below threshold.")
		return
	if g < _start_str["german"] * collapse_frac:
		_win("allies", "German strength shattered below threshold.")
		return
	# hold enemy front trench
	if battlefield:
		var gz: float = float(battlefield.nearest_enemy_trench_z("allies"))
		var az: float = float(battlefield.nearest_enemy_trench_z("german"))
		var allies_on := 0.0
		var germ_on := 0.0
		for u in units:
			if not u.is_alive() or u.flying:
				continue
			if u.side == "allies" and absf(u.global_position.z - gz) < 5.0:
				allies_on += u.get_strength()
			if u.side == "german" and absf(u.global_position.z - az) < 5.0:
				germ_on += u.get_strength()
		if allies_on > 80.0:
			_hold_allies += d
		else:
			_hold_allies = maxf(0.0, _hold_allies - d * 0.5)
		if germ_on > 80.0:
			_hold_german += d
		else:
			_hold_german = maxf(0.0, _hold_german - d * 0.5)
		if _hold_allies >= hold_need:
			_win("allies", "Allies seize and hold the German trench line.")
			return
		if _hold_german >= hold_need:
			_win("german", "Germans seize and hold the Allied trench line.")
			return
	if elapsed >= time_limit:
		if a >= g:
			_win("allies", "Time — Allies hold the Salient by remaining strength.")
		else:
			_win("german", "Time — German defense outlasts the attack.")


func _win(side: String, reason: String) -> void:
	if game_over:
		return
	game_over = true
	paused = true
	battle_log.emit(reason)
	victory.emit(side, reason)
