extends SceneTree

const ControllerPanelScript := preload("res://ui/controller_panel.gd")
const DeviceVisualWidgetScript := preload("res://ui/controller/device_visual_widget.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const InputRouterScript := preload("res://scripts/autoload/input_router.gd")
const AxisNormalizerScript := preload("res://scripts/input/axis_normalizer.gd")

const TEST_CFG := "user://test_p6_controls_visuals.cfg"

var _nodes_to_free: Array[Node] = []
var _existing_router: Node = null
var _prev_router_dev_id: int = -1
var _prev_router_provider: Callable = Callable()


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		printerr("FAIL: " + msg)
		_cleanup()
		quit(1)
		return false
	return true


func _cleanup() -> void:
	if _existing_router != null and is_instance_valid(_existing_router):
		_existing_router.debug_axis_provider = _prev_router_provider
		_existing_router.device_id = _prev_router_dev_id
		_existing_router = null
	for i in range(_nodes_to_free.size() - 1, -1, -1):
		var n: Node = _nodes_to_free[i]
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _init() -> void:
	print("--- Running test_p6_controls_visuals.gd ---")
	await process_frame
	_cleanup()

	var ss: Node = SettingsServiceScript.new()
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_nodes_to_free.append(ss)
	ss.reset_kbm_to_defaults(true)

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
	router.device_id = 0

	var mock_axes: Dictionary = {0: 0.0, 1: 0.0, 2: 0.5, 3: 0.0}
	router.debug_axis_provider = func(_dev: int, ax: int) -> float:
		return float(mock_axes.get(ax, 0.0))

	# 1. Шапка ControllerPanel и смена статуса калибровки
	ss.calibrated = false
	var cp := ControllerPanelScript.new()
	cp.ss = ss
	root.add_child(cp)
	_nodes_to_free.append(cp)

	if not _check(cp.lbl_controller_status != null and cp.lbl_status_badge != null, "Header must contain device name and status badge"):
		return
	if not _check(cp.btn_calibrate != null and cp.device_tab_buttons.size() == 3, "Header must contain btn_calibrate and 3 device segment tabs"):
		return
	if not _check(cp.lbl_status_badge.text == "Не откалиброван", "Badge must show 'Не откалиброван' when ss.calibrated=false"):
		return

	ss.calibrated = true
	ss.set_calibration_range_dict({
		"thr_min": -1.0, "thr_center": 0.0, "thr_max": 1.0,
		"yaw_min": -1.0, "yaw_center": 0.0, "yaw_max": 1.0,
		"pit_min": -1.0, "pit_center": 0.0, "pit_max": 1.0,
		"rol_min": -1.0, "rol_center": 0.0, "rol_max": 1.0,
	}, false)
	cp._update_joypad_status_label()
	if not _check(cp.lbl_status_badge.text == "Откалиброван", "Badge must switch to 'Откалиброван' when calibrated with valid ranges"):
		return

	# 2. DeviceVisualWidget: 0-оверхед, 3 вкладки, Mode 1-4, epsilon-фильтр, скрытие, size==0
	var vis := cp.device_visual_widget
	if not _check(vis != null and not vis.is_processing(), "DeviceVisualWidget must exist and keep _process disabled"):
		return

	# Защита от size == Vector2.ZERO и пустого словаря
	var zero_vis := DeviceVisualWidgetScript.new()
	zero_vis.size = Vector2.ZERO
	zero_vis.apply_snapshot({})
	if not _check(zero_vis.redraw_count == 0, "DeviceVisualWidget with size=0 and empty snapshot must not crash or redraw"):
		zero_vis.free()
		return
	zero_vis.free()

	# Подписи осей для Mode 1-4
	vis.set_stick_mode(1)
	var m1: Dictionary = vis.get_gimbal_axis_labels()
	if not _check(m1["left_x"] == "YAW" and m1["left_y"] == "PIT" and m1["right_x"] == "ROL" and m1["right_y"] == "THR", "Mode 1 gimbal labels mismatch"):
		return
	vis.set_stick_mode(2)
	var m2: Dictionary = vis.get_gimbal_axis_labels()
	if not _check(m2["left_x"] == "YAW" and m2["left_y"] == "THR" and m2["right_x"] == "ROL" and m2["right_y"] == "PIT", "Mode 2 gimbal labels mismatch"):
		return
	vis.set_stick_mode(3)
	var m3: Dictionary = vis.get_gimbal_axis_labels()
	if not _check(m3["left_x"] == "ROL" and m3["left_y"] == "PIT" and m3["right_x"] == "YAW" and m3["right_y"] == "THR", "Mode 3 gimbal labels mismatch"):
		return
	vis.set_stick_mode(4)
	var m4: Dictionary = vis.get_gimbal_axis_labels()
	if not _check(m4["left_x"] == "ROL" and m4["left_y"] == "THR" and m4["right_x"] == "YAW" and m4["right_y"] == "PIT", "Mode 4 gimbal labels mismatch"):
		return

	# Переключение 3 вкладок и epsilon-фильтр (на изолированном экземпляре без фонового _process)
	cp.select_device_tab(0, false)
	var vis_unit := DeviceVisualWidgetScript.new()
	vis_unit.size = Vector2(460, 220)
	root.add_child(vis_unit)
	_nodes_to_free.append(vis_unit)
	await process_frame

	vis_unit.set_device_tab(0)
	var snap_a: Dictionary = {
		"has_pad": true,
		"calibration_status": {"code": AxisNormalizerScript.STATUS_CALIBRATED},
		"axes_norm": {"throttle": -0.5, "yaw": 0.25, "pitch": -0.1, "roll": 0.4},
		"kbm": {"mouse_norm": Vector2(0.1, 0.2), "keys_held": {}},
	}
	vis_unit.apply_snapshot(snap_a)
	var rc1: int = vis_unit.redraw_count
	vis_unit.apply_snapshot(snap_a)
	if not _check(vis_unit.redraw_count == rc1, "Identical snapshot must not trigger extra redraw"):
		return
	var snap_tiny := snap_a.duplicate(true)
	(snap_tiny["axes_norm"] as Dictionary)["roll"] = 0.4005
	vis_unit.apply_snapshot(snap_tiny)
	if not _check(vis_unit.redraw_count == rc1, "Delta < EPS must not trigger redraw"):
		return
	var snap_b := snap_a.duplicate(true)
	(snap_b["axes_norm"] as Dictionary)["roll"] = 0.75
	vis_unit.apply_snapshot(snap_b)
	if not _check(vis_unit.redraw_count == rc1 + 1, "Significant stick change must trigger 1 redraw"):
		return

	# Скрытие и показ
	vis_unit.visible = false
	var rc_hidden_before: int = vis_unit.redraw_count
	var snap_c := snap_b.duplicate(true)
	(snap_c["axes_norm"] as Dictionary)["pitch"] = 0.65
	vis_unit.apply_snapshot(snap_c)
	if not _check(vis_unit.redraw_count == rc_hidden_before, "Hidden DeviceVisualWidget must not redraw"):
		return
	vis_unit.visible = true
	await process_frame
	if not _check(vis_unit.redraw_count == rc_hidden_before + 1, "Showing DeviceVisualWidget after hidden update must flush 1 redraw"):
		return

	# 3. LiveInputStrip: фасад, инверсии, deadzone на FPV и KBM, suppress_inline_kbm_square
	var strip := cp.live_input_strip
	if not _check(strip.chk_inv_thr != null and strip.chk_inv_rol != null and strip.chk_inv_pit != null and strip.chk_inv_yaw != null, "LiveInputStrip must expose chk_inv_* checkboxes"):
		return
	if not _check(strip.slider_deadzone != null and strip.btn_deadzone_tip != null, "LiveInputStrip must expose slider_deadzone and btn_deadzone_tip"):
		return
	if not _check(cp.chk_inv_thr == strip.chk_inv_thr and cp.chk_inv_rol == strip.chk_inv_rol and cp.chk_inv_pit == strip.chk_inv_pit and cp.chk_inv_yaw == strip.chk_inv_yaw, "ControllerPanel chk_inv_* facade must point to LiveInputStrip controls"):
		return
	if not _check(strip.suppress_inline_kbm_square, "ControllerPanel must set suppress_inline_kbm_square=true to avoid duplicate square"):
		return

	cp.select_device_tab(0, false)
	strip.chk_inv_rol.button_pressed = false
	if not _check(ss.inv_roll == false, "Toggling chk_inv_rol on FPV tab must update ss.inv_roll"):
		return
	strip.slider_deadzone.value = 0.14
	if not _check(is_equal_approx(ss.deadzone, 0.14), "Moving slider_deadzone on FPV tab must update ss.deadzone"):
		return

	cp.select_device_tab(2, false)
	if not _check(strip.show_kbm_square == true, "KBM tab must keep show_kbm_square=true"):
		return
	strip.chk_inv_pit.button_pressed = true
	if not _check(ss.kbm_invert_pitch == true, "Toggling chk_inv_pit on KBM tab must update ss.kbm_invert_pitch"):
		return
	strip.slider_deadzone.value = 0.06
	if not _check(is_equal_approx(ss.kbm_mouse_deadzone, 0.06), "Moving slider_deadzone on KBM tab must update ss.kbm_mouse_deadzone"):
		return

	# 4. KbmTabBuilder: CollapsibleSection и расширенные поля
	var kbm := cp._kbm_tab
	if not _check(kbm.advanced_section != null and not kbm.advanced_section.expanded, "KbmTabBuilder advanced_section must exist and be collapsed by default"):
		return
	if not _check(kbm.slider_yaw_strong != null and kbm.spin_mouse_dpi != null and kbm.chk_kbm_inv_pitch != null and kbm.kbm_bind_buttons.size() == 8, "KbmTabBuilder must build all advanced controls and 8 key bind buttons"):
		return

	# 5. InputRouter.get_live_input_snapshot(): inv_roll меняет знак axes_norm.roll
	ss.axis_roll = 2
	ss.kbm_enabled_mode = 2
	ss.inv_roll = true
	router.sync_settings(ss)
	var snap_inv_true: Dictionary = router.get_live_input_snapshot()
	var rol_true: float = float((snap_inv_true.get("axes_norm", {}) as Dictionary).get("roll", 0.0))

	ss.inv_roll = false
	router.sync_settings(ss)
	var snap_inv_false: Dictionary = router.get_live_input_snapshot()
	var rol_false: float = float((snap_inv_false.get("axes_norm", {}) as Dictionary).get("roll", 0.0))

	if not _check(rol_true > 0.4 and rol_false < -0.4, "Toggling ss.inv_roll must flip sign of axes_norm.roll in snapshot (got %.2f / %.2f)" % [rol_true, rol_false]):
		return

	_cleanup()
	print("✓ test_p6_controls_visuals.gd PASSED")
	quit(0)
