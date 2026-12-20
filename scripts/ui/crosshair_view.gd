extends Control

const CarryRing = preload("res://scripts/ui/carry_ring.gd")
const DUEL_RING_ORANGE := Color(1.0, 0.56, 0.12, 0.92)
const DUEL_RING_BLUE := Color(0.22, 0.72, 1.0, 0.92)

var preview: bool = false
var preview_bg_color: Color = UI.BG_MAIN:
	set(v):
		if preview_bg_color != v:
			preview_bg_color = v
			if preview:
				queue_redraw()
var _ss = null
var _gr = null

var _pattern_active: bool = false
var _pattern_completed: bool = false
var _pattern_current: int = 0
var _pattern_total: int = 0
var _pattern_fade: float = 0.0
var _pattern_timer: float = 0.0
var _pattern_timer_max: float = 0.0

var _timer_root: Control = null
var _timer_fill: ColorRect = null
var _timer_top: ColorRect = null
var _last_fill_h: float = -1.0
var _duel_team: String = ""

func set_duel_team(team: String) -> void:
	if _duel_team != team:
		_duel_team = team
		queue_redraw()

func _ready() -> void:
	if not preview:
		add_to_group("crosshairs")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ss = get_node_or_null("/root/SettingsService")
	_gr = get_node_or_null("/root/GameRules")
	if _ss and _ss.has_signal("crosshair_changed"):
		_ss.crosshair_changed.connect(_on_crosshair_changed)
	_setup_timer_bar()
	set_process(false)
	queue_redraw()

func _on_crosshair_changed() -> void:
	_update_timer_bar_layout()
	queue_redraw()

func _draw() -> void:
	if _ss == null:
		return
	var c: Vector2 = size * 0.5
	if preview:
		draw_rect(Rect2(Vector2.ZERO, size), preview_bg_color)
		draw_arc(c, _ss.mark_radius, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.25), 1.0, true)
		# Превью: 3 метки мяча образуют равносторонний треугольник (с шагом 120°)
		# Вверху: ничей мяч (желтый, -90°); снизу справа: вражеский мяч (красный, 30°); снизу слева: союзный мяч (зеленый/бирюзовый, 150°)
		_draw_game_arrow(c, Vector2.from_angle(-PI * 0.5), 0)
		_draw_game_arrow(c, Vector2.from_angle(PI / 6.0), 2)
		_draw_game_arrow(c, Vector2.from_angle(5.0 * PI / 6.0), 1)
	var custom_xh: Texture2D = _ss.get_custom_crosshair_texture() if _ss.has_method("get_custom_crosshair_texture") else null
	if custom_xh != null:
		var tex_sz: Vector2 = custom_xh.get_size()
		var max_dim: float = maxf(tex_sz.x, maxf(tex_sz.y, 1.0))
		var draw_sz: Vector2 = tex_sz * (_ss.custom_crosshair_size / max_dim)
		draw_texture_rect(custom_xh, Rect2(c - draw_sz * 0.5, draw_sz), false, Color(1.0, 1.0, 1.0, _ss.xh_alpha))
	else:
		var col: Color = _ss.xh_color
		col.a = _ss.xh_alpha
		var th: float = _ss.xh_thick
		var st: float = maxf(_ss.xh_gap, th * 0.5)
		var ln: float = _ss.xh_len
		var ot: float = _ss.xh_outline
		var arms: Array = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN]
		if not _ss.xh_t:
			arms.append(Vector2.UP)
		if ot > 0.0:
			var oc := Color(0.0, 0.0, 0.0, col.a)
			if ln > 0.0:
				for d in arms:
					draw_line(c + d * (st - ot), c + d * (st + ln + ot), oc, th + ot * 2.0, false)
			if _ss.xh_dot > 0.0:
				var od: float = _ss.xh_dot + ot * 2.0
				draw_rect(Rect2(c - Vector2.ONE * od * 0.5, Vector2.ONE * od), oc)
		if ln > 0.0:
			for d in arms:
				draw_line(c + d * st, c + d * (st + ln), col, th, false)
		if _ss.xh_gap < th * 0.5:
			draw_rect(Rect2(c - Vector2.ONE * th * 0.5, Vector2.ONE * th), col)
		if _ss.xh_dot > 0.0:
			draw_rect(Rect2(c - Vector2.ONE * _ss.xh_dot * 0.5, Vector2.ONE * _ss.xh_dot), col)
		
	# Шарики-индикаторы паттерновой двери под прицелом
	if _pattern_active and _pattern_total > 0:
		_draw_pattern_balls(c)

	# Кольцо роли в Дуэли (добыча = оранжевое, охотник = синее)
	if _ss.duel_ring_enabled:
		var ring_r: float = _ss.duel_ring_diameter * 0.5
		var ring_w: float = _ss.duel_ring_thick
		var outline_w: float = _ss.duel_ring_outline_thick if _ss.duel_ring_outline_enabled else 0.0
		if preview:
			if outline_w > 0.0:
				draw_arc(c, ring_r, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.9), ring_w + outline_w * 2.0, true)
			draw_arc(c, ring_r, -PI * 0.5, PI * 0.5, 48, DUEL_RING_ORANGE, ring_w, true)
			draw_arc(c, ring_r, PI * 0.5, PI * 1.5, 48, DUEL_RING_BLUE, ring_w, true)
		elif _gr and _gr.is_duel() and (_duel_team == "orange" or _duel_team == "blue"):
			if outline_w > 0.0:
				draw_arc(c, ring_r, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.9), ring_w + outline_w * 2.0, true)
			var ring_col: Color = DUEL_RING_ORANGE if _duel_team == "orange" else DUEL_RING_BLUE
			draw_arc(c, ring_r, 0.0, TAU, 64, ring_col, ring_w, true)

func _setup_timer_bar() -> void:
	if preview or _timer_root != null:
		return
	const BAR_W: float = 4.0
	const BAR_H: float = 28.0

	_timer_root = Control.new()
	_timer_root.name = "PatternTimerBar"
	_timer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_root.visible = false
	add_child(_timer_root)

	var outline := ColorRect.new()
	outline.position = Vector2(-1.5, -1.5)
	outline.size = Vector2(BAR_W + 3.0, BAR_H + 3.0)
	outline.color = Color(0.0, 0.0, 0.0, 0.75)
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_root.add_child(outline)

	var bg := Panel.new()
	bg.position = Vector2.ZERO
	bg.size = Vector2(BAR_W, BAR_H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.45, 0.48, 0.55, 0.65)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.65, 0.68, 0.75, 0.7)
	bg.add_theme_stylebox_override("panel", sb)
	_timer_root.add_child(bg)

	_timer_fill = ColorRect.new()
	_timer_fill.position = Vector2(0.0, 0.0)
	_timer_fill.size = Vector2(BAR_W, BAR_H)
	_timer_fill.color = Color(0.32, 0.88, 0.55, 1.0)
	_timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_root.add_child(_timer_fill)

	_timer_top = ColorRect.new()
	_timer_top.position = Vector2(0.0, 0.0)
	_timer_top.size = Vector2(BAR_W, 1.0)
	_timer_top.color = Color(0.62, 0.98, 0.76, 0.95)
	_timer_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_root.add_child(_timer_top)

	_update_timer_bar_layout()

func _update_timer_bar_layout() -> void:
	if _timer_root == null:
		return
	const BAR_H: float = 28.0
	var c: Vector2 = size * 0.5
	var st: float = maxf(_ss.xh_gap, _ss.xh_thick * 0.5) if _ss else 0.0
	var ln: float = _ss.xh_len if _ss else 10.0
	var offset_x: float = maxf(38.0, st + ln + 12.0)
	_timer_root.position = Vector2(c.x - offset_x, c.y - BAR_H * 0.5)

func _update_timer_bar() -> void:
	if _timer_root == null:
		return
	var show_bar: bool = _pattern_active and not _pattern_completed and _pattern_timer_max > 0.0
	if _timer_root.visible != show_bar:
		_timer_root.visible = show_bar
		_last_fill_h = -1.0
	if not show_bar:
		return
	const BAR_W: float = 4.0
	const BAR_H: float = 28.0
	var ratio: float = clampf(_pattern_timer / maxf(_pattern_timer_max, 0.001), 0.0, 1.0)
	var fill_h: float = roundf(BAR_H * ratio)
	if fill_h == _last_fill_h:
		return
	_last_fill_h = fill_h
	var has_fill: bool = fill_h > 0.0
	_timer_fill.visible = has_fill
	_timer_top.visible = has_fill
	if has_fill:
		var blue_y: float = BAR_H - fill_h
		_timer_fill.position = Vector2(0.0, blue_y)
		_timer_fill.size = Vector2(BAR_W, fill_h)
		_timer_top.position = Vector2(0.0, blue_y)

func _process(delta: float) -> void:
	if not _pattern_active:
		set_process(false)
		return
	if _pattern_completed:
		if _pattern_fade > 0.0:
			_pattern_fade -= delta
			if _pattern_fade <= 0.0:
				_pattern_active = false
				_pattern_completed = false
				_update_timer_bar()
				set_process(false)
				queue_redraw()
	else:
		if _pattern_timer > 0.0:
			_pattern_timer = maxf(_pattern_timer - delta, 0.0)
			_update_timer_bar()

func update_pattern_progress(current: int, total: int, completed: bool, time_left: float = 0.0, time_max: float = 0.0) -> void:
	if preview:
		return
	if total <= 0 or current <= 0:
		_pattern_active = false
		_pattern_completed = false
		_pattern_current = 0
		_pattern_total = 0
		_pattern_timer = 0.0
		_pattern_timer_max = 0.0
		_update_timer_bar()
		set_process(false)
		queue_redraw()
		return
	_pattern_active = true
	_pattern_completed = completed
	_pattern_current = current
	_pattern_total = total
	if completed:
		_pattern_fade = 3.5
		_pattern_timer = 0.0
		_pattern_timer_max = 0.0
	else:
		_pattern_timer_max = time_max if time_max > 0.0 else 12.0
		_pattern_timer = time_left if time_left > 0.0 else _pattern_timer_max
	_update_timer_bar_layout()
	_update_timer_bar()
	set_process(true)
	queue_redraw()

func set_pattern_timer(time_left: float, time_max: float) -> void:
	if preview:
		return
	if not _pattern_completed and _pattern_active:
		_pattern_timer_max = time_max if time_max > 0.0 else 12.0
		_pattern_timer = clampf(time_left, 0.0, _pattern_timer_max)
		_update_timer_bar()

func _draw_pattern_balls(c: Vector2) -> void:
	var start_y: float = c.y + 40.0
	const SPACING: float = 16.0
	const R: float = 5.0
	var positions := PackedVector2Array()
	positions.resize(_pattern_total)

	for i in range(_pattern_total):
		var row: int = i / 5
		var col: int = i % 5
		var items_in_row: int = mini(5, _pattern_total - row * 5)
		var row_start_x: float = c.x - float(items_in_row - 1) * SPACING * 0.5
		positions[i] = Vector2(row_start_x + float(col) * SPACING, start_y + float(row) * (SPACING + 4.0))

	# Отрисовка слоями без draw_arc(..., true), чтобы минимизировать число 2D draw calls
	for i in range(_pattern_total):
		var is_hit: bool = (i < _pattern_current)
		draw_circle(positions[i], R + (2.0 if is_hit else 1.5), Color(0.0, 0.0, 0.0, 0.75 if is_hit else 0.6))
	for i in range(_pattern_total):
		var is_hit: bool = (i < _pattern_current)
		draw_circle(positions[i], R + (1.0 if is_hit else 0.5), Color(0.55, 0.96, 0.72, 0.9) if is_hit else Color(0.65, 0.68, 0.75, 0.7))
	for i in range(_pattern_total):
		var is_hit: bool = (i < _pattern_current)
		draw_circle(positions[i], R - 0.3, Color(0.32, 0.88, 0.55, 1.0) if is_hit else Color(0.45, 0.48, 0.55, 0.65))

func _draw_typed_marks(c: Vector2, ms: Array, msize: float, mradius: float, col: Color) -> void:
	var fnt: Font = ThemeDB.fallback_font
	for m in ms:
		var dir := Vector2(sin(float(m["a"])), -cos(float(m["a"])))
		var k: float = float(m["k"])
		var cc := Color(col.r, col.g, col.b, 0.45 + 0.55 * k)
		var bc: Vector2 = c + dir * mradius
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([c + dir * (mradius + msize * 1.8), bc + side * (msize * 0.9), bc - side * (msize * 0.9)]), cc)
		draw_circle(bc, msize, Color(0.02, 0.06, 0.1, 0.8 * (0.5 + 0.5 * k)))
		draw_arc(bc, msize, 0.0, TAU, 24, cc, 2.5, true)
		if int(m["n"]) > 0:
			draw_string(fnt, bc + Vector2(-msize * 0.5, msize * 0.5), str(int(m["n"])), HORIZONTAL_ALIGNMENT_CENTER, msize, roundi(msize * 1.42), Color(1, 1, 1, cc.a))
func _draw_game_arrow(c0: Vector2, dir: Vector2, kind: int) -> void:
	var msz: float = _ss.mark_size_free_ball if kind == 0 else (_ss.mark_size_team_ball if kind == 1 else _ss.mark_size_enemy_ball)
	var sc: float = msz / 12.0
	draw_set_transform(c0 + dir * 94.0, 0.0, Vector2(sc, sc))
	_draw_game_arrow_raw(-dir * 94.0, dir, kind)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_game_arrow_raw(c: Vector2, dir: Vector2, kind: int) -> void:
	var a: float = 1.0
	if preview and _ss and "marker_adaptive_alpha" in _ss and not _ss.marker_adaptive_alpha:
		a = clampf(float(_ss.marker_static_alpha), 0.1, 1.0)
	var custom_tex: Texture2D = _ss.get_custom_marker_texture(kind) if (_ss and _ss.has_method("get_custom_marker_texture")) else null
	draw_acid_ball_arrow(self, c, dir, kind, a, custom_tex)

static func _xf_poly(p: Vector2, right: Vector2, up: Vector2, pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in range(pts.size()):
		var v: Vector2 = pts[i]
		out[i] = p + right * v.x + up * v.y
	return out

static func _draw_tri_neon_shell(canvas: CanvasItem, p: Vector2, right: Vector2, up: Vector2, accent_col: Color, bg_col: Color, alpha: float) -> void:
	var inner_bg := Color(0.11, 0.12, 0.13, 0.92 * alpha)
	# Внешняя тёмная подложка для контраста на светлом фоне
	var bg_tri: Array = [
		Vector2(0.0, 14.0),
		Vector2(13.6, -10.5),
		Vector2(-13.6, -10.5),
	]
	canvas.draw_colored_polygon(_xf_poly(p, right, up, bg_tri), bg_col)

	# Чистая цветная треугольная рамка-указатель
	var frame_tri: Array = [
		Vector2(0.0, 12.2),
		Vector2(12.0, -9.4),
		Vector2(-12.0, -9.4),
	]
	canvas.draw_colored_polygon(_xf_poly(p, right, up, frame_tri), accent_col)

	# Внутренний тёмный треугольник
	var inner_tri: Array = [
		Vector2(0.0, 7.8),
		Vector2(8.2, -7.2),
		Vector2(-8.2, -7.2),
	]
	canvas.draw_colored_polygon(_xf_poly(p, right, up, inner_tri), inner_bg)

static func draw_acid_ball_arrow(canvas: CanvasItem, c: Vector2, dir: Vector2, kind: int, alpha: float = 1.0, custom_tex: Texture2D = null) -> void:
	var p: Vector2 = c + dir * 94.0
	if custom_tex != null:
		var tex_sz: Vector2 = custom_tex.get_size()
		var max_dim: float = maxf(tex_sz.x, maxf(tex_sz.y, 1.0))
		var draw_sz: Vector2 = (tex_sz / max_dim) * 30.0
		canvas.draw_texture_rect(custom_tex, Rect2(p - draw_sz * 0.5, draw_sz), false, Color(1.0, 1.0, 1.0, alpha))
		return

	var up := dir
	var right := Vector2(-dir.y, dir.x)
	var bg_col := Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.94 * alpha)
	var lime := Color(0.76, 1.0, 0.0, alpha)
	var center_pos: Vector2 = p + up * -2.3

	if kind == 1:
		# Синяя метка (тимейт с мячом): синяя рамка + синее кольцо с лаймовым центром
		var blue := Color(0.08, 0.63, 1.0, alpha)
		_draw_tri_neon_shell(canvas, p, right, up, blue, bg_col, alpha)
		canvas.draw_circle(center_pos, 4.2, blue)
		canvas.draw_circle(center_pos, 2.5, bg_col)
		canvas.draw_circle(center_pos, 1.8, lime)
	elif kind == 2:
		# Фиолетовая метка (враг с мячом): фиолетовая рамка + лаймовый круг
		var purple := Color(0.83, 0.08, 1.0, alpha)
		_draw_tri_neon_shell(canvas, p, right, up, purple, bg_col, alpha)
		canvas.draw_circle(center_pos, 3.2, lime)
	else:
		# Лаймовая метка (свободный мяч): лаймовая рамка + лаймовый круг
		_draw_tri_neon_shell(canvas, p, right, up, lime, bg_col, alpha)
		canvas.draw_circle(center_pos, 3.6, lime)
