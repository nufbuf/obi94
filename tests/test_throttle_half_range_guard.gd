extends SceneTree

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const InputRouterScript := preload("res://scripts/autoload/input_router.gd")
const CalibrationWizardScript := preload("res://ui/calibration_wizard.gd")
const ControllerPanelScript := preload("res://ui/controller_panel.gd")

const TEST_CFG_PATH := "user://test_throttle_half_range_guard.cfg"

var _nodes_to_free: Array[Node] = []
var _existing_router: Node = null
var _prev_router_device_id: int = -1
var _prev_router_provider: Callable = Callable()


func _cleanup() -> void:
	if _existing_router and is_instance_valid(_existing_router):
		_existing_router.debug_axis_provider = _prev_router_provider
		_existing_router.device_id = _prev_router_device_id
		_existing_router = null
	for i in range(_nodes_to_free.size() - 1, -1, -1):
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
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _init() -> void:
	print("--- Running test_throttle_half_range_guard.gd ---")
	await process_frame
	_cleanup()

	# Изолированный SettingsService с тестовым файлом (не трогает реальный user://settings.cfg)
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
	router.device_id = 0

	var mock_axes: Dictionary = {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0, 6: 0.0, 7: 0.0}
	router.debug_axis_provider = func(_dev: int, axis: int) -> float:
		return float(mock_axes.get(axis, 0.0))

	# 1. CalibrationWizard на Windows: base_val = 0.0, cur = -1.0 -> detected_thr_half == false
	var wiz_win: Node = CalibrationWizardScript.new()
	wiz_win._os_name_override = "Windows"
	root.add_child(wiz_win)
	_nodes_to_free.append(wiz_win)

	wiz_win.start_wizard()
	mock_axes[1] = 0.0
	wiz_win.next_step_or_apply()
	if not _check(wiz_win.current_state == CalibrationWizardScript.WizardState.STEP_THR, "Wizard (Win) should enter STEP_THR"):
		return
	mock_axes[1] = -1.0
	wiz_win._process(1.0)
	if not _check(wiz_win.detected_thr_axis == 1, "Wizard (Win) should detect throttle axis 1"):
		return
	if not _check(wiz_win.detected_thr_half == false, "Wizard (Win) must NOT auto-enable detected_thr_half"):
		return

	# 2. CalibrationWizard на Linux: base_val = 0.0, cur = -1.0 -> detected_thr_half == true
	var wiz_lin: Node = CalibrationWizardScript.new()
	wiz_lin._os_name_override = "Linux"
	root.add_child(wiz_lin)
	_nodes_to_free.append(wiz_lin)

	wiz_lin.start_wizard()
	mock_axes[1] = 0.0
	wiz_lin.next_step_or_apply()
	if not _check(wiz_lin.current_state == CalibrationWizardScript.WizardState.STEP_THR, "Wizard (Linux) should enter STEP_THR"):
		return
	mock_axes[1] = -1.0
	wiz_lin._process(1.0)
	if not _check(wiz_lin.detected_thr_half == true, "Wizard (Linux) should still auto-detect detected_thr_half when base_val == 0.0"):
		return
	mock_axes[1] = 0.0

	# 3. ControllerPanel._on_wizard_completed на Windows: сбрасывает throttle_half_range в false
	ss.throttle_half_range = true
	var cp_win: Node = ControllerPanelScript.new()
	cp_win.ss = ss
	cp_win._os_name_override = "Windows"
	root.add_child(cp_win)
	_nodes_to_free.append(cp_win)

	cp_win.wizard_instance = wiz_lin # даже если у wizard_instance стояло detected_thr_half = true
	cp_win._on_wizard_completed(1, true, 0, false, 3, true, 2, false, "TEST-GUID")
	if not _check(ss.throttle_half_range == false, "ControllerPanel (Win) must reset throttle_half_range to false on wizard completion"):
		return
	if not _check(cp_win.chk_half_thr != null and cp_win.chk_half_thr.button_pressed == false, "chk_half_thr must stay unchecked after wizard on Windows"):
		return

	# 4. Попытка вручную включить галочку на Windows -> откат + ConfirmationDialog
	cp_win.chk_half_thr.button_pressed = true
	if not _check(ss.throttle_half_range == false, "Clicking chk_half_thr on Windows must NOT enable throttle_half_range immediately"):
		return
	if not _check(cp_win.chk_half_thr.button_pressed == false, "chk_half_thr visual state must roll back until confirmed"):
		return
	if not _check(cp_win._half_thr_confirm_dialog != null, "ConfirmationDialog must be created on Windows"):
		return
	var dlg_text: String = cp_win._half_thr_confirm_dialog.dialog_text
	if not _check(dlg_text.find("Windows") != -1 and dlg_text.find("Linux") != -1, "Dialog text must mention both Windows and Linux"):
		return

	# Отмена диалога оставляет настройку выключенной
	cp_win._half_thr_confirm_dialog.canceled.emit()
	cp_win._half_thr_confirm_dialog.hide()
	if not _check(ss.throttle_half_range == false and cp_win.chk_half_thr.button_pressed == false, "Canceling dialog must keep throttle_half_range disabled"):
		return

	# Подтверждение диалога включает настройку
	cp_win._half_thr_confirm_dialog.confirmed.emit()
	cp_win._half_thr_confirm_dialog.hide()
	if not _check(ss.throttle_half_range == true and cp_win.chk_half_thr.button_pressed == true, "Confirming dialog must enable throttle_half_range"):
		return

	# Повторное снятие галочки отключает настройку сразу
	cp_win.chk_half_thr.button_pressed = false
	if not _check(ss.throttle_half_range == false and cp_win.chk_half_thr.button_pressed == false, "Unchecking chk_half_thr must immediately disable throttle_half_range"):
		return

	# 5. ControllerPanel на Linux: включает без диалога
	ss.throttle_half_range = false
	var cp_lin: Node = ControllerPanelScript.new()
	cp_lin.ss = ss
	cp_lin._os_name_override = "Linux"
	root.add_child(cp_lin)
	_nodes_to_free.append(cp_lin)

	cp_lin.chk_half_thr.button_pressed = true
	if not _check(ss.throttle_half_range == true and cp_lin.chk_half_thr.button_pressed == true, "On Linux chk_half_thr must enable throttle_half_range directly"):
		return
	if not _check(cp_lin._half_thr_confirm_dialog == null, "On Linux no confirmation dialog should be opened"):
		return

	_cleanup()
	print("✓ test_throttle_half_range_guard.gd PASSED")
	quit(0)
