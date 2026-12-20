extends SceneTree

# ==============================================================================
# test_multiplayer_5v5.gd: Тестирование 4v4 лобби, автобаланса и проверки переполнения (ТЗ §14.5)
# ==============================================================================

const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const PlayerInfoScript = preload("res://scripts/resources/player_info.gd")
const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING MULTIPLAYER 4v4 LOBBY & TEAM LIMITS")
	print("=".repeat(50))

	GameRules.current_mode = GameRules.GameMode.MODE_4V4

	var nm = NetworkManagerScript.new()
	root.add_child(nm)

	nm.is_host = true
	nm.my_peer_id = 1
	nm.players.clear()

	# 1. Регистрация хоста (Синяя команда)
	var host_info = PlayerInfoScript.new()
	host_info.peer_id = 1
	host_info.player_name = "HostPlayer"
	host_info.team = "blue"
	host_info.is_host = true
	nm.players[1] = host_info

	assert(nm.players.size() == 1, "Should have 1 player")
	assert(nm.get_team_counts()["blue"] == 1, "Blue team should have 1 player")
	print("✓ 1. Host registered in blue team")

	# 2. Добавление ещё 3 игроков в синюю команду (итого 4 — лимит)
	for i in range(2, 5):
		var reg_data = {
			"peer_id": i,
			"player_name": "Blue_%d" % i,
			"team": "blue",
			"version": GameRules.GAME_VERSION,
			"class_id": "scout"
		}
		nm.rpc_register_player(reg_data)

	assert(nm.players.size() == 4, "Total players must be 4")
	assert(nm.get_team_counts()["blue"] == 4, "Blue team must be full (4 players)")
	print("✓ 2. Blue team reached max capacity (4/4)")

	# 3. Регистрация 5-го игрока, желающего в Синюю команду -> автобаланс в Оранжевую
	var p5_data = {
		"peer_id": 5,
		"player_name": "Player_5",
		"team": "blue",
		"version": GameRules.GAME_VERSION,
		"class_id": "tank"
	}
	nm.rpc_register_player(p5_data)
	assert(nm.players[5].team == "orange", "Player 5 must be auto-balanced to orange")
	assert(nm.get_team_counts()["blue"] == 4, "Blue team stays at 4")
	assert(nm.get_team_counts()["orange"] == 1, "Orange team now has 1")
	print("✓ 3. Overflow player auto-balanced to orange team")

	# 4. Заполнение оранжевой команды до 4 игроков (итого 8 игроков в лобби)
	for i in range(6, 9):
		var reg_data = {
			"peer_id": i,
			"player_name": "Orange_%d" % i,
			"team": "orange",
			"version": GameRules.GAME_VERSION,
			"class_id": "sniper"
		}
		nm.rpc_register_player(reg_data)

	assert(nm.players.size() == 8, "Total players must be 8")
	var counts = nm.get_team_counts()
	assert(counts["blue"] == 4 and counts["orange"] == 4, "Both teams must be 4v4 full")
	print("✓ 4. Both teams full 4v4 (8 players total)")

	# 5. Попытка игрока переключиться в заполненную команду
	nm._process_team_change(5, "blue")
	assert(nm.players[5].team == "orange", "Switching to full blue team must be rejected")
	print("✓ 5. Team change to full team is rejected")

	# 6. Попытка 9-го игрока войти в лобби (переполнение слотов)
	var rejected = [false]
	var reject_reason = [""]
	nm.connection_rejected.connect(func(reason):
		rejected[0] = true
		reject_reason[0] = reason
	)

	var p9_data = {
		"peer_id": 9,
		"player_name": "Player_9",
		"team": "orange",
		"version": GameRules.GAME_VERSION
	}
	nm.rpc_register_player(p9_data)
	assert(nm.players.size() == 8, "Lobby must reject 9th player, keeping 8 players")
	assert(rejected[0], "connection_rejected signal must be emitted")
	print("✓ 6. 9th player rejected due to lobby overflow: %s" % reject_reason[0])

	nm.queue_free()

	print("\n" + "=".repeat(50))
	print("🎉 ALL MULTIPLAYER 4v4 TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
