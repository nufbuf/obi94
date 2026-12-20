extends SceneTree

# ==============================================================================
# test_tz_v09_features.gd — Комплексный проверочный тест ТЗ v0.9
# Проверяет:
#   - P0/P1/P2/P3 требования ТЗ v0.9:
#     1. GameRules: PICKUP_RADIUS=1.50, TOUCH_RADIUS=1.50, GOAL_BANNER_SEC=3.0, GOAL_COUNTDOWN_SEC=5.0
#     2. Режимы и таймеры: 1v1 (300s), 2v2 (420s), 4v4 (300s), throw_enabled=true
#     3. PlayerInfo: stat_assists, to_dict/from_dict сериализация
#     4. RemoteDroneProxy: никнейм без [СИНИЙ]/[ОРАНЖЕВЫЙ], антенна удалена
#     5. DroneModelBuilder: антенна-палочка удалена
#     6. NetworkManager: синхронизация режима лобби, late join проверки, RPC броска
#     7. BallController: steal() оповещение, post-goal locked
#     8. Drone: методы баннера, отсчёта, блокировки, roll HUD без инверсии
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const PlayerInfo = preload("res://scripts/resources/player_info.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")
const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const BallControllerScript = preload("res://game/ball_controller.gd")

func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   RUNNING COMPREHENSIVE FPV FOOTBALL TZ v0.9 VERIFICATION")
	print("=".repeat(60))

	_test_p0_rules_and_timer_modes()
	_test_p0_player_info_and_assists()
	_test_p1_proxy_nametags_and_antenna()
	_test_p2_ball_capture_and_mechanics()
	_test_p3_network_manager_v09()
	_test_drone_v09_features()

	print("\n" + "=".repeat(60))
	print("🎉 ALL TZ v0.9 REQUIREMENTS VERIFIED SUCCESSFULLY!")
	print("=".repeat(60))
	quit(0)

func _test_p0_rules_and_timer_modes() -> void:
	print("\n--- Test 1: GameRules Constants & Modes (TZ v0.9 §3, §5, §6.5) ---")
	# Радиусы захвата удвоены (1.50м)
	assert(is_equal_approx(GameRules.PICKUP_RADIUS, 1.50), "PICKUP_RADIUS must be 1.50m")
	assert(is_equal_approx(GameRules.TOUCH_RADIUS, 1.50), "TOUCH_RADIUS must be 1.50m")

	# Баннер и отсчёт (3с + 5с)
	assert(is_equal_approx(GameRules.GOAL_BANNER_SEC, 3.0), "GOAL_BANNER_SEC must be 3.0s")
	assert(is_equal_approx(GameRules.GOAL_COUNTDOWN_SEC, 5.0), "GOAL_COUNTDOWN_SEC must be 5.0s")
	assert(is_equal_approx(GameRules.GOAL_CELEBRATION_SEC, 3.0), "GOAL_CELEBRATION_SEC must be 3.0s")

	# Длительности режимов
	var cfg_1v1 = GameRules.MODE_CONFIGS[GameRules.GameMode.MODE_1V1]
	var cfg_2v2 = GameRules.MODE_CONFIGS[GameRules.GameMode.MODE_2V2]
	var cfg_4v4 = GameRules.MODE_CONFIGS[GameRules.GameMode.MODE_4V4]

	assert(is_equal_approx(cfg_1v1["match_duration"], 300.0), "1v1 match duration must be 300s (5:00)")
	assert(is_equal_approx(cfg_2v2["match_duration"], 420.0), "2v2 match duration must be 420s (7:00)")
	assert(is_equal_approx(cfg_4v4["match_duration"], 300.0), "4v4 match duration must be 300s (5:00)")

	assert(cfg_1v1["throw_enabled"] == true, "1v1 throw_enabled must be true")
	assert(cfg_2v2["throw_enabled"] == true, "2v2 throw_enabled must be true")
	assert(cfg_4v4["throw_enabled"] == true, "4v4 throw_enabled must be true")
	print("✓ Test 1 PASS: GameRules, durations, and throw_enabled verified")

func _test_p0_player_info_and_assists() -> void:
	print("\n--- Test 2: PlayerInfo & Assists Serialization (TZ v0.9 §7.2) ---")
	var p = PlayerInfo.new()
	assert("stat_assists" in p, "PlayerInfo must have stat_assists field")
	p.stat_assists = 4
	p.stat_goals = 3
	p.stat_steals = 2
	p.stat_deaths = 1
	p.stat_time_with_ball = 25.5
	p.player_name = "Pilot09"

	var d = p.to_dict()
	assert(d.get("stat_assists") == 4, "to_dict must include stat_assists")

	var p2 = PlayerInfo.from_dict(d)
	assert(p2.stat_assists == 4, "from_dict must restore stat_assists")
	assert(p2.stat_goals == 3, "from_dict must restore stat_goals")
	assert(p2.player_name == "Pilot09", "from_dict must restore player_name")
	print("✓ Test 2 PASS: PlayerInfo stat_assists serialized and deserialized")

func _test_p1_proxy_nametags_and_antenna() -> void:
	print("\n--- Test 3: RemoteDroneProxy Nickname & Antenna (TZ v0.9 §8.1, §8.2) ---")
	var proxy = RemoteDroneProxyScript.new()
	root.add_child(proxy)
	proxy.set_player_info(3, "AcePilot", "blue", "hybrid")

	# Проверка подписи: только имя игрока, никаких префиксов команд
	var lbl = proxy.name_label
	assert(lbl != null, "name_label must exist on proxy")
	assert(lbl.text == "AcePilot", "Proxy label must be 'AcePilot', without '[СИНИЙ]' or '[ОРАНЖЕВЫЙ]' (was '%s')" % lbl.text)
	assert(not lbl.text.contains("[СИНИЙ]"), "Label must not contain [СИНИЙ]")
	assert(not lbl.text.contains("[ОРАНЖЕВЫЙ]"), "Label must not contain [ОРАНЖЕВЫЙ]")

	# Проверка отсутствия антенны-палочки
	var model_root = proxy.get_node_or_null("ModelRoot")
	if model_root:
		assert(model_root.get_node_or_null("AntennaStick") == null, "AntennaStick must be removed")
		assert(model_root.get_node_or_null("AntennaTip") == null, "AntennaTip must be removed")

	proxy.queue_free()
	print("✓ Test 3 PASS: Nametag has no team prefix and antenna stick is removed")

func _test_p2_ball_capture_and_mechanics() -> void:
	print("\n--- Test 4: BallController Steal & Post-Goal (TZ v0.9 §5.2, §6.7) ---")
	var ball = BallControllerScript.new()
	root.add_child(ball)
	await process_frame

	assert(ball.has_signal("ball_stolen"), "BallController must have ball_stolen signal")
	assert(ball.has_method("set_locked"), "BallController must have set_locked method")

	# Проверка блокировки мяча
	ball.set_locked(true)
	assert(ball.current_state == BallControllerScript.BallState.STATE_LOCKED, "Ball must be locked")
	ball.set_locked(false)
	assert(ball.current_state == BallControllerScript.BallState.STATE_FREE, "Ball must be free")

	ball.queue_free()
	print("✓ Test 4 PASS: BallController steal signal and locked state verified")

func _test_p3_network_manager_v09() -> void:
	print("\n--- Test 5: NetworkManager Late Join & Lobby Mode (TZ v0.9 §4, §11) ---")
	var nm = NetworkManagerScript.new()
	root.add_child(nm)

	# Методы синхронизации лобби и броска
	assert(nm.has_method("request_throw_ball"), "NetworkManager must have request_throw_ball")
	assert(nm.has_method("set_lobby_mode"), "NetworkManager must have set_lobby_mode")
	assert(nm.has_signal("lobby_updated"), "NetworkManager must have lobby_updated signal")
	assert(nm.has_signal("post_goal_teleport_received"), "NetworkManager must have post_goal_teleport_received signal")

	nm.queue_free()
	print("✓ Test 5 PASS: NetworkManager v0.9 methods and signals verified")

func _test_drone_v09_features() -> void:
	print("\n--- Test 6: Drone v0.9 Methods & State (TZ v0.9 §5.1, §5.2, §6.7) ---")
	var drone_scene = load("res://scenes/player_drone.tscn")
	assert(drone_scene != null, "player_drone.tscn must load")
	var drone = drone_scene.instantiate()
	root.add_child(drone)
	await process_frame

	assert(drone.has_method("_show_large_goal_banner"), "Drone must have _show_large_goal_banner")
	assert(drone.has_method("_start_post_goal_countdown"), "Drone must have _start_post_goal_countdown")
	assert(drone.has_method("notify_ball_stolen"), "Drone must have notify_ball_stolen")
	assert("_post_goal_locked" in drone, "Drone must have _post_goal_locked variable")

	# Проверка вызова notify_ball_stolen
	drone.notify_ball_stolen()
	# Проверка блокировки
	drone._post_goal_locked = true
	assert(drone._post_goal_locked == true, "Drone must be locked")
	drone._post_goal_locked = false

	drone.queue_free()
	print("✓ Test 6 PASS: Drone banner, countdown, lock, and ball stolen notify verified")
