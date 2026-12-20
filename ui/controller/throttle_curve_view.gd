class_name ThrottleCurveView
extends RefCounted

# ==============================================================================
# ThrottleCurveView: математика и отрисовка кривой газа Betaflight Throttle Curve
# ==============================================================================

const FlightModel = preload("res://core/flight_model.gd")


class ThrottleCurveControl extends Control:
	var _get_params_callable: Callable
	var _live_throttle: float = 0.0
	var _has_live_input: bool = false
	var _redraw_count: int = 0

	func set_live_throttle(val: float) -> void:
		var clamped: float = clampf(val, 0.0, 1.0)
		var changed: bool = (not _has_live_input) or absf(clamped - _live_throttle) > 0.002
		_live_throttle = clamped
		_has_live_input = true
		if not changed:
			return
		if is_inside_tree() and not is_visible_in_tree():
			return
		_redraw_count += 1
		queue_redraw()

	func refresh_curve() -> void:
		if is_inside_tree() and not is_visible_in_tree():
			return
		_redraw_count += 1
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return

		var pad_l: float = 36.0
		var pad_b: float = 24.0
		var pad_t: float = 12.0
		var pad_r: float = 12.0
		var pw: float = w - pad_l - pad_r
		var ph: float = h - pad_t - pad_b
		if pw <= 2.0 or ph <= 2.0:
			return

		# Фон графика в палитре Acid Volt
		draw_rect(Rect2(0.0, 0.0, w, h), UI.BG_MAIN)
		draw_rect(Rect2(pad_l, pad_t, pw, ph), UI.BG_PANEL)

		var font: Font = ThemeDB.fallback_font
		var font_size: int = 9
		var col_axis := Color(UI.BORDER_HOVER, 0.55)
		var col_grid := Color(UI.BORDER_DEFAULT, 0.35)

		# Диагональ линейного газа для ориентира
		draw_line(Vector2(pad_l, pad_t + ph), Vector2(pad_l + pw, pad_t), Color(UI.BORDER_DEFAULT, 0.35), 1.0)

		# Сетка делений 0%, 25%, 50%, 75%, 100%
		for i in range(5):
			var frac: float = float(i) / 4.0
			var y_pos: float = pad_t + ph - frac * ph
			var x_pos: float = pad_l + frac * pw
			draw_line(Vector2(pad_l, y_pos), Vector2(pad_l + pw, y_pos), col_axis if i == 0 else col_grid, 1.0)
			draw_line(Vector2(x_pos, pad_t), Vector2(x_pos, pad_t + ph), col_axis if i == 0 else col_grid, 1.0)
			if i == 0 or i == 2 or i == 4:
				var lbl: String = "%d%%" % int(round(frac * 100.0))
				draw_string(font, Vector2(4.0, y_pos + 3.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)
				var x_lbl_offset: float = 0.0 if i == 0 else (-22.0 if i == 4 else -10.0)
				draw_string(font, Vector2(x_pos + x_lbl_offset, pad_t + ph + 14.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UI.TEXT_SECONDARY)

		# Получение параметров: [start, end, mid, expo, idle]
		var params: Array = _get_params_callable.call() if _get_params_callable.is_valid() else [0.0, 100.0, 50.0, 0.0, 0.04]
		var t_start: float = float(params[0])
		var t_end: float = float(params[1])
		var t_mid: float = float(params[2])
		var t_expo: float = float(params[3])
		var t_idle: float = float(params[4])

		var steps: int = 80
		var pts := PackedVector2Array()
		pts.resize(steps + 1)
		for s in range(steps + 1):
			var stick_frac: float = float(s) / float(steps)
			var out_val: float = FlightModel.evaluate_throttle_output(
				stick_frac,
				t_start / 100.0,
				t_end / 100.0,
				t_mid / 100.0,
				t_expo / 100.0,
				t_idle
			)
			pts[s] = Vector2(pad_l + stick_frac * pw, pad_t + ph - clampf(out_val, 0.0, 1.0) * ph)
		draw_polyline(pts, UI.AXIS_THROTTLE, 2.4, true)

		# Живая точка текущего газа
		if _has_live_input:
			var live_out: float = FlightModel.evaluate_throttle_output(
				_live_throttle,
				t_start / 100.0,
				t_end / 100.0,
				t_mid / 100.0,
				t_expo / 100.0,
				t_idle
			)
			var lx: float = pad_l + _live_throttle * pw
			var ly: float = pad_t + ph - clampf(live_out, 0.0, 1.0) * ph
			draw_line(Vector2(lx, pad_t), Vector2(lx, pad_t + ph), Color(UI.AXIS_THROTTLE, 0.35), 1.0)
			draw_circle(Vector2(lx, ly), 6.5, UI.BG_MAIN)
			draw_circle(Vector2(lx, ly), 4.5, UI.AXIS_THROTTLE)

		draw_rect(Rect2(pad_l, pad_t, pw, ph), UI.BORDER_DEFAULT, false, 1.5)


## Расчет выходного значения кривой газа Betaflight
static func calculate_throttle(stick: float, start_val: float, end_val: float, mid_val: float, expo_val: float) -> float:
	return FlightModel.evaluate_throttle_output(
		stick,
		start_val / 100.0,
		end_val / 100.0,
		mid_val / 100.0,
		expo_val / 100.0,
		0.0
	)


## Создание элемента интерфейса с отрисовкой графика
static func create_preview(get_params_callable: Callable) -> Control:
	var c := ThrottleCurveControl.new()
	c._get_params_callable = get_params_callable
	return c
