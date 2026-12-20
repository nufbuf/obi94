extends RefCounted

const AxisNormalizerScript = preload("res://scripts/input/axis_normalizer.gd")
const CalibrationWizardScript = preload("res://ui/calibration_wizard.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var d

enum WizardState { IDLE, READY, STEP_THR, STEP_YAW, STEP_PIT, STEP_ROL, STEP_RANGE, DONE }
var _wiz_state: WizardState = WizardState.IDLE
var _wiz_idle_values: Dictionary = {} # axis_idx -> base_value at neutral
var _wiz_thr_axis: int = -1; var _wiz_thr_inv: bool = false; var _wiz_thr_half: bool = false
var _wiz_yaw_axis: int = -1; var _wiz_yaw_inv: bool = false
var _wiz_pit_axis: int = -1; var _wiz_pit_inv: bool = false
var _wiz_rol_axis: int = -1; var _wiz_rol_inv: bool = false
var _wiz_hold_time: float = 0.0
var _wiz_range_track: Dictionary = {}
var _wiz_ranges: Dictionary = {}
var _wiz_range_captured: bool = false
var _wiz_stick_mode_override: int = 0
const WIZARD_DETECT_THRESHOLD: float = 0.45
const WIZARD_HOLD_REQUIRED: float = 0.35
const RANGE_CENTER_SAMPLES: int = 15
var _syncing_ui: bool = false

var opt_thr
var chk_thr
var opt_yaw
var chk_yaw
var opt_pit
var chk_pit
var opt_rol
var chk_rol

var preview_drone
var btn_resume: Button
var btn_settings: Button
var btn_reset: Button
var btn_back
var btn_reset_calib
var btn_open_wizard

var lbl_wizard_step
var lbl_wizard_desc
var stick_visualizer
var lbl_wizard_status
var btn_wizard_cancel
var btn_wizard_skip
var btn_wizard_action

var opt_presets
var btn_reset_rates
var chk_link_rp
var rate_curve_preview
var spin_roll_rc_rate
var spin_roll_rate
var spin_roll_expo
var spin_roll_max
var spin_pitch_rc_rate
var spin_pitch_rate
var spin_pitch_expo
var spin_pitch_max
var spin_yaw_rc_rate
var spin_yaw_rate
var spin_yaw_expo
var spin_yaw_max

func _init(p_drone) -> void:
	d = p_drone
	opt_thr = d.get_node_or_null("%OptThr")
	chk_thr = d.get_node_or_null("%ChkThr")
	opt_yaw = d.get_node_or_null("%OptYaw")
	chk_yaw = d.get_node_or_null("%ChkYaw")
	opt_pit = d.get_node_or_null("%OptPit")
	chk_pit = d.get_node_or_null("%ChkPit")
	opt_rol = d.get_node_or_null("%OptRol")
	chk_rol = d.get_node_or_null("%ChkRol")
	preview_drone = d.get_node_or_null("%PreviewDrone")
	btn_resume = d.get_node_or_null("HUD/PauseMenu/CenterContainer/VBoxContainer/BtnResume")
	btn_settings = d.get_node_or_null("HUD/PauseMenu/CenterContainer/VBoxContainer/BtnSettings")
	btn_reset = d.get_node_or_null("HUD/PauseMenu/CenterContainer/VBoxContainer/BtnReset")
	btn_back = d.get_node_or_null("%BtnBack")
	btn_reset_calib = d.get_node_or_null("%BtnResetCalib")
	btn_open_wizard = d.get_node_or_null("%BtnOpenWizard")
	lbl_wizard_step = d.get_node_or_null("%LblWizardStep")
	lbl_wizard_desc = d.get_node_or_null("%LblWizardDesc")
	stick_visualizer = d.get_node_or_null("%StickVisualizer")
	lbl_wizard_status = d.get_node_or_null("%LblWizardStatus")
	btn_wizard_cancel = d.get_node_or_null("%BtnWizardCancel")
	btn_wizard_skip = d.get_node_or_null("%BtnWizardSkip")
	btn_wizard_action = d.get_node_or_null("%BtnWizardAction")
	opt_presets = d.get_node_or_null("%OptPresets")
	btn_reset_rates = d.get_node_or_null("%BtnResetRates")
	chk_link_rp = d.get_node_or_null("%ChkLinkRP")
	rate_curve_preview = d.get_node_or_null("%RateCurvePreview")
	spin_roll_rc_rate = d.get_node_or_null("%SpinRollRCRate")
	spin_roll_rate = d.get_node_or_null("%SpinRollRate")
	spin_roll_expo = d.get_node_or_null("%SpinRollExpo")
	spin_roll_max = d.get_node_or_null("%SpinRollMax")
	spin_pitch_rc_rate = d.get_node_or_null("%SpinPitchRCRate")
	spin_pitch_rate = d.get_node_or_null("%SpinPitchRate")
	spin_pitch_expo = d.get_node_or_null("%SpinPitchExpo")
	spin_pitch_max = d.get_node_or_null("%SpinPitchMax")
	spin_yaw_rc_rate = d.get_node_or_null("%SpinYawRCRate")
	spin_yaw_rate = d.get_node_or_null("%SpinYawRate")
	spin_yaw_expo = d.get_node_or_null("%SpinYawExpo")
	spin_yaw_max = d.get_node_or_null("%SpinYawMax")

func _on_calibration_changed() -> void:
	d.sync_from_settings_service()

func sync_calibration_ui() -> void:
	if opt_thr and opt_thr.item_count > 0: opt_thr.select(d.axis_throttle)
	if opt_yaw and opt_yaw.item_count > 0: opt_yaw.select(d.axis_yaw)
	if opt_pit and opt_pit.item_count > 0: opt_pit.select(d.axis_pitch)
	if opt_rol and opt_rol.item_count > 0: opt_rol.select(d.axis_roll)

	if chk_thr: chk_thr.button_pressed = d.inv_throttle
	if chk_yaw: chk_yaw.button_pressed = d.inv_yaw
	if chk_pit: chk_pit.button_pressed = d.inv_pitch
	if chk_rol: chk_rol.button_pressed = d.inv_roll

func setup_calibration_ui() -> void:
	var opts = [opt_thr, opt_yaw, opt_pit, opt_rol]
	for opt in opts:
		if opt:
			opt.clear()
			for i in range(6):
				opt.add_item(I18nScript.t("Axis %d") % i, i)

	sync_calibration_ui()

	# Сигналы кнопок
	if btn_resume: btn_resume.pressed.connect(d._on_resume_pressed)
	if btn_settings: btn_settings.pressed.connect(d._on_settings_pressed)
	if btn_reset:
		btn_reset.text = I18nScript.t("Reset drone (energy loss)")
		UIIcons.set_button_icon(btn_reset, "refresh", 16)
		btn_reset.pressed.connect(d.emergency_reset_drone)
	if btn_back: btn_back.pressed.connect(d._on_back_pressed)

	var pause_vbox = d.get_node_or_null("HUD/PauseMenu/CenterContainer/VBoxContainer")
	if pause_vbox and not pause_vbox.has_node("BtnQuitToMenu"):
		d.btn_quit_to_menu = Button.new()
		d.btn_quit_to_menu.name = "BtnQuitToMenu"
		d.btn_quit_to_menu.text = I18nScript.t("Main Menu")
		UIIcons.set_button_icon(d.btn_quit_to_menu, "door", 16)
		d.btn_quit_to_menu.custom_minimum_size = Vector2(240, 42)
		d.btn_quit_to_menu.pressed.connect(d.quit_to_main_menu)
		pause_vbox.add_child(d.btn_quit_to_menu)

	if btn_reset_calib:
		btn_reset_calib.pressed.connect(func():
			if d.settings_service:
				d.settings_service.reset_to_default_calibration()
		)

	if opt_thr: opt_thr.item_selected.connect(func(idx): d.axis_throttle = idx; if d.settings_service: d.settings_service.axis_throttle = idx)
	if opt_yaw: opt_yaw.item_selected.connect(func(idx): d.axis_yaw = idx; if d.settings_service: d.settings_service.axis_yaw = idx)
	if opt_pit: opt_pit.item_selected.connect(func(idx): d.axis_pitch = idx; if d.settings_service: d.settings_service.axis_pitch = idx)
	if opt_rol: opt_rol.item_selected.connect(func(idx): d.axis_roll = idx; if d.settings_service: d.settings_service.axis_roll = idx)

	if chk_thr: chk_thr.toggled.connect(func(t): d.inv_throttle = t; if d.settings_service: d.settings_service.inv_throttle = t)
	if chk_yaw: chk_yaw.toggled.connect(func(t): d.inv_yaw = t; if d.settings_service: d.settings_service.inv_yaw = t)
	if chk_pit: chk_pit.toggled.connect(func(t): d.inv_pitch = t; if d.settings_service: d.settings_service.inv_pitch = t)
	if chk_rol: chk_rol.toggled.connect(func(t): d.inv_roll = t; if d.settings_service: d.settings_service.inv_roll = t)

func setup_rates_ui() -> void:
	if not spin_roll_rc_rate:
		return

	# Пресеты
	opt_presets.clear()
	var idx = 0
	if d.settings_service and d.settings_service.presets.size() > 0:
		for p_name in d.settings_service.presets.keys():
			opt_presets.add_item(p_name, idx)
			idx += 1
	else:
		opt_presets.add_item("Betaflight (Default)", 0)
		opt_presets.add_item("Liftoff Freestyle", 1)
		opt_presets.add_item("Race (Fast)", 2)
		opt_presets.add_item("Smooth / Cinematic", 3)
		idx = 4
	opt_presets.add_item(I18nScript.t("Custom"), idx)
	opt_presets.item_selected.connect(_on_preset_selected)

	if btn_reset_rates:
		btn_reset_rates.pressed.connect(func():
			if d.settings_service:
				d.settings_service.reset_to_default_rates()
		)

	if chk_link_rp:
		chk_link_rp.toggled.connect(_on_link_rp_toggled)

	# Подключаем SpinBox-ы для всех осей
	_connect_spinbox_axis(spin_roll_rc_rate,   func(v): _set_rc_rate(v, "roll"))
	_connect_spinbox_axis(spin_roll_rate,       func(v): _set_super_rate(v, "roll"))
	_connect_spinbox_axis(spin_roll_expo,       func(v): _set_expo(v, "roll"))
	_connect_spinbox_axis(spin_roll_max,        func(v): _set_max(v, "roll"))

	_connect_spinbox_axis(spin_pitch_rc_rate,  func(v): _set_rc_rate(v, "pitch"))
	_connect_spinbox_axis(spin_pitch_rate,      func(v): _set_super_rate(v, "pitch"))
	_connect_spinbox_axis(spin_pitch_expo,      func(v): _set_expo(v, "pitch"))
	_connect_spinbox_axis(spin_pitch_max,       func(v): _set_max(v, "pitch"))

	_connect_spinbox_axis(spin_yaw_rc_rate,    func(v): _set_rc_rate(v, "yaw"))
	_connect_spinbox_axis(spin_yaw_rate,        func(v): _set_super_rate(v, "yaw"))
	_connect_spinbox_axis(spin_yaw_expo,        func(v): _set_expo(v, "yaw"))
	_connect_spinbox_axis(spin_yaw_max,         func(v): _set_max(v, "yaw"))

	sync_rates_ui()

func _connect_spinbox_axis(sp: SpinBox, fn: Callable) -> void:
	if sp:
		sp.value_changed.connect(func(v: float):
			if _syncing_ui: return
			fn.call(v)
			mark_rates_custom()
		)

func _axis_cfg(axis: String) -> Object:
	if not d.current_rate_profile: return null
	match axis:
		"roll":  return d.current_rate_profile.roll
		"pitch": return d.current_rate_profile.pitch
		"yaw":   return d.current_rate_profile.yaw
	return null

func _update_max_velocity_ui(axis: String) -> void:
	var cfg = _axis_cfg(axis)
	if not cfg:
		return
	var prev_sync = _syncing_ui
	_syncing_ui = true
	match axis:
		"roll":
			if spin_roll_max: spin_roll_max.value = round(cfg.get_max_rate())
		"pitch":
			if spin_pitch_max: spin_pitch_max.value = round(cfg.get_max_rate())
		"yaw":
			if spin_yaw_max: spin_yaw_max.value = round(cfg.get_max_rate())
	_syncing_ui = prev_sync

func _set_rc_rate(v: float, axis: String) -> void:
	var cfg = _axis_cfg(axis)
	if cfg:
		cfg.rc_rate = v
		_update_max_velocity_ui(axis)
	if axis == "roll" and d.settings_service and d.settings_service.link_roll_pitch:
		_syncing_ui = true
		spin_pitch_rc_rate.value = v
		if d.current_rate_profile:
			d.current_rate_profile.pitch.rc_rate = v
			_update_max_velocity_ui("pitch")
		_syncing_ui = false

func _set_super_rate(v: float, axis: String) -> void:
	var cfg = _axis_cfg(axis)
	if cfg:
		cfg.super_rate = v
		_update_max_velocity_ui(axis)
	if axis == "roll" and d.settings_service and d.settings_service.link_roll_pitch:
		_syncing_ui = true
		spin_pitch_rate.value = v
		if d.current_rate_profile:
			d.current_rate_profile.pitch.super_rate = v
			_update_max_velocity_ui("pitch")
		_syncing_ui = false

func _set_expo(v: float, axis: String) -> void:
	var cfg = _axis_cfg(axis)
	if cfg:
		cfg.expo = v
	if axis == "roll" and d.settings_service and d.settings_service.link_roll_pitch:
		_syncing_ui = true
		spin_pitch_expo.value = v
		if d.current_rate_profile:
			d.current_rate_profile.pitch.expo = v
		_syncing_ui = false

func _set_max(v: float, axis: String) -> void:
	var cfg = _axis_cfg(axis)
	if cfg:
		cfg.set_max_rate(v)
		_syncing_ui = true
		match axis:
			"roll": spin_roll_rate.value = cfg.super_rate
			"pitch": spin_pitch_rate.value = cfg.super_rate
			"yaw": spin_yaw_rate.value = cfg.super_rate
		_syncing_ui = false
	if axis == "roll" and d.settings_service and d.settings_service.link_roll_pitch:
		_syncing_ui = true
		spin_pitch_max.value = v
		if d.current_rate_profile:
			d.current_rate_profile.pitch.set_max_rate(v)
			spin_pitch_rate.value = d.current_rate_profile.pitch.super_rate
		_syncing_ui = false

func mark_rates_custom() -> void:
	if d.current_rate_profile:
		d.current_rate_profile.profile_name = "Custom"
	if opt_presets:
		opt_presets.select(opt_presets.item_count - 1)
	_update_rate_curve()

func _update_rate_curve() -> void:
	if rate_curve_preview and d.current_rate_profile:
		var db = d.current_rate_profile.stick_deadband if d.current_rate_profile else 0.08
		rate_curve_preview.set_configs(d.current_rate_profile.roll, d.current_rate_profile.pitch, d.current_rate_profile.yaw, db, d.current_rate_profile.rate_type)

func _on_preset_selected(idx: int) -> void:
	if _syncing_ui:
		return
	var text = opt_presets.get_item_text(idx)
	if text != I18nScript.t("Custom") and text != "Custom" and text != "Кастом" and d.settings_service:
		var gl = d.get_node_or_null("/root/GameLog") if d and d.is_inside_tree() else null
		if gl and gl.is_active(&"INPUT", 1):
			gl.info(&"INPUT", "rate_preset_selected", {"preset": text})
		d.settings_service.apply_preset(text)

func _on_link_rp_toggled(toggled: bool) -> void:
	if _syncing_ui:
		return
	if d.settings_service:
		d.settings_service.set_link_roll_pitch(toggled)

func _on_profile_changed(profile: RateProfile) -> void:
	d.current_rate_profile = profile
	sync_rates_ui()

func sync_rates_ui() -> void:
	if not spin_roll_rc_rate or not d.current_rate_profile:
		return
	_syncing_ui = true

	var p = d.current_rate_profile
	spin_roll_rc_rate.value  = p.roll.rc_rate
	spin_roll_rate.value     = p.roll.super_rate
	spin_roll_expo.value     = p.roll.expo
	spin_roll_max.value      = round(p.roll.get_max_rate())

	spin_pitch_rc_rate.value = p.pitch.rc_rate
	spin_pitch_rate.value    = p.pitch.super_rate
	spin_pitch_expo.value    = p.pitch.expo
	spin_pitch_max.value     = round(p.pitch.get_max_rate())

	spin_yaw_rc_rate.value   = p.yaw.rc_rate
	spin_yaw_rate.value      = p.yaw.super_rate
	spin_yaw_expo.value      = p.yaw.expo
	spin_yaw_max.value       = round(p.yaw.get_max_rate())

	var is_linked = d.settings_service.link_roll_pitch if d.settings_service else true
	if chk_link_rp: chk_link_rp.button_pressed = is_linked
	if spin_pitch_rc_rate: spin_pitch_rc_rate.editable = !is_linked
	if spin_pitch_rate:    spin_pitch_rate.editable = !is_linked
	if spin_pitch_expo:    spin_pitch_expo.editable = !is_linked
	if spin_pitch_max:     spin_pitch_max.editable = !is_linked

	if opt_presets:
		var found = false
		for i in range(opt_presets.item_count):
			if opt_presets.get_item_text(i) == p.profile_name:
				opt_presets.select(i)
				found = true
				break
		if not found:
			opt_presets.select(opt_presets.item_count - 1)

	_syncing_ui = false
	_update_rate_curve()

# ====================================================
# --- WIZARD SETUP & STATE MACHINE ---
# ====================================================
func setup_wizard_ui() -> void:
	if btn_open_wizard:
		btn_open_wizard.pressed.connect(_open_wizard)
	if btn_wizard_cancel:
		btn_wizard_cancel.pressed.connect(_close_wizard)
	if btn_wizard_skip:
		btn_wizard_skip.pressed.connect(_wizard_skip_step)
	if btn_wizard_action:
		btn_wizard_action.pressed.connect(_wizard_action_pressed)

func _get_stick_mode() -> int:
	if _wiz_stick_mode_override >= AxisNormalizerScript.MODE_1 and _wiz_stick_mode_override <= AxisNormalizerScript.MODE_4:
		return _wiz_stick_mode_override
	if d and d.settings_service and "stick_mode" in d.settings_service:
		return AxisNormalizerScript.clamp_mode(int(d.settings_service.stick_mode))
	return AxisNormalizerScript.MODE_2


func _open_wizard() -> void:
	_wiz_state = WizardState.READY
	_wiz_thr_axis = -1; _wiz_yaw_axis = -1
	_wiz_pit_axis = -1; _wiz_rol_axis = -1
	_wiz_thr_inv = false; _wiz_thr_half = false
	_wiz_yaw_inv = false; _wiz_pit_inv = false; _wiz_rol_inv = false
	_wiz_idle_values.clear()
	_wiz_range_track.clear()
	_wiz_ranges.clear()
	_wiz_range_captured = false
	_wiz_hold_time = 0.0

	# Record idle axis values for all axes
	var pads = Input.get_connected_joypads()
	if pads.size() > 0:
		var dev = pads[0]
		for i in range(8):
			_wiz_idle_values[i] = Input.get_joy_axis(dev, i)

	if d.calibration_wizard:
		d.calibration_wizard.visible = true
	if lbl_wizard_step:
		lbl_wizard_step.text = I18nScript.t("Stick neutral captured (Mode %d)") % _get_stick_mode()
	if lbl_wizard_desc:
		lbl_wizard_desc.text = I18nScript.t("Make sure sticks are centered, then click Start")
	if lbl_wizard_status:
		lbl_wizard_status.text = ""
	if stick_visualizer:
		stick_visualizer.set_highlight(0, Vector2.ZERO)
	if btn_wizard_action:
		btn_wizard_action.text = I18nScript.t("Start Calibration")
		btn_wizard_action.disabled = false
	if btn_wizard_skip:
		btn_wizard_skip.disabled = true

func _close_wizard() -> void:
	_wiz_state = WizardState.IDLE
	_wiz_range_track.clear()
	_wiz_range_captured = false
	if d.calibration_wizard:
		d.calibration_wizard.visible = false
	if stick_visualizer:
		stick_visualizer.set_highlight(0, Vector2.ZERO)

func _wizard_action_pressed() -> void:
	if _wiz_state == WizardState.READY:
		_wizard_start_step(WizardState.STEP_THR)
	elif _wiz_state == WizardState.STEP_RANGE:
		_wizard_finish_range_step()
	elif _wiz_state == WizardState.DONE:
		_wizard_apply_and_close()

func _wizard_skip_step() -> void:
	match _wiz_state:
		WizardState.STEP_THR:
			_wizard_start_step(WizardState.STEP_YAW)
		WizardState.STEP_YAW:
			_wizard_start_step(WizardState.STEP_PIT)
		WizardState.STEP_PIT:
			_wizard_start_step(WizardState.STEP_ROL)
		WizardState.STEP_ROL:
			_wizard_start_step(WizardState.STEP_RANGE)
		WizardState.STEP_RANGE:
			_wizard_start_step(WizardState.DONE)

func _wizard_init_range_tracking(router: Node, dev: int) -> void:
	var thr_ax: int = _wiz_thr_axis if _wiz_thr_axis != -1 else int(d.axis_throttle)
	var yaw_ax: int = _wiz_yaw_axis if _wiz_yaw_axis != -1 else int(d.axis_yaw)
	var pit_ax: int = _wiz_pit_axis if _wiz_pit_axis != -1 else int(d.axis_pitch)
	var rol_ax: int = _wiz_rol_axis if _wiz_rol_axis != -1 else int(d.axis_roll)
	var mapping: Dictionary = {"thr": thr_ax, "yaw": yaw_ax, "pit": pit_ax, "rol": rol_ax}
	_wiz_range_track.clear()
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var ax: int = int(mapping[ch])
		var raw: float = router.get_axis(ax) if router else (Input.get_joy_axis(dev, ax) if dev != -1 else 0.0)
		var cur: float = clampf(raw, -1.0, 1.0)
		_wiz_range_track[ch] = {
			"axis": ax,
			"min": cur,
			"max": cur,
			"samples": [cur],
		}

func _wizard_build_ranges() -> Dictionary:
	var out: Dictionary = {}
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var entry: Dictionary = _wiz_range_track.get(ch, {})
		var lo: float = minf(clampf(float(entry.get("min", -1.0)), -1.0, 1.0), clampf(float(entry.get("max", 1.0)), -1.0, 1.0))
		var hi: float = maxf(clampf(float(entry.get("min", -1.0)), -1.0, 1.0), clampf(float(entry.get("max", 1.0)), -1.0, 1.0))
		var center: float = clampf((lo + hi) * 0.5, lo, hi)
		if ch != "thr":
			var samples: Array = entry.get("samples", [])
			center = CalibrationWizardScript._median_clamped(samples, lo, hi)
		out["%s_min" % ch] = lo
		out["%s_center" % ch] = center
		out["%s_max" % ch] = hi
	return out

func _wizard_are_all_ranges_valid() -> bool:
	if _wiz_range_track.size() < 4:
		return false
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var entry: Dictionary = _wiz_range_track.get(ch, {})
		var lo: float = float(entry.get("min", 0.0))
		var hi: float = float(entry.get("max", 0.0))
		if not AxisNormalizerScript.is_axis_range_valid(lo, clampf((lo + hi) * 0.5, lo, hi), hi):
			return false
	return true

func _wizard_finish_range_step() -> void:
	var candidate: Dictionary = _wizard_build_ranges()
	if not AxisNormalizerScript.is_range_dict_valid(candidate):
		if lbl_wizard_status:
			lbl_wizard_status.text = I18nScript.t("Travel range too small on one axis! Move both sticks to full limits.")
		return
	_wiz_ranges = candidate
	_wiz_range_captured = true
	_wizard_start_step(WizardState.DONE)

func _wizard_apply_prompt(step_num: int, channel: String) -> void:
	var prompt: Dictionary = CalibrationWizardScript.get_step_prompt_for_mode(channel, _get_stick_mode())
	if lbl_wizard_step:
		lbl_wizard_step.text = I18nScript.t("Step %d of 5: %s") % [step_num, str(prompt["step_suffix"])]
	if lbl_wizard_desc:
		lbl_wizard_desc.text = str(prompt["desc"])
	if stick_visualizer:
		stick_visualizer.set_highlight(int(prompt["stick_idx"]), prompt["dir"] as Vector2, str(prompt["viz_label"]))

func _wizard_start_step(step: WizardState) -> void:
	_wiz_state = step
	_wiz_hold_time = 0.0
	if btn_wizard_skip:
		btn_wizard_skip.disabled = (step == WizardState.DONE)
	if btn_wizard_action:
		if step == WizardState.DONE:
			btn_wizard_action.text = I18nScript.t("Apply & Save")
			btn_wizard_action.disabled = false
		elif step == WizardState.STEP_RANGE:
			btn_wizard_action.text = I18nScript.t("Finish Range")
			btn_wizard_action.disabled = true
		else:
			btn_wizard_action.text = I18nScript.t("Start Calibration")
			btn_wizard_action.disabled = true

	match step:
		WizardState.STEP_THR:
			_wizard_apply_prompt(1, "throttle")
		WizardState.STEP_YAW:
			_wizard_apply_prompt(2, "yaw")
		WizardState.STEP_PIT:
			_wizard_apply_prompt(3, "pitch")
		WizardState.STEP_ROL:
			_wizard_apply_prompt(4, "roll")
		WizardState.STEP_RANGE:
			var router = d.get_node_or_null("/root/InputRouter") if d else null
			var pads = Input.get_connected_joypads()
			var dev: int = router.device_id if router else (pads[0] if pads.size() > 0 else -1)
			_wizard_init_range_tracking(router, dev)
			if lbl_wizard_step: lbl_wizard_step.text = I18nScript.t("Step 5 of 5: Stick Limits (Range)")
			if lbl_wizard_desc: lbl_wizard_desc.text = I18nScript.t("Move both sticks around all outer corners/edges, then return them to center.")
			if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Measuring limits... Circle both sticks to their full endpoints.")
			if stick_visualizer: stick_visualizer.set_highlight(0, Vector2.ZERO)
		WizardState.DONE:
			if lbl_wizard_step: lbl_wizard_step.text = I18nScript.t("Calibration complete!")
			if lbl_wizard_desc:
				var summary: String = I18nScript.t("Thr: Axis %d (Inv: %s) | Yaw: Axis %d | Pitch: Axis %d | Roll: Axis %d") % [
					_wiz_thr_axis, str(_wiz_thr_inv), _wiz_yaw_axis, _wiz_pit_axis, _wiz_rol_axis]
				if _wiz_range_captured:
					summary += I18nScript.t(" | Range captured")
				lbl_wizard_desc.text = summary
			if stick_visualizer: stick_visualizer.set_highlight(0, Vector2.ZERO)
			if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Click \"Apply & Save\" to confirm")

func _process_wizard(pads: Array) -> void:
	var router = d.get_node_or_null("/root/InputRouter")
	var dev = router.device_id if router else (pads[0] if pads.size() > 0 else -1)
	if dev == -1:
		if lbl_wizard_status:
			lbl_wizard_status.text = I18nScript.t("Joystick/radio not connected!")
		return

	if _wiz_state == WizardState.STEP_RANGE:
		_process_wizard_range(router, dev)
		return

	# Build live left/right stick vectors for visualizer
	var lx = router.get_axis(0) if router else Input.get_joy_axis(dev, 0)
	var ly = router.get_axis(1) if router else Input.get_joy_axis(dev, 1)
	var rx = router.get_axis(2) if router else Input.get_joy_axis(dev, 2)
	var ry = router.get_axis(3) if router else Input.get_joy_axis(dev, 3)
	if stick_visualizer:
		stick_visualizer.set_stick_positions(
			Vector2(lx, -ly),  # left stick: invert Y for display (up is positive)
			Vector2(rx, -ry)
		)

	if _wiz_state in [WizardState.IDLE, WizardState.READY, WizardState.DONE]:
		return

	# Detect which axis is deflected most and beyond threshold
	var best_axis = -1
	var best_delta = 0.0
	for ax in range(8):
		var base = _wiz_idle_values.get(ax, 0.0)
		var cur = router.get_axis(ax) if router else Input.get_joy_axis(dev, ax)
		var delta = cur - base
		if abs(delta) > WIZARD_DETECT_THRESHOLD and abs(delta) > abs(best_delta):
			best_axis = ax
			best_delta = delta

	if best_axis == -1:
		_wiz_hold_time = 0.0
		if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Waiting for signal...")
		return

	# Skip if this axis was already used in a previous step
	var used = [_wiz_thr_axis, _wiz_yaw_axis, _wiz_pit_axis, _wiz_rol_axis]
	if best_axis in used and best_axis != -1:
		if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Axis %d is already assigned! Use another axis.") % best_axis
		_wiz_hold_time = 0.0
		return

	_wiz_hold_time += d.get_process_delta_time()
	var progress_pct = int(clamp(_wiz_hold_time / WIZARD_HOLD_REQUIRED * 100.0, 0.0, 100.0))
	if lbl_wizard_status:
		lbl_wizard_status.text = I18nScript.t("Detected Axis %d (delta: %+.2f) — Hold... %d%%") % [best_axis, best_delta, progress_pct]

	if _wiz_hold_time >= WIZARD_HOLD_REQUIRED:
		var detected_inv = (best_delta > 0.0) if _wiz_state == WizardState.STEP_YAW else (best_delta < 0.0)
		match _wiz_state:
			WizardState.STEP_THR:
				_wiz_thr_axis = best_axis; _wiz_thr_inv = detected_inv
				var base_val: float = float(_wiz_idle_values.get(best_axis, 0.0))
				_wiz_thr_half = (OS.get_name() == "Linux") and absf(base_val) < 0.35 and absf(best_delta) > 0.45
				if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Throttle: Axis %d (Inv: %s)") % [best_axis, str(detected_inv)]
				await d.get_tree().create_timer(0.6).timeout
				_wizard_start_step(WizardState.STEP_YAW)
			WizardState.STEP_YAW:
				_wiz_yaw_axis = best_axis; _wiz_yaw_inv = detected_inv
				if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Yaw: Axis %d (Inv: %s)") % [best_axis, str(detected_inv)]
				await d.get_tree().create_timer(0.6).timeout
				_wizard_start_step(WizardState.STEP_PIT)
			WizardState.STEP_PIT:
				_wiz_pit_axis = best_axis; _wiz_pit_inv = detected_inv
				if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Pitch: Axis %d (Inv: %s)") % [best_axis, str(detected_inv)]
				await d.get_tree().create_timer(0.6).timeout
				_wizard_start_step(WizardState.STEP_ROL)
			WizardState.STEP_ROL:
				_wiz_rol_axis = best_axis; _wiz_rol_inv = detected_inv
				if lbl_wizard_status: lbl_wizard_status.text = I18nScript.t("Roll: Axis %d (Inv: %s)") % [best_axis, str(detected_inv)]
				await d.get_tree().create_timer(0.6).timeout
				_wizard_start_step(WizardState.STEP_RANGE)


func _process_wizard_range(router: Node, dev: int) -> void:
	if _wiz_range_track.is_empty():
		_wizard_init_range_tracking(router, dev)

	var norm_vals: Dictionary = {"thr": -1.0, "yaw": 0.0, "pit": 0.0, "rol": 0.0}
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var entry: Dictionary = _wiz_range_track.get(ch, {})
		var ax: int = int(entry.get("axis", 0))
		var raw: float = router.get_axis(ax) if router else Input.get_joy_axis(dev, ax)
		var cur: float = clampf(raw, -1.0, 1.0)
		var lo: float = minf(float(entry.get("min", cur)), cur)
		var hi: float = maxf(float(entry.get("max", cur)), cur)
		entry["min"] = lo
		entry["max"] = hi
		var samples: Array = entry.get("samples", [])
		samples.append(cur)
		if samples.size() > RANGE_CENTER_SAMPLES:
			samples.pop_front()
		entry["samples"] = samples
		_wiz_range_track[ch] = entry

		if ch == "thr":
			norm_vals[ch] = AxisNormalizerScript.normalize_throttle_axis(cur, lo, (lo + hi) * 0.5, hi, _wiz_thr_inv, _wiz_thr_half)
		else:
			var inv: bool = _wiz_yaw_inv if ch == "yaw" else (_wiz_pit_inv if ch == "pit" else _wiz_rol_inv)
			norm_vals[ch] = AxisNormalizerScript.normalize_centered_axis(cur, lo, CalibrationWizardScript._median_clamped(samples, lo, hi), hi, inv)

	if stick_visualizer:
		var sticks: Dictionary = AxisNormalizerScript.channels_to_sticks(
			_get_stick_mode(),
			float(norm_vals["thr"]),
			float(norm_vals["yaw"]),
			float(norm_vals["pit"]),
			float(norm_vals["rol"])
		)
		stick_visualizer.set_stick_positions(sticks["left"] as Vector2, sticks["right"] as Vector2)

	var all_ok: bool = _wizard_are_all_ranges_valid()
	if btn_wizard_action:
		btn_wizard_action.disabled = not all_ok
	if lbl_wizard_status:
		if all_ok:
			lbl_wizard_status.text = I18nScript.t("All 4 axes captured! Center your sticks and click \"Finish Range\".")
		else:
			lbl_wizard_status.text = I18nScript.t("Move both sticks around to their full limits...")


func _wizard_apply_and_close() -> void:
	if d.settings_service:
		var router = d.get_node_or_null("/root/InputRouter")
		var guid = router.get_device_guid() if router else ""
		if _wiz_range_captured and not _wiz_ranges.is_empty():
			d.settings_service.set_calibration_range_dict(_wiz_ranges, false)
		d.settings_service.throttle_half_range = _wiz_thr_half
		d.settings_service.apply_calibration(
			_wiz_thr_axis if _wiz_thr_axis != -1 else d.axis_throttle,
			_wiz_thr_inv,
			_wiz_yaw_axis if _wiz_yaw_axis != -1 else d.axis_yaw,
			_wiz_yaw_inv,
			_wiz_pit_axis if _wiz_pit_axis != -1 else d.axis_pitch,
			_wiz_pit_inv,
			_wiz_rol_axis if _wiz_rol_axis != -1 else d.axis_roll,
			_wiz_rol_inv,
			guid,
			_wiz_thr_half
		)
		var gl = d.get_node_or_null("/root/GameLog") if d and d.is_inside_tree() else null
		if gl and gl.is_active(&"INPUT", 1):
			gl.info(&"INPUT", "wizard_calibration_applied", {
				"thr": _wiz_thr_axis,
				"yaw": _wiz_yaw_axis,
				"pit": _wiz_pit_axis,
				"rol": _wiz_rol_axis,
				"thr_half": _wiz_thr_half,
				"range_captured": _wiz_range_captured,
				"guid": guid,
			})
	_close_wizard()
