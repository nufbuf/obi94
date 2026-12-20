extends SceneTree

# ==============================================================================
# test_post_goal_flow.gd: ТЗ v0.7 P6, P8
# Проверка: свободный полёт после гола, отложенный телепорт, армирование, мяч
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const BallController = preload("res://game/ball_controller.gd")
const MatchManagerScript = preload("res://game/match_manager.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING POST-GOAL FLOW & TIMINGS (v0.7 P6)")
	print("=".repeat(50))

	# 1. Загружаем арену
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load MAP_PATH scene")
	var arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena

	await process_frame
	await physics_frame

	var ball = arena.find_child("FootballBall", true, false)
	assert(ball != null, "FootballBall not found in arena")
	var drone = arena.find_child("PlayerDrone", true, false)
	assert(drone != null, "PlayerDrone not found in arena")

	# Подготовка дрона: армирован, позиция в арене (10, 8, -5)
	drone.select_team("blue")
	drone.is_armed = true
	drone.arm_ready = true
	var flight_pos = Vector3(10.0, 8.0, -5.0)
	drone.global_position = flight_pos

	var teleport_signal_emitted = [false]
	ball.post_goal_teleport_due.connect(func():
		teleport_signal_emitted[0] = true
	)

	# --------------------------------------------------------------------------
	# Test 1: Сразу после гола дрон НЕ телепортируется (праздничный свободный полёт)
	# --------------------------------------------------------------------------
	print("\n--- Test 1: Celebration flight immediately after goal ---")
	ball.pickup(drone)
	# Забиваем гол синими в оранжевые ворота
	var orange_pocket_center = GameRules.goal_pocket_aabb("orange").get_center()
	drone.global_position = orange_pocket_center
	await physics_frame
	await physics_frame

	assert(ball.is_post_goal_pause == true, "Ball must be in post_goal_pause")
	# Перемещаем дрон в точку полёта
	drone.global_position = flight_pos
	await physics_frame

	# Проверяем, что телепорт ещё не произошёл (T0 ... T0 + 0.5с)
	for i in range(25):
		await physics_frame

	assert(teleport_signal_emitted[0] == false, "post_goal_teleport_due must NOT emit during celebration")
	assert((drone.global_position - flight_pos).length() < 1.0, "Drone must continue flying, not teleported yet")
	print("✓ Test 1 PASS: Drone continues flying after goal, no premature teleport")

	# --------------------------------------------------------------------------
	# Test 2: Телепорт через GOAL_BANNER_SEC (3.0 с = 360 тиков при 120 TPS) и дрон остаётся ARMED
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Teleport after celebration delay, drone remains armed ---")
	# Ждём завершения празднования/баннера (3.0 с)
	for i in range(450):
		await physics_frame
		if ball._goal_seq == BallController.GoalSeq.REPLAY:
			ball._replay_skip = true
		if teleport_signal_emitted[0]:
			break

	assert(teleport_signal_emitted[0] == true, "post_goal_teleport_due must emit after celebration duration")

	# Проверяем, что дрон телепортирован на спавн своей базы (синяя база z ~ -40)
	# Даём пару кадров на затемнение/телепорт
	for i in range(30):
		await physics_frame

	assert(drone.global_position.z < -35.0, "Drone must be teleported to base (Z < -35), got: %s" % str(drone.global_position))
	assert(drone.is_armed == true, "Drone must remain ARMED after post-goal teleport")
	assert(drone.arm_ready == true, "Drone arm_ready must be true")
	print("✓ Test 2 PASS: Drone teleported to base after celebration, remains ARMED")

	# --------------------------------------------------------------------------
	# Test 3: Мяч возвращается в игру после GOAL_COUNTDOWN_SEC (5.0 с = 600 тиков при 120 TPS)
	# --------------------------------------------------------------------------
	print("\n--- Test 3: Ball returns to play after post-goal pause ---")
	for i in range(750):
		await physics_frame
		if not ball.is_post_goal_pause:
			break

	assert(not ball.is_post_goal_pause, "Ball must exit post_goal_pause after pause expires")
	print("✓ Test 3 PASS: Post-goal pause completed, ball is active")

	# --------------------------------------------------------------------------
	# Test 4: Гол, завершающий матч (MatchManager), не производит повторный телепорт
	# --------------------------------------------------------------------------
	print("\n--- Test 4: Goal that ends match does not produce teleport ---")
	var mm = MatchManagerScript.new()
	root.add_child(mm)
	mm.reset()
	mm.phase = GameRules.MatchPhase.OVERTIME
	var match_ended = [false]
	mm.match_ended_signal.connect(func(_w, _b, _o): match_ended[0] = true)
	mm.on_goal_scored("blue")
	assert(mm.phase == GameRules.MatchPhase.ENDED, "Overtime goal must immediately set phase to ENDED")
	assert(match_ended[0], "match_ended_signal emitted")
	# Проверяем, что в фазе ENDED не рассылается post_goal_teleport
	assert(not mm._goal_teleport_sent, "Teleport flag should not be sent for match-ending goal")
	mm.queue_free()
	print("✓ Test 4 PASS: Match-ending goal sets phase ENDED without teleport")

	arena.queue_free()
	print("\n" + "=".repeat(50))
	print("🎉 ALL POST-GOAL FLOW TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
