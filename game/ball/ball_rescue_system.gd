class_name BallRescueSystem
extends RefCounted

# ==============================================================================
# BallRescueSystem: Защита от застревания мяча на арене (в углах, карманах, щелях)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const STUCK_SPEED: float = GameRules.BALL_STUCK_SPEED # Меньше этой скорости = неподвижен
const STUCK_RESCUE_SEC: float = GameRules.BALL_STUCK_RESCUE_SEC # Через сколько секунд спасать
const STUCK_FREE_PATH: float = GameRules.BALL_STUCK_FREE_PATH # Проход для дрона (м)

var stuck_timer: float = 0.0
var stuck_check_acc: float = 0.0
var stuck_dirs: Array[Vector3] = []
var _drone_shape: SphereShape3D = null
var _drone_path_query: PhysicsShapeQueryParameters3D = null
var _spot_shape: SphereShape3D = null
var _spot_query: PhysicsShapeQueryParameters3D = null


func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gl: Node = (ml as SceneTree).root.get_node_or_null("GameLog")
		if gl != null:
			gl.log_event(&"MATCH", lvl, evt, data)


func get_stuck_dirs() -> Array[Vector3]:
	if stuck_dirs.is_empty():
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					if x != 0 or y != 0 or z != 0:
						stuck_dirs.append(Vector3(x, y, z).normalized())
	return stuck_dirs


func is_in_any_pocket(pos: Vector3) -> bool:
	return GameRules.is_point_in_goal_pocket(pos, "blue", 0.25) or GameRules.is_point_in_goal_pocket(pos, "orange", 0.25)


## true, если сфера дрона может пролететь STUCK_FREE_PATH метров хотя бы в одном из 26 направлений
func has_free_path(from: Vector3, world_3d: World3D) -> bool:
	if not world_3d:
		return false
	var space := world_3d.direct_space_state
	if _drone_shape == null:
		_drone_shape = SphereShape3D.new()
		_drone_shape.radius = GameRules.DRONE_RADIUS
		_drone_path_query = PhysicsShapeQueryParameters3D.new()
		_drone_path_query.shape = _drone_shape
		_drone_path_query.collision_mask = 1
	var q := _drone_path_query
	q.transform = Transform3D(Basis.IDENTITY, from)
	for d in get_stuck_dirs():
		q.motion = d * STUCK_FREE_PATH
		var res: Array = space.cast_motion(q)
		if res.size() > 0 and float(res[0]) >= 0.999:
			return true
	return false


func find_free_spot(origin: Vector3, world_3d: World3D, ball_radius: float, arena_center: Vector3) -> Vector3:
	var fallback_pos: Vector3 = arena_center
	var is_open_world: bool = CustomMapIO.active_world_mode == CustomMapIO.WORLD_MODE_OPEN
	if is_open_world and CustomMapIO.active_bounds_enabled:
		fallback_pos = CustomMapIO.clamp_point_inside_bounds(fallback_pos, ball_radius + 0.5)
	if not world_3d:
		return fallback_pos
	var space := world_3d.direct_space_state
	if _spot_shape == null or not is_equal_approx(_spot_shape.radius, ball_radius * 2.0):
		_spot_shape = SphereShape3D.new()
		_spot_shape.radius = ball_radius * 2.0
		_spot_query = PhysicsShapeQueryParameters3D.new()
		_spot_query.shape = _spot_shape
		_spot_query.collision_mask = 1
	var q := _spot_query
	for r in [1.0, 2.0, 3.0, 4.5, 6.0, 8.0, 12.0]:
		for d in get_stuck_dirs():
			var p: Vector3 = origin + d * float(r)
			if is_open_world:
				if p.y < 1.0 or not CustomMapIO.is_point_inside_bounds(p, ball_radius + 0.5) or is_in_any_pocket(p):
					continue
			elif absf(p.x) > 28.0 or absf(p.z) > 48.0 or p.y < 1.0 or p.y > 24.0 or is_in_any_pocket(p):
				continue
			q.transform = Transform3D(Basis.IDENTITY, p)
			if space.intersect_shape(q, 1).is_empty() and has_free_path(p, world_3d):
				return p
	return fallback_pos


func notify_ball_rescued(tree: SceneTree, nm: Node) -> void:
	var text := I18nScript.t("Ball got stuck and was returned to play")
	if nm and nm.is_network_active:
		nm.notify_system_chat(text)
		return
	var d = tree.root.find_child("PlayerDrone", true, false) if tree else null
	if d and d.has_method("show_toast_message"):
		d.show_toast_message(text, Color(1.0, 0.85, 0.3))


## Проверка застревания (вызывается из ball_controller)
func update_stuck_watch(delta: float, ball: Node3D, is_paused: bool, has_pickup_candidate: bool) -> bool:
	if is_paused or ball.velocity.length() > STUCK_SPEED:
		stuck_timer = 0.0
		stuck_check_acc = 0.0
		return false

	stuck_check_acc += delta
	if stuck_check_acc < 0.5:
		return false

	var dt: float = stuck_check_acc
	stuck_check_acc = 0.0

	var w3d := ball.get_world_3d()
	if has_pickup_candidate or has_free_path(ball.global_position, w3d):
		stuck_timer = 0.0
		return false

	stuck_timer += dt
	if stuck_timer < STUCK_RESCUE_SEC:
		return false

	stuck_timer = 0.0
	var old_pos: Vector3 = ball.global_position
	var rescue_pos := find_free_spot(old_pos, w3d, ball.ball_radius, ball.arena_center)
	_log_match(2, "ball_rescued", {"from": old_pos, "to": rescue_pos, "stuck_sec": STUCK_RESCUE_SEC})
	ball.spawn_at(rescue_pos)
	ball.velocity = Vector3.ZERO
	if ball.has_method("_broadcast_ball_net_state"):
		ball._broadcast_ball_net_state()
	notify_ball_rescued(ball.get_tree(), ball._get_network_manager())
	return true
