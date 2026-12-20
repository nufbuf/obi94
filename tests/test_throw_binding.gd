extends SceneTree

const SettingsService = preload("res://scripts/autoload/settings_service.gd")

func _init() -> void:
	print("--- Running test_throw_binding.gd ---")
	var ss = SettingsService.new()
	root.add_child(ss)
	ss.reset_throw_bindings()

	# 1. Умолчания (3 слота)
	assert(ss.throw_bindings.size() == 3, "Expected 3 throw bindings, got %d" % ss.throw_bindings.size())
	assert(ss.throw_bindings[0]["type"] == "key" and ss.throw_bindings[0]["code"] == KEY_R, "Slot 0 should be KEY_R")
	assert(ss.throw_bindings[1]["type"] == "mouse" and ss.throw_bindings[1]["button"] == MOUSE_BUTTON_LEFT, "Slot 1 should be MOUSE_BUTTON_LEFT")
	assert(ss.throw_bindings[2]["type"] == "joy_button" and ss.throw_bindings[2]["button"] == JOY_BUTTON_RIGHT_SHOULDER, "Slot 2 should be RIGHT_SHOULDER")

	# 2. set_throw_binding создаёт события в InputMap
	var events_init = InputMap.action_get_events(ss.ACTION_THROW)
	assert(events_init.size() == 3, "Expected 3 events in InputMap, got %d" % events_init.size())

	# 3. Повторное назначение той же кнопки очищает прежний слот
	var ok_f0 = ss.set_throw_binding(0, {"type": "key", "code": KEY_F})
	assert(ok_f0, "Setting KEY_F in slot 0 failed")
	assert(ss.throw_bindings[0]["code"] == KEY_F, "Slot 0 should now be KEY_F")

	var ok_f1 = ss.set_throw_binding(1, {"type": "key", "code": KEY_F})
	assert(ok_f1, "Setting KEY_F in slot 1 failed")
	assert(ss.throw_bindings[1]["code"] == KEY_F, "Slot 1 should now be KEY_F")
	assert(ss.throw_bindings[0].is_empty(), "Slot 0 should be cleared after re-assigning KEY_F to slot 1")

	# 4. Запрещённые клавиши отклоняются
	for forbidden in ss.FORBIDDEN_KEYS:
		var ok_forbid = ss.set_throw_binding(0, {"type": "key", "code": forbidden})
		assert(not ok_forbid, "Forbidden key %d should be rejected" % forbidden)

	# 5. Запись и чтение settings.cfg (через custom_path) возвращают те же слоты
	var test_path = "user://test_throw_bindings.cfg"
	ss.set_throw_binding(0, {"type": "key", "code": KEY_T})
	ss.set_throw_binding(1, {"type": "mouse", "button": MOUSE_BUTTON_RIGHT})
	ss.set_throw_binding(2, {"type": "joy_button", "button": JOY_BUTTON_A})
	ss.save_settings(test_path)

	var ss2 = SettingsService.new()
	root.add_child(ss2)
	ss2.load_settings(test_path)
	assert(ss2.throw_bindings[0]["code"] == KEY_T, "Loaded slot 0 should be KEY_T")
	assert(ss2.throw_bindings[1]["button"] == MOUSE_BUTTON_RIGHT, "Loaded slot 1 should be MOUSE_BUTTON_RIGHT")
	assert(ss2.throw_bindings[2]["button"] == JOY_BUTTON_A, "Loaded slot 2 should be JOY_BUTTON_A")

	# 6. Ось: событие InputEventJoypadMotion с axis_value = 1.0 срабатывает на +-биндинге и не срабатывает на --биндинге
	ss.set_throw_binding(0, {"type": "joy_axis", "axis": 4, "dir": 1})
	ss.clear_throw_binding(1)
	ss.clear_throw_binding(2)

	var motion_pos = InputEventJoypadMotion.new()
	motion_pos.axis = 4 as JoyAxis
	motion_pos.axis_value = 1.0
	assert(motion_pos.is_action_pressed(ss.ACTION_THROW), "motion_pos (+1.0) should trigger + dir binding")

	var motion_neg = InputEventJoypadMotion.new()
	motion_neg.axis = 4 as JoyAxis
	motion_neg.axis_value = -1.0
	assert(not motion_neg.is_action_pressed(ss.ACTION_THROW), "motion_neg (-1.0) should NOT trigger + dir binding")

	# Проверим - dir биндинг
	ss.set_throw_binding(0, {"type": "joy_axis", "axis": 4, "dir": -1})
	assert(not motion_pos.is_action_pressed(ss.ACTION_THROW), "motion_pos (+1.0) should NOT trigger - dir binding")
	assert(motion_neg.is_action_pressed(ss.ACTION_THROW), "motion_neg (-1.0) should trigger - dir binding")

	# 7. У события геймпада device == -1
	ss.set_throw_binding(0, {"type": "joy_button", "button": JOY_BUTTON_B})
	var evs = InputMap.action_get_events(ss.ACTION_THROW)
	var found_joy = false
	for ev in evs:
		if ev is InputEventJoypadButton:
			found_joy = true
			assert(ev.device == -1, "Joypad button device must be -1, got %d" % ev.device)
	assert(found_joy, "Joypad button event must be found in InputMap")

	# Очистка
	ss.reset_throw_bindings()
	ss.queue_free()
	ss2.queue_free()
	var dir_access = DirAccess.open("user://")
	if dir_access and dir_access.file_exists("test_throw_bindings.cfg"):
		dir_access.remove("test_throw_bindings.cfg")

	print("✓ test_throw_binding.gd PASSED")
	quit(0)
