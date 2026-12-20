extends SceneTree

# ==============================================================================
# test_goal_sequence_solo.gd: ТЗ v12 §1 (Задача 1 — Последовательность гола)
# Проверка: баннер 3 с → телепорт на спавны → мяч на 25% → отсчёт 5 с → разблокировка,
# таймер матча заморожен во время паузы
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const BallController = preload("res://game/ball_controller.gd")

func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   TEST: SOLO GOAL SEQUENCE AUTOMATON (TZ v12 §1)")
	print("=".repeat(60))

	# 1. Загружаем арену
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load arena scene")
	var arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena

	await process_frame
	await physics_frame

	var ball = arena.find_child("FootballBall", true, false)
	assert(ball != null, "FootballBall not found")
	var drone = arena.find_child("PlayerDrone", true, false)
	assert(drone != null, "PlayerDrone not found")

	drone.select_team("blue")
	drone.is_armed = true
	drone.arm_ready = true

	var ts = root.get_node_or_null("TeamScoreManager")
	assert(ts != null, "TeamScoreManager must exist")
	ts.start_match()
	var time_before_goal = ts.match_time

	# --------------------------------------------------------------------------
	# Test 1: Забиваем гол синими в оранжевые ворота -> Фаза BANNER (3 с)
	# --------------------------------------------------------------------------
	print("\n--- Test 1: Goal scored -> BANNER phase (3.0s) ---")
	ball.pickup(drone)
	var orange_pocket_center = GameRules.goal_pocket_aabb("orange").get_center()
	drone.global_position = orange_pocket_center
	await physics_frame
	await physics_frame

	assert(ball.is_post_goal_pause == true, "Ball must be in post_goal_pause")
	assert(ball._goal_seq == BallController.GoalSeq.BANNER, "GoalSeq must be BANNER")
	assert(ball._goal_seq_timer > 2.8 and ball._goal_seq_timer <= GameRules.GOAL_BANNER_SEC, "Banner timer must be ~3.0s, got %f" % ball._goal_seq_timer)
	assert(ts.is_clock_paused == true, "Match clock must be paused during BANNER")
	print("✓ Test 1 PASS: Goal sequence entered BANNER (3.0s), clock paused")

	# --------------------------------------------------------------------------
	# Test 2: Во время BANNER время матча не увеличивается
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Clock remains paused during BANNER ---")
	for i in range(120): # 1 секунда при 120 TPS
		await physics_frame

	assert(ts.is_clock_paused == true, "Clock must stay paused")
	assert(is_equal_approx(ts.match_time, time_before_goal), "match_time must not advance while clock is paused")
	print("✓ Test 2 PASS: Clock did not advance during pause")

	# --------------------------------------------------------------------------
	# Test 3: Конец BANNER (3 с) -> SETUP -> COUNTDOWN (5 с)
	# --------------------------------------------------------------------------
	print("\n--- Test 3: BANNER completion -> SETUP & COUNTDOWN (5.0s) ---")
	# Дожидаемся перехода в COUNTDOWN (ещё 2.5 с = 300 тиков)
	for i in range(300):
		await physics_frame
		if ball._goal_seq == BallController.GoalSeq.REPLAY:
			ball._replay_skip = true
		if ball._goal_seq == BallController.GoalSeq.COUNTDOWN:
			break

	assert(ball._goal_seq == BallController.GoalSeq.COUNTDOWN, "Must transition to COUNTDOWN after BANNER")
	assert(ball.current_state == BallController.BallState.STATE_LOCKED, "Ball must be locked during countdown")
	# Мяч смещён к воротам оранжевых (пропустившая команда): Z > 0
	assert(ball.global_position.z > 5.0, "Ball must spawn closer to conceding team (Z > 5), got Z=%f" % ball.global_position.z)
	print("✓ Test 3 PASS: Successfully transitioned to COUNTDOWN, ball locked with offset")

	# --------------------------------------------------------------------------
	# Test 4: Окончание COUNTDOWN (5 с) -> разблокировка, мяч STATE_FREE, часы идут
	# --------------------------------------------------------------------------
	print("\n--- Test 4: COUNTDOWN completion -> UNLOCKED, STATE_FREE, clock resumed ---")
	# Ждём завершения 5.0 с (600 тиков при 120 TPS + запас)
	for i in range(650):
		await physics_frame
		if ball._goal_seq == BallController.GoalSeq.NONE:
			break

	assert(ball._goal_seq == BallController.GoalSeq.NONE, "GoalSeq must be NONE after countdown")
	assert(ball.is_post_goal_pause == false, "post_goal_pause must be false")
	assert(ball.current_state == BallController.BallState.STATE_FREE, "Ball must be STATE_FREE")
	assert(ts.is_clock_paused == false, "Match clock must be unpaused")
	print("✓ Test 4 PASS: Goal sequence fully completed, ball is FREE, clock unpaused")

	arena.queue_free()
	print("\n" + "=".repeat(60))
	print("🎉 ALL SOLO GOAL SEQUENCE TESTS PASSED!")
	print("=".repeat(60))
	quit(0)
