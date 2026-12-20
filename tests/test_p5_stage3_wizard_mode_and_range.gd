extends SceneTree

## Автотест Этапа 3 П5: Mode 1–4 в мастере калибровки, шаг STEP_RANGE (min/center/max),
## нормализация неидеального стика и статус калибровки по GUID.

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const InputRouterScript := preload("res://scripts/autoload/input_router.gd")
const CalibrationWizardScript := preload("res://ui/calibration_wizard.gd")
const DroneCalibrationScript := preload("res://scripts/drone/drone_calibration.gd")
const AxisNormalizerScript := preload("res://scripts/input/axis_normalizer.gd")

const TEST_CFG_PATH := "user://test_p5_stage3_wizard.cfg"

var _nodes_to_free: Array[Node] = []
var _existing_router: Node = null
var _prev_router_device_id: int = -1
var _prev_router_provider: Callable = Callable()


class MockVisualizer extends Control:
	var last_stick_idx: int = -1
	var last_dir: Vector2 = Vector2.ZERO
	var last_label: String = ""
	var last_left: Vector2 = Vector2.ZERO
	var last_right: Vector2 = Vector2.ZERO

	func set_highlight(stick_idx: int, dir: Vector2, text: String = "") -> void:
		last_stick_idx = stick_idx
		last_dir = dir
		last_label = text

	func set_stick_positions(left: Vector2, right: Vector2) -> void:
		last_left = left
		last_right = right


class MockDrone extends Node:
	var settings_service: Node = null
	var axis_throttle: int = 1
	var inv_throttle: bool = true
	var axis_yaw: int = 0
	var inv_yaw: bool = false
	var axis_pitch: int = 3
	var inv_pitch: bool = true
	var axis_roll: int = 2
	var inv_roll: bool = false
	var calibration_wizard: Control = null


func _cleanup() -> void:
	if _existing_router and is_instance_valid(_existing_router):
		_existing_router.debug_axis_provider = _prev_router_provider
		_existing_router.device_id = _prev_router_device_id
		_existing_router.sync_settings()
		_existing_router = null
	for i: int in range(_nodes_to_free.size() - 1, -1, -1):
		var n: Node = _nodes_to_free[i]
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG_PATH)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _fail(msg: String) -> void:
	printerr("FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_cleanup()

	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TEST_CFG_PATH
	root.add_child(ss)
	_nodes_to_free.append(ss)

	var router: Node = root.get_node_or_null("InputRouter")
	if router != null:
		_existing_router = router
		_prev_router_device_id = router.device_id
		_prev_router_provider = router.debug_axis_provider
	else:
		router = InputRouterScript.new()
		router.name = "InputRouter"
		root.add_child(router)
		_nodes_to_free.append(router)

	var mock_axes: Dictionary = {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0, 6: 0.0, 7: 0.0}
	router.device_id = 0
	router.debug_axis_provider = func(_dev: int, axis: int) -> float:
		return float(mock_axes.get(axis, 0.0))

	# 1. Подсказки Mode 1–4 в CalibrationWizard
	var p_m1_thr: Dictionary = CalibrationWizardScript.get_step_prompt_for_mode("throttle", AxisNormalizerScript.MODE_1)
	var p_m1_pit: Dictionary = CalibrationWizardScript.get_step_prompt_for_mode("pitch", AxisNormalizerScript.MODE_1)
	var p_m2_thr: Dictionary = CalibrationWizardScript.get_step_prompt_for_mode("throttle", AxisNormalizerScript.MODE_2)
	var p_m3_yaw: Dictionary = CalibrationWizardScript.get_step_prompt_for_mode("yaw", AxisNormalizerScript.MODE_3)
	var p_m4_rol: Dictionary = CalibrationWizardScript.get_step_prompt_for_mode("roll", AxisNormalizerScript.MODE_4)
	if not _check(int(p_m1_thr["stick_idx"]) == 2 and str(p_m1_thr["step_suffix"]).contains("ПРАВЫЙ СТИК"), "Mode 1 throttle must be on right stick"):
		return
	if not _check(int(p_m1_pit["stick_idx"]) == 1 and str(p_m1_pit["step_suffix"]).contains("ЛЕВЫЙ СТИК"), "Mode 1 pitch must be on left stick"):
		return
	if not _check(int(p_m2_thr["stick_idx"]) == 1 and str(p_m2_thr["step_suffix"]).contains("ЛЕВЫЙ СТИК"), "Mode 2 throttle must be on left stick"):
		return
	if not _check(int(p_m3_yaw["stick_idx"]) == 2 and str(p_m3_yaw["step_suffix"]).contains("ПРАВЫЙ СТИК"), "Mode 3 yaw must be on right stick"):
		return
	if not _check(int(p_m4_rol["stick_idx"]) == 1 and str(p_m4_rol["step_suffix"]).contains("ЛЕВЫЙ СТИК"), "Mode 4 roll must be on left stick"):
		return

	# 2. Обратная совместимость start_wizard() без флага (STEP_ROL -> DONE, 9 аргументов)
	var wiz_compat: Control = CalibrationWizardScript.new()
	wiz_compat._os_name_override = "Windows"
	var compat_viz := MockVisualizer.new()
	wiz_compat.visualizer = compat_viz
	wiz_compat.stick_mode_override = AxisNormalizerScript.MODE_1
	root.add_child(wiz_compat)
	_nodes_to_free.append(wiz_compat)
	await process_frame

	wiz_compat.start_wizard()
	wiz_compat.next_step_or_apply() # STEP_THR (в Mode 1 — правый стик!)
	if not _check(compat_viz.last_stick_idx == 2 and compat_viz.last_label == "Газ", "Wizard visualizer highlight must reflect Mode 1 right stick for throttle"):
		return
	mock_axes[1] = -1.0
	wiz_compat._process(0.5)
	mock_axes[1] = 0.0
	mock_axes[0] = -1.0
	wiz_compat._process(0.5)
	mock_axes[0] = 0.0
	mock_axes[3] = -1.0
	wiz_compat._process(0.5)
	mock_axes[3] = 0.0
	mock_axes[2] = 1.0
	wiz_compat._process(0.5)
	mock_axes[2] = 0.0
	if not _check(wiz_compat.current_state == CalibrationWizardScript.WizardState.DONE, "start_wizard() without flag must transition STEP_ROL -> DONE"):
		return
	var legacy_args: Array = []
	wiz_compat.wizard_completed.connect(func(a, b, c, d, e, f, g, h, i):
		legacy_args.append_array([a, b, c, d, e, f, g, h, i])
	)
	wiz_compat.next_step_or_apply()
	if not _check(legacy_args.size() == 9, "wizard_completed must still emit 9 args"):
		return

	# 3. Полный мастер с STEP_RANGE на асимметричном стике (-0.82 .. +0.88, центр +0.04)
	var wiz: Control = CalibrationWizardScript.new()
	wiz._os_name_override = "Windows"
	wiz.stick_mode_override = AxisNormalizerScript.MODE_2
	root.add_child(wiz)
	_nodes_to_free.append(wiz)
	await process_frame

	var got_wizard: Array = []
	var got_ranges: Dictionary = {}
	wiz.wizard_completed.connect(func(a, b, c, d, e, f, g, h, i):
		got_wizard.append_array([a, b, c, d, e, f, g, h, i])
	)
	wiz.range_calibration_completed.connect(func(r: Dictionary):
		got_ranges.merge(r, true)
	)

	wiz.start_wizard(true)
	wiz.next_step_or_apply()
	# Назначаем оси 1 (thr), 0 (yaw), 3 (pit), 2 (rol)
	mock_axes[1] = -0.82
	wiz._process(0.5)
	mock_axes[1] = 0.0
	mock_axes[0] = -0.82
	wiz._process(0.5)
	mock_axes[0] = 0.04
	mock_axes[3] = -0.82
	wiz._process(0.5)
	mock_axes[3] = 0.04
	mock_axes[2] = 0.88
	wiz._process(0.5)
	mock_axes[2] = 0.04

	if not _check(wiz.current_state == CalibrationWizardScript.WizardState.STEP_RANGE, "start_wizard(true) must enter STEP_RANGE after STEP_ROL"):
		return
	if not _check(wiz.btn_action.disabled == true, "btn_action must be disabled before full stick travel"):
		return

	# Малый ход (< 0.2) не разблокирует кнопку
	mock_axes[2] = 0.08
	wiz._process(0.016)
	if not _check(wiz.btn_action.disabled == true, "btn_action must stay disabled on small travel"):
		return

	# Полный ход по всем 4 осям (асимметричный -0.82..+0.88)
	for ax: int in [0, 1, 2, 3]:
		mock_axes[ax] = -0.82
	wiz._process(0.016)
	for ax: int in [0, 1, 2, 3]:
		mock_axes[ax] = 0.88
	wiz._process(0.016)
	# Возвращаем в центр (+0.04 для центрируемых осей)
	for _i: int in range(12):
		mock_axes[0] = 0.04
		mock_axes[1] = -0.82
		mock_axes[2] = 0.04
		mock_axes[3] = 0.04
		wiz._process(0.016)

	if not _check(wiz.btn_action.disabled == false, "btn_action must enable after all 4 axes reach valid span"):
		return
	wiz.next_step_or_apply() # STEP_RANGE -> DONE
	if not _check(wiz.current_state == CalibrationWizardScript.WizardState.DONE, "Finishing STEP_RANGE must move to DONE"):
		return
	wiz.next_step_or_apply() # DONE -> emit signals
	if not _check(got_wizard.size() == 9, "Full wizard must emit wizard_completed"):
		return
	if not _check(not got_ranges.is_empty() and is_equal_approx(float(got_ranges["rol_min"]), -0.82) and is_equal_approx(float(got_ranges["rol_max"]), 0.88), "Measured roll range must match -0.82..+0.88"):
		return
	if not _check(is_equal_approx(float(got_ranges["rol_center"]), 0.04), "Measured roll center must match 0.04"):
		return

	# 4. Применение в SettingsService + InputRouter: честные -1..+1 и статус по GUID
	ss.apply_calibration(
		int(got_wizard[0]), bool(got_wizard[1]),
		int(got_wizard[2]), bool(got_wizard[3]),
		int(got_wizard[4]), bool(got_wizard[5]),
		int(got_wizard[6]), bool(got_wizard[7]),
		"GUID-A", false
	)
	ss.set_calibration_range_dict(got_ranges, true)
	router.sync_settings(ss)

	mock_axes[2] = -0.82
	mock_axes[1] = 0.88
	var sample_min: Dictionary = router.sample_flight_channels(0.016, false)
	if not _check(is_equal_approx(float(sample_min["hud_roll"]), -1.0), "Roll -0.82 must normalize to -1.0, got %s" % str(sample_min["hud_roll"])):
		return
	mock_axes[2] = 0.88
	var sample_max: Dictionary = router.sample_flight_channels(0.016, false)
	if not _check(is_equal_approx(float(sample_max["hud_roll"]), 1.0), "Roll +0.88 must normalize to +1.0, got %s" % str(sample_max["hud_roll"])):
		return
	mock_axes[2] = 0.04
	var sample_center: Dictionary = router.sample_flight_channels(0.016, false)
	if not _check(is_equal_approx(float(sample_center["hud_roll"]), 0.0), "Roll +0.04 center must normalize to 0.0"):
		return

	var status_ok: Dictionary = AxisNormalizerScript.compute_calibration_status(ss.calibrated, ss.calibrated_guid, "GUID-A", ss.get_calibration_range_dict())
	var status_mismatch: Dictionary = AxisNormalizerScript.compute_calibration_status(ss.calibrated, ss.calibrated_guid, "GUID-B", ss.get_calibration_range_dict())
	var status_uncal: Dictionary = AxisNormalizerScript.compute_calibration_status(false, "", "GUID-A", ss.get_calibration_range_dict())
	if not _check(bool(status_ok["calibrated"]) == true and int(status_ok["code"]) == AxisNormalizerScript.STATUS_CALIBRATED, "Same GUID must be calibrated"):
		return
	if not _check(bool(status_mismatch["calibrated"]) == false and int(status_mismatch["code"]) == AxisNormalizerScript.STATUS_DEVICE_MISMATCH, "Different GUID must report device mismatch"):
		return
	if not _check(bool(status_uncal["calibrated"]) == false and int(status_uncal["code"]) == AxisNormalizerScript.STATUS_NOT_CALIBRATED, "Uncalibrated flag must report not calibrated"):
		return

	# 5. Отдельный вход start_range_calibration()
	var wiz_range_only: Control = CalibrationWizardScript.new()
	root.add_child(wiz_range_only)
	_nodes_to_free.append(wiz_range_only)
	await process_frame
	var ro_wizard_emitted: Array = [false]
	var ro_range: Dictionary = {}
	wiz_range_only.wizard_completed.connect(func(_a, _b, _c, _d, _e, _f, _g, _h, _i): ro_wizard_emitted[0] = true)
	wiz_range_only.range_calibration_completed.connect(func(r: Dictionary): ro_range.merge(r, true))
	wiz_range_only.start_range_calibration(1, 0, 3, 2)
	if not _check(wiz_range_only.current_state == CalibrationWizardScript.WizardState.STEP_RANGE, "start_range_calibration must enter STEP_RANGE directly"):
		return
	for ax: int in [0, 1, 2, 3]:
		mock_axes[ax] = -0.75
	wiz_range_only._process(0.016)
	for ax: int in [0, 1, 2, 3]:
		mock_axes[ax] = 0.75
	wiz_range_only._process(0.016)
	wiz_range_only.next_step_or_apply()
	wiz_range_only.next_step_or_apply()
	if not _check(ro_wizard_emitted[0] == false and not ro_range.is_empty(), "range-only mode must emit range_calibration_completed without wizard_completed"):
		return

	# 6. Синхронизация drone_calibration.gd с Mode 1
	var mock_drone := MockDrone.new()
	ss.stick_mode = AxisNormalizerScript.MODE_1
	mock_drone.settings_service = ss
	root.add_child(mock_drone)
	_nodes_to_free.append(mock_drone)
	var dc := DroneCalibrationScript.new(mock_drone)
	var dc_viz := MockVisualizer.new()
	dc.stick_visualizer = dc_viz
	var dc_lbl_step := Label.new()
	dc.lbl_wizard_step = dc_lbl_step
	mock_drone.add_child(dc_viz)
	mock_drone.add_child(dc_lbl_step)
	dc._wizard_start_step(DroneCalibrationScript.WizardState.STEP_THR)
	if not _check(dc_viz.last_stick_idx == 2 and dc_lbl_step.text.contains("ПРАВЫЙ СТИК"), "drone_calibration Mode 1 throttle must highlight right stick"):
		return

	_cleanup()
	print("PASS: test_p5_stage3_wizard_mode_and_range")
	quit(0)
