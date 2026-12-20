@tool
class_name InfoTipButton
extends Button
## Кнопка (i) с всплывающей подсказкой по наведению и клику (Acid Volt, pause-safe).

@export var tip_title: String = ""
@export_multiline var tip_text: String = "":
	set(v):
		tip_text = v
		_sync_tip_texts()

var _popup: PopupPanel = null
var _title_lbl: Label = null
var _body_lbl: Label = null
var _style_normal: ChamferStyleBox = null
var _style_hover: ChamferStyleBox = null
var _style_focus: ChamferStyleBox = null


func _init() -> void:
	text = "i"
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(UI.MIN_CLICK_H, UI.MIN_CLICK_H)
	_build_styles()
	_apply_styles()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pressed.connect(_on_pressed)
	_sync_tip_texts()


func setup(p_text: String, p_title: String = "") -> void:
	tip_title = p_title
	tip_text = p_text
	_sync_tip_texts()


func _build_styles() -> void:
	_style_normal = _make_btn_box(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT)
	_style_hover = _make_btn_box(UI.BG_PANEL_ALT, UI.BORDER_HOVER)
	_style_focus = _make_btn_box(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY)


func _make_btn_box(fill: Color, border: Color) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_TOOLTIP
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _apply_styles() -> void:
	add_theme_stylebox_override("normal", _style_normal)
	add_theme_stylebox_override("hover", _style_hover)
	add_theme_stylebox_override("pressed", _style_focus)
	add_theme_stylebox_override("focus", _style_focus)
	add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	add_theme_color_override("font_focus_color", UI.ACCENT_PRIMARY)
	add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY)
	add_theme_font_size_override("font_size", 18)


func _ensure_popup() -> void:
	if _popup != null:
		return
	_popup = PopupPanel.new()
	_popup.name = "InfoTipPopup"
	_popup.process_mode = Node.PROCESS_MODE_ALWAYS
	_popup.about_to_popup.connect(func() -> void: _popup.add_to_group(&"info_tip_popup_open"))
	_popup.popup_hide.connect(func() -> void: _popup.remove_from_group(&"info_tip_popup_open"))
	var panel_sb := ChamferStyleBox.new()
	panel_sb.fill_color = UI.BG_PANEL
	panel_sb.border_color = UI.ACCENT_PRIMARY
	panel_sb.border_width = UI.BORDER_W
	panel_sb.cut_size = UI.CUT_SM
	panel_sb.shadow_enabled = true
	panel_sb.content_margin_left = 14.0
	panel_sb.content_margin_right = 14.0
	panel_sb.content_margin_top = 10.0
	panel_sb.content_margin_bottom = 10.0
	_popup.add_theme_stylebox_override("panel", panel_sb)

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(280, 0)
	vb.add_theme_constant_override("separation", UI.SPACE_4)
	_popup.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.theme_type_variation = &"LabelCaption"
	_title_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.custom_minimum_size = Vector2(280.0, 0.0)
	vb.add_child(_title_lbl)

	_body_lbl = Label.new()
	_body_lbl.theme_type_variation = &"LabelCaption"
	_body_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.custom_minimum_size = Vector2(280.0, 0.0)
	vb.add_child(_body_lbl)

	add_child(_popup)
	_sync_tip_texts()


func _sync_tip_texts() -> void:
	tooltip_text = tip_text if tip_title.is_empty() else "%s\n%s" % [tip_title, tip_text]
	if _title_lbl != null:
		_title_lbl.text = tip_title.to_upper()
		_title_lbl.visible = not tip_title.is_empty()
	if _body_lbl != null:
		_body_lbl.text = tip_text


func is_popup_open() -> bool:
	return _popup != null and is_instance_valid(_popup) and _popup.visible


static func close_open_popups(tree: SceneTree) -> bool:
	if tree == null:
		return false
	var closed_any: bool = false
	for n in tree.get_nodes_in_group(&"info_tip_popup_open"):
		if n != null and is_instance_valid(n) and n is Window:
			var win := n as Window
			if win.visible:
				win.hide()
				closed_any = true
			win.remove_from_group(&"info_tip_popup_open")
	return closed_any


func _on_pressed() -> void:
	if tip_text.is_empty() and tip_title.is_empty():
		return
	_ensure_popup()
	_sync_tip_texts()
	if not is_inside_tree():
		return
	var rect: Rect2 = get_global_rect()
	var pos := Vector2i(int(rect.position.x), int(rect.end.y + 6.0))
	_popup.add_to_group(&"info_tip_popup_open")
	_popup.size = Vector2i.ZERO
	_popup.reset_size()
	_popup.popup(Rect2i(pos, Vector2i.ZERO))
