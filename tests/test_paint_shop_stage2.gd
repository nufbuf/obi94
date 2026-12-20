extends SceneTree

# ==============================================================================
# test_paint_shop_stage2.gd: Проверка Этапа 2 плана PLAN-paint-shop
#   2.1: 5 инструментов (Маркер, Спрей, Заливка/Градиент, Фигуры, Ластик),
#        переключатель Гладкий / Пиксель-арт, Симметрия X/Y/Z, CoW Undo/Redo
#   2.2: Неон-краска (1/4 R8 маска, paint_glow_webp, шейдер без next_pass,
#        заглушка hint_default_black, кэш, бюджет карты и roundtrip .obimap)
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const PixelBrushMath = preload("res://scripts/maps/painter/pixel_brush_math.gd")
const PixelBrushEngine = preload("res://scripts/maps/painter/pixel_brush_engine.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const LAYERED_SHADER: Shader = preload("res://shaders/object_paint_layered.gdshader")

var _tmp_files: Array[String] = []
var _cleanup_nodes: Array[Node] = []


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	for fp in _tmp_files:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_painter_cube(scale_v: Vector3 = Vector3(2.0, 2.0, 2.0)) -> Dictionary:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = scale_v * 2.0
	mi.mesh = bm
	n.add_child(mi)
	var obj := {
		"type": "block",
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [scale_v.x, scale_v.y, scale_v.z],
		"color": [0.55, 0.58, 0.62, 1.0],
		"tex": 0,
	}
	var pp := PixelPainter.new()
	root.add_child(pp)
	pp.setup(n, obj)
	_cleanup_nodes.append(pp)
	_cleanup_nodes.append(n)
	return {"pp": pp, "node": n, "obj": obj}


func _find_texel_on_face(td: Dictionary, target_nrm: Vector3, offset_tangent: Vector3 = Vector3.ZERO) -> Dictionary:
	var t_pos: PackedVector3Array = td["texel_pos"]
	var t_nrm: PackedVector3Array = td["texel_nrm"]
	var t_coords: PackedInt32Array = td["texel_coords"]
	var best_idx := -1
	var best_score := 999999.0
	var dir_n := target_nrm.normalized()
	for i in range(t_pos.size()):
		if t_nrm[i].dot(dir_n) < 0.92:
			continue
		var p := t_pos[i]
		var tang := p - dir_n * p.dot(dir_n)
		var d2 := tang.distance_squared_to(offset_tangent)
		if d2 < best_score:
			best_score = d2
			best_idx = i
	if best_idx < 0:
		return {"ok": false}
	return {
		"ok": true,
		"pos": t_pos[best_idx],
		"nrm": t_nrm[best_idx],
		"px": t_coords[best_idx * 2],
		"py": t_coords[best_idx * 2 + 1],
	}


func _count_face_alpha_pixels(img: Image, rect: Rect2i, min_a: float = 0.02, max_a: float = 1.01) -> int:
	var cnt := 0
	var x1 := mini(img.get_width(), rect.position.x + rect.size.x)
	var y1 := mini(img.get_height(), rect.position.y + rect.size.y)
	for y in range(maxi(0, rect.position.y), y1):
		for x in range(maxi(0, rect.position.x), x1):
			var a := img.get_pixel(x, y).a
			if a >= min_a and a <= max_a:
				cnt += 1
	return cnt


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   STAGE 2 PAINT SHOP VERIFICATION")
	print("=".repeat(60))

	# 1. Ресурсы и математика
	print("\n--- Test 1: Shader, PixelBrushMath (SDF, spray, 15-deg snap, glow size) ---")
	if not _check(LAYERED_SHADER != null, "object_paint_layered.gdshader must load"):
		return
	var sn45 := PixelBrushMath.snap_2d_angle_15(Vector2.from_angle(deg_to_rad(42.0)) * 10.0)
	if not _check(absf(sn45.angle() - deg_to_rad(45.0)) < 0.002 and absf(sn45.length() - 10.0) < 0.01, "snap_2d_angle_15 must snap 42 deg -> 45 deg"):
		return
	var sn15 := PixelBrushMath.snap_2d_angle_15(Vector2.from_angle(deg_to_rad(17.0)) * 8.0)
	if not _check(absf(sn15.angle() - deg_to_rad(15.0)) < 0.002, "snap_2d_angle_15 must snap 17 deg -> 15 deg"):
		return
	if not _check(PixelBrushMath.calc_glow_size(512, 512) == Vector2i(128, 128), "Glow size for 512x512 must be 128x128"):
		return
	var w_smooth_mid := PixelBrushMath.compute_brush_weight(0.0, 0.0, 12, 1, true)
	var w_smooth_edge := PixelBrushMath.compute_brush_weight(6.1, 0.0, 12, 1, true)
	if not _check(w_smooth_mid > 0.95 and w_smooth_edge > 0.02 and w_smooth_edge < 0.9, "Smooth brush weight must have soft anti-aliased edge (mid=%.2f edge=%.2f)" % [w_smooth_mid, w_smooth_edge]):
		return
	print("✅ Test 1 PASS: Shader and PixelBrushMath verified")

	# 2. Маркер + переключатель Гладкий / Пиксель-арт
	print("\n--- Test 2: Marker & Smooth / Pixel-Art toggle ---")
	var ctx := _make_painter_cube(Vector3(1.5, 1.5, 1.5))
	var pp: PixelPainter = ctx["pp"]
	await process_frame
	if not _check(pp._targets.size() == 1, "Painter must create 1 target"):
		return
	var td0: Dictionary = pp._targets[0]
	var im0: Image = td0["img"]
	var rects: Array = td0["box_layout"]["rects"]
	# В box_layout: 0=+Y, 1=-Y, 2=+Z, 3=-Z, 4=-X, 5=+X
	var hit_pz := _find_texel_on_face(td0, Vector3.BACK)
	if not _check(bool(hit_pz.get("ok", false)), "Must find texel on +Z face"):
		return
	pp._set_tool(pp.TOOL.PEN)
	pp._set_brush_shape(pp.BRUSH_SHAPE.CIRCLE)
	pp._set_brush_size(12)
	pp._set_edge_smooth(true)
	pp._set_hover_basis(hit_pz["pos"], hit_pz["nrm"])
	pp._apply_brush(hit_pz["px"], hit_pz["py"], Color(0.95, 0.2, 0.15, 1.0), false)

	var p_mat: ShaderMaterial = td0["prev_mat"] as ShaderMaterial
	if not _check(p_mat != null and p_mat.get_shader_parameter("paint_use_nearest") == false and td0["paint_filter"] == "linear", "Smooth mode must use linear filter"):
		return
	var opaque_cnt := _count_face_alpha_pixels(im0, rects[2], 0.95, 1.01)
	var aa_cnt := _count_face_alpha_pixels(im0, rects[2], 0.05, 0.92)
	if not _check(opaque_cnt >= 20 and aa_cnt >= 4, "Smooth circle stroke must produce opaque center (%d) and AA edge pixels (%d)" % [opaque_cnt, aa_cnt]):
		return

	# Переключение в Пиксель-арт в 1 клик
	pp._set_edge_smooth(false)
	if not _check(p_mat.get_shader_parameter("paint_use_nearest") == true and td0["paint_filter"] == "nearest", "Pixel-art mode must set paint_use_nearest=true"):
		return
	var hit_px := _find_texel_on_face(td0, Vector3.RIGHT)
	pp._set_hover_basis(hit_px["pos"], hit_px["nrm"])
	pp._apply_brush(hit_px["px"], hit_px["py"], Color(0.2, 0.85, 0.95, 1.0), false)
	var pix_opaque := _count_face_alpha_pixels(im0, rects[5], 0.98, 1.01)
	var pix_semi := _count_face_alpha_pixels(im0, rects[5], 0.02, 0.95)
	if not _check(pix_opaque >= 20 and pix_semi == 0, "Pixel-art mode must produce crisp binary alpha (opaque=%d, semi=%d)" % [pix_opaque, pix_semi]):
		return
	print("✅ Test 2 PASS: Marker & Smooth/Pixel-Art toggle verified")

	# 3. Спрей (Баллончик)
	print("\n--- Test 3: Spray tool ---")
	pp._set_edge_smooth(true)
	pp._set_tool(pp.TOOL.SPRAY)
	pp._set_brush_size(18)
	var hit_py := _find_texel_on_face(td0, Vector3.UP)
	pp._set_hover_basis(hit_py["pos"], hit_py["nrm"])
	pp._apply_brush(hit_py["px"], hit_py["py"], Color(0.2, 0.95, 0.2, 1.0), false)
	var spray_semi1 := _count_face_alpha_pixels(im0, rects[0], 0.02, 0.92)
	var spray_any1 := _count_face_alpha_pixels(im0, rects[0], 0.02, 1.01)
	for _k in range(4):
		pp._apply_brush(hit_py["px"], hit_py["py"], Color(0.2, 0.95, 0.2, 1.0), false)
	var spray_any2 := _count_face_alpha_pixels(im0, rects[0], 0.02, 1.01)
	if not _check(spray_semi1 >= 5 and spray_any1 >= 10 and spray_any2 >= spray_any1, "Spray must deposit soft scattered mist and build up density (%d -> %d, semi=%d)" % [spray_any1, spray_any2, spray_semi1]):
		return
	print("✅ Test 3 PASS: Spray tool verified")

	# 4. Фигуры (Прямоугольник, Линия, Круг), привязка, превью + отмена
	print("\n--- Test 4: Shapes (Rect, Line, Circle), preview & cancel ---")
	pp._clear_texture()
	pp._set_edge_smooth(true)
	var mi0: MeshInstance3D = td0["mesh_instance"]
	var hit_top := _find_texel_on_face(td0, Vector3.UP, Vector3(-0.7, 0.0, -0.7))
	var s_piv := mi0.transform * (hit_top["pos"] as Vector3)
	var n_piv := (mi0.transform.basis * (hit_top["nrm"] as Vector3)).normalized()
	var t_piv := Vector3.RIGHT
	var b_piv := Vector3.BACK
	var e_piv := s_piv + Vector3(1.4, 0.0, 1.4)

	# Контур синего прямоугольника (граница для теста Flood Fill!)
	var ok_rect := PixelBrushEngine.apply_shape(
		pp._targets, PixelBrushEngine.SHAPE_RECT,
		s_piv, e_piv, n_piv, t_piv, b_piv,
		Color(0.1, 0.25, 0.95, 1.0), 3, false, false, true, false
	)
	if not _check(ok_rect and _count_face_alpha_pixels(im0, rects[0], 0.9, 1.01) >= 40, "Outlined rectangle must draw border on +Y"):
		return
	var top_rect_pix := _count_face_alpha_pixels(im0, rects[0], 0.9, 1.01)

	# Проверка заливки внутри контура синего прямоугольника + отсутствие протечек на соседа (-Y)
	var ctr_hit := _find_texel_on_face(td0, Vector3.UP, Vector3(0.0, 0.0, 0.0))
	var t0_ff := Time.get_ticks_usec()
	var ok_ff := PixelBrushEngine.apply_flood_fill(
		pp._targets, 0, ctr_hit["px"], ctr_hit["py"],
		Color(0.95, 0.75, 0.1, 1.0), 0.15, false,
		true, ctr_hit["pos"], ctr_hit["nrm"]
	)
	var ff_ms := float(Time.get_ticks_usec() - t0_ff) / 1000.0
	var after_ff_top := _count_face_alpha_pixels(im0, rects[0], 0.9, 1.01)
	var leak_bottom := _count_face_alpha_pixels(im0, rects[1], 0.05, 1.01)
	if not _check(ok_ff and after_ff_top > top_rect_pix + 150 and leak_bottom == 0, "Flood fill must fill interior (%d -> %d) without leaking to -Y (%d)" % [top_rect_pix, after_ff_top, leak_bottom]):
		return
	if not _check(ff_ms < 250.0, "Flood fill too slow: %.1f ms" % ff_ms):
		return

	# Проверка отмены живого превью фигуры (восстанавливает холст и не оставляет Undo-шага)
	var before_cancel_snap := im0.duplicate() as Image
	var undo_len_before := pp._multi_undo_stack.size()
	pp._set_tool(pp.TOOL.SHAPE)
	pp._set_shape_kind(pp.SHAPE_KIND.CIRCLE)
	pp._push_undo_step()
	pp._shape_base_imgs = [before_cancel_snap.duplicate()]
	pp._shape_base_glows = [null]
	pp._shape_base_modified = [true]
	pp._shape_base_undo_dirty = [true]
	pp._shape_dragging = true
	PixelBrushEngine.apply_shape(
		pp._targets, PixelBrushEngine.SHAPE_CIRCLE,
		s_piv, e_piv, n_piv, t_piv, b_piv,
		Color.RED, 4, true, true, false, false,
		false, false, false, Vector3.ZERO, pp._shape_base_imgs, pp._shape_base_glows
	)
	pp._cancel_shape_drag()
	if not _check(im0.get_data() == before_cancel_snap.get_data() and pp._multi_undo_stack.size() == undo_len_before, "Cancel shape drag must restore exact image and pop preview undo step"):
		return

	# Проверка Линии (с привязкой угла) и закрашенного Круга
	pp._clear_texture()
	var ctr_piv := mi0.transform * (ctr_hit["pos"] as Vector3)
	var ok_line := PixelBrushEngine.apply_shape(
		pp._targets, PixelBrushEngine.SHAPE_LINE,
		ctr_piv, ctr_piv + Vector3(1.1, 0.0, 0.1), n_piv, t_piv, b_piv,
		Color.WHITE, 4, false, true, true, false
	)
	var line_cnt := _count_face_alpha_pixels(im0, rects[0], 0.8, 1.01)
	var ok_circ := PixelBrushEngine.apply_shape(
		pp._targets, PixelBrushEngine.SHAPE_CIRCLE,
		ctr_piv, ctr_piv + Vector3(0.5, 0.0, 0.0), n_piv, t_piv, b_piv,
		Color.GREEN, 3, true, true, false, false
	)
	var circ_cnt := _count_face_alpha_pixels(im0, rects[0], 0.8, 1.01)
	if not _check(ok_line and line_cnt >= 15 and ok_circ and circ_cnt > line_cnt + 20, "Line and filled circle shapes must draw expected pixels (line=%d, total=%d)" % [line_cnt, circ_cnt]):
		return
	print("✅ Test 4 PASS: Shapes (Rect, Line, Circle), Flood Fill (%.1f ms) and cancel preview verified" % ff_ms)

	# 5. Градиент
	print("\n--- Test 5: Gradient tool ---")
	pp._clear_texture()
	var grad_a := ctr_piv + Vector3(-1.2, 0.0, 0.0)
	var grad_b := ctr_piv + Vector3(1.2, 0.0, 0.0)
	var ok_grad := PixelBrushEngine.apply_gradient(
		pp._targets, grad_a, grad_b, n_piv,
		Color(1.0, 0.0, 0.0, 1.0), Color(0.0, 0.0, 1.0, 1.0), false
	)
	var hit_left_side := _find_texel_on_face(td0, Vector3.UP, Vector3(-1.0, 0.0, 0.0))
	var hit_right_side := _find_texel_on_face(td0, Vector3.UP, Vector3(1.0, 0.0, 0.0))
	var c_l := im0.get_pixel(hit_left_side["px"], hit_left_side["py"])
	var c_r := im0.get_pixel(hit_right_side["px"], hit_right_side["py"])
	if not _check(ok_grad and c_l.r > 0.85 and c_l.b < 0.15 and c_r.b > 0.85 and c_r.r < 0.15, "Gradient must blend smoothly from red (%s) to blue (%s)" % [str(c_l), str(c_r)]):
		return
	print("✅ Test 5 PASS: Gradient tool verified")

	# 6. Симметрия X / Y / Z
	print("\n--- Test 6: Symmetry (X / Y / Z) ---")
	pp._clear_texture()
	pp._set_tool(pp.TOOL.PEN)
	pp._set_brush_size(8)
	pp._set_symmetry(true, false, false)
	var h_rx := _find_texel_on_face(td0, Vector3.RIGHT)
	pp._set_hover_basis(h_rx["pos"], h_rx["nrm"])
	pp._apply_brush(h_rx["px"], h_rx["py"], Color.MAGENTA, false)
	var cnt_px := _count_face_alpha_pixels(im0, rects[5], 0.5, 1.01)
	var cnt_nx := _count_face_alpha_pixels(im0, rects[4], 0.5, 1.01)
	if not _check(cnt_px >= 10 and cnt_nx >= 10, "Symmetry X must mirror +X (%d) onto -X (%d)" % [cnt_px, cnt_nx]):
		return

	pp._set_symmetry(false, true, false)
	var h_ty := _find_texel_on_face(td0, Vector3.UP)
	pp._set_hover_basis(h_ty["pos"], h_ty["nrm"])
	pp._apply_brush(h_ty["px"], h_ty["py"], Color.CYAN, false)
	var cnt_py := _count_face_alpha_pixels(im0, rects[0], 0.5, 1.01)
	var cnt_ny := _count_face_alpha_pixels(im0, rects[1], 0.5, 1.01)
	if not _check(cnt_py >= 10 and cnt_ny >= 10, "Symmetry Y must mirror +Y (%d) onto -Y (%d)" % [cnt_py, cnt_ny]):
		return

	pp._set_symmetry(false, false, true)
	var h_fz := _find_texel_on_face(td0, Vector3.BACK)
	pp._set_hover_basis(h_fz["pos"], h_fz["nrm"])
	pp._apply_brush(h_fz["px"], h_fz["py"], Color.GREEN, false)
	var cnt_pz := _count_face_alpha_pixels(im0, rects[2], 0.5, 1.01)
	var cnt_nz := _count_face_alpha_pixels(im0, rects[3], 0.5, 1.01)
	if not _check(cnt_pz >= 10 and cnt_nz >= 10, "Symmetry Z must mirror +Z (%d) onto -Z (%d)" % [cnt_pz, cnt_nz]):
		return
	pp._set_symmetry(false, false, false)
	print("✅ Test 6 PASS: Symmetry X/Y/Z verified")

	# 7. Неон-краска, Ластик, CoW Undo/Redo для неона, WebP 1/4 R8, кэш, бюджет и .obimap roundtrip
	print("\n--- Test 7: Neon paint, Eraser, Glow Undo/Redo, Shader Cache & .obimap roundtrip ---")
	pp._clear_texture()
	pp._multi_undo_stack.clear()
	pp._multi_redo_stack.clear()
	pp._multi_glow_undo_stack.clear()
	pp._multi_glow_redo_stack.clear()
	td0["last_snapshot"] = null
	td0["last_glow_snapshot"] = null
	td0["undo_dirty"] = true
	td0["glow_undo_dirty"] = true

	# Шаг А: обычный мазок (неона нет)
	pp._push_undo_step()
	pp._set_brush_neon(false)
	pp._set_brush_size(8)
	pp._set_hover_basis(h_fz["pos"], h_fz["nrm"])
	pp._apply_brush(h_fz["px"], h_fz["py"], Color.ORANGE, false)
	if not _check(pp._multi_undo_stack.size() == 1 and (pp._multi_undo_stack[0][0] is Image), "_multi_undo_stack must preserve Image items"):
		return
	if not _check(not bool(td0.get("has_neon", false)), "Regular stroke must not allocate neon mask"):
		return

	# Шаг Б: неоновый мазок
	pp._push_undo_step()
	pp._set_brush_neon(true)
	pp._set_hover_basis(h_ty["pos"], h_ty["nrm"])
	pp._apply_brush(h_ty["px"], h_ty["py"], Color(0.65, 1.0, 0.1, 1.0), false)
	var gim0: Image = td0.get("glow_img") as Image
	if not _check(bool(td0.get("has_neon", false)) and gim0 != null and gim0.get_format() == Image.FORMAT_R8, "Neon stroke must create FORMAT_R8 glow_img"):
		return
	var exp_gs := PixelBrushMath.calc_glow_size(im0.get_width(), im0.get_height())
	if not _check(gim0.get_size() == exp_gs and p_mat.get_shader_parameter("paint_glow_tex") != null, "Glow image must be 1/4 resolution (%s) and bound to preview shader" % str(exp_gs)):
		return
	if not _check(CustomMapIO.has_any_neon_pixels(gim0), "Neon glow_img must contain non-zero glow pixels"):
		return

	# Undo / Redo для Неона
	pp._do_undo()
	if not _check(not bool(td0.get("has_neon", false)) and not CustomMapIO.has_any_neon_pixels(td0.get("glow_img") as Image), "Undo must clear neon mask back to non-neon state"):
		return
	pp._do_redo()
	if not _check(bool(td0.get("has_neon", false)) and CustomMapIO.has_any_neon_pixels(td0.get("glow_img") as Image), "Redo must restore neon mask"):
		return

	# Кодирование WebP R8 и проверка веса
	var glow_b64 := CustomMapIO.encode_paint_glow_image(gim0)
	var glow_bytes := Marshalls.base64_to_raw(glow_b64).size()
	if not _check(not glow_b64.is_empty() and glow_bytes <= 8192, "Encoded paint_glow_webp must be compact WebP (got %d bytes)" % glow_bytes):
		return
	var dec_glow := CustomMapIO.decode_paint_glow_image_bytes(Marshalls.base64_to_raw(glow_b64))
	if not _check(dec_glow != null and dec_glow.get_format() == Image.FORMAT_R8 and CustomMapIO.has_any_neon_pixels(dec_glow), "Decoded glow mask must be FORMAT_R8 with neon pixels"):
		return

	# Ластик стирает и цвет, и Неон-маску!
	pp._set_tool(pp.TOOL.ERASER)
	pp._set_brush_size(24)
	pp._set_hover_basis(h_ty["pos"], h_ty["nrm"])
	pp._apply_brush(h_ty["px"], h_ty["py"], Color(0, 0, 0, 0), false)
	if not _check(not CustomMapIO.has_any_neon_pixels(td0.get("glow_img") as Image), "Eraser must wipe neon glow mask"):
		return
	if not _check(CustomMapIO.encode_paint_glow_image(td0.get("glow_img") as Image).is_empty(), "Empty glow mask must encode to empty string (0 bytes in .obimap)"):
		return

	# Проверка единого шейдера, кэша (shared ShaderMaterial), бюджета и roundtrip .obimap
	var paint_enc := CustomMapIO.encode_paint_image(im0, "linear")
	var obj_neon := {
		"type": "block",
		"pos": [0.0, 2.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.5, 1.5, 1.5],
		"color": [0.5, 0.5, 0.5, 1.0],
		"tex": 0,
		"paint_webp": str(paint_enc.get("b64", "")),
		"paint_glow_webp": glow_b64,
		"paint_filter": "linear",
		"paint_layered": true,
		"paint_v": 4,
		"paint_box": true,
	}
	var obj_plain := obj_neon.duplicate(true)
	obj_plain.erase("paint_glow_webp")

	var sm_neon_a := CustomMapIO.get_cached_layered_paint_material(obj_neon, Color.WHITE, false, true)
	var sm_neon_b := CustomMapIO.get_cached_layered_paint_material(obj_neon.duplicate(true), Color.WHITE, false, true)
	var sm_plain := CustomMapIO.get_cached_layered_paint_material(obj_plain, Color.WHITE, false, true)
	if not _check(sm_neon_a != null and sm_neon_a.shader == LAYERED_SHADER and sm_neon_a.next_pass == null, "Neon object must use single-pass layered shader without next_pass"):
		return
	if not _check(sm_neon_a == sm_neon_b, "Two copies with identical neon paint must share cached ShaderMaterial"):
		return
	if not _check(sm_neon_a != sm_plain, "Neon and non-neon materials must not collide in cache"):
		return
	if not _check(sm_neon_a.get_shader_parameter("paint_glow_tex") != null and sm_plain.get_shader_parameter("paint_glow_tex") == null, "Non-neon material must rely on hint_default_black without texture binding"):
		return

	var map_data := CustomMapIO.new_map("stage2_neon_test", "TestUser")
	map_data["objects"] = [obj_neon, obj_neon.duplicate(true)]
	map_data["textures"] = {}
	map_data["parts"] = {}
	map_data["decals"] = []
	var budget := CustomMapIO.calc_media_budget(map_data)
	var p_raw := Marshalls.base64_to_raw(str(obj_neon["paint_webp"])).size()
	if not _check(int(budget.get("paint_bytes", 0)) == p_raw + glow_bytes, "calc_media_budget must count unique paint_webp + paint_glow_webp (%d vs %d)" % [int(budget.get("paint_bytes", 0)), p_raw + glow_bytes]):
		return

	var tmp_path := "user://test_stage2_paint_shop_tmp.obimap"
	_tmp_files.append(tmp_path)
	if not _check(CustomMapIO.write_map(tmp_path, map_data), "write_map must succeed"):
		return
	var loaded := CustomMapIO.read_map(tmp_path)
	var loaded_objs: Array = loaded.get("objects", [])
	if not _check(loaded_objs.size() == 2 and str((loaded_objs[0] as Dictionary).get("paint_glow_webp", "")) == glow_b64, "load_map must roundtrip paint_glow_webp identically"):
		return
	print("✅ Test 7 PASS: Neon paint, Eraser, Glow Undo/Redo, cache, budget & roundtrip verified")

	# 8. Быстрый прогон 512x512 (Flood Fill + Фигура без фризов)
	print("\n--- Test 8: 512px canvas speed check (Flood Fill & Shape) ---")
	var ctx_big := _make_painter_cube(Vector3(4.0, 4.0, 4.0))
	var pp_big: PixelPainter = ctx_big["pp"]
	await process_frame
	var td_big: Dictionary = pp_big._targets[0]
	var big_im: Image = td_big["img"]
	var big_hit := _find_texel_on_face(td_big, Vector3.UP)
	var big_mi: MeshInstance3D = td_big["mesh_instance"]
	var big_piv := big_mi.transform * (big_hit["pos"] as Vector3)
	var t_shape0 := Time.get_ticks_usec()
	PixelBrushEngine.apply_shape(
		pp_big._targets, PixelBrushEngine.SHAPE_RECT,
		big_piv - Vector3(1.5, 0.0, 1.5), big_piv + Vector3(1.5, 0.0, 1.5),
		Vector3.UP, Vector3.RIGHT, Vector3.BACK,
		Color.YELLOW, 4, false, true, false, true
	)
	var shape_ms := float(Time.get_ticks_usec() - t_shape0) / 1000.0
	var t_ff0 := Time.get_ticks_usec()
	PixelBrushEngine.apply_flood_fill(
		pp_big._targets, 0, big_hit["px"], big_hit["py"],
		Color.TEAL, 0.15, true, true, big_hit["pos"], big_hit["nrm"]
	)
	var big_ff_ms := float(Time.get_ticks_usec() - t_ff0) / 1000.0
	if not _check(big_im.get_width() >= 384 and shape_ms < 400.0 and big_ff_ms < 400.0, "512-tier Shape (%.1f ms) & Flood Fill (%.1f ms) must run smoothly on %dx%d" % [shape_ms, big_ff_ms, big_im.get_width(), big_im.get_height()]):
		return
	print("✅ Test 8 PASS: %dx%d canvas Shape (%.1f ms) & Flood Fill (%.1f ms) OK" % [big_im.get_width(), big_im.get_height(), shape_ms, big_ff_ms])

	# 9. Память объекта между выходами/заходами (_session_history: Ctrl+Z / Ctrl+Y после Save & Reopen)
	print("\n--- Test 9: Session history across Save & Reopen + clear_session_history ---")
	PixelPainter.clear_session_history()
	var sess_node := Node3D.new()
	var sess_mi := MeshInstance3D.new()
	var sess_bm := BoxMesh.new()
	sess_bm.size = Vector3(3.0, 3.0, 3.0)
	sess_mi.mesh = sess_bm
	sess_node.add_child(sess_mi)
	_cleanup_nodes.append(sess_node)
	var sess_obj := {
		"type": "block",
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.5, 1.5, 1.5],
		"color": [0.5, 0.5, 0.5, 1.0],
		"tex": 0,
	}

	var pp1 := PixelPainter.new()
	root.add_child(pp1)
	pp1.setup(sess_node, sess_obj)
	await process_frame
	var s_td1: Dictionary = pp1._targets[0]
	var s_hit1 := _find_texel_on_face(s_td1, Vector3.BACK)
	var s_hit2 := _find_texel_on_face(s_td1, Vector3.UP)

	# Шаг 1: обычный мазок, Шаг 2: неоновый мазок
	pp1._push_undo_step()
	pp1._set_brush_neon(false)
	pp1._set_brush_size(6)
	pp1._set_hover_basis(s_hit1["pos"], s_hit1["nrm"])
	pp1._apply_brush(s_hit1["px"], s_hit1["py"], Color.ORANGE, false)

	pp1._push_undo_step()
	pp1._set_brush_neon(true)
	pp1._set_hover_basis(s_hit2["pos"], s_hit2["nrm"])
	pp1._apply_brush(s_hit2["px"], s_hit2["py"], Color(0.7, 1.0, 0.1, 1.0), false)

	var saved_res: Array = []
	pp1.multi_applied.connect(func(res: Array):
		saved_res.assign(res)
	)
	pp1._on_save_pressed()
	await process_frame
	if not _check(saved_res.size() == 1, "pp1 save must emit 1 result"):
		return
	var r_item: Dictionary = saved_res[0]
	if str(r_item.get("paint_key", "")) == "paint_webp":
		sess_obj["paint_webp"] = str(r_item.get("paint_webp", ""))
	else:
		sess_obj["paint_png"] = str(r_item.get("png", ""))
	var sg_b64 := str(r_item.get("paint_glow_webp", ""))
	if not sg_b64.is_empty():
		sess_obj["paint_glow_webp"] = sg_b64
	sess_obj["paint_filter"] = str(r_item.get("paint_filter", "linear"))
	sess_obj["paint_layered"] = true
	sess_obj["paint_v"] = 4

	# Открываем этот же объект повторно в новом окне покраски pp2
	var pp2 := PixelPainter.new()
	root.add_child(pp2)
	pp2.setup(sess_node, sess_obj)
	_cleanup_nodes.append(pp2)
	await process_frame
	if not _check(pp2._multi_undo_stack.size() == 2 and pp2._multi_glow_undo_stack.size() == 2, "Reopened painter must restore 2 undo steps (got %d)" % pp2._multi_undo_stack.size()):
		return
	var s_td2: Dictionary = pp2._targets[0]
	var s_rects2: Array = s_td2["box_layout"]["rects"]
	if not _check(CustomMapIO.has_any_neon_pixels(s_td2.get("glow_img") as Image), "Reopened object must initially have neon pixels"):
		return

	# Первый Ctrl+Z: откатывает неоновый мазок, но оставляет первый мазок
	pp2._do_undo()
	if not _check(not bool(s_td2.get("has_neon", false)) and not CustomMapIO.has_any_neon_pixels(s_td2.get("glow_img") as Image), "First Ctrl+Z after reopen must remove neon stroke"):
		return
	if not _check(_count_face_alpha_pixels(s_td2["img"] as Image, s_rects2[2], 0.5, 1.01) >= 8, "First Ctrl+Z must preserve earlier stroke on +Z"):
		return

	# Второй Ctrl+Z: полностью очищает холст
	pp2._do_undo()
	if not _check(_count_face_alpha_pixels(s_td2["img"] as Image, s_rects2[2], 0.05, 1.01) == 0, "Second Ctrl+Z after reopen must wipe first stroke"):
		return

	# Два Ctrl+Y (Redo): восстанавливают оба мазка и неон
	pp2._do_redo()
	pp2._do_redo()
	if not _check(bool(s_td2.get("has_neon", false)) and CustomMapIO.has_any_neon_pixels(s_td2.get("glow_img") as Image), "Ctrl+Y after reopen must restore strokes and neon"):
		return

	# Проверка очистки памяти при выходе из редактора карт
	PixelPainter.clear_session_history()
	var pp3 := PixelPainter.new()
	root.add_child(pp3)
	pp3.setup(sess_node, sess_obj)
	_cleanup_nodes.append(pp3)
	await process_frame
	if not _check(pp3._multi_undo_stack.is_empty(), "clear_session_history() must wipe stored undo stack"):
		return
	print("✅ Test 9 PASS: Session history across Save & Reopen + clear_session_history verified")

	print("\n" + "=".repeat(60))
	print("✅ ALL STAGE 2 PAINT SHOP TESTS PASSED!")
	print("=".repeat(60))
	_cleanup()
	quit(0)
