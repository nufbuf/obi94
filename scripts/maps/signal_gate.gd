extends StaticBody3D

# signal_gate.gd: Сигнальная дверь, активируемая касанием сигнальной рамки.
# Состояния:
# 0 - IDLE: силуэт открытой двери, в центре пишется номер связки (№X).
# 1 - COUNTDOWN: рамку коснулся дрон! Запускается обратный отсчёт (sig_delay сек).
#                На двери появляется зелёный круг, который сжимается и краснеет.
# 2 - CLOSED: время вышло — дверь материализуется (твёрдая). Дроны внутри зоны погибают.
#             Запускается таймер открытия (12 сек, ускоряется игроками рядом).
#             В центре круга пишется количество игроков рядом. По окончании дверь снова открыта.

enum State { IDLE, COUNTDOWN, CLOSED }

const CLOSE_TIME := 12.0
const PROXIMITY_RADIUS := 6.0

const SIGNAL_GATE_SHADER = preload("res://shaders/signal_gate.gdshader")
const SmartPathLine = preload("res://scripts/maps/smart_path_line.gd")

@export var sig_id: int = 1
@export var sig_delay: float = 3.0
@export var sig_close_time: float = CLOSE_TIME

var _state: State = State.IDLE
var _time_left: float = 0.0
var _nearby_drones_count: int = 0
var _prox_check_timer: float = 0.0

var _door_type: String = "sig_door_sq"
var _base_color: Color = Color(0.88, 0.82, 0.95, 1.0)
var _scale_vec: Vector3 = Vector3.ONE
var _door_size: Vector3 = Vector3(4.0, 4.0, 0.24)

var _mesh_inst: MeshInstance3D
var _coll_shape: CollisionShape3D
var _trigger_area: Area3D
var _trigger_coll: CollisionShape3D

var _shader_mat: ShaderMaterial
var _overlapping_drones: Array[Node3D] = []

var _lbl_front: Label3D
var _lbl_back: Label3D
var _lbl_count_front: Label3D
var _lbl_count_back: Label3D

var replay_active: bool = false
var _path_line: SmartPathLine = null

func _init() -> void:
	collision_layer = 0
	collision_mask = 0

func _ready() -> void:
	add_to_group("signal_gates")
	call_deferred("_setup_path_line")

func _setup_path_line() -> void:
	if _path_line == null or not is_instance_valid(_path_line):
		_path_line = SmartPathLine.new()
		_path_line.name = "SignalPathLine"
		_path_line.set_line_color(Color(0.76, 0.56, 1.0, 0.85))
		add_child(_path_line)
	
	var frame_pos: Vector3 = Vector3.ZERO
	var found: bool = false
	var tree := get_tree()
	if tree != null:
		var frames := tree.get_nodes_in_group("signal_frames")
		for f in frames:
			if ("sig_id" in f) and f.sig_id == self.sig_id:
				frame_pos = f.global_position if f.is_inside_tree() else f.position
				found = true
				break
	
	if found:
		var space := get_world_3d().direct_space_state if (is_inside_tree() and get_world_3d()) else null
		var my_pos := global_position if is_inside_tree() else position
		_path_line.build_path([frame_pos, my_pos], space)

func setup(type: String, s: Vector3, col: Color, mesh: Mesh, p_id: int = 1, p_delay: float = 3.0, p_close_time: float = CLOSE_TIME) -> void:
	add_to_group("signal_gates")
	_door_type = type
	_scale_vec = s
	_base_color = col
	sig_id = p_id
	sig_delay = p_delay
	sig_close_time = maxf(0.5, p_close_time)
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = SIGNAL_GATE_SHADER
	_shader_mat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
	_shader_mat.set_shader_parameter("accent_color", Vector3(0.76, 0.56, 1.0))
	_shader_mat.set_shader_parameter("alpha", 0.35)
	_shader_mat.set_shader_parameter("emission_mult", 0.6)
	_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_shader_mat.set_shader_parameter("is_circle_door", _door_type == "sig_door_circle")
	_shader_mat.set_shader_parameter("is_solid", false)
	_shader_mat.set_shader_parameter("circle_visible", false)
	_shader_mat.set_shader_parameter("circle_radius", 0.0)
	_shader_mat.set_shader_parameter("circle_color", Vector3(0.15, 1.0, 0.25))
	
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = mesh
	_mesh_inst.material_override = _shader_mat
	add_child(_mesh_inst)
	
	# Коллайдер (активен только когда CLOSED)
	_coll_shape = CollisionShape3D.new()
	_coll_shape.shape = mesh.create_convex_shape()
	_coll_shape.disabled = true
	add_child(_coll_shape)
	
	collision_layer = 0
	collision_mask = 0
	
	# Зона триггера дронов
	_trigger_area = Area3D.new()
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 2 | 4 # Слой дронов (2) и мяча (4)
	_trigger_coll = CollisionShape3D.new()
	
	var depth: float = _door_size.z + 0.35
	if _door_type == "sig_door_circle":
		var csh := CylinderShape3D.new()
		csh.radius = _door_size.x * 0.5
		csh.height = depth
		_trigger_coll.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_trigger_coll.shape = csh
	else:
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(_door_size.x, _door_size.y, depth)
		_trigger_coll.shape = bsh
	_trigger_area.add_child(_trigger_coll)
	add_child(_trigger_area)
	_trigger_area.body_entered.connect(_on_body_entered)
	_trigger_area.body_exited.connect(_on_body_exited)
	
	# Метки номера связки сверху (строго односторонние)
	_lbl_front = _create_label()
	add_child(_lbl_front)
	
	_lbl_back = _create_label()
	_lbl_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_back)
	
	# Метки количества игроков в центре круга (видны только при CLOSED)
	_lbl_count_front = _create_label()
	_lbl_count_front.visible = false
	add_child(_lbl_count_front)
	
	_lbl_count_back = _create_label()
	_lbl_count_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_lbl_count_back.visible = false
	add_child(_lbl_count_back)
	
	_update_label_layout()
	
	_state = State.IDLE
	_time_left = 0.0
	_show_id_label()

func update_size(s: Vector3) -> void:
	_scale_vec = s
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_update_label_layout()

func _update_label_layout() -> void:
	var min_dim: float = minf(_door_size.x, _door_size.y)
	var id_target_h: float = min_dim * 0.16
	var id_px: float = id_target_h / 96.0
	var z_off: float = _door_size.z * 0.5 + 0.04
	var y_top: float = (_door_size.y * 0.5) * 0.83 - id_target_h * 0.55
	
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.font_size = 96
		_lbl_front.pixel_size = id_px
		_lbl_front.position = Vector3(0.0, y_top, z_off)
		_lbl_front.rotation_degrees = Vector3.ZERO
		_lbl_front.double_sided = false
		_lbl_front.render_priority = 6
		_lbl_front.outline_render_priority = 5
		_lbl_front.outline_size = 28
		_lbl_front.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.font_size = 96
		_lbl_back.pixel_size = id_px
		_lbl_back.position = Vector3(0.0, y_top, -z_off)
		_lbl_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_lbl_back.double_sided = false
		_lbl_back.render_priority = 6
		_lbl_back.outline_render_priority = 5
		_lbl_back.outline_size = 28
		_lbl_back.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	
	var count_target_h: float = min_dim * 0.22
	var count_px: float = count_target_h / 96.0
	if _lbl_count_front != null and is_instance_valid(_lbl_count_front):
		_lbl_count_front.font_size = 96
		_lbl_count_front.pixel_size = count_px
		_lbl_count_front.position = Vector3(0.0, 0.0, z_off)
		_lbl_count_front.rotation_degrees = Vector3.ZERO
		_lbl_count_front.double_sided = false
		_lbl_count_front.render_priority = 6
		_lbl_count_front.outline_render_priority = 5
		_lbl_count_front.outline_size = 28
		_lbl_count_front.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	if _lbl_count_back != null and is_instance_valid(_lbl_count_back):
		_lbl_count_back.font_size = 96
		_lbl_count_back.pixel_size = count_px
		_lbl_count_back.position = Vector3(0.0, 0.0, -z_off)
		_lbl_count_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_lbl_count_back.double_sided = false
		_lbl_count_back.render_priority = 6
		_lbl_count_back.outline_render_priority = 5
		_lbl_count_back.outline_size = 28
		_lbl_count_back.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)

func _create_label() -> Label3D:
	var lbl := Label3D.new()
	lbl.font_size = 96
	lbl.pixel_size = 0.01
	lbl.outline_size = 28
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.render_priority = 6
	lbl.outline_render_priority = 5
	lbl.visible = true
	return lbl

func _show_id_label() -> void:
	var txt := "№%d" % sig_id
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.text = txt
		_lbl_front.modulate = Color(0.82, 0.66, 1.0, 1.0)
		_lbl_front.visible = true
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.text = txt
		_lbl_back.modulate = Color(0.82, 0.66, 1.0, 1.0)
		_lbl_back.visible = true
	if _lbl_count_front != null and is_instance_valid(_lbl_count_front):
		_lbl_count_front.visible = false
	if _lbl_count_back != null and is_instance_valid(_lbl_count_back):
		_lbl_count_back.visible = false

func _show_count_label(count: int) -> void:
	var txt := str(count)
	if _lbl_count_front != null and is_instance_valid(_lbl_count_front):
		_lbl_count_front.text = txt
		_lbl_count_front.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_lbl_count_front.visible = true
	if _lbl_count_back != null and is_instance_valid(_lbl_count_back):
		_lbl_count_back.text = txt
		_lbl_count_back.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_lbl_count_back.visible = true
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.visible = true
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.visible = true

## Вызывается сигнальной рамкой при касании дроном
func trigger_activation() -> void:
	if _state == State.IDLE:
		_start_countdown()

func _start_countdown() -> void:
	_state = State.COUNTDOWN
	_time_left = maxf(sig_delay, 0.1)
	
	# Показываем круг, который будет уменьшаться и краснеть
	var min_dim: float = minf(_door_size.x, _door_size.y)
	_shader_mat.set_shader_parameter("is_solid", false)
	_shader_mat.set_shader_parameter("circle_visible", true)
	_shader_mat.set_shader_parameter("circle_radius", min_dim * 0.35)
	_shader_mat.set_shader_parameter("circle_color", Vector3(0.15, 1.0, 0.25))
	
	_show_id_label()

func _is_duel_mode() -> bool:
	if not is_inside_tree():
		return false
	var gr := get_node_or_null("/root/GameRules")
	return gr != null and gr.has_method("is_duel") and gr.is_duel()

func _hide_count_labels() -> void:
	if _lbl_count_front != null and is_instance_valid(_lbl_count_front):
		_lbl_count_front.visible = false
	if _lbl_count_back != null and is_instance_valid(_lbl_count_back):
		_lbl_count_back.visible = false

func _process(delta: float) -> void:
	if replay_active:
		return
	
	if _state == State.COUNTDOWN:
		_time_left -= delta
		var total_delay: float = maxf(sig_delay, 0.1)
		var progress: float = clampf((total_delay - _time_left) / total_delay, 0.0, 1.0)
		
		# Плавный переход цвета: зеленый -> желтый -> красный
		var start_col := Color(0.15, 1.0, 0.25)
		var mid_col := Color(1.0, 0.85, 0.1)
		var end_col := Color(1.0, 0.15, 0.1)
		var cur_col: Color = start_col.lerp(mid_col, progress * 2.0) if progress < 0.5 else mid_col.lerp(end_col, (progress - 0.5) * 2.0)
		
		var min_dim: float = minf(_door_size.x, _door_size.y)
		var max_radius: float = min_dim * 0.35
		var min_radius: float = min_dim * 0.02
		var cur_radius: float = lerpf(max_radius, min_radius, progress)
		
		_shader_mat.set_shader_parameter("circle_radius", cur_radius)
		_shader_mat.set_shader_parameter("circle_color", Vector3(cur_col.r, cur_col.g, cur_col.b))
		
		if _time_left <= 0.0:
			_close_door()
			
	elif _state == State.CLOSED:
		if _is_duel_mode():
			_time_left -= delta
		else:
			_prox_check_timer -= delta
			if _prox_check_timer <= 0.0:
				_prox_check_timer = 0.15
				var c := _count_nearby_alive_drones()
				if c != _nearby_drones_count:
					_nearby_drones_count = c
					_show_count_label(_nearby_drones_count)
			
			var speed_mult: float = clampf(0.6 + float(_nearby_drones_count) * 0.9, 0.6, 4.8)
			_time_left -= delta * speed_mult
		
		var c_dur: float = maxf(0.5, sig_close_time)
		var progress: float = clampf((c_dur - _time_left) / c_dur, 0.0, 1.0)
		
		var start_col := Color(0.15, 1.0, 0.25)
		var mid_col := Color(1.0, 0.85, 0.1)
		var end_col := Color(1.0, 0.15, 0.1)
		var cur_col: Color = start_col.lerp(mid_col, progress * 2.0) if progress < 0.5 else mid_col.lerp(end_col, (progress - 0.5) * 2.0)
		
		var min_dim: float = minf(_door_size.x, _door_size.y)
		var max_radius: float = min_dim * 0.35
		var min_radius: float = min_dim * 0.02
		var cur_radius: float = lerpf(max_radius, min_radius, progress)
		
		_shader_mat.set_shader_parameter("circle_radius", cur_radius)
		_shader_mat.set_shader_parameter("circle_color", Vector3(cur_col.r, cur_col.g, cur_col.b))
		
		if _time_left <= 0.0:
			_open_door()

func _close_door() -> void:
	_state = State.CLOSED
	_time_left = maxf(0.5, sig_close_time)
	if _is_duel_mode():
		_nearby_drones_count = 0
		_hide_count_labels()
	else:
		_nearby_drones_count = _count_nearby_alive_drones()
		_prox_check_timer = 0.15
		_show_count_label(_nearby_drones_count)
	
	_crush_drones_in_zone()
	_check_and_eject_ball()
	
	_coll_shape.disabled = false
	collision_layer = 1
	
	var min_dim: float = minf(_door_size.x, _door_size.y)
	_shader_mat.set_shader_parameter("is_solid", true)
	_shader_mat.set_shader_parameter("circle_visible", true)
	_shader_mat.set_shader_parameter("circle_radius", min_dim * 0.35)
	_shader_mat.set_shader_parameter("circle_color", Vector3(0.15, 1.0, 0.25))
	
	_play_door_sound("spawn")

func _open_door() -> void:
	_play_door_sound("despawn")
	_state = State.IDLE
	_time_left = 0.0
	_coll_shape.disabled = true
	collision_layer = 0
	
	_shader_mat.set_shader_parameter("is_solid", false)
	_shader_mat.set_shader_parameter("circle_visible", false)
	_shader_mat.set_shader_parameter("circle_radius", 0.0)
	
	_show_id_label()

func _count_nearby_alive_drones() -> int:
	if not is_inside_tree():
		return 0
	var count: int = 0
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null:
		var sphere := SphereShape3D.new()
		sphere.radius = PROXIMITY_RADIUS
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sphere
		q.transform = global_transform
		q.collision_mask = 2
		var hits := space.intersect_shape(q, 16)
		var seen: Array = []
		for hit in hits:
			var c = hit.get("collider")
			if c is Node3D:
				var d: Node = c
				while d != null and not d.has_method("die"):
					d = d.get_parent()
				if d != null and not seen.has(d):
					seen.append(d)
					if not bool(d.get("is_dead")):
						count += 1
	return count

func _on_body_entered(body: Node3D) -> void:
	if _is_drone(body) or _is_ball(body):
		if not _overlapping_drones.has(body):
			_overlapping_drones.append(body)

func _on_body_exited(body: Node3D) -> void:
	_overlapping_drones.erase(body)

func _crush_drones_in_zone() -> void:
	var bodies: Array = []
	for b in _trigger_area.get_overlapping_bodies():
		if b is Node3D and not bodies.has(b):
			bodies.append(b)
	for d in _overlapping_drones:
		if is_instance_valid(d) and not bodies.has(d):
			bodies.append(d)
			
	for b in bodies:
		if b is Node3D and _is_inside_door_zone(b as Node3D):
			_kill_drone(b as Node3D)
	
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null and _coll_shape != null and _coll_shape.shape != null:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _coll_shape.shape
		q.transform = global_transform
		q.collision_mask = 2
		var hits := space.intersect_shape(q, 16)
		for hit in hits:
			var c = hit.get("collider")
			if c is Node3D:
				_kill_drone(c as Node3D)

func _is_inside_door_zone(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var lp: Vector3
	if is_inside_tree() and node.is_inside_tree():
		lp = to_local(node.global_position)
	else:
		lp = node.position - position
	var half_th := _door_size.z * 0.5 + 0.24
	if absf(lp.z) > half_th:
		return false
	if _door_type == "sig_door_circle":
		var r := _door_size.x * 0.5 + 0.22
		return (lp.x * lp.x + lp.y * lp.y) <= (r * r)
	else:
		var hx := _door_size.x * 0.5 + 0.22
		var hy := _door_size.y * 0.5 + 0.22
		return absf(lp.x) <= hx and absf(lp.y) <= hy

func _is_drone(node: Node3D) -> bool:
	if node == null:
		return false
	var cur: Node = node
	while cur != null:
		if cur.has_method("die") or cur.is_in_group("drones"):
			return true
		cur = cur.get_parent()
	return false

func _kill_drone(node: Node3D) -> void:
	if node == null:
		return
	var cur: Node = node
	while cur != null and not cur.has_method("die"):
		cur = cur.get_parent()
	if cur != null and cur.has_method("die"):
		if not bool(cur.get("is_dead")):
			cur.call("die")

func _is_ball(node: Node3D) -> bool:
	if node == null:
		return false
	var cur: Node = node
	while cur != null:
		if cur is CharacterBody3D and (cur.name == "FootballBall" or cur.get("ball_radius") != null or cur.is_in_group("balls")):
			return true
		cur = cur.get_parent()
	return false

## Проверка наличия мяча внутри двери и выталкивание его наружу
func _check_and_eject_ball() -> void:
	var balls: Array[Node3D] = []
	if is_inside_tree() and get_tree() != null:
		for b in get_tree().get_nodes_in_group("balls"):
			if b is Node3D and is_instance_valid(b) and not balls.has(b):
				balls.append(b as Node3D)
		if get_tree().root != null:
			for ch in get_tree().root.get_children():
				if ch is Node3D and is_instance_valid(ch) and _is_ball(ch) and not balls.has(ch):
					balls.append(ch as Node3D)
			var main_ball = get_tree().root.find_child("FootballBall", true, false)
			if main_ball is Node3D and is_instance_valid(main_ball) and not balls.has(main_ball):
				balls.append(main_ball as Node3D)
		if get_tree().current_scene != null and get_tree().current_scene != get_tree().root:
			var scene_ball = get_tree().current_scene.find_child("FootballBall", true, false)
			if scene_ball is Node3D and is_instance_valid(scene_ball) and not balls.has(scene_ball):
				balls.append(scene_ball as Node3D)
	elif get_parent() != null:
		for ch in get_parent().get_children():
			if ch is Node3D and is_instance_valid(ch) and _is_ball(ch) and not balls.has(ch):
				balls.append(ch as Node3D)
	if _trigger_area != null:
		for b in _trigger_area.get_overlapping_bodies():
			if b is Node3D and is_instance_valid(b) and _is_ball(b) and not balls.has(b):
				balls.append(b as Node3D)
	for d in _overlapping_drones:
		if is_instance_valid(d) and _is_ball(d) and not balls.has(d):
			balls.append(d as Node3D)

	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null and _coll_shape != null and _coll_shape.shape != null:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _coll_shape.shape
		q.transform = global_transform
		q.collision_mask = 4
		var hits := space.intersect_shape(q, 8)
		for hit in hits:
			var c = hit.get("collider")
			if c is Node3D and is_instance_valid(c) and not balls.has(c):
				balls.append(c as Node3D)

	for b in balls:
		_eject_ball_if_intersecting(b)

func _eject_ball_if_intersecting(ball: Node3D) -> void:
	if ball == null or not is_instance_valid(ball):
		return
	var lp: Vector3
	if is_inside_tree() and ball.is_inside_tree():
		lp = to_local(ball.global_position)
	else:
		lp = ball.position - position

	var hz: float = _door_size.z * 0.5
	var hx: float = _door_size.x * 0.5
	var hy: float = _door_size.y * 0.5
	var is_circle: bool = (_door_type == "gate_circle" or _door_type == "sig_door_circle")
	var r_circle: float = hx

	var cz: float = clampf(lp.z, -hz, hz)
	var closest: Vector3
	if is_circle:
		var r_xy: float = sqrt(lp.x * lp.x + lp.y * lp.y)
		var cx: float = lp.x
		var cy: float = lp.y
		if r_xy > r_circle and r_xy > 0.0001:
			var sc: float = r_circle / r_xy
			cx *= sc
			cy *= sc
		closest = Vector3(cx, cy, cz)
	else:
		var cx: float = clampf(lp.x, -hx, hx)
		var cy: float = clampf(lp.y, -hy, hy)
		closest = Vector3(cx, cy, cz)

	var ball_r: float = 0.25
	if ball.get("ball_radius") != null:
		ball_r = float(ball.get("ball_radius"))
	if ball_r <= 0.0:
		ball_r = 0.25

	var diff: Vector3 = lp - closest
	var dist: float = diff.length()
	var intersects: bool = false
	var push_dir_local: Vector3 = Vector3.ZERO
	var push_dist: float = 0.0
	const CLEAR_MARGIN: float = 0.05

	if dist < 0.0001:
		# Центр мяча внутри объёма двери — выталкиваем в сторону, где больше объёма снаружи
		intersects = true
		var d_pz: float = hz - lp.z
		var d_nz: float = hz + lp.z
		var min_d: float = d_pz
		push_dir_local = Vector3(0.0, 0.0, 1.0)

		if d_nz < min_d:
			min_d = d_nz
			push_dir_local = Vector3(0.0, 0.0, -1.0)
		elif is_equal_approx(d_pz, d_nz):
			var b_vel: Vector3 = ball.velocity if "velocity" in ball else Vector3.ZERO
			var l_vel: Vector3 = global_transform.basis.inverse() * b_vel if is_inside_tree() else b_vel
			if l_vel.z < 0.0:
				push_dir_local = Vector3(0.0, 0.0, -1.0)
			else:
				push_dir_local = Vector3(0.0, 0.0, 1.0)

		if is_circle:
			var r_xy: float = sqrt(lp.x * lp.x + lp.y * lp.y)
			var d_rim: float = r_circle - r_xy
			if d_rim < min_d:
				min_d = d_rim
				var rim_dir := Vector3(lp.x, lp.y, 0.0)
				push_dir_local = rim_dir.normalized() if rim_dir.length_squared() > 0.0001 else Vector3(1.0, 0.0, 0.0)
		else:
			var d_px: float = hx - lp.x
			var d_nx: float = hx + lp.x
			var d_py: float = hy - lp.y
			var d_ny: float = hy + lp.y
			if d_px < min_d:
				min_d = d_px
				push_dir_local = Vector3(1.0, 0.0, 0.0)
			if d_nx < min_d:
				min_d = d_nx
				push_dir_local = Vector3(-1.0, 0.0, 0.0)
			if d_py < min_d:
				min_d = d_py
				push_dir_local = Vector3(0.0, 1.0, 0.0)
			if d_ny < min_d:
				min_d = d_ny
				push_dir_local = Vector3(0.0, -1.0, 0.0)

		push_dist = min_d + ball_r + CLEAR_MARGIN

	elif dist < ball_r:
		# Центр мяча снаружи, но сфера пересекает дверь хотя бы на чуть-чуть
		intersects = true
		push_dir_local = diff.normalized()
		push_dist = (ball_r - dist) + CLEAR_MARGIN

	if not intersects:
		return

	var new_local: Vector3 = lp + push_dir_local * push_dist
	if is_inside_tree() and ball.is_inside_tree():
		ball.global_position = to_global(new_local)
	else:
		ball.position = position + new_local

	var push_dir_world: Vector3 = (global_transform.basis * push_dir_local).normalized() if is_inside_tree() else push_dir_local
	var cur_vel: Vector3 = ball.velocity if "velocity" in ball else Vector3.ZERO
	var v_along: float = cur_vel.dot(push_dir_world)
	var min_push_spd: float = 15.0

	if v_along < 0.0:
		cur_vel = cur_vel.bounce(push_dir_world) * 0.7
		v_along = cur_vel.dot(push_dir_world)

	if v_along < min_push_spd:
		cur_vel += push_dir_world * (min_push_spd - v_along)

	if "velocity" in ball:
		ball.velocity = cur_vel

	if ball.has_method("_broadcast_ball_net_state"):
		ball.call("_broadcast_ball_net_state")

	if is_inside_tree() and has_node("/root/SfxService"):
		var sfx = get_node("/root/SfxService")
		if sfx.has_method("play_ball_bounce"):
			sfx.call("play_ball_bounce", ball.global_position, cur_vel.length())

func _play_door_sound(kind: String) -> void:
	if replay_active or not is_inside_tree() or not has_node("/root/SfxService"):
		return
	var sfx = get_node("/root/SfxService")
	var method := "play_door_" + kind
	if not sfx.has_method(method):
		return
	sfx.call(method, global_position)

# ===== СИНХРОНИЗАЦИЯ С РЕПЛЕЕМ (Replay Synchronization) =====

func get_replay_state() -> Dictionary:
	return {
		"is_solid": _state == State.CLOSED,
		"circle_visible": _state == State.COUNTDOWN or _state == State.CLOSED,
		"circle_radius": _shader_mat.get_shader_parameter("circle_radius") if _shader_mat else 0.0,
		"circle_color": _shader_mat.get_shader_parameter("circle_color") if _shader_mat else Vector3(0.15, 1.0, 0.25),
		"player_count": _nearby_drones_count,
		"state": _state
	}

func apply_replay_state(st: Dictionary) -> void:
	if not _shader_mat:
		return
	var solid: bool = bool(st.get("is_solid", false))
	var c_vis: bool = bool(st.get("circle_visible", false))
	var c_rad: float = float(st.get("circle_radius", 0.0))
	var c_col = st.get("circle_color", Vector3(0.15, 1.0, 0.25))
	var v_col: Vector3 = c_col if c_col is Vector3 else Vector3(0.15, 1.0, 0.25)
	_shader_mat.set_shader_parameter("is_solid", solid)
	_shader_mat.set_shader_parameter("circle_visible", c_vis)
	_shader_mat.set_shader_parameter("circle_radius", c_rad)
	_shader_mat.set_shader_parameter("circle_color", v_col)
	if solid:
		if _is_duel_mode():
			_hide_count_labels()
		else:
			var pc := int(st.get("player_count", 0))
			_show_count_label(pc)
	else:
		_show_id_label()

func restore_live_visuals() -> void:
	if not _shader_mat:
		return
	var is_cl := _state == State.CLOSED
	var is_cd := _state == State.COUNTDOWN
	_shader_mat.set_shader_parameter("is_solid", is_cl)
	_shader_mat.set_shader_parameter("circle_visible", is_cl or is_cd)
	if is_cl:
		if _is_duel_mode():
			_hide_count_labels()
		else:
			_show_count_label(_nearby_drones_count)
	else:
		_show_id_label()
