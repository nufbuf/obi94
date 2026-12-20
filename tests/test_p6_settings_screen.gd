extends SceneTree
## Автотест Этапа 3 П6: единый SettingsScreen (контексты, поиск, Esc-стек) + композиция MainMenu/PauseMenu.

const SettingsScreenScript := preload("res://ui/settings/settings_screen.gd")
const InfoTipButtonScript := preload("res://ui/components/info_tip_button.gd")
const PauseMenuScript := preload("res://ui/pause_menu.gd")
const MainMenuScript := preload("res://scripts/ui/main_menu.gd")

var _cleanup_nodes: Array[Node] = []


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _cleanup() -> void:
	paused = false
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()


func _make_esc_event() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	return ev


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("--- Running test_p6_settings_screen.gd ---")
	await process_frame

	# 1. SettingsScreen: 3 контекста, eager FOV slider, 7 разделов, open_tab("logs")
	var scr: Control = SettingsScreenScript.new()
	scr.visible = true
	root.add_child(scr)
	_cleanup_nodes.append(scr)
	await process_frame

	if not _check(scr.process_mode == Node.PROCESS_MODE_ALWAYS, "SettingsScreen must have PROCESS_MODE_ALWAYS"):
		return
	if not _check(scr._nav_buttons.size() == 7 and scr._section_pages.size() == 7, "SettingsScreen must have 7 navigation sections"):
		return
	if not _check(scr.controller_panel != null and scr.controller_panel.is_embedded, "SettingsScreen must embed ControllerPanel with is_embedded=true"):
		return

	var fov_sliders: Array = []
	for s in scr.find_children("", "HSlider", true, false):
		var hs := s as HSlider
		if hs != null and is_equal_approx(hs.min_value, 60.0) and is_equal_approx(hs.max_value, 120.0) and is_equal_approx(hs.step, 1.0):
			fov_sliders.append(hs)
	if not _check(fov_sliders.size() == 1, "SettingsScreen must contain exactly 1 eager FOV HSlider (60..120 step 1), got %d" % fov_sliders.size()):
		return

	# Контекст MAIN_MENU
	scr.set_context(SettingsScreenScript.Context.MAIN_MENU)
	if not _check(scr._nick_input.visible and scr._nick_row_cell.visible and scr._world_map_section.visible and scr._btn_reset_all.visible, "MAIN_MENU must show nick, world map and reset button"):
		return
	if not _check(not scr._training_section.visible, "MAIN_MENU must hide training section"):
		return
	if not _check(not scr._system_tabs.is_tab_hidden(3), "MAIN_MENU must show Limits tab"):
		return

	# Контекст PAUSE_SOLO
	scr.set_context(SettingsScreenScript.Context.PAUSE_SOLO)
	if not _check(scr._training_section.visible, "PAUSE_SOLO must show training section"):
		return
	if not _check(not scr._nick_input.visible and not scr._nick_row_cell.visible and not scr._world_map_section.visible and not scr._btn_reset_all.visible, "PAUSE_SOLO must hide nick row, world map and reset button"):
		return
	if not _check(scr._system_tabs.is_tab_hidden(3), "PAUSE_SOLO must hide Limits tab"):
		return

	# Контекст PAUSE_NET
	scr.set_context(SettingsScreenScript.Context.PAUSE_NET)
	if not _check(not scr._training_section.visible and not scr._nick_input.visible and not scr._nick_row_cell.visible and not scr._world_map_section.visible and not scr._btn_reset_all.visible, "PAUSE_NET must hide training, nick row, world map and reset button"):
		return

	# open_tab("logs")
	scr.open_tab("logs")
	if not _check(scr.active_section_id == "system" and scr._system_tabs.current_tab == 0, "open_tab('logs') must activate system section and tab 0"):
		return

	# 2. Поиск по настройкам и контекстная фильтрация
	scr.set_context(SettingsScreenScript.Context.MAIN_MENU)
	var hits_fov: Array[Dictionary] = scr.search_settings("FOV")
	if not _check(not hits_fov.is_empty() and str(hits_fov[0].get("section_id", "")) == "camera_hud", "Search 'FOV' must match camera_hud"):
		return
	scr.open_search_result(hits_fov[0])
	if not _check(scr.active_section_id == "camera_hud" and scr._camera_tabs.current_tab == 0, "open_search_result('FOV') must switch to camera_hud/0"):
		return

	var hits_mouse: Array[Dictionary] = scr.search_settings("мышь")
	if not _check(not hits_mouse.is_empty() and str(hits_mouse[0].get("section_id", "")) == "controls", "Search 'мышь' must match controls"):
		return

	var hits_train_menu: Array[Dictionary] = scr.search_settings("тренировка")
	if not _check(hits_train_menu.is_empty(), "Search 'тренировка' must be filtered out in MAIN_MENU"):
		return
	scr.set_context(SettingsScreenScript.Context.PAUSE_SOLO)
	var hits_train_solo: Array[Dictionary] = scr.search_settings("тренировка")
	if not _check(not hits_train_solo.is_empty(), "Search 'тренировка' must be available in PAUSE_SOLO"):
		return

	# 3. Единый стек Esc в SettingsScreen (попап / диалог / прослушка -> затем закрытие окна)
	scr.set_context(SettingsScreenScript.Context.MAIN_MENU)
	scr.visible = true
	await process_frame

	var back_count: Array[int] = [0]
	scr.back_requested.connect(func() -> void: back_count[0] += 1)

	# 3a. InfoTipButton попап -> 1-й Esc закрывает только попап
	var tip_btns: Array = scr.find_children("", "Button", true, false)
	var info_btn: Button = null
	for b in tip_btns:
		if b.get_script() == InfoTipButtonScript:
			info_btn = b as Button
			break
	if not _check(info_btn != null, "SettingsScreen must contain InfoTipButton"):
		return
	info_btn.pressed.emit()
	await process_frame
	if not _check(info_btn.is_popup_open(), "InfoTipButton popup must open on press"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not info_btn.is_popup_open() and scr.visible and back_count[0] == 0, "1st Esc must close InfoTip popup only, keeping SettingsScreen open"):
		return

	# 3b. Диалог сброса -> 1-й Esc закрывает диалог, 2-й Esc закрывает SettingsScreen
	scr._btn_reset_all.pressed.emit()
	await process_frame
	if not _check(scr._confirm_reset.is_dialog_open(), "ConfirmReset dialog must open"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not scr._confirm_reset.is_dialog_open() and scr.visible and back_count[0] == 0, "1st Esc must close ConfirmReset dialog only"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not scr.visible and back_count[0] == 1, "2nd Esc must close SettingsScreen and emit back_requested"):
		return

	# 3c. Прослушка бинда в ControllerPanel -> Esc отменяет только прослушку
	scr.visible = true
	scr.select_section("controls")
	await process_frame
	scr.controller_panel._binding_mgr.start_listening(0, null)
	if not _check(scr.controller_panel.is_listening(), "ControllerPanel must enter listening state"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not scr.controller_panel.is_listening() and scr.visible, "Esc during bind listening must cancel listening only"):
		return

	scr.visible = false

	# 4. Единый стек Esc в PauseMenu + контракт resumed/PAUSE_NET
	var pm: Control = PauseMenuScript.new()
	root.add_child(pm)
	_cleanup_nodes.append(pm)
	await process_frame

	var resumed_count: Array[int] = [0]
	pm.resumed.connect(func() -> void: resumed_count[0] += 1)

	pm.open(true)
	if not _check(pm._settings_panel.context == SettingsScreenScript.Context.PAUSE_NET and not paused, "PauseMenu.open(true) must set PAUSE_NET and not pause tree"):
		return
	pm.open(false)
	if not _check(pm._settings_panel.context == SettingsScreenScript.Context.PAUSE_SOLO and paused, "PauseMenu.open(false) must set PAUSE_SOLO and pause tree"):
		return
	pm._on_logs_pressed()
	if not _check(pm._settings_panel.visible and not pm._main_card.visible and pm._settings_panel.active_section_id == "system", "PauseMenu._on_logs_pressed must open SettingsScreen on system/logs"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not pm._settings_panel.visible and pm._main_card.visible and pm.visible, "Esc in PauseMenu settings must return to PauseMenu main card"):
		return
	pm._on_quit_pressed()
	await process_frame
	if not _check(pm._confirm_quit.is_dialog_open(), "PauseMenu quit dialog must open"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not pm._confirm_quit.is_dialog_open() and pm.visible, "Esc on quit dialog must keep PauseMenu open"):
		return
	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not pm.visible and not paused and resumed_count[0] == 1, "Final Esc on PauseMenu must resume, unpause and emit resumed"):
		return

	# 5. Композиция MainMenu, плашка профиля, факты GEPRC Mark5, выравнивание иконок режимов и Esc
	var mm: Control = MainMenuScript.new()
	root.add_child(mm)
	_cleanup_nodes.append(mm)
	await process_frame

	var facts: String = mm._facts_text()
	if not _check(facts.contains("GEPRC MARK5 6S") and facts.contains("SPEEDX2 2107.5 1960KV") and facts.contains("650 грамм") and facts.contains("10.5 : 1") and facts.contains("155 км/ч"), "MainMenu._facts_text() must preserve GEPRC Mark5 prototype specs"):
		return

	if not _check(mm._menu_btns.size() == 6, "MainMenu primary column must have exactly 6 buttons, got %d" % mm._menu_btns.size()):
		return
	if not _check(mm._btn_player_card != null and mm._btn_player_card.visible, "MainMenu must have visible corner profile badge button"):
		return
	if not _check(not mm._menu_btns.any(func(b: AcidMenuButton) -> bool: return b == mm._btn_player_card), "Profile badge must be outside main 6-button column"):
		return

	var ff_icon: Texture2D = UIIcons.get_free_flight_mode_icon()
	if not _check(ff_icon != null and ff_icon.get_width() >= 64, "UIIcons.get_free_flight_mode_icon must return valid texture"):
		return
	var cards: Array = mm._mode_select.find_children("", "ModeCardButton", true, false)
	if not _check(cards.size() == 4, "ModeSelectOverlay must contain 4 ModeCardButton cards"):
		return
	for card in cards:
		var mc := card as ModeCardButton
		if not _check(mc.icon_size == 164, "All 4 mode cards must share equal icon_size=164, got %d" % mc.icon_size):
			return

	mm._on_settings_pressed()
	await process_frame
	if not _check(mm._settings_panel.visible and not mm._center_root.visible, "MainMenu settings must open SettingsScreen"):
		return

	# Проверка адаптивности размеров окна настроек для 1280x720 и 1920x1080 через SubViewport
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	root.add_child(sv)
	_cleanup_nodes.append(sv)
	var scr_vp: Control = SettingsScreenScript.new()
	scr_vp.visible = true
	sv.add_child(scr_vp)
	await process_frame
	var box_720: Vector2 = scr_vp._window_box.custom_minimum_size
	if not _check(box_720.x <= 1280.0 and box_720.y <= 720.0 and box_720.x >= 920.0, "SettingsScreen window must fit 1280x720, got %s" % str(box_720)):
		return
	sv.size = Vector2i(1920, 1080)
	await process_frame
	scr_vp._update_window_size()
	var box_1080: Vector2 = scr_vp._window_box.custom_minimum_size
	if not _check(box_1080.x > box_720.x and box_1080.y > box_720.y and box_1080.x <= 1920.0 and box_1080.y <= 1080.0, "SettingsScreen window must scale up cleanly for 1920x1080, got %s" % str(box_1080)):
		return
	sv.remove_child(scr_vp)
	scr_vp.free()

	root.push_input(_make_esc_event())
	await process_frame
	if not _check(not mm._settings_panel.visible and mm._center_root.visible, "Esc in MainMenu SettingsScreen must return to MainMenu"):
		return

	_cleanup()
	print("✅ test_p6_settings_screen.gd PASSED")
	quit(0)
