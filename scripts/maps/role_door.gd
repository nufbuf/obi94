extends StaticBody3D

# role_door.gd: Ролевая дверь для режима «Догонялки 1 на 1».
# Оранжевая ("orange") пропускает только убегающего; синяя ("blue") — только догоняющего.
# Для чужой роли закрыта всегда. После пролёта своей роли закрывается на кулдаун (по умолчанию 3.0 с).

const AIRLOCK_SHADER = preload("res://shaders/airlock_door.gdshader")
const DEFAULT_COOLDOWN := 3.0

@export var door_id: int = 1
@export var door_role: String = "orange"
@export var cooldown_time: float = DEFAULT_COOLDOWN

var sig_id: int:
	get: return door_id
	set(v): door_id = v

var _door_type: String = "duel_role_door_orange_sq"
var _scale_vec: Vector3 = Vector3.ONE
var _door_size: Vector3 = Vector3(4.0, 4.0, 0.24)
var _base_color: Color = Color(0.95, 0.85, 0.78, 1.0)
var _accent_color: Color = Color(1.0, 0.52, 0.08, 1.0)

var _mesh_inst: MeshInstance3D
var _coll_shape: CollisionShape3D
var _trigger_area: Area3D
var _trigger_coll: CollisionShape3D
var _shader_mat: ShaderMaterial

var _lbl_id_front: Label3D
var _lbl_id_back: Label3D

var _on_cooldown: bool = false
var _time_left: float = 0.0
var _passing_bodies: Dictionary = {}
var _signals_connected: bool = false
var replay_active: bool = false

func _init() -> void:
	collision_layer = 1
	collision_mask = 0

func _ready() -> void:
	add_to_group("role_doors")
	add_to_group("airlock_doors")
	_connect_role_signals()
	call_deferred("_refresh_visuals")

func setup(type: String, s: Vector3, _col: Color, mesh: Mesh, p_id: int = 1, p_role: String = "orange", p_cooldown: float = DEFAULT_COOLDOWN) -> void:
	add_to_group("role_doors")
	add_to_group("airlock_doors")
	_door_type = type
	_scale_vec = s
	door_id = p_id
	door_role = "blue" if p_role == "blue" else "orange"
	cooldown_time = maxf(0.5, p_cooldown)
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)

	if door_role == "blue":
		_base_color = Color(0.80, 0.88, 0.96, 1.0)
		_accent_color = Color(0.15, 0.75, 1.0, 1.0)
	else:
		_base_color = Color(0.95, 0.85, 0.78, 1.0)
		_accent_color = Color(1.0, 0.52, 0.14, 1.0)

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = AIRLOCK_SHADER
	_shader_mat.set_shader_parameter("door_color", _base_color)
	_shader_mat.set_shader_parameter("accent_color", _accent_color)
	_shader_mat.set_shader_parameter("alpha", 0.35)
	_shader_mat.set_shader_parameter("emission_mult", 0.65)
	_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	_shader_mat.set_shader_parameter("is_circle_door", _door_type.ends_with("_circle"))
	_shader_mat.set_shader_parameter("is_solid", false)
	_shader_mat.set_shader_parameter("circle_visible", false)
	_shader_mat.set_shader_parameter("circle_radius", 0.0)
	_shader_mat.set_shader_parameter("circle_color", Vector3(0.15, 1.0, 0.25))

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = mesh
	_mesh_inst.material_override = _shader_mat
	add_child(_mesh_inst)

	# Коллайдер всегда включён; своя роль проходит через collision_exception
	_coll_shape = CollisionShape3D.new()
	_coll_shape.shape = mesh.create_convex_shape()
	_coll_shape.disabled = false
	add_child(_coll_shape)
	collision_layer = 1
	collision_mask = 0

	# Триггерная зона чуть шире двери, чтобы корректно отслеживать вход и выход
	_trigger_area = Area3D.new()
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 2
	_trigger_coll = CollisionShape3D.new()
	var depth: float = _door_size.z + 1.8
	if _door_type.ends_with("_circle"):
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

	_lbl_id_front = _create_id_label()
	add_child(_lbl_id_front)
	_lbl_id_back = _create_id_label()
	_lbl_id_back.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(_lbl_id_back)
	_update_label_layout()

	_connect_role_signals()
	call_deferred("_refresh_visuals")

func _connect_role_signals() -> void:
	if _signals_connected or not is_inside_tree():
		return
	_signals_connected = true
	var net := get_node_or_null("/root/NetworkManager")
	if net:
		if net.has_signal("duel_roles_swapped") and not net.duel_roles_swapped.is_connected(_on_duel_roles_swapped):
			net.duel_roles_swapped.connect(_on_duel_roles_swapped)
		if net.has_signal("role_door_triggered") and not net.role_door_triggered.is_connected(_on_net_role_door_triggered):
			net.role_door_triggered.connect(_on_net_role_door_triggered)
	var ts := get_node_or_null("/root/TeamScoreManager")
	if ts and ts.has_signal("duel_local_roles_swapped") and not ts.duel_local_roles_swapped.is_connected(_on_local_roles_swapped):
		ts.duel_local_roles_swapped.connect(_on_local_roles_swapped)

func update_size(s: Vector3) -> void:
	_scale_vec = s
	_door_size = Vector3(4.0 * s.x, 4.0 * s.y, 0.24 * s.z)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("door_size", Vector2(_door_size.x, _door_size.y))
	if _trigger_coll != null:
		var depth: float = _door_size.z + 1.8
		if _trigger_coll.shape is BoxShape3D:
			(_trigger_coll.shape as BoxShape3D).size = Vector3(_door_size.x, _door_size.y, depth)
		elif _trigger_coll.shape is CylinderShape3D:
			(_trigger_coll.shape as CylinderShape3D).radius = _door_size.x * 0.5
			(_trigger_coll.shape as CylinderShape3D).height = depth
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
	lbl.modulate = _accent_color
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.double_sided = false
	lbl.no_depth_test = false
	lbl.render_priority = 6
	lbl.outline_render_priority = 5
	return lbl

func _is_drone(node: Node3D) -> bool:
	if node == null:
		return false
	return node.has_method("die") or ("current_team" in node)

func _get_drone_role(node: Node3D) -> String:
	if node == null:
		return ""
	if "current_team" in node:
		return str(node.get("current_team"))
	if "team" in node:
		return str(node.get("team"))
	return ""

func _is_local_drone(node: Node3D) -> bool:
	if not is_inside_tree():
		return false
	var dss := get_node_or_null("/root/DroneStateSync")
	if dss != null:
		var raw: Variant = dss.get("_local_drone_ref")
		if raw == node:
			return true
	return false

func _get_local_player_role() -> String:
	if not is_inside_tree():
		return ""
	var net := get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.get("is_network_active")):
		var players_dict: Variant = net.get("players")
		var my_id: int = int(net.get("my_peer_id"))
		if players_dict is Dictionary and (players_dict as Dictionary).has(my_id):
			var net_team := str((players_dict as Dictionary)[my_id].get("team"))
			if not net_team.is_empty():
				return net_team
	var dss := get_node_or_null("/root/DroneStateSync")
	if dss != null:
		var raw: Variant = dss.get("_local_drone_ref")
		if is_instance_valid(raw) and raw is Node3D:
			return _get_drone_role(raw as Node3D)
	return ""

func _on_body_entered(body: Node3D) -> void:
	if replay_active or not _is_drone(body):
		return
	if _on_cooldown:
		if _is_local_drone(body):
			_play_door_sound("denied")
		return
	var role := _get_drone_role(body)
	if role != door_role:
		if _is_local_drone(body):
			_play_door_sound("denied")
		return
	if not _passing_bodies.has(body):
		_passing_bodies[body] = true
		if body.has_method("add_collision_exception_with"):
			body.call("add_collision_exception_with", self)
		add_collision_exception_with(body)
		if _is_local_drone(body):
			_play_door_sound("touch")

func _on_body_exited(body: Node3D) -> void:
	if not _passing_bodies.has(body):
		return
	_clear_body_exception(body)
	_passing_bodies.erase(body)
	if replay_active or _on_cooldown:
		return
	var net := get_node_or_null("/root/NetworkManager")
	var net_active: bool = net != null and bool(net.get("is_network_active"))
	if net_active:
		if _is_local_drone(body):
			_start_cooldown(true)
	else:
		_start_cooldown(false)

func _clear_body_exception(body: Node3D) -> void:
	if is_instance_valid(body):
		if body.has_method("remove_collision_exception_with"):
			body.call("remove_collision_exception_with", self)
		remove_collision_exception_with(body)

func can_bot_pass(bot_team: String) -> bool:
	return (not replay_active) and (not _on_cooldown) and (bot_team == door_role)

func trigger_bot_pass() -> void:
	if replay_active or _on_cooldown:
		return
	_start_cooldown(false)

func _start_cooldown(broadcast: bool) -> void:
	_on_cooldown = true
	_time_left = maxf(0.5, cooldown_time)
	# Сбрасываем оставшиеся исключения, чтобы никто не прошёл на кулдауне
	for b in _passing_bodies.keys():
		_clear_body_exception(b)
	_passing_bodies.clear()

	if _shader_mat != null:
		var min_dim: float = minf(_door_size.x, _door_size.y)
		_shader_mat.set_shader_parameter("is_solid", true)
		_shader_mat.set_shader_parameter("alpha", 0.88)
		_shader_mat.set_shader_parameter("circle_visible", true)
		_shader_mat.set_shader_parameter("circle_radius", min_dim * 0.35)
		_shader_mat.set_shader_parameter("circle_color", Vector3(0.15, 1.0, 0.25))
	_play_door_sound("spawn")

	if broadcast and is_inside_tree():
		var net := get_node_or_null("/root/NetworkManager")
		if net != null and bool(net.get("is_network_active")) and net.has_method("broadcast_role_door_triggered"):
			net.call("broadcast_role_door_triggered", door_id, cooldown_time)

func _end_cooldown() -> void:
	_on_cooldown = false
	_time_left = 0.0
	_play_door_sound("despawn")
	_refresh_visuals()
	# Если дрон своей роли уже ждёт в триггер-зоне в момент открытия — пускаем его
	if _trigger_area != null:
		for b in _trigger_area.get_overlapping_bodies():
			if b is Node3D:
				_on_body_entered(b as Node3D)

func _process(delta: float) -> void:
	if replay_active:
		return
	if not _on_cooldown:
		return
	_time_left -= delta
	var c_dur: float = maxf(0.5, cooldown_time)
	var progress: float = clampf((c_dur - _time_left) / c_dur, 0.0, 1.0)
	var start_col := Color(0.15, 1.0, 0.25)
	var mid_col := Color(1.0, 0.85, 0.1)
	var end_col := Color(1.0, 0.15, 0.1)
	var cur_col: Color
	if progress < 0.5:
		cur_col = start_col.lerp(mid_col, progress * 2.0)
	else:
		cur_col = mid_col.lerp(end_col, (progress - 0.5) * 2.0)
	var min_dim: float = minf(_door_size.x, _door_size.y)
	var cur_radius: float = lerpf(min_dim * 0.35, min_dim * 0.02, progress)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("circle_radius", cur_radius)
		_shader_mat.set_shader_parameter("circle_color", Vector3(cur_col.r, cur_col.g, cur_col.b))
	if _time_left <= 0.0:
		_end_cooldown()

func _refresh_visuals() -> void:
	if _shader_mat == null:
		return
	if _on_cooldown:
		_shader_mat.set_shader_parameter("is_solid", true)
		_shader_mat.set_shader_parameter("alpha", 0.88)
		_shader_mat.set_shader_parameter("circle_visible", true)
		return
	var local_role := _get_local_player_role()
	var allowed: bool = (local_role == door_role)
	_shader_mat.set_shader_parameter("circle_visible", false)
	_shader_mat.set_shader_parameter("circle_radius", 0.0)
	if allowed:
		_shader_mat.set_shader_parameter("is_solid", false)
		_shader_mat.set_shader_parameter("alpha", 0.32)
	else:
		_shader_mat.set_shader_parameter("is_solid", true)
		_shader_mat.set_shader_parameter("alpha", 0.88)

func _on_duel_roles_swapped(_roles: Dictionary) -> void:
	call_deferred("_refresh_visuals")

func _on_local_roles_swapped() -> void:
	call_deferred("_refresh_visuals")

func _on_net_role_door_triggered(p_door_id: int, p_cooldown: float) -> void:
	if p_door_id != door_id:
		return
	cooldown_time = maxf(0.5, p_cooldown)
	if not _on_cooldown:
		_start_cooldown(false)

func _play_door_sound(kind: String) -> void:
	if replay_active or not is_inside_tree() or not has_node("/root/SfxService"):
		return
	var sfx = get_node("/root/SfxService")
	var method := "play_door_" + kind
	if not sfx.has_method(method):
		return
	sfx.call(method, global_position)

func get_replay_state() -> Dictionary:
	var c_dur: float = maxf(0.5, cooldown_time)
	var prog: float = clampf((c_dur - _time_left) / c_dur, 0.0, 1.0) if _on_cooldown else 0.0
	return {
		"state": 2 if _on_cooldown else 0,
		"time_left": _time_left,
		"progress": prog,
		"nearby": 0
	}

func apply_replay_state(st: Dictionary) -> void:
	replay_active = true
	var s_val: int = int(st.get("state", 0))
	var tl: float = float(st.get("time_left", 0.0))
	if _shader_mat == null:
		return
	if s_val == 2:
		var c_dur: float = maxf(0.5, cooldown_time)
		var progress: float = float(st.get("progress", clampf((c_dur - tl) / c_dur, 0.0, 1.0)))
		var min_dim: float = minf(_door_size.x, _door_size.y)
		_shader_mat.set_shader_parameter("is_solid", true)
		_shader_mat.set_shader_parameter("alpha", 0.88)
		_shader_mat.set_shader_parameter("circle_visible", true)
		_shader_mat.set_shader_parameter("circle_radius", lerpf(min_dim * 0.35, min_dim * 0.02, progress))
	else:
		var obs_role: String = str(st.get("obs_role", door_role))
		var allowed: bool = (obs_role == door_role)
		_shader_mat.set_shader_parameter("circle_visible", false)
		_shader_mat.set_shader_parameter("circle_radius", 0.0)
		if allowed:
			_shader_mat.set_shader_parameter("is_solid", false)
			_shader_mat.set_shader_parameter("alpha", 0.32)
		else:
			_shader_mat.set_shader_parameter("is_solid", true)
			_shader_mat.set_shader_parameter("alpha", 0.88)

func restore_live_visuals() -> void:
	replay_active = false
	_refresh_visuals()
