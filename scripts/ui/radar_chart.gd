class_name RadarChart extends Control

## Виджет 6-угольной диаграммы (радар-чарт) стиля игры с поддержкой пунктирного тренда и сравнения.

const AXIS_COUNT := 6
const RINGS := 4

const COLOR_GRID := Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.65)
const COLOR_AXIS := Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.85)
const COLOR_CUR_FILL := Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.22)
const COLOR_CUR_LINE := UI.ACCENT_PRIMARY
const COLOR_PREV_LINE := Color(UI.ACCENT_SECONDARY.r, UI.ACCENT_SECONDARY.g, UI.ACCENT_SECONDARY.b, 0.60)
const COLOR_CMP_FILL := Color(UI.STATE_WARNING.r, UI.STATE_WARNING.g, UI.STATE_WARNING.b, 0.16)
const COLOR_CMP_LINE := UI.STATE_WARNING

var labels: Array[String] = ["Axis 1", "Axis 2", "Axis 3", "Axis 4", "Axis 5", "Axis 6"]
var values: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var prev_values: Array[float] = []
var compare_values: Array[float] = []
var show_prev: bool = true
var show_compare: bool = false

func _ready() -> void:
	custom_minimum_size = Vector2(280, 240)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

func set_show_prev(enabled: bool) -> void:
	if show_prev == enabled:
		return
	show_prev = enabled
	queue_redraw()

func set_data(p_labels: Array[String], p_values: Array[float], p_prev_values: Array[float] = [], p_compare_values: Array[float] = []) -> void:
	if p_labels.size() >= AXIS_COUNT:
		labels = p_labels.slice(0, AXIS_COUNT)
	if p_values.size() >= AXIS_COUNT:
		values = p_values.slice(0, AXIS_COUNT)
	else:
		values = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	if p_prev_values.size() >= AXIS_COUNT:
		prev_values = p_prev_values.slice(0, AXIS_COUNT)
	else:
		prev_values.clear()
	if p_compare_values.size() >= AXIS_COUNT:
		compare_values = p_compare_values.slice(0, AXIS_COUNT)
	else:
		compare_values.clear()
	show_compare = not compare_values.is_empty()
	queue_redraw()

func _axis_dir(idx: int) -> Vector2:
	var angle: float = -PI * 0.5 + float(idx) * (TAU / float(AXIS_COUNT))
	return Vector2(cos(angle), sin(angle))

func _build_polygon(center: Vector2, radius: float, vals: Array[float]) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(AXIS_COUNT):
		var v: float = clampf(vals[i], 0.0, 100.0) / 100.0
		pts.append(center + _axis_dir(i) * (radius * v))
	return pts

func _has_nonzero(vals: Array[float]) -> bool:
	for v in vals:
		if v > 0.01:
			return true
	return false

func _draw_dashed_segment(a: Vector2, b: Vector2, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	var delta: Vector2 = b - a
	var dist: float = delta.length()
	if dist <= 0.5:
		return
	var dir: Vector2 = delta / dist
	var pos: float = 0.0
	while pos < dist:
		var end_pos: float = minf(pos + dash_len, dist)
		draw_line(a + dir * pos, a + dir * end_pos, color, width, true)
		pos += dash_len + gap_len

func _draw_dashed_polygon(pts: PackedVector2Array, color: Color, width: float, dash_len: float = 7.0, gap_len: float = 5.0) -> void:
	if pts.size() < 2:
		return
	for i in range(pts.size()):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		_draw_dashed_segment(a, b, color, width, dash_len, gap_len)

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 80.0 or h < 80.0:
		return

	var center := Vector2(w * 0.5, h * 0.5)
	var radius: float = maxf(40.0, minf(w * 0.34, h * 0.34))

	# Концентрические 6-угольники сетки
	for r_idx in range(1, RINGS + 1):
		var frac: float = float(r_idx) / float(RINGS)
		var ring_pts := PackedVector2Array()
		for i in range(AXIS_COUNT):
			ring_pts.append(center + _axis_dir(i) * (radius * frac))
		ring_pts.append(ring_pts[0])
		draw_polyline(ring_pts, COLOR_GRID, 1.5 if r_idx == RINGS else 1.0, true)

	# Оси из центра
	for i in range(AXIS_COUNT):
		draw_line(center, center + _axis_dir(i) * radius, COLOR_AXIS, 1.0, true)

	# Предыдущий период (пунктирный контур)
	if show_prev and prev_values.size() == AXIS_COUNT and _has_nonzero(prev_values):
		var prev_pts: PackedVector2Array = _build_polygon(center, radius, prev_values)
		_draw_dashed_polygon(prev_pts, COLOR_PREV_LINE, 2.0)

	# Сравнение второго игрока (если включено)
	if show_compare and compare_values.size() == AXIS_COUNT and _has_nonzero(compare_values):
		var cmp_pts: PackedVector2Array = _build_polygon(center, radius, compare_values)
		draw_colored_polygon(cmp_pts, COLOR_CMP_FILL)
		var cmp_closed := cmp_pts.duplicate()
		cmp_closed.append(cmp_pts[0])
		draw_polyline(cmp_closed, COLOR_CMP_LINE, 2.5, true)
		for pt in cmp_pts:
			draw_circle(pt, 3.5, COLOR_CMP_LINE)

	# Текущий полигон
	if values.size() == AXIS_COUNT and _has_nonzero(values):
		var cur_pts: PackedVector2Array = _build_polygon(center, radius, values)
		draw_colored_polygon(cur_pts, COLOR_CUR_FILL)
		var cur_closed := cur_pts.duplicate()
		cur_closed.append(cur_pts[0])
		draw_polyline(cur_closed, COLOR_CUR_LINE, 2.5, true)
		for pt in cur_pts:
			draw_circle(pt, 4.0, COLOR_CUR_LINE)

	# Подписи осей и значения
	var font: Font = get_theme_default_font()
	var font_sz: int = 14
	var val_sz: int = 13
	for i in range(AXIS_COUNT):
		var dir: Vector2 = _axis_dir(i)
		var anchor: Vector2 = center + dir * (radius + 18.0)
		var lbl_text: String = labels[i] if i < labels.size() else ""
		var val_num: int = int(roundf(values[i])) if i < values.size() else 0
		var full_text: String = "%s (%d)" % [lbl_text, val_num]

		var txt_size: Vector2 = font.get_string_size(full_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz)
		var pos := anchor
		if dir.x < -0.25:
			pos.x -= txt_size.x
		elif absf(dir.x) <= 0.25:
			pos.x -= txt_size.x * 0.5
		if dir.y < -0.35:
			pos.y -= 4.0
		elif dir.y > 0.35:
			pos.y += font_sz * 0.85

		pos.x = clampf(pos.x, 4.0, maxf(4.0, w - txt_size.x - 4.0))
		pos.y = clampf(pos.y, font_sz + 2.0, maxf(font_sz + 2.0, h - 4.0))

		draw_string(font, pos, lbl_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, UI.TEXT_PRIMARY)
		var lbl_w: float = font.get_string_size(lbl_text + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x
		draw_string(font, pos + Vector2(lbl_w, 0.0), str(val_num), HORIZONTAL_ALIGNMENT_LEFT, -1, val_sz, UI.ACCENT_PRIMARY)
