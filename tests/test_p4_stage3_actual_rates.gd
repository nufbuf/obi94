extends SceneTree

const RateMathScript = preload("res://scripts/core/rate_math.gd")
const RateAxisConfigScript = preload("res://scripts/resources/rate_axis_config.gd")
const RateProfileScript = preload("res://scripts/resources/rate_profile.gd")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const ControllerPanelScript = preload("res://ui/controller_panel.gd")

const TEST_CFG := "user://test_p4_stage3_settings.cfg"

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
	print("--- Running test_p4_stage3_actual_rates.gd ---")
	await process_frame
	_cleanup()

	if not _test_actual_math():
		return
	if not _test_profile_serialization():
		return
	if not _test_settings_and_controller_panel():
		return

	_cleanup()
	print("✓ ALL P4 STAGE 3 ACTUAL RATES & SIMPLE MODE TESTS PASSED!")
	quit(0)


func _test_actual_math() -> bool:
	if not _check(is_equal_approx(RateMathScript.actual_rate(0.0, 150.0, 750.0, 0.3), 0.0), "actual_rate(0) must be 0"):
		return false

	var eps: float = 0.001
	var slope: float = RateMathScript.actual_rate(eps, 150.0, 750.0, 0.5) / eps
	if not _check(absf(slope - 150.0) < 1.0, "actual_rate center slope must match center_sensitivity, got %f" % slope):
		return false

	if not _check(is_equal_approx(RateMathScript.actual_rate(1.0, 70.0, 670.0, 0.4), 670.0), "actual_rate(1.0) must equal max_rate"):
		return false

	if not _check(is_equal_approx(RateMathScript.actual_rate(1.0, 300.0, 200.0, 0.0), 300.0), "actual_rate when max < center must clamp movement to 0 (return center)"):
		return false

	for sx in [0.15, 0.5, 0.85, 1.0]:
		var pos: float = RateMathScript.actual_rate(sx, 120.0, 680.0, 0.35)
		var neg: float = RateMathScript.actual_rate(-sx, 120.0, 680.0, 0.35)
		if not _check(is_equal_approx(pos, -neg), "actual_rate must have odd symmetry at x=%f" % sx):
			return false

	var r_half_lin: float = RateMathScript.actual_rate(0.5, 70.0, 670.0, 0.0)
	if not _check(is_equal_approx(r_half_lin, 185.0), "actual_rate(0.5, 70, 670, 0.0) must be 185.0, got %f" % r_half_lin):
		return false

	var r_half_expo: float = RateMathScript.actual_rate(0.5, 70.0, 670.0, 0.5)
	if not _check(absf(r_half_expo - 114.6875) < 0.001, "actual_rate(0.5, 70, 670, 0.5) must be 114.6875, got %f" % r_half_expo):
		return false

	var cfg = RateAxisConfigScript.new()
	cfg.rc_rate = 1.0
	cfg.super_rate = 0.7
	cfg.expo = 0.0
	cfg.actual_center_rate = 140.0
	cfg.actual_max_rate = 820.0
	cfg.actual_expo = 0.25

	var ev_compat: float = RateMathScript.evaluate_axis(1.0, cfg, 0.08)
	var ev_bf: float = RateMathScript.evaluate_axis_typed(1.0, cfg, 0.08, RateMathScript.RATE_TYPE_BETAFLIGHT)
	var ev_act: float = RateMathScript.evaluate_axis_typed(1.0, cfg, 0.08, RateMathScript.RATE_TYPE_ACTUAL)
	if not _check(is_equal_approx(ev_compat, ev_bf), "evaluate_axis must remain compatible with Betaflight"):
		return false
	if not _check(is_equal_approx(ev_act, 820.0), "evaluate_axis_typed(ACTUAL) at full stick must be actual_max_rate"):
		return false

	print("✓ Actual Rates math checks passed")
	return true


func _test_profile_serialization() -> bool:
	var prof = RateProfileScript.new()
	prof.profile_name = "MyActual"
	prof.rate_type = RateProfileScript.RateType.ACTUAL
	prof.roll.actual_center_rate = 190.0
	prof.roll.actual_max_rate = 780.0
	prof.roll.actual_expo = 0.33
	prof.yaw.actual_center_rate = 140.0
	prof.yaw.actual_max_rate = 620.0
	prof.yaw.actual_expo = 0.20

	var d: Dictionary = prof.to_dict()
	var restored = RateProfileScript.from_dict(d)
	if not _check(restored.rate_type == RateProfileScript.RateType.ACTUAL, "Restored rate_type must be ACTUAL"):
		return false
	if not _check(is_equal_approx(restored.roll.actual_center_rate, 190.0), "Restored actual_center_rate mismatch"):
		return false
	if not _check(is_equal_approx(restored.roll.actual_max_rate, 780.0), "Restored actual_max_rate mismatch"):
		return false
	if not _check(is_equal_approx(restored.roll.actual_expo, 0.33), "Restored actual_expo mismatch"):
		return false

	var legacy_dict := {
		"profile_name": "OldBF",
		"roll": {"rc_rate": 1.15, "super_rate": 0.65, "expo": 0.12},
		"pitch": {"rc_rate": 1.15, "super_rate": 0.65, "expo": 0.12},
		"yaw": {"rc_rate": 1.00, "super_rate": 0.60, "expo": 0.05},
		"stick_deadband": 0.06
	}
	var legacy_prof = RateProfileScript.from_dict(legacy_dict)
	if not _check(legacy_prof.rate_type == RateProfileScript.RateType.BETAFLIGHT, "Legacy dict without rate_type must default to BETAFLIGHT"):
		return false
	if not _check(is_equal_approx(legacy_prof.roll.rc_rate, 1.15), "Legacy rc_rate must load"):
		return false
	if not _check(is_equal_approx(legacy_prof.roll.actual_center_rate, 70.0), "Legacy actual_center_rate must default to 70"):
		return false
	if not _check(is_equal_approx(legacy_prof.roll.actual_max_rate, 670.0), "Legacy actual_max_rate must default to 670"):
		return false

	print("✓ RateProfile & RateAxisConfig serialization checks passed")
	return true


func _test_settings_and_controller_panel() -> bool:
	var existing_ss: Node = root.get_node_or_null("SettingsService")
	if existing_ss != null:
		_autoload_ss_backup = existing_ss
		_autoload_ss_backup.name = "SettingsService_TestBackup"

	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_nodes_to_free.append(ss)

	if not _check(ss.rates_simple_mode == true, "Default rates_simple_mode must be true"):
		return false

	var low_map: Dictionary = SettingsServiceScript.compute_simple_rates_mapping(0.1, 0.9, 0.2)
	var high_map: Dictionary = SettingsServiceScript.compute_simple_rates_mapping(0.9, 0.1, 0.8)
	if not _check(float(high_map["actual_max_rate"]) > float(low_map["actual_max_rate"]), "Higher rotation_speed must raise actual_max_rate"):
		return false
	if not _check(float(low_map["actual_expo"]) > float(high_map["actual_expo"]), "Higher center_softness must raise actual_expo"):
		return false
	if not _check(int(high_map["throttle_mid"]) > int(low_map["throttle_mid"]), "Higher throttle_feel must raise throttle_mid"):
		return false

	var cp = ControllerPanelScript.new()
	root.add_child(cp)
	_nodes_to_free.append(cp)

	if not _check(cp.opt_rate_mode != null and cp._pro_rates_box != null and cp._simple_rates_box != null, "ControllerPanel rate mode controls must exist"):
		return false
	if not _check(cp.opt_rate_mode.selected == 2 and not cp._pro_rates_box.visible and cp._simple_rates_box.visible, "Initial mode must be Simple (novice)"):
		return false

	# Переключаемся в Профи: Betaflight
	cp.opt_rate_mode.select(0)
	cp.opt_rate_mode.item_selected.emit(0)
	if not _check(not ss.rates_simple_mode and ss.rate_profile.rate_type == RateProfileScript.RateType.BETAFLIGHT, "Selecting Betaflight must set simple=false and rate_type=BETAFLIGHT"):
		return false
	if not _check(cp._pro_rates_box.visible and not cp._simple_rates_box.visible, "Pro box must be visible in Betaflight mode"):
		return false

	# Переключаемся в Профи: Actual
	cp.opt_rate_mode.select(1)
	cp.opt_rate_mode.item_selected.emit(1)
	if not _check(not ss.rates_simple_mode and ss.rate_profile.rate_type == RateProfileScript.RateType.ACTUAL, "Selecting Actual must set rate_type=ACTUAL"):
		return false
	if not _check(cp._pro_rates_box.visible and not cp._simple_rates_box.visible, "Pro box must stay visible in Actual mode"):
		return false

	# Переключаемся в Простой режим
	cp.opt_rate_mode.select(2)
	cp.opt_rate_mode.item_selected.emit(2)
	if not _check(ss.rates_simple_mode and ss.rate_profile.rate_type == RateProfileScript.RateType.ACTUAL, "Selecting Simple must enable rates_simple_mode and ACTUAL"):
		return false
	if not _check(not cp._pro_rates_box.visible and cp._simple_rates_box.visible, "Simple box must be visible in Simple mode"):
		return false

	cp.slider_simple_speed.value = 80.0
	cp.slider_simple_softness.value = 25.0
	cp.slider_simple_throttle.value = 75.0
	if not _check(is_equal_approx(ss.simple_rotation_speed, 0.80), "Simple speed slider must update ss.simple_rotation_speed"):
		return false

	# Roundtrip сохранения и загрузки
	var ss2: Node = SettingsServiceScript.new()
	ss2.save_path = TEST_CFG
	ss2.load_settings()
	_nodes_to_free.append(ss2)
	if not _check(ss2.rates_simple_mode == true, "Loaded rates_simple_mode must persist"):
		return false
	if not _check(is_equal_approx(ss2.simple_rotation_speed, 0.80), "Loaded simple_rotation_speed must persist"):
		return false
	if not _check(is_equal_approx(ss2.simple_center_softness, 0.25), "Loaded simple_center_softness must persist"):
		return false
	if not _check(is_equal_approx(ss2.simple_throttle_feel, 0.75), "Loaded simple_throttle_feel must persist"):
		return false
	if not _check(ss2.rate_profile.rate_type == RateProfileScript.RateType.ACTUAL, "Loaded rate_type must persist as ACTUAL"):
		return false

	print("✓ SettingsService & ControllerPanel checks passed")
	return true
