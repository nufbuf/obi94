extends SceneTree

const ControllerPanelScript := preload("res://ui/controller_panel.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const ButtonBindingManagerScript := preload("res://ui/controller/button_binding_manager.gd")

const TEST_CFG := "user://test_p5_stage4.cfg"
var _nodes_to_free: Array[Node] = []


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		printerr("FAIL: " + msg)
		_cleanup()
		quit(1)
		return false
	return true


func _cleanup() -> void:
	for i in range(_nodes_to_free.size() - 1, -1, -1):
		var n: Node = _nodes_to_free[i]
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	var dir_acc := DirAccess.open("user://")
	if dir_acc and dir_acc.file_exists("test_p5_stage4.cfg"):
		dir_acc.remove("test_p5_stage4.cfg")


func _init() -> void:
	print("--- Running test_p5_stage4_controller_tabs_kbm_ui.gd ---")
	await process_frame
	_cleanup()

	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_nodes_to_free.append(ss)
	ss.reset_kbm_to_defaults(true)
	ss.reset_throw_bindings()
	ss.reset_pass_bindings()

	var cp := ControllerPanelScript.new()
	cp.ss = ss
	root.add_child(cp)
	_nodes_to_free.append(cp)

	# 1. Наличие 3 вкладок и переключение
	if not _check(cp.device_tab_buttons.size() == 3 and cp.device_tab_panels.size() == 3, "Must have 3 device tabs and panels"):
		return
	if not _check(cp.live_input_strip != null, "LiveInputStrip must be created"):
		return

	cp.select_device_tab(2, true)
	if not _check(cp.active_device_tab == 2 and ss.active_device_tab == 2, "Selecting KBM tab must update active_device_tab"):
		return
	if not _check(cp.device_tab_panels[2].visible and not cp.device_tab_panels[0].visible and not cp.device_tab_panels[1].visible, "Only KBM tab panel must be visible"):
		return
	if not _check(cp.live_input_strip.show_kbm_square == true, "LiveInputStrip must show KBM mini-square on KBM tab"):
		return

	cp.select_device_tab(0, true)
	if not _check(cp.live_input_strip.show_kbm_square == false and cp.device_tab_panels[0].visible, "Switching back to FPV tab must hide KBM mini-square"):
		return

	# 2. Выбор Mode 1-4 синхронизирован между FPV и Геймпадом
	if not _check(cp.opt_stick_mode_fpv != null and cp.opt_stick_mode_gamepad != null, "Stick mode OptionButtons must exist on both FPV and Gamepad tabs"):
		return
	cp.opt_stick_mode_fpv.select(2)
	cp.opt_stick_mode_fpv.item_selected.emit(2)
	if not _check(ss.stick_mode == 3 and cp.opt_stick_mode_gamepad.selected == 2, "Selecting Mode 3 on FPV must sync ss.stick_mode and Gamepad selector"):
		return

	# 3. Переключение пресетов KBM
	cp.select_device_tab(2, true)
	var kbm_tab := cp._kbm_tab
	if not _check(kbm_tab != null and kbm_tab.opt_kbm_preset != null, "KbmTabBuilder must be initialized"):
		return
	kbm_tab.opt_kbm_preset.select(2)
	kbm_tab.opt_kbm_preset.item_selected.emit(2)
	if not _check(ss.kbm_preset == 2 and ss.kbm_mouse_method == 1, "FPS preset must set kbm_preset=2 and kbm_mouse_method=1"):
		return
	kbm_tab.opt_kbm_preset.select(0)
	kbm_tab.opt_kbm_preset.item_selected.emit(0)
	if not _check(ss.kbm_preset == 0 and ss.kbm_mouse_method == 0, "Square+ASDF preset must set kbm_preset=0 and kbm_mouse_method=0"):
		return

	# 4. Интерактивный замер квадрата мышью
	kbm_tab.start_square_measure()
	if not _check(cp.is_listening() and kbm_tab.is_measuring_square(), "ControllerPanel.is_listening must be true during square measurement"):
		return
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(240.0, 0.0)
	mm.screen_relative = Vector2(240.0, 0.0)
	kbm_tab.handle_measure_input(mm, null)
	var ok_measure: bool = kbm_tab.commit_square_measure()
	if not _check(ok_measure and is_equal_approx(ss.kbm_square_calibrated_px, 240.0), "Square measurement must save 240 px"):
		return
	if not _check(ss.kbm_square_size_cm >= 3.0 and not kbm_tab.is_measuring_square(), "Square measurement must update cm and exit measure mode"):
		return

	# 5. ButtonBindingManager: KBM клавиши, запрет, детект конфликтов и Пас
	var mgr := cp._binding_mgr
	var bind_ok: Dictionary = mgr.bind_kbm_key_direct("recenter", KEY_C)
	if not _check(bool(bind_ok.get("ok", false)) and int(ss.kbm_flight_bindings["recenter"]) == KEY_C, "KBM recenter must rebind to KEY_C"):
		return

	var bind_forbid: Dictionary = mgr.bind_kbm_key_direct("recenter", KEY_F3)
	if not _check(not bool(bind_forbid.get("ok", false)) and str(bind_forbid.get("error", "")) == "forbidden", "Forbidden key KEY_F3 must be rejected"):
		return

	var conf_throw: Array[String] = ButtonBindingManagerScript.detect_kbm_key_conflicts(ss, "recenter", KEY_R)
	var conf_pass: Array[String] = ButtonBindingManagerScript.detect_kbm_key_conflicts(ss, "recenter", KEY_E)
	var conf_chat: Array[String] = ButtonBindingManagerScript.detect_kbm_key_conflicts(ss, "recenter", KEY_Y)
	if not _check("Бросок мяча" in conf_throw and "Пас" in conf_pass and "Чат" in conf_chat, "Conflict detector must catch Throw (KEY_R), Pass (KEY_E) and Chat (KEY_Y)"):
		return

	mgr.start_listening(ButtonBindingManagerScript.PASS_SLOT_BASE + 0, null)
	var pass_ev := InputEventKey.new()
	pass_ev.pressed = true
	pass_ev.keycode = KEY_Q
	pass_ev.physical_keycode = KEY_Q
	mgr.handle_input(pass_ev, null)
	if not _check(ss.pass_bindings[0].get("type", "") == "key" and int(ss.pass_bindings[0].get("code", 0)) == KEY_Q, "Pass slot 0 must be rebound to KEY_Q"):
		return

	# 6. Сброс KBM к стандартным
	kbm_tab.btn_kbm_reset.pressed.emit()
	if not _check(ss.kbm_preset == 0 and is_equal_approx(ss.kbm_square_size_cm, 10.0) and ss.kbm_mouse_dpi == 800, "Reset KBM must restore preset 0, 10 cm, 800 DPI"):
		return
	if not _check(int(ss.kbm_flight_bindings["recenter"]) == KEY_SPACE and int(ss.kbm_flight_bindings["yaw_strong_l"]) == KEY_S and int(ss.kbm_flight_bindings["yaw_strong_r"]) == KEY_D and int(ss.kbm_flight_bindings["yaw_weak_l"]) == KEY_A and int(ss.kbm_flight_bindings["yaw_weak_r"]) == KEY_F, "Reset KBM must restore Space/ASDF bindings"):
		return

	# 7. Обновление LiveInputStrip
	cp.live_input_strip.apply_snapshot({
		"active_source": "kbm",
		"device_type": "kbm",
		"axes_norm": {"throttle": 0.0, "throttle_unit": 0.5, "yaw": -0.5, "pitch": 0.25, "roll": 1.0},
		"kbm": {"square_side_px": 315.0, "mouse_norm": Vector2(0.5, -0.25), "keys_held": {"yaw_strong_l": true}},
	})
	if not _check(cp.live_input_strip.lbl_thr_pct.text == "50%" and cp.live_input_strip.lbl_yaw_pct.text == "-50%" and cp.live_input_strip.lbl_pit_pct.text == "+25%" and cp.live_input_strip.lbl_rol_pct.text == "+100%", "LiveInputStrip must render percentage labels from snapshot"):
		return
	if not _check(cp.live_input_strip.lbl_source.text == "Клавиатура и мышь", "LiveInputStrip must show active source label"):
		return

	# 8. Проверка использования SettingsScreen в main_menu.gd и tab_ctl.is_embedded = true в settings_screen.gd
	var mm_src: String = FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
	if not _check(mm_src.contains("settings_screen.gd"), "main_menu.gd must use settings_screen.gd"):
		return
	var scr_src: String = FileAccess.get_file_as_string("res://ui/settings/settings_screen.gd")
	var ctl_pos: int = scr_src.find("var tab_ctl = ControllerPanelScript.new()")
	if not _check(ctl_pos != -1, "settings_screen.gd must instantiate ControllerPanelScript"):
		return
	var ctl_slice: String = scr_src.substr(ctl_pos, 260)
	if not _check(ctl_slice.find("tab_ctl.is_embedded = true") != -1, "settings_screen.gd must set tab_ctl.is_embedded = true"):
		return

	_cleanup()
	print("✓ test_p5_stage4_controller_tabs_kbm_ui.gd PASSED")
	quit(0)
