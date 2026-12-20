extends SceneTree

# ==============================================================================
# test_p5b_free_flight_rules.gd: Автотест Этапа 1 плана П5б
# Предикаты GameRules, секция констант Заморозки, MatchManager и NetworkManager
# (Свободный полёт, God Mode, late-join и изоляция Серьёзного режима).
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const MatchManagerScript := preload("res://game/match_manager.gd")
const NetworkManagerScript := preload("res://scripts/autoload/network_manager.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")

class TestNetworkManager extends NetworkManagerScript:
	func _ready() -> void:
		pass

var _cleanup_nodes: Array[Node] = []

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	quit(1)

func _make_player(pid: int, p_name: String, team: String = "blue", ready: bool = true) -> Resource:
	var p: Resource = PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_ready = ready
	p.is_host = (pid == 1)
	return p

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(56))
	print("   TESTING P5B STAGE 1: FREE FLIGHT & MODE PREDICATES")
	print("=".repeat(56))

	# 1. Предикаты GameRules для всех 4 режимов PlayMode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	if not GameRulesScript.is_football() or GameRulesScript.is_duel() or GameRulesScript.is_free_flight() or GameRulesScript.is_freeze_tag() or not GameRulesScript.has_ball_and_goals():
		_fail("PlayMode.FOOTBALL predicates mismatch")
		return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	if GameRulesScript.is_football() or not GameRulesScript.is_duel() or GameRulesScript.is_free_flight() or GameRulesScript.is_freeze_tag() or GameRulesScript.has_ball_and_goals():
		_fail("PlayMode.DUEL predicates mismatch")
		return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	if GameRulesScript.is_football() or GameRulesScript.is_duel() or not GameRulesScript.is_free_flight() or GameRulesScript.is_freeze_tag() or GameRulesScript.has_ball_and_goals():
		_fail("PlayMode.FREE_FLIGHT predicates mismatch")
		return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	if GameRulesScript.is_football() or GameRulesScript.is_duel() or GameRulesScript.is_free_flight() or not GameRulesScript.is_freeze_tag() or GameRulesScript.has_ball_and_goals():
		_fail("PlayMode.FREEZE_TAG predicates mismatch")
		return
	print("✓ 1. GameRules predicates work for all 4 PlayMode values")

	# 2. Секция констант П5б
	if absf(GameRulesScript.FREE_FLIGHT_RESPAWN_SEC - 2.0) > 0.001:
		_fail("FREE_FLIGHT_RESPAWN_SEC must be 2.0")
		return
	if GameRulesScript.FREEZE_ROUNDS_DEFAULT != 6 or absf(GameRulesScript.FREEZE_ROUND_TIME_DEFAULT - 120.0) > 0.001:
		_fail("FREEZE_ROUNDS_DEFAULT / FREEZE_ROUND_TIME_DEFAULT mismatch")
		return
	if absf(GameRulesScript.FREEZE_UNFREEZE_RADIUS - 2.8) > 0.001 or absf(GameRulesScript.FREEZE_ICE_SPHERE_RADIUS - 1.15) > 0.001:
		_fail("FREEZE_UNFREEZE_RADIUS / FREEZE_ICE_SPHERE_RADIUS mismatch")
		return
	if absf(GameRulesScript.FREEZE_RUNNER_HEADSTART_SEC - 3.0) > 0.001 or absf(GameRulesScript.FREEZE_POST_UNFREEZE_IMMUNITY_SEC - 1.0) > 0.001:
		_fail("FREEZE_RUNNER_HEADSTART_SEC / FREEZE_POST_UNFREEZE_IMMUNITY_SEC mismatch")
		return
	print("✓ 2. GameRules section 10 constants verified")

	# 3. NetworkManager: mode_key, God Mode, can_start_game и late-join
	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = TestNetworkManager.new()
		nm.name = "NetworkManager"
		root.add_child(nm)
		_cleanup_nodes.append(nm)

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	nm.is_host = true
	nm.is_network_active = true
	nm.is_game_started = false
	nm.is_serious_match = false
	nm.current_map_path = GameRulesScript.MAP_PATH
	nm.players.clear()
	nm.players[1] = _make_player(1, "HostPilot", "", true)

	var m_info: Dictionary = nm._get_current_mode_key_and_title()
	if str(m_info.get("key", "")) != "free_flight" or int(m_info.get("max_p", 0)) != 8:
		_fail("Expected free_flight mode key with max_p=8, got %s" % str(m_info))
		return

	if not nm.can_start_game():
		_fail("FREE_FLIGHT must allow starting with 1 ready player regardless of team/map")
		return

	var god_signals: Array[bool] = []
	nm.free_flight_god_mode_changed.connect(func(v: bool): god_signals.append(v))
	nm.set_lobby_free_flight_god_mode(false)
	if nm.free_flight_god_mode or god_signals.size() != 1 or god_signals[0] != false:
		_fail("set_lobby_free_flight_god_mode(false) failed")
		return
	nm.set_lobby_free_flight_god_mode(true)
	if not nm.free_flight_god_mode or god_signals.size() != 2 or god_signals[1] != true:
		_fail("set_lobby_free_flight_god_mode(true) failed")
		return

	# Late-join разрешён в FREE_FLIGHT при is_serious_match == false
	nm.is_game_started = true
	nm.rpc_register_player({"peer_id": 2, "player_name": "Friend2", "version": GameRulesScript.GAME_VERSION, "team": "blue"})
	if not nm.players.has(2):
		_fail("Late-join in FREE_FLIGHT must register peer 2")
		return

	# Late-join запрещён в FOOTBALL
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	nm.rpc_register_player({"peer_id": 3, "player_name": "LateFootball", "version": GameRulesScript.GAME_VERSION, "team": "orange"})
	if nm.players.has(3):
		_fail("Late-join in FOOTBALL must stay rejected")
		return

	# Late-join запрещён при is_serious_match == true даже если play_mode выставлен принудительно
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	nm.is_serious_match = true
	nm.rpc_register_player({"peer_id": 4, "player_name": "LateSerious", "version": GameRulesScript.GAME_VERSION, "team": "blue"})
	if nm.players.has(4):
		_fail("Late-join when is_serious_match=true must stay rejected")
		return
	nm.is_serious_match = false
	print("✓ 3. NetworkManager Free Flight mode, God Mode, and late-join rules verified")

	# 4. MatchManager в FREE_FLIGHT
	var mm := MatchManagerScript.new()
	root.add_child(mm)
	_cleanup_nodes.append(mm)
	mm.reset()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	mm.start_ready_check()
	if mm.phase != GameRulesScript.MatchPhase.PLAYING:
		_fail("FREE_FLIGHT start_ready_check() must enter PLAYING directly")
		return
	if absf(mm._get_effective_match_duration()) > 0.001:
		_fail("FREE_FLIGHT match duration must be 0.0 (infinite)")
		return
	mm.on_goal_scored("blue", 1)
	if mm.blue_score != 0 or mm.orange_score != 0:
		_fail("on_goal_scored must do nothing in FREE_FLIGHT")
		return
	mm.register_player(1)
	nm.free_flight_god_mode = true
	if mm.on_damage_request(1):
		_fail("on_damage_request must block damage when free_flight_god_mode is true")
		return
	nm.free_flight_god_mode = false
	if not mm.on_damage_request(1):
		_fail("on_damage_request must allow damage when free_flight_god_mode is false")
		return
	mm.on_player_died(1)
	if absf(float(mm._respawn_timers.get(1, 0.0)) - GameRulesScript.FREE_FLIGHT_RESPAWN_SEC) > 0.001:
		_fail("FREE_FLIGHT respawn timer must equal FREE_FLIGHT_RESPAWN_SEC (2.0s)")
		return
	print("✓ 4. MatchManager Free Flight flow, God Mode, and 2s respawn verified")

	# Восстановление глобального состояния
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("\n🎉 ALL P5B STAGE 1 FREE FLIGHT TESTS PASSED!")
	quit(0)
