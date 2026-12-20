class_name WorldMapView
extends Control

## Минималистичная тёмная карта мира (Natural Earth 110m) с анимированными
## лаймовыми точками игроков в стиле Acid Volt.
## Статичная карта запекается в SubViewport один раз при ресайзе (UPDATE_ONCE),
## а каждый кадр перерисовываются только живые точки игроков.

const LAND_DATA_PATH: String = "res://data/world_land.json"
const BORDERS_DATA_PATH: String = "res://data/world_borders.json"
const LON_MIN: float = -175.0
const LON_MAX: float = 180.0
const LAT_MIN: float = -58.0
const LAT_MAX: float = 80.0

const LIME_CORE: Color = Color("#D8FF5A")
const LIME_BRIGHT: Color = Color("#C8FF1A")
const LIME_GLOW: Color = Color("#96BF14")

class _StaticMapCanvas extends Control:
	var map_rect: Rect2 = Rect2()
	var screen_polygons: Array[PackedVector2Array] = []
	var border_lines: Array[PackedVector2Array] = []
	var convex_chunks: Array[PackedVector2Array] = []
	var land_dots: PackedVector2Array = PackedVector2Array()
	var grid_xs: PackedFloat32Array = PackedFloat32Array()
	var grid_ys: PackedFloat32Array = PackedFloat32Array()
	var outline_brightness: float = 1.5
	var land_brightness: float = 1.35
	var show_borders: bool = true

	func _draw() -> void:
		if map_rect.size.x <= 1.0 or map_rect.size.y <= 1.0:
			return

		var grid_col := Color(1.0, 1.0, 1.0, 0.022)
		for gx in grid_xs:
			draw_line(Vector2(gx, map_rect.position.y), Vector2(gx, map_rect.end.y), grid_col, 1.0)
		for gy in grid_ys:
			draw_line(Vector2(map_rect.position.x, gy), Vector2(map_rect.end.x, gy), grid_col, 1.0)

		if land_brightness > 0.001:
			var lb := land_brightness
			var land_fill := Color(
				minf(1.0, 0.052 * lb),
				minf(1.0, 0.056 * lb),
				minf(1.0, 0.062 * lb),
				clampf(0.90 * minf(1.0, lb), 0.0, 0.95)
			)
			for chunk in convex_chunks:
				draw_colored_polygon(chunk, land_fill)

			var dot_col := Color(
				minf(1.0, 0.20 * lb),
				minf(1.0, 0.23 * lb),
				minf(1.0, 0.25 * lb),
				clampf(0.24 * lb, 0.0, 0.75)
			)
			for pt in land_dots:
				draw_circle(pt, 1.15, dot_col)

		if outline_brightness > 0.001:
			var ob := outline_brightness
			if show_borders:
				var border_col := Color(
					minf(1.0, 0.16 * ob),
					minf(1.0, 0.19 * ob),
					minf(1.0, 0.21 * ob),
					clampf(0.45 * ob, 0.0, 0.85)
				)
				for line in border_lines:
					draw_polyline(line, border_col, 1.0, true)

			var land_outline := Color(
				minf(1.0, 0.18 * ob),
				minf(1.0, 0.21 * ob),
				minf(1.0, 0.23 * ob),
				clampf(0.62 * ob, 0.0, 1.0)
			)
			for poly in screen_polygons:
				var closed := poly.duplicate()
				closed.append(poly[0])
				draw_polyline(closed, land_outline, 1.0, true)

var _raw_polygons: Array = []
var _raw_borders: Array = []
var _points: Array[Vector2] = [] # Vector2(lat, lon)
var _map_rect: Rect2 = Rect2()
var _anim_time: float = 0.0

var _sub_viewport: SubViewport = null
var _static_canvas: _StaticMapCanvas = null
var _static_tex_rect: TextureRect = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

	_sub_viewport = SubViewport.new()
	_sub_viewport.transparent_bg = true
	_sub_viewport.disable_3d = true
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_sub_viewport)

	_static_canvas = _StaticMapCanvas.new()
	_sub_viewport.add_child(_static_canvas)

	_static_tex_rect = TextureRect.new()
	_static_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_tex_rect.show_behind_parent = true
	_static_tex_rect.anchor_left = 0.0
	_static_tex_rect.anchor_top = 0.0
	_static_tex_rect.anchor_right = 1.0
	_static_tex_rect.anchor_bottom = 1.0
	_static_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP
	_static_tex_rect.texture = _sub_viewport.get_texture()
	add_child(_static_tex_rect)

	_load_land_data()
	_load_borders_data()
	_connect_settings()
	_rebuild_geometry()

func _load_land_data() -> void:
	if not FileAccess.file_exists(LAND_DATA_PATH):
		return
	var text := FileAccess.get_file_as_string(LAND_DATA_PATH)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Array:
		_raw_polygons = parsed

func _load_borders_data() -> void:
	if not FileAccess.file_exists(BORDERS_DATA_PATH):
		return
	var text := FileAccess.get_file_as_string(BORDERS_DATA_PATH)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Array:
		_raw_borders = parsed

func _connect_settings() -> void:
	var ss := get_node_or_null("/root/SettingsService")
	if ss == null:
		return
	if ss.has_signal("world_map_appearance_changed"):
		if not ss.world_map_appearance_changed.is_connected(_apply_appearance_from_settings):
			ss.world_map_appearance_changed.connect(_apply_appearance_from_settings)
	_apply_appearance_from_settings()

func _apply_appearance_from_settings() -> void:
	var ss := get_node_or_null("/root/SettingsService")
	if ss == null:
		return
	set_appearance(
		float(ss.get("world_map_outline_brightness")),
		float(ss.get("world_map_land_brightness")),
		bool(ss.get("world_map_show_borders"))
	)

func get_static_texture() -> Texture2D:
	if _sub_viewport == null:
		return null
	return _sub_viewport.get_texture()

func set_appearance(outline_brightness: float, land_brightness: float, show_borders: bool) -> void:
	if _static_canvas == null or _sub_viewport == null:
		return
	_static_canvas.outline_brightness = clampf(outline_brightness, 0.0, 2.5)
	_static_canvas.land_brightness = clampf(land_brightness, 0.0, 2.5)
	_static_canvas.show_borders = show_borders
	_static_canvas.queue_redraw()
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild_geometry()

func _process(delta: float) -> void:
	_anim_time += delta
	if visible and not _points.is_empty():
		queue_redraw()

func set_player_points(points: Array) -> void:
	_points.clear()
	for p in points:
		if p is Vector2:
			_points.append(p)
	queue_redraw()

func _rebuild_geometry() -> void:
	if _static_canvas == null or _sub_viewport == null:
		return

	_static_canvas.screen_polygons.clear()
	_static_canvas.border_lines.clear()
	_static_canvas.convex_chunks.clear()
	_static_canvas.land_dots = PackedVector2Array()
	_static_canvas.grid_xs = PackedFloat32Array()
	_static_canvas.grid_ys = PackedFloat32Array()

	if size.x < 40.0 or size.y < 40.0 or _raw_polygons.is_empty():
		_map_rect = Rect2()
		_static_canvas.map_rect = Rect2()
		return

	var vp_size := Vector2i(maxi(1, int(round(size.x))), maxi(1, int(round(size.y))))
	_sub_viewport.size = vp_size
	_static_canvas.size = Vector2(vp_size)

	var target_aspect := (LON_MAX - LON_MIN) / (LAT_MAX - LAT_MIN) * 0.80
	var avail_w := float(vp_size.x)
	var avail_h := float(vp_size.y)
	var map_w := avail_w
	var map_h := map_w / target_aspect
	if map_h > avail_h:
		map_h = avail_h
		map_w = map_h * target_aspect

	var ox := (avail_w - map_w) * 0.5
	var oy := (avail_h - map_h) * 0.5
	_map_rect = Rect2(ox, oy, map_w, map_h)
	_static_canvas.map_rect = _map_rect

	for lon_step in range(-150, 181, 30):
		_static_canvas.grid_xs.append(_geo_to_screen(0.0, float(lon_step)).x)
	for lat_step in range(-40, 71, 20):
		_static_canvas.grid_ys.append(_geo_to_screen(float(lat_step), 0.0).y)

	for poly_coords in _raw_polygons:
		if not (poly_coords is Array):
			continue
		var pts := PackedVector2Array()
		for pair in poly_coords:
			if pair is Array and pair.size() >= 2:
				pts.append(_geo_to_screen(float(pair[1]), float(pair[0])))
		if pts.size() >= 3:
			_static_canvas.screen_polygons.append(pts)
			var tri_indices := Geometry2D.triangulate_polygon(pts)
			var idx := 0
			while idx + 2 < tri_indices.size():
				var a := pts[tri_indices[idx]]
				var b := pts[tri_indices[idx + 1]]
				var c := pts[tri_indices[idx + 2]]
				if absf((b - a).cross(c - a)) > 0.25:
					_static_canvas.convex_chunks.append(PackedVector2Array([a, b, c]))
				idx += 3

	for border_coords in _raw_borders:
		if not (border_coords is Array):
			continue
		var b_pts := PackedVector2Array()
		for pair in border_coords:
			if pair is Array and pair.size() >= 2:
				b_pts.append(_geo_to_screen(float(pair[1]), float(pair[0])))
		if b_pts.size() >= 2:
			_static_canvas.border_lines.append(b_pts)

	var step := clampf(map_w / 120.0, 5.0, 9.0)
	var y := _map_rect.position.y + step * 0.5
	while y < _map_rect.end.y:
		var x := _map_rect.position.x + step * 0.5
		while x < _map_rect.end.x:
			var pt := Vector2(x, y)
			if _is_land(pt):
				_static_canvas.land_dots.append(pt)
			x += step
		y += step

	_static_canvas.queue_redraw()
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _is_land(pt: Vector2) -> bool:
	for poly in _static_canvas.screen_polygons:
		if Geometry2D.is_point_in_polygon(pt, poly):
			return true
	return false

func _geo_to_screen(lat: float, lon: float) -> Vector2:
	var u := clampf((lon - LON_MIN) / (LON_MAX - LON_MIN), 0.0, 1.0)
	var v := clampf(1.0 - (lat - LAT_MIN) / (LAT_MAX - LAT_MIN), 0.0, 1.0)
	return Vector2(
		_map_rect.position.x + u * _map_rect.size.x,
		_map_rect.position.y + v * _map_rect.size.y
	)

func _draw() -> void:
	if _map_rect.size.x <= 1.0 or _map_rect.size.y <= 1.0:
		return

	# Каждый кадр рисуются только живые лаймовые точки игроков
	for i in range(_points.size()):
		var geo := _points[i]
		var pos := _geo_to_screen(geo.x, geo.y)
		var phase := float(i) * 1.37 + geo.x * 0.13 + geo.y * 0.09
		var pulse := 0.5 + 0.5 * sin(_anim_time * 2.6 + phase)

		var glow_col := LIME_GLOW
		glow_col.a = 0.15 + 0.07 * pulse
		draw_circle(pos, 9.5 + pulse * 3.5, glow_col)

		var mid_col := LIME_BRIGHT
		mid_col.a = 0.32 + 0.14 * pulse
		draw_circle(pos, 5.0 + pulse * 1.4, mid_col)

		var core_col := LIME_CORE
		core_col.a = 0.96
		draw_circle(pos, 2.3, core_col)

		var wave_t := fmod(_anim_time * 0.55 + phase * 0.25, 1.0)
		var wave_r := 2.5 + wave_t * 14.0
		var wave_a := (1.0 - wave_t) * 0.36
		if wave_a > 0.02:
			var arc_col := LIME_BRIGHT
			arc_col.a = wave_a
			draw_arc(pos, wave_r, 0.0, TAU, 20, arc_col, 1.1, true)
