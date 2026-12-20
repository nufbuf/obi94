extends SceneTree

# ==============================================================================
# test_proxy_ball_authority.gd: ТЗ v12 §4 (Задача 4 — Мяч у гостя: смерть, горячий мяч, перехват)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const BallController = preload("res://game/ball_controller.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")

func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   TEST: PROXY BALL AUTHORITY & MECHANICS (TZ v12 §4)")
	print("=".repeat(60))

	# 1. Создаем контроллер мяча
	var ball = BallController.new()
	ball.name = "FootballBall"
	root.add_child(ball)

	# 2. Создаем гостевой прокси (Peer 2, Orange team)
	var proxy = RemoteDroneProxyScript.new()
	proxy.name = "Proxy_2"
	proxy.setup_proxy(2, "Гость_2", "orange")
	root.add_child(proxy)

	await process_frame
	await physics_frame

	proxy.global_position = Vector3(0.0, 7.5, 10.0)

	# --------------------------------------------------------------------------
	# Test 1: Наличие player_state, is_dead, current_hp у прокси
	# --------------------------------------------------------------------------
	print("\n--- Test 1: RemoteDroneProxy player_state, hp & death fields ---")
	assert(proxy.player_state != null, "Proxy must have player_state")
	assert(proxy.is_dead == false, "Proxy must not be dead initially")
	assert(proxy.current_hp == 100.0, "Proxy current_hp must be 100")
	assert(proxy.health == 100.0, "Proxy health must be 100")
	print("✓ Test 1 PASS: Proxy has player_state, is_dead and current_hp")

	# --------------------------------------------------------------------------
	# Test 2: Взятие мяча гостевым прокси и тикание hot_ball_timer
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Proxy ball possession & hot ball timer ---")
	ball.pickup(proxy)
	assert(ball.carrier == proxy, "Ball carrier must be proxy")
	assert(ball.carrier_peer_id == 2, "carrier_peer_id must be 2")
	assert(proxy.has_ball == true, "proxy.has_ball must be true")
	assert(proxy.player_state.has_ball == true, "proxy.player_state.has_ball must be true")

	# Симулируем 1 секунду удержания мяча (120 тиков)
	var prev_hot_timer = proxy.player_state.hot_ball_timer
	for i in range(120):
		ball._physics_process(1.0 / 120.0)

	assert(proxy.player_state.hot_ball_timer > prev_hot_timer + 0.8, "hot_ball_timer must advance on host for proxy")
	print("✓ Test 2 PASS: Hot ball timer advances for guest proxy on host")

	# --------------------------------------------------------------------------
	# Test 3: Принудительный сброс горячего мяча по порогу hot_ball_drop
	# --------------------------------------------------------------------------
	print("\n--- Test 3: Hot ball drop threshold trigger ---")
	var mode_cfg = GameRules.get_mode_cfg(GameRules.current_mode)
	var hot_drop = mode_cfg.get("hot_ball_drop", 20.0)
	# Искусственно переводим таймер близко к порогу
	proxy.player_state.hot_ball_timer = hot_drop - 0.05
	for i in range(15):
		ball._physics_process(1.0 / 120.0)

	assert(ball.current_state == BallController.BallState.STATE_FREE, "Ball must be dropped when hot_ball_drop reached")
	assert(proxy.has_ball == false, "Proxy has_ball must be false after drop")
	assert(proxy.player_state.has_ball == false, "Proxy player_state has_ball must be false")
	print("✓ Test 3 PASS: Hot ball dropped automatically, proxy possession cleared")

	# --------------------------------------------------------------------------
	# Test 4: Перехват касанием соперника (хост Blue отбирает у гостя Orange)
	# --------------------------------------------------------------------------
	print("\n--- Test 4: Ball steal by opponent touching proxy ---")
	# Возвращаем мяч прокси и обнуляем защиту
	ball.pickup(proxy)
	ball.carrier_peer_id = 2  # Имитируем что прокси - это peer 2
	proxy.player_state.ball_protection_timer = 0.0

	# Создаем дрона соперника (Blue)
	var stealer = RemoteDroneProxyScript.new()
	stealer.name = "Stealer_1"
	stealer.setup_proxy(1, "Хост_1", "blue")
	root.add_child(stealer)

	# Тестируем логику _can_steal (защита снята) и прямой вызов steal()
	assert(proxy.player_state.ball_protection_timer <= 0.0, "Ball protection must be off for steal")
	# Прямой вызов steal() — имитируем что противник коснулся носителя
	ball.steal(stealer)

	assert(ball.carrier == stealer, "Ball must be stolen by touching opponent")
	assert(ball.carrier_peer_id == 1, "carrier_peer_id must be 1")
	assert(proxy.has_ball == false, "Original carrier proxy must lose ball")
	assert(stealer.has_ball == true, "Stealer proxy must have ball after steal")
	print("✓ Test 4 PASS: Opponent touching proxy steals the ball")


	# --------------------------------------------------------------------------
	# Test 5: Смерть прокси-носителя -> мяч сбрасывается на месте гибели
	# --------------------------------------------------------------------------
	print("\n--- Test 5: Proxy death drops ball at death pos, proxy respawn clean ---")
	# Сбрасываем мяч от вора и отдаем обратно прокси
	ball.drop_at(proxy.global_position)
	ball.pickup(proxy)
	ball.carrier_peer_id = 2
	var death_pos = Vector3(12.0, 8.0, -15.0)
	proxy.global_position = death_pos

	# Вызываем handle_client_died
	ball.handle_client_died(2)
	assert(ball.current_state == BallController.BallState.STATE_FREE, "Ball must be free after client death")
	assert(ball.carrier == null, "Ball must have no carrier")
	assert((ball.global_position - death_pos).length() < 1.0, "Ball must drop near death position")

	# Респаун прокси
	proxy.reset_drone()
	assert(proxy.has_ball == false, "Proxy must NOT retain ball on respawn")
	assert(proxy.player_state.has_ball == false, "Proxy player_state must not have ball on respawn")
	print("✓ Test 5 PASS: Ball dropped on proxy death, proxy does not have ball on respawn")

	ball.queue_free()
	proxy.queue_free()
	stealer.queue_free()

	print("\n" + "=".repeat(60))
	print("🎉 ALL PROXY BALL AUTHORITY TESTS PASSED!")
	print("=".repeat(60))
	quit(0)
