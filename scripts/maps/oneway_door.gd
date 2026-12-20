extends StaticBody3D

# oneway_door.gd: Односторонняя фиолетовая дверь (без таймеров).
# С лицевой стороны (+Z) — прозрачная и проходимая насквозь.
# С обратной стороны (-Z) — непрозрачная и твёрдая как монолитная стена.

const ONEWAY_SHADER = preload("res://shaders/oneway_door.gdshader")

@export var door_id: int = 1

var sig_id: int:
	get: return door_id
	set(v): door_id = v

var _door_type: String = "oneway_door_sq"
var _base_color: Color = Color(0.85, 0.84, 0.92, 1.0)
var _accent_color: Color = Color(0.72, 0.15, 0.95, 1.0) # Неоново-фиолетовый
var _scale_vec: Vector3 = Vector3.ONE
var _door_size: Vector3 = Vector3(4.0, 4.0, 0.24)

var _mesh_inst: MeshInstance3D
var _coll_shape: CollisionShape3D
var _shader_mat: ShaderMaterial

var _lbl_id_front: Label3D
var _lbl_id_back: Label3D

var _trigger_area: Area3D
var _trigger_coll: CollisionShape3D

# Словарь тел, находящихся в процессе пролёта с правильной стороны
var _passing_bodies: Dictionary = {}

func _ready() -> void:
	add_to_group("oneway_doors")
	add_to_group("airlock_doors")

func setup(type: String, s: Vector3, col: Color, mesh: Mesh, p_id: int = 1) -> void:
	add_to_group("oneway_doors")
	add_to_group("airlock_doors")
	_door_type = type
	_scale_vec = s
	_base_color = col
	door_id = p_id
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = ONEWAY_SHADER
	_shader_mat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
	_shader_mat.set_shader_parameter("accent_color", Vector3(_accent_color.r, _accent_color.g, _accent_color.b))
	_shader_mat.set_shader_parameter("alpha", 0.38)
	_shader_mat.set_shader_parameter("emission_mult", 0.65)
	_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_shader_mat.set_shader_parameter("is_circle_door", _door_type == "oneway_door_circle")
	
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = mesh
	_mesh_inst.material_override = _shader_mat
	add_child(_mesh_inst)
	
	# Коллайдер: по умолчанию активен, дверь твердая для всех
	_coll_shape = CollisionShape3D.new()
	_coll_shape.shape = mesh.create_convex_shape()
	_coll_shape.disabled = false
	add_child(_coll_shape)
	
	collision_layer = 1
	collision_mask = 0
	
	# Зона триггера (Area3D) для детекции подлёта с проходной стороны
	_trigger_area = Area3D.new()
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 2 | 4 # Дроны (2) и мяч (4)
	_trigger_coll = CollisionShape3D.new()
	
	var trig_depth: float = _door_size.z + 2.2
	var trig_z_center: float = 0.85 # Смещена вперед в сторону входа (+Z)
	
	if _door_type == "oneway_door_circle":
		var csh := CylinderShape3D.new()
		csh.radius = _door_size.x * 0.5
		csh.height = trig_depth
		_trigger_coll.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_trigger_coll.position = Vector3(0.0, 0.0, trig_z_center)
		_trigger_coll.shape = csh
	else:
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(_door_size.x, _door_size.y, trig_depth)
		_trigger_coll.position = Vector3(0.0, 0.0, trig_z_center)
		_trigger_coll.shape = bsh
		
	_trigger_area.add_child(_trigger_coll)
	add_child(_trigger_area)
	_trigger_area.body_entered.connect(_on_body_entered)
	_trigger_area.body_exited.connect(_on_body_exited)
	
	# Метки номера двери сверху фиолетового цвета
	_lbl_id_front = _create_id_label()
	add_child(_lbl_id_front)
	
	_lbl_id_back = _create_id_label()
	_lbl_id_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_id_back)
	
	_update_label_layout()

func update_size(s: Vector3) -> void:
	_scale_vec = s
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	if _trigger_coll != null:
		var trig_depth: float = _door_size.z + 2.2
		var trig_z_center: float = 0.85
		_trigger_coll.position = Vector3(0.0, 0.0, trig_z_center)
		if _trigger_coll.shape is BoxShape3D:
			(_trigger_coll.shape as BoxShape3D).size = Vector3(_door_size.x, _door_size.y, trig_depth)
		elif _trigger_coll.shape is CylinderShape3D:
			(_trigger_coll.shape as CylinderShape3D).radius = _door_size.x * 0.5
			(_trigger_coll.shape as CylinderShape3D).height = trig_depth
	_update_label_layout()

func _update_label_layout() -> void:
	var min_dim: float = minf(_door_size.x, _door_size.y)
	var target_h: float = min_dim * 0.16
	var px: float = target_h / 96.0
	var z_off: float = _door_size.z * 0.5 + 0.04
	var y_top: float = (_door_size.y * 0.5) * 0.83 - target_h * 0.55
	
	if _lbl_id_front != null and is_instance_valid(_lbl_id_front):
		_lbl_id_front.pixel_size = px
		_lbl_id_front.position = Vector3(0.0, y_top, z_off)
		_lbl_id_front.text = "№%d" % door_id
	if _lbl_id_back != null and is_instance_valid(_lbl_id_back):
		_lbl_id_back.pixel_size = px
		_lbl_id_back.position = Vector3(0.0, y_top, -z_off)
		_lbl_id_back.text = "№%d" % door_id

func _create_id_label() -> Label3D:
	var lbl := Label3D.new()
	lbl.font_size = 96
	lbl.pixel_size = 0.01
	lbl.outline_size = 28
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	lbl.modulate = Color(0.85, 0.45, 1.0, 1.0) # Фиолетовый номер
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.render_priority = 6
	lbl.outline_render_priority = 5
	return lbl

func _is_drone(node: Node3D) -> bool:
	var n: Node = node
	while n != null:
		if n.has_method("die"):
			return true
		n = n.get_parent()
	return false

func _is_ball(node: Node3D) -> bool:
	return node != null and (node.name.begins_with("FootballBall") or node.is_in_group("ball"))

func _get_local_body_pos(body: Node3D) -> Vector3:
	if body == null:
		return Vector3.ZERO
	if is_inside_tree() and body.is_inside_tree():
		return to_local(body.global_position)
	return (body.position - position)

func _on_body_entered(body: Node3D) -> void:
	if not (_is_drone(body) or _is_ball(body)):
		return
	
	var lpos := _get_local_body_pos(body)
	# Проверяем, подошел ли объект со стороны входа (+Z)
	if lpos.z >= 0.05:
		# Тело подошло с проходной стороны — разрешаем пролёт
		if not _passing_bodies.has(body):
			_passing_bodies[body] = true
			if body.has_method("add_collision_exception_with"):
				body.call("add_collision_exception_with", self)
			add_collision_exception_with(body)
			_play_pass_sound()
	elif _is_drone(body) and not body.is_in_group("fpv_bots") and body.get("is_remote_proxy") == null:
		if is_inside_tree() and has_node("/root/SfxService"):
			var sfx_d := get_node("/root/SfxService")
			if sfx_d.has_method("play_door_denied"):
				sfx_d.play_door_denied(global_position, false)

func _on_body_exited(body: Node3D) -> void:
	if _passing_bodies.has(body):
		_clear_body_exception(body)
		_passing_bodies.erase(body)

func _clear_body_exception(body: Node3D) -> void:
	if is_instance_valid(body):
		if body.has_method("remove_collision_exception_with"):
			body.call("remove_collision_exception_with", self)
		remove_collision_exception_with(body)

func _physics_process(_delta: float) -> void:
	if _passing_bodies.is_empty():
		return
	
	var to_remove: Array[Node3D] = []
	for body in _passing_bodies.keys():
		if not is_instance_valid(body):
			to_remove.append(body)
			continue
		
		var lpos := _get_local_body_pos(body)
		# Если тело полностью вылетело сквозь дверь с обратной стороны (-Z)
		if lpos.z < -(_door_size.z * 0.5 + 0.15):
			to_remove.append(body)
	
	for body in to_remove:
		_clear_body_exception(body)
		_passing_bodies.erase(body)

func _play_pass_sound() -> void:
	if not is_inside_tree() or not has_node("/root/SfxService"):
		return
	var sfx = get_node("/root/SfxService")
	if not sfx.has_method("play_door_pass"):
		return
	sfx.call("play_door_pass", global_position)
