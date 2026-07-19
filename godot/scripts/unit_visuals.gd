class_name YpresUnitVisuals
extends RefCounted
## Detailed procedural WWI unit meshes (capsules, cylinders, boxes, spheres).


static func mat(c: Color, rough: float = 0.82, metal: float = 0.05, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m


static func part(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func box(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return b


static func cap(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


static func cyl(rt: float, rb: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	return c


static func sph(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


static func palette(side: String) -> Dictionary:
	## High-contrast khaki vs feldgrau so sides read at RTS camera height.
	if side == "allies":
		return {
			"tunic": Color(0.62, 0.56, 0.32),
			"tunic2": Color(0.48, 0.44, 0.24),
			"puttee": Color(0.42, 0.38, 0.24),
			"boot": Color(0.14, 0.10, 0.08),
			"helmet": Color(0.38, 0.42, 0.26),
			"skin": Color(0.85, 0.68, 0.52),
			"metal": Color(0.42, 0.42, 0.38),
			"wood": Color(0.38, 0.26, 0.14),
			"webbing": Color(0.62, 0.55, 0.35),
			"accent": Color(0.75, 0.12, 0.12),
			"flag": Color(0.15, 0.28, 0.65),
		}
	return {
		"tunic": Color(0.32, 0.42, 0.34),
		"tunic2": Color(0.24, 0.34, 0.28),
		"puttee": Color(0.28, 0.32, 0.26),
		"boot": Color(0.12, 0.11, 0.09),
		"helmet": Color(0.28, 0.38, 0.28),
		"skin": Color(0.82, 0.64, 0.48),
		"metal": Color(0.36, 0.36, 0.34),
		"wood": Color(0.30, 0.20, 0.12),
		"webbing": Color(0.42, 0.40, 0.30),
		"accent": Color(0.75, 0.62, 0.12),
		"flag": Color(0.55, 0.12, 0.12),
	}


## Returns {root, limbs:{leg_l, leg_r, arm_l, arm_r, prop, tracks}}
static func build(kind: String, side: String, variant: float = 0.5) -> Dictionary:
	var root := Node3D.new()
	root.name = "Visual"
	var p: Dictionary = palette(side)
	# slight per-unit hue variation
	var j := (variant - 0.5) * 0.1
	for k in p.keys():
		if p[k] is Color:
			p[k] = (p[k] as Color).lightened(j)
	var limbs := {
		"leg_l": null, "leg_r": null, "arm_l": null, "arm_r": null,
		"prop": null, "tracks": null, "barrel": null, "turret": null,
	}
	match kind:
		"tank":
			_build_tank(root, p, limbs)
		"artillery":
			_build_artillery(root, p, limbs)
		"mg":
			_build_mg(root, p, limbs)
		"biplane":
			_build_biplane(root, p, limbs, side)
		"gas":
			_build_soldier(root, p, limbs, true, false)
		"officer":
			_build_soldier(root, p, limbs, false, true)
		_:
			_build_soldier(root, p, limbs, false, false)
	# Faction marker flag so new detailed pack is unmistakable vs old box units
	_add_faction_marker(root, p, kind)
	return {"root": root, "limbs": limbs}


static func _add_faction_marker(root: Node3D, p: Dictionary, kind: String) -> void:
	var flag_m := mat(p.get("flag", p["accent"]), 0.55, 0.1, 0.15)
	var pole_m := mat(p["wood"], 0.85)
	var y := 2.05
	if kind == "tank":
		y = 2.55
	elif kind == "biplane":
		y = 0.85
	elif kind == "artillery":
		y = 1.75
	elif kind == "mg":
		y = 1.35
	part(root, cyl(0.025, 0.025, 0.55), Vector3(0.35, y - 0.15, 0), pole_m)
	part(root, box(0.32, 0.2, 0.04), Vector3(0.52, y + 0.05, 0), flag_m)


static func _build_soldier(root: Node3D, p: Dictionary, limbs: Dictionary, is_gas: bool, is_officer: bool) -> void:
	var tunic_m := mat(p["tunic"], 0.88)
	var tunic2_m := mat(p["tunic2"], 0.9)
	var puttee_m := mat(p["puttee"], 0.92)
	var boot_m := mat(p["boot"], 0.75)
	var helmet_m := mat(p["helmet"], 0.55, 0.35)
	var skin_m := mat(p["skin"], 0.7)
	var metal_m := mat(p["metal"], 0.4, 0.55)
	var wood_m := mat(p["wood"], 0.85)
	var web_m := mat(p["webbing"], 0.88)
	var accent_m := mat(p["accent"], 0.5, 0.3)

	var leg_l := Node3D.new()
	var leg_r := Node3D.new()
	var arm_l := Node3D.new()
	var arm_r := Node3D.new()
	root.add_child(leg_l)
	root.add_child(leg_r)
	root.add_child(arm_l)
	root.add_child(arm_r)
	leg_l.position = Vector3(-0.13, 0.58, 0)
	leg_r.position = Vector3(0.13, 0.58, 0)
	arm_l.position = Vector3(-0.34, 1.22, 0)
	arm_r.position = Vector3(0.34, 1.22, 0)
	limbs["leg_l"] = leg_l
	limbs["leg_r"] = leg_r
	limbs["arm_l"] = arm_l
	limbs["arm_r"] = arm_r

	# legs: thigh + puttee + boot
	part(leg_l, cap(0.09, 0.42), Vector3(0, -0.12, 0), puttee_m)
	part(leg_r, cap(0.09, 0.42), Vector3(0, -0.12, 0), puttee_m)
	part(leg_l, box(0.16, 0.14, 0.28), Vector3(0, -0.48, 0.04), boot_m)
	part(leg_r, box(0.16, 0.14, 0.28), Vector3(0, -0.48, 0.04), boot_m)
	# puttee wraps suggestion
	part(leg_l, cyl(0.1, 0.1, 0.08), Vector3(0, -0.28, 0), tunic2_m)
	part(leg_r, cyl(0.1, 0.1, 0.08), Vector3(0, -0.28, 0), tunic2_m)

	# hips / greatcoat skirt
	part(root, cyl(0.22, 0.28, 0.28), Vector3(0, 0.78, 0), tunic2_m)
	# torso tunic
	part(root, box(0.48, 0.55, 0.28), Vector3(0, 1.15, 0), tunic_m)
	# chest pockets
	part(root, box(0.14, 0.12, 0.06), Vector3(-0.12, 1.2, 0.14), tunic2_m)
	part(root, box(0.14, 0.12, 0.06), Vector3(0.12, 1.2, 0.14), tunic2_m)
	# webbing / cross belts
	part(root, box(0.08, 0.5, 0.06), Vector3(-0.1, 1.15, 0.12), web_m, Vector3(0, 0, 18))
	part(root, box(0.08, 0.5, 0.06), Vector3(0.1, 1.15, 0.12), web_m, Vector3(0, 0, -18))
	# ammo pouches
	part(root, box(0.14, 0.12, 0.1), Vector3(-0.22, 1.0, 0.16), web_m)
	part(root, box(0.14, 0.12, 0.1), Vector3(0.22, 1.0, 0.16), web_m)
	# belt
	part(root, box(0.5, 0.07, 0.3), Vector3(0, 0.92, 0), metal_m)
	# pack
	part(root, box(0.36, 0.32, 0.16), Vector3(0, 1.2, -0.2), web_m)

	# arms
	part(arm_l, cap(0.075, 0.42), Vector3(0, -0.16, 0), tunic_m)
	part(arm_r, cap(0.075, 0.42), Vector3(0, -0.16, 0), tunic_m)
	part(arm_l, sph(0.07), Vector3(0, -0.38, 0), skin_m)
	part(arm_r, sph(0.07), Vector3(0, -0.38, 0), skin_m)

	# head + neck
	part(root, cyl(0.08, 0.09, 0.1), Vector3(0, 1.48, 0), skin_m)
	part(root, sph(0.155), Vector3(0, 1.62, 0), skin_m)

	if is_gas:
		# box respirator face + hose + satchel
		part(root, box(0.28, 0.22, 0.22), Vector3(0, 1.62, 0.08), mat(Color(0.15, 0.15, 0.14), 0.6, 0.2))
		part(root, box(0.08, 0.08, 0.08), Vector3(-0.07, 1.64, 0.18), mat(Color(0.2, 0.25, 0.2), 0.4, 0.3))
		part(root, box(0.08, 0.08, 0.08), Vector3(0.07, 1.64, 0.18), mat(Color(0.2, 0.25, 0.2), 0.4, 0.3))
		part(root, cyl(0.035, 0.035, 0.35), Vector3(0.18, 1.4, 0.1), mat(Color(0.25, 0.3, 0.18), 0.9), Vector3(40, 0, 30))
		part(root, box(0.22, 0.28, 0.14), Vector3(0.32, 1.05, 0), mat(Color(0.4, 0.45, 0.22), 0.85))
		# gas cylinder on back
		part(root, cyl(0.1, 0.1, 0.45), Vector3(-0.15, 1.15, -0.28), mat(Color(0.45, 0.5, 0.28), 0.5, 0.4), Vector3(8, 0, 0))
		# helmet over mask
		part(root, cyl(0.2, 0.22, 0.1), Vector3(0, 1.78, 0), helmet_m)
		part(root, cyl(0.26, 0.28, 0.04), Vector3(0, 1.74, 0.02), helmet_m)
	else:
		# Brodie / Stahlhelm
		part(root, cyl(0.2, 0.22, 0.1), Vector3(0, 1.74, 0), helmet_m)
		part(root, cyl(0.26, 0.28, 0.04), Vector3(0, 1.70, 0.02), helmet_m) # brim
		# face / nose suggestion
		part(root, box(0.08, 0.04, 0.04), Vector3(0, 1.58, 0.14), skin_m)

	if is_officer:
		# peaked cap overlay
		part(root, box(0.28, 0.08, 0.3), Vector3(0, 1.78, 0.02), mat(p["tunic2"].darkened(0.15), 0.7))
		part(root, box(0.18, 0.04, 0.12), Vector3(0, 1.74, 0.16), metal_m)
		# Sam Browne / stick
		part(arm_r, cyl(0.025, 0.025, 0.7), Vector3(0.05, -0.1, 0.15), wood_m, Vector3(25, 0, 0))
		# rank tabs
		part(root, box(0.1, 0.06, 0.04), Vector3(-0.2, 1.38, 0.12), accent_m)
		part(root, box(0.1, 0.06, 0.04), Vector3(0.2, 1.38, 0.12), accent_m)
		# map case
		part(root, box(0.18, 0.22, 0.06), Vector3(0.28, 1.05, 0.05), web_m)
	elif not is_gas:
		# SMLE / Mauser rifle on right arm
		part(arm_r, cyl(0.025, 0.025, 1.05), Vector3(0.05, -0.05, 0.22), wood_m, Vector3(15, 0, 0))
		part(arm_r, box(0.05, 0.06, 0.14), Vector3(0.05, 0.15, 0.28), metal_m)
		part(arm_r, cyl(0.015, 0.015, 0.22), Vector3(0.05, 0.35, 0.32), metal_m, Vector3(15, 0, 0))
		# bayonet scabbard
		part(root, box(0.04, 0.35, 0.04), Vector3(0.22, 0.95, -0.05), metal_m)
		# entrenching tool handle
		part(root, cyl(0.02, 0.02, 0.35), Vector3(-0.22, 1.0, -0.15), wood_m, Vector3(20, 0, 15))


static func _build_tank(root: Node3D, p: Dictionary, limbs: Dictionary) -> void:
	var hull_c: Color = p["tunic"].darkened(0.25) if p["tunic"].g > 0.35 else p["tunic"].darkened(0.05)
	var hull_m := mat(hull_c, 0.65, 0.45)
	var dark_m := mat(Color(0.12, 0.12, 0.1), 0.7, 0.4)
	var metal_m := mat(p["metal"], 0.45, 0.6)
	var track_m := mat(Color(0.1, 0.1, 0.09), 0.9, 0.15)
	var accent_m := mat(p["accent"], 0.5, 0.3)

	# rhomboid-ish hull (Mark IV silhouette)
	part(root, box(3.4, 1.15, 1.7), Vector3(0, 0.95, 0), hull_m)
	# upper casemate
	part(root, box(2.2, 0.55, 1.35), Vector3(0, 1.7, 0), hull_m)
	# front glacis slope suggestion
	part(root, box(0.9, 0.7, 1.5), Vector3(1.4, 1.0, 0), hull_m, Vector3(0, 0, -18))
	# rear
	part(root, box(0.7, 0.6, 1.4), Vector3(-1.5, 0.95, 0), hull_m)
	# sponsons
	part(root, box(1.0, 0.55, 0.45), Vector3(0.2, 1.0, 0.95), hull_m)
	part(root, box(1.0, 0.55, 0.45), Vector3(0.2, 1.0, -0.95), hull_m)
	# 6-pdr barrels from sponsons
	var barrel_l := part(root, cyl(0.06, 0.05, 1.1), Vector3(0.7, 1.05, 1.15), metal_m, Vector3(0, 0, 90))
	var barrel_r := part(root, cyl(0.06, 0.05, 1.1), Vector3(0.7, 1.05, -1.15), metal_m, Vector3(0, 0, 90))
	limbs["barrel"] = barrel_l
	# MG cupola
	part(root, cyl(0.22, 0.22, 0.25), Vector3(0.5, 2.05, 0), dark_m)
	part(root, cyl(0.03, 0.03, 0.45), Vector3(0.75, 2.05, 0), metal_m, Vector3(0, 0, 90))
	# exhaust
	part(root, cyl(0.08, 0.08, 0.35), Vector3(-1.3, 1.55, 0.35), dark_m)
	# unditching beam
	part(root, cyl(0.07, 0.07, 2.8), Vector3(0, 2.05, 0), mat(p["wood"], 0.9), Vector3(0, 0, 90))
	# tracks
	var tracks := Node3D.new()
	root.add_child(tracks)
	limbs["tracks"] = tracks
	for side_z in [-0.95, 0.95]:
		part(tracks, box(3.6, 0.55, 0.38), Vector3(0, 0.4, side_z), track_m)
		# road wheels
		for i in range(6):
			var x := -1.4 + float(i) * 0.55
			part(tracks, cyl(0.16, 0.16, 0.12), Vector3(x, 0.28, side_z), dark_m, Vector3(90, 0, 0))
		# return rollers
		for i2 in range(4):
			var x2 := -1.1 + float(i2) * 0.7
			part(tracks, cyl(0.1, 0.1, 0.1), Vector3(x2, 0.72, side_z), dark_m, Vector3(90, 0, 0))
		# track plates suggestion
		part(tracks, box(3.5, 0.08, 0.4), Vector3(0, 0.68, side_z), metal_m)
		part(tracks, box(3.5, 0.08, 0.4), Vector3(0, 0.12, side_z), metal_m)
	# ID marking
	part(root, box(0.35, 0.25, 0.02), Vector3(0.1, 1.5, 0.86), accent_m)
	part(root, box(0.2, 0.08, 0.02), Vector3(-0.8, 1.4, 0.86), metal_m)


static func _build_artillery(root: Node3D, p: Dictionary, limbs: Dictionary) -> void:
	var metal_m := mat(p["metal"].darkened(0.1), 0.4, 0.55)
	var dark_m := mat(Color(0.15, 0.15, 0.12), 0.55, 0.4)
	var wood_m := mat(p["wood"], 0.88)
	var tunic_m := mat(p["tunic"], 0.9)

	# trails
	part(root, box(1.8, 0.12, 0.18), Vector3(-0.7, 0.35, 0.35), metal_m, Vector3(0, 0, 8))
	part(root, box(1.8, 0.12, 0.18), Vector3(-0.7, 0.35, -0.35), metal_m, Vector3(0, 0, 8))
	# spade
	part(root, box(0.35, 0.08, 0.7), Vector3(-1.5, 0.2, 0), metal_m)
	# wheels
	part(root, cyl(0.55, 0.55, 0.12), Vector3(0.15, 0.55, 0.7), wood_m, Vector3(90, 0, 0))
	part(root, cyl(0.55, 0.55, 0.12), Vector3(0.15, 0.55, -0.7), wood_m, Vector3(90, 0, 0))
	part(root, cyl(0.12, 0.12, 0.1), Vector3(0.15, 0.55, 0.7), dark_m, Vector3(90, 0, 0))
	part(root, cyl(0.12, 0.12, 0.1), Vector3(0.15, 0.55, -0.7), dark_m, Vector3(90, 0, 0))
	# spokes suggestion
	for a in range(6):
		var ang := float(a) * 30.0
		part(root, box(0.04, 0.9, 0.04), Vector3(0.15, 0.55, 0.7), wood_m, Vector3(90, ang, 0))
		part(root, box(0.04, 0.9, 0.04), Vector3(0.15, 0.55, -0.7), wood_m, Vector3(90, ang, 0))
	# axle
	part(root, cyl(0.05, 0.05, 1.5), Vector3(0.15, 0.55, 0), metal_m, Vector3(90, 0, 0))
	# cradle + recoil
	part(root, box(0.9, 0.28, 0.35), Vector3(0.4, 0.85, 0), dark_m)
	# barrel group
	var barrel_root := Node3D.new()
	root.add_child(barrel_root)
	barrel_root.position = Vector3(0.5, 0.95, 0)
	barrel_root.rotation_degrees = Vector3(0, 0, -12)
	limbs["barrel"] = barrel_root
	part(barrel_root, cyl(0.1, 0.12, 2.2), Vector3(0.9, 0, 0), metal_m, Vector3(0, 0, 90))
	part(barrel_root, cyl(0.14, 0.14, 0.25), Vector3(0.15, 0, 0), dark_m, Vector3(0, 0, 90))
	part(barrel_root, cyl(0.08, 0.09, 0.35), Vector3(1.9, 0, 0), metal_m, Vector3(0, 0, 90)) # muzzle
	# shield
	part(root, box(0.08, 0.9, 1.1), Vector3(0.55, 1.1, 0), metal_m)
	part(root, box(0.06, 0.35, 0.35), Vector3(0.58, 1.35, 0.4), metal_m)
	part(root, box(0.06, 0.35, 0.35), Vector3(0.58, 1.35, -0.4), metal_m)
	# gunner silhouette
	part(root, box(0.35, 0.55, 0.28), Vector3(-0.15, 0.95, 0.45), tunic_m)
	part(root, sph(0.12), Vector3(-0.15, 1.35, 0.45), mat(p["skin"], 0.7))
	part(root, cyl(0.14, 0.15, 0.08), Vector3(-0.15, 1.45, 0.45), mat(p["helmet"], 0.5, 0.35))
	# ammo crate
	part(root, box(0.45, 0.28, 0.35), Vector3(-0.9, 0.25, 0.7), wood_m)
	part(root, box(0.45, 0.28, 0.35), Vector3(-0.9, 0.25, -0.7), wood_m)


static func _build_mg(root: Node3D, p: Dictionary, limbs: Dictionary) -> void:
	var metal_m := mat(p["metal"], 0.4, 0.55)
	var dark_m := mat(Color(0.12, 0.12, 0.1), 0.5, 0.45)
	var wood_m := mat(p["wood"], 0.88)
	var tunic_m := mat(p["tunic"], 0.9)
	var sand_m := mat(Color(0.4, 0.36, 0.24), 0.95)

	# sandbag nest
	for i in range(5):
		var a := float(i) * TAU / 5.0
		part(root, box(0.45, 0.28, 0.28), Vector3(cos(a) * 0.55, 0.2, sin(a) * 0.55), sand_m)
	part(root, box(1.0, 0.15, 1.0), Vector3(0, 0.08, 0), sand_m.duplicate() as Material)
	# tripod
	part(root, cyl(0.03, 0.03, 0.85), Vector3(0.25, 0.45, 0.25), metal_m, Vector3(35, 40, 0))
	part(root, cyl(0.03, 0.03, 0.85), Vector3(0.25, 0.45, -0.25), metal_m, Vector3(35, -40, 0))
	part(root, cyl(0.03, 0.03, 0.85), Vector3(-0.3, 0.4, 0), metal_m, Vector3(-30, 0, 0))
	# gun body
	var gun := Node3D.new()
	root.add_child(gun)
	gun.position = Vector3(0.1, 0.85, 0)
	limbs["barrel"] = gun
	part(gun, box(0.55, 0.18, 0.16), Vector3(0, 0, 0), dark_m)
	part(gun, cyl(0.045, 0.04, 0.95), Vector3(0.55, 0.02, 0), metal_m, Vector3(0, 0, 90))
	part(gun, cyl(0.07, 0.07, 0.2), Vector3(0.25, 0.02, 0), metal_m, Vector3(0, 0, 90)) # water jacket
	part(gun, box(0.12, 0.1, 0.35), Vector3(-0.1, -0.05, 0), wood_m) # grip
	# ammo belt
	part(gun, box(0.08, 0.04, 0.5), Vector3(0.05, -0.05, 0.25), mat(Color(0.45, 0.4, 0.2), 0.7))
	# gunner prone/kneeling
	part(root, box(0.4, 0.35, 0.55), Vector3(-0.35, 0.45, 0), tunic_m)
	part(root, sph(0.13), Vector3(-0.35, 0.85, 0.1), mat(p["skin"], 0.7))
	part(root, cyl(0.15, 0.16, 0.08), Vector3(-0.35, 0.95, 0.1), mat(p["helmet"], 0.5, 0.35))
	part(root, cap(0.07, 0.4), Vector3(-0.55, 0.35, 0.15), mat(p["puttee"], 0.9), Vector3(0, 0, 70))
	part(root, cap(0.07, 0.4), Vector3(-0.55, 0.35, -0.15), mat(p["puttee"], 0.9), Vector3(0, 0, 70))
	# ammo box
	part(root, box(0.3, 0.18, 0.22), Vector3(-0.7, 0.2, 0.4), wood_m)


static func _build_biplane(root: Node3D, p: Dictionary, limbs: Dictionary, side: String) -> void:
	var fabric := Color(0.55, 0.52, 0.4) if side == "allies" else Color(0.4, 0.45, 0.38)
	var fabric_m := mat(fabric, 0.9)
	var dark_m := mat(Color(0.15, 0.14, 0.12), 0.6, 0.3)
	var wood_m := mat(p["wood"], 0.85)
	var metal_m := mat(p["metal"], 0.45, 0.5)
	var accent_m := mat(p["accent"], 0.5, 0.25)

	# fuselage
	part(root, box(2.4, 0.45, 0.55), Vector3(0, 0, 0), fabric_m)
	part(root, box(0.8, 0.4, 0.5), Vector3(1.2, 0.05, 0), fabric_m.duplicate() as Material)
	# nose cowling
	part(root, cyl(0.28, 0.22, 0.4), Vector3(1.55, 0, 0), dark_m, Vector3(0, 0, 90))
	# cockpit
	part(root, box(0.35, 0.2, 0.35), Vector3(0.2, 0.25, 0), dark_m)
	part(root, sph(0.1), Vector3(0.2, 0.4, 0), mat(p["skin"], 0.7))
	part(root, cyl(0.12, 0.12, 0.08), Vector3(0.2, 0.5, 0), mat(p["helmet"].darkened(0.2), 0.7))
	# upper wing
	part(root, box(3.6, 0.08, 0.7), Vector3(0.1, 0.55, 0), fabric_m)
	# lower wing
	part(root, box(3.4, 0.07, 0.65), Vector3(0.15, -0.25, 0), fabric_m)
	# interplane struts
	for x in [-0.6, 0.5]:
		for z in [-0.9, 0.9]:
			part(root, box(0.04, 0.75, 0.04), Vector3(x, 0.15, z), wood_m)
	# cabane struts
	part(root, box(0.04, 0.4, 0.04), Vector3(0.3, 0.35, 0.2), wood_m)
	part(root, box(0.04, 0.4, 0.04), Vector3(0.3, 0.35, -0.2), wood_m)
	# tail
	part(root, box(0.7, 0.08, 0.9), Vector3(-1.3, 0.05, 0), fabric_m)
	part(root, box(0.5, 0.55, 0.06), Vector3(-1.35, 0.35, 0), fabric_m)
	part(root, box(0.35, 0.06, 0.5), Vector3(-1.4, 0.15, 0), fabric_m)
	# landing gear
	part(root, cyl(0.12, 0.12, 0.08), Vector3(0.5, -0.55, 0.45), dark_m, Vector3(90, 0, 0))
	part(root, cyl(0.12, 0.12, 0.08), Vector3(0.5, -0.55, -0.45), dark_m, Vector3(90, 0, 0))
	part(root, box(0.04, 0.4, 0.04), Vector3(0.5, -0.3, 0.35), wood_m, Vector3(20, 0, 0))
	part(root, box(0.04, 0.4, 0.04), Vector3(0.5, -0.3, -0.35), wood_m, Vector3(-20, 0, 0))
	# prop
	var prop := Node3D.new()
	root.add_child(prop)
	prop.position = Vector3(1.85, 0, 0)
	limbs["prop"] = prop
	part(prop, box(0.06, 1.5, 0.12), Vector3(0, 0, 0), wood_m)
	part(prop, box(0.06, 0.12, 1.5), Vector3(0, 0, 0), wood_m)
	part(prop, sph(0.08), Vector3(0, 0, 0), metal_m)
	# MG over wing
	part(root, cyl(0.03, 0.03, 0.6), Vector3(0.6, 0.35, 0.1), metal_m, Vector3(0, 0, 90))
	# roundel / cross
	part(root, cyl(0.2, 0.2, 0.02), Vector3(0.1, 0.6, 1.5), accent_m, Vector3(90, 0, 0))
	part(root, cyl(0.2, 0.2, 0.02), Vector3(0.1, 0.6, -1.5), accent_m, Vector3(90, 0, 0))
	if side == "allies":
		part(root, cyl(0.1, 0.1, 0.025), Vector3(0.1, 0.61, 1.5), mat(Color(0.15, 0.25, 0.55), 0.5), Vector3(90, 0, 0))
	else:
		part(root, box(0.25, 0.02, 0.08), Vector3(0.1, 0.61, 1.5), mat(Color(0.1, 0.1, 0.1), 0.5))
		part(root, box(0.08, 0.02, 0.25), Vector3(0.1, 0.61, 1.5), mat(Color(0.1, 0.1, 0.1), 0.5))
