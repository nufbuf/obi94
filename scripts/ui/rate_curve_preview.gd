## Кастомный Control для отрисовки симметричных кривых рейтов (-100%..+100%).
## Принимает 3 RateAxisConfig и рисует их кривые в стиле Acid Volt.
extends Control

const RateMathScript = preload("res://scripts/core/rate_math.gd")
const RateAxisConfigScript = preload("res://scripts/resources/rate_axis_config.gd")

const X_MIN: float = -1.0
const X_MAX: float = 1.0

# Три оси (устанавливаются снаружи)
var roll_cfg: RateAxisConfigScript = null
var pitch_cfg: RateAxisConfigScript = null
var yaw_cfg: RateAxisConfigScript = null
var stick_deadband: float = 0.08
var rate_type: int = RateMathScript.RATE_TYPE_BETAFLIGHT

# Живое отклонение стиков (-1.0..1.0)
var live_roll_input: float = 0.0
var live_pitch_input: float = 0.0
var live_yaw_input: float = 0.0
var live_stick_input: float = 0.0 # Совместимость с предыдущим API (дублирует Roll)

var _redraw_count: int = 0
var _pad_l: float = 48.0
var _pad_b: float = 28.0
var _pad_t: float = 24.0
var _pad_r: float = 14.0


func set_configs(roll: RateAxisConfigScript, pitch: RateAxisConfigScript, yaw: RateAxisConfigScript, deadband: float = 0.08, p_rate_type: int = RateMathScript.RATE_TYPE_BETAFLIGHT) -> void:
	roll_cfg = roll
	pitch_cfg = pitch
	yaw_cfg = yaw
	stick_deadband = deadband
	rate_type = p_rate_type
	if is_inside_tree() and not is_visible_in_tree():
		return
	_request_redraw()


func set_live_stick(val: float) -> void:
	set_live_sticks(val, live_pitch_input, live_yaw_input)


func set_live_sticks(roll_val: float, pitch_val: float, yaw_val: float) -> void:
	var r: float = clampf(roll_val, X_MIN, X_MAX)
	var p: float = clampf(pitch_val, X_MIN, X_MAX)
	var y: float = clampf(yaw_val, X_MIN, X_MAX)
	var changed: bool = (
		absf(r - live_roll_input) > 0.002
		or absf(p - live_pitch_input) > 0.002
		or absf(y - live_yaw_input) > 0.002
	)
	live_roll_input = r
	live_pitch_input = p
	live_yaw_input = y
	live_stick_input = r
	if not changed:
		return
	if is_inside_tree() and not is_visible_in_tree():
		return
	_request_redraw()


func _request_redraw() -> void:
	_redraw_count += 1
	queue_redraw()


func get_max_display_rate() -> float:
	var max_rate_display: float = 0.0
	if roll_cfg != null:
		max_rate_display = maxf(max_rate_display, roll_cfg.get_max_rate_for_type(rate_type))
	if pitch_cfg != null:
		max_rate_display = maxf(max_rate_display, pitch_cfg.get_max_rate_for_type(rate_type))
	if yaw_cfg != null:
		max_rate_display = maxf(max_rate_display, yaw_cfg.get_max_rate_for_type(rate_type))
	if max_rate_display < 50.0:
		max_rate_display = 1000.0
	return max_rate_display


func map_point_to_plot(stick_x: float, rate_y: float, max_rate: float) -> Vector2:
	var w: float = maxf(size.x, 120.0)
	var h: float = maxf(size.y, 120.0)
	var plot_w: float = maxf(w - _pad_l - _pad_r, 1.0)
	var plot_h: float = maxf(h - _pad_t - _pad_b, 1.0)
	var nx: float = (clampf(stick_x, X_MIN, X_MAX) - X_MIN) / (X_MAX - X_MIN)
	var safe_max: float = maxf(max_rate, 1.0)
	var ny: float = clampf(rate_y / safe_max, -1.0, 1.0)
	var px: float = _pad_l + nx * plot_w
	var py: float = _pad_t + (0.5 - 0.5 * ny) * plot_h
	return Vector2(px, py)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0 or h < 10.0:
		return

	var plot_x: float = _pad_l
	var plot_y: float = _pad_t
	var plot_w: float = w - _pad_l - _pad_r
	var plot_h: float = h - _pad_t - _pad_b
	if plot_w <= 2.0 or plot_h <= 2.0:
		return

	# Фон графика
	draw_rect(Rect2(0.0, 0.0, w, h), UI.BG_MAIN)
	draw_rect(Rect2(plot_x, plot_y, plot_w, plot_h), UI.BG_PANEL)

	var max_rate_display: float = get_max_display_rate()
	var y_step_val: float = 200.0
	if max_rate_display <= 400.0:
		y_step_val = 100.0
	elif max_rate_display <= 900.0:
		y_step_val = 200.0
	elif max_rate_display <= 1400.0:
		y_step_val = 300.0
	else:
		y_step_val = 500.0

	var font: Font = ThemeDB.fallback_font
	var font_size: int = 10
	var col_grid := Color(UI.BORDER_DEFAULT, 0.35)
	var col_center := Color(UI.BORDER_HOVER, 0.55)

	# Горизонтальные линии сетки (симметрично -max..0..+max)
	var center_y: float = plot_y + plot_h * 0.5
	draw_line(Vector2(plot_x, center_y), Vector2(plot_x + plot_w, center_y), col_center, 1.2)
	draw_string(font, Vector2(4.0, center_y + 4.0), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)

	var y_rate: float = y_step_val
	while y_rate <= max_rate_display + 1.0:
		var frac_y: float = clampf(y_rate / max_rate_display, 0.0, 1.0)
		var fy_pos: float = center_y - frac_y * (plot_h * 0.5)
		var fy_neg: float = center_y + frac_y * (plot_h * 0.5)
		draw_line(Vector2(plot_x, fy_pos), Vector2(plot_x + plot_w, fy_pos), col_grid, 1.0)
		draw_line(Vector2(plot_x, fy_neg), Vector2(plot_x + plot_w, fy_neg), col_grid, 1.0)
		draw_string(font, Vector2(4.0, fy_pos + 4.0), "+%d" % int(round(y_rate)), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)
		draw_string(font, Vector2(4.0, fy_neg + 4.0), "-%d" % int(round(y_rate)), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)
		y_rate += y_step_val

	# Вертикальные линии сетки (-100%, -50%, 0%, +50%, +100%)
	var x_ticks: Array[float] = [-1.0, -0.5, 0.0, 0.5, 1.0]
	var x_labels: Array[String] = ["-100%", "-50%", "0%", "+50%", "+100%"]
	for i in range(x_ticks.size()):
		var nx: float = (x_ticks[i] - X_MIN) / (X_MAX - X_MIN)
		var fx: float = plot_x + nx * plot_w
		var is_zero: bool = is_zero_approx(x_ticks[i])
		draw_line(Vector2(fx, plot_y), Vector2(fx, plot_y + plot_h), col_center if is_zero else col_grid, 1.2 if is_zero else 1.0)
		var lbl_x: float = fx - 14.0
		if i == 0:
			lbl_x = fx
		elif i == x_ticks.size() - 1:
			lbl_x = fx - 32.0
		draw_string(font, Vector2(lbl_x, plot_y + plot_h + 16.0), x_labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)

	# Подпись "°/s" и компактная легенда
	draw_string(font, Vector2(4.0, 14.0), "°/s", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)
	_draw_legend(font, font_size, w)

	# Кривые Roll / Pitch / Yaw (в обоих квадрантах без abs)
	const STEPS: int = 120
	_draw_curve(roll_cfg, UI.AXIS_ROLL, max_rate_display, STEPS)
	_draw_curve(pitch_cfg, UI.AXIS_PITCH, max_rate_display, STEPS)
	_draw_curve(yaw_cfg, UI.AXIS_YAW, max_rate_display, STEPS)

	# Живые точки отклонения стиков
	_draw_live_marker(roll_cfg, live_roll_input, UI.AXIS_ROLL, max_rate_display)
	_draw_live_marker(pitch_cfg, live_pitch_input, UI.AXIS_PITCH, max_rate_display)
	_draw_live_marker(yaw_cfg, live_yaw_input, UI.AXIS_YAW, max_rate_display)

	# Рамка графика
	draw_rect(Rect2(plot_x, plot_y, plot_w, plot_h), UI.BORDER_DEFAULT, false, 1.5)


func _draw_legend(font: Font, font_size: int, total_w: float) -> void:
	var items: Array[Array] = [
		["Roll", UI.AXIS_ROLL],
		["Pitch", UI.AXIS_PITCH],
		["Yaw", UI.AXIS_YAW],
	]
	var rx: float = total_w - _pad_r - 168.0
	var ly: float = 13.0
	for item in items:
		var col: Color = item[1] as Color
		var txt: String = str(item[0])
		draw_rect(Rect2(rx, ly - 7.0, 10.0, 4.0), col)
		draw_string(font, Vector2(rx + 14.0, ly), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_PRIMARY)
		rx += 56.0


func _draw_curve(cfg: RateAxisConfigScript, color: Color, max_rate: float, steps: int) -> void:
	if cfg == null:
		return
	var pts := PackedVector2Array()
	pts.resize(steps + 1)
	for i in range(steps + 1):
		var t: float = lerpf(X_MIN, X_MAX, float(i) / float(steps))
		var rate: float = RateMathScript.evaluate_axis_typed(t, cfg, stick_deadband, rate_type)
		pts[i] = map_point_to_plot(t, rate, max_rate)
	draw_polyline(pts, color, 2.2, true)


func _draw_live_marker(cfg: RateAxisConfigScript, stick_val: float, color: Color, max_rate: float) -> void:
	if cfg == null or absf(stick_val) <= 0.01:
		return
	var rate_val: float = RateMathScript.evaluate_axis_typed(stick_val, cfg, stick_deadband, rate_type)
	var pt: Vector2 = map_point_to_plot(stick_val, rate_val, max_rate)
	draw_circle(pt, 6.5, UI.BG_MAIN)
	draw_circle(pt, 4.5, color)
