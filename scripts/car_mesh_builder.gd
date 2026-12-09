extends RefCounted
## Procedural sculpted vehicle mesh generator using SurfaceTool.
## Generates cached, beveled multi-surface meshes for Sedan/Taxi/Van bodies,
## flush-framed cabins with A/B/C pillars, 5-spoke alloy wheels with curved tires,
## wrap-around bumpers, slatted grilles, side mirrors, headlights, and taxi toppers.

static var _cache: Dictionary = {}


static func get_meshes() -> Dictionary:
	if not _cache.is_empty():
		return _cache

	_cache = {
		"chassis": _build_chassis_mesh(),
		"cabin": _build_cabin_mesh(),
		"van_body": _build_van_body_mesh(),
		"wheel": _build_wheel_mesh(),
		"bumper_front": _build_bumper_mesh(true),
		"bumper_rear": _build_bumper_mesh(false),
		"grille": _build_grille_mesh(),
		"headlight_l": _build_headlight_mesh(true),
		"headlight_r": _build_headlight_mesh(false),
		"mirror_l": _build_mirror_mesh(true),
		"mirror_r": _build_mirror_mesh(false),
		"taxi_sign": _build_taxi_sign_mesh(),
		"taillight": _build_taillight_mesh(),
	}
	return _cache


static func _build_chassis_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()

	# Surface 0: Painted sculpted outer body (sloped hood, rounded shoulders, wheel-arch flares)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_stations: Array[float] = [
		-1.90, -1.82, -1.68, -1.56, -1.36, -1.15, -0.94, -0.74,
		-0.58, -0.20, 0.25, 0.65, 0.88, 1.05, 1.24, 1.44, 1.62, 1.78, 1.88
	]
	var profiles: Array = []

	for z in z_stations:
		var hw := 0.89
		if z < -1.66:
			var t := clampf((-z - 1.66) / 0.24, 0.0, 1.0)
			hw = lerpf(0.89, 0.72, t * t)
		elif z > 1.56:
			var t := clampf((z - 1.56) / 0.32, 0.0, 1.0)
			hw = lerpf(0.89, 0.75, t * t)

		var wd_front := absf(z + 1.15)
		var wd_rear := absf(z - 1.15)
		var wd := minf(wd_front, wd_rear)
		var flare := 0.0
		var y_bot := 0.25
		if z < -1.65:
			y_bot = lerpf(0.25, 0.33, clampf((-z - 1.65) / 0.25, 0.0, 1.0))
		elif z > 1.62:
			y_bot = lerpf(0.25, 0.34, clampf((z - 1.62) / 0.26, 0.0, 1.0))

		if wd < 0.42:
			var arch_t := wd / 0.42
			var arch_lift := sqrt(maxf(0.0, 1.0 - arch_t * arch_t))
			y_bot = maxf(y_bot, 0.25 + 0.47 * arch_lift)
			flare = 0.036 * cos(arch_t * PI * 0.5)

		var y_top := 0.84
		var crown := 0.015
		if z < -0.72:
			var ht := clampf((-z - 0.72) / 1.18, 0.0, 1.0)
			y_top = lerpf(0.84, 0.60, pow(ht, 1.35))
			crown = 0.032 * sin(ht * PI)
		elif z > 0.94:
			var rt := clampf((z - 0.94) / 0.94, 0.0, 1.0)
			y_top = lerpf(0.84, 0.78, rt * rt)
			crown = 0.018 * (1.0 - rt)

		var hw_bot := hw + flare * 0.85
		var hw_mid := hw + 0.028 + flare
		var hw_top := hw - 0.055
		var y_mid := lerpf(y_bot, y_top, 0.46)
		if wd < 0.42:
			y_mid = maxf(y_mid, y_bot + 0.05)

		profiles.append([
			Vector3(-hw_bot, y_bot, z),
			Vector3(-hw_mid, y_mid, z),
			Vector3(-hw_top, y_top - 0.025, z),
			Vector3(0.0, y_top + crown, z),
			Vector3(hw_top, y_top - 0.025, z),
			Vector3(hw_mid, y_mid, z),
			Vector3(hw_bot, y_bot, z),
		])

	for i in range(profiles.size() - 1):
		var r0: Array = profiles[i]
		var r1: Array = profiles[i + 1]
		for j in range(r0.size() - 1):
			var p00: Vector3 = r0[j]
			var p10: Vector3 = r0[j + 1]
			var p11: Vector3 = r1[j + 1]
			var p01: Vector3 = r1[j]
			var hint := Vector3.UP
			if j == 0:
				hint = Vector3(-1.0, -0.15, 0.0)
			elif j == 1:
				hint = Vector3(-0.8, 0.5, 0.0)
			elif j == 4:
				hint = Vector3(0.8, 0.5, 0.0)
			elif j == 5:
				hint = Vector3(1.0, -0.15, 0.0)
			_add_quad(st, p00, p10, p11, p01, hint.normalized())

	# Cap front nose & rear tail
	_cap_profile(st, profiles[0], Vector3.FORWARD)
	_cap_profile(st, profiles[profiles.size() - 1], Vector3.BACK)

	st.index()
	st.generate_normals()
	var mesh := st.commit()

	# Surface 1: Dark matte underbody & recessed wheel-well liner
	var st_under := SurfaceTool.new()
	st_under.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st_under, Vector3(0.0, 0.49, -0.02), Vector3(1.48, 0.46, 3.42), 0.03)
	_add_beveled_box(st_under, Vector3(0.0, 0.24, 0.0), Vector3(1.66, 0.06, 2.02), 0.02)
	st_under.index()
	st_under.generate_normals()
	mesh = st_under.commit(mesh)

	var under_mat := StandardMaterial3D.new()
	under_mat.albedo_color = Color(0.11, 0.12, 0.14, 1.0)
	under_mat.roughness = 0.92
	mesh.surface_set_material(1, under_mat)
	return mesh


static func _build_cabin_mesh() -> ArrayMesh:
	# Surface 0: Painted roof + A/B/C pillars + window frame rails
	var st_paint := SurfaceTool.new()
	st_paint.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Crowned roof slab
	_add_tapered_prism(
		st_paint,
		Vector3(0.0, 1.36, 0.25),
		Vector2(1.36, 1.04),
		Vector2(1.24, 0.94),
		0.08,
		0.035
	)

	# Left & Right A-pillars (windshield sides)
	for sx in [-1.0, 1.0]:
		_add_beam(st_paint, Vector3(sx * 0.77, 0.82, -0.73), Vector3(sx * 0.64, 1.36, -0.22), 0.075, 0.075)
		# B-pillars (center vertical divider)
		_add_beam(st_paint, Vector3(sx * 0.80, 0.82, 0.22), Vector3(sx * 0.66, 1.37, 0.22), 0.085, 0.065)
		# C-pillars (rear sloped pillars)
		_add_beam(st_paint, Vector3(sx * 0.78, 0.82, 1.20), Vector3(sx * 0.64, 1.36, 0.74), 0.12, 0.085)
		# Side window top cantrail
		_add_beam(st_paint, Vector3(sx * 0.65, 1.36, -0.22), Vector3(sx * 0.65, 1.36, 0.74), 0.06, 0.06)

	# Lower windshield cowl & rear deck trim
	_add_beveled_box(st_paint, Vector3(0.0, 0.835, -0.72), Vector3(1.56, 0.05, 0.09), 0.015)
	_add_beveled_box(st_paint, Vector3(0.0, 0.835, 1.18), Vector3(1.54, 0.05, 0.09), 0.015)

	st_paint.index()
	st_paint.generate_normals()
	var mesh := st_paint.commit()

	# Surface 1: Flush glossy tinted glass (front windshield, rear glass, side windows)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Front windshield
	_add_sloped_pane(
		st_glass,
		Vector3(-0.71, 0.84, -0.71), Vector3(0.71, 0.84, -0.71),
		Vector3(0.59, 1.34, -0.23), Vector3(-0.59, 1.34, -0.23),
		0.03
	)
	# Rear window
	_add_sloped_pane(
		st_glass,
		Vector3(0.70, 0.84, 1.16), Vector3(-0.70, 0.84, 1.16),
		Vector3(-0.59, 1.34, 0.75), Vector3(0.59, 1.34, 0.75),
		0.03
	)
	# Left & Right side glass panes (recessed slightly inside pillar plane)
	for sx in [-1.0, 1.0]:
		var bl := Vector3(sx * 0.74, 0.84, -0.66)
		var br := Vector3(sx * 0.74, 0.84, 1.08)
		var tr := Vector3(sx * 0.62, 1.33, 0.72)
		var tl := Vector3(sx * 0.62, 1.33, -0.20)
		if sx < 0.0:
			_add_sloped_pane(st_glass, br, bl, tl, tr, 0.03)
		else:
			_add_sloped_pane(st_glass, bl, br, tr, tl, 0.03)

	st_glass.index()
	st_glass.generate_normals()
	mesh = st_glass.commit(mesh)
	mesh.surface_set_material(1, _make_glass_material())
	return mesh


static func _build_van_body_mesh() -> ArrayMesh:
	# Surface 0: Sculpted painted van upper cabin & cargo shell
	var st_paint := SurfaceTool.new()
	st_paint.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Rear cargo shell with chamfered upper roof edges (z = -0.10 .. +1.82)
	var z_van: Array[float] = [-0.14, 0.15, 0.70, 1.25, 1.66, 1.82]
	var van_rings: Array = []
	for z in z_van:
		var taper := 0.0
		if z > 1.60:
			taper = (z - 1.60) / 0.22 * 0.07
		var hw_b := 0.85 - taper
		var hw_m := 0.83 - taper
		var hw_r := 0.71 - taper
		var y_r := 1.63 - taper * 0.35
		var y_b := 0.76 if z > 1.0 else 0.81
		van_rings.append([
			Vector3(-hw_b, y_b, z),
			Vector3(-hw_m, 1.44, z),
			Vector3(-hw_r, y_r, z),
			Vector3(0.0, y_r + 0.045, z),
			Vector3(hw_r, y_r, z),
			Vector3(hw_m, 1.44, z),
			Vector3(hw_b, 0.82, z),
		])

	for i in range(van_rings.size() - 1):
		var r0: Array = van_rings[i]
		var r1: Array = van_rings[i + 1]
		for j in range(r0.size() - 1):
			var hint := Vector3.UP
			if j == 0:
				hint = Vector3.LEFT
			elif j == 1:
				hint = Vector3(-0.7, 0.7, 0.0)
			elif j == 4:
				hint = Vector3(0.7, 0.7, 0.0)
			elif j == 5:
				hint = Vector3.RIGHT
			_add_quad(st_paint, r0[j], r0[j + 1], r1[j + 1], r1[j], hint.normalized())

	_cap_profile(st_paint, van_rings[van_rings.size() - 1], Vector3.BACK)

	# Van cab front roof header + A-pillars (z = -0.74 .. -0.14)
	_add_tapered_prism(
		st_paint,
		Vector3(0.0, 1.61, -0.25),
		Vector2(1.44, 0.34),
		Vector2(1.36, 0.26),
		0.09,
		0.03
	)
	for sx in [-1.0, 1.0]:
		_add_beam(st_paint, Vector3(sx * 0.78, 0.82, -0.74), Vector3(sx * 0.70, 1.60, -0.36), 0.085, 0.085)
		_add_beam(st_paint, Vector3(sx * 0.70, 1.60, -0.36), Vector3(sx * 0.71, 1.62, -0.10), 0.075, 0.075)
		# Side decorative cargo ribs
		_add_beveled_box(st_paint, Vector3(sx * 0.84, 1.16, 0.86), Vector3(0.03, 0.05, 1.50), 0.01)

	st_paint.index()
	st_paint.generate_normals()
	var mesh := st_paint.commit()

	# Surface 1: Van glass (steep front windshield, cab side windows, rear window)
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	_add_sloped_pane(
		st_glass,
		Vector3(-0.72, 0.85, -0.72), Vector3(0.72, 0.85, -0.72),
		Vector3(0.65, 1.56, -0.37), Vector3(-0.65, 1.56, -0.37),
		0.03
	)
	# Rear cargo window
	_add_beveled_box(st_glass, Vector3(0.0, 1.24, 1.81), Vector3(1.16, 0.42, 0.04), 0.01)
	# Cab side windows
	for sx in [-1.0, 1.0]:
		var bl := Vector3(sx * 0.79, 0.86, -0.68)
		var br := Vector3(sx * 0.79, 0.86, -0.14)
		var tr := Vector3(sx * 0.72, 1.52, -0.14)
		var tl := Vector3(sx * 0.70, 1.52, -0.35)
		if sx < 0.0:
			_add_sloped_pane(st_glass, br, bl, tl, tr, 0.03)
		else:
			_add_sloped_pane(st_glass, bl, br, tr, tl, 0.03)

	st_glass.index()
	st_glass.generate_normals()
	mesh = st_glass.commit(mesh)
	mesh.surface_set_material(1, _make_glass_material())

	# Surface 2: Dark roof rack rails & crossbars
	var st_rack := SurfaceTool.new()
	st_rack.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		_add_beveled_box(st_rack, Vector3(sx * 0.56, 1.67, 0.72), Vector3(0.05, 0.05, 1.75), 0.01)
	for cz in [0.05, 0.72, 1.38]:
		_add_beveled_box(st_rack, Vector3(0.0, 1.68, cz), Vector3(1.14, 0.035, 0.05), 0.008)
	st_rack.index()
	st_rack.generate_normals()
	mesh = st_rack.commit(mesh)

	var rack_mat := StandardMaterial3D.new()
	rack_mat.albedo_color = Color(0.16, 0.18, 0.21, 1.0)
	rack_mat.roughness = 0.65
	mesh.surface_set_material(2, rack_mat)
	return mesh


static func _build_wheel_mesh() -> ArrayMesh:
	# Axle is along X so wheels spin around X cleanly with rotation.x
	var segs := 20

	# Surface 0: Rounded rubber tire
	var st_tire := SurfaceTool.new()
	st_tire.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Profile points (x_pos, radius) around tire cross-section
	var tire_prof: Array[Vector2] = [
		Vector2(-0.10, 0.20),
		Vector2(-0.125, 0.29),
		Vector2(-0.10, 0.34),
		Vector2(0.10, 0.34),
		Vector2(0.125, 0.29),
		Vector2(0.10, 0.20),
	]
	var tire_rings: Array = []
	for pt in tire_prof:
		var ring: Array[Vector3] = []
		for i in segs:
			var ang := (float(i) / float(segs)) * TAU
			ring.append(Vector3(pt.x, cos(ang) * pt.y, sin(ang) * pt.y))
		tire_rings.append(ring)

	for r in range(tire_rings.size() - 1):
		var r0: Array = tire_rings[r]
		var r1: Array = tire_rings[r + 1]
		for i in segs:
			var j := (i + 1) % segs
			var p00: Vector3 = r0[i]
			var p10: Vector3 = r0[j]
			var p11: Vector3 = r1[j]
			var p01: Vector3 = r1[i]
			var mid: Vector3 = (p00 + p10 + p11 + p01) * 0.25
			var hint := Vector3(mid.x * 0.3, mid.y, mid.z).normalized()
			if r == 0:
				hint = Vector3(-1.0, 0.0, 0.0)
			elif r == tire_rings.size() - 2:
				hint = Vector3(1.0, 0.0, 0.0)
			_add_quad(st_tire, p00, p10, p11, p01, hint)

	st_tire.index()
	st_tire.generate_normals()
	var mesh := st_tire.commit()

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.11, 0.11, 0.13, 1.0)
	tire_mat.roughness = 0.88
	mesh.surface_set_material(0, tire_mat)

	# Surface 1: Metallic 5-spoke alloy rim & hub
	var st_rim := SurfaceTool.new()
	st_rim.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Inner wheel dish & outer rim lip on both faces
	for sx in [-1.0, 1.0]:
		var center_pt := Vector3(sx * 0.075, 0.0, 0.0)
		var dish_ring: Array[Vector3] = []
		var lip_ring: Array[Vector3] = []
		for i in segs:
			var ang := (float(i) / float(segs)) * TAU
			dish_ring.append(Vector3(sx * 0.075, cos(ang) * 0.205, sin(ang) * 0.205))
			lip_ring.append(Vector3(sx * 0.105, cos(ang) * 0.21, sin(ang) * 0.21))
		var out_dir := Vector3(sx, 0.0, 0.0)
		for i in segs:
			var j := (i + 1) % segs
			_add_tri(st_rim, center_pt, dish_ring[i], dish_ring[j], out_dir)
			_add_quad(st_rim, dish_ring[i], dish_ring[j], lip_ring[j], lip_ring[i], out_dir)

	# 5 radial spokes + center hub cap
	for k in 5:
		var ang := (float(k) / 5.0) * TAU
		var dir_yz := Vector3(0.0, cos(ang), sin(ang))
		var p_in := dir_yz * 0.04
		var p_out := dir_yz * 0.195
		for sx in [-1.0, 1.0]:
			_add_beam(st_rim, Vector3(sx * 0.095, p_in.y, p_in.z), Vector3(sx * 0.095, p_out.y, p_out.z), 0.036, 0.024)

	_add_beveled_box(st_rim, Vector3.ZERO, Vector3(0.23, 0.09, 0.09), 0.018)

	st_rim.index()
	st_rim.generate_normals()
	mesh = st_rim.commit(mesh)

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.80, 0.82, 0.86, 1.0)
	rim_mat.metallic = 0.65
	rim_mat.roughness = 0.28
	mesh.surface_set_material(1, rim_mat)
	return mesh


static func _build_bumper_mesh(is_front: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sign_z := -1.0 if is_front else 1.0
	# Curved wrap-around bumper profile
	var pts: Array[Vector3] = [
		Vector3(-0.84, 0.31, sign_z * -0.14),
		Vector3(-0.74, 0.31, sign_z * 0.04),
		Vector3(0.0, 0.31, sign_z * 0.09),
		Vector3(0.74, 0.31, sign_z * 0.04),
		Vector3(0.84, 0.31, sign_z * -0.14),
	]
	for i in range(pts.size() - 1):
		_add_beam(st, pts[i], pts[i + 1], 0.16, 0.13)
	st.index()
	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.17, 0.20, 1.0)
	mat.roughness = 0.72
	mesh.surface_set_material(0, mat)
	return mesh


static func _build_grille_mesh() -> ArrayMesh:
	# Surface 0: Dark grille mesh & slats
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st, Vector3(0.0, 0.48, -1.89), Vector3(0.68, 0.18, 0.05), 0.012)
	st.index()
	st.generate_normals()
	var mesh := st.commit()

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.10, 0.11, 0.13, 1.0)
	dark_mat.roughness = 0.8
	mesh.surface_set_material(0, dark_mat)

	# Surface 1: Chrome/silver grille frame & horizontal slats
	var st_chrome := SurfaceTool.new()
	st_chrome.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st_chrome, Vector3(0.0, 0.57, -1.895), Vector3(0.72, 0.025, 0.055), 0.006)
	_add_beveled_box(st_chrome, Vector3(0.0, 0.39, -1.895), Vector3(0.72, 0.025, 0.055), 0.006)
	_add_beveled_box(st_chrome, Vector3(0.0, 0.48, -1.905), Vector3(0.64, 0.022, 0.04), 0.005)
	st_chrome.index()
	st_chrome.generate_normals()
	mesh = st_chrome.commit(mesh)

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.84, 0.86, 0.90, 1.0)
	chrome_mat.metallic = 0.72
	chrome_mat.roughness = 0.22
	mesh.surface_set_material(1, chrome_mat)

	# Surface 2: Front & Rear License Plates
	var st_plate := SurfaceTool.new()
	st_plate.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st_plate, Vector3(0.0, 0.33, -1.94), Vector3(0.36, 0.11, 0.02), 0.005)
	_add_beveled_box(st_plate, Vector3(0.0, 0.56, 1.885), Vector3(0.36, 0.11, 0.02), 0.005)
	st_plate.index()
	st_plate.generate_normals()
	mesh = st_plate.commit(mesh)

	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.95, 0.94, 0.88, 1.0)
	plate_mat.roughness = 0.45
	mesh.surface_set_material(2, plate_mat)
	return mesh


static func _build_headlight_mesh(is_left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sx := -1.0 if is_left else 1.0
	_add_beam(st, Vector3(0.0, 0.0, 0.0), Vector3(sx * 0.12, 0.02, 0.08), 0.18, 0.14)
	st.index()
	st.generate_normals()
	return st.commit()


static func _build_taillight_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st, Vector3.ZERO, Vector3(0.32, 0.14, 0.06), 0.015)
	st.index()
	st.generate_normals()
	return st.commit()


static func _build_mirror_mesh(is_left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sx := -1.0 if is_left else 1.0
	_add_beam(st, Vector3(0.0, 0.0, 0.0), Vector3(sx * 0.08, 0.03, 0.02), 0.03, 0.04)
	_add_beveled_box(st, Vector3(sx * 0.11, 0.03, 0.03), Vector3(0.11, 0.075, 0.065), 0.016)
	st.index()
	st.generate_normals()
	return st.commit()


static func _build_taxi_sign_mesh() -> ArrayMesh:
	# Surface 0: Glowing yellow TAXI topper
	var st_sign := SurfaceTool.new()
	st_sign.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tapered_prism(st_sign, Vector3(0.0, 0.04, 0.0), Vector2(0.58, 0.24), Vector2(0.46, 0.16), 0.13, 0.01)
	st_sign.index()
	st_sign.generate_normals()
	var mesh := st_sign.commit()

	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color(1.0, 0.90, 0.24, 1.0)
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(1.0, 0.84, 0.18, 1.0)
	sign_mat.emission_energy_multiplier = 1.3
	mesh.surface_set_material(0, sign_mat)

	# Surface 1: Dark magnetic base pad
	var st_base := SurfaceTool.new()
	st_base.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st_base, Vector3(0.0, -0.04, 0.0), Vector3(0.62, 0.04, 0.26), 0.01)
	st_base.index()
	st_base.generate_normals()
	mesh = st_base.commit(mesh)

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.14, 0.15, 0.18, 1.0)
	base_mat.roughness = 0.75
	mesh.surface_set_material(1, base_mat)
	return mesh


static func _make_glass_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.56, 0.74, 1.0)
	mat.metallic = 0.42
	mat.roughness = 0.10
	return mat


static func _cap_profile(st: SurfaceTool, prof: Array, outward_dir: Vector3) -> void:
	var center := Vector3.ZERO
	for p in prof:
		center += p as Vector3
	center /= float(prof.size())
	center.y = lerpf((prof[0] as Vector3).y, (prof[3] as Vector3).y, 0.45)

	for i in range(prof.size() - 1):
		_add_tri(st, center, prof[i], prof[i + 1], outward_dir)
	_add_tri(st, center, prof[prof.size() - 1], prof[0], outward_dir)


static func _add_tapered_prism(
	st: SurfaceTool,
	center: Vector3,
	bot_size: Vector2,
	top_size: Vector2,
	height: float,
	crown_y: float
) -> void:
	var hx0 := bot_size.x * 0.5
	var hz0 := bot_size.y * 0.5
	var hx1 := top_size.x * 0.5
	var hz1 := top_size.y * 0.5
	var y0 := center.y - height * 0.5
	var y1 := center.y + height * 0.5

	var b0 := Vector3(center.x - hx0, y0, center.z - hz0)
	var b1 := Vector3(center.x + hx0, y0, center.z - hz0)
	var b2 := Vector3(center.x + hx0, y0, center.z + hz0)
	var b3 := Vector3(center.x - hx0, y0, center.z + hz0)

	var t0 := Vector3(center.x - hx1, y1, center.z - hz1)
	var t1 := Vector3(center.x + hx1, y1, center.z - hz1)
	var t2 := Vector3(center.x + hx1, y1, center.z + hz1)
	var t3 := Vector3(center.x - hx1, y1, center.z + hz1)
	var peak := Vector3(center.x, y1 + crown_y, center.z)

	_add_quad(st, b0, b1, t1, t0, Vector3.FORWARD)
	_add_quad(st, b1, b2, t2, t1, Vector3.RIGHT)
	_add_quad(st, b2, b3, t3, t2, Vector3.BACK)
	_add_quad(st, b3, b0, t0, t3, Vector3.LEFT)
	_add_quad(st, b3, b2, b1, b0, Vector3.DOWN)

	_add_tri(st, peak, t0, t1, Vector3.UP)
	_add_tri(st, peak, t1, t2, Vector3.UP)
	_add_tri(st, peak, t2, t3, Vector3.UP)
	_add_tri(st, peak, t3, t0, Vector3.UP)


static func _add_beveled_box(st: SurfaceTool, center: Vector3, size: Vector3, bevel: float) -> void:
	var hx := maxf(0.005, size.x * 0.5 - bevel)
	var hy := maxf(0.005, size.y * 0.5 - bevel)
	var hz := maxf(0.005, size.z * 0.5 - bevel)
	var b := minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.35)
	_add_tapered_prism(
		st,
		center - Vector3(0.0, size.y * 0.5 - b * 0.5, 0.0),
		Vector2(hx * 2.0, hz * 2.0),
		Vector2((hx + b) * 2.0, (hz + b) * 2.0),
		b,
		0.0
	)
	_add_tapered_prism(
		st,
		center,
		Vector2((hx + b) * 2.0, (hz + b) * 2.0),
		Vector2((hx + b) * 2.0, (hz + b) * 2.0),
		hy * 2.0,
		0.0
	)
	_add_tapered_prism(
		st,
		center + Vector3(0.0, size.y * 0.5 - b * 0.5, 0.0),
		Vector2((hx + b) * 2.0, (hz + b) * 2.0),
		Vector2(hx * 2.0, hz * 2.0),
		b,
		0.0
	)


static func _add_beam(st: SurfaceTool, p0: Vector3, p1: Vector3, width: float, height: float) -> void:
	var dir := (p1 - p0).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.92:
		up = Vector3.FORWARD
	var right := dir.cross(up).normalized() * (width * 0.5)
	var ortho_up := right.normalized().cross(dir).normalized() * (height * 0.5)

	var a0 := p0 - right - ortho_up
	var a1 := p0 + right - ortho_up
	var a2 := p0 + right + ortho_up
	var a3 := p0 - right + ortho_up

	var b0 := p1 - right - ortho_up
	var b1 := p1 + right - ortho_up
	var b2 := p1 + right + ortho_up
	var b3 := p1 - right + ortho_up

	_add_quad(st, a0, a1, b1, b0, -ortho_up)
	_add_quad(st, a1, a2, b2, b1, right)
	_add_quad(st, a2, a3, b3, b2, ortho_up)
	_add_quad(st, a3, a0, b0, b3, -right)
	_add_quad(st, a3, a2, a1, a0, -dir)
	_add_quad(st, b0, b1, b2, b3, dir)


static func _add_sloped_pane(
	st: SurfaceTool,
	bl: Vector3,
	br: Vector3,
	tr: Vector3,
	tl: Vector3,
	thickness: float
) -> void:
	var outward := (bl - tr).cross(bl - br).normalized()
	if outward.length_squared() < 0.01:
		return
	var offset := outward * (thickness * 0.5)
	var f0 := bl + offset
	var f1 := br + offset
	var f2 := tr + offset
	var f3 := tl + offset
	var k0 := bl - offset
	var k1 := br - offset
	var k2 := tr - offset
	var k3 := tl - offset

	_add_quad(st, f0, f1, f2, f3, outward)
	_add_quad(st, k3, k2, k1, k0, -outward)
	_add_quad(st, k0, k1, f1, f0, (bl - tl).normalized())
	_add_quad(st, k1, k2, f2, f1, (br - bl).normalized())
	_add_quad(st, k2, k3, f3, f2, (tl - bl).normalized())
	_add_quad(st, k3, k0, f0, f3, (bl - br).normalized())


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward_hint: Vector3) -> void:
	_add_tri(st, a, b, c, outward_hint)
	_add_tri(st, a, c, d, outward_hint)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward_hint: Vector3) -> void:
	var n := (a - c).cross(a - b)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward_hint) >= 0.0:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	else:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
