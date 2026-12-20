extends SceneTree

# ==============================================================================
# test_paint_shop_stage4.gd: Проверка Этапа 4 плана PLAN-paint-shop
#   4.1: Acid Volt продакшн-редизайн «Цеха покраски», 3 вкладки (Основа/Краска/Наклейки),
#        адаптация 1366x768 и 1920x1080, удаление «Сетка на объекте», «Разметка»,
#        «Вес арены», пресеты освещения, защита фокуса, HEX/недавние цвета, мульти-список
#   4.2: Интеграция «Основы» + сохранение краски поверх материала, регрессия старых карт
#        (paint_png + keep_grid) и iGPU-профиль (1 проход, anti_pattern=false, MultiMesh+Decal)
# ==============================================================================

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const PixelPainterUi = preload("res://scripts/maps/painter/pixel_painter_ui.gd")
const LAYERED_SHADER: Shader = preload("res://shaders/object_paint_layered.gdshader")

var _tmp_files: Array[String] = []
var _cleanup_nodes: Array[Node] = []


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	for fp in _tmp_files:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fp))
	_tmp_files.clear()
	TextureLib.set_anti_pattern_allowed(true)
	TextureLib.set_textures({})
	TextureLib.clear_caches()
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


func _find_checkbox_by_text(node: Node, target_text: String) -> CheckBox:
	if node is CheckBox and (node as CheckBox).text == target_text:
		return node as CheckBox
	for ch in node.get_children():
		var found := _find_checkbox_by_text(ch, target_text)
		if found != null:
			return found
	return null


func _make_cube(scale_v: Vector3 = Vector3(2.0, 2.0, 2.0), extra_obj: Dictionary = {}) -> Dictionary:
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
		"color": [0.65, 0.68, 0.72, 1.0],
		"tex": 0,
	}
	for k in extra_obj:
		obj[k] = extra_obj[k]
	return {"node": n, "obj": obj}


func _make_pattern_img(w: int, h: int, tint: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var c := tint if ((x / 8 + y / 8) % 2 == 0) else tint.darkened(0.35)
			c.a = 1.0
			img.set_pixel(x, y, c)
	return img


func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   STAGE 4 PAINT SHOP VERIFICATION (ACID VOLT REDESIGN)")
	print("=".repeat(60))

	# ------------------------------------------------------------------
	# Test 1: Адаптация 1366x768 и 1920x1080, Acid Volt, 3 вкладки, нет «Сетка на объекте»
	# ------------------------------------------------------------------
	print("\n--- Test 1: Layout 1366x768 / 1920x1080, Acid Volt, 3 tabs, legacy keep_grid ---")
	var host := Control.new()
	host.position = Vector2.ZERO
	host.size = Vector2(1366.0, 768.0)
	root.add_child(host)
	_cleanup_nodes.append(host)

	var c1 := _make_cube(Vector3(2.0, 2.0, 2.0), {"keep_grid": true, "tex": 4})
	_cleanup_nodes.append(c1["node"])

	var pp := PixelPainter.new()
	host.add_child(pp)
	pp.setup_multi([c1["node"]], [c1["obj"]], {"textures": {}, "objects": [c1["obj"]], "decals": []})
	_cleanup_nodes.append(pp)

	await process_frame
	await process_frame

	if not _check(pp.theme != null, "PixelPainter must apply Acid Volt studio theme"):
		return
	if not _check(pp._top_panel != null and pp._left_panel != null and pp._vp_frame != null, "Main layout containers must exist"):
		return
	if not _check(pp._top_panel.size.x <= 1366.5, "Top panel width must fit 1366px (got %.1f)" % pp._top_panel.size.x):
		return
	var top_hb := pp._top_panel.get_child(0) as HBoxContainer
	for ch in top_hb.get_children():
		var c_ctrl := ch as Control
		if c_ctrl != null and c_ctrl.visible:
			if not _check(c_ctrl.position.x + c_ctrl.size.x <= top_hb.size.x + 2.0, "Top header item overflows 1366px: %s (%.1f > %.1f)" % [c_ctrl.name, c_ctrl.position.x + c_ctrl.size.x, top_hb.size.x]):
				return
	if not _check(pp._vp_frame.position.x >= pp._left_panel.size.x - 1.5, "Viewport must not overlap left dock panel (%.1f < %.1f)" % [pp._vp_frame.position.x, pp._left_panel.size.x]):
		return
	if not _check(pp._vp_frame.size.x >= 1366.0 * 0.65, "3D viewport must occupy >=65%% width on 1366x768 (got %.1f)" % pp._vp_frame.size.x):
		return
	if not _check(pp._left_panel.size.y <= 768.0 and pp._vp_frame.size.y >= 680.0, "Panels must fit 768px height cleanly"):
		return

	# Проверка 1920x1080
	host.size = Vector2(1920.0, 1080.0)
	await process_frame
	await process_frame
	if not _check(pp._vp_frame.size.x >= 1920.0 * 0.78 and pp._vp_frame.position.x >= pp._left_panel.size.x - 1.5, "Layout must adapt cleanly to 1920x1080"):
		return
	host.size = Vector2(1366.0, 768.0)
	await process_frame

	if not _check(pp._btn_grid_toggle != null and pp._btn_grid_toggle.text == "Разметка", "Grid toggle must be named 'Разметка'"):
		return
	if not _check(_find_checkbox_by_text(pp, "Сетка на объекте") == null, "Legacy checkbox 'Сетка на объекте' must be removed from UI"):
		return
	if not _check(pp._keep_grid == true and bool(pp._targets[0].get("base_keep_grid", false)) == true, "Legacy keep_grid compatibility flag must still be preserved in code"):
		return

	# Проверка 3 вкладок в 1 клик (видна ровно 1 секция)
	pp._set_active_tab(pp.STUDIO_TAB.BASE)
	if not _check(pp._tab_base_box.visible and not pp._tab_paint_box.visible and not pp._tab_decals_box.visible, "Only Base tab must be visible when active"):
		return
	pp._set_active_tab(pp.STUDIO_TAB.DECALS)
	if not _check(pp._tab_decals_box.visible and not pp._tab_base_box.visible and not pp._tab_paint_box.visible, "Only Decals tab must be visible when active"):
		return
	pp._set_active_tab(pp.STUDIO_TAB.PAINT)
	if not _check(pp._tab_paint_box.visible and not pp._tab_base_box.visible and not pp._tab_decals_box.visible, "Only Paint tab must be visible when active"):
		return
	print("✅ Test 1 PASS: 1366x768 & 1920x1080 layout, Acid Volt, 3 tabs & keep_grid compat verified")

	# ------------------------------------------------------------------
	# Test 2: Вес арены, шаги Undo/Redo, свет, HEX, недавние, защита фокуса
	# ------------------------------------------------------------------
	print("\n--- Test 2: Arena weight, Undo/Redo steps, lighting presets, HEX/recent & focus guard ---")
	if not _check(pp._lbl_arena_weight != null and "Вес арены" in pp._lbl_arena_weight.text and "/ 64" in pp._lbl_arena_weight.text, "Arena weight indicator text invalid: %s" % (pp._lbl_arena_weight.text if pp._lbl_arena_weight else "null")):
		return
	if not _check(pp._btn_undo.disabled and pp._btn_redo.disabled, "Undo/Redo must start disabled when stacks are empty"):
		return
	pp._push_undo_step()
	if not _check(not pp._btn_undo.disabled and "(1)" in pp._btn_undo.text, "Undo button must show step count (1)"):
		return
	pp._do_undo()
	if not _check(not pp._btn_redo.disabled and "(1)" in pp._btn_redo.text, "Redo button must show step count (1)"):
		return

	# Пресеты света
	var e_studio := pp._vp_light1.light_energy
	pp._cycle_light_preset()
	if not _check(pp._btn_light_preset.text == "Свет: Яркий" and pp._vp_light1.light_energy > e_studio, "Bright lighting preset failed"):
		return
	pp._cycle_light_preset()
	if not _check(pp._btn_light_preset.text == "Свет: Ночь" and pp._vp_light1.light_energy < 0.2, "Night lighting preset (for Neon) failed"):
		return
	pp._cycle_light_preset()
	if not _check(pp._btn_light_preset.text == "Свет: Студия", "Studio lighting preset cycle failed"):
		return

	# Ввод HEX и недавние цвета
	pp._hex_edit.text = "#11AAFF"
	pp._hex_edit.text_submitted.emit("#11AAFF")
	if not _check(pp._current_color.is_equal_approx(Color.html("#11AAFF")), "HEX input must update _current_color"):
		return
	if not _check(not pp._recent_colors.is_empty() and pp._recent_colors[0].is_equal_approx(Color.html("#11AAFF")), "Recent colors must record entered HEX color"):
		return

	# Защита фокуса: при фокусе в LineEdit клавиша E не переключает инструмент на ERASER
	pp._set_tool(pp.TOOL.PEN)
	pp._hex_edit.grab_focus()
	await process_frame
	var ev_e := InputEventKey.new()
	ev_e.keycode = KEY_E
	ev_e.pressed = true
	pp._input(ev_e)
	if not _check(pp._current_tool == pp.TOOL.PEN, "Hotkey E must be ignored while LineEdit has focus"):
		return
	pp._hex_edit.release_focus()
	await process_frame
	pp._set_active_tab(pp.STUDIO_TAB.BASE)
	pp._input(ev_e)
	if not _check(pp._current_tool == pp.TOOL.ERASER and pp._active_tab == pp.STUDIO_TAB.PAINT, "Hotkey E without focus must switch to ERASER and Paint tab"):
		return
	pp._set_tool(pp.TOOL.PEN)
	print("✅ Test 2 PASS: Arena weight, Undo/Redo counts, lights, HEX/recent & focus guard verified")

	# ------------------------------------------------------------------
	# Test 3: Вкладка «Основа» (смена материала без потери краски + base_materials_applied)
	# ------------------------------------------------------------------
	print("\n--- Test 3: Base tab material switch preserves paint & emits base_materials_applied ---")
	var mat_img := _make_pattern_img(128, 128, Color(0.28, 0.55, 0.85, 1.0))
	var mat_rec := TextureLib.build_from_image(mat_img, "ТестБетон", "Тест", 256, true)
	if not _check(not mat_rec.is_empty(), "Failed to build test material record"):
		return
	var mat_tid := str(mat_rec["id"])
	TextureLib.set_textures({mat_tid: mat_rec})

	var c2 := _make_cube(Vector3(2.0, 2.0, 2.0))
	_cleanup_nodes.append(c2["node"])
	var pp2 := PixelPainter.new()
	host.add_child(pp2)
	pp2.setup_multi([c2["node"]], [c2["obj"]], {"textures": {mat_tid: mat_rec}, "objects": [c2["obj"]], "decals": []})
	_cleanup_nodes.append(pp2)
	await process_frame

	# Рисуем краску на объекте
	var td0: Dictionary = pp2._targets[0]
	pp2._set_brush_size(8)
	pp2._apply_brush(40, 40, Color(0.95, 0.15, 0.25, 1.0), false)
	var painted_col: Color = (td0["img"] as Image).get_pixel(40, 40)
	if not _check(painted_col.a > 0.8, "Paint stroke must be drawn before changing base material"):
		return

	# Переключаемся на Основа и выбираем материал + параметры
	pp2._set_active_tab(pp2.STUDIO_TAB.BASE)
	pp2._apply_base_texture_id(mat_tid)
	pp2._apply_base_prop_to_targets("base_tex_scale", 1.25)
	pp2._apply_base_prop_to_targets("base_tex_tint", true)
	pp2._apply_base_prop_to_targets("base_gloss", true)
	pp2._apply_base_color_to_targets(Color(0.9, 0.95, 1.0, 1.0))

	var smat_prev := td0["prev_mat"] as ShaderMaterial
	if not _check(smat_prev != null and bool(smat_prev.get_shader_parameter("use_base_tex")) == true, "Preview ShaderMaterial must enable base_tex"):
		return
	if not _check(is_equal_approx(float(smat_prev.get_shader_parameter("base_uv_scale")), 1.25), "base_uv_scale must update on preview material"):
		return
	var painted_after_base: Color = (td0["img"] as Image).get_pixel(40, 40)
	if not _check(painted_after_base == painted_col, "Changing base material must preserve existing paint layer"):
		return

	var sig_order: Array[String] = []
	var captured_base := {"updates": []}
	pp2.base_materials_applied.connect(func(updates: Array, _added: Dictionary):
		sig_order.append("base")
		captured_base["updates"] = updates
	)
	pp2.multi_applied.connect(func(_results: Array):
		sig_order.append("paint")
	)
	pp2._on_save_pressed()
	if not _check(sig_order.size() == 2 and sig_order[0] == "base" and sig_order[1] == "paint", "base_materials_applied must emit before multi_applied (got %s)" % str(sig_order)):
		return
	var cap_u: Array = captured_base["updates"]
	if not _check(cap_u.size() == 1 and str(cap_u[0]["tex_id"]) == mat_tid and bool(cap_u[0]["has_pending_paint"]) and bool(cap_u[0]["gloss"]), "base_materials_applied payload invalid"):
		return
	await process_frame
	print("✅ Test 3 PASS: Base tab preserves paint & emits base_materials_applied cleanly")

	# ------------------------------------------------------------------
	# Test 4: Компактный список объектов при мульти-покраске
	# ------------------------------------------------------------------
	print("\n--- Test 4: Multi-object switcher visibility & switching ---")
	if not _check(pp._obj_list_panel.visible == false, "Object switcher must be hidden for single object"):
		return
	var m1 := _make_cube(Vector3(1.5, 1.5, 1.5), {"type": "block"})
	var m2 := _make_cube(Vector3(1.5, 1.5, 1.5), {"type": "column"})
	(m2["node"] as Node3D).position = Vector3(4.0, 0.0, 0.0)
	_cleanup_nodes.append(m1["node"])
	_cleanup_nodes.append(m2["node"])
	var pp_multi := PixelPainter.new()
	host.add_child(pp_multi)
	pp_multi.setup_multi([m1["node"], m2["node"]], [m1["obj"], m2["obj"]], {"textures": {}, "objects": [m1["obj"], m2["obj"]]})
	_cleanup_nodes.append(pp_multi)
	await process_frame
	if not _check(pp_multi._obj_list_panel.visible == true and pp_multi._obj_list_hb.get_child_count() == 2, "Object switcher must be visible with 2 buttons for 2 objects"):
		return
	pp_multi._activate_target(1)
	if not _check(pp_multi._active_target_idx == 1 and pp_multi._type == "column", "Activating target 1 must switch active object"):
		return
	print("✅ Test 4 PASS: Multi-object switcher verified")

	# ------------------------------------------------------------------
	# Test 5: Регрессия старых карт (paint_png + keep_grid) и iGPU-профиль
	# ------------------------------------------------------------------
	print("\n--- Test 5: Legacy .obimap regression (paint_png + keep_grid) & iGPU profile ---")
	var leg_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	leg_img.fill(Color(0.2, 0.85, 0.35, 1.0))
	var leg_png_b64 := Marshalls.raw_to_base64(leg_img.save_png_to_buffer())
	var leg_obj := {
		"type": "block",
		"pos": [0.0, 1.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"color": [0.8, 0.8, 0.8, 1.0],
		"tex": 4,
		"keep_grid": true,
		"paint_png": leg_png_b64,
		"paint_box": true,
		"paint_unwrapped": true,
		"paint_v": 3,
		"paint_size": [2.0, 2.0, 2.0],
	}
	var layered_wall := {
		"type": "block",
		"pos": [6.0, 1.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [2.0, 2.0, 0.25],
		"color": [1.0, 1.0, 1.0, 1.0],
		"tex": 0,
		"tex_id": mat_tid,
		"tex_random": true,
		"paint_webp": Marshalls.raw_to_base64(leg_img.save_webp_to_buffer(true, 0.85)),
		"paint_filter": "linear",
		"paint_layered": true,
		"paint_box": true,
		"paint_unwrapped": true,
		"paint_v": 4,
		"paint_size": [4.0, 4.0, 0.5],
	}
	var legacy_map := CustomMapIO.new_map("LegacyRegress", "Тест")
	legacy_map["textures"] = {mat_tid: mat_rec}
	legacy_map["objects"] = [leg_obj, layered_wall]
	legacy_map["decals"] = [CustomMapIO.clean_decal_dict({"pack_id": "fpv_arrow", "pos": [6.0, 1.0, 0.25]})]

	var tmp_map_path := "user://test_stage4_legacy_regress.obimap"
	_tmp_files.append(tmp_map_path)
	if not _check(CustomMapIO.write_map(tmp_map_path, legacy_map), "write_map failed for legacy+iGPU test map"):
		return
	var loaded := CustomMapIO.read_map(tmp_map_path)
	if not _check(not loaded.is_empty() and (loaded["objects"] as Array).size() == 2, "read_map must restore legacy + layered objects"):
		return
	var l_objs := loaded["objects"] as Array
	if not _check(not CustomMapIO.is_paint_layered(l_objs[0]) and CustomMapIO.get_paint_filter(l_objs[0]) == "nearest" and bool(l_objs[0].get("keep_grid", false)), "Legacy paint_png object must preserve non-layered nearest + keep_grid"):
		return

	# Имитация iGPU-профиля (низкий/средний пресет -> use_anti_pattern = false)
	CustomMapIO.opt2_textures_setup(loaded)
	TextureLib.set_anti_pattern_allowed(false)
	var layered_wall2 := layered_wall.duplicate(true)
	layered_wall2["pos"] = [12.0, 1.0, 0.0]
	var build_objs: Array = [l_objs[0], l_objs[1], layered_wall2]
	var host3d := Node3D.new()
	root.add_child(host3d)
	_cleanup_nodes.append(host3d)
	CustomMapIO.build_all(host3d, build_objs, false, false)
	CustomMapIO.build_decals(host3d, loaded.get("decals", []) as Array, false)

	var found_layered_mat: ShaderMaterial = null
	var found_mm_layered := false
	for ch in host3d.get_children():
		if ch is MultiMeshInstance3D:
			var mm := ch as MultiMeshInstance3D
			if mm.material_override is ShaderMaterial and (mm.material_override as ShaderMaterial).shader == LAYERED_SHADER:
				found_layered_mat = mm.material_override as ShaderMaterial
				found_mm_layered = true
		elif ch is MeshInstance3D:
			var mi_direct := ch as MeshInstance3D
			if mi_direct.material_override is ShaderMaterial and (mi_direct.material_override as ShaderMaterial).shader == LAYERED_SHADER:
				found_layered_mat = mi_direct.material_override as ShaderMaterial
		elif ch.get_child_count() > 0 and ch.get_child(0) is MeshInstance3D:
			var mi := ch.get_child(0) as MeshInstance3D
			if mi.material_override is ShaderMaterial and (mi.material_override as ShaderMaterial).shader == LAYERED_SHADER:
				found_layered_mat = mi.material_override as ShaderMaterial
	if not _check(found_layered_mat != null and found_mm_layered, "Layered objects must batch into MultiMesh with object_paint_layered.gdshader"):
		return
	if not _check(found_layered_mat.next_pass == null and bool(found_layered_mat.get_shader_parameter("use_anti_pattern")) == false, "iGPU profile must run in 1 pass (next_pass == null) with use_anti_pattern = false"):
		return
	var map_decals := host3d.get_node_or_null("MapDecals")
	if not _check(map_decals != null and map_decals.get_child_count() == 1, "MapDecals node must be built"):
		return
	var dec := map_decals.get_child(0) as Decal
	if not _check(dec != null and dec.cull_mask == CustomMapIO.DECAL_CULL_MASK and dec.distance_fade_enabled, "Decal iGPU protection (cull_mask, distance_fade) must be active"):
		return
	print("✅ Test 5 PASS: Legacy paint_png + keep_grid regression & iGPU 1-pass profile verified")

	# ------------------------------------------------------------------
	# Test 6: Фидбек: без ореола, ButtonDanger, простой ColorPicker, скрытие лишнего,
	#         умный зум, HD-фото 1024px с Undo, тянуть за точку и ресайз с 1 стороны
	# ------------------------------------------------------------------
	print("\n--- Test 6: UX fixes, glow=0, ButtonDanger, simple picker, smart zoom, HD bake & drag ---")
	if not _check(is_zero_approx(pp._vp_env.glow_bloom) and pp._vp_env.glow_hdr_threshold >= 1.2, "Viewport env must not add parasitic bloom to regular objects (bloom=%.2f, thresh=%.2f)" % [pp._vp_env.glow_bloom, pp._vp_env.glow_hdr_threshold]):
		return
	var th_dng_col: Color = pp.theme.get_color("font_color", "ButtonDanger")
	if not _check(th_dng_col.get_luminance() > 0.5, "ButtonDanger font_color must be bright/readable on dark red background (lum=%.2f)" % th_dng_col.get_luminance()):
		return

	var cp := pp._c_pick_btn.get_picker()
	if not _check(cp != null and not cp.sliders_visible and not cp.color_modes_visible and not cp.presets_visible, "ColorPicker must stay simple (no RGB/HSV/Linear sliders, modes or presets)"):
		return
	var b_cp := pp._base_color_picker.get_picker()
	if not _check(b_cp != null and not b_cp.sliders_visible and not b_cp.color_modes_visible, "Base ColorPicker must stay simple"):
		return

	# Проверка контекстного скрытия «Шаг/Размер узора» при Сплошной цвет vs другой узор
	pp._ob_pattern.select(0)
	pp._ob_pattern.item_selected.emit(0)
	if not _check(pp._pat_scale_row != null and not pp._pat_scale_row.visible, "Pattern scale row must be hidden when solid color is selected"):
		return
	pp._ob_pattern.select(1)
	pp._ob_pattern.item_selected.emit(1)
	if not _check(pp._pat_scale_row.visible, "Pattern scale row must become visible for non-solid pattern"):
		return
	pp._ob_pattern.select(0)
	pp._ob_pattern.item_selected.emit(0)

	# Проверка переименования кнопки наложения фото
	var found_photo_btn := false
	var q_btns: Array[Node] = [pp._tab_paint_box]
	while not q_btns.is_empty():
		var cur_n: Node = q_btns.pop_back()
		if cur_n is Button and (cur_n as Button).text == "Наложить фото":
			found_photo_btn = true
			break
		for ch in cur_n.get_children():
			q_btns.append(ch)
	if not _check(found_photo_btn, "Photo button must be named 'Наложить фото'"):
		return

	# Умный зум колёсиком и адаптация _min_cam_dist под размер объекта
	var small_c := _make_cube(Vector3(0.25, 0.25, 0.25))
	var big_c := _make_cube(Vector3(20.0, 20.0, 20.0))
	_cleanup_nodes.append(small_c["node"])
	_cleanup_nodes.append(big_c["node"])
	var pp_small := PixelPainter.new()
	var pp_big := PixelPainter.new()
	host.add_child(pp_small)
	host.add_child(pp_big)
	pp_small.setup_multi([small_c["node"]], [small_c["obj"]], {"textures": {}, "objects": [small_c["obj"]]})
	pp_big.setup_multi([big_c["node"]], [big_c["obj"]], {"textures": {}, "objects": [big_c["obj"]]})
	_cleanup_nodes.append(pp_small)
	_cleanup_nodes.append(pp_big)
	await process_frame
	if not _check(pp_small._min_cam_dist < pp_big._min_cam_dist, "Smart zoom _min_cam_dist must adapt to small vs large objects"):
		return
	var d_far: float = pp_big._cam_dist
	pp_big._apply_smart_wheel_zoom(true)
	var step_far: float = d_far - pp_big._cam_dist
	pp_big._cam_dist = 4.0
	pp_big._apply_smart_wheel_zoom(true)
	var step_near: float = 4.0 - pp_big._cam_dist
	if not _check(step_far > step_near * 2.0, "Smart wheel zoom step must scale proportionally with distance (far=%.2f, near=%.2f)" % [step_far, step_near]):
		return

	# Впекание HD-фото 1024px на маленький куб 2x2x2 + безопасный Undo
	var c_hd := _make_cube(Vector3(1.0, 1.0, 1.0))
	_cleanup_nodes.append(c_hd["node"])
	var pp_hd := PixelPainter.new()
	host.add_child(pp_hd)
	pp_hd.setup_multi([c_hd["node"]], [c_hd["obj"]], {"textures": {}, "objects": [c_hd["obj"]]})
	_cleanup_nodes.append(pp_hd)
	await process_frame
	var old_w_hd: int = int(pp_hd._targets[0]["img_w"])
	if not _check(old_w_hd <= 256, "Initial small cube canvas should start <=256 px (got %d)" % old_w_hd):
		return
	var poster_im := _make_pattern_img(512, 512, Color(0.9, 0.4, 0.1, 1.0))
	pp_hd._start_overlay(poster_im, 1024, 1024, "hd_test.png")
	await process_frame
	if not _check(pp_hd._overlay_hd_bake and pp_hd._overlay_drag_grab_mode and not pp_hd._overlay_resize_one_side, "Overlay defaults must be HD=ON, Grab=ON, OneSide=OFF"):
		return
	pp_hd._bake_overlay()
	if not _check(int(pp_hd._targets[0]["paint_max_dim"]) == 1024 and int(pp_hd._targets[0]["img_w"]) > old_w_hd, "HD bake must upgrade target canvas to 1024 px"):
		return
	pp_hd._do_undo()
	if not _check(pp_hd._multi_redo_stack.size() == 1, "Undo after HD canvas upgrade must succeed without size crash"):
		return

	# Проверка одностороннего ресайза (EDGE_R фиксирует левый край x_min) и перетаскивания за точку клика
	pp_hd._start_overlay(poster_im, 512, 512, "drag_test.png")
	await process_frame
	pp_hd._overlay_resize_one_side = true
	pp_hd._sync_overlay_behavior_toggles()
	var cam_pt: Vector2 = pp_hd._vp.size * 0.5
	var pos_before: Vector3 = pp_hd._overlay_pos
	var off_before: Vector2 = pp_hd._overlay_offset
	var ev_click := InputEventMouseButton.new()
	ev_click.button_index = MOUSE_BUTTON_LEFT
	ev_click.pressed = true
	ev_click.position = cam_pt + Vector2(18.0, 12.0)
	pp_hd._handle_overlay_input(ev_click)
	if not _check(pp_hd._overlay_drag_mode == pp_hd.OVERLAY_DRAG.PLANE and pp_hd._overlay_pos.is_equal_approx(pos_before) and pp_hd._overlay_offset.is_equal_approx(off_before), "Grab mode click on same face must not teleport overlay center"):
		return
	var ev_rel := InputEventMouseButton.new()
	ev_rel.button_index = MOUSE_BUTTON_LEFT
	ev_rel.pressed = false
	ev_rel.position = ev_click.position
	pp_hd._handle_overlay_input(ev_rel)

	# Проверка фиксации левого края при перетягивании правого ребра в режиме «с 1 стороны»
	pp_hd._fit_overlay_to_face()
	await process_frame
	pp_hd._overlay_gizmo.sync_state(pp_hd._build_overlay_state())
	await process_frame
	var r_handle_pos: Vector2 = pp_hd._overlay_gizmo._screen_pts.get(pp_hd._OverlayGizmo.HANDLE.EDGE_R, Vector2.ZERO)
	if not _check(r_handle_pos != Vector2.ZERO, "EDGE_R gizmo handle must project to screen"):
		return
	var eff_w_start: float = pp_hd._overlay_base_size.x * pp_hd._overlay_scale_all * pp_hd._overlay_scale_x
	var xmin_start: float = pp_hd._overlay_offset.x - eff_w_start * 0.5
	var ev_edge_down := InputEventMouseButton.new()
	ev_edge_down.button_index = MOUSE_BUTTON_LEFT
	ev_edge_down.pressed = true
	ev_edge_down.position = r_handle_pos
	pp_hd._handle_overlay_input(ev_edge_down)
	var ev_edge_move := InputEventMouseMotion.new()
	ev_edge_move.position = r_handle_pos + Vector2(36.0, 0.0)
	pp_hd._handle_overlay_input(ev_edge_move)
	var eff_w_end: float = pp_hd._overlay_base_size.x * pp_hd._overlay_scale_all * pp_hd._overlay_scale_x
	var xmin_end: float = pp_hd._overlay_offset.x - eff_w_end * 0.5
	if not _check(absf(xmin_end - xmin_start) < 0.02 and not is_equal_approx(eff_w_end, eff_w_start), "One-side resize on EDGE_R must keep left boundary fixed (xmin_start=%.3f, xmin_end=%.3f)" % [xmin_start, xmin_end]):
		return
	pp_hd._handle_overlay_input(ev_rel)
	print("✅ Test 6 PASS: UX fixes, simple pickers, smart zoom, HD 1024 bake & one-side/grab drag verified")

	print("\n" + "=".repeat(60))
	print("✅ ALL STAGE 4 PAINT SHOP TESTS PASSED!")
	print("=".repeat(60))
	_cleanup()
	quit(0)
