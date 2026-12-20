extends SceneTree

# ==============================================================================
# test_bounds_zone_math.gd — Этап 2 (PLAN-duel-zone-and-menu)
# Проверяет:
#   1. Формат bounds и обратную совместимость со старыми картами / duel_zone_box
#   2. Точную 3D-математику для box, sphere (эллипсоид) и cylinder (овальный с крышей/дном)
#   3. Работу глобальной активной зоны (set_active_arena_bounds_dict / AABB)
#   4. Построение визуала, физики (Футбол vs Дуэль) и каркаса редактора в map.gd
# Запуск: godot --headless --path . -s res://tests/test_bounds_zone_math.gd
# ==============================================================================

const IO = preload("res://scripts/maps/custom_map_io.gd")
const MapScript = preload("res://maps/test_arena/map.gd")

var _failed: int = 0


func _init() -> void:
	print("==================================================")
	print("  TESTING 3D BOUNDS FORMAT, MATH & PLASMA BUILD")
	print("==================================================")
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("✓ " + msg)
	else:
		printerr("❌ " + msg)
		_failed += 1


func _near(a: float, b: float, eps: float = 0.002) -> bool:
	return absf(a - b) <= eps


func _run() -> void:
	_test_bounds_format_and_compat()
	_test_box_math()
	_test_sphere_ellipsoid_math()
	_test_cylinder_math()
	_test_disabled_and_active_bounds()
	await _test_map_rebuild_bounds()

	print("--------------------------------------------------")
	if _failed == 0:
		print("ALL BOUNDS ZONE TESTS PASSED")
		quit(0)
	else:
		printerr("FAILED CHECKS: %d" % _failed)
		quit(1)


func _test_bounds_format_and_compat() -> void:
	var def := IO.get_default_bounds()
	_check(bool(def["enabled"]) == true, "default bounds enabled == true")
	_check(str(def["shape"]) == IO.BOUNDS_SHAPE_BOX, "default shape == box")
	_check(bool(def["ceiling"]) == true, "default ceiling == true")
	_check(str(def["duel_zone_mode"]) == IO.DUEL_ZONE_MODE_WALL, "default duel_zone_mode == wall")
	_check(_near(float(def["shrink_r0"]), IO.DUEL_SHRINK_R0_DEFAULT), "default shrink_r0 == 80.0")
	_check(_near(float(def["shrink_r_min"]), 0.0), "default shrink_r_min == 0.0")
	_check(def["pos"] == [0.0, 125.0, 0.0], "default pos centered vertically at sy * 0.5")

	var from_empty := IO.get_bounds({})
	_check(str(from_empty["shape"]) == "box" and from_empty["size"] == [1000.0, 250.0, 1000.0], "empty map data falls back to default bounds")

	var legacy_map := {
		"map_type": IO.MAP_TYPE_FOOTBALL,
		"world_mode": IO.WORLD_MODE_OPEN,
		"bounds": {
			"enabled": true,
			"size": [600.0, 180.0, 400.0],
			"ceiling": false,
			"fade_dist": 35.0
		},
		"objects": []
	}
	var legacy_b := IO.get_bounds(legacy_map)
	_check(str(legacy_b["shape"]) == "box", "legacy bounds shape defaults to box")
	_check(legacy_b["pos"] == [0.0, 90.0, 0.0], "legacy bounds pos defaults to [0, sy*0.5, 0]")
	_check(legacy_b["rot"] == [0.0, 0.0, 0.0], "legacy bounds rot defaults to [0,0,0]")
	_check(bool(legacy_b["ceiling"]) == false, "legacy bounds preserves ceiling == false")
	_check(_near(float(legacy_b["fade_dist"]), 35.0), "legacy bounds preserves fade_dist")

	var old_duel_map := {
		"map_type": IO.MAP_TYPE_DUEL,
		"world_mode": IO.WORLD_MODE_OPEN,
		"bounds": {"enabled": true, "size": [500.0, 200.0, 500.0]},
		"objects": [{"t": "duel_zone_box", "pos": [0.0, 20.0, 0.0], "s": [40.0, 40.0, 40.0]}]
	}
	_check(IO.get_duel_zone_mode(old_duel_map) == IO.DUEL_ZONE_MODE_SHRINK, "legacy duel map with duel_zone_box auto-selects shrink")

	var legacy_type_duel := {
		"map_type": IO.MAP_TYPE_DUEL,
		"world_mode": IO.WORLD_MODE_OPEN,
		"bounds": {"enabled": true, "size": [500.0, 200.0, 500.0]},
		"objects": [{"type": "duel_zone_box", "pos": [12.0, 25.0, -8.0], "duel_zone_r0": 140.0, "duel_zone_r_min": 25.0}]
	}
	var leg_b := IO.get_bounds(legacy_type_duel)
	_check(str(leg_b["duel_zone_mode"]) == IO.DUEL_ZONE_MODE_SHRINK, "legacy duel map with type=duel_zone_box auto-selects shrink")
	_check(leg_b["pos"] == [12.0, 25.0, -8.0], "legacy duel_zone_box pos migrates into bounds.pos")
	_check(_near(float(leg_b["shrink_r0"]), 140.0), "legacy duel_zone_r0 migrates into shrink_r0")
	_check(_near(float(leg_b["shrink_r_min"]), 25.0), "legacy duel_zone_r_min migrates into shrink_r_min")

	var explicit_wall_duel := old_duel_map.duplicate(true)
	explicit_wall_duel["bounds"]["duel_zone_mode"] = IO.DUEL_ZONE_MODE_WALL
	_check(IO.get_duel_zone_mode(explicit_wall_duel) == IO.DUEL_ZONE_MODE_WALL, "explicit duel_zone_mode=wall overrides duel_zone_box auto-shrink")

	var cyl_norm := IO.normalize_bounds({
		"shape": "cylinder",
		"rot": [22.0, 48.0, -17.0],
		"ceiling": false,
		"size": [2.0, 4.0, 9999.0]
	})
	_check(cyl_norm["rot"] == [0.0, 48.0, 0.0], "cylinder zeroes X and Z tilt, preserves Y yaw")
	_check(bool(cyl_norm["ceiling"]) == true, "cylinder forces ceiling == true")
	_check(cyl_norm["size"] == [10.0, 8.0, 4000.0], "bounds size clamps to BOUNDS_MIN_SIZE..BOUNDS_MAX_SIZE")

	var sph_norm := IO.normalize_bounds({"shape": "sphere", "ceiling": false})
	_check(bool(sph_norm["ceiling"]) == true, "sphere forces ceiling == true")

	var tilted_box := IO.normalize_bounds({"shape": "box", "rot": [15.0, 0.0, 0.0], "ceiling": false})
	_check(bool(tilted_box["ceiling"]) == true, "tilted box forces ceiling == true")

	var bad_shape := IO.normalize_bounds({"shape": "pyramid_unknown"})
	_check(str(bad_shape["shape"]) == "box", "unknown shape falls back to box")


func _test_box_math() -> void:
	var box_b := {
		"enabled": true,
		"shape": "box",
		"pos": [10.0, 20.0, -5.0],
		"size": [40.0, 20.0, 30.0],
		"rot": [0.0, 45.0, 0.0],
		"ceiling": true
	}
	var xf := IO.make_bounds_transform(Vector3(10.0, 20.0, -5.0), Vector3(0.0, 45.0, 0.0), "box")

	_check(IO.is_point_inside_bounds(Vector3(10.0, 20.0, -5.0), 0.0, box_b), "box center is inside")
	_check(_near(IO.get_point_outside_bounds_depth(Vector3(10.0, 20.0, -5.0), box_b), 0.0), "box center depth == 0")

	var inside_local := xf * Vector3(19.0, 9.0, -14.0)
	_check(IO.is_point_inside_bounds(inside_local, 0.0, box_b), "rotated box inner point is inside")
	_check(not IO.is_point_inside_bounds(inside_local, 2.0, box_b), "rotated box inner point 1m from wall is outside for margin=2")

	# Вылет по одной оси (+X локально на 5м)
	var out_face := xf * Vector3(25.0, 0.0, 0.0)
	_check(not IO.is_point_inside_bounds(out_face, 0.0, box_b), "box outside face is outside")
	_check(_near(IO.get_point_outside_bounds_depth(out_face, box_b), 5.0), "box outside face depth == 5.0")
	var clamped_face := IO.clamp_point_inside_bounds(out_face, 0.0, box_b)
	_check(clamped_face.distance_to(xf * Vector3(20.0, 0.0, 0.0)) < 0.002, "box clamp on face matches exact surface")

	# Вылет за угол (+3 по X, +4 по Y, +12 по Z => глубина sqrt(9+16+144)=13)
	var out_corner := xf * Vector3(23.0, 14.0, 27.0)
	_check(_near(IO.get_point_outside_bounds_depth(out_corner, box_b), 13.0), "box outside corner depth == 13.0")
	var clamped_m2 := IO.clamp_point_inside_bounds(out_corner, 2.0, box_b)
	_check(clamped_m2.distance_to(xf * Vector3(18.0, 8.0, 13.0)) < 0.002, "box clamp with margin=2 reaches inner corner")

	# Legacy box без потолка
	var open_top := {"enabled": true, "shape": "box", "pos": [0.0, 50.0, 0.0], "size": [100.0, 100.0, 100.0], "rot": [0.0, 0.0, 0.0], "ceiling": false}
	_check(IO.is_point_inside_bounds(Vector3(0.0, 2500.0, 0.0), 0.0, open_top), "legacy open-top box allows high Y")
	_check(_near(IO.get_point_outside_bounds_depth(Vector3(0.0, -5.0, 0.0), open_top), 5.0), "legacy open-top box enforces floor")


func _test_sphere_ellipsoid_math() -> void:
	var sph_b := {
		"enabled": true,
		"shape": "sphere",
		"pos": [20.0, 40.0, -10.0],
		"size": [80.0, 30.0, 50.0],
		"rot": [12.0, 35.0, -8.0]
	}
	var xf := IO.make_bounds_transform(Vector3(20.0, 40.0, -10.0), Vector3(12.0, 35.0, -8.0), "sphere")
	var inv_xf := xf.affine_inverse()
	var semi := Vector3(40.0, 15.0, 25.0)

	_check(IO.is_point_inside_bounds(Vector3(20.0, 40.0, -10.0), 0.0, sph_b), "ellipsoid center is inside")
	var inner_p := xf * Vector3(25.0, 5.0, -8.0)
	_check(IO.is_point_inside_bounds(inner_p, 0.0, sph_b), "ellipsoid inner point is inside")
	_check(_near(IO.get_point_outside_bounds_depth(inner_p, sph_b), 0.0), "ellipsoid inner point depth == 0")
	_check(IO.clamp_point_inside_bounds(inner_p, 0.0, sph_b).distance_to(inner_p) < 0.001, "ellipsoid clamp keeps inner point unchanged")

	# Внешние точки: по осям и диагональная
	var test_locals: Array[Vector3] = [
		Vector3(52.0, 0.0, 0.0),
		Vector3(0.0, -24.0, 0.0),
		Vector3(35.0, 22.0, -30.0),
		Vector3(-48.0, 18.0, 26.0)
	]
	for lp in test_locals:
		var wp := xf * lp
		_check(not IO.is_point_inside_bounds(wp, 0.0, sph_b), "ellipsoid outer point is outside: %s" % str(lp))
		var depth := IO.get_point_outside_bounds_depth(wp, sph_b)
		var clamped := IO.clamp_point_inside_bounds(wp, 0.0, sph_b)
		var lc := inv_xf * clamped
		var q: float = (lc.x / semi.x) * (lc.x / semi.x) + (lc.y / semi.y) * (lc.y / semi.y) + (lc.z / semi.z) * (lc.z / semi.z)
		_check(_near(q, 1.0, 0.001), "ellipsoid clamped point lies on surface (q=%.6f)" % q)
		_check(_near(wp.distance_to(clamped), depth, 0.002), "ellipsoid depth equals distance to clamped surface")
		# Проверка ортогональности (lp - lc) поверхности эллипсоида (совпадение с нормалью)
		var n_surf := Vector3(lc.x / (semi.x * semi.x), lc.y / (semi.y * semi.y), lc.z / (semi.z * semi.z)).normalized()
		var diff_dir := (lp - lc).normalized()
		_check(diff_dir.dot(n_surf) > 0.999, "ellipsoid closest point vector aligns with analytic surface normal")

	# Проверка с margin=2.0
	var out_diag := xf * Vector3(38.0, 14.0, 20.0)
	var cl_m := IO.clamp_point_inside_bounds(out_diag, 2.0, sph_b)
	_check(IO.is_point_inside_bounds(cl_m, 2.0, sph_b), "ellipsoid clamped point with margin=2 is inside margin")
	_check(IO.is_point_inside_bounds(cl_m, 0.0, sph_b), "ellipsoid clamped point with margin=2 is strictly inside outer shell")


func _test_cylinder_math() -> void:
	var cyl_b := {
		"enabled": true,
		"shape": "cylinder",
		"pos": [-15.0, 25.0, 10.0],
		"size": [100.0, 40.0, 60.0],
		"rot": [20.0, 30.0, -10.0]
	}
	var xf := IO.make_bounds_transform(Vector3(-15.0, 25.0, 10.0), Vector3(0.0, 30.0, 0.0), "cylinder")
	var inv_xf := xf.affine_inverse()

	_check(IO.is_point_inside_bounds(xf * Vector3(30.0, 19.0, 15.0), 0.0, cyl_b), "oval cylinder inner point is inside")
	_check(not IO.is_point_inside_bounds(xf * Vector3(45.0, 0.0, 20.0), 0.0, cyl_b), "oval cylinder outside corner-ellipse is outside")

	# Крыша и дно
	var over_top := xf * Vector3(10.0, 27.0, 5.0)
	_check(_near(IO.get_point_outside_bounds_depth(over_top, cyl_b), 7.0), "cylinder over top roof depth == 7.0")
	_check(IO.clamp_point_inside_bounds(over_top, 0.0, cyl_b).distance_to(xf * Vector3(10.0, 20.0, 5.0)) < 0.002, "cylinder over top clamps onto roof")

	var under_bot := xf * Vector3(-5.0, -24.5, 2.0)
	_check(_near(IO.get_point_outside_bounds_depth(under_bot, cyl_b), 4.5), "cylinder under bottom floor depth == 4.5")

	# Боковой вылет + вылет за верхний ободок
	var side_out := xf * Vector3(55.0, 5.0, 0.0)
	_check(_near(IO.get_point_outside_bounds_depth(side_out, cyl_b), 5.0), "cylinder major-axis side depth == 5.0")

	var rim_out := xf * Vector3(53.0, 24.0, 0.0) # dx=3, dy=4 => depth=5
	_check(_near(IO.get_point_outside_bounds_depth(rim_out, cyl_b), 5.0), "cylinder rim diagonal out depth == 5.0")

	var diag_oval := xf * Vector3(42.0, -26.0, 28.0)
	var depth_d := IO.get_point_outside_bounds_depth(diag_oval, cyl_b)
	var cl_d := IO.clamp_point_inside_bounds(diag_oval, 0.0, cyl_b)
	var lcl_d := inv_xf * cl_d
	_check(_near(lcl_d.y, -20.0, 0.001), "cylinder bottom-rim clamp has y == -hy")
	var q_ell: float = (lcl_d.x / 50.0) * (lcl_d.x / 50.0) + (lcl_d.z / 30.0) * (lcl_d.z / 30.0)
	_check(_near(q_ell, 1.0, 0.001), "cylinder bottom-rim clamp lies on ellipse edge")
	_check(_near(diag_oval.distance_to(cl_d), depth_d, 0.002), "cylinder diagonal depth equals distance to clamped point")

	# Проверка margin=3.0
	var rim_m := IO.clamp_point_inside_bounds(diag_oval, 3.0, cyl_b)
	_check(IO.is_point_inside_bounds(rim_m, 3.0, cyl_b), "cylinder clamped point with margin=3 is inside margin")


func _test_disabled_and_active_bounds() -> void:
	var off_b := {"enabled": false, "shape": "sphere", "pos": [0.0, 0.0, 0.0], "size": [20.0, 20.0, 20.0]}
	var far_p := Vector3(5000.0, 5000.0, 5000.0)
	_check(IO.is_point_inside_bounds(far_p, 0.0, off_b), "disabled bounds always treats points as inside")
	_check(_near(IO.get_point_outside_bounds_depth(far_p, off_b), 0.0), "disabled bounds depth == 0")
	_check(IO.clamp_point_inside_bounds(far_p, 0.0, off_b) == far_p, "disabled bounds clamp returns input point")

	IO.set_active_arena_bounds_dict({
		"enabled": true,
		"shape": "cylinder",
		"pos": [10.0, 30.0, -20.0],
		"size": [100.0, 40.0, 60.0],
		"rot": [0.0, 0.0, 0.0]
	})
	_check(IO.active_bounds_shape == IO.BOUNDS_SHAPE_CYLINDER, "active_bounds_shape updated to cylinder")
	_check(IO.active_arena_min.distance_to(Vector3(-40.0, 10.0, -50.0)) < 0.01, "active_arena_min reflects cylinder pos and size")
	_check(IO.active_arena_max.distance_to(Vector3(60.0, 50.0, 10.0)) < 0.01, "active_arena_max reflects cylinder pos and size")
	_check(_near(IO.get_point_outside_bounds_depth(Vector3(10.0, 56.0, -20.0)), 6.0), "default-arg depth queries global active bounds")


func _test_map_rebuild_bounds() -> void:
	var arena := Node3D.new()
	arena.set_script(MapScript)
	arena.set_process(false)
	arena.world_mode = IO.WORLD_MODE_OPEN
	arena.preview_only = true
	arena.duel_mode = true
	root.add_child(arena)
	arena.preview_only = false

	for shape in ["box", "sphere", "cylinder"]:
		var data := {
			"world_mode": IO.WORLD_MODE_OPEN,
			"map_type": IO.MAP_TYPE_FOOTBALL,
			"bounds": {
				"enabled": true,
				"shape": shape,
				"pos": [5.0, 60.0, -5.0],
				"size": [120.0, 80.0, 90.0],
				"rot": [0.0, 25.0, 0.0],
				"ceiling": true,
				"fade_dist": 25.0
			}
		}

		# 1. Футбол: плазма + StaticBody3D в группе plasma_wall
		arena.duel_mode = false
		arena.editor_mode = false
		arena.demo_mode = false
		arena.apply_custom_world_config(data)
		arena.rebuild_open_bounds()
		await physics_frame
		await process_frame

		var ob: Node3D = arena.get_node_or_null("OpenBounds")
		_check(ob != null, "[%s football] OpenBounds node created" % shape)
		if ob:
			_check(ob.transform.origin.distance_to(Vector3(5.0, 60.0, -5.0)) < 0.01, "[%s football] OpenBounds centered at bounds.pos" % shape)
			var body := ob.get_node_or_null("PlasmaWallBody") as StaticBody3D
			_check(body != null, "[%s football] PlasmaWallBody created" % shape)
			if body:
				_check(body.is_in_group("plasma_wall"), "[%s football] PlasmaWallBody in plasma_wall group" % shape)
				_check(body.collision_layer == 1, "[%s football] PlasmaWallBody collision_layer == 1" % shape)
				_check(body.get_child_count() > 0, "[%s football] PlasmaWallBody has CollisionShape3D children (%d)" % [shape, body.get_child_count()])
				var dss := arena.get_world_3d().direct_space_state
				var q_sh := SphereShape3D.new()
				q_sh.radius = 0.2
				var qp := PhysicsShapeQueryParameters3D.new()
				qp.shape = q_sh
				qp.collision_mask = 1
				var inner_pts: Array[Vector3] = [
					Vector3.ZERO,
					Vector3(58.5, 0.0, 0.0),
					Vector3(0.0, 38.5, 0.0),
					Vector3(0.0, -38.5, 0.0),
					Vector3(41.0, 0.0, 30.5)
				]
				if shape == "sphere":
					inner_pts = [Vector3.ZERO, Vector3(58.5, 0.0, 0.0), Vector3(0.0, 38.5, 0.0), Vector3(0.0, -38.5, 0.0), Vector3(33.0, 22.0, 24.5)]
				for ip in inner_pts:
					qp.transform = Transform3D(Basis.IDENTITY, ob.transform * ip)
					_check(dss.intersect_shape(qp, 1).is_empty(), "[%s football] hollow inside at %s" % [shape, str(ip)])
				var outer_pts: Array[Vector3] = [
					Vector3(60.8, 0.0, 0.0),
					Vector3(0.0, 40.8, 0.0),
					Vector3(0.0, -40.8, 0.0),
					Vector3(-60.8, 0.0, 0.0)
				]
				for op in outer_pts:
					qp.transform = Transform3D(Basis.IDENTITY, ob.transform * op)
					var hits := dss.intersect_shape(qp, 8)
					var hit_body: bool = false
					for h in hits:
						if h["collider"] == body:
							hit_body = true
							break
					_check(hit_body, "[%s football] solid wall at %s" % [shape, str(op)])
			var mesh_count: int = 0
			for ch in ob.get_children():
				if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
					mesh_count += 1
			_check(mesh_count > 0, "[%s football] plasma visual meshes created (%d)" % [shape, mesh_count])

		# 2. Дуэль: плазма есть, физической коллизии нет
		arena.duel_mode = true
		arena.editor_mode = false
		arena.rebuild_open_bounds()
		await process_frame

		var ob_duel: Node3D = arena.get_node_or_null("OpenBounds")
		_check(ob_duel != null, "[%s duel] OpenBounds node created" % shape)
		if ob_duel:
			_check(ob_duel.get_node_or_null("PlasmaWallBody") == null, "[%s duel] no PlasmaWallBody in duel mode" % shape)
			var duel_meshes: int = 0
			for ch in ob_duel.get_children():
				if ch is MeshInstance3D:
					duel_meshes += 1
			_check(duel_meshes > 0, "[%s duel] plasma visual meshes still created in duel" % shape)
		_check(get_nodes_in_group("plasma_wall").is_empty(), "[%s duel] plasma_wall group is empty" % shape)

		# 3. Редактор: каркас Wireframe, без физики
		arena.duel_mode = false
		arena.editor_mode = true
		arena.rebuild_open_bounds()
		await process_frame

		var ob_ed: Node3D = arena.get_node_or_null("OpenBounds")
		_check(ob_ed != null, "[%s editor] OpenBounds node created" % shape)
		if ob_ed:
			var wf := ob_ed.get_node_or_null("Wireframe") as MeshInstance3D
			_check(wf != null and wf.mesh != null, "[%s editor] Wireframe mesh built" % shape)
			_check(ob_ed.get_node_or_null("ShellPreview") != null, "[%s editor] ShellPreview built" % shape)
			_check(ob_ed.get_node_or_null("PlasmaWallBody") == null, "[%s editor] no PlasmaWallBody in editor" % shape)

	# 4. Дуэль с сужающимся шаром: в игре стена-зона НЕ строится, в редакторе строится превью шара
	arena.duel_mode = true
	arena.editor_mode = false
	arena.bounds_enabled = true
	arena.bounds_duel_zone_mode = IO.DUEL_ZONE_MODE_SHRINK
	arena.bounds_shrink_r0 = 120.0
	arena.bounds_shrink_r_min = 20.0
	arena.rebuild_open_bounds()
	await process_frame
	_check(arena.get_node_or_null("OpenBounds") == null, "[duel shrink game] no OpenBounds wall created")

	arena.editor_mode = true
	arena.rebuild_open_bounds()
	await process_frame
	var ob_shr := arena.get_node_or_null("OpenBounds")
	_check(ob_shr != null, "[duel shrink editor] OpenBounds preview node created")
	if ob_shr:
		_check(ob_shr.get_node_or_null("Wireframe") != null, "[duel shrink editor] Wireframe created")
		_check(ob_shr.get_node_or_null("ShellPreview") != null, "[duel shrink editor] ShellPreview created")
		_check(ob_shr.get_node_or_null("ShrinkMinWire") != null, "[duel shrink editor] ShrinkMinWire created")
		_check(ob_shr.get_node_or_null("ShrinkMinShell") != null, "[duel shrink editor] ShrinkMinShell created")
		_check(ob_shr.has_meta("wire_segments"), "[duel shrink editor] wire_segments populated")

	# 5. Отключённая зона убирает OpenBounds
	arena.editor_mode = false
	arena.duel_mode = false
	arena.bounds_duel_zone_mode = IO.DUEL_ZONE_MODE_WALL
	arena.bounds_enabled = false
	arena.rebuild_open_bounds()
	await process_frame
	_check(arena.get_node_or_null("OpenBounds") == null, "disabled bounds removes OpenBounds node")

	arena.free()
	await process_frame
	await process_frame
