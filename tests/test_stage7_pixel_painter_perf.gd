extends SceneTree

# ==============================================================================
# test_stage7_pixel_painter_perf.gd: Тест Этапа 7 (GPU-превью, гизмо, кисть и CoW Undo)
# ==============================================================================

const PP_SCRIPT = preload("res://scripts/maps/pixel_painter.gd")
const UNFOLD_SCRIPT = preload("res://scripts/maps/painter/pixel_unfold_topo.gd")
const BAKER_SCRIPT = preload("res://scripts/maps/painter/pixel_overlay_baker.gd")
const GPU_SCRIPT = preload("res://scripts/maps/painter/pixel_overlay_gpu.gd")
const GIZMO_SCRIPT = preload("res://scripts/maps/painter/pixel_overlay_gizmo.gd")
const BRUSH_SCRIPT = preload("res://scripts/maps/painter/pixel_brush_engine.gd")
const UI_SCRIPT = preload("res://scripts/maps/painter/pixel_painter_ui.gd")
const IO_SCRIPT = preload("res://scripts/maps/custom_map_io.gd")


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)


func _color_close(a: Color, b: Color, tol: float = 0.02) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol and absf(a.a - b.a) <= tol


func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   TESTING STAGE 7: PIXEL PAINTER GPU & PERFORMANCE")
	print("=".repeat(60))

	if not _test_modules_and_shader():
		quit(1)
		return
	if not _test_multi_grid_shader_and_gpu_overlay():
		quit(1)
		return
	if not _test_wrap_shader_modes():
		quit(1)
		return
	if not _test_gizmo_and_fit():
		quit(1)
		return
	if not _test_brush_batching_and_cow_undo():
		quit(1)
		return

	print("\n✅ ALL STAGE 7 PIXEL PAINTER TESTS PASSED!")
	quit(0)


func _test_modules_and_shader() -> bool:
	print("\n--- Test 1: Modules & GPU overlay shader loading ---")
	var scripts := [PP_SCRIPT, UNFOLD_SCRIPT, BAKER_SCRIPT, GPU_SCRIPT, GIZMO_SCRIPT, BRUSH_SCRIPT, UI_SCRIPT]
	for sc in scripts:
		if sc == null or not (sc is GDScript):
			_fail("One of painter modules failed to load")
			return false
	var sh := ResourceLoader.load("res://shaders/pixel_overlay_preview.gdshader") as Shader
	if sh == null or sh.code.is_empty():
		_fail("shaders/pixel_overlay_preview.gdshader failed to load")
		return false
	var mat := ShaderMaterial.new()
	mat.shader = sh
	if mat.shader == null:
		_fail("Failed to bind overlay shader to ShaderMaterial")
		return false
	print("✅ Test 1 PASS: All 6 painter modules and GPU shader loaded")
	return true


func _make_box_node(pos: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = BoxMesh.new()
	n.position = pos
	root.add_child(n)
	return n


func _test_multi_grid_shader_and_gpu_overlay() -> bool:
	print("\n--- Test 2: Multi-target grid_mat shader & GPU overlay lifecycle + Undo ---")
	var n1 := _make_box_node(Vector3(-1.5, 0.0, 0.0))
	var n2 := _make_box_node(Vector3(1.5, 0.0, 0.0))
	var o1 := {"type": "block", "pos": [-1.5, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}
	var o2 := {"type": "block", "pos": [1.5, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}

	var pp = PP_SCRIPT.new()
	root.add_child(pp)
	pp.setup_multi([n1, n2], [o1, o2])

	if pp._targets.size() != 2:
		_fail("Expected 2 targets")
		return false
	for ti in range(2):
		var gm: ShaderMaterial = pp._targets[ti].get("grid_mat")
		if gm == null or gm.shader == null:
			_fail("Target %d grid_mat or grid_mat.shader is null (init order bug!)" % ti)
			return false

	# Рисуем базовый синий пиксель на объекте 0 и сохраняем его перед оверлеем
	var img0: Image = pp._targets[0]["img"]
	var base_col := Color(0.1, 0.2, 0.9, 1.0)
	pp._apply_pixel_color_to_target(pp._targets[0], 2, 2, base_col)
	pp._push_undo_step()

	# Запускаем оверлей: должен подключиться GPU-шейдер, а CPU-пиксели остаться нетронутыми
	var ov_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	ov_img.fill(Color(0.95, 0.15, 0.15, 1.0))
	pp._start_overlay(ov_img, 32, 32, "gpu_test.png")

	var td0: Dictionary = pp._targets[0]
	var om0: ShaderMaterial = td0.get("overlay_mat")
	if om0 == null or om0.shader == null:
		_fail("overlay_mat was not created on target 0")
		return false
	if td0["prev_mat"].next_pass != om0 or om0.next_pass != td0["grid_mat"]:
		_fail("next_pass chain must be prev_mat -> overlay_mat -> grid_mat")
		return false
	if not bool(om0.get_shader_parameter("overlay_active")):
		_fail("overlay_active shader uniform must be true")
		return false

	# Двигаем и крутим параметры через GPU preview
	pp._overlay_scale_all = 4.0
	pp._overlay_rot = 35.0
	pp._overlay_offset = Vector2(0.1, -0.1)
	pp._overlay_flip_x = true
	pp._overlay_tile = true
	pp._update_overlay_preview()

	if int(om0.get_shader_parameter("overlay_mode")) != 0:
		_fail("PROJECTION mode must set shader overlay_mode=0")
		return false
	if not bool(om0.get_shader_parameter("is_tile")) or not bool(om0.get_shader_parameter("flip_x")):
		_fail("is_tile / flip_x uniforms did not update")
		return false

	# Проверяем, что CPU img0 не запекался во время GPU-превью
	if not _color_close(img0.get_pixel(2, 2), base_col):
		_fail("Original pixel (2,2) was overwritten during GPU preview (got %s vs %s)" % [str(img0.get_pixel(2, 2)), str(base_col)])
		return false
	var painted_cnt := 0
	for y in range(img0.get_height()):
		for x in range(img0.get_width()):
			if img0.get_pixel(x, y).r > 0.7 and img0.get_pixel(x, y).a > 0.5:
				painted_cnt += 1
	if painted_cnt > 0:
		_fail("GPU preview must NOT bake red overlay pixels into CPU Image")
		return false

	# Отменяем оверлей — overlay_mat должен отсоединиться, img0 остаётся нетронутым
	pp._cancel_overlay()
	if td0["prev_mat"].next_pass != td0["grid_mat"]:
		_fail("_cancel_overlay must restore prev_mat.next_pass = grid_mat")
		return false
	if not _color_close(img0.get_pixel(2, 2), base_col):
		_fail("Base pixel lost after _cancel_overlay")
		return false

	# Повторно накладываем оверлей и запекаем
	pp._start_overlay(ov_img, 32, 32, "gpu_bake.png")
	pp._overlay_scale_all = 4.0
	pp._update_overlay_preview()
	pp._bake_overlay()

	if pp._overlay_active:
		_fail("_bake_overlay must deactivate overlay")
		return false
	if td0["prev_mat"].next_pass != td0["grid_mat"]:
		_fail("_bake_overlay must detach GPU overlay_mat")
		return false

	var baked_red := 0
	for y in range(img0.get_height()):
		for x in range(img0.get_width()):
			if img0.get_pixel(x, y).r > 0.7 and img0.get_pixel(x, y).a > 0.5:
				baked_red += 1
	if baked_red == 0:
		_fail("_bake_overlay must bake red pixels into CPU Image")
		return false

	# Undo после запекания должен вернуть чистое pre-overlay состояние (0 красных пикселей, (2,2) снова синий)
	pp._do_undo()
	if not _color_close((pp._targets[0]["img"] as Image).get_pixel(2, 2), base_col):
		_fail("Undo after _bake_overlay must restore base pixel (2,2)")
		return false
	var red_after_undo := 0
	var img0_after: Image = pp._targets[0]["img"]
	for y in range(img0_after.get_height()):
		for x in range(img0_after.get_width()):
			if img0_after.get_pixel(x, y).r > 0.7 and img0_after.get_pixel(x, y).a > 0.5:
				red_after_undo += 1
	if red_after_undo > 0:
		_fail("Undo after _bake_overlay left %d red pixels" % red_after_undo)
		return false

	pp._do_redo()
	var red_after_redo := 0
	for y in range(img0_after.get_height()):
		for x in range(img0_after.get_width()):
			if img0_after.get_pixel(x, y).r > 0.7 and img0_after.get_pixel(x, y).a > 0.5:
				red_after_redo += 1
	if red_after_redo == 0:
		_fail("Redo after _do_undo must restore baked overlay pixels")
		return false

	pp.free()
	n1.free()
	n2.free()
	print("✅ Test 2 PASS: Multi-target grid shader, GPU preview and Bake+Undo/Redo verified")
	return true


func _test_wrap_shader_modes() -> bool:
	print("\n--- Test 3: GPU shader wrap modes (box, cylinder, capsule, sphere) ---")
	var specs := [
		["block", BoxMesh.new(), 1],
		["cylinder", CylinderMesh.new(), 2],
		["capsule", CapsuleMesh.new(), 4],
		["sphere", SphereMesh.new(), 5],
	]
	var ov_img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	ov_img.fill(Color.GREEN)
	for sp in specs:
		var ty: String = sp[0]
		var mesh: Mesh = sp[1]
		var expected_mode: int = sp[2]
		var n := MeshInstance3D.new()
		n.mesh = mesh
		root.add_child(n)
		var pp = PP_SCRIPT.new()
		root.add_child(pp)
		pp.setup(n, {"type": ty, "pos": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]})
		pp._start_overlay(ov_img, 16, 16, ty + ".png")
		pp._overlay_dir = Vector3(0.0, 0.0, -1.0)
		pp._overlay_up = Vector3.UP
		pp._overlay_right = Vector3.RIGHT
		pp._overlay_pos = Vector3(0.0, 0.0, 0.5)
		pp._set_overlay_mode(PP_SCRIPT.OVERLAY_MODE.WRAP)
		var om: ShaderMaterial = pp._targets[0].get("overlay_mat")
		var got_mode: int = int(om.get_shader_parameter("overlay_mode"))
		if got_mode != expected_mode:
			_fail("Wrap mode for %s expected shader mode %d, got %d" % [ty, expected_mode, got_mode])
			return false
		pp.free()
		n.free()
	print("✅ Test 3 PASS: All GPU wrap shader modes match shape classes")
	return true


func _test_gizmo_and_fit() -> bool:
	print("\n--- Test 4: Gizmo snap_angle_15, hit_test & Fit-to-Face ---")
	if not is_equal_approx(GIZMO_SCRIPT.snap_angle_15(14.0), 15.0):
		_fail("snap_angle_15(14) must be 15")
		return false
	if not is_equal_approx(GIZMO_SCRIPT.snap_angle_15(-16.0), -15.0):
		_fail("snap_angle_15(-16) must be -15")
		return false
	if not is_equal_approx(GIZMO_SCRIPT.snap_angle_15(-179.0), 180.0):
		_fail("snap_angle_15(-179) must be 180")
		return false

	var n := _make_box_node(Vector3.ZERO)
	var pp = PP_SCRIPT.new()
	root.add_child(pp)
	pp.setup(n, {"type": "block", "pos": [0, 0, 0], "scale": [2, 1, 0.5], "color": [1, 1, 1, 1]})
	var ov_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	ov_img.fill(Color.WHITE)
	pp._start_overlay(ov_img, 32, 32, "fit.png")
	pp._overlay_pos = Vector3(0.3, 0.2, 0.5)
	pp._overlay_dir = Vector3(0.0, 0.0, -1.0)
	pp._overlay_right = Vector3.RIGHT
	pp._overlay_up = Vector3.UP
	pp._overlay_rot = 25.0
	pp._overlay_offset = Vector2(0.4, -0.3)
	pp._fit_overlay_to_face()
	# Коробка scale=[2, 1, 0.5] -> размер (4, 2, 1) -> передняя грань 4x2, центр z=+0.5
	var eff_h: float = pp._overlay_base_size.y * pp._overlay_scale_all
	if not is_equal_approx(eff_h, 2.0):
		_fail("Fit-to-face height on 4x2 face expected 2.0, got %.3f" % eff_h)
		return false
	if pp._overlay_offset != Vector2.ZERO or not is_equal_approx(pp._overlay_rot, 0.0):
		_fail("Fit-to-face must reset offset and rot")
		return false
	if absf(pp._overlay_pos.z - 0.5) > 0.05:
		_fail("Fit-to-face pos.z expected ~0.5, got %.3f" % pp._overlay_pos.z)
		return false

	pp._overlay_rot = 45.0
	pp._overlay_scale_all = 3.0
	pp._overlay_flip_x = true
	pp._reset_overlay_transform()
	if not is_equal_approx(pp._overlay_scale_all, 1.0) or not is_equal_approx(pp._overlay_rot, 0.0) or pp._overlay_flip_x:
		_fail("_reset_overlay_transform must restore default transform")
		return false

	# Проверка hit_test гизмо
	var g = pp._overlay_gizmo
	g._active = true
	g._screen_pts = {
		GIZMO_SCRIPT.HANDLE.CORNER_TL: Vector2(100, 100),
		GIZMO_SCRIPT.HANDLE.EDGE_R: Vector2(200, 150),
		GIZMO_SCRIPT.HANDLE.ROTATE: Vector2(150, 60)
	}
	if g.hit_test(Vector2(152, 62)) != GIZMO_SCRIPT.HANDLE.ROTATE:
		_fail("hit_test failed for ROTATE handle")
		return false
	if g.hit_test(Vector2(103, 98)) != GIZMO_SCRIPT.HANDLE.CORNER_TL:
		_fail("hit_test failed for CORNER_TL handle")
		return false
	if g.hit_test(Vector2(198, 152)) != GIZMO_SCRIPT.HANDLE.EDGE_R:
		_fail("hit_test failed for EDGE_R handle")
		return false
	if g.hit_test(Vector2(500, 500)) != GIZMO_SCRIPT.HANDLE.NONE:
		_fail("hit_test must return NONE outside handles")
		return false

	pp.free()
	n.free()
	print("✅ Test 4 PASS: Gizmo snap, hit_test, fit-to-face and reset verified")
	return true


func _test_brush_batching_and_cow_undo() -> bool:
	print("\n--- Test 5: Brush GPU batching, fast UV pick & Copy-on-Write Undo ---")
	var n1 := _make_box_node(Vector3(-2.0, 0.0, 0.0))
	var n2 := _make_box_node(Vector3(2.0, 0.0, 0.0))
	var o1 := {"type": "block", "pos": [-2, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}
	var o2 := {"type": "block", "pos": [2, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}

	var pp = PP_SCRIPT.new()
	root.add_child(pp)
	pp.setup_multi([n1, n2], [o1, o2])

	# 1. Быстрый pick_uv_fast (O(1) путь по face_idx = 0)
	var td0: Dictionary = pp._targets[0]
	var verts: PackedVector3Array = td0["mesh_verts"]
	var indices: PackedInt32Array = td0["mesh_indices"]
	var i0 := indices[0] if indices.size() > 0 else 0
	var i1 := indices[1] if indices.size() > 0 else 1
	var i2 := indices[2] if indices.size() > 0 else 2
	var tri_ctr := (verts[i0] + verts[i1] + verts[i2]) / 3.0
	var tri_nrm := Plane(verts[i0], verts[i1], verts[i2]).normal
	var pick: Dictionary = BRUSH_SCRIPT.pick_uv_fast(td0, tri_ctr + tri_nrm, -tri_nrm, tri_ctr, tri_nrm, 0)
	if not bool(pick.get("ok", false)):
		_fail("pick_uv_fast failed on valid face_idx=0")
		return false

	# 2. Copy-on-Write Undo + батчинг tex_dirty
	pp._push_undo_step()
	var step0: Array = pp._multi_undo_stack[0]
	if step0.size() != 2 or not (step0[0] is Image) or not (step0[1] is Image):
		_fail("Initial CoW step must have 2 Images")
		return false

	# Рисуем ТОЛЬКО на объекте 0 с defer_tex_update = true (немедленного upload нет!)
	pp._activate_target(0)
	pp._set_hover_basis(tri_ctr, tri_nrm)
	pp._set_brush_size(3)
	pp._apply_brush(10, 10, Color.YELLOW, true)
	if not bool(pp._targets[0].get("tex_dirty", false)):
		_fail("Target 0 must have tex_dirty=true after deferred brush")
		return false
	if bool(pp._targets[1].get("tex_dirty", false)):
		_fail("Unpainted target 1 must NOT have tex_dirty=true")
		return false

	var flushed := BRUSH_SCRIPT.flush_dirty_textures(pp._targets)
	if flushed != 1:
		_fail("Expected 1 flushed texture, got %d" % flushed)
		return false
	if BRUSH_SCRIPT.flush_dirty_textures(pp._targets) != 0:
		_fail("Second flush must update 0 textures")
		return false

	# Следующий undo-шаг: для неизменённого объекта 1 должна переиспользоваться та же ссылка Image!
	pp._push_undo_step()
	var step1: Array = pp._multi_undo_stack[1]
	if step1[1] != step0[1]:
		_fail("CoW Undo must reuse unchanged Image reference for target 1")
		return false
	if step1[0] == step0[0]:
		_fail("CoW Undo must allocate new snapshot for modified target 0")
		return false

	# Рисуем ещё раз (12,12) и проверяем двухшаговый CoW-откат назад
	pp._apply_pixel_color_to_target(pp._targets[0], 12, 12, Color.RED)
	BRUSH_SCRIPT.flush_dirty_textures(pp._targets)
	if pp._targets[0]["img"].get_pixel(10, 10).a < 0.5 or pp._targets[0]["img"].get_pixel(12, 12).a < 0.5:
		_fail("Pixels (10,10) and (12,12) on target 0 should be painted before undo")
		return false
	pp._do_undo()
	if pp._targets[0]["img"].get_pixel(12, 12).a > 0.1 or pp._targets[0]["img"].get_pixel(10, 10).a < 0.5:
		_fail("First CoW Undo must clear (12,12) while keeping (10,10)")
		return false
	pp._do_undo()
	if pp._targets[0]["img"].get_pixel(10, 10).a > 0.1:
		_fail("Second CoW Undo failed to clear pixel (10,10) on target 0")
		return false

	pp.free()
	n1.free()
	n2.free()
	print("✅ Test 5 PASS: Brush GPU batching, fast UV pick & CoW Undo verified")
	return true
