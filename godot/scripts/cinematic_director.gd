class_name YpresDirector
extends Node
## Self-play camera: trenches, barrages, tanks, gas, biplanes.

enum Shot {
	ESTABLISH_NML,
	TRENCH_LINE,
	BARRAGE,
	OVER_THE_TOP,
	TANK_BREACH,
	MG_NEST,
	GAS_DRIFT,
	BIPLANE_PASS,
	WIDE_SALIENT,
	DEATH_REACTION,
	VICTORY,
}

var active: bool = false
var camera = null
var world = null
var scenario: Dictionary = {}
var _shot: int = Shot.ESTABLISH_NML
var _shot_t: float = 0.0
var _shot_dur: float = 6.0
var _orbit_yaw: float = 0.0
var _narr_cd: float = 0.0
var _sfx_cd: float = 0.0
var _comment_cd: float = 9.0
var _focus: Vector3 = Vector3.ZERO
var _interrupt_lock: float = 0.0
var _shot_history: Array = []
var _whip: bool = false
var _tide: String = "even"

signal narration(text: String)


func setup(cam, w, scen: Dictionary) -> void:
	camera = cam
	world = w
	scenario = scen


func set_active(on: bool) -> void:
	active = on
	if camera:
		camera.cinematic_mode = on
		if on:
			camera.set_cine_lerp(3.0)
	if on:
		_shot_t = 0.0
		_pick_for_phase(str(world.phase) if world else "bombard", true)
		_announce(true)


func _process(delta: float) -> void:
	if not active or camera == null or world == null:
		return
	if world.paused and not world.game_over:
		return
	if world.game_over:
		_drive_victory(delta)
		return
	_shot_t += delta
	_narr_cd = maxf(0.0, _narr_cd - delta)
	_sfx_cd = maxf(0.0, _sfx_cd - delta)
	_comment_cd = maxf(0.0, _comment_cd - delta)
	_interrupt_lock = maxf(0.0, _interrupt_lock - delta)
	_update_tide()
	_maybe_interrupt()
	_drive(delta)
	if _shot_t >= _shot_dur:
		_shot_t = 0.0
		_pick_for_phase(world.phase, false)
		_announce(false)
	_ambient(delta)
	_commentary()
	_sync_intensity()


func on_phase(phase: String) -> void:
	if not active:
		return
	_shot_t = 0.0
	_pick_for_phase(phase, true)
	_announce(true)
	if AudioManager:
		match phase:
			"bombard":
				AudioManager.set_battle_intensity(0.5)
				AudioManager.play_sfx("sfx_arty", 0.05)
			"assault":
				AudioManager.set_battle_intensity(0.8)
				AudioManager.play_sfx("sfx_whistle", 0.0)
				AudioManager.play_cry_burst("allies")
			"battle":
				AudioManager.set_battle_intensity(0.9)
				AudioManager.play_sfx("sfx_mg", 0.1)


func on_unit_death(side: String, kind: String, pos: Vector3, display_name: String = "") -> void:
	if not active or world == null or world.game_over:
		return
	var interesting := kind in ["tank", "artillery", "officer", "biplane"] or randf() < 0.22
	if not interesting or _interrupt_lock > 0.0:
		if camera and randf() < 0.4:
			camera.add_shake(0.3)
		return
	_interrupt_lock = 4.0
	_focus = pos
	_set_shot(Shot.DEATH_REACTION, randf_range(2.5, 4.0))
	if camera:
		camera.set_cine_lerp(6.0)
		camera.add_shake(0.9 if kind == "tank" else 0.55)
		_whip = randf() < 0.5
	var line := _death_line(side, kind, display_name)
	if line != "":
		narration.emit(line)
	if AudioManager:
		AudioManager.play_death(kind)


func on_victory(winner: String) -> void:
	if not active:
		return
	_set_shot(Shot.VICTORY, 14.0)
	narration.emit("Allies hold the Salient." if winner == "allies" else "Feldgrau holds the line.")
	if AudioManager:
		AudioManager.play_victory()


func _update_tide() -> void:
	var a: float = world.total_strength("allies")
	var g: float = world.total_strength("german")
	var r := a / maxf(a + g, 1.0)
	if r > 0.58:
		_tide = "allies"
	elif r < 0.42:
		_tide = "german"
	else:
		_tide = "even"


func _sync_intensity() -> void:
	if AudioManager == null:
		return
	var base := 0.4
	match str(world.phase):
		"bombard":
			base = 0.55
		"assault":
			base = 0.85
		"battle":
			base = 0.75
	if _tide != "even":
		base += 0.08
	AudioManager.set_battle_intensity(clampf(base, 0, 1))


func _maybe_interrupt() -> void:
	if _interrupt_lock > 0.0:
		return
	# gas clouds
	if world.gas_clouds.size() > 0 and randf() < 0.015:
		_focus = world.gas_clouds[0]["pos"]
		_set_shot(Shot.GAS_DRIFT, 5.0)
		_interrupt_lock = 5.0
		narration.emit("Gas on the wind — green death in the mud.")
		if AudioManager:
			AudioManager.play_gas()
		return
	# tanks in NML
	for u in world.units:
		if u.is_alive() and u.kind == "tank" and absf(u.global_position.z) < 16.0 and randf() < 0.01:
			_focus = u.global_position
			_set_shot(Shot.TANK_BREACH, 5.5)
			_interrupt_lock = 5.5
			narration.emit("Iron beasts crawl through the wire.")
			if AudioManager:
				AudioManager.play_sfx("sfx_tank", 0.08)
			return
	# biplane
	for b in world.units:
		if b.is_alive() and b.flying and randf() < 0.008:
			_focus = b.global_position
			_set_shot(Shot.BIPLANE_PASS, 4.5)
			_interrupt_lock = 4.5
			narration.emit("A biplane dives the trench line!")
			if AudioManager:
				AudioManager.play_sfx("sfx_plane", 0.1)
			return


func _pick_for_phase(phase: String, force: bool) -> void:
	match phase:
		"bombard":
			_set_shot(Shot.BARRAGE if randf() < 0.55 else Shot.ESTABLISH_NML, randf_range(5.0, 8.0))
		"assault":
			_set_shot(Shot.OVER_THE_TOP if randf() < 0.5 else Shot.TRENCH_LINE, randf_range(4.5, 7.0))
		_:
			var cands: Array = [
				{"s": Shot.WIDE_SALIENT, "w": 1.4},
				{"s": Shot.TRENCH_LINE, "w": 1.8},
				{"s": Shot.MG_NEST, "w": 1.6},
				{"s": Shot.TANK_BREACH, "w": 2.0},
				{"s": Shot.BARRAGE, "w": 1.7},
				{"s": Shot.OVER_THE_TOP, "w": 1.5},
				{"s": Shot.BIPLANE_PASS, "w": 1.2},
			]
			if world.gas_clouds.size() > 0:
				cands.append({"s": Shot.GAS_DRIFT, "w": 2.2})
			for c in cands:
				if _shot_history.has(int(c["s"])):
					c["w"] = float(c["w"]) * 0.35
			var pick := _weighted(cands)
			_set_shot(pick, randf_range(4.5, 8.0))
	if force:
		pass


func _weighted(cands: Array) -> int:
	var tot := 0.0
	for c in cands:
		tot += float(c["w"])
	var r := randf() * tot
	var acc := 0.0
	for c2 in cands:
		acc += float(c2["w"])
		if r <= acc:
			return int(c2["s"])
	return Shot.WIDE_SALIENT


func _set_shot(s: int, dur: float) -> void:
	_shot = s
	_shot_dur = dur
	_shot_t = 0.0
	_orbit_yaw = camera._yaw if camera else 0.0
	_shot_history.append(s)
	if _shot_history.size() > 5:
		_shot_history.pop_front()


func _drive(delta: float) -> void:
	if _whip and camera:
		_whip = false
		camera.cine_cut(_focus, 36.0, _orbit_yaw + randf_range(-20, 20), -38.0, 46.0)
		if AudioManager:
			AudioManager.play_sfx("sfx_whoosh", 0.1)
	match _shot:
		Shot.ESTABLISH_NML:
			camera.set_cine_lerp(1.8)
			camera.cine_look(Vector3(0, 0, 0), 70.0, 15.0 + _shot_t * 4.0, -58.0, delta, 48.0, 0.0, 2.0)
		Shot.TRENCH_LINE:
			var side := "allies" if randf() < 0.5 else "german"
			var c := _centroid(side)
			camera.cine_look(c, 28.0, 90.0 + sin(_shot_t) * 20.0, -36.0, delta, 36.0, sin(_shot_t) * 2.0, 0.8)
		Shot.BARRAGE:
			var aim := Vector3(sin(_shot_t * 0.5) * 15.0, 0, 0)
			camera.cine_look(aim, 55.0, 200.0 + _shot_t * 3.0, -55.0, delta, 44.0, 0.0, 1.5)
			if camera and randf() < 0.08:
				camera.add_shake(0.7)
			if _sfx_cd <= 0.0 and randf() < 0.1 and AudioManager:
				AudioManager.play_explosion()
				_sfx_cd = 1.2
		Shot.OVER_THE_TOP:
			var rush := _centroid("allies").lerp(_centroid("german"), 0.35)
			camera.set_cine_lerp(4.0)
			camera.cine_look(rush, 24.0, _orbit_yaw + _shot_t * 10.0, -32.0, delta, 38.0, -2.0, 0.7)
			if _sfx_cd <= 0.0 and randf() < 0.08 and AudioManager:
				AudioManager.play_sfx("sfx_rifle", 0.15)
				_sfx_cd = 0.8
		Shot.TANK_BREACH:
			var tp := _focus if _focus.length_squared() > 0.01 else _find_kind("tank")
			camera.set_cine_lerp(3.5)
			camera.cine_look(tp, 20.0, _orbit_yaw + _shot_t * 14.0, -28.0, delta, 34.0, sin(_shot_t * 2.0) * 3.0, 0.9)
		Shot.MG_NEST:
			var mg := _find_kind("mg")
			camera.cine_look(mg, 16.0, _orbit_yaw + sin(_shot_t) * 15.0, -30.0, delta, 30.0, 2.0, 0.6)
			if _sfx_cd <= 0.0 and randf() < 0.12 and AudioManager:
				AudioManager.play_sfx("sfx_mg", 0.12)
				_sfx_cd = 0.6
		Shot.GAS_DRIFT:
			var gp := _focus
			if world.gas_clouds.size() > 0:
				gp = world.gas_clouds[0]["pos"]
			camera.cine_look(gp, 32.0, 40.0 + _shot_t * 8.0, -40.0, delta, 40.0, 0.0, 1.2)
		Shot.BIPLANE_PASS:
			var bp := _focus if _focus.length_squared() > 0.01 else _find_kind("biplane")
			camera.set_cine_lerp(5.0)
			camera.cine_look(bp, 22.0, _orbit_yaw + 90.0, -20.0, delta, 42.0, sin(_shot_t * 3.0) * 5.0, 8.0)
		Shot.WIDE_SALIENT:
			camera.set_cine_lerp(1.6)
			camera.cine_look(Vector3(0, 0, 0), 82.0, 25.0 + _shot_t * 6.0, -62.0, delta, 52.0, 0.0, 3.0)
		Shot.DEATH_REACTION:
			camera.cine_look(_focus, 14.0 + _shot_t * 2.0, _orbit_yaw, -26.0, delta, 32.0, 3.0, 0.8)
		Shot.VICTORY:
			_drive_victory(delta)


func _drive_victory(delta: float) -> void:
	_orbit_yaw += delta * 12.0
	var c := _centroid("allies" if _tide != "german" else "german")
	camera.set_cine_lerp(1.5)
	camera.cine_look(c, 50.0, _orbit_yaw, -48.0, delta, 46.0, 0.0, 1.5)


func _centroid(side: String) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for u in world.units:
		if u.is_alive() and u.side == side and not u.flying:
			c += u.global_position
			n += 1
	if n == 0:
		return Vector3(0, 0, 18 if side == "allies" else -18)
	return c / float(n)


func _find_kind(kind: String) -> Vector3:
	for u in world.units:
		if u.is_alive() and u.kind == kind:
			return u.global_position
	return Vector3.ZERO


func _announce(force: bool) -> void:
	if not force and _narr_cd > 0.0 and randf() > 0.4:
		return
	_narr_cd = randf_range(5.0, 10.0)
	var lines: Array = []
	match _shot:
		Shot.ESTABLISH_NML:
			lines = ["No-man's-land: a hundred yards of murder.", "Mud, wire, and the ghosts of last week's attack."]
		Shot.TRENCH_LINE:
			lines = ["Duckboards and sandbags — home, of a sort.", "Fire-step ready. Wait for the whistle."]
		Shot.BARRAGE:
			lines = ["The guns speak first.", "Shells walk the German line.", "Counter-battery — the sky is iron."]
		Shot.OVER_THE_TOP:
			lines = ["Over the top!", "Fix bayonets — into the wire!", "The whistle cuts the rain."]
		Shot.TANK_BREACH:
			lines = ["Mark tanks grind forward.", "Wire parts under the tracks.", "Infantry, follow the iron!"]
		Shot.MG_NEST:
			lines = ["Maxims and Vickers — the reaper's scythe.", "Keep low. The belt is feeding."]
		Shot.GAS_DRIFT:
			lines = ["Chlorine on the breeze.", "Masks! Masks! The cloud is coming!"]
		Shot.BIPLANE_PASS:
			lines = ["Above the mud, a duel of canvas and wire.", "Strafing run — heads down!"]
		Shot.WIDE_SALIENT:
			lines = ["The Salient curves like a noose.", "Ypres burns on the horizon of memory."]
		_:
			lines = []
	if lines.size() > 0:
		narration.emit(str(lines[randi() % lines.size()]))
		if AudioManager and randf() < 0.5:
			AudioManager.random_narration_sting()


func _death_line(side: String, kind: String, name: String) -> String:
	if kind == "tank":
		return "A tank brews up — black smoke over the wire."
	if kind == "biplane":
		return "Plane down! Canvas spirals into the mud."
	if kind == "officer":
		return "%s is hit — command staggers." % (name if name else "An officer")
	if side == "allies":
		return "Another khaki silhouette will not stand at evening roll."
	return "Feldgrau falls in the crater-field."


func _commentary() -> void:
	if _comment_cd > 0.0 or world.phase == "bombard":
		return
	if randf() > 0.3:
		_comment_cd = 3.0
		return
	_comment_cd = randf_range(8.0, 14.0)
	var lines: Array = []
	if _tide == "allies":
		lines = ["Allied pressure mounts on the German support line.", "The feldgrau trench is underfoot — hold it."]
	elif _tide == "german":
		lines = ["German machine guns still own the open.", "The attack falters in the mud."]
	else:
		lines = ["Attrition. Neither side yields the Salient.", "Artillery writes the only honest minutes."]
	narration.emit(str(lines[randi() % lines.size()]))


func _ambient(_delta: float) -> void:
	if AudioManager == null or _sfx_cd > 0.0:
		return
	if world.phase == "bombard" and randf() < 0.04:
		AudioManager.play_explosion()
		if camera:
			camera.add_shake(0.4)
		_sfx_cd = 1.5
	elif world.phase != "bombard" and randf() < 0.03:
		match randi() % 4:
			0:
				AudioManager.play_sfx("sfx_rifle", 0.15)
			1:
				AudioManager.play_sfx("sfx_mg", 0.12)
			2:
				AudioManager.play_explosion()
			_:
				AudioManager.play_sfx("sfx_whistle", 0.05)
		_sfx_cd = 1.0
