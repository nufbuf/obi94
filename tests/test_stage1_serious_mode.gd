extends SceneTree

# ==============================================================================
# test_stage1_serious_mode.gd: Проверка Этапа 1 — Обычная / Серьёзная игра,
# запрет ботов, раздельная статистика, правила лива и техпобеды.
# ==============================================================================

const NetworkManagerScript := preload("res://scripts/autoload/network_manager.gd")
const StatsServiceScript := preload("res://scripts/autoload/stats_service.gd")
const StoreScript := preload("res://scripts/stats/player_stats_store.gd")
const CalcScript := preload("res://scripts/stats/player_stats_calculator.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")

var _nm_to_free: Node = null

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	if _nm_to_free != null and is_instance_valid(_nm_to_free):
		_nm_to_free.free()
		_nm_to_free = null
	quit(1)

func _cleanup(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _make_player(pid: int, p_name: String, team: String, is_bot: bool = false) -> Resource:
	var p: Resource = PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_bot = is_bot
	p.is_ready = true
	return p

func _init() -> void:
	print("\n" + "=".repeat(54))
	print("   TESTING STAGE 1: SERIOUS / CASUAL MODE & STATS")
	print("=".repeat(54))

	# 1. Хелперы mode_key и обратная совместимость диспетчера
	if not NetworkManagerScript.is_serious_mode_key("duel_1v1:serious"):
		_fail("Expected duel_1v1:serious to be recognized as serious")
		return
	if NetworkManagerScript.is_serious_mode_key("duel_1v1"):
		_fail("Expected duel_1v1 to be casual")
		return
	if NetworkManagerScript.base_mode_key("football_4v4:serious") != "football_4v4":
		_fail("base_mode_key failed")
		return
	if NetworkManagerScript.make_mode_key("football_2v2", true) != "football_2v2:serious":
		_fail("make_mode_key(true) failed")
		return
	if NetworkManagerScript.make_mode_key("football_2v2:serious", false) != "football_2v2":
		_fail("make_mode_key(false) failed")
		return
	if not NetworkManagerScript.is_room_serious({"mode_key": "football_1v1:serious"}):
		_fail("is_room_serious should accept legacy :serious suffix")
		return
	if not NetworkManagerScript.is_room_serious({"mode_key": "football_1v1", "is_serious": true}):
		_fail("is_room_serious should accept explicit is_serious field")
		return
	if NetworkManagerScript.is_room_serious({"mode_key": "football_1v1", "is_serious": false}):
		_fail("is_room_serious returned true for casual room")
		return
	print("✅ Test 1 PASS: mode_key & is_room_serious helpers")

	# 2. NetworkManager: запрет ботов, блокировка после старта и техпобеда
	var nm := NetworkManagerScript.new()
	_nm_to_free = nm
	nm.is_host = true
	nm.is_network_active = true
	nm.is_game_started = false
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_2V2
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY

	nm.players[1] = _make_player(1, "Host", "blue", false)
	nm.set_lobby_bots(true)
	if not nm.bots_enabled or nm.players.size() <= 1:
		_fail("Expected bots to fill casual lobby")
		return
	nm.set_lobby_serious_match(true)
	if not nm.is_serious_match or nm.bots_enabled or nm.players.size() != 1:
		_fail("Serious mode must disable and clear bots")
		return
	nm.set_lobby_bots(true)
	if nm.bots_enabled or nm.players.size() != 1:
		_fail("set_lobby_bots(true) must stay blocked in serious mode")
		return

	# Запрет смены типа после старта
	nm.is_game_started = true
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.PLAYING
	nm.set_lobby_serious_match(false)
	if not nm.is_serious_match:
		_fail("set_lobby_serious_match must be ignored after game start")
		return

	# Техпобеда в футболе 2v2: 1 враг ушёл -> продолжаем; 2-й враг ушёл -> техпобеда
	nm.players.clear()
	nm.players[1] = _make_player(1, "Blue1", "blue")
	nm.players[2] = _make_player(2, "Blue2", "blue")
	nm.players[3] = _make_player(3, "Orange1", "orange")
	if nm.evaluate_serious_tech_victory_winner("orange") != "":
		_fail("2v2 football must continue while 1 enemy remains")
		return
	nm.players.erase(3)
	if nm.evaluate_serious_tech_victory_winner("orange") != "blue":
		_fail("2v2 football must award tech victory to blue when last orange leaves")
		return

	# Техпобеда в дуэли 1v1
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	nm.players.clear()
	nm.players[1] = _make_player(1, "Host", "orange")
	if nm.evaluate_serious_tech_victory_winner("blue") != "orange":
		_fail("Duel must award tech victory to remaining player")
		return

	# В обычной игре техпобеды быть не должно
	nm.is_serious_match = false
	if nm.evaluate_serious_tech_victory_winner("blue") != "":
		_fail("Casual match must never trigger tech victory")
		return
	print("✅ Test 2 PASS: Bot lock, post-start lock & tech victory evaluation")

	# 3. Раздельная статистика и обратная совместимость старых записей "mp"
	var store := StoreScript.new()
	var now_ts: int = 1763500000
	store.record_match({
		"ts": now_ts - 300, "input": "pad", "net": "mp", "play_mode": "football", "map_id": "test_arena",
		"win": "win", "finished": true, "dur": 120.0
	})
	store.record_match({
		"ts": now_ts - 200, "input": "pad", "net": "mp_casual", "play_mode": "football", "map_id": "test_arena",
		"win": "loss", "finished": true, "dur": 120.0
	})
	store.record_match({
		"ts": now_ts - 100, "input": "pad", "net": "mp_serious", "play_mode": "football", "map_id": "test_arena",
		"win": "win", "finished": true, "dur": 120.0
	})
	store.record_match({
		"ts": now_ts - 50, "input": "pad", "net": "solo", "play_mode": "football", "map_id": "test_arena",
		"win": "win", "finished": true, "dur": 120.0
	})

	var p_ser := CalcScript.compute_profile(store.data, {"input": "pad", "net": "mp_serious", "play_mode": "football", "days": -1, "now_unix": now_ts})
	var p_cas := CalcScript.compute_profile(store.data, {"input": "pad", "net": "mp_casual", "play_mode": "football", "days": -1, "now_unix": now_ts})
	var p_solo := CalcScript.compute_profile(store.data, {"input": "pad", "net": "solo", "play_mode": "football", "days": -1, "now_unix": now_ts})
	var p_all := CalcScript.compute_profile(store.data, {"input": "pad", "net": "all", "play_mode": "football", "days": -1, "now_unix": now_ts})
	var p_mp := CalcScript.compute_profile(store.data, {"input": "pad", "net": "mp", "play_mode": "football", "days": -1, "now_unix": now_ts})

	if int(p_ser["summary"]["matches_started"]) != 1 or int(p_ser["summary"]["wins"]) != 1:
		_fail("Serious filter mismatch: " + str(p_ser["summary"]))
		return
	if int(p_cas["summary"]["matches_started"]) != 2 or int(p_cas["summary"]["wins"]) != 1 or int(p_cas["summary"]["losses"]) != 1:
		_fail("Casual filter (with legacy mp) mismatch: " + str(p_cas["summary"]))
		return
	if int(p_solo["summary"]["matches_started"]) != 1:
		_fail("Solo filter mismatch: " + str(p_solo["summary"]))
		return
	if int(p_all["summary"]["matches_started"]) != 4:
		_fail("All filter mismatch: " + str(p_all["summary"]))
		return
	if int(p_mp["summary"]["matches_started"]) != 3:
		_fail("Combined mp filter mismatch: " + str(p_mp["summary"]))
		return
	print("✅ Test 3 PASS: Separate mp_serious / mp_casual / solo / all stats & legacy mp compatibility")

	# 4. StatsService: правила выхода и техпобеды в Обычной и Серьёзной игре
	var test_path := "user://test_stage1_serious.obistat"
	_cleanup(test_path)
	_cleanup(test_path + ".bak")

	var svc := StatsServiceScript.new()
	svc.stats_file_path = test_path
	get_root().add_child(svc)
	svc._net = nm
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.PLAYING

	# 4a. Обычная игра: выход, закрытие окна и разрыв НЕ меняют статистику
	nm.is_network_active = true
	nm.is_serious_match = false
	nm.players.clear()
	nm.players[1] = _make_player(1, "Tester", "blue")
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	if svc._match_net_mode != "mp_casual":
		_fail("Expected _match_net_mode == mp_casual, got: " + svc._match_net_mode)
		return
	svc.handle_local_match_leave("quit")
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc.handle_server_disconnected(false)

	var cas_after_leaves := svc.get_profile({"input": "pad", "net": "mp_casual", "play_mode": "football", "days": -1})
	if int(cas_after_leaves["summary"]["matches_started"]) != 0:
		_fail("Casual leave must not record matches/losses, got: " + str(cas_after_leaves["summary"]))
		return

	# 4b. Обычная игра: доигранный матч записывается в mp_casual
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc._on_network_game_ended({"winner": "blue", "blue": 3, "orange": 1})
	var cas_after_finish := svc.get_profile({"input": "pad", "net": "mp_casual", "play_mode": "football", "days": -1})
	if int(cas_after_finish["summary"]["matches_started"]) != 1 or int(cas_after_finish["summary"]["wins"]) != 1:
		_fail("Finished casual match was not recorded in mp_casual")
		return

	# 4c. Серьёзная игра: выход из паузы -> Лив (loss)
	nm.is_serious_match = true
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	if svc._match_net_mode != "mp_serious":
		_fail("Expected _match_net_mode == mp_serious, got: " + svc._match_net_mode)
		return
	svc.handle_local_match_leave("quit")

	# 4d. Серьёзная игра: закрытие окна -> Лив (loss)
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)

	# 4e. Серьёзная игра: выход хоста -> клиент НЕ штрафуется
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc.handle_server_disconnected(true)

	# 4f. Серьёзная игра: разрыв со стороны клиента -> Лив (loss)
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc.handle_server_disconnected(false)

	# 4g. Серьёзная игра: техпобеда -> победа
	svc.begin_match({"input": "pad", "play_mode": "football", "map_id": "test_arena"})
	svc._on_network_game_ended({"winner": "blue", "blue": 2, "orange": 0, "tech_win": true})

	var ser_res := svc.get_profile({"input": "pad", "net": "mp_serious", "play_mode": "football", "days": -1})
	if int(ser_res["summary"]["matches_started"]) != 4 or int(ser_res["summary"]["losses"]) != 3 or int(ser_res["summary"]["wins"]) != 1:
		_fail("Serious stats mismatch (expected 4 matches: 3 leaves + 1 tech win), got: " + str(ser_res["summary"]))
		return
	var recent_ser: Array = ser_res["recent_matches"]
	if recent_ser.is_empty() or str(recent_ser[0].get("score_text", "")) != "Техпобеда (2:0)":
		_fail("Expected latest serious match score_text='Техпобеда (2:0)', got: " + str(recent_ser))
		return
	print("✅ Test 4 PASS: StatsService leave rules, host-leave protection & tech victory")

	_cleanup(test_path)
	_cleanup(test_path + ".bak")
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_4V4
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	nm.free()
	_nm_to_free = null
	print("🎉 ALL STAGE 1 SERIOUS MODE TESTS PASSED!")
	quit(0)
