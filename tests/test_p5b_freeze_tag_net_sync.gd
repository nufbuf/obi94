extends SceneTree

const GameRulesScript := preload("res://autoload/game_rules.gd")
const DroneStateSyncScript := preload("res://scripts/autoload/drone_state_sync.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const LobbyScreenScript := preload("res://scripts/ui/lobby_screen.gd")
const NetConnectDialogScript := preload("res://scripts/ui/net_connect_dialog.gd")
const NetScoreboardScript := preload("res://scripts/ui/net_scoreboard.gd")
const DemoFormatScript := preload("res://scripts/demo/demo_format.gd")
const DemoRecorderScript := preload("res://scripts/demo/demo_recorder.gd")
const DemosScreenScript := preload("res://scripts/ui/demos_screen.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")

var _failed: bool = false
var _cleanup_nodes: Array[Node] = []


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("FAIL: " + msg)
		_failed = true
		quit(1)
		return false
	return true


func _make_player(pid: int, p_name: String, team: String, ready: bool = true, is_bot: bool = false, is_host_p: bool = false) -> Resource:
	var p = PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_ready = ready
	p.is_bot = is_bot
	p.is_host = is_host_p
	p.class_id = "hybrid"
	return p


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var nm: Node = root.get_node_or_null("NetworkManager")
	if not _assert(nm != null, "NetworkManager autoload must exist"):
		return
	var dsync: Node = root.get_node_or_null("DroneStateSync")
	if not _assert(dsync != null, "DroneStateSync autoload must exist"):
		return

	# 1. DroneStateSync 42-байтный пакет и флаг is_frozen (бит 8)
	var st_frozen := {
		"timestamp": 123456,
		"pos": Vector3(3.5, 4.2, -9.1),
		"rot": Quaternion(Vector3.UP, 0.7).normalized(),
		"vel": Vector3(1.0, 2.0, -3.0),
		"hp": 87.5,
		"energy": 42,
		"is_armed": true,
		"is_dead": false,
		"has_ball": false,
		"is_frozen": true,
		"thr": 0.4,
	}
	var packed: PackedByteArray = DroneStateSyncScript.pack_drone_state(st_frozen)
	if not _assert(packed.size() == 42, "Packed frame must remain exactly 42 bytes"):
		return
	var unpacked: Dictionary = DroneStateSyncScript.unpack_drone_state(packed)
	if not _assert(bool(unpacked.get("is_frozen", false)) == true, "Unpacked state must preserve is_frozen=true"):
		return
	if not _assert(bool(unpacked.get("is_armed", false)) == true and bool(unpacked.get("has_ball", false)) == false, "Unpacked flags must keep other bits intact"):
		return

	var batch_in := {1: st_frozen, 2: {"pos": Vector3.ZERO, "rot": Quaternion.IDENTITY, "is_frozen": false}}
	var batch_out: Dictionary = DroneStateSyncScript.unpack_states_batch(DroneStateSyncScript.pack_states_batch(batch_in))
	if not _assert(bool(batch_out[1].get("is_frozen", false)) and not bool(batch_out[2].get("is_frozen", true)), "Batch pack/unpack must preserve per-peer is_frozen"):
		return

	# 2. RemoteDroneProxy: спавн/снятие ледяной сферы через apply_network_state (на клиенте)
	nm.is_host = false
	nm.is_network_active = true
	var proxy := RemoteDroneProxyScript.new()
	proxy.setup_proxy(2, "Клиент2", "orange")
	root.add_child(proxy)
	_cleanup_nodes.append(proxy)
	await process_frame

	proxy.apply_network_state({"pos": Vector3(1.0, 2.0, 3.0), "rot": Quaternion.IDENTITY, "is_frozen": true})
	if not _assert(proxy.is_frozen == true, "Client proxy must become frozen on is_frozen=true state"):
		return
	if not _assert(proxy.freeze_ice_sphere != null and proxy.freeze_ice_sphere.is_frozen_visual and proxy.freeze_ice_sphere.ice_mesh != null and proxy.freeze_ice_sphere.ice_mesh.visible, "Frozen proxy must show FreezeIceSphere ice_mesh"):
		return
	proxy.apply_network_state({"pos": Vector3(1.0, 2.0, 3.0), "rot": Quaternion.IDENTITY, "is_frozen": false})
	if not _assert(proxy.is_frozen == false, "Client proxy must unfreeze on is_frozen=false state"):
		return
	if not _assert(proxy.freeze_ice_sphere != null and not proxy.freeze_ice_sphere.is_frozen_visual and not proxy.freeze_ice_sphere.ice_mesh.visible, "Unfrozen proxy must hide FreezeIceSphere ice_mesh"):
		return

	# На хосте бинарный пакет не должен перетирать авторитетное is_frozen прокси
	nm.is_host = true
	proxy.set_frozen_state(true, 0.25, 0.0)
	proxy.apply_network_state({"pos": Vector3(1.0, 2.0, 3.0), "rot": Quaternion.IDENTITY, "is_frozen": false})
	if not _assert(proxy.is_frozen == true, "Host proxy must keep authoritative frozen state against stale client packet"):
		return

	# 3. NetworkManager: режим, настройки лобби, RPC-зеркало, запрет ботов в середине раунда, уход игрока и сброс
	nm.disconnect_from_game()
	nm.is_host = true
	nm.is_network_active = true
	nm.my_peer_id = 1
	nm.is_game_started = false
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", true, false, true),
		2: _make_player(2, "RunnerPilot", "orange", true, false, false),
	}
	nm.set_lobby_full_mode(int(GameRulesScript.PlayMode.FREEZE_TAG), int(GameRulesScript.GameMode.MODE_4V4))
	if not _assert(GameRulesScript.is_freeze_tag(), "set_lobby_full_mode must activate FREEZE_TAG"):
		return
	var m_info: Dictionary = nm._get_current_mode_key_and_title()
	if not _assert(str(m_info.get("key", "")) == "freeze_tag", "Mode key for FreezeTag must be 'freeze_tag'"):
		return

	nm.set_lobby_freeze_settings(8, 180.0, 6.0, true, 20.0)
	if not _assert(nm.freeze_rounds == 8 and is_equal_approx(nm.freeze_round_time_sec, 180.0) and is_equal_approx(nm.freeze_unfreeze_sec, 6.0) and nm.freeze_respawn_enabled and is_equal_approx(nm.freeze_respawn_sec, 20.0), "set_lobby_freeze_settings must clamp and store FreezeTag lobby settings"):
		return

	# Имитация клиента, принимающего RPC-пакеты Заморозки
	nm.is_host = false
	nm.is_game_started = true
	nm.rpc_sync_freeze_lobby_settings(6, 120.0, 5.0, true, 15.0)
	nm.rpc_freeze_round_state(1, 6, "blue", FreezeTagManagerScript.RoundPhase.ROUND_PLAYING, 115.0, 0, 0, 0.0, 0.0, 0.0)
	if not _assert(nm.freeze_tag_manager != null and int(nm.freeze_tag_manager.round_index) == 1 and str(nm.freeze_tag_manager.hunter_team) == "blue", "Client rpc_freeze_round_state must update FreezeTagManager mirror"):
		return
	nm.rpc_freeze_player_state(2, FreezeTagManagerScript.PlayerStatus.FROZEN, Vector3(4.0, 2.0, -5.0), 1)
	if not _assert(nm.freeze_tag_manager.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Client rpc_freeze_player_state must mark victim FROZEN"):
		return
	nm.rpc_freeze_unfreeze_progress({2: {"p": 0.45, "f": 0.33, "c": true, "fb": false}})
	var p2_data: Dictionary = nm.freeze_tag_manager.get_player_data(2)
	if not _assert(is_equal_approx(float(p2_data.get("unfreeze_progress", 0.0)), 0.45) and bool(p2_data.get("is_camped", false)), "Client rpc_freeze_unfreeze_progress must update progress and anti-camp"):
		return
	nm.rpc_freeze_player_state(2, FreezeTagManagerScript.PlayerStatus.ALIVE, Vector3(4.0, 2.0, -5.0), 3)
	if not _assert(nm.freeze_tag_manager.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Client rpc_freeze_player_state must unfreeze victim"):
		return

	# Запрет подсадки ботов _fill_lobby_bots() в середине активного раунда
	nm.is_host = true
	nm.bots_enabled = true
	var pcount_before_bot_guard: int = nm.players.size()
	nm._fill_lobby_bots()
	if not _assert(nm.players.size() == pcount_before_bot_guard, "_fill_lobby_bots must NOT add bots mid-round in FreezeTag"):
		return

	# Выход клиента во время раунда вызывает on_player_left() и завершает раунд, если убегающих не осталось
	nm._on_peer_disconnected(2)
	if not _assert(not nm.freeze_tag_manager.players.has(2), "Peer disconnect in FreezeTag must call on_player_left and remove peer"):
		return
	if not _assert(int(nm.freeze_tag_manager.phase) == FreezeTagManagerScript.RoundPhase.ROUND_END, "Last runner leaving mid-round must finish the round"):
		return

	# Возврат в лобби и отключение сбрасывают состояние чисто
	nm.return_to_lobby()
	if not _assert(not nm.is_game_started and int(nm.freeze_tag_manager.phase) == FreezeTagManagerScript.RoundPhase.IDLE and nm.freeze_tag_manager.players.is_empty(), "return_to_lobby must cleanly reset FreezeTagManager"):
		return

	# 4. LobbyScreen и NetConnectDialog для Заморозки
	nm.is_game_started = false
	nm.players = {1: _make_player(1, "HostPilot", "blue", true, false, true)}
	var lobby := LobbyScreenScript.new()
	root.add_child(lobby)
	_cleanup_nodes.append(lobby)
	lobby.visible = true
	await process_frame
	lobby.update_lobby_view()
	if not _assert(lobby._freeze_tag_rules_box != null and lobby._freeze_tag_rules_box.visible, "LobbyScreen must show _freeze_tag_rules_box in FREEZE_TAG"):
		return
	if not _assert(lobby.chk_bots != null and lobby.chk_bots.visible, "LobbyScreen must show chk_bots in casual FREEZE_TAG"):
		return
	if not _assert(lobby.hitbox_widget != null and lobby.hitbox_widget.visible, "LobbyScreen must keep hitbox_widget visible in FREEZE_TAG"):
		return

	var dlg := NetConnectDialogScript.new()
	root.add_child(dlg)
	_cleanup_nodes.append(dlg)
	await process_frame
	var has_freeze_qm: bool = false
	for qm in NetConnectDialogScript.QM_MODES:
		if str(qm.get("key", "")) == "freeze_tag":
			has_freeze_qm = true
			break
	if not _assert(has_freeze_qm, "NetConnectDialog QM_MODES must include freeze_tag"):
		return
	if not _assert(dlg._btn_freeze_mode != null, "NetConnectDialog sidebar must include FreezeTag mode button"):
		return

	# 5. Повторы: флаг заморозки (бит 64), отключение автозаписи в FREE_FLIGHT, фильтр и бейдж Заморозки в DemosScreen
	var raw_chunk := PackedByteArray()
	raw_chunk.resize(100)
	raw_chunk.encode_float(0, 1.0)
	raw_chunk.encode_float(4, 100.0)
	raw_chunk.encode_u8(8, 2)
	raw_chunk.encode_s32(9, 1)
	raw_chunk.encode_s32(13, 0)
	raw_chunk.encode_s32(17, 1 | (6 << 8))
	raw_chunk.encode_float(21, 0.0)
	raw_chunk.encode_float(25, 0.0)
	raw_chunk.encode_float(29, 0.0)
	raw_chunk.encode_float(33, 0.0)
	raw_chunk.encode_s16(37, -1)
	raw_chunk.encode_u8(39, 0)
	raw_chunk.encode_u8(40, 1)
	raw_chunk.encode_s16(41, 2)
	raw_chunk.encode_u8(43, 64) # frozen bit
	raw_chunk.encode_u8(44, 100)
	raw_chunk.encode_u8(45, 100)
	raw_chunk.encode_float(46, 5.0)
	raw_chunk.encode_float(50, 2.0)
	raw_chunk.encode_float(54, -3.0)
	DemoFormatScript.encode_quat(raw_chunk, 58, Quaternion.IDENTITY)
	DemoFormatScript.encode_sticks(raw_chunk, 66, Vector4.ZERO)
	raw_chunk.encode_u8(70, 0)
	var ticks_out: Array = []
	DemoFormatScript._unpack_ticks_chunk(raw_chunk.slice(0, 71), ticks_out, true)
	if not _assert(ticks_out.size() == 1 and bool(ticks_out[0]["d"][0].get("frozen", false)), "DemoFormat must unpack flags |= 64 as frozen=true"):
		return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	var dummy_drone := Node3D.new()
	root.add_child(dummy_drone)
	_cleanup_nodes.append(dummy_drone)
	var rec := DemoRecorderScript.new(dummy_drone)
	rec.start_recording()
	if not _assert(not rec.is_recording(), "DemoRecorder must NOT auto-record in FREE_FLIGHT"):
		return

	var dscreen := DemosScreenScript.new()
	root.add_child(dscreen)
	_cleanup_nodes.append(dscreen)
	await process_frame
	var freeze_meta := {"is_freeze_tag": true, "play_mode": 3, "mode_name": "Заморозка", "blue_score": 2, "orange_score": 1}
	if not _assert(dscreen._is_demo_freeze(freeze_meta) and not dscreen._is_demo_duel(freeze_meta), "DemosScreen must classify FreezeTag demo separately from Duel/Football"):
		return
	if not _assert(dscreen._filter_type != null and dscreen._filter_type.item_count >= 4, "DemosScreen filter must contain FreezeTag option"):
		return

	# 6. Табло NetScoreboard для Заморозки
	var sb := NetScoreboardScript.new(false)
	root.add_child(sb)
	_cleanup_nodes.append(sb)
	await process_frame
	sb.update_from_snapshot({
		"is_freeze_tag": true,
		"round_wins_blue": 2,
		"round_wins_orange": 1,
		"round_index": 3,
		"max_rounds": 6,
		"hunter_team": "blue",
		"hunter_time_blue": 45.2,
		"hunter_time_orange": 58.7,
		"players": [
			{"peer_id": 1, "player_name": "HostPilot", "team": "blue", "freezes": 3, "unfreezes": 1, "deaths": 0},
			{"peer_id": 2, "player_name": "RunnerPilot", "team": "orange", "freezes": 1, "unfreezes": 2, "deaths": 1},
		]
	})
	if not _assert(sb.blue_panel.visible and sb.orange_panel.visible and "ЗАМОРОЗКА" in sb.lbl_title.text, "NetScoreboard must render FreezeTag two-team scoreboard"):
		return

	nm.disconnect_from_game()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_4V4
	for n in _cleanup_nodes:
		if is_instance_valid(n):
			n.queue_free()
	print("OK: test_p5b_freeze_tag_net_sync passed")
	quit(0)
