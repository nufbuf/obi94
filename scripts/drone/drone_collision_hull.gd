class_name DroneCollisionHull
extends RefCounted
## Процедурный генератор и кэш выпуклой плоской коллизии локального дрона.
## Форма «скруглённый плоский диск» (16 сегментов × 3 кольца = 48 вершин):
## плоские верх/низ для устойчивой посадки и скошенный обод для плавного захода в узкие щели.

const GameRules = preload("res://autoload/game_rules.gd")

const HULL_SEGMENTS: int = 16
const MAX_ROT_PUSH_DISTANCE: float = 0.045
const PUSH_SEARCH_STEPS: int = 5
const ROT_CLAMP_STEPS: int = 5
const TILT_EPSILON_SQ: float = 1e-10

static var _cached_hull_shape: ConvexPolygonShape3D = null


## Возвращает единый кэшированный ConvexPolygonShape3D плоского корпуса дрона.
static func get_hull_shape() -> ConvexPolygonShape3D:
	if _cached_hull_shape != null:
		return _cached_hull_shape
	_cached_hull_shape = _build_hull_shape()
	return _cached_hull_shape


## Строит массив из 48 вершин (16 сегментов × 3 кольца) по константам GameRules.
static func build_hull_points() -> PackedVector3Array:
	var half_h: float = GameRules.DRONE_HULL_HEIGHT * 0.5
	var r_outer: float = GameRules.DRONE_HULL_RADIUS
	var r_cap: float = GameRules.DRONE_HULL_CAP_RADIUS
	var points := PackedVector3Array()
	points.resize(HULL_SEGMENTS * 3)
	for i in HULL_SEGMENTS:
		var angle: float = float(i) * TAU / float(HULL_SEGMENTS)
		var cx: float = cos(angle)
		var cz: float = sin(angle)
		points[i] = Vector3(cx * r_cap, half_h, cz * r_cap)
		points[HULL_SEGMENTS + i] = Vector3(cx * r_outer, 0.0, cz * r_outer)
		points[HULL_SEGMENTS * 2 + i] = Vector3(cx * r_cap, -half_h, cz * r_cap)
	return points


static func _build_hull_shape() -> ConvexPolygonShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.margin = GameRules.DRONE_SAFE_MARGIN
	shape.points = build_hull_points()
	return shape


## Создаёт предвыделенный запрос формы для проверки безопасного вращения (ноль аллокаций на тик).
static func create_rotation_query(body: CharacterBody3D) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = get_hull_shape()
	query.collision_mask = body.collision_mask
	query.margin = body.safe_margin
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var exclude: Array[RID] = [body.get_rid()]
	query.exclude = exclude
	return query


## Безопасно применяет Acro-поворот: в воздухе — 1 запрос; при касании одной поверхности — мягкий
## отход по нормали без залипаний; при зажатии с двух сторон — зажим наклона с сохранением Yaw.
static func resolve_safe_rotation(
	body: CharacterBody3D,
	space_state: PhysicsDirectSpaceState3D,
	query: PhysicsShapeQueryParameters3D,
	col_out: KinematicCollision3D,
	old_basis: Basis,
	target_basis: Basis,
	yaw_rate_deg_s: float,
	delta: float
) -> Basis:
	if not target_basis.is_finite():
		return old_basis
	if old_basis.y.distance_squared_to(target_basis.y) <= TILT_EPSILON_SQ:
		return target_basis

	var origin: Vector3 = body.global_position
	query.collision_mask = body.collision_mask
	query.margin = body.safe_margin
	query.transform = Transform3D(target_basis, origin)
	var rest_info: Dictionary = space_state.get_rest_info(query)
	if rest_info.is_empty():
		return target_basis

	var normal: Vector3 = rest_info.get("normal", Vector3.ZERO)
	var avail_push: float = 0.0
	var hit_opposite: bool = false
	if normal.length_squared() > 1e-6:
		normal = normal.normalized()
		var max_push: float = MAX_ROT_PUSH_DISTANCE
		avail_push = max_push
		if body.test_move(Transform3D(old_basis, origin), normal * max_push, col_out, body.safe_margin, false):
			hit_opposite = true
			var travel_dist: float = col_out.get_travel().dot(normal)
			avail_push = clampf(travel_dist - 0.0005, 0.0, max_push)
		if avail_push > 0.0005:
			query.transform = Transform3D(target_basis, origin + normal * avail_push)
			if space_state.get_rest_info(query).is_empty():
				var push_lo: float = 0.0
				var push_hi: float = avail_push
				for _step in PUSH_SEARCH_STEPS:
					var push_mid: float = (push_lo + push_hi) * 0.5
					query.transform = Transform3D(target_basis, origin + normal * push_mid)
					if space_state.get_rest_info(query).is_empty():
						push_hi = push_mid
					else:
						push_lo = push_mid
				body.global_position = origin + normal * push_hi
				return target_basis

	# Зажим крена/тангажа при двустороннем контакте с сохранением рыскания (Yaw)
	var base_basis: Basis = old_basis
	var yaw_rad: float = deg_to_rad(-yaw_rate_deg_s * delta)
	if absf(yaw_rad) > 1e-7:
		var axis_y: Vector3 = old_basis.y.normalized()
		var yaw_candidate: Basis = old_basis.rotated(axis_y, yaw_rad).orthonormalized()
		query.transform = Transform3D(yaw_candidate, origin)
		var yaw_info: Dictionary = space_state.get_rest_info(query)
		if yaw_info.is_empty():
			base_basis = yaw_candidate
		else:
			var yn: Vector3 = yaw_info.get("normal", Vector3.ZERO)
			if yn.length_squared() > 1e-6 and absf(yn.normalized().dot(axis_y)) >= 0.5:
				base_basis = yaw_candidate

	var q_from: Quaternion = base_basis.get_rotation_quaternion()
	var q_to: Quaternion = target_basis.get_rotation_quaternion()
	if q_from.dot(q_to) < 0.0:
		q_to = -q_to

	var best_t: float = _find_safe_slerp_t(space_state, query, q_from, q_to, origin)
	if best_t <= 0.0 and avail_push > 0.002 and normal.length_squared() > 1e-6:
		var shift_dist: float = (avail_push * 0.5) if hit_opposite else avail_push
		var shift_origin: Vector3 = origin + normal * shift_dist
		var shift_best_t: float = _find_safe_slerp_t(space_state, query, q_from, q_to, shift_origin)
		if shift_best_t > 0.05:
			body.global_position = shift_origin
			return Basis(q_from.slerp(q_to, shift_best_t)).orthonormalized()

	if best_t <= 0.0:
		return base_basis
	return Basis(q_from.slerp(q_to, best_t)).orthonormalized()


static func _find_safe_slerp_t(
	space_state: PhysicsDirectSpaceState3D,
	query: PhysicsShapeQueryParameters3D,
	q_from: Quaternion,
	q_to: Quaternion,
	pos: Vector3
) -> float:
	var lo: float = 0.0
	var hi: float = 1.0
	var best_t: float = 0.0
	for _step in ROT_CLAMP_STEPS:
		var mid: float = (lo + hi) * 0.5
		var b_mid: Basis = Basis(q_from.slerp(q_to, mid)).orthonormalized()
		query.transform = Transform3D(b_mid, pos)
		if space_state.get_rest_info(query).is_empty():
			best_t = mid
			lo = mid
		else:
			hi = mid
	return best_t
