@tool
class_name CollapsibleSection
extends VBoxContainer
## Сворачиваемая секция «Расширенные настройки» в стиле Acid Volt (pause-safe).

signal toggled(is_expanded: bool)

@export var title_text: String = "ADVANCED SETTINGS":
	set(v):
		title_text = v
		_update_header_text()

@export var expanded: bool = false:
	get:
		return _expanded
	set(v):
		set_expanded(v, false)

var _expanded: bool = false
var _header_btn: Button = null
var _content_panel: PanelContainer = null
var _content_vbox: VBoxContainer = null
var _tween: Tween = null


func _init() -> void:
	add_theme_constant_override("separation", UI.SPACE_8)
	_build_ui()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_expanded_state(false)


func _build_ui() -> void:
	_header_btn = Button.new()
	_header_btn.name = "HeaderButton"
	_header_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header_btn.focus_mode = Control.FOCUS_ALL
	_header_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_header_btn.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)

	var sb_norm := _make_header_box(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT)
	var sb_hover := _make_header_box(UI.BG_PANEL_ALT, UI.BORDER_HOVER)
	var sb_focus := _make_header_box(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY)
	_header_btn.add_theme_stylebox_override("normal", sb_norm)
	_header_btn.add_theme_stylebox_override("hover", sb_hover)
	_header_btn.add_theme_stylebox_override("pressed", sb_focus)
	_header_btn.add_theme_stylebox_override("focus", sb_focus)
	_header_btn.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_header_btn.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	_header_btn.add_theme_color_override("font_focus_color", UI.ACCENT_PRIMARY)
	_header_btn.add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY)
	_header_btn.add_theme_font_size_override("font_size", 20)
	_header_btn.pressed.connect(_on_header_pressed)
	add_child(_header_btn)

	_content_panel = PanelContainer.new()
	_content_panel.name = "ContentPanel"
	var body_sb := ChamferStyleBox.new()
	body_sb.fill_color = UI.BG_PANEL_ALT
	body_sb.border_color = UI.BORDER_DEFAULT
	body_sb.border_width = 1.5
	body_sb.cut_size = UI.CUT_SM
	body_sb.content_margin_left = 16.0
	body_sb.content_margin_right = 16.0
	body_sb.content_margin_top = 12.0
	body_sb.content_margin_bottom = 12.0
	_content_panel.add_theme_stylebox_override("panel", body_sb)
	add_child(_content_panel)

	_content_vbox = VBoxContainer.new()
	_content_vbox.name = "ContentVBox"
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", UI.SPACE_16)
	_content_panel.add_child(_content_vbox)

	_update_header_text()


func _make_header_box(fill: Color, border: Color) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


func get_content_container() -> VBoxContainer:
	return _content_vbox


func add_content(node: Control) -> void:
	if _content_vbox != null and node != null:
		_content_vbox.add_child(node)


func set_expanded(val: bool, emit_sig: bool = false) -> void:
	if _expanded == val and _content_panel != null and _content_panel.visible == val:
		return
	_expanded = val
	_apply_expanded_state(true)
	if emit_sig:
		toggled.emit(_expanded)


func _on_header_pressed() -> void:
	set_expanded(not _expanded, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_update_header_text()


func _update_header_text() -> void:
	if _header_btn == null:
		return
	var chevron: String = "▾" if _expanded else "▸"
	_header_btn.text = "%s  %s" % [chevron, tr(title_text).to_upper()]


func _apply_expanded_state(animate: bool) -> void:
	_update_header_text()
	if _content_panel == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_content_panel.visible = _expanded
	if not _expanded:
		_content_panel.modulate.a = 1.0
		return
	if animate and is_inside_tree() and not Engine.is_editor_hint():
		_content_panel.modulate.a = 0.0
		_tween = create_tween()
		_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tween.set_ease(Tween.EASE_OUT)
		_tween.set_trans(Tween.TRANS_QUAD)
		_tween.tween_property(_content_panel, "modulate:a", 1.0, UI.ANIM_FAST)
	else:
		_content_panel.modulate.a = 1.0
