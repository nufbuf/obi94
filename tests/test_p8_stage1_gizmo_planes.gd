extends SceneTree

# ==============================================================================
# test_p8_stage1_gizmo_planes.gd: Тест Этапа 1 П8 (квадратики гизмо по
# плоскостям YZ/XZ/XY, подсветка, приоритет стрелок, Local/World + Snap,
# защита от скользящих углов/лучей за спину, скольжение вдоль границ _node_ok)
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")

class TestMapEditor:
	extends "res://scripts/maps/map_editor.gd"
	func _ready() -> void:
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _make_block(ed: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 2.0, 2.0)
	mi.mesh = bm
	body.add_child(mi)
	body.position = pos
	body.rotation_degrees = rot_deg
	ed.add_child(body)
	var idx: int = ed._nodes.size()
	ed._nodes.append(body)
	ed._node_idx[body] = idx
	(ed._data["objects"] as Array).append({
		"type": "block",
		"pos": [pos.x, pos.y, pos.z],
		"rot": [rot_deg.x, rot_deg.y, rot_deg.z],
		"scale": [1.0, 1.0, 1.0],
		"color": [0.8, 0.8, 0.8]
	})
	return body

func _move_cam(cam: Camera3D, pos: Vector3, target: Vector3) -> void:
	cam.position = pos
	cam.look_at(target, Vector3.UP)
	cam.force_update_transform()
	await process_frame
	await process_frame

func _init() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("\n" + "=".repeat(56))
	print("   P8 STAGE 1: GIZMO PLANES & SLIDE VERIFICATION")
	print("=".repeat(56))

	var prev_min: Vector3 = CustomMapIO.active_arena_min
	var prev_max: Vector3 = CustomMapIO.active_arena_max
	var prev_map_type: String = CustomMapIO.active_map_type

	CustomMapIO.active_arena_min = Vector3(-100.0, 0.0, -100.0)
	CustomMapIO.active_arena_max = Vector3(100.0, 100.0, 100.0)
	CustomMapIO.active_map_type = CustomMapIO.MAP_TYPE_DUEL

	var ed := TestMapEditor.new()
	ed._keys = ed.KEY_DEFAULT.duplicate()
	ed._data = {
		"world_mode": CustomMapIO.WORLD_MODE_OPEN,
		"bounds": CustomMapIO.get_default_bounds(),
		"objects": [],
		"groups": {}
	}
	root.add_child(ed)

	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 500.0
	cam.position = Vector3(6.0, 5.0, 6.0)
	ed.add_child(cam)
	cam.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)
	cam.current = true
	ed._cam = cam

	var block := _make_block(ed, Vector3(0.0, 2.0, 0.0))
	ed._selected = [block]
	ed._tool = ed.TOOL.MOVE
	ed._giz_mode = 1
	ed._giz_world = true
	ed._ui_mode = ed.UI.NONE
	ed._snap = false

	await process_frame
	ed._update_gizmo()

	# 1. Сборка гизмо и видимость квадратиков в MOVE / ROTATE
	for i in range(3):
		if not _check(ed._giz_parts.has("plane%d" % i), "Missing plane%d in _giz_parts" % i): return
		if not _check(ed._giz_parts.has("plane_fill%d" % i), "Missing plane_fill%d in _giz_parts" % i): return
		if not _check(ed._giz_parts.has("plane_frame%d" % i), "Missing plane_frame%d in _giz_parts" % i): return
		var pl_node := ed._giz_parts["plane%d" % i] as Node3D
		var fill_mi := ed._giz_parts["plane_fill%d" % i] as MeshInstance3D
		var frame_mi := ed._giz_parts["plane_frame%d" % i] as MeshInstance3D
		var fill_mat := fill_mi.material_override as StandardMaterial3D
		if not _check(pl_node.visible, "Plane %d should be visible at diagonal camera angle" % i): return
		if not _check(fill_mat.cull_mode == BaseMaterial3D.CULL_DISABLED, "Plane fill must have CULL_DISABLED"): return
		if not _check(fill_mat.no_depth_test and fill_mat.render_priority == 98, "Plane fill depth/priority mismatch"): return
		if not _check((frame_mi.material_override as StandardMaterial3D).no_depth_test, "Plane frame must have no_depth_test"): return

	ed._giz_mode = 2
	ed._update_gizmo()
	for i in range(3):
		if not _check(not (ed._giz_parts["plane%d" % i] as Node3D).visible, "Plane %d must be hidden in rotate mode" % i): return
	ed._giz_mode = 1
	ed._update_gizmo()
	print("  ✅ 1. Gizmo plane meshes, materials & mode visibility OK")

	# 2. Скрытие и запрет пикинга при скользящем угле (cam_fwd.dot(nrm) < 0.15)
	await _move_cam(cam, Vector3(10.0, 2.0, 0.0), Vector3(0.0, 2.0, 0.0))
	ed._update_gizmo()
	if not _check((ed._giz_parts["plane0"] as Node3D).visible, "YZ plane0 should be visible from +X camera"): return
	if not _check(not (ed._giz_parts["plane1"] as Node3D).visible, "XZ plane1 must hide at grazing angle"): return
	if not _check(not (ed._giz_parts["plane2"] as Node3D).visible, "XY plane2 must hide at grazing angle"): return
	var c := ed._sel_center()
	var s := ed._giz_scale(c)
	ed._mp_ovr = cam.unproject_position(c + Vector3(0.35, 0.0, 0.35) * s)
	var grazing_pick: Dictionary = ed._giz_pick()
	if not _check(int(grazing_pick.get("axis", -1)) != 6 and int(grazing_pick.get("axis", -1)) != 7, "Grazing plane must not be pickable"): return
	print("  ✅ 2. Grazing angle hide & pick rejection OK")

	# 3. Точный пикинг всех 3 плоскостей (5, 6, 7) и приоритет стрелки у корня
	await _move_cam(cam, Vector3(6.0, 5.0, 6.0), Vector3(0.0, 2.0, 0.0))
	ed._update_gizmo()
	s = ed._giz_scale(c)
	var p_yz := c + Vector3(0.0, 0.35, 0.35) * s
	var p_xz := c + Vector3(0.35, 0.0, 0.35) * s
	var p_xy := c + Vector3(0.35, 0.35, 0.0) * s
	var centers := {5: p_yz, 6: p_xz, 7: p_xy}
	for ax_id in [5, 6, 7]:
		ed._mp_ovr = cam.unproject_position(centers[ax_id])
		var g: Dictionary = ed._giz_pick()
		if not _check(int(g.get("axis", -1)) == ax_id, "Expected plane axis %d, got %s" % [ax_id, str(g)]): return

	# Приоритет стрелки: точка у корня стрелки X (ближе 0.15*s к оси X)
	ed._mp_ovr = cam.unproject_position(c + Vector3(0.28, 0.05, 0.0) * s)
	var g_arr: Dictionary = ed._giz_pick()
	if not _check(int(g_arr.get("axis", -1)) == 0, "Arrow must take priority near root, got %s" % str(g_arr)): return
	print("  ✅ 3. Plane picking (5/6/7) & arrow root priority OK")

	# 4. Подсветка при наведении и активном перетаскивании
	ed._mp_ovr = cam.unproject_position(p_xz)
	ed._giz_hover_update()
	if not _check(ed._giz_hover_axis == 6, "Hover axis expected 6, got %d" % ed._giz_hover_axis): return
	var fill_xz := (ed._giz_parts["plane_fill1"] as MeshInstance3D).material_override as StandardMaterial3D
	var fill_yz := (ed._giz_parts["plane_fill0"] as MeshInstance3D).material_override as StandardMaterial3D
	if not _check(fill_xz.albedo_color.a > 0.45 and fill_yz.albedo_color.a < 0.35, "Hover highlight alpha mismatch"): return

	ed._drag_start(6, p_xz)
	ed._giz_hover_update()
	var frame_xz := (ed._giz_parts["plane_frame1"] as MeshInstance3D).material_override as StandardMaterial3D
	if not _check(fill_xz.albedo_color.a >= 0.70 and frame_xz.albedo_color.is_equal_approx(Color.WHITE), "Active drag highlight mismatch"): return
	ed._drag_axis = -1
	ed._mp_ovr = Vector2(5.0, 5.0)
	ed._giz_hover_update()
	if not _check(ed._giz_hover_axis == -1 and fill_xz.albedo_color.a < 0.35, "Hover reset mismatch"): return
	print("  ✅ 4. Plane hover & active drag highlight OK")

	# 5. Перетаскивание в World-режиме по каждой плоскости (YZ / XZ / XY)
	for ax_id in [5, 6, 7]:
		block.position = Vector3(0.0, 2.0, 0.0)
		(ed._data["objects"][0] as Dictionary)["pos"] = [0.0, 2.0, 0.0]
		ed._update_gizmo()
		var pl_i: int = ax_id - 5
		var u_ax: Vector3 = ed.AXES[(pl_i + 1) % 3]
		var v_ax: Vector3 = ed.AXES[(pl_i + 2) % 3]
		var start_pt: Vector3 = centers[ax_id]
		ed._mp_ovr = cam.unproject_position(start_pt)
		ed._drag_start(ax_id, start_pt)
		var target_pt: Vector3 = start_pt + u_ax * 1.4 - v_ax * 0.8
		ed._mp_ovr = cam.unproject_position(target_pt)
		ed._drag_update()
		ed._drag_axis = -1
		var delta: Vector3 = block.position - Vector3(0.0, 2.0, 0.0)
		if not _check(absf(delta.dot(ed.AXES[pl_i])) < 0.005, "World plane %d moved along normal: %s" % [ax_id, str(delta)]): return
		if not _check(absf(delta.dot(u_ax) - 1.4) < 0.05 and absf(delta.dot(v_ax) + 0.8) < 0.05, "World plane %d delta mismatch: %s" % [ax_id, str(delta)]): return
	print("  ✅ 5. World-space plane dragging (YZ/XZ/XY) OK")

	# 6. Защита от луча за спину камеры (t <= 0) и скользящего луча (abs(den) < 0.08)
	block.position = Vector3(0.0, 2.0, 0.0)
	(ed._data["objects"][0] as Dictionary)["pos"] = [0.0, 2.0, 0.0]
	await _move_cam(cam, Vector3(0.0, 2.6, 5.0), Vector3(0.0, 2.0, 0.0))
	ed._update_gizmo()
	var sc2 := ed._giz_scale(Vector3(0.0, 2.0, 0.0))
	var xz_start := Vector3(0.35 * sc2, 2.0, 0.35 * sc2)
	ed._mp_ovr = cam.unproject_position(xz_start)
	ed._drag_start(6, xz_start)
	var before_guard := block.position
	# Верхний край экрана — луч смотрит вверх, t <= 0 для горизонтальной плоскости
	var vp_sz := cam.get_viewport().get_visible_rect().size
	ed._mp_ovr = Vector2(vp_sz.x * 0.5, 5.0)
	ed._drag_update()
	if not _check(block.position.is_equal_approx(before_guard), "Behind-camera ray (t <= 0) must not move block"): return
	# Скользящий луч (направление почти параллельно горизонтальной плоскости, absf(den) < 0.08)
	var horizon_dir := (Vector3(0.0, 2.0, 0.0) - cam.position).normalized()
	var grazing_pt := cam.position + Vector3(horizon_dir.x, -0.02, horizon_dir.z).normalized() * 10.0
	ed._mp_ovr = cam.unproject_position(grazing_pt)
	ed._drag_update()
	if not _check(block.position.is_equal_approx(before_guard), "Grazing drag ray must not move block"): return
	ed._drag_axis = -1
	print("  ✅ 6. Behind-camera & grazing-ray guards OK")

	# 7. Local-режим (_giz_world = false) на повёрнутом на 45° блоке + Snap
	block.position = Vector3(0.0, 2.0, 0.0)
	block.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	(ed._data["objects"][0] as Dictionary)["pos"] = [0.0, 2.0, 0.0]
	(ed._data["objects"][0] as Dictionary)["rot"] = [0.0, 45.0, 0.0]
	await _move_cam(cam, Vector3(5.0, 5.0, 8.0), Vector3(0.0, 2.0, 0.0))
	ed._giz_world = false
	ed._snap = true
	ed._update_gizmo()
	var loc_b: Basis = ed._giz_basis()
	var loc_x: Vector3 = loc_b.x.normalized()
	var loc_y: Vector3 = loc_b.y.normalized()
	var loc_z: Vector3 = loc_b.z.normalized()
	var sc3 := ed._giz_scale(Vector3(0.0, 2.0, 0.0))
	var loc_start := Vector3(0.0, 2.0, 0.0) + (loc_x * 0.35 + loc_y * 0.35) * sc3
	ed._mp_ovr = cam.unproject_position(loc_start)
	ed._drag_start(7, loc_start) # локальная XY (нормаль = loc_z)
	var loc_target := loc_start + loc_x * 1.3 + loc_y * 0.8
	ed._mp_ovr = cam.unproject_position(loc_target)
	ed._drag_update()
	ed._drag_axis = -1
	var loc_delta := block.position - Vector3(0.0, 2.0, 0.0)
	if not _check(absf(loc_delta.dot(loc_z)) < 0.005, "Local XY moved along local normal Z: %s" % str(loc_delta)): return
	if not _check(is_equal_approx(loc_delta.dot(loc_x), 1.5) and is_equal_approx(loc_delta.dot(loc_y), 1.0), "Local+Snap expected (1.5, 1.0), got (%.3f, %.3f)" % [loc_delta.dot(loc_x), loc_delta.dot(loc_y)]): return
	print("  ✅ 7. Local basis (45 deg) + Snap OK")

	# 8. Покомпонентное скольжение вдоль границ арены (_node_ok)
	CustomMapIO.active_arena_min = Vector3(-10.0, 0.0, -10.0)
	CustomMapIO.active_arena_max = Vector3(10.0, 20.0, 10.0)
	block.rotation_degrees = Vector3.ZERO
	block.position = Vector3(8.0, 2.0, 0.0)
	(ed._data["objects"][0] as Dictionary)["pos"] = [8.0, 2.0, 0.0]
	(ed._data["objects"][0] as Dictionary)["rot"] = [0.0, 0.0, 0.0]
	ed._giz_world = true
	ed._snap = false
	await _move_cam(cam, Vector3(8.0, 14.0, 8.0), Vector3(8.0, 2.0, 0.0))
	ed._update_gizmo()
	var sc4 := ed._giz_scale(block.position)
	var slide_start := block.position + Vector3(0.35, 0.0, 0.35) * sc4
	ed._mp_ovr = cam.unproject_position(slide_start)
	ed._drag_start(6, slide_start) # XZ
	var slide_target := slide_start + Vector3(6.0, 0.0, -4.0) # X упрётся в стену 10.0, Z должен пройти до -4.0
	ed._mp_ovr = cam.unproject_position(slide_target)
	ed._drag_update()
	ed._drag_axis = -1
	if not _check(block.position.x <= 10.001 and block.position.x >= 9.9, "Block X must slide up to arena wall (10.0), got %.3f" % block.position.x): return
	if not _check(block.position.z < -3.5 and block.position.z > -4.5, "Block Z must slide freely along wall to ~-4.0, got %.3f" % block.position.z): return
	print("  ✅ 8. Component-wise boundary sliding (_node_ok) OK")

	# Восстанавливаем глобальное состояние CustomMapIO
	CustomMapIO.active_arena_min = prev_min
	CustomMapIO.active_arena_max = prev_max
	CustomMapIO.active_map_type = prev_map_type
	ed.queue_free()
	await process_frame

	print("✅ P8 STAGE 1 TESTS PASSED!")
	quit(0)
