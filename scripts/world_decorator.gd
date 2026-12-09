extends Node3D
## High-performance environment batcher that builds perimeter boundary walls + fences,
## MultiMesh trees, bushes, streetlamps, benches, road lane dashes, and detailed multi-part buildings
## in minimal draw calls and physics shapes.

@export var map_half_size: Vector2 = Vector2(44.0, 44.0)
@export var fence_spacing: float = 3.2
@export var tree_positions: PackedVector3Array = PackedVector3Array()
@export var bush_positions: PackedVector3Array = PackedVector3Array()
@export var lamp_positions: PackedVector3Array = PackedVector3Array()
@export var bench_transforms: Array[Transform3D] = []
@export var road_dash_transforms: Array[Transform3D] = []
@export var road_loop_paths: Array[NodePath] = []
@export var house_positions: PackedVector3Array = PackedVector3Array()
@export var house_rotations_deg: PackedFloat32Array = PackedFloat32Array()
@export var house_colors: PackedColorArray = PackedColorArray()
@export var house_heights: PackedFloat32Array = PackedFloat32Array()
@export var pitched_roofs: bool = true

var _static_body: StaticBody3D
var _cloud_entries: Array[Dictionary] = []
var _cloud_time: float = 0.0


func _ready() -> void:
	_static_body = StaticBody3D.new()
	_static_body.collision_layer = 1
	_static_body.collision_mask = 0
	add_child(_static_body)

	_build_perimeter_boundary()
	_build_trees()
	_build_bushes()
	_build_streetlamps()
	_build_benches()
	_build_road_dashes()
	_build_houses()
	_build_clouds()


func _process(delta: float) -> void:
	if _cloud_entries.is_empty():
		return
	_cloud_time += delta
	for entry in _cloud_entries:
		var pos: Vector3 = entry["pos"]
		var speed: float = float(entry["speed"])
		pos.x += speed * delta
		pos.z += speed * 0.16 * delta
		if pos.x > 125.0:
			pos.x = -125.0
		if pos.z > 125.0:
			pos.z = -125.0
		entry["pos"] = pos
		var bob := sin(_cloud_time * 0.35 + float(entry["phase"])) * 0.25
		var mm: MultiMesh = entry["mm"]
		mm.set_instance_transform(int(entry["index"]), Transform3D(entry["basis"] as Basis, pos + Vector3(0.0, bob, 0.0)))


func _build_perimeter_boundary() -> void:
	var hx := map_half_size.x
	var hz := map_half_size.y
	var wall_h := 4.5
	var wall_t := 1.2

	# 4 solid invisible boundary colliders so player can never walk off the map
	_add_box_collider(Vector3(0, wall_h * 0.5, -hz - wall_t * 0.5), Vector3(hx * 2.0 + wall_t * 2.0, wall_h, wall_t))
	_add_box_collider(Vector3(0, wall_h * 0.5, hz + wall_t * 0.5), Vector3(hx * 2.0 + wall_t * 2.0, wall_h, wall_t))
	_add_box_collider(Vector3(-hx - wall_t * 0.5, wall_h * 0.5, 0), Vector3(wall_t, wall_h, hz * 2.0))
	_add_box_collider(Vector3(hx + wall_t * 0.5, wall_h * 0.5, 0), Vector3(wall_t, wall_h, hz * 2.0))

	# Visual perimeter posts & rails batched via MultiMesh
	var post_xforms: Array[Transform3D] = []
	var rail_xforms: Array[Transform3D] = []

	var steps_x := maxi(2, int(floor((hx * 2.0) / fence_spacing)))
	var dx := (hx * 2.0) / float(steps_x)
	for i in range(steps_x + 1):
		var px := -hx + float(i) * dx
		post_xforms.append(Transform3D(Basis.IDENTITY, Vector3(px, 0.55, -hz)))
		post_xforms.append(Transform3D(Basis.IDENTITY, Vector3(px, 0.55, hz)))
		if i < steps_x:
			var mid_x := px + dx * 0.5
			var rail_basis := Basis.IDENTITY.scaled(Vector3(dx, 1.0, 1.0))
			rail_xforms.append(Transform3D(rail_basis, Vector3(mid_x, 0.82, -hz)))
			rail_xforms.append(Transform3D(rail_basis, Vector3(mid_x, 0.82, hz)))

	var steps_z := maxi(2, int(floor((hz * 2.0) / fence_spacing)))
	var dz := (hz * 2.0) / float(steps_z)
	for j in range(1, steps_z):
		var pz := -hz + float(j) * dz
		post_xforms.append(Transform3D(Basis.IDENTITY, Vector3(-hx, 0.55, pz)))
		post_xforms.append(Transform3D(Basis.IDENTITY, Vector3(hx, 0.55, pz)))

	for j in range(steps_z):
		var mid_z := -hz + (float(j) + 0.5) * dz
		var rail_basis_z := Basis(Vector3.UP, PI * 0.5).scaled_local(Vector3(dz, 1.0, 1.0))
		rail_xforms.append(Transform3D(rail_basis_z, Vector3(-hx, 0.82, mid_z)))
		rail_xforms.append(Transform3D(rail_basis_z, Vector3(hx, 0.82, mid_z)))

	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.22, 1.1, 0.22)
	post_mesh.material = _make_mat(Color(0.86, 0.84, 0.78), 0.85, false)
	_create_multimesh("PerimeterPosts", post_mesh, post_xforms, PackedColorArray(), false)

	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(1.0, 0.14, 0.12)
	rail_mesh.material = _make_mat(Color(0.56, 0.42, 0.28), 0.85, false)
	_create_multimesh("PerimeterRails", rail_mesh, rail_xforms, PackedColorArray(), false)


func _build_trees() -> void:
	if tree_positions.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	var trunk_xforms: Array[Transform3D] = []
	var crown_xforms: Array[Transform3D] = []
	var crown_colors := PackedColorArray()

	for p in tree_positions:
		var s := rng.randf_range(0.85, 1.25)
		trunk_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), p + Vector3(0, 1.0 * s, 0)))
		crown_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), p + Vector3(0, 2.75 * s, 0)))
		var g := rng.randf_range(0.46, 0.64)
		crown_colors.append(Color(0.22, g, 0.24))
		_add_box_collider(p + Vector3(0, 1.0 * s, 0), Vector3(0.55 * s, 2.0 * s, 0.55 * s))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.2
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 2.0
	trunk_mesh.radial_segments = 7
	trunk_mesh.material = _make_mat(Color(0.45, 0.3, 0.18), 0.92, false)
	_create_multimesh("TreeTrunks", trunk_mesh, trunk_xforms, PackedColorArray(), true)

	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.35
	crown_mesh.height = 2.35
	crown_mesh.radial_segments = 12
	crown_mesh.rings = 7
	crown_mesh.material = _make_mat(Color.WHITE, 0.82, true)
	_create_multimesh("TreeCrowns", crown_mesh, crown_xforms, crown_colors, true)


func _build_bushes() -> void:
	if bush_positions.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var xforms: Array[Transform3D] = []
	var colors := PackedColorArray()

	for p in bush_positions:
		var s := rng.randf_range(0.75, 1.25)
		xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s * 1.15, s * 0.8, s * 1.15)), p + Vector3(0, 0.4 * s, 0)))
		colors.append(Color(0.24, rng.randf_range(0.5, 0.68), 0.26))

	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.62
	bush_mesh.height = 0.95
	bush_mesh.radial_segments = 7
	bush_mesh.rings = 4
	bush_mesh.material = _make_mat(Color.WHITE, 0.9, true)
	_create_multimesh("Bushes", bush_mesh, xforms, colors, false)


func _build_streetlamps() -> void:
	if lamp_positions.is_empty():
		return
	var pole_xforms: Array[Transform3D] = []
	var bulb_xforms: Array[Transform3D] = []

	for p in lamp_positions:
		pole_xforms.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.85, 0)))
		bulb_xforms.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 3.85, 0)))

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.1
	pole_mesh.height = 3.7
	pole_mesh.radial_segments = 8
	pole_mesh.material = _make_mat(Color(0.22, 0.24, 0.28), 0.6, false)
	_create_multimesh("LampPoles", pole_mesh, pole_xforms, PackedColorArray(), false)

	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.22
	bulb_mesh.height = 0.34
	bulb_mesh.radial_segments = 8
	bulb_mesh.rings = 4
	var bulb_mat := _make_mat(Color(1.0, 0.95, 0.72), 0.3, false)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.92, 0.65)
	bulb_mat.emission_energy_multiplier = 1.4
	bulb_mesh.material = bulb_mat
	_create_multimesh("LampBulbs", bulb_mesh, bulb_xforms, PackedColorArray(), false)


func _build_benches() -> void:
	if bench_transforms.is_empty():
		return
	var bench_mesh := BoxMesh.new()
	bench_mesh.size = Vector3(1.8, 0.48, 0.62)
	bench_mesh.material = _make_mat(Color(0.58, 0.36, 0.2), 0.85, false)
	_create_multimesh("Benches", bench_mesh, bench_transforms, PackedColorArray(), false)


func _build_road_dashes() -> void:
	for p in road_loop_paths:
		var path_node := get_node_or_null(p) as Path3D
		if path_node and path_node.curve and path_node.curve.get_baked_length() > 2.0:
			var curve := path_node.curve
			var length := curve.get_baked_length()
			var dist := 0.0
			while dist < length - 1.5:
				var xform := path_node.global_transform * curve.sample_baked_with_rotation(dist)
				# Align dash length along local -Z forward of the curve
				var dash_basis := xform.basis * Basis(Vector3.UP, PI * 0.5)
				road_dash_transforms.append(Transform3D(dash_basis, xform.origin + Vector3(0, 0.01, 0)))
				dist += 3.6

	if road_dash_transforms.is_empty():
		return
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(1.6, 0.02, 0.18)
	var dash_mat := _make_mat(Color(0.98, 0.89, 0.38), 0.72, false)
	dash_mat.emission_enabled = true
	dash_mat.emission = Color(0.98, 0.88, 0.35)
	dash_mat.emission_energy_multiplier = 0.08
	dash_mesh.material = dash_mat
	_create_multimesh("RoadDashes", dash_mesh, road_dash_transforms, PackedColorArray(), false)


func _build_houses() -> void:
	if house_positions.is_empty():
		return
	var body_xforms: Array[Transform3D] = []
	var body_colors := PackedColorArray()
	var roof_xforms: Array[Transform3D] = []
	var window_xforms: Array[Transform3D] = []
	var door_xforms: Array[Transform3D] = []

	for i in house_positions.size():
		var pos := house_positions[i]
		var yaw := deg_to_rad(house_rotations_deg[i]) if i < house_rotations_deg.size() else 0.0
		var col := house_colors[i] if i < house_colors.size() else Color(0.92, 0.84, 0.68)
		var h := house_heights[i] if i < house_heights.size() else 4.2
		var basis := Basis(Vector3.UP, yaw)

		var w := 6.4
		var d := 5.4
		body_xforms.append(Transform3D(basis.scaled_local(Vector3(1.0, h / 4.2, 1.0)), pos + Vector3(0, h * 0.5, 0)))
		body_colors.append(col)
		_add_box_collider(pos + Vector3(0, h * 0.5, 0), Vector3(w, h, d), basis)

		if pitched_roofs:
			roof_xforms.append(Transform3D(basis, pos + Vector3(0, h + 1.0, 0)))
		else:
			roof_xforms.append(Transform3D(basis, pos + Vector3(0, h + 0.22, 0)))

		# Door on front (+Z local)
		var door_offset := basis * Vector3(0, 1.0, d * 0.5 + 0.04)
		door_xforms.append(Transform3D(basis, pos + door_offset))

		# Front & back windows
		var floors := maxi(1, int(floor(h / 3.4)))
		for f in floors:
			var wy := 2.2 + float(f) * 3.0
			if wy + 0.6 < h:
				for wx in [-1.8, 1.8]:
					window_xforms.append(Transform3D(basis, pos + basis * Vector3(wx, wy, d * 0.5 + 0.04)))
					window_xforms.append(Transform3D(basis, pos + basis * Vector3(wx, wy, -d * 0.5 - 0.04)))

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(6.4, 4.2, 5.4)
	body_mesh.material = _make_mat(Color.WHITE, 0.85, true)
	_create_multimesh("HouseBodies", body_mesh, body_xforms, body_colors, true)

	if pitched_roofs:
		var roof_mesh := PrismMesh.new()
		roof_mesh.size = Vector3(7.0, 2.0, 5.9)
		roof_mesh.material = _make_mat(Color(0.72, 0.3, 0.24), 0.8, false)
		_create_multimesh("HouseRoofs", roof_mesh, roof_xforms, PackedColorArray(), true)
	else:
		var flat_roof := BoxMesh.new()
		flat_roof.size = Vector3(6.8, 0.44, 5.8)
		flat_roof.material = _make_mat(Color(0.32, 0.36, 0.42), 0.85, false)
		_create_multimesh("TowerRoofs", flat_roof, roof_xforms, PackedColorArray(), true)

	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(1.1, 2.0, 0.1)
	door_mesh.material = _make_mat(Color(0.42, 0.26, 0.16), 0.8, false)
	_create_multimesh("HouseDoors", door_mesh, door_xforms, PackedColorArray(), false)

	var win_mesh := BoxMesh.new()
	win_mesh.size = Vector3(1.1, 1.0, 0.1)
	var win_mat := _make_mat(Color(0.72, 0.88, 0.98), 0.18, false)
	win_mat.emission_enabled = true
	win_mat.emission = Color(0.98, 0.92, 0.68)
	win_mat.emission_energy_multiplier = 0.42
	win_mesh.material = win_mat
	_create_multimesh("HouseWindows", win_mesh, window_xforms, PackedColorArray(), false)


func _build_clouds() -> void:
	var colors := _resolve_cloud_colors()
	var top_col: Color = colors["top"]
	var bottom_col: Color = colors["bottom"]

	var cloud_mat := _make_mat(Color.WHITE, 0.95, true)
	cloud_mat.disable_fog = true
	cloud_mat.emission_enabled = true
	cloud_mat.emission = top_col
	cloud_mat.emission_energy_multiplier = 0.24

	var puff_presets: Array = [
		[
			{ "c": Vector3(0.0, 0.35, 0.0), "r": Vector3(2.2, 1.35, 1.7) },
			{ "c": Vector3(-1.7, 0.1, 0.25), "r": Vector3(1.45, 0.95, 1.3) },
			{ "c": Vector3(1.8, 0.15, -0.2), "r": Vector3(1.55, 1.0, 1.35) },
			{ "c": Vector3(-0.6, 0.65, -0.45), "r": Vector3(1.35, 1.05, 1.2) },
			{ "c": Vector3(0.75, 0.55, 0.4), "r": Vector3(1.25, 0.95, 1.15) },
		],
		[
			{ "c": Vector3(0.0, 0.45, 0.0), "r": Vector3(2.5, 1.5, 1.9) },
			{ "c": Vector3(-2.1, 0.1, -0.15), "r": Vector3(1.6, 1.0, 1.4) },
			{ "c": Vector3(2.2, 0.08, 0.3), "r": Vector3(1.5, 0.95, 1.35) },
			{ "c": Vector3(-0.9, 0.85, 0.2), "r": Vector3(1.4, 1.15, 1.25) },
			{ "c": Vector3(1.0, 0.72, -0.35), "r": Vector3(1.5, 1.15, 1.3) },
			{ "c": Vector3(0.1, 0.2, 1.1), "r": Vector3(1.35, 0.85, 1.15) },
		],
		[
			{ "c": Vector3(0.0, 0.3, 0.0), "r": Vector3(1.9, 1.25, 1.55) },
			{ "c": Vector3(-1.4, 0.12, 0.15), "r": Vector3(1.25, 0.88, 1.15) },
			{ "c": Vector3(1.35, 0.18, -0.15), "r": Vector3(1.3, 0.92, 1.15) },
			{ "c": Vector3(0.25, 0.68, 0.05), "r": Vector3(1.15, 0.95, 1.05) },
		],
	]

	var cloud_meshes: Array[ArrayMesh] = []
	for preset in puff_presets:
		var mesh := _build_cloud_mesh(preset, top_col, bottom_col)
		mesh.surface_set_material(0, cloud_mat)
		cloud_meshes.append(mesh)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	var bucket_xforms: Array = [[], [], []]
	var bucket_meta: Array = [[], [], []]

	for i in 28:
		var variant := i % 3
		var pos := Vector3(
			rng.randf_range(-115.0, 115.0),
			rng.randf_range(25.0, 44.0),
			rng.randf_range(-115.0, 115.0)
		)
		var sc := rng.randf_range(1.6, 3.4)
		var yaw := rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.82, 1.1), sc * rng.randf_range(0.85, 1.15)))
		bucket_xforms[variant].append(Transform3D(basis, pos))
		bucket_meta[variant].append({
			"pos": pos,
			"basis": basis,
			"speed": rng.randf_range(0.65, 1.45),
			"phase": rng.randf_range(0.0, TAU),
		})

	for v in 3:
		var xforms: Array[Transform3D] = []
		for xf in bucket_xforms[v]:
			xforms.append(xf as Transform3D)
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cloud_meshes[v]
		mm.instance_count = xforms.size()
		for idx in xforms.size():
			mm.set_instance_transform(idx, xforms[idx])
			var meta: Dictionary = bucket_meta[v][idx]
			_cloud_entries.append({
				"mm": mm,
				"index": idx,
				"pos": meta["pos"],
				"basis": meta["basis"],
				"speed": meta["speed"],
				"phase": meta["phase"],
			})

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "SkyClouds_%d" % v
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _resolve_cloud_colors() -> Dictionary:
	var top_col := Color(1.0, 1.0, 1.0)
	var bottom_col := Color(0.80, 0.89, 0.98)
	var parent := get_parent()
	if parent:
		var we := parent.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if we and we.environment and we.environment.sky and we.environment.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat := we.environment.sky.sky_material as ProceduralSkyMaterial
			var horizon := sky_mat.sky_horizon_color
			if horizon.r > horizon.b + 0.15:
				top_col = Color(1.0, 0.92, 0.84)
				bottom_col = Color(0.76, 0.64, 0.76)
	return { "top": top_col, "bottom": bottom_col }


func _build_cloud_mesh(puffs: Array, top_col: Color, bottom_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 7
	var segs := 11

	for puff in puffs:
		var c: Vector3 = puff["c"]
		var r: Vector3 = puff["r"]
		var grid: Array = []
		for lat in range(rings + 1):
			var theta := PI * float(lat) / float(rings)
			var sin_t := sin(theta)
			var cos_t := cos(theta)
			var row: Array[Dictionary] = []
			for lon in range(segs + 1):
				var phi := TAU * float(lon) / float(segs)
				var u := Vector3(sin_t * cos(phi), cos_t, sin_t * sin(phi))
				var y_off := u.y * r.y * (0.46 if u.y < 0.0 else 1.0)
				var p := c + Vector3(u.x * r.x, y_off, u.z * r.z)
				var shade_t := clampf((p.y + 0.55) / 2.1, 0.0, 1.0)
				var col := bottom_col.lerp(top_col, pow(shade_t, 0.75))
				row.append({ "pos": p, "col": col, "hint": u })
			grid.append(row)

		for lat in rings:
			for lon in segs:
				var v00: Dictionary = grid[lat][lon]
				var v10: Dictionary = grid[lat][lon + 1]
				var v11: Dictionary = grid[lat + 1][lon + 1]
				var v01: Dictionary = grid[lat + 1][lon]
				var hint := (
					(v00["hint"] as Vector3) +
					(v10["hint"] as Vector3) +
					(v11["hint"] as Vector3) +
					(v01["hint"] as Vector3)
				).normalized()
				_add_cloud_tri(st, v00, v10, v11, hint)
				_add_cloud_tri(st, v00, v11, v01, hint)

	st.index()
	st.generate_normals()
	return st.commit()


func _add_cloud_tri(st: SurfaceTool, a: Dictionary, b: Dictionary, c: Dictionary, outward_hint: Vector3) -> void:
	var pa: Vector3 = a["pos"]
	var pb: Vector3 = b["pos"]
	var pc: Vector3 = c["pos"]
	var n := (pa - pc).cross(pa - pb)
	if n.length_squared() < 1e-10:
		return
	if n.dot(outward_hint) >= 0.0:
		st.set_color(a["col"])
		st.add_vertex(pa)
		st.set_color(b["col"])
		st.add_vertex(pb)
		st.set_color(c["col"])
		st.add_vertex(pc)
	else:
		st.set_color(a["col"])
		st.add_vertex(pa)
		st.set_color(c["col"])
		st.add_vertex(pc)
		st.set_color(b["col"])
		st.add_vertex(pb)


func _create_multimesh(node_name: String, mesh: Mesh, xforms: Array[Transform3D], colors: PackedColorArray, cast_shadows: bool) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors.size() == xforms.size()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _add_box_collider(center: Vector3, box_size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape_node.shape = box
	shape_node.transform = Transform3D(basis, center)
	_static_body.add_child(shape_node)


func _make_mat(color: Color, roughness: float, use_vertex_color: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.vertex_color_use_as_albedo = use_vertex_color
	return mat
