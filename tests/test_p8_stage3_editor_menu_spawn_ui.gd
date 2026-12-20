extends SceneTree

# ==============================================================================
# test_p8_stage3_editor_menu_spawn_ui.gd:
# Тест Этапа 3 П8:
# - векторная иконка 3D-текста и единый стиль Acid Volt верхнего бара / слоёв / нагрузки
# - левый боковой док меню (~400 px) для вкладок "Арена" и "Настройки" с живой камерой (ПКМ + WASD)
# - O5: стрелки направления на freeze_spawn_*, начальный yaw по камере, панель «Направление спавна»
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const ToolIconScript := preload("res://scripts/maps/tool_icon.gd")
const PreviewTrashHelper := preload("res://scripts/ui/preview_trash_helper.gd")

const TMP_MAP_PATH := "user://test_p8_stage3_tmp.obimap"

var _failed: int = 0
var _ed: Node = null


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_failed += 1


func _check(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false


func _cleanup() -> void:
	if _ed != null and is_instance_valid(_ed):
		if _ed.get_parent() != null:
			_ed.get_parent().remove_child(_ed)
		_ed.free()
	_ed = null
	var abs_tmp := ProjectSettings.globalize_path(TMP_MAP_PATH)
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)
	PreviewTrashHelper._ensure_ui_prefs()
	var rm = PreviewTrashHelper._ui_prefs.get("recent_maps", {})
	if rm is Dictionary and (rm as Dictionary).has(TMP_MAP_PATH.get_file()):
		(rm as Dictionary).erase(TMP_MAP_PATH.get_file())
		PreviewTrashHelper._save_ui_prefs()
	CustomMapIO.pending_mode = ""
	CustomMapIO.pending_path = ""


func _init() -> void:
	print("\n" + "=".repeat(58))
	print("   P8 STAGE 3: EDITOR MENU DOCK, ACID VOLT & O5 SPAWN UI")
	print("=".repeat(58))
	call_deferred("_run")


func _run() -> void:
	# 1. Векторная иконка "text" в ToolIconScript
	var txt_icon := ToolIconScript.new("text")
	txt_icon.size = Vector2(44.0, 44.0)
	_check(txt_icon.kind == "text", "ToolIconScript('text') kind mismatch")
	txt_icon.free()
	print("  ✅ ToolIconScript('text') OK")

	# 2. Стрелки направления на платформах Заморозки (editor / ghost vs gameplay)
	for ftype in ["freeze_spawn_blue", "freeze_spawn_orange"]:
		var ed_pad := CustomMapIO.build_object(
			{"type": ftype, "pos": [0.0, 0.0, 0.0], "rot": [25.0, 90.0, -15.0], "scale": [1.0, 1.0, 1.0]},
			true, false, false, true
		)
		_check(ed_pad != null, "Editor freeze pad created: " + ftype)
		if ed_pad != null:
			_check(absf(ed_pad.rotation_degrees.x) < 0.01 and absf(ed_pad.rotation_degrees.z) < 0.01 and absf(ed_pad.rotation_degrees.y - 90.0) < 0.1, ftype + " zeroes X/Z tilt and keeps Y yaw")
			var main_arrow := ed_pad.get_node_or_null("SpawnDirArrow") as Node3D
			_check(main_arrow != null, ftype + " has SpawnDirArrow in editor")
			if main_arrow != null:
				var tip := main_arrow.get_node_or_null("ArrowTip") as Node3D
				_check(tip != null and (main_arrow.position.z + tip.position.z) < -0.9, ftype + " main ArrowTip points along -Z")
			for si in range(4):
				var sdir := ed_pad.get_node_or_null("SlotDir_%d" % si) as Node3D
				var stip := sdir.get_node_or_null("ArrowTip") as Node3D if sdir != null else null
				_check(sdir != null and stip != null and stip.position.z < -0.9, "%s SlotDir_%d has ArrowTip along -Z" % [ftype, si])
			ed_pad.free()

		var gh_pad := CustomMapIO.build_object(
			{"type": ftype, "pos": [0.0, 0.0, 0.0], "rot": [0.0, 45.0, 0.0]},
			false, true, false, false
		)
		_check(gh_pad != null and gh_pad.get_node_or_null("SpawnDirArrow") != null and gh_pad.get_node_or_null("SlotDir_0/ArrowTip") != null, ftype + " ghost shows SpawnDirArrow and SlotDir_0/ArrowTip")
		if gh_pad != null:
			gh_pad.free()

		var gp_pad := CustomMapIO.build_object(
			{"type": ftype, "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0]},
			true, false, false, false
		)
		_check(gp_pad != null and gp_pad.is_in_group(ftype) and gp_pad.get_node_or_null("SpawnDirArrow") == null and gp_pad.get_node_or_null("SlotDir_0") == null, ftype + " gameplay pad omits editor arrows")
		if gp_pad != null:
			gp_pad.free()
	print("  ✅ O5 Freeze spawn pad arrows (editor/ghost/gameplay) OK")

	# 3. Живой экземпляр редактора карт (Дуэль + открытый мир)
	var tmp_d := CustomMapIO.new_map("TestP8S3", "Tester", CustomMapIO.MAP_TYPE_DUEL, CustomMapIO.WORLD_MODE_OPEN)
	tmp_d["protected"] = false
	CustomMapIO.write_map(TMP_MAP_PATH, tmp_d, true, true)
	CustomMapIO.pending_mode = "edit"
	CustomMapIO.pending_path = TMP_MAP_PATH

	var ed_scn := load("res://scenes/map_editor.tscn") as PackedScene
	if not _check(ed_scn != null, "map_editor.tscn failed to load"):
		_cleanup()
		quit(1)
		return
	_ed = ed_scn.instantiate()
	root.add_child(_ed)
	var wait_frames := 0
	while not _ed.is_processing() and wait_frames < 120:
		await process_frame
		wait_frames += 1
	_check(_ed.is_processing(), "MapEditor finished async ready")
	if _failed > 0:
		_cleanup()
		quit(1)
		return

	# 4. Проверка единого верхнего бара, слоёв и индикатора нагрузки (Acid Volt)
	var top_bar := _ed.find_child("TopBarPanel", true, false) as PanelContainer
	_check(top_bar != null, "TopBarPanel exists")
	if top_bar != null:
		var btns := top_bar.find_children("*", "Button", true, false)
		_check(btns.size() >= 14, "TopBarPanel has all tool and action buttons (%d)" % btns.size())
		for b_raw in btns:
			var b := b_raw as Button
			_check(is_equal_approx(b.custom_minimum_size.x, 44.0) and is_equal_approx(b.custom_minimum_size.y, 44.0), "TopBar button size == 44x44 (%s)" % b.tooltip_text)
			_check(b.theme_type_variation == &"ButtonIcon" or b.theme_type_variation == &"ButtonIconPrimary", "TopBar button uses ButtonIcon variation (%s)" % b.tooltip_text)

	var btn_txt := _ed._btn_text_tool as Button
	_check(btn_txt != null and btn_txt.text == "" and btn_txt.get_child_count() > 0 and btn_txt.get_child(0) is ToolIconScript and (btn_txt.get_child(0) as ToolIconScript).kind == "text", "3D Text button uses vector ToolIconScript('text')")
	_check(_ed._layers_btn != null and is_equal_approx(_ed._layers_btn.custom_minimum_size.y, 44.0) and _ed._layers_btn.theme != null, "Layers button has Acid Volt theme and 44px height")
	_check(_ed._opt_load_bar != null and _ed._opt_load_sb is ChamferStyleBox, "Map load bar uses ChamferStyleBox")
	print("  ✅ Top bar 44x44 uniformity, text vector icon, layers & load bar OK")

	# 5. Левый боковой док меню ("Арена" / "Настройки") и живая камера
	_ed._set_ui(_ed.UI.MENU)
	await process_frame
	_check(_ed._menu != null and _ed._menu.visible, "Menu opens on UI.MENU")
	_ed._menu_tabs.current_tab = 0
	await process_frame
	_check(not _ed._menu_is_live_dock() and is_equal_approx(_ed._menu.anchor_left, 0.5), "Tab 0 (Карта) uses centered layout")
	_ed._menu_tabs.current_tab = 3
	await process_frame
	_check(not _ed._menu_is_live_dock() and is_equal_approx(_ed._menu.anchor_left, 0.5), "Tab 3 (Управление) uses centered layout")

	for dock_tab in [1, 2]:
		_ed._menu_tabs.current_tab = dock_tab
		await process_frame
		_check(_ed._menu_is_live_dock(), "Tab %d activates live dock mode" % dock_tab)
		_check(is_equal_approx(_ed._menu.anchor_left, 0.0), "Tab %d docks to left edge" % dock_tab)
		var dock_w: float = _ed._menu.size.x
		_check(dock_w >= 380.0 and dock_w <= 425.0, "Tab %d dock width ~400px (got %.1f)" % [dock_tab, dock_w])
		_check(_ed._menu_dock_hint != null and _ed._menu_dock_hint.visible, "Tab %d shows camera dock hint" % dock_tab)

	# Проверка ПКМ для камеры в режиме дока (снаружи дока захватывает, при курсоре над UI нет)
	_ed._menu_tabs.current_tab = 1
	await process_frame
	_ed._rmb = false
	_ed._ui_hover_c = true
	var rmb_in := InputEventMouseButton.new()
	rmb_in.button_index = MOUSE_BUTTON_RIGHT
	rmb_in.pressed = true
	rmb_in.position = Vector2(200.0, 260.0)
	_ed._unhandled_input(rmb_in)
	_check(not _ed._rmb, "RMB inside dock/UI does not capture camera")

	_ed._ui_hover_c = false
	var rmb_out := InputEventMouseButton.new()
	rmb_out.button_index = MOUSE_BUTTON_RIGHT
	rmb_out.pressed = true
	rmb_out.position = Vector2(760.0, 320.0)
	_ed._unhandled_input(rmb_out)
	_check(_ed._rmb, "RMB outside dock captures live camera in Arena tab")
	_ed._rmb = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_ed._set_ui(_ed.UI.NONE)
	await process_frame
	print("  ✅ Left dock (~400px) & live RMB camera in Arena/Settings tabs OK")

	# 6. Панель O5 «Направление спавна» + ориентация по камере при установке + кнопки
	_ed._yaw = deg_to_rad(135.0)
	_ed._select_type("duel_spawn_1")
	await process_frame
	_check(_ed._spawn_dir_panel != null and _ed._spawn_dir_panel.visible, "SpawnDirPanel visible when placing duel_spawn_1")
	_check(absf(_ed._sel_rot.x) < 0.01 and absf(_ed._sel_rot.z) < 0.01 and absf(_ed._sel_rot.y - 135.0) < 0.2, "Placing duel_spawn_1 inherits camera yaw (%.1f)" % _ed._sel_rot.y)

	_ed._spawn_dir_add_delta(45.0)
	_check(absf(_ed._sel_rot.y - 180.0) < 0.2, "+45° step changes placement yaw to 180°")
	_ed._spawn_dir_add_delta(180.0)
	_check(absf(_ed._sel_rot.y - 0.0) < 0.2, "+180° step wraps placement yaw to 0°")
	_ed._spawn_dir_add_delta(-90.0)
	_check(absf(_ed._sel_rot.y - 270.0) < 0.2, "-90° step wraps placement yaw to 270°")

	# Разместим два дуэльных спавна в (0, 1, 20) и (0, 1, -20) и проверим «К центру», «Как камера», «Друг на друга»
	var o1 := {"type": "duel_spawn_1", "pos": [0.0, 1.0, 20.0], "rot": [0.0, 90.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 0.5, 0.1, 1.0]}
	var o2 := {"type": "duel_spawn_2", "pos": [0.0, 1.0, -20.0], "rot": [0.0, 45.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.2, 0.7, 1.0, 1.0]}
	_ed._data["objects"].append(o1)
	var n1: Node3D = _ed._spawn_node(o1)
	_ed._data["objects"].append(o2)
	var n2: Node3D = _ed._spawn_node(o2)
	_ed._select_type("nothing")
	_ed._selected = [n1]
	_ed._spawn_dir_sync_ui(true)
	_check(_ed._spawn_dir_panel.visible, "SpawnDirPanel visible when duel_spawn_1 selected")

	_ed._spawn_dir_face_center()
	# Из (0, 1, 20) к (0, *, 0) -> направление -Z -> yaw == 0°
	_check(absf(n1.rotation_degrees.y) < 0.2 and absf(float(o1["rot"][0])) < 0.01 and absf(float(o1["rot"][2])) < 0.01, "Face center aims (0,1,20) toward origin (yaw=0°, got %.1f)" % n1.rotation_degrees.y)

	_ed._yaw = deg_to_rad(60.0)
	_ed._spawn_dir_face_camera()
	_check(absf(n1.rotation_degrees.y - 60.0) < 0.2, "Face camera sets yaw to 60°")

	_ed._spawn_dir_face_each_other()
	# n1 в +Z=20 смотрит на n2 в -Z=-20 -> yaw=0°; n2 в -Z=-20 смотрит на n1 -> yaw=180° (или -180°)
	_check(absf(_ed._spawn_dir_norm_deg(n1.rotation_degrees.y) - 0.0) < 0.2, "Face each other aims duel_spawn_1 at duel_spawn_2 (0°)")
	_check(absf(_ed._spawn_dir_norm_deg(n2.rotation_degrees.y) - 180.0) < 0.2, "Face each other aims duel_spawn_2 at duel_spawn_1 (180°)")
	_check(absf(float(o1["rot"][0])) < 0.01 and absf(float(o1["rot"][2])) < 0.01 and absf(float(o2["rot"][0])) < 0.01 and absf(float(o2["rot"][2])) < 0.01, "Duel spawns keep rot.x == 0 and rot.z == 0")

	# Также проверим Заморозку (freeze_spawn_blue / freeze_spawn_orange)
	var fb_o := {"type": "freeze_spawn_blue", "pos": [-30.0, 0.5, 0.0], "rot": [0.0, 15.0, 0.0], "scale": [1.0, 1.0, 1.0]}
	var fo_o := {"type": "freeze_spawn_orange", "pos": [30.0, 0.5, 0.0], "rot": [0.0, 15.0, 0.0], "scale": [1.0, 1.0, 1.0]}
	_ed._data["objects"].append(fb_o)
	var n_fb: Node3D = _ed._spawn_node(fb_o)
	_ed._data["objects"].append(fo_o)
	var n_fo: Node3D = _ed._spawn_node(fo_o)
	_ed._selected = [n_fb]
	_ed._spawn_dir_sync_ui(true)
	_check(_ed._spawn_dir_panel.visible, "SpawnDirPanel visible when freeze_spawn_blue selected")
	_ed._spawn_dir_face_each_other()
	# Синий (-30, 0, 0) смотрит на (+30, 0, 0) -> направление +X -> atan2(-1, 0) = -90° -> 270°
	# Оранжевый (+30, 0, 0) смотрит на (-30, 0, 0) -> направление -X -> atan2(1, 0) = +90°
	_check(absf(_ed._spawn_dir_norm_deg(n_fb.rotation_degrees.y) - 270.0) < 0.2, "Face each other aims freeze_spawn_blue at orange (270°, got %.1f)" % _ed._spawn_dir_norm_deg(n_fb.rotation_degrees.y))
	_check(absf(_ed._spawn_dir_norm_deg(n_fo.rotation_degrees.y) - 90.0) < 0.2, "Face each other aims freeze_spawn_orange at blue (90°, got %.1f)" % _ed._spawn_dir_norm_deg(n_fo.rotation_degrees.y))
	print("  ✅ O5 SpawnDirPanel (Duel & Freeze) OK")

	_cleanup()
	if _failed == 0:
		print("\n🎉 ALL P8 STAGE 3 TESTS PASSED!")
		quit(0)
	else:
		printerr("\n❌ P8 STAGE 3 TEST FAILED WITH %d ERRORS" % _failed)
		quit(1)
