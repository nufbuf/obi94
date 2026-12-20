extends Control

var kind: String = ""
var icon_color: Color = Color(0.93, 0.95, 1.0):
	set(v):
		if icon_color != v:
			icon_color = v
			queue_redraw()

func _init(k: String = "") -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

func _arrow(a: Vector2, b: Vector2, u: float, col: Color) -> void:
	var d: Vector2 = (b - a).normalized()
	var n: Vector2 = Vector2(-d.y, d.x)
	draw_line(a, b - d * u * 0.15, col, 2.0, true)
	draw_colored_polygon(PackedVector2Array([b, b - d * u * 0.3 + n * u * 0.2, b - d * u * 0.3 - n * u * 0.2]), col)

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var u: float = minf(size.x, size.y) * 0.4
	var col := icon_color
	match kind:
		"build":
			var t := c + Vector2(0.0, -u)
			var r := c + Vector2(0.87 * u, -0.5 * u)
			var rb := c + Vector2(0.87 * u, 0.5 * u)
			var b := c + Vector2(0.0, u)
			var lb := c + Vector2(-0.87 * u, 0.5 * u)
			var l := c + Vector2(-0.87 * u, -0.5 * u)
			draw_polyline(PackedVector2Array([t, r, rb, b, lb, l, t]), col, 2.0, true)
			draw_line(l, c, col, 2.0, true)
			draw_line(c, r, col, 2.0, true)
			draw_line(c, b, col, 2.0, true)
		"brush":
			draw_line(c + Vector2(0.8 * u, -0.8 * u), c + Vector2(-0.1 * u, 0.1 * u), col, 4.0, true)
			draw_circle(c + Vector2(-0.4 * u, 0.45 * u), 0.4 * u, col)
		"plastic":
			draw_arc(c, 0.8 * u, 0.0, TAU, 24, col, 2.5, true)
			_arrow(c + Vector2(0.0, -0.45 * u), c + Vector2(0.0, 0.5 * u), u, col)
		"sprint":
			# Циферблат секундомера
			draw_arc(c + Vector2(0.0, 0.1 * u), 0.72 * u, 0.0, TAU, 32, col, 2.0, true)
			# Верхняя кнопка завода секундомера
			draw_line(c + Vector2(0.0, -0.62 * u), c + Vector2(0.0, -0.85 * u), col, 2.5, true)
			draw_line(c + Vector2(-0.25 * u, -0.85 * u), c + Vector2(0.25 * u, -0.85 * u), col, 2.5, true)
			# Стрелки секундомера
			draw_line(c + Vector2(0.0, 0.1 * u), c + Vector2(0.0, -0.38 * u), col, 2.2, true)
			draw_line(c + Vector2(0.0, 0.1 * u), c + Vector2(0.35 * u, 0.25 * u), col, 2.0, true)
			draw_circle(c + Vector2(0.0, 0.1 * u), 0.1 * u, col)
		"ruler":
			var d := Vector2(1.0, -1.0).normalized()
			var n := Vector2(1.0, 1.0).normalized()
			var p0 := c - d * (0.9 * u) - n * (0.35 * u)
			var p1 := c + d * (0.9 * u) - n * (0.35 * u)
			var p2 := c + d * (0.9 * u) + n * (0.35 * u)
			var p3 := c - d * (0.9 * u) + n * (0.35 * u)
			draw_polyline(PackedVector2Array([p0, p1, p2, p3, p0]), col, 2.0, true)
			for i in range(5):
				var t_r := -0.6 + 0.3 * float(i)
				var tick_base := c + d * (t_r * u) - n * (0.35 * u)
				var tick_len := 0.36 * u if (i % 2 == 0) else 0.22 * u
				draw_line(tick_base, tick_base + n * tick_len, col, 2.0, true)
		"select":
			var p0 := c + Vector2(-0.8 * u, -0.8 * u)
			var p1 := c + Vector2(0.8 * u, -0.8 * u)
			var p2 := c + Vector2(0.8 * u, 0.8 * u)
			var p3 := c + Vector2(-0.8 * u, 0.8 * u)
			draw_dashed_line(p0, p1, col, 2.0, 4.0)
			draw_dashed_line(p1, p2, col, 2.0, 4.0)
			draw_dashed_line(p2, p3, col, 2.0, 4.0)
			draw_dashed_line(p3, p0, col, 2.0, 4.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.2 * u, -0.3 * u), c + Vector2(-0.2 * u, 0.5 * u), c + Vector2(0.35 * u, 0.2 * u)]), col)
		"transform":
			draw_rect(Rect2(c - Vector2(0.6 * u, 0.6 * u), Vector2(1.2 * u, 1.2 * u)), col, false, 2.0)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					draw_rect(Rect2(c + Vector2(sx * 0.6 * u, sy * 0.6 * u) - Vector2(0.18 * u, 0.18 * u), Vector2(0.36 * u, 0.36 * u)), col)
		"move":
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_arrow(c, c + d * u, u, col)
			draw_circle(c, 0.12 * u, col)
		"rotate":
			var e: float = 0.4 + TAU * 0.78
			draw_arc(c, 0.7 * u, 0.4, e, 28, col, 2.0, true)
			var tip: Vector2 = c + Vector2(cos(e), sin(e)) * 0.7 * u
			var tang: Vector2 = Vector2(-sin(e), cos(e))
			_arrow(tip - tang * 0.3 * u, tip + tang * 0.15 * u, u, col)
		"undo", "redo":
			var sg: float = -1.0 if kind == "undo" else 1.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(sg * 0.9 * u, 0.0), c + Vector2(sg * 0.2 * u, -0.65 * u), c + Vector2(sg * 0.2 * u, -0.28 * u), c + Vector2(-sg * 0.9 * u, -0.28 * u), c + Vector2(-sg * 0.9 * u, 0.28 * u), c + Vector2(sg * 0.2 * u, 0.28 * u), c + Vector2(sg * 0.2 * u, 0.65 * u)]), col)
		"drone":
			draw_line(c + Vector2(-0.6 * u, -0.6 * u), c + Vector2(0.6 * u, 0.6 * u), col, 2.0, true)
			draw_line(c + Vector2(0.6 * u, -0.6 * u), c + Vector2(-0.6 * u, 0.6 * u), col, 2.0, true)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					draw_arc(c + Vector2(sx * 0.7 * u, sy * 0.7 * u), 0.3 * u, 0.0, TAU, 16, col, 2.0, true)
			draw_circle(c, 0.18 * u, col)
		"layers":
			for k in range(3):
				var y: float = (0.5 - 0.5 * float(k)) * u
				draw_polyline(PackedVector2Array([c + Vector2(0.0, y - 0.3 * u), c + Vector2(0.8 * u, y), c + Vector2(0.0, y + 0.3 * u), c + Vector2(-0.8 * u, y), c + Vector2(0.0, y - 0.3 * u)]), col, 2.0, true)
		"file":
			var fx := c.x - 0.55 * u
			var fy := c.y - 0.8 * u
			var fw := 1.1 * u
			var fh := 1.6 * u
			draw_polyline(PackedVector2Array([Vector2(fx, fy), Vector2(fx + fw * 0.65, fy), Vector2(fx + fw, fy + fh * 0.25), Vector2(fx + fw, fy + fh), Vector2(fx, fy + fh), Vector2(fx, fy)]), col, 2.0, true)
			draw_line(Vector2(fx + fw * 0.65, fy), Vector2(fx + fw * 0.65, fy + fh * 0.25), col, 2.0, true)
			draw_line(Vector2(fx + fw * 0.65, fy + fh * 0.25), Vector2(fx + fw, fy + fh * 0.25), col, 2.0, true)
		"menu":
			for k in range(3):
				var y2: float = (-0.5 + 0.5 * float(k)) * u
				draw_line(c + Vector2(-0.7 * u, y2), c + Vector2(0.7 * u, y2), col, 2.5, true)
		"delete":
			draw_line(c + Vector2(-0.7 * u, -0.55 * u), c + Vector2(0.7 * u, -0.55 * u), col, 2.0, true)
			draw_line(c + Vector2(-0.2 * u, -0.8 * u), c + Vector2(0.2 * u, -0.8 * u), col, 2.0, true)
			draw_polyline(PackedVector2Array([c + Vector2(-0.55 * u, -0.55 * u), c + Vector2(-0.4 * u, 0.85 * u), c + Vector2(0.4 * u, 0.85 * u), c + Vector2(0.55 * u, -0.55 * u)]), col, 2.0, true)
			draw_line(c + Vector2(0.0, -0.3 * u), c + Vector2(0.0, 0.6 * u), col, 2.0, true)
		"eye":
			draw_polyline(PackedVector2Array([c + Vector2(-0.9 * u, 0.0), c + Vector2(-0.45 * u, -0.45 * u), c + Vector2(0.0, -0.6 * u), c + Vector2(0.45 * u, -0.45 * u), c + Vector2(0.9 * u, 0.0), c + Vector2(0.45 * u, 0.45 * u), c + Vector2(0.0, 0.6 * u), c + Vector2(-0.45 * u, 0.45 * u), c + Vector2(-0.9 * u, 0.0)]), col, 2.0, true)
			draw_circle(c, 0.25 * u, col)
		"eye_off":
			draw_polyline(PackedVector2Array([c + Vector2(-0.9 * u, 0.0), c + Vector2(-0.45 * u, 0.35 * u), c + Vector2(0.0, 0.5 * u), c + Vector2(0.45 * u, 0.35 * u), c + Vector2(0.9 * u, 0.0)]), col, 2.0, true)
			draw_line(c + Vector2(-0.5 * u, 0.35 * u), c + Vector2(-0.6 * u, 0.75 * u), col, 2.0, true)
			draw_line(c + Vector2(0.0, 0.5 * u), c + Vector2(0.0, 0.95 * u), col, 2.0, true)
			draw_line(c + Vector2(0.5 * u, 0.35 * u), c + Vector2(0.6 * u, 0.75 * u), col, 2.0, true)
		"aim":
			draw_arc(c, 0.55 * u, 0.0, TAU, 24, col, 2.0, true)
			draw_line(c + Vector2(0.0, -0.95 * u), c + Vector2(0.0, -0.3 * u), col, 2.0, true)
			draw_line(c + Vector2(0.0, 0.3 * u), c + Vector2(0.0, 0.95 * u), col, 2.0, true)
			draw_line(c + Vector2(-0.95 * u, 0.0), c + Vector2(-0.3 * u, 0.0), col, 2.0, true)
			draw_line(c + Vector2(0.3 * u, 0.0), c + Vector2(0.95 * u, 0.0), col, 2.0, true)
		"baked":
			draw_rect(Rect2(c - Vector2(0.55 * u, 0.55 * u), Vector2(1.1 * u, 1.1 * u)), col)
		"light":
			draw_circle(c + Vector2(0.0, -0.2 * u), 0.55 * u, col)
			draw_rect(Rect2(c + Vector2(-0.25 * u, 0.4 * u), Vector2(0.5 * u, 0.25 * u)), col)
			draw_rect(Rect2(c + Vector2(-0.15 * u, 0.7 * u), Vector2(0.3 * u, 0.15 * u)), col)
		"fire":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -1.1 * u), c + Vector2(0.5 * u, -0.4 * u), c + Vector2(0.85 * u, 0.15 * u), c + Vector2(0.7 * u, 0.75 * u), c + Vector2(0.0, 1.1 * u), c + Vector2(-0.7 * u, 0.75 * u), c + Vector2(-0.85 * u, 0.1 * u), c + Vector2(-0.45 * u, -0.25 * u), c + Vector2(-0.3 * u, -0.7 * u)]), Color(1.0, 0.5, 0.1))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -0.1 * u), c + Vector2(0.4 * u, 0.4 * u), c + Vector2(0.25 * u, 0.85 * u), c + Vector2(-0.25 * u, 0.85 * u), c + Vector2(-0.4 * u, 0.4 * u)]), Color(1.0, 0.9, 0.3))
		"text":
			var off := Vector2(0.22 * u, 0.18 * u)
			var shadow_col := Color(col.r, col.g, col.b, col.a * 0.40)
			var top_l := c + Vector2(-0.78 * u, -0.72 * u)
			var top_r := c + Vector2(0.58 * u, -0.72 * u)
			var mid_t := c + Vector2(-0.10 * u, -0.72 * u)
			var mid_b := c + Vector2(-0.10 * u, 0.68 * u)
			draw_line(top_l + off, top_r + off, shadow_col, 3.0, true)
			draw_line(mid_t + off, mid_b + off, shadow_col, 3.0, true)
			draw_line(top_r, top_r + off, shadow_col, 1.6, true)
			draw_line(mid_b, mid_b + off, shadow_col, 1.6, true)
			draw_line(top_l, top_r, col, 3.2, true)
			draw_line(mid_t, mid_b, col, 3.2, true)
