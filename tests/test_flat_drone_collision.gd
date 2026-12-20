extends SceneTree

# ==============================================================================
# test_flat_drone_collision.gd — Этап 3 (PLAN-flat-drone-collision)
# Проверяет:
#   1. Константы GameRules и кэшированную форму DroneCollisionHull (48 вершин)
#   2. Настройки PlayerDrone (форма, safe_margin, camera.near, выравнивание 3D-модели, спавн)
#   3. Прохождение горизонтальной щели 0.16 м (горизонтально — да, боком 90° — блок)
#   4. Прохождение вертикальной щели 0.16 м (боком 90° — да, горизонтально — блок)
#   5. Безопасное вращение внутри тесной щели 0.16 м (без застревания, вылета и урона, Yaw работает)
#   6. Плавный наклон с пола (односторонний мягкий отход без провала под пол)
#   7. Сетевую передачу крена 90° через DroneStateSync.pack/unpack_drone_state
#   8. Производительность resolve_safe_rotation в воздухе (< 0.05 мс на тик за 1000 тиков)
# Запуск: godot --headless --path . -s res://tests/test_flat_drone_collision.gd
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const DroneCollisionHull = preload("res://scripts/drone/drone_collision_hull.gd")
const DroneModelBuilder = preload("res://scripts/drone/drone_model_builder.gd")
const DamageModel = preload("res://core/damage_model.gd")
const DroneStateSync = preload("res://scripts/autoload/drone_state_sync.gd")

var _failed: int = 0


func _init() -> void:
	print("==================================================")
	print("  TESTING FLAT DRONE COLLISION & SLIT FLIGHT")
	print("==================================================")
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("✓ " + msg)
	else:
		printerr("❌ " + msg)
		_failed += 1


func _make_box_wall(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	body.global_position = pos
	return body


func _make_test_drone(parent: Node3D, pos: Vector3, basis_init: Basis) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.safe_margin = GameRules.DRONE_SAFE_MARGIN
	body.max_slides = 4
	body.wall_min_slide_angle = 0.0
	var cs := CollisionShape3D.new()
	cs.shape = DroneCollisionHull.get_hull_shape()
	body.add_child(cs)
	parent.add_child(body)
	body.global_transform = Transform3D(basis_init, pos)
	return body


func _run() -> void:
	# 1. Константы и форма коллизии
	_check(is_equal_approx(GameRules.DRONE_HULL_RADIUS, 0.16), "DRONE_HULL_RADIUS == 0.16")
	_check(is_equal_approx(GameRules.DRONE_HULL_HEIGHT, 0.064), "DRONE_HULL_HEIGHT == 0.064")
	_check(is_equal_approx(GameRules.DRONE_HULL_CAP_RADIUS, 0.11), "DRONE_HULL_CAP_RADIUS == 0.11")
	_check(is_equal_approx(GameRules.DRONE_SAFE_MARGIN, 0.005), "DRONE_SAFE_MARGIN == 0.005")
	_check(is_equal_approx(GameRules.DRONE_RADIUS, 0.22), "DRONE_RADIUS preserved at 0.22")

	var s1: ConvexPolygonShape3D = DroneCollisionHull.get_hull_shape()
	var s2: ConvexPolygonShape3D = DroneCollisionHull.get_hull_shape()
	_check(s1 != null and s1 == s2, "DroneCollisionHull.get_hull_shape() returns cached instance")
	_check(s1.points.size() == 48, "Flat hull has 48 vertices (16 segments x 3 rings)")

	# 2. Проверка сцены PlayerDrone
	var drone_scene: PackedScene = load("res://scenes/player_drone.tscn")
	_check(drone_scene != null, "Loaded player_drone.tscn")
	var player_drone: CharacterBody3D = drone_scene.instantiate() as CharacterBody3D
	var arena_env := Node3D.new()
	root.add_child(arena_env)
	_make_box_wall(arena_env, Vector3(0.0, -5.0, 0.0), Vector3(40.0, 1.0, 40.0))
	arena_env.add_child(player_drone)
	await physics_frame
	await physics_frame

	var pd_cs: CollisionShape3D = player_drone.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_check(pd_cs != null and pd_cs.shape is ConvexPolygonShape3D, "PlayerDrone uses ConvexPolygonShape3D in runtime")
	_check(is_equal_approx(player_drone.safe_margin, GameRules.DRONE_SAFE_MARGIN), "PlayerDrone safe_margin matches DRONE_SAFE_MARGIN")
	var cam: Camera3D = player_drone.get_node_or_null("Camera3D") as Camera3D
	_check(cam != null and cam.near >= 0.010 and cam.near <= 0.014, "Camera3D near clip plane in [0.010, 0.014] (got %.4f)" % (cam.near if cam else -1.0))
	var vis_model: Node3D = player_drone.get_node_or_null("DroneVisualModel") as Node3D
	_check(vis_model != null and is_equal_approx(vis_model.position.y, DroneModelBuilder.get_visual_center_offset_y(vis_model.scale.y)),
		"PlayerDrone visual model vertically centered on flat hull (y = %.4f)" % (vis_model.position.y if vis_model else 0.0))

	var tilted_spawn := Transform3D(Basis(Vector3.FORWARD, 0.6) * Basis(Vector3.UP, 1.2), Vector3(1.0, 2.0, 3.0))
	var aligned_spawn: Transform3D = player_drone.call("get_aligned_spawn_transform", tilted_spawn)
	_check(aligned_spawn.basis.y.distance_to(Vector3.UP) < 0.001, "Aligned spawn keeps drone flat (up == Vector3.UP)")

	player_drone.queue_free()
	arena_env.queue_free()
	await physics_frame

	# 3. Тестовый полигон для щелей 0.16 м и пола
	var world := Node3D.new()
	root.add_child(world)

	# Горизонтальная щель 0.16 м по Y: y in [10.00, 10.16] на x=0, z=-2.0 (длина 2.0 м чтобы не вылететь при тесте вращения внутри)
	_make_box_wall(world, Vector3(0.0, 9.50, -2.0), Vector3(4.0, 1.0, 2.0))   # верх y = 10.00
	_make_box_wall(world, Vector3(0.0, 10.66, -2.0), Vector3(4.0, 1.0, 2.0))  # низ y = 10.16

	# Вертикальная щель 0.16 м по X: x in [-0.08, +0.08] на y=20.0, z=-2.0
	_make_box_wall(world, Vector3(-0.58, 20.0, -2.0), Vector3(1.0, 4.0, 0.4)) # правая грань x = -0.08
	_make_box_wall(world, Vector3(0.58, 20.0, -2.0), Vector3(1.0, 4.0, 0.4))  # левая грань x = +0.08

	# Пол на y = 0.0 (верхняя грань y = 0.0)
	_make_box_wall(world, Vector3(0.0, -0.5, 10.0), Vector3(10.0, 1.0, 10.0))

	await physics_frame
	await physics_frame

	var dt: float = 1.0 / 120.0

	# 3a. Горизонтальный пролёт через горизонтальную щель 0.16 м
	var d_h_ok := _make_test_drone(world, Vector3(0.0, 10.08, -0.5), Basis.IDENTITY)
	await physics_frame
	for _i in 90:
		d_h_ok.velocity = Vector3(0.0, 0.0, -4.0)
		d_h_ok.move_and_slide()
	_check(d_h_ok.global_position.z < -3.2, "Horizontal drone passes 0.16m horizontal slit (z = %.2f)" % d_h_ok.global_position.z)

	# 3b. Блокировка боком (90°) в горизонтальной щели 0.16 м
	var d_h_blk := _make_test_drone(world, Vector3(0.0, 10.08, -0.5), Basis(Vector3.FORWARD, PI * 0.5))
	await physics_frame
	for _i in 60:
		d_h_blk.velocity = Vector3(0.0, 0.0, -4.0)
		d_h_blk.move_and_slide()
	_check(d_h_blk.global_position.z > -1.05, "Sideways (90 deg) drone is blocked by 0.16m horizontal slit (z = %.2f)" % d_h_blk.global_position.z)

	# 4a. Вертикальный пролёт боком (90°) через вертикальную щель 0.16 м
	var d_v_ok := _make_test_drone(world, Vector3(0.0, 20.0, -1.0), Basis(Vector3.FORWARD, PI * 0.5))
	await physics_frame
	for _i in 60:
		d_v_ok.velocity = Vector3(0.0, 0.0, -4.0)
		d_v_ok.move_and_slide()
	_check(d_v_ok.global_position.z < -2.6, "Sideways (90 deg) drone passes 0.16m vertical slit (z = %.2f)" % d_v_ok.global_position.z)

	# 4b. Блокировка горизонтального дрона в вертикальной щели 0.16 м
	var d_v_blk := _make_test_drone(world, Vector3(0.0, 20.0, -1.0), Basis.IDENTITY)
	await physics_frame
	for _i in 60:
		d_v_blk.velocity = Vector3(0.0, 0.0, -4.0)
		d_v_blk.move_and_slide()
	_check(d_v_blk.global_position.z > -1.85, "Horizontal drone is blocked by 0.16m vertical slit (z = %.2f)" % d_v_blk.global_position.z)

	# 5. Вращение внутри тесной горизонтальной щели 0.16 м (защита от застревания, урон = 0, Yaw работает)
	var d_slit := _make_test_drone(world, Vector3(0.0, 10.08, -2.0), Basis.IDENTITY)
	await physics_frame
	var space: PhysicsDirectSpaceState3D = d_slit.get_world_3d().direct_space_state
	var q_slit: PhysicsShapeQueryParameters3D = DroneCollisionHull.create_rotation_query(d_slit)
	var col_slit := KinematicCollision3D.new()
	var dmg_model := DamageModel.new()
	var max_slit_dmg: float = 0.0
	var yaw_before_x: Vector3 = d_slit.global_transform.basis.x
	for _i in 30:
		var old_b: Basis = d_slit.global_transform.basis
		var target_b: Basis = old_b.rotated(old_b.z, deg_to_rad(300.0 * dt)).rotated(old_b.y, deg_to_rad(-180.0 * dt)).orthonormalized()
		var safe_b: Basis = DroneCollisionHull.resolve_safe_rotation(
			d_slit, space, q_slit, col_slit, old_b, target_b, 180.0, dt
		)
		d_slit.global_transform.basis = safe_b
		d_slit.velocity = Vector3(0.0, 0.0, -2.0)
		var pre_vel: Vector3 = d_slit.velocity
		d_slit.move_and_slide()
		var normals: Array[Vector3] = []
		for ci in d_slit.get_slide_collision_count():
			normals.append(d_slit.get_slide_collision(ci).get_normal())
		var res: Dictionary = dmg_model.process_collision(pre_vel, normals)
		max_slit_dmg = maxf(max_slit_dmg, float(res.get("damage", 0.0)))

	var slit_pos: Vector3 = d_slit.global_position
	var tilt_deg: float = rad_to_deg(d_slit.global_transform.basis.y.angle_to(Vector3.UP))
	var yaw_turned: float = yaw_before_x.angle_to(d_slit.global_transform.basis.x)
	_check(slit_pos.is_finite() and slit_pos.y > 10.01 and slit_pos.y < 10.15,
		"Drone stays safely inside 0.16m slit during rotation (y = %.4f)" % slit_pos.y)
	_check(tilt_deg < 40.0, "Tilt clamped inside 0.16m slit instead of wedging to 90 deg (tilt = %.1f deg)" % tilt_deg)
	_check(yaw_turned > 0.15, "Yaw rotation preserved inside 0.16m slit (turned %.2f rad)" % yaw_turned)
	_check(max_slit_dmg == 0.0, "No false impact damage while sliding/rotating in slit (dmg = %.2f)" % max_slit_dmg)

	# 6. Плавный наклон с пола (односторонний контакт, «как шарик»)
	var d_floor := _make_test_drone(world, Vector3(0.0, 0.037, 10.0), Basis.IDENTITY)
	await physics_frame
	var q_floor: PhysicsShapeQueryParameters3D = DroneCollisionHull.create_rotation_query(d_floor)
	var col_floor := KinematicCollision3D.new()
	var start_y: float = d_floor.global_position.y
	for _i in 24:
		var old_bf: Basis = d_floor.global_transform.basis
		var target_bf: Basis = old_bf.rotated(old_bf.z, deg_to_rad(250.0 * dt)).orthonormalized()
		var safe_bf: Basis = DroneCollisionHull.resolve_safe_rotation(
			d_floor, space, q_floor, col_floor, old_bf, target_bf, 0.0, dt
		)
		d_floor.global_transform.basis = safe_bf
	var floor_tilt_deg: float = rad_to_deg(d_floor.global_transform.basis.y.angle_to(Vector3.UP))
	q_floor.transform = d_floor.global_transform
	var floor_pen: Dictionary = space.get_rest_info(q_floor)
	_check(floor_tilt_deg > 30.0, "Drone tilts freely on floor like ball (tilt = %.1f deg)" % floor_tilt_deg)
	_check(d_floor.global_position.y > start_y + 0.02 and floor_pen.is_empty(),
		"Floor tilt lifts hull cleanly without sinking into floor (y = %.4f)" % d_floor.global_position.y)

	# 7. Сетевая упаковка крена 90° боком
	var side_q: Quaternion = Basis(Vector3.FORWARD, PI * 0.5).get_rotation_quaternion()
	var packed: PackedByteArray = DroneStateSync.pack_drone_state({"rot": side_q, "pos": Vector3.ZERO, "vel": Vector3.ZERO})
	var unpacked: Dictionary = DroneStateSync.unpack_drone_state(packed)
	var rot_out: Quaternion = unpacked.get("rot", Quaternion.IDENTITY)
	var ang_err_deg: float = rad_to_deg(side_q.angle_to(rot_out))
	_check(ang_err_deg < 0.1, "DroneStateSync preserves 90-deg sideways roll accurately (err = %.4f deg)" % ang_err_deg)

	# 8. Производительность resolve_safe_rotation в воздухе за 1000 тиков
	var d_air := _make_test_drone(world, Vector3(0.0, 100.0, 0.0), Basis.IDENTITY)
	await physics_frame
	var q_air: PhysicsShapeQueryParameters3D = DroneCollisionHull.create_rotation_query(d_air)
	var col_air := KinematicCollision3D.new()
	var t0_us: int = Time.get_ticks_usec()
	for _i in 1000:
		var ob: Basis = d_air.global_transform.basis
		var tb: Basis = ob.rotated(ob.x, 0.02).orthonormalized()
		var sb: Basis = DroneCollisionHull.resolve_safe_rotation(
			d_air, space, q_air, col_air, ob, tb, 0.0, dt
		)
		d_air.global_transform.basis = sb
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_us) / 1000.0
	var per_tick_ms: float = elapsed_ms / 1000.0
	_check(per_tick_ms < 0.05, "Air rotation check < 0.05 ms/tick (avg = %.5f ms/tick, total 1000 = %.2f ms)" % [per_tick_ms, elapsed_ms])

	world.queue_free()
	print("==================================================")
	if _failed == 0:
		print("🎉 ALL FLAT DRONE COLLISION TESTS PASSED!")
		quit(0)
	else:
		printerr("❌ FAILED CHECKS: %d" % _failed)
		quit(1)
