@tool
class_name NumericStepper
extends HBoxContainer
## Точный числовой ввод (- значение +) для рейтов, углов и чувствительности (Acid Volt).

signal value_changed(new_value: float)

@export var min_value: float = 0.0:
	set(v):
		min_value = v
		if max_value < min_value:
			max_value = min_value
		set_value_no_signal(value)

@export var max_value: float = 100.0:
	set(v):
		max_value = maxf(v, min_value)
		set_value_no_signal(value)

@export var step: float = 1.0:
	set(v):
		step = maxf(0.0001, v)

@export var decimals: int = 0:
	set(v):
		decimals = maxi(0, v)
		_refresh_text()

@export var suffix: String = "":
	set(v):
		suffix = v
		_refresh_text()

@export var value: float = 0.0:
	get:
		return _value
	set(v):
		set_value_no_signal(v)

var _value: float = 0.0

@export var editable: bool = true:
	set(v):
		editable = v
		_apply_editable_state()

var _minus_btn: Button = null
var _line_edit: LineEdit = null
var _plus_btn: Button = null

var _box_normal: ChamferStyleBox = null
var _box_focus: ChamferStyleBox = null
var _box_disabled: ChamferStyleBox = null


func _init() -> void:
	custom_minimum_size = Vector2(180.0, UI.MIN_CLICK_H)
	add_theme_constant_override("separation", UI.SPACE_4)
	_build_ui()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_editable_state()
	_refresh_text()


func _build_ui() -> void:
	_minus_btn = Button.new()
	_minus_btn.name = "MinusButton"
	_minus_btn.text = "−"
	_minus_btn.focus_mode = Control.FOCUS_ALL
	_minus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_minus_btn.custom_minimum_size = Vector2(UI.MIN_CLICK_H, UI.MIN_CLICK_H)
	_apply_step_btn_styles(_minus_btn)
	_minus_btn.pressed.connect(_step_by.bind(-1.0))
	add_child(_minus_btn)

	_line_edit = LineEdit.new()
	_line_edit.name = "ValueEdit"
	_line_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line_edit.custom_minimum_size = Vector2(72.0, UI.MIN_CLICK_H)
	_line_edit.select_all_on_focus = true
	_box_normal = _make_edit_box(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT)
	_box_focus = _make_edit_box(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY)
	_box_disabled = _make_edit_box(UI.BG_PANEL, Color(UI.BORDER_DEFAULT, 0.5))
	_line_edit.add_theme_stylebox_override("normal", _box_normal)
	_line_edit.add_theme_stylebox_override("focus", _box_focus)
	_line_edit.add_theme_stylebox_override("read_only", _box_disabled)
	_line_edit.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_line_edit.add_theme_color_override("font_uneditable_color", UI.TEXT_DISABLED)
	_line_edit.text_submitted.connect(_on_text_submitted)
	_line_edit.focus_exited.connect(_on_focus_exited)
	_line_edit.gui_input.connect(_on_line_gui_input)
	add_child(_line_edit)

	_plus_btn = Button.new()
	_plus_btn.name = "PlusButton"
	_plus_btn.text = "+"
	_plus_btn.focus_mode = Control.FOCUS_ALL
	_plus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_plus_btn.custom_minimum_size = Vector2(UI.MIN_CLICK_H, UI.MIN_CLICK_H)
	_apply_step_btn_styles(_plus_btn)
	_plus_btn.pressed.connect(_step_by.bind(1.0))
	add_child(_plus_btn)


func _make_edit_box(fill: Color, border: Color) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _apply_step_btn_styles(btn: Button) -> void:
	var sb_n := _make_edit_box(UI.BG_PANEL, UI.BORDER_DEFAULT)
	var sb_h := _make_edit_box(UI.BG_PANEL_ALT, UI.BORDER_HOVER)
	var sb_f := _make_edit_box(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY)
	var sb_d := _make_edit_box(UI.BG_PANEL, Color(UI.BORDER_DEFAULT, 0.5))
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_f)
	btn.add_theme_stylebox_override("focus", sb_f)
	btn.add_theme_stylebox_override("disabled", sb_d)
	btn.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", UI.ACCENT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", UI.TEXT_DISABLED)
	btn.add_theme_font_size_override("font_size", 22)


func set_value_no_signal(v: float) -> void:
	var clamped: float = clampf(v, min_value, max_value)
	var quant: float = snappedf(clamped, pow(10.0, -decimals)) if decimals > 0 else roundf(clamped)
	_value = clampf(quant, min_value, max_value)
	_refresh_text()
	_apply_editable_state()


func set_value(v: float, emit_sig: bool = true) -> void:
	var prev: float = _value
	set_value_no_signal(v)
	if emit_sig and not is_equal_approx(prev, _value):
		value_changed.emit(_value)


func _step_by(dir: float) -> void:
	if not editable:
		return
	set_value(_value + dir * step, true)


func _apply_editable_state() -> void:
	if _minus_btn != null:
		_minus_btn.disabled = (not editable) or (_value <= min_value + 0.00001)
	if _plus_btn != null:
		_plus_btn.disabled = (not editable) or (_value >= max_value - 0.00001)
	if _line_edit != null:
		_line_edit.editable = editable


func _refresh_text() -> void:
	if _line_edit == null:
		return
	var fmt: String = "%." + str(decimals) + "f"
	var txt: String = (fmt % _value) + suffix
	if _line_edit.text != txt:
		_line_edit.text = txt


func _commit_text(raw: String) -> void:
	if not editable:
		_refresh_text()
		return
	var cleaned: String = raw.strip_edges()
	if not suffix.is_empty() and cleaned.ends_with(suffix):
		cleaned = cleaned.substr(0, cleaned.length() - suffix.length()).strip_edges()
	cleaned = cleaned.replace(",", ".")
	if cleaned.is_valid_float():
		set_value(cleaned.to_float(), true)
	else:
		_refresh_text()


func _on_text_submitted(new_text: String) -> void:
	_commit_text(new_text)
	if _line_edit != null:
		_line_edit.release_focus()


func _on_focus_exited() -> void:
	if _line_edit != null:
		_commit_text(_line_edit.text)


func _on_line_gui_input(event: InputEvent) -> void:
	if not editable:
		return
	if event is InputEventKey and event.pressed:
		var kev := event as InputEventKey
		if kev.keycode == KEY_UP:
			_step_by(1.0)
			accept_event()
		elif kev.keycode == KEY_DOWN:
			_step_by(-1.0)
			accept_event()
