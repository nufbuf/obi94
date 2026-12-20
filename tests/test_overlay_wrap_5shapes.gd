extends SceneTree

# Тест наложения картинок (оверлея) на 5 базовых фигур:
# куб (угол из 3 граней), колонна, шар, конус, тонкая стена.

const PP_SCRIPT = preload("res://scripts/maps/pixel_painter.gd")

func _init() -> void:
	print("--- Running test_overlay_wrap_5shapes.gd ---")
	var pp = PP_SCRIPT.new()
	var ok := true
	ok = _test_cube_corner(pp) and ok
	ok = _test_column_sides(pp) and ok
	ok = _test_sphere_wrap(pp) and ok
	ok = _test_cone_wrap(pp) and ok
	ok = _test_thin_wall_self_meet(pp) and ok
	pp.free()
	if not ok:
		printerr("--- SOME OVERLAY TESTS FAILED ---")
		quit(1)
		return
	print("--- ALL 5-SHAPE OVERLAY TESTS PASSED ---")
	quit(0)

func _make_td(pp, mesh: Mesh) -> Dictionary:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var topo: Dictionary = PP_SCRIPT._build_mesh_unfold_topology(mesh)
	return {
		"mesh_instance": mi,
		"unfold_topo": topo
	}

func _check_no_stretched_tris(td: Dictionary, uf: Dictionary, label: String, max_ratio: float = 2.5) -> bool:
	var topo: Dictionary = td["unfold_topo"]
	var tc: int = topo.get("tc", 0)
	var uf_q: PackedVector2Array = uf.get("q", PackedVector2Array())
	var uf_vis: PackedByteArray = uf.get("vis", PackedByteArray())
	var stretched := 0
	for t in range(tc):
		if t >= uf_vis.size() or uf_vis[t] == 0:
			continue
		var p0: Vector3 = PP_SCRIPT._get_topo_vert(topo, t, 0)
		var p1: Vector3 = PP_SCRIPT._get_topo_vert(topo, t, 1)
		var p2: Vector3 = PP_SCRIPT._get_topo_vert(topo, t, 2)
		var q0: Vector2 = uf_q[t * 3]
		var q1: Vector2 = uf_q[t * 3 + 1]
		var q2: Vector2 = uf_q[t * 3 + 2]
		var e3_max := maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0)))
		var e2_max := maxf(q0.distance_to(q1), maxf(q1.distance_to(q2), q2.distance_to(q0)))
		if e2_max > e3_max * max_ratio + 0.15:
			stretched += 1
	if stretched > 0:
		printerr("  [FAIL] %s: %d треугольников со скачком/растяжением UV" % [label, stretched])
		return false
	return true

func _test_cube_corner(pp) -> bool:
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 2.0, 2.0)
	var td := _make_td(pp, bm)
	var pos := Vector3(0.85, 0.85, 1.0)
	var uf: Dictionary = pp._uf_compute_for_target(td, pos, Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), 2.5, false)
	var uf_vis: PackedByteArray = uf.get("vis", PackedByteArray())
	var vis_cnt := 0
	for v in uf_vis:
		if v != 0:
			vis_cnt += 1
	(td["mesh_instance"] as MeshInstance3D).free()
	if vis_cnt < 6:
		printerr("  [FAIL] Куб (угол): покрыто только %d треугольников (ожидалось >= 6 на 3 гранях)" % vis_cnt)
		return false
	if not _check_no_stretched_tris(td, uf, "Куб (угол)"):
		return false
	print("  [OK] Куб (угол из 3 граней): покрыто %d треугольников" % vis_cnt)
	return true

func _test_column_sides(pp) -> bool:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.8
	cm.bottom_radius = 0.8
	cm.height = 10.0
	cm.radial_segments = 16
	cm.rings = 1
	var td := _make_td(pp, cm)
	# Картинка 1.5x1.5 по центру боковой стороны длинной колонны (max_radius ~ 2.2)
	var pos := Vector3(0.0, 0.0, 0.8)
	var uf: Dictionary = pp._uf_compute_for_target(td, pos, Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), 2.2, false)
	var uf_vis: PackedByteArray = uf.get("vis", PackedByteArray())
	var topo: Dictionary = td["unfold_topo"]
	var tc: int = topo["tc"]
	var side_vis := 0
	for t in range(tc):
		if uf_vis[t] != 0:
			var n: Vector3 = topo["tri_normals"][t]
			if absf(n.y) < 0.5:
				side_vis += 1
	(td["mesh_instance"] as MeshInstance3D).free()
	if side_vis < 8:
		printerr("  [FAIL] Колонна: покрыто только %d боковых треугольников (обрезка по бокам!)" % side_vis)
		return false
	if not _check_no_stretched_tris(td, uf, "Колонна"):
		return false
	print("  [OK] Колонна: покрыто %d боковых треугольников" % side_vis)
	return true

func _test_sphere_wrap(pp) -> bool:
	var sm := SphereMesh.new()
	sm.radius = 1.5
	sm.height = 3.0
	sm.radial_segments = 16
	sm.rings = 8
	var td := _make_td(pp, sm)
	var pos := Vector3(0.0, 0.0, 1.5)
	var uf: Dictionary = pp._uf_compute_for_target(td, pos, Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), 3.5, false)
	var uf_vis: PackedByteArray = uf.get("vis", PackedByteArray())
	var vis_cnt := 0
	for v in uf_vis:
		if v != 0:
			vis_cnt += 1
	(td["mesh_instance"] as MeshInstance3D).free()
	if vis_cnt < 80:
		printerr("  [FAIL] Шар: покрыто только %d треугольников" % vis_cnt)
		return false
	if not _check_no_stretched_tris(td, uf, "Шар"):
		return false
	print("  [OK] Шар: покрыто %d треугольников без разрывов" % vis_cnt)
	return true

func _test_cone_wrap(pp) -> bool:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 1.5
	cm.height = 2.0
	cm.radial_segments = 16
	cm.rings = 1
	var td := _make_td(pp, cm)
	var pos := Vector3(0.0, 0.0, 0.75)
	var dir := Vector3(0.0, -0.6, -0.8).normalized()
	var up := Vector3(0.0, 0.8, -0.6).normalized()
	var uf: Dictionary = pp._uf_compute_for_target(td, pos, dir, Vector3(1, 0, 0), up, 3.0, false)
	var uf_vis: PackedByteArray = uf.get("vis", PackedByteArray())
	var vis_cnt := 0
	for v in uf_vis:
		if v != 0:
			vis_cnt += 1
	(td["mesh_instance"] as MeshInstance3D).free()
	if vis_cnt < 12:
		printerr("  [FAIL] Конус: покрыто только %d треугольников" % vis_cnt)
		return false
	if not _check_no_stretched_tris(td, uf, "Конус"):
		return false
	print("  [OK] Конус: покрыто %d треугольников без разрывов" % vis_cnt)
	return true

func _test_thin_wall_self_meet(pp) -> bool:
	var bm := BoxMesh.new()
	bm.size = Vector3(4.0, 3.0, 0.3)
	var td := _make_td(pp, bm)
	var pos := Vector3(0.0, 0.0, 0.15)
	# Большой радиус: картинка оборачивается вокруг тонкой стены и встречается с обратной стороны
	var uf: Dictionary = pp._uf_compute_for_target(td, pos, Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), 6.0, false)
	var uf_vis: PackedByteArray = uf.get("vis", PackedByteArray())
	var topo: Dictionary = td["unfold_topo"]
	var tc: int = topo["tc"]
	var vis_cnt := 0
	for v in uf_vis:
		if v != 0:
			vis_cnt += 1
	(td["mesh_instance"] as MeshInstance3D).free()
	if vis_cnt < tc:
		printerr("  [FAIL] Стена: покрыто %d из %d треугольников" % [vis_cnt, tc])
		return false
	if not _check_no_stretched_tris(td, uf, "Стена (встреча самой с собой)"):
		return false
	print("  [OK] Стена (встреча самой с собой): покрыты все %d треугольников без разрывов" % vis_cnt)
	return true
