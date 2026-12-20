class_name RateProfilesHelper
extends RefCounted

# ==============================================================================
# RateProfilesHelper: работа с пресетами рейтов и связь осей Roll/Pitch
# ==============================================================================

const I18nScript = preload("res://scripts/core/i18n.gd")

static func populate_presets_dropdown(opt_presets: OptionButton, ss: Node) -> void:
	if not opt_presets:
		return
	opt_presets.clear()
	var builtins = ["Betaflight (Default)", "Freestyle", "Racing", "Cinematic"]
	for b in builtins:
		opt_presets.add_item(b)

	if ss and ss.has_method("load_rate_profiles"):
		var custom_profiles: Array[String] = ss.load_rate_profiles()
		var folder_icon: Texture2D = UIIcons.get_icon("folder")
		for cp in custom_profiles:
			opt_presets.add_icon_item(folder_icon, cp)
			opt_presets.set_item_metadata(opt_presets.item_count - 1, "custom")

	# Выбираем текущий если совпадает
	if ss and ss.rate_profile:
		var cur_name = ss.rate_profile.profile_name
		for i in range(opt_presets.item_count):
			var it_text = opt_presets.get_item_text(i)
			if it_text == cur_name:
				opt_presets.selected = i
				break


static func apply_selected_preset(opt_presets: OptionButton, ss: Node) -> void:
	if not ss or not opt_presets or not ss.rate_profile:
		return
	var idx: int = opt_presets.selected
	var sel_text = opt_presets.get_item_text(idx)
	if opt_presets.get_item_metadata(idx) == "custom":
		ss.apply_saved_rate_profile(sel_text)
	else:
		ss.rate_profile.apply_preset(sel_text)
		ss.save_settings()
		if ss.has_signal("profile_changed"):
			ss.profile_changed.emit(ss.rate_profile)


static func delete_selected_preset(opt_presets: OptionButton, ss: Node) -> void:
	if not ss or not opt_presets:
		return
	var idx: int = opt_presets.selected
	if opt_presets.get_item_metadata(idx) == "custom":
		var p_name = opt_presets.get_item_text(idx)
		ss.delete_rate_profile(p_name)


static func _copy_axis_rates(src: RateAxisConfig, dst: RateAxisConfig) -> void:
	if not src or not dst:
		return
	dst.rc_rate = src.rc_rate
	dst.super_rate = src.super_rate
	dst.expo = src.expo
	dst.actual_center_rate = src.actual_center_rate
	dst.actual_max_rate = src.actual_max_rate
	dst.actual_expo = src.actual_expo


static func on_rate_changed(axis: String, param: String, val: float, ss: Node) -> void:
	if not ss or not ss.rate_profile:
		return

	var prof = ss.rate_profile
	var cfg: RateAxisConfig = null
	match axis:
		"roll": cfg = prof.roll
		"pitch": cfg = prof.pitch
		"yaw": cfg = prof.yaw

	if not cfg:
		return

	var is_actual: bool = (prof.rate_type == RateProfile.RateType.ACTUAL)
	match param:
		"rc":
			if is_actual:
				cfg.actual_center_rate = val
			else:
				cfg.rc_rate = val
		"super":
			if is_actual:
				cfg.actual_max_rate = val
			else:
				cfg.super_rate = val
		"expo":
			if is_actual:
				cfg.actual_expo = val
			else:
				cfg.expo = val

	# Если включена связка Roll и Pitch
	if ss.link_roll_pitch:
		if axis == "roll" and prof.pitch:
			_copy_axis_rates(prof.roll, prof.pitch)
		elif axis == "pitch" and prof.roll:
			_copy_axis_rates(prof.pitch, prof.roll)

	ss.save_settings()
	if ss.has_signal("profile_changed"):
		ss.profile_changed.emit(prof)


static func on_link_rp_toggled(pressed: bool, ss: Node) -> void:
	if not ss:
		return
	ss.link_roll_pitch = pressed
	if pressed and ss.rate_profile and ss.rate_profile.roll and ss.rate_profile.pitch:
		_copy_axis_rates(ss.rate_profile.roll, ss.rate_profile.pitch)
		ss.save_settings()
		if ss.has_signal("profile_changed"):
			ss.profile_changed.emit(ss.rate_profile)


static func build_save_dialog(confirm_callable: Callable) -> Array:
	var save_dialog := PanelContainer.new()
	save_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	save_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_dialog.visible = false
	save_dialog.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.OVERLAY_DIM
	save_dialog.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_dialog.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 210.0)
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = UI.ACCENT_PRIMARY
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_PANEL
	sb.shadow_enabled = true
	sb.corner_brackets = true
	sb.content_margin_left = UI.PANEL_PAD
	sb.content_margin_right = UI.PANEL_PAD
	sb.content_margin_top = UI.PANEL_PAD
	sb.content_margin_bottom = UI.PANEL_PAD
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_16)
	panel.add_child(vb)

	var title := Label.new()
	title.text = I18nScript.t("SAVE RATE PROFILE")
	title.theme_type_variation = &"LabelSection"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(title)

	var desc := Label.new()
	desc.text = I18nScript.t("Enter a name for the new profile:")
	desc.theme_type_variation = &"LabelCaption"
	desc.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(desc)

	var save_name_edit := LineEdit.new()
	save_name_edit.placeholder_text = I18nScript.t("My Profile")
	save_name_edit.custom_minimum_size = Vector2(0.0, UI.INPUT_H)
	save_name_edit.text_submitted.connect(func(_t: String) -> void: confirm_callable.call())
	vb.add_child(save_name_edit)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", UI.SPACE_8)
	vb.add_child(btns)

	var btn_can := Button.new()
	btn_can.text = I18nScript.t("CANCEL")
	btn_can.theme_type_variation = &"ButtonSecondary"
	btn_can.custom_minimum_size = Vector2(120.0, UI.MIN_CLICK_H)
	btn_can.pressed.connect(func() -> void: save_dialog.visible = false)
	btns.add_child(btn_can)

	var btn_ok := Button.new()
	btn_ok.text = I18nScript.t("SAVE")
	btn_ok.theme_type_variation = &"ButtonPrimary"
	btn_ok.custom_minimum_size = Vector2(140.0, UI.MIN_CLICK_H)
	btn_ok.pressed.connect(confirm_callable)
	btns.add_child(btn_ok)

	return [save_dialog, save_name_edit]
