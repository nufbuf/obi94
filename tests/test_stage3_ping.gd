extends SceneTree

# ==============================================================================
# test_stage3_ping.gd: Проверка Этапа 3 — замер RTT пинга (EMA), сигналы
# NetworkManager, точечное обновление в LobbyScreen (Футбол/Дуэль) и колонка
# «ПИНГ» в NetScoreboard (Tab).
# ==============================================================================

const NetworkManagerScript := preload("res://scripts/autoload/network_manager.gd")
const LobbyScreenScript := preload("res://scripts/ui/lobby_screen.gd")
const NetScoreboardScript := preload("res://scripts/ui/net_scoreboard.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")

class TestNetworkManager extends NetworkManagerScript:
	func _ready() -> void:
		pass

var _cleanup_nodes: Array[Node] = []

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_cleanup_nodes.clear()
	quit(1)

func _make_player(pid: int, p_name: String, team: String, is_host_p: bool = false, is_bot_p: bool = false) -> Resource:
	var p: Resource = PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_host = is_host_p
	p.is_bot = is_bot_p
	p.is_ready = true
	return p

func _find_label_with_text(node: Node, target_text: String) -> Label:
	if node is Label and (node as Label).text == target_text:
		return node as Label
	for c in node.get_children():
		var found := _find_label_with_text(c, target_text)
		if found != null:
			return found
	return null

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(54))
	print("   TESTING STAGE 3: RTT PING, LOBBY & TAB SCOREBOARD")
	print("=".repeat(54))

	# 1. Тест логики пинга и EMA в NetworkManager
	if NetworkManagerScript.format_ping_text(0, false, true) != "0 мс / Хост":
		_fail("Host ping text mismatch")
		return
	if NetworkManagerScript.format_ping_text(-1, true, false) != "БОТ":
		_fail("Bot ping text mismatch")
		return
	if NetworkManagerScript.format_ping_text(-1, false, false) != "… мс":
		_fail("Pending ping text mismatch")
		return
	if NetworkManagerScript.format_ping_text(47, false, false) != "47 мс":
		_fail("Client ping text mismatch")
		return

	var col_green: Color = NetworkManagerScript.get_ping_color(59, false, false)
	var col_yellow_low: Color = NetworkManagerScript.get_ping_color(60, false, false)
	var col_yellow_high: Color = NetworkManagerScript.get_ping_color(120, false, false)
	var col_red: Color = NetworkManagerScript.get_ping_color(121, false, false)
	if not (col_green.g > 0.8 and col_green.r < 0.5):
		_fail("Expected green color for < 60 ms")
		return
	if not (col_yellow_low.r > 0.9 and col_yellow_low.g > 0.7 and col_yellow_low.b < 0.4):
		_fail("Expected yellow color for 60 ms")
		return
	if col_yellow_low != col_yellow_high:
		_fail("Expected 60 and 120 ms to share yellow threshold color")
		return
	if not (col_red.r > 0.9 and col_red.g < 0.5):
		_fail("Expected red color for > 120 ms")
		return

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = TestNetworkManager.new()
		nm.name = "NetworkManager"
		root.add_child(nm)
		_cleanup_nodes.append(nm)
	nm.is_network_active = true
	nm.is_host = true
	nm.my_peer_id = 1
	nm.peer_pings[1] = 0

	if nm.get_peer_ping(1) != 0:
		_fail("Host ping must be 0 when network is active")
		return
	if nm.get_peer_ping(42) != -1:
		_fail("Unknown peer ping must be -1")
		return

	var first_ema: int = nm._record_peer_ping_sample(2, 40)
	if first_ema != 40:
		_fail("First ping sample must not be damped, got %d" % first_ema)
		return
	var second_ema: int = nm._record_peer_ping_sample(2, 100)
	if second_ema != 61:
		_fail("Expected EMA(40 -> 100, alpha=0.35) == 61, got %d" % second_ema)
		return
	if nm._record_peer_ping_sample(3, -50) != 0:
		_fail("Negative RTT must clamp to 0")
		return
	if nm._record_peer_ping_sample(4, 25000) != 9999:
		_fail("Huge RTT must clamp to 9999")
		return

	var sig_count: Array[int] = [0]
	nm.pings_updated.connect(func(_d: Dictionary) -> void:
		sig_count[0] += 1
	)
	nm.is_host = false
	nm.rpc_sync_pings({2: 88, 3: 145})
	if sig_count[0] != 1 or nm.get_peer_ping(1) != 0 or nm.get_peer_ping(2) != 88 or nm.get_peer_ping(3) != 145:
		_fail("rpc_sync_pings failed to update peer_pings and emit pings_updated")
		return

	print("✅ Test 1 PASS: NetworkManager RTT EMA, clamping, colors & rpc_sync_pings")

	# 2. Тест LobbyScreen: Футбол + Дуэль + точечное обновление без перестройки нод
	nm.is_host = true
	nm.is_network_active = true
	nm.peer_pings = {1: 0, 2: 35}
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", true, false),
		2: _make_player(2, "GuestPilot", "orange", false, false),
		9001: _make_player(9001, "Бот 1", "blue", false, true)
	}
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_2V2

	var lobby := LobbyScreenScript.new()
	root.add_child(lobby)
	_cleanup_nodes.append(lobby)
	lobby.visible = true
	lobby.update_lobby_view()

	var lbl_host: Label = lobby._ping_labels.get(1, null) as Label
	var lbl_guest: Label = lobby._ping_labels.get(2, null) as Label
	var lbl_bot: Label = lobby._ping_labels.get(9001, null) as Label
	if lbl_host == null or lbl_guest == null or lbl_bot == null:
		_fail("LobbyScreen missing ping labels in Football mode")
		return
	if lbl_host.text != "0 мс / Хост" or lbl_guest.text != "35 мс" or lbl_bot.text != "БОТ":
		_fail("Unexpected lobby ping texts in Football: host=%s guest=%s bot=%s" % [lbl_host.text, lbl_guest.text, lbl_bot.text])
		return

	var guest_id_before: int = lbl_guest.get_instance_id()
	nm.peer_pings[2] = 138
	nm.pings_updated.emit(nm.peer_pings)
	if lobby._ping_labels.get(2, null) != lbl_guest or lbl_guest.get_instance_id() != guest_id_before:
		_fail("LobbyScreen rebuilt slot nodes instead of in-place ping label update")
		return
	if lbl_guest.text != "138 мс" or lbl_guest.get_theme_color("font_color") != col_red:
		_fail("LobbyScreen ping label did not update text/color in place (got %s)" % lbl_guest.text)
		return

	# Переключаем в Дуэль
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_1V1
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", true, false),
		2: _make_player(2, "GuestPilot", "orange", false, false)
	}
	lobby.update_lobby_view()
	var duel_guest: Label = lobby._ping_labels.get(2, null) as Label
	if duel_guest == null or duel_guest.text != "138 мс":
		_fail("LobbyScreen missing or wrong ping label in Duel mode")
		return
	var duel_guest_id: int = duel_guest.get_instance_id()
	nm.peer_pings[2] = 72
	nm.pings_updated.emit(nm.peer_pings)
	if duel_guest.get_instance_id() != duel_guest_id or duel_guest.text != "72 мс":
		_fail("LobbyScreen Duel ping label did not update in place")
		return

	print("✅ Test 2 PASS: LobbyScreen ping labels & flicker-free in-place updates (Football & Duel)")

	# 3. Тест NetScoreboard (Tab): колонка «ПИНГ» для Футбола и Дуэли + live-обновление
	var sb := NetScoreboardScript.new(false)
	root.add_child(sb)
	_cleanup_nodes.append(sb)
	sb.visible = true

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", true, false),
		2: _make_player(2, "GuestPilot", "orange", false, false),
		9001: _make_player(9001, "Бот 1", "blue", false, true)
	}
	nm.peer_pings = {1: 0, 2: 45}
	sb.update_data(nm.players, 2, 1)

	if _find_label_with_text(sb.blue_panel, "ПИНГ") == null:
		_fail("NetScoreboard Football header missing ПИНГ column")
		return
	var sb_guest_lbl: Label = sb._ping_labels_by_pid.get(2, null) as Label
	var sb_bot_lbl: Label = sb._ping_labels_by_pid.get(9001, null) as Label
	if sb_guest_lbl == null or sb_guest_lbl.text != "45 мс" or sb_bot_lbl == null or sb_bot_lbl.text != "БОТ":
		_fail("NetScoreboard Football ping values mismatch")
		return

	var sb_guest_id: int = sb_guest_lbl.get_instance_id()
	nm.peer_pings[2] = 160
	nm.pings_updated.emit(nm.peer_pings)
	if sb_guest_lbl.get_instance_id() != sb_guest_id or sb_guest_lbl.text != "160 мс":
		_fail("NetScoreboard Football did not update ping in place while Tab is open")
		return

	# Дуэль
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	sb.update_data({
		1: _make_player(1, "HostPilot", "blue", true, false),
		2: _make_player(2, "GuestPilot", "orange", false, false)
	}, 3, 2)
	if _find_label_with_text(sb.duel_panel, "ПИНГ") == null:
		_fail("NetScoreboard Duel header missing ПИНГ column")
		return
	var sb_duel_guest: Label = sb._ping_labels_by_pid.get(2, null) as Label
	if sb_duel_guest == null or sb_duel_guest.text != "160 мс":
		_fail("NetScoreboard Duel ping value mismatch")
		return
	nm.peer_pings[2] = 90
	nm.pings_updated.emit(nm.peer_pings)
	if sb_duel_guest.text != "90 мс":
		_fail("NetScoreboard Duel did not update ping in place")
		return

	# Проверка очистки при disconnect_from_game
	nm.disconnect_from_game()
	if not nm.peer_pings.is_empty() or not nm._ping_pending.is_empty():
		_fail("disconnect_from_game must clear peer_pings and _ping_pending")
		return

	print("✅ Test 3 PASS: NetScoreboard ПИНГ column & live updates (Football & Duel)")

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_cleanup_nodes.clear()

	print("🎉 ALL STAGE 3 PING TESTS PASSED!")
	quit(0)
