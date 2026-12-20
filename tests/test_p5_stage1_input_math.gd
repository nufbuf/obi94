extends SceneTree

const AxisNormalizerScript := preload("res://scripts/input/axis_normalizer.gd")
const KbmVirtualControllerScript := preload("res://scripts/input/kbm_virtual_controller.gd")


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _init() -> void:
	print("--- Running test_p5_stage1_input_math.gd ---")

	# 1. AxisNormalizer: раскладки Mode 1..4 (sticks_to_channels <-> channels_to_sticks)
	for mode: int in [1, 2, 3, 4]:
		var ch: Dictionary = AxisNormalizerScript.sticks_to_channels(mode, -0.4, 0.7, 0.25, -0.6)
		var back: Dictionary = AxisNormalizerScript.channels_to_sticks(
			mode,
			float(ch["throttle"]),
			float(ch["yaw"]),
			float(ch["pitch"]),
			float(ch["roll"])
		)
		var l: Vector2 = back["left"]
		var r: Vector2 = back["right"]
		if not _check(is_equal_approx(l.x, -0.4) and is_equal_approx(l.y, 0.7) and is_equal_approx(r.x, 0.25) and is_equal_approx(r.y, -0.6), "Mode %d round-trip failed" % mode):
			return
		var info: Dictionary = AxisNormalizerScript.get_mode_info(mode)
		if not _check(int(info.get("mode", 0)) == mode and not str(info.get("name", "")).is_empty(), "Mode %d info missing" % mode):
			return

	# Проверка конкретных каналов Mode 1 и Mode 2
	var m1: Dictionary = AxisNormalizerScript.sticks_to_channels(1, 0.1, 0.2, 0.3, 0.4)
	if not _check(is_equal_approx(float(m1["yaw"]), 0.1) and is_equal_approx(float(m1["pitch"]), 0.2) and is_equal_approx(float(m1["roll"]), 0.3) and is_equal_approx(float(m1["throttle"]), 0.4), "Mode 1 mapping mismatch"):
		return
	var m2: Dictionary = AxisNormalizerScript.sticks_to_channels(2, 0.1, 0.2, 0.3, 0.4)
	if not _check(is_equal_approx(float(m2["yaw"]), 0.1) and is_equal_approx(float(m2["throttle"]), 0.2) and is_equal_approx(float(m2["roll"]), 0.3) and is_equal_approx(float(m2["pitch"]), 0.4), "Mode 2 mapping mismatch"):
		return

	# 2. Асимметричный Range (min=-0.6, center=0.1, max=0.9)
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_centered_axis(0.1, -0.6, 0.1, 0.9), 0.0), "Center 0.1 must normalize to 0.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_centered_axis(-0.6, -0.6, 0.1, 0.9), -1.0), "Min -0.6 must normalize to -1.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_centered_axis(0.9, -0.6, 0.1, 0.9), 1.0), "Max 0.9 must normalize to +1.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_centered_axis(0.5, -0.6, 0.1, 0.9), 0.5), "Midpoint 0.5 between 0.1 and 0.9 must normalize to 0.5"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_centered_axis(-0.25, -0.6, 0.1, 0.9), -0.5), "Midpoint -0.25 between -0.6 and 0.1 must normalize to -0.5"):
		return

	# Нулевой интервал без NaN/INF и без деления на ноль
	var zero_c: float = AxisNormalizerScript.normalize_centered_axis(0.3, 0.5, 0.5, 0.5)
	if not _check(not is_nan(zero_c) and not is_inf(zero_c) and is_equal_approx(zero_c, 0.0), "Zero span centered axis must return 0.0 safely"):
		return
	var zero_t: float = AxisNormalizerScript.normalize_throttle_axis(0.3, 0.5, 0.5, 0.5)
	if not _check(not is_nan(zero_t) and not is_inf(zero_t) and is_equal_approx(zero_t, -1.0), "Zero span throttle axis must return -1.0 safely"):
		return

	# Газ: полный диапазон, кастомный Range, Linux half_range
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_throttle_axis(-0.4, -0.4, 0.0, 0.8), -1.0), "Custom range min throttle must be -1.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_throttle_axis(0.2, -0.4, 0.0, 0.8), 0.0), "Custom range mid throttle must be 0.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_throttle_axis(0.8, -0.4, 0.0, 0.8), 1.0), "Custom range max throttle must be +1.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_throttle_axis(0.0, -1.0, 0.0, 1.0, false, true), -1.0), "Half-range 0.0 must be -1.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_throttle_axis(0.5, -1.0, 0.0, 1.0, false, true), 0.0), "Half-range 0.5 must be 0.0"):
		return
	if not _check(is_equal_approx(AxisNormalizerScript.normalize_throttle_axis(1.0, -1.0, 0.0, 1.0, false, true), 1.0), "Half-range 1.0 must be +1.0"):
		return

	# Статусы калибровки (Откалиброван / Не откалиброван / Другое устройство)
	var valid_range: Dictionary = {
		"thr_min": -0.9, "thr_center": 0.0, "thr_max": 0.9,
		"yaw_min": -0.9, "yaw_center": 0.0, "yaw_max": 0.9,
		"pit_min": -0.9, "pit_center": 0.0, "pit_max": 0.9,
		"rol_min": -0.9, "rol_center": 0.0, "rol_max": 0.9,
	}
	var st_ok: Dictionary = AxisNormalizerScript.compute_calibration_status(true, "GUID-A", "GUID-A", valid_range)
	if not _check(bool(st_ok["calibrated"]) and int(st_ok["code"]) == AxisNormalizerScript.STATUS_CALIBRATED, "Status must be CALIBRATED"):
		return
	var st_no: Dictionary = AxisNormalizerScript.compute_calibration_status(false, "", "GUID-A", valid_range)
	if not _check(not bool(st_no["calibrated"]) and int(st_no["code"]) == AxisNormalizerScript.STATUS_NOT_CALIBRATED, "Status must be NOT_CALIBRATED"):
		return
	var st_mis: Dictionary = AxisNormalizerScript.compute_calibration_status(true, "GUID-A", "GUID-B", valid_range)
	if not _check(not bool(st_mis["calibrated"]) and int(st_mis["code"]) == AxisNormalizerScript.STATUS_DEVICE_MISMATCH, "Status must be DEVICE_MISMATCH"):
		return

	# 3. KbmVirtualController: размер квадрата (cm + DPI) и приоритет square_calibrated_px
	var kbm: RefCounted = KbmVirtualControllerScript.new()
	kbm.configure({
		"preset": KbmVirtualControllerScript.PRESET_SQUARE_ASDF,
		"square_size_cm": 10.0,
		"mouse_dpi": 800,
		"square_calibrated_px": 0.0,
		"mouse_deadzone": 0.0,
		"yaw_strong": 1.0,
		"yaw_weak": 0.35,
		"yaw_ramp_speed": 100.0,
		"wheel_steps_full": 10,
		"throttle_smooth_ms": 0.0,
	})
	var expected_side: float = (10.0 / 2.54) * 800.0
	if not _check(is_equal_approx(kbm.get_square_side_px(), expected_side), "Square side from cm+DPI mismatch"):
		return
	kbm.configure({"square_calibrated_px": 400.0})
	if not _check(is_equal_approx(kbm.get_square_side_px(), 400.0), "Calibrated px must override cm+DPI"):
		return

	# Жёсткий зажим границы квадрата без мёртвого запаса + отсутствие автоцентровки в пресете 0
	kbm.feed_mouse_motion(Vector2(5000.0, 0.0))
	var ch_edge: Dictionary = kbm.step(0.016)
	if not _check(is_equal_approx(float(ch_edge["roll"]), 1.0), "Overshoot +5000px must clamp roll to 1.0"):
		return
	kbm.feed_mouse_motion(Vector2(-100.0, 0.0))
	var ch_back: Dictionary = kbm.step(0.016)
	if not _check(float(ch_back["roll"]) < 1.0 and is_equal_approx(float(ch_back["roll"]), 0.5), "Moving -100px from edge of 400px square must immediately drop roll to 0.5 without dead margin"):
		return
	# Несколько шагов без движения мыши: в пресете 0 стик не возвращается
	for _i in range(20):
		ch_back = kbm.step(1.0 / 60.0)
	if not _check(is_equal_approx(float(ch_back["roll"]), 0.5), "Preset 0 must NOT auto-center mouse"):
		return

	# recenter_mouse() мгновенно обнуляет pitch и roll
	kbm.feed_mouse_motion(Vector2(0.0, -100.0))
	kbm.step(0.016)
	kbm.recenter_mouse()
	var ch_rec: Dictionary = kbm.step(0.016)
	if not _check(is_equal_approx(float(ch_rec["roll"]), 0.0) and is_equal_approx(float(ch_rec["pitch"]), 0.0), "recenter_mouse() must zero pitch and roll immediately"):
		return

	# Пресет 1: автовозврат работает
	kbm.configure({"preset": KbmVirtualControllerScript.PRESET_VIRTUAL_STICK, "auto_center": 5.0})
	kbm.feed_mouse_motion(Vector2(200.0, 0.0))
	var ch_vs_start: Dictionary = kbm.step(0.0)
	if not _check(is_equal_approx(float(ch_vs_start["roll"]), 1.0), "Preset 1 start roll must be 1.0"):
		return
	var ch_vs_end: Dictionary = kbm.step(0.5)
	if not _check(is_equal_approx(float(ch_vs_end["roll"]), 0.0), "Preset 1 must auto-center mouse toward 0.0"):
		return

	# 4. ASDF Yaw приоритеты и компенсация
	kbm.configure({"preset": KbmVirtualControllerScript.PRESET_SQUARE_ASDF, "yaw_strong": 1.0, "yaw_weak": 0.35, "yaw_ramp_speed": 200.0})
	kbm.set_yaw_keys(true, false, false, false) # S
	if not _check(is_equal_approx(float(kbm.step(0.1)["yaw"]), -1.0), "ASDF: S must give -1.0"):
		return
	kbm.set_yaw_keys(false, false, true, false) # A
	if not _check(is_equal_approx(float(kbm.step(0.1)["yaw"]), -0.35), "ASDF: A must give -0.35"):
		return
	kbm.set_yaw_keys(true, false, true, false) # S + A -> max(-1.0)
	if not _check(is_equal_approx(float(kbm.step(0.1)["yaw"]), -1.0), "ASDF: S+A must pick strong -1.0"):
		return
	kbm.set_yaw_keys(true, true, false, false) # S + D -> 0.0
	if not _check(is_equal_approx(float(kbm.step(0.1)["yaw"]), 0.0), "ASDF: S+D must cancel to 0.0"):
		return
	kbm.set_yaw_keys(true, false, false, true) # S + F -> +0.35 - 1.0 = -0.65
	if not _check(is_equal_approx(float(kbm.step(0.1)["yaw"]), -0.65), "ASDF: S+F must yield -0.65"):
		return
	kbm.set_yaw_keys(false, false, false, false) # release -> 0.0
	if not _check(is_equal_approx(float(kbm.step(0.1)["yaw"]), 0.0), "ASDF: release must return to 0.0"):
		return

	# 5. Колёсико мыши: шаги, factor, сглаживание по throttle_smooth_ms и cut_throttle()
	kbm.reset_state(false)
	kbm.configure({"wheel_steps_full": 10, "throttle_smooth_ms": 50.0})
	kbm.feed_wheel(1, 2.0) # +0.20 к целевой тяге -> throttle target = 0.2 -> в [-1..1] это -0.6
	var thr_t0: float = float(kbm.step(1.0 / 120.0)["throttle"])
	if not _check(thr_t0 > -1.0 and thr_t0 < -0.6, "Smoothed wheel throttle must move partially on first 120Hz tick"):
		return
	var thr_settled: float = thr_t0
	for _j in range(60):
		thr_settled = float(kbm.step(1.0 / 120.0)["throttle"])
	if not _check(absf(thr_settled - (-0.6)) < 0.01, "Smoothed wheel throttle must settle near -0.6 (got %f)" % thr_settled):
		return
	kbm.cut_throttle()
	var thr_cut: float = float(kbm.step(1.0 / 120.0)["throttle"])
	if not _check(is_equal_approx(thr_cut, -1.0), "cut_throttle() must drop throttle to -1.0 immediately"):
		return

	print("✓ test_p5_stage1_input_math.gd PASSED")
	quit(0)
