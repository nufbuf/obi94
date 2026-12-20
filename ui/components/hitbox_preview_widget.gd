class_name HitboxPreviewWidget
extends PanelContainer
## Визуальный виджет настройки радиуса касания игрок-игрок («дрон внутри шара хитбокса»).

signal radius_changed(new_radius: float)

const GameRulesScript = preload("res://autoload/game_rules.gd")

class _HitboxSphereCanvas extends Control:
	var radius_m: float = GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT

	func set_radius(val: float) -> void:
		if not is_equal_approx(radius_m, val):
			radius_m = val
			queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 2.0 or h <= 2.0:
			return
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, UI.BG_MAIN, true)
		draw_rect(rect, UI.BORDER_DEFAULT, false, 1.5)

		var center: Vector2 = size * 0.5
		var half: float = minf(w, h) * 0.5
		var max_sphere_r: float = maxf(8.0, half - 5.0)
		var drone_r: float = half * 0.21
		var min_sphere_r: float = drone_r * 1.28

		# Справочная сетка: крест и внешняя граница максимума (3.0 м)
		draw_line(Vector2(center.x, 4.0), Vector2(center.x, h - 4.0), Color(UI.ACCENT_SECONDARY, 0.10), 1.0)
		draw_line(Vector2(4.0, center.y), Vector2(w - 4.0, center.y), Color(UI.ACCENT_SECONDARY, 0.10), 1.0)
		draw_arc(center, max_sphere_r, 0.0, TAU, 48, Color(UI.ACCENT_SECONDARY, 0.14), 1.0, true)

		# Пунктирный ориентир стандартного радиуса 1.5 м (если текущее значение отличается)
		var t_std: float = (GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT - GameRulesScript.PLAYER_TOUCH_RADIUS_MIN) / (GameRulesScript.PLAYER_TOUCH_RADIUS_MAX - GameRulesScript.PLAYER_TOUCH_RADIUS_MIN)
		var std_r: float = lerpf(min_sphere_r, max_sphere_r, t_std)
		if absf(radius_m - GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT) >= 0.05:
			var seg_count: int = 24
			var seg_step: float = TAU / float(seg_count)
			for i in range(seg_count):
				var a0: float = float(i) * seg_step
				draw_arc(center, std_r, a0, a0 + seg_step * 0.48, 3, Color(UI.TEXT_SECONDARY, 0.30), 1.0, true)

		# Масштабируемый шар хитбокса вокруг дрона
		var t: float = clampf(
			(radius_m - GameRulesScript.PLAYER_TOUCH_RADIUS_MIN) / (GameRulesScript.PLAYER_TOUCH_RADIUS_MAX - GameRulesScript.PLAYER_TOUCH_RADIUS_MIN),
			0.0,
			1.0
		)
		var sphere_r: float = lerpf(min_sphere_r, max_sphere_r, t)
		draw_circle(center, sphere_r, Color(UI.ACCENT_PRIMARY, 0.13))
		draw_circle(center, sphere_r * 0.72, Color(UI.ACCENT_PRIMARY, 0.06))
		# Блик объёмной сферы (верхне-левая дуга)
		draw_arc(
			center + Vector2(-sphere_r * 0.12, -sphere_r * 0.12),
			sphere_r * 0.70,
			deg_to_rad(202.0),
			deg_to_rad(258.0),
			14,
			Color(1.0, 1.0, 1.0, 0.30),
			1.5,
			true
		)
		# Чёткий контур сферы хитбокса
		draw_arc(center, sphere_r, 0.0, TAU, 48, UI.ACCENT_PRIMARY, 2.0, true)

		# Луч радиуса от центра дрона до стенки шара
		var edge_pt: Vector2 = center + Vector2(sphere_r, 0.0)
		draw_line(center, edge_pt, Color(UI.ACCENT_PRIMARY, 0.60), 1.0, true)
		draw_line(edge_pt + Vector2(0.0, -3.0), edge_pt + Vector2(0.0, 3.0), Color(UI.ACCENT_PRIMARY, 0.80), 1.5, true)

		# Силуэт FPV-квадрокоптера в центре (вид сверху)
		var arm_len: float = drone_r * 0.78
		var prop_r: float = maxf(2.4, drone_r * 0.36)
		var arm_angles: Array[float] = [45.0, 135.0, 225.0, 315.0]
		for deg in arm_angles:
			var dir := Vector2.from_angle(deg_to_rad(deg))
			var tip: Vector2 = center + dir * arm_len
			draw_line(center, tip, UI.ACCENT_SECONDARY, 2.0, true)
			draw_circle(tip, prop_r, Color(0.11, 0.12, 0.15, 0.90))
			draw_arc(tip, prop_r, 0.0, TAU, 18, Color(UI.TEXT_PRIMARY, 0.85), 1.2, true)

		var body_size := Vector2(drone_r * 0.44, drone_r * 0.74)
		var body_rect := Rect2(center - body_size * 0.5, body_size)
		draw_rect(body_rect, Color(0.16, 0.17, 0.21, 1.0), true)
		draw_rect(body_rect, UI.TEXT_PRIMARY, false, 1.2)

		# Носовая FPV-камера (сверху)
		var cam_pos: Vector2 = center + Vector2(0.0, -drone_r * 0.36)
		draw_circle(cam_pos, maxf(1.8, drone_r * 0.16), UI.ACCENT_PRIMARY)

var _radius: float = GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT
var _editable: bool = true
var _compact: bool = false
var _built: bool = false

var _canvas: _HitboxSphereCanvas
var _panel_sb: ChamferStyleBox
var _value_lbl: Label
var _badge_lbl: Label
var _host_hint_lbl: Label
var _slider: HSlider

func _ready() -> void:
	_ensure_built()
	_sync_ui()

func setup(initial_radius: float = GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT, compact: bool = false) -> void:
	_radius = GameRulesScript.clamp_player_touch_radius(initial_radius)
	_compact = compact
	_ensure_built()
	_apply_size_mode()
	_sync_ui()

func set_radius_no_signal(val: float) -> void:
	_radius = GameRulesScript.clamp_player_touch_radius(val)
	_ensure_built()
	_sync_ui()

func get_radius() -> float:
	return _radius

func set_editable(can_edit: bool) -> void:
	_editable = can_edit
	_ensure_built()
	_sync_editable()

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb := ChamferStyleBox.new()
	sb.cut_size = UI.CUT_SM
	sb.border_width = 1.5
	sb.fill_color = UI.BG_PANEL_ALT
	sb.border_color = UI.BORDER_DEFAULT
	sb.content_margin_left = UI.SPACE_16
	sb.content_margin_right = UI.SPACE_16
	sb.content_margin_top = UI.SPACE_8
	sb.content_margin_bottom = UI.SPACE_8
	_panel_sb = sb
	add_theme_stylebox_override("panel", sb)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", UI.SPACE_16)
	root_hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(root_hbox)

	_canvas = _HitboxSphereCanvas.new()
	_canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_canvas.tooltip_text = tr("Schematic top-down view: your drone inside the touch sphere")
	root_hbox.add_child(_canvas)

	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_vbox.add_theme_constant_override("separation", UI.SPACE_4)
	root_hbox.add_child(right_vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", UI.SPACE_8)
	right_vbox.add_child(header_row)

	var title_lbl := Label.new()
	title_lbl.text = tr("Player touch hitbox:")
	header_row.add_child(title_lbl)

	_value_lbl = Label.new()
	_value_lbl.theme_type_variation = &"LabelValue"
	_value_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	header_row.add_child(_value_lbl)

	_badge_lbl = Label.new()
	_badge_lbl.text = tr("(default)")
	_badge_lbl.theme_type_variation = &"LabelCaption"
	_badge_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	header_row.add_child(_badge_lbl)

	var hdr_spacer := Control.new()
	hdr_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(hdr_spacer)

	_host_hint_lbl = Label.new()
	_host_hint_lbl.text = tr("Set by host")
	_host_hint_lbl.theme_type_variation = &"LabelCaption"
	_host_hint_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_host_hint_lbl.visible = false
	header_row.add_child(_host_hint_lbl)

	_slider = HSlider.new()
	_slider.theme_type_variation = &"HSliderDefault"
	_slider.min_value = GameRulesScript.PLAYER_TOUCH_RADIUS_MIN
	_slider.max_value = GameRulesScript.PLAYER_TOUCH_RADIUS_MAX
	_slider.step = GameRulesScript.PLAYER_TOUCH_RADIUS_STEP
	_slider.custom_minimum_size = Vector2(220, 28)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.tooltip_text = tr("Drone-to-drone touch radius (ball steal/knock in Football and touch in Duel). Free ball pickup is always 1.5 m.")
	_slider.value_changed.connect(_on_slider_value_changed)
	right_vbox.add_child(_slider)

	var scale_row := HBoxContainer.new()
	right_vbox.add_child(scale_row)

	var min_lbl := Label.new()
	min_lbl.text = tr("%.1f m") % GameRulesScript.PLAYER_TOUCH_RADIUS_MIN
	min_lbl.theme_type_variation = &"LabelCaption"
	min_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	min_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_row.add_child(min_lbl)

	var mid_lbl := Label.new()
	mid_lbl.text = tr("1.5 m (default) • free ball: 1.5 m")
	mid_lbl.theme_type_variation = &"LabelCaption"
	mid_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	mid_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_row.add_child(mid_lbl)

	var max_lbl := Label.new()
	max_lbl.text = tr("%.1f m") % GameRulesScript.PLAYER_TOUCH_RADIUS_MAX
	max_lbl.theme_type_variation = &"LabelCaption"
	max_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	max_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	max_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_row.add_child(max_lbl)

	_apply_size_mode()
	_sync_editable()

func _apply_size_mode() -> void:
	if _panel_sb != null:
		var m_v: float = 4.0 if _compact else float(UI.SPACE_8)
		_panel_sb.content_margin_top = m_v
		_panel_sb.content_margin_bottom = m_v
	if _slider != null:
		_slider.custom_minimum_size = Vector2(220, 22 if _compact else 28)
	if _canvas == null:
		return
	var side: float = 60.0 if _compact else 92.0
	_canvas.custom_minimum_size = Vector2(side, side)
	_canvas.queue_redraw()

func _sync_ui() -> void:
	if _slider != null:
		_slider.set_value_no_signal(_radius)
	if _value_lbl != null:
		_value_lbl.text = tr("%.1f m") % _radius
	if _badge_lbl != null:
		_badge_lbl.visible = is_equal_approx(_radius, GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT)
	if _canvas != null:
		_canvas.set_radius(_radius)

func _sync_editable() -> void:
	if _slider != null:
		_slider.editable = _editable
		_slider.modulate = Color(1.0, 1.0, 1.0, 1.0) if _editable else Color(0.85, 0.85, 0.85, 0.72)
	if _host_hint_lbl != null:
		_host_hint_lbl.visible = not _editable

func _on_slider_value_changed(val: float) -> void:
	_radius = GameRulesScript.clamp_player_touch_radius(val)
	_sync_ui()
	radius_changed.emit(_radius)
