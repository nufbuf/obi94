extends StaticBody3D

# pattern_gate.gd: Паттерновая дверь с умной сине-голубой линией.
# Открывается персонально для игрока после последовательного пролёта всех чекпоинтов.

enum State { LOCKED, IN_PROGRESS, OPEN }

const SIGNAL_GATE_SHADER = preload("res://shaders/signal_gate.gdshader")

@export var pattern_id: int = 1
@export var timeout_duration: float = 12.0
@export var open_duration: float = 7.0

var _state: State = State.LOCKED
var _current_step: int = 0
var _total_steps: int = 0
var _step_timer: float = 0.0
var _open_timer: float = 0.0
var _drone_progress: Dictionary = {} # drone_id (int) -> { "step": int, "timer": float }

var current_step: int:
	get: return _current_step
var total_steps: int:
	get: return _total_steps
var state: State:
	get: return _state
var is_open: bool:
	get: return _state == State.OPEN
var timeout_timer: float:
	get: return _step_timer

func get_drone_step(drone_id: int) -> int:
	if _drone_progress.has(drone_id):
		return int(_drone_progress[drone_id].get("step", 0))
	return 0

var _door_type: String = "pattern_door_sq"
var _base_color: Color = Color(0.85, 0.92, 0.98, 1.0)
var _accent_color: Color = Color(0.32, 0.88, 0.55, 1.0) # Мягко-зелёный
var _scale_vec: Vector3 = Vector3.ONE
var _door_size: Vector3 = Vector3(4.0, 4.0, 0.24)

var _mesh_inst: MeshInstance3D
var _coll_shape: CollisionShape3D
var _shader_mat: ShaderMaterial

var _lbl_front: Label3D
var _lbl_back: Label3D
var _lbl_timer_front: Label3D
var _lbl_timer_back: Label3D

var _frames: Array[Node3D] = []

func _ready() -> void:
	add_to_group("pattern_gates")
	call_deferred("_init_sequence")

func _exit_tree() -> void:
	var tree_ref := get_tree() if is_inside_tree() else null
	if tree_ref != null:
		tree_ref.call_group("waypoint_markers", "clear_pattern_target")
		tree_ref.call_group("waypoint_markers", "clear_pattern_door_target")
	_state = State.LOCKED
	_update_local_frames_visibility()

func setup(type: String, s: Vector3, col: Color, mesh: Mesh, p_id: int = 1, p_timeout: float = 12.0, p_open_time: float = 7.0) -> void:
	add_to_group("pattern_gates")
	_door_type = type
	_scale_vec = s
	_base_color = col
	pattern_id = p_id
	timeout_duration = p_timeout
	open_duration = p_open_time
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = SIGNAL_GATE_SHADER
	_shader_mat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
	_shader_mat.set_shader_parameter("accent_color", Vector3(_accent_color.r, _accent_color.g, _accent_color.b))
	_shader_mat.set_shader_parameter("alpha", 0.85)
	_shader_mat.set_shader_parameter("emission_mult", 0.7)
	_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_shader_mat.set_shader_parameter("is_circle_door", _door_type == "pattern_door_circle")
	_shader_mat.set_shader_parameter("is_solid", true) # Заперта по умолчанию
	_shader_mat.set_shader_parameter("circle_visible", false)
	_shader_mat.set_shader_parameter("circle_radius", 0.0)
	
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = mesh
	_mesh_inst.material_override = _shader_mat
	add_child(_mesh_inst)
	
	# Коллайдер (активен, пока дверь закрыта)
	_coll_shape = CollisionShape3D.new()
	_coll_shape.shape = mesh.create_convex_shape()
	_coll_shape.disabled = false
	add_child(_coll_shape)
	
	# Слой 1 (стены/препятствия)
	collision_layer = 1
	collision_mask = 0
	
	# Метки
	_lbl_front = _create_label()
	add_child(_lbl_front)
	_lbl_back = _create_label()
	_lbl_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_back)
	
	_lbl_timer_front = _create_timer_label()
	add_child(_lbl_timer_front)
	_lbl_timer_back = _create_timer_label()
	_lbl_timer_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_timer_back)
	
	_update_label_layout()
	_update_labels()

func _create_label() -> Label3D:
	var lbl := Label3D.new()
	lbl.font_size = 96
	lbl.pixel_size = 0.01
	lbl.outline_size = 28
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	lbl.modulate = Color(0.42, 0.92, 0.62, 1.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.render_priority = 6
	lbl.outline_render_priority = 5
	return lbl

func _create_timer_label() -> Label3D:
	var lbl := Label3D.new()
	lbl.font_size = 110
	lbl.pixel_size = 0.01
	lbl.outline_size = 32
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	lbl.modulate = Color(0.3, 1.0, 0.5, 1.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.render_priority = 6
	lbl.outline_render_priority = 5
	lbl.visible = false
	return lbl

func _update_label_layout() -> void:
	var min_dim: float = minf(_door_size.x, _door_size.y)
	var target_h: float = min_dim * 0.16
	var px: float = target_h / 96.0
	var z_off: float = _door_size.z * 0.5 + 0.04
	var y_top: float = (_door_size.y * 0.5) * 0.83 - target_h * 0.55
	
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.pixel_size = px
		_lbl_front.position = Vector3(0.0, y_top, z_off)
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.pixel_size = px
		_lbl_back.position = Vector3(0.0, y_top, -z_off)
		
	if _lbl_timer_front != null and is_instance_valid(_lbl_timer_front):
		_lbl_timer_front.pixel_size = px * 1.3
		_lbl_timer_front.position = Vector3(0.0, 0.0, z_off)
	if _lbl_timer_back != null and is_instance_valid(_lbl_timer_back):
		_lbl_timer_back.pixel_size = px * 1.3
		_lbl_timer_back.position = Vector3(0.0, 0.0, -z_off)

func _update_labels() -> void:
	var txt := "№%d" % pattern_id
	if _lbl_front != null and is_instance_valid(_lbl_front): _lbl_front.text = txt
	if _lbl_back != null and is_instance_valid(_lbl_back): _lbl_back.text = txt

func _init_sequence() -> void:
	# Ищем все рамки этой двери и сортируем по step_index
	_frames.clear()
	var tree := get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	if tree != null:
		var all_f := tree.get_nodes_in_group("pattern_frames")
		for f in all_f:
			if ("pattern_id" in f) and f.pattern_id == self.pattern_id:
				_frames.append(f)
	if _frames.is_empty() and get_parent() != null:
		for child in get_parent().get_children():
			if child.is_in_group("pattern_frames") and ("pattern_id" in child) and child.pattern_id == self.pattern_id:
				_frames.append(child)
	
	_frames.sort_custom(func(a, b): return int(a.step_index if "step_index" in a else 1) < int(b.step_index if "step_index" in b else 1))
	_total_steps = _frames.size()
	
	# Сбрасываем видимость рамок
	_reset_sequence()

func _get_all_gates() -> Array:
	var list: Array = []
	var tree: SceneTree = get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	if tree != null:
		list = tree.get_nodes_in_group("pattern_gates")
	if list.is_empty() and get_parent() != null:
		for child in get_parent().get_children():
			if child.is_in_group("pattern_gates"):
				list.append(child)
	return list

func is_any_other_gate_active() -> bool:
	var gates := _get_all_gates()
	for g in gates:
		if g == self:
			continue
		if is_instance_valid(g) and ("state" in g):
			if g.state == State.IN_PROGRESS or g.state == State.OPEN:
				return true
	return false

func _get_local_drone_id() -> int:
	var nm = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	if nm and ("my_peer_id" in nm):
		var pid = int(nm.my_peer_id)
		if pid > 0: return pid
	return 1

func on_step_hit(step: int) -> void:
	on_step_hit_drone(step, _get_local_drone_id(), true)

func on_step_hit_drone(step: int, drone_id: int, is_local: bool) -> void:
	if _state == State.OPEN:
		return
	if is_any_other_gate_active():
		return
		
	var cur_step: int = get_drone_step(drone_id)
	if step == cur_step + 1:
		_drone_progress[drone_id] = {
			"step": step,
			"timer": timeout_duration
		}
		_state = State.IN_PROGRESS
		
		if is_local:
			_current_step = step
			_step_timer = timeout_duration
			_update_local_frames_visibility()
			_notify_hud_progress(_current_step, _total_steps, false, _step_timer, timeout_duration)
			_update_waypoint_target()
		
		# Если любой дрон успешно завершил все чекпоинты — открываем дверь ДЛЯ ВСЕХ!
		if step >= _total_steps and _total_steps > 0:
			_open_door()

func update_frames_visibility() -> void:
	if is_any_other_gate_active():
		# Если другая дверь активна — скрываем все свои рамки
		for f in _frames:
			if is_instance_valid(f) and f.has_method("set_active_visibility"):
				f.set_active_visibility(false)
		return
		
	if _state == State.OPEN:
		# Если сама эта дверь открыта — её рамки тоже скрыты
		for f in _frames:
			if is_instance_valid(f) and f.has_method("set_active_visibility"):
				f.set_active_visibility(false)
		return

	# Иначе отображаем рамку текущего шага
	for f in _frames:
		if is_instance_valid(f) and f.has_method("set_active_visibility"):
			var f_step: int = int(f.step_index if "step_index" in f else 1)
			f.set_active_visibility(f_step == _current_step + 1)

func _update_local_frames_visibility() -> void:
	var gates := _get_all_gates()
	for g in gates:
		if is_instance_valid(g) and g.has_method("update_frames_visibility"):
			g.update_frames_visibility()

func _update_waypoint_target() -> void:
	var next_step := _current_step + 1
	var next_target_pos := Vector3.ZERO
	var has_next_target := false
	for f in _frames:
		if is_instance_valid(f):
			var f_st: int = int(f.step_index if "step_index" in f else 1)
			if f_st == next_step:
				next_target_pos = f.global_position if f.is_inside_tree() else f.position
				has_next_target = true
				break
	
	var tree_ref := get_tree() if is_inside_tree() else null
	if tree_ref != null:
		if has_next_target:
			tree_ref.call_group("waypoint_markers", "set_pattern_target", next_target_pos)
		else:
			tree_ref.call_group("waypoint_markers", "clear_pattern_target")

func _clear_waypoint_target() -> void:
	var tree_ref := get_tree() if is_inside_tree() else null
	if tree_ref != null:
		tree_ref.call_group("waypoint_markers", "clear_pattern_target")
		tree_ref.call_group("waypoint_markers", "clear_pattern_door_target")

func _open_door() -> void:
	_state = State.OPEN
	_open_timer = open_duration
	_current_step = _total_steps
	
	var tree_ref := get_tree() if is_inside_tree() else null
	if tree_ref != null:
		tree_ref.call_group("waypoint_markers", "clear_pattern_target")
		tree_ref.call_group("waypoint_markers", "set_pattern_door_target", global_position)
	
	# Прозрачность и отключение твердости
	collision_layer = 0
	if _coll_shape:
		_coll_shape.disabled = true
	if _shader_mat:
		_shader_mat.set_shader_parameter("is_solid", false)
		_shader_mat.set_shader_parameter("alpha", 0.15)
	
	# Все рамки скрыты для локального игрока (и на других дверях тоже)
	_update_local_frames_visibility()
			
	if _lbl_timer_front: _lbl_timer_front.visible = true
	if _lbl_timer_back: _lbl_timer_back.visible = true
	
	_notify_hud_progress(_total_steps, _total_steps, true, 0.0, 0.0)
	
	var sfx = get_node_or_null("/root/SfxService") if is_inside_tree() else null
	if sfx and sfx.has_method("play_door_despawn"):
		sfx.play_door_despawn(global_position)

func _reset_sequence() -> void:
	var was_open: bool = (_state == State.OPEN)
	_state = State.LOCKED
	_current_step = 0
	_step_timer = 0.0
	_open_timer = 0.0
	_drone_progress.clear()
	
	_clear_waypoint_target()
	
	# Восстанавливаем твердость
	collision_layer = 1
	if _coll_shape:
		_coll_shape.disabled = false
	if _shader_mat:
		_shader_mat.set_shader_parameter("is_solid", true)
		_shader_mat.set_shader_parameter("alpha", 0.85)
		
	if _lbl_timer_front: _lbl_timer_front.visible = false
	if _lbl_timer_back: _lbl_timer_back.visible = false
	
	if was_open:
		var sfx = get_node_or_null("/root/SfxService") if is_inside_tree() else null
		if sfx and sfx.has_method("play_door_spawn"):
			sfx.play_door_spawn(global_position)
	
	_update_local_frames_visibility()
	_notify_hud_progress(0, _total_steps, false, 0.0, 0.0)

func _physics_process(delta: float) -> void:
	if _state == State.OPEN:
		_open_timer -= delta
		var sec_str := "%.1f" % maxf(_open_timer, 0.0)
		if _lbl_timer_front: _lbl_timer_front.text = sec_str
		if _lbl_timer_back: _lbl_timer_back.text = sec_str
		
		if _open_timer <= 0.0:
			_reset_sequence()
		return

	# Обновляем таймауты шагов для каждого дрона в прогрессе
	var local_id := _get_local_drone_id()
	var to_reset: Array = []
	for d_id in _drone_progress.keys():
		var p_info: Dictionary = _drone_progress[d_id]
		var t_val: float = float(p_info.get("timer", 0.0)) - delta
		if t_val <= 0.0:
			to_reset.append(d_id)
		else:
			p_info["timer"] = t_val
			
	var had_local_reset := false
	for d_id in to_reset:
		_drone_progress.erase(d_id)
		if d_id == local_id or d_id == 0:
			_current_step = 0
			_step_timer = 0.0
			had_local_reset = true
			_notify_hud_progress(0, _total_steps, false, 0.0, 0.0)
			_clear_waypoint_target()
			
	if _drone_progress.is_empty():
		_state = State.LOCKED
	else:
		_state = State.IN_PROGRESS
		if _drone_progress.has(local_id):
			_step_timer = float(_drone_progress[local_id].get("timer", 0.0))
			
	if had_local_reset:
		_update_local_frames_visibility()

# ===== СИНХРОНИЗАЦИЯ С РЕПЛЕЕМ (Replay Synchronization) =====

func get_replay_state() -> Dictionary:
	return {
		"state": _state,
		"progress": _open_timer / maxf(open_duration, 0.01) if _state == State.OPEN else 0.0,
		"is_open": _state == State.OPEN,
		"open_timer": _open_timer
	}

func apply_replay_state(st: Dictionary) -> void:
	var is_op: bool = bool(st.get("is_open", false)) or int(st.get("state", 0)) == State.OPEN
	if is_op:
		if _state != State.OPEN:
			_state = State.OPEN
			collision_layer = 0
			if _coll_shape:
				_coll_shape.disabled = true
			if _shader_mat:
				_shader_mat.set_shader_parameter("is_solid", false)
				_shader_mat.set_shader_parameter("alpha", 0.15)
			if _lbl_timer_front: _lbl_timer_front.visible = true
			if _lbl_timer_back: _lbl_timer_back.visible = true
			_update_local_frames_visibility()
		_open_timer = float(st.get("open_timer", float(st.get("progress", 0.0)) * open_duration))
		var sec_str := "%.1f" % maxf(_open_timer, 0.0)
		if _lbl_timer_front: _lbl_timer_front.text = sec_str
		if _lbl_timer_back: _lbl_timer_back.text = sec_str
	else:
		if _state == State.OPEN:
			_state = State.LOCKED
			collision_layer = 1
			if _coll_shape:
				_coll_shape.disabled = false
			if _shader_mat:
				_shader_mat.set_shader_parameter("is_solid", true)
				_shader_mat.set_shader_parameter("alpha", 0.85)
			if _lbl_timer_front: _lbl_timer_front.visible = false
			if _lbl_timer_back: _lbl_timer_back.visible = false
			_update_local_frames_visibility()

func _notify_hud_progress(current: int, total: int, completed: bool, time_left: float = 0.0, time_max: float = 0.0) -> void:
	# Оповещаем HUD прицела о прогрессе
	var tree := get_tree() if is_inside_tree() else null
	var crosshairs: Array = []
	if tree != null:
		crosshairs = tree.get_nodes_in_group("crosshairs")
	elif get_parent() != null:
		for child in get_parent().get_children():
			if child.is_in_group("crosshairs"):
				crosshairs.append(child)
	for xh in crosshairs:
		if xh.has_method("update_pattern_progress"):
			var arg_count: int = 0
			for m in xh.get_method_list():
				if m.get("name") == "update_pattern_progress":
					arg_count = m.get("args", []).size()
					break
			if arg_count >= 5:
				xh.update_pattern_progress(current, total, completed, time_left, time_max)
			else:
				xh.update_pattern_progress(current, total, completed)
		if xh.has_method("set_pattern_timer"):
			xh.set_pattern_timer(time_left, time_max)
