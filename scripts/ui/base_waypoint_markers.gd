extends Control

# ==============================================================================
# WaypointMarkers (BaseWaypointMarkers) — маркеры целей сквозь стены (v0.5)
# Отслеживает: мяч, базы команд и кольца ворот.
# Точная проекция на экран и фиксация на краях с защитой от наложения на панель счёта.
# ==============================================================================

var drone: Node3D = null
const I18nScript = preload("res://scripts/core/i18n.gd")
var camera: Camera3D = null

# Цели
var ball_node: Node3D = null
var gate_blue_pos: Vector3 = Vector3(0.0, GameRules.RING_CENTER_Y + GameRules.GATE_MARKER_LIFT, -GameRules.GOAL_Z_FACE)
var gate_orange_pos: Vector3 = Vector3(0.0, GameRules.RING_CENTER_Y + GameRules.GATE_MARKER_LIFT, GameRules.GOAL_Z_FACE)
var _gates_found: bool = false
var _search_timer: float = 0.0

# Маркеры
class MarkerItem:
	var root: Control
	var dot: Control
	var label: Label
	var color: Color
	var title: String
	var is_visible: bool = true
	var last_dist_int: int = -1
	var last_scale: float = -1.0

var _markers: Dictionary = {} # String -> MarkerItem
var _ss: Node = null
var _pattern_target_pos: Vector3 = Vector3.ZERO
var _has_pattern_target: bool = false
var _pattern_door_target_pos: Vector3 = Vector3.ZERO
var _has_pattern_door_target: bool = false

const MARGIN_X: float = 55.0
const MARGIN_BOTTOM: float = 40.0
const MARGIN_TOP: float = 65.0 # Защита от перекрытия верхней плашки счёта

func _ready() -> void:
	add_to_group("waypoint_markers")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ss = get_node_or_null("/root/SettingsService")
	_setup_markers()
	_update_positions_from_scene()

func _setup_markers() -> void:
	# 1. Мяч
	_markers["ball"] = _create_marker("ball", Color(1.0, 0.95, 0.2), I18nScript.t("BALL"), true)

	# 2. Ворота (T2: маркеры баз удалены)
	_markers["gate_blue"] = _create_marker("gate_blue", Color(0.2, 0.8, 1.0), I18nScript.t("BLUE GOAL"), false, true)
	_markers["gate_orange"] = _create_marker("gate_orange", Color(1.0, 0.6, 0.1), I18nScript.t("ORANGE GOAL"), false, true)

	# 3. Чекпоинт паттерн-двери (🟢)
	_markers["pattern_cp"] = _create_marker("pattern_cp", Color(0.32, 0.88, 0.55), I18nScript.t("CHECKPOINT"), false, false, "dot_green")
	_markers["pattern_cp"].label.visible = true
	_markers["pattern_cp"].root.visible = false

	# 4. Паттерн-дверь открыта (🚪)
	_markers["pattern_door"] = _create_marker("pattern_door", Color(0.32, 0.88, 0.55), "", false, false, "door")
	_markers["pattern_door"].label.visible = false
	_markers["pattern_door"].root.visible = false

func _create_marker(marker_id: String, col: Color, title: String, is_diamond: bool, is_ring: bool = false, icon_name: String = "ball") -> MarkerItem:
	var item = MarkerItem.new()
	item.color = col
	item.title = title

	var root = Control.new()
	root.name = "Marker_" + marker_id
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	item.root = root

	if is_ring:
		# Иконка ворот: полый светящийся круг (ТЗ v0.7 P3)
		var ring_panel = Panel.new()
		ring_panel.name = "Icon"
		ring_panel.custom_minimum_size = Vector2(20, 20)
		ring_panel.position = Vector2(-10, -10)
		var style = StyleBoxFlat.new()
		style.bg_color = Color(0, 0, 0, 0)
		style.border_width_left = 3
		style.border_width_right = 3
		style.border_width_top = 3
		style.border_width_bottom = 3
		style.border_color = col
		style.corner_radius_top_left = 10
		style.corner_radius_top_right = 10
		style.corner_radius_bottom_left = 10
		style.corner_radius_bottom_right = 10
		style.shadow_color = Color(0, 0, 0, 0.6)
		style.shadow_size = 3
		style.shadow_offset = Vector2.ZERO
		ring_panel.add_theme_stylebox_override("panel", style)
		root.add_child(ring_panel)
		item.dot = ring_panel
	else:
		# Встроенная SVG-иконка по центру метки
		var tint: Color = Color.WHITE if icon_name.begins_with("dot_") else col
		var dot := UIIcons.make_icon_rect(icon_name, 26, tint)
		dot.name = "Icon"
		dot.size = Vector2(26, 26)
		dot.position = Vector2(-13, -13)
		root.add_child(dot)
		item.dot = dot

	var lbl = Label.new()
	lbl.name = "DistLabel"
	lbl.text = "%dm" % 0 if title.is_empty() else "%s 0m" % title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(120, 20)
	lbl.add_theme_color_override("font_color", col)
	if is_ring:
		lbl.position = Vector2(-60, 12)
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		lbl.add_theme_constant_override("outline_size", 4)
	else:
		lbl.position = Vector2(-60, 10)
		lbl.add_theme_font_size_override("font_size", 11)
	root.add_child(lbl)
	lbl.visible = false
	item.label = lbl

	return item

func _update_positions_from_scene(delta: float = 999.0) -> void:
	if not is_inside_tree() or not get_tree().current_scene:
		return
	var scene = get_tree().current_scene

	var need_ball: bool = (not ball_node or not is_instance_valid(ball_node))
	var need_gates: bool = not _gates_found
	if not need_ball and not need_gates:
		return

	_search_timer += delta
	if _search_timer < 0.5:
		return
	_search_timer = 0.0

	# Мяч
	if need_ball:
		ball_node = scene.find_child("FootballBall", true, false) as Node3D

	# Ворота (позиция берётся из якоря GateAnchor, T2)
	if need_gates:
		var gb = scene.find_child("Goal_blue", true, false)
		var go = scene.find_child("Goal_orange", true, false)
		var ab = gb.get_node_or_null("GateAnchor") if gb else null
		var ao = go.get_node_or_null("GateAnchor") if go else null
		gate_blue_pos   = ab.global_position if ab else Vector3(0.0, GameRules.RING_CENTER_Y + GameRules.GATE_MARKER_LIFT, -GameRules.GOAL_Z_FACE)
		gate_orange_pos = ao.global_position if ao else Vector3(0.0, GameRules.RING_CENTER_Y + GameRules.GATE_MARKER_LIFT,  GameRules.GOAL_Z_FACE)
		_gates_found = (ab != null and ao != null)

func _process(_delta: float) -> void:
	if not drone:
		var p = get_parent()
		drone = p.get_parent() if p else null

	if not camera and drone:
		camera = drone.get_node_or_null("Camera3D") as Camera3D

	if not camera or not is_instance_valid(camera):
		return

	_update_positions_from_scene(_delta)

	# Проверка удержания мяча текущим игроком
	var drone_has_ball = false
	if drone and "player_state" in drone and drone.player_state:
		drone_has_ball = drone.player_state.has_ball

	# Обновление мяча
	var ball_pos = Vector3.ZERO
	var ball_valid = false
	if is_instance_valid(ball_node) and ball_node.is_visible_in_tree():
		ball_pos = ball_node.global_position
		ball_valid = true

	# Метка мяча заменена на 3D тонкий желтый контур сквозь стены
	if _markers.has("ball"):
		_markers["ball"].root.visible = false

	# Обновление ворот
	_update_marker(_markers["gate_blue"], gate_blue_pos)
	_update_marker(_markers["gate_orange"], gate_orange_pos)
	var ss_wm = get_node_or_null("/root/SettingsService")
	var gr_wm = get_node_or_null("/root/GameRules")
	var is_duel_wm: bool = gr_wm != null and gr_wm.has_method("is_duel") and gr_wm.is_duel()
	var gates_on: bool = (not is_duel_wm) and (ss_wm.show_gate_markers if ss_wm and "show_gate_markers" in ss_wm else true)
	_markers["gate_blue"].root.visible = gates_on
	_markers["gate_orange"].root.visible = gates_on

	# Обновление маркера следующего чекпоинта паттерн-двери (🔵)
	if _has_pattern_target and _markers.has("pattern_cp"):
		_update_marker(_markers["pattern_cp"], _pattern_target_pos)
		_markers["pattern_cp"].root.visible = true
	elif _markers.has("pattern_cp"):
		_markers["pattern_cp"].root.visible = false

	# Обновление маркера открытой паттерн-двери (🚪)
	if _has_pattern_door_target and _markers.has("pattern_door"):
		_update_marker(_markers["pattern_door"], _pattern_door_target_pos)
		_markers["pattern_door"].root.visible = true
	elif _markers.has("pattern_door"):
		_markers["pattern_door"].root.visible = false

func set_pattern_target(pos: Vector3) -> void:
	_pattern_target_pos = pos
	_has_pattern_target = true
	if _markers.has("pattern_cp"):
		_markers["pattern_cp"].label.visible = true
		_markers["pattern_cp"].root.visible = true

func clear_pattern_target() -> void:
	_has_pattern_target = false
	if _markers.has("pattern_cp"):
		_markers["pattern_cp"].root.visible = false

func set_pattern_door_target(pos: Vector3) -> void:
	_pattern_door_target_pos = pos
	_has_pattern_door_target = true
	if _markers.has("pattern_door"):
		_markers["pattern_door"].label.visible = false
		_markers["pattern_door"].root.visible = true

func clear_pattern_door_target() -> void:
	_has_pattern_door_target = false
	if _markers.has("pattern_door"):
		_markers["pattern_door"].root.visible = false

func _update_marker(item: MarkerItem, target_pos: Vector3) -> void:
	if not item or not camera:
		return
	var vp = get_viewport()
	if not vp:
		return
	var vp_size = vp.get_visible_rect().size

	# Дистанция
	var dist: float = drone.global_position.distance_to(target_pos) if drone else 0.0
	var dist_int: int = int(round(dist))
	if item.label.visible and dist_int != item.last_dist_int:
		item.last_dist_int = dist_int
		if item.title.is_empty():
			item.label.text = "%dm" % dist_int
		else:
			item.label.text = "%s %dm" % [item.title, dist_int]
	
	# Адаптивный масштаб метки по дистанции
	var sc: float = clampf(1.0 - (dist - 10.0) * 0.015, 0.7, 1.25)
	if absf(sc - item.last_scale) > 0.002:
		item.last_scale = sc
		item.root.scale = Vector2(sc, sc)
	if _ss and _ss.has_method("get_marker_alpha"):
		item.root.modulate.a = _ss.get_marker_alpha(dist, 12.0, 110.0, 0.25)

	# Проекция в пространство камеры
	var cam_trans = camera.global_transform
	var local_pos = cam_trans.affine_inverse() * target_pos
	var in_front = local_pos.z < 0.0

	var screen_pos = camera.unproject_position(target_pos)

	var in_screen = (
		in_front
		and screen_pos.x >= MARGIN_X
		and screen_pos.x <= vp_size.x - MARGIN_X
		and screen_pos.y >= MARGIN_TOP
		and screen_pos.y <= vp_size.y - MARGIN_BOTTOM
	)

	if in_screen:
		item.root.position = screen_pos
	else:
		item.root.position = _project_to_screen_edge(local_pos, vp_size)

func _project_to_screen_edge(local_pos: Vector3, vp_size: Vector2) -> Vector2:
	var center = Vector2(vp_size.x * 0.5, (vp_size.y + MARGIN_TOP - MARGIN_BOTTOM) * 0.5)

	# В пространстве камеры: +X вправо, +Y вверх, -Z вперед, +Z назад
	# На экране: +X вправо, +Y вниз (-local_pos.y)
	var dir2d = Vector2(local_pos.x, -local_pos.y)

	if dir2d.length_squared() < 0.0001:
		dir2d = Vector2(0.0, 1.0)
	else:
		dir2d = dir2d.normalized()

	return _ray_rect_edge(center, dir2d, vp_size)

func _ray_rect_edge(origin: Vector2, dir: Vector2, rect_size: Vector2) -> Vector2:
	var min_x = MARGIN_X
	var max_x = rect_size.x - MARGIN_X
	var min_y = MARGIN_TOP
	var max_y = rect_size.y - MARGIN_BOTTOM

	var best_t = INF

	if dir.x > 0.0001:
		var t = (max_x - origin.x) / dir.x
		if t > 0.0:
			var y = origin.y + t * dir.y
			if y >= min_y - 0.01 and y <= max_y + 0.01:
				best_t = minf(best_t, t)
	elif dir.x < -0.0001:
		var t = (min_x - origin.x) / dir.x
		if t > 0.0:
			var y = origin.y + t * dir.y
			if y >= min_y - 0.01 and y <= max_y + 0.01:
				best_t = minf(best_t, t)

	if dir.y > 0.0001:
		var t = (max_y - origin.y) / dir.y
		if t > 0.0:
			var x = origin.x + t * dir.x
			if x >= min_x - 0.01 and x <= max_x + 0.01:
				best_t = minf(best_t, t)
	elif dir.y < -0.0001:
		var t = (min_y - origin.y) / dir.y
		if t > 0.0:
			var x = origin.x + t * dir.x
			if x >= min_x - 0.01 and x <= max_x + 0.01:
				best_t = minf(best_t, t)

	if best_t == INF or best_t < 0.0:
		return Vector2(clampf(origin.x + dir.x * 2000.0, min_x, max_x),
					   clampf(origin.y + dir.y * 2000.0, min_y, max_y))

	return origin + dir * best_t
