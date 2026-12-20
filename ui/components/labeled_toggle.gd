@tool
class_name LabeledToggle
extends HBoxContainer
## Строка с подписью слева и сегментированным тумблером ON/OFF справа (раздел 6.4 STYLE.md).

signal toggled(pressed: bool)

@export var label_text: String = "PARAMETER":
	set(v):
		label_text = v
		if _title_label != null:
			_title_label.text = tr(v)

@export var button_pressed: bool = false:
	set(v):
		button_pressed = v
		_update_visual()

@export var disabled: bool = false:
	set(v):
		disabled = v
		_update_visual()

const HATCH_DISABLED_TEX: Texture2D = preload("res://ui/textures/hatch_disabled.png")

var _frame_sb_normal: ChamferStyleBox
var _frame_sb_focus: ChamferStyleBox
var _frame_sb_disabled: ChamferStyleBox
var _on_sb_active: ChamferStyleBox
var _on_sb_inactive: ChamferStyleBox
var _on_sb_disabled: ChamferStyleBox
var _off_sb_active: ChamferStyleBox
var _off_sb_inactive: ChamferStyleBox
var _off_sb_disabled: ChamferStyleBox

@onready var _title_label: Label = $TitleLabel
@onready var _toggle_frame: PanelContainer = $ToggleFrame
@onready var _on_btn: Button = $ToggleFrame/Segments/OnButton
@onready var _off_btn: Button = $ToggleFrame/Segments/OffButton


func _ready() -> void:
	custom_minimum_size.y = UI.MIN_CLICK_H
	_build_segment_styles()
	_title_label.text = tr(label_text)
	_on_btn.pressed.connect(_set_state.bind(true))
	_off_btn.pressed.connect(_set_state.bind(false))
	_on_btn.focus_entered.connect(_update_visual)
	_on_btn.focus_exited.connect(_update_visual)
	_off_btn.focus_entered.connect(_update_visual)
	_off_btn.focus_exited.connect(_update_visual)
	_update_visual()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title_label != null:
		_title_label.text = tr(label_text)


func _make_frame_box(border_col: Color, hatch: Texture2D = null) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL_ALT
	sb.border_color = border_col
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_SM
	sb.hatch_texture = hatch
	sb.content_margin_left = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb


func _build_segment_styles() -> void:
	_frame_sb_normal = _make_frame_box(UI.BORDER_DEFAULT)
	_frame_sb_focus = _make_frame_box(UI.ACCENT_PRIMARY)
	_frame_sb_disabled = _make_frame_box(Color(UI.BORDER_DEFAULT, 0.5), HATCH_DISABLED_TEX)
	_toggle_frame.add_theme_stylebox_override("panel", _frame_sb_normal)
	_toggle_frame.custom_minimum_size = Vector2(UI.TOGGLE_W, UI.TOGGLE_H)

	var left_corners: int = ChamferStyleBox.CornerMask.TOP_LEFT | ChamferStyleBox.CornerMask.BOTTOM_LEFT
	var right_corners: int = ChamferStyleBox.CornerMask.TOP_RIGHT | ChamferStyleBox.CornerMask.BOTTOM_RIGHT
	_on_sb_active = _make_seg_box(UI.ACCENT_PRIMARY, left_corners)
	_on_sb_inactive = _make_seg_box(Color.TRANSPARENT, left_corners)
	_on_sb_disabled = _make_seg_box(Color(UI.BORDER_DEFAULT, 0.35), left_corners)
	_off_sb_active = _make_seg_box(UI.BORDER_DEFAULT, right_corners)
	_off_sb_inactive = _make_seg_box(Color.TRANSPARENT, right_corners)
	_off_sb_disabled = _make_seg_box(Color(UI.BORDER_DEFAULT, 0.35), right_corners)


func _make_seg_box(fill: Color, corners: int) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_width = 0.0
	sb.cut_size = UI.CUT_SM - 2.0
	sb.cut_corners = corners
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	return sb


func _set_state(new_val: bool) -> void:
	if disabled or button_pressed == new_val:
		return
	button_pressed = new_val
	toggled.emit(button_pressed)


func _update_visual() -> void:
	if _on_btn == null or _off_btn == null or _on_sb_active == null:
		return
	_on_btn.disabled = disabled
	_off_btn.disabled = disabled

	var has_any_focus: bool = (not disabled) and (_on_btn.has_focus() or _off_btn.has_focus())
	var frame_sb: ChamferStyleBox = _frame_sb_disabled if disabled else (_frame_sb_focus if has_any_focus else _frame_sb_normal)
	_toggle_frame.add_theme_stylebox_override("panel", frame_sb)

	if _title_label != null:
		_title_label.add_theme_color_override("font_color", UI.TEXT_DISABLED if disabled else UI.TEXT_PRIMARY)

	var on_sb: ChamferStyleBox = (_on_sb_disabled if button_pressed else _on_sb_inactive) if disabled else (_on_sb_active if button_pressed else _on_sb_inactive)
	var off_sb: ChamferStyleBox = (_off_sb_inactive if button_pressed else _off_sb_disabled) if disabled else (_off_sb_inactive if button_pressed else _off_sb_active)
	for state_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		_on_btn.add_theme_stylebox_override(state_name, on_sb)
		_off_btn.add_theme_stylebox_override(state_name, off_sb)

	var on_col := UI.TEXT_DISABLED if disabled else (UI.TEXT_ON_ACCENT if button_pressed else UI.TEXT_SECONDARY)
	var off_col := UI.TEXT_DISABLED if disabled else (UI.TEXT_SECONDARY if button_pressed else UI.TEXT_PRIMARY)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		_on_btn.add_theme_color_override(color_name, on_col)
		_off_btn.add_theme_color_override(color_name, off_col)
