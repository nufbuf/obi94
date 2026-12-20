extends Node3D

# signal_frame.gd: Сенсорная рамка-триггер для активации сигнальной двери.
# При касании дроном активирует связанную дверь с тем же sig_id.

const SIGNAL_FRAME_SHADER = preload("res://shaders/signal_frame.gdshader")

@export var sig_id: int = 1
@export var sig_delay: float = 3.0

var _frame_type: String = "sig_frame_sq"
var _scale_vec: Vector3 = Vector3.ONE
var _door_size: Vector3 = Vector3(4.0, 4.0, 0.24)
var _base_color: Color = Color(0.76, 0.56, 1.0, 1.0)

var _mesh_inst: MeshInstance3D
var _shader_mat: ShaderMaterial
var _trigger_area: Area3D
var _trigger_coll: CollisionShape3D

var _lbl_front: Label3D
var _lbl_back: Label3D

var _pulse_timer: float = 0.0

@export var plasma_alpha: float = 0.4

func _ready() -> void:
	add_to_group("signal_frames")

func setup(type: String, s: Vector3, col: Color, mesh: Mesh, p_id: int = 1, p_delay: float = 3.0, p_alpha: float = 0.4) -> void:
	add_to_group("signal_frames")
	_frame_type = type
	_scale_vec = s
	if col.is_equal_approx(Color(0.8, 0.8, 0.8)) or col.is_equal_approx(Color.WHITE):
		_base_color = Color(0.76, 0.56, 1.0, 1.0)
	else:
		_base_color = col
	sig_id = p_id
	sig_delay = p_delay
	plasma_alpha = p_alpha
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = SIGNAL_FRAME_SHADER
	_shader_mat.set_shader_parameter("frame_color", Vector3(_base_color.r, _base_color.g, _base_color.b))
	_shader_mat.set_shader_parameter("alpha", plasma_alpha)
	_shader_mat.set_shader_parameter("emission_mult", 0.9)
	_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_shader_mat.set_shader_parameter("is_circle", _frame_type == "sig_frame_circle")
	_shader_mat.set_shader_parameter("is_triggered", false)
	_shader_mat.set_shader_parameter("is_pattern", false)
	
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = mesh
	_mesh_inst.material_override = _shader_mat
	add_child(_mesh_inst)
	
	# Зона триггера (Area3D)
	_trigger_area = Area3D.new()
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 2 | 4 # Слой дронов (2) и мяча (4)
	_trigger_coll = CollisionShape3D.new()
	
	var depth: float = _door_size.z + 0.5
	if _frame_type == "sig_frame_circle":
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
	
	# Отображение номера связки (№X) (строго односторонние)
	_lbl_front = _create_id_label()
	add_child(_lbl_front)
	
	_lbl_back = _create_id_label()
	_lbl_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_back)
	
	_update_label_layout()
	update_labels()

func set_plasma_alpha(val: float) -> void:
	plasma_alpha = val
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("alpha", val)

func update_size(s: Vector3) -> void:
	_scale_vec = s
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_update_label_layout()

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

func _create_id_label() -> Label3D:
	var lbl := Label3D.new()
	lbl.font_size = 96
	lbl.pixel_size = 0.01
	lbl.outline_size = 28
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
	lbl.modulate = Color(0.82, 0.66, 1.0, 1.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.render_priority = 6
	lbl.outline_render_priority = 5
	return lbl

func update_labels() -> void:
	var txt := "№%d" % sig_id
	if _lbl_front != null and is_instance_valid(_lbl_front):
		_lbl_front.text = txt
	if _lbl_back != null and is_instance_valid(_lbl_back):
		_lbl_back.text = txt

func _process(delta: float) -> void:
	if _pulse_timer > 0.0:
		_pulse_timer -= delta
		if _pulse_timer <= 0.0 and _shader_mat != null:
			_shader_mat.set_shader_parameter("is_triggered", false)

func _on_body_entered(body: Node3D) -> void:
	if _is_drone(body) or _is_ball(body):
		trigger_frame()

func trigger_frame() -> void:
	_pulse_timer = 0.5
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("is_triggered", true)
	_play_sound("touch")
	
	# Находим связанную дверь (двери) с тем же sig_id
	var tree: SceneTree = get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	var gates: Array = []
	if tree != null:
		gates = tree.get_nodes_in_group("signal_gates")
	elif get_parent() != null:
		for ch in get_parent().get_children():
			if ch.is_in_group("signal_gates"):
				gates.append(ch)
				
	for g in gates:
		var gid: int = int(g.sig_id) if "sig_id" in g else int(g.get("sig_id"))
		if gid == sig_id and g.has_method("trigger_activation"):
			g.call("trigger_activation")

func _is_drone(node: Node3D) -> bool:
	if node == null:
		return false
	var cur: Node = node
	while cur != null:
		if cur.has_method("die") or cur.is_in_group("drones"):
			return true
		cur = cur.get_parent()
	return false

func _is_ball(node: Node3D) -> bool:
	if node == null:
		return false
	var cur: Node = node
	while cur != null:
		if cur is CharacterBody3D and (cur.name == "FootballBall" or cur.get("ball_radius") != null or cur.is_in_group("balls")):
			return true
		cur = cur.get_parent()
	return false

func _play_sound(kind: String) -> void:
	if not is_inside_tree() or not has_node("/root/SfxService"):
		return
	var sfx = get_node("/root/SfxService")
	var method := "play_door_" + kind
	if not sfx.has_method(method):
		return
	sfx.call(method, global_position)
