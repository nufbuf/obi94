class_name MinimapHud
extends Control

# ==============================================================================
# MinimapHud — Настраиваемая 2D-миникарта режима «Заморозка» (П5б, Этап 4.8)
# - Интеграция с hud_layout (свободное перетаскивание и масштаб в редакторе HUD)
# - Обновление 1:1 с частотой экрана (без дискретного 25 Гц лага)
# - Бессрывное извлечение горизонтального курса камеры при любом крене/тангаже
# - Учёт поворота (basis) и тонких стен в rebuild_map_cache()
# - GPU-клиппинг через CanvasItem.CLIP_CHILDREN_ONLY и draw_set_transform_matrix()
# - Семантический Z-slice (крыши над дроном скрыты, стены текущего уровня чёткие)
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")

const DEFAULT_WORLD_RANGE: float = 85.0
const HEIGHT_DIFF_THRESHOLD: float = 3.0
const SLICE_HALF_BAND: float = 3.2
const SLICE_DRAW_HALF_BAND: float = 1.4
const MAX_CACHED_OBSTACLES: int = 240
const MAP_SIZE_PX: float = 180.0
const EDGE_MARGIN_PX: float = 14.0

const SHAPE_CIRCLE: int = 0
const SHAPE_SQUARE: int = 1
const ROT_PLAYER_UP: int = 0
const ROT_STATIC: int = 1

var world_range: float = DEFAULT_WORLD_RANGE
var shape_mode: int = SHAPE_CIRCLE
var rotation_mode: int = ROT_PLAYER_UP
var map_size_px: float = MAP_SIZE_PX
var corner_preset: int = 1
var offset_px: Vector2 = Vector2.ZERO
var map_alpha: float = 0.85

var _player_pos: Vector3 = Vector3.ZERO
var _player_fwd_xz: Vector2 = Vector2(0.0, -1.0)
var _player_y: float = 0.0
var _player_team: String = ""
var _entries: Array = []

var _static_rects: Array[Rect2] = []
var _static_obstacles: Array[Dictionary] = []
var _arena_bounds_xz: Rect2 = Rect2()
var _arena_bounds_poly: PackedVector2Array = PackedVector2Array()
var _has_arena_bounds: bool = false
var _map_cache_built: bool = false

const REDRAW_INTERVAL: float = 1.0 / 60.0

var _pulse_time: float = 0.0
var _redraw_acc: float = 0.0
var _redraw_dirty: bool = true
var _use_service_layout: bool = true

var _fg_diamond_buf: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _fg_arrow_buf: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _fg_tri_buf: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

var _bg_layer: Control = null
var _clip_mask: Control = null
var _world_layer: Control = null
var _fg_layer: Control = null


static func extract_stable_heading_xz(basis: Basis, prev_fwd_xz: Vector2 = Vector2(0.0, -1.0)) -> Vector2:
	var fwd: Vector3 = -basis.z
	var fwd_xz := Vector2(fwd.x, fwd.z)
	var fwd_len: float = fwd_xz.length()
	var alt_v: Vector3 = basis.y if fwd.y < 0.0 else -basis.y
	var alt_xz := Vector2(alt_v.x, alt_v.z)
	var alt_len: float = alt_xz.length()
	var w: float = smoothstep(0.08, 0.30, fwd_len)
	var dir := Vector2.ZERO
	if fwd_len > 0.0001:
		dir += (fwd_xz / fwd_len) * w
	if alt_len > 0.0001:
		dir += (alt_xz / alt_len) * (1.0 - w)
	if dir.length_squared() > 0.0001:
		return dir.normalized()
	if prev_fwd_xz.length_squared() > 0.0001:
		return prev_fwd_xz.normalized()
	return Vector2(0.0, -1.0)


static func world_to_minimap(
	world_pos: Vector3,
	player_pos: Vector3,
	player_forward_xz: Vector2,
	map_radius_px: float,
	p_world_range: float = DEFAULT_WORLD_RANGE,
	p_rotation_mode: int = ROT_PLAYER_UP,
	p_shape_mode: int = SHAPE_CIRCLE
) -> Dictionary:
	var fwd: Vector2 = Vector2(0.0, -1.0)
	if p_rotation_mode == ROT_PLAYER_UP:
		fwd = player_forward_xz.normalized() if player_forward_xz.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var rel: Vector2 = Vector2(world_pos.x - player_pos.x, world_pos.z - player_pos.z)
	var dist: float = rel.length()
	var local_x: float = rel.dot(right)
	var local_fwd: float = rel.dot(fwd)

	var scale_px: float = map_radius_px / maxf(1.0, p_world_range)
	var raw_offset := Vector2(local_x * scale_px, -local_fwd * scale_px)
	var max_r: float = maxf(4.0, map_radius_px - 9.0)
	var clamped: bool = false
	if p_shape_mode == SHAPE_SQUARE:
		var cx: float = clampf(raw_offset.x, -max_r, max_r)
		var cy: float = clampf(raw_offset.y, -max_r, max_r)
		clamped = not is_equal_approx(cx, raw_offset.x) or not is_equal_approx(cy, raw_offset.y)
		raw_offset = Vector2(cx, cy)
	else:
		if raw_offset.length() > max_r:
			raw_offset = raw_offset.normalized() * max_r
			clamped = true
	return {
		"offset": raw_offset,
		"clamped": clamped,
		"dist": dist,
	}


static func compute_height_indicator(target_y: float, player_y: float, threshold: float = HEIGHT_DIFF_THRESHOLD) -> int:
	var dy: float = target_y - player_y
	if dy > threshold:
		return 1
	if dy < -threshold:
		return -1
	return 0


static func classify_obstacle_slice(
	min_y: float,
	max_y: float,
	drone_y: float,
	half_band: float = SLICE_HALF_BAND,
	is_slab: bool = false
) -> int:
	# 0 = скрыто, 1 = контур ниже / перекрытие под дроном, 2 = текущий слой дрона
	if is_slab:
		if drone_y < min_y:
			return 0
		if drone_y <= max_y + 12.0:
			return 1
		return 0
	if min_y > drone_y + half_band:
		return 0
	if drone_y <= max_y + half_band and drone_y >= min_y - half_band:
		return 2
	if max_y < drone_y - half_band and max_y >= drone_y - maxf(half_band * 2.2, 16.0):
		return 1
	return 0


func _init() -> void:
	name = "FreezeMinimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_layers()
	_apply_layout()


func _ready() -> void:
	name = "FreezeMinimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_layers()
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()
	if _use_service_layout:
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(apply_settings_from_service):
			vp.size_changed.connect(apply_settings_from_service)
		var ss: Node = get_node_or_null("/root/SettingsService")
		if ss != null:
			if ss.has_signal("hud_visual_settings_changed") and not ss.hud_visual_settings_changed.is_connected(apply_settings_from_service):
				ss.hud_visual_settings_changed.connect(apply_settings_from_service)
			apply_settings_from_service()
			return
	_apply_layout()
	_redraw_static_layers()
	_redraw_dynamic_layers()


func _ensure_layers() -> void:
	if _bg_layer != null:
		return

	_bg_layer = Control.new()
	_bg_layer.name = "MinimapBgLayer"
	_bg_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_layer.draw.connect(_on_draw_bg)
	add_child(_bg_layer)

	_clip_mask = Control.new()
	_clip_mask.name = "MinimapClipMask"
	_clip_mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clip_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip_mask.draw.connect(_on_draw_mask)
	add_child(_clip_mask)

	_world_layer = Control.new()
	_world_layer.name = "MinimapWorldLayer"
	_world_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_layer.draw.connect(_on_draw_world)
	_clip_mask.add_child(_world_layer)

	_fg_layer = Control.new()
	_fg_layer.name = "MinimapFgLayer"
	_fg_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg_layer.draw.connect(_on_draw_fg)
	add_child(_fg_layer)


func _redraw_static_layers() -> void:
	if _bg_layer != null:
		_bg_layer.queue_redraw()
	if _clip_mask != null:
		_clip_mask.queue_redraw()


func _redraw_dynamic_layers() -> void:
	if _world_layer != null:
		_world_layer.queue_redraw()
	if _fg_layer != null:
		_fg_layer.queue_redraw()


func _get_draw_metrics() -> Dictionary:
	var rect_sz: Vector2 = size if size.x > 1.0 and size.y > 1.0 else Vector2(map_size_px, map_size_px)
	var center: Vector2 = rect_sz * 0.5
	var radius: float = maxf(8.0, minf(rect_sz.x, rect_sz.y) * 0.5 - 4.0)
	return {
		"size": rect_sz,
		"center": center,
		"radius": radius,
		"is_sq": (shape_mode == SHAPE_SQUARE),
	}


func apply_settings_from_service() -> void:
	if not is_inside_tree():
		return
	var ss: Node = get_node_or_null("/root/SettingsService")
	if ss == null:
		return
	shape_mode = clampi(int(ss.get("minimap_shape")) if "minimap_shape" in ss else SHAPE_CIRCLE, SHAPE_CIRCLE, SHAPE_SQUARE)
	rotation_mode = clampi(int(ss.get("minimap_rotation_mode")) if "minimap_rotation_mode" in ss else ROT_PLAYER_UP, ROT_PLAYER_UP, ROT_STATIC)
	world_range = clampf(float(ss.get("minimap_world_range")) if "minimap_world_range" in ss else DEFAULT_WORLD_RANGE, 35.0, 180.0)

	if ss.has_method("get_hud_widget_cfg"):
		var cfg: Dictionary = ss.get_hud_widget_cfg("minimap")
		var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)
		var al: float = clampf(float(cfg.get("alpha", 0.85)), 0.1, 1.0)
		var vp_size: Vector2 = Vector2(1920.0, 1080.0)
		var vp := get_viewport()
		if vp != null:
			var r_sz: Vector2 = vp.get_visible_rect().size
			if r_sz.x > 1.0 and r_sz.y > 1.0:
				vp_size = r_sz
		var base_l: float = -(MAP_SIZE_PX + EDGE_MARGIN_PX)
		var base_r: float = -EDGE_MARGIN_PX
		var base_t: float = EDGE_MARGIN_PX
		var base_b: float = MAP_SIZE_PX + EDGE_MARGIN_PX
		var pivot := Vector2(MAP_SIZE_PX, 0.0)
		var off_raw: Vector2 = ss.virtual_offset_to_viewport(cfg.get("offset", Vector2.ZERO), vp_size) if ss.has_method("virtual_offset_to_viewport") else Vector2.ZERO
		var base_pos := Vector2(vp_size.x + base_l, base_t)
		var base_size := Vector2(MAP_SIZE_PX, MAP_SIZE_PX)
		var off: Vector2 = ss.clamp_control_offset_to_viewport(base_pos, base_size, pivot, sc, off_raw, vp_size) if ss.has_method("clamp_control_offset_to_viewport") else off_raw
		map_size_px = MAP_SIZE_PX
		map_alpha = al
		modulate.a = al
		anchor_left = 1.0
		anchor_right = 1.0
		anchor_top = 0.0
		anchor_bottom = 0.0
		pivot_offset = pivot
		scale = Vector2(sc, sc)
		offset_left = base_l + off.x
		offset_right = base_r + off.x
		offset_top = base_t + off.y
		offset_bottom = base_b + off.y
		custom_minimum_size = base_size
		size = base_size
		_redraw_static_layers()
		_redraw_dynamic_layers()
		return

	var cfg_legacy := {
		"shape": shape_mode,
		"world_range": world_range,
		"size_px": ss.get("minimap_size_px") if "minimap_size_px" in ss else MAP_SIZE_PX,
		"corner": ss.get("minimap_corner") if "minimap_corner" in ss else 1,
		"offset_x": ss.get("minimap_offset_x") if "minimap_offset_x" in ss else 0.0,
		"offset_y": ss.get("minimap_offset_y") if "minimap_offset_y" in ss else 0.0,
		"alpha": ss.get("minimap_alpha") if "minimap_alpha" in ss else 0.85,
		"rotation_mode": rotation_mode,
	}
	apply_config(cfg_legacy)


func apply_config(cfg: Dictionary, update_anchors: bool = true) -> void:
	shape_mode = clampi(int(cfg.get("shape", shape_mode)), SHAPE_CIRCLE, SHAPE_SQUARE)
	rotation_mode = clampi(int(cfg.get("rotation_mode", rotation_mode)), ROT_PLAYER_UP, ROT_STATIC)
	world_range = clampf(float(cfg.get("world_range", world_range)), 35.0, 180.0)
	map_size_px = clampf(float(cfg.get("size_px", map_size_px)), 120.0, 300.0)
	corner_preset = clampi(int(cfg.get("corner", corner_preset)), 0, 3)
	offset_px = Vector2(
		clampf(float(cfg.get("offset_x", offset_px.x)), -300.0, 300.0),
		clampf(float(cfg.get("offset_y", offset_px.y)), -300.0, 300.0)
	)
	map_alpha = clampf(float(cfg.get("alpha", map_alpha)), 0.10, 1.0)
	modulate.a = map_alpha
	if update_anchors:
		scale = Vector2.ONE
		pivot_offset = Vector2.ZERO
		_apply_layout()
	else:
		custom_minimum_size = Vector2(map_size_px, map_size_px)
		size = Vector2(map_size_px, map_size_px)
	_redraw_static_layers()
	_redraw_dynamic_layers()


func _apply_layout() -> void:
	var sz: float = map_size_px
	var m: float = EDGE_MARGIN_PX
	match corner_preset:
		0:
			anchor_left = 0.0
			anchor_right = 0.0
			anchor_top = 0.0
			anchor_bottom = 0.0
			offset_left = m + offset_px.x
			offset_right = m + sz + offset_px.x
			offset_top = m + offset_px.y
			offset_bottom = m + sz + offset_px.y
		2:
			anchor_left = 0.0
			anchor_right = 0.0
			anchor_top = 1.0
			anchor_bottom = 1.0
			offset_left = m + offset_px.x
			offset_right = m + sz + offset_px.x
			offset_top = -(sz + m) + offset_px.y
			offset_bottom = -m + offset_px.y
		3:
			anchor_left = 1.0
			anchor_right = 1.0
			anchor_top = 1.0
			anchor_bottom = 1.0
			offset_left = -(sz + m) + offset_px.x
			offset_right = -m + offset_px.x
			offset_top = -(sz + m) + offset_px.y
			offset_bottom = -m + offset_px.y
		_:
			anchor_left = 1.0
			anchor_right = 1.0
			anchor_top = 0.0
			anchor_bottom = 0.0
			offset_left = -(sz + m) + offset_px.x
			offset_right = -m + offset_px.x
			offset_top = m + offset_px.y
			offset_bottom = m + sz + offset_px.y
	custom_minimum_size = Vector2(sz, sz)
	size = Vector2(sz, sz)


func _apply_top_right_layout() -> void:
	corner_preset = 1
	offset_px = Vector2.ZERO
	_apply_layout()


static func _make_closed_polyline(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array(poly)
	if poly.size() > 0:
		out.append(poly[0])
	return out


static func _make_rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
	])


static func _compute_box_footprint(xf: Transform3D, full_size: Vector3) -> Dictionary:
	var h: Vector3 = full_size * 0.5
	var min_y: float = INF
	var max_y: float = -INF
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var pts_xz := PackedVector2Array()
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var w: Vector3 = xf * Vector3(h.x * sx, h.y * sy, h.z * sz)
				min_y = minf(min_y, w.y)
				max_y = maxf(max_y, w.y)
				min_x = minf(min_x, w.x)
				max_x = maxf(max_x, w.x)
				min_z = minf(min_z, w.z)
				max_z = maxf(max_z, w.z)
				pts_xz.append(Vector2(w.x, w.z))

	var up_n: Vector3 = xf.basis.y.normalized()
	var poly := PackedVector2Array()
	if absf(up_n.y) > 0.92:
		var c0: Vector3 = xf * Vector3(-h.x, 0.0, -h.z)
		var c1: Vector3 = xf * Vector3(h.x, 0.0, -h.z)
		var c2: Vector3 = xf * Vector3(h.x, 0.0, h.z)
		var c3: Vector3 = xf * Vector3(-h.x, 0.0, h.z)
		poly = PackedVector2Array([
			Vector2(c0.x, c0.z),
			Vector2(c1.x, c1.z),
			Vector2(c2.x, c2.z),
			Vector2(c3.x, c3.z),
		])
	else:
		poly = Geometry2D.convex_hull(pts_xz)
		if poly.size() > 3 and poly[0].is_equal_approx(poly[poly.size() - 1]):
			poly.remove_at(poly.size() - 1)
	if poly.size() < 3:
		poly = _make_rect_poly(Rect2(min_x, min_z, maxf(0.1, max_x - min_x), maxf(0.1, max_z - min_z)))
	return {
		"rect": Rect2(min_x, min_z, max_x - min_x, max_z - min_z),
		"poly": poly,
		"min_y": min_y,
		"max_y": max_y,
	}


static func _compute_disc_footprint(xf: Transform3D, radius_xz: float, height_y: float) -> Dictionary:
	var min_y: float = INF
	var max_y: float = -INF
	var poly := PackedVector2Array()
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	const SEGS: int = 10
	var hy: float = height_y * 0.5
	for i in range(SEGS):
		var ang: float = TAU * float(i) / float(SEGS)
		var lx: float = cos(ang) * radius_xz
		var lz: float = sin(ang) * radius_xz
		var w0: Vector3 = xf * Vector3(lx, -hy, lz)
		var w1: Vector3 = xf * Vector3(lx, hy, lz)
		min_y = minf(min_y, minf(w0.y, w1.y))
		max_y = maxf(max_y, maxf(w0.y, w1.y))
		var p_mid: Vector3 = (w0 + w1) * 0.5
		min_x = minf(min_x, minf(w0.x, w1.x))
		max_x = maxf(max_x, maxf(w0.x, w1.x))
		min_z = minf(min_z, minf(w0.z, w1.z))
		max_z = maxf(max_z, maxf(w0.z, w1.z))
		poly.append(Vector2(p_mid.x, p_mid.z))
	return {
		"rect": Rect2(min_x, min_z, max_x - min_x, max_z - min_z),
		"poly": poly,
		"min_y": min_y,
		"max_y": max_y,
	}


func _append_obstacle(rect: Rect2, poly: PackedVector2Array, min_y: float, max_y: float, local_ext: Vector3) -> void:
	if _static_obstacles.size() >= MAX_CACHED_OBSTACLES:
		return
	var center: Vector2 = rect.position + rect.size * 0.5
	var rad: float = rect.size.length() * 0.5
	var is_slab: bool = (local_ext.y <= 1.6) and (minf(local_ext.x, local_ext.z) >= 5.0 or (local_ext.x * local_ext.z) >= 36.0)
	_static_rects.append(rect)
	_static_obstacles.append({
		"rect": rect,
		"poly": poly,
		"poly_closed": _make_closed_polyline(poly),
		"center": center,
		"radius": rad,
		"min_y": min_y,
		"max_y": max_y,
		"is_slab": is_slab,
	})


func rebuild_map_cache(arena_root: Node) -> void:
	_static_rects.clear()
	_static_obstacles.clear()
	_has_arena_bounds = false
	_arena_bounds_xz = Rect2()
	_arena_bounds_poly = PackedVector2Array()
	_map_cache_built = true
	if arena_root == null or not is_instance_valid(arena_root):
		_redraw_dynamic_layers()
		return

	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF

	var stack: Array[Node] = [arena_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			if ch is Node:
				stack.append(ch)
		if cur is CollisionShape3D:
			if cur.get_parent() is CSGBox3D:
				continue
			var cs := cur as CollisionShape3D
			var shape := cs.shape
			if shape == null:
				continue
			var xf: Transform3D = cs.global_transform if cs.is_inside_tree() else Transform3D(cs.transform.basis, cs.position)
			var ext := _extract_shape_xyz_size(shape, xf.basis.get_scale())
			if ext.x <= 0.0 or ext.z <= 0.0:
				continue
			var fp: Dictionary = {}
			if shape is BoxShape3D:
				fp = _compute_box_footprint(xf, (shape as BoxShape3D).size)
			elif shape is CylinderShape3D:
				var cy := shape as CylinderShape3D
				fp = _compute_disc_footprint(xf, cy.radius, cy.height)
			elif shape is CapsuleShape3D:
				var cap := shape as CapsuleShape3D
				fp = _compute_disc_footprint(xf, cap.radius, cap.height)
			elif shape is SphereShape3D:
				var sp := shape as SphereShape3D
				fp = _compute_disc_footprint(xf, sp.radius, sp.radius * 2.0)
			else:
				continue

			var r_cs: Rect2 = fp["rect"]
			var y_min: float = float(fp["min_y"])
			var y_max: float = float(fp["max_y"])
			# Гигантский плоский пол используем только для границ арены; крыши выше уровня пола сохраняем для Z-slice
			if maxf(ext.x, ext.z) > 40.0 and ext.y <= 1.6 and y_max <= 1.5:
				min_x = minf(min_x, r_cs.position.x)
				max_x = maxf(max_x, r_cs.end.x)
				min_z = minf(min_z, r_cs.position.y)
				max_z = maxf(max_z, r_cs.end.y)
				continue
			if maxf(ext.x, ext.z) >= 1.2 and minf(ext.x, ext.z) >= 0.08 and ext.y >= 0.3:
				_append_obstacle(r_cs, fp["poly"] as PackedVector2Array, y_min, y_max, ext)
				min_x = minf(min_x, r_cs.position.x)
				max_x = maxf(max_x, r_cs.end.x)
				min_z = minf(min_z, r_cs.position.y)
				max_z = maxf(max_z, r_cs.end.y)
		elif cur is CSGBox3D:
			var box := cur as CSGBox3D
			var xf_b: Transform3D = box.global_transform if box.is_inside_tree() else Transform3D(box.transform.basis, box.position)
			var scl_b: Vector3 = xf_b.basis.get_scale()
			var ext_b := Vector3(absf(box.size.x * scl_b.x), absf(box.size.y * scl_b.y), absf(box.size.z * scl_b.z))
			var fp_b: Dictionary = _compute_box_footprint(xf_b, box.size)
			var r_b: Rect2 = fp_b["rect"]
			var by_min: float = float(fp_b["min_y"])
			var by_max: float = float(fp_b["max_y"])
			if ext_b.y <= 1.6 and maxf(ext_b.x, ext_b.z) > 40.0 and by_max <= 1.5:
				min_x = minf(min_x, r_b.position.x)
				max_x = maxf(max_x, r_b.end.x)
				min_z = minf(min_z, r_b.position.y)
				max_z = maxf(max_z, r_b.end.y)
				continue
			if maxf(ext_b.x, ext_b.z) >= 1.2 and minf(ext_b.x, ext_b.z) >= 0.08 and ext_b.y >= 0.3:
				_append_obstacle(r_b, fp_b["poly"] as PackedVector2Array, by_min, by_max, ext_b)
				min_x = minf(min_x, r_b.position.x)
				max_x = maxf(max_x, r_b.end.x)
				min_z = minf(min_z, r_b.position.y)
				max_z = maxf(max_z, r_b.end.y)

	if is_finite(min_x) and is_finite(max_x) and max_x > min_x and max_z > min_z:
		_arena_bounds_xz = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)
		_arena_bounds_poly = _make_closed_polyline(_make_rect_poly(_arena_bounds_xz))
		_has_arena_bounds = true
	_redraw_dynamic_layers()


static func _extract_shape_xz_size(shape: Shape3D, scl: Vector3) -> Vector2:
	var xyz: Vector3 = _extract_shape_xyz_size(shape, scl)
	return Vector2(xyz.x, xyz.z)


static func _extract_shape_xyz_size(shape: Shape3D, scl: Vector3) -> Vector3:
	if shape is BoxShape3D:
		var bs := shape as BoxShape3D
		return Vector3(absf(bs.size.x * scl.x), absf(bs.size.y * scl.y), absf(bs.size.z * scl.z))
	if shape is CylinderShape3D:
		var cy := shape as CylinderShape3D
		var d: float = cy.radius * 2.0 * maxf(absf(scl.x), absf(scl.z))
		return Vector3(d, absf(cy.height * scl.y), d)
	if shape is CapsuleShape3D:
		var cap := shape as CapsuleShape3D
		var d_c: float = cap.radius * 2.0 * maxf(absf(scl.x), absf(scl.z))
		return Vector3(d_c, absf(cap.height * scl.y), d_c)
	if shape is SphereShape3D:
		var sp := shape as SphereShape3D
		var d_s: float = sp.radius * 2.0 * maxf(absf(scl.x), maxf(absf(scl.y), absf(scl.z)))
		return Vector3(d_s, d_s, d_s)
	return Vector3.ZERO


func set_radar_snapshot(player_pos: Vector3, player_fwd_xz: Vector2, player_y: float, entries: Array, player_team: String = "") -> void:
	_player_pos = player_pos
	_player_fwd_xz = player_fwd_xz.normalized() if player_fwd_xz.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	_player_y = player_y
	_player_team = player_team
	_entries = entries
	_redraw_dirty = true


func set_preview_geometry(bounds_xz: Rect2, obstacles: Array) -> void:
	_arena_bounds_xz = bounds_xz
	_arena_bounds_poly = _make_closed_polyline(_make_rect_poly(bounds_xz))
	_has_arena_bounds = true
	_static_obstacles.clear()
	_static_rects.clear()
	for o in obstacles:
		if o is Dictionary and o.has("rect"):
			var r: Rect2 = o["rect"] as Rect2
			var poly: PackedVector2Array = o["poly"] if o.has("poly") else _make_rect_poly(r)
			var min_y: float = float(o.get("min_y", 0.0))
			var max_y: float = float(o.get("max_y", 6.0))
			var ext := Vector3(r.size.x, maxf(0.1, max_y - min_y), r.size.y)
			_append_obstacle(r, poly, min_y, max_y, ext)
	_redraw_dynamic_layers()


func _on_visibility_changed() -> void:
	set_process(is_visible_in_tree())


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_pulse_time += delta
	_redraw_acc += delta
	if _redraw_acc >= REDRAW_INTERVAL or (_redraw_dirty and _redraw_acc >= REDRAW_INTERVAL * 0.5):
		_redraw_acc = 0.0
		_redraw_dirty = false
		_redraw_dynamic_layers()


func _on_draw_bg() -> void:
	var m: Dictionary = _get_draw_metrics()
	var center: Vector2 = m["center"]
	var radius: float = float(m["radius"])
	var is_sq: bool = bool(m["is_sq"])

	var bg_col := Color(0.04, 0.07, 0.12, 0.86)
	var grid_col := Color(0.35, 0.78, 1.0, 0.15)
	if is_sq:
		var box_r := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
		_bg_layer.draw_rect(box_r, bg_col, true)
		var inner_r := Rect2(center - Vector2(radius * 0.5, radius * 0.5), Vector2(radius, radius))
		_bg_layer.draw_rect(inner_r, grid_col, false, 1.0)
		_bg_layer.draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), Color(1.0, 1.0, 1.0, 0.06), 1.0)
		_bg_layer.draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), Color(1.0, 1.0, 1.0, 0.06), 1.0)
	else:
		_bg_layer.draw_circle(center, radius, bg_col)
		_bg_layer.draw_arc(center, radius * 0.5, 0.0, TAU, 36, grid_col, 1.0, true)
		_bg_layer.draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), Color(1.0, 1.0, 1.0, 0.05), 1.0)
		_bg_layer.draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), Color(1.0, 1.0, 1.0, 0.05), 1.0)


func _on_draw_mask() -> void:
	var m: Dictionary = _get_draw_metrics()
	var center: Vector2 = m["center"]
	var radius: float = float(m["radius"])
	if bool(m["is_sq"]):
		var box_r := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
		_clip_mask.draw_rect(box_r, Color.WHITE, true)
	else:
		_clip_mask.draw_circle(center, radius, Color.WHITE)


func _on_draw_world() -> void:
	var m: Dictionary = _get_draw_metrics()
	var center: Vector2 = m["center"]
	var radius: float = float(m["radius"])
	var fwd_xz: Vector2 = _player_fwd_xz if rotation_mode == ROT_PLAYER_UP else Vector2(0.0, -1.0)
	var scale_px: float = radius / maxf(1.0, world_range)
	var player_xz := Vector2(_player_pos.x, _player_pos.z)

	var xf := Transform2D(
		Vector2(-fwd_xz.y, -fwd_xz.x) * scale_px,
		Vector2(fwd_xz.x, -fwd_xz.y) * scale_px,
		center
	) * Transform2D(0.0, -player_xz)
	_world_layer.draw_set_transform_matrix(xf)

	var stroke_1px: float = 1.1 / maxf(0.05, scale_px)
	var stroke_wall: float = 1.45 / maxf(0.05, scale_px)

	if _has_arena_bounds and _arena_bounds_poly.size() >= 4:
		_world_layer.draw_polyline(_arena_bounds_poly, Color(0.42, 0.80, 1.0, 0.34), stroke_wall, true)

	var cull_range_base: float = world_range * 1.45
	for obs in _static_obstacles:
		var is_slab: bool = bool(obs.get("is_slab", false))
		var slice_cls: int = classify_obstacle_slice(float(obs["min_y"]), float(obs["max_y"]), _player_y, SLICE_DRAW_HALF_BAND, is_slab)
		if slice_cls == 0:
			continue
		var obs_c: Vector2 = obs["center"]
		var max_d: float = cull_range_base + float(obs["radius"])
		if obs_c.distance_squared_to(player_xz) > max_d * max_d:
			continue
		var poly: PackedVector2Array = obs["poly"]
		var poly_closed: PackedVector2Array = obs["poly_closed"]
		if is_slab:
			_world_layer.draw_colored_polygon(poly, Color(0.50, 0.72, 0.88, 0.06))
			_world_layer.draw_polyline(poly_closed, Color(0.58, 0.78, 0.94, 0.16), stroke_1px, true)
		elif slice_cls == 2:
			_world_layer.draw_colored_polygon(poly, Color(0.55, 0.84, 1.0, 0.32))
			_world_layer.draw_polyline(poly_closed, Color(0.78, 0.95, 1.0, 0.72), stroke_wall, true)
		else:
			_world_layer.draw_colored_polygon(poly, Color(0.50, 0.72, 0.90, 0.07))
			_world_layer.draw_polyline(poly_closed, Color(0.60, 0.80, 0.96, 0.22), stroke_1px, true)

	_world_layer.draw_set_transform_matrix(Transform2D.IDENTITY)


func _on_draw_fg() -> void:
	var m: Dictionary = _get_draw_metrics()
	var center: Vector2 = m["center"]
	var radius: float = float(m["radius"])
	var is_sq: bool = bool(m["is_sq"])

	var border_col := Color(0.35, 0.78, 1.0, 0.74)
	if is_sq:
		var box_r := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
		_fg_layer.draw_rect(box_r, border_col, false, 1.8)
	else:
		_fg_layer.draw_arc(center, radius, 0.0, TAU, 48, border_col, 1.8, true)

	var fwd_xz: Vector2 = _player_fwd_xz if rotation_mode == ROT_PLAYER_UP else Vector2(0.0, -1.0)
	var right_xz := Vector2(-fwd_xz.y, fwd_xz.x)
	if rotation_mode == ROT_PLAYER_UP:
		_fg_layer.draw_line(center, center + Vector2(0.0, -radius * 0.90), Color(1.0, 1.0, 1.0, 0.10), 1.0)

	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 6.5)
	var scale_px: float = radius / maxf(1.0, world_range)
	var max_r: float = maxf(4.0, radius - 9.0)
	var max_r_sq: float = max_r * max_r

	for item in _entries:
		if not (item is Dictionary):
			continue
		var pos: Vector3 = item.get("pos", Vector3.ZERO)
		var is_tm: bool = bool(item.get("is_teammate", false))
		var status: int = int(item.get("status", 0))
		var progress: float = float(item.get("unfreeze_progress", 0.0))

		if not is_tm:
			if not GameRulesScript.FREEZE_MINIMAP_SHOW_ENEMIES:
				continue
			if status == 2:
				continue

		var rel_x: float = pos.x - _player_pos.x
		var rel_z: float = pos.z - _player_pos.z
		var dist_sq: float = rel_x * rel_x + rel_z * rel_z
		if not is_tm:
			var max_enemy_r: float = GameRulesScript.FREEZE_MINIMAP_ENEMY_RANGE
			if dist_sq > max_enemy_r * max_enemy_r:
				continue

		var local_x: float = rel_x * right_xz.x + rel_z * right_xz.y
		var local_fwd: float = rel_x * fwd_xz.x + rel_z * fwd_xz.y
		var raw_ox: float = local_x * scale_px
		var raw_oy: float = -local_fwd * scale_px
		if is_sq:
			raw_ox = clampf(raw_ox, -max_r, max_r)
			raw_oy = clampf(raw_oy, -max_r, max_r)
		else:
			var ro_sq: float = raw_ox * raw_ox + raw_oy * raw_oy
			if ro_sq > max_r_sq:
				var inv_len: float = max_r / sqrt(ro_sq)
				raw_ox *= inv_len
				raw_oy *= inv_len

		var mpos := Vector2(center.x + raw_ox, center.y + raw_oy)
		var h_ind: int = compute_height_indicator(pos.y, _player_y, HEIGHT_DIFF_THRESHOLD)
		var item_team: String = str(item.get("team", ""))

		if is_tm:
			if status == 2:
				var dc := Color(0.55, 0.60, 0.68, 0.48)
				_fg_layer.draw_line(mpos + Vector2(-3.5, -3.5), mpos + Vector2(3.5, 3.5), dc, 1.5)
				_fg_layer.draw_line(mpos + Vector2(-3.5, 3.5), mpos + Vector2(3.5, -3.5), dc, 1.5)
			elif status == 1:
				var ice_r: float = lerpf(4.8, 6.8, pulse)
				var ice_col := Color(0.40, 0.92, 1.0, lerpf(0.75, 1.0, pulse))
				_fg_diamond_buf[0] = mpos + Vector2(0.0, -ice_r)
				_fg_diamond_buf[1] = mpos + Vector2(ice_r, 0.0)
				_fg_diamond_buf[2] = mpos + Vector2(0.0, ice_r)
				_fg_diamond_buf[3] = mpos + Vector2(-ice_r, 0.0)
				_fg_layer.draw_colored_polygon(_fg_diamond_buf, ice_col)
				if progress > 0.01:
					_fg_layer.draw_arc(mpos, ice_r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 18, Color(0.85, 1.0, 0.55, 0.95), 2.0, true)
				_draw_height_arrow(mpos, h_ind, ice_col)
			else:
				var ally_col := Color(0.28, 0.90, 1.0, 0.95)
				if item_team == "blue":
					ally_col = Color(0.30, 0.76, 1.0, 0.95)
				elif item_team == "orange":
					ally_col = Color(1.0, 0.62, 0.24, 0.95)
				var fwd_raw: Vector2 = item.get("fwd_xz", Vector2(0.0, -1.0))
				var fwd_n: Vector2 = fwd_raw.normalized() if fwd_raw.length_squared() > 0.0001 else fwd_xz
				var rel_dir := Vector2(fwd_n.dot(right_xz), -fwd_n.dot(fwd_xz)).normalized()
				_draw_arrow_marker(mpos, rel_dir, 5.2, ally_col)
				_draw_height_arrow(mpos, h_ind, ally_col)
		else:
			var enemy_col := Color(1.0, 0.36, 0.28, 0.95)
			if item_team == "blue":
				enemy_col = Color(0.25, 0.68, 1.0, 0.95)
			elif item_team == "orange":
				enemy_col = Color(1.0, 0.45, 0.18, 0.95)
			if status == 1:
				enemy_col = Color(0.65, 0.85, 1.0, 0.72)
			_fg_layer.draw_circle(mpos, 4.2, enemy_col)
			_draw_height_arrow(mpos, h_ind, enemy_col)

	var self_col := Color(1.0, 1.0, 1.0, 0.98)
	if _player_team == "blue":
		self_col = Color(0.75, 0.93, 1.0, 0.98)
	elif _player_team == "orange":
		self_col = Color(1.0, 0.86, 0.68, 0.98)
	var self_dir := Vector2.UP
	if rotation_mode == ROT_STATIC:
		self_dir = Vector2(_player_fwd_xz.x, _player_fwd_xz.y).normalized()
	_draw_arrow_marker(center, self_dir, 6.5, self_col)


func _draw_arrow_marker(pos: Vector2, dir: Vector2, sz: float, col: Color) -> void:
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP
	var perp := Vector2(-d.y, d.x)
	_fg_arrow_buf[0] = pos + d * sz
	_fg_arrow_buf[1] = pos - d * (sz * 0.65) + perp * (sz * 0.65)
	_fg_arrow_buf[2] = pos - d * (sz * 0.30)
	_fg_arrow_buf[3] = pos - d * (sz * 0.65) - perp * (sz * 0.65)
	_fg_layer.draw_colored_polygon(_fg_arrow_buf, col)


func _draw_height_arrow(pos: Vector2, h_ind: int, col: Color) -> void:
	if h_ind == 0:
		return
	if h_ind > 0:
		var tip := pos + Vector2(0.0, -11.5)
		_fg_tri_buf[0] = tip
		_fg_tri_buf[1] = tip + Vector2(-3.2, 4.2)
		_fg_tri_buf[2] = tip + Vector2(3.2, 4.2)
		_fg_layer.draw_colored_polygon(_fg_tri_buf, col)
	else:
		var tip := pos + Vector2(0.0, 11.5)
		_fg_tri_buf[0] = tip
		_fg_tri_buf[1] = tip + Vector2(-3.2, -4.2)
		_fg_tri_buf[2] = tip + Vector2(3.2, -4.2)
		_fg_layer.draw_colored_polygon(_fg_tri_buf, col)
