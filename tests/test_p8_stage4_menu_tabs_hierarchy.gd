extends SceneTree

# ==============================================================================
# test_p8_stage4_menu_tabs_hierarchy.gd:
# Тест Этапа 4 П8:
# - единый размер шрифта (14 px) и паддинги (10/5) для Button / ButtonPrimary / ButtonSecondary / ButtonDanger
# - одинаковая высота реальных кнопок меню без разнобоя
# - секции/карточки в «Арена» (сворачивание/разворачивание), «Настройки», «Карта», «Управление», «История», «Помощь»
# - сохранение ширины левого дока ~404 px (380..425)
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const PreviewTrashHelper := preload("res://scripts/ui/preview_trash_helper.gd")

const TMP_MAP_PATH := "user://test_p8_stage4_tmp.obimap"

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
	print("   P8 STAGE 4: MENU TABS ORDER & BUTTON HIERARCHY")
	print("=".repeat(58))
	call_deferred("_run")


func _run() -> void:
	var tmp_d := CustomMapIO.new_map("TestP8S4", "Tester", CustomMapIO.MAP_TYPE_DUEL, CustomMapIO.WORLD_MODE_OPEN)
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

	# 1. Проверка темы _ed_get_theme()
	var th: Theme = _ed._ed_get_theme()
	_check(th != null, "_ed_get_theme() returns Theme")
	if th != null:
		for tp in ["Button", "ButtonPrimary", "ButtonSecondary", "ButtonDanger"]:
			_check(th.get_font_size("font_size", tp) == 14, "%s font_size == 14 (got %d)" % [tp, th.get_font_size("font_size", tp)])
			var sb := th.get_stylebox("normal", tp)
			_check(sb != null, "%s has normal stylebox" % tp)
			if sb != null:
				_check(is_equal_approx(sb.content_margin_left, 10.0) and is_equal_approx(sb.content_margin_right, 10.0), "%s horizontal margin == 10" % tp)
				_check(is_equal_approx(sb.content_margin_top, 5.0) and is_equal_approx(sb.content_margin_bottom, 5.0), "%s vertical margin == 5" % tp)
	print("  ✅ _ed_get_theme() font_size & content_margin uniform OK")

	# 2. Открытие меню и проверка всех кнопок внутри _menu
	_ed._set_ui(_ed.UI.MENU)
	await process_frame
	_check(_ed._menu != null and _ed._menu.visible, "Menu opens on UI.MENU")

	var all_menu_btns: Array = _ed._menu.find_children("*", "Button", true, false)
	var checked_btn_count: int = 0
	var heights_by_var := {"ButtonPrimary": [], "ButtonSecondary": [], "ButtonDanger": []}
	for b_raw in all_menu_btns:
		var b := b_raw as Button
		if b == null:
			continue
		if b is CheckBox or b is CheckButton or b is OptionButton or b is ColorPickerButton or b is MenuButton:
			continue
		if b.get_parent() is OptionButton or b.get_parent() is ColorPickerButton:
			continue
		checked_btn_count += 1
		var fs: int = b.get_theme_font_size("font_size")
		_check(fs == 14, "Menu button '%s' (%s) font_size == 14 (got %d)" % [b.text, b.name, fs])
		var v_name := String(b.theme_type_variation)
		if heights_by_var.has(v_name) and not b.text.is_empty():
			if b.custom_minimum_size.y <= 0.0:
				(heights_by_var[v_name] as Array).append(b.get_combined_minimum_size().y)

	_check(checked_btn_count >= 30, "Checked at least 30 buttons in _menu (got %d)" % checked_btn_count)
	var all_heights: Array[float] = []
	for vk in heights_by_var.keys():
		var arr := heights_by_var[vk] as Array
		_check(not arr.is_empty(), "Found buttons with variation %s" % vk)
		for h in arr:
			all_heights.append(float(h))
	if not all_heights.is_empty():
		var min_h: float = all_heights[0]
		var max_h: float = all_heights[0]
		for h in all_heights:
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
		_check((max_h - min_h) <= 2.0, "Button heights across Primary/Secondary/Danger uniform within 2px (%.1f..%.1f)" % [min_h, max_h])
	print("  ✅ All menu buttons font_size == 14 and uniform height OK")

	# 3. Вкладка «Карта» (0)
	_ed._menu_tabs.current_tab = 0
	await process_frame
	for card_nm in ["CardMapLoad", "CardMapPassport", "CardMapProtect"]:
		_check(_ed._menu.find_child(card_nm, true, false) != null, "Карта has %s" % card_nm)

	# 4. Вкладка «Арена» (1) — док ~404 px + секции + сворачивание/разворачивание
	_ed._menu_tabs.current_tab = 1
	await process_frame
	var arena_w: float = _ed._menu.size.x
	_check(arena_w >= 380.0 and arena_w <= 425.0, "Арена dock width 380..425 (got %.1f)" % arena_w)
	for sec_nm in ["SectionArenaBounds", "SectionArenaEnv", "SectionArenaSurfaces", "SectionArenaMatch"]:
		_check(_ed._menu.find_child(sec_nm, true, false) != null, "Арена has %s" % sec_nm)

	var sec_env: Node = _ed._menu.find_child("SectionArenaEnv", true, false)
	if sec_env != null:
		var env_hdr := sec_env.find_child("SectionHeaderBtn", true, false) as Button
		var env_body := sec_env.find_child("SectionBody", true, false) as Control
		_check(env_hdr != null and env_body != null, "SectionArenaEnv has header and body")
		if env_hdr != null and env_body != null:
			_check(not env_body.visible, "SectionArenaEnv starts collapsed")
			env_hdr.pressed.emit()
			await process_frame
			_check(env_body.visible, "SectionArenaEnv expands on header click")
			env_hdr.pressed.emit()
			await process_frame
			_check(not env_body.visible, "SectionArenaEnv collapses on second header click")
	print("  ✅ Вкладка «Арена» sections & dock width OK")

	# 5. Вкладка «Настройки» (2) — док ~404 px + 3 секции
	_ed._menu_tabs.current_tab = 2
	await process_frame
	var set_w: float = _ed._menu.size.x
	_check(set_w >= 380.0 and set_w <= 425.0, "Настройки dock width 380..425 (got %.1f)" % set_w)
	for sec_nm in ["SectionSettingsCamera", "SectionSettingsSelection", "SectionSettingsEditor"]:
		_check(_ed._menu.find_child(sec_nm, true, false) != null, "Настройки has %s" % sec_nm)
	print("  ✅ Вкладка «Настройки» sections & dock width OK")

	# 6. Вкладка «Управление» (3) — поиск фильтрует строки клавиш
	_ed._menu_tabs.current_tab = 3
	await process_frame
	var search_edit := _ed._menu.find_child("KeysSearchEdit", true, false) as LineEdit
	_check(search_edit != null, "Управление has KeysSearchEdit")
	if search_edit != null:
		var count_visible := func() -> int:
			var cnt := 0
			for a in _ed.KEY_ORDER:
				var btn := _ed._key_btns[a] as Button
				var row := btn.get_parent() as Control
				if row != null and row.visible:
					cnt += 1
			return cnt
		var total_vis: int = count_visible.call()
		_check(total_vis == _ed.KEY_ORDER.size(), "All key rows visible initially (%d)" % total_vis)
		search_edit.text = "поворот"
		search_edit.text_changed.emit("поворот")
		await process_frame
		var filtered_vis: int = count_visible.call()
		_check(filtered_vis > 0 and filtered_vis < total_vis, "Search 'поворот' filters rows (%d of %d)" % [filtered_vis, total_vis])
		search_edit.text = ""
		search_edit.text_changed.emit("")
		await process_frame
		_check(count_visible.call() == total_vis, "Clearing search restores all rows")

	# 7. Вкладка «История» (4) — _hist_summary_lbl обновляется
	_ed._menu_tabs.current_tab = 4
	await process_frame
	_check(_ed._hist_summary_lbl != null, "История has _hist_summary_lbl")
	if _ed._hist_summary_lbl != null:
		_check(_ed._hist_summary_lbl.text.find("Шаг 0 из 0") >= 0, "Initial history summary == 'Шаг 0 из 0' (got '%s')" % _ed._hist_summary_lbl.text)
		_ed._undo.append({"objects": []})
		_ed._undo_names.append("Тест шаг")
		_ed._refresh_history()
		_check(_ed._hist_summary_lbl.text.find("Шаг 1 из 1") >= 0, "Updated history summary == 'Шаг 1 из 1' (got '%s')" % _ed._hist_summary_lbl.text)
		_ed._undo.clear()
		_ed._undo_names.clear()
		_ed._refresh_history()

	# 8. Вкладка «Помощь» (5) — 5 карточек в _help_cards_box
	_ed._menu_tabs.current_tab = 5
	await process_frame
	_check(_ed._help_cards_box != null and _ed._help_cards_box.get_child_count() == 5, "Помощь has 5 help cards (got %d)" % (_ed._help_cards_box.get_child_count() if _ed._help_cards_box != null else -1))
	print("  ✅ Вкладки «Карта», «Управление», «История», «Помощь» OK")

	_cleanup()
	if _failed == 0:
		print("\n🎉 ALL P8 STAGE 4 TESTS PASSED!")
		quit(0)
	else:
		printerr("\n❌ P8 STAGE 4 TEST FAILED WITH %d ERRORS" % _failed)
		quit(1)
