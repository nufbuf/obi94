extends SceneTree
## Автотест Этапа 5 П6: экран «Рейты» (2 уровня, пресеты, NumericStepper, симметричный график -100%..+100%, кривая газа).

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const SettingsScreenScript := preload("res://ui/settings/settings_screen.gd")
const ControllerPanelScript := preload("res://ui/controller_panel.gd")
const RateCurvePreviewScript := preload("res://scripts/ui/rate_curve_preview.gd")
const ThrottleCurveViewScript := preload("res://ui/controller/throttle_curve_view.gd")
const RateProfileScript := preload("res://scripts/resources/rate_profile.gd")
const RateMathScript := preload("res://scripts/core/rate_math.gd")

const TEST_CFG := "user://test_p6_rates_ui.cfg"

var _cleanup_nodes: Array[Node] = []
var _ss_backup: Node = null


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
	if _ss_backup != null and is_instance_valid(_ss_backup):
		_ss_backup.name = "SettingsService"
	_ss_backup = null
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _swap_in_test_settings() -> Node:
	var existing: Node = root.get_node_or_null("SettingsService")
	if existing != null:
		if _ss_backup == null:
			_ss_backup = existing
			existing.name = "_SettingsServiceBackup"
		else:
			if existing.get_parent() != null:
				existing.get_parent().remove_child(existing)
			existing.free()
			_cleanup_nodes.erase(existing)
	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_cleanup_nodes.append(ss)
	return ss


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("--- Running test_p6_rates_ui.gd ---")
	if not _test_default_simple_mode_and_persistence():
		return
	if not _test_symmetric_rate_curve_and_idle_guard():
		return
	if not _test_throttle_curve_live_and_hidden_guard():
		return
	if not _test_settings_screen_rates_ui():
		return
	if not _test_controller_panel_facade():
		return
	_cleanup()
	print("✅ test_p6_rates_ui.gd PASSED")
	quit(0)


func _test_default_simple_mode_and_persistence() -> bool:
	var ss: Node = _swap_in_test_settings()
	if not _check(ss.rates_simple_mode == true, "New profile must default to rates_simple_mode = true"):
		return false

	# Сохраняем выбор «Для профи» и проверяем roundtrip
	ss.set_rates_simple_mode(false, true)
	var ss2: Node = SettingsServiceScript.new()
	ss2.save_path = TEST_CFG
	root.add_child(ss2)
	if not _check(ss2.rates_simple_mode == false, "Saved rates_simple_mode = false must persist"):
		ss2.free()
		return false
	root.remove_child(ss2)
	ss2.free()

	# Старый конфиг с [rates] profile без ключа simple_mode сохраняет false
	var legacy_cfg := ConfigFile.new()
	legacy_cfg.set_value("rates", "profile", ss.rate_profile.to_dict())
	legacy_cfg.save(TEST_CFG)
	var ss3: Node = SettingsServiceScript.new()
	ss3.save_path = TEST_CFG
	root.add_child(ss3)
	if not _check(ss3.rates_simple_mode == false, "Legacy config without simple_mode key must remain false"):
		ss3.free()
		return false
	root.remove_child(ss3)
	ss3.free()

	# Сбросим тестовый файл обратно в чистое состояние
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
	return true


func _test_symmetric_rate_curve_and_idle_guard() -> bool:
	var preview := RateCurvePreviewScript.new()
	preview.size = Vector2(400.0, 400.0)
	root.add_child(preview)
	_cleanup_nodes.append(preview)

	var prof := RateProfileScript.new()
	preview.set_configs(prof.roll, prof.pitch, prof.yaw, 0.05, RateMathScript.RATE_TYPE_ACTUAL)

	var max_r: float = preview.get_max_display_rate()
	var r_neg: float = RateMathScript.evaluate_axis_typed(-0.5, prof.roll, 0.05, RateMathScript.RATE_TYPE_ACTUAL)
	var r_pos: float = RateMathScript.evaluate_axis_typed(0.5, prof.roll, 0.05, RateMathScript.RATE_TYPE_ACTUAL)
	if not _check(r_neg < 0.0 and is_equal_approx(r_neg, -r_pos), "Rate math at -0.5 and +0.5 must be symmetric opposite signs"):
		return false

	var pt_neg: Vector2 = preview.map_point_to_plot(-0.5, r_neg, max_r)
	var pt_zero: Vector2 = preview.map_point_to_plot(0.0, 0.0, max_r)
	var pt_pos: Vector2 = preview.map_point_to_plot(0.5, r_pos, max_r)
	if not _check(pt_neg.x < pt_zero.x and pt_pos.x > pt_zero.x, "Plot X coordinates must span left and right of 0%"):
		return false
	if not _check(pt_neg.y > pt_zero.y and pt_pos.y < pt_zero.y, "Plot Y coordinates must span III and I quadrants"):
		return false

	# Проверка отсутствия холостых перерисовок
	var count_before: int = preview._redraw_count
	preview.set_live_sticks(0.4, -0.2, 0.1)
	var count_after_first: int = preview._redraw_count
	if not _check(count_after_first == count_before + 1, "First stick change must trigger one redraw"):
		return false
	preview.set_live_sticks(0.4, -0.2, 0.1)
	if not _check(preview._redraw_count == count_after_first, "Unchanged stick input must not trigger redraw"):
		return false

	# При скрытом контроле перерисовок быть не должно
	preview.visible = false
	preview.set_live_sticks(-0.8, 0.3, -0.4)
	if not _check(preview._redraw_count == count_after_first, "Hidden RateCurvePreview must not queue redraw"):
		return false
	return true


func _test_throttle_curve_live_and_hidden_guard() -> bool:
	var ctrl: Control = ThrottleCurveViewScript.create_preview(func() -> Array:
		return [0.0, 100.0, 50.0, 0.0, 0.04]
	)
	ctrl.size = Vector2(220.0, 220.0)
	root.add_child(ctrl)
	_cleanup_nodes.append(ctrl)

	var before: int = ctrl._redraw_count
	ctrl.set_live_throttle(0.6)
	var after_first: int = ctrl._redraw_count
	if not _check(after_first == before + 1, "ThrottleCurveControl must redraw on live throttle change"):
		return false
	ctrl.set_live_throttle(0.6)
	if not _check(ctrl._redraw_count == after_first, "Unchanged live throttle must not redraw"):
		return false

	ctrl.visible = false
	ctrl.set_live_throttle(0.9)
	if not _check(ctrl._redraw_count == after_first, "Hidden ThrottleCurveControl must not queue redraw"):
		return false
	return true


func _test_settings_screen_rates_ui() -> bool:
	var ss: Node = _swap_in_test_settings()
	var scr := SettingsScreenScript.new()
	root.add_child(scr)
	_cleanup_nodes.append(scr)
	scr.select_section("rates")

	var rv = scr.rates_view
	if not _check(rv != null, "SettingsScreen must create RatesView"):
		return false
	if not _check(rv.simple_rates_box.visible and not rv.pro_rates_box.visible, "RatesView must start in Novice mode by default"):
		return false
	if not _check(rv.curve_preview != null and rv.curve_preview.is_visible_in_tree(), "Symmetric rate curve must be visible in Novice mode"):
		return false

	# Простые пресеты («Плавный», «Стандарт», «Быстрый»)
	rv.btn_simple_fast.pressed.emit()
	if not _check(is_equal_approx(ss.simple_rotation_speed, 0.78), "Fast simple preset must update simple_rotation_speed"):
		return false
	rv.btn_simple_smooth.pressed.emit()
	if not _check(is_equal_approx(ss.simple_rotation_speed, 0.20), "Smooth simple preset must update simple_rotation_speed"):
		return false

	# Переключение в «Для профи» и Betaflight / Actual
	rv.btn_mode_pro.pressed.emit()
	if not _check(ss.rates_simple_mode == false and rv.pro_rates_box.visible and not rv.simple_rates_box.visible, "Switching to Pro must show pro_rates_box"):
		return false

	rv.btn_type_actual.pressed.emit()
	if not _check(ss.rate_profile.rate_type == RateProfileScript.RateType.ACTUAL, "BtnTypeActual must select Actual rate_type"):
		return false

	rv.btn_type_bf.pressed.emit()
	if not _check(ss.rate_profile.rate_type == RateProfileScript.RateType.BETAFLIGHT, "BtnTypeBetaflight must select Betaflight rate_type"):
		return false

	# NumericStepper + Link Roll & Pitch
	rv.chk_link_rp.button_pressed = true
	rv.spin_roll_rc.set_value(1.35, true)
	if not _check(is_equal_approx(ss.rate_profile.roll.rc_rate, 1.35) and is_equal_approx(ss.rate_profile.pitch.rc_rate, 1.35), "Link Roll & Pitch must sync pitch.rc_rate with roll.rc_rate"):
		return false

	# Сохранение и удаление пользовательского пресета через диалог
	rv.btn_save_preset.pressed.emit()
	if not _check(rv.save_dialog.visible, "Save preset dialog must open"):
		return false
	rv.save_name_edit.text = "TestP6Preset"
	rv._on_save_preset_dialog_confirm()
	if not _check(not rv.save_dialog.visible and ss.load_rate_profiles().has("TestP6Preset"), "Preset must be saved and dialog closed"):
		return false

	# Удалим созданный пресет
	for i in range(rv.opt_presets.item_count):
		if rv.opt_presets.get_item_text(i) == "TestP6Preset":
			rv.opt_presets.select(i)
			break
	rv.btn_delete_preset.pressed.emit()
	if not _check(not ss.load_rate_profiles().has("TestP6Preset"), "Saved preset must be deleted via btn_delete_preset"):
		return false
	return true


func _test_controller_panel_facade() -> bool:
	var ss: Node = _swap_in_test_settings()
	var cp := ControllerPanelScript.new()
	cp.ss = ss
	root.add_child(cp)
	_cleanup_nodes.append(cp)

	if not _check(cp.rates_view != null and cp.spin_roll_rc != null and cp.spin_thr_start != null, "ControllerPanel facade fields must point to RatesView controls"):
		return false
	if not _check(cp.curve_preview != null and cp.throttle_curve_preview != null, "ControllerPanel previews must exist"):
		return false

	# Проверим смену газа через NumericStepper фасада
	cp.opt_rate_mode.select(0)
	cp.opt_rate_mode.item_selected.emit(0)
	cp.spin_thr_mid.set_value(62.0, true)
	if not _check(ss.throttle_mid == 62, "ControllerPanel facade spin_thr_mid must update ss.throttle_mid"):
		return false
	return true
