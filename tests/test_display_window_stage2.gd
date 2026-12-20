extends SceneTree

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const DisplaySettingsSectionScript = preload("res://scripts/ui/display_settings_section.gd")

const TEST_CFG_PATH := "user://test_display_window_stage2.cfg"

var _nodes_to_free: Array[Node] = []


func _cleanup() -> void:
	for n in _nodes_to_free:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG_PATH)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _new_ss() -> Node:
	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TEST_CFG_PATH
	root.add_child(ss)
	_nodes_to_free.append(ss)
	return ss


func _init() -> void:
	print("--- Running test_display_window_stage2.gd ---")
	await process_frame
	_cleanup()

	var ss: Node = _new_ss()

	# 0. SettingsService должен работать даже при паузе дерева (PROCESS_MODE_ALWAYS)
	if not _check(ss.process_mode == Node.PROCESS_MODE_ALWAYS, "SettingsService must use PROCESS_MODE_ALWAYS"):
		return

	# 1. Фильтрация разрешений по размеру монитора
	var avail_1080: Array[int] = ss.get_available_resolution_indices(Vector2i(1920, 1080))
	if not _check(avail_1080 == [2, 3, 4, 5, 6], "1920x1080 screen must allow indices [2,3,4,5,6], got %s" % str(avail_1080)):
		return
	var avail_1366: Array[int] = ss.get_available_resolution_indices(Vector2i(1366, 768))
	if not _check(avail_1366 == [4, 5, 6], "1366x768 screen must allow indices [4,5,6], got %s" % str(avail_1366)):
		return
	var avail_4k: Array[int] = ss.get_available_resolution_indices(Vector2i(3840, 2160))
	if not _check(avail_4k == [0, 1, 2, 3, 4, 5, 6], "4K screen must allow all 7 resolutions, got %s" % str(avail_4k)):
		return
	var avail_tiny: Array[int] = ss.get_available_resolution_indices(Vector2i(800, 600))
	if not _check(avail_tiny == [6], "Tiny 800x600 screen must fallback to smallest resolution [6], got %s" % str(avail_tiny)):
		return

	if not _check(not ss.is_resolution_available_for_screen(0, Vector2i(1920, 1080)), "4K must not be available on 1920x1080"):
		return
	if not _check(ss.is_resolution_available_for_screen(5, Vector2i(1920, 1080)), "1280x720 must be available on 1920x1080"):
		return
	if not _check(ss.resolve_windowed_resolution_index(0, Vector2i(1366, 768)) == 4, "Too large preferred index 0 on 1366x768 must resolve to 4"):
		return
	if not _check(ss.resolve_windowed_resolution_index(5, Vector2i(1366, 768)) == 5, "Valid preferred index 5 on 1366x768 must stay 5"):
		return

	# 2. Безопасное зажатие и центрирование окна внутри usable_rect
	var usable_main := Rect2i(0, 0, 1920, 1040)
	var rect_720: Rect2i = SettingsServiceScript.compute_safe_window_rect(Vector2i(1280, 720), usable_main, Vector2i(16, 40), Vector2i(8, 32))
	if not _check(rect_720.size == Vector2i(1280, 720), "1280x720 window size must remain 1280x720, got %s" % str(rect_720.size)):
		return
	if not _check(rect_720.position.y - 32 >= usable_main.position.y, "1280x720 titlebar must not go above usable top"):
		return
	if not _check(rect_720.position == Vector2i(320, 172), "1280x720 client position expected (320, 172), got %s" % str(rect_720.position)):
		return

	var rect_1080: Rect2i = SettingsServiceScript.compute_safe_window_rect(Vector2i(1920, 1080), usable_main, Vector2i(16, 40), Vector2i(8, 32))
	if not _check(rect_1080.size == Vector2i(1904, 1000), "1920x1080 in 1920x1040 usable must clamp client size to 1904x1000, got %s" % str(rect_1080.size)):
		return
	if not _check(rect_1080.position == Vector2i(8, 32), "1920x1080 clamped outer window must start at (0,0) -> client (8,32), got %s" % str(rect_1080.position)):
		return

	var usable_second := Rect2i(1920, 40, 1920, 1040)
	var rect_second: Rect2i = SettingsServiceScript.compute_safe_window_rect(Vector2i(1600, 900), usable_second, Vector2i(16, 40), Vector2i(8, 32))
	var outer_second_pos: Vector2i = rect_second.position - Vector2i(8, 32)
	var outer_second_end: Vector2i = outer_second_pos + rect_second.size + Vector2i(16, 40)
	if not _check(outer_second_pos.x >= usable_second.position.x and outer_second_pos.y >= usable_second.position.y, "Second monitor window top-left must stay inside usable_rect"):
		return
	if not _check(outer_second_end.x <= usable_second.end.x and outer_second_end.y <= usable_second.end.y, "Second monitor window bottom-right must stay inside usable_rect"):
		return

	# 3. Переключение режимов, сигнал display_settings_changed, Alt+Enter и сохранение ключей
	var sig_state: Dictionary = {"count": 0}
	ss.display_settings_changed.connect(func() -> void: sig_state["count"] = int(sig_state["count"]) + 1)

	ss.set_window_mode(SettingsServiceScript.WINDOW_MODE_BORDERLESS, false)
	if not _check(ss.window_mode == SettingsServiceScript.WINDOW_MODE_BORDERLESS, "window_mode must become BORDERLESS (2)"):
		return
	var toggled_to: int = ss.toggle_fullscreen_windowed(false)
	if not _check(toggled_to == SettingsServiceScript.WINDOW_MODE_WINDOWED and ss.window_mode == 0, "toggle from borderless must switch to WINDOWED (0)"):
		return
	var toggled_back: int = ss.toggle_fullscreen_windowed(false)
	if not _check(toggled_back == SettingsServiceScript.WINDOW_MODE_BORDERLESS and ss.window_mode == 2, "toggle back from windowed must restore last fullscreen mode (BORDERLESS=2)"):
		return
	if not _check(int(sig_state["count"]) >= 3, "display_settings_changed must fire on mode switches, got %d" % int(sig_state["count"])):
		return

	ss.set_window_mode(SettingsServiceScript.WINDOW_MODE_WINDOWED, true)
	ss.set_resolution_index(5, true) # 1280x720

	var cfg_check := ConfigFile.new()
	if not _check(cfg_check.load(TEST_CFG_PATH) == OK, "Must load saved test cfg"):
		return
	if not _check(int(cfg_check.get_value("video", "window_mode", -1)) == 0, "video/window_mode key must save 0"):
		return
	if not _check(int(cfg_check.get_value("video", "resolution_index", -1)) == 5, "video/resolution_index key must save 5"):
		return

	var ss_reloaded: Node = _new_ss()
	if not _check(ss_reloaded.window_mode == 0 and ss_reloaded.resolution_index == 5, "Reloaded SettingsService must preserve window_mode=0 and resolution_index=5"):
		return

	# 4. Проверка хелперов Alt+Enter и защиты текстового ввода
	var ev_alt_enter := InputEventKey.new()
	ev_alt_enter.pressed = true
	ev_alt_enter.alt_pressed = true
	ev_alt_enter.keycode = KEY_ENTER
	if not _check(SettingsServiceScript.is_alt_enter_event(ev_alt_enter), "Alt+Enter must match"):
		return

	var ev_alt_kp := InputEventKey.new()
	ev_alt_kp.pressed = true
	ev_alt_kp.alt_pressed = true
	ev_alt_kp.keycode = KEY_KP_ENTER
	if not _check(SettingsServiceScript.is_alt_enter_event(ev_alt_kp), "Alt+KP_Enter must match"):
		return

	var ev_plain_enter := InputEventKey.new()
	ev_plain_enter.pressed = true
	ev_plain_enter.keycode = KEY_ENTER
	if not _check(not SettingsServiceScript.is_alt_enter_event(ev_plain_enter), "Plain Enter must NOT match Alt+Enter"):
		return

	var ev_ctrl_alt_enter := InputEventKey.new()
	ev_ctrl_alt_enter.pressed = true
	ev_ctrl_alt_enter.alt_pressed = true
	ev_ctrl_alt_enter.ctrl_pressed = true
	ev_ctrl_alt_enter.keycode = KEY_ENTER
	if not _check(not SettingsServiceScript.is_alt_enter_event(ev_ctrl_alt_enter), "Ctrl+Alt+Enter must NOT match Alt+Enter"):
		return

	var ev_echo := InputEventKey.new()
	ev_echo.pressed = true
	ev_echo.echo = true
	ev_echo.alt_pressed = true
	ev_echo.keycode = KEY_ENTER
	if not _check(not SettingsServiceScript.is_alt_enter_event(ev_echo), "Echo Alt+Enter must NOT match"):
		return

	var host_ctrl := Control.new()
	root.add_child(host_ctrl)
	_nodes_to_free.append(host_ctrl)
	var line_edit := LineEdit.new()
	host_ctrl.add_child(line_edit)
	var hidden_edit := LineEdit.new()
	hidden_edit.visible = false
	host_ctrl.add_child(hidden_edit)
	var btn := Button.new()
	host_ctrl.add_child(btn)
	if not _check(SettingsServiceScript.is_text_input_control(line_edit), "Visible LineEdit must block Alt+Enter"):
		return
	if not _check(not SettingsServiceScript.is_text_input_control(hidden_edit), "Hidden LineEdit must not block Alt+Enter"):
		return
	if not _check(not SettingsServiceScript.is_text_input_control(btn), "Button must not block Alt+Enter"):
		return

	# 5. Единый UI-компонент DisplaySettingsSection (Вариант А + синхронизация с Alt+Enter)
	var grid := GridContainer.new()
	grid.columns = 2
	host_ctrl.add_child(grid)

	ss.set_window_mode(SettingsServiceScript.WINDOW_MODE_FULLSCREEN, false)
	var section: Node = DisplaySettingsSectionScript.attach_to_grid(grid, ss)
	section.set_screen_size_override(Vector2i(1920, 1080))
	await process_frame

	if not _check(section.opt_window_mode.get_selected_id() == SettingsServiceScript.WINDOW_MODE_FULLSCREEN, "Fullscreen must be selected in opt_window_mode"):
		return
	if not _check(section.opt_resolution.disabled, "Resolution dropdown must be disabled in Fullscreen"):
		return
	if not _check(section.opt_resolution.get_item_text(0).contains("1920 × 1080"), "Disabled resolution text must show native 1920 × 1080"):
		return
	if not _check(section.lbl_resolution_hint.text.contains("FSR"), "Hint in Fullscreen must mention FSR"):
		return

	ss.set_window_mode(SettingsServiceScript.WINDOW_MODE_BORDERLESS, false)
	if not _check(section.opt_window_mode.get_selected_id() == SettingsServiceScript.WINDOW_MODE_BORDERLESS, "Borderless must sync in opt_window_mode"):
		return
	if not _check(section.opt_resolution.disabled, "Resolution dropdown must be disabled in Borderless"):
		return

	# Симулируем переключение Alt+Enter из Borderless -> Windowed
	ss.toggle_fullscreen_windowed(false)
	if not _check(section.opt_window_mode.get_selected_id() == SettingsServiceScript.WINDOW_MODE_WINDOWED, "Alt+Enter toggle must update opt_window_mode to Windowed"):
		return
	if not _check(not section.opt_resolution.disabled, "Resolution dropdown must become enabled in Windowed"):
		return
	if not _check(section.opt_resolution.item_count == 5, "1920x1080 screen in Windowed must list 5 resolutions, got %d" % section.opt_resolution.item_count):
		return
	if not _check(section.opt_resolution.get_item_id(0) == 2 and section.opt_resolution.get_item_text(0) == SettingsServiceScript.RESOLUTION_NAMES[2], "First item must use SettingsService.RESOLUTION_NAMES[2]"):
		return

	# Выбираем 1280x720 (id=5) в списке и проверяем обновление SettingsService
	var idx_720: int = section.opt_resolution.get_item_index(5)
	if not _check(idx_720 >= 0, "1280x720 (id=5) must be present in windowed list"):
		return
	section.opt_resolution.select(idx_720)
	section.opt_resolution.item_selected.emit(idx_720)
	if not _check(ss.resolution_index == 5, "Selecting 1280x720 in DisplaySettingsSection must set ss.resolution_index = 5"):
		return

	# 6. Проверка, что main_menu.gd и pause_menu.gd используют единый SettingsScreen, а SettingsScreen использует DisplaySettingsSection без дубликатов
	var mm_txt: String = FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
	var pm_txt: String = FileAccess.get_file_as_string("res://ui/pause_menu.gd")
	var ss_txt: String = FileAccess.get_file_as_string("res://ui/settings/settings_screen.gd")
	if not _check(mm_txt.contains("settings_screen.gd") and not mm_txt.contains("var res_names"), "main_menu.gd must use settings_screen.gd without local res_names"):
		return
	if not _check(pm_txt.contains("settings_screen.gd") and not pm_txt.contains("var res_names"), "pause_menu.gd must use settings_screen.gd without local res_names"):
		return
	if not _check(ss_txt.contains("display_settings_section.gd") and not ss_txt.contains("var res_names"), "settings_screen.gd must use display_settings_section.gd without local res_names"):
		return

	_cleanup()
	print("✅ test_display_window_stage2.gd PASSED")
	quit(0)
