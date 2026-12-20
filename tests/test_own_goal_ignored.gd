extends SceneTree

# ==============================================================================
# test_own_goal_ignored.gd: ТЗ v0.7 P5, P8
# Проверка: свои ворота игнорируются, мяч спасается из кармана в центр
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const BallController = preload("res://game/ball_controller.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING OWN GOAL IGNORED & POCKET RESCUE (v0.7 P5)")
	print("=".repeat(50))

	# 1. Загружаем арену
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load MAP_PATH scene")
	var arena = scene.instantiate()
	root.add_child(arena)

	await process_frame
	await physics_frame

	var ball = arena.find_child("FootballBall", true, false)
	assert(ball != null, "FootballBall not found in arena")
	var drone = arena.find_child("PlayerDrone", true, false)
	assert(drone != null, "PlayerDrone not found in arena")

	var blue_pocket_center = GameRules.goal_pocket_aabb("blue").get_center()
	var orange_pocket_center = GameRules.goal_pocket_aabb("orange").get_center()

	var goal_emitted = [false]
	var goal_scoring_team = [""]
	ball.goal_scored.connect(func(t):
		goal_emitted[0] = true
		goal_scoring_team[0] = t
	)

	# --------------------------------------------------------------------------
	# Test 1: Синий носитель в синем кармане (свои ворота) -> нет гола!
	# --------------------------------------------------------------------------
	print("\n--- Test 1: Blue carrier enters Blue goal pocket (own goal) ---")
	drone.select_team("blue")
	ball.pickup(drone)
	assert(ball.current_state == BallController.BallState.STATE_CARRIED, "Ball must be carried")
	assert(ball.carrier_team == "blue", "Carrier team must be blue")

	drone.global_position = blue_pocket_center
	for i in range(10):
		await physics_frame

	assert(goal_emitted[0] == false, "Own goal must NOT emit goal_scored signal!")
	assert(ball.current_state == BallController.BallState.STATE_CARRIED, "Ball should still be carried, no goal reset")
	print("✓ Test 1 PASS: Blue carrier in blue pocket does NOT trigger a goal")

	# --------------------------------------------------------------------------
	# Test 2: Оранжевый носитель в оранжевом кармане -> нет гола!
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Orange carrier enters Orange goal pocket (own goal) ---")
	drone.select_team("orange")
	ball.carrier_team = "orange"
	drone.global_position = orange_pocket_center
	for i in range(10):
		await physics_frame

	assert(goal_emitted[0] == false, "Own goal must NOT emit goal_scored signal!")
	print("✓ Test 2 PASS: Orange carrier in orange pocket does NOT trigger a goal")

	# --------------------------------------------------------------------------
	# Test 3: Мяч в кармане ворот спасается через BALL_POCKET_RESCUE_SEC
	# --------------------------------------------------------------------------
	print("\n--- Test 3: Free ball in pocket is rescued to center after 0.5s ---")
	ball.drop_at(blue_pocket_center)
	assert(ball.current_state == BallController.BallState.STATE_FREE, "Ball must be free")
	assert((ball.global_position - blue_pocket_center).length() < 0.5, "Ball must be in blue pocket")

	# Ждём спасения мяча (> BALL_POCKET_RESCUE_SEC = 0.5с)
	var rescued = false
	for i in range(75):
		await physics_frame
		if abs(ball.global_position.z) < 1.0 and (abs(ball.global_position.y - GameRules.BALL_CENTER_Y) < 1.0 or abs(ball.global_position.y - GameRules.RING_CENTER_Y) < 1.0):
			rescued = true
			break

	assert(rescued, "Ball in pocket must be rescued to arena center (Z~0), but position is: %s" % str(ball.global_position))
	print("✓ Test 3 PASS: Ball in pocket rescued to arena center at %s" % str(ball.global_position))

	arena.queue_free()
	print("\n" + "=".repeat(50))
	print("🎉 ALL OWN GOAL & POCKET RESCUE TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
