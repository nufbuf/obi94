class_name PixelBrushMath
extends RefCounted

# ==============================================================================
# PixelBrushMath: математика кистей пиксель-арта и барицентрических весов
# ==============================================================================

static func barycentric_weights(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var denom := d00 * d11 - d01 * d01
	if absf(denom) < 1e-12:
		return Vector3(0.333, 0.333, 0.333)
	var v := (d11 * d20 - d01 * d21) / denom
	var w := (d00 * d21 - d01 * d20) / denom
	var u := 1.0 - v - w
	var cu := clampf(u, 0.0, 1.0)
	var cv := clampf(v, 0.0, 1.0)
	var cw := clampf(w, 0.0, 1.0)
	var sum := cu + cv + cw
	if sum > 0.0:
		return Vector3(cu / sum, cv / sum, cw / sum)
	return Vector3(0.333, 0.333, 0.333)


static func is_pixel_in_brush(dx: int, dy: int, sz: int, shape: int) -> bool:
	if sz <= 1:
		return true
	var h := float(sz - 1) * 0.5
	var rx := float(dx) - h
	var ry := float(dy) - h
	# shape: 0=SQUARE, 1=CIRCLE, 2=TRIANGLE, 3=DIAMOND, 4=LINE
	match shape:
		0: # SQUARE
			return true
		1: # CIRCLE
			var rad := float(sz) * 0.5
			return (rx * rx + ry * ry) <= (rad * rad)
		3: # DIAMOND
			var rad := float(sz) * 0.5
			return (absf(rx) + absf(ry)) <= (rad + 0.2)
		2: # TRIANGLE
			var y_norm := float(dy) / maxf(float(sz - 1), 1.0)
			var half_w := y_norm * h
			return absf(rx) <= (half_w + 0.35)
		4: # LINE
			return dy == int(h)
	return true


static func is_offset_in_brush(rx: float, ry: float, sz: int, shape: int) -> bool:
	if sz <= 1:
		return absf(rx) <= 0.52 and absf(ry) <= 0.52
	var h := float(sz) * 0.5
	match shape:
		0: # SQUARE
			return absf(rx) <= h + 0.05 and absf(ry) <= h + 0.05
		1: # CIRCLE
			return (rx * rx + ry * ry) <= (h + 0.05) * (h + 0.05)
		3: # DIAMOND
			return (absf(rx) + absf(ry)) <= (h + 0.25)
		2: # TRIANGLE
			if absf(ry) > h + 0.05:
				return false
			var y_norm := clampf((ry + h) / maxf(float(sz), 1.0), 0.0, 1.0)
			var half_w := y_norm * h
			return absf(rx) <= (half_w + 0.38)
		4: # LINE
			return absf(rx) <= h + 0.05 and absf(ry) <= 0.52
	return absf(rx) <= h + 0.05 and absf(ry) <= h + 0.05


static func _hash21(x: float, y: float) -> float:
	var px := fposmod(x * 123.34, 1.0)
	var py := fposmod(y * 456.21, 1.0)
	var d := px * (px + 45.32) + py * (py + 45.32)
	px += d
	py += d
	return fposmod(px * py, 1.0)


## Вычисляет цвет пикселя с учётом выбранного текстурного паттерна и масштаба
## pat_id: 0 = Сплошной цвет, 1 = Соты, 2 = Бетон, 3 = Металл, 4 = Карбон,
##         5 = Точки, 6 = Кирпич, 7 = Шахматы, 8 = Полоски, 9 = Матовая (зерно)
static func get_pattern_pixel_color(px: int, py: int, base_col: Color, pat_id: int, scale: int = 1) -> Color:
	if pat_id <= 0 or base_col.a < 0.01:
		return base_col
	var sc := maxf(float(scale), 1.0)
	var x := float(px) / sc
	var y := float(py) / sc
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - float(ix)
	var fy := y - float(iy)
	var shade := 1.0

	match pat_id:
		1: # Соты (гексагональная сетка)
			var period_x := maxf(4.0, 4.0 * sc)
			var period_y := maxf(4.0, 4.0 * sc)
			var lx := fposmod(float(px), period_x) / period_x
			var ly := fposmod(float(py), period_y) / period_y
			var row := floori(float(py) / (period_y * 0.5))
			if row % 2 != 0:
				lx = fposmod(lx + 0.5, 1.0)
			var dx := absf(lx - 0.5)
			var dy := absf(ly - 0.5)
			if dy > 0.35 or dx > 0.38 or (dx + dy * 0.8) > 0.58:
				shade = 0.62
			else:
				shade = 1.06
		2: # Бетон (плавный шум)
			var nx0 := floorf(x * 0.5)
			var ny0 := floorf(y * 0.5)
			var tx := fposmod(x * 0.5, 1.0)
			var ty := fposmod(y * 0.5, 1.0)
			var v00 := _hash21(nx0, ny0)
			var v10 := _hash21(nx0 + 1.0, ny0)
			var v01 := _hash21(nx0, ny0 + 1.0)
			var v11 := _hash21(nx0 + 1.0, ny0 + 1.0)
			var nz := lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), ty)
			shade = 0.78 + nz * 0.36
		3: # Металл (направленные штрихи + блик)
			var streak := _hash21(float(iy), floorf(x * 0.25))
			var fine := _hash21(float(ix), float(iy)) * 0.12
			shade = 0.82 + streak * 0.28 + fine
		4: # Карбон (диагональное плетение 2x2)
			var cx := floori(x) % 2
			var cy := floori(y) % 2
			if (cx + cy) % 2 == 0:
				shade = 0.65 if fx < 0.5 else 0.82
			else:
				shade = 1.05 if fy < 0.5 else 0.90
		5: # Точки
			var step_p := maxi(2, 2 * scale)
			var mx := px % step_p
			var my := py % step_p
			if mx == 0 and my == 0:
				shade = 0.62
			else:
				shade = 1.04
		6: # Кирпич
			var bw := maxi(4, 4 * scale)
			var bh := maxi(2, 2 * scale)
			var brick_row := py / bh
			var bx := (px + (bw / 2 if brick_row % 2 != 0 else 0)) % bw
			var by := py % bh
			if by == 0 or bx == 0:
				shade = 0.58
			else:
				var b_var := _hash21(float((px + (bw / 2 if brick_row % 2 != 0 else 0)) / bw), float(brick_row))
				shade = 0.90 + b_var * 0.20
		7: # Шахматы
			if ((ix + iy) & 1) == 0:
				shade = 1.08
			else:
				shade = 0.72
		8: # Полоски (диагональные)
			var diag := floori((float(px) + float(py)) / sc)
			if (diag & 1) == 0:
				shade = 1.08
			else:
				shade = 0.72
		9: # Матовая (зерно)
			var gr := _hash21(float(ix), float(iy))
			shade = 0.82 + gr * 0.32

	return Color(
		clampf(base_col.r * shade, 0.0, 1.0),
		clampf(base_col.g * shade, 0.0, 1.0),
		clampf(base_col.b * shade, 0.0, 1.0),
		base_col.a
	)


## Знаковое расстояние в пикселях от края кисти (<= 0 внутри, > 0 снаружи)
static func compute_brush_sdf(rx: float, ry: float, sz: int, shape: int) -> float:
	if sz <= 1:
		return maxf(absf(rx), absf(ry)) - 0.52
	var h := float(sz) * 0.5
	match shape:
		0: # SQUARE
			return maxf(absf(rx), absf(ry)) - h
		1: # CIRCLE
			return sqrt(rx * rx + ry * ry) - h
		2: # TRIANGLE
			if absf(ry) > h + 1.5:
				return absf(ry) - h
			var y_norm := clampf((ry + h) / maxf(float(sz), 1.0), 0.0, 1.0)
			var half_w := y_norm * h + 0.33
			var dx := absf(rx) - half_w
			var dy := absf(ry) - h
			return maxf(dx, dy)
		3: # DIAMOND
			return (absf(rx) + absf(ry)) * 0.70710678 - h * 0.70710678 - 0.14
		4: # LINE
			return maxf(absf(rx) - h, absf(ry) - 0.52)
	return maxf(absf(rx), absf(ry)) - h


## Плотность/альфа мазка (0..1) с поддержкой гладкого антиалиасинга или жёсткого пиксель-арта
static func compute_brush_weight(rx: float, ry: float, sz: int, shape: int, smooth_edge: bool) -> float:
	if not smooth_edge:
		return 1.0 if is_offset_in_brush(rx, ry, sz, shape) else 0.0
	if sz <= 1:
		return 1.0 if (absf(rx) <= 0.52 and absf(ry) <= 0.52) else 0.0
	var sdf := compute_brush_sdf(rx, ry, sz, shape)
	var t := clampf(0.6 - sdf / 1.25, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Мягкое зернистое напыление для инструмента Баллончик / Спрей
static func compute_spray_weight(rx: float, ry: float, sz: int, smooth_edge: bool, px: int, py: int, seed_tick: int, flow: float = 0.42) -> float:
	var rad := maxf(float(sz) * 0.5, 1.5)
	var dist := sqrt(rx * rx + ry * ry)
	if dist > rad + 0.5:
		return 0.0
	var falloff := pow(clampf(1.0 - dist / (rad + 0.5), 0.0, 1.0), 1.55)
	var rnd := _hash21(float(px) + float(seed_tick % 997) * 13.37, float(py) + float((seed_tick * 7) % 883) * 29.71)
	if not smooth_edge:
		return 1.0 if rnd < falloff * clampf(flow * 1.15, 0.05, 0.95) else 0.0
	if rnd > falloff * 0.88 + 0.14:
		return 0.0
	return clampf(falloff * flow * (0.55 + 0.65 * (1.0 - rnd)), 0.0, 1.0)


## Привязка направления 2D-вектора к шагу 15 градусов (включая 45° и 90°)
static func snap_2d_angle_15(v: Vector2) -> Vector2:
	var len_sq := v.length_squared()
	if len_sq < 1e-8:
		return v
	var ang := snappedf(atan2(v.y, v.x), PI / 12.0)
	return Vector2(cos(ang), sin(ang)) * sqrt(len_sq)


## Кратчайшее расстояние от 2D-точки до отрезка [a, b]
static func dist_point_to_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-8:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Размер R8-маски Неона в 1/4 от основного холста (для 512x512 -> 128x128 = 16 КБ)
static func calc_glow_size(img_w: int, img_h: int) -> Vector2i:
	return Vector2i(
		clampi(int(round(float(img_w) * 0.25)), 32, 256),
		clampi(int(round(float(img_h) * 0.25)), 32, 256)
	)

