extends SceneTree

# ==============================================================================
# test_p8_stage4_editor_tools_ui.gd:
# Тест Этапа 5 П8:
# - _hint_box разгружен: только кнопка и скролл подсказок, без кнопок действий и панелей
# - _left_tool_stack + ContextActionBar содержат кнопки действий и панели инструментов
# - единый Acid Volt на всех панелях инструментов, без modulate-хаков и самописных диалогов
# - подсказки _refresh_hint() в Acid Volt без радуги (ACCENT_PRIMARY / STATE_DANGER)
# - раскладка на 1280x720 и 1920x1080: панели не пересекают друг друга, TopBar, SpeedPanel и док меню
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const PreviewTrashHelper := preload("res://scripts/ui/preview_trash_helper.gd")
const UITokens := preload("res://ui/ui_constants.gd")

const TMP_MAP_PATH := "user://test_p8_stage5_tmp.obimap"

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
	print("   P8 STAGE 5: EDITOR TOOLS UI & LAYOUT VERIFICATION")
	print("=".repeat(58))
	call_deferred("_run")


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _run() -> void:
	var tmp_d := CustomMapIO.new_map("TestP8S5", "Tester", CustomMapIO.MAP_TYPE_DUEL, CustomMapIO.WORLD_MODE_OPEN)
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

	# Включаем подсказки в памяти (без сохранения в prefs)
	_ed._hints_on = true
	_ed._hints_folded = false
	_ed._refresh_hint()
	_ed._sync_left_tool_panels()
	await process_frame

	# 1. _hint_box содержит только _hint_btn и _hint_sc
	_check(_ed._hint_box != null, "_hint_box exists")
	if _ed._hint_box != null:
		_check(_ed._hint_box.get_child_count() == 2, "_hint_box has exactly 2 children (_hint_btn and _hint_sc), got %d" % _ed._hint_box.get_child_count())
		_check(_ed._hint_box.get_child(0) == _ed._hint_btn and _ed._hint_box.get_child(1) == _ed._hint_sc, "_hint_box children are _hint_btn and _hint_sc")
	print("  ✅ _hint_box unloaded (only _hint_btn + _hint_sc) OK")

	# 2. LeftToolStack и ContextActionBar содержат кнопки действий без modulate-хаков
	_check(_ed._left_tool_stack != null and _ed._left_tool_stack.name == "LeftToolStack", "LeftToolStack exists")
	_check(_ed._ctx_bar != null and _ed._ctx_bar.name == "ContextActionBar", "ContextActionBar exists")
	_check(_ed._ctx_actions_box != null, "_ctx_actions_box exists")
	if _ed._ctx_actions_box != null:
		_check(_ed._btn_open_paint != null and _ed._btn_open_paint.get_parent() == _ed._ctx_actions_box, "_btn_open_paint is inside _ctx_actions_box")
		_check(_ed._btn_cut_shape != null and _ed._btn_cut_shape.get_parent() == _ed._ctx_actions_box, "_btn_cut_shape is inside _ctx_actions_box")
		_check(_ed._hole_toggle_btn != null and _ed._hole_toggle_btn.get_parent() == _ed._ctx_actions_box, "_hole_toggle_btn is inside _ctx_actions_box")

	for btn in [_ed._btn_open_paint, _ed._btn_cut_shape, _ed._hole_toggle_btn]:
		if btn != null:
			_check((btn as Button).modulate.is_equal_approx(Color.WHITE), "Action button '%s' has no modulate hack" % (btn as Button).text)

	# 3. Все панели инструментов лежат в _left_tool_stack и оформлены в Acid Volt
	var tool_panels: Array = [
		_ed._tx_panel,
		_ed._pl_panel,
		_ed._lt_panel,
		_ed._cut_panel,
		_ed._hole_panel,
		_ed._sprint_panel_left,
		_ed._ruler_panel,
		_ed._spawn_dir_panel,
	]
	for p_raw in tool_panels:
		var p := p_raw as PanelContainer
		_check(p != null, "Tool panel exists")
		if p != null:
			_check(p.get_parent() == _ed._left_tool_stack, "Tool panel %s is inside _left_tool_stack" % p.name)
			_check(p.theme != null, "Tool panel %s has Acid Volt theme" % p.name)
			var sb := p.get_theme_stylebox("panel")
			_check(sb is ChamferStyleBox, "Tool panel %s uses ChamferStyleBox" % p.name)
			for b_raw in p.find_children("*", "Button", true, false):
				var b := b_raw as Button
				_check(b.modulate.is_equal_approx(Color.WHITE), "Button '%s' in %s has no modulate hack" % [b.text, p.name])
	print("  ✅ LeftToolStack, ContextActionBar & Acid Volt tool panels OK")

	# 4. Самописный _sprint_confirm_dialog удалён
	_check(_ed._sprint_confirm_dialog == null, "_sprint_confirm_dialog removed in favor of _ed_confirm_dialog")

	# 5. Подсказки используют единый Acid Volt (без 7-цветной радуги)
	var get_first_chip_border := func() -> Color:
		var chip := _ed._hint_list.get_child(0) as PanelContainer
		var sb := chip.get_theme_stylebox("panel") as ChamferStyleBox
		return sb.border_color

	for normal_tool in [_ed.TOOL.BUILD, _ed.TOOL.BRUSH, _ed.TOOL.SELECT, _ed.TOOL.SCALE, _ed.TOOL.PLASTIC, _ed.TOOL.SPRINT, _ed.TOOL.RULER]:
		_ed._set_tool(normal_tool)
		_ed._refresh_hint()
		var bc: Color = get_first_chip_border.call()
		_check(bc.is_equal_approx(UITokens.ACCENT_PRIMARY), "Hint header for tool %d uses ACCENT_PRIMARY (got %s)" % [normal_tool, str(bc)])

	_ed._set_tool(_ed.TOOL.DELETE)
	_ed._refresh_hint()
	var del_bc: Color = get_first_chip_border.call()
	_check(del_bc.is_equal_approx(UITokens.STATE_DANGER), "Hint header for TOOL.DELETE uses STATE_DANGER")
	print("  ✅ Hint chips Acid Volt palette OK")

	# 6. Проверка раскладки на 1280x720 и 1920x1080
	var top_bar := _ed.find_child("TopBarPanel", true, false) as Control
	_check(top_bar != null, "TopBarPanel found")

	# Добавим блок, чтобы проверять контекстные действия выделения
	var blk := {"type": "block", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.8, 0.8, 0.8]}
	_ed._data["objects"].append(blk)
	var blk_n: Node3D = _ed._spawn_node(blk)
	_ed._selected = [blk_n]

	for vp_sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = vp_sz
		# Сценарий A: SELECT + _lt_open (ContextActionBar + LightToolPanel + HintBox + SpeedPanel)
		_ed._set_tool(_ed.TOOL.SELECT)
		_ed._lt_open = true
		_ed._hints_folded = false
		_ed._refresh_hint()
		_ed._sync_left_tool_panels()
		await process_frame
		await process_frame

		_check(_ed._ctx_bar.visible and _ed._lt_panel.visible and _ed._left_tool_stack.visible, "A (%s): _ctx_bar and _lt_panel visible" % str(vp_sz))
		var r_top: Rect2 = top_bar.get_global_rect()
		var r_stack: Rect2 = _ed._left_tool_stack.get_global_rect()
		var r_ctx: Rect2 = _ed._ctx_bar.get_global_rect()
		var r_lt: Rect2 = _ed._lt_panel.get_global_rect()
		var r_hint: Rect2 = _ed._hint_box.get_global_rect()
		var r_spd: Rect2 = _ed._spd_panel.get_global_rect()

		_check(not _rects_overlap(r_stack, r_top), "A (%s): LeftToolStack does not overlap TopBarPanel (%s vs %s)" % [str(vp_sz), str(r_stack), str(r_top)])
		_check(not _rects_overlap(r_ctx, r_lt), "A (%s): ContextActionBar does not overlap LightToolPanel (%s vs %s)" % [str(vp_sz), str(r_ctx), str(r_lt)])
		_check(not _rects_overlap(r_stack, r_spd), "A (%s): LeftToolStack does not overlap SpeedPanel (%s vs %s)" % [str(vp_sz), str(r_stack), str(r_spd)])
		_check(not _rects_overlap(r_hint, r_spd), "A (%s): HintBox does not overlap SpeedPanel (%s vs %s)" % [str(vp_sz), str(r_hint), str(r_spd)])
		_check(not _rects_overlap(r_stack, r_hint), "A (%s): LeftToolStack does not overlap HintBox (%s vs %s)" % [str(vp_sz), str(r_stack), str(r_hint)])

		# Сценарий B: DELETE + _hole_mode (ContextActionBar + HoleToolPanel + HintBox + SpeedPanel)
		_ed._lt_open = false
		_ed._set_tool(_ed.TOOL.DELETE)
		_ed._toggle_hole_mode(1)
		_ed._sync_left_tool_panels()
		await process_frame
		await process_frame

		_check(_ed._ctx_bar.visible and _ed._hole_panel.visible, "B (%s): _ctx_bar and _hole_panel visible" % str(vp_sz))
		var r_hole: Rect2 = _ed._hole_panel.get_global_rect()
		r_ctx = _ed._ctx_bar.get_global_rect()
		r_stack = _ed._left_tool_stack.get_global_rect()
		r_hint = _ed._hint_box.get_global_rect()
		r_spd = _ed._spd_panel.get_global_rect()
		_check(not _rects_overlap(r_ctx, r_hole), "B (%s): ContextActionBar does not overlap HoleToolPanel" % str(vp_sz))
		_check(not _rects_overlap(r_stack, r_hint), "B (%s): LeftToolStack does not overlap HintBox" % str(vp_sz))
		_check(not _rects_overlap(r_hint, r_spd), "B (%s): HintBox does not overlap SpeedPanel" % str(vp_sz))
		_ed._toggle_hole_mode(0)

		# Сценарий C: UI.MENU (левый док) скрывает _left_tool_stack и _hint_box
		_ed._set_ui(_ed.UI.MENU)
		_ed._menu_tabs.current_tab = 1
		await process_frame
		await process_frame
		_check(not _ed._left_tool_stack.visible and not _ed._hint_box.visible, "C (%s): LeftToolStack and HintBox hidden when Menu dock open" % str(vp_sz))
		_ed._set_ui(_ed.UI.NONE)
		await process_frame

	print("  ✅ Layout non-overlap checks on 1280x720 and 1920x1080 OK")

	_cleanup()
	if _failed == 0:
		print("\n🎉 ALL P8 STAGE 5 EDITOR TOOLS UI TESTS PASSED!")
		quit(0)
	else:
		printerr("\n❌ P8 STAGE 5 TEST FAILED WITH %d ERRORS" % _failed)
		quit(1)
