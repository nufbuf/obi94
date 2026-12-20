class_name KbmTabBuilder
extends RefCounted

## Построитель вкладки «Клавиатура и мышь» (принцип «Просто сверху — глубоко внутри»).

const CollapsibleSectionScript = preload("res://ui/components/collapsible_section.gd")
const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const CM_PER_INCH: float = 2.54
const MIN_MEASURED_PX: float = 40.0

var opt_kbm_preset: OptionButton = null
var btn_kbm_reset: Button = null

var slider_square_cm: HSlider = null
var lbl_square_cm_val: Label = null
var spin_mouse_dpi: SpinBox = null
var btn_measure_square: Button = null
var lbl_measure_status: Label = null
var slider_mouse_deadzone: HSlider = null
var lbl_mouse_deadzone_val: Label = null
var chk_show_square_hud: CheckBox = null
var slider_kbm_center: HSlider = null
var lbl_kbm_center_val: Label = null

var chk_kbm_inv_pitch: CheckBox = null
var chk_kbm_inv_roll: CheckBox = null
var chk_kbm_inv_yaw: CheckBox = null
var chk_kbm_inv_throttle: CheckBox = null

var slider_yaw_strong: HSlider = null
var lbl_yaw_strong_val: Label = null
var slider_yaw_weak: HSlider = null
var lbl_yaw_weak_val: Label = null
var slider_yaw_ramp: HSlider = null
var lbl_yaw_ramp_val: Label = null
var spin_wheel_steps: SpinBox = null
var slider_thr_smooth: HSlider = null
var lbl_thr_smooth_val: Label = null

var kbm_bind_buttons: Dictionary = {}
var lbl_kbm_bind_prompt: Label = null
var advanced_section: CollapsibleSectionScript = null

var _ss: Node = null
var _binding_mgr: ButtonBindingManager = null
var _panel: Control = null
var _updating: bool = false

var _measuring_square: bool = false
var _measure_start_sec: float = 0.0
var _measure_accum_vec: Vector2 = Vector2.ZERO
var _measure_peak_px: float = 0.0


func is_measuring_square() -> bool:
	return _measuring_square


func start_square_measure() -> void:
	if _binding_mgr != null and _binding_mgr.is_listening():
		_binding_mgr.cancel_listening()
	_measuring_square = true
	_measure_start_sec = Time.get_ticks_msec() / 1000.0
	_measure_accum_vec = Vector2.ZERO
	_measure_peak_px = 0.0
	if btn_measure_square != null:
		btn_measure_square.text = I18nScript.t("Save measurement (click / Enter)")
	if lbl_measure_status != null:
		lbl_measure_status.text = I18nScript.t("Move your hand across the square from edge to edge, then click LMB or press Enter (Esc to cancel).")
		lbl_measure_status.add_theme_color_override("font_color", UI.STATE_WARNING)


func cancel_square_measure() -> void:
	_measuring_square = false
	_measure_accum_vec = Vector2.ZERO
	_measure_peak_px = 0.0
	if btn_measure_square != null:
		btn_measure_square.text = I18nScript.t("Measure square with mouse")
	if lbl_measure_status != null:
		lbl_measure_status.text = I18nScript.t("Measurement cancelled.")
		lbl_measure_status.add_theme_color_override("font_color", UI.TEXT_SECONDARY)


func commit_square_measure() -> bool:
	_measuring_square = false
	if btn_measure_square != null:
		btn_measure_square.text = I18nScript.t("Measure square with mouse")
	var measured_px: float = maxf(_measure_peak_px, _measure_accum_vec.length())
	if measured_px < MIN_MEASURED_PX:
		if lbl_measure_status != null:
			lbl_measure_status.text = I18nScript.t("Movement too short (<40 px), please try again.")
			lbl_measure_status.add_theme_color_override("font_color", UI.STATE_DANGER)
		return false
	var clamped_px: float = clampf(measured_px, MIN_MEASURED_PX, 10000.0)
	var dpi: int = int(_ss.kbm_mouse_dpi) if (_ss != null and "kbm_mouse_dpi" in _ss) else 800
	dpi = maxi(200, dpi)
	var approx_cm: float = clampf((clamped_px / float(dpi)) * CM_PER_INCH, 3.0, 30.0)
	if _ss != null:
		if "kbm_square_calibrated_px" in _ss:
			_ss.kbm_square_calibrated_px = clamped_px
		if "kbm_square_size_cm" in _ss:
			_ss.kbm_square_size_cm = snappedf(approx_cm, 0.5)
		if _ss.has_method("save_settings"):
			_ss.save_settings()
		if _ss.has_signal("kbm_settings_changed"):
			_ss.kbm_settings_changed.emit()
	refresh(_ss)
	if lbl_measure_status != null:
		lbl_measure_status.text = I18nScript.t("Measured: %d px (≈ %.1f cm at %d DPI)") % [int(round(clamped_px)), approx_cm, dpi]
		lbl_measure_status.add_theme_color_override("font_color", UI.STATE_SUCCESS)
	return true


func handle_measure_input(event: InputEvent, viewport: Viewport) -> bool:
	if not _measuring_square:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			cancel_square_measure()
			if viewport != null:
				viewport.set_input_as_handled()
			return true
		if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE:
			commit_square_measure()
			if viewport != null:
				viewport.set_input_as_handled()
			return true
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var rel: Vector2 = mm.screen_relative if mm.screen_relative != Vector2.ZERO else mm.relative
		_measure_accum_vec += rel
		_measure_peak_px = maxf(_measure_peak_px, maxf(absf(_measure_accum_vec.x), absf(_measure_accum_vec.y)))
		var live_px: float = maxf(_measure_peak_px, _measure_accum_vec.length())
		var dpi: int = int(_ss.kbm_mouse_dpi) if (_ss != null and "kbm_mouse_dpi" in _ss) else 800
		var live_cm: float = (live_px / float(maxi(200, dpi))) * CM_PER_INCH
		if lbl_measure_status != null:
			lbl_measure_status.text = I18nScript.t("Current travel: %d px (≈ %.1f cm) — click or Enter to save") % [int(round(live_px)), live_cm]
			lbl_measure_status.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		return true
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var elapsed: float = (Time.get_ticks_msec() / 1000.0) - _measure_start_sec
			if elapsed >= 0.15 or _measure_peak_px >= MIN_MEASURED_PX:
				commit_square_measure()
				if viewport != null:
					viewport.set_input_as_handled()
			return true
	return false


func build(parent: Control, panel: Control, ss_node: Node, binding_mgr: ButtonBindingManager) -> void:
	_panel = panel
	_ss = ss_node
	_binding_mgr = binding_mgr
	kbm_bind_buttons.clear()
	if _binding_mgr != null:
		_binding_mgr.kbm_action_labels.clear()

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 14)
	parent.add_child(root_vb)

	# --- Верхний уровень («Просто сверху»): основные настройки + клавиши ---
	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root_vb.add_child(cols)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", 12)
	cols.add_child(left_vb)

	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", 12)
	cols.add_child(right_vb)

	_build_top_basic_card(left_vb)
	_build_keys_card(right_vb)

	# --- Нижний уровень («Глубоко внутри»): тонкие параметры ---
	advanced_section = CollapsibleSectionScript.new()
	advanced_section.title_text = I18nScript.t("ADVANCED MOUSE, ASDF & INVERSION SETTINGS")
	advanced_section.expanded = false
	root_vb.add_child(advanced_section)

	var adv_vb: VBoxContainer = advanced_section.get_content_container()
	var adv_cols := HBoxContainer.new()
	adv_cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv_cols.add_theme_constant_override("separation", 18)
	adv_vb.add_child(adv_cols)

	var adv_left := VBoxContainer.new()
	adv_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv_left.add_theme_constant_override("separation", 10)
	adv_cols.add_child(adv_left)

	var adv_right := VBoxContainer.new()
	adv_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv_right.add_theme_constant_override("separation", 10)
	adv_cols.add_child(adv_right)

	_build_advanced_mouse_and_invert(adv_left)
	_build_advanced_asdf_and_wheel(adv_right)
	refresh(_ss)


func _create_card(title_text: String, icon_name: String) -> PanelContainer:
	if _panel != null and _panel.has_method("_create_card"):
		return _panel.call("_create_card", title_text, icon_name) as PanelContainer
	var p := PanelContainer.new()
	var vb := VBoxContainer.new()
	p.add_child(vb)
	return p


func _notify_panel_sync() -> void:
	if _panel != null and _panel.has_method("_sync_live_controls_from_settings"):
		_panel.call("_sync_live_controls_from_settings")


func _build_top_basic_card(left_vb: VBoxContainer) -> void:
	var card := _create_card(I18nScript.t("BASIC KEYBOARD & MOUSE SETTINGS"), "keyboard")
	left_vb.add_child(card)
	var vb := card.get_child(0) as VBoxContainer

	var row_p := HBoxContainer.new()
	row_p.add_theme_constant_override("separation", 8)
	vb.add_child(row_p)

	var lbl_p := Label.new()
	lbl_p.text = I18nScript.t("Scheme:")
	lbl_p.custom_minimum_size = Vector2(64, 0)
	lbl_p.add_theme_font_size_override("font_size", 12)
	row_p.add_child(lbl_p)

	opt_kbm_preset = OptionButton.new()
	opt_kbm_preset.add_item(I18nScript.t("Square + ASDF + Scroll Wheel (Recommended)"), 0)
	opt_kbm_preset.add_item(I18nScript.t("Virtual stick with auto-center"), 1)
	opt_kbm_preset.add_item(I18nScript.t("FPS impulse (direct response)"), 2)
	opt_kbm_preset.clip_text = true
	opt_kbm_preset.custom_minimum_size = Vector2(0, 38)
	opt_kbm_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_kbm_preset.item_selected.connect(func(idx: int) -> void:
		if _updating or _ss == null:
			return
		if _ss.has_method("apply_kbm_preset"):
			_ss.apply_kbm_preset(idx, true)
		refresh(_ss)
		_notify_panel_sync()
	)
	row_p.add_child(opt_kbm_preset)

	btn_kbm_reset = Button.new()
	btn_kbm_reset.text = I18nScript.t("Reset")
	btn_kbm_reset.tooltip_text = I18nScript.t("Reset keyboard & mouse settings to defaults")
	btn_kbm_reset.theme_type_variation = &"ButtonSecondary"
	btn_kbm_reset.custom_minimum_size = Vector2(88, 38)
	btn_kbm_reset.pressed.connect(func() -> void:
		if _measuring_square:
			cancel_square_measure()
		if _binding_mgr != null and _binding_mgr.is_listening():
			_binding_mgr.cancel_listening()
		if _ss != null and _ss.has_method("reset_kbm_to_defaults"):
			_ss.reset_kbm_to_defaults(true)
		refresh(_ss)
		if _binding_mgr != null:
			_binding_mgr.refresh_buttons_ui()
		_notify_panel_sync()
		if lbl_kbm_bind_prompt != null:
			lbl_kbm_bind_prompt.text = I18nScript.t("Keyboard/mouse settings and Space / ASDF keys reset to defaults.")
			lbl_kbm_bind_prompt.add_theme_color_override("font_color", UI.STATE_SUCCESS)
	)
	row_p.add_child(btn_kbm_reset)

	var sq_hdr := HBoxContainer.new()
	sq_hdr.add_theme_constant_override("separation", 8)
	vb.add_child(sq_hdr)

	var row_cm := _make_slider_row(vb, I18nScript.t("Square size (cm):"), 3.0, 30.0, 0.5, 10.0, 170.0)
	slider_square_cm = row_cm[0] as HSlider
	lbl_square_cm_val = row_cm[1] as Label
	var sq_row_box := row_cm[2] as HBoxContainer
	var sq_tip := InfoTipButtonScript.new()
	sq_tip.custom_minimum_size = Vector2(30, 30)
	sq_tip.setup(
		I18nScript.t("Sets mouse travel from center to the edge of the virtual square (Pitch and Roll). Fewer cm means sharper response."),
		I18nScript.t("Mouse Square")
	)
	sq_row_box.add_child(sq_tip)

	slider_square_cm.value_changed.connect(func(v: float) -> void:
		lbl_square_cm_val.text = I18nScript.t("%.1f cm") % v
		if _updating or _ss == null:
			return
		_ss.kbm_square_size_cm = v
		if "kbm_square_calibrated_px" in _ss:
			_ss.kbm_square_calibrated_px = 0.0
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_update_measure_status_idle()
	)

	var measure_hb := HBoxContainer.new()
	measure_hb.add_theme_constant_override("separation", 10)
	vb.add_child(measure_hb)

	btn_measure_square = Button.new()
	btn_measure_square.text = I18nScript.t("Measure square with mouse")
	btn_measure_square.theme_type_variation = &"ButtonPrimary"
	btn_measure_square.custom_minimum_size = Vector2(0, 40)
	btn_measure_square.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_measure_square.pressed.connect(func() -> void:
		if _measuring_square:
			commit_square_measure()
		else:
			start_square_measure()
	)
	measure_hb.add_child(btn_measure_square)

	lbl_measure_status = Label.new()
	lbl_measure_status.text = I18nScript.t("Calculated from cm & DPI")
	lbl_measure_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_measure_status.add_theme_font_size_override("font_size", 11)
	lbl_measure_status.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(lbl_measure_status)

	chk_show_square_hud = CheckBox.new()
	chk_show_square_hud.text = I18nScript.t("Show mouse square & dot in HUD")
	chk_show_square_hud.toggled.connect(func(val: bool) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_show_square_hud = val
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)
	vb.add_child(chk_show_square_hud)


func _build_keys_card(right_vb: VBoxContainer) -> void:
	var card_keys := _create_card(I18nScript.t("FLIGHT KEYS (KEYBOARD & MOUSE)"), "key")
	right_vb.add_child(card_keys)
	var vb_k := card_keys.get_child(0) as VBoxContainer

	for action_name in ButtonBindingManager.KBM_ACTION_ORDER:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		vb_k.add_child(row)

		var lbl_act := Label.new()
		lbl_act.text = I18nScript.t(str(ButtonBindingManager.KBM_ACTION_LABELS.get(action_name, action_name)))
		lbl_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_act.add_theme_font_size_override("font_size", 12)
		lbl_act.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		row.add_child(lbl_act)

		var key_pill := PanelContainer.new()
		key_pill.custom_minimum_size = Vector2(96, 30)
		var pill_sb := ChamferStyleBox.new()
		pill_sb.fill_color = UI.BG_MAIN
		pill_sb.border_color = UI.BORDER_DEFAULT
		pill_sb.border_width = 1.5
		pill_sb.cut_size = UI.CUT_XS
		pill_sb.content_margin_left = 8
		pill_sb.content_margin_right = 8
		pill_sb.content_margin_top = 3
		pill_sb.content_margin_bottom = 3
		key_pill.add_theme_stylebox_override("panel", pill_sb)
		row.add_child(key_pill)

		var lbl_key := Label.new()
		lbl_key.text = "..."
		lbl_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_key.add_theme_font_size_override("font_size", 12)
		lbl_key.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		key_pill.add_child(lbl_key)
		if _binding_mgr != null:
			_binding_mgr.kbm_action_labels[action_name] = lbl_key

		var btn_bind := Button.new()
		btn_bind.text = I18nScript.t("Assign")
		btn_bind.theme_type_variation = &"ButtonSecondary"
		btn_bind.custom_minimum_size = Vector2(96, 34)
		btn_bind.add_theme_font_size_override("font_size", 12)
		var act: String = action_name
		btn_bind.pressed.connect(func() -> void:
			if _measuring_square:
				cancel_square_measure()
			if _binding_mgr != null:
				_binding_mgr.start_listening_kbm(act)
		)
		row.add_child(btn_bind)
		kbm_bind_buttons[action_name] = btn_bind

	lbl_kbm_bind_prompt = Label.new()
	lbl_kbm_bind_prompt.text = I18nScript.t("Click \"Assign\" to rebind a key (Esc to cancel).")
	lbl_kbm_bind_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_kbm_bind_prompt.add_theme_font_size_override("font_size", 11)
	lbl_kbm_bind_prompt.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb_k.add_child(lbl_kbm_bind_prompt)
	if _binding_mgr != null:
		_binding_mgr.lbl_kbm_prompt = lbl_kbm_bind_prompt


func _build_advanced_mouse_and_invert(adv_left: VBoxContainer) -> void:
	var sec_title := Label.new()
	sec_title.text = I18nScript.t("Mouse & axis inversion:")
	sec_title.add_theme_font_size_override("font_size", 13)
	sec_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	adv_left.add_child(sec_title)

	var row_dpi := HBoxContainer.new()
	row_dpi.add_theme_constant_override("separation", 10)
	adv_left.add_child(row_dpi)

	var lbl_dpi := Label.new()
	lbl_dpi.text = I18nScript.t("Mouse DPI:")
	lbl_dpi.custom_minimum_size = Vector2(190, 0)
	lbl_dpi.add_theme_font_size_override("font_size", 12)
	row_dpi.add_child(lbl_dpi)

	spin_mouse_dpi = SpinBox.new()
	spin_mouse_dpi.min_value = 200
	spin_mouse_dpi.max_value = 6400
	spin_mouse_dpi.step = 50
	spin_mouse_dpi.value = 800
	spin_mouse_dpi.custom_minimum_size = Vector2(110, 34)
	spin_mouse_dpi.value_changed.connect(func(v: float) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_mouse_dpi = int(v)
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_update_measure_status_idle()
	)
	row_dpi.add_child(spin_mouse_dpi)

	var row_dz := _make_slider_row(adv_left, I18nScript.t("Center deadzone:"), 0.0, 0.15, 0.01, 0.02, 190.0)
	slider_mouse_deadzone = row_dz[0] as HSlider
	lbl_mouse_deadzone_val = row_dz[1] as Label
	slider_mouse_deadzone.value_changed.connect(func(v: float) -> void:
		lbl_mouse_deadzone_val.text = "%d%%" % int(round(v * 100.0))
		if _updating or _ss == null:
			return
		_ss.kbm_mouse_deadzone = v
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_notify_panel_sync()
	)

	var row_ctr := _make_slider_row(adv_left, I18nScript.t("Auto-center (for preset 2):"), 0.0, 10.0, 0.25, 2.5, 190.0)
	slider_kbm_center = row_ctr[0] as HSlider
	lbl_kbm_center_val = row_ctr[1] as Label
	slider_kbm_center.value_changed.connect(func(v: float) -> void:
		lbl_kbm_center_val.text = "%.2f" % v
		if _updating or _ss == null:
			return
		_ss.kbm_auto_center = v
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)

	var inv_grid := GridContainer.new()
	inv_grid.columns = 2
	inv_grid.add_theme_constant_override("h_separation", 14)
	inv_grid.add_theme_constant_override("v_separation", 4)
	adv_left.add_child(inv_grid)

	chk_kbm_inv_pitch = CheckBox.new()
	chk_kbm_inv_pitch.text = I18nScript.t("Invert Pitch")
	chk_kbm_inv_pitch.toggled.connect(func(val: bool) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_invert_pitch = val
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_notify_panel_sync()
	)
	inv_grid.add_child(chk_kbm_inv_pitch)

	chk_kbm_inv_roll = CheckBox.new()
	chk_kbm_inv_roll.text = I18nScript.t("Invert Roll")
	chk_kbm_inv_roll.toggled.connect(func(val: bool) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_invert_roll = val
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_notify_panel_sync()
	)
	inv_grid.add_child(chk_kbm_inv_roll)

	chk_kbm_inv_yaw = CheckBox.new()
	chk_kbm_inv_yaw.text = I18nScript.t("Invert Yaw")
	chk_kbm_inv_yaw.toggled.connect(func(val: bool) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_invert_yaw = val
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_notify_panel_sync()
	)
	inv_grid.add_child(chk_kbm_inv_yaw)

	chk_kbm_inv_throttle = CheckBox.new()
	chk_kbm_inv_throttle.text = I18nScript.t("Invert Throttle")
	chk_kbm_inv_throttle.toggled.connect(func(val: bool) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_invert_throttle = val
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
		_notify_panel_sync()
	)
	inv_grid.add_child(chk_kbm_inv_throttle)


func _build_advanced_asdf_and_wheel(adv_right: VBoxContainer) -> void:
	var sec_title := Label.new()
	sec_title.text = I18nScript.t("ASDF Yaw & throttle wheel:")
	sec_title.add_theme_font_size_override("font_size", 13)
	sec_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	adv_right.add_child(sec_title)

	var row_ys := _make_slider_row(adv_right, I18nScript.t("Strong Yaw (S / D):"), 0.2, 1.0, 0.05, 1.0, 200.0)
	slider_yaw_strong = row_ys[0] as HSlider
	lbl_yaw_strong_val = row_ys[1] as Label
	slider_yaw_strong.value_changed.connect(func(v: float) -> void:
		lbl_yaw_strong_val.text = "%d%%" % int(round(v * 100.0))
		if _updating or _ss == null:
			return
		_ss.kbm_yaw_strong = v
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)

	var row_yw := _make_slider_row(adv_right, I18nScript.t("Weak Yaw (A / F):"), 0.05, 0.9, 0.05, 0.35, 200.0)
	slider_yaw_weak = row_yw[0] as HSlider
	lbl_yaw_weak_val = row_yw[1] as Label
	slider_yaw_weak.value_changed.connect(func(v: float) -> void:
		lbl_yaw_weak_val.text = "%d%%" % int(round(v * 100.0))
		if _updating or _ss == null:
			return
		_ss.kbm_yaw_weak = v
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)

	var row_yr := _make_slider_row(adv_right, I18nScript.t("Yaw response / return:"), 5.0, 50.0, 1.0, 20.0, 200.0)
	slider_yaw_ramp = row_yr[0] as HSlider
	lbl_yaw_ramp_val = row_yr[1] as Label
	slider_yaw_ramp.value_changed.connect(func(v: float) -> void:
		lbl_yaw_ramp_val.text = "%d" % int(round(v))
		if _updating or _ss == null:
			return
		_ss.kbm_yaw_ramp_speed = v
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)

	var row_wh := HBoxContainer.new()
	row_wh.add_theme_constant_override("separation", 10)
	adv_right.add_child(row_wh)
	var lbl_wh := Label.new()
	lbl_wh.text = I18nScript.t("Scroll wheel steps (0–100%):")
	lbl_wh.custom_minimum_size = Vector2(200, 0)
	lbl_wh.add_theme_font_size_override("font_size", 12)
	row_wh.add_child(lbl_wh)

	spin_wheel_steps = SpinBox.new()
	spin_wheel_steps.min_value = 4
	spin_wheel_steps.max_value = 40
	spin_wheel_steps.step = 1
	spin_wheel_steps.value = 10
	spin_wheel_steps.custom_minimum_size = Vector2(110, 34)
	spin_wheel_steps.value_changed.connect(func(v: float) -> void:
		if _updating or _ss == null:
			return
		_ss.kbm_wheel_steps_full = int(v)
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)
	row_wh.add_child(spin_wheel_steps)

	var row_sm := _make_slider_row(adv_right, I18nScript.t("Throttle smoothing (ms):"), 0.0, 150.0, 5.0, 35.0, 200.0)
	slider_thr_smooth = row_sm[0] as HSlider
	lbl_thr_smooth_val = row_sm[1] as Label
	slider_thr_smooth.value_changed.connect(func(v: float) -> void:
		lbl_thr_smooth_val.text = I18nScript.t("%d ms") % int(round(v))
		if _updating or _ss == null:
			return
		_ss.kbm_throttle_smooth_ms = v
		_ss.save_settings()
		_ss.kbm_settings_changed.emit()
	)


func _make_slider_row(
	parent_vb: VBoxContainer,
	label_text: String,
	p_min: float,
	p_max: float,
	p_step: float,
	p_val: float,
	label_w: float = 200.0
) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent_vb.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(label_w, 0)
	lbl.add_theme_font_size_override("font_size", 12)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = p_min
	slider.max_value = p_max
	slider.step = p_step
	slider.value = p_val
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(58, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	row.add_child(val_lbl)

	return [slider, val_lbl, row]


func _update_measure_status_idle() -> void:
	if _measuring_square or lbl_measure_status == null or _ss == null:
		return
	var cal_px: float = float(_ss.kbm_square_calibrated_px) if "kbm_square_calibrated_px" in _ss else 0.0
	var dpi: int = int(_ss.kbm_mouse_dpi) if "kbm_mouse_dpi" in _ss else 800
	var cm: float = float(_ss.kbm_square_size_cm) if "kbm_square_size_cm" in _ss else 10.0
	if cal_px >= MIN_MEASURED_PX:
		lbl_measure_status.text = I18nScript.t("Measured: %d px (≈ %.1f cm)") % [int(round(cal_px)), cm]
		lbl_measure_status.add_theme_color_override("font_color", UI.STATE_SUCCESS)
	else:
		var est_px: int = int(round((cm / CM_PER_INCH) * float(maxi(200, dpi))))
		lbl_measure_status.text = I18nScript.t("Estimated by formula: ≈ %d px (%d DPI, %.1f cm)") % [est_px, dpi, cm]
		lbl_measure_status.add_theme_color_override("font_color", UI.TEXT_SECONDARY)


func refresh(ss_node: Node) -> void:
	_ss = ss_node
	if _ss == null:
		return
	_updating = true

	if opt_kbm_preset != null and "kbm_preset" in _ss:
		opt_kbm_preset.select(clampi(int(_ss.kbm_preset), 0, opt_kbm_preset.item_count - 1))
	if slider_square_cm != null and "kbm_square_size_cm" in _ss:
		slider_square_cm.value = float(_ss.kbm_square_size_cm)
		if lbl_square_cm_val != null:
			lbl_square_cm_val.text = I18nScript.t("%.1f cm") % float(_ss.kbm_square_size_cm)
	if spin_mouse_dpi != null and "kbm_mouse_dpi" in _ss:
		spin_mouse_dpi.value = float(_ss.kbm_mouse_dpi)
	if slider_mouse_deadzone != null and "kbm_mouse_deadzone" in _ss:
		slider_mouse_deadzone.value = float(_ss.kbm_mouse_deadzone)
		if lbl_mouse_deadzone_val != null:
			lbl_mouse_deadzone_val.text = "%d%%" % int(round(float(_ss.kbm_mouse_deadzone) * 100.0))
	if slider_kbm_center != null and "kbm_auto_center" in _ss:
		slider_kbm_center.value = float(_ss.kbm_auto_center)
		if lbl_kbm_center_val != null:
			lbl_kbm_center_val.text = "%.2f" % float(_ss.kbm_auto_center)
	if chk_show_square_hud != null and "kbm_show_square_hud" in _ss:
		chk_show_square_hud.set_pressed_no_signal(bool(_ss.kbm_show_square_hud))

	if chk_kbm_inv_pitch != null and "kbm_invert_pitch" in _ss:
		chk_kbm_inv_pitch.set_pressed_no_signal(bool(_ss.kbm_invert_pitch))
	if chk_kbm_inv_roll != null and "kbm_invert_roll" in _ss:
		chk_kbm_inv_roll.set_pressed_no_signal(bool(_ss.kbm_invert_roll))
	if chk_kbm_inv_yaw != null and "kbm_invert_yaw" in _ss:
		chk_kbm_inv_yaw.set_pressed_no_signal(bool(_ss.kbm_invert_yaw))
	if chk_kbm_inv_throttle != null and "kbm_invert_throttle" in _ss:
		chk_kbm_inv_throttle.set_pressed_no_signal(bool(_ss.kbm_invert_throttle))

	if slider_yaw_strong != null and "kbm_yaw_strong" in _ss:
		slider_yaw_strong.value = float(_ss.kbm_yaw_strong)
		if lbl_yaw_strong_val != null:
			lbl_yaw_strong_val.text = "%d%%" % int(round(float(_ss.kbm_yaw_strong) * 100.0))
	if slider_yaw_weak != null and "kbm_yaw_weak" in _ss:
		slider_yaw_weak.value = float(_ss.kbm_yaw_weak)
		if lbl_yaw_weak_val != null:
			lbl_yaw_weak_val.text = "%d%%" % int(round(float(_ss.kbm_yaw_weak) * 100.0))
	if slider_yaw_ramp != null and "kbm_yaw_ramp_speed" in _ss:
		slider_yaw_ramp.value = float(_ss.kbm_yaw_ramp_speed)
		if lbl_yaw_ramp_val != null:
			lbl_yaw_ramp_val.text = "%d" % int(round(float(_ss.kbm_yaw_ramp_speed)))
	if spin_wheel_steps != null and "kbm_wheel_steps_full" in _ss:
		spin_wheel_steps.value = float(_ss.kbm_wheel_steps_full)
	if slider_thr_smooth != null and "kbm_throttle_smooth_ms" in _ss:
		slider_thr_smooth.value = float(_ss.kbm_throttle_smooth_ms)
		if lbl_thr_smooth_val != null:
			lbl_thr_smooth_val.text = I18nScript.t("%d ms") % int(round(float(_ss.kbm_throttle_smooth_ms)))

	_update_measure_status_idle()
	_updating = false
	if _binding_mgr != null:
		_binding_mgr.refresh_buttons_ui()
