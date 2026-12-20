extends SceneTree

# ==============================================================================
# test_p8_stage2_glass.gd: Тест Этапа 2 П8 — Стекло на любую фигуру
# (флаг "glass", материал стекла, твёрдая коллизия, кэширование материала,
# батчинг MultiMesh, разделение в PartLib/baked, совместимость .obimap,
# панель материала редактора + Undo + запрет входа со стеклом в Цех покраски)
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const PartLibScript := preload("res://scripts/maps/part_lib.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	PartLibScript.set_parts({})
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _find_first_mesh(n: Node) -> MeshInstance3D:
	for ch in n.get_children():
		if ch is MeshInstance3D:
			return ch as MeshInstance3D
	return null

func _find_all_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for ch in n.get_children():
		if ch is MeshInstance3D:
			out.append(ch as MeshInstance3D)
	return out

func _count_collision_shapes(n: Node) -> int:
	var cnt := 0
	for ch in n.get_children():
		if ch is CollisionShape3D:
			cnt += 1
	return cnt

func _init() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("\n" + "=".repeat(56))
	print("   P8 STAGE 2: GLASS ON ANY SHAPE VERIFICATION")
	print("=".repeat(56))

	PartLibScript.set_parts({})

	# 1. Любая фигура со стеклом -> материал стекла + твёрдая коллизия + без окклюдера/теней
	var shapes_to_test: Array = [
		{"type": "block", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [4.0, 3.0, 1.0], "color": [0.55, 0.80, 1.0], "glass": true},
		{"type": "sphere", "pos": [5.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 2.0, 2.0], "color": [0.4, 0.9, 0.8, 0.45], "glass": true},
		{"type": "column", "pos": [10.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 3.0, 1.0], "color": [0.8, 0.9, 1.0, 0.30], "glass": true},
		{"type": "ramp", "pos": [15.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 2.0, 2.0], "color": [0.7, 0.8, 0.9, 0.50], "glass": true},
		{"type": "capsule", "pos": [20.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.5, 2.0, 1.5], "color": [0.6, 0.82, 1.0, 0.25], "glass": true},
		{"type": "carved", "pos": [25.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.6, 0.85, 1.0, 0.40], "glass": true,
			"v": [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]},
	]
	for od in shapes_to_test:
		var o: Dictionary = od
		if not _check(CustomMapIO.is_glass_of(o), "is_glass_of must be true for %s" % o["type"]): return
		var nd := CustomMapIO.build_object(o, true, false, true, false)
		if not _check(nd is StaticBody3D, "Glass %s must have StaticBody3D collision" % o["type"]):
			nd.free()
			return
		if not _check(_count_collision_shapes(nd) >= 1, "Glass %s must have CollisionShape3D" % o["type"]):
			nd.free()
			return
		var mi := _find_first_mesh(nd)
		if not _check(mi != null and mi.material_override is StandardMaterial3D, "Glass %s must have StandardMaterial3D" % o["type"]):
			nd.free()
			return
		var mat := mi.material_override as StandardMaterial3D
		if not _check(mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Glass %s must use TRANSPARENCY_ALPHA" % o["type"]):
			nd.free()
			return
		if not _check(mat.roughness <= 0.15, "Glass %s roughness must be <= 0.15, got %.2f" % [o["type"], mat.roughness]):
			nd.free()
			return
		if not _check(mat.cull_mode == BaseMaterial3D.CULL_BACK, "Glass %s must use CULL_BACK" % o["type"]):
			nd.free()
			return
		if not _check(mat.next_pass == null, "Glass %s must not have grid next_pass" % o["type"]):
			nd.free()
			return
		if not _check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Glass %s must disable shadows" % o["type"]):
			nd.free()
			return
		if not _check(mi.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "Glass %s must disable GI" % o["type"]):
			nd.free()
			return
		var has_occ := false
		for ch in nd.get_children():
			if ch is OccluderInstance3D:
				has_occ = true
		if not _check(not has_occ, "Glass %s must not create OccluderInstance3D" % o["type"]):
			nd.free()
			return
		nd.free()
	print("  ✅ Any shape as glass (solid collision, material, no shadows/occluder) OK")

	# 2. Кэширование материала стекла по (color_rgba, glass)
	var g_same1 := {"type": "block", "pos": [0, 0, 0], "scale": [1, 1, 1], "color": [0.5, 0.8, 1.0, 0.35], "glass": true}
	var g_same2 := {"type": "sphere", "pos": [2, 0, 0], "scale": [1, 1, 1], "color": [0.5, 0.8, 1.0, 0.35], "glass": true}
	var g_diff := {"type": "block", "pos": [4, 0, 0], "scale": [1, 1, 1], "color": [0.5, 0.8, 1.0, 0.70], "glass": true}
	var n_s1 := CustomMapIO.build_object(g_same1, false, false, true, false)
	var n_s2 := CustomMapIO.build_object(g_same2, false, false, true, false)
	var n_df := CustomMapIO.build_object(g_diff, false, false, true, false)
	var m_s1 := _find_first_mesh(n_s1).material_override
	var m_s2 := _find_first_mesh(n_s2).material_override
	var m_df := _find_first_mesh(n_df).material_override
	if not _check(m_s1 == m_s2 and m_s1 != m_df, "Glass material must be cached by color_rgba"):
		n_s1.free(); n_s2.free(); n_df.free()
		return
	n_s1.free(); n_s2.free(); n_df.free()
	print("  ✅ Glass material caching OK")

	# 3. bp_pack, PartLib._compose, разделение мешей PartLib / opt2_build_inst и _build_baked
	var bp := CustomMapIO.bp_pack("СтеклоШаблон", ["glass"], [
		{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 2.0, 2.0], "color": [0.8, 0.8, 0.8, 1.0]},
		{"type": "block", "pos": [3.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 2.0, 2.0], "color": [0.6, 0.85, 1.0], "glass": true},
	], {})
	var bp_objs: Array = bp.get("objects", [])
	if not _check(bp_objs.size() == 2 and bool((bp_objs[1] as Dictionary).get("glass", false)), "bp_pack must preserve glass flag"):
		return
	var comp_child := PartLibScript._compose({"pos": [1, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "glass": true}, {"type": "block", "pos": [1, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1]})
	if not _check(bool(comp_child.get("glass", false)) and CustomMapIO.glass_color_of(comp_child).a < 0.99, "PartLib._compose must propagate glass"):
		return
	var selftest_res := PartLibScript.selftest()
	if not _check(selftest_res == "OK", "PartLib.selftest() failed: " + selftest_res):
		return

	var mix_part := PartLibScript.from_bp(bp, "Tester")
	var mix_pid := str(mix_part.get("id", ""))
	if not _check(not mix_pid.is_empty(), "PartLib.from_bp returned empty"):
		return
	PartLibScript.set_parts({mix_pid: mix_part})
	var pms := PartLibScript.meshes_for(mix_pid)
	var pm_op: ArrayMesh = pms["opaque"]
	var pm_gl: ArrayMesh = pms["glass"]
	if not _check(pm_op.get_surface_count() == 1 and pm_gl.get_surface_count() == 1, "PartLib.meshes_for must split opaque and glass surfaces"):
		return
	var inst_nd := CustomMapIO.build_object({"type": "inst", "part": mix_pid, "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1]}, true, false, true, false)
	var inst_mis := _find_all_meshes(inst_nd)
	if not _check(inst_nd is StaticBody3D and _count_collision_shapes(inst_nd) >= 2 and inst_mis.size() == 2, "opt2_build_inst must create 2 meshes and 2 collision shapes"):
		inst_nd.free()
		return
	var inst_m0 := inst_mis[0].material_override as StandardMaterial3D
	var inst_m1 := inst_mis[1].material_override as StandardMaterial3D
	if not _check(inst_m0.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and inst_m1.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and inst_m1.roughness <= 0.15, "inst opaque/glass material split mismatch"):
		inst_nd.free()
		return
	inst_nd.free()

	var baked_nd := CustomMapIO._build_baked({"type": "baked", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "parts": bp_objs}, true, false, true, false)
	var baked_mis := _find_all_meshes(baked_nd)
	if not _check(baked_nd is StaticBody3D and _count_collision_shapes(baked_nd) >= 2 and baked_mis.size() == 2, "_build_baked must split opaque and glass meshes and keep collision"):
		baked_nd.free()
		return
	var b_m0 := baked_mis[0].material_override as StandardMaterial3D
	var b_m1 := baked_mis[1].material_override as StandardMaterial3D
	if not _check(b_m0.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and b_m1.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and b_m1.roughness <= 0.15, "_build_baked opaque/glass material split mismatch"):
		baked_nd.free()
		return
	baked_nd.free()
	print("  ✅ PartLib & _build_baked split (opaque + glass + collision) OK")

	# 4. Батчинг MultiMesh (_fast_build, opt2_freeze_kind, opt_freeze_build)
	var host := Node3D.new()
	root.add_child(host)
	await process_frame

	var batch_objs: Array = [
		{"type": "block", "pos": [0, 1, 0], "rot": [0, 0, 0], "scale": [2, 2, 2], "color": [0.8, 0.8, 0.8], "tex": 0},
		{"type": "block", "pos": [4, 1, 0], "rot": [0, 0, 0], "scale": [2, 2, 2], "color": [0.6, 0.85, 1.0, 0.35], "glass": true, "tex": 1},
		{"type": "sphere", "pos": [8, 1, 0], "rot": [0, 0, 0], "scale": [1.5, 1.5, 1.5], "color": [0.5, 0.9, 1.0, 0.5], "glass": true, "tex": 4},
		{"type": "inst", "part": mix_pid, "pos": [12, 1, 0], "rot": [0, 0, 0], "scale": [1, 1, 1]},
	]
	var rest: Array = []
	CustomMapIO._fast_build(host, batch_objs, rest, true)
	if not _check(rest.is_empty(), "_fast_build must batch glass objects (even with tex=1/4 on small_map) into MultiMesh without rest, got %d" % rest.size()):
		host.queue_free()
		return
	var mm_count := 0
	var glass_mm_count := 0
	for ch in host.get_children():
		if ch is MultiMeshInstance3D:
			mm_count += 1
			var mmi := ch as MultiMeshInstance3D
			if mmi.material_override != null and bool(mmi.material_override.get_meta("is_glass", false)):
				glass_mm_count += 1
	if not _check(mm_count >= 4 and glass_mm_count >= 3, "Expected >=4 MultiMeshInstance3D with >=3 glass batches, got %d / %d" % [mm_count, glass_mm_count]):
		host.queue_free()
		return

	if not _check(CustomMapIO.opt2_freeze_kind(batch_objs[1], "block", 4) == "mm", "opt2_freeze_kind for glass must return 'mm'"):
		host.queue_free()
		return
	var f_host := Node3D.new()
	root.add_child(f_host)
	await process_frame
	var f_res := CustomMapIO.opt_freeze_build(f_host, [batch_objs[0], batch_objs[1], batch_objs[2]])
	var f_glass_mm := 0
	for fn in (f_res.get("nodes", []) as Array):
		if fn is MultiMeshInstance3D:
			var fm := (fn as MultiMeshInstance3D).material_override
			if fm != null and bool(fm.get_meta("is_glass", false)):
				f_glass_mm += 1
	if not _check(f_glass_mm == 2 and (f_res.get("bodies", {}) as Dictionary).size() >= 1, "opt_freeze_build must batch glass into MultiMesh with physics"):
		f_host.queue_free()
		host.queue_free()
		return
	f_host.queue_free()
	host.queue_free()
	print("  ✅ MultiMesh batching (_fast_build + opt_freeze_build) OK")

	# 5. Обратная совместимость старых .obimap (без ключа "glass")
	var legacy_opaque := {"type": "block", "pos": [0, 0, 0], "scale": [1, 1, 1], "color": [0.7, 0.7, 0.7]}
	var legacy_alpha := {"type": "block", "pos": [2, 0, 0], "scale": [1, 1, 1], "color": [0.6, 0.82, 1.0, 0.35]}
	if not _check(not CustomMapIO.is_glass_of(legacy_opaque) and CustomMapIO.is_glass_of(legacy_alpha), "Legacy .obimap compatibility check failed"):
		return
	var la_nd := CustomMapIO.build_object(legacy_alpha, true, false, true, false)
	var la_mi := _find_first_mesh(la_nd)
	if not _check(la_nd is StaticBody3D and _count_collision_shapes(la_nd) >= 1 and (la_mi.material_override as StandardMaterial3D).roughness <= 0.15, "Legacy alpha block must get glass material and collision"):
		la_nd.free()
		return
	la_nd.free()
	print("  ✅ Legacy .obimap compatibility OK")

	# 6. UI редактора: тумблер, пресеты 25/50/75%, переключение на объекте + Undo + запрет Цеха покраски
	var ed_scn := load("res://scenes/map_editor.tscn") as PackedScene
	if not _check(ed_scn != null, "map_editor.tscn failed to load"): return
	var ed := ed_scn.instantiate()
	ed._data = CustomMapIO.new_map("GlassTest", "Tester")
	ed._keys = ed.KEY_DEFAULT.duplicate()
	ed._build_ui()
	ed._load_prefs()
	root.add_child(ed)
	ed.set_process(false)
	ed.set_physics_process(false)
	ed.set_process_input(false)
	ed.set_process_unhandled_input(false)

	if not _check(ed._glass_chk != null and ed._glass_sl != null and ed._glass_preset_btns.size() == 3, "Editor UI must create _glass_chk, _glass_sl and 3 preset buttons"):
		ed.free()
		return
	if not _check(is_equal_approx(ed._glass_sl.min_value, 5.0) and is_equal_approx(ed._glass_sl.max_value, 95.0), "Glass slider range must be 5..95"):
		ed.free()
		return

	var obj_d := {"type": "block", "pos": [0.0, 2.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 2.0, 2.0], "color": [0.85, 0.35, 0.25, 1.0], "tex": 4}
	(ed._data["objects"] as Array).append(obj_d)
	var obj_nd: Node3D = ed._spawn_node(obj_d)
	ed._selected = [obj_nd]
	ed._glass_sync_from_sel()
	if not _check(not ed._glass_chk.button_pressed, "Opaque selected object should keep glass toggle off"):
		ed.free()
		return

	# Включаем стекло через UI-тумблер
	ed._glass_chk.button_pressed = true
	await process_frame
	var cur_o: Dictionary = ed._data["objects"][0]
	if not _check(bool(cur_o.get("glass", false)) and CustomMapIO.glass_color_of(cur_o).a < 0.99, "Toggling Glass CheckButton must mark selected object as glass"):
		ed.free()
		return
	var cur_mat := _find_first_mesh(ed._nodes[0]).material_override as StandardMaterial3D
	if not _check(cur_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and cur_mat.roughness <= 0.15, "Selected object node must immediately get glass material"):
		ed.free()
		return

	# Переключаем пресет 75% прозрачности (alpha ~ 0.25)
	var btn75: Button = null
	for pb in ed._glass_preset_btns:
		if int((pb as Button).get_meta("glass_pct", 0)) == 75:
			btn75 = pb as Button
			break
	if not _check(btn75 != null, "Missing 75% glass preset button"):
		ed.free()
		return
	btn75.pressed.emit()
	await process_frame
	cur_o = ed._data["objects"][0]
	if not _check(absf(CustomMapIO.glass_color_of(cur_o).a - 0.25) < 0.02, "75% transparency preset must set alpha ~ 0.25"):
		ed.free()
		return

	# Попытка открыть Цех покраски со стеклом -> запрет и понятное сообщение
	ed._open_pixel_painter()
	if not _check(ed._pixel_painter == null and ed._ui_mode != ed.UI.PAINT, "Glass object must not open PixelPainter"):
		ed.free()
		return
	if not _check(ed._toast.visible and ed._toast_lbl != null and ed._toast_lbl.text.find("Цехе покраски") >= 0, "Expected clear toast message when opening PixelPainter on glass"):
		ed.free()
		return

	# Undo должен вернуть предыдущее состояние (alpha 0.35 -> затем непрозрачный без glass)
	ed._undo_step()
	await process_frame
	cur_o = ed._data["objects"][0]
	if not _check(bool(cur_o.get("glass", false)) and absf(CustomMapIO.glass_color_of(cur_o).a - 0.35) < 0.05, "First Undo must restore previous glass alpha"):
		ed.free()
		return
	ed._undo_step()
	await process_frame
	cur_o = ed._data["objects"][0]
	if not _check(not CustomMapIO.is_glass_of(cur_o) and CustomMapIO.to_color(cur_o.get("color")).a >= 0.999, "Second Undo must restore opaque object"):
		ed.free()
		return

	ed.free()
	PartLibScript.set_parts({})
	print("  ✅ Editor Glass toggle, 25/50/75% presets, Undo & PixelPainter block OK")
	print("\n🎉 ALL P8 STAGE 2 GLASS TESTS PASSED!")
	quit(0)
