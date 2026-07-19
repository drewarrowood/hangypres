class_name YpresLearningAI
extends RefCounted
## Linear policy AI for Ypres self-play. Pasteable brain.

const BRAIN_USER := "user://ypres_ai_brain.json"
const BRAIN_RES := "res://data/ypres_ai_brain.json"
const BRAIN_MAGIC := "HANG_YPRES_BRAIN_V1"

const FEATURES := [
	"bias",
	"strength_ratio",
	"own_trench_hold",
	"enemy_trench_press",
	"time_frac",
	"tank_ratio",
	"own_weak",
	"enemy_weak",
	"nml_pressure",
	"arty_ready",
]
const ACTIONS := [
	"barrage_center",
	"barrage_left",
	"barrage_right",
	"infantry_rush",
	"tank_breach",
	"hold_trench",
	"gas_attack",
	"flank_left",
	"flank_right",
	"mg_suppress",
	"noop",
]

var weights: Dictionary = {}
var games_played: int = 0
var wins: Dictionary = {"allies": 0, "german": 0}
var losses: Dictionary = {"allies": 0, "german": 0}
var session_games: int = 0
var session_wins: Dictionary = {"allies": 0, "german": 0}
var learning_rate: float = 0.11
var epsilon: float = 0.22
var temperature: float = 1.15
var rng := RandomNumberGenerator.new()
var last_save_ok: bool = false
var last_save_paths: PackedStringArray = PackedStringArray()
var last_export_text: String = ""
var last_winner: String = ""
var weight_norm: float = 0.0
var _traces: Dictionary = {"allies": [], "german": []}
var selfplay_mode: bool = false
var _cooldown: Dictionary = {"allies": 0.0, "german": 0.0}


func _init() -> void:
	rng.randomize()
	_ensure_weights()
	load_brain()
	_recompute_norm()
	last_export_text = export_text()


func begin_selfplay() -> void:
	selfplay_mode = true
	_traces = {"allies": [], "german": []}
	_cooldown = {"allies": 0.0, "german": 0.0}


func reset_session() -> void:
	session_games = 0
	session_wins = {"allies": 0, "german": 0}


func _ensure_weights() -> void:
	for a in ACTIONS:
		if not weights.has(a):
			weights[a] = {}
		for f in FEATURES:
			if not weights[a].has(f):
				var w := 0.05
				if a == "hold_trench" and f == "own_weak":
					w = 0.5
				elif a == "tank_breach" and f == "tank_ratio":
					w = 0.55
				elif a == "infantry_rush" and f == "strength_ratio":
					w = 0.4
				elif a == "barrage_center" and f == "arty_ready":
					w = 0.45
				elif a == "gas_attack" and f == "nml_pressure":
					w = 0.35
				elif a == "noop" and f == "bias":
					w = -0.25
				weights[a][f] = w


func extract_features(world, side: String) -> Dictionary:
	var enemy := "german" if side == "allies" else "allies"
	var own: float = maxf(world.total_strength(side), 1.0)
	var en: float = maxf(world.total_strength(enemy), 1.0)
	var tanks := 0
	var arty := 0
	var own_n := 0
	var in_nml := 0
	var on_enemy_trench := 0.0
	var on_own_trench := 0.0
	var ez := 0.0
	var oz := 0.0
	if world.battlefield:
		ez = world.battlefield.nearest_enemy_trench_z(side)
		oz = world.battlefield.nearest_enemy_trench_z(enemy)
	for u in world.units:
		if not u.is_alive() or u.side != side:
			continue
		own_n += 1
		if u.kind == "tank":
			tanks += 1
		if u.kind == "artillery":
			arty += 1
		if absf(u.global_position.z) < 14.0:
			in_nml += 1
		if absf(u.global_position.z - ez) < 6.0:
			on_enemy_trench += u.get_strength()
		if absf(u.global_position.z - oz) < 6.0:
			on_own_trench += u.get_strength()
	var tl: float = maxf(world.time_limit, 1.0)
	return {
		"bias": 1.0,
		"strength_ratio": clampf(own / en, 0.0, 3.0) / 3.0,
		"own_trench_hold": clampf(on_own_trench / 300.0, 0.0, 1.0),
		"enemy_trench_press": clampf(on_enemy_trench / 300.0, 0.0, 1.0),
		"time_frac": clampf(world.elapsed / tl, 0.0, 1.0),
		"tank_ratio": clampf(float(tanks) / maxf(own_n, 1), 0.0, 1.0),
		"own_weak": 1.0 if own < en * 0.75 else 0.0,
		"enemy_weak": 1.0 if en < own * 0.75 else 0.0,
		"nml_pressure": clampf(float(in_nml) / 12.0, 0.0, 1.0),
		"arty_ready": clampf(float(arty) / 5.0, 0.0, 1.0),
	}


func score_action(action: String, feat: Dictionary) -> float:
	var w: Dictionary = weights.get(action, {})
	var s := 0.0
	for f in FEATURES:
		s += float(w.get(f, 0.0)) * float(feat.get(f, 0.0))
	return s


func pick_action(feat: Dictionary) -> String:
	if rng.randf() < epsilon:
		return ACTIONS[rng.randi() % ACTIONS.size()]
	var best_a := "noop"
	var best_s := -999.0
	var scores: Array = []
	for a in ACTIONS:
		var sc := score_action(a, feat) / temperature
		scores.append({"a": a, "s": sc})
		if sc > best_s:
			best_s = sc
			best_a = a
	# softmax sample sometimes
	if rng.randf() < 0.35:
		var exps: Array = []
		var tot := 0.0
		for item in scores:
			var e := exp(float(item["s"]) - best_s)
			exps.append(e)
			tot += e
		var r := rng.randf() * tot
		var acc := 0.0
		for i in range(scores.size()):
			acc += float(exps[i])
			if r <= acc:
				return str(scores[i]["a"])
	return best_a


func tick(world, delta: float) -> void:
	for side in ["allies", "german"]:
		_cooldown[side] = maxf(0.0, float(_cooldown[side]) - delta)
		if float(_cooldown[side]) > 0.0:
			continue
		_cooldown[side] = rng.randf_range(0.9, 1.6)
		_act(world, side)


func tick_enemy_only(world, delta: float) -> void:
	var enemy := "german" if world.player_side == "allies" else "allies"
	_cooldown[enemy] = maxf(0.0, float(_cooldown[enemy]) - delta)
	if float(_cooldown[enemy]) > 0.0:
		return
	_cooldown[enemy] = rng.randf_range(1.0, 1.8)
	_act(world, enemy)


func _act(world, side: String) -> void:
	var feat := extract_features(world, side)
	var action := pick_action(feat)
	if selfplay_mode:
		_traces[side].append({"action": action, "features": feat.duplicate()})
	_execute(world, side, action)


func _units_of(world, side: String, kind: String = "") -> Array:
	var out: Array = []
	for u in world.units:
		if u.is_alive() and u.side == side:
			if kind == "" or u.kind == kind:
				out.append(u)
	return out


func _execute(world, side: String, action: String) -> void:
	var enemy := "german" if side == "allies" else "allies"
	var ez := -18.0
	if world.battlefield:
		ez = world.battlefield.nearest_enemy_trench_z(side)
	var ox := 0.0
	match action:
		"barrage_center":
			_arty_fire(world, side, Vector3(0, 0, ez))
		"barrage_left":
			_arty_fire(world, side, Vector3(-22, 0, ez))
		"barrage_right":
			_arty_fire(world, side, Vector3(22, 0, ez))
		"infantry_rush":
			for u in _units_of(world, side, "infantry"):
				u.issue_attack_move(Vector3(u.global_position.x * 0.3, 0, ez))
			for o in _units_of(world, side, "officer"):
				o.issue_attack_move(Vector3(0, 0, ez))
		"tank_breach":
			for t in _units_of(world, side, "tank"):
				t.issue_attack_move(Vector3(t.global_position.x * 0.2, 0, ez))
			for i in _units_of(world, side, "infantry"):
				if rng.randf() < 0.45:
					i.issue_attack_move(Vector3(i.global_position.x, 0, ez))
		"hold_trench":
			for u in _units_of(world, side):
				if u.kind in ["infantry", "mg", "officer"]:
					u.issue_hold()
		"gas_attack":
			for g in _units_of(world, side, "gas"):
				g.issue_attack_move(Vector3(g.global_position.x, 0, ez * 0.5))
				# force gas release toward enemy
				if world.has_method("spawn_gas") and rng.randf() < 0.4:
					world.spawn_gas(Vector3(g.global_position.x, 0, g.global_position.z * 0.3), side, 11.0)
		"flank_left":
			ox = -28.0
			_push_line(world, side, Vector3(ox, 0, ez))
		"flank_right":
			ox = 28.0
			_push_line(world, side, Vector3(ox, 0, ez))
		"mg_suppress":
			for m in _units_of(world, side, "mg"):
				m.issue_hold()
				# acquire nearest enemy
				var best = null
				var bd := 999.0
				for e in world.units:
					if e.is_alive() and e.side == enemy:
						var d: float = m.global_position.distance_to(e.global_position)
						if d < bd:
							bd = d
							best = e
				if best:
					m.issue_attack(best)
		_:
			pass


func _arty_fire(world, side: String, aim: Vector3) -> void:
	for a in _units_of(world, side, "artillery"):
		# fake target unit nearest to aim
		var best = null
		var bd := 999.0
		for e in world.units:
			if e.is_alive() and e.side != side and not e.flying:
				var d: float = e.global_position.distance_to(aim)
				if d < bd:
					bd = d
					best = e
		if best:
			a.issue_attack(best)
		else:
			a.issue_attack_move(aim)


func _push_line(world, side: String, aim: Vector3) -> void:
	for u in _units_of(world, side):
		if u.kind in ["infantry", "tank", "officer", "mg"]:
			u.issue_attack_move(aim + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-2, 2)))


func end_selfplay_episode(winner: String, _world = null) -> Dictionary:
	games_played += 1
	session_games += 1
	last_winner = winner
	for side in ["allies", "german"]:
		var reward := 1.0 if side == winner else -0.85
		if wins.has(side) and side == winner:
			wins[side] = int(wins[side]) + 1
			session_wins[side] = int(session_wins.get(side, 0)) + 1
		elif losses.has(side) and side != winner:
			losses[side] = int(losses[side]) + 1
		for step in _traces.get(side, []):
			var act: String = str(step["action"])
			var feat: Dictionary = step["features"]
			if not weights.has(act):
				continue
			for f in FEATURES:
				var g := reward * float(feat.get(f, 0.0))
				weights[act][f] = float(weights[act][f]) + learning_rate * g
	# decay epsilon slightly
	epsilon = maxf(0.08, epsilon * 0.98)
	_traces = {"allies": [], "german": []}
	selfplay_mode = false
	_recompute_norm()
	last_export_text = export_text()
	var saved := save_brain()
	return {
		"export": last_export_text,
		"reward_allies": 1.0 if winner == "allies" else -0.85,
		"reward_german": 1.0 if winner == "german" else -0.85,
		"weight_norm": weight_norm,
		"session_allies": int(session_wins.get("allies", 0)),
		"session_german": int(session_wins.get("german", 0)),
		"saved": saved,
	}


func _recompute_norm() -> void:
	var s := 0.0
	for a in weights.keys():
		for f in weights[a].keys():
			s += absf(float(weights[a][f]))
	weight_norm = s


func status_text() -> String:
	return "games %d  A%d–G%d  |w|=%.1f  ε=%.2f" % [
		games_played, int(wins.get("allies", 0)), int(wins.get("german", 0)), weight_norm, epsilon
	]


func export_text() -> String:
	var data := {
		"magic": BRAIN_MAGIC,
		"games_played": games_played,
		"wins": wins,
		"losses": losses,
		"weights": weights,
		"epsilon": epsilon,
	}
	var j := JSON.stringify(data)
	last_export_text = "%s\n%s\n%s" % [BRAIN_MAGIC, j, BRAIN_MAGIC]
	return last_export_text


func import_text(text: String) -> bool:
	var t := text.strip_edges()
	if BRAIN_MAGIC not in t:
		return false
	var start := t.find("{")
	var end := t.rfind("}")
	if start < 0 or end <= start:
		return false
	var raw: Variant = JSON.parse_string(t.substr(start, end - start + 1))
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	if str(d.get("magic", "")) != BRAIN_MAGIC and not d.has("weights"):
		return false
	weights = d.get("weights", {})
	games_played = int(d.get("games_played", 0))
	wins = d.get("wins", {"allies": 0, "german": 0})
	losses = d.get("losses", {"allies": 0, "german": 0})
	epsilon = float(d.get("epsilon", epsilon))
	_ensure_weights()
	_recompute_norm()
	last_export_text = export_text()
	return true


func save_brain() -> bool:
	last_save_ok = false
	last_save_paths = PackedStringArray()
	var data := export_text()
	var payload := {
		"magic": BRAIN_MAGIC,
		"games_played": games_played,
		"wins": wins,
		"losses": losses,
		"weights": weights,
		"epsilon": epsilon,
		"text": data,
	}
	var j := JSON.stringify(payload)
	for path in [BRAIN_USER, BRAIN_RES]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(j)
			f.close()
			last_save_paths.append(path)
			last_save_ok = true
	return last_save_ok


func load_brain() -> void:
	for path in [BRAIN_USER, BRAIN_RES]:
		if FileAccess.file_exists(path):
			var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(raw) == TYPE_DICTIONARY:
				var d: Dictionary = raw
				if d.has("text") and import_text(str(d["text"])):
					return
				if d.has("weights"):
					weights = d["weights"]
					games_played = int(d.get("games_played", 0))
					wins = d.get("wins", wins)
					losses = d.get("losses", losses)
					epsilon = float(d.get("epsilon", epsilon))
					_ensure_weights()
					return


func reset_brain() -> void:
	weights.clear()
	games_played = 0
	wins = {"allies": 0, "german": 0}
	losses = {"allies": 0, "german": 0}
	epsilon = 0.22
	_ensure_weights()
	_recompute_norm()
	last_export_text = export_text()
