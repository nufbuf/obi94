extends SceneTree

# ==============================================================================
# test_hole_roundness_stage2.gd: Проверка ровности круглых 16-угольных отверстий
# (геометрия, замкнутость, вогнутая коллизия малых/тонких carved-объектов,
# повторная пробивка после масштабирования/квантования, бюджет 3000 треугольников,
# стресс-упрощение, сфера и обратная совместимость .obimap).
# ==============================================================================

const IO := preload("res://scripts/maps/custom_map_io.gd")
const ED_SEL := preload("res://scripts/maps/editor/editor_sel.gd")
const ED_XF := preload("res://scripts/maps/editor/editor_xf.gd")
const OBI := preload("res://scripts/maps/obi_container.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _topo(fcs: PackedVector3Array, scale_grid: float = 10000.0) -> Dictionary:
	var vmap := {}
	var edges := {}
	var tri_count := int(fcs.size() / 3)
	var v_cnt := 0
	for ti in range(tri_count):
		var ids: Array[int] = [0, 0, 0]
		for j in range(3):
			var p := fcs[ti * 3 + j]
			var k := Vector3i(roundi(p.x * scale_grid), roundi(p.y * scale_grid), roundi(p.z * scale_grid))
			if vmap.has(k):
				ids[j] = int(vmap[k])
			else:
				vmap[k] = v_cnt
				ids[j] = v_cnt
				v_cnt += 1
		var pairs: Array[Vector2i] = [Vector2i(ids[0], ids[1]), Vector2i(ids[1], ids[2]), Vector2i(ids[2], ids[0])]
		for pr in pairs:
			if pr.x == pr.y:
				continue
			var ek := Vector2i(mini(pr.x, pr.y), maxi(pr.x, pr.y))
			edges[ek] = int(edges.get(ek, 0)) + 1
	var open_e := 0
	var nonman_e := 0
	for cnt in edges.values():
		if int(cnt) == 1:
			open_e += 1
		elif int(cnt) > 2:
			nonman_e += 1
	return {"tris": tri_count, "open": open_e, "nonman": nonman_e}

func _ortho_axes(hole_dir: Vector3) -> Array[Vector3]:
	var d := hole_dir.normalized()
	var ref := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var u := ref.cross(d).normalized()
	var v := d.cross(u).normalized()
	return [u, v]

func _analyze_circle_hole(fcs: PackedVector3Array, center_world: Vector3, hole_dir: Vector3, radius: float) -> Dictionary:
	var axes := _ortho_axes(hole_dir)
	var ax_u: Vector3 = axes[0]
	var ax_v: Vector3 = axes[1]
	var d_norm := hole_dir.normalized()
	var wall_tris := 0
	var ang_set := {}
	var corner_ang_set := {}
	var max_r_err := 0.0
	var max_poly_err := 0.0
	var r_inner := radius * cos(PI / 16.0)
	var n_tris := int(fcs.size() / 3)
	for ti in range(n_tris):
		var a := fcs[ti * 3]
		var b := fcs[ti * 3 + 1]
		var c := fcs[ti * 3 + 2]
		var fn := (c - a).cross(b - a)
		if fn.length_squared() < 1e-12:
			continue
		var nn := fn.normalized()
		if absf(nn.dot(d_norm)) >= 0.45:
			continue
		var mid := (a + b + c) / 3.0
		if (mid - center_world).slide(d_norm).length() > radius * 1.25:
			continue
		wall_tris += 1
		var tri_pts: Array[Vector3] = [a, b, c]
		for pv in tri_pts:
			var rel := (pv - center_world).slide(d_norm)
			var rv := rel.length()
			if rv <= radius * 1.30:
				max_r_err = maxf(max_r_err, absf(rv - radius))
				var p_err := 0.0
				if rv < r_inner:
					p_err = r_inner - rv
				elif rv > radius:
					p_err = rv - radius
				max_poly_err = maxf(max_poly_err, p_err)
				var ang := atan2(rel.dot(ax_v), rel.dot(ax_u))
				if ang < 0.0:
					ang += TAU
				var ang_slot := roundi(rad_to_deg(ang) * 2.0)
				if ang_slot >= 720:
					ang_slot = 0
				ang_set[ang_slot] = ang
				if absf(rv - radius) <= 0.002:
					corner_ang_set[ang_slot] = ang
	var c_angs: Array = corner_ang_set.values()
	c_angs.sort()
	var min_dt := 360.0
	var max_dt := 0.0
	if c_angs.size() >= 2:
		for i in range(c_angs.size()):
			var a0: float = float(c_angs[i])
			var a1: float = float(c_angs[(i + 1) % c_angs.size()])
			var dt := a1 - a0
			if dt < 0.0:
				dt += TAU
			var dt_deg := rad_to_deg(dt)
			min_dt = minf(min_dt, dt_deg)
			max_dt = maxf(max_dt, dt_deg)
	else:
		min_dt = 0.0
		max_dt = 0.0
	return {
		"wall_tris": wall_tris,
		"uniq_angles": ang_set.size(),
		"corner_angles": c_angs.size(),
		"max_r_err": max_r_err,
		"max_poly_err": max_poly_err,
		"min_dt": min_dt,
		"max_dt": max_dt,
	}

func _faces_to_mesh(fcs: PackedVector3Array) -> ArrayMesh:
	var ns := PackedVector3Array()
	ns.resize(fcs.size())
	for ti in range(0, fcs.size() - 2, 3):
		var a := fcs[ti]
		var b := fcs[ti + 1]
		var c := fcs[ti + 2]
		var fn := (c - a).cross(b - a)
		var nn := fn.normalized() if fn.length_squared() > 1e-12 else Vector3.UP
		ns[ti] = nn
		ns[ti + 1] = nn
		ns[ti + 2] = nn
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = fcs
	arr[Mesh.ARRAY_NORMAL] = ns
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _run_hole(items: Array, hit_pos: Vector3, hit_normal: Vector3, radius: float, angle_deg: float, depth: float, max_tris: int = IO.OPT2_BIG_COLL_MAX_TRIS) -> PackedVector3Array:
	var cutter_mesh: ArrayMesh = ED_SEL._build_hole_cutter_mesh("circle", radius, depth)
	var cutter_basis: Basis = ED_SEL._hole_basis_from_normal(hit_normal, angle_deg)
	var cutter_xf := Transform3D(cutter_basis, hit_pos)
	var comb_snap := 0.0008
	var comb := CSGCombiner3D.new()
	comb.layers = 0
	comb.snap = comb_snap
	for item in items:
		comb.add_child(ED_SEL._make_csg_mesh_node(item[0], item[1], hit_pos, CSGShape3D.OPERATION_UNION, comb_snap))
	comb.add_child(ED_SEL._make_csg_mesh_node(cutter_mesh, cutter_xf, hit_pos, CSGShape3D.OPERATION_SUBTRACTION, comb_snap))
	get_root().add_child(comb)
	comb._update_shape()
	var raw_res: ArrayMesh = comb.bake_static_mesh()
	get_root().remove_child(comb)
	comb.free()
	if raw_res == null or raw_res.get_faces().size() < 3:
		return PackedVector3Array()
	var opt_fcs: PackedVector3Array = ED_SEL._simplify_carved_faces(raw_res.get_faces(), max_tris, IO.MIN_MAP_OBJECT_SIZE)
	if opt_fcs.size() < 3:
		return PackedVector3Array()
	var bmin := Vector3(INF, INF, INF)
	var bmax := Vector3(-INF, -INF, -INF)
	for v in opt_fcs:
		var wv := v + hit_pos
		bmin = bmin.min(wv)
		bmax = bmax.max(wv)
	var ctr := (bmin + bmax) * 0.5
	var out := PackedVector3Array()
	out.resize(opt_fcs.size())
	var w := 0
	for ti in range(0, opt_fcs.size() - 2, 3):
		var p0 := opt_fcs[ti] + hit_pos - ctr
		var p1 := opt_fcs[ti + 1] + hit_pos - ctr
		var p2 := opt_fcs[ti + 2] + hit_pos - ctr
		var lv0 := Vector3(snappedf(p0.x, 0.00001), snappedf(p0.y, 0.00001), snappedf(p0.z, 0.00001)) + ctr
		var lv1 := Vector3(snappedf(p1.x, 0.00001), snappedf(p1.y, 0.00001), snappedf(p1.z, 0.00001)) + ctr
		var lv2 := Vector3(snappedf(p2.x, 0.00001), snappedf(p2.y, 0.00001), snappedf(p2.z, 0.00001)) + ctr
		if lv0 == lv1 or lv1 == lv2 or lv2 == lv0:
			continue
		out[w] = lv0
		out[w + 1] = lv1
		out[w + 2] = lv2
		w += 3
	out.resize(w)
	return out

func _shift_faces(fcs: PackedVector3Array, delta: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(fcs.size())
	for i in range(fcs.size()):
		out[i] = fcs[i] + delta
	return out

func _verify_raycast_through_hole(fcs_world: PackedVector3Array, hole_center: Vector3, hole_dir: Vector3, wall_offset: Vector3, label: String, check_ed_concave: bool = false) -> bool:
	var bmin := fcs_world[0]
	var bmax := fcs_world[0]
	for p in fcs_world:
		bmin = bmin.min(p)
		bmax = bmax.max(p)
	var ctr := (bmin + bmax) * 0.5
	var local_fcs := _shift_faces(fcs_world, -ctr)
	var mesh := _faces_to_mesh(local_fcs)

	var xf_ed: Node3D = ED_XF.new()
	var sh_ed: Shape3D = xf_ed._opt_shape_for("carved", mesh, Vector3.ONE)
	xf_ed.free()
	if check_ed_concave:
		if not _check(sh_ed is ConcavePolygonShape3D and (sh_ed as ConcavePolygonShape3D).backface_collision, "%s: _opt_shape_for must return ConcavePolygonShape3D(backface=true)" % label):
			return false

	var io_shapes: Array = IO.opt2_shapes_from_verts(local_fcs)
	if not _check(not io_shapes.is_empty(), "%s: opt2_shapes_from_verts empty" % label):
		return false

	var sb_ed := StaticBody3D.new()
	sb_ed.position = ctr
	sb_ed.collision_layer = 1
	var cs_ed := CollisionShape3D.new()
	cs_ed.shape = sh_ed
	sb_ed.add_child(cs_ed)
	get_root().add_child(sb_ed)

	var sb_io := StaticBody3D.new()
	sb_io.position = ctr
	sb_io.collision_layer = 2
	for sd in io_shapes:
		var cs_io := CollisionShape3D.new()
		cs_io.shape = sd["shape"]
		cs_io.transform = sd["xf"]
		sb_io.add_child(cs_io)
	get_root().add_child(sb_io)

	await physics_frame
	await physics_frame

	var space := get_root().get_world_3d().direct_space_state
	var d := hole_dir.normalized()
	var span := (bmax - bmin).length() + 4.0
	var ray_from := hole_center - d * span
	var ray_to := hole_center + d * span

	var hit_ed_hole := not space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)).is_empty()
	var hit_ed_wall := not space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from + wall_offset, ray_to + wall_offset, 1)).is_empty()
	var hit_io_hole := not space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from, ray_to, 2)).is_empty()
	var hit_io_wall := not space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from + wall_offset, ray_to + wall_offset, 2)).is_empty()

	get_root().remove_child(sb_ed)
	get_root().remove_child(sb_io)
	sb_ed.free()
	sb_io.free()

	if not _check(not hit_ed_hole and hit_ed_wall, "%s: _opt_shape_for collision failed (hole_hit=%s wall_hit=%s)" % [label, str(hit_ed_hole), str(hit_ed_wall)]):
		return false
	if not _check(not hit_io_hole and hit_io_wall, "%s: opt2_shapes_from_verts collision failed (hole_hit=%s wall_hit=%s)" % [label, str(hit_io_hole), str(hit_io_wall)]):
		return false
	return true

func _assert_circle_16(fcs: PackedVector3Array, center: Vector3, hole_dir: Vector3, radius: float, label: String, allow_subdivided_sides: bool = false) -> bool:
	if not _check(fcs.size() >= 9, "%s: empty faces" % label):
		return false
	var tp := _topo(fcs, 10000.0)
	if not _check(int(tp["open"]) == 0, "%s: open=%d != 0" % [label, int(tp["open"])]):
		return false
	if not _check(int(tp["nonman"]) == 0, "%s: nonman=%d != 0" % [label, int(tp["nonman"])]):
		return false
	var st := _analyze_circle_hole(fcs, center, hole_dir, radius)
	if not _check(int(st["wall_tris"]) >= 32, "%s: wall_tris=%d < 32" % [label, int(st["wall_tris"])]):
		return false
	if allow_subdivided_sides:
		if not _check(int(st["corner_angles"]) == 16, "%s: corner_angles=%d != 16" % [label, int(st["corner_angles"])]):
			return false
		if not _check(float(st["max_poly_err"]) < 0.002, "%s: max_poly_err=%.4f >= 0.002" % [label, float(st["max_poly_err"])]):
			return false
	else:
		if not _check(int(st["uniq_angles"]) == 16, "%s: uniq_angles=%d != 16" % [label, int(st["uniq_angles"])]):
			return false
		if not _check(float(st["max_r_err"]) < 0.002, "%s: max_r_err=%.4f >= 0.002" % [label, float(st["max_r_err"])]):
			return false
	if not _check(float(st["min_dt"]) >= 22.0 and float(st["max_dt"]) <= 23.0, "%s: angle step out of [22..23]: [%.2f..%.2f]" % [label, float(st["min_dt"]), float(st["max_dt"])]):
		return false
	return true

func _test_regular_blocks() -> bool:
	var cases: Array = [
		["block", Vector3.ONE, Vector3(0, 0, 1), Vector3(0, 0, 1), 0.15, 0.0],
		["block", Vector3.ONE, Vector3(0, 0, 1), Vector3(0, 0, 1), 0.40, 17.0],
		["block", Vector3.ONE, Vector3(0, 0, 1), Vector3(0, 0, 1), 0.75, 45.0],
		["wall", Vector3.ONE, Vector3(0, 0, 0.2), Vector3(0, 0, 1), 1.20, 0.0],
		["slab", Vector3.ONE, Vector3(0, 0.2, 0), Vector3(0, 1, 0), 0.75, 17.0],
	]
	for idx in range(cases.size()):
		var c: Array = cases[idx]
		var m := IO.make_mesh(str(c[0]), c[1] as Vector3)
		var hp: Vector3 = c[2]
		var nrm: Vector3 = c[3]
		var rad: float = float(c[4])
		var ang: float = float(c[5])
		var fcs := _run_hole([[m, Transform3D.IDENTITY]], hp, nrm, rad, ang, 4.0)
		if not _assert_circle_16(fcs, hp, -nrm, rad, "regular_%d_%s_r%.2f" % [idx, str(c[0]), rad]):
			return false
	print("  [OK] regular blocks/walls/slabs: 16-gon roundness & symmetry verified")
	return true

func _test_small_and_thin_with_collision() -> bool:
	var cases: Array = [
		["small_0.2", "block", Vector3(0.1, 0.1, 0.1), Vector3(0, 0, 0.1), Vector3(0, 0, 1), 0.06, Vector3(0.08, 0, 0)],
		["small_0.4", "block", Vector3(0.2, 0.2, 0.2), Vector3(0, 0, 0.2), Vector3(0, 0, 1), 0.12, Vector3(0.16, 0, 0)],
		["thin_0.5x0.5x0.1", "block", Vector3(0.25, 0.25, 0.05), Vector3(0, 0, 0.05), Vector3(0, 0, 1), 0.15, Vector3(0.20, 0, 0)],
		["thin_2x2x0.04", "block", Vector3(1.0, 1.0, 0.02), Vector3(0, 0, 0.02), Vector3(0, 0, 1), 0.30, Vector3(0.60, 0, 0)],
	]
	for item in cases:
		var lbl: String = str(item[0])
		var m := IO.make_mesh(str(item[1]), item[2] as Vector3)
		var hp: Vector3 = item[3]
		var nrm: Vector3 = item[4]
		var rad: float = float(item[5])
		var woff: Vector3 = item[6]
		var fcs := _run_hole([[m, Transform3D.IDENTITY]], hp, nrm, rad, 0.0, 2.0)
		if not _assert_circle_16(fcs, hp, -nrm, rad, lbl):
			return false
		if not await _verify_raycast_through_hole(fcs, hp, -nrm, woff, lbl, true):
			return false
	print("  [OK] small & thin carved objects: 16-gon geometry + Concave collision + raycast pass-through")
	return true

func _test_stretched_scaled_and_quantized() -> bool:
	var rot_b := Basis.from_euler(Vector3(deg_to_rad(25.0), deg_to_rad(-35.0), deg_to_rad(15.0)))
	var m_str := IO.make_mesh("block", Vector3(25.0, 25.0, 0.2)) # 50x50x0.4
	var nrm_s := (rot_b * Vector3(0, 0, 1)).normalized()
	var hp_s := rot_b * Vector3(0, 0, 0.2)
	var f_str := _run_hole([[m_str, Transform3D(rot_b, Vector3.ZERO)]], hp_s, nrm_s, 1.0, 0.0, 5.0)
	if not _assert_circle_16(f_str, hp_s, -nrm_s, 1.0, "stretched_rot_50x50x0.4", true):
		return false

	# Повторная пробивка через IO.build_object -> масштабирование -> повторная пробивка
	var m_wall := IO.make_mesh("wall", Vector3.ONE)
	var f1 := _run_hole([[m_wall, Transform3D.IDENTITY]], Vector3(-0.8, 0, 0.2), Vector3(0, 0, 1), 0.45, 0.0, 3.0)
	if not _assert_circle_16(f1, Vector3(-0.8, 0, 0.2), Vector3(0, 0, -1), 0.45, "repunch_step1"):
		return false
	var nd1 := {"type": "carved", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "v": IO.opt2_soup_to_flat(f1)}
	var built1 := IO.build_object(nd1, true, false, false, true)
	var mi1 := built1.get_child(0) as MeshInstance3D
	var f2 := _run_hole([[mi1.mesh, Transform3D.IDENTITY]], Vector3(0.8, 0, 0.2), Vector3(0, 0, 1), 0.45, 0.0, 3.0)
	built1.free()
	if not _assert_circle_16(f2, Vector3(0.8, 0, 0.2), Vector3(0, 0, -1), 0.45, "repunch_step2_built"):
		return false

	# Масштабирование (2.5, 0.4, 1.0) и сжатие (0.2, 0.2, 0.2) -> make_carved_mesh -> новая дырка
	var vs_up := IO.opt2_flat_to_soup(IO.opt2_soup_to_flat(f1))
	for i in range(vs_up.size()):
		vs_up[i] *= Vector3(2.5, 0.4, 1.0)
	var m_up := IO.make_carved_mesh(IO.opt2_soup_to_flat(vs_up))
	var f_up := _run_hole([[m_up, Transform3D.IDENTITY]], Vector3(1.0, 0, 0.2), Vector3(0, 0, 1), 0.30, 0.0, 3.0)
	if not _assert_circle_16(f_up, Vector3(1.0, 0, 0.2), Vector3(0, 0, -1), 0.30, "scaled_up_repunch"):
		return false

	var vs_dn := IO.opt2_flat_to_soup(IO.opt2_soup_to_flat(f1))
	for i in range(vs_dn.size()):
		vs_dn[i] *= Vector3(0.2, 0.2, 0.2)
	var m_dn := IO.make_carved_mesh(IO.opt2_soup_to_flat(vs_dn))
	var f_dn := _run_hole([[m_dn, Transform3D.IDENTITY]], Vector3(0.2, 0, 0.04), Vector3(0, 0, 1), 0.08, 0.0, 2.0)
	if not _assert_circle_16(f_dn, Vector3(0.2, 0, 0.04), Vector3(0, 0, -1), 0.08, "scaled_down_repunch"):
		return false
	if not await _verify_raycast_through_hole(f_dn, Vector3(0.2, 0, 0.04), Vector3(0, 0, -1), Vector3(0.0, 0.25, 0.0), "scaled_down_coll", true):
		return false

	# Квантизация ObiContainer на 50-метровом объекте + повторная пробивка
	var m_big := IO.make_mesh("block", Vector3(25.0, 25.0, 0.2))
	var fb1 := _run_hole([[m_big, Transform3D.IDENTITY]], Vector3(0, 0, 0.2), Vector3(0, 0, 1), 0.30, 0.0, 3.0)
	var fb_deq := OBI.dequantize_soup(OBI.quantize_soup(fb1))
	var fb2 := _run_hole([[_faces_to_mesh(fb_deq), Transform3D.IDENTITY]], Vector3(3.0, 0, 0.2), Vector3(0, 0, 1), 0.30, 0.0, 3.0)
	if not _assert_circle_16(fb2, Vector3(3.0, 0, 0.2), Vector3(0, 0, -1), 0.30, "quantized_50m_repunch"):
		return false

	print("  [OK] stretched, rotated, scaled, and quantized carved objects verified")
	return true

func _test_many_holes_budget_and_stress() -> bool:
	# 1) Бюджет IO.OPT2_BIG_COLL_MAX_TRIS (3000): 1 малая r=0.15 + 35 больших r=0.80
	var m_w20 := IO.make_mesh("wall", Vector3(5.0, 5.0, 1.0)) # 20x20x0.4
	var small_c := Vector3(-8.2, -8.2, 0.2)
	var fcs := _run_hole([[m_w20, Transform3D.IDENTITY]], small_c, Vector3(0, 0, 1), 0.15, 0.0, 3.0, IO.OPT2_BIG_COLL_MAX_TRIS)
	var cur_mesh: Mesh = _faces_to_mesh(fcs)
	var big_centers: Array[Vector3] = []
	for ix in range(7):
		for iy in range(6):
			if big_centers.size() >= 35:
				break
			var cx := -7.5 + float(ix) * 2.5
			var cy := -5.5 + float(iy) * 2.3
			if Vector2(cx, cy).distance_to(Vector2(small_c.x, small_c.y)) < 1.3:
				continue
			var hp := Vector3(cx, cy, 0.2)
			big_centers.append(hp)
			fcs = _run_hole([[cur_mesh, Transform3D.IDENTITY]], hp, Vector3(0, 0, 1), 0.80, 0.0, 3.0, IO.OPT2_BIG_COLL_MAX_TRIS)
			if not _check(fcs.size() >= 9, "Budget 3000 hole %d failed" % big_centers.size()):
				return false
			cur_mesh = _faces_to_mesh(fcs)

	var tp_3000 := _topo(fcs, 10000.0)
	if not _check(int(tp_3000["tris"]) > 1500 and int(tp_3000["tris"]) <= IO.OPT2_BIG_COLL_MAX_TRIS, "Expected >1500 and <=3000 tris, got %d" % int(tp_3000["tris"])):
		return false
	if not _assert_circle_16(fcs, small_c, Vector3(0, 0, -1), 0.15, "budget3000_small_r0.15"):
		return false
	for bi in range(big_centers.size()):
		var st_b := _analyze_circle_hole(fcs, big_centers[bi], Vector3(0, 0, -1), 0.80)
		if not _check(int(st_b["uniq_angles"]) == 16, "budget3000 big hole %d lost corners: %d != 16" % [bi, int(st_b["uniq_angles"])]):
			return false
	# Проверяем, что make_carved_mesh и opt2_shapes_from_verts не режут и не заклеивают малую дырку при >1500 треугольниках
	var full_mesh := IO.make_carved_mesh(IO.opt2_soup_to_flat(fcs))
	if not _check(int(full_mesh.get_faces().size() / 3) == int(tp_3000["tris"]), "make_carved_mesh truncated >1500 tris: %d vs %d" % [int(full_mesh.get_faces().size() / 3), int(tp_3000["tris"])]):
		return false
	if not await _verify_raycast_through_hole(fcs, small_c, Vector3(0, 0, -1), Vector3(0.5, 0.0, 0.0), "budget3000_small_ray", false):
		return false

	# 2) Стресс-лимит max_tris = 1500 с 35 дырками: замкнутость сохранена, малая дырка симметрична (>= 8 углов)
	var sfcs := _run_hole([[m_w20, Transform3D.IDENTITY]], small_c, Vector3(0, 0, 1), 0.15, 0.0, 3.0, 1500)
	var smesh: Mesh = _faces_to_mesh(sfcs)
	for hp in big_centers:
		sfcs = _run_hole([[smesh, Transform3D.IDENTITY]], hp, Vector3(0, 0, 1), 0.80, 0.0, 3.0, 1500)
		if not _check(sfcs.size() >= 9, "Stress 1500 hole failed"):
			return false
		smesh = _faces_to_mesh(sfcs)
	var tp_1500 := _topo(sfcs, 10000.0)
	if not _check(int(tp_1500["tris"]) <= 1500 and int(tp_1500["open"]) == 0 and int(tp_1500["nonman"]) == 0, "Stress 1500 broken topology: %s" % str(tp_1500)):
		return false
	var st_sm := _analyze_circle_hole(sfcs, small_c, Vector3(0, 0, -1), 0.15)
	if not _check(int(st_sm["uniq_angles"]) >= 8 and float(st_sm["max_r_err"]) < 0.002, "Stress 1500 crushed small hole: %s" % str(st_sm)):
		return false

	print("  [OK] 36 holes (budget 3000 tris=%d -> all 16-gon; stress 1500 tris=%d -> small ang=%d, closed)" % [int(tp_3000["tris"]), int(tp_1500["tris"]), int(st_sm["uniq_angles"])])
	return true

func _test_sphere_holes() -> bool:
	# 5 непересекающихся дырок в сфере (3,3,3)
	var m_sph := IO.make_mesh("sphere", Vector3(3.0, 3.0, 3.0))
	var sm_ni: Mesh = m_sph
	var pts_ni: Array[Vector3] = [
		Vector3(0.0, 1.5, 2.5),
		Vector3(1.5, 0.0, 2.5),
		Vector3(0.0, -1.5, 2.5),
		Vector3(-1.5, 0.0, 2.5),
		Vector3(0.0, 0.0, 3.0),
	]
	var fcs_ni := PackedVector3Array()
	for k in range(pts_ni.size()):
		fcs_ni = _run_hole([[sm_ni, Transform3D.IDENTITY]], pts_ni[k], Vector3(0, 0, 1), 0.35, 0.0, 8.0)
		if not _check(fcs_ni.size() >= 9, "Sphere non-intersecting hole %d failed" % (k + 1)):
			return false
		var tp := _topo(fcs_ni, 10000.0)
		if not _check(int(tp["open"]) == 0 and int(tp["nonman"]) == 0, "Sphere non-intersecting hole %d bad topo: %s" % [k + 1, str(tp)]):
			return false
		sm_ni = _faces_to_mesh(fcs_ni)

	# 2 перекрывающиеся круглые дырки на стене 4x4x0.4
	var m_wall := IO.make_mesh("wall", Vector3.ONE)
	var f_ov1 := _run_hole([[m_wall, Transform3D.IDENTITY]], Vector3(-0.35, 0.0, 0.2), Vector3(0, 0, 1), 0.45, 0.0, 3.0)
	var f_ov2 := _run_hole([[_faces_to_mesh(f_ov1), Transform3D.IDENTITY]], Vector3(0.35, 0.0, 0.2), Vector3(0, 0, 1), 0.45, 0.0, 3.0)
	if not _check(f_ov2.size() >= 9, "Wall overlapping holes failed"):
		return false
	var tp_ov := _topo(f_ov2, 10000.0)
	if not _check(int(tp_ov["open"]) == 0 and int(tp_ov["nonman"]) == 0, "Wall overlapping holes bad topo: %s" % str(tp_ov)):
		return false
	if not await _verify_raycast_through_hole(f_ov2, Vector3(0.0, 0.0, 0.2), Vector3(0, 0, -1), Vector3(0.0, 1.2, 0.0), "wall_overlapping_ray", false):
		return false

	print("  [OK] sphere(3,3,3) 5 holes + wall overlapping holes closed manifold")
	return true

func _test_obimap_backward_compat() -> bool:
	var path := "res://custom_maps/27_11_2026.obimap"
	if not FileAccess.file_exists(path):
		print("  [SKIP] %s not found on disk" % path)
		return true
	var d: Dictionary = IO.opt2_read_obi(path)
	if not _check(not d.is_empty(), "Failed to read %s" % path):
		return false
	var objs: Array = d.get("objects", [])
	var carved_checked := 0
	for o_v in objs:
		if not (o_v is Dictionary):
			continue
		var o: Dictionary = o_v as Dictionary
		if str(o.get("type", "")) != "carved":
			continue
		var nd := IO.build_object(o, true, false, false, true)
		if not _check(nd != null and nd.get_child_count() > 0, "Failed to build carved from %s" % path):
			if nd != null:
				nd.free()
			return false
		var mi := nd.get_child(0) as MeshInstance3D
		var has_mesh := (mi != null and mi.mesh != null and mi.mesh.get_faces().size() >= 9)
		var has_coll := false
		for ch in nd.get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape != null:
				has_coll = true
				break
		nd.free()
		if not _check(has_mesh and has_coll, "Carved object in %s missing mesh/coll" % path):
			return false
		carved_checked += 1
	if not _check(carved_checked >= 1, "Expected carved objects in %s" % path):
		return false
	print("  [OK] obimap backward compat (%s): %d carved objects built cleanly" % [path, carved_checked])
	return true

func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(58))
	print("   HOLE ROUNDNESS & COLLISION STAGE 2 VERIFICATION")
	print("=".repeat(58))

	if not _test_regular_blocks(): return
	if not await _test_small_and_thin_with_collision(): return
	if not await _test_stretched_scaled_and_quantized(): return
	if not await _test_many_holes_budget_and_stress(): return
	if not await _test_sphere_holes(): return
	if not _test_obimap_backward_compat(): return

	print("=".repeat(58))
	print("✅ ALL HOLE ROUNDNESS STAGE 2 TESTS PASSED!")
	print("=".repeat(58) + "\n")
	quit(0)
