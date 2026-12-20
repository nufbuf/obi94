extends SceneTree

# ==============================================================================
# Unit Test: P3 Stage 4 — Macro-Flight (OO1) & Liftoff Inertia (Variant A)
# ==============================================================================

const FlightModel = preload("res://core/flight_model.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const ThrottleCurveView = preload("res://ui/controller/throttle_curve_view.gd")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const AvatarSettingsPanelScript = preload("res://scripts/ui/avatar_settings_panel.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")

const TEST_CFG_PATH: String = "user://test_p3_stage4_settings.cfg"

var _failed: int = 0
var _nodes_to_free: Array[Node] = []


func _check(cond: bool, ok_msg: String, fail_msg: String) -> void:
	if cond:
		print("✓ %s" % ok_msg)
	else:
		printerr("❌ %s" % fail_msg)
		_failed += 1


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


func _new_isolated_ss() -> Node:
	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TEST_CFG_PATH
	root.add_child(ss)
	_nodes_to_free.append(ss)
	return ss


func _init() -> void:
	print("==================================================")
	print("   TESTING P3 STAGE 4: MACRO-FLIGHT & INERTIA     ")
	print("==================================================")
	await process_frame
	_cleanup()

	# --------------------------------------------------------------------------
	# 1. Гладкий S-переход evaluate_throttle_curve в точке mid
	# --------------------------------------------------------------------------
	print("\n--- 1. Smooth S-Transition in evaluate_throttle_curve ---")
	var mid: float = 0.27
	var expo: float = 0.20
	var eps: float = 0.002
	var val_0: float = FlightModel.evaluate_throttle_curve(0.0, mid, expo)
	var val_mid: float = FlightModel.evaluate_throttle_curve(mid, mid, expo)
	var val_1: float = FlightModel.evaluate_throttle_curve(1.0, mid, expo)
	_check(
		is_equal_approx(val_0, 0.0) and is_equal_approx(val_mid, mid) and is_equal_approx(val_1, 1.0),
		"Endpoints and mid preserved (0->0, mid->mid, 1->1)",
		"Endpoints/mid mismatch: %.5f, %.5f, %.5f" % [val_0, val_mid, val_1]
	)

	var left_slope: float = (val_mid - FlightModel.evaluate_throttle_curve(mid - eps, mid, expo)) / eps
	var right_slope: float = (FlightModel.evaluate_throttle_curve(mid + eps, mid, expo) - val_mid) / eps
	var expected_slope: float = 1.0 - expo
	_check(
		absf(left_slope - expected_slope) <= 0.02 and absf(right_slope - expected_slope) <= 0.02 and absf(left_slope - right_slope) <= 0.02,
		"Smooth slope across mid=%.2f (left=%.3f, right=%.3f, expected=%.3f)" % [mid, left_slope, right_slope, expected_slope],
		"Slope kink at mid: left=%.3f vs right=%.3f (expected %.3f)" % [left_slope, right_slope, expected_slope]
	)

	var mono_ok: bool = true
	var prev_c: float = -0.01
	for i in range(201):
		var c: float = FlightModel.evaluate_throttle_curve(float(i) / 200.0, mid, 0.75)
		if c < prev_c:
			mono_ok = false
			break
		prev_c = c
	_check(mono_ok, "S-curve is strictly monotonic across 0..1", "S-curve monotonicity violated")

	# --------------------------------------------------------------------------
	# 2. throttle_start, throttle_end, throttle_idle и совпадение с UI
	# --------------------------------------------------------------------------
	print("\n--- 2. throttle_start, throttle_end, throttle_idle & UI Match ---")
	var out_idle_zero: float = FlightModel.evaluate_throttle_output(0.0, 0.0, 1.0, 0.27, 0.20, 0.04)
	_check(
		is_equal_approx(out_idle_zero, 0.04),
		"At stick=0 with idle=0.04 motor command is 0.04 (non-linear prop curve keeps low thrust)",
		"Idle output mismatch at stick=0: %.5f" % out_idle_zero
	)
	var out_idle_small: float = FlightModel.evaluate_throttle_output(0.05, 0.0, 1.0, 0.27, 0.20, 0.04)
	_check(
		out_idle_small > out_idle_zero,
		"At stick=0.05 with idle=0.04 output rises immediately without dead shelf (%.4f > %.4f)" % [out_idle_small, out_idle_zero],
		"Dead shelf detected at low stick: %.4f <= %.4f" % [out_idle_small, out_idle_zero]
	)
	var out_range_min: float = FlightModel.evaluate_throttle_output(0.0, 0.10, 0.80, 0.50, 0.0, 0.0)
	var out_range_max: float = FlightModel.evaluate_throttle_output(1.0, 0.10, 0.80, 0.50, 0.0, 0.0)
	_check(
		is_equal_approx(out_range_min, 0.10) and is_equal_approx(out_range_max, 0.80),
		"throttle_start=0.10 and throttle_end=0.80 clamp range cleanly",
		"Range start/end mismatch: %.4f .. %.4f" % [out_range_min, out_range_max]
	)

	var ui_val: float = ThrottleCurveView.calculate_throttle(0.37, 10.0, 80.0, 25.0, 35.0)
	var fm_val: float = FlightModel.evaluate_throttle_output(0.37, 0.10, 0.80, 0.25, 0.35, 0.0)
	_check(
		is_equal_approx(ui_val, fm_val),
		"ThrottleCurveView matches FlightModel.evaluate_throttle_output (%.5f)" % ui_val,
		"ThrottleCurveView mismatch vs FlightModel: %.5f vs %.5f" % [ui_val, fm_val]
	)

	# --------------------------------------------------------------------------
	# 3. Осевая потеря тяги от потока в step_physics
	# --------------------------------------------------------------------------
	print("\n--- 3. Axial Thrust Loss in step_physics ---")
	var dt: float = 1.0 / 120.0
	var fm_static := FlightModel.new()
	fm_static.apply_mark5_profile()
	fm_static.gravity = 0.0
	fm_static.drag_linear = 0.0
	fm_static.drag_quadratic = 0.0
	fm_static.motor_response_time = 0.0
	fm_static.basis = Basis.IDENTITY
	fm_static.velocity = Vector3.ZERO
	var v_static: Vector3 = fm_static.step_physics(dt, 1.0)

	var fm_fast := FlightModel.new()
	fm_fast.apply_mark5_profile()
	fm_fast.gravity = 0.0
	fm_fast.drag_linear = 0.0
	fm_fast.drag_quadratic = 0.0
	fm_fast.motor_response_time = 0.0
	fm_fast.basis = Basis.IDENTITY
	fm_fast.velocity = Vector3(0.0, 25.0, 0.0)
	var dv_fast: float = fm_fast.step_physics(dt, 1.0).y - 25.0

	var fm_reverse := FlightModel.new()
	fm_reverse.apply_mark5_profile()
	fm_reverse.gravity = 0.0
	fm_reverse.drag_linear = 0.0
	fm_reverse.drag_quadratic = 0.0
	fm_reverse.motor_response_time = 0.0
	fm_reverse.basis = Basis.IDENTITY
	fm_reverse.velocity = Vector3(0.0, -20.0, 0.0)
	var dv_reverse: float = fm_reverse.step_physics(dt, 1.0).y - (-20.0)

	_check(
		dv_fast < v_static.y and is_equal_approx(dv_reverse, v_static.y),
		"Axial thrust loss reduces thrust at +25 m/s (dv=%.4f < %.4f) and caps at 100%% in reverse flow (%.4f)" % [dv_fast, v_static.y, dv_reverse],
		"Axial thrust loss failed: dv_static=%.4f, dv_fast=%.4f, dv_reverse=%.4f" % [v_static.y, dv_fast, dv_reverse]
	)

	# --------------------------------------------------------------------------
	# 3B. Нелинейная тяга пропеллеров и поперечное сопротивление диска винтов
	# --------------------------------------------------------------------------
	print("\n--- 3B. Nonlinear Prop Thrust & Rotor Plane Drag ---")
	var fm_low := FlightModel.new()
	fm_low.apply_mark5_profile()
	fm_low.gravity = 0.0
	fm_low.drag_linear = 0.0
	fm_low.drag_quadratic = 0.0
	fm_low.motor_response_time = 0.0
	fm_low.throttle_mid = 0.27
	fm_low.throttle_expo = 0.0
	fm_low.basis = Basis.IDENTITY
	var accel_15: float = fm_low.step_physics(dt, 0.15).y / dt

	var fm_hov := FlightModel.new()
	fm_hov.apply_mark5_profile()
	fm_hov.gravity = 0.0
	fm_hov.drag_linear = 0.0
	fm_hov.drag_quadratic = 0.0
	fm_hov.motor_response_time = 0.0
	fm_hov.throttle_mid = 0.27
	fm_hov.throttle_expo = 0.0
	fm_hov.basis = Basis.IDENTITY
	var accel_27: float = fm_hov.step_physics(dt, 0.27).y / dt
	_check(
		accel_15 < 5.0 and accel_27 > 8.5 and accel_27 < 11.0,
		"Nonlinear prop thrust gives low lift at 15%% (%.2f m/s²) and hover ~1g at 27%% (%.2f m/s²)" % [accel_15, accel_27],
		"Nonlinear prop thrust mismatch: 15%%=%.2f, 27%%=%.2f" % [accel_15, accel_27]
	)

	var fm_plane_on := FlightModel.new()
	fm_plane_on.apply_mark5_profile()
	fm_plane_on.gravity = 0.0
	fm_plane_on.motor_response_time = 0.0
	fm_plane_on.basis = Basis.IDENTITY
	fm_plane_on.velocity = Vector3(20.0, 0.0, 0.0)

	var fm_plane_off := FlightModel.new()
	fm_plane_off.apply_mark5_profile()
	fm_plane_off.rotor_plane_drag = 0.0
	fm_plane_off.gravity = 0.0
	fm_plane_off.motor_response_time = 0.0
	fm_plane_off.basis = Basis.IDENTITY
	fm_plane_off.velocity = Vector3(20.0, 0.0, 0.0)

	for _i in range(60): # 0.5 сек
		fm_plane_on.step_physics(dt, 0.6)
		fm_plane_off.step_physics(dt, 0.6)
	_check(
		fm_plane_on.velocity.x < fm_plane_off.velocity.x - 2.0,
		"Rotor plane drag damps sideways drift (%.2f vs %.2f m/s after 0.5s)" % [fm_plane_on.velocity.x, fm_plane_off.velocity.x],
		"Rotor plane drag ineffective: %.2f vs %.2f m/s" % [fm_plane_on.velocity.x, fm_plane_off.velocity.x]
	)

	# --------------------------------------------------------------------------
	# 4. Синхронизация deadzone <-> rate_profile.stick_deadband в SettingsService
	# --------------------------------------------------------------------------
	print("\n--- 4. SettingsService deadzone <-> stick_deadband Sync ---")
	var ss: Node = _new_isolated_ss()
	_check(
		is_equal_approx(ss.deadzone, ss.rate_profile.stick_deadband),
		"On fresh SettingsService without file: deadzone == stick_deadband (%.3f)" % ss.deadzone,
		"Fresh SettingsService mismatch: deadzone=%.3f vs stick_deadband=%.3f" % [ss.deadzone, ss.rate_profile.stick_deadband]
	)

	# Файл с расхождением deadzone=0.03 и stick_deadband=0.08 -> должен победить deadzone
	var cfg_mismatch := ConfigFile.new()
	cfg_mismatch.set_value("meta", "schema_version", 1)
	cfg_mismatch.set_value("calibration", "deadzone", 0.03)
	cfg_mismatch.set_value("rates", "profile", {
		"profile_name": "CustomMismatch",
		"stick_deadband": 0.08,
		"roll": {"rc_rate": 1.0, "super_rate": 0.7, "expo": 0.0},
		"pitch": {"rc_rate": 1.0, "super_rate": 0.7, "expo": 0.0},
		"yaw": {"rc_rate": 1.0, "super_rate": 0.7, "expo": 0.0},
	})
	_check(cfg_mismatch.save(TEST_CFG_PATH) == OK, "Saved mismatch fixture", "Failed to save mismatch fixture")

	ss.load_settings(TEST_CFG_PATH)
	_check(
		is_equal_approx(ss.deadzone, 0.03) and is_equal_approx(ss.rate_profile.stick_deadband, 0.03),
		"load_settings syncs deadzone (0.03) into rate_profile.stick_deadband",
		"load_settings sync mismatch: deadzone=%.3f vs stick_deadband=%.3f" % [ss.deadzone, ss.rate_profile.stick_deadband]
	)

	ss.deadzone = 0.02
	ss.apply_preset("Liftoff Freestyle")
	_check(
		is_equal_approx(ss.rate_profile.stick_deadband, 0.02),
		"apply_preset keeps stick_deadband synced with deadzone (0.02)",
		"apply_preset lost stick_deadband sync: %.3f" % ss.rate_profile.stick_deadband
	)

	ss.reset_to_default_rates()
	_check(
		is_equal_approx(ss.rate_profile.stick_deadband, 0.02),
		"reset_to_default_rates keeps stick_deadband synced (0.02)",
		"reset_to_default_rates lost stick_deadband sync: %.3f" % ss.rate_profile.stick_deadband
	)

	ss.save_settings(TEST_CFG_PATH)
	var saved_cfg := ConfigFile.new()
	_check(saved_cfg.load(TEST_CFG_PATH) == OK, "Reloaded saved cfg", "Failed to reload saved cfg")
	var saved_prof: Variant = saved_cfg.get_value("rates", "profile", {})
	_check(
		saved_prof is Dictionary and is_equal_approx(float(saved_prof.get("stick_deadband", -1.0)), 0.02),
		"save_settings writes synced stick_deadband (0.02)",
		"save_settings wrote stale stick_deadband: %s" % str(saved_prof)
	)

	ss.reset_all_settings()
	_check(
		is_equal_approx(ss.deadzone, ss.rate_profile.stick_deadband),
		"reset_all_settings keeps deadzone == stick_deadband (%.3f)" % ss.deadzone,
		"reset_all_settings mismatch: deadzone=%.3f vs stick_deadband=%.3f" % [ss.deadzone, ss.rate_profile.stick_deadband]
	)

	# --------------------------------------------------------------------------
	# 5. Настройка размера значка несущего мяч (SettingsService, UI, Proxy)
	# --------------------------------------------------------------------------
	print("\n--- 5. Ball Carrier Icon Scale Setting, UI & Proxy ---")
	ss.set_ball_carrier_icon_scale(0.1) # clamp -> 0.4
	_check(
		is_equal_approx(ss.ball_carrier_icon_scale, 0.4),
		"set_ball_carrier_icon_scale clamps lower bound to 0.40",
		"Lower clamp failed: %.3f" % ss.ball_carrier_icon_scale
	)
	ss.set_ball_carrier_icon_scale(3.5) # clamp -> 1.8
	_check(
		is_equal_approx(ss.ball_carrier_icon_scale, 1.8),
		"set_ball_carrier_icon_scale clamps upper bound to 1.80",
		"Upper clamp failed: %.3f" % ss.ball_carrier_icon_scale
	)
	ss.set_ball_carrier_icon_scale(0.65)
	var ss_reload: Node = _new_isolated_ss()
	_check(
		is_equal_approx(ss_reload.ball_carrier_icon_scale, 0.65),
		"ball_carrier_icon_scale (0.65) persists across save/load",
		"ball_carrier_icon_scale persistence mismatch: %.3f" % ss_reload.ball_carrier_icon_scale
	)

	var av_panel := AvatarSettingsPanelScript.new()
	root.add_child(av_panel)
	_nodes_to_free.append(av_panel)
	_check(
		av_panel._sl_ball_scale != null and av_panel._lbl_ball_scale_val != null,
		"AvatarSettingsPanel creates ball carrier scale slider and label",
		"AvatarSettingsPanel missing _sl_ball_scale or _lbl_ball_scale_val"
	)

	var proxy := RemoteDroneProxyScript.new()
	root.add_child(proxy)
	_nodes_to_free.append(proxy)
	proxy._ss = ss_reload
	proxy._refresh_avatar_settings()
	_check(
		proxy.ball_icon_label != null and is_equal_approx(proxy.ball_icon_label.scale.x, 0.65) and is_equal_approx(proxy.ball_icon_label.pixel_size, RemoteDroneProxyScript.BALL_ICON_BASE_PIXEL_SIZE),
		"RemoteDroneProxy applies ball_carrier_icon_scale (0.65) and compact base pixel_size",
		"RemoteDroneProxy ball_icon_label scale/pixel_size mismatch: scale=%.3f pixel=%.5f" % [proxy.ball_icon_label.scale.x if proxy.ball_icon_label else -1.0, proxy.ball_icon_label.pixel_size if proxy.ball_icon_label else -1.0]
	)

	_cleanup()
	print("\n==================================================")
	if _failed == 0:
		print("🎉 ALL P3 STAGE 4 MACRO-FLIGHT & INERTIA TESTS PASSED!")
		quit(0)
	else:
		printerr("❌ %d CHECK(S) FAILED!" % _failed)
		quit(1)
