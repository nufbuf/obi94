extends Node

const PORT: int = 7777
const MAX_PLAYERS: int = 8
const MAX_PER_TEAM: int = 4

const PlayerInfoScript = preload("res://scripts/resources/player_info.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const OnlineDispatcherClientScript = preload("res://scripts/net/online_dispatcher_client.gd")
const WorldMapPresenceScript = preload("res://scripts/net/world_map_presence.gd")
const WebRTCTransportScript = preload("res://scripts/net/webrtc_transport.gd")
const StatsAuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const FreezeTagManagerScript = preload("res://game/freeze_tag_manager.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

signal player_registered(id: int, info: Resource)
signal player_left(id: int)
signal player_reconnected(id: int, info: Resource)
signal lobby_updated(players_dict: Dictionary)
signal lobby_returned()
signal game_started(spawn_assignments: Dictionary)
signal game_ended(stats_dict: Dictionary)
signal connection_succeeded()
signal connection_failed(reason: String)
signal connection_rejected(reason: String)
signal server_disconnected()
signal match_score_synced(blue: int, orange: int, match_time: float)
signal chat_message(sender: String, text: String)
## Этап 5: Сигнал о событии убийства (killer_id, victim_id, reason)
signal kill_event_received(killer_id: int, victim_id: int, reason: String)
signal map_changed(map_path: String)

## FPV-Футбол: сигналы мяча, голов, фаз матча
signal ball_state_synced(carrier_peer_id: int, ball_position: Vector3, is_free: bool, ball_vel: Vector3)
signal goal_scored_received(scoring_team: String, blue_score: int, orange_score: int, scorer_name: String)
signal pass_progress_updated(carrier_id: int, target_id: int, progress: float)
signal pass_window_changed(carrier_id: int, is_open: bool, remaining_sec: float)
signal hot_ball_warning_received(carrier_id: int, is_warning: bool)
signal match_phase_changed(phase: int, timer_val: float)
signal post_goal_teleport_received()
signal spawn_players_requested(assignments: Dictionary)
## ТЗ v12 §3.3-Б: Прогресс WARMUP-разминки (подтверждённые/всего)
signal warmup_progress_updated(confirmed: int, total: int)
## ТЗ v12: Сетевая синхронизация последовательности гола
signal goal_sequence_received(seq: int, remaining: float, payload: Dictionary)
signal ball_owner_changed(new_owner_peer_id: int, reason: String, pos: Vector3)
signal duel_roles_swapped(roles: Dictionary)
signal duel_zone_synced(center: Vector3, r0: float)
signal duel_slowdown_state_synced(chase_elapsed: float, tag_cooldown: float, is_paused: bool)
signal duel_fatigue_state_synced(fatigue_pct: float, rest_hold_sec: float, fatigue_state: int, chase_elapsed: float, tag_cooldown: float, is_paused: bool)
signal duel_bounty_state_synced(bounty_pool: int, runner_earned: float, allow_fast_bonus: bool)
signal role_door_triggered(door_id: int, cooldown: float)
signal player_cards_updated(cards_dict: Dictionary)
signal pings_updated(pings_dict: Dictionary)
signal avatars_updated(peer_avatars_dict: Dictionary)
signal anti_bus_state_received(status: int, mode: int, progress: float, remaining: float, defenders: int, shrunk: bool)
signal anti_bus_push_received(impulse: Vector3)
signal free_flight_god_mode_changed(enabled: bool)
signal freeze_lobby_settings_changed()
signal freeze_round_state_synced(round_idx: int, max_rounds: int, hunter_team: String, phase: int, timer: float)
signal freeze_player_state_synced(pid: int, state_int: int, frozen_pos: Vector3, actor_pid: int)
signal freeze_unfreeze_progress_synced(progress_dict: Dictionary)

const MAX_NICK_LENGTH: int = 20
const HOST_AFK_TIMEOUT_LOBBY_SEC: float = 600.0
const HOST_AFK_TIMEOUT_INFINITE_SEC: float = 600.0
const PING_INTERVAL_SEC: float = 2.0
const PING_EMA_ALPHA: float = 0.35
const PING_MAX_CLAMP_MS: int = 9999
const PING_BROADCAST_DEBOUNCE_SEC: float = 0.25

var is_host: bool = false
var my_peer_id: int = 1
var my_player_name: String = "Player"
var is_network_active: bool = false
var is_game_started: bool = false
var current_map_path: String = "res://maps/test_arena/map.tscn"
var current_map_name: String = "Стандартная арена"
var current_map_json: String = ""
var my_class_id: String = "hybrid"
var lobby_match_duration: float = 300.0
var _host_last_activity_sec: float = 0.0
var _host_afk_check_acc: float = 0.0
var bots_enabled: bool = false
var is_serious_match: bool = false
var last_disconnect_was_host_leave: bool = false
var _host_leaving_match_notified: bool = false
var exploding_ball_enabled: bool = false
var knockout_ball_enabled: bool = true
var goal_scoring_mode: int = GameRules.GoalScoringMode.BOTH
var anti_bus_mode: int = GameRules.AntiBusMode.LIMIT_ONE_GK
var duel_explode_on_touch: bool = true
var duel_slowdown_max_pct: int = GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
var duel_slowdown_ramp_sec: int = GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT
var duel_respawn_delay_sec: int = GameRules.DUEL_RESPAWN_DELAY_DEFAULT
var player_touch_radius: float = GameRules.PLAYER_TOUCH_RADIUS_DEFAULT
var free_flight_god_mode: bool = true
var freeze_rounds: int = GameRules.FREEZE_ROUNDS_DEFAULT
var freeze_round_time_sec: float = GameRules.FREEZE_ROUND_TIME_DEFAULT
var freeze_unfreeze_sec: float = GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
var freeze_respawn_enabled: bool = GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT
var freeze_respawn_sec: float = GameRules.FREEZE_RESPAWN_SEC_DEFAULT

# Dictionary: peer_id (int) -> PlayerInfo
var players: Dictionary = {}

# Хранилище игроков, временно потерявших связь во время матча (для реконнекта ТЗ 4.6): player_name -> PlayerInfo
var _disconnected_players: Dictionary = {}
var player_cards: Dictionary = {}
# Пинг (RTT в мс) по peer_id: host (1) = 0, подключённые клиенты = сглаженный EMA в мс
var peer_pings: Dictionary = {}
var _ping_pending: Dictionary = {} # peer_id -> {"seq": int, "sent_ms": int}
var _ping_seq: int = 0
var _ping_probe_acc: float = 0.0
var _ping_dirty: bool = false
var _ping_broadcast_delay: float = 0.0
var peer_avatar_hashes: Dictionary = {} # peer_id -> avatar_hash (String)
var _peer_avatar_bytes: Dictionary = {} # avatar_hash -> PackedByteArray (<= 16 КБ)
var _pending_avatar_requests: Dictionary = {} # avatar_hash -> int (ticks_msec)
var _ball_cache: Node = null
var _ball_sync_seq: int = 0
var _last_rx_ball_seq: int = 0

var last_match_stats: Dictionary = {}
var host_gone: bool = false
var match_manager: Node = null
var freeze_tag_manager: Node = null
var _freeze_progress_acc: float = 0.0
var _freeze_progress_had_active: bool = false
var _freeze_pending_flyby: Dictionary = {}
var _freeze_map_wait_timer: float = 0.0
var _freeze_match_started_once: bool = false

## ТЗ v12 §3.3-Б: Трекинг подтверждений WARMUP (peer_id -> bool)
var _map_ready: Dictionary = {}      # Клиент загрузил карту и создал дрон
var _flight_ok: Dictionary = {}      # Клиент армирован и управляет дроном

var _peer: MultiplayerPeer = null
var active_port: int = PORT
var current_room_code: String = ""
var current_room_is_public: bool = true
var current_room_title: String = ""
var dispatcher: Node = null
var world_map_presence: Node = null
var _join_candidates: Array[Dictionary] = []
var _join_candidate_port: int = PORT
var _join_target_owner_cid: String = ""
var _join_is_handover: bool = false
var _join_retry_timer: float = 0.0
var _upnp_thread: Thread = null
var _upnp_cleanup_thread: Thread = null
var _upnp_probe_thread: Thread = null
var _upnp_instance: UPNP = null
var _upnp_mapped_port: int = 0
var _upnp_generation: int = 0
var _upnp_probe_done: bool = false
var _upnp_probe_supported: bool = false
var _upnp_probe_msec: int = -100000
var is_webrtc_session: bool = false
var _webrtc_transport: Node = null
var _active_punch_targets: Array[Dictionary] = []
var _nat_keepalive_timer: float = 0.0
var _nat_keepalive_stun_ip: String = ""
var _cached_ip_list: Array[String] = []
var _cached_best_ip: String = ""
var _ip_cache_msec: int = 0
var _vpn_detect_cache: Dictionary = {}
var _vpn_detect_msec: int = -100000
var _last_logged_vpn_summary: String = ""

const HOST_MIGRATION_MARGIN: int = 12

var _peer_net_info: Dictionary = {}
var _migrated_teams_by_name: Dictionary = {}
var _failed_migration_names: Array[String] = []
var _migration_opt_out: bool = false
var _migration_check_timer: float = 0.0
var _migration_close_old_host_timer: float = 0.0
var _migration_become_host_timer: float = 0.0
var _migration_join_delay_timer: float = 0.0
var _migration_client_wait_timer: float = 0.0
var _migration_host_wait_timer: float = 0.0
var _pending_migration_bundle: Dictionary = {}
var _was_old_host_before_migration: bool = false

func _physics_process(delta: float) -> void:
	if is_host and is_game_started and match_manager != null and is_instance_valid(match_manager):
		if match_manager.has_method("tick"):
			match_manager.tick(delta)
	_tick_freeze_tag_network(delta)
	if not is_host and is_network_active and not _join_candidates.is_empty():
		if _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_join_candidates.clear()
		else:
			_join_retry_timer -= delta
			if _join_retry_timer <= 0.0:
				_advance_join_candidate()
	_tick_host_migration(delta)

func _ready() -> void:
	reset_host_afk_timer()
	if has_node("/root/SettingsService"):
		my_player_name = get_node("/root/SettingsService").player_name
	else:
		my_player_name = "Player_%04d" % (randi() % 10000)
	dispatcher = OnlineDispatcherClientScript.new()
	dispatcher.name = "OnlineDispatcherClient"
	add_child(dispatcher)
	dispatcher.room_created_confirmed.connect(_on_dispatcher_room_created)
	dispatcher.udp_punch_requested.connect(_on_udp_punch_requested)
	world_map_presence = WorldMapPresenceScript.new()
	world_map_presence.name = "WorldMapPresence"
	world_map_presence.setup(dispatcher)
	add_child(world_map_presence)

func _input(event: InputEvent) -> void:
	if not is_host or not is_network_active:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		if event.is_pressed():
			_host_last_activity_sec = Time.get_ticks_msec() / 1000.0
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length_squared() > 1.0:
		_host_last_activity_sec = Time.get_ticks_msec() / 1000.0
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.25:
		_host_last_activity_sec = Time.get_ticks_msec() / 1000.0

func reset_host_afk_timer() -> void:
	_host_last_activity_sec = Time.get_ticks_msec() / 1000.0
	_host_afk_check_acc = 0.0

func get_host_afk_remaining_sec() -> float:
	if not is_host or not is_network_active or is_game_started:
		return -1.0
	var now: float = Time.get_ticks_msec() / 1000.0
	return maxf(0.0, HOST_AFK_TIMEOUT_LOBBY_SEC - (now - _host_last_activity_sec))

func _process(delta: float) -> void:
	if not is_host or not is_network_active:
		return
	_tick_host_nat_and_punch(delta)
	_tick_host_ping_probes(delta)
	_host_afk_check_acc += delta
	if _host_afk_check_acc < 5.0:
		return
	_host_afk_check_acc = 0.0
	var now: float = Time.get_ticks_msec() / 1000.0
	var idle_sec: float = now - _host_last_activity_sec
	if not is_game_started and idle_sec >= HOST_AFK_TIMEOUT_LOBBY_SEC:
		_close_room_for_afk()
	elif is_game_started and lobby_match_duration <= 0.0 and idle_sec >= HOST_AFK_TIMEOUT_INFINITE_SEC:
		_close_room_for_afk()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_host and is_network_active and is_game_started and GameRules.current_phase != GameRules.MatchPhase.ENDED:
			_notify_clients_host_leaving_match()

func _exit_tree() -> void:
	if is_host and dispatcher != null and not current_room_code.is_empty():
		dispatcher.unregister_hosted_room(current_room_code)
	_upnp_generation += 1
	if _upnp_thread != null:
		if _upnp_thread.is_started():
			_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if _upnp_cleanup_thread != null:
		if _upnp_cleanup_thread.is_started():
			_upnp_cleanup_thread.wait_to_finish()
		_upnp_cleanup_thread = null
	if _upnp_probe_thread != null:
		if _upnp_probe_thread.is_started():
			_upnp_probe_thread.wait_to_finish()
		_upnp_probe_thread = null

func _close_room_for_afk() -> void:
	var reason := I18nScript.t("Room closed due to host inactivity (AFK).")
	_log_net(2, "room_closed_afk", {"code": current_room_code, "started": is_game_started})
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_kicked_from_lobby", reason)
	disconnect_from_game()
	emit_signal("connection_rejected", reason)

func _on_dispatcher_room_created(room_info: Dictionary) -> void:
	var code: String = str(room_info.get("code", "")).strip_edges().to_upper()
	if not code.is_empty() and is_host and code != current_room_code:
		current_room_code = code
		if is_webrtc_session and _webrtc_transport != null and _webrtc_transport.has_method("set_room_code"):
			_webrtc_transport.set_room_code(current_room_code)
		emit_signal("lobby_updated", players)

func _get_mp() -> MultiplayerAPI:
	if is_inside_tree() and get_tree() and get_tree().get_multiplayer():
		return get_tree().get_multiplayer()
	return multiplayer

func create_server(port: int = PORT, serious: bool = false) -> Error:
	disconnect_from_game()
	last_disconnect_was_host_leave = false
	var enet := ENetMultiplayerPeer.new()
	var used_port: int = port
	var err := enet.create_server(used_port, MAX_PLAYERS)
	if err != OK and port == PORT:
		# Если порт 7777 занят вторым окном игры на этом же ПК — выбираем свободный порт 7778..7787
		for candidate_port in range(PORT + 1, PORT + 11):
			enet = ENetMultiplayerPeer.new()
			err = enet.create_server(candidate_port, MAX_PLAYERS)
			if err == OK:
				used_port = candidate_port
				break
	if err != OK:
		push_error("[NetworkManager] Failed to create server on port %d: %d" % [port, err])
		_log_net(3, "create_server_failed", {"port": port, "err": err})
		return err
	_peer = enet
	_init_host_lobby_state(enet, used_port, serious)
	_log_net(1, "server_created", {"port": used_port, "requested_port": port, "host_name": my_player_name, "is_serious": is_serious_match})
	return OK

func _init_host_lobby_state(peer_obj: MultiplayerPeer, used_port: int, serious: bool = false) -> void:
	_peer = peer_obj
	active_port = used_port

	var mp = _get_mp()
	if mp:
		mp.multiplayer_peer = _peer
		if not mp.peer_connected.is_connected(_on_peer_connected):
			mp.peer_connected.connect(_on_peer_connected)
		if not mp.peer_disconnected.is_connected(_on_peer_disconnected):
			mp.peer_disconnected.connect(_on_peer_disconnected)

	is_host = true
	is_network_active = true
	is_game_started = false
	is_serious_match = serious and GameRules.is_serious_allowed_for_mode()
	last_disconnect_was_host_leave = false
	_host_leaving_match_notified = false
	if is_serious_match:
		bots_enabled = false
		_clear_lobby_bots()
	reset_host_afk_timer()
	my_peer_id = 1
	GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(player_touch_radius)
	GameRules.duel_respawn_delay_sec = GameRules.clamp_duel_respawn_delay(duel_respawn_delay_sec)
	_disconnected_players.clear()
	_peer_net_info.clear()
	peer_pings.clear()
	peer_pings[1] = 0
	_ping_pending.clear()
	_ping_seq = 0
	_ping_probe_acc = 0.0
	_ping_dirty = false
	_ping_broadcast_delay = 0.0

	# Register host as local player
	var host_info = PlayerInfoScript.new()
	host_info.peer_id = 1
	host_info.player_name = my_player_name
	host_info.class_id = my_class_id
	host_info.team = "blue" # default
	host_info.is_ready = false  # B4: хост должен сам нажать "Готов" (TZ v0.8)
	host_info.is_host = true
	host_info.spawn_index = 0
	host_info.host_score = dispatcher.get_local_host_score() if dispatcher != null and dispatcher.has_method("get_local_host_score") else 50
	peer_avatar_hashes.clear()
	_peer_avatar_bytes.clear()
	_pending_avatar_requests.clear()
	_ball_cache = null
	_ball_sync_seq = 0
	_last_rx_ball_seq = 0
	AvatarServiceScript.ensure_local_loaded()
	var host_av_hash: String = AvatarServiceScript.get_local_hash()
	var host_av_bytes: PackedByteArray = AvatarServiceScript.get_local_net_bytes()
	if not host_av_hash.is_empty() and not host_av_bytes.is_empty() and host_av_bytes.size() <= AvatarServiceScript.NET_MAX_BYTES:
		host_info.avatar_hash = host_av_hash
		peer_avatar_hashes[1] = host_av_hash
		_peer_avatar_bytes[host_av_hash] = host_av_bytes
	players[1] = host_info
	player_cards.clear()
	player_cards[1] = build_local_signed_card()

	emit_signal("player_registered", 1, host_info)
	emit_signal("lobby_updated", players)

func _is_cgnat_or_private_ip(ip: String) -> bool:
	if _is_private_or_vpn_ip(ip) or ip.begins_with("169.254."):
		return true
	if ip.begins_with("100."):
		var parts := ip.split(".")
		if parts.size() == 4 and parts[1].is_valid_int():
			var second: int = parts[1].to_int()
			if second >= 64 and second <= 127:
				return true
	return false

func _has_direct_public_ip() -> bool:
	for ip_item in get_local_ip_list():
		if ip_item.is_valid_ip_address() and not _is_cgnat_or_private_ip(ip_item):
			return true
	return false

## Фоновая проверка доступности UPnP на роутере (Этап 4.2, кэшируется на 60 с).
func probe_upnp_availability() -> void:
	var now: int = Time.get_ticks_msec()
	if _upnp_probe_done and now - _upnp_probe_msec < 60000:
		return
	if _upnp_probe_thread != null:
		if _upnp_probe_thread.is_alive():
			return
		if _upnp_probe_thread.is_started():
			_upnp_probe_thread.wait_to_finish()
		_upnp_probe_thread = null
	_upnp_probe_thread = Thread.new()
	if _upnp_probe_thread.start(_upnp_probe_worker) != OK:
		_upnp_probe_thread = null

func _upnp_probe_worker() -> void:
	var upnp := UPNP.new()
	var res: int = upnp.discover(1500, 2, "InternetGatewayDevice")
	var ext_ip: String = ""
	if res == UPNP.UPNP_RESULT_SUCCESS:
		ext_ip = upnp.query_external_address()
	call_deferred("_on_upnp_probe_finished", res, ext_ip)

func _on_upnp_probe_finished(discover_res: int, upnp_ext_ip: String) -> void:
	if _upnp_probe_thread != null and not _upnp_probe_thread.is_alive():
		if _upnp_probe_thread.is_started():
			_upnp_probe_thread.wait_to_finish()
		_upnp_probe_thread = null
	_upnp_probe_done = true
	_upnp_probe_msec = Time.get_ticks_msec()
	var ok: bool = discover_res == UPNP.UPNP_RESULT_SUCCESS and upnp_ext_ip.is_valid_ip_address() and not _is_cgnat_or_private_ip(upnp_ext_ip)
	if ok and dispatcher != null and not dispatcher.external_ip.is_empty() and upnp_ext_ip != dispatcher.external_ip:
		# Роутер за вторым NAT / CGNAT провайдера — UPnP на нём не откроет порт в интернет
		ok = false
	_upnp_probe_supported = ok
	_log_net(1, "upnp_probe_done", {"supported": ok, "upnp_ip": upnp_ext_ip})

func create_online_room(is_public: bool = true, custom_code: String = "", room_title: String = "", serious: bool = false) -> Error:
	var gen_code: String = custom_code.strip_edges().to_upper()
	if gen_code.is_empty():
		gen_code = "OBI-%d" % (100 + (randi() % 900))
	var use_webrtc: bool = false
	if dispatcher != null and dispatcher.is_using_cloud and WebRTCTransportScript.is_available():
		var directly_reachable: bool = _has_direct_public_ip() or (_upnp_probe_done and _upnp_probe_supported)
		use_webrtc = not directly_reachable

	if use_webrtc:
		disconnect_from_game()
		var rtc := WebRTCTransportScript.new()
		rtc.name = "WebRTCTransport"
		add_child(rtc)
		var rtc_err: Error = rtc.start_host(dispatcher, gen_code)
		if rtc_err != OK:
			rtc.stop()
			rtc.queue_free()
			return rtc_err
		_webrtc_transport = rtc
		is_webrtc_session = true
		_init_host_lobby_state(rtc.peer, 0, serious)
		current_room_is_public = is_public
		current_room_title = room_title.strip_edges()
		current_room_code = gen_code
		dispatcher.set_webrtc_signal_polling(true, true)
		_sync_room_to_dispatcher(true, current_room_title)
		_log_net(1, "online_room_created", {"code": current_room_code, "public": is_public, "title": current_room_title, "transport": "webrtc", "is_serious": is_serious_match})
		emit_signal("lobby_updated", players)
		return OK

	var target_port: int = PORT
	if dispatcher != null and dispatcher.has_method("query_google_stun_bound"):
		var stun_res: Dictionary = dispatcher.query_google_stun_bound(PORT, 300)
		var bound_p: int = int(stun_res.get("local_port", 0))
		if bound_p > 0:
			target_port = bound_p
	var err := create_server(target_port, serious)
	if err != OK:
		return err
	is_webrtc_session = false
	current_room_is_public = is_public
	current_room_title = room_title.strip_edges()
	current_room_code = gen_code
	_sync_room_to_dispatcher(true, current_room_title)
	_start_upnp_port_mapping(active_port)
	_log_net(1, "online_room_created", {"code": current_room_code, "public": is_public, "title": current_room_title, "port": active_port, "transport": "enet", "is_serious": is_serious_match})
	emit_signal("lobby_updated", players)
	return OK

func _start_upnp_port_mapping(port: int) -> void:
	if port <= 0:
		return
	if _upnp_thread != null:
		if _upnp_thread.is_alive():
			return
		if _upnp_thread.is_started():
			_upnp_thread.wait_to_finish()
		_upnp_thread = null
	_upnp_generation += 1
	var gen := _upnp_generation
	_upnp_thread = Thread.new()
	var err := _upnp_thread.start(_upnp_worker.bind(port, gen))
	if err != OK:
		_upnp_thread = null
		_log_net(2, "upnp_thread_start_failed", {"port": port, "err": err})

func _upnp_worker(port: int, gen: int) -> void:
	var upnp := UPNP.new()
	var discover_res: int = upnp.discover(2000, 2, "InternetGatewayDevice")
	var map_res: int = -1
	var ext_ip: String = ""
	if discover_res == UPNP.UPNP_RESULT_SUCCESS:
		map_res = upnp.add_port_mapping(port, port, "obi94_fpv", "UDP")
		if map_res == UPNP.UPNP_RESULT_SUCCESS:
			ext_ip = upnp.query_external_address()
	call_deferred("_on_upnp_finished", gen, port, discover_res, map_res, ext_ip, upnp)

func _on_upnp_finished(gen: int, port: int, discover_res: int, map_res: int, ext_ip: String, upnp: UPNP) -> void:
	if _upnp_thread != null and not _upnp_thread.is_alive():
		if _upnp_thread.is_started():
			_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if gen != _upnp_generation or not is_host or not is_network_active:
		if map_res == UPNP.UPNP_RESULT_SUCCESS and upnp != null:
			_remove_upnp_mapping_async(upnp, port)
		return
	if discover_res != UPNP.UPNP_RESULT_SUCCESS:
		_log_net(2, "upnp_discover_failed", {"port": port, "res": discover_res})
		return
	if map_res != UPNP.UPNP_RESULT_SUCCESS:
		_log_net(2, "upnp_map_failed", {"port": port, "res": map_res})
		return
	_upnp_instance = upnp
	_upnp_mapped_port = port
	_log_net(1, "upnp_mapped", {"port": port, "external_ip": ext_ip})
	if not ext_ip.is_empty() and ext_ip.is_valid_ip_address() and dispatcher != null and dispatcher.external_ip.is_empty():
		dispatcher.external_ip = ext_ip
		if dispatcher.external_port <= 0:
			dispatcher.external_port = port
		_sync_room_to_dispatcher(false)

func _remove_upnp_mapping_async(upnp: UPNP, port: int) -> void:
	if upnp == null or port <= 0:
		return
	if _upnp_cleanup_thread != null:
		if _upnp_cleanup_thread.is_alive():
			return
		if _upnp_cleanup_thread.is_started():
			_upnp_cleanup_thread.wait_to_finish()
		_upnp_cleanup_thread = null
	_upnp_cleanup_thread = Thread.new()
	var err := _upnp_cleanup_thread.start(func() -> void:
		var del_res := upnp.delete_port_mapping(port, "UDP")
		call_deferred("_on_upnp_cleanup_finished", port, del_res)
	)
	if err != OK:
		_upnp_cleanup_thread = null

func _on_upnp_cleanup_finished(port: int, del_res: int) -> void:
	if _upnp_cleanup_thread != null and not _upnp_cleanup_thread.is_alive():
		if _upnp_cleanup_thread.is_started():
			_upnp_cleanup_thread.wait_to_finish()
		_upnp_cleanup_thread = null
	_log_net(1, "upnp_unmapped", {"port": port, "res": del_res})

func _on_udp_punch_requested(from_cid: String, client_ip: String, client_port: int, room_code: String) -> void:
	if not is_host or not is_network_active or not (_peer is ENetMultiplayerPeer):
		return
	if not room_code.is_empty() and room_code != current_room_code:
		return
	if client_port <= 0 or not client_ip.is_valid_ip_address():
		return
	var enet_conn: ENetConnection = (_peer as ENetMultiplayerPeer).get_host()
	if enet_conn != null:
		enet_conn.socket_send(client_ip, client_port, PackedByteArray([0x4F, 0x42, 0x49, 0x50]))
	_active_punch_targets.append({"ip": client_ip, "port": client_port, "left": 5, "timer": 0.15})
	_log_net(1, "udp_punch_host_sent", {"from_cid": from_cid, "ip": client_ip, "port": client_port, "code": current_room_code})

func _tick_host_nat_and_punch(delta: float) -> void:
	if not (_peer is ENetMultiplayerPeer):
		return
	var enet_conn: ENetConnection = (_peer as ENetMultiplayerPeer).get_host()
	if enet_conn == null:
		return
	if not _active_punch_targets.is_empty():
		var punch_pkt := PackedByteArray([0x4F, 0x42, 0x49, 0x50])
		for i in range(_active_punch_targets.size() - 1, -1, -1):
			var item: Dictionary = _active_punch_targets[i]
			item["timer"] = float(item.get("timer", 0.0)) - delta
			if float(item["timer"]) <= 0.0:
				enet_conn.socket_send(str(item["ip"]), int(item["port"]), punch_pkt)
				item["left"] = int(item.get("left", 0)) - 1
				item["timer"] = 0.15
				if int(item["left"]) <= 0:
					_active_punch_targets.remove_at(i)
	if not is_game_started and dispatcher != null and not dispatcher.external_ip.is_empty():
		_nat_keepalive_timer += delta
		if _nat_keepalive_timer >= 15.0:
			_nat_keepalive_timer = 0.0
			if _nat_keepalive_stun_ip.is_empty():
				_nat_keepalive_stun_ip = IP.resolve_hostname("stun.l.google.com", IP.TYPE_IPV4)
				if _nat_keepalive_stun_ip.is_empty() or not _nat_keepalive_stun_ip.is_valid_ip_address():
					_nat_keepalive_stun_ip = "74.125.250.129"
			enet_conn.socket_send(_nat_keepalive_stun_ip, 19302, PackedByteArray([0x4F, 0x42, 0x49, 0x4B]))

func _build_candidate_ips(room_dict: Dictionary) -> Array[String]:
	var cands: Array[String] = []
	var my_ips := get_local_ip_list()
	var my_prefixes: Array[String] = []
	for mip in my_ips:
		var mp := mip.split(".")
		if mp.size() == 4:
			my_prefixes.append("%s.%s.%s." % [mp[0], mp[1], mp[2]])

	# 1. Прямой адрес отправителя UDP-пакета из локальной сети / Wi-Fi
	var lan_sender: String = str(room_dict.get("lan_sender_ip", "")).strip_edges()
	if not lan_sender.is_empty() and lan_sender.is_valid_ip_address():
		cands.append(lan_sender)

	# 2. Разбираем список локальных IP хоста (передаются через запятую в host_ip)
	var raw_host_ips: String = str(room_dict.get("host_ip", "")).strip_edges()
	var host_ip_list: Array[String] = []
	for part in raw_host_ips.split(","):
		var clean_p := part.strip_edges()
		if not clean_p.is_empty() and clean_p.is_valid_ip_address() and not host_ip_list.has(clean_p):
			host_ip_list.append(clean_p)

	# Если хост запущен на этом же ПК (все локальные IP совпадают) — приоритет 127.0.0.1
	var same_machine := (not my_ips.is_empty() and not host_ip_list.is_empty())
	for hip in host_ip_list:
		if hip != "127.0.0.1" and not my_ips.has(hip):
			same_machine = false
			break
	if same_machine:
		cands.append("127.0.0.1")

	# 3. IP хоста из той же Wi-Fi / LAN подсети (например 192.168.1.*)
	for hip in host_ip_list:
		for pref in my_prefixes:
			if hip.begins_with(pref) and not cands.has(hip):
				cands.append(hip)

	# 4. Любые домашние LAN IP (192.168.* / 10.*) вперёд VPN
	for hip in host_ip_list:
		if (hip.begins_with("192.168.") or hip.begins_with("10.")) and not cands.has(hip):
			cands.append(hip)

	# 5. Остальные IP из списка хоста (включая 26.* Radmin VPN)
	for hip in host_ip_list:
		if not cands.has(hip):
			cands.append(hip)

	# 6. Внешний STUN IP (для подключения через интернет)
	var ext_ip: String = str(room_dict.get("external_ip", "")).strip_edges()
	if not ext_ip.is_empty() and ext_ip.is_valid_ip_address() and not cands.has(ext_ip):
		cands.append(ext_ip)

	if cands.is_empty():
		cands.append("127.0.0.1")
	return cands

func _get_local_subnet_prefixes() -> Array[String]:
	var prefixes: Array[String] = []
	for mip in get_local_ip_list():
		var mp := mip.split(".")
		if mp.size() == 4:
			var pref := "%s.%s.%s." % [mp[0], mp[1], mp[2]]
			if not prefixes.has(pref):
				prefixes.append(pref)
	return prefixes

func _is_same_subnet_ip(ip: String, prefixes: Array[String]) -> bool:
	for pref in prefixes:
		if ip.begins_with(pref):
			return true
	return false

func _candidate_timeout_sec(ip: String, is_handover: bool = false, prefixes: Array[String] = []) -> float:
	if ip == "127.0.0.1":
		return 0.5 if is_handover else 0.6
	var local_prefixes := prefixes if not prefixes.is_empty() else _get_local_subnet_prefixes()
	if _is_same_subnet_ip(ip, local_prefixes):
		# Прямой LAN / та же подсеть отвечает за единицы миллисекунд
		return 0.7 if is_handover else 0.9
	if ip.begins_with("26."):
		# Radmin VPN
		return 1.0 if is_handover else 1.3
	if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
		# Чужая подсеть или виртуальный адаптер (Docker/VMware) — быстро пропускаем
		return 0.5 if is_handover else 0.65
	# Внешний STUN IP
	return 2.2 if is_handover else 3.0

func _is_private_or_vpn_ip(ip: String) -> bool:
	return ip == "127.0.0.1" or ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172.") or ip.begins_with("26.")

func _build_candidate_entries(room_dict: Dictionary) -> Array[Dictionary]:
	var host_port: int = int(room_dict.get("host_port", PORT))
	var ext_ip: String = str(room_dict.get("external_ip", "")).strip_edges()
	var ext_port: int = int(room_dict.get("external_port", 0))
	if ext_port <= 0:
		ext_port = host_port
	var raw_ips := _build_candidate_ips(room_dict)
	var entries: Array[Dictionary] = []
	for ip_item in raw_ips:
		var is_ext := (ip_item == ext_ip and not _is_private_or_vpn_ip(ip_item))
		entries.append({
			"ip": ip_item,
			"port": ext_port if is_ext else host_port,
			"is_external": is_ext
		})
	return entries

func _prepare_client_udp_punch(ext_ip: String, ext_port: int, room_code: String, owner_cid: String) -> int:
	if dispatcher == null or not dispatcher.has_method("query_google_stun_bound"):
		return 0
	var stun_res: Dictionary = dispatcher.query_google_stun_bound(0, 300)
	var local_port: int = int(stun_res.get("local_port", 0))
	if not bool(stun_res.get("ok", false)) or local_port <= 0:
		return 0
	var my_ext_ip: String = str(stun_res.get("ip", ""))
	var my_ext_port: int = int(stun_res.get("port", 0))
	if my_ext_port > 0 and my_ext_ip.is_valid_ip_address() and dispatcher.has_method("send_udp_punch_signal"):
		dispatcher.send_udp_punch_signal(owner_cid, room_code, my_ext_ip, my_ext_port)
	# Открываем локальный NAT-маппинг на ext_ip:ext_port с того же local_port перед стартом ENet
	var udp := PacketPeerUDP.new()
	if udp.bind(local_port) == OK:
		if udp.set_dest_address(ext_ip, ext_port) == OK:
			var pkt := PackedByteArray([0x4F, 0x42, 0x49, 0x50])
			udp.put_packet(pkt)
			udp.put_packet(pkt)
		udp.close()
	_log_net(1, "udp_punch_client_sent", {"code": room_code, "target_ip": ext_ip, "target_port": ext_port, "local_port": local_port, "my_ext_port": my_ext_port})
	return local_port

func get_join_attempt_timeout_sec(is_handover: bool = false) -> float:
	if is_webrtc_session:
		return 22.0
	var prefixes := _get_local_subnet_prefixes()
	var total: float = maxf(_join_retry_timer, 0.7)
	for cand in _join_candidates:
		total += _candidate_timeout_sec(str(cand.get("ip", "")), is_handover, prefixes)
	return maxf(total + 0.8, 3.0 if is_handover else 6.0)

func _advance_join_candidate() -> bool:
	var prefixes := _get_local_subnet_prefixes()
	while not _join_candidates.is_empty():
		var cand: Dictionary = _join_candidates.pop_front()
		var next_ip: String = str(cand.get("ip", ""))
		var next_port: int = int(cand.get("port", _join_candidate_port))
		var is_ext: bool = bool(cand.get("is_external", false))
		var saved_code := current_room_code
		var saved_cands := _join_candidates.duplicate()
		var saved_port := _join_candidate_port
		var saved_owner := _join_target_owner_cid
		var saved_handover := _join_is_handover
		var saved_serious := is_serious_match
		var local_port: int = 0
		if is_ext:
			local_port = _prepare_client_udp_punch(next_ip, next_port, saved_code, saved_owner)
		_log_net(2, "join_candidate_retry", {"code": saved_code, "next_ip": next_ip, "port": next_port, "local_port": local_port, "remaining": saved_cands.size()})
		var err := join_server(next_ip, next_port, local_port)
		current_room_code = saved_code
		_join_candidates = saved_cands
		_join_candidate_port = saved_port
		_join_target_owner_cid = saved_owner
		_join_is_handover = saved_handover
		is_serious_match = saved_serious
		if err == OK:
			_join_retry_timer = _candidate_timeout_sec(next_ip, saved_handover, prefixes)
			return true
	return false

func join_online_target(room_dict: Dictionary) -> Error:
	var play_m: int = int(room_dict.get("play_mode", int(GameRules.play_mode)))
	var game_m: int = int(room_dict.get("game_mode", int(GameRules.current_mode)))
	var target_serious: bool = is_room_serious(room_dict) and GameRules.is_serious_allowed_for_mode(play_m as GameRules.PlayMode)
	GameRules.play_mode = play_m as GameRules.PlayMode
	GameRules.current_mode = game_m as GameRules.GameMode
	var target_code := str(room_dict.get("code", ""))
	if str(room_dict.get("transport", "enet")).to_lower() == "webrtc":
		var rtc_err := _join_webrtc_room(room_dict, target_code)
		if rtc_err == OK:
			is_serious_match = target_serious
		return rtc_err
	var target_port: int = int(room_dict.get("host_port", PORT))
	var owner_cid: String = str(room_dict.get("owner_cid", ""))
	if owner_cid.is_empty():
		owner_cid = str(room_dict.get("host_client_id", ""))
	var is_handover := bool(room_dict.get("is_host_handover", false))
	var cands := _build_candidate_entries(room_dict)
	var first_cand: Dictionary = cands.pop_front() if not cands.is_empty() else {"ip": "127.0.0.1", "port": target_port, "is_external": false}
	var first_ip: String = str(first_cand.get("ip", "127.0.0.1"))
	var first_port: int = int(first_cand.get("port", target_port))
	var local_port: int = 0
	if bool(first_cand.get("is_external", false)):
		local_port = _prepare_client_udp_punch(first_ip, first_port, target_code, owner_cid)
	_log_net(1, "join_online_target", {"code": target_code, "first_ip": first_ip, "port": first_port, "local_port": local_port, "fallback_candidates": cands.size(), "is_serious": target_serious})
	var err := join_server(first_ip, first_port, local_port)
	current_room_code = target_code
	is_serious_match = target_serious
	_join_candidates = cands
	_join_candidate_port = target_port
	_join_target_owner_cid = owner_cid
	_join_is_handover = is_handover
	_join_retry_timer = _candidate_timeout_sec(first_ip, is_handover)
	return err

static func is_serious_mode_key(mode_key: String) -> bool:
	return mode_key.ends_with(":serious")

static func base_mode_key(mode_key: String) -> String:
	return mode_key.trim_suffix(":serious") if mode_key.ends_with(":serious") else mode_key

static func make_mode_key(base_key: String, serious: bool) -> String:
	var clean := base_mode_key(base_key)
	return (clean + ":serious") if serious else clean

static func is_room_serious(room_dict: Dictionary) -> bool:
	var raw_key: String = str(room_dict.get("mode_key", ""))
	if base_mode_key(raw_key) == "free_flight":
		return false
	if room_dict.has("play_mode") and int(room_dict.get("play_mode", 0)) == int(GameRules.PlayMode.FREE_FLIGHT):
		return false
	return bool(room_dict.get("is_serious", false)) or is_serious_mode_key(raw_key)

func _get_current_mode_key_and_title() -> Dictionary:
	if GameRules.is_free_flight():
		return {"key": "free_flight", "title": "Free Flight (up to 8)", "max_p": MAX_PLAYERS}
	if GameRules.is_freeze_tag():
		return {"key": "freeze_tag", "title": "Freeze Tag (up to 4v4)", "max_p": MAX_PLAYERS}
	if GameRules.is_duel():
		return {"key": "duel_1v1", "title": "1v1 (Duel)", "max_p": 2}
	match GameRules.current_mode:
		GameRules.GameMode.MODE_1V1:
			return {"key": "football_1v1", "title": "1v1 (Football)", "max_p": 2}
		GameRules.GameMode.MODE_2V2:
			return {"key": "football_2v2", "title": "2v2 (Football)", "max_p": 4}
		_:
			return {"key": "football_4v4", "title": "4v4 (Football)", "max_p": 8}

func _sync_room_to_dispatcher(is_new: bool = false, custom_title: String = "") -> void:
	if not is_host or current_room_code.is_empty() or dispatcher == null:
		return
	var m_info := _get_current_mode_key_and_title()
	var all_ips := get_local_ip_list()
	var best_ip := get_best_vpn_ip()
	var combined_ips: Array[String] = []
	for ip_item in all_ips:
		if ip_item.begins_with("192.168.") or ip_item.begins_with("10."):
			if not combined_ips.has(ip_item):
				combined_ips.append(ip_item)
	if not best_ip.is_empty() and not combined_ips.has(best_ip):
		combined_ips.append(best_ip)
	for ip_item in all_ips:
		if not combined_ips.has(ip_item):
			combined_ips.append(ip_item)
	if combined_ips.is_empty():
		combined_ips.append("127.0.0.1")
	var host_ips_str := ",".join(combined_ips)

	var r_name := custom_title.strip_edges() if not custom_title.strip_edges().is_empty() else current_room_title
	if r_name.is_empty():
		r_name = "Arena %s" % my_player_name
	var effective_serious: bool = is_serious_match and GameRules.is_serious_allowed_for_mode()
	var payload := {
		"code": current_room_code,
		"room_name": r_name,
		"host_name": my_player_name,
		"host_ip": host_ips_str,
		"host_port": active_port,
		"mode_key": make_mode_key(str(m_info["key"]), effective_serious),
		"mode_title": m_info["title"],
		"is_serious": effective_serious,
		"play_mode": int(GameRules.play_mode),
		"game_mode": int(GameRules.current_mode),
		"map_name": current_map_name,
		"players": players.size(),
		"max_players": int(m_info["max_p"]),
		"is_public": current_room_is_public,
		"is_started": false if GameRules.is_free_flight() else is_game_started,
		"transport": "webrtc" if is_webrtc_session else "enet"
	}
	if is_new:
		dispatcher.register_hosted_room(payload)
	else:
		dispatcher.update_hosted_room(payload)

func _join_webrtc_room(room_dict: Dictionary, target_code: String) -> Error:
	if dispatcher == null or not WebRTCTransportScript.is_available():
		return ERR_UNAVAILABLE
	disconnect_from_game()
	last_disconnect_was_host_leave = false
	var owner_cid: String = str(room_dict.get("owner_cid", ""))
	if owner_cid.is_empty():
		owner_cid = str(room_dict.get("host_client_id", ""))
	var rtc := WebRTCTransportScript.new()
	rtc.name = "WebRTCTransport"
	add_child(rtc)
	var err: Error = rtc.start_client(dispatcher, owner_cid, target_code)
	if err != OK:
		rtc.stop()
		rtc.queue_free()
		return err
	rtc.handshake_failed.connect(_on_webrtc_handshake_failed)
	_webrtc_transport = rtc
	is_webrtc_session = true
	_peer = rtc.peer
	active_port = 0
	current_room_code = target_code
	var mp = _get_mp()
	if mp:
		mp.multiplayer_peer = _peer
		if not mp.connected_to_server.is_connected(_on_connected_to_server):
			mp.connected_to_server.connect(_on_connected_to_server)
		if not mp.connection_failed.is_connected(_on_connection_failed):
			mp.connection_failed.connect(_on_connection_failed)
		if not mp.server_disconnected.is_connected(_on_server_disconnected):
			mp.server_disconnected.connect(_on_server_disconnected)
	is_host = false
	is_network_active = true
	is_game_started = false
	dispatcher.set_webrtc_signal_polling(true, false)
	_log_net(1, "join_webrtc_started", {"code": target_code, "owner_cid": owner_cid})
	return OK

func has_active_webrtc_connection(peer_id: int = -1) -> bool:
	if not is_webrtc_session or _webrtc_transport == null or not is_instance_valid(_webrtc_transport):
		return false
	if _webrtc_transport.has_method("has_connected_peer"):
		return _webrtc_transport.has_connected_peer(peer_id)
	return false

func get_connected_webrtc_peers() -> Array[int]:
	if not is_webrtc_session or _webrtc_transport == null or not is_instance_valid(_webrtc_transport):
		return []
	if _webrtc_transport.has_method("get_connected_peer_ids"):
		return _webrtc_transport.get_connected_peer_ids()
	return []

func is_using_turn_relay() -> bool:
	if not is_webrtc_session or _webrtc_transport == null or not is_instance_valid(_webrtc_transport):
		return false
	if _webrtc_transport.has_method("is_using_turn_relay"):
		return _webrtc_transport.is_using_turn_relay()
	return false

func _get_football_ball() -> Node:
	if is_instance_valid(_ball_cache) and _ball_cache.is_inside_tree():
		return _ball_cache
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	if tree.current_scene != null:
		_ball_cache = tree.current_scene.find_child("FootballBall", true, false)
	if not is_instance_valid(_ball_cache):
		_ball_cache = tree.root.find_child("FootballBall", true, false)
	return _ball_cache

func _on_webrtc_handshake_failed(reason: String) -> void:
	if not is_network_active or is_host or not is_webrtc_session:
		return
	var turn_reason: String = ""
	if _webrtc_transport != null and "last_turn_error_reason" in _webrtc_transport:
		turn_reason = str(_webrtc_transport.last_turn_error_reason)
	var had_turn: bool = _webrtc_transport != null and _webrtc_transport.has_method("has_usable_turn") and _webrtc_transport.has_usable_turn()
	var got_answer: bool = _webrtc_transport != null and _webrtc_transport.has_method("has_got_remote_answer") and _webrtc_transport.has_got_remote_answer()
	var vpn_info: Dictionary = detect_active_vpn(true)
	var vpn_active: bool = bool(vpn_info.get("active", false))
	_log_net(2, "webrtc_handshake_failed", {"reason": reason, "turn_reason": turn_reason, "had_turn": had_turn, "got_answer": got_answer, "vpn_active": vpn_active, "vpn_adapters": vpn_info.get("adapters", []), "code": current_room_code})
	disconnect_from_game()
	if not got_answer:
		emit_signal("connection_failed", I18nScript.t("Host did not respond to the WebRTC request (signaling timeout).\nMake sure the room is still open and both players are connected to the cloud. If a VPN is enabled, try turning it off."))
	elif not had_turn:
		if vpn_active:
			emit_signal("connection_failed", I18nScript.t("Could not establish a direct P2P connection (strict NAT or active VPN: %s).\nDisable VPN on both players' devices and try again (or use Wi-Fi / Radmin VPN).") % str(vpn_info.get("summary", "")))
		else:
			emit_signal("connection_failed", I18nScript.t("Could not establish a direct P2P connection (strict NAT or active VPN).\nDisable VPN (WireGuard, WARP, OpenVPN, etc.) on both players' devices and try again, or use Wi-Fi / Radmin VPN."))
	else:
		emit_signal("connection_failed", I18nScript.t("Could not connect to the server (WebRTC).\nIf a VPN is enabled, disable it and try again."))

func join_server(ip: String, port: int = PORT, local_port: int = 0) -> Error:
	disconnect_from_game()
	last_disconnect_was_host_leave = false
	var enet := ENetMultiplayerPeer.new()
	var clean_ip = ip.strip_edges().replace("http://", "").replace("https://", "").replace("/", "")
	if clean_ip.contains(":"):
		var parts = clean_ip.split(":")
		clean_ip = parts[0].strip_edges()
		if parts.size() > 1 and parts[1].is_valid_int():
			port = parts[1].to_int()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"

	var err = enet.create_client(clean_ip, port, 0, 0, 0, local_port)
	if err != OK:
		push_error("[NetworkManager] Failed to create client to %s:%d: %d" % [clean_ip, port, err])
		_log_net(3, "join_server_failed", {"ip": clean_ip, "port": port, "err": err})
		return err
	_log_net(1, "join_server_started", {"ip": clean_ip, "port": port})
	_peer = enet
	active_port = port

	var mp = _get_mp()
	if mp:
		mp.multiplayer_peer = _peer
		if not mp.connected_to_server.is_connected(_on_connected_to_server):
			mp.connected_to_server.connect(_on_connected_to_server)
		if not mp.connection_failed.is_connected(_on_connection_failed):
			mp.connection_failed.connect(_on_connection_failed)
		if not mp.server_disconnected.is_connected(_on_server_disconnected):
			mp.server_disconnected.connect(_on_server_disconnected)

	is_host = false
	is_network_active = true
	is_game_started = false
	return OK

func disconnect_from_game() -> void:
	if is_host and is_network_active and is_game_started and GameRules.current_phase != GameRules.MatchPhase.ENDED:
		_notify_clients_host_leaving_match()
	var was_network_session: bool = is_network_active or _peer != null
	if was_network_session:
		_log_net(1, "disconnected", {"was_host": is_host, "room_code": current_room_code, "was_started": is_game_started})
	is_game_started = false
	_upnp_generation += 1
	if _upnp_mapped_port > 0 and _upnp_instance != null:
		var u := _upnp_instance
		var p := _upnp_mapped_port
		_upnp_instance = null
		_upnp_mapped_port = 0
		_remove_upnp_mapping_async(u, p)
	_active_punch_targets.clear()
	if is_host and dispatcher != null and not current_room_code.is_empty():
		dispatcher.unregister_hosted_room(current_room_code)
	if is_webrtc_session and dispatcher != null:
		dispatcher.set_webrtc_signal_polling(false, false)
	if _webrtc_transport != null:
		if _webrtc_transport.has_method("stop"):
			_webrtc_transport.stop()
		_webrtc_transport.queue_free()
		_webrtc_transport = null
	is_webrtc_session = false
	current_room_code = ""
	current_room_title = ""
	_join_candidates.clear()
	_join_target_owner_cid = ""
	if _peer:
		var mp = _get_mp()
		if mp and mp.multiplayer_peer == _peer:
			if mp.peer_connected.is_connected(_on_peer_connected):
				mp.peer_connected.disconnect(_on_peer_connected)
			if mp.peer_disconnected.is_connected(_on_peer_disconnected):
				mp.peer_disconnected.disconnect(_on_peer_disconnected)
			if mp.connected_to_server.is_connected(_on_connected_to_server):
				mp.connected_to_server.disconnect(_on_connected_to_server)
			if mp.connection_failed.is_connected(_on_connection_failed):
				mp.connection_failed.disconnect(_on_connection_failed)
			if mp.server_disconnected.is_connected(_on_server_disconnected):
				mp.server_disconnected.disconnect(_on_server_disconnected)
			mp.multiplayer_peer = null
		_peer.close()
		_peer = null

	is_host = false
	is_network_active = false
	is_game_started = false
	bots_enabled = false
	is_serious_match = false
	free_flight_god_mode = true
	_host_leaving_match_notified = false
	player_touch_radius = GameRules.PLAYER_TOUCH_RADIUS_DEFAULT
	duel_slowdown_max_pct = GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
	duel_slowdown_ramp_sec = GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT
	duel_respawn_delay_sec = GameRules.DUEL_RESPAWN_DELAY_DEFAULT
	freeze_rounds = GameRules.FREEZE_ROUNDS_DEFAULT
	freeze_round_time_sec = GameRules.FREEZE_ROUND_TIME_DEFAULT
	freeze_unfreeze_sec = GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
	freeze_respawn_enabled = GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT
	freeze_respawn_sec = GameRules.FREEZE_RESPAWN_SEC_DEFAULT
	_reset_freeze_runtime_state(true)
	if was_network_session:
		GameRules.player_touch_radius = GameRules.PLAYER_TOUCH_RADIUS_DEFAULT
		GameRules.duel_respawn_delay_sec = GameRules.DUEL_RESPAWN_DELAY_DEFAULT
	players.clear()
	_disconnected_players.clear()
	player_cards.clear()
	peer_pings.clear()
	_ping_pending.clear()
	_ping_seq = 0
	_ping_probe_acc = 0.0
	_ping_dirty = false
	_ping_broadcast_delay = 0.0
	peer_avatar_hashes.clear()
	_peer_avatar_bytes.clear()
	_pending_avatar_requests.clear()
	_ball_cache = null
	_ball_sync_seq = 0
	_last_rx_ball_seq = 0
	current_map_json = ""
	_chat_log.clear()
	_map_ready.clear()
	_flight_ok.clear()
	if match_manager and is_instance_valid(match_manager):
		match_manager.queue_free()
		match_manager = null
	my_peer_id = 1
	if is_inside_tree() and has_node("/root/DroneStateSync"):
		get_node("/root/DroneStateSync").clear_all_drones()
	if is_inside_tree() and has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").reset_match()

func _on_connected_to_server() -> void:
	_join_candidates.clear()
	last_disconnect_was_host_leave = false
	if is_webrtc_session and dispatcher != null:
		dispatcher.set_webrtc_signal_polling(false, false)
	if _migration_client_wait_timer > 0.0:
		_migration_client_wait_timer = 0.0
		_was_old_host_before_migration = false
	my_peer_id = multiplayer.get_unique_id()
	peer_pings.clear()
	peer_pings[1] = 0
	peer_avatar_hashes.clear()
	_peer_avatar_bytes.clear()
	_pending_avatar_requests.clear()
	_ball_cache = null
	_ball_sync_seq = 0
	_last_rx_ball_seq = 0
	AvatarServiceScript.ensure_local_loaded()
	var local_av_hash: String = AvatarServiceScript.get_local_hash()
	if not local_av_hash.is_empty():
		peer_avatar_hashes[my_peer_id] = local_av_hash
	_log_net(1, "connected_to_server", {"peer_id": my_peer_id, "code": current_room_code, "version": GameRules.GAME_VERSION})
	emit_signal("connection_succeeded")
	# Send registration to host with version check (ТЗ 4.6)
	var my_info = {
		"peer_id": my_peer_id,
		"player_name": my_player_name,
		"class_id": my_class_id,
		"avatar_hash": local_av_hash,
		"version": GameRules.GAME_VERSION,
		"team": "orange", # Default client to orange to balance if needed
		"is_ready": false,
		"is_host": false,
		"spawn_index": 0,
		"host_score": dispatcher.get_local_host_score() if dispatcher != null and dispatcher.has_method("get_local_host_score") else 50,
		"host_ip": ",".join(get_local_ip_list()),
		"external_ip": dispatcher.external_ip if dispatcher != null else "",
		"external_port": dispatcher.external_port if dispatcher != null else 0,
		"migration_opt_out": _migration_opt_out
	}
	rpc_id(1, "rpc_register_player", my_info)
	rpc_id(1, "rpc_submit_player_card", build_local_signed_card())

func _on_connection_failed() -> void:
	_log_net(2, "connection_failed", {"migration_wait": _migration_client_wait_timer > 0.0, "code": current_room_code, "remaining_cands": _join_candidates.size()})
	if _migration_client_wait_timer > 0.0:
		_handle_migration_client_fallback()
		return
	if _advance_join_candidate():
		return
	disconnect_from_game()
	emit_signal("connection_failed", I18nScript.t("Failed to connect to server"))

func _on_server_disconnected() -> void:
	if _migration_client_wait_timer > 0.0 or _migration_join_delay_timer > 0.0 or _migration_become_host_timer > 0.0:
		return
	_log_net(2, "server_disconnected", {"phase": int(GameRules.current_phase), "code": current_room_code, "host_leave": last_disconnect_was_host_leave})
	if GameRules.current_phase == GameRules.MatchPhase.ENDED or not last_match_stats.is_empty():
		host_gone = true
		emit_signal("server_disconnected")
		return
	var was_host_leave: bool = last_disconnect_was_host_leave
	disconnect_from_game()
	last_disconnect_was_host_leave = was_host_leave
	emit_signal("server_disconnected")

func _notify_clients_host_leaving_match() -> void:
	if not is_host or _host_leaving_match_notified or not is_inside_tree() or _peer == null:
		return
	_host_leaving_match_notified = true
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		rpc("rpc_host_leaving_match")
		if _peer.has_method("poll"):
			_peer.poll()

@rpc("authority", "call_remote", "reliable")
func rpc_host_leaving_match() -> void:
	last_disconnect_was_host_leave = true

func evaluate_serious_tech_victory_winner(leaving_team: String) -> String:
	if not is_serious_match or not is_game_started or GameRules.current_phase == GameRules.MatchPhase.ENDED:
		return ""
	var remaining_humans: Array = []
	for pid in players:
		var p = players[pid]
		if not p.is_bot:
			remaining_humans.append(p)
	if GameRules.is_duel():
		if remaining_humans.size() == 1:
			var t := str(remaining_humans[0].team)
			return t if not t.is_empty() else "blue"
		return ""
	var blue_humans: int = 0
	var orange_humans: int = 0
	for p in remaining_humans:
		if str(p.team) == "blue":
			blue_humans += 1
		elif str(p.team) == "orange":
			orange_humans += 1
	if leaving_team == "blue" and blue_humans == 0 and orange_humans > 0:
		return "orange"
	if leaving_team == "orange" and orange_humans == 0 and blue_humans > 0:
		return "blue"
	return ""

func _trigger_serious_tech_victory(winner_team: String, leaver_name: String) -> void:
	var b_s: int = 0
	var o_s: int = 0
	if is_inside_tree() and has_node("/root/TeamScoreManager"):
		var ts_tv = get_node("/root/TeamScoreManager")
		b_s = int(ts_tv.blue_score)
		o_s = int(ts_tv.orange_score)
	var clean_leaver: String = leaver_name if not leaver_name.is_empty() else I18nScript.t("Opponent")
	var reason_text: String = ""
	if GameRules.is_duel():
		reason_text = I18nScript.t("Opponent (%s) left the match — you were awarded a technical victory!") % clean_leaver
	else:
		reason_text = I18nScript.t("The entire opposing team left the match — technical victory awarded!")
	_log_net(1, "serious_tech_victory", {"winner": winner_team, "leaver": clean_leaver, "blue": b_s, "orange": o_s})
	notify_system_chat(I18nScript.t("⚡ TECHNICAL VICTORY: %s") % reason_text)
	var stats: Dictionary = {
		"winner": winner_team,
		"blue": b_s,
		"orange": o_s,
		"tech_win": true,
		"end_reason": reason_text,
		"leaver_name": clean_leaver
	}
	end_match(stats)

func _on_peer_connected(id: int) -> void:
	_log_net(0, "peer_connected", {"peer_id": id})

func _on_peer_disconnected(id: int) -> void:
	_peer_net_info.erase(id)
	_ping_pending.erase(id)
	if peer_pings.erase(id):
		pings_updated.emit(peer_pings)
		if is_host:
			_ping_dirty = true
			if _ping_broadcast_delay <= 0.0:
				_ping_broadcast_delay = 0.05
	if peer_avatar_hashes.erase(id):
		_cleanup_unused_avatar_bytes()
		avatars_updated.emit(peer_avatar_hashes)
	if is_webrtc_session and _webrtc_transport != null and _webrtc_transport.has_method("remove_peer"):
		_webrtc_transport.remove_peer(id)
	if is_inside_tree() and has_node("/root/DroneStateSync"):
		get_node("/root/DroneStateSync").unregister_drone(id)
	var known := players.has(id)
	var p_name: String = str(players[id].player_name) if known else ""
	var leaving_was_bot: bool = bool(players[id].is_bot) if known else false
	var leaving_team: String = str(players[id].team) if known else ""
	_log_net(1, "peer_disconnected", {"peer_id": id, "known": known, "name": p_name, "game_started": is_game_started})
	if known:
		# Если матч идёт, сохраняем игрока для возможного реконнекта (ТЗ 4.6)
		if is_game_started:
			_disconnected_players[p_name] = players[id]
		players.erase(id)
		player_cards.erase(id)
		emit_signal("player_left", id)
		emit_signal("lobby_updated", players)
		if is_host:
			if is_game_started and GameRules.is_freeze_tag() and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
				if freeze_tag_manager.has_method("on_player_left"):
					freeze_tag_manager.on_player_left(id)
			elif bots_enabled:
				_fill_lobby_bots()
			_broadcast_lobby()
			_broadcast_player_cards()
			notify_system_chat(I18nScript.t("%s left the game") % p_name)
			if not leaving_was_bot and is_serious_match and is_game_started and GameRules.current_phase != GameRules.MatchPhase.ENDED:
				var tech_winner := evaluate_serious_tech_victory_winner(leaving_team)
				if not tech_winner.is_empty():
					_trigger_serious_tech_victory(tech_winner, p_name)

@rpc("any_peer", "reliable")
func rpc_register_player(data: Dictionary) -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = data.get("peer_id", 0)

	# 1. Проверка версии игры (ТЗ 4.6)
	var client_version = data.get("version", "")
	if client_version != GameRules.GAME_VERSION:
		_log_net(2, "player_rejected_version", {"peer_id": sender_id, "client_ver": client_version, "host_ver": GameRules.GAME_VERSION})
		var reject_reason = I18nScript.t("Version mismatch: you have v%s, host has v%s. Please install the host's version.") % [client_version, GameRules.GAME_VERSION]
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(sender_id, "rpc_connection_rejected", reject_reason)
		else:
			emit_signal("connection_rejected", reject_reason)
		return

	var p_name = data.get("player_name", "Player")

	# 2. Проверка реконнекта (ТЗ 4.6: игрок, потерявший связь во время матча, возвращается на том же классе)
	if is_game_started and _disconnected_players.has(p_name):
		var saved_info: Resource = _disconnected_players[p_name]
		saved_info.peer_id = sender_id
		players[sender_id] = saved_info
		_disconnected_players.erase(p_name)

		emit_signal("player_registered", sender_id, saved_info)
		emit_signal("player_reconnected", sender_id, saved_info)
		_broadcast_lobby()

		# Шлём реконнектнутому игроку текущее состояние матча
		var current_score = {"blue": 0, "orange": 0}
		var current_time = 0.0
		if is_inside_tree() and has_node("/root/TeamScoreManager"):
			var ts = get_node("/root/TeamScoreManager")
			current_score = {"blue": ts.blue_score, "orange": ts.orange_score}
			current_time = ts.match_time

		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(sender_id, "rpc_match_reconnected", saved_info.to_dict(), current_score, current_time)
			rpc_id(sender_id, "rpc_sync_pings", peer_pings)
			_send_ping_probe_to_peer(sender_id)
			for pid_av in peer_avatar_hashes.keys():
				rpc_id(sender_id, "rpc_sync_avatar_hash", int(pid_av), str(peer_avatar_hashes[pid_av]))
			var reconn_av_hash: String = str(data.get("avatar_hash", "")).strip_edges()
			if reconn_av_hash != str(saved_info.avatar_hash):
				_handle_host_avatar_hash(sender_id, reconn_av_hash)
		_log_net(1, "player_reconnected", {"peer_id": sender_id, "name": p_name})
		notify_system_chat(I18nScript.t("%s reconnected to the match!") % p_name)
		return

	var allow_free_flight_late_join: bool = GameRules.is_free_flight() and not is_serious_match
	if is_game_started and not allow_free_flight_late_join:
		_log_net(2, "player_rejected_started", {"peer_id": sender_id, "name": p_name, "is_serious": is_serious_match})
		var reject_started = I18nScript.t("Cannot join a Serious match already in progress.") if is_serious_match else I18nScript.t("Host has already loaded into the map and is playing")
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(sender_id, "rpc_connection_rejected", reject_started)
		else:
			emit_signal("connection_rejected", reject_started)
		return

	# 3. TZ v0.9 §11 & §14: Проверка возможности подключения (Late join и лимиты)
	var mode_cfg = GameRules.get_mode_cfg(GameRules.current_mode)
	var is_unlimited_8: bool = GameRules.is_free_flight() or GameRules.is_freeze_tag()
	var max_team_size: int = MAX_PER_TEAM if is_unlimited_8 else int(mode_cfg.get("team_size", 2))
	var max_mode_players: int = MAX_PLAYERS if is_unlimited_8 else (max_team_size * 2)

	# Если матч завершён — не пускать (ТЗ v0.9 §11.2)
	if is_game_started and GameRules.current_phase == GameRules.MatchPhase.ENDED:
		var reject_reason = I18nScript.t("Match has already ended.")
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(sender_id, "rpc_connection_rejected", reject_reason)
		else:
			emit_signal("connection_rejected", reject_reason)
		return

	# Проверка переполнения слотов по выбранному режиму (ТЗ v0.9 §11.2)
	if players.size() >= max_mode_players:
		_log_net(2, "player_rejected_full", {"peer_id": sender_id, "name": p_name, "players": players.size(), "max": max_mode_players})
		var reject_reason = I18nScript.t("Match is full — no free slots left")
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(sender_id, "rpc_connection_rejected", reject_reason)
		else:
			emit_signal("connection_rejected", reject_reason)
		return

	# 4. Регистрация нового игрока (включая late join при наличии мест)
	var reg_av_hash: String = str(data.get("avatar_hash", "")).strip_edges()
	var info = PlayerInfoScript.from_dict(data)
	info.peer_id = sender_id
	info.is_host = false
	if not reg_av_hash.is_empty() and _peer_avatar_bytes.has(reg_av_hash):
		info.avatar_hash = reg_av_hash
		peer_avatar_hashes[sender_id] = reg_av_hash
	else:
		info.avatar_hash = ""
	var remote_ip := ""
	if _peer is ENetMultiplayerPeer:
		var pkt_peer := (_peer as ENetMultiplayerPeer).get_peer(sender_id)
		if pkt_peer != null:
			remote_ip = pkt_peer.get_remote_address()
	_peer_net_info[sender_id] = {
		"host_ip": str(data.get("host_ip", "")),
		"external_ip": str(data.get("external_ip", "")),
		"external_port": int(data.get("external_port", 0)),
		"lan_sender_ip": remote_ip,
		"opt_out": bool(data.get("migration_opt_out", false))
	}
	if _migrated_teams_by_name.has(info.player_name):
		info.team = str(_migrated_teams_by_name[info.player_name])

	# Авто-балансировка команд по размеру (ТЗ v0.9 §11.2)
	var counts = get_team_counts()
	var blue_c = counts.get("blue", 0)
	var orange_c = counts.get("orange", 0)

	if is_game_started:
		# Поздний вход: назначаем в команду с меньшим числом игроков
		if blue_c < orange_c:
			info.team = "blue"
		elif orange_c < blue_c:
			info.team = "orange"
		elif blue_c >= max_team_size:
			info.team = "orange"
		elif orange_c >= max_team_size:
			info.team = "blue"
	else:
		# В лобби: если выбранная команда переполнена, перенаправляем в противоположную
		if info.team == "blue" and blue_c >= max_team_size:
			info.team = "orange"
		elif info.team == "orange" and orange_c >= max_team_size:
			info.team = "blue"
		elif info.team == "":
			info.team = "blue" if blue_c <= orange_c else "orange"

	players[sender_id] = info
	_log_net(1, "player_registered", {"peer_id": sender_id, "name": info.player_name, "team": info.team, "remote_ip": remote_ip, "total": players.size()})
	emit_signal("player_registered", sender_id, info)
	if bots_enabled:
		_fill_lobby_bots()
	_broadcast_lobby()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc_id(sender_id, "rpc_sync_match_duration", lobby_match_duration)
		rpc_id(sender_id, "rpc_sync_exploding_ball", exploding_ball_enabled)
		rpc_id(sender_id, "rpc_sync_knockout_ball", knockout_ball_enabled)
		rpc_id(sender_id, "rpc_sync_goal_scoring_mode", goal_scoring_mode)
		rpc_id(sender_id, "rpc_sync_anti_bus_mode", anti_bus_mode)
		rpc_id(sender_id, "rpc_sync_duel_explode_on_touch", duel_explode_on_touch)
		rpc_id(sender_id, "rpc_sync_duel_slowdown_settings", duel_slowdown_max_pct, duel_slowdown_ramp_sec)
		rpc_id(sender_id, "rpc_sync_duel_respawn_delay", duel_respawn_delay_sec)
		rpc_id(sender_id, "rpc_sync_player_touch_radius", player_touch_radius)
		rpc_id(sender_id, "rpc_sync_god_mode", free_flight_god_mode)
		rpc_id(sender_id, "rpc_sync_freeze_lobby_settings", freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
		rpc_id(sender_id, "rpc_sync_player_cards", player_cards)
		rpc_id(sender_id, "rpc_sync_pings", peer_pings)
		_send_ping_probe_to_peer(sender_id)
		for pid_av in peer_avatar_hashes.keys():
			rpc_id(sender_id, "rpc_sync_avatar_hash", int(pid_av), str(peer_avatar_hashes[pid_av]))
		if not info.avatar_hash.is_empty():
			_broadcast_avatar_hash(sender_id, info.avatar_hash, sender_id)
			avatars_updated.emit(peer_avatar_hashes)
		elif not reg_av_hash.is_empty():
			rpc_id(sender_id, "rpc_request_avatar_upload", reg_av_hash)

	if is_game_started:
		if allow_free_flight_late_join:
			info.spawn_index = (players.size() - 1) % MAX_PER_TEAM
			if match_manager and is_instance_valid(match_manager) and match_manager.has_method("register_player"):
				match_manager.register_player(sender_id)
			var assignments: Dictionary = {}
			for pid_k in players:
				assignments[pid_k] = players[pid_k].spawn_index
			if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
				var late_map_json := _build_current_map_json()
				rpc_id(sender_id, "rpc_sync_god_mode", free_flight_god_mode)
				rpc_id(sender_id, "rpc_start_game", assignments, current_map_path, int(GameRules.current_mode), late_map_json, int(GameRules.play_mode), 0.0, 0)
			notify_system_chat(I18nScript.t("%s dropped into free flight!") % info.player_name)
			return
		# Поздний вход: отправляем новому игроку снимок и состояние матча (ТЗ v0.9 §11.3)
		var current_score = {"blue": 0, "orange": 0}
		var current_time = 0.0
		if is_inside_tree() and has_node("/root/TeamScoreManager"):
			var ts = get_node("/root/TeamScoreManager")
			current_score = {"blue": ts.blue_score, "orange": ts.orange_score}
			current_time = ts.match_time

		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(sender_id, "rpc_match_reconnected", info.to_dict(), current_score, current_time)
		notify_system_chat(I18nScript.t("%s joined the match in progress!") % info.player_name)
	else:
		notify_system_chat(I18nScript.t("%s joined the lobby") % info.player_name)
		if players.size() > 1 and _migration_host_wait_timer > 0.0:
			_migration_host_wait_timer = 0.0
		_schedule_auto_host_migration_check()

@rpc("authority", "reliable")
func rpc_connection_rejected(reason: String) -> void:
	_log_net(2, "connection_rejected", {"reason": reason})
	disconnect_from_game()
	emit_signal("connection_rejected", reason)

@rpc("authority", "reliable")
func rpc_match_reconnected(player_data: Dictionary, score_dict: Dictionary, match_time: float) -> void:
	_log_net(1, "match_reconnected_client", {"peer_id": my_peer_id, "match_time": match_time})
	is_game_started = true
	var info = PlayerInfoScript.from_dict(player_data)
	players[my_peer_id] = info
	emit_signal("match_score_synced", score_dict.get("blue", 0), score_dict.get("orange", 0), match_time)
	emit_signal("player_reconnected", my_peer_id, info)


func _broadcast_lobby() -> void:
	if not is_host:
		return
	var serialized: Dictionary = {}
	for pid in players:
		serialized[pid] = players[pid].to_dict()
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		# TZ v0.9 §13.3: включаем режим матча, код комнаты и флаг серьёзной игры в снимок лобби
		rpc("rpc_sync_lobby", serialized, current_map_path, int(GameRules.current_mode), int(GameRules.play_mode), current_room_code, 1 if is_serious_match else 0)
	else:
		emit_signal("lobby_updated", players)
	_sync_room_to_dispatcher(false)

@rpc("authority", "call_local", "reliable")
func rpc_sync_lobby(serialized: Dictionary, map_path: String = "", mode_int: int = -1, play_mode_int: int = -1, room_code_str: String = "", serious_int: int = -1) -> void:
	players.clear()
	for pid_str in serialized:
		var pid = int(pid_str)
		players[pid] = PlayerInfoScript.from_dict(serialized[pid_str])
	if map_path != "":
		current_map_path = map_path
		emit_signal("map_changed", current_map_path)
	# TZ v0.9 §13.3: применяем режим хоста (не перезаписываем если -1 для совместимости)
	if mode_int >= 0:
		GameRules.current_mode = mode_int as GameRules.GameMode
	if play_mode_int >= 0:
		GameRules.play_mode = play_mode_int as GameRules.PlayMode
	if room_code_str != "":
		current_room_code = room_code_str
	if serious_int >= 0:
		is_serious_match = (serious_int == 1) and GameRules.is_serious_allowed_for_mode()
	elif not GameRules.is_serious_allowed_for_mode():
		is_serious_match = false
	if not is_host:
		peer_avatar_hashes.clear()
		for pid_key in players.keys():
			var pid_i: int = int(pid_key)
			var p_obj = players[pid_key]
			var p_av_h: String = str(p_obj.avatar_hash) if "avatar_hash" in p_obj else ""
			if p_av_h.is_empty() and pid_i == my_peer_id:
				p_av_h = AvatarServiceScript.get_local_hash()
			if not p_av_h.is_empty():
				peer_avatar_hashes[pid_i] = p_av_h
		_request_missing_avatar_downloads()
		avatars_updated.emit(peer_avatar_hashes)
	emit_signal("lobby_updated", players)

func request_team(team: String) -> void:
	if not is_network_active or is_game_started:
		return
	if is_host:
		_process_team_change(1, team)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null and my_peer_id != 1:
			rpc_id(1, "rpc_request_team", team)

@rpc("any_peer", "call_local", "reliable")
func rpc_request_team(team: String) -> void:
	if not is_host or is_game_started:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	_process_team_change(sender_id, team)

func request_random_team() -> void:
	if not is_network_active or is_game_started:
		return
	if is_host:
		_process_random_team(1)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null and my_peer_id != 1:
			rpc_id(1, "rpc_request_random_team")

@rpc("any_peer", "call_local", "reliable")
func rpc_request_random_team() -> void:
	if not is_host or is_game_started:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	_process_random_team(sender_id)

func _process_random_team(peer_id: int) -> void:
	if not players.has(peer_id):
		return
	var counts = get_team_counts()
	var max_team_size = MAX_PER_TEAM
	var cur_mode = GameRules.current_mode
	if cur_mode == GameRules.GameMode.MODE_1V1:
		max_team_size = 1
	elif cur_mode == GameRules.GameMode.MODE_2V2:
		max_team_size = 2

	var current_player_team = players[peer_id].team
	var candidates: Array[String] = []
	if counts.get("blue", 0) < max_team_size or current_player_team == "blue":
		candidates.append("blue")
	if counts.get("orange", 0) < max_team_size or current_player_team == "orange":
		candidates.append("orange")

	if candidates.is_empty():
		return

	var chosen: String = candidates[randi() % candidates.size()]
	if candidates.size() > 1:
		chosen = "orange" if current_player_team == "blue" else "blue"

	_process_team_change(peer_id, chosen)

func _process_team_change(peer_id: int, team: String) -> void:
	if not players.has(peer_id):
		return
	var counts = get_team_counts()
	var max_team_size = MAX_PER_TEAM
	var cur_mode = GameRules.current_mode
	if cur_mode == GameRules.GameMode.MODE_1V1:
		max_team_size = 1
	elif cur_mode == GameRules.GameMode.MODE_2V2:
		max_team_size = 2

	if counts.get(team, 0) >= max_team_size and players[peer_id].team != team:
		return
	players[peer_id].team = team
	players[peer_id].is_ready = false # B4: смена команды сбрасывает готовность
	if is_host and bots_enabled:
		_fill_lobby_bots()
	_broadcast_lobby()

func _reset_human_players_ready() -> void:
	for pid in players:
		var p = players[pid]
		if p != null and not p.is_bot:
			p.is_ready = false

func set_lobby_mode(mode: int) -> void:
	if not is_host:
		return
	var new_game_mode := mode as GameRules.GameMode
	var mode_changed: bool = (GameRules.current_mode != new_game_mode)
	GameRules.current_mode = new_game_mode
	if mode_changed:
		_reset_human_players_ready()
	_rebalance_teams_for_mode()
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_mode", mode, int(GameRules.play_mode))
	_broadcast_lobby()

func set_lobby_full_mode(play_mode_int: int, game_mode_int: int) -> void:
	if not is_host:
		return
	var new_play_mode := play_mode_int as GameRules.PlayMode
	var new_game_mode := GameRules.GameMode.MODE_4V4 if (new_play_mode == GameRules.PlayMode.FREE_FLIGHT or new_play_mode == GameRules.PlayMode.FREEZE_TAG) else (game_mode_int as GameRules.GameMode)
	var mode_changed: bool = (GameRules.play_mode != new_play_mode) or (GameRules.current_mode != new_game_mode)
	GameRules.play_mode = new_play_mode
	GameRules.current_mode = new_game_mode
	if mode_changed:
		_reset_human_players_ready()
	if GameRules.is_free_flight():
		bots_enabled = false
		_clear_lobby_bots()
		is_serious_match = false
		_rebalance_teams_for_mode()
	elif GameRules.is_duel():
		bots_enabled = false
		_clear_lobby_bots()
	else:
		_rebalance_teams_for_mode()
		if bots_enabled and not is_serious_match:
			_fill_lobby_bots()
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_mode", int(new_game_mode), play_mode_int)
		if GameRules.is_freeze_tag():
			rpc("rpc_sync_freeze_lobby_settings", freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
	_broadcast_lobby()

func _rebalance_teams_for_mode() -> void:
	var max_team_size: int = int(GameRules.get_mode_cfg(GameRules.current_mode).get("team_size", MAX_PER_TEAM))
	var blue_list: Array = []
	var orange_list: Array = []
	for pid in players:
		var p = players[pid]
		if p.team == "blue":
			blue_list.append(p)
		elif p.team == "orange":
			orange_list.append(p)
	while blue_list.size() > max_team_size and orange_list.size() < max_team_size:
		var p = blue_list.pop_back()
		p.team = "orange"
		orange_list.append(p)
	while orange_list.size() > max_team_size and blue_list.size() < max_team_size:
		var p = orange_list.pop_back()
		p.team = "blue"
		blue_list.append(p)

func kick_player(target_peer_id: int, reason: String = "") -> void:
	if not is_host or not is_network_active or target_peer_id == 1 or target_peer_id <= 0:
		return
	if not players.has(target_peer_id):
		return
	var eff_reason: String = reason if not reason.is_empty() else I18nScript.t("You were kicked from the room by the host.")
	var target_name: String = str(players[target_peer_id].player_name)
	_log_net(1, "kick_player", {"peer_id": target_peer_id, "name": target_name, "reason": eff_reason})
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc_id(target_peer_id, "rpc_kicked_from_lobby", eff_reason)
		mp.multiplayer_peer.disconnect_peer(target_peer_id)
	players.erase(target_peer_id)
	_peer_net_info.erase(target_peer_id)
	_ping_pending.erase(target_peer_id)
	if peer_pings.erase(target_peer_id):
		_broadcast_pings()
	if peer_avatar_hashes.erase(target_peer_id):
		_cleanup_unused_avatar_bytes()
		avatars_updated.emit(peer_avatar_hashes)
	notify_system_chat(I18nScript.t("%s was kicked from the room by the host.") % target_name)
	_broadcast_lobby()

@rpc("authority", "reliable")
func rpc_kicked_from_lobby(reason: String) -> void:
	if is_host:
		return
	_log_net(2, "kicked_from_lobby", {"reason": reason})
	disconnect_from_game()
	emit_signal("connection_rejected", reason)

@rpc("authority", "call_local", "reliable")
func rpc_sync_mode(mode: int, play_mode_int: int = -1) -> void:
	var new_game_mode := mode as GameRules.GameMode
	var new_play_mode := (play_mode_int as GameRules.PlayMode) if play_mode_int >= 0 else GameRules.play_mode
	var mode_changed: bool = (GameRules.current_mode != new_game_mode) or (GameRules.play_mode != new_play_mode)
	GameRules.current_mode = new_game_mode
	if play_mode_int >= 0:
		GameRules.play_mode = new_play_mode
	if mode_changed:
		_reset_human_players_ready()
	emit_signal("lobby_updated", players)

func set_lobby_duration(sec: float) -> void:
	if not is_host:
		return
	lobby_match_duration = sec
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_match_duration", sec)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_match_duration(sec: float) -> void:
	lobby_match_duration = sec
	emit_signal("lobby_updated", players)

func set_lobby_exploding_ball(enabled: bool) -> void:
	if not is_host:
		return
	exploding_ball_enabled = enabled
	GameRules.exploding_ball_enabled = enabled
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_exploding_ball", enabled)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_exploding_ball(enabled: bool) -> void:
	exploding_ball_enabled = enabled
	GameRules.exploding_ball_enabled = enabled
	emit_signal("lobby_updated", players)

func set_lobby_knockout_ball(enabled: bool) -> void:
	if not is_host:
		return
	knockout_ball_enabled = enabled
	GameRules.knockout_ball_enabled = enabled
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_knockout_ball", enabled)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_knockout_ball(enabled: bool) -> void:
	knockout_ball_enabled = enabled
	GameRules.knockout_ball_enabled = enabled
	emit_signal("lobby_updated", players)

func set_lobby_goal_scoring_mode(mode: int) -> void:
	if not is_host:
		return
	var clamped: int = GameRules.clamp_goal_scoring_mode(mode)
	goal_scoring_mode = clamped
	GameRules.goal_scoring_mode = clamped
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_goal_scoring_mode", clamped)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_goal_scoring_mode(mode: int) -> void:
	var clamped: int = GameRules.clamp_goal_scoring_mode(mode)
	goal_scoring_mode = clamped
	GameRules.goal_scoring_mode = clamped
	emit_signal("lobby_updated", players)

func set_lobby_anti_bus_mode(mode: int) -> void:
	if not is_host:
		return
	var clamped: int = GameRules.clamp_anti_bus_mode(mode)
	anti_bus_mode = clamped
	GameRules.anti_bus_mode = clamped
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_anti_bus_mode", clamped)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_anti_bus_mode(mode: int) -> void:
	var clamped: int = GameRules.clamp_anti_bus_mode(mode)
	anti_bus_mode = clamped
	GameRules.anti_bus_mode = clamped
	emit_signal("lobby_updated", players)

func set_lobby_duel_explode_on_touch(enabled: bool) -> void:
	if not is_host:
		return
	duel_explode_on_touch = enabled
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_duel_explode_on_touch", enabled)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_duel_explode_on_touch(enabled: bool) -> void:
	duel_explode_on_touch = enabled
	emit_signal("lobby_updated", players)

func set_lobby_duel_slowdown(max_pct: int, ramp_sec: int) -> void:
	if not is_host:
		return
	var clamped_pct: int = GameRules.clamp_duel_slowdown_max_pct(max_pct)
	var clamped_ramp: int = GameRules.clamp_duel_slowdown_ramp_sec(ramp_sec)
	if duel_slowdown_max_pct == clamped_pct and duel_slowdown_ramp_sec == clamped_ramp:
		return
	duel_slowdown_max_pct = clamped_pct
	duel_slowdown_ramp_sec = clamped_ramp
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_duel_slowdown_settings", clamped_pct, clamped_ramp)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_duel_slowdown_settings(max_pct: int, ramp_sec: int) -> void:
	duel_slowdown_max_pct = GameRules.clamp_duel_slowdown_max_pct(max_pct)
	duel_slowdown_ramp_sec = GameRules.clamp_duel_slowdown_ramp_sec(ramp_sec)
	emit_signal("lobby_updated", players)

func set_lobby_duel_respawn_delay(delay_sec: int) -> void:
	if not is_host:
		return
	var clamped: int = GameRules.clamp_duel_respawn_delay(delay_sec)
	if duel_respawn_delay_sec == clamped and int(GameRules.duel_respawn_delay_sec) == clamped:
		return
	duel_respawn_delay_sec = clamped
	GameRules.duel_respawn_delay_sec = clamped
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_duel_respawn_delay", clamped)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_duel_respawn_delay(delay_sec: int) -> void:
	var clamped: int = GameRules.clamp_duel_respawn_delay(delay_sec)
	duel_respawn_delay_sec = clamped
	GameRules.duel_respawn_delay_sec = clamped
	emit_signal("lobby_updated", players)

func set_lobby_player_touch_radius(radius: float) -> void:
	if not is_host:
		return
	var clamped: float = GameRules.clamp_player_touch_radius(radius)
	if is_equal_approx(player_touch_radius, clamped) and is_equal_approx(GameRules.player_touch_radius, clamped):
		return
	player_touch_radius = clamped
	GameRules.player_touch_radius = clamped
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_player_touch_radius", clamped)
	else:
		emit_signal("lobby_updated", players)

@rpc("authority", "call_local", "reliable")
func rpc_sync_player_touch_radius(radius: float) -> void:
	var clamped: float = GameRules.clamp_player_touch_radius(radius)
	player_touch_radius = clamped
	GameRules.player_touch_radius = clamped
	emit_signal("lobby_updated", players)

func broadcast_exploding_ball_kill(peer_id: int) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_force_explode_carrier", peer_id)

@rpc("authority", "call_local", "reliable")
func rpc_force_explode_carrier(target_pid: int) -> void:
	var tree = get_tree()
	if not tree:
		return
	if target_pid == my_peer_id:
		var drone = tree.root.find_child("PlayerDrone", true, false)
		if drone and drone.has_method("die"):
			drone.die()
	else:
		var proxy_name = "RemoteDrone_%d" % target_pid
		var proxy = tree.root.find_child(proxy_name, true, false)
		if proxy and proxy.has_method("die"):
			proxy.die()

func set_lobby_serious_match(serious: bool) -> void:
	if not is_host or is_game_started:
		return
	if not GameRules.is_serious_allowed_for_mode():
		serious = false
	if is_serious_match == serious:
		return
	is_serious_match = serious
	if is_serious_match:
		bots_enabled = false
		_clear_lobby_bots()
	_broadcast_lobby()
	if is_serious_match:
		notify_system_chat(I18nScript.t("Room type: SERIOUS MATCH (bots disabled, leaving = Leave loss)"))
	else:
		notify_system_chat(I18nScript.t("Room type: CASUAL MATCH"))

func set_lobby_free_flight_god_mode(enabled: bool) -> void:
	if not is_host:
		return
	free_flight_god_mode = enabled
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_god_mode", enabled)
	else:
		free_flight_god_mode_changed.emit(enabled)
	_broadcast_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_sync_god_mode(enabled: bool) -> void:
	free_flight_god_mode = enabled
	free_flight_god_mode_changed.emit(enabled)
	emit_signal("lobby_updated", players)

func set_lobby_bots(enabled: bool) -> void:
	if not is_host:
		return
	if is_serious_match or GameRules.is_free_flight():
		bots_enabled = false
		_clear_lobby_bots()
		_broadcast_lobby()
		return
	bots_enabled = enabled
	if bots_enabled:
		_fill_lobby_bots()
	else:
		_clear_lobby_bots()
	_broadcast_lobby()

func _clear_lobby_bots() -> void:
	var to_remove: Array = []
	for pid in players:
		if players[pid].is_bot:
			to_remove.append(pid)
	for pid in to_remove:
		players.erase(pid)

func _fill_lobby_bots() -> void:
	if is_serious_match:
		_clear_lobby_bots()
		return
	if is_game_started and GameRules.is_freeze_tag() and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		var ph: int = int(freeze_tag_manager.get("phase"))
		if ph == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING or ph == FreezeTagManagerScript.RoundPhase.ROUND_COUNTDOWN:
			return
	_clear_lobby_bots()
	var team_max = MAX_PER_TEAM
	var cur_mode = GameRules.current_mode
	if cur_mode == GameRules.GameMode.MODE_1V1:
		team_max = 1
	elif cur_mode == GameRules.GameMode.MODE_2V2:
		team_max = 2

	var blue_count = 0
	var orange_count = 0
	for pid in players:
		if not players[pid].is_bot:
			if players[pid].team == "blue":
				blue_count += 1
			elif players[pid].team == "orange":
				orange_count += 1

	var bot_idx = 1
	for i in range(team_max - blue_count):
		var bot_id = 9000 + bot_idx
		var b_info = PlayerInfoScript.new()
		b_info.peer_id = bot_id
		b_info.player_name = "Bot %d" % bot_idx
		b_info.team = "blue"
		b_info.is_ready = true
		b_info.is_bot = true
		b_info.class_id = "hybrid"
		players[bot_id] = b_info
		bot_idx += 1

	for i in range(team_max - orange_count):
		var bot_id = 9000 + bot_idx
		var b_info = PlayerInfoScript.new()
		b_info.peer_id = bot_id
		b_info.player_name = "Bot %d" % bot_idx
		b_info.team = "orange"
		b_info.is_ready = true
		b_info.is_bot = true
		b_info.class_id = "hybrid"
		players[bot_id] = b_info
		bot_idx += 1

## Косметический выбор класса (только для UI лобби; в FPV-футболе классы не влияют на геймплей)
func request_class(class_id: String) -> void:
	my_class_id = class_id
	if not is_network_active:
		return
	if is_host:
		if players.has(1):
			players[1].class_id = class_id
			_broadcast_lobby()
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null and my_peer_id != 1:
			rpc_id(1, "rpc_request_class", class_id)

@rpc("any_peer", "call_local", "reliable")
func rpc_request_class(class_id: String) -> void:
	if not is_host or is_game_started:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	if players.has(sender_id):
		players[sender_id].class_id = class_id
		_broadcast_lobby()

func request_set_ready(is_ready: bool) -> void:
	if not is_network_active:
		return
	if is_host:
		if players.has(1):
			players[1].is_ready = is_ready
			_broadcast_lobby()
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null and my_peer_id != 1:
			rpc_id(1, "rpc_set_ready", is_ready)

@rpc("any_peer", "call_local", "reliable")
func rpc_set_ready(is_ready: bool) -> void:
	if not is_host:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	if players.has(sender_id):
		players[sender_id].is_ready = is_ready
		_broadcast_lobby()

func _sanitize_nick(raw: String) -> String:
	var s := raw.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if s.length() > MAX_NICK_LENGTH:
		s = s.substr(0, MAX_NICK_LENGTH)
	return s if not s.is_empty() else "Player"

func request_set_name(p_name: String) -> void:
	my_player_name = _sanitize_nick(p_name)
	if not is_network_active:
		return
	if is_host:
		if players.has(1):
			players[1].player_name = my_player_name
			_broadcast_lobby()
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null and my_peer_id != 1:
			rpc_id(1, "rpc_set_name", my_player_name)

@rpc("any_peer", "call_local", "reliable")
func rpc_set_name(p_name: String) -> void:
	if not is_host:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	if players.has(sender_id):
		players[sender_id].player_name = _sanitize_nick(p_name)
		_broadcast_lobby()

## Устанавливает текущую карту (только хост) и синхронизирует клиентам
func set_current_map(map_path: String) -> void:
	if not is_host:
		return
	current_map_path = map_path
	emit_signal("map_changed", map_path)
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_map", map_path)

@rpc("authority", "call_local", "reliable")
func rpc_sync_map(map_path: String) -> void:
	current_map_path = map_path
	emit_signal("map_changed", map_path)

func set_lobby_map(map_path: String, map_name: String) -> void:
	if not is_host or is_game_started:
		return
	current_map_path = map_path
	current_map_name = map_name
	current_map_json = ""
	_log_net(1, "lobby_map_changed", {"path": map_path, "name": map_name})
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_map_name", map_name)
	_sync_room_to_dispatcher(false)
	emit_signal("lobby_updated", players)

@rpc("authority", "call_local", "reliable")
func rpc_sync_map_name(map_name: String) -> void:
	current_map_name = map_name
	emit_signal("lobby_updated", players)

func _build_current_map_json() -> String:
	if current_map_path.ends_with(".obimap") and FileAccess.file_exists(current_map_path):
		var map_io = preload("res://scripts/maps/custom_map_io.gd")
		if map_io.opt2_is_obi_file(current_map_path):
			var d: Dictionary = map_io.read_map(current_map_path)
			if not d.is_empty():
				for oo in (d.get("objects", []) as Array):
					if oo is Dictionary and (oo as Dictionary).get("v") is PackedFloat32Array:
						var pv: PackedFloat32Array = (oo as Dictionary)["v"]
						var ar: Array = []
						ar.resize(pv.size())
						for ii in range(pv.size()):
							ar[ii] = pv[ii]
						(oo as Dictionary)["v"] = ar
				return JSON.stringify(d)
		else:
			return FileAccess.get_file_as_string(current_map_path)
	if current_map_path.ends_with(".obimap") and not current_map_json.is_empty():
		return current_map_json
	if current_map_path.ends_with(".obimap"):
		_log_net(2, "map_json_missing", {"path": current_map_path})
	return ""

func _schedule_auto_host_migration_check() -> void:
	if not is_host or is_game_started or _peer == null or not is_inside_tree():
		return
	if _migration_host_wait_timer > 0.0 or _migration_close_old_host_timer > 0.0:
		return
	_migration_check_timer = 0.45

func _tick_host_migration(delta: float) -> void:
	if _migration_check_timer > 0.0:
		_migration_check_timer -= delta
		if _migration_check_timer <= 0.0:
			_check_auto_host_migration()

	if _migration_close_old_host_timer > 0.0:
		_migration_close_old_host_timer -= delta
		if _migration_close_old_host_timer <= 0.0:
			disconnect_from_game()

	if _migration_become_host_timer > 0.0:
		_migration_become_host_timer -= delta
		if _migration_become_host_timer <= 0.0:
			_start_migrated_host_server(_pending_migration_bundle, true)

	if _migration_join_delay_timer > 0.0:
		_migration_join_delay_timer -= delta
		if _migration_join_delay_timer <= 0.0:
			var target_room: Dictionary = _pending_migration_bundle.get("new_host_room_dict", {})
			if not target_room.is_empty():
				_migration_client_wait_timer = 3.5
				if join_online_target(target_room) != OK:
					_handle_migration_client_fallback()

	if _migration_client_wait_timer > 0.0:
		if _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_migration_client_wait_timer = 0.0
			_was_old_host_before_migration = false
		else:
			_migration_client_wait_timer -= delta
			if _migration_client_wait_timer <= 0.0:
				_handle_migration_client_fallback()

	if _migration_host_wait_timer > 0.0:
		if players.size() > 1:
			_migration_host_wait_timer = 0.0
		else:
			_migration_host_wait_timer -= delta
			if _migration_host_wait_timer <= 0.0:
				_log_net(2, "host_migration_wait_timeout", {"code": current_room_code})
				var old_room: Dictionary = _pending_migration_bundle.get("old_host_room_dict", {})
				if not old_room.is_empty():
					_migration_opt_out = true
					join_online_target(old_room)

func _check_auto_host_migration() -> void:
	if not is_host or is_game_started or _peer == null or not is_inside_tree() or is_webrtc_session:
		return
	var my_score: int = players[1].host_score if players.has(1) else (dispatcher.get_local_host_score() if dispatcher != null and dispatcher.has_method("get_local_host_score") else 50)
	var best_pid: int = -1
	var best_score: int = my_score + HOST_MIGRATION_MARGIN - 1
	for pid in players:
		if int(pid) == 1:
			continue
		var p = players[pid]
		if p.is_bot or _failed_migration_names.has(p.player_name):
			continue
		var net_d: Dictionary = _peer_net_info.get(pid, {})
		if bool(net_d.get("opt_out", false)):
			continue
		var has_addr := not str(net_d.get("host_ip", "")).is_empty() or not str(net_d.get("lan_sender_ip", "")).is_empty() or not str(net_d.get("external_ip", "")).is_empty()
		if not has_addr:
			continue
		if p.host_score > best_score:
			best_score = p.host_score
			best_pid = int(pid)

	if best_pid <= 1 or not players.has(best_pid):
		return

	var best_p = players[best_pid]
	var net_info: Dictionary = _peer_net_info.get(best_pid, {})
	var teams_map: Dictionary = {}
	for pid in players:
		var pl = players[pid]
		if not pl.is_bot:
			teams_map[pl.player_name] = pl.team

	var new_host_room_dict := {
		"code": current_room_code,
		"room_name": current_room_title,
		"is_public": current_room_is_public,
		"host_ip": str(net_info.get("host_ip", "")),
		"lan_sender_ip": str(net_info.get("lan_sender_ip", "")),
		"external_ip": str(net_info.get("external_ip", "")),
		"external_port": int(net_info.get("external_port", PORT)),
		"host_port": PORT,
		"play_mode": int(GameRules.play_mode),
		"game_mode": int(GameRules.current_mode),
		"is_serious": is_serious_match
	}
	var old_host_room_dict := {
		"code": current_room_code,
		"room_name": current_room_title,
		"is_public": current_room_is_public,
		"host_ip": ",".join(get_local_ip_list()),
		"external_ip": dispatcher.external_ip if dispatcher != null else "",
		"external_port": dispatcher.external_port if dispatcher != null else PORT,
		"host_port": active_port,
		"play_mode": int(GameRules.play_mode),
		"game_mode": int(GameRules.current_mode),
		"is_serious": is_serious_match
	}
	var bundle := {
		"code": current_room_code,
		"room_name": current_room_title,
		"is_public": current_room_is_public,
		"is_serious": is_serious_match,
		"play_mode": int(GameRules.play_mode),
		"game_mode": int(GameRules.current_mode),
		"map_path": current_map_path,
		"map_name": current_map_name,
		"map_json": _build_current_map_json(),
		"duration": lobby_match_duration,
		"bots": bots_enabled,
		"exploding_ball": exploding_ball_enabled,
		"knockout_ball": knockout_ball_enabled,
		"goal_scoring_mode": goal_scoring_mode,
		"anti_bus_mode": anti_bus_mode,
		"duel_explode_on_touch": duel_explode_on_touch,
		"duel_slowdown_max_pct": duel_slowdown_max_pct,
		"duel_slowdown_ramp_sec": duel_slowdown_ramp_sec,
		"duel_respawn_delay_sec": duel_respawn_delay_sec,
		"player_touch_radius": player_touch_radius,
		"new_host_name": best_p.player_name,
		"new_host_score": best_score,
		"teams_by_name": teams_map,
		"new_host_room_dict": new_host_room_dict,
		"old_host_room_dict": old_host_room_dict
	}
	_log_net(1, "host_migration_started", {"new_host_pid": best_pid, "new_host_name": best_p.player_name, "new_score": best_score, "my_score": my_score})
	rpc("rpc_execute_host_migration", best_pid, bundle)

@rpc("authority", "call_local", "reliable")
func rpc_execute_host_migration(new_host_pid: int, bundle: Dictionary) -> void:
	_log_net(1, "host_migration_exec", {"new_host_pid": new_host_pid, "my_peer_id": my_peer_id, "was_host": is_host})
	_pending_migration_bundle = bundle.duplicate(true)
	if my_peer_id == new_host_pid:
		_was_old_host_before_migration = false
		disconnect_from_game()
		_migration_become_host_timer = 0.18
	elif is_host:
		_was_old_host_before_migration = true
		_migration_close_old_host_timer = 0.08
		_migration_join_delay_timer = 0.38
	else:
		_was_old_host_before_migration = false
		disconnect_from_game()
		_migration_join_delay_timer = 0.42

func _start_migrated_host_server(bundle: Dictionary, is_new_host: bool) -> void:
	var r_pub: bool = bool(bundle.get("is_public", true))
	var r_code: String = str(bundle.get("code", ""))
	var r_title: String = str(bundle.get("room_name", ""))
	var saved_serious: bool = bool(bundle.get("is_serious", false))
	GameRules.play_mode = int(bundle.get("play_mode", int(GameRules.play_mode))) as GameRules.PlayMode
	GameRules.current_mode = int(bundle.get("game_mode", int(GameRules.current_mode))) as GameRules.GameMode
	var saved_map_path: String = str(bundle.get("map_path", current_map_path))
	var saved_map_name: String = str(bundle.get("map_name", current_map_name))
	var saved_map_json: String = str(bundle.get("map_json", ""))
	var saved_dur: float = float(bundle.get("duration", lobby_match_duration))
	var saved_bots: bool = false if saved_serious else bool(bundle.get("bots", false))
	var saved_expl: bool = bool(bundle.get("exploding_ball", false))
	var saved_knock: bool = bool(bundle.get("knockout_ball", true))
	var saved_goal_scoring_mode: int = GameRules.clamp_goal_scoring_mode(int(bundle.get("goal_scoring_mode", GameRules.GoalScoringMode.BOTH)))
	var saved_anti_bus_mode: int = GameRules.clamp_anti_bus_mode(int(bundle.get("anti_bus_mode", GameRules.AntiBusMode.LIMIT_ONE_GK)))
	var saved_duel_explode: bool = bool(bundle.get("duel_explode_on_touch", true))
	var saved_duel_slowdown_max_pct: int = GameRules.clamp_duel_slowdown_max_pct(int(bundle.get("duel_slowdown_max_pct", GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT)))
	var saved_duel_slowdown_ramp_sec: int = GameRules.clamp_duel_slowdown_ramp_sec(int(bundle.get("duel_slowdown_ramp_sec", GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT)))
	var saved_duel_respawn_delay_sec: int = GameRules.clamp_duel_respawn_delay(int(bundle.get("duel_respawn_delay_sec", GameRules.DUEL_RESPAWN_DELAY_DEFAULT)))
	var saved_touch_radius: float = GameRules.clamp_player_touch_radius(float(bundle.get("player_touch_radius", GameRules.PLAYER_TOUCH_RADIUS_DEFAULT)))
	var teams_dict = bundle.get("teams_by_name", {})
	if teams_dict is Dictionary:
		_migrated_teams_by_name = teams_dict.duplicate()

	if create_online_room(r_pub, r_code, r_title, saved_serious) == OK:
		_log_net(1, "migrated_host_server", {"is_new_host": is_new_host, "code": r_code, "teams_count": _migrated_teams_by_name.size(), "is_serious": saved_serious})
		current_map_path = saved_map_path
		current_map_name = saved_map_name
		current_map_json = saved_map_json
		lobby_match_duration = saved_dur
		bots_enabled = saved_bots
		exploding_ball_enabled = saved_expl
		knockout_ball_enabled = saved_knock
		goal_scoring_mode = saved_goal_scoring_mode
		anti_bus_mode = saved_anti_bus_mode
		duel_explode_on_touch = saved_duel_explode
		duel_slowdown_max_pct = saved_duel_slowdown_max_pct
		duel_slowdown_ramp_sec = saved_duel_slowdown_ramp_sec
		duel_respawn_delay_sec = saved_duel_respawn_delay_sec
		player_touch_radius = saved_touch_radius
		GameRules.exploding_ball_enabled = saved_expl
		GameRules.knockout_ball_enabled = saved_knock
		GameRules.goal_scoring_mode = saved_goal_scoring_mode
		GameRules.anti_bus_mode = saved_anti_bus_mode
		GameRules.player_touch_radius = saved_touch_radius
		GameRules.duel_respawn_delay_sec = saved_duel_respawn_delay_sec
		if players.has(1) and _migrated_teams_by_name.has(my_player_name):
			players[1].team = str(_migrated_teams_by_name[my_player_name])
		if bots_enabled and not is_serious_match and not GameRules.is_duel():
			_fill_lobby_bots()
		_broadcast_lobby()
		if is_new_host:
			_migration_host_wait_timer = 4.5
			notify_system_chat(I18nScript.t("Host automatically transferred to %s (best connection & PC: %d%%)") % [
				str(bundle.get("new_host_name", my_player_name)),
				int(bundle.get("new_host_score", 50))
			])
		else:
			notify_system_chat(I18nScript.t("Could not migrate host (candidate NAT closed), host retained."))

func _handle_migration_client_fallback() -> void:
	_migration_client_wait_timer = 0.0
	_log_net(2, "host_migration_fallback", {"was_old_host": _was_old_host_before_migration})
	var bundle := _pending_migration_bundle
	if _was_old_host_before_migration:
		_was_old_host_before_migration = false
		var cand_name: String = str(bundle.get("new_host_name", ""))
		if not cand_name.is_empty() and not _failed_migration_names.has(cand_name):
			_failed_migration_names.append(cand_name)
		_start_migrated_host_server(bundle, false)
	else:
		var old_room: Dictionary = bundle.get("old_host_room_dict", {})
		if not old_room.is_empty():
			join_online_target(old_room)

func can_start_game() -> bool:
	if not is_host or is_game_started:
		return false
	# B4 & ТЗ v12 §3.3-Д: все игроки должны быть готовы и распределены по командам
	if players.is_empty():
		return false
	if GameRules.is_free_flight():
		if players.size() > MAX_PLAYERS:
			return false
		for pid in players:
			if not players[pid].is_ready:
				return false
		return true
	if GameRules.is_duel():
		if players.size() > 2 or not current_map_path.ends_with(".obimap"):
			return false
	for pid in players:
		var p = players[pid]
		if not p.is_ready:
			return false
		if not GameRules.is_duel() and p.team != "blue" and p.team != "orange":
			return false
	return true

@rpc("authority", "call_local", "reliable")
func rpc_sync_duel_roles(roles: Dictionary) -> void:
	for pid_v in roles:
		var pid := int(pid_v)
		if players.has(pid):
			players[pid].team = str(roles[pid_v])
	emit_signal("lobby_updated", players)
	if is_game_started:
		if is_inside_tree() and has_node("/root/TeamScoreManager"):
			var ts_b = get_node("/root/TeamScoreManager")
			if ts_b.has_method("reset_duel_chase_state"):
				ts_b.reset_duel_chase_state()
		emit_signal("duel_roles_swapped", roles)

var duel_zone_center: Vector3 = Vector3.ZERO
var duel_zone_r0: float = 0.0

func broadcast_duel_zone(center: Vector3, r0: float) -> void:
	if not is_host:
		return
	duel_zone_center = center
	duel_zone_r0 = r0
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_duel_zone", center, r0)
	else:
		rpc_sync_duel_zone(center, r0)

@rpc("authority", "call_local", "reliable")
func rpc_sync_duel_zone(center: Vector3, r0: float) -> void:
	duel_zone_center = center
	duel_zone_r0 = r0
	emit_signal("duel_zone_synced", center, r0)

func broadcast_duel_slowdown_state(chase_elapsed: float, tag_cooldown: float, is_paused: bool) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_duel_slowdown_state", maxf(0.0, chase_elapsed), maxf(0.0, tag_cooldown), is_paused)

@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_duel_slowdown_state(chase_elapsed: float, tag_cooldown: float, is_paused: bool) -> void:
	emit_signal("duel_slowdown_state_synced", maxf(0.0, chase_elapsed), maxf(0.0, tag_cooldown), is_paused)

func broadcast_duel_fatigue_state(fatigue_pct: float, rest_hold_sec: float, fatigue_state: int, chase_elapsed: float, tag_cooldown: float, is_paused: bool) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc(
			"rpc_sync_duel_fatigue_state",
			maxf(0.0, fatigue_pct),
			maxf(0.0, rest_hold_sec),
			fatigue_state,
			maxf(0.0, chase_elapsed),
			maxf(0.0, tag_cooldown),
			is_paused
		)

@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_duel_fatigue_state(fatigue_pct: float, rest_hold_sec: float, fatigue_state: int, chase_elapsed: float, tag_cooldown: float, is_paused: bool) -> void:
	emit_signal(
		"duel_fatigue_state_synced",
		maxf(0.0, fatigue_pct),
		maxf(0.0, rest_hold_sec),
		fatigue_state,
		maxf(0.0, chase_elapsed),
		maxf(0.0, tag_cooldown),
		is_paused
	)

func broadcast_duel_bounty_state(bounty_pool: int, runner_earned: float, allow_fast_bonus: bool) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc(
			"rpc_sync_duel_bounty_state",
			maxi(0, bounty_pool),
			maxf(0.0, runner_earned),
			allow_fast_bonus
		)

@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_duel_bounty_state(bounty_pool: int, runner_earned: float, allow_fast_bonus: bool) -> void:
	emit_signal(
		"duel_bounty_state_synced",
		maxi(0, bounty_pool),
		maxf(0.0, runner_earned),
		allow_fast_bonus
	)

func swap_duel_roles_on_host() -> void:
	if not is_host or not GameRules.is_duel():
		return
	var roles: Dictionary = {}
	for pid in players:
		var p = players[pid]
		var new_team := "blue" if p.team == "orange" else "orange"
		p.team = new_team
		roles[pid] = new_team
	rpc("rpc_sync_duel_roles", roles)

func broadcast_role_door_triggered(door_id: int, cooldown: float) -> void:
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_role_door_triggered", door_id, cooldown)

@rpc("any_peer", "call_remote", "reliable")
func rpc_sync_role_door_triggered(door_id: int, cooldown: float) -> void:
	emit_signal("role_door_triggered", door_id, cooldown)

func request_start_game() -> void:
	if not is_host or is_game_started:
		return
	if is_webrtc_session and dispatcher != null and not GameRules.is_free_flight():
		dispatcher.set_webrtc_signal_polling(false, false)

	if is_serious_match:
		bots_enabled = false
		_clear_lobby_bots()

	if GameRules.is_duel():
		bots_enabled = false
		_clear_lobby_bots()
		var pids: Array = players.keys()
		pids.shuffle()
		var roles: Dictionary = {}
		var role_pool := ["orange", "blue"]
		if randi() % 2 == 1:
			role_pool = ["blue", "orange"]
		for i in range(pids.size()):
			var pid := int(pids[i])
			var r: String = role_pool[i % 2]
			players[pid].team = r
			players[pid].stat_duel_runner_sec = 0.0
			players[pid].stat_duel_chaser_sec = 0.0
			roles[pid] = r
		rpc("rpc_sync_duel_roles", roles)
	
	var blue_idx = 0
	var orange_idx = 0
	var assignments: Dictionary = {}
	for pid in players:
		var p = players[pid]
		if p.team == "blue":
			p.spawn_index = blue_idx % MAX_PER_TEAM
			blue_idx += 1
		else:
			p.spawn_index = orange_idx % MAX_PER_TEAM
			orange_idx += 1
		assignments[pid] = p.spawn_index

	is_game_started = true
	_sync_room_to_dispatcher(false)
	var map_json := _build_current_map_json()
	rpc("rpc_sync_god_mode", free_flight_god_mode)
	rpc("rpc_sync_duel_slowdown_settings", duel_slowdown_max_pct, duel_slowdown_ramp_sec)
	rpc("rpc_sync_duel_respawn_delay", duel_respawn_delay_sec)
	rpc("rpc_sync_player_touch_radius", player_touch_radius)
	rpc("rpc_sync_freeze_lobby_settings", freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
	rpc("rpc_start_game", assignments, current_map_path, int(GameRules.current_mode), map_json, int(GameRules.play_mode), lobby_match_duration, 1 if is_serious_match else 0)

@rpc("authority", "call_local", "reliable")
func rpc_start_game(assignments: Dictionary, map_path: String = "", mode_int: int = -1, map_json: String = "", play_mode_int: int = 0, duration_sec: float = -1.0, serious_int: int = -1) -> void:
	is_game_started = true
	last_disconnect_was_host_leave = false
	_host_leaving_match_notified = false
	if serious_int >= 0:
		is_serious_match = (serious_int == 1) and GameRules.is_serious_allowed_for_mode()
	elif not GameRules.is_serious_allowed_for_mode():
		is_serious_match = false
	if is_host:
		reset_host_afk_timer()
	_log_net(1, "game_started_rpc", {"is_host": is_host, "map_path": map_path, "map_json_len": map_json.length(), "mode": mode_int, "play_mode": play_mode_int, "players": assignments.size(), "is_serious": is_serious_match})
	GameRules.play_mode = play_mode_int as GameRules.PlayMode
	if not GameRules.is_serious_allowed_for_mode():
		is_serious_match = false
	if duration_sec >= 0.0:
		lobby_match_duration = duration_sec
	GameRules.exploding_ball_enabled = exploding_ball_enabled
	GameRules.knockout_ball_enabled = knockout_ball_enabled
	GameRules.goal_scoring_mode = GameRules.clamp_goal_scoring_mode(goal_scoring_mode)
	GameRules.anti_bus_mode = GameRules.clamp_anti_bus_mode(anti_bus_mode)
	GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(player_touch_radius)
	GameRules.duel_respawn_delay_sec = GameRules.clamp_duel_respawn_delay(duel_respawn_delay_sec)
	if mode_int >= 0:
		GameRules.current_mode = mode_int as GameRules.GameMode
		var ts_mode = get_node_or_null("/root/TeamScoreManager")
		if ts_mode:
			ts_mode.match_duration = lobby_match_duration if lobby_match_duration > 0.0 else GameRules.get_mode_cfg(GameRules.current_mode).get("match_duration", 600.0)
	if map_path != "":
		current_map_path = map_path
	current_map_json = map_json
	for pid_val in assignments:
		var pid = int(pid_val)
		if players.has(pid):
			players[pid].spawn_index = int(assignments[pid_val])

	# ТЗ v12 §3.3-А: Таймер матча НЕ стартует здесь.
	# Он запустится в MatchManager при переходе PRE_MATCH_COUNTDOWN → PLAYING.
	# Паузим часы сразу, чтобы они не бежали до старта.
	if is_inside_tree() and has_node("/root/TeamScoreManager"):
		var ts_init = get_node("/root/TeamScoreManager")
		if GameRules.is_free_flight():
			ts_init.start_match()
			ts_init.is_clock_paused = false
		elif GameRules.is_freeze_tag():
			ts_init.is_clock_paused = false
		else:
			if GameRules.is_duel():
				ts_init.start_match()
			ts_init.is_clock_paused = true

	# ТЗ v12 §3.3-Б: Сбросить WARMUP-трекинг
	_map_ready.clear()
	_flight_ok.clear()
	if GameRules.is_freeze_tag():
		if match_manager != null and is_instance_valid(match_manager):
			match_manager.queue_free()
			match_manager = null
		_reset_freeze_runtime_state(false)
		var f_mgr: Node = ensure_freeze_tag_manager()
		f_mgr.reset()
		f_mgr.configure(freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
		for pid in players:
			var p_info = players[pid]
			p_info.stat_kills = 0
			p_info.stat_assists = 0
			p_info.stat_deaths = 0
			f_mgr.register_player(int(pid), str(p_info.team))
		GameRules.current_phase = GameRules.MatchPhase.PLAYING
	elif is_host:
		# Хост переходит в фазу READY_CHECK/WARMUP и запускает MatchManager
		var mm_script = preload("res://game/match_manager.gd")
		if match_manager == null or not is_instance_valid(match_manager):
			match_manager = mm_script.new()
			match_manager.name = "MatchManager"
			add_child(match_manager)
		match_manager.reset()
		for pid in players:
			match_manager.register_player(pid)
		var gr = preload("res://autoload/game_rules.gd")
		if GameRules.is_free_flight():
			gr.current_phase = gr.MatchPhase.PLAYING
			match_manager.start_match()
			broadcast_match_phase(gr.MatchPhase.PLAYING, -1.0)
		else:
			gr.current_phase = gr.MatchPhase.READY_CHECK
			match_manager.start_ready_check()
			broadcast_match_phase(gr.MatchPhase.READY_CHECK, GameRules.WARMUP_MAX_WAIT_SEC)

	emit_signal("game_started", assignments)

## ТЗ v12 §3.3-Б: Клиент уведомляет хост, что карта загружена и дрон создан
func notify_map_ready() -> void:
	if is_host:
		_on_client_map_ready(my_peer_id)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_client_map_ready")

@rpc("any_peer", "reliable")
func rpc_client_map_ready() -> void:
	if not is_host:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	_on_client_map_ready(sender_id)

func _on_client_map_ready(peer_id: int) -> void:
	_map_ready[peer_id] = true
	_log_net(1, "client_map_ready", {"peer_id": peer_id, "ready": _map_ready.size(), "total": players.size()})
	if GameRules.is_freeze_tag() and is_host:
		if not _freeze_match_started_once and _are_all_human_players_map_ready():
			call_deferred("start_freeze_network_match")
		return
	_broadcast_warmup_progress()

## ТЗ v12 §3.3-Б: Клиент уведомляет хост, что армирован и управляет дроном (критерий WARMUP)
func notify_flight_confirmed() -> void:
	if is_host:
		_on_client_flight_confirmed(my_peer_id)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_client_flight_confirmed")

@rpc("any_peer", "reliable")
func rpc_client_flight_confirmed() -> void:
	if not is_host:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = my_peer_id
	_on_client_flight_confirmed(sender_id)

func _on_client_flight_confirmed(peer_id: int) -> void:
	_flight_ok[peer_id] = true
	if GameRules.is_freeze_tag():
		return
	_log_net(1, "client_flight_confirmed", {"peer_id": peer_id, "ok": _flight_ok.size(), "total": players.size()})
	if match_manager and is_instance_valid(match_manager) and match_manager.has_method("confirm_ready"):
		match_manager.confirm_ready(peer_id)
	_broadcast_warmup_progress()
	# Проверяем, все ли живые игроки подтвердили (боты не отправляют flight_confirmed)
	var all_ok = true
	var human_total = 0
	for pid in players:
		var p_ok = players[pid]
		if p_ok != null and ("is_bot" in p_ok) and bool(p_ok.is_bot):
			continue
		human_total += 1
		if not _flight_ok.get(pid, false):
			all_ok = false
			break
	if all_ok and human_total > 0:
		_start_pre_match_countdown()

func _broadcast_warmup_progress() -> void:
	var confirmed = 0
	var total = 0
	for pid in players:
		var p_wp = players[pid]
		if p_wp != null and ("is_bot" in p_wp) and bool(p_wp.is_bot):
			continue
		total += 1
		if _flight_ok.get(pid, false):
			confirmed += 1
	rpc("rpc_warmup_progress", confirmed, total)

@rpc("authority", "call_local", "reliable")
func rpc_warmup_progress(confirmed: int, total: int) -> void:
	emit_signal("warmup_progress_updated", confirmed, total)

func _start_pre_match_countdown() -> void:
	if not is_host:
		return
	if match_manager and is_instance_valid(match_manager):
		match_manager.start_pre_match()
	else:
		var gr = preload("res://autoload/game_rules.gd")
		gr.current_phase = gr.MatchPhase.PRE_MATCH_COUNTDOWN
		broadcast_spawn_all_players(players)
		broadcast_match_phase(gr.MatchPhase.PRE_MATCH_COUNTDOWN, gr.PRE_MATCH_COUNTDOWN_SEC)

func collect_player_stats() -> void:
	if GameRules.is_freeze_tag() and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		for pid in players:
			var pd: Dictionary = freeze_tag_manager.get_player_data(int(pid))
			if not pd.is_empty():
				var f_info = players[pid]
				f_info.stat_kills = int(pd.get("freezes", 0))
				f_info.stat_assists = int(pd.get("unfreezes", 0))
				f_info.stat_deaths = int(pd.get("deaths", 0))
		return
	var tree = get_tree()
	if tree == null:
		return
	var list: Array = tree.root.find_children("", "RemoteDroneProxy", true, false)
	var local_d = tree.root.find_child("PlayerDrone", true, false)
	if local_d:
		list.append(local_d)
	for d in list:
		var raw_pid = d.get("net_peer_id")
		var pid: int = int(raw_pid) if raw_pid != null else 0
		var ps = d.get("player_state")
		if ps == null or not players.has(pid):
			continue
		var info = players[pid]
		info.stat_goals = ps.goals
		info.stat_passes = ps.passes
		info.stat_steals = ps.steals
		info.stat_time_with_ball = ps.time_with_ball

func end_match(stats: Dictionary) -> void:
	if not is_host:
		return
	collect_player_stats()
	if not stats.has("players"):
		var ps_all: Dictionary = {}
		for pid in players:
			ps_all[pid] = players[pid].to_dict()
		stats["players"] = ps_all
	is_game_started = false
	rpc("rpc_match_ended", stats)

@rpc("authority", "call_local", "reliable")
func rpc_match_ended(stats: Dictionary) -> void:
	_log_net(1, "match_ended_rpc", {"is_host": is_host})
	is_game_started = false
	last_match_stats = stats.duplicate(true)
	GameRules.current_phase = GameRules.MatchPhase.ENDED
	if bool(stats.get("is_freeze_tag", false)) and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		if stats.has("round_wins_blue") and stats.has("round_wins_orange"):
			freeze_tag_manager.round_wins = {
				"blue": int(stats.get("round_wins_blue", 0)),
				"orange": int(stats.get("round_wins_orange", 0))
			}
		if stats.has("hunter_time_blue") and stats.has("hunter_time_orange"):
			freeze_tag_manager.hunter_total_time = {
				"blue": float(stats.get("hunter_time_blue", 0.0)),
				"orange": float(stats.get("hunter_time_orange", 0.0))
			}
		if stats.has("max_rounds"):
			freeze_tag_manager.max_rounds = int(stats.get("max_rounds", freeze_tag_manager.max_rounds))
		if stats.has("round_index"):
			freeze_tag_manager.round_index = int(stats.get("round_index", freeze_tag_manager.round_index))
		freeze_tag_manager.phase = FreezeTagManagerScript.RoundPhase.MATCH_END
		freeze_tag_manager.match_winner = str(stats.get("winner", ""))
		freeze_tag_manager.match_won_by_tiebreaker = bool(stats.get("is_tiebreaker", false))
	if is_inside_tree() and has_node("/root/TeamScoreManager"):
		var ts_end = get_node("/root/TeamScoreManager")
		ts_end.is_match_active = false
		ts_end.is_clock_paused = false
	emit_signal("game_ended", stats)

## Возврат в лобби по команде хоста (ТЗ 1.1 N7, Этап 7)
func return_to_lobby() -> void:
	if not is_host:
		return
	is_game_started = false
	_disconnected_players.clear()
	_reset_freeze_runtime_state(false)
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_return_to_lobby")
	else:
		rpc_return_to_lobby()

@rpc("authority", "call_local", "reliable")
func rpc_return_to_lobby() -> void:
	_log_net(1, "return_to_lobby_rpc", {"is_host": is_host})
	is_game_started = false
	_reset_freeze_runtime_state(false)
	if is_host:
		reset_host_afk_timer()
	if is_inside_tree() and has_node("/root/DroneStateSync"):
		get_node("/root/DroneStateSync").clear_all_drones()
	emit_signal("lobby_returned")

@rpc("authority", "call_local", "reliable")
func rpc_sync_score(blue: int, orange: int, match_time: float) -> void:
	emit_signal("match_score_synced", blue, orange, match_time)

func notify_player_died(victim_id: int, killer_id: int = 0) -> void:
	if is_host:
		_process_player_died(victim_id, killer_id)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_request_player_died", killer_id)

@rpc("any_peer", "reliable")
func rpc_request_player_died(killer_id: int = 0) -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	if sender_id != 0:
		_process_player_died(sender_id, killer_id)

func _process_player_died(victim_id: int, killer_id: int) -> void:
	if players.has(victim_id):
		players[victim_id].stat_deaths += 1
	if players.has(killer_id) and killer_id != victim_id:
		players[killer_id].stat_kills += 1

	if is_host and GameRules.is_freeze_tag() and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		if freeze_tag_manager.has_method("mark_player_dead"):
			freeze_tag_manager.mark_player_dead(victim_id)

	if is_host and GameRules.is_duel() and players.has(victim_id):
		if players[victim_id].team == "orange":
			var ts = get_node_or_null("/root/TeamScoreManager")
			if ts and ts.has_method("swap_duel_scores_on_role_change"):
				ts.swap_duel_scores_on_role_change()
			swap_duel_roles_on_host()
		elif players[victim_id].team == "blue":
			var ts_h = get_node_or_null("/root/TeamScoreManager")
			if ts_h and ts_h.has_method("reset_duel_bounty_on_hunter_death"):
				ts_h.reset_duel_bounty_on_hunter_death()

	var tree = get_tree()
	if tree:
		var ball = _get_football_ball()
		if ball and ball.has_method("handle_client_died"):
			ball.handle_client_died(victim_id)

	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_player_died", victim_id, killer_id)
	else:
		rpc_player_died(victim_id, killer_id)

@rpc("authority", "call_local", "reliable")
func rpc_player_died(peer_id: int, killer_id: int) -> void:
	if not is_host:
		if players.has(peer_id):
			players[peer_id].stat_deaths += 1
		if players.has(killer_id) and killer_id != peer_id:
			players[killer_id].stat_kills += 1

# Безопасный чат (ТЗ 1.1 N9: только authority от хоста)
func send_chat_message(text: String) -> void:
	var clean = text.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if clean.is_empty():
		return
	clean = clean.substr(0, 200)
	if is_host:
		if not _chat_allowed(my_peer_id, clean):
			return
		_broadcast_chat_message(my_player_name, clean)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_request_chat", clean)

@rpc("any_peer", "reliable")
func rpc_request_chat(text: String) -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	text = text.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().substr(0, 200)
	if text.is_empty() or not _chat_allowed(sender_id, text):
		return
	var sender_name = "Player"
	if players.has(sender_id):
		sender_name = players[sender_id].player_name
	_broadcast_chat_message(sender_name, text)

func _broadcast_chat_message(sender: String, text: String) -> void:
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_receive_chat", sender, text)
	else:
		rpc_receive_chat(sender, text)

@rpc("authority", "call_local", "reliable")
func rpc_receive_chat(sender: String, text: String) -> void:
	emit_signal("chat_message", sender, text)

var _chat_log: Dictionary = {}

func _chat_allowed(pid: int, text: String) -> bool:
	var now: float = Time.get_ticks_msec() / 1000.0
	var rec: Dictionary = _chat_log.get(pid, {"times": [], "last": ""})
	var times: Array = rec["times"]
	while not times.is_empty() and now - float(times[0]) > 6.0:
		times.pop_front()
	if times.size() >= 4:
		return false
	if not times.is_empty() and now - float(times[times.size() - 1]) < 0.7:
		return false
	if not times.is_empty() and text == str(rec["last"]):
		return false
	times.append(now)
	rec["times"] = times
	rec["last"] = text
	_chat_log[pid] = rec
	return true

func notify_system_chat(text: String) -> void:
	if is_host:
		_broadcast_chat_message("Система", text)

func get_team_counts() -> Dictionary:
	var counts = {"blue": 0, "orange": 0}
	for pid in players:
		var t = players[pid].team
		if counts.has(t):
			counts[t] += 1
	return counts

func get_local_player_info() -> Resource:
	return players.get(my_peer_id, null)

func _refresh_ip_cache_if_needed() -> void:
	var now_ms := Time.get_ticks_msec()
	if not _cached_ip_list.is_empty() and (now_ms - _ip_cache_msec) < 10000:
		return
	_ip_cache_msec = now_ms
	var radmin_ips: Array[String] = []
	var zt_ips: Array[String] = []
	var lan_ips: Array[String] = []
	var other_ips: Array[String] = []

	for iface in IP.get_local_interfaces():
		var friendly = str(iface.get("friendly", "")).to_lower()
		var addrs = iface.get("addresses", [])
		for addr in addrs:
			if addr.contains(":") or addr == "127.0.0.1" or addr.begins_with("169.254."):
				continue
			if friendly.contains("radmin") or addr.begins_with("26."):
				if not radmin_ips.has(addr): radmin_ips.append(addr)
			elif friendly.contains("zerotier") or addr.begins_with("10.147.") or addr.begins_with("10.144."):
				if not zt_ips.has(addr): zt_ips.append(addr)
			elif addr.begins_with("192.168.") or addr.begins_with("10."):
				if not lan_ips.has(addr): lan_ips.append(addr)
			else:
				if not other_ips.has(addr): other_ips.append(addr)

	var result: Array[String] = []
	result.append_array(radmin_ips)
	result.append_array(zt_ips)
	result.append_array(lan_ips)
	result.append_array(other_ips)
	if result.is_empty():
		result.append("127.0.0.1")
	_cached_ip_list = result
	if not radmin_ips.is_empty():
		_cached_best_ip = radmin_ips[0]
	elif not zt_ips.is_empty():
		_cached_best_ip = zt_ips[0]
	elif not lan_ips.is_empty():
		_cached_best_ip = lan_ips[0]
	else:
		_cached_best_ip = result[0]

func get_best_vpn_ip() -> String:
	_refresh_ip_cache_if_needed()
	return _cached_best_ip

func get_local_ip_list() -> Array[String]:
	_refresh_ip_cache_if_needed()
	return _cached_ip_list.duplicate()

const _VPN_IGNORED_IFACES: Array[String] = [
	"loopback", "teredo", "isatap", "6to4", "bluetooth",
	"vethernet", "hyper-v", "vmware", "virtualbox", "vbox", "docker", "wsl"
]

const _VPN_KEYWORDS: Array[String] = [
	"wireguard", "wintun", "openvpn", "ovpn", "cloudflarewarp", "warp",
	"nordvpn", "nordlynx", "proton", "surfshark", "amnezia", "v2ray",
	"sing-box", "singbox", "xray", "clash", "mihomo", "nekoray", "nekobox",
	"hiddify", "outline", "shadowsocks", "tun2socks", "mullvad", "expressvpn",
	"cyberghost", "windscribe", "adguard", "tap-windows", "tap-win",
	"anyconnect", "globalprotect", "fortinet", "softether", "tailscale",
	"psiphon", "hotspot shield", "planet vpn", "hidemyname",
	"private internet", "kaspersky"
]

static func _is_vpn_token(tok: String) -> bool:
	if tok in ["vpn", "tun", "tap", "wg", "utun", "tun0", "tap0", "wg0"]:
		return true
	for pfx in ["wg", "tun", "utun", "tap"]:
		if tok.begins_with(pfx) and tok.length() > pfx.length():
			var code: int = tok.unicode_at(pfx.length())
			if code >= 48 and code <= 57:
				return true
	return false

static func detect_active_vpn_in_interfaces(interfaces: Array) -> Dictionary:
	var adapters: Array[String] = []
	var reasons: Array[String] = []
	for iface_var in interfaces:
		if not (iface_var is Dictionary):
			continue
		var iface: Dictionary = iface_var
		var iface_name: String = str(iface.get("name", ""))
		var friendly: String = str(iface.get("friendly", ""))
		var addrs: Variant = iface.get("addresses", [])
		var active_ipv4: Array[String] = []
		var has_active_ipv6: bool = false
		if addrs is Array or addrs is PackedStringArray:
			for addr_var in addrs:
				var addr: String = str(addr_var).strip_edges()
				if addr.is_empty():
					continue
				if addr.contains(":"):
					var low6: String = addr.to_lower()
					if low6 != "::1" and low6 != "::" and not low6.begins_with("fe80:"):
						has_active_ipv6 = true
				else:
					if addr != "0.0.0.0" and not addr.begins_with("127.") and not addr.begins_with("169.254."):
						active_ipv4.append(addr)
		if active_ipv4.is_empty() and not has_active_ipv6:
			continue
		var combined: String = (iface_name + " " + friendly).to_lower()
		var is_gaming_tunnel: bool = combined.contains("radmin") or combined.contains("zerotier") or combined.contains("hamachi")
		if not is_gaming_tunnel:
			for ip4 in active_ipv4:
				if ip4.begins_with("26.") or ip4.begins_with("10.147.") or ip4.begins_with("10.144."):
					is_gaming_tunnel = true
					break
		if is_gaming_tunnel:
			continue
		var is_ignored_virtual: bool = false
		for ign in _VPN_IGNORED_IFACES:
			if combined.contains(ign):
				is_ignored_virtual = true
				break
		if is_ignored_virtual:
			continue
		var matched_reason: String = ""
		for ip4 in active_ipv4:
			if ip4.begins_with("198.18.") or ip4.begins_with("198.19."):
				matched_reason = "subnet:198.18.0.0/15"
				break
		if matched_reason.is_empty():
			for kw in _VPN_KEYWORDS:
				if combined.contains(kw):
					matched_reason = "keyword:" + kw
					break
		if matched_reason.is_empty():
			var norm: String = combined
			for sep in ["-", "_", "/", "(", ")", ".", "[", "]"]:
				norm = norm.replace(sep, " ")
			for tok in norm.split(" ", false):
				if _is_vpn_token(tok):
					matched_reason = "token:" + tok
					break
		if not matched_reason.is_empty():
			var label: String = friendly.strip_edges()
			if label.is_empty():
				label = iface_name.strip_edges()
			if label.is_empty():
				label = "VPN"
			if not adapters.has(label):
				adapters.append(label)
			if not reasons.has(matched_reason):
				reasons.append(matched_reason)
	return {
		"active": not adapters.is_empty(),
		"adapters": adapters,
		"reasons": reasons,
		"summary": ", ".join(adapters)
	}

func detect_active_vpn(force_refresh: bool = false) -> Dictionary:
	var now_ms: int = Time.get_ticks_msec()
	if not force_refresh and not _vpn_detect_cache.is_empty() and (now_ms - _vpn_detect_msec) < 5000:
		return _vpn_detect_cache.duplicate(true)
	var res: Dictionary = detect_active_vpn_in_interfaces(IP.get_local_interfaces())
	_vpn_detect_cache = res.duplicate(true)
	_vpn_detect_msec = now_ms
	if bool(res.get("active", false)):
		var summary: String = str(res.get("summary", ""))
		if summary != _last_logged_vpn_summary or force_refresh:
			_last_logged_vpn_summary = summary
			_log_net(1, "vpn_detected", {"adapters": res.get("adapters", []), "reasons": res.get("reasons", [])})
	else:
		_last_logged_vpn_summary = ""
	return res

func is_active_vpn_detected(force_refresh: bool = false) -> bool:
	return bool(detect_active_vpn(force_refresh).get("active", false))

# ==============================================================================
# Этап 5: KillFeed — широковещательное событие смерти
# ==============================================================================

## Вызывается хостом при фиксации смерти/убийства.
## killer_id = -1 для небоевой смерти.
## reason: "kill", "ram", "fall", "wall", "kill_volume"
func broadcast_kill_event(killer_id: int, victim_id: int, reason: String) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_broadcast_kill_event", killer_id, victim_id, reason)
	else:
		rpc_broadcast_kill_event(killer_id, victim_id, reason)

@rpc("authority", "call_local", "reliable")
func rpc_broadcast_kill_event(killer_id: int, victim_id: int, reason: String) -> void:
	emit_signal("kill_event_received", killer_id, victim_id, reason)


# ==============================================================================
# FPV-Футбол: Сетевые RPC события мяча, голов, передач, фаз матча
# ==============================================================================

## Хост вызывает для синхронизации состояния мяча всем клиентам.
## carrier_peer_id = 0 если мяч свободен.
func broadcast_ball_state(carrier_pid: int, ball_pos: Vector3, is_free: bool, ball_vel: Vector3 = Vector3.ZERO) -> void:
	if not is_host:
		return
	_ball_sync_seq += 1
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		if is_webrtc_session:
			for pid_val in get_connected_webrtc_peers():
				rpc_id(int(pid_val), "rpc_sync_ball_state", carrier_pid, ball_pos, is_free, ball_vel, _ball_sync_seq)
		else:
			rpc("rpc_sync_ball_state", carrier_pid, ball_pos, is_free, ball_vel, _ball_sync_seq)
	else:
		rpc_sync_ball_state(carrier_pid, ball_pos, is_free, ball_vel, _ball_sync_seq)

@rpc("authority", "call_remote", "unreliable")
func rpc_sync_ball_state(carrier_peer_id: int, ball_position: Vector3, is_free: bool, ball_vel: Vector3 = Vector3.ZERO, seq: int = 0) -> void:
	if seq > 0:
		if _last_rx_ball_seq > 0 and seq <= _last_rx_ball_seq and (_last_rx_ball_seq - seq) < 10000:
			return
		_last_rx_ball_seq = seq
	emit_signal("ball_state_synced", carrier_peer_id, ball_position, is_free, ball_vel)


## Хост вызывает при фиксации гола. scorer_name = ник забившего (TZ v0.9 §13.6)
func broadcast_goal_scored(scoring_team: String, b_score: int, o_score: int, scorer_name: String = "") -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_goal_scored", scoring_team, b_score, o_score, scorer_name)
	else:
		rpc_goal_scored(scoring_team, b_score, o_score, scorer_name)

@rpc("authority", "call_local", "reliable")
func rpc_goal_scored(scoring_team: String, b_score: int, o_score: int, scorer_name: String = "") -> void:
	# Обновляем счёт локально на клиентах
	if has_node("/root/TeamScoreManager"):
		var ts = get_node("/root/TeamScoreManager")
		ts.blue_score = b_score
		ts.orange_score = o_score
		ts.score_changed.emit(b_score, o_score)

	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("play_goal"):
		sfx.play_goal()

	emit_signal("goal_scored_received", scoring_team, b_score, o_score, scorer_name)
	notify_system_chat(I18nScript.t("GOAL! %s team scored! %d : %d") % [
		I18nScript.t("BLUE") if scoring_team == "blue" else I18nScript.t("ORANGE"), b_score, o_score
	])

## Хост надежно рассылает шаг последовательности гола (BANNER, SETUP, COUNTDOWN, NONE)
func broadcast_goal_sequence(seq: int, remaining: float, payload: Dictionary) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_goal_sequence", seq, remaining, payload)
	else:
		rpc_goal_sequence(seq, remaining, payload)

@rpc("authority", "call_local", "reliable")
func rpc_goal_sequence(seq: int, remaining: float, payload: Dictionary) -> void:
	emit_signal("goal_sequence_received", seq, remaining, payload)

## Хост вызывает по истечении праздничной паузы для телепортации дронов на базу (ТЗ v0.7 P6)
func broadcast_post_goal_teleport() -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_post_goal_teleport")
	else:
		rpc_post_goal_teleport()

@rpc("authority", "call_local", "reliable")
func rpc_post_goal_teleport() -> void:
	emit_signal("post_goal_teleport_received")

## Хост надежно рассылает смену владельца мяча (ТЗ v12 §4.2-В)
func broadcast_ball_owner_changed(new_owner_peer_id: int, reason: String = "", pos: Vector3 = Vector3.ZERO) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_ball_owner_changed", new_owner_peer_id, reason, pos)
	else:
		rpc_ball_owner_changed(new_owner_peer_id, reason, pos)

@rpc("authority", "call_local", "reliable")
func rpc_ball_owner_changed(new_owner_peer_id: int, reason: String = "", pos: Vector3 = Vector3.ZERO) -> void:
	emit_signal("ball_owner_changed", new_owner_peer_id, reason, pos)


## Хост вызывает для трансляции прогресса передачи мяча.
func broadcast_pass_progress(carrier_id: int, target_id: int, progress: float) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null and mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		if is_webrtc_session:
			rpc_pass_progress(carrier_id, target_id, progress)
			for pid in get_connected_webrtc_peers():
				rpc_id(pid, "rpc_pass_progress", carrier_id, target_id, progress)
		else:
			rpc("rpc_pass_progress", carrier_id, target_id, progress)
	else:
		rpc_pass_progress(carrier_id, target_id, progress)

@rpc("authority", "call_local", "unreliable_ordered")
func rpc_pass_progress(carrier_id: int, target_id: int, progress: float) -> void:
	emit_signal("pass_progress_updated", carrier_id, target_id, progress)


## Хост/клиент вызывает для трансляции состояния окна паса (v0.3).
func broadcast_pass_window(carrier_id: int, is_open: bool, remaining_sec: float) -> void:
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		if is_host:
			rpc("rpc_pass_window", carrier_id, is_open, remaining_sec)
		else:
			rpc_id(1, "rpc_request_pass_window", carrier_id, is_open, remaining_sec)
	else:
		rpc_pass_window(carrier_id, is_open, remaining_sec)

@rpc("any_peer", "reliable")
func rpc_request_pass_window(carrier_id: int, is_open: bool, remaining_sec: float) -> void:
	if not is_host:
		return
	var sender_id = carrier_id
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	var tree = get_tree()
	if tree:
		var ball = _get_football_ball()
		if ball:
			var c_pid = ball.get("carrier_peer_id") if "carrier_peer_id" in ball else 0
			if c_pid != sender_id and is_open:
				return
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_pass_window", sender_id, is_open, remaining_sec)
	else:
		rpc_pass_window(sender_id, is_open, remaining_sec)

@rpc("authority", "call_local", "reliable")
func rpc_pass_window(carrier_id: int, is_open: bool, remaining_sec: float) -> void:
	emit_signal("pass_window_changed", carrier_id, is_open, remaining_sec)


## Хост вызывает при начале / завершении предупреждения горячего мяча.
func broadcast_hot_ball_warning(carrier_id: int, is_warning: bool) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_hot_ball_warning", carrier_id, is_warning)
	else:
		rpc_hot_ball_warning(carrier_id, is_warning)

@rpc("authority", "call_local", "reliable")
func rpc_hot_ball_warning(carrier_id: int, is_warning: bool) -> void:
	emit_signal("hot_ball_warning_received", carrier_id, is_warning)

func send_anti_bus_state(target_peer_id: int, status: int, mode: int, progress: float, remaining: float, defenders: int, shrunk: bool) -> void:
	if not is_host:
		return
	if players.has(target_peer_id) and players[target_peer_id].is_bot:
		return
	if target_peer_id == my_peer_id:
		emit_signal("anti_bus_state_received", status, mode, progress, remaining, defenders, shrunk)
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc_id(target_peer_id, "rpc_anti_bus_state", status, mode, progress, remaining, defenders, shrunk)

@rpc("authority", "call_local", "reliable")
func rpc_anti_bus_state(status: int, mode: int, progress: float, remaining: float, defenders: int, shrunk: bool) -> void:
	emit_signal("anti_bus_state_received", status, mode, progress, remaining, defenders, shrunk)

func send_anti_bus_push(target_peer_id: int, impulse: Vector3) -> void:
	if not is_host:
		return
	if players.has(target_peer_id) and players[target_peer_id].is_bot:
		return
	if target_peer_id == my_peer_id:
		emit_signal("anti_bus_push_received", impulse)
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc_id(target_peer_id, "rpc_anti_bus_push", impulse)

@rpc("authority", "call_local", "reliable")
func rpc_anti_bus_push(impulse: Vector3) -> void:
	emit_signal("anti_bus_push_received", impulse)


## Хост вызывает при смене фазы матча (лобби → предматч → игра → гол → овертайм → конец).
## phase соответствует GameRules.MatchPhase enum.
func broadcast_match_phase(phase: int, timer_val: float) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_match_phase_changed", phase, timer_val)
	else:
		rpc_match_phase_changed(phase, timer_val)

@rpc("authority", "call_local", "reliable")
func rpc_match_phase_changed(phase: int, timer_val: float) -> void:
	GameRules.current_phase = phase as GameRules.MatchPhase
	emit_signal("match_phase_changed", phase, timer_val)

## ТЗ v0.11 §4.3: Телепортация всех игроков на свои спавн-точки
func broadcast_spawn_all_players(players_dict: Dictionary) -> void:
	if not is_host:
		return
	var assignments = {}
	for pid in players_dict:
		var p_val = players_dict[pid]
		var team_val = p_val.team if p_val is Resource else p_val.get("team", "")
		var spawn_idx = p_val.spawn_index if p_val is Resource else p_val.get("spawn_index", 0)
		assignments[pid] = {"team": team_val, "spawn_index": spawn_idx}
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_spawn_all_players", assignments)
	else:
		rpc_spawn_all_players(assignments)

@rpc("authority", "call_local", "reliable")
func rpc_spawn_all_players(assignments: Dictionary) -> void:
	emit_signal("spawn_players_requested", assignments)

# ==============================================================================
# TZ v0.9 §13.4 — Пас/Бросок мяча для гостя через хост
# ==============================================================================

## Гость вызывает чтобы запросить бросок мяча.
## Хост проверяет владение и передаёт BallController.
func request_throw_ball(direction: Vector3, thrower_vel: Vector3) -> void:
	if is_host:
		_host_process_throw(1, direction, thrower_vel)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_request_throw_ball", direction, thrower_vel)

@rpc("any_peer", "reliable")
func rpc_request_throw_ball(direction: Vector3, thrower_vel: Vector3) -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	_host_process_throw(sender_id, direction, thrower_vel)

func _host_process_throw(peer_id: int, direction: Vector3, thrower_vel: Vector3) -> void:
	# Запрещаем бросок только во время паузы после гола или после окончания матча
	var gr_phase = GameRules.current_phase
	if gr_phase == GameRules.MatchPhase.GOAL_PAUSED or gr_phase == GameRules.MatchPhase.ENDED:
		return
	# Найти мяч
	var tree = get_tree()
	if not tree:
		return
	var ball = _get_football_ball()
	if not ball:
		return
	# Проверить что именно этот peer является носителем
	var carrier_pid = ball.get("carrier_peer_id") if "carrier_peer_id" in ball else 0
	var is_carrier = (carrier_pid == peer_id) or (peer_id == 1 and carrier_pid == 0)
	if not is_carrier and ball.get("carrier"):
		var c = ball.carrier
		var c_pid = c.get("peer_id") if "peer_id" in c else (c.get("net_peer_id") if "net_peer_id" in c else 0)
		if c_pid == peer_id:
			is_carrier = true
	if not is_carrier:
		return
	# Выполнить бросок авторитетно
	if ball.has_method("throw_ball"):
		ball.throw_ball(direction.normalized(), thrower_vel)

## Игрок нажал кнопку паса: хост сам проверяет и переключает окно паса
func request_toggle_pass() -> void:
	if is_host:
		_host_process_toggle_pass(1)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_request_toggle_pass")

@rpc("any_peer", "reliable")
func rpc_request_toggle_pass() -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	if sender_id != 0:
		_host_process_toggle_pass(sender_id)

func _host_process_toggle_pass(peer_id: int) -> void:
	var tree = get_tree()
	if not tree:
		return
	var ball = _get_football_ball()
	if ball and ball.has_method("handle_pass_toggle"):
		ball.handle_pass_toggle(peer_id)

# ==============================================================================
# TZ v0.10 §1.3 — Запросы гостя на отбор мяча и гол через хост
# ==============================================================================

## Гость вызывает при физическом касании мяча или соперника-носителя
func request_steal_ball(my_pos: Vector3) -> void:
	if is_host:
		_host_process_steal(1, my_pos)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_request_steal_ball", my_pos)

@rpc("any_peer", "reliable")
func rpc_request_steal_ball(client_pos: Vector3) -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	if sender_id != 0:
		_host_process_steal(sender_id, client_pos)

func _host_process_steal(sender_id: int, client_pos: Vector3) -> void:
	var tree = get_tree()
	if not tree:
		return
	var ball = _get_football_ball()
	if ball and ball.has_method("handle_client_steal_request"):
		ball.handle_client_steal_request(sender_id, client_pos)

## Гость вызывает при влёте с мячом в карман ворот соперника
func request_score_goal(goal_team: String) -> void:
	if is_host:
		_host_process_score_goal(1, goal_team)
	else:
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_request_score_goal", goal_team)

@rpc("any_peer", "reliable")
func rpc_request_score_goal(goal_team: String) -> void:
	if not is_host:
		return
	var sender_id = 0
	var mp = _get_mp()
	if mp and mp.multiplayer_peer != null:
		sender_id = mp.get_remote_sender_id()
	if sender_id != 0:
		_host_process_score_goal(sender_id, goal_team)

func _host_process_score_goal(sender_id: int, goal_team: String) -> void:
	var tree = get_tree()
	if not tree:
		return
	var ball = _get_football_ball()
	if ball and ball.has_method("handle_client_goal_request"):
		ball.handle_client_goal_request(sender_id, goal_team)

# =============================================================================
# Карточка игрока: компактная подписанная визитка для лобби
# =============================================================================

func build_local_signed_card() -> Dictionary:
	var stats: Node = get_node_or_null("/root/StatsService")
	var football_card: Dictionary = {}
	var duel_card: Dictionary = {}
	var trust: String = "UNVERIFIED"
	var author_id: String = ""
	if stats != null:
		if stats.has_method("get_compact_card_dict"):
			football_card = stats.get_compact_card_dict("football")
			duel_card = stats.get_compact_card_dict("duel")
		if stats.has_method("get_trust_status"):
			trust = str(stats.get_trust_status())
		if stats.has_method("get_author_id"):
			author_id = str(stats.get_author_id())

	var input_mode: String = "pad"
	var ir: Node = get_node_or_null("/root/InputRouter")
	if ir != null and ir.has_method("has_device") and not bool(ir.has_device()):
		input_mode = "kbm"

	var payload: Dictionary = {
		"v": 1,
		"author_id": author_id,
		"trust": trust,
		"input": input_mode,
		"avatar_hash": AvatarServiceScript.get_local_hash(),
		"football": football_card,
		"duel": duel_card,
	}
	var payload_json: String = JSON.stringify(payload, "", true)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(payload_json.to_utf8_buffer())
	var payload_sha: String = ctx.finish().hex_encode()

	var priv_key: CryptoKey = StatsAuthorCrypto.get_or_create_key(StatsAuthorCrypto.DEFAULT_PRIV_PATH)
	var pub_pem: String = ""
	var sig_b64: String = ""
	if priv_key != null:
		pub_pem = StatsAuthorCrypto.export_public_pem(priv_key)
		if author_id == "":
			payload["author_id"] = StatsAuthorCrypto.author_id_from_pub(pub_pem)
			payload_json = JSON.stringify(payload, "", true)
			var ctx2 := HashingContext.new()
			ctx2.start(HashingContext.HASH_SHA256)
			ctx2.update(payload_json.to_utf8_buffer())
			payload_sha = ctx2.finish().hex_encode()
		sig_b64 = StatsAuthorCrypto.sign_content("card", payload_sha, priv_key)

	return {
		"payload": payload,
		"pub_key": pub_pem,
		"sig": sig_b64,
	}

static func verify_signed_card(envelope: Dictionary) -> bool:
	if not (envelope.get("payload") is Dictionary):
		return false
	var payload: Dictionary = envelope["payload"]
	var pub_pem: String = str(envelope.get("pub_key", ""))
	var sig_b64: String = str(envelope.get("sig", ""))
	var author_id: String = str(payload.get("author_id", ""))
	if pub_pem == "" or sig_b64 == "" or author_id == "":
		return false
	if StatsAuthorCrypto.author_id_from_pub(pub_pem) != author_id:
		return false
	var payload_json: String = JSON.stringify(payload, "", true)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(payload_json.to_utf8_buffer())
	var payload_sha: String = ctx.finish().hex_encode()
	return StatsAuthorCrypto.verify_content("card", payload_sha, sig_b64, pub_pem)

func get_player_card(peer_id: int) -> Dictionary:
	return player_cards.get(peer_id, {})

func _broadcast_player_cards() -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_player_cards", player_cards)
	player_cards_updated.emit(player_cards)

@rpc("any_peer", "reliable")
func rpc_submit_player_card(envelope: Dictionary) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	var sender_id: int = mp.get_remote_sender_id() if (mp and mp.multiplayer_peer != null) else 0
	if sender_id <= 0:
		return
	if JSON.stringify(envelope).length() > 16384:
		return
	var verified: bool = verify_signed_card(envelope)
	var stored: Dictionary = envelope.duplicate(true)
	if not (stored.get("payload") is Dictionary):
		return
	if not verified:
		stored["payload"]["trust"] = "UNVERIFIED"
	player_cards[sender_id] = stored
	_broadcast_player_cards()

@rpc("authority", "reliable")
func rpc_sync_player_cards(cards: Dictionary) -> void:
	player_cards.clear()
	for k in cards.keys():
		player_cards[int(k)] = cards[k]
	player_cards_updated.emit(player_cards)

## Возвращает текущий пинг (RTT в мс) игрока относительно хоста, либо -1 если ещё не измерен.
func get_peer_ping(peer_id: int) -> int:
	if peer_id == 1:
		return 0 if is_network_active else -1
	if not peer_pings.has(peer_id):
		return -1
	return int(peer_pings[peer_id])

## Форматирует пинг для UI (лобби и Tab): хост, бот, значение в мс или ожидание.
static func format_ping_text(ping_ms: int, is_bot: bool = false, is_host_peer: bool = false) -> String:
	if is_bot:
		return I18nScript.t("BOT")
	if is_host_peer:
		return I18nScript.t("0 ms / Host")
	if ping_ms < 0:
		return I18nScript.t("… ms")
	return I18nScript.t("%d ms") % ping_ms

## Возвращает цвет индикации пинга (< 60 мс зелёный, 60–120 мс жёлтый, > 120 мс красный).
static func get_ping_color(ping_ms: int, is_bot: bool = false, is_host_peer: bool = false) -> Color:
	if is_bot:
		return Color(0.58, 0.66, 0.76)
	if is_host_peer:
		return Color(0.35, 0.92, 0.48)
	if ping_ms < 0:
		return Color(0.62, 0.68, 0.78)
	if ping_ms < 60:
		return Color(0.35, 0.92, 0.48)
	if ping_ms <= 120:
		return Color(0.98, 0.82, 0.25)
	return Color(1.0, 0.38, 0.35)

func _record_peer_ping_sample(peer_id: int, rtt_ms: int) -> int:
	var clamped: int = clampi(rtt_ms, 0, PING_MAX_CLAMP_MS)
	var prev: int = int(peer_pings.get(peer_id, -1))
	var smoothed: int = clamped if prev < 0 else int(round(lerpf(float(prev), float(clamped), PING_EMA_ALPHA)))
	peer_pings[peer_id] = smoothed
	return smoothed

func _send_ping_probe_to_peer(peer_id: int, seq_override: int = -1, now_ms: int = -1) -> bool:
	if not is_host or not is_network_active or peer_id <= 1:
		return false
	var mp = _get_mp()
	if not is_inside_tree() or _peer == null or mp == null or mp.multiplayer_peer == null:
		return false
	if is_webrtc_session and not has_active_webrtc_connection(peer_id):
		return false
	var seq: int = seq_override
	if seq < 0:
		_ping_seq += 1
		seq = _ping_seq
	var ts_ms: int = now_ms if now_ms >= 0 else Time.get_ticks_msec()
	_ping_pending[peer_id] = {"seq": seq, "sent_ms": ts_ms}
	rpc_id(peer_id, "rpc_ping_probe", seq)
	return true

func _tick_host_ping_probes(delta: float) -> void:
	if _ping_dirty:
		_ping_broadcast_delay -= delta
		if _ping_broadcast_delay <= 0.0:
			_ping_dirty = false
			_ping_broadcast_delay = 0.0
			_broadcast_pings()
	_ping_probe_acc += delta
	if _ping_probe_acc < PING_INTERVAL_SEC:
		return
	_ping_probe_acc = 0.0
	var mp = _get_mp()
	if not is_inside_tree() or _peer == null or mp == null or mp.multiplayer_peer == null:
		return
	var rtc_peers: Dictionary = {}
	if is_webrtc_session:
		for rtc_pid in get_connected_webrtc_peers():
			rtc_peers[rtc_pid] = true
		if rtc_peers.is_empty():
			return
	_ping_seq += 1
	var round_seq: int = _ping_seq
	var now_ms: int = Time.get_ticks_msec()
	var sent_any: bool = false
	for pid_val in players.keys():
		var pid: int = int(pid_val)
		if pid <= 1:
			continue
		var p_info: Resource = players[pid_val]
		if p_info != null and ("is_bot" in p_info) and bool(p_info.is_bot):
			continue
		if is_webrtc_session and not rtc_peers.has(pid):
			continue
		_ping_pending[pid] = {"seq": round_seq, "sent_ms": now_ms}
		rpc_id(pid, "rpc_ping_probe", round_seq)
		sent_any = true
	if sent_any:
		_ping_broadcast_delay = PING_BROADCAST_DEBOUNCE_SEC

func _broadcast_pings() -> void:
	peer_pings[1] = 0
	pings_updated.emit(peer_pings)
	if not is_host or not is_network_active:
		return
	var mp = _get_mp()
	if not is_inside_tree() or _peer == null or mp == null or mp.multiplayer_peer == null:
		return
	if is_webrtc_session:
		for rtc_pid in get_connected_webrtc_peers():
			rpc_id(rtc_pid, "rpc_sync_pings", peer_pings)
	else:
		rpc("rpc_sync_pings", peer_pings)

@rpc("authority", "unreliable")
func rpc_ping_probe(seq: int) -> void:
	if is_host or not is_network_active:
		return
	var mp = _get_mp()
	if not is_inside_tree() or _peer == null or mp == null or mp.multiplayer_peer == null:
		return
	if is_webrtc_session and not has_active_webrtc_connection(1):
		return
	rpc_id(1, "rpc_ping_reply", seq)

@rpc("any_peer", "unreliable")
func rpc_ping_reply(seq: int) -> void:
	if not is_host or not is_network_active:
		return
	var mp = _get_mp()
	if mp == null or mp.multiplayer_peer == null:
		return
	var sender_id: int = mp.get_remote_sender_id()
	if sender_id <= 1 or not _ping_pending.has(sender_id):
		return
	var entry: Dictionary = _ping_pending[sender_id]
	if int(entry.get("seq", -1)) != seq:
		return
	var sent_ms: int = int(entry.get("sent_ms", 0))
	_ping_pending.erase(sender_id)
	var rtt_ms: int = maxi(0, Time.get_ticks_msec() - sent_ms)
	_record_peer_ping_sample(sender_id, rtt_ms)
	_ping_dirty = true
	if _ping_pending.is_empty():
		_ping_dirty = false
		_ping_broadcast_delay = 0.0
		_broadcast_pings()

@rpc("authority", "unreliable_ordered")
func rpc_sync_pings(pings: Dictionary) -> void:
	if is_host:
		return
	peer_pings.clear()
	peer_pings[1] = 0
	for k in pings.keys():
		var pid: int = int(k)
		peer_pings[pid] = clampi(int(pings[k]), 0, PING_MAX_CLAMP_MS)
	pings_updated.emit(peer_pings)

func _log_net(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"NET", lvl, evt, data)



# ==============================================================================
# Система аватарок игроков (hash-first обмен <= 16 КБ с кэшем и валидацией)
# ==============================================================================

func get_peer_avatar_hash(peer_id: int) -> String:
	if peer_avatar_hashes.has(peer_id):
		return str(peer_avatar_hashes[peer_id])
	if players.has(peer_id):
		var p = players[peer_id]
		if "avatar_hash" in p:
			return str(p.avatar_hash)
	return ""


func get_peer_avatar_texture(peer_id: int, is_bot: bool = false) -> ImageTexture:
	if is_bot:
		return AvatarServiceScript.get_default_texture(true)
	var is_local: bool = (not is_network_active and peer_id <= 1) or (is_network_active and peer_id == my_peer_id)
	if is_local:
		return AvatarServiceScript.get_local_texture()
	return AvatarServiceScript.get_texture_for_hash(get_peer_avatar_hash(peer_id), false)


func validate_and_store_peer_avatar(peer_id: int, avatar_hash: String, bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or bytes.size() > AvatarServiceScript.NET_MAX_BYTES:
		_log_net(2, "avatar_rejected_size", {"peer_id": peer_id, "bytes": bytes.size()})
		return false
	var check: Dictionary = AvatarServiceScript.validate_and_cache_net_bytes(bytes, avatar_hash)
	if not bool(check.get("ok", false)):
		_log_net(2, "avatar_rejected_invalid", {"peer_id": peer_id, "err": str(check.get("error", ""))})
		return false
	var h: String = str(check.get("hash", ""))
	if h.is_empty():
		return false
	_peer_avatar_bytes[h] = bytes
	peer_avatar_hashes[peer_id] = h
	if players.has(peer_id) and "avatar_hash" in players[peer_id]:
		players[peer_id].avatar_hash = h
	_cleanup_unused_avatar_bytes()
	_log_net(1, "avatar_stored", {"peer_id": peer_id, "hash": h, "bytes": bytes.size()})
	return true


func notify_local_avatar_changed() -> void:
	AvatarServiceScript.ensure_local_loaded()
	var h: String = AvatarServiceScript.get_local_hash()
	var b: PackedByteArray = AvatarServiceScript.get_local_net_bytes()
	if not is_network_active:
		avatars_updated.emit(peer_avatar_hashes)
		return
	if is_host:
		if h.is_empty() or b.is_empty() or b.size() > AvatarServiceScript.NET_MAX_BYTES:
			peer_avatar_hashes.erase(1)
			if players.has(1) and "avatar_hash" in players[1]:
				players[1].avatar_hash = ""
			_cleanup_unused_avatar_bytes()
			_broadcast_avatar_hash(1, "")
		else:
			_peer_avatar_bytes[h] = b
			peer_avatar_hashes[1] = h
			if players.has(1) and "avatar_hash" in players[1]:
				players[1].avatar_hash = h
			_cleanup_unused_avatar_bytes()
			_broadcast_avatar_hash(1, h)
		_broadcast_lobby()
		avatars_updated.emit(peer_avatar_hashes)
	else:
		if h.is_empty():
			peer_avatar_hashes.erase(my_peer_id)
		else:
			peer_avatar_hashes[my_peer_id] = h
		if players.has(my_peer_id) and "avatar_hash" in players[my_peer_id]:
			players[my_peer_id].avatar_hash = h
		var mp = _get_mp()
		if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
			rpc_id(1, "rpc_announce_avatar_hash", h)
		avatars_updated.emit(peer_avatar_hashes)


func _cleanup_unused_avatar_bytes() -> void:
	var active_hashes: Dictionary = {}
	for pid in peer_avatar_hashes.keys():
		var h: String = str(peer_avatar_hashes[pid])
		if not h.is_empty():
			active_hashes[h] = true
	for k in _peer_avatar_bytes.keys():
		if not active_hashes.has(k):
			_peer_avatar_bytes.erase(k)


func _broadcast_avatar_hash(peer_id: int, avatar_hash: String, skip_peer_id: int = -1) -> void:
	if not is_host or not is_network_active:
		return
	var mp = _get_mp()
	if not is_inside_tree() or _peer == null or mp == null or mp.multiplayer_peer == null:
		return
	if is_webrtc_session:
		for rtc_pid in get_connected_webrtc_peers():
			if int(rtc_pid) != skip_peer_id:
				rpc_id(int(rtc_pid), "rpc_sync_avatar_hash", peer_id, avatar_hash)
	else:
		if skip_peer_id <= 0:
			rpc("rpc_sync_avatar_hash", peer_id, avatar_hash)
		else:
			for pid in players.keys():
				var pid_i: int = int(pid)
				if pid_i <= 1 or pid_i == skip_peer_id:
					continue
				var p_info = players[pid]
				if p_info != null and ("is_bot" in p_info) and bool(p_info.is_bot):
					continue
				rpc_id(pid_i, "rpc_sync_avatar_hash", peer_id, avatar_hash)


func _request_missing_avatar_downloads() -> void:
	if is_host or not is_network_active:
		return
	var mp = _get_mp()
	if not is_inside_tree() or _peer == null or mp == null or mp.multiplayer_peer == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	for pid in peer_avatar_hashes.keys():
		var h: String = str(peer_avatar_hashes[pid])
		if h.is_empty() or AvatarServiceScript.has_cached_hash(h):
			continue
		if _pending_avatar_requests.has(h) and (now_ms - int(_pending_avatar_requests[h])) < 10000:
			continue
		_pending_avatar_requests[h] = now_ms
		rpc_id(1, "rpc_request_avatar_download", h)


func _handle_host_avatar_hash(sender_id: int, raw_hash: String) -> void:
	if not is_host or sender_id <= 1:
		return
	var clean_h: String = raw_hash.strip_edges()
	var current_h: String = str(peer_avatar_hashes.get(sender_id, ""))
	if clean_h.is_empty():
		if not current_h.is_empty() or (players.has(sender_id) and not str(players[sender_id].avatar_hash).is_empty()):
			peer_avatar_hashes.erase(sender_id)
			if players.has(sender_id) and "avatar_hash" in players[sender_id]:
				players[sender_id].avatar_hash = ""
			_cleanup_unused_avatar_bytes()
			_broadcast_avatar_hash(sender_id, "")
			_broadcast_lobby()
			avatars_updated.emit(peer_avatar_hashes)
		return
	if current_h == clean_h and _peer_avatar_bytes.has(clean_h):
		return
	if _peer_avatar_bytes.has(clean_h):
		peer_avatar_hashes[sender_id] = clean_h
		if players.has(sender_id) and "avatar_hash" in players[sender_id]:
			players[sender_id].avatar_hash = clean_h
		_broadcast_avatar_hash(sender_id, clean_h)
		_broadcast_lobby()
		avatars_updated.emit(peer_avatar_hashes)
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp != null and mp.multiplayer_peer != null:
		rpc_id(sender_id, "rpc_request_avatar_upload", clean_h)


@rpc("any_peer", "reliable")
func rpc_announce_avatar_hash(avatar_hash: String) -> void:
	if not is_host or not is_network_active:
		return
	var mp = _get_mp()
	var sender_id: int = mp.get_remote_sender_id() if (mp and mp.multiplayer_peer != null) else 0
	if sender_id <= 1 or not players.has(sender_id):
		return
	_handle_host_avatar_hash(sender_id, avatar_hash)


@rpc("authority", "reliable")
func rpc_request_avatar_upload(_avatar_hash: String) -> void:
	if is_host or not is_network_active:
		return
	AvatarServiceScript.ensure_local_loaded()
	var local_h: String = AvatarServiceScript.get_local_hash()
	if local_h.is_empty():
		return
	var bytes: PackedByteArray = AvatarServiceScript.get_local_net_bytes()
	if bytes.is_empty() or bytes.size() > AvatarServiceScript.NET_MAX_BYTES:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp != null and mp.multiplayer_peer != null:
		rpc_id(1, "rpc_submit_avatar_bytes", local_h, bytes)


@rpc("any_peer", "call_remote", "reliable", 1)
func rpc_submit_avatar_bytes(avatar_hash: String, bytes: PackedByteArray) -> void:
	if not is_host or not is_network_active:
		return
	var mp = _get_mp()
	var sender_id: int = mp.get_remote_sender_id() if (mp and mp.multiplayer_peer != null) else 0
	if sender_id <= 1 or not players.has(sender_id):
		return
	if not validate_and_store_peer_avatar(sender_id, avatar_hash, bytes):
		return
	var stored_h: String = str(peer_avatar_hashes.get(sender_id, ""))
	_broadcast_avatar_hash(sender_id, stored_h)
	_broadcast_lobby()
	avatars_updated.emit(peer_avatar_hashes)


@rpc("authority", "reliable")
func rpc_sync_avatar_hash(peer_id: int, avatar_hash: String) -> void:
	if is_host:
		return
	var clean_h: String = avatar_hash.strip_edges()
	if clean_h.is_empty():
		peer_avatar_hashes.erase(peer_id)
		if players.has(peer_id) and "avatar_hash" in players[peer_id]:
			players[peer_id].avatar_hash = ""
		avatars_updated.emit(peer_avatar_hashes)
		return
	peer_avatar_hashes[peer_id] = clean_h
	if players.has(peer_id) and "avatar_hash" in players[peer_id]:
		players[peer_id].avatar_hash = clean_h
	if AvatarServiceScript.has_cached_hash(clean_h):
		avatars_updated.emit(peer_avatar_hashes)
	else:
		_request_missing_avatar_downloads()


@rpc("any_peer", "reliable")
func rpc_request_avatar_download(avatar_hash: String) -> void:
	if not is_host or not is_network_active:
		return
	var mp = _get_mp()
	var sender_id: int = mp.get_remote_sender_id() if (mp and mp.multiplayer_peer != null) else 0
	if sender_id <= 1:
		return
	var clean_h: String = avatar_hash.strip_edges()
	if not _peer_avatar_bytes.has(clean_h):
		return
	var bytes: PackedByteArray = _peer_avatar_bytes[clean_h]
	if bytes.is_empty() or bytes.size() > AvatarServiceScript.NET_MAX_BYTES:
		return
	if is_inside_tree() and _peer != null and mp != null and mp.multiplayer_peer != null:
		rpc_id(sender_id, "rpc_receive_avatar_bytes", clean_h, bytes)


@rpc("authority", "call_remote", "reliable", 1)
func rpc_receive_avatar_bytes(avatar_hash: String, bytes: PackedByteArray) -> void:
	if is_host:
		return
	_pending_avatar_requests.erase(avatar_hash)
	var check: Dictionary = AvatarServiceScript.validate_and_cache_net_bytes(bytes, avatar_hash)
	if not bool(check.get("ok", false)):
		_log_net(2, "avatar_client_rejected", {"hash": avatar_hash, "err": str(check.get("error", ""))})
		return
	avatars_updated.emit(peer_avatar_hashes)


# ==============================================================================
# Режим «Заморозка»: настройки лобби, хост-авторитарная симуляция и 4 RPC
# ==============================================================================

func _reset_freeze_runtime_state(free_node: bool = false) -> void:
	_freeze_progress_acc = 0.0
	_freeze_progress_had_active = false
	_freeze_pending_flyby.clear()
	_freeze_map_wait_timer = 0.0
	_freeze_match_started_once = false
	if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		if free_node:
			freeze_tag_manager.queue_free()
			freeze_tag_manager = null
		elif freeze_tag_manager.has_method("reset"):
			freeze_tag_manager.reset()


func ensure_freeze_tag_manager() -> Node:
	if freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		freeze_tag_manager = FreezeTagManagerScript.new()
		freeze_tag_manager.name = "FreezeTagManager"
		add_child(freeze_tag_manager)
	freeze_tag_manager.configure(freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
	_bind_freeze_manager_host_signals()
	return freeze_tag_manager


func _bind_freeze_manager_host_signals() -> void:
	if freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		return
	var pairs: Array = [
		["round_started", Callable(self, "_on_freeze_mgr_round_started")],
		["phase_changed", Callable(self, "_on_freeze_mgr_phase_changed")],
		["runner_headstart_ended", Callable(self, "_on_freeze_mgr_headstart_ended")],
		["player_frozen", Callable(self, "_on_freeze_mgr_player_frozen")],
		["player_unfrozen", Callable(self, "_on_freeze_mgr_player_unfrozen")],
		["player_died", Callable(self, "_on_freeze_mgr_player_died")],
		["player_respawned", Callable(self, "_on_freeze_mgr_player_respawned")],
		["unfreeze_flyby_triggered", Callable(self, "_on_freeze_mgr_flyby_triggered")],
		["round_ended", Callable(self, "_on_freeze_mgr_round_ended")],
		["match_ended", Callable(self, "_on_freeze_mgr_match_ended")],
	]
	for pair in pairs:
		var sig_name: String = str(pair[0])
		var cb: Callable = pair[1]
		if freeze_tag_manager.has_signal(sig_name) and not freeze_tag_manager.is_connected(sig_name, cb):
			freeze_tag_manager.connect(sig_name, cb)


func is_freeze_player_frozen(pid: int) -> bool:
	if not GameRules.is_freeze_tag() or freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		return false
	return freeze_tag_manager.get_player_status(pid) == FreezeTagManagerScript.PlayerStatus.FROZEN


func set_lobby_freeze_settings(rounds: int, round_sec: float, unfreeze_sec_val: float, respawn_en: bool, respawn_sec_val: float) -> void:
	if not is_host:
		return
	var r_clamped: int = clampi(rounds, GameRules.FREEZE_ROUNDS_MIN, GameRules.FREEZE_ROUNDS_MAX)
	if r_clamped % 2 != 0:
		r_clamped = clampi(r_clamped + 1, GameRules.FREEZE_ROUNDS_MIN, GameRules.FREEZE_ROUNDS_MAX)
	var rt_clamped: float = clampf(round_sec, GameRules.FREEZE_ROUND_TIME_MIN, GameRules.FREEZE_ROUND_TIME_MAX)
	var uf_clamped: float = clampf(unfreeze_sec_val, GameRules.FREEZE_UNFREEZE_SEC_MIN, GameRules.FREEZE_UNFREEZE_SEC_MAX)
	var rs_clamped: float = GameRules.clamp_freeze_respawn_sec(respawn_sec_val)
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_sync_freeze_lobby_settings", r_clamped, rt_clamped, uf_clamped, respawn_en, rs_clamped)
	else:
		rpc_sync_freeze_lobby_settings(r_clamped, rt_clamped, uf_clamped, respawn_en, rs_clamped)


@rpc("authority", "call_local", "reliable")
func rpc_sync_freeze_lobby_settings(rounds: int, round_sec: float, unfreeze_sec_val: float, respawn_en: bool, respawn_sec_val: float) -> void:
	freeze_rounds = clampi(rounds, GameRules.FREEZE_ROUNDS_MIN, GameRules.FREEZE_ROUNDS_MAX)
	freeze_round_time_sec = clampf(round_sec, GameRules.FREEZE_ROUND_TIME_MIN, GameRules.FREEZE_ROUND_TIME_MAX)
	freeze_unfreeze_sec = clampf(unfreeze_sec_val, GameRules.FREEZE_UNFREEZE_SEC_MIN, GameRules.FREEZE_UNFREEZE_SEC_MAX)
	freeze_respawn_enabled = bool(respawn_en)
	freeze_respawn_sec = GameRules.clamp_freeze_respawn_sec(respawn_sec_val)
	if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		freeze_tag_manager.configure(freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
	freeze_lobby_settings_changed.emit()
	emit_signal("lobby_updated", players)


func _are_all_human_players_map_ready() -> bool:
	var human_count: int = 0
	for pid in players:
		var p = players[pid]
		if p != null and not p.is_bot:
			human_count += 1
			if not bool(_map_ready.get(pid, false)):
				return false
	return human_count > 0


func start_freeze_network_match() -> void:
	if not is_host or not is_game_started or not GameRules.is_freeze_tag():
		return
	if _freeze_match_started_once:
		return
	_freeze_match_started_once = true
	var mgr: Node = ensure_freeze_tag_manager()
	mgr.reset()
	mgr.configure(freeze_rounds, freeze_round_time_sec, freeze_unfreeze_sec, freeze_respawn_enabled, freeze_respawn_sec)
	for pid in players:
		var p_info = players[pid]
		mgr.register_player(int(pid), str(p_info.team))
	mgr.start_match("blue")


func _tick_freeze_tag_network(delta: float) -> void:
	if not is_game_started or not GameRules.is_freeze_tag():
		return
	if freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		return

	if is_host:
		var ph: int = int(freeze_tag_manager.get("phase"))
		if ph == FreezeTagManagerScript.RoundPhase.IDLE:
			if not _freeze_match_started_once and bool(_map_ready.get(my_peer_id, false)):
				_freeze_map_wait_timer += delta
				if _are_all_human_players_map_ready() or _freeze_map_wait_timer >= 6.0:
					start_freeze_network_match()
			return

		var sync_node = get_node_or_null("/root/DroneStateSync") if is_inside_tree() else null
		if sync_node != null:
			var local_d = sync_node.get("_local_drone_ref")
			if local_d != null and is_instance_valid(local_d):
				if not bool(local_d.get("is_dead")) and not bool(local_d.get("is_frozen")):
					freeze_tag_manager.update_player_position(my_peer_id, (local_d as Node3D).global_position)
			var reg = sync_node.get("registered_drones")
			if reg is Dictionary:
				for pid_v in reg.keys():
					var pid: int = int(pid_v)
					if pid == my_peer_id:
						continue
					var d = reg[pid_v]
					if d == null or not is_instance_valid(d):
						continue
					if bool(d.get("is_dead")) or bool(d.get("is_frozen")):
						continue
					var raw_pos: Vector3
					if ("is_initialized" in d) and bool(d.get("is_initialized")) and ("target_pos" in d):
						raw_pos = d.get("target_pos")
					else:
						raw_pos = (d as Node3D).global_position
					freeze_tag_manager.update_player_position(pid, raw_pos)

		freeze_tag_manager.tick(delta)

		_freeze_progress_acc += delta
		if _freeze_progress_acc >= 0.1:
			_freeze_progress_acc = fmod(_freeze_progress_acc, 0.1)
			_broadcast_freeze_unfreeze_progress()
	else:
		# Плавное локальное обновление таймеров отображения на клиенте
		var c_ph: int = int(freeze_tag_manager.get("phase"))
		if c_ph == FreezeTagManagerScript.RoundPhase.ROUND_COUNTDOWN or c_ph == FreezeTagManagerScript.RoundPhase.ROUND_END:
			freeze_tag_manager.phase_timer = maxf(0.0, float(freeze_tag_manager.phase_timer) - delta)
		elif c_ph == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING:
			var hs: float = float(freeze_tag_manager.runner_headstart_timer)
			if hs > 0.0:
				freeze_tag_manager.runner_headstart_timer = maxf(0.0, hs - delta)
			else:
				freeze_tag_manager.round_elapsed += delta
				freeze_tag_manager.phase_timer = maxf(0.0, float(freeze_tag_manager.phase_timer) - delta)
			for pid_k in freeze_tag_manager.players.keys():
				var entry: Dictionary = freeze_tag_manager.players[pid_k]
				var inv: float = float(entry.get("post_unfreeze_invuln", 0.0))
				if inv > 0.0:
					entry["post_unfreeze_invuln"] = maxf(0.0, inv - delta)
				if int(entry.get("status", 0)) == FreezeTagManagerScript.PlayerStatus.DEAD:
					var rt: float = float(entry.get("respawn_timer", 0.0))
					if rt > 0.0:
						entry["respawn_timer"] = maxf(0.0, rt - delta)


func _broadcast_freeze_round_state_from_mgr() -> void:
	if not is_host or freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		return
	var wins: Dictionary = freeze_tag_manager.get("round_wins") if freeze_tag_manager.get("round_wins") is Dictionary else {}
	var ht: Dictionary = freeze_tag_manager.get("hunter_total_time") if freeze_tag_manager.get("hunter_total_time") is Dictionary else {}
	var r_idx: int = int(freeze_tag_manager.get("round_index"))
	var max_r: int = int(freeze_tag_manager.get("max_rounds"))
	var h_t: String = str(freeze_tag_manager.get("hunter_team"))
	var ph: int = int(freeze_tag_manager.get("phase"))
	var tm: float = float(freeze_tag_manager.get("phase_timer"))
	var wb: int = int(wins.get("blue", 0))
	var wo: int = int(wins.get("orange", 0))
	var tb: float = float(ht.get("blue", 0.0))
	var to: float = float(ht.get("orange", 0.0))
	var hs: float = float(freeze_tag_manager.get("runner_headstart_timer"))
	var lw: String = str(freeze_tag_manager.get("last_round_winner"))
	var lr: String = str(freeze_tag_manager.get("last_round_reason"))
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_freeze_round_state", r_idx, max_r, h_t, ph, tm, wb, wo, tb, to, hs, lw, lr)
	else:
		rpc_freeze_round_state(r_idx, max_r, h_t, ph, tm, wb, wo, tb, to, hs, lw, lr)


func _broadcast_freeze_player_state(pid: int, state_int: int, frozen_pos: Vector3, actor_pid: int) -> void:
	if not is_host:
		return
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_freeze_player_state", pid, state_int, frozen_pos, actor_pid)
	else:
		rpc_freeze_player_state(pid, state_int, frozen_pos, actor_pid)


func _broadcast_freeze_unfreeze_progress() -> void:
	if not is_host or freeze_tag_manager == null or not is_instance_valid(freeze_tag_manager):
		return
	var prog_dict: Dictionary = {}
	for pid_k in freeze_tag_manager.players.keys():
		var pid: int = int(pid_k)
		var entry: Dictionary = freeze_tag_manager.players[pid_k]
		if int(entry.get("status", 0)) != FreezeTagManagerScript.PlayerStatus.FROZEN:
			continue
		var p_val: float = float(entry.get("unfreeze_progress", 0.0))
		var f_val: float = float(entry.get("unfreeze_floor", 0.0))
		var camped: bool = bool(entry.get("is_camped", false))
		var has_fb: bool = _freeze_pending_flyby.has(pid)
		if p_val > 0.001 or f_val > 0.001 or camped or has_fb:
			prog_dict[pid] = {
				"p": p_val,
				"f": f_val,
				"c": camped,
				"fb": has_fb,
			}
	_freeze_pending_flyby.clear()
	if prog_dict.is_empty() and not _freeze_progress_had_active:
		return
	_freeze_progress_had_active = not prog_dict.is_empty()
	var mp = _get_mp()
	if is_inside_tree() and _peer != null and mp and mp.multiplayer_peer != null:
		rpc("rpc_freeze_unfreeze_progress", prog_dict)
	else:
		rpc_freeze_unfreeze_progress(prog_dict)


func _on_freeze_mgr_round_started(_r_idx: int, _max_r: int, _h_team: String) -> void:
	if not is_host:
		return
	_freeze_pending_flyby.clear()
	_freeze_progress_had_active = false
	_broadcast_freeze_round_state_from_mgr()


func _on_freeze_mgr_phase_changed(_new_ph: int, _r_idx: int, _h_team: String) -> void:
	if not is_host:
		return
	_broadcast_freeze_round_state_from_mgr()


func _on_freeze_mgr_headstart_ended(_r_idx: int, _h_team: String) -> void:
	if not is_host:
		return
	_broadcast_freeze_round_state_from_mgr()


func _on_freeze_mgr_player_frozen(victim_id: int, hunter_id: int, frozen_pos: Vector3) -> void:
	if not is_host:
		return
	if players.has(hunter_id):
		var pd_h: Dictionary = freeze_tag_manager.get_player_data(hunter_id)
		players[hunter_id].stat_kills = int(pd_h.get("freezes", players[hunter_id].stat_kills))
	_broadcast_freeze_player_state(victim_id, FreezeTagManagerScript.PlayerStatus.FROZEN, frozen_pos, hunter_id)


func _on_freeze_mgr_player_unfrozen(victim_id: int, rescuer_ids: Array) -> void:
	if not is_host:
		return
	for r_pid_v in rescuer_ids:
		var r_pid: int = int(r_pid_v)
		if players.has(r_pid):
			var pd_r: Dictionary = freeze_tag_manager.get_player_data(r_pid)
			players[r_pid].stat_assists = int(pd_r.get("unfreezes", players[r_pid].stat_assists))
	var actor_pid: int = int(rescuer_ids[0]) if not rescuer_ids.is_empty() else -1
	var pd_v: Dictionary = freeze_tag_manager.get_player_data(victim_id)
	var fpos: Vector3 = pd_v.get("frozen_pos", Vector3.ZERO)
	_broadcast_freeze_player_state(victim_id, FreezeTagManagerScript.PlayerStatus.ALIVE, fpos, actor_pid)


func _on_freeze_mgr_player_died(victim_id: int) -> void:
	if not is_host:
		return
	if players.has(victim_id):
		var pd_d: Dictionary = freeze_tag_manager.get_player_data(victim_id)
		players[victim_id].stat_deaths = int(pd_d.get("deaths", players[victim_id].stat_deaths))
	var actor_code: int = 0 if (freeze_tag_manager != null and freeze_tag_manager.get_respawn_time_left(victim_id) > 0.0) else -1
	_broadcast_freeze_player_state(victim_id, FreezeTagManagerScript.PlayerStatus.DEAD, Vector3.ZERO, actor_code)


func _on_freeze_mgr_player_respawned(pid: int) -> void:
	if not is_host:
		return
	_broadcast_freeze_player_state(pid, FreezeTagManagerScript.PlayerStatus.ALIVE, Vector3.ZERO, -2)


func _on_freeze_mgr_flyby_triggered(victim_id: int, _rescuer_id: int, _boost: float, _progress: float) -> void:
	if not is_host:
		return
	_freeze_pending_flyby[victim_id] = true


func _on_freeze_mgr_round_ended(_r_idx: int, _winner_team: String, _reason: String, _h_team: String, _elapsed: float) -> void:
	if not is_host:
		return
	if bots_enabled and not is_serious_match:
		_refill_freeze_bots_between_rounds()
	_broadcast_freeze_round_state_from_mgr()


func _refill_freeze_bots_between_rounds() -> void:
	if not is_host or not bots_enabled or is_serious_match or not GameRules.is_freeze_tag():
		return
	var blue_c: int = 0
	var orange_c: int = 0
	var max_bot_id: int = 9000
	for pid in players:
		var p = players[pid]
		if int(pid) > max_bot_id and p.is_bot:
			max_bot_id = int(pid)
		if str(p.team) == "blue":
			blue_c += 1
		elif str(p.team) == "orange":
			orange_c += 1
	var added: bool = false
	var next_id: int = max_bot_id + 1
	while blue_c < MAX_PER_TEAM:
		var b_info = PlayerInfoScript.new()
		b_info.peer_id = next_id
		b_info.player_name = "Bot %d" % (next_id - 9000)
		b_info.team = "blue"
		b_info.is_ready = true
		b_info.is_bot = true
		b_info.class_id = "hybrid"
		players[next_id] = b_info
		if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
			freeze_tag_manager.register_player(next_id, "blue")
		next_id += 1
		blue_c += 1
		added = true
	while orange_c < MAX_PER_TEAM:
		var o_info = PlayerInfoScript.new()
		o_info.peer_id = next_id
		o_info.player_name = "Bot %d" % (next_id - 9000)
		o_info.team = "orange"
		o_info.is_ready = true
		o_info.is_bot = true
		o_info.class_id = "hybrid"
		players[next_id] = o_info
		if freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
			freeze_tag_manager.register_player(next_id, "orange")
		next_id += 1
		orange_c += 1
		added = true
	if added:
		_broadcast_lobby()


func _on_freeze_mgr_match_ended(winner_team: String, is_tiebreaker: bool, summary: Dictionary) -> void:
	if not is_host:
		return
	var wins = summary.get("round_wins", {})
	var wb: int = int(wins.get("blue", 0)) if wins is Dictionary else 0
	var wo: int = int(wins.get("orange", 0)) if wins is Dictionary else 0
	var h_times = summary.get("hunter_total_time", {})
	var tb: float = float(h_times.get("blue", 0.0)) if h_times is Dictionary else 0.0
	var to: float = float(h_times.get("orange", 0.0)) if h_times is Dictionary else 0.0
	var max_r: int = int(summary.get("max_rounds", freeze_rounds))
	var r_idx: int = int(summary.get("round_index", max_r))
	var end_reason: String = I18nScript.t("Results of %d rounds (%d : %d)") % [max_r, wb, wo]
	if is_tiebreaker:
		end_reason = I18nScript.t("Tiebreaker — hunter time: Blue %.1fs vs Orange %.1fs") % [tb, to]
	end_match({
		"winner": winner_team,
		"blue": wb,
		"orange": wo,
		"end_reason": end_reason,
		"is_freeze_tag": true,
		"round_wins_blue": wb,
		"round_wins_orange": wo,
		"hunter_time_blue": tb,
		"hunter_time_orange": to,
		"max_rounds": max_r,
		"round_index": r_idx,
		"hunter_team": str(summary.get("hunter_team", "blue")),
		"is_tiebreaker": is_tiebreaker,
	})


@rpc("authority", "call_local", "reliable")
func rpc_freeze_round_state(
	round_idx: int,
	max_rounds_v: int,
	h_team: String,
	ph: int,
	timer_v: float,
	wins_b: int,
	wins_o: int,
	hunt_time_b: float,
	hunt_time_o: float,
	headstart_timer: float = 0.0,
	round_winner: String = "",
	round_reason: String = ""
) -> void:
	var mgr: Node = ensure_freeze_tag_manager()
	if not is_host:
		for pid in players:
			if not mgr.players.has(int(pid)):
				mgr.register_player(int(pid), str(players[pid].team))
		var prev_round: int = int(mgr.round_index)
		var prev_phase: int = int(mgr.phase)
		var prev_hs: float = float(mgr.runner_headstart_timer)
		mgr.max_rounds = maxi(1, max_rounds_v)
		mgr.hunter_team = "orange" if h_team.to_lower() == "orange" else "blue"
		mgr.phase = ph
		mgr.phase_timer = timer_v
		mgr.runner_headstart_timer = headstart_timer
		mgr.round_wins = {"blue": wins_b, "orange": wins_o}
		mgr.hunter_total_time = {"blue": hunt_time_b, "orange": hunt_time_o}
		mgr.last_round_winner = round_winner
		mgr.last_round_reason = round_reason
		mgr.round_index = round_idx
		if round_idx > prev_round:
			mgr.round_elapsed = 0.0
			for pid_k in mgr.players.keys():
				var entry: Dictionary = mgr.players[pid_k]
				entry["status"] = FreezeTagManagerScript.PlayerStatus.ALIVE
				entry["unfreeze_progress"] = 0.0
				entry["unfreeze_floor"] = 0.0
				entry["unfreeze_grace"] = 0.0
				entry["post_unfreeze_invuln"] = 0.0
				entry["camp_timer"] = 0.0
				entry["is_camped"] = false
				entry["respawn_timer"] = 0.0
				entry["round_respawns_used"] = 0
				entry["frozen_pos"] = Vector3.ZERO
			mgr.round_started.emit(round_idx, mgr.max_rounds, mgr.hunter_team)
		if prev_hs > 0.0 and headstart_timer <= 0.0 and ph == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING:
			mgr.runner_headstart_ended.emit(round_idx, mgr.hunter_team)
		if ph != prev_phase:
			if ph == FreezeTagManagerScript.RoundPhase.ROUND_END:
				mgr.round_ended.emit(round_idx, round_winner, round_reason, mgr.hunter_team, float(mgr.round_elapsed))
			mgr.phase_changed.emit(ph, round_idx, mgr.hunter_team)
	freeze_round_state_synced.emit(round_idx, max_rounds_v, h_team, ph, timer_v)


@rpc("authority", "call_local", "reliable")
func rpc_freeze_player_state(pid: int, state_int: int, frozen_pos: Vector3, actor_pid: int) -> void:
	var mgr: Node = ensure_freeze_tag_manager()
	if not is_host:
		if not mgr.players.has(pid):
			var t_str: String = str(players[pid].team) if players.has(pid) else "blue"
			mgr.register_player(pid, t_str)
		var entry: Dictionary = mgr.players[pid]
		if state_int == FreezeTagManagerScript.PlayerStatus.FROZEN:
			entry["status"] = FreezeTagManagerScript.PlayerStatus.FROZEN
			entry["frozen_pos"] = frozen_pos
			entry["pos"] = frozen_pos
			entry["prev_pos"] = frozen_pos
			entry["unfreeze_progress"] = 0.0
			entry["unfreeze_floor"] = 0.0
			entry["is_camped"] = false
			entry["respawn_timer"] = 0.0
			entry["times_frozen"] = int(entry.get("times_frozen", 0)) + 1
			if mgr.players.has(actor_pid):
				var h_entry: Dictionary = mgr.players[actor_pid]
				h_entry["freezes"] = int(h_entry.get("freezes", 0)) + 1
				if players.has(actor_pid):
					players[actor_pid].stat_kills = int(h_entry["freezes"])
			mgr.player_frozen.emit(pid, actor_pid, frozen_pos)
		elif state_int == FreezeTagManagerScript.PlayerStatus.DEAD:
			entry["status"] = FreezeTagManagerScript.PlayerStatus.DEAD
			entry["unfreeze_progress"] = 0.0
			entry["unfreeze_floor"] = 0.0
			entry["is_camped"] = false
			var allow_cli_respawn: bool = mgr.respawn_enabled and actor_pid >= 0
			entry["respawn_timer"] = mgr.respawn_delay_sec if allow_cli_respawn else 0.0
			if allow_cli_respawn and mgr.is_runner(pid):
				entry["round_respawns_used"] = int(entry.get("round_respawns_used", 0)) + 1
			entry["deaths"] = int(entry.get("deaths", 0)) + 1
			if players.has(pid):
				players[pid].stat_deaths = int(entry["deaths"])
			mgr.player_died.emit(pid)
		else:
			if actor_pid == -2:
				entry["status"] = FreezeTagManagerScript.PlayerStatus.ALIVE
				entry["respawn_timer"] = 0.0
				entry["post_unfreeze_invuln"] = GameRules.FREEZE_RESPAWN_IMMUNITY_SEC
				mgr.player_respawned.emit(pid)
			else:
				var was_camped: bool = bool(entry.get("is_camped", false))
				entry["status"] = FreezeTagManagerScript.PlayerStatus.ALIVE
				entry["unfreeze_progress"] = 0.0
				entry["unfreeze_floor"] = 0.0
				entry["is_camped"] = false
				if was_camped:
					mgr.anti_camping_changed.emit(pid, false)
				entry["post_unfreeze_invuln"] = GameRules.FREEZE_POST_UNFREEZE_IMMUNITY_SEC
				var resc_arr: Array = []
				if actor_pid > 0:
					resc_arr.append(actor_pid)
					if mgr.players.has(actor_pid):
						var r_entry: Dictionary = mgr.players[actor_pid]
						r_entry["unfreezes"] = int(r_entry.get("unfreezes", 0)) + 1
						if players.has(actor_pid):
							players[actor_pid].stat_assists = int(r_entry["unfreezes"])
				mgr.player_unfrozen.emit(pid, resc_arr)
	freeze_player_state_synced.emit(pid, state_int, frozen_pos, actor_pid)


@rpc("authority", "unreliable_ordered")
func rpc_freeze_unfreeze_progress(progress_dict: Dictionary) -> void:
	if not is_host and freeze_tag_manager != null and is_instance_valid(freeze_tag_manager):
		for pid_k in progress_dict.keys():
			var pid: int = int(pid_k)
			if not freeze_tag_manager.players.has(pid):
				continue
			var entry: Dictionary = freeze_tag_manager.players[pid]
			var val = progress_dict[pid_k]
			var new_p: float = 0.0
			var new_f: float = float(entry.get("unfreeze_floor", 0.0))
			var new_c: bool = bool(entry.get("is_camped", false))
			var has_fb: bool = false
			if val is Dictionary:
				new_p = clampf(float(val.get("p", 0.0)), 0.0, 1.0)
				new_f = clampf(float(val.get("f", new_f)), 0.0, 1.0)
				new_c = bool(val.get("c", false))
				has_fb = bool(val.get("fb", false))
			else:
				new_p = clampf(float(val), 0.0, 1.0)
			var old_f: float = float(entry.get("unfreeze_floor", 0.0))
			var old_c: bool = bool(entry.get("is_camped", false))
			var old_p: float = float(entry.get("unfreeze_progress", 0.0))
			entry["unfreeze_progress"] = new_p
			entry["unfreeze_floor"] = new_f
			entry["is_camped"] = new_c
			if new_c != old_c:
				freeze_tag_manager.anti_camping_changed.emit(pid, new_c)
			if new_f > old_f:
				var cp_idx: int = 0
				for ci in range(GameRules.FREEZE_UNFREEZE_CHECKPOINTS.size()):
					if new_f >= GameRules.FREEZE_UNFREEZE_CHECKPOINTS[ci] - 0.001:
						cp_idx = ci
				freeze_tag_manager.unfreeze_checkpoint_reached.emit(pid, cp_idx, new_p)
			if has_fb:
				freeze_tag_manager.unfreeze_flyby_triggered.emit(pid, -1, GameRules.FREEZE_FLYBY_BOOST, new_p)
			if absf(new_p - old_p) > 0.0001:
				freeze_tag_manager.unfreeze_progress_changed.emit(pid, new_p, 1 if new_p > old_p else 0)
		for pid_k in freeze_tag_manager.players.keys():
			var pid: int = int(pid_k)
			if progress_dict.has(pid) or progress_dict.has(str(pid)):
				continue
			var entry: Dictionary = freeze_tag_manager.players[pid_k]
			if int(entry.get("status", 0)) == FreezeTagManagerScript.PlayerStatus.FROZEN:
				if bool(entry.get("is_camped", false)):
					entry["is_camped"] = false
					freeze_tag_manager.anti_camping_changed.emit(pid, false)
				var fl: float = float(entry.get("unfreeze_floor", 0.0))
				if float(entry.get("unfreeze_progress", 0.0)) > fl:
					entry["unfreeze_progress"] = fl
					freeze_tag_manager.unfreeze_progress_changed.emit(pid, fl, 0)
	freeze_unfreeze_progress_synced.emit(progress_dict)
