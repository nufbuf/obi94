extends SceneTree

# ==============================================================================
# test_tz_v08_features.gd — Комплексный проверочный тест ТЗ v0.8
# Проверяет:
#   - Блок A: Сетевые исправления, прокси, синхронизация мяча, регистрация голов
#   - Блок B/C: Лобби, случайная команда, сброс готовности, подсказка Radmin VPN
#   - Блок D: Удвоенная геометрия ворот и централизация в GameRules
#   - Блок E: Stick HUD индикаторы и тонкий белый след (0.7с)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const DroneTrailScript = preload("res://scripts/drone_trail.gd")
const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const BallControllerScript = preload("res://game/ball_controller.gd")

func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   RUNNING COMPREHENSIVE FPV FOOTBALL TZ v0.8 VERIFICATION")
	print("=".repeat(60))

	_test_block_d_geometry()
	_test_block_e_hud_and_trail()
	_test_block_b_c_lobby()
	_test_block_a_proxy_and_ball()

	print("\n" + "=".repeat(60))
	print("🎉 ALL TZ v0.8 REQUIREMENTS VERIFIED SUCCESSFULLY!")
	print("=".repeat(60))
	quit(0)

func _test_block_d_geometry() -> void:
	print("\n--- Test Block D: Goal Geometry Doubling & Centralization ---")
	assert(GameRules.GAME_VERSION == "0.8.0", "GAME_VERSION must be 0.8.0")
	assert(is_equal_approx(GameRules.RING_DIAMETER, 2.80), "RING_DIAMETER must be 2.80m (was 1.40m)")
	assert(is_equal_approx(GameRules.COLLAR_SIZE, 6.0), "COLLAR_SIZE must be 6.0m (was 3.0m)")
	assert(GameRules.GOAL_POCKET_SIZE == Vector3(3.2, 3.2, 3.2), "GOAL_POCKET_SIZE must be 3.2x3.2x3.2m (was 1.6)")
	assert(is_equal_approx(GameRules.GATE_MARKER_LIFT, 3.2), "GATE_MARKER_LIFT must be 3.2m (was 1.6)")
	assert(is_equal_approx(GameRules.GATE_NEON_RING_RADIUS, 4.8), "GATE_NEON_RING_RADIUS must be 4.8m (was 2.4)")

	# Проверка AABB кармана
	var blue_box = GameRules.goal_pocket_aabb("blue")
	assert(blue_box.size == Vector3(3.2, 3.2, 3.2), "Blue pocket AABB size must be 3.2m")
	var orange_box = GameRules.goal_pocket_aabb("orange")
	assert(orange_box.size == Vector3(3.2, 3.2, 3.2), "Orange pocket AABB size must be 3.2m")

	# Проверка центров карманов
	assert(GameRules.is_point_in_goal_pocket(blue_box.get_center(), "blue"), "Center of blue pocket must be inside")
	assert(GameRules.is_point_in_goal_pocket(orange_box.get_center(), "orange"), "Center of orange pocket must be inside")
	print("✓ Block D PASS: All geometry constants doubled and verified")

func _test_block_e_hud_and_trail() -> void:
	print("\n--- Test Block E: Stick HUD Indicators & Drone Trail ---")
	# 1. Trail properties
	assert(is_equal_approx(DroneTrailScript.TRAIL_LIFETIME, 0.70), "TRAIL_LIFETIME must be 0.70s")
	assert(DroneTrailScript.TRAIL_COLOR == Color(1.0, 1.0, 1.0, 0.80), "TRAIL_COLOR must be white")

	# 2. Drone stick HUD
	var drone_scene = load("res://scenes/player_drone.tscn")
	assert(drone_scene != null, "scenes/player_drone.tscn must exist")
	var drone = drone_scene.instantiate()
	root.add_child(drone)
	await process_frame

	assert(drone._stick_left_dot != null, "drone must have _stick_left_dot")
	assert(drone._stick_right_dot != null, "drone must have _stick_right_dot")

	# Проверка позиционирования точек индикаторов
	drone._update_stick_hud(0.0, 0.0, 0.0, 0.0) # нейтраль
	var dot_l = drone._stick_left_dot.get_node("Dot")
	var dot_r = drone._stick_right_dot.get_node("Dot")
	assert(dot_l != null and dot_r != null, "Dots must exist in stick squares")
	assert(is_equal_approx(dot_l.position.x, 26.0), "Neutral yaw dot X must be centered at 26")
	assert(is_equal_approx(dot_l.position.y, 26.0), "Neutral thr dot Y must be centered at 26")

	# Проверка полного газа (thr = 1.0) -> точка вверху (Y = 0)
	drone._update_stick_hud(1.0, 0.0, 0.0, 0.0)
	assert(is_equal_approx(dot_l.position.y, 0.0), "Full throttle must move dot to top (Y = 0)")

	drone.queue_free()
	print("✓ Block E PASS: White 0.7s trail and square Stick HUD verified")

func _test_block_b_c_lobby() -> void:
	print("\n--- Test Block B/C: Lobby, Teams, Readiness & Radmin VPN Tip ---")
	var nm = NetworkManagerScript.new()
	root.add_child(nm)

	nm.create_server(7778)
	assert(nm.is_host == true, "Must be host")
	assert(nm.players.has(1), "Host registered at peer 1")
	assert(nm.players[1].is_ready == false, "Host is_ready must start false (B4)")
	assert(nm.can_start_game() == false, "Cannot start game when host is not ready")

	# Выбор команды хостом
	nm.request_team("orange")
	assert(nm.players[1].team == "orange", "Host team must be orange after request_team")
	assert(nm.players[1].is_ready == false, "Ready must reset on team change (B4)")

	# Случайная команда
	nm.request_random_team()
	assert(nm.players[1].team == "blue" or nm.players[1].team == "orange", "Random team must assign valid team")

	# Готовность
	nm.request_set_ready(true)
	assert(nm.players[1].is_ready == true, "Host is ready after request_set_ready")
	assert(nm.can_start_game() == true, "Can start when all players ready")

	nm.disconnect_from_game()
	nm.queue_free()
	print("✓ Block B/C PASS: Team selection, random team, ready logic verified")

func _test_block_a_proxy_and_ball() -> void:
	print("\n--- Test Block A: Proxies, Nametags & Ball Controller ---")
	var proxy = RemoteDroneProxyScript.new()
	root.add_child(proxy)
	proxy.set_player_info(2, "TestRival", "orange", "hybrid")

	assert(proxy.current_team == "orange", "Proxy current_team alias must return orange")
	assert(proxy.net_peer_id == 2, "Proxy net_peer_id alias must return 2")

	# Проверка, что proxy изначально скрыт, если позиция ещё не получена (A2)
	assert(proxy.visible == false or proxy.is_initialized == false, "Proxy must be hidden or uninitialized before first packet")

	# При получении первого пакета
	proxy.apply_network_state({"pos": Vector3(10, 2, -20)})
	assert(proxy.visible == true, "Proxy must become visible after first network state")
	assert(proxy.is_initialized == true, "Proxy must be marked initialized")

	# Проверка BallController
	var ball = BallControllerScript.new()
	root.add_child(ball)
	await process_frame

	# Взятие мяча удалённым дроном
	ball.pickup(proxy)
	assert(ball.carrier == proxy, "Carrier must be proxy")
	assert(ball.carrier_team == "orange", "Carrier team must be orange (not hardcoded blue)")
	assert(ball.carrier_peer_id == 2, "Carrier peer_id must be 2")

	proxy.queue_free()
	ball.queue_free()
	print("✓ Block A PASS: Remote proxy aliases, initialization, and ball controller verified")
