extends Node3D

# pattern_frame.gd: Сенсорная рамка-чекпоинт паттерновой двери.
# Отображается пошагово и индивидуально для локального игрока.

const SIGNAL_FRAME_SHADER = preload("res://shaders/signal_frame.gdshader")

@export var pattern_id: int = 1
@export var step_index: int = 1

var _frame_type: String = "pattern_frame_sq"
var _scale_vec: Vector3 = Vector3.ONE
var _door_size: Vector3 = Vector3(4.0, 4.0, 0.24)
var _base_color: Color = Color(0.32, 0.88, 0.55, 1.0) # Мягко-зелёный

var _mesh_inst: MeshInstance3D
var _shader_mat: ShaderMaterial
var _trigger_area: Area3D
var _trigger_coll: CollisionShape3D

var _lbl_front: Label3D
var _lbl_back: Label3D

var _pulse_timer: float = 0.0

@export var plasma_alpha: float = 0.4

func _ready() -> void:
	add_to_group("pattern_frames")

func setup(type: String, s: Vector3, col: Color, mesh: Mesh, p_id: int = 1, p_step: int = 1, p_alpha: float = 0.4) -> void:
	add_to_group("pattern_frames")
	_frame_type = type
	_scale_vec = s
	_base_color = Color(0.32, 0.88, 0.55, 1.0)
	pattern_id = p_id
	step_index = p_step
	plasma_alpha = p_alpha
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = SIGNAL_FRAME_SHADER
	_shader_mat.set_shader_parameter("frame_color", Vector3(_base_color.r, _base_color.g, _base_color.b))
	_shader_mat.set_shader_parameter("alpha", plasma_alpha)
	_shader_mat.set_shader_parameter("emission_mult", 1.0)
	_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_shader_mat.set_shader_parameter("is_circle", _frame_type == "pattern_frame_circle")
	_shader_mat.set_shader_parameter("is_triggered", false)
	_shader_mat.set_shader_parameter("is_pattern", true)
	
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = mesh
	_mesh_inst.material_override = _shader_mat
	add_child(_mesh_inst)
	
	# Зона триггера (Area3D)
	_trigger_area = Area3D.new()
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 2 # Слой дронов
	_trigger_coll = CollisionShape3D.new()
	
	var depth: float = _door_size.z + 0.5
	if _frame_type == "pattern_frame_circle":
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
	
	# Метки
	_lbl_front = _create_label()
	add_child(_lbl_front)
	
	_lbl_back = _create_label()
	_lbl_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_back)
	
	_update_label_layout()
	update_labels()
	
	# По умолчанию в игре виден только первый чекпоинт
	set_active_visibility(step_index == 1)

func set_plasma_alpha(val: float) -> void:
	plasma_alpha = val
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("alpha", val)

func set_active_visibility(is_active: bool) -> void:
	visible = is_active
	if _mesh_inst:
		_mesh_inst.visible = is_active
	if _lbl_front:
		_lbl_front.visible = is_active and (step_index == 1)
	if _lbl_back:
		_lbl_back.visible = is_active and (step_index == 1)

func set_frame_color(col: Color) -> void:
	_base_color = col
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("frame_color", Vector3(col.r, col.g, col.b))

func pulse_trigger() -> void:
	_pulse_timer = 0.5
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("is_triggered", true)

func update_labels() -> void:
	var has_label: bool = (step_index == 1)
	var txt: String = ("№%d" % pattern_id) if has_label else ""
		
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.text = txt
		_lbl_front.visible = has_label
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.text = txt
		_lbl_back.visible = has_label

func _update_label_layout() -> void:
	var min_dim: float = minf(_door_size.x, _door_size.y)
	var target_h: float = min_dim * 0.16
	var px: float = target_h / 96.0
	var z_off: float = _door_size.z * 0.5 + 0.04
	var y_top: float = (_door_size.y * 0.5) * 0.83 - target_h * 0.55
	
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.font_size = 96
		_lbl_front.pixel_size = px
		_lbl_front.position = Vector3(0.0, y_top, z_off)
		_lbl_front.rotation_degrees = Vector3.ZERO
		_lbl_front.double_sided = false
		_lbl_front.render_priority = 6
		_lbl_front.outline_render_priority = 5
		_lbl_front.outline_size = 28
		_lbl_front.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
		_lbl_front.modulate = Color(0.42, 0.92, 0.62, 1.0)
	
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.font_size = 96
		_lbl_back.pixel_size = px
		_lbl_back.position = Vector3(0.0, y_top, -z_off)
		_lbl_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_lbl_back.double_sided = false
		_lbl_back.render_priority = 6
		_lbl_back.outline_render_priority = 5
		_lbl_back.outline_size = 28
		_lbl_back.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
		_lbl_back.modulate = Color(0.42, 0.92, 0.62, 1.0)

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

func _process(delta: float) -> void:
	if _pulse_timer > 0.0:
		_pulse_timer -= delta
		if _pulse_timer <= 0.0 and _shader_mat != null:
			_shader_mat.set_shader_parameter("is_triggered", false)

func _on_body_entered(body: Node3D) -> void:
	if not visible:
		return
	var drone_node := _get_drone_node(body)
	if drone_node == null:
		return
	var drone_id := _get_drone_id(drone_node)
	if not can_trigger(drone_id):
		return
	var is_local := _is_local_drone(drone_node)
	trigger_frame(drone_id, is_local)

func _get_drone_node(node: Node3D) -> Node:
	if node == null:
		return null
	var cur: Node = node
	while cur != null:
		if cur.is_in_group("drones") or cur.has_method("die") or cur.name.begins_with("PlayerDrone") or cur.name.begins_with("drone") or cur.name.begins_with("RemoteDrone"):
			return cur
		cur = cur.get_parent()
	return null

func _get_drone_id(node: Node) -> int:
	if node == null:
		return 0
	if "net_peer_id" in node:
		var np = int(node.get("net_peer_id"))
		if np > 0: return np
	if "peer_id" in node:
		var p = int(node.get("peer_id"))
		if p > 0: return p
	if "bot_id" in node:
		var b = int(node.get("bot_id"))
		if b > 0: return b
	return int(node.get_instance_id())

func _is_local_drone(node: Node) -> bool:
	if node == null:
		return false
	if node.is_in_group("drones"):
		if node.has_method("is_multiplayer_authority") and not node.is_multiplayer_authority():
			return false
		return true
	return node.name.begins_with("PlayerDrone") or node.name.begins_with("drone")

func _get_all_gates() -> Array:
	var list: Array = []
	var tree: SceneTree = get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	if tree != null:
		list = tree.get_nodes_in_group("pattern_gates")
	elif get_parent() != null:
		for child in get_parent().get_children():
			if child.is_in_group("pattern_gates"):
				list.append(child)
	return list

func can_trigger(drone_id: int = 0) -> bool:
	if not visible:
		return false
	var gates := _get_all_gates()
	var my_gate: Node = null
	for g in gates:
		if ("pattern_id" in g) and g.pattern_id == self.pattern_id:
			my_gate = g
		elif ("state" in g):
			var other_state = g.state
			# Если любая другая дверь IN_PROGRESS (1) или OPEN (2) - блокируем
			if int(other_state) == 1 or int(other_state) == 2:
				return false
	
	if my_gate == null:
		return false
	
	var my_state = int(my_gate.state) if ("state" in my_gate) else 0
	if my_state == 2: # State.OPEN
		return false
	
	var cur_step: int = 0
	if my_gate.has_method("get_drone_step"):
		cur_step = int(my_gate.get_drone_step(drone_id))
	elif ("current_step" in my_gate):
		cur_step = int(my_gate.current_step)
		
	if step_index != cur_step + 1:
		return false
		
	return true

func trigger_frame(drone_id: int = 0, is_local: bool = true) -> void:
	if is_local or is_visible_in_tree():
		pulse_trigger()
	
	if is_local:
		var sfx = get_node_or_null("/root/SfxService") if is_inside_tree() else null
		if sfx and sfx.has_method("play_door_touch"):
			sfx.play_door_touch(global_position)
	
	# Оповещаем связанную паттерновую дверь
	var gates := _get_all_gates()
	for g in gates:
		if ("pattern_id" in g) and g.pattern_id == self.pattern_id:
			if g.has_method("on_step_hit_drone"):
				g.on_step_hit_drone(step_index, drone_id, is_local)
			elif g.has_method("on_step_hit"):
				g.on_step_hit(step_index)
			break
