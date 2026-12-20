extends SceneTree

# ==============================================================================
# test_match_flow_phases.gd: ТЗ v12 §3 (Задача 3 — Жизненный цикл сетевого матча)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const PlayerInfo = preload("res://scripts/resources/player_info.gd")
const MatchManagerScript = preload("res://game/match_manager.gd")

func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   TEST: NETWORK MATCH LIFECYCLE PHASES (TZ v12 §3)")
	print("=".repeat(60))

	# Создаем инстанс NetworkManager
	var nm = NetworkManagerScript.new()
	nm.name = "NetworkManager"
	root.add_child(nm)

	await process_frame

	# --------------------------------------------------------------------------
	# Test 1: can_start_game() валидация лобби (ТЗ v12 §3.3-Д)
	# --------------------------------------------------------------------------
	print("\n--- Test 1: can_start_game() team and ready validation ---")
	nm.is_host = true
	nm.players.clear()

	# Пустое лобби -> false
	assert(nm.can_start_game() == false, "Empty lobby cannot start game")

	var p1 = PlayerInfo.new()
	p1.peer_id = 1
	p1.player_name = "Host"
	p1.team = "blue"
	p1.is_ready = false
	nm.players[1] = p1

	# Игрок не готов -> false
	assert(nm.can_start_game() == false, "Unready player blocks start")

	p1.is_ready = true
	# Игрок без команды/неверная команда -> false
	p1.team = "spectator"
	assert(nm.can_start_game() == false, "Invalid team blocks start")

	p1.team = "blue"
	assert(nm.can_start_game() == true, "Ready blue player allows start")
	print("✓ Test 1 PASS: can_start_game correctly validates ready state and teams")

	# --------------------------------------------------------------------------
	# Test 2: rpc_start_game -> фаза WARMUP/READY_CHECK, часы заморожены
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Start game enters WARMUP, clock paused, confirmations reset ---")
	var p2 = PlayerInfo.new()
	p2.peer_id = 2
	p2.player_name = "Guest"
	p2.team = "orange"
	p2.is_ready = true
	nm.players[2] = p2

	var assignments = {1: 0, 2: 0}
	nm.rpc_start_game(assignments, "res://scenes/test_arena.tscn")

	assert(nm.is_game_started == true, "Game must be started")
	assert(GameRules.current_phase == GameRules.MatchPhase.READY_CHECK, "Phase must be READY_CHECK (WARMUP)")
	assert(nm._map_ready.is_empty(), "_map_ready must be reset on start")
	assert(nm._flight_ok.is_empty(), "_flight_ok must be reset on start")
	print("✓ Test 2 PASS: WARMUP phase entered, map & flight confirmation maps reset")

	# --------------------------------------------------------------------------
	# Test 3: WARMUP подтверждения клиентов (notify_map_ready & notify_flight_confirmed)
	# --------------------------------------------------------------------------
	print("\n--- Test 3: WARMUP progress and client flight confirmations ---")
	nm.notify_map_ready() # Peer 1 (host)
	assert(nm._map_ready.get(1, false) == true, "Host map ready recorded")

	nm._on_client_map_ready(2) # Guest
	assert(nm._map_ready.get(2, false) == true, "Guest map ready recorded")

	# Только 1 игрок подтвердил управление
	nm.notify_flight_confirmed() # Peer 1 (host)
	assert(nm._flight_ok.get(1, false) == true, "Host flight confirmed")
	assert(nm._flight_ok.get(2, false) == false, "Guest not confirmed yet")
	# Фаза все еще должна быть WARMUP/READY_CHECK
	assert(GameRules.current_phase == GameRules.MatchPhase.READY_CHECK, "Phase must remain WARMUP until all confirmed")

	# Второй игрок подтвердил управление
	nm._on_client_flight_confirmed(2)
	assert(nm._flight_ok.get(2, false) == true, "Guest flight confirmed")

	# Теперь должен произойти автопереход в PRE_MATCH_COUNTDOWN (15с)
	assert(GameRules.current_phase == GameRules.MatchPhase.PRE_MATCH_COUNTDOWN, "Must transition to PRE_MATCH_COUNTDOWN")
	assert(nm.match_manager != null, "MatchManager instance must exist on host")
	assert(nm.match_manager.phase == GameRules.MatchPhase.PRE_MATCH_COUNTDOWN, "MatchManager phase must be PRE_MATCH_COUNTDOWN")
	print("✓ Test 3 PASS: WARMUP waits for all flight confirmations, then transitions to 15s countdown")

	# --------------------------------------------------------------------------
	# Test 4: Окончание PRE_MATCH_COUNTDOWN (15с) -> PLAYING
	# --------------------------------------------------------------------------
	print("\n--- Test 4: 15s Countdown expiration -> PLAYING ---")
	nm.match_manager.tick(GameRules.PRE_MATCH_COUNTDOWN_SEC + 0.1)
	assert(GameRules.current_phase == GameRules.MatchPhase.PLAYING, "Phase must transition to PLAYING")
	assert(nm.match_manager.phase == GameRules.MatchPhase.PLAYING, "MatchManager must be PLAYING")
	print("✓ Test 4 PASS: Match active in PLAYING phase")

	# --------------------------------------------------------------------------
	# Test 5: Завершение матча (ENDED) и отключение хоста без потери статистики
	# --------------------------------------------------------------------------
	print("\n--- Test 5: Match ENDED stats preservation and host disconnect handling ---")
	var stats = {
		"winner": "blue",
		"blue": 3,
		"orange": 1,
		"players": {
			1: {"player_name": "Host", "goals": 2, "steals": 1},
			2: {"player_name": "Guest", "goals": 1, "steals": 0}
		}
	}
	nm.rpc_match_ended(stats)

	assert(GameRules.current_phase == GameRules.MatchPhase.ENDED, "Phase must be ENDED")
	assert(nm.last_match_stats.is_empty() == false, "last_match_stats must not be empty")
	assert(nm.last_match_stats.get("winner") == "blue", "Winner must be blue")

	# Симулируем дисконнект хоста для гостя
	nm.is_host = false
	nm.host_gone = false
	nm._on_server_disconnected()

	assert(nm.host_gone == true, "host_gone must be set to true")
	assert(nm.last_match_stats.is_empty() == false, "Stats must be preserved after host disconnect in ENDED")
	print("✓ Test 5 PASS: Host disconnect after match end sets host_gone without destroying stats")

	nm.queue_free()

	print("\n" + "=".repeat(60))
	print("🎉 ALL NETWORK MATCH LIFECYCLE TESTS PASSED!")
	print("=".repeat(60))
	quit(0)
