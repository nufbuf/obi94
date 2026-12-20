extends SceneTree

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _init() -> void:
	print("--- Running test_settings_isolation.gd ---")

	# 1. Обычная игра не блокируется
	var args_test := PackedStringArray(["--headless", "-s", "res://tests/test_task_6_fov.gd"])
	if not _check(not SettingsServiceScript.should_block_headless_test_settings_write("user://settings.cfg", "windows", PackedStringArray([]), ""), "Real game must not be blocked"):
		return

	# 2. Изолированный запуск через tools/obi.py (OBI_ISOLATED_USERDATA=1) разрешает запись в песочницу
	if not _check(not SettingsServiceScript.should_block_headless_test_settings_write("user://settings.cfg", "headless", args_test, "1"), "Isolated test via obi.py must not be blocked"):
		return

	# 3. Неизолированный тест с отдельным custom_path не блокируется
	if not _check(not SettingsServiceScript.should_block_headless_test_settings_write("user://test_tmp.cfg", "headless", args_test, ""), "Custom cfg path must not be blocked"):
		return

	# 4. Обычный headless-сервер без tests/ в аргументах не блокируется
	var args_server := PackedStringArray(["--headless", "--path", "."])
	if not _check(not SettingsServiceScript.should_block_headless_test_settings_write("user://settings.cfg", "headless", args_server, ""), "Headless server must not be blocked"):
		return

	# 5. Неизолированный headless-тест, пытающийся писать в боевой user://settings.cfg, должен блокироваться
	if not _check(SettingsServiceScript.should_block_headless_test_settings_write("user://settings.cfg", "headless", args_test, ""), "Unisolated headless test writing user://settings.cfg must be blocked"):
		return
	var args_check := PackedStringArray(["--headless", "-s", "res://tools/obi_check.gd"])
	if not _check(SettingsServiceScript.should_block_headless_test_settings_write("user://settings.cfg", "headless", args_check, ""), "Unisolated obi_check.gd writing user://settings.cfg must be blocked"):
		return

	# 6. При запуске через tools/obi.py user:// реально смотрит в песочницу, а не в %USERPROFILE%/AppData/Roaming
	if OS.get_environment("OBI_ISOLATED_USERDATA") == "1":
		var ud: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
		var user_prof: String = OS.get_environment("USERPROFILE").replace("\\", "/").to_lower()
		if not user_prof.is_empty():
			var real_roaming: String = user_prof + "/appdata/roaming"
			if not _check(not ud.begins_with(real_roaming), "Isolated user_data_dir '%s' must NOT be inside '%s'" % [ud, real_roaming]):
				return

	print("✅ test_settings_isolation.gd PASSED")
	quit(0)
