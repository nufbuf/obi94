extends SceneTree

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const LensPostFXScript = preload("res://scripts/fx/lens_post_fx.gd")
const DemoRecorderScript = preload("res://scripts/demo/demo_recorder.gd")

const TEST_CFG := "user://test_p4_stage2_settings.cfg"

var _nodes_to_free: Array[Node] = []
var _autoload_ss_backup: Node = null


func _cleanup() -> void:
	for n in _nodes_to_free:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	if _autoload_ss_backup != null and is_instance_valid(_autoload_ss_backup):
		_autoload_ss_backup.name = "SettingsService"
	_autoload_ss_backup = null
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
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


func _init() -> void:
	print("--- Running test_p4_stage2_lens_and_demos.gd ---")
	await process_frame
	_cleanup()

	# 1. Дефолты FOV, Lens и 6 фильтров автозаписи
	if not _check(is_equal_approx(SettingsServiceScript.FOV_MIN, 60.0) and is_equal_approx(SettingsServiceScript.FOV_MAX, 120.0), "FOV range must be 60..120"):
		return

	var existing_ss: Node = root.get_node_or_null("SettingsService")
	if existing_ss != null:
		_autoload_ss_backup = existing_ss
		_autoload_ss_backup.name = "SettingsService_TestBackup"

	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_nodes_to_free.append(ss)

	if not _check(ss.lens_mode == SettingsServiceScript.LENS_OFF, "Default lens_mode must be LENS_OFF"):
		return
	if not _check(is_equal_approx(ss.lens_strength, SettingsServiceScript.LENS_STRENGTH_DEFAULT), "Default lens_strength mismatch"):
		return
	if not _check(ss.demo_rec_football_solo and ss.demo_rec_football_net and ss.demo_rec_duel_solo and ss.demo_rec_duel_net, "Match demo record filters must default to true"):
		return
	if not _check(not ss.demo_rec_workshop_flight and not ss.demo_rec_editor_test, "Workshop/editor demo record filters must default to false"):
		return

	# 2. Сигналы Lens, clamp и сохранение/загрузка v2
	var lens_sig_count: Array[int] = [0]
	ss.lens_settings_changed.connect(func() -> void:
		lens_sig_count[0] += 1
	)
	ss.set_lens_mode(99)
	if not _check(ss.lens_mode == SettingsServiceScript.LENS_FISHEYE_FX and lens_sig_count[0] == 1, "set_lens_mode must clamp and emit lens_settings_changed"):
		return
	ss.set_lens_strength(1.5)
	if not _check(is_equal_approx(ss.lens_strength, 1.0) and lens_sig_count[0] == 2, "set_lens_strength must clamp to 1.0 and emit signal"):
		return
	ss.set_lens_strength(0.65)
	ss.set_lens_mode(SettingsServiceScript.LENS_FISHEYE)

	ss.demo_rec_football_solo = false
	ss.demo_rec_workshop_flight = true
	ss.demo_rec_editor_test = true
	ss.save_settings(TEST_CFG)

	var ss_reload: Node = SettingsServiceScript.new()
	ss_reload.save_path = TEST_CFG
	root.add_child(ss_reload)
	_nodes_to_free.append(ss_reload)

	if not _check(ss_reload.loaded_schema_version == SettingsServiceScript.SETTINGS_SCHEMA_VERSION, "Saved cfg must match SETTINGS_SCHEMA_VERSION"):
		return
	if not _check(ss_reload.lens_mode == SettingsServiceScript.LENS_FISHEYE and is_equal_approx(ss_reload.lens_strength, 0.65), "Lens settings did not persist across save/load"):
		return
	if not _check(not ss_reload.demo_rec_football_solo and ss_reload.demo_rec_football_net and ss_reload.demo_rec_workshop_flight and ss_reload.demo_rec_editor_test, "Demo record filters did not persist across save/load"):
		return

	# 3. Контроллер LensPostFX: 0% нагрузки при выключении и корректная работа override
	var fx: CanvasLayer = LensPostFXScript.new()
	root.add_child(fx)
	_nodes_to_free.append(fx)
	await process_frame

	if not _check(fx.layer == 0, "LensPostFX layer must be 0 (below HUD)"):
		return
	if not _check(fx.is_effect_active(), "LensPostFX should be active with LENS_FISHEYE and strength 0.65"):
		return

	ss.set_lens_strength(0.0)
	if not _check(not fx.is_effect_active() and not fx.visible and fx._rect.material == null, "LensPostFX must fully disable at strength <= 0.001"):
		return

	ss.set_lens_strength(0.7)
	ss.set_lens_mode(SettingsServiceScript.LENS_FISHEYE_FX)
	if not _check(fx.is_effect_active() and fx.visible and fx._rect.material != null, "LensPostFX must activate in LENS_FISHEYE_FX mode"):
		return

	fx.set_active_override(false)
	if not _check(not fx.is_effect_active() and not fx.visible, "set_active_override(false) must disable LensPostFX"):
		return
	fx.set_active_override(true)
	if not _check(fx.is_effect_active(), "set_active_override(true) must restore LensPostFX"):
		return

	ss.set_lens_mode(SettingsServiceScript.LENS_OFF)
	if not _check(not fx.is_effect_active() and not fx.visible and fx._rect.material == null, "LENS_OFF must completely hide LensPostFX and clear material"):
		return

	# 4. Матрица should_record_demo() для всех 6 режимов и общего флага
	ss.demos_enabled = true
	ss.demo_rec_football_solo = true
	ss.demo_rec_football_net = false
	ss.demo_rec_duel_solo = false
	ss.demo_rec_duel_net = true
	ss.demo_rec_workshop_flight = true
	ss.demo_rec_editor_test = false

	if not _check(ss.should_record_demo(false, false, false, false), "football solo should record"):
		return
	if not _check(not ss.should_record_demo(false, true, false, false), "football net should not record"):
		return
	if not _check(not ss.should_record_demo(true, false, false, false), "duel solo should not record"):
		return
	if not _check(ss.should_record_demo(true, true, false, false), "duel net should record"):
		return
	if not _check(ss.should_record_demo(false, false, true, false), "workshop flight should record when enabled"):
		return
	if not _check(not ss.should_record_demo(false, false, false, true), "editor test should not record when disabled"):
		return

	ss.demos_enabled = false
	if not _check(not ss.should_record_demo(false, false, false, false) and not ss.should_record_demo(true, true, false, false) and not ss.should_record_demo(false, false, true, false), "demos_enabled=false must disable all recording"):
		return

	# 5. DemoRecorder.start_recording() уважает контекст editor_test и workshop_flight
	ss.demos_enabled = true
	ss.demo_rec_editor_test = false
	ss.demo_rec_workshop_flight = false

	var fake_drone := Node3D.new()
	fake_drone.set_meta("demo_record_context", "editor_test")
	root.add_child(fake_drone)
	_nodes_to_free.append(fake_drone)

	var rec_editor := DemoRecorderScript.new(fake_drone)
	rec_editor.start_recording()
	if not _check(not rec_editor.is_recording(), "DemoRecorder must not start in editor_test when disabled"):
		return

	ss.demo_rec_editor_test = true
	rec_editor.start_recording()
	if not _check(rec_editor.is_recording(), "DemoRecorder must start in editor_test when enabled"):
		return

	fake_drone.set_meta("demo_record_context", "workshop_flight")
	var rec_workshop := DemoRecorderScript.new(fake_drone)
	rec_workshop.start_recording()
	if not _check(not rec_workshop.is_recording(), "DemoRecorder must not start in workshop_flight when disabled"):
		return

	ss.demo_rec_workshop_flight = true
	rec_workshop.start_recording()
	if not _check(rec_workshop.is_recording(), "DemoRecorder must start in workshop_flight when enabled"):
		return

	_cleanup()
	print("✓ test_p4_stage2_lens_and_demos.gd PASSED")
	quit(0)
