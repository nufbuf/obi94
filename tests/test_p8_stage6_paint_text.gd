extends SceneTree

# ==============================================================================
# test_p8_stage6_paint_text.gd: Проверка Этапа 7 плана P8 (Инструмент «Текст»)
#   - PixelTextRenderer: CPU-рендер кириллицы/латиницы, многострочности, 4 стилей
#     и обводки в --headless (и null на пустом тексте)
#   - Интеграция в Цех покраски (кнопка в левой панели Краски, не в _top_panel)
#   - Focus-guard в TextEdit (E, B, N, T не срабатывают как хоткеи)
#   - Живое обновление текста, шрифта и обводки без сброса гизмо (pos/rot/scale)
#   - Впекание текста с неоном + HD и откат/повтор через Ctrl+Z / Ctrl+Y
#   - Вёрстка 1366x768 и 1920x1080 без переполнения _top_panel
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const PixelTextRenderer = preload("res://scripts/maps/painter/pixel_text_renderer.gd")

var _cleanup_nodes: Array[Node] = []


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	PixelTextRenderer.clear_caches()
	PixelPainter.clear_session_history()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_obj_node(type_name: String, scale_v: Vector3) -> Dictionary:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = CustomMapIO.make_mesh(type_name, scale_v)
	n.add_child(mi)
	var obj := {
		"type": type_name,
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [scale_v.x, scale_v.y, scale_v.z],
		"color": [0.65, 0.68, 0.72, 1.0],
		"tex": 0,
	}
	_cleanup_nodes.append(n)
	return {"node": n, "obj": obj}


func _count_painted_pixels(im: Image) -> int:
	if im == null:
		return 0
	var cnt := 0
	for y in range(0, im.get_height(), 2):
		for x in range(0, im.get_width(), 2):
			if im.get_pixel(x, y).a > 0.05:
				cnt += 1
	return cnt


func _count_color_pixels(im: Image, target: Color, tol: float = 0.25) -> int:
	if im == null:
		return 0
	var cnt := 0
	for y in range(0, im.get_height(), 2):
		for x in range(0, im.get_width(), 2):
			var p := im.get_pixel(x, y)
			if p.a > 0.5 and absf(p.r - target.r) < tol and absf(p.g - target.g) < tol and absf(p.b - target.b) < tol:
				cnt += 1
	return cnt


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   P8 STAGE 7 VERIFICATION (PAINT SHOP TEXT TOOL)")
	print("=".repeat(60))

	# ------------------------------------------------------------------
	# Test 1: PixelTextRenderer CPU headless (кириллица, обводка, 4 стиля)
	# ------------------------------------------------------------------
	print("\n--- Test 1: PixelTextRenderer CPU headless rendering ---")
	var fill_col := Color(0.95, 0.15, 0.15, 1.0)
	var out_col := Color(0.15, 0.90, 0.25, 1.0)
	for style_i in range(4):
		var im := PixelTextRenderer.render_text("Привет\nOBI94!", {
			"font_style": style_i,
			"font_size": 72,
			"text_color": fill_col,
			"outline_size": 5,
			"outline_color": out_col,
			"align": HORIZONTAL_ALIGNMENT_CENTER,
		})
		if not _check(im != null and not im.is_empty() and im.get_format() == Image.FORMAT_RGBA8, "Style %d must produce valid RGBA8 image" % style_i):
			return
		if not _check(_count_color_pixels(im, fill_col) > 50, "Style %d must render fill pixels" % style_i):
			return
		if not _check(_count_color_pixels(im, out_col) > 50, "Style %d must render outline pixels" % style_i):
			return
	if not _check(PixelTextRenderer.render_text("   \n  ", {}) == null, "Whitespace-only text must return null"):
		return
	print("✅ Test 1 PASS: CPU text renderer verified for all 4 styles & Cyrillic")

	# ------------------------------------------------------------------
	# Test 2: UI в 1366x768 и 1920x1080, кнопка Текст в левой панели, фокус-гуард
	# ------------------------------------------------------------------
	print("\n--- Test 2: Layout 1366x768 / 1920x1080, Text button, focus-guard ---")
	var host := Control.new()
	host.size = Vector2(1366.0, 768.0)
	root.add_child(host)
	_cleanup_nodes.append(host)

	var b0 := _make_obj_node("block", Vector3(2.0, 2.0, 2.0))
	var pp := PixelPainter.new()
	host.add_child(pp)
	pp.setup_multi([b0["node"]], [b0["obj"]], {"textures": {}, "objects": [b0["obj"]], "decals": []})
	_cleanup_nodes.append(pp)
	await process_frame

	if not _check(pp._btn_text != null and pp._btn_text.is_inside_tree(), "Text tool button must exist in Paint tab"):
		return
	if not _check(pp._top_panel != null and pp._top_panel.size.x <= 1366.5, "Top panel must fit 1366px"):
		return
	var top_hb := pp._top_panel.get_child(0) as HBoxContainer
	if top_hb != null:
		for c in top_hb.get_children():
			if c is Control and (c as Control).visible:
				var c_ctrl := c as Control
				if not _check(c_ctrl.position.x + c_ctrl.size.x <= top_hb.size.x + 2.0, "Top header item overflows 1366px: %s" % c_ctrl.name):
					return
	if not _check(pp._vp_frame.size.x >= 1366.0 * 0.65, "3D viewport must stay >=65%% width on 1366x768"):
		return

	host.size = Vector2(1920.0, 1080.0)
	await process_frame
	if not _check(pp._top_panel.size.x <= 1920.5 and pp._vp_frame.size.x >= 1920.0 * 0.70, "1920x1080 layout check failed"):
		return
	host.size = Vector2(1366.0, 768.0)
	await process_frame

	# Запуск через хоткей KEY_T (без фокуса)
	pp._set_tool(pp.TOOL.PEN)
	var ev_t := InputEventKey.new()
	ev_t.keycode = KEY_T
	ev_t.pressed = true
	pp._input(ev_t)
	if not _check(pp._overlay_active and pp._overlay_is_text, "Hotkey T outside overlay must launch Text mode"):
		return

	var text_card := pp._overlay_panel_refs.get("text_card") as Control
	var text_edit := pp._overlay_panel_refs.get("text_edit") as TextEdit
	if not _check(text_card != null and text_card.visible and text_edit != null, "Text controls card must be visible in Text mode"):
		return

	# Focus-guard: пока фокус в TextEdit, хоткеи E, B, N, T не должны срабатывать
	text_edit.grab_focus()
	await process_frame
	var tile_before := pp._overlay_tile
	var neon_before := pp._brush_neon
	for kc in [KEY_E, KEY_B, KEY_N, KEY_T]:
		var kev := InputEventKey.new()
		kev.keycode = kc
		kev.pressed = true
		pp._input(kev)
	if not _check(pp._current_tool == pp.TOOL.PEN and pp._overlay_tile == tile_before and pp._brush_neon == neon_before, "Focus in TextEdit must block E/B/N/T hotkeys"):
		return
	text_edit.release_focus()
	print("✅ Test 2 PASS: Layout 1366x768/1920x1080, hotkey T & TextEdit focus-guard OK")

	# ------------------------------------------------------------------
	# Test 3: Живое обновление текста без сброса гизмо + впекание с неоном + Undo/Redo
	# ------------------------------------------------------------------
	print("\n--- Test 3: Live text update preserves gizmo, neon HD bake & Undo/Redo ---")
	pp._overlay_offset = Vector2(0.25, -0.15)
	pp._overlay_rot = 33.0
	pp._overlay_scale_all = 1.45
	pp._update_overlay_preview()

	text_edit.text = "КИРИЛЛИЦА\nDRONE 94"
	text_edit.text_changed.emit()
	var fbtns: Array = pp._overlay_panel_refs.get("text_font_btns", [])
	if fbtns.size() > 1:
		(fbtns[1] as Button).pressed.emit()
	var out_sl := pp._overlay_panel_refs.get("text_outline_slider") as HSlider
	if out_sl != null:
		out_sl.value = 7.0
	var tcol_btn := pp._overlay_panel_refs.get("text_color_btn") as ColorPickerButton
	if tcol_btn != null:
		tcol_btn.color = Color(0.2, 0.9, 1.0, 1.0)
		tcol_btn.color_changed.emit(tcol_btn.color)

	if not _check(pp._overlay_offset.is_equal_approx(Vector2(0.25, -0.15)) and is_equal_approx(pp._overlay_rot, 33.0) and is_equal_approx(pp._overlay_scale_all, 1.45), "Live text edits must preserve gizmo offset/rot/scale"):
		return
	if not _check(pp._loaded_img != null and not pp._loaded_img.is_empty(), "Live text edit must keep valid overlay image"):
		return

	var old_w_before := int(pp._targets[0].get("img_w", 0))
	pp._overlay_neon = true
	pp._update_overlay_neon_ui()
	pp._overlay_offset = Vector2.ZERO
	pp._overlay_rot = 0.0
	pp._overlay_scale_all = 1.0
	pp._bake_overlay()

	var td0: Dictionary = pp._targets[0]
	if not _check(not pp._overlay_active and not pp._overlay_is_text, "Bake must exit text overlay mode"):
		return
	if not _check(bool(td0.get("modified", false)) and _count_painted_pixels(td0["img"] as Image) > 20, "Baked text must paint object texture"):
		return
	if not _check(int(td0.get("paint_max_dim", 0)) >= 1024 and int(td0.get("img_w", 0)) > old_w_before, "HD bake must upscale canvas for crisp text (old_w=%d, new_w=%d, max_dim=%d)" % [old_w_before, int(td0.get("img_w", 0)), int(td0.get("paint_max_dim", 0))]):
		return
	if not _check(bool(td0.get("has_neon", false)) and td0.get("glow_img") is Image, "Neon text bake must populate glow_img"):
		return

	pp._do_undo()
	if not _check(_count_painted_pixels(td0["img"] as Image) == 0 and not bool(td0.get("has_neon", false)), "Ctrl+Z must revert baked text and neon glow"):
		return
	pp._do_redo()
	if not _check(_count_painted_pixels(td0["img"] as Image) > 20 and bool(td0.get("has_neon", false)), "Ctrl+Y must restore baked text and neon glow"):
		return

	# Переключение на фото должно скрывать текстовую карточку
	var photo_im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	photo_im.fill(Color.CYAN)
	pp._start_overlay(photo_im, 128, 128, "photo.png")
	if not _check(not pp._overlay_is_text and not text_card.visible, "Starting photo overlay must hide text controls card"):
		return
	pp._cancel_overlay()

	print("✅ Test 3 PASS: Live update, gizmo preservation, neon HD bake & Undo/Redo OK")
	print("\n🎉 ALL P8 STAGE 7 CHECKS PASSED!")
	_cleanup()
	quit(0)
