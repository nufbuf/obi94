extends SceneTree

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")

const TEST_FILES: Array[String] = [
	"user://test_settings_migration_v0.cfg",
	"user://test_settings_migration_v2_from_v0.cfg",
	"user://test_settings_migration_v1_to_v2.cfg",
	"user://test_settings_migration_v2_from_v1.cfg",
	"user://test_settings_migration_v2_to_v3.cfg",
	"user://test_settings_migration_v3_from_v2.cfg",
	"user://test_settings_migration_v2_noguid.cfg",
	"user://test_settings_migration_v999.cfg",
	"user://test_settings_migration_v999_nocalib.cfg",
]

var _nodes_to_free: Array[Node] = []


func _cleanup() -> void:
	for n in _nodes_to_free:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	for p in TEST_FILES:
		var abs_path: String = ProjectSettings.globalize_path(p)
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


func _new_ss(cfg_path: String) -> Node:
	var ss: Node = SettingsServiceScript.new()
	ss.save_path = cfg_path
	root.add_child(ss)
	_nodes_to_free.append(ss)
	return ss


func _init() -> void:
	print("--- Running test_settings_migration.gd ---")
	await process_frame
	_cleanup()

	var v0_path: String = TEST_FILES[0]
	var v2_from_v0_path: String = TEST_FILES[1]
	var v1_path: String = TEST_FILES[2]
	var v2_from_v1_path: String = TEST_FILES[3]
	var v2_path: String = TEST_FILES[4]
	var v3_from_v2_path: String = TEST_FILES[5]
	var v2_noguid_path: String = TEST_FILES[6]
	var v999_path: String = TEST_FILES[7]
	var v999_nocalib_path: String = TEST_FILES[8]

	# 1. Проверка константы текущей версии схемы
	if not _check(SettingsServiceScript.SETTINGS_SCHEMA_VERSION == 3, "Expected SETTINGS_SCHEMA_VERSION == 3"):
		return

	# 2. Загрузка v0 (без секции [meta]) и сохранение всех ключевых настроек
	var cfg_v0 := ConfigFile.new()
	cfg_v0.set_value("game", "player_name", "MigrationPilot")
	cfg_v0.set_value("calibration", "axis_throttle", 2)
	cfg_v0.set_value("calibration", "inv_throttle", false)
	cfg_v0.set_value("calibration", "throttle_half_range", true)
	cfg_v0.set_value("calibration", "axis_yaw", 3)
	cfg_v0.set_value("calibration", "inv_yaw", true)
	cfg_v0.set_value("calibration", "axis_pitch", 0)
	cfg_v0.set_value("calibration", "inv_pitch", false)
	cfg_v0.set_value("calibration", "axis_roll", 1)
	cfg_v0.set_value("calibration", "inv_roll", false)
	# Намеренно пишем только легаси-ключи FOV/tilt (без [display] camera_fov/camera_tilt)
	cfg_v0.set_value("calibration", "fov_angle", 104.0)
	cfg_v0.set_value("calibration", "camera_angle", 32.5)
	cfg_v0.set_value("calibration", "deadzone", 0.12)
	cfg_v0.set_value("calibration", "device_guid", "TEST-GUID-001")

	cfg_v0.set_value("throttle", "start", 5)
	cfg_v0.set_value("throttle", "end", 95)
	cfg_v0.set_value("throttle", "mid", 30)
	cfg_v0.set_value("throttle", "expo", 45)
	cfg_v0.set_value("throttle", "idle", 0.08)

	cfg_v0.set_value("rates", "link_roll_pitch", false)
	cfg_v0.set_value("rates", "gyro_response_mode", 2)
	cfg_v0.set_value("rates", "profile", {
		"profile_name": "CustomV0",
		"stick_deadband": 0.11,
		"roll": {"rc_rate": 1.15, "super_rate": 0.62, "expo": 0.18},
		"pitch": {"rc_rate": 1.05, "super_rate": 0.58, "expo": 0.22},
		"yaw": {"rc_rate": 0.90, "super_rate": 0.50, "expo": 0.10},
	})

	cfg_v0.set_value("controls", "throw_bindings", [
		{"type": "key", "code": KEY_T},
		{"type": "mouse", "button": MOUSE_BUTTON_RIGHT},
		{"type": "joy_button", "button": JOY_BUTTON_B},
	])
	cfg_v0.set_value("controls", "ask_pass_binding", {"type": "key", "code": KEY_H})
	cfg_v0.set_value("controls", "ask_pass_hold_sec", 0.65)

	cfg_v0.set_value("video", "window_mode", 0)
	cfg_v0.set_value("video", "resolution_index", 4)
	# Намеренно пишем только легаси vsync_enabled (без vsync_mode)
	cfg_v0.set_value("video", "vsync_enabled", true)
	cfg_v0.set_value("video", "fps_limit", 144)
	cfg_v0.set_value("video", "render_scale", 0.75)
	cfg_v0.set_value("video", "anti_aliasing", 2)
	cfg_v0.set_value("video", "shadows_enabled", false)
	cfg_v0.set_value("video", "glow_enabled", false)
	cfg_v0.set_value("video", "fast_sky_enabled", true)
	cfg_v0.set_value("video", "graphics_quality_preset", 3)
	cfg_v0.set_value("video", "low_latency_mode", true)

	cfg_v0.set_value("audio", "audio_calibrated_v3", true)
	cfg_v0.set_value("audio", "volume_master", 0.85)
	cfg_v0.set_value("audio", "volume_sfx", 0.72)
	cfg_v0.set_value("audio", "volume_music", 0.35)
	cfg_v0.set_value("audio", "volume_motors", 0.64)
	cfg_v0.set_value("audio", "volume_ui", 0.91)
	cfg_v0.set_value("audio", "volume_drone_local", 0.77)
	cfg_v0.set_value("audio", "volume_drone_ally", 0.44)
	cfg_v0.set_value("audio", "volume_drone_enemy", 0.66)
	cfg_v0.set_value("audio", "propeller_sound_index", 2)
	cfg_v0.set_value("audio", "sfx_volumes", {"goal_scored": 0.95, "ui_click": 0.42})

	if not _check(cfg_v0.save(v0_path) == OK, "Failed to write v0 fixture"):
		return
	var v0_raw_before: String = FileAccess.get_file_as_string(v0_path)

	var ss: Node = _new_ss(v0_path)
	if not _check(ss.loaded_schema_version == 0, "Expected loaded_schema_version == 0 for v0 file"):
		return
	if not _check(ss.player_name == "MigrationPilot", "v0 player_name lost"):
		return
	if not _check(is_equal_approx(ss.fov_angle, 104.0), "v0 legacy fov_angle lost"):
		return
	if not _check(is_equal_approx(ss.camera_angle, 32.5), "v0 legacy camera_angle lost"):
		return
	if not _check(ss.axis_throttle == 2 and not ss.inv_throttle and ss.throttle_half_range, "v0 throttle calibration lost"):
		return
	if not _check(ss.axis_yaw == 3 and ss.inv_yaw and ss.axis_pitch == 0 and not ss.inv_pitch and ss.axis_roll == 1 and not ss.inv_roll, "v0 stick calibration lost"):
		return
	if not _check(is_equal_approx(ss.deadzone, 0.12) and ss.device_guid == "TEST-GUID-001", "v0 deadzone/device_guid lost"):
		return
	if not _check(not ss.link_roll_pitch and ss.gyro_response_mode == 2, "v0 rates flags lost"):
		return
	if not _check(ss.rate_profile.profile_name == "CustomV0" and is_equal_approx(ss.rate_profile.roll.rc_rate, 1.15) and is_equal_approx(ss.rate_profile.pitch.rc_rate, 1.05) and is_equal_approx(ss.rate_profile.yaw.rc_rate, 0.90), "v0 rate_profile lost"):
		return
	if not _check(ss.throw_bindings.size() == 3 and int(ss.throw_bindings[0].get("code", -1)) == KEY_T and int(ss.throw_bindings[1].get("button", -1)) == MOUSE_BUTTON_RIGHT and int(ss.throw_bindings[2].get("button", -1)) == JOY_BUTTON_B, "v0 throw_bindings lost"):
		return
	if not _check(int(ss.ask_pass_binding.get("code", -1)) == KEY_H and is_equal_approx(ss.ask_pass_hold_sec, 0.65), "v0 ask_pass binding lost"):
		return
	if not _check(ss.window_mode == 0 and ss.resolution_index == 4 and ss.vsync_mode == ss.VSYNC_ON and ss.vsync_enabled and ss.fps_limit == 144 and is_equal_approx(ss.render_scale, 0.75) and ss.anti_aliasing == 2 and not ss.shadows_enabled and not ss.glow_enabled and ss.fast_sky_enabled and ss.graphics_quality_preset == 3 and ss.low_latency_mode, "v0 display/video settings lost"):
		return
	if not _check(is_equal_approx(ss.volume_master, 0.85) and is_equal_approx(ss.volume_sfx, 0.72) and is_equal_approx(ss.volume_music, 0.35) and is_equal_approx(ss.volume_motors, 0.64) and is_equal_approx(ss.volume_ui, 0.91) and ss.propeller_sound_index == 2 and is_equal_approx(float(ss.sfx_volumes.get("goal_scored", 0.0)), 0.95), "v0 audio settings lost"):
		return
	if not _check(FileAccess.get_file_as_string(v0_path) == v0_raw_before, "load_settings(v0) should not overwrite v0 file on disk"):
		return

	# 3. Запись schema_version = 3 при сохранении v0 -> v3
	ss.save_settings(v2_from_v0_path)
	var written_v2 := ConfigFile.new()
	if not _check(written_v2.load(v2_from_v0_path) == OK, "Failed to read saved v3 file"):
		return
	if not _check(written_v2.has_section_key("meta", "schema_version") and int(written_v2.get_value("meta", "schema_version", -1)) == 3, "Saved v3 file must contain [meta] schema_version = 3"):
		return
	if not _check(str(written_v2.get_value("game", "player_name", "")) == "MigrationPilot", "Saved v3 player_name mismatch"):
		return
	if not _check(is_equal_approx(float(written_v2.get_value("display", "camera_fov", 0.0)), 104.0), "Saved v3 display/camera_fov mismatch"):
		return
	if not _check(int(written_v2.get_value("video", "vsync_mode", -1)) == ss.VSYNC_ON, "Saved v3 video/vsync_mode mismatch"):
		return

	# 4. Повторная загрузка сохранённого v3
	var ss2: Node = _new_ss(v2_from_v0_path)
	if not _check(ss2.loaded_schema_version == 3, "Expected loaded_schema_version == 3 for saved v3 file"):
		return
	if not _check(ss2.player_name == "MigrationPilot" and is_equal_approx(ss2.fov_angle, 104.0) and is_equal_approx(ss2.camera_angle, 32.5), "v2 reload mismatch (basic/camera)"):
		return
	if not _check(ss2.axis_throttle == 2 and ss2.axis_yaw == 3 and ss2.inv_yaw and ss2.device_guid == "TEST-GUID-001", "v2 reload mismatch (calibration)"):
		return
	if not _check(not ss2.link_roll_pitch and ss2.gyro_response_mode == 2 and ss2.rate_profile.profile_name == "CustomV0" and is_equal_approx(ss2.rate_profile.pitch.rc_rate, 1.05), "v2 reload mismatch (rates)"):
		return
	if not _check(int(ss2.throw_bindings[0].get("code", -1)) == KEY_T and int(ss2.ask_pass_binding.get("code", -1)) == KEY_H, "v2 reload mismatch (bindings)"):
		return
	if not _check(ss2.window_mode == 0 and ss2.vsync_mode == ss2.VSYNC_ON and ss2.fps_limit == 144 and is_equal_approx(ss2.volume_master, 0.85) and ss2.propeller_sound_index == 2, "v2 reload mismatch (video/audio)"):
		return

	# 4б. Миграция v1 -> v2 (зажим FOV <= 120, дефолты Lens и фильтров повторов, сохранение старых ключей)
	var cfg_v1 := ConfigFile.new()
	cfg_v1.set_value("meta", "schema_version", 1)
	cfg_v1.set_value("game", "player_name", "PilotV1")
	cfg_v1.set_value("display", "camera_fov", 130.0)
	cfg_v1.set_value("display", "camera_tilt", 29.5)
	cfg_v1.set_value("video", "vsync_mode", ss.VSYNC_MAILBOX)
	cfg_v1.set_value("video", "fps_limit", 165)
	cfg_v1.set_value("audio", "audio_calibrated_v3", true)
	cfg_v1.set_value("audio", "audio_calibrated_v4", true)
	cfg_v1.set_value("audio", "volume_master", 0.71)
	cfg_v1.set_value("demos", "enabled", true)
	if not _check(cfg_v1.save(v1_path) == OK, "Failed to write v1 fixture"):
		return
	var v1_raw_before: String = FileAccess.get_file_as_string(v1_path)

	var ss_v1: Node = _new_ss(v1_path)
	if not _check(ss_v1.loaded_schema_version == 1, "Expected loaded_schema_version == 1 for v1 file"):
		return
	if not _check(ss_v1.player_name == "PilotV1" and is_equal_approx(ss_v1.camera_angle, 29.5) and ss_v1.vsync_mode == ss.VSYNC_MAILBOX and ss_v1.fps_limit == 165 and is_equal_approx(ss_v1.volume_master, 0.71), "v1 settings lost during v1->v2 migration"):
		return
	if not _check(is_equal_approx(ss_v1.fov_angle, 120.0), "v1 camera_fov 130 must clamp to 120.0 in v2"):
		return
	if not _check(ss_v1.lens_mode == SettingsServiceScript.LENS_OFF and is_equal_approx(ss_v1.lens_strength, SettingsServiceScript.LENS_STRENGTH_DEFAULT), "v1->v2 must populate default Lens settings"):
		return
	if not _check(ss_v1.demo_rec_football_solo and ss_v1.demo_rec_football_net and ss_v1.demo_rec_duel_solo and ss_v1.demo_rec_duel_net and not ss_v1.demo_rec_workshop_flight and not ss_v1.demo_rec_editor_test, "v1->v2 must populate default demo record filters"):
		return
	if not _check(FileAccess.get_file_as_string(v1_path) == v1_raw_before, "load_settings(v1) should not overwrite v1 file on disk"):
		return

	ss_v1.save_settings(v2_from_v1_path)
	var ss_v2_reloaded: Node = _new_ss(v2_from_v1_path)
	if not _check(ss_v2_reloaded.loaded_schema_version == 3, "Expected loaded_schema_version == 3 after saving migrated v1"):
		return
	if not _check(ss_v2_reloaded.player_name == "PilotV1" and is_equal_approx(ss_v2_reloaded.fov_angle, 120.0), "v3 reload after v1 migration mismatch"):
		return

	# 4в. Миграция v2 -> v3 (Range, Mode, KBM-квадрат/ASDF/колёсико, pass_bindings с освобождением KEY_F)
	var cfg_v2 := ConfigFile.new()
	cfg_v2.set_value("meta", "schema_version", 2)
	cfg_v2.set_value("game", "player_name", "PilotV2")
	cfg_v2.set_value("calibration", "device_guid", "FPV-RADIO-V2")
	cfg_v2.set_value("calibration", "axis_throttle", 2)
	cfg_v2.set_value("audio", "audio_calibrated_v3", true)
	cfg_v2.set_value("audio", "audio_calibrated_v4", true)
	cfg_v2.set_value("kbm", "mouse_sens", 1.25)
	if not _check(cfg_v2.save(v2_path) == OK, "Failed to write v2 fixture"):
		return
	var v2_raw_before: String = FileAccess.get_file_as_string(v2_path)

	var ss_v2: Node = _new_ss(v2_path)
	if not _check(ss_v2.loaded_schema_version == 2, "Expected loaded_schema_version == 2 for v2 file"):
		return
	if not _check(ss_v2.player_name == "PilotV2" and ss_v2.axis_throttle == 2 and is_equal_approx(ss_v2.kbm_mouse_sens, 1.25), "v2 keys must stay intact during v2->v3 migration"):
		return
	if not _check(ss_v2.calibrated and ss_v2.calibrated_guid == "FPV-RADIO-V2" and ss_v2.stick_mode == 2 and ss_v2.gamepad_direct_mode, "v2->v3 must mark existing device_guid as calibrated and set Mode 2 / gamepad_direct_mode"):
		return
	var rng_v2: Dictionary = ss_v2.get_calibration_range_dict()
	if not _check(is_equal_approx(float(rng_v2["thr_min"]), -1.0) and is_equal_approx(float(rng_v2["thr_center"]), 0.0) and is_equal_approx(float(rng_v2["rol_max"]), 1.0), "v2->v3 must populate default [calibration_range]"):
		return
	if not _check(ss_v2.kbm_preset == 0 and is_equal_approx(ss_v2.kbm_square_size_cm, 10.0) and is_equal_approx(ss_v2.kbm_yaw_weak, 0.35), "v2->v3 must populate default KBM square/ASDF settings"):
		return
	if not _check(int(ss_v2.kbm_flight_bindings.get("recenter", 0)) == KEY_SPACE and int(ss_v2.kbm_flight_bindings.get("yaw_weak_r", 0)) == KEY_F, "v2->v3 must populate default kbm_flight_bindings"):
		return
	var has_pass_e: bool = false
	var has_pass_f: bool = false
	for pb in ss_v2.pass_bindings:
		if pb.get("type", "") == "key":
			if int(pb.get("code", 0)) == KEY_E:
				has_pass_e = true
			if int(pb.get("code", 0)) == KEY_F:
				has_pass_f = true
	if not _check(has_pass_e and not has_pass_f, "v2->v3 pass_bindings must use KEY_E and free KEY_F"):
		return
	var action_pass_has_e: bool = false
	var action_pass_has_f: bool = false
	for ev in InputMap.action_get_events(SettingsServiceScript.ACTION_PASS):
		if ev is InputEventKey:
			var kc: int = int((ev as InputEventKey).keycode)
			if kc == KEY_E:
				action_pass_has_e = true
			if kc == KEY_F:
				action_pass_has_f = true
	if not _check(action_pass_has_e and not action_pass_has_f, "InputMap action_pass must bind KEY_E and not KEY_F"):
		return
	if not _check(FileAccess.get_file_as_string(v2_path) == v2_raw_before, "load_settings(v2) should not overwrite v2 file on disk"):
		return

	ss_v2.save_settings(v3_from_v2_path)
	var ss_v3_reloaded: Node = _new_ss(v3_from_v2_path)
	if not _check(ss_v3_reloaded.loaded_schema_version == 3, "Expected loaded_schema_version == 3 after saving migrated v2"):
		return
	if not _check(ss_v3_reloaded.calibrated and ss_v3_reloaded.calibrated_guid == "FPV-RADIO-V2" and int(ss_v3_reloaded.kbm_flight_bindings.get("yaw_weak_r", 0)) == KEY_F, "v3 reload after v2 migration mismatch"):
		return

	var cfg_v2_noguid := ConfigFile.new()
	cfg_v2_noguid.set_value("meta", "schema_version", 2)
	cfg_v2_noguid.set_value("calibration", "device_guid", "")
	cfg_v2_noguid.set_value("audio", "audio_calibrated_v3", true)
	cfg_v2_noguid.set_value("audio", "audio_calibrated_v4", true)
	if not _check(cfg_v2_noguid.save(v2_noguid_path) == OK, "Failed to write v2_noguid fixture"):
		return
	var ss_v2_ng: Node = _new_ss(v2_noguid_path)
	if not _check(not ss_v2_ng.calibrated, "v2->v3 with empty device_guid must keep calibrated == false"):
		return

	# 5. Безопасная загрузка версии 999 без краша и без перезаписи
	var cfg_v999 := ConfigFile.new()
	cfg_v999.set_value("meta", "schema_version", 999)
	cfg_v999.set_value("meta", "future_flag", "keep_me")
	cfg_v999.set_value("future_section", "new_val", 42)
	cfg_v999.set_value("game", "player_name", "FuturePilot")
	cfg_v999.set_value("display", "camera_fov", 112.0)
	cfg_v999.set_value("video", "fps_limit", 240)
	cfg_v999.set_value("audio", "audio_calibrated_v3", true)
	cfg_v999.set_value("audio", "volume_master", 0.61)
	cfg_v999.set_value("audio", "sfx_volumes", {"goal_scored": 0.8})
	if not _check(cfg_v999.save(v999_path) == OK, "Failed to write v999 fixture"):
		return

	var ss3: Node = _new_ss(v999_path)
	if not _check(ss3.loaded_schema_version == 999, "Expected loaded_schema_version == 999"):
		return
	if not _check(ss3.player_name == "FuturePilot" and is_equal_approx(ss3.fov_angle, 112.0) and ss3.fps_limit == 240 and is_equal_approx(ss3.volume_master, 0.61), "v999 known keys should load cleanly"):
		return

	ss3.player_name = "ShouldNotOverwrite"
	ss3.save_settings(v999_path)
	ss3.save()
	var after_v999 := ConfigFile.new()
	if not _check(after_v999.load(v999_path) == OK, "Failed to reload v999 file"):
		return
	if not _check(int(after_v999.get_value("meta", "schema_version", -1)) == 999, "v999 schema_version must not be downgraded"):
		return
	if not _check(str(after_v999.get_value("meta", "future_flag", "")) == "keep_me" and int(after_v999.get_value("future_section", "new_val", -1)) == 42, "v999 unknown keys must stay intact"):
		return
	if not _check(str(after_v999.get_value("game", "player_name", "")) == "FuturePilot", "v999 file must not be overwritten"):
		return

	# Версия 999 без audio_calibrated_v3 тоже не должна перезаписывать файл при загрузке
	var cfg_v999_nc := ConfigFile.new()
	cfg_v999_nc.set_value("meta", "schema_version", 999)
	cfg_v999_nc.set_value("meta", "future_keep", "yes")
	cfg_v999_nc.set_value("game", "player_name", "FutureNoCalib")
	if not _check(cfg_v999_nc.save(v999_nocalib_path) == OK, "Failed to write v999_nocalib fixture"):
		return
	var ss4: Node = _new_ss(v999_nocalib_path)
	if not _check(ss4.loaded_schema_version == 999 and ss4.player_name == "FutureNoCalib", "v999_nocalib should load known keys"):
		return
	var after_v999_nc := ConfigFile.new()
	if not _check(after_v999_nc.load(v999_nocalib_path) == OK, "Failed to reload v999_nocalib"):
		return
	if not _check(int(after_v999_nc.get_value("meta", "schema_version", -1)) == 999 and str(after_v999_nc.get_value("meta", "future_keep", "")) == "yes", "v999_nocalib must not be overwritten on load"):
		return

	# 6. Прямая проверка _read_schema_version и _migrate_settings_cfg
	var cfg_read_check := ConfigFile.new()
	if not _check(ss._read_schema_version(cfg_read_check) == 0, "Missing meta/schema_version should read as 0"):
		return
	cfg_read_check.set_value("meta", "schema_version", "1")
	if not _check(ss._read_schema_version(cfg_read_check) == 1, "String '1' should parse as 1"):
		return
	cfg_read_check.set_value("meta", "schema_version", 2.0)
	if not _check(ss._read_schema_version(cfg_read_check) == 2, "Float 2.0 should parse as 2"):
		return
	cfg_read_check.set_value("meta", "schema_version", -5)
	if not _check(ss._read_schema_version(cfg_read_check) == 0, "Negative schema_version should fall back to 0"):
		return

	var cfg_mig_0 := ConfigFile.new()
	cfg_mig_0.set_value("calibration", "fov_angle", 98.0)
	cfg_mig_0.set_value("calibration", "camera_angle", 28.0)
	cfg_mig_0.set_value("video", "vsync_enabled", true)
	if not _check(ss._migrate_settings_cfg(cfg_mig_0, 0) == true, "_migrate_settings_cfg(0) should return true"):
		return
	if not _check(int(cfg_mig_0.get_value("meta", "schema_version", -1)) == 3, "Migrated v0 cfg should get schema_version = 3"):
		return
	if not _check(cfg_mig_0.has_section_key("calibration", "fov_angle") and cfg_mig_0.has_section_key("calibration", "camera_angle") and cfg_mig_0.has_section_key("video", "vsync_enabled"), "Legacy keys must be preserved during 0->3 migration"):
		return
	if not _check(is_equal_approx(float(cfg_mig_0.get_value("display", "camera_fov", 0.0)), 98.0) and is_equal_approx(float(cfg_mig_0.get_value("display", "camera_tilt", 0.0)), 28.0) and int(cfg_mig_0.get_value("video", "vsync_mode", -1)) == ss.VSYNC_ON, "0->3 migration should populate canonical keys"):
		return
	if not _check(int(cfg_mig_0.get_value("display", "lens_mode", -1)) == SettingsServiceScript.LENS_OFF and cfg_mig_0.has_section_key("demos", "rec_editor_test"), "0->3 migration should populate v2 defaults"):
		return
	if not _check(cfg_mig_0.has_section_key("calibration_range", "thr_min") and cfg_mig_0.has_section_key("bindings", "pass_bindings"), "0->3 migration should populate v3 defaults"):
		return

	var cfg_mig_1 := ConfigFile.new()
	cfg_mig_1.set_value("meta", "schema_version", 1)
	cfg_mig_1.set_value("display", "camera_fov", 130.0)
	if not _check(ss._migrate_settings_cfg(cfg_mig_1, 1) == true, "_migrate_settings_cfg(1) should return true"):
		return
	if not _check(int(cfg_mig_1.get_value("meta", "schema_version", -1)) == 3, "Migrated v1 cfg should get schema_version = 3"):
		return
	if not _check(is_equal_approx(float(cfg_mig_1.get_value("display", "camera_fov", 0.0)), 120.0), "1->3 migration must clamp camera_fov <= 120.0"):
		return

	var cfg_mig_2 := ConfigFile.new()
	cfg_mig_2.set_value("meta", "schema_version", 2)
	cfg_mig_2.set_value("calibration", "device_guid", "DIRECT-V2")
	if not _check(ss._migrate_settings_cfg(cfg_mig_2, 2) == true, "_migrate_settings_cfg(2) should return true"):
		return
	if not _check(int(cfg_mig_2.get_value("meta", "schema_version", -1)) == 3, "Migrated v2 cfg should get schema_version = 3"):
		return
	if not _check(bool(cfg_mig_2.get_value("calibration", "calibrated", false)) == true, "2->3 migration must set calibrated from device_guid"):
		return
	if not _check(ss._migrate_settings_cfg(cfg_mig_2, 3) == false, "_migrate_settings_cfg(3) should return false"):
		return

	var cfg_mig_999 := ConfigFile.new()
	cfg_mig_999.set_value("meta", "schema_version", 999)
	if not _check(ss._migrate_settings_cfg(cfg_mig_999, 999) == false, "_migrate_settings_cfg(999) should return false"):
		return
	if not _check(int(cfg_mig_999.get_value("meta", "schema_version", -1)) == 999, "_migrate_settings_cfg(999) must leave schema_version = 999"):
		return

	_cleanup()
	print("✓ test_settings_migration.gd PASSED")
	quit(0)
