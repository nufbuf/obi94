class_name PixelPainterUi
extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# PixelPainterUi: Acid Volt строитель темы, док-панелей и числовых полей
# для «Цеха покраски».
# ==============================================================================

const _UITokens = preload("res://ui/ui_constants.gd")

static var _cached_studio_theme: Theme = null


static func make_panel_sb(
	accent_border: bool = false,
	brackets: bool = false,
	pad_x: float = 10.0,
	pad_y: float = 8.0,
	cut: float = 8.0,
	bg_alpha: float = 0.96,
	fill: Color = _UITokens.BG_PANEL
) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = Color(fill.r, fill.g, fill.b, bg_alpha)
	sb.border_color = _UITokens.ACCENT_PRIMARY if accent_border else _UITokens.BORDER_DEFAULT
	sb.border_width = 1.5
	sb.cut_size = cut
	sb.corner_brackets = brackets
	sb.bracket_ratio = 0.22
	sb.shadow_enabled = false
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make_btn_sb(
	fill: Color,
	border: Color,
	cut: float = 5.0,
	pad_x: float = 8.0,
	pad_y: float = 4.0,
	border_w: float = 1.5,
	bottom_edge: float = 0.0,
	bottom_col: Color = _UITokens.ACCENT_PRIMARY_EDGE
) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = border_w
	sb.cut_size = cut
	sb.bottom_edge_height = bottom_edge
	sb.bottom_edge_color = bottom_col
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func create_studio_theme(base_theme: Theme) -> Theme:
	if _cached_studio_theme != null:
		return _cached_studio_theme
	var th: Theme = (base_theme.duplicate() as Theme) if base_theme != null else Theme.new()
	th.default_font_size = 13

	th.set_font_size("font_size", "Label", 13)
	th.set_font_size("font_size", "CheckBox", 12)
	th.set_font_size("font_size", "OptionButton", 12)
	th.set_font_size("font_size", "OptionButtonDefault", 12)
	th.set_font_size("font_size", "PopupMenu", 13)
	th.set_font_size("font_size", "LineEdit", 12)
	th.set_font_size("font_size", "LineEditDefault", 12)

	var le_norm := make_btn_sb(_UITokens.BG_MAIN, _UITokens.BORDER_DEFAULT, 4.0, 6.0, 3.0, 1.5)
	var le_focus := make_btn_sb(_UITokens.BG_MAIN, _UITokens.ACCENT_PRIMARY, 4.0, 6.0, 3.0, 1.5)
	var le_ro := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.BORDER_DEFAULT, 4.0, 6.0, 3.0, 1.0)
	for le_type in ["LineEdit", "LineEditDefault"]:
		th.set_stylebox("normal", le_type, le_norm)
		th.set_stylebox("focus", le_type, le_focus)
		th.set_stylebox("read_only", le_type, le_ro)

	var opt_norm := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.BORDER_DEFAULT, 5.0, 8.0, 4.0, 1.5)
	var opt_hov := make_btn_sb(_UITokens.BG_PANEL_ALT.lightened(0.06), _UITokens.BORDER_HOVER, 5.0, 8.0, 4.0, 1.5)
	var opt_prs := make_btn_sb(_UITokens.BG_MAIN, _UITokens.ACCENT_PRIMARY, 5.0, 8.0, 4.0, 1.5)
	for opt_type in ["OptionButton", "OptionButtonDefault"]:
		th.set_stylebox("normal", opt_type, opt_norm)
		th.set_stylebox("hover", opt_type, opt_hov)
		th.set_stylebox("pressed", opt_type, opt_prs)
		th.set_stylebox("focus", opt_type, opt_prs)

	var btn_norm := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.BORDER_DEFAULT, 5.0, 8.0, 4.0, 1.5)
	var btn_hov := make_btn_sb(_UITokens.BG_PANEL_ALT.lightened(0.08), _UITokens.BORDER_HOVER, 5.0, 8.0, 4.0, 1.5)
	var btn_prs := make_btn_sb(_UITokens.BG_MAIN, _UITokens.ACCENT_PRIMARY, 5.0, 8.0, 4.0, 1.5)
	var btn_dis := make_btn_sb(Color(0.10, 0.10, 0.12, 0.7), Color(0.24, 0.25, 0.28, 0.6), 5.0, 8.0, 4.0, 1.0)
	var btn_focus := StyleBoxEmpty.new()
	for b_type in ["Button", "ButtonSecondary"]:
		th.set_font_size("font_size", b_type, 12)
		th.set_stylebox("normal", b_type, btn_norm)
		th.set_stylebox("hover", b_type, btn_hov)
		th.set_stylebox("pressed", b_type, btn_prs)
		th.set_stylebox("disabled", b_type, btn_dis)
		th.set_stylebox("focus", b_type, btn_focus)

	var pri_norm := make_btn_sb(_UITokens.ACCENT_PRIMARY, _UITokens.ACCENT_PRIMARY, 5.0, 10.0, 5.0, 1.5, 2.0, _UITokens.ACCENT_PRIMARY_EDGE)
	var pri_hov := make_btn_sb(_UITokens.ACCENT_PRIMARY_HOVER, _UITokens.ACCENT_PRIMARY_HOVER, 5.0, 10.0, 5.0, 1.5, 2.0, _UITokens.ACCENT_PRIMARY_EDGE)
	var pri_prs := make_btn_sb(_UITokens.ACCENT_PRIMARY_PRESSED, _UITokens.ACCENT_PRIMARY_EDGE, 5.0, 10.0, 5.0, 1.5)
	th.set_font_size("font_size", "ButtonPrimary", 13)
	th.set_stylebox("normal", "ButtonPrimary", pri_norm)
	th.set_stylebox("hover", "ButtonPrimary", pri_hov)
	th.set_stylebox("pressed", "ButtonPrimary", pri_prs)
	th.set_stylebox("disabled", "ButtonPrimary", btn_dis)
	th.set_stylebox("focus", "ButtonPrimary", btn_focus)

	var dng_norm := make_btn_sb(Color("#2D1414"), _UITokens.STATE_DANGER, 5.0, 8.0, 4.0, 1.5, 2.0, _UITokens.STATE_DANGER_EDGE)
	var dng_hov := make_btn_sb(Color("#441818"), _UITokens.STATE_DANGER_HOVER, 5.0, 8.0, 4.0, 1.5, 2.0, _UITokens.STATE_DANGER_EDGE)
	var dng_prs := make_btn_sb(_UITokens.STATE_DANGER_PRESSED, _UITokens.STATE_DANGER_EDGE, 5.0, 8.0, 4.0, 1.5)
	th.set_font_size("font_size", "ButtonDanger", 12)
	th.set_color("font_color", "ButtonDanger", Color("#FFB4B4"))
	th.set_color("font_hover_color", "ButtonDanger", Color.WHITE)
	th.set_color("font_pressed_color", "ButtonDanger", Color.WHITE)
	th.set_color("font_focus_color", "ButtonDanger", Color("#FFB4B4"))
	th.set_color("icon_normal_color", "ButtonDanger", Color("#FFB4B4"))
	th.set_color("icon_hover_color", "ButtonDanger", Color.WHITE)
	th.set_color("icon_pressed_color", "ButtonDanger", Color.WHITE)
	th.set_stylebox("normal", "ButtonDanger", dng_norm)
	th.set_stylebox("hover", "ButtonDanger", dng_hov)
	th.set_stylebox("pressed", "ButtonDanger", dng_prs)
	th.set_stylebox("disabled", "ButtonDanger", btn_dis)
	th.set_stylebox("focus", "ButtonDanger", btn_focus)

	th.set_font_size("font_size", "ButtonGhost", 12)
	var gh_norm := make_btn_sb(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 4.0, 6.0, 4.0, 0.0)
	var gh_hov := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.BORDER_DEFAULT, 4.0, 6.0, 4.0, 1.0)
	th.set_stylebox("normal", "ButtonGhost", gh_norm)
	th.set_stylebox("hover", "ButtonGhost", gh_hov)
	th.set_stylebox("pressed", "ButtonGhost", btn_prs)
	th.set_stylebox("focus", "ButtonGhost", btn_focus)

	th.set_stylebox("panel", "PanelContainer", make_panel_sb(false, false, 8.0, 6.0, 6.0, 0.96))
	_cached_studio_theme = th
	return th


static func style_action_btn(btn: Button, kind: String = "secondary") -> void:
	if btn == null:
		return
	btn.modulate = Color.WHITE
	if kind == "primary":
		btn.theme_type_variation = &"ButtonPrimary"
	elif kind == "danger":
		btn.theme_type_variation = &"ButtonDanger"
	elif kind == "ghost":
		btn.theme_type_variation = &"ButtonGhost"
	else:
		btn.theme_type_variation = &"ButtonSecondary"


static func style_toggle_btn(btn: Button, active: bool, accent: Color = _UITokens.ACCENT_PRIMARY) -> void:
	if btn == null:
		return
	btn.modulate = Color.WHITE
	btn.add_theme_font_size_override("font_size", 12)
	if active:
		var fill := Color(accent.r * 0.19, accent.g * 0.19, accent.b * 0.19, 1.0)
		var fill_h := fill.lightened(0.08)
		var sb := make_btn_sb(fill, accent, 5.0, 7.0, 4.0, 1.8)
		var sb_h := make_btn_sb(fill_h, accent.lightened(0.12), 5.0, 7.0, 4.0, 1.8)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb_h)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", accent)
		btn.add_theme_color_override("font_hover_color", accent.lightened(0.15))
		btn.add_theme_color_override("font_pressed_color", accent)
		btn.add_theme_color_override("icon_normal_color", accent)
		btn.add_theme_color_override("icon_hover_color", accent.lightened(0.15))
		btn.add_theme_color_override("icon_pressed_color", accent)
	else:
		var sb_n := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.BORDER_DEFAULT, 5.0, 7.0, 4.0, 1.2)
		var sb_h2 := make_btn_sb(_UITokens.BG_PANEL_ALT.lightened(0.07), _UITokens.BORDER_HOVER, 5.0, 7.0, 4.0, 1.2)
		btn.add_theme_stylebox_override("normal", sb_n)
		btn.add_theme_stylebox_override("hover", sb_h2)
		btn.add_theme_stylebox_override("pressed", sb_n)
		btn.add_theme_color_override("font_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_normal_color", _UITokens.TEXT_SECONDARY)
		btn.add_theme_color_override("icon_hover_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_pressed_color", _UITokens.TEXT_PRIMARY)


static func style_tab_btn(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.modulate = Color.WHITE
	btn.add_theme_font_size_override("font_size", 12)
	if active:
		var sb := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.ACCENT_PRIMARY, 5.0, 6.0, 6.0, 1.6, 2.0, _UITokens.ACCENT_PRIMARY)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", _UITokens.ACCENT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", _UITokens.ACCENT_PRIMARY)
		btn.add_theme_color_override("icon_normal_color", _UITokens.ACCENT_PRIMARY)
		btn.add_theme_color_override("icon_hover_color", _UITokens.ACCENT_PRIMARY)
		btn.add_theme_color_override("icon_pressed_color", _UITokens.ACCENT_PRIMARY)
	else:
		var sb_n := make_btn_sb(_UITokens.BG_MAIN, _UITokens.BORDER_DEFAULT, 5.0, 6.0, 6.0, 1.0)
		var sb_h := make_btn_sb(_UITokens.BG_PANEL_ALT, _UITokens.BORDER_HOVER, 5.0, 6.0, 6.0, 1.2)
		btn.add_theme_stylebox_override("normal", sb_n)
		btn.add_theme_stylebox_override("hover", sb_h)
		btn.add_theme_stylebox_override("pressed", sb_n)
		btn.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
		btn.add_theme_color_override("font_hover_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_normal_color", _UITokens.TEXT_SECONDARY)
		btn.add_theme_color_override("icon_hover_color", _UITokens.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_pressed_color", _UITokens.TEXT_PRIMARY)


static func make_section_label(text: String, accent: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY if accent else _UITokens.TEXT_SECONDARY)
	return lbl


static func make_card(parent: Control, title: String = "", accent: bool = false) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", make_panel_sb(false, false, 6.0, 8.0, 7.0, 1.0, _UITokens.BG_MAIN))
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(vb)
	if not title.is_empty():
		vb.add_child(make_section_label(title, accent))
	return vb


static func make_collapsible_section(parent: Control, title: String, expanded: bool = false) -> Dictionary:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", make_panel_sb(false, false, 6.0, 8.0, 6.0, 1.0, _UITokens.BG_MAIN))
	parent.add_child(pc)
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 5)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(wrap)

	var btn := Button.new()
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 26.0)
	wrap.add_child(btn)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.visible = expanded
	wrap.add_child(body)

	var state := {"open": expanded}
	var apply_ui := func(is_open: bool) -> void:
		state["open"] = is_open
		body.visible = is_open
		btn.text = ("%s %s" % ["▾" if is_open else "▸", title])
		style_toggle_btn(btn, is_open, _UITokens.ACCENT_PRIMARY)

	apply_ui.call(expanded)
	btn.pressed.connect(func(): apply_ui.call(not bool(state["open"])))
	return {
		"card": pc,
		"header_btn": btn,
		"body": body,
		"set_expanded": apply_ui,
	}


static func configure_simple_color_picker(btn: ColorPickerButton) -> void:
	if btn == null:
		return
	btn.edit_alpha = false
	var cp: ColorPicker = btn.get_picker()
	if cp == null:
		return
	cp.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
	cp.edit_alpha = false
	cp.sliders_visible = false
	cp.hex_visible = false
	cp.presets_visible = false
	cp.color_modes_visible = false
	cp.sampler_visible = false
	cp.can_add_swatches = false


static func build_overlay_panel(parent: Control, cb: Dictionary) -> Dictionary:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.visible = false
	parent.add_child(vb)

	var card_head := make_card(vb, I18nScript.t("PHOTO OVERLAY"), true)
	var head_title := card_head.get_child(0) as Label
	var lbl_info := Label.new()
	lbl_info.text = I18nScript.t("File: -")
	lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_info.add_theme_font_size_override("font_size", 11)
	lbl_info.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	card_head.add_child(lbl_info)

	var hint := Label.new()
	hint.text = I18nScript.t("Drag photo with mouse • Pull frame and rotation ring (Shift: 15°)")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	card_head.add_child(hint)

	var card_text := make_card(vb, I18nScript.t("TEXT SETTINGS"), true)
	var text_card_panel := card_text.get_parent() as Control
	text_card_panel.visible = false

	var text_edit := TextEdit.new()
	text_edit.custom_minimum_size = Vector2(0.0, 62.0)
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_edit.placeholder_text = I18nScript.t("Enter text (Ctrl+Enter or Enter for new line)...")
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	text_edit.scroll_fit_content_height = false
	text_edit.add_theme_font_size_override("font_size", 13)
	if cb.has("on_text_changed"):
		text_edit.text_changed.connect(cb["on_text_changed"])
	card_text.add_child(text_edit)

	var font_grid := GridContainer.new()
	font_grid.columns = 2
	font_grid.add_theme_constant_override("h_separation", 4)
	font_grid.add_theme_constant_override("v_separation", 4)
	card_text.add_child(font_grid)
	var font_btns: Array[Button] = []
	var font_names := ["Oswald", "Italic", "Roboto", "Wide"]
	for fi in range(font_names.size()):
		var fbtn := Button.new()
		fbtn.text = I18nScript.t(font_names[fi])
		fbtn.toggle_mode = true
		fbtn.focus_mode = Control.FOCUS_NONE
		fbtn.custom_minimum_size = Vector2(0.0, 26.0)
		fbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var f_idx := fi
		if cb.has("on_text_font_selected"):
			fbtn.pressed.connect(func(): cb["on_text_font_selected"].call(f_idx))
		font_grid.add_child(fbtn)
		font_btns.append(fbtn)

	var align_hb := HBoxContainer.new()
	align_hb.add_theme_constant_override("separation", 4)
	card_text.add_child(align_hb)
	var align_btns: Array[Button] = []
	var align_defs := [
		{"a": HORIZONTAL_ALIGNMENT_LEFT, "t": I18nScript.t("Left", &"paint_align")},
		{"a": HORIZONTAL_ALIGNMENT_CENTER, "t": I18nScript.t("Center", &"paint_align")},
		{"a": HORIZONTAL_ALIGNMENT_RIGHT, "t": I18nScript.t("Right", &"paint_align")},
	]
	for ad in align_defs:
		var abtn := Button.new()
		abtn.text = str(ad["t"])
		abtn.toggle_mode = true
		abtn.focus_mode = Control.FOCUS_NONE
		abtn.custom_minimum_size = Vector2(0.0, 24.0)
		abtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var a_val: int = int(ad["a"])
		if cb.has("on_text_align_selected"):
			abtn.pressed.connect(func(): cb["on_text_align_selected"].call(a_val))
		align_hb.add_child(abtn)
		align_btns.append(abtn)

	var row_tcol := HBoxContainer.new()
	row_tcol.add_theme_constant_override("separation", 6)
	card_text.add_child(row_tcol)
	var lbl_tcol := Label.new()
	lbl_tcol.text = I18nScript.t("Color:")
	lbl_tcol.custom_minimum_size = Vector2(64.0, 0.0)
	lbl_tcol.add_theme_font_size_override("font_size", 12)
	lbl_tcol.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row_tcol.add_child(lbl_tcol)
	var text_color_btn := ColorPickerButton.new()
	text_color_btn.text = I18nScript.t("Text color")
	text_color_btn.color = Color.WHITE
	text_color_btn.focus_mode = Control.FOCUS_NONE
	text_color_btn.custom_minimum_size = Vector2(0.0, 26.0)
	text_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	configure_simple_color_picker(text_color_btn)
	if cb.has("on_text_color_changed"):
		text_color_btn.color_changed.connect(cb["on_text_color_changed"])
	row_tcol.add_child(text_color_btn)

	var row_tout := _make_slider_row(I18nScript.t("Outline:"), 0.0, 16.0, 1.0, 4.0, 0, false, cb.get("on_text_outline_size", func(_v: float): pass))
	card_text.add_child(row_tout["row"])

	var row_ocol := HBoxContainer.new()
	row_ocol.add_theme_constant_override("separation", 6)
	card_text.add_child(row_ocol)
	var lbl_ocol := Label.new()
	lbl_ocol.text = I18nScript.t("Outl. col.:")
	lbl_ocol.custom_minimum_size = Vector2(64.0, 0.0)
	lbl_ocol.add_theme_font_size_override("font_size", 12)
	lbl_ocol.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row_ocol.add_child(lbl_ocol)
	var outline_color_btn := ColorPickerButton.new()
	outline_color_btn.text = I18nScript.t("Outline")
	outline_color_btn.color = Color(0.04, 0.05, 0.07, 1.0)
	outline_color_btn.focus_mode = Control.FOCUS_NONE
	outline_color_btn.custom_minimum_size = Vector2(0.0, 26.0)
	outline_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	configure_simple_color_picker(outline_color_btn)
	if cb.has("on_text_outline_color_changed"):
		outline_color_btn.color_changed.connect(cb["on_text_outline_color_changed"])
	row_ocol.add_child(outline_color_btn)

	var card_place := make_card(vb, I18nScript.t("PLACEMENT"))
	var row_mode := HBoxContainer.new()
	row_mode.add_theme_constant_override("separation", 4)
	var lbl_mode := Label.new()
	lbl_mode.text = I18nScript.t("Mode:")
	lbl_mode.custom_minimum_size = Vector2(54.0, 0.0)
	lbl_mode.add_theme_font_size_override("font_size", 12)
	lbl_mode.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row_mode.add_child(lbl_mode)

	var btn_mode_proj := Button.new()
	btn_mode_proj.text = I18nScript.t("Projection")
	btn_mode_proj.tooltip_text = I18nScript.t("Direct projection without seams (works for any shape)")
	btn_mode_proj.toggle_mode = true
	btn_mode_proj.focus_mode = Control.FOCUS_NONE
	btn_mode_proj.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mode_proj.pressed.connect(cb["on_mode_proj"])
	row_mode.add_child(btn_mode_proj)

	var btn_mode_wrap := Button.new()
	btn_mode_wrap.text = I18nScript.t("Wrap")
	btn_mode_wrap.tooltip_text = I18nScript.t("Wrap photo around boxes, cylinders, and spheres")
	btn_mode_wrap.toggle_mode = true
	btn_mode_wrap.focus_mode = Control.FOCUS_NONE
	btn_mode_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mode_wrap.pressed.connect(cb["on_mode_wrap"])
	row_mode.add_child(btn_mode_wrap)
	card_place.add_child(row_mode)

	var quick_hb1 := HBoxContainer.new()
	quick_hb1.add_theme_constant_override("separation", 4)

	var btn_fit := Button.new()
	btn_fit.text = I18nScript.t("Fit face")
	UIIcons.set_button_icon(btn_fit, "ruler", 14)
	btn_fit.tooltip_text = I18nScript.t("Fit photo tightly to the current object face")
	btn_fit.focus_mode = Control.FOCUS_NONE
	btn_fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fit.pressed.connect(cb["on_fit"])
	quick_hb1.add_child(btn_fit)

	var btn_rot90 := Button.new()
	btn_rot90.text = "90°"
	UIIcons.set_button_icon(btn_rot90, "refresh", 14)
	btn_rot90.tooltip_text = I18nScript.t("Rotate 90°")
	btn_rot90.focus_mode = Control.FOCUS_NONE
	btn_rot90.pressed.connect(cb["on_rot90"])
	quick_hb1.add_child(btn_rot90)

	var btn_reset := Button.new()
	btn_reset.text = I18nScript.t("Reset")
	UIIcons.set_button_icon(btn_reset, "target", 14)
	btn_reset.tooltip_text = I18nScript.t("Reset offset, rotation, and scale")
	btn_reset.focus_mode = Control.FOCUS_NONE
	btn_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_reset.pressed.connect(cb["on_reset"])
	quick_hb1.add_child(btn_reset)
	card_place.add_child(quick_hb1)

	var quick_hb2 := HBoxContainer.new()
	quick_hb2.add_theme_constant_override("separation", 4)

	var btn_fliph := Button.new()
	btn_fliph.text = I18nScript.t("Flip X")
	UIIcons.set_button_icon(btn_fliph, "flip_h", 14)
	btn_fliph.tooltip_text = I18nScript.t("Flip horizontally")
	btn_fliph.toggle_mode = true
	btn_fliph.focus_mode = Control.FOCUS_NONE
	btn_fliph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fliph.pressed.connect(cb["on_flip_x"])
	quick_hb2.add_child(btn_fliph)

	var btn_flipv := Button.new()
	btn_flipv.text = I18nScript.t("Flip Y")
	UIIcons.set_button_icon(btn_flipv, "flip_v", 14)
	btn_flipv.tooltip_text = I18nScript.t("Flip vertically")
	btn_flipv.toggle_mode = true
	btn_flipv.focus_mode = Control.FOCUS_NONE
	btn_flipv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_flipv.pressed.connect(cb["on_flip_y"])
	quick_hb2.add_child(btn_flipv)

	var btn_1to1 := Button.new()
	btn_1to1.text = "1:1"
	btn_1to1.tooltip_text = I18nScript.t("Reset scale 1:1 to original size")
	btn_1to1.focus_mode = Control.FOCUS_NONE
	btn_1to1.pressed.connect(cb["on_1to1"])
	quick_hb2.add_child(btn_1to1)
	card_place.add_child(quick_hb2)

	var card_ctrl := make_card(vb, I18nScript.t("CONTROLS & SHARPNESS"))
	var chk_hd := CheckBox.new()
	chk_hd.text = I18nScript.t("Sharp photo (HD)")
	chk_hd.tooltip_text = I18nScript.t("Increase canvas resolution to 1024 px so the photo stays crisp when baked")
	chk_hd.focus_mode = Control.FOCUS_NONE
	chk_hd.button_pressed = true
	if cb.has("on_hd_toggled"):
		chk_hd.toggled.connect(cb["on_hd_toggled"])
	card_ctrl.add_child(chk_hd)

	var chk_grab := CheckBox.new()
	chk_grab.text = I18nScript.t("Drag from click point")
	chk_grab.tooltip_text = I18nScript.t("Drag photo by the spot you clicked (no jumping center to cursor)")
	chk_grab.focus_mode = Control.FOCUS_NONE
	chk_grab.button_pressed = true
	if cb.has("on_grab_toggled"):
		chk_grab.toggled.connect(cb["on_grab_toggled"])
	card_ctrl.add_child(chk_grab)

	var chk_one_side := CheckBox.new()
	chk_one_side.text = I18nScript.t("Stretch from 1 side")
	chk_one_side.tooltip_text = I18nScript.t("When dragging an edge or corner, the opposite side stays pinned")
	chk_one_side.focus_mode = Control.FOCUS_NONE
	chk_one_side.button_pressed = false
	if cb.has("on_one_side_toggled"):
		chk_one_side.toggled.connect(cb["on_one_side_toggled"])
	card_ctrl.add_child(chk_one_side)

	var row_op := _make_slider_row(I18nScript.t("Opacity:"), 0.1, 1.0, 0.05, 1.0, 2, false, cb["on_opacity"])
	card_ctrl.add_child(row_op["row"])

	var btn_neon := Button.new()
	btn_neon.text = I18nScript.t("Neon glow: OFF")
	UIIcons.set_button_icon(btn_neon, "bolt", 14)
	btn_neon.tooltip_text = I18nScript.t("Add neon glow when baking the stamp into paint")
	btn_neon.toggle_mode = true
	btn_neon.focus_mode = Control.FOCUS_NONE
	if cb.has("on_neon_toggled"):
		btn_neon.toggled.connect(cb["on_neon_toggled"])
	card_ctrl.add_child(btn_neon)

	var btn_save_sticker := Button.new()
	btn_save_sticker.text = I18nScript.t("Save to \"My Stickers\"")
	UIIcons.set_button_icon(btn_save_sticker, "image", 14)
	btn_save_sticker.tooltip_text = I18nScript.t("Add this image to the \"My Stickers\" library")
	btn_save_sticker.focus_mode = Control.FOCUS_NONE
	btn_save_sticker.visible = false
	style_action_btn(btn_save_sticker, "secondary")
	if cb.has("on_save_to_stickers"):
		btn_save_sticker.pressed.connect(cb["on_save_to_stickers"])
	card_ctrl.add_child(btn_save_sticker)

	var adv_sec := make_collapsible_section(vb, I18nScript.t("Fine tune (numbers & tiling)"), false)
	var adv_body: VBoxContainer = adv_sec["body"]

	var btn_tile := Button.new()
	btn_tile.text = I18nScript.t("Tile (mosaic): OFF")
	UIIcons.set_button_icon(btn_tile, "grid", 14)
	btn_tile.tooltip_text = I18nScript.t("Repeat image across the entire surface (key T)")
	btn_tile.custom_minimum_size = Vector2(0.0, 28.0)
	btn_tile.toggle_mode = true
	btn_tile.focus_mode = Control.FOCUS_NONE
	btn_tile.toggled.connect(cb["on_tile_toggled"])
	adv_body.add_child(btn_tile)

	var row_sall := _make_slider_row(I18nScript.t("Scale:"), 0.02, 5.0, 0.01, 1.0, 2, true, cb["on_scale_all"])
	adv_body.add_child(row_sall["row"])

	var row_sx := _make_slider_row(I18nScript.t("Width:"), 0.05, 5.0, 0.01, 1.0, 2, true, cb["on_scale_x"])
	adv_body.add_child(row_sx["row"])

	var row_sy := _make_slider_row(I18nScript.t("Height:"), 0.05, 5.0, 0.01, 1.0, 2, true, cb["on_scale_y"])
	adv_body.add_child(row_sy["row"])

	var row_offx := _make_slider_row(I18nScript.t("Offset X:"), -5.0, 5.0, 0.02, 0.0, 2, true, cb["on_offset_x"])
	adv_body.add_child(row_offx["row"])

	var row_offy := _make_slider_row(I18nScript.t("Offset Y:"), -5.0, 5.0, 0.02, 0.0, 2, true, cb["on_offset_y"])
	adv_body.add_child(row_offy["row"])

	var row_rot := _make_slider_row(I18nScript.t("Rotation:"), -180.0, 180.0, 1.0, 0.0, 0, false, cb["on_rot"])
	adv_body.add_child(row_rot["row"])

	var btn_bake := Button.new()
	btn_bake.text = I18nScript.t("Bake to paint")
	UIIcons.set_button_icon(btn_bake, "check", 14)
	btn_bake.tooltip_text = I18nScript.t("Fix the photo into the object's paint layer")
	btn_bake.custom_minimum_size = Vector2(0.0, 32.0)
	btn_bake.focus_mode = Control.FOCUS_NONE
	style_action_btn(btn_bake, "primary")
	btn_bake.pressed.connect(cb["on_bake"])
	vb.add_child(btn_bake)

	var btn_cancel := Button.new()
	btn_cancel.text = I18nScript.t("Cancel", &"paint_cancel")
	UIIcons.set_button_icon(btn_cancel, "close", 14)
	btn_cancel.custom_minimum_size = Vector2(0.0, 28.0)
	btn_cancel.focus_mode = Control.FOCUS_NONE
	style_action_btn(btn_cancel, "secondary")
	btn_cancel.pressed.connect(cb["on_cancel"])
	vb.add_child(btn_cancel)

	return {
		"panel": vb,
		"head_title": head_title,
		"head_hint": hint,
		"lbl_info": lbl_info,
		"text_card": text_card_panel,
		"text_edit": text_edit,
		"text_font_btns": font_btns,
		"text_align_btns": align_btns,
		"text_color_btn": text_color_btn,
		"text_outline_slider": row_tout["slider"],
		"text_outline_color_btn": outline_color_btn,
		"btn_mode_proj": btn_mode_proj,
		"btn_mode_wrap": btn_mode_wrap,
		"btn_tile": btn_tile,
		"btn_flip_x": btn_fliph,
		"btn_flip_y": btn_flipv,
		"chk_hd": chk_hd,
		"chk_grab": chk_grab,
		"chk_one_side": chk_one_side,
		"btn_neon": btn_neon,
		"btn_save_sticker": btn_save_sticker,
		"btn_bake": btn_bake,
		"adv_section": adv_sec,
		"slider_scale_all": row_sall["slider"],
		"slider_scale_x": row_sx["slider"],
		"slider_scale_y": row_sy["slider"],
		"slider_offset_x": row_offx["slider"],
		"slider_offset_y": row_offy["slider"],
		"slider_rot": row_rot["slider"],
		"slider_opacity": row_op["slider"],
	}


static func _make_slider_row(
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	val_v: float,
	decimals: int,
	unbounded: bool,
	on_changed: Callable
) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(64.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = val_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(on_changed)
	row.add_child(sl)
	attach_num_field(row, sl, decimals, unbounded)
	return {"row": row, "slider": sl}


static func set_slider_silent(slider: HSlider, val: float) -> void:
	if slider == null:
		return
	slider.set_value_no_signal(val)
	if slider.has_meta("num_edit"):
		var le := slider.get_meta("num_edit") as LineEdit
		if le != null and not le.has_focus():
			var fmt: String = str(slider.get_meta("num_fmt", "%.2f"))
			le.text = fmt % slider.value


static func attach_num_field(row: HBoxContainer, slider: HSlider, decimals: int, unbounded: bool) -> void:
	slider.custom_minimum_size = Vector2(58.0, 0.0)
	if unbounded:
		slider.allow_greater = true
		slider.allow_lesser = true
	var fmt := "%." + str(decimals) + "f"
	var le := LineEdit.new()
	le.custom_minimum_size = Vector2(52.0, 24.0)
	le.alignment = HORIZONTAL_ALIGNMENT_CENTER
	le.add_theme_font_size_override("font_size", 12)
	le.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	le.tooltip_text = I18nScript.t("Enter a number or hold LMB and drag left/right")
	le.text = fmt % slider.value
	slider.set_meta("num_edit", le)
	slider.set_meta("num_fmt", fmt)
	var apply := func(txt: String) -> void:
		var s := txt.strip_edges().replace(",", ".")
		if s.is_valid_float():
			var val := s.to_float()
			if not unbounded:
				val = clampf(val, slider.min_value, slider.max_value)
			slider.value = val
		le.text = fmt % slider.value
	le.text_submitted.connect(func(t: String):
		apply.call(t)
		le.release_focus()
	)
	le.focus_exited.connect(func(): apply.call(le.text))
	slider.value_changed.connect(func(v: float):
		if not le.has_focus():
			le.text = fmt % v
	)
	var st := {"down": false, "drag": false, "acc": 0.0, "start": 0.0}
	le.gui_input.connect(func(ev: InputEvent):
		var mb := ev as InputEventMouseButton
		var mm := ev as InputEventMouseMotion
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				st["down"] = true
				st["drag"] = false
				st["acc"] = 0.0
				st["start"] = slider.value
			else:
				st["down"] = false
				st["drag"] = false
		elif mm != null and st["down"]:
			st["acc"] = float(st["acc"]) + mm.relative.x
			if not st["drag"] and absf(float(st["acc"])) > 4.0:
				st["drag"] = true
				le.release_focus()
				le.deselect()
			if st["drag"]:
				var rng := maxf(slider.max_value - slider.min_value, 0.001)
				slider.value = float(st["start"]) + float(st["acc"]) * rng / 400.0
				le.accept_event()
	)
	row.add_child(le)


static func create_test_checker_image() -> Image:
	var sz := 512
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var col_light := Color(0.96, 0.96, 0.96)
	var cell := int(sz / 8)

	for y in range(sz):
		var cy := int(y / cell)
		for x in range(sz):
			var cx := int(x / cell)
			var is_even := ((cx + cy) % 2) == 0
			var base: Color
			if is_even:
				base = col_light
			else:
				if cx < 4 and cy < 4:
					base = Color(0.85, 0.22, 0.22)
				elif cx >= 4 and cy < 4:
					base = Color(0.22, 0.52, 0.88)
				elif cx < 4 and cy >= 4:
					base = Color(0.22, 0.72, 0.32)
				else:
					base = Color(0.92, 0.62, 0.12)
			if x < 4 or x >= sz - 4 or y < 4 or y >= sz - 4:
				base = Color(0.05, 0.05, 0.05)
			elif (x % cell) == 0 or (y % cell) == 0:
				base = base.lerp(Color.BLACK, 0.3)
			img.set_pixel(x, y, base)

	var draw_rect := func(rx: int, ry: int, rw: int, rh: int, col: Color):
		for py in range(maxi(0, ry), mini(sz, ry + rh)):
			for px in range(maxi(0, rx), mini(sz, rx + rw)):
				img.set_pixel(px, py, col)

	var draw_line := func(x0: int, y0: int, x1: int, y1: int, th: int, col: Color):
		var dx := absi(x1 - x0)
		var dy := absi(y1 - y0)
		var steps := maxi(dx, dy)
		if steps == 0:
			img.set_pixel(clampi(x0, 0, sz - 1), clampi(y0, 0, sz - 1), col)
			return
		var rad := int(th / 2)
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var px := int(round(lerpf(float(x0), float(x1), t)))
			var py := int(round(lerpf(float(y0), float(y1), t)))
			for ox in range(-rad, rad + 1):
				for oy in range(-rad, rad + 1):
					var qx := clampi(px + ox, 0, sz - 1)
					var qy := clampi(py + oy, 0, sz - 1)
					img.set_pixel(qx, qy, col)

	var arrow_col := Color(0.98, 0.92, 0.05)
	var outline_col := Color(0.05, 0.05, 0.05)
	draw_rect.call(256 - 16, 210, 32, 110, outline_col)
	draw_rect.call(256 - 12, 214, 24, 102, arrow_col)

	for y in range(110, 215):
		var t := float(y - 110) / 105.0
		var hw := int(t * 85.0)
		for x in range(256 - hw, 256 + hw + 1):
			if x >= 0 and x < sz and y >= 0 and y < sz:
				var is_border := (x <= 256 - hw + 4) or (x >= 256 + hw - 4) or (y >= 210)
				img.set_pixel(x, y, outline_col if is_border else arrow_col)

	draw_rect.call(232, 332, 8, 30, outline_col)
	draw_rect.call(248, 332, 8, 30, outline_col)
	draw_rect.call(232, 354, 24, 8, outline_col)
	draw_rect.call(264, 332, 8, 30, outline_col)
	draw_rect.call(264, 332, 20, 8, outline_col)
	draw_rect.call(264, 344, 20, 8, outline_col)
	draw_rect.call(276, 332, 8, 16, outline_col)

	var dcol := Color(0.08, 0.08, 0.1)
	draw_rect.call(124, 95, 14, 66, dcol)
	draw_rect.call(105, 115, 22, 12, dcol)
	draw_rect.call(100, 151, 60, 12, dcol)

	draw_rect.call(356, 95, 56, 14, dcol)
	draw_rect.call(398, 95, 14, 30, dcol)
	draw_rect.call(356, 125, 56, 14, dcol)
	draw_rect.call(356, 125, 14, 32, dcol)
	draw_rect.call(356, 151, 56, 14, dcol)

	draw_rect.call(100, 351, 56, 14, dcol)
	draw_rect.call(100, 381, 56, 14, dcol)
	draw_rect.call(100, 411, 56, 14, dcol)
	draw_rect.call(142, 351, 14, 74, dcol)

	draw_rect.call(356, 351, 14, 40, dcol)
	draw_rect.call(356, 381, 56, 14, dcol)
	draw_rect.call(394, 351, 14, 74, dcol)

	draw_rect.call(165, 236, 10, 40, dcol)
	draw_rect.call(165, 266, 26, 10, dcol)

	draw_rect.call(325, 236, 10, 40, dcol)
	draw_rect.call(325, 236, 26, 9, dcol)
	draw_rect.call(325, 252, 26, 9, dcol)
	draw_rect.call(342, 236, 9, 20, dcol)
	draw_line.call(330, 258, 352, 276, 9, dcol)

	return img


static func build_decal_panel(parent: Control, cb: Dictionary) -> Dictionary:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.visible = false
	parent.add_child(vb)

	var card_head := make_card(vb)
	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 6)
	card_head.add_child(head_hb)

	var title := Label.new()
	title.text = I18nScript.t("DECAL")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY)
	head_hb.add_child(title)

	var lbl_count := Label.new()
	lbl_count.text = I18nScript.t("Decals: 0 / 64")
	lbl_count.add_theme_font_size_override("font_size", 11)
	lbl_count.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY)
	head_hb.add_child(lbl_count)

	var lbl_info := Label.new()
	lbl_info.text = I18nScript.t("Sticker: -")
	lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_info.add_theme_font_size_override("font_size", 11)
	lbl_info.add_theme_color_override("font_color", _UITokens.TEXT_PRIMARY)
	card_head.add_child(lbl_info)

	var hint := Label.new()
	hint.text = I18nScript.t("Drag on the object • Pull frame and rotation ring (Shift: 15°)")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	card_head.add_child(hint)

	var card_ctrl := make_card(vb, I18nScript.t("CONTROLS & APPEARANCE"))
	var chk_grab := CheckBox.new()
	chk_grab.text = I18nScript.t("Drag from click point")
	chk_grab.tooltip_text = I18nScript.t("Drag decal by the spot you clicked (no jumping center to cursor)")
	chk_grab.focus_mode = Control.FOCUS_NONE
	chk_grab.button_pressed = true
	if cb.has("on_grab_toggled"):
		chk_grab.toggled.connect(cb["on_grab_toggled"])
	card_ctrl.add_child(chk_grab)

	var chk_one_side := CheckBox.new()
	chk_one_side.text = I18nScript.t("Stretch from 1 side")
	chk_one_side.tooltip_text = I18nScript.t("When dragging an edge or corner, the opposite side stays pinned")
	chk_one_side.focus_mode = Control.FOCUS_NONE
	chk_one_side.button_pressed = false
	if cb.has("on_one_side_toggled"):
		chk_one_side.toggled.connect(cb["on_one_side_toggled"])
	card_ctrl.add_child(chk_one_side)

	var chk_hd := CheckBox.new()
	chk_hd.text = I18nScript.t("Sharp bake (HD 1024)")
	chk_hd.tooltip_text = I18nScript.t("Increase canvas resolution to 1024 px when clicking \"Bake to paint\"")
	chk_hd.focus_mode = Control.FOCUS_NONE
	chk_hd.button_pressed = false
	if cb.has("on_hd_toggled"):
		chk_hd.toggled.connect(cb["on_hd_toggled"])
	card_ctrl.add_child(chk_hd)

	var q_hb := HBoxContainer.new()
	q_hb.add_theme_constant_override("separation", 4)

	var btn_fit := Button.new()
	btn_fit.text = I18nScript.t("Fit face")
	UIIcons.set_button_icon(btn_fit, "ruler", 14)
	btn_fit.focus_mode = Control.FOCUS_NONE
	btn_fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fit.pressed.connect(cb["on_fit"])
	q_hb.add_child(btn_fit)

	var btn_rot90 := Button.new()
	btn_rot90.text = "90°"
	UIIcons.set_button_icon(btn_rot90, "refresh", 14)
	btn_rot90.focus_mode = Control.FOCUS_NONE
	btn_rot90.pressed.connect(cb["on_rot90"])
	q_hb.add_child(btn_rot90)

	var btn_fx := Button.new()
	btn_fx.text = "X"
	UIIcons.set_button_icon(btn_fx, "flip_h", 14)
	btn_fx.toggle_mode = true
	btn_fx.focus_mode = Control.FOCUS_NONE
	btn_fx.pressed.connect(cb["on_flip_x"])
	q_hb.add_child(btn_fx)

	var btn_fy := Button.new()
	btn_fy.text = "Y"
	UIIcons.set_button_icon(btn_fy, "flip_v", 14)
	btn_fy.toggle_mode = true
	btn_fy.focus_mode = Control.FOCUS_NONE
	btn_fy.pressed.connect(cb["on_flip_y"])
	q_hb.add_child(btn_fy)
	card_ctrl.add_child(q_hb)

	var row_op := _make_slider_row(I18nScript.t("Opacity:"), 0.05, 1.0, 0.02, 1.0, 2, false, cb["on_opacity"])
	card_ctrl.add_child(row_op["row"])

	var row_blend := _make_slider_row(I18nScript.t("Blend:"), 0.0, 1.0, 0.02, 0.0, 2, false, cb["on_blend"])
	(row_blend["slider"] as Slider).tooltip_text = I18nScript.t("Blend into wall: base relief and lighting show through the decal")
	card_ctrl.add_child(row_blend["row"])

	var btn_neon := Button.new()
	btn_neon.text = I18nScript.t("Neon glow: OFF")
	UIIcons.set_button_icon(btn_neon, "bolt", 14)
	btn_neon.toggle_mode = true
	btn_neon.focus_mode = Control.FOCUS_NONE
	btn_neon.toggled.connect(cb["on_neon_toggled"])
	card_ctrl.add_child(btn_neon)

	var row_neon_e := _make_slider_row(I18nScript.t("Intensity:"), 0.2, 4.0, 0.1, 1.8, 1, false, cb["on_neon_energy"])
	card_ctrl.add_child(row_neon_e["row"])

	var adv_sec := make_collapsible_section(vb, I18nScript.t("Fine tune (size, angle, depth)"), false)
	var adv_body: VBoxContainer = adv_sec["body"]

	var row_sall := _make_slider_row(I18nScript.t("Scale:"), 0.05, 10.0, 0.02, 1.0, 2, true, cb["on_scale_all"])
	adv_body.add_child(row_sall["row"])

	var row_sx := _make_slider_row(I18nScript.t("Width:"), 0.05, 5.0, 0.02, 1.0, 2, true, cb["on_scale_x"])
	adv_body.add_child(row_sx["row"])

	var row_sy := _make_slider_row(I18nScript.t("Height:"), 0.05, 5.0, 0.02, 1.0, 2, true, cb["on_scale_y"])
	adv_body.add_child(row_sy["row"])

	var row_rot := _make_slider_row(I18nScript.t("Rotation:"), -180.0, 180.0, 1.0, 0.0, 0, false, cb["on_rot"])
	adv_body.add_child(row_rot["row"])

	var row_depth := _make_slider_row(I18nScript.t("Depth:"), 0.08, 1.50, 0.02, 0.35, 2, false, cb["on_depth"])
	(row_depth["slider"] as Slider).tooltip_text = I18nScript.t("Projection depth over corners (lower values spill less onto adjacent faces)")
	adv_body.add_child(row_depth["row"])

	var btn_done := Button.new()
	btn_done.text = I18nScript.t("Done (keep as decal)")
	UIIcons.set_button_icon(btn_done, "check", 14)
	btn_done.custom_minimum_size = Vector2(0.0, 32.0)
	btn_done.focus_mode = Control.FOCUS_NONE
	style_action_btn(btn_done, "primary")
	btn_done.pressed.connect(cb["on_done"])
	vb.add_child(btn_done)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 4)
	vb.add_child(act_hb)

	var btn_dup := Button.new()
	btn_dup.text = I18nScript.t("Copy", &"ed_copy_name")
	UIIcons.set_button_icon(btn_dup, "sparkles", 14)
	btn_dup.tooltip_text = I18nScript.t("Duplicate this decal nearby")
	btn_dup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_dup.focus_mode = Control.FOCUS_NONE
	btn_dup.pressed.connect(cb["on_duplicate"])
	act_hb.add_child(btn_dup)

	var btn_bake := Button.new()
	btn_bake.text = I18nScript.t("Bake to paint")
	UIIcons.set_button_icon(btn_bake, "brush", 14)
	btn_bake.tooltip_text = I18nScript.t("Move into paint layer (frees a slot and lets the eraser edit it)")
	btn_bake.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_bake.focus_mode = Control.FOCUS_NONE
	style_action_btn(btn_bake, "secondary")
	btn_bake.pressed.connect(cb["on_bake_to_paint"])
	act_hb.add_child(btn_bake)

	var btn_del := Button.new()
	btn_del.text = I18nScript.t("Delete decal")
	UIIcons.set_button_icon(btn_del, "trash", 14)
	btn_del.focus_mode = Control.FOCUS_NONE
	style_action_btn(btn_del, "danger")
	btn_del.pressed.connect(cb["on_delete"])
	vb.add_child(btn_del)

	return {
		"panel": vb,
		"lbl_info": lbl_info,
		"lbl_count": lbl_count,
		"chk_grab": chk_grab,
		"chk_one_side": chk_one_side,
		"chk_hd": chk_hd,
		"adv_section": adv_sec,
		"slider_scale_all": row_sall["slider"],
		"slider_scale_x": row_sx["slider"],
		"slider_scale_y": row_sy["slider"],
		"slider_rot": row_rot["slider"],
		"slider_opacity": row_op["slider"],
		"slider_blend": row_blend["slider"],
		"slider_depth": row_depth["slider"],
		"btn_neon": btn_neon,
		"slider_neon_energy": row_neon_e["slider"],
		"btn_flip_x": btn_fx,
		"btn_flip_y": btn_fy,
	}


static func build_stickers_drawer(parent: Control, cb: Dictionary) -> Dictionary:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.visible = false
	parent.add_child(vb)

	var card_top := make_card(vb)
	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 6)
	card_top.add_child(head_hb)

	var lbl_title := make_section_label(I18nScript.t("DECALS & STICKERS"), true)
	lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_hb.add_child(lbl_title)

	var lbl_count := Label.new()
	lbl_count.text = I18nScript.t("On map: 0 / 64")
	lbl_count.add_theme_font_size_override("font_size", 11)
	lbl_count.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY)
	head_hb.add_child(lbl_count)

	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 4)
	card_top.add_child(mode_hb)

	var btn_mode_stamp := Button.new()
	btn_mode_stamp.text = I18nScript.t("Stamp to texture (∞)")
	btn_mode_stamp.tooltip_text = I18nScript.t("Stamps a sticker or photo directly into the object texture — no 64 limit")
	btn_mode_stamp.toggle_mode = true
	btn_mode_stamp.button_pressed = true
	btn_mode_stamp.focus_mode = Control.FOCUS_NONE
	btn_mode_stamp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if cb.has("on_place_mode_stamp"):
		btn_mode_stamp.pressed.connect(cb["on_place_mode_stamp"])
	mode_hb.add_child(btn_mode_stamp)

	var btn_mode_live := Button.new()
	btn_mode_live.text = I18nScript.t("Live decal (0 / 64)")
	btn_mode_live.tooltip_text = I18nScript.t("Live decal above the object (limit 64) — for neon, seams across objects, and editing later")
	btn_mode_live.toggle_mode = true
	btn_mode_live.button_pressed = false
	btn_mode_live.focus_mode = Control.FOCUS_NONE
	btn_mode_live.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if cb.has("on_place_mode_live"):
		btn_mode_live.pressed.connect(cb["on_place_mode_live"])
	mode_hb.add_child(btn_mode_live)

	var lbl_desc := Label.new()
	lbl_desc.text = I18nScript.t("Stamp bakes directly into the texture (∞). Switch to \"Live\" for neon, seams across objects, and editing later.")
	lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_desc.add_theme_font_size_override("font_size", 11)
	lbl_desc.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	card_top.add_child(lbl_desc)

	var btn_import := Button.new()
	btn_import.text = I18nScript.t("+ Load photo / PNG from PC")
	UIIcons.set_button_icon(btn_import, "image", 15)
	btn_import.tooltip_text = I18nScript.t("Load PNG/JPG/WebP and stamp into texture (option to save to \"My Stickers\")")
	btn_import.custom_minimum_size = Vector2(0.0, 32.0)
	btn_import.focus_mode = Control.FOCUS_NONE
	style_action_btn(btn_import, "primary")
	btn_import.pressed.connect(cb["on_import_sticker"])
	card_top.add_child(btn_import)

	var card_live := make_card(vb, I18nScript.t("ON THIS OBJECT (CLICK TO DRAG)"))
	var live_vbox := VBoxContainer.new()
	live_vbox.add_theme_constant_override("separation", 4)
	card_live.add_child(live_vbox)

	var lbl_live_empty := Label.new()
	lbl_live_empty.text = I18nScript.t("No decals yet — pick a sticker below.")
	lbl_live_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_live_empty.add_theme_font_size_override("font_size", 11)
	lbl_live_empty.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	card_live.add_child(lbl_live_empty)

	var card_pack := make_card(vb, I18nScript.t("STARTER PACK \"FPV-ARENA\" (0 B)"), true)
	var pack_grid := GridContainer.new()
	pack_grid.columns = 3
	pack_grid.add_theme_constant_override("h_separation", 6)
	pack_grid.add_theme_constant_override("v_separation", 6)
	card_pack.add_child(pack_grid)

	var card_user := make_card(vb, I18nScript.t("MY STICKERS (SHARED LIBRARY)"))
	var user_grid := GridContainer.new()
	user_grid.columns = 3
	user_grid.add_theme_constant_override("h_separation", 6)
	user_grid.add_theme_constant_override("v_separation", 6)
	card_user.add_child(user_grid)

	var lbl_user_empty := Label.new()
	lbl_user_empty.text = I18nScript.t("Empty — upload your photo using the button above.")
	lbl_user_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_user_empty.add_theme_font_size_override("font_size", 11)
	lbl_user_empty.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	card_user.add_child(lbl_user_empty)

	return {
		"panel": vb,
		"lbl_count": lbl_count,
		"btn_mode_stamp": btn_mode_stamp,
		"btn_mode_live": btn_mode_live,
		"lbl_desc": lbl_desc,
		"btn_import": btn_import,
		"pack_grid": pack_grid,
		"user_grid": user_grid,
		"lbl_user_empty": lbl_user_empty,
		"live_vbox": live_vbox,
		"lbl_live_empty": lbl_live_empty,
	}
