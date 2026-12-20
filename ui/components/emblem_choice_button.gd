class_name EmblemChoiceButton
extends Button
## Круглая кнопка выбора роли или команды с постоянным, не пропадающим выделением.

const _FONT_BOLD: FontFile = preload("res://ui/fonts/Oswald-Bold.ttf")
const _FONT_REG: FontFile = preload("res://ui/fonts/RobotoCondensed-Medium.ttf")

var is_selected: bool = false:
	set(v):
		if is_selected == v:
			return
		is_selected = v
		_apply_visual_state()

var accent_color: Color = UI.ACCENT_PRIMARY:
	set(v):
		accent_color = v
		_apply_visual_state()

var circle_diameter: float = 124.0:
	set(v):
		circle_diameter = maxf(48.0, v)
		_update_circle_geometry()
		_apply_visual_state()

var _margin: MarginContainer
var _vb: VBoxContainer
var _circle_holder: Control
var _circle_clip: Panel
var _icon_rect: TextureRect
var _overlay_rect: TextureRect
var _title_lbl: Label
var _subtitle_lbl: Label
var _tween: Tween = null
var _ring_angle: float = 0.0

const RING_ROTATE_SPEED: float = 1.15


func _init() -> void:
	text = ""
	flat = true
	clip_contents = false
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb := StyleBoxEmpty.new()
	for state_name in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state_name, empty_sb)
	_build_internal_ui()


func _ready() -> void:
	set_process(false)
	resized.connect(_on_resized)
	visibility_changed.connect(_sync_process_state)
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_on_hover_changed.bind(true))
	focus_exited.connect(_on_hover_changed.bind(false))
	button_down.connect(_on_pressed_changed.bind(true))
	button_up.connect(_on_pressed_changed.bind(false))
	_update_circle_geometry()
	_apply_visual_state()
	call_deferred("_on_resized")


func _process(delta: float) -> void:
	if not is_selected or not is_visible_in_tree():
		set_process(false)
		return
	_ring_angle = fmod(_ring_angle + delta * RING_ROTATE_SPEED, TAU)
	queue_redraw()


func setup(p_title: String, p_subtitle: String, p_icon: Texture2D, p_accent: Color, p_circle_diameter: float = 124.0) -> void:
	accent_color = p_accent
	circle_diameter = p_circle_diameter
	if _icon_rect:
		_icon_rect.texture = p_icon
		_icon_rect.visible = (p_icon != null)
	if _title_lbl:
		_title_lbl.text = p_title
		_title_lbl.visible = not p_title.is_empty()
	if _subtitle_lbl:
		_subtitle_lbl.text = p_subtitle
		_subtitle_lbl.visible = not p_subtitle.is_empty()
	_update_circle_geometry()
	_apply_visual_state()


func set_overlay_texture(p_overlay: Texture2D) -> void:
	if _overlay_rect:
		_overlay_rect.texture = p_overlay
		_overlay_rect.visible = (p_overlay != null)
	_apply_visual_state()


func _build_internal_ui() -> void:
	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 8)
	_margin.add_theme_constant_override("margin_right", 8)
	_margin.add_theme_constant_override("margin_top", 8)
	_margin.add_theme_constant_override("margin_bottom", 8)
	add_child(_margin)

	_vb = VBoxContainer.new()
	_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vb.add_theme_constant_override("separation", 6)
	_margin.add_child(_vb)

	_circle_holder = Control.new()
	_circle_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circle_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_circle_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_circle_holder.resized.connect(queue_redraw)
	_vb.add_child(_circle_holder)

	_circle_clip = Panel.new()
	_circle_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circle_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var clip_sb := StyleBoxFlat.new()
	clip_sb.bg_color = UI.BG_MAIN
	clip_sb.set_corner_radius_all(999)
	_circle_clip.add_theme_stylebox_override("panel", clip_sb)
	_circle_holder.add_child(_circle_clip)

	_icon_rect = TextureRect.new()
	_icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circle_clip.add_child(_icon_rect)

	_overlay_rect = TextureRect.new()
	_overlay_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_rect.visible = false
	_circle_clip.add_child(_overlay_rect)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", _FONT_BOLD)
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vb.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_lbl.add_theme_font_override("font", _FONT_REG)
	_subtitle_lbl.add_theme_font_size_override("font_size", 14)
	_subtitle_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_lbl.visible = false
	_vb.add_child(_subtitle_lbl)


func _update_circle_geometry() -> void:
	var pad := 24.0
	if _circle_holder:
		_circle_holder.custom_minimum_size = Vector2(circle_diameter + pad, circle_diameter + pad)
	if _circle_clip:
		_circle_clip.size = Vector2(circle_diameter, circle_diameter)
		_circle_clip.position = Vector2(pad * 0.5, pad * 0.5)
	var has_sub := _subtitle_lbl != null and _subtitle_lbl.visible
	var extra_h := 74.0 if has_sub else 56.0
	custom_minimum_size = Vector2(circle_diameter + 48.0, circle_diameter + extra_h)


func _sync_process_state() -> void:
	set_process(is_selected and is_inside_tree() and is_visible_in_tree())


func _apply_visual_state() -> void:
	var hovered := is_hovered() or has_focus()
	if _icon_rect:
		if is_selected:
			_icon_rect.modulate = Color.WHITE
		elif hovered:
			_icon_rect.modulate = Color(0.88, 0.90, 0.94, 0.94)
		else:
			_icon_rect.modulate = Color(0.55, 0.58, 0.64, 0.72)

	if _overlay_rect:
		if is_selected:
			_overlay_rect.modulate = Color.WHITE
		elif hovered:
			_overlay_rect.modulate = Color(0.92, 0.96, 1.0, 0.95)
		else:
			_overlay_rect.modulate = Color(0.75, 0.85, 0.95, 0.78)

	if _title_lbl:
		if is_selected:
			_title_lbl.add_theme_color_override("font_color", accent_color)
		elif hovered:
			_title_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		else:
			_title_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)

	if _subtitle_lbl:
		_subtitle_lbl.add_theme_color_override(
			"font_color",
			Color(UI.TEXT_PRIMARY, 0.90) if is_selected else Color(UI.TEXT_SECONDARY, 0.75)
		)

	_sync_process_state()
	queue_redraw()


func _draw() -> void:
	if not _margin or not _vb or not _circle_holder or not _circle_clip:
		return
	var center := _margin.position + _vb.position + _circle_holder.position + _circle_clip.position + _circle_clip.size * 0.5
	if _circle_clip.size.x <= 1.0:
		center = Vector2(size.x * 0.5, 20.0 + circle_diameter * 0.5)
	var radius := circle_diameter * 0.5
	var hovered := is_hovered() or has_focus()

	if is_selected:
		# Постоянное выделение: мягкое свечение, базовое кольцо и вращающийся сегментированный контур
		draw_arc(center, radius + 6.0, 0.0, TAU, 64, Color(accent_color, 0.20), 6.0, true)
		draw_arc(center, radius + 1.5, 0.0, TAU, 64, accent_color, 3.0, true)
		var seg_span := deg_to_rad(46.0)
		var outer_seg_span := deg_to_rad(22.0)
		for i in range(4):
			var a0 := _ring_angle + float(i) * (TAU * 0.25)
			draw_arc(center, radius + 6.5, a0, a0 + seg_span, 20, Color.WHITE.lerp(accent_color, 0.35), 2.5, true)
			var tip_dir := Vector2.from_angle(a0 + seg_span)
			draw_line(center + tip_dir * (radius + 4.5), center + tip_dir * (radius + 10.5), accent_color, 2.2, true)
			var b0 := -_ring_angle * 0.65 + float(i) * (TAU * 0.25) + deg_to_rad(18.0)
			draw_arc(center, radius + 10.5, b0, b0 + outer_seg_span, 12, Color(accent_color, 0.65), 1.8, true)
	else:
		var border_col := UI.BORDER_HOVER if hovered else UI.BORDER_DEFAULT
		draw_arc(center, radius + 1.0, 0.0, TAU, 64, border_col, 2.0, true)
		if hovered:
			draw_arc(center, radius + 4.5, 0.0, TAU, 64, Color(accent_color, 0.30), 2.5, true)


func _on_resized() -> void:
	pivot_offset = size * 0.5
	queue_redraw()


func _animate_scale(target: float, duration: float) -> void:
	if not is_inside_tree():
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	pivot_offset = size * 0.5
	_tween = create_tween()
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
