class_name YpresBattlefield
extends Node3D
## Flanders mud, trench lines, wire, and craters that actually matter.

var map: Dictionary = {}
var wind: Vector3 = Vector3(0.3, 0, -0.1)
var _trench_bands: Array = [] ## {side, z, half_width, depth}
var _wire_bands: Array = [] ## {z_min, z_max, density}
var _craters: Array = [] ## Vector3 centers
var _root: Node3D


func build(scenario: Dictionary) -> void:
	map = scenario.get("map", {})
	var w: Array = map.get("wind", [0.35, 0, -0.15])
	wind = Vector3(float(w[0]), float(w[1]), float(w[2]))
	_root = Node3D.new()
	_root.name = "Terrain"
	add_child(_root)
	_build_ground()
	_build_sky_light()
	_define_trenches()
	_build_trench_meshes()
	_build_wire()
	_scatter_craters(28)
	_build_ypres_markers()


func _build_sky_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color(0.85, 0.82, 0.72)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.52, 0.55)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.45, 0.4)
	e.ambient_light_energy = 0.55
	e.fog_enabled = true
	e.fog_light_color = Color(0.55, 0.58, 0.52)
	e.fog_density = 0.0045
	env.environment = e
	add_child(env)


func _mat(c: Color, rough: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_ground() -> void:
	var half := float(map.get("half_x", 55))
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_root.add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(half * 2.4, 1.0, 130.0)
	col.shape = shape
	col.position = Vector3(0, -0.5, 0)
	body.add_child(col)
	# mud plain
	_box(_root, Vector3(half * 2.3, 0.2, 120.0), Vector3(0, -0.05, 0), _mat(Color(0.28, 0.26, 0.18)))
	# nml darker strip
	var n0 := float(map.get("nml_z_min", -14))
	var n1 := float(map.get("nml_z_max", 14))
	_box(_root, Vector3(half * 2.2, 0.12, absf(n1 - n0) + 4.0), Vector3(0, 0.02, (n0 + n1) * 0.5), _mat(Color(0.22, 0.2, 0.14)))


func _define_trenches() -> void:
	_trench_bands.clear()
	var half_w := 4.2
	for zkey in ["allies_front_z", "allies_support_z", "allies_reserve_z"]:
		_trench_bands.append({"side": "allies", "z": float(map.get(zkey, 20)), "half_w": half_w, "depth": 1.2})
	for zkey2 in ["german_front_z", "german_support_z", "german_reserve_z"]:
		_trench_bands.append({"side": "german", "z": float(map.get(zkey2, -20)), "half_w": half_w, "depth": 1.2})
	# wire just forward of each front line
	var af := float(map.get("allies_front_z", 18))
	var gf := float(map.get("german_front_z", -18))
	_wire_bands = [
		{"z_min": af - 10.0, "z_max": af - 3.5, "density": 1.0},
		{"z_min": gf + 3.5, "z_max": gf + 10.0, "density": 1.0},
		{"z_min": -4.0, "z_max": 4.0, "density": 0.55},
	]


func _build_trench_meshes() -> void:
	var half := float(map.get("half_x", 55))
	for band in _trench_bands:
		var z: float = band["z"]
		var side: String = band["side"]
		var col := Color(0.25, 0.28, 0.2) if side == "allies" else Color(0.24, 0.27, 0.24)
		# sunken trench floor
		_box(_root, Vector3(half * 1.9, 0.9, 3.4), Vector3(0, -0.55, z), _mat(col.darkened(0.15)))
		# parapets
		_box(_root, Vector3(half * 1.9, 0.55, 0.7), Vector3(0, 0.15, z - 2.0), _mat(col))
		_box(_root, Vector3(half * 1.9, 0.55, 0.7), Vector3(0, 0.15, z + 2.0), _mat(col))
		# sandbag nubs
		for i in range(-8, 9):
			var x := float(i) * (half * 1.7 / 8.0)
			_box(_root, Vector3(1.2, 0.45, 0.55), Vector3(x, 0.35, z - 2.15), _mat(Color(0.4, 0.35, 0.25)))
			if i % 2 == 0:
				_box(_root, Vector3(1.0, 0.4, 0.5), Vector3(x + 0.4, 0.32, z + 2.1), _mat(Color(0.38, 0.34, 0.22)))
		# duckboards hint
		_box(_root, Vector3(half * 1.7, 0.08, 1.2), Vector3(0, -0.12, z), _mat(Color(0.32, 0.26, 0.16), 0.7))


func _build_wire() -> void:
	var half := float(map.get("half_x", 55))
	var wire_mat := _mat(Color(0.35, 0.35, 0.32), 0.5)
	for band in _wire_bands:
		var z0: float = band["z_min"]
		var z1: float = band["z_max"]
		var dens: float = band["density"]
		var rows := int(3 * dens) + 1
		for r in range(rows):
			var z := lerpf(z0, z1, float(r) / maxf(rows - 1, 1))
			for i in range(-14, 15):
				if dens < 0.7 and (i + r) % 2 == 0:
					continue
				var x := float(i) * (half * 1.8 / 14.0) + (0.4 if r % 2 else 0.0)
				_box(_root, Vector3(0.08, 1.1, 0.08), Vector3(x, 0.55, z), wire_mat)
				# diagonal strand suggestion
				var strand := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.02
				cyl.bottom_radius = 0.02
				cyl.height = 2.2
				strand.mesh = cyl
				strand.material_override = wire_mat
				strand.position = Vector3(x + 0.9, 0.7, z)
				strand.rotation_degrees = Vector3(0, 0, 70)
				_root.add_child(strand)


func _scatter_craters(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1917
	var half := float(map.get("half_x", 55))
	for i in range(n):
		var p := Vector3(rng.randf_range(-half * 0.9, half * 0.9), 0.0, rng.randf_range(-45, 45))
		_craters.append(p)
		var r := rng.randf_range(1.4, 3.2)
		_box(_root, Vector3(r * 2.0, 0.35, r * 2.0), Vector3(p.x, -0.2, p.z), _mat(Color(0.18, 0.16, 0.12)))


func _build_ypres_markers() -> void:
	# ruined cloth-hall hint far north-west
	_box(_root, Vector3(6, 5, 4), Vector3(-48, 2.2, -52), _mat(Color(0.4, 0.38, 0.34)))
	_box(_root, Vector3(2, 7, 2), Vector3(-46, 3.5, -52), _mat(Color(0.42, 0.4, 0.36)))
	# stump trees
	for t in [Vector3(30, 0, 8), Vector3(-25, 0, -6), Vector3(12, 0, -2), Vector3(-40, 0, 20)]:
		_box(_root, Vector3(0.5, 3.5, 0.5), t + Vector3(0, 1.5, 0), _mat(Color(0.2, 0.16, 0.1)))


## Cover 0..1 (higher = safer from small arms)
func cover_at(pos: Vector3, side: String = "") -> float:
	var best := 0.0
	for band in _trench_bands:
		var dz := absf(pos.z - float(band["z"]))
		if dz < float(band["half_w"]):
			var c := 0.72
			if side != "" and str(band["side"]) != side:
				c = 0.45 # enemy trench still some earth, not as organized
			best = maxf(best, c)
	# crater lips
	for cr in _craters:
		var d: float = Vector2(pos.x - cr.x, pos.z - cr.z).length()
		if d < 3.5:
			best = maxf(best, 0.35 * (1.0 - d / 3.5))
	return clampf(best, 0.0, 0.9)


func in_trench(pos: Vector3, side: String = "") -> bool:
	for band in _trench_bands:
		if side != "" and str(band["side"]) != side:
			continue
		if absf(pos.z - float(band["z"])) < float(band["half_w"]):
			return true
	return false


func wire_factor_at(pos: Vector3) -> float:
	## 1 = free, lower = slowed (infantry)
	var f := 1.0
	for band in _wire_bands:
		if pos.z >= float(band["z_min"]) and pos.z <= float(band["z_max"]):
			f = minf(f, 0.22 / maxf(float(band["density"]), 0.3))
	return clampf(f, 0.12, 1.0)


func mud_factor_at(pos: Vector3) -> float:
	var n0 := float(map.get("nml_z_min", -14))
	var n1 := float(map.get("nml_z_max", 14))
	if pos.z >= n0 and pos.z <= n1:
		return 0.72
	return 0.92


func speed_multiplier(pos: Vector3, kind: String, crush_wire: bool = false) -> float:
	var m := mud_factor_at(pos)
	if in_trench(pos):
		m *= 1.05 # duckboards
	if kind == "biplane":
		return 1.0
	if kind == "tank" or crush_wire:
		return m * 0.95
	m *= wire_factor_at(pos)
	if kind == "artillery":
		m *= 0.85
	if kind == "mg":
		m *= 0.9
	return clampf(m, 0.1, 1.15)


func clamp_pos(pos: Vector3) -> Vector3:
	var half := float(map.get("half_x", 55))
	pos.x = clampf(pos.x, -half, half)
	pos.z = clampf(pos.z, -58.0, 58.0)
	pos.y = 0.0
	return pos


func nearest_enemy_trench_z(for_side: String) -> float:
	var target_side := "german" if for_side == "allies" else "allies"
	# prefer front trench of enemy
	for band in _trench_bands:
		if str(band["side"]) == target_side:
			return float(band["z"])
	return -18.0 if for_side == "allies" else 18.0


func add_crater(pos: Vector3) -> void:
	_craters.append(pos)
	_box(_root, Vector3(4.0, 0.4, 4.0), Vector3(pos.x, -0.25, pos.z), _mat(Color(0.16, 0.14, 0.1)))
