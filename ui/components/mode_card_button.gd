class_name ModeCardButton
extends Button
## Единая карточка-кнопка с иконкой, скошенными углами ChamferStyleBox и единой анимацией выделения.

const _FONT_BOLD: FontFile = preload("res://ui/fonts/Oswald-Bold.ttf")
const _FONT_REG: FontFile = preload("res://ui/fonts/RobotoCondensed-Medium.ttf")

var is_selected: bool = false:
	set(v):
		is_selected = v
		_apply_visual_state()

var accent_color: Color = UI.ACCENT_PRIMARY:
	set(v):
		accent_color = v
		_apply_visual_state()

var dim_when_unselected: bool = false:
	set(v):
		dim_when_unselected = v
		_apply_visual_state()

var cut_size: float = UI.CUT_MENU_BTN:
	set(v):
		cut_size = v
		_rebuild_styles()

var icon_size: int = 128:
	set(v):
		icon_size = v
		if _icon_rect:
			_icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)
		if _icon_holder:
			_icon_holder.custom_minimum_size = Vector2(icon_size, icon_size)

var auto_fit_icon: bool = false:
	set(v):
		auto_fit_icon = v
		_apply_icon_fit_mode()

var _margin: MarginContainer = null
var _icon_rect: TextureRect = null
var _sweep_rect: TextureRect = null
var _title_lbl: Label = null
var _subtitle_lbl: Label = null
var _vbox: VBoxContainer = null
var _icon_holder: Control = null

var _style_normal: ChamferStyleBox = null
var _style_hover: ChamferStyleBox = null
var _style_pressed: ChamferStyleBox = null
var _style_selected: ChamferStyleBox = null
var _style_selected_hover: ChamferStyleBox = null

var _tween: Tween = null
var _radar_spinning: bool = false
var _radar_speed: float = 2.6
var _radar_center_norm: Vector2 = Vector2(0.5, 0.5)
var _radar_sweep_ratio: float = 0.55


func _init() -> void:
	text = ""
	flat = false
	clip_contents = false
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_build_internal_ui()
	_rebuild_styles()


func _ready() -> void:
	set_process(false)
	resized.connect(_on_layout_changed)
	visibility_changed.connect(_on_visibility_changed)
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_on_hover_changed.bind(true))
	focus_exited.connect(_on_hover_changed.bind(false))
	button_down.connect(_on_pressed_changed.bind(true))
	button_up.connect(_on_pressed_changed.bind(false))
	_apply_visual_state()
	call_deferred("_on_layout_changed")


func _process(delta: float) -> void:
	if not _radar_spinning or not _sweep_rect or not _sweep_rect.visible:
		set_process(false)
		return
	_sweep_rect.rotation += delta * _radar_speed


func setup(p_title: String, p_subtitle: String, p_icon: Texture2D, p_icon_size: int = 128) -> void:
	icon_size = p_icon_size
	if _icon_rect:
		_icon_rect.texture = p_icon
		_icon_rect.visible = (p_icon != null)
	if _title_lbl:
		_title_lbl.text = p_title
		_title_lbl.visible = not p_title.is_empty()
	if _subtitle_lbl:
		_subtitle_lbl.text = p_subtitle
		_subtitle_lbl.visible = not p_subtitle.is_empty()
	_apply_visual_state()


func set_title(p_title: String) -> void:
	if _title_lbl:
		_title_lbl.text = p_title
		_title_lbl.visible = not p_title.is_empty()


func set_icon_texture(p_icon: Texture2D) -> void:
	if _icon_rect:
		_icon_rect.texture = p_icon
		_icon_rect.visible = (p_icon != null)


func setup_radar_sweep(p_sweep: Texture2D, p_center_norm: Vector2 = Vector2(0.4982, 0.4041), p_size_ratio: float = 0.5528) -> void:
	_radar_center_norm = p_center_norm
	_radar_sweep_ratio = p_size_ratio
	if _sweep_rect:
		_sweep_rect.texture = p_sweep
		_sweep_rect.visible = false
	_update_radar_sweep_layout()


func set_radar_spinning(active: bool) -> void:
	_radar_spinning = active
	if _sweep_rect:
		_sweep_rect.visible = active and (_sweep_rect.texture != null)
		if active:
			_update_radar_sweep_layout()
		else:
			_sweep_rect.rotation = 0.0
	set_process(active)
	_apply_visual_state()


func _build_internal_ui() -> void:
	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 10)
	_margin.add_theme_constant_override("margin_right", 10)
	_margin.add_theme_constant_override("margin_top", 10)
	_margin.add_theme_constant_override("margin_bottom", 10)
	add_child(_margin)

	_vbox = VBoxContainer.new()
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_theme_constant_override("separation", 6)
	_margin.add_child(_vbox)

	_icon_holder = Control.new()
	_icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_icon_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vbox.add_child(_icon_holder)
	_apply_icon_fit_mode()

	_icon_rect = TextureRect.new()
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_holder.add_child(_icon_rect)

	_sweep_rect = TextureRect.new()
	_sweep_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sweep_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sweep_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sweep_rect.visible = false
	_icon_holder.add_child(_sweep_rect)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", _FONT_BOLD)
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.visible = false
	_vbox.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_lbl.add_theme_font_override("font", _FONT_REG)
	_subtitle_lbl.add_theme_font_size_override("font_size", 14)
	_subtitle_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_lbl.visible = false
	_vbox.add_child(_subtitle_lbl)


func _make_style(fill: Color, border: Color, bw: float, brackets: bool) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = bw
	sb.cut_size = cut_size
	sb.corner_brackets = brackets
	return sb


func _rebuild_styles() -> void:
	_style_normal = _make_style(UI.BG_PANEL, UI.BORDER_DEFAULT, UI.BORDER_W, false)
	_style_hover = _make_style(UI.BG_PANEL_ALT, UI.BORDER_HOVER, UI.BORDER_W, false)
	_style_pressed = _make_style(Color("#101012"), UI.BORDER_HOVER, UI.BORDER_W, false)
	_style_selected = _make_style(Color("#1A1E14"), accent_color, 3.0, true)
	_style_selected_hover = _make_style(Color("#202618"), accent_color, 3.0, true)
	_apply_visual_state()


func _apply_visual_state() -> void:
	if _icon_holder:
		_icon_holder.custom_minimum_size = Vector2(icon_size, icon_size)

	if is_selected:
		add_theme_stylebox_override("normal", _style_selected)
		add_theme_stylebox_override("hover", _style_selected_hover)
		add_theme_stylebox_override("focus", _style_selected_hover)
		add_theme_stylebox_override("pressed", _style_selected)
	else:
		add_theme_stylebox_override("normal", _style_normal)
		add_theme_stylebox_override("hover", _style_hover)
		add_theme_stylebox_override("focus", _style_hover)
		add_theme_stylebox_override("pressed", _style_pressed)

	if _icon_rect:
		if dim_when_unselected and not is_selected and not is_hovered() and not has_focus():
			_icon_rect.modulate = Color(0.55, 0.58, 0.62, 0.78)
		else:
			_icon_rect.modulate = Color.WHITE

	if _title_lbl:
		_title_lbl.add_theme_color_override("font_color", accent_color if is_selected else UI.TEXT_PRIMARY)


func _on_layout_changed() -> void:
	pivot_offset = size * 0.5
	_update_radar_sweep_layout()


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		call_deferred("_on_layout_changed")


func _apply_icon_fit_mode() -> void:
	if _margin:
		var pad_v: int = 6 if auto_fit_icon else 10
		_margin.add_theme_constant_override("margin_top", pad_v)
		_margin.add_theme_constant_override("margin_bottom", pad_v)
	if _icon_holder:
		_icon_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL if auto_fit_icon else Control.SIZE_SHRINK_CENTER
		_icon_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL if auto_fit_icon else Control.SIZE_SHRINK_CENTER
		_icon_holder.custom_minimum_size = Vector2(icon_size, icon_size)


func _update_radar_sweep_layout() -> void:
	if not _sweep_rect or not _icon_holder:
		return
	var iw: float = minf(_icon_holder.size.x, _icon_holder.size.y) if (auto_fit_icon and _icon_holder.size.x > 0.0 and _icon_holder.size.y > 0.0) else float(icon_size)
	var sw: float = iw * _radar_sweep_ratio
	_sweep_rect.size = Vector2(sw, sw)
	_sweep_rect.pivot_offset = Vector2(sw * 0.5, sw * 0.5)
	_sweep_rect.position = Vector2(iw * _radar_center_norm.x - sw * 0.5, iw * _radar_center_norm.y - sw * 0.5)


func _animate_scale(target: float, duration: float) -> void:
	if not is_inside_tree():
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	pivot_offset = size * 0.5
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "scale", Vector2(target, target), duration)


func _on_hover_changed(hovered: bool) -> void:
	_apply_visual_state()
	if disabled:
		_animate_scale(1.0, UI.ANIM_FAST)
		return
	var target := UI.HOVER_SCALE if (hovered or has_focus()) else 1.0
	_animate_scale(target, UI.ANIM_FAST)


func _on_pressed_changed(down: bool) -> void:
	if disabled:
		return
	if down:
		_animate_scale(UI.PRESS_SCALE, UI.ANIM_PRESS)
	else:
		var target := UI.HOVER_SCALE if (is_hovered() or has_focus()) else 1.0
		_animate_scale(target, UI.ANIM_FAST)
