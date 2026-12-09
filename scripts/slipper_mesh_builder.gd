extends RefCounted
## Procedural cozy house-slipper mesh generator using SurfaceTool.
## Builds anatomically contoured Left and Right slipper meshes (beveled outsole,
## domed moccasin upper with stitched ridge, plush fleece lining, and rolled sherpa cuff)
## and caches them so player and target cars share geometry with zero runtime overhead.

static var _cache: Dictionary = {}


static func get_meshes(is_left: bool) -> Dictionary:
	var key := "L" if is_left else "R"
	if _cache.has(key):
		return _cache[key] as Dictionary

	var meshes := {
		"sole": _build_sole_mesh(is_left),
		"upper": _build_upper_mesh(is_left),
		"cuff": _build_cuff_mesh(is_left),
		"lining": _build_lining_mesh(is_left),
	}
	_cache[key] = meshes
	return meshes


static func apply_to_slipper(
	sole_node: MeshInstance3D,
	upper_node: MeshInstance3D,
	cuff_node: MeshInstance3D,
	lining_node: MeshInstance3D,
	is_left: bool
) -> void:
	var meshes := get_meshes(is_left)
	if sole_node:
		sole_node.mesh = meshes["sole"]
		sole_node.position = Vector3.ZERO
	if upper_node:
		upper_node.mesh = meshes["upper"]
		upper_node.position = Vector3.ZERO
	if cuff_node:
		cuff_node.mesh = meshes["cuff"]
		cuff_node.position = Vector3.ZERO
	if lining_node:
		lining_node.mesh = meshes["lining"]
		lining_node.position = Vector3.ZERO


static func _foot_slice(u: float, is_left: bool) -> Dictionary:
	var uc := clampf(u, 0.0, 1.0)
	var z := lerpf(-0.082, 0.082, uc)

	var env := 1.0
	if uc < 0.24:
		var t := uc / 0.24
		env = sqrt(maxf(0.0, 1.0 - (1.0 - t) * (1.0 - t)))
	elif uc > 0.78:
		var t := (1.0 - uc) / 0.22
		env = sqrt(maxf(0.0, 1.0 - (1.0 - t) * (1.0 - t)))

	var lat_w := env * (0.0365 - 0.0075 * smoothstep(0.28, 0.84, uc))
	var arch_cut := 0.0115 * exp(-pow((uc - 0.56) / 0.16, 2.0))
	var med_w := env * (0.0345 - arch_cut - 0.0055 * smoothstep(0.45, 0.85, uc))

	var sign_f := 1.0 if is_left else -1.0
	var toe_bias := sign_f * 0.0055 * pow(maxf(0.0, 1.0 - uc / 0.36), 1.6)

	var x_min: float
	var x_max: float
	if is_left:
		x_min = -lat_w + toe_bias
		x_max = med_w + toe_bias
	else:
		x_min = -med_w + toe_bias
		x_max = lat_w + toe_bias

	return {
		"z": z,
		"x_min": x_min,
		"x_max": x_max,
		"x_center": 0.5 * (x_min + x_max),
	}


static func _build_footprint_loop(is_left: bool, steps: int = 28) -> Array[Vector2]:
	var right_side: Array[Vector2] = []
	var left_side: Array[Vector2] = []

	for i in range(1, steps):
		var t := float(i) / float(steps)
		var u := 0.5 * (1.0 - cos(t * PI))
		var sl := _foot_slice(u, is_left)
		var z := float(sl["z"])
		right_side.append(Vector2(float(sl["x_max"]), z))
		left_side.append(Vector2(float(sl["x_min"]), z))

	var tip := _foot_slice(0.0, is_left)
	var heel := _foot_slice(1.0, is_left)

	var loop: Array[Vector2] = []
	loop.append(Vector2(float(tip["x_center"]), float(tip["z"])))
	for p in right_side:
		loop.append(p)
	loop.append(Vector2(float(heel["x_center"]), float(heel["z"])))
	for i in range(left_side.size() - 1, -1, -1):
		loop.append(left_side[i])
	return loop


static func _build_sole_mesh(is_left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var loop := _build_footprint_loop(is_left, 26)
	var count := loop.size()

	var levels := [
		{ "y": 0.000, "scale": 0.88 },
		{ "y": 0.003, "scale": 1.00 },
		{ "y": 0.011, "scale": 1.03 },
		{ "y": 0.014, "scale": 1.00 },
		{ "y": 0.0125, "scale": 0.84 },
	]

	var rings: Array = []
	for lvl in levels:
		var ring: Array[Vector3] = []
		var y := float(lvl["y"])
		var sc := float(lvl["scale"])
		for p in loop:
			ring.append(Vector3(p.x * sc, y, p.y * sc))
		rings.append(ring)

	for r in range(rings.size() - 1):
		var r0: Array = rings[r]
		var r1: Array = rings[r + 1]
		for i in count:
			var j := (i + 1) % count
			var p00: Vector3 = r0[i]
			var p10: Vector3 = r0[j]
			var p11: Vector3 = r1[j]
			var p01: Vector3 = r1[i]
			var mid := (p00 + p10 + p11 + p01) * 0.25
			var hint := Vector3(mid.x, 0.0, mid.z).normalized()
			if r == 3:
				hint = Vector3(0.0, 1.0, 0.0)
			elif r == 0:
				hint += Vector3(0.0, -0.4, 0.0)
			_add_quad(st, p00, p10, p11, p01, hint)

	var bottom_center := Vector3(0.0, 0.0, 0.0)
	var top_center := Vector3(0.0, 0.0125, 0.0)
	var bot_ring: Array = rings[0]
	var top_ring: Array = rings[rings.size() - 1]
	for i in count:
		var j := (i + 1) % count
		_add_tri(st, bottom_center, bot_ring[j], bot_ring[i], Vector3.DOWN)
		_add_tri(st, top_center, top_ring[i], top_ring[j], Vector3.UP)

	st.index()
	st.generate_normals()
	return st.commit()


static func _build_lining_mesh(is_left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var u_steps := 18
	var s_steps := 12
	var grid: Array = []

	for iu in range(u_steps + 1):
		var u := lerpf(0.14, 0.96, float(iu) / float(u_steps))
		var sl := _foot_slice(u, is_left)
		var z := float(sl["z"])
		var xc := float(sl["x_center"])
		var row: Array[Vector3] = []
		for iseg in range(s_steps + 1):
			var s := lerpf(-1.0, 1.0, float(iseg) / float(s_steps))
			var edge_x := float(sl["x_min"]) if s < 0.0 else float(sl["x_max"])
			var x := lerpf(xc, edge_x, absf(s) * 0.86)
			var arch_pad := 0.0028 * (1.0 - s * s) * sin(clampf((u - 0.14) / 0.82, 0.0, 1.0) * PI)
			var heel_cup := 0.0012 * s * s * smoothstep(0.65, 0.96, u)
			var y := 0.0135 + arch_pad + heel_cup
			row.append(Vector3(x, y, z))
		grid.append(row)

	for iu in u_steps:
		for iseg in s_steps:
			_add_quad(
				st,
				grid[iu][iseg],
				grid[iu][iseg + 1],
				grid[iu + 1][iseg + 1],
				grid[iu + 1][iseg],
				Vector3.UP
			)

	st.index()
	st.generate_normals()
	return st.commit()


static func _build_upper_mesh(is_left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Domed front toe vamp (u = 0.0 .. 0.56)
	var u_steps := 20
	var s_steps := 20
	var outer_grid: Array = []
	var inner_grid: Array = []

	for iu in range(u_steps + 1):
		var t := float(iu) / float(u_steps)
		var u := 0.56 * (1.0 - cos(t * PI * 0.5))
		var sl := _foot_slice(u, is_left)
		var z := float(sl["z"])
		var x_min := float(sl["x_min"])
		var x_max := float(sl["x_max"])
		var xc := float(sl["x_center"])
		var u_norm := clampf(u / 0.56, 0.0, 1.0)
		var peak_h := 0.017 + 0.028 * pow(u_norm, 0.44)

		var out_row: Array[Vector3] = []
		var in_row: Array[Vector3] = []
		for iseg in range(s_steps + 1):
			var s := lerpf(-1.0, 1.0, float(iseg) / float(s_steps))
			var x := lerpf(x_min, x_max, (s + 1.0) * 0.5)
			var arch := pow(maxf(0.0, 1.0 - pow(absf(s), 2.25)), 0.56)
			var ridge := 0.0022 * exp(-pow((absf(s) - 0.56) / 0.12, 2.0)) * sin(u_norm * PI)
			var y := 0.012 + (peak_h - 0.012) * arch + ridge
			out_row.append(Vector3(x, y, z))

			var in_x := lerpf(xc, x, 0.90)
			var in_y := maxf(0.012, y - 0.0038)
			in_row.append(Vector3(in_x, in_y, z))

		outer_grid.append(out_row)
		inner_grid.append(in_row)

	for iu in u_steps:
		for iseg in s_steps:
			var p00: Vector3 = outer_grid[iu][iseg]
			var p10: Vector3 = outer_grid[iu][iseg + 1]
			var p11: Vector3 = outer_grid[iu + 1][iseg + 1]
			var p01: Vector3 = outer_grid[iu + 1][iseg]
			var s_mid := lerpf(-1.0, 1.0, (float(iseg) + 0.5) / float(s_steps))
			var hint := Vector3(s_mid * 0.65, 0.85, -0.35 * (1.0 - float(iu) / float(u_steps))).normalized()
			_add_quad(st, p00, p10, p11, p01, hint)

			if iu >= 8:
				var q00: Vector3 = inner_grid[iu][iseg]
				var q10: Vector3 = inner_grid[iu][iseg + 1]
				var q11: Vector3 = inner_grid[iu + 1][iseg + 1]
				var q01: Vector3 = inner_grid[iu + 1][iseg]
				_add_quad(st, q00, q10, q11, q01, -hint)

	# Cap the instep opening thickness between outer_grid[last] and inner_grid[last]
	var last_out: Array = outer_grid[u_steps]
	var last_in: Array = inner_grid[u_steps]
	for iseg in s_steps:
		_add_quad(st, last_out[iseg], last_out[iseg + 1], last_in[iseg + 1], last_in[iseg], Vector3(0.0, 0.4, 1.0))

	# 2. Low contoured heel counter wall (u = 0.54 .. 1.0)
	var heel_path: Array[Vector2] = []
	var heel_u_steps := 12
	for i in range(heel_u_steps + 1):
		var u := lerpf(0.54, 0.992, float(i) / float(heel_u_steps))
		var sl := _foot_slice(u, is_left)
		heel_path.append(Vector2(float(sl["x_min"]), float(sl["z"])))
	var back_tip := _foot_slice(1.0, is_left)
	heel_path.append(Vector2(float(back_tip["x_center"]), float(back_tip["z"])))
	for i in range(heel_u_steps, -1, -1):
		var u := lerpf(0.54, 0.992, float(i) / float(heel_u_steps))
		var sl := _foot_slice(u, is_left)
		heel_path.append(Vector2(float(sl["x_max"]), float(sl["z"])))

	var hp_count := heel_path.size()
	var wall_out_bot: Array[Vector3] = []
	var wall_out_top: Array[Vector3] = []
	var wall_in_top: Array[Vector3] = []
	var wall_in_bot: Array[Vector3] = []

	for i in hp_count:
		var pt := heel_path[i]
		var u_approx := clampf((pt.y + 0.082) / 0.164, 0.54, 1.0)
		var rim_h := lerpf(0.022, 0.027, smoothstep(0.56, 0.95, u_approx))
		var inward_dir := Vector2(-pt.x, 0.0).normalized()
		if absf(pt.x) < 0.006:
			inward_dir = Vector2(0.0, -1.0)
		var in_pt := pt + inward_dir * 0.0048
		wall_out_bot.append(Vector3(pt.x, 0.012, pt.y))
		wall_out_top.append(Vector3(pt.x * 0.96, rim_h, pt.y))
		wall_in_top.append(Vector3(in_pt.x * 0.96, rim_h, in_pt.y))
		wall_in_bot.append(Vector3(in_pt.x, 0.012, in_pt.y))

	for i in range(hp_count - 1):
		var out_mid := (wall_out_bot[i] + wall_out_bot[i + 1]) * 0.5
		var out_hint := Vector3(out_mid.x, 0.0, maxf(0.0, out_mid.z - 0.02)).normalized()
		_add_quad(st, wall_out_bot[i], wall_out_bot[i + 1], wall_out_top[i + 1], wall_out_top[i], out_hint)
		_add_quad(st, wall_out_top[i], wall_out_top[i + 1], wall_in_top[i + 1], wall_in_top[i], Vector3.UP)
		_add_quad(st, wall_in_top[i], wall_in_top[i + 1], wall_in_bot[i + 1], wall_in_bot[i], -out_hint)

	st.index()
	st.generate_normals()
	return st.commit()


static func _build_cuff_mesh(is_left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var centers: Array[Vector3] = []
	var radii: Array[float] = []

	# Instep arch from lateral (-1) over top (0) to medial (+1) at u = 0.55
	var sl_instep := _foot_slice(0.55, is_left)
	var x_min := float(sl_instep["x_min"])
	var x_max := float(sl_instep["x_max"])
	var z_instep := float(sl_instep["z"])
	var arch_steps := 18
	for i in range(arch_steps + 1):
		var s := lerpf(-1.0, 1.0, float(i) / float(arch_steps))
		var x := lerpf(x_min, x_max, (s + 1.0) * 0.5)
		var arch := pow(maxf(0.0, 1.0 - pow(absf(s), 2.25)), 0.56)
		var y := 0.022 + (0.0455 - 0.022) * arch
		var z := z_instep + 0.002 * (1.0 - s * s)
		centers.append(Vector3(x, y, z))
		radii.append(lerpf(0.0052, 0.0072, arch))

	# Medial heel rim from u = 0.58 to 0.98
	var rim_steps := 10
	for i in range(1, rim_steps + 1):
		var u := lerpf(0.56, 0.98, float(i) / float(rim_steps))
		var sl := _foot_slice(u, is_left)
		var y := lerpf(0.022, 0.027, smoothstep(0.56, 0.95, u))
		var x := float(sl["x_max"]) * 0.94
		centers.append(Vector3(x, y, float(sl["z"])))
		radii.append(0.0046)

	# Heel back center
	var heel := _foot_slice(1.0, is_left)
	centers.append(Vector3(float(heel["x_center"]), 0.0275, float(heel["z"]) * 0.97))
	radii.append(0.0048)

	# Lateral heel rim from u = 0.98 back to 0.56
	for i in range(rim_steps, 0, -1):
		var u := lerpf(0.56, 0.98, float(i) / float(rim_steps))
		var sl := _foot_slice(u, is_left)
		var y := lerpf(0.022, 0.027, smoothstep(0.56, 0.95, u))
		var x := float(sl["x_min"]) * 0.94
		centers.append(Vector3(x, y, float(sl["z"])))
		radii.append(0.0046)

	var n_c := centers.size()
	var segs := 10
	var tangents: Array[Vector3] = []
	for i in n_c:
		var prev_c := centers[(i - 1 + n_c) % n_c]
		var next_c := centers[(i + 1) % n_c]
		tangents.append((next_c - prev_c).normalized())

	# Parallel-transport frame along the closed loop so there are zero frame flips
	var normals_frame: Array[Vector3] = []
	var t0 := tangents[0]
	var n0 := (Vector3(0.0, 0.0, 1.0) - t0 * t0.z)
	if n0.length_squared() < 0.01:
		n0 = (Vector3(1.0, 0.0, 0.0) - t0 * t0.x)
	n0 = n0.normalized()
	normals_frame.append(n0)
	for i in range(1, n_c):
		var prev_t := tangents[i - 1]
		var curr_t := tangents[i]
		var rot := Quaternion(prev_t, curr_t)
		var curr_n := (rot * normals_frame[i - 1]).normalized()
		curr_n = (curr_n - curr_t * curr_n.dot(curr_t)).normalized()
		normals_frame.append(curr_n)

	# Distribute any residual closing twist evenly around the loop
	var wrap_rot := Quaternion(tangents[n_c - 1], tangents[0])
	var end_n := (wrap_rot * normals_frame[n_c - 1]).normalized()
	end_n = (end_n - tangents[0] * end_n.dot(tangents[0])).normalized()
	var twist_angle := normals_frame[0].signed_angle_to(end_n, tangents[0])

	var rings: Array = []
	for i in n_c:
		var t_vec := tangents[i]
		var corr := -twist_angle * (float(i) / float(n_c))
		var side := normals_frame[i].rotated(t_vec, corr).normalized()
		var binorm := t_vec.cross(side).normalized()

		var ring: Array[Vector3] = []
		var base_r := radii[i]
		for j in segs:
			var ang := (float(j) / float(segs)) * TAU
			var fluff := 1.0 + 0.11 * sin(float(i) * 2.3 + float(j) * 1.7)
			var r := base_r * fluff
			var offset := (side * cos(ang) + binorm * sin(ang)) * r
			ring.append(centers[i] + offset)
		rings.append(ring)

	for i in n_c:
		var ni := (i + 1) % n_c
		var c_mid := (centers[i] + centers[ni]) * 0.5
		for j in segs:
			var nj := (j + 1) % segs
			var p00: Vector3 = rings[i][j]
			var p10: Vector3 = rings[ni][j]
			var p11: Vector3 = rings[ni][nj]
			var p01: Vector3 = rings[i][nj]
			var quad_mid := (p00 + p10 + p11 + p01) * 0.25
			_add_quad(st, p00, p10, p11, p01, (quad_mid - c_mid).normalized())

	st.index()
	st.generate_normals()
	return st.commit()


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
