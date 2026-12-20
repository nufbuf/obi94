@tool
class_name StickVisualizer
extends Control

const AxisNormalizerScript = preload("res://scripts/input/axis_normalizer.gd")

# Stick positions from -1.0 to 1.0 (X: Left/Right, Y: Up/Down where UP is positive 1.0)
var left_stick: Vector2 = Vector2.ZERO
var right_stick: Vector2 = Vector2.ZERO

# Highlight: 0 = None, 1 = Left Stick, 2 = Right Stick
var highlight_stick: int = 0
var highlight_dir: Vector2 = Vector2.ZERO
var highlight_label: String = ""

var stick_mode: int = AxisNormalizerScript.MODE_2
var range_mode_enabled: bool = false
var _range_bounds: Dictionary = {}

var _pulse_time: float = 0.0

const TRAIL_LIFETIME: float = 1.2
const TRAIL_MAX_POINTS: int = 150
var _trail_time: float = 0.0
var _trail_left: Array = []
var _trail_right: Array = []

func _ready() -> void:
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func _on_visibility_changed() -> void:
	var active: bool = is_inside_tree() and is_visible_in_tree()
	set_process(active)
	if not active:
		_trail_left.clear()
		_trail_right.clear()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_trail_left.clear()
		_trail_right.clear()
		set_process(false)
		return
	_trail_time += delta
	_prune_trail(_trail_left)
	_prune_trail(_trail_right)
	if highlight_stick != 0 or range_mode_enabled:
		_pulse_time += delta * 5.0
	if highlight_stick != 0 or range_mode_enabled or not _trail_left.is_empty() or not _trail_right.is_empty():
		queue_redraw()

func set_stick_positions(left: Vector2, right: Vector2) -> void:
	left_stick = left
	right_stick = right
	if not is_visible_in_tree():
		return
	_push_trail(_trail_left, left)
	_push_trail(_trail_right, right)
	queue_redraw()

func _push_trail(trail: Array, v: Vector2) -> void:
	if v.length() > 1.0:
		v = v.normalized()
	if not trail.is_empty():
		var last: Vector3 = trail[trail.size() - 1]
		if Vector2(last.x, last.y).distance_to(v) < 0.004:
			return
	trail.append(Vector3(v.x, v.y, _trail_time))
	if trail.size() > TRAIL_MAX_POINTS:
		trail.pop_front()

func _prune_trail(trail: Array) -> void:
	while not trail.is_empty() and _trail_time - (trail[0] as Vector3).z > TRAIL_LIFETIME:
		trail.pop_front()

func set_highlight(stick_idx: int, dir: Vector2, text: String = "") -> void:
	highlight_stick = stick_idx
	highlight_dir = dir.normalized() if dir != Vector2.ZERO else Vector2.ZERO
	highlight_label = text
	_pulse_time = 0.0
	if is_visible_in_tree():
		queue_redraw()

func set_stick_mode(mode: int) -> void:
	stick_mode = AxisNormalizerScript.clamp_mode(mode)
	if is_visible_in_tree():
		queue_redraw()

func set_range_bounds(bounds: Dictionary) -> void:
	range_mode_enabled = true
	_range_bounds = bounds.duplicate(true)
	if is_visible_in_tree():
		queue_redraw()

func clear_range_bounds() -> void:
	range_mode_enabled = false
	_range_bounds.clear()
	if is_visible_in_tree():
		queue_redraw()

func _channel_meta(channel: String) -> Dictionary:
	match channel:
		"throttle":
			return {"label": "THR", "color": UI.AXIS_THROTTLE}
		"yaw":
			return {"label": "YAW", "color": UI.AXIS_YAW}
		"pitch":
			return {"label": "PIT", "color": UI.AXIS_PITCH}
		"roll":
			return {"label": "ROL", "color": UI.AXIS_ROLL}
	return {"label": "", "color": UI.TEXT_SECONDARY}

func _get_mode_axis_labels() -> Dictionary:
	var m: Dictionary = AxisNormalizerScript.get_mode_mapping(stick_mode)
	return {
		"left_x": _channel_meta(str(m.get("left_x", "yaw"))),
		"left_y": _channel_meta(str(m.get("left_y", "throttle"))),
		"right_x": _channel_meta(str(m.get("right_x", "roll"))),
		"right_y": _channel_meta(str(m.get("right_y", "pitch"))),
	}

func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var total_w: float = size.x
	var total_h: float = size.y
	var radius: float = clampf(minf(total_w * 0.21, total_h * 0.34), 28.0, 110.0)
	var left_center := Vector2(total_w * 0.28, total_h * 0.46)
	var right_center := Vector2(total_w * 0.72, total_h * 0.46)

	draw_gimbal(left_center, radius, left_stick, highlight_stick == 1, tr("LEFT STICK"), _trail_left, 1)
	draw_gimbal(right_center, radius, right_stick, highlight_stick == 2, tr("RIGHT STICK"), _trail_right, 2)

func draw_gimbal(center: Vector2, radius: float, stick_val: Vector2, is_highlighted: bool, title: String, trail: Array = [], stick_side: int = 0) -> void:
	var bg_color: Color = UI.BG_PANEL_ALT
	var frame_color: Color = UI.ACCENT_PRIMARY if is_highlighted else UI.BORDER_DEFAULT
	var hair_color: Color = Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.55)
	var center_circle_color: Color = Color(UI.TEXT_SECONDARY.r, UI.TEXT_SECONDARY.g, UI.TEXT_SECONDARY.b, 0.7)
	var stick_color: Color = UI.ACCENT_PRIMARY
	var font: Font = ThemeDB.fallback_font

	# 1. Подложка и корпус гимбала в стиле Acid Volt
	var box_rect := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
	draw_rect(box_rect, Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.65), true)
	draw_rect(box_rect, Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.45), false, 1.0)
	draw_circle(center, radius, bg_color)
	if is_highlighted:
		var ring_pulse: float = (sin(_pulse_time) + 1.0) * 0.5
		draw_arc(center, radius + 3.0 + ring_pulse * 2.0, 0.0, TAU, 64, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.28 + 0.25 * ring_pulse), 2.0, true)
	draw_arc(center, radius, 0.0, TAU, 64, frame_color, 2.5 if is_highlighted else 2.0, true)

	# 2. Тонкое перекрестие и засечки
	draw_line(center + Vector2(-radius + 4.0, 0.0), center + Vector2(radius - 4.0, 0.0), hair_color, 1.0, true)
	draw_line(center + Vector2(0.0, -radius + 4.0), center + Vector2(0.0, radius - 4.0), hair_color, 1.0, true)
	for frac: float in [0.5, -0.5]:
		draw_circle(center + Vector2(radius * frac, 0.0), 2.0, hair_color)
		draw_circle(center + Vector2(0.0, radius * frac), 2.0, hair_color)

	# 3. Кольцо центра
	draw_arc(center, radius * 0.13, 0.0, TAU, 32, center_circle_color, 1.6, true)

	# 3b. Подписи осей текущего Mode 1–4
	var axis_meta: Dictionary = _get_mode_axis_labels()
	var x_key: String = "left_x" if stick_side == 1 else ("right_x" if stick_side == 2 else "")
	var y_key: String = "left_y" if stick_side == 1 else ("right_y" if stick_side == 2 else "")
	if not y_key.is_empty():
		var ym: Dictionary = axis_meta.get(y_key, {})
		var y_lbl: String = str(ym.get("label", ""))
		var y_col: Color = ym.get("color", UI.TEXT_SECONDARY) as Color
		if not y_lbl.is_empty():
			var y_sz: Vector2 = font.get_string_size(y_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			draw_string(font, Vector2(center.x - y_sz.x * 0.5, center.y - radius - 6.0), y_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, y_col)
	if not x_key.is_empty():
		var xm: Dictionary = axis_meta.get(x_key, {})
		var x_lbl: String = str(xm.get("label", ""))
		var x_col: Color = xm.get("color", UI.TEXT_SECONDARY) as Color
		if not x_lbl.is_empty():
			draw_string(font, Vector2(center.x + radius + 6.0, center.y + 4.0), x_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, x_col)

	# 3c. Закрашивание измеренных границ хода на шаге STEP_RANGE
	if range_mode_enabled and stick_side in [1, 2] and not _range_bounds.is_empty():
		var bx_v: Variant = _range_bounds.get(x_key, Vector2.ZERO)
		var by_v: Variant = _range_bounds.get(y_key, Vector2.ZERO)
		var valid_dict: Dictionary = _range_bounds.get("valid", {})
		var vx: bool = bool(valid_dict.get(x_key, false))
		var vy: bool = bool(valid_dict.get(y_key, false))
		if bx_v is Vector2 and by_v is Vector2:
			var bx: Vector2 = bx_v as Vector2
			var by: Vector2 = by_v as Vector2
			var x0: float = clampf(minf(bx.x, bx.y), -1.0, 1.0)
			var x1: float = clampf(maxf(bx.x, bx.y), -1.0, 1.0)
			var y0: float = clampf(minf(by.x, by.y), -1.0, 1.0)
			var y1: float = clampf(maxf(by.x, by.y), -1.0, 1.0)

			var sweep_rect := Rect2(
				center.x + x0 * radius,
				center.y - y1 * radius,
				maxf(2.0, (x1 - x0) * radius),
				maxf(2.0, (y1 - y0) * radius)
			)
			var sweep_col: Color = UI.STATE_SUCCESS if (vx and vy) else UI.STATE_WARNING
			draw_rect(sweep_rect, Color(sweep_col.r, sweep_col.g, sweep_col.b, 0.20), true)
			draw_rect(sweep_rect, Color(sweep_col.r, sweep_col.g, sweep_col.b, 0.80), false, 1.8)

			var bar_x_col: Color = UI.STATE_SUCCESS if vx else UI.STATE_WARNING
			var bar_y_col: Color = UI.STATE_SUCCESS if vy else UI.STATE_WARNING
			var px0 := Vector2(center.x + x0 * radius, center.y)
			var px1 := Vector2(center.x + x1 * radius, center.y)
			draw_line(px0, px1, bar_x_col, 4.5, true)
			draw_line(px0 + Vector2(0.0, -5.0), px0 + Vector2(0.0, 5.0), bar_x_col, 2.0, true)
			draw_line(px1 + Vector2(0.0, -5.0), px1 + Vector2(0.0, 5.0), bar_x_col, 2.0, true)

			var py0 := Vector2(center.x, center.y - y0 * radius)
			var py1 := Vector2(center.x, center.y - y1 * radius)
			draw_line(py0, py1, bar_y_col, 4.5, true)
			draw_line(py0 + Vector2(-5.0, 0.0), py0 + Vector2(5.0, 0.0), bar_y_col, 2.0, true)
			draw_line(py1 + Vector2(-5.0, 0.0), py1 + Vector2(5.0, 0.0), bar_y_col, 2.0, true)

	# 4. Анимированная стрелка направления для текущего шага
	if is_highlighted and highlight_dir != Vector2.ZERO:
		var pulse: float = (sin(_pulse_time) + 1.0) * 0.5
		var phase: float = fmod(_pulse_time * 0.45, 1.0)
		var dir_screen := Vector2(highlight_dir.x, -highlight_dir.y).normalized()
		var perp := Vector2(-dir_screen.y, dir_screen.x)
		var start_pt: Vector2 = center + dir_screen * (radius * 0.18)
		var end_pt: Vector2 = center + dir_screen * (radius * 0.86 + pulse * 4.0)

		var glow_color: Color = UI.ACCENT_PRIMARY
		glow_color.a = 0.72 + pulse * 0.28
		draw_line(start_pt, end_pt, glow_color, 4.0, true)

		# Бегущий шеврон вдоль стрелки
		var chev_tip: Vector2 = center + dir_screen * (radius * lerpf(0.26, 0.78, phase))
		var chev_w: float = 8.0
		draw_polyline(PackedVector2Array([
			chev_tip - dir_screen * chev_w + perp * chev_w,
			chev_tip,
			chev_tip - dir_screen * chev_w - perp * chev_w,
		]), Color(UI.TEXT_PRIMARY.r, UI.TEXT_PRIMARY.g, UI.TEXT_PRIMARY.b, 0.9), 2.2, true)

		# Наконечник стрелки
		var arrow_size: float = 13.0 + pulse * 2.0
		var p1: Vector2 = end_pt
		var p2: Vector2 = end_pt - dir_screen * arrow_size + perp * (arrow_size * 0.6)
		var p3: Vector2 = end_pt - dir_screen * arrow_size - perp * (arrow_size * 0.6)
		draw_colored_polygon(PackedVector2Array([p1, p2, p3]), glow_color)

		if not highlight_label.is_empty():
			var tag_sz: Vector2 = font.get_string_size(highlight_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
			var tag_anchor: Vector2 = center + dir_screen * (radius * 0.54) + perp * (22.0 if absf(dir_screen.y) > 0.5 else 0.0)
			if absf(dir_screen.x) > 0.5:
				tag_anchor = center + dir_screen * (radius * 0.54) + Vector2(0.0, -22.0)
			var tag_rect := Rect2(tag_anchor - Vector2(tag_sz.x * 0.5 + 7.0, 10.0), Vector2(tag_sz.x + 14.0, 20.0))
			draw_rect(tag_rect, UI.ACCENT_PRIMARY, true)
			draw_string(font, Vector2(tag_rect.position.x + 7.0, tag_rect.position.y + 14.0), highlight_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.TEXT_ON_ACCENT)

	# 5. Положение стика и затухающий след
	var clamped_stick: Vector2 = stick_val
	if clamped_stick.length() > 1.0:
		clamped_stick = clamped_stick.normalized()

	var stick_screen_pos: Vector2 = center + Vector2(clamped_stick.x, -clamped_stick.y) * radius

	if trail.size() >= 2:
		for i: int in range(1, trail.size()):
			var pa: Vector3 = trail[i - 1]
			var pb: Vector3 = trail[i]
			var k: float = clampf(1.0 - (_trail_time - pb.z) / TRAIL_LIFETIME, 0.0, 1.0)
			if k <= 0.0:
				continue
			var sa: Vector2 = center + Vector2(pa.x, -pa.y) * radius
			var sb: Vector2 = center + Vector2(pb.x, -pb.y) * radius
			draw_line(sa, sb, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, k * 0.72), 1.0 + 2.2 * k, true)

	draw_circle(stick_screen_pos, radius * 0.14, Color(stick_color.r, stick_color.g, stick_color.b, 0.30))
	draw_circle(stick_screen_pos, radius * 0.095, stick_color)
	draw_arc(stick_screen_pos, radius * 0.095, 0.0, TAU, 24, UI.TEXT_PRIMARY, 1.6, true)

	# 6. Подпись стика под гимбалом
	var font_size: int = 13
	var title_size: Vector2 = font.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var text_pos := Vector2(center.x - title_size.x * 0.5, center.y + radius + 20.0)
	var title_col: Color = UI.ACCENT_PRIMARY if is_highlighted else UI.TEXT_SECONDARY
	draw_string(font, text_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, title_col)
