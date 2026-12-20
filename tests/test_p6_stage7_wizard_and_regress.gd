extends SceneTree
## Автотест Этапа 7 П6:
## 1) Acid Volt стиль, 3-этапный индикатор и полная беззвучность CalibrationWizard
## 2) Живой StickVisualizer (Mode 1-4, стрелка направления, закраска Range)
## 3) Интерактивный шаг Check на WizardState.DONE до нажатия «Применить и Сохранить»
## 4) 0-оверхед при закрытой паузе + адаптивность 1280x720 / 1920x1080 и фокус клавиатурой/геймпадом

const CalibrationWizardScript := preload("res://ui/calibration_wizard.gd")
const StickVisualizerScript := preload("res://scripts/ui/stick_visualizer.gd")
const SettingsScreenScript := preload("res://ui/settings/settings_screen.gd")
const PauseMenuScript := preload("res://ui/pause_menu.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const InputRouterScript := preload("res://scripts/autoload/input_router.gd")
const AxisNormalizerScript := preload("res://scripts/input/axis_normalizer.gd")

const TEST_CFG := "user://test_p6_stage7_wizard.cfg"

var _nodes_to_free: Array[Node] = []
var _existing_router: Node = null
var _prev_router_dev_id: int = -1
var _prev_router_provider: Callable = Callable()


func _cleanup() -> void:
	paused = false
	if _existing_router != null and is_instance_valid(_existing_router):
		_existing_router.debug_axis_provider = _prev_router_provider
		_existing_router.device_id = _prev_router_dev_id
		_existing_router.sync_settings()
		_existing_router = null
	for i: int in range(_nodes_to_free.size() - 1, -1, -1):
		var n: Node = _nodes_to_free[i]
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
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
	print("--- Running test_p6_stage7_wizard_and_regress.gd ---")
	await process_frame
	_cleanup()

	# 1. Проверка исходника calibration_wizard.gd на отсутствие /root/ вызовов и звуков
	var wiz_src: String = FileAccess.get_file_as_string("res://ui/calibration_wizard.gd")
	if not _check(not wiz_src.is_empty(), "calibration_wizard.gd must be readable"):
		return
	if not _check(not wiz_src.contains("get_node_or_null(\"/root/"), "calibration_wizard.gd must not use raw get_node_or_null('/root/...')"):
		return
	if not _check(not wiz_src.contains("play_ui_"), "calibration_wizard.gd must stay completely silent"):
		return

	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_nodes_to_free.append(ss)

	var router: Node = root.get_node_or_null("InputRouter")
	if router != null:
		_existing_router = router
		_prev_router_dev_id = router.device_id
		_prev_router_provider = router.debug_axis_provider
	else:
		router = InputRouterScript.new()
		router.name = "InputRouter"
		root.add_child(router)
		_nodes_to_free.append(router)

	var mock_axes: Dictionary = {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0, 6: 0.0, 7: 0.0}
	router.device_id = 0
	router.debug_axis_provider = func(_dev: int, ax: int) -> float:
		return float(mock_axes.get(ax, 0.0))

	# 2. Acid Volt оформление, 3 пилюли этапов, встроенный StickVisualizer и Mode 1/2
	var wiz: Control = CalibrationWizardScript.new()
	wiz._os_name_override = "Windows"
	wiz.stick_mode_override = AxisNormalizerScript.MODE_2
	root.add_child(wiz)
	_nodes_to_free.append(wiz)
	await process_frame

	if not _check(wiz._panel != null and wiz._panel.get_theme_stylebox("panel") is ChamferStyleBox, "WizardPanel must use ChamferStyleBox"):
		return
	if not _check(wiz._stage_pills.size() == 3, "CalibrationWizard must have 3 stage pills"):
		return
	if not _check(wiz._internal_visualizer != null and wiz.visualizer == wiz._internal_visualizer, "CalibrationWizard must embed StickVisualizer"):
		return
	for btn_name: String in ["btn_action", "btn_cancel", "btn_skip"]:
		var b: Button = wiz.get(btn_name) as Button
		if not _check(b is AcidMenuButton and bool(b.get_meta("no_ui_click", false)), "%s must be AcidMenuButton with no_ui_click=true" % btn_name):
			return
	if not _check(not wiz.btn_cancel.focus_neighbor_right.is_empty() and not wiz.btn_action.focus_neighbor_left.is_empty(), "Wizard action buttons must have horizontal focus neighbors"):
		return

	# 3. Проход Sticks -> Range -> Check
	wiz.start_wizard(true)
	await process_frame
	if not _check(wiz.get_current_stage_index() == 1 and wiz.is_processing(), "Stage 1 must be active after start_wizard"):
		return

	wiz.next_step_or_apply() # READY -> STEP_THR
	if not _check(wiz._internal_visualizer.highlight_stick == 1 and wiz._internal_visualizer.highlight_label == "Газ", "Mode 2 throttle must highlight left stick"):
		return

	# Проходим 4 оси: thr=1 (-1 -> inv), yaw=0 (-1 -> !inv), pit=3 (-1 -> inv), rol=2 (+1 -> !inv)
	mock_axes[1] = -0.9
	wiz._process(0.5)
	mock_axes[1] = 0.0
	mock_axes[0] = -0.9
	wiz._process(0.5)
	mock_axes[0] = 0.0
	mock_axes[3] = -0.9
	wiz._process(0.5)
	mock_axes[3] = 0.0
	mock_axes[2] = 0.9
	wiz._process(0.5)
	mock_axes[2] = 0.0

	if not _check(wiz.current_state == CalibrationWizardScript.WizardState.STEP_RANGE and wiz.get_current_stage_index() == 2, "After 4 axes must enter Stage 2 (STEP_RANGE)"):
		return

	# Замер пределов и проверка закрашивания Range на StickVisualizer
	for ax: int in [0, 1, 2, 3]:
		mock_axes[ax] = -0.9
	wiz._process(0.016)
	for ax: int in [0, 1, 2, 3]:
		mock_axes[ax] = 0.9
	wiz._process(0.016)
	for _i: int in range(10):
		mock_axes[0] = 0.0
		mock_axes[1] = -0.9
		mock_axes[2] = 0.0
		mock_axes[3] = 0.0
		wiz._process(0.016)

	if not _check(wiz._internal_visualizer.range_mode_enabled and not wiz._internal_visualizer._range_bounds.is_empty(), "STEP_RANGE must enable range painting on StickVisualizer"):
		return

	wiz.next_step_or_apply() # STEP_RANGE -> DONE (Check)
	if not _check(wiz.current_state == CalibrationWizardScript.WizardState.DONE and wiz.get_current_stage_index() == 3, "Finishing Range must enter Stage 3 (DONE / Check)"):
		return
	if not _check(not wiz._internal_visualizer.range_mode_enabled, "DONE (Check) must clear range painting overlay"):
		return
	if not _check(wiz._check_panel != null and wiz._check_panel.visible and wiz.is_processing(), "DONE (Check) must show 4 channel bars and keep _process active"):
		return

	# 4. Проверка живой реакции Check ДО нажатия «Применить и Сохранить»
	mock_axes[1] = -0.9 # газ макс (inv = true -> +1.0)
	mock_axes[0] = 0.9  # yaw вправо (+1.0)
	mock_axes[2] = 0.9  # roll вправо (+1.0)
	mock_axes[3] = -0.9 # pitch вверх (inv = true -> +1.0)
	wiz._process(0.016)

	var snap: Dictionary = wiz.last_check_snapshot
	if not _check(is_equal_approx(float(snap.get("thr", -1.0)), 1.0) and is_equal_approx(float(snap.get("roll", snap.get("rol", 0.0))), 1.0) and is_equal_approx(float(snap.get("pit", 0.0)), 1.0) and is_equal_approx(float(snap.get("yaw", 0.0)), 1.0), "Check step must normalize all 4 channels live before apply, got %s" % str(snap)):
		return
	if not _check(wiz._internal_visualizer.left_stick.is_equal_approx(Vector2(1.0, 1.0)) and wiz._internal_visualizer.right_stick.is_equal_approx(Vector2(1.0, 1.0)), "Check step must drive StickVisualizer sticks live in Mode 2"):
		return

	var got_wiz: Array = []
	var got_rng: Dictionary = {}
	wiz.wizard_completed.connect(func(a, b, c, d, e, f, g, h, i) -> void:
		got_wiz.append_array([a, b, c, d, e, f, g, h, i])
	)
	wiz.range_calibration_completed.connect(func(r: Dictionary) -> void:
		got_rng.merge(r, true)
	)
	wiz.next_step_or_apply() # Применить и Сохранить
	await process_frame

	if not _check(got_wiz.size() == 9 and not got_rng.is_empty(), "Applying from Check step must emit 9-arg wizard_completed and range_calibration_completed"):
		return
	if not _check(not wiz.visible and wiz.current_state == CalibrationWizardScript.WizardState.IDLE and not wiz.is_processing() and not wiz._internal_visualizer.is_processing(), "Closed wizard and its visualizer must have 0-overhead (_process disabled)"):
		return

	# 5. 0-оверхед при закрытой паузе + цикл открыть/закрыть
	var pm: Control = PauseMenuScript.new()
	root.add_child(pm)
	_nodes_to_free.append(pm)
	await process_frame

	var scr: Control = pm._settings_panel as Control
	if not _check(scr != null and not scr.is_processing_input() and not scr.controller_panel.is_processing() and not scr.controller_panel.device_visual_widget.is_processing() and not scr.rates_view.is_processing(), "Closed PauseMenu must keep SettingsScreen/ControllerPanel/DeviceVisualWidget/RatesView idle"):
		return

	pm.open(false)
	pm._on_settings_pressed()
	scr.select_section("controls")
	await process_frame
	if not _check(scr.is_processing_input() and scr.controller_panel.is_processing(), "Open controls settings must activate input & live preview"):
		return
	pm._on_settings_back_pressed()
	pm._on_resume_pressed()
	await process_frame
	if not _check(not scr.is_processing_input() and not scr.controller_panel.is_processing() and not scr.rates_view.is_processing(), "Resumed game must restore 0-overhead on all settings widgets"):
		return

	# 6. Адаптивность 1280x720 и 1920x1080 + фокусные соседи навигации
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	root.add_child(sv)
	_nodes_to_free.append(sv)

	var scr_vp: Control = SettingsScreenScript.new()
	scr_vp.visible = true
	sv.add_child(scr_vp)
	await process_frame
	scr_vp.select_section("controls")
	scr_vp.controller_panel._open_calibration_wizard()
	await process_frame

	var emb_wiz: Control = scr_vp.controller_panel.wizard_instance
	if not _check(emb_wiz != null and emb_wiz._panel != null, "Embedded wizard must build inside ControllerPanel"):
		return
	var wiz_sz_720: Vector2 = emb_wiz._panel.size
	if not _check(wiz_sz_720.x <= 1280.0 and wiz_sz_720.y <= 720.0, "Wizard panel must fit inside 1280x720 SettingsScreen, got %s" % str(wiz_sz_720)):
		return

	var first_nav: Button = scr_vp._nav_buttons["camera_hud"] as Button
	if not _check(not first_nav.focus_neighbor_top.is_empty() and not first_nav.focus_neighbor_bottom.is_empty(), "SettingsScreen nav buttons must have vertical focus neighbors"):
		return

	sv.size = Vector2i(1920, 1080)
	await process_frame
	scr_vp._update_window_size()
	emb_wiz._update_panel_layout()
	await process_frame
	var wiz_sz_1080: Vector2 = emb_wiz._panel.size
	if not _check(wiz_sz_1080.x <= 1920.0 and wiz_sz_1080.y <= 1080.0 and wiz_sz_1080.x >= wiz_sz_720.x, "Wizard panel must scale cleanly at 1920x1080, got %s" % str(wiz_sz_1080)):
		return

	sv.remove_child(scr_vp)
	scr_vp.free()

	_cleanup()
	print("PASS: test_p6_stage7_wizard_and_regress")
	quit(0)
