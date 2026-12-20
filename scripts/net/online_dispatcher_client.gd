class_name OnlineDispatcherClient
extends Node

const GameRules = preload("res://autoload/game_rules.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# OnlineDispatcherClient: Клиент диспетчера комнат, кодов OBI-XXX, Matchmaking,
# Google STUN (stun.l.google.com:19302), пула Cloudflare WebSockets и прямого
# UDP-вещания по локальной сети / Wi-Fi (PC <-> Ноутбук).
# ==============================================================================

signal dispatcher_status_changed(connected: bool, mode_label: String)
signal rooms_updated(rooms: Array)
signal room_browser_checked(changed: bool, next_interval_sec: float)
signal room_created_confirmed(room_info: Dictionary)
signal room_join_target_ready(target_info: Dictionary)
signal room_error_received(reason: String)
signal quick_match_status(searching: bool, queue_mode: String, found_count: int, needed_count: int, status_text: String)
signal stun_resolved(external_ip: String, external_port: int)
signal webrtc_signal_received(from_client_id: String, payload: Dictionary)
signal udp_punch_requested(from_client_id: String, ip: String, port: int, room_code: String)

const STUN_HOSTS: Array[String] = [
	"stun.l.google.com",
	"stun1.l.google.com"
]
const STUN_PORT: int = 19302
const LOCAL_WS_PORT: int = 17778
const LAN_UDP_PORTS: Array[int] = [17779, 17780]
const CLOUD_POOL_SIZE: int = 1
const HOST_TAKEOVER_MARGIN: int = 12
const JOIN_CODE_TIMEOUT_SEC: float = 6.0
const JOIN_CODE_RETRY_INTERVAL_SEC: float = 1.2
const ROOM_CONFIRM_RETRY_SEC: float = 1.5
const MAX_QM_HANDOVER_ATTEMPTS: int = 1
const ROOM_BROWSER_FAST_INTERVAL_SEC: float = 4.0
const ROOM_BROWSER_MAX_INTERVAL_SEC: float = 12.0
const ROOM_BROWSER_INTERVAL_STEP_SEC: float = 2.0
const ROOM_BROWSER_LAN_INTERVAL_SEC: float = 2.5
const MATCH_BG_POLL_INTERVAL_SEC: float = 0.5
const ROOM_CLEANUP_INTERVAL_SEC: float = 1.0
const SETTINGS_CFG_PATH: String = "user://settings.cfg"

const DEFAULT_CLOUDFLARE_WS_URL: String = "wss://obi94-lobby.avyvyavayavy.workers.dev"

var cloudflare_ws_url: String = DEFAULT_CLOUDFLARE_WS_URL

signal turn_credentials_received(ok: bool, reason: String)

# TURN/ICE-ключи (Этап 4): список ICE-серверов в формате WebRTC
var turn_ice_servers: Array = []
var turn_has_relay: bool = false
var turn_expires_msec: int = 0
var _turn_request_pending: bool = false
var _turn_request_msec: int = 0
var _turn_last_fail_msec: int = 0

var external_ip: String = ""
var external_port: int = 0
var is_dispatcher_connected: bool = false
var is_using_cloud: bool = false
var my_client_id: String = ""
var cached_rooms: Array = []
var is_searching_quick_match: bool = false
var current_queue_mode: String = ""
var is_quick_match_hosted_room: bool = false

# Пул WebSocket-соединений к Cloudflare (охватывает все V8-изоляты дата-центра)
var _ws_pool: Array[WebSocketPeer] = []
var _opened_sockets: Array[WebSocketPeer] = []
var _duplicate_host_sockets: Array[WebSocketPeer] = []
var _ws_connecting: bool = false
var _ws_connected: bool = false
var _reconnect_timer: float = 0.0
var _active_url: String = ""
var _pending_outbox: Array[Dictionary] = []
var _ws_last_rx_msec: int = 0
var _ws_ping_sent_msec: int = 0
var _ws_awaiting_pong: bool = false

# Кэш обнаруженных открытых комнат: code -> { "room": Dictionary, "seen_msec": int, "from_cloud": bool }
var _known_rooms: Dictionary = {}
var _last_rooms_fingerprint: String = ""
var _has_emitted_rooms_once: bool = false
var _room_browser_active: bool = false
var _app_focused: bool = true
var _room_browser_poll_timer: float = 0.0
var _room_browser_lan_timer: float = 0.0
var _room_browser_interval_sec: float = ROOM_BROWSER_FAST_INTERVAL_SEC
var _room_browser_unchanged_streak: int = 0
var _cloud_rooms_hash: String = ""

# Текущая комната, которую хостит этот игрок (для регулярного heartbeat-обновления)
var _hosted_room: Dictionary = {}
var _host_heartbeat_timer: float = 0.0
var _room_confirm_retry_timer: float = 0.0
var _room_confirmed_once: bool = false
var _last_room_create_msec: int = -10000

# Кэш локальных IP и широковещательных адресов (чтобы не вызывать медленный IP.get_local_interfaces() каждый кадр)
var _cached_local_ips: Array[String] = []
var _cached_bcast_addrs: Array[String] = []
var _lan_ip_cache_msec: int = 0

# Поиск комнаты по коду (ожидание ответа от любого изолята или LAN UDP)
var _pending_join_code: String = ""
var _pending_join_timer: float = 0.0
var _pending_join_retry_timer: float = 0.0
var _join_req_seq: int = 0
var _pending_join_req_id: String = ""

# Таймер быстрого поиска (если открытая комната не найдена за 1.2 с — создаём свою)
var _qm_search_timer: float = 0.0
var _qm_needed_players: int = 2
var _qm_lan_Broadcast_timer: float = 0.0
var _qm_ws_poll_timer: float = 0.0
var _qm_solo_poll_timer: float = 0.0
var _webrtc_poll_active: bool = false
var _webrtc_poll_host_mode: bool = false
var _webrtc_poll_timer: float = 0.0
var _webrtc_poll_boost_timer: float = 0.0
var _qm_takeover_wait_timer: float = 0.0
var _nm_ref: Node = null
var _match_poll_acc: float = 0.0
var _room_cleanup_acc: float = 0.0
var _qm_takeover_queue_mode: String = ""
var _qm_skip_takeover_codes: Array[String] = []
var _qm_jumped_room_codes: Array[String] = []
var _qm_handover_attempts: int = 0
var _qm_failed_handover: bool = false

# Прямой UDP-трансивер для мгновенного обнаружения между ПК и ноутбуком в одной Wi-Fi / LAN сети
var _lan_udp: PacketPeerUDP = null
var _bound_lan_port: int = 0

# Встроенный локальный WebSocket-сервер (резерв при отсутствии интернета)
var _local_tcp_server: TCPServer = null
var _local_ws_peers: Dictionary = {}
var _local_rooms: Dictionary = {}
var _next_local_id: int = 1

# Google STUN UDP-сокет
var _stun_udp: PacketPeerUDP = null
var _stun_tx_id: PackedByteArray = PackedByteArray()
var _stun_wait_timer: float = 0.0
var _stun_active: bool = false
var _stun_send_msec: int = 0
var _stun_rtt_ms: int = 0
var _smoothed_fps: float = 120.0

func _ready() -> void:
	my_client_id = "c_%d_%d_%04d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec(), randi() % 10000]
	_load_dispatcher_config()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_app_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		var was_unfocused: bool = not _app_focused
		_app_focused = true
		if was_unfocused and _should_auto_poll_rooms():
			_room_browser_unchanged_streak = 0
			_room_browser_interval_sec = ROOM_BROWSER_FAST_INTERVAL_SEC
			_room_browser_poll_timer = minf(_room_browser_poll_timer, 0.35)
			_room_browser_lan_timer = minf(_room_browser_lan_timer, 0.1)
	_init_lan_udp()

func _load_dispatcher_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_CFG_PATH) == OK:
		var saved_url = cfg.get_value("network", "cloudflare_ws_url", "")
		if saved_url is String and not saved_url.strip_edges().is_empty():
			cloudflare_ws_url = saved_url.strip_edges()

func save_cloudflare_url(url: String) -> void:
	cloudflare_ws_url = url.strip_edges()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_CFG_PATH)
	cfg.set_value("network", "cloudflare_ws_url", cloudflare_ws_url)
	cfg.save(SETTINGS_CFG_PATH)
	disconnect_dispatcher()
	connect_dispatcher()

static func is_webrtc_extension_available() -> bool:
	if not ClassDB.class_exists("WebRTCPeerConnection"):
		return false
	if FileAccess.file_exists("res://addons/webrtc_native/webrtc_native.gdextension"):
		return true
	return OS.has_feature("web")

# ------------------------------------------------------------------------------
# Инициализация и работа прямого UDP LAN / Wi-Fi обнаружения (ПК <-> Ноутбук)
# ------------------------------------------------------------------------------
func _init_lan_udp() -> void:
	_refresh_lan_ip_cache_if_needed()
	if _lan_udp != null:
		return
	for p in LAN_UDP_PORTS:
		var u := PacketPeerUDP.new()
		u.set_broadcast_enabled(true)
		if u.bind(p, "*") == OK:
			_lan_udp = u
			_bound_lan_port = p
			return
	# Если оба порта заняты — открываем не-привязанный сокет для отправки
	var u_fallback := PacketPeerUDP.new()
	u_fallback.set_broadcast_enabled(true)
	_lan_udp = u_fallback

func _refresh_lan_ip_cache_if_needed() -> void:
	var now_ms := Time.get_ticks_msec()
	if not _cached_bcast_addrs.is_empty() and (now_ms - _lan_ip_cache_msec) < 15000:
		return
	_lan_ip_cache_msec = now_ms
	var res: Array[String] = []
	for iface in IP.get_local_interfaces():
		var addrs = iface.get("addresses", [])
		for a in addrs:
			var s := str(a)
			if not s.contains(":") and not s.begins_with("169.254.") and s != "127.0.0.1":
				if not res.has(s):
					res.append(s)
	_cached_local_ips = res

	var targets: Array[String] = ["127.0.0.1", "255.255.255.255"]
	for ip in _cached_local_ips:
		var parts := ip.split(".")
		if parts.size() == 4:
			var sub_bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not targets.has(sub_bcast):
				targets.append(sub_bcast)
			if parts[0] == "26":
				if not targets.has("26.255.255.255"):
					targets.append("26.255.255.255")
	_cached_bcast_addrs = targets

func _get_my_local_ips() -> Array[String]:
	_refresh_lan_ip_cache_if_needed()
	return _cached_local_ips

func _get_broadcast_addresses() -> Array[String]:
	_refresh_lan_ip_cache_if_needed()
	return _cached_bcast_addrs

func _broadcast_lan_packet(msg: Dictionary) -> void:
	if _lan_udp == null:
		_init_lan_udp()
	if _lan_udp == null:
		return
	msg["sender_cid"] = my_client_id
	var bytes := JSON.stringify(msg).to_utf8_buffer()
	var targets := _get_broadcast_addresses()
	for addr in targets:
		for port in LAN_UDP_PORTS:
			_lan_udp.set_dest_address(addr, port)
			_lan_udp.put_packet(bytes)

func _poll_lan_udp() -> void:
	if _lan_udp == null or _lan_udp.get_available_packet_count() <= 0:
		return
	var my_ips := _get_my_local_ips()
	while _lan_udp.get_available_packet_count() > 0:
		var pkt := _lan_udp.get_packet()
		var sender_ip := _lan_udp.get_packet_ip()
		var raw := pkt.get_string_from_utf8()
		var msg = JSON.parse_string(raw)
		if not (msg is Dictionary):
			continue
		var sender_cid: String = str(msg.get("sender_cid", ""))
		if sender_cid == my_client_id:
			continue
		var t: String = str(msg.get("type", ""))
		match t:
			"lan_room_announce":
				var r = msg.get("room", {})
				if r is Dictionary:
					var r_copy: Dictionary = r.duplicate()
					if not sender_ip.is_empty() and sender_ip != "127.0.0.1" and not my_ips.has(sender_ip):
						r_copy["lan_sender_ip"] = sender_ip
					_ingest_room_entry(r_copy)
			"lan_room_close":
				var code: String = str(msg.get("code", "")).to_upper()
				if _known_rooms.has(code):
					_known_rooms.erase(code)
					_rebuild_cached_rooms()
			"lan_query_rooms":
				if not _hosted_room.is_empty() and not bool(_hosted_room.get("is_started", false)):
					_broadcast_lan_packet({"type": "lan_room_announce", "room": _hosted_room})
			"lan_join_code":
				var wanted_code: String = str(msg.get("code", "")).to_upper()
				if not _hosted_room.is_empty() and str(_hosted_room.get("code", "")).to_upper() == wanted_code:
					_broadcast_lan_packet({"type": "lan_room_announce", "room": _hosted_room})
			"lan_qm_seek":
				var q_mode: String = str(msg.get("queue_mode", ""))
				if not _hosted_room.is_empty() and not bool(_hosted_room.get("is_started", false)):
					if bool(_hosted_room.get("is_public", true)) and str(_hosted_room.get("mode_key", "")) == q_mode:
						_broadcast_lan_packet({"type": "lan_room_announce", "room": _hosted_room})
				elif is_searching_quick_match and current_queue_mode == q_mode and sender_cid != my_client_id:
					# Если оба устройства ищут одновременно — устройство с лучшим рейтингом хоста (а при равенстве — с меньшим ID)
					# сразу создаёт комнату, а второе ждёт её появления
					var my_score: int = get_local_host_score()
					var peer_score: int = int(msg.get("host_score", 50))
					if my_score > peer_score or (my_score == peer_score and my_client_id < sender_cid):
						_qm_search_timer = minf(_qm_search_timer, 0.05)
					else:
						_qm_search_timer = maxf(_qm_search_timer, 1.4)

# ------------------------------------------------------------------------------
# Оценка пригодности устройства как хоста (железо + FPS + сеть/STUN)
# ------------------------------------------------------------------------------
func get_local_host_score() -> int:
	var score: int = 0
	var cores: int = OS.get_processor_count()
	if cores >= 12:
		score += 20
	elif cores >= 8:
		score += 16
	elif cores >= 4:
		score += 10
	else:
		score += 4

	var fps: float = _smoothed_fps
	var eng_fps: float = Engine.get_frames_per_second()
	if eng_fps > 1.0:
		fps = minf(_smoothed_fps, eng_fps)
	if fps >= 110.0:
		score += 35
	elif fps >= 85.0:
		score += 26
	elif fps >= 58.0:
		score += 16
	elif fps >= 40.0:
		score += 6

	var my_ips := _get_my_local_ips()
	if not my_ips.is_empty():
		score += 10
	if not external_ip.is_empty() and external_port > 0:
		score += 20
		if _stun_rtt_ms > 0 and _stun_rtt_ms <= 45:
			score += 15
		elif _stun_rtt_ms > 0 and _stun_rtt_ms <= 90:
			score += 10
		elif _stun_rtt_ms > 0 and _stun_rtt_ms <= 160:
			score += 5

	return clampi(score, 1, 100)

func _can_take_over_solo_room(r: Dictionary) -> bool:
	if int(r.get("players", 1)) != 1:
		return false
	var r_code: String = str(r.get("code", "")).strip_edges().to_upper()
	if not r_code.is_empty() and _qm_skip_takeover_codes.has(r_code):
		return false
	var my_score: int = get_local_host_score()
	var room_score: int = int(r.get("host_score", 50))
	if my_score < room_score + HOST_TAKEOVER_MARGIN:
		return false
	if r.has("lan_sender_ip") or not is_using_cloud:
		return true
	if not external_ip.is_empty() and external_port > 0:
		return true
	var my_ips := _get_my_local_ips()
	var host_ips_raw: String = str(r.get("host_ip", ""))
	for mip in my_ips:
		var parts := mip.split(".")
		if parts.size() == 4:
			var pref := "%s.%s.%s." % [parts[0], parts[1], parts[2]]
			if host_ips_raw.contains(pref):
				return true
	return false

# ------------------------------------------------------------------------------
# Запрос внешнего IP:порта через бесплатный сервер Google STUN (RFC 5389)
# ------------------------------------------------------------------------------
func _build_stun_binding_request() -> PackedByteArray:
	var req := PackedByteArray()
	req.resize(20)
	req[0] = 0x00
	req[1] = 0x01
	req[2] = 0x00
	req[3] = 0x00
	req[4] = 0x21
	req[5] = 0x12
	req[6] = 0xA4
	req[7] = 0x42
	_stun_tx_id.resize(12)
	for i in range(12):
		var b: int = randi() & 0xFF
		_stun_tx_id[i] = b
		req[8 + i] = b
	return req

func _resolve_stun_ipv4() -> String:
	var resolved_ip := IP.resolve_hostname(STUN_HOSTS[0], IP.TYPE_IPV4)
	if resolved_ip.is_empty() or not resolved_ip.is_valid_ip_address():
		resolved_ip = IP.resolve_hostname(STUN_HOSTS[1], IP.TYPE_IPV4)
	if resolved_ip.is_empty() or not resolved_ip.is_valid_ip_address():
		resolved_ip = "74.125.250.129"
	return resolved_ip

func query_google_stun() -> void:
	if _stun_udp != null:
		_stun_udp.close()
	_stun_udp = PacketPeerUDP.new()
	var resolved_ip := _resolve_stun_ipv4()
	var err := _stun_udp.connect_to_host(resolved_ip, STUN_PORT)
	if err != OK:
		_log_net(2, "stun_connect_failed", {"err": err})
		_stun_udp = null
		return

	var req := _build_stun_binding_request()
	_stun_udp.put_packet(req)
	_stun_send_msec = Time.get_ticks_msec()
	_stun_active = true
	_stun_wait_timer = 3.0

func query_google_stun_bound(local_port: int = 0, timeout_ms: int = 350) -> Dictionary:
	var udp := PacketPeerUDP.new()
	var bound_port: int = 0
	var bind_err: Error = ERR_CANT_OPEN
	if local_port > 0:
		bind_err = udp.bind(local_port)
		if bind_err == OK:
			bound_port = local_port
		elif local_port == 7777:
			for cand in range(7778, 7788):
				bind_err = udp.bind(cand)
				if bind_err == OK:
					bound_port = cand
					break
	else:
		for cand in range(7788, 7821):
			bind_err = udp.bind(cand)
			if bind_err == OK:
				bound_port = cand
				break
	if bind_err != OK or bound_port <= 0:
		udp.close()
		_log_net(2, "stun_bound_bind_failed", {"requested_port": local_port, "err": bind_err})
		return {"ok": false, "local_port": local_port}

	var resolved_ip := _resolve_stun_ipv4()
	var dest_err := udp.set_dest_address(resolved_ip, STUN_PORT)
	if dest_err != OK:
		udp.close()
		_log_net(2, "stun_bound_dest_failed", {"local_port": bound_port, "err": dest_err})
		return {"ok": false, "local_port": bound_port}

	var req := _build_stun_binding_request()
	var start_ms := Time.get_ticks_msec()
	udp.put_packet(req)

	var deadline_ms := start_ms + maxi(80, timeout_ms)
	while Time.get_ticks_msec() <= deadline_ms:
		if udp.get_available_packet_count() > 0:
			var pkt := udp.get_packet()
			if pkt.size() >= 20 and pkt[0] == 0x01 and pkt[1] == 0x01:
				var parsed := _parse_stun_binding_response(pkt)
				if not parsed.is_empty():
					var ext_ip := str(parsed.get("ip", ""))
					var ext_port := int(parsed.get("port", 0))
					var rtt := maxi(1, Time.get_ticks_msec() - start_ms)
					external_ip = ext_ip
					external_port = ext_port
					_stun_rtt_ms = rtt
					if not _hosted_room.is_empty():
						_hosted_room["external_ip"] = external_ip
						_hosted_room["external_port"] = external_port
						_hosted_room["host_score"] = get_local_host_score()
					udp.close()
					_log_net(1, "stun_bound_resolved", {"local_port": bound_port, "ip": ext_ip, "port": ext_port, "rtt_ms": rtt})
					emit_signal("stun_resolved", ext_ip, ext_port)
					return {"ok": true, "ip": ext_ip, "port": ext_port, "local_port": bound_port, "rtt_ms": rtt}
		OS.delay_msec(5)

	udp.close()
	_log_net(2, "stun_bound_timeout", {"local_port": bound_port})
	return {"ok": false, "local_port": bound_port}

func _poll_stun(delta: float) -> void:
	if not _stun_active or _stun_udp == null:
		return
	_stun_wait_timer -= delta
	if _stun_wait_timer <= 0.0:
		_log_net(2, "stun_timeout", {})
		_stun_active = false
		_stun_udp.close()
		_stun_udp = null
		return

	while _stun_udp.get_available_packet_count() > 0:
		var pkt := _stun_udp.get_packet()
		if pkt.size() >= 20 and pkt[0] == 0x01 and pkt[1] == 0x01:
			var parsed := _parse_stun_binding_response(pkt)
			if not parsed.is_empty():
				external_ip = str(parsed.get("ip", ""))
				external_port = int(parsed.get("port", 0))
				if _stun_send_msec > 0:
					_stun_rtt_ms = maxi(1, Time.get_ticks_msec() - _stun_send_msec)
				if not _hosted_room.is_empty():
					_hosted_room["external_ip"] = external_ip
					_hosted_room["external_port"] = external_port
					_hosted_room["host_score"] = get_local_host_score()
				_stun_active = false
				_stun_udp.close()
				_stun_udp = null
				_log_net(1, "stun_resolved", {"ip": external_ip, "port": external_port, "rtt_ms": _stun_rtt_ms})
				emit_signal("stun_resolved", external_ip, external_port)
				return

func _parse_stun_binding_response(pkt: PackedByteArray) -> Dictionary:
	var msg_len: int = (int(pkt[2]) << 8) | int(pkt[3])
	var offset: int = 20
	var end: int = mini(pkt.size(), 20 + msg_len)
	while offset + 4 <= end:
		var attr_type: int = (int(pkt[offset]) << 8) | int(pkt[offset + 1])
		var attr_len: int = (int(pkt[offset + 2]) << 8) | int(pkt[offset + 3])
		var val_start: int = offset + 4
		if val_start + attr_len > end:
			break
		if (attr_type == 0x0020 or attr_type == 0x0001) and attr_len >= 8:
			var family: int = pkt[val_start + 1]
			if family == 0x01:
				var raw_port: int = (int(pkt[val_start + 2]) << 8) | int(pkt[val_start + 3])
				var port: int = (raw_port ^ 0x2112) if attr_type == 0x0020 else raw_port
				var magic: Array[int] = [0x21, 0x12, 0xA4, 0x42]
				var octets: Array[String] = []
				for i in range(4):
					var b: int = pkt[val_start + 4 + i]
					if attr_type == 0x0020:
						b = b ^ magic[i]
					octets.append(str(b))
				return {
					"ip": "%s.%s.%s.%s" % [octets[0], octets[1], octets[2], octets[3]],
					"port": port
				}
		var padded_len: int = (attr_len + 3) & ~3
		offset = val_start + padded_len
	return {}

# ------------------------------------------------------------------------------
# Подключение к диспетчеру (Пул Cloudflare + локальный сервер + LAN UDP)
# ------------------------------------------------------------------------------
func connect_dispatcher() -> void:
	_init_lan_udp()
	query_google_stun()
	if not _ws_pool.is_empty() and (_ws_connected or _ws_connecting):
		if _ws_connected:
			if _room_browser_active or is_searching_quick_match:
				_send_ws_all({"type": "list_rooms", "hash": _cloud_rooms_hash if _room_browser_active else ""})
			_broadcast_lan_packet({"type": "lan_query_rooms"})
		return

	_ws_pool.clear()
	_opened_sockets.clear()
	_duplicate_host_sockets.clear()
	var pool_count: int = 1
	if not cloudflare_ws_url.is_empty():
		_active_url = cloudflare_ws_url
		is_using_cloud = true
		pool_count = CLOUD_POOL_SIZE
	else:
		_ensure_local_dispatcher_running()
		_active_url = "ws://127.0.0.1:%d" % LOCAL_WS_PORT
		is_using_cloud = false
		pool_count = 1

	for _i in range(pool_count):
		var w := WebSocketPeer.new()
		if w.connect_to_url(_active_url) == OK:
			_ws_pool.append(w)

	if _ws_pool.is_empty() and is_using_cloud:
		_ensure_local_dispatcher_running()
		_active_url = "ws://127.0.0.1:%d" % LOCAL_WS_PORT
		is_using_cloud = false
		var w_loc := WebSocketPeer.new()
		if w_loc.connect_to_url(_active_url) == OK:
			_ws_pool.append(w_loc)

	if _ws_pool.is_empty():
		_ws_connecting = false
		_ws_connected = false
		is_dispatcher_connected = false
		_log_net(2, "dispatcher_offline", {"cloud_configured": not cloudflare_ws_url.is_empty()})
		emit_signal("dispatcher_status_changed", false, I18nScript.t("Offline (LAN active)"))
		return

	_ws_connecting = true
	_ws_connected = false
	_ws_awaiting_pong = false
	_ws_ping_sent_msec = 0
	_broadcast_lan_packet({"type": "lan_query_rooms"})

func disconnect_dispatcher() -> void:
	is_searching_quick_match = false
	current_queue_mode = ""
	for w in _ws_pool:
		w.close()
	_ws_pool.clear()
	_opened_sockets.clear()
	_duplicate_host_sockets.clear()
	_ws_connecting = false
	_ws_connected = false
	_ws_awaiting_pong = false
	_ws_ping_sent_msec = 0
	_ws_last_rx_msec = 0
	_cloud_rooms_hash = ""
	is_dispatcher_connected = false
	emit_signal("dispatcher_status_changed", false, I18nScript.t("Disconnected"))

func _is_in_active_match() -> bool:
	if is_searching_quick_match or not _pending_join_code.is_empty() or _webrtc_poll_boost_timer > 0.0:
		return false
	if not is_instance_valid(_nm_ref) and is_inside_tree():
		_nm_ref = get_node_or_null("/root/NetworkManager")
	return is_instance_valid(_nm_ref) and bool(_nm_ref.get("is_game_started"))

func _process(delta: float) -> void:
	if delta > 0.0005 and delta < 0.5:
		_smoothed_fps = lerpf(_smoothed_fps, minf(1.0 / delta, 240.0), 0.08)
	if _is_in_active_match():
		_match_poll_acc += delta
		if _match_poll_acc < MATCH_BG_POLL_INTERVAL_SEC:
			return
		var poll_dt: float = _match_poll_acc
		_match_poll_acc = 0.0
		_poll_stun(poll_dt)
		_poll_lan_udp()
		_poll_local_dispatcher_server()
		_poll_ws_pool(poll_dt)
		_tick_timers(poll_dt)
		return
	_match_poll_acc = 0.0
	_poll_stun(delta)
	_poll_lan_udp()
	_poll_local_dispatcher_server()
	_poll_ws_pool(delta)
	_tick_timers(delta)

func _poll_ws_pool(delta: float) -> void:
	if _ws_pool.is_empty():
		if _reconnect_timer > 0.0:
			_reconnect_timer -= delta
			if _reconnect_timer <= 0.0:
				connect_dispatcher()
		return

	var any_open := false
	var all_closed := true

	for w in _ws_pool:
		w.poll()
		var st := w.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			any_open = true
			all_closed = false
			if not _opened_sockets.has(w):
				_opened_sockets.append(w)
				_ws_last_rx_msec = Time.get_ticks_msec()
				_ws_awaiting_pong = false
				w.send_text(JSON.stringify({"type": "hello", "client_id": my_client_id, "version": GameRules.GAME_VERSION}))
				if not _hosted_room.is_empty() and not _duplicate_host_sockets.has(w):
					w.send_text(JSON.stringify({"type": "create_room", "room": _hosted_room}))
			while w.get_available_packet_count() > 0:
				_ws_last_rx_msec = Time.get_ticks_msec()
				_ws_awaiting_pong = false
				var raw := w.get_packet().get_string_from_utf8()
				var parsed = JSON.parse_string(raw)
				if parsed is Dictionary:
					_handle_server_message(parsed, w)
		elif st == WebSocketPeer.STATE_CONNECTING or st == WebSocketPeer.STATE_CLOSING:
			all_closed = false

	if any_open and not _ws_connected:
		_ws_connected = true
		_ws_connecting = false
		_ws_last_rx_msec = Time.get_ticks_msec()
		_ws_awaiting_pong = false
		is_dispatcher_connected = true
		var mode_lbl := "Cloudflare Online" if is_using_cloud else I18nScript.t("Local Dispatcher (Auto)")
		_log_net(1, "dispatcher_connected", {"cloud": is_using_cloud, "url": _active_url, "pool": _ws_pool.size()})
		emit_signal("dispatcher_status_changed", true, mode_lbl)
		for queued_msg in _pending_outbox:
			_send_ws_all(queued_msg)
		_pending_outbox.clear()
		if _room_browser_active or is_searching_quick_match:
			_send_ws_all({"type": "list_rooms", "hash": _cloud_rooms_hash if _room_browser_active else ""})
	elif all_closed:
		_ws_pool.clear()
		_opened_sockets.clear()
		_duplicate_host_sockets.clear()
		_ws_connecting = false
		_ws_connected = false
		_ws_awaiting_pong = false
		_ws_ping_sent_msec = 0
		_cloud_rooms_hash = ""
		is_dispatcher_connected = false
		_log_net(2, "dispatcher_disconnected", {"cloud": is_using_cloud})
		emit_signal("dispatcher_status_changed", false, I18nScript.t("Reconnecting..."))
		_reconnect_timer = 1.5

func _send_ws_all(msg: Dictionary) -> void:
	var sent_any := false
	var is_create_msg := (str(msg.get("type", "")) == "create_room")
	var txt := JSON.stringify(msg)
	for w in _ws_pool:
		if w != null and w.get_ready_state() == WebSocketPeer.STATE_OPEN:
			if is_create_msg and _duplicate_host_sockets.has(w):
				continue
			w.send_text(txt)
			sent_any = true
	if not sent_any:
		# create_room при открытии сокета уже отправляется из _poll_ws_pool на основе _hosted_room
		if not is_create_msg:
			_pending_outbox.append(msg)
		if _ws_pool.is_empty() or (not _ws_connected and not _ws_connecting):
			connect_dispatcher()

func _force_reconnect_zombie_ws() -> void:
	_log_net(2, "dispatcher_zombie_reconnect", {"cloud": is_using_cloud})
	for w in _ws_pool:
		if w != null:
			w.close()
	_ws_pool.clear()
	_opened_sockets.clear()
	_duplicate_host_sockets.clear()
	_ws_connecting = false
	_ws_connected = false
	_ws_awaiting_pong = false
	_ws_ping_sent_msec = 0
	_cloud_rooms_hash = ""
	is_dispatcher_connected = false
	emit_signal("dispatcher_status_changed", false, I18nScript.t("Reconnecting..."))
	_reconnect_timer = 0.2

func _tick_timers(delta: float) -> void:
	# 0. Проверка «зависшего» WebSocket на мобильном интернете (ping/pong keepalive)
	if _ws_connected and is_using_cloud:
		var now_ws_ms: int = Time.get_ticks_msec()
		var critical_wait: bool = (not _hosted_room.is_empty() and not _room_confirmed_once) or not _pending_join_code.is_empty() or _webrtc_poll_active
		var idle_threshold_ms: int = 7000 if critical_wait else 18000
		if not _ws_awaiting_pong:
			if _ws_last_rx_msec > 0 and (now_ws_ms - _ws_last_rx_msec) >= idle_threshold_ms:
				_ws_awaiting_pong = true
				_ws_ping_sent_msec = now_ws_ms
				_send_ws_all({"type": "ping", "ts": now_ws_ms})
		elif (now_ws_ms - _ws_ping_sent_msec) >= 9000:
			_force_reconnect_zombie_ws()
			return

	# 1. Heartbeat хоста комнаты (каждые 12 с рассылает актуальное состояние без пересоздания комнаты)
	if not _hosted_room.is_empty() and not bool(_hosted_room.get("is_started", false)):
		if not _room_confirmed_once and _ws_connected:
			_room_confirm_retry_timer -= delta
			if _room_confirm_retry_timer <= 0.0:
				_room_confirm_retry_timer = ROOM_CONFIRM_RETRY_SEC
				_send_ws_all({"type": "create_room", "room": _hosted_room})
		_host_heartbeat_timer -= delta
		if _host_heartbeat_timer <= 0.0:
			_host_heartbeat_timer = 12.0
			if not external_ip.is_empty():
				_hosted_room["external_ip"] = external_ip
				_hosted_room["external_port"] = external_port
			_hosted_room["host_score"] = get_local_host_score()
			_send_ws_all({"type": "update_room", "room": _hosted_room})
			_broadcast_lan_packet({"type": "lan_room_announce", "room": _hosted_room})
			if is_quick_match_hosted_room:
				_send_ws_all({"type": "list_rooms"})
		if is_quick_match_hosted_room and int(_hosted_room.get("players", 1)) <= 1:
			_qm_solo_poll_timer -= delta
			if _qm_solo_poll_timer <= 0.0:
				_qm_solo_poll_timer = 3.0
				_send_ws_all({"type": "list_rooms"})
				_broadcast_lan_packet({"type": "lan_query_rooms"})
		if _qm_takeover_wait_timer > 0.0:
			if int(_hosted_room.get("players", 1)) > 1 or _qm_failed_handover or _qm_handover_attempts >= MAX_QM_HANDOVER_ATTEMPTS:
				_qm_takeover_wait_timer = 0.0
			else:
				_qm_takeover_wait_timer -= delta
				if _qm_takeover_wait_timer <= 0.0:
					var fallback_room := _find_matching_open_room(_qm_takeover_queue_mode, true)
					if not fallback_room.is_empty():
						var fb_code: String = str(fallback_room.get("code", "")).strip_edges().to_upper()
						if not fb_code.is_empty():
							if not _qm_skip_takeover_codes.has(fb_code):
								_qm_skip_takeover_codes.append(fb_code)
							if not _qm_jumped_room_codes.has(fb_code):
								_qm_jumped_room_codes.append(fb_code)
						_qm_handover_attempts += 1
						is_quick_match_hosted_room = false
						emit_signal("room_join_target_ready", fallback_room)

	# 2. Таймаут и повторный запрос поиска комнаты по коду OBI-XXX
	if not _pending_join_code.is_empty():
		_pending_join_timer -= delta
		if _pending_join_timer <= 0.0:
			var failed_code := _pending_join_code
			_pending_join_code = ""
			_pending_join_req_id = ""
			_pending_join_retry_timer = 0.0
			_log_net(2, "join_code_timeout", {"code": failed_code})
			emit_signal("room_error_received", I18nScript.t("Room with code %s was not found or is closed.") % failed_code)
		else:
			_pending_join_retry_timer -= delta
			if _pending_join_retry_timer <= 0.0:
				_pending_join_retry_timer = JOIN_CODE_RETRY_INTERVAL_SEC
				_send_ws_all({"type": "join_room", "code": _pending_join_code, "req_id": _pending_join_req_id, "client_id": my_client_id})
				_broadcast_lan_packet({"type": "lan_join_code", "code": _pending_join_code})

	# 3. Быстрый поиск (Matchmaking)
	if is_searching_quick_match:
		_qm_lan_Broadcast_timer -= delta
		if _qm_lan_Broadcast_timer <= 0.0:
			_qm_lan_Broadcast_timer = 0.6
			_broadcast_lan_packet({"type": "lan_query_rooms"})
			_broadcast_lan_packet({
				"type": "lan_qm_seek",
				"queue_mode": current_queue_mode,
				"needed": _qm_needed_players,
				"host_score": get_local_host_score()
			})
		_qm_ws_poll_timer -= delta
		if _qm_ws_poll_timer <= 0.0:
			_qm_ws_poll_timer = 2.5
			_send_ws_all({"type": "list_rooms"})

		# Проверяем, появилась ли подходящая открытая комната
		var match_room := _find_matching_open_room(current_queue_mode)
		if not match_room.is_empty():
			_try_accept_or_takeover_quick_match_room(match_room)
			return

		_qm_search_timer -= delta
		if _qm_search_timer <= 0.0:
			# Если открытой комнаты нет — автоматически создаём открытую комнату этого режима и ждём соперников!
			var q_mode := current_queue_mode
			is_searching_quick_match = false
			is_quick_match_hosted_room = true
			_log_net(1, "quick_match_auto_host", {"queue_mode": q_mode})
			emit_signal("room_join_target_ready", {
				"action": "auto_host_quick_match",
				"queue_mode": q_mode
			})

	# 3.5. Опрос кросс-шард сигналов WebRTC (только пока идёт рукопожатие или хост в лобби)
	if _webrtc_poll_boost_timer > 0.0:
		_webrtc_poll_boost_timer = maxf(0.0, _webrtc_poll_boost_timer - delta)
	if _webrtc_poll_active and is_using_cloud and _ws_connected:
		_webrtc_poll_timer -= delta
		if _webrtc_poll_timer <= 0.0:
			var is_fast: bool = (not _webrtc_poll_host_mode) or (_webrtc_poll_boost_timer > 0.0)
			_webrtc_poll_timer = 0.25 if is_fast else 1.2
			_send_ws_all({"type": "signal_poll", "client_id": my_client_id})

	# 3.6. Умный авто-опрос списка комнат (строго при открытой вкладке списка и сфокусированном окне)
	if _should_auto_poll_rooms():
		_room_browser_lan_timer -= delta
		if _room_browser_lan_timer <= 0.0:
			_room_browser_lan_timer = ROOM_BROWSER_LAN_INTERVAL_SEC
			_broadcast_lan_packet({"type": "lan_query_rooms"})
		if _ws_connected:
			_room_browser_poll_timer -= delta
			if _room_browser_poll_timer <= 0.0:
				_room_browser_poll_timer = _room_browser_interval_sec
				_send_ws_all({"type": "list_rooms", "hash": _cloud_rooms_hash})

	# 4. Очистка устаревших комнат (не обновлявшихся более 26 секунд при heartbeat 12 с)
	if not _known_rooms.is_empty():
		_room_cleanup_acc += delta
		if _room_cleanup_acc >= ROOM_CLEANUP_INTERVAL_SEC:
			_room_cleanup_acc = 0.0
			var now_ms := Time.get_ticks_msec()
			var expired: Array[String] = []
			for code in _known_rooms.keys():
				var entry: Dictionary = _known_rooms[code]
				if now_ms - int(entry.get("seen_msec", 0)) > 26000:
					expired.append(code)
			if not expired.is_empty():
				for code in expired:
					_known_rooms.erase(code)
				_rebuild_cached_rooms()

# ------------------------------------------------------------------------------
# Обработка и объединение комнат из всех изолятов Cloudflare и LAN UDP
# ------------------------------------------------------------------------------
func _ingest_room_entry(r: Dictionary, from_cloud: bool = false) -> void:
	var code: String = str(r.get("code", "")).strip_edges().to_upper()
	if code.is_empty():
		return
	var mkey: String = str(r.get("mode_key", ""))
	var is_ser: bool = bool(r.get("is_serious", false)) or mkey.ends_with(":serious")
	r["is_serious"] = is_ser
	if is_ser and not mkey.is_empty() and not mkey.ends_with(":serious"):
		r["mode_key"] = mkey + ":serious"
	if not my_client_id.is_empty() and str(r.get("host_client_id", "")) == my_client_id and _hosted_room.is_empty():
		if _known_rooms.has(code):
			_known_rooms.erase(code)
			_rebuild_cached_rooms()
		return

	# Если мы ждём входа по этому коду (приватная или открытая комната) — сразу подключаемся!
	if not _pending_join_code.is_empty() and code == _pending_join_code:
		if not bool(r.get("is_started", false)) and int(r.get("players", 1)) < int(r.get("max_players", 8)):
			_pending_join_code = ""
			_pending_join_req_id = ""
			_pending_join_retry_timer = 0.0
			emit_signal("room_join_target_ready", r)
			return

	if bool(r.get("is_started", false)):
		if _known_rooms.has(code):
			_known_rooms.erase(code)
			_rebuild_cached_rooms()
		return

	# Сохраняем и публичные, и приватные комнаты в _known_rooms (чтобы знать lan_sender_ip при входе по коду!),
	# а в публичную таблицу cached_rooms попадают только is_public == true.
	var prev_from_cloud: bool = false
	if _known_rooms.has(code):
		var prev_entry: Dictionary = _known_rooms[code]
		prev_from_cloud = bool(prev_entry.get("from_cloud", false))
		var prev_r: Dictionary = prev_entry.get("room", {})
		if prev_r.has("lan_sender_ip") and not r.has("lan_sender_ip"):
			r["lan_sender_ip"] = prev_r["lan_sender_ip"]
		if not str(prev_r.get("owner_cid", "")).is_empty() and str(r.get("owner_cid", "")).is_empty():
			r["owner_cid"] = prev_r["owner_cid"]
	_known_rooms[code] = {
		"room": r,
		"seen_msec": Time.get_ticks_msec(),
		"from_cloud": from_cloud or prev_from_cloud
	}

	if bool(r.get("is_public", true)):
		_rebuild_cached_rooms()

		# Если мы создали комнату через «Быстрый поиск» и сидим одни (1 игрок),
		# а в сети появилась другая комната того же режима с лучшим рейтингом хоста (или тем же рейтингом и меньшим кодом) —
		# автоматически переходим к ней, чтобы хостом был игрок с лучшим ПК и связью!
		if is_quick_match_hosted_room and not _hosted_room.is_empty() and not _qm_failed_handover and _qm_handover_attempts < MAX_QM_HANDOVER_ATTEMPTS:
			var my_code: String = str(_hosted_room.get("code", ""))
			var my_players: int = int(_hosted_room.get("players", 1))
			if my_players <= 1 and code != my_code and not _qm_jumped_room_codes.has(code) and str(r.get("mode_key", "")) == str(_hosted_room.get("mode_key", "")):
				if int(r.get("players", 1)) < int(r.get("max_players", 8)):
					var my_score: int = int(_hosted_room.get("host_score", get_local_host_score()))
					var other_score: int = int(r.get("host_score", 50))
					if other_score > my_score or (other_score == my_score and code < my_code):
						_qm_jumped_room_codes.append(code)
						_qm_handover_attempts += 1
						is_quick_match_hosted_room = false
						_qm_takeover_wait_timer = 0.0
						var handover_target: Dictionary = r.duplicate()
						handover_target["is_host_handover"] = true
						handover_target["handover_queue_mode"] = str(_hosted_room.get("mode_key", ""))
						emit_signal("room_join_target_ready", handover_target)

func _rebuild_cached_rooms(force_emit: bool = false) -> void:
	var list: Array = []
	var fp_parts: Array[String] = []
	for code in _known_rooms.keys():
		var r: Dictionary = _known_rooms[code].get("room", {})
		if bool(r.get("is_public", true)) and not bool(r.get("is_started", false)):
			list.append(r)
			fp_parts.append("%s|%s|%s|%s|%s|%s|%s|%d|%d|%d" % [
				str(r.get("code", "")),
				str(r.get("room_name", "")),
				str(r.get("host_name", "")),
				str(r.get("mode_key", "")),
				str(r.get("mode_title", "")),
				"1" if bool(r.get("is_serious", false)) else "0",
				str(r.get("map_name", "")),
				int(r.get("players", 1)),
				int(r.get("max_players", 8)),
				int(r.get("host_score", 0))
			])
	cached_rooms = list
	fp_parts.sort()
	var new_fp := ";".join(fp_parts)
	if force_emit or not _has_emitted_rooms_once or new_fp != _last_rooms_fingerprint:
		var changed := new_fp != _last_rooms_fingerprint
		_has_emitted_rooms_once = true
		_last_rooms_fingerprint = new_fp
		if changed:
			_room_browser_unchanged_streak = 0
			_room_browser_interval_sec = ROOM_BROWSER_FAST_INTERVAL_SEC
		emit_signal("rooms_updated", cached_rooms)

func _find_matching_open_room(q_mode: String, skip_jumped: bool = false) -> Dictionary:
	var my_code: String = str(_hosted_room.get("code", ""))
	var best_room: Dictionary = {}
	var best_score: int = -1
	for code in _known_rooms.keys():
		if code == my_code:
			continue
		if skip_jumped and _qm_jumped_room_codes.has(code):
			continue
		var r: Dictionary = _known_rooms[code].get("room", {})
		if bool(r.get("is_public", true)) and not bool(r.get("is_started", false)):
			if str(r.get("mode_key", "")) == q_mode and int(r.get("players", 1)) < int(r.get("max_players", 8)):
				var s: int = int(r.get("host_score", 50))
				if best_room.is_empty() or s > best_score:
					best_score = s
					best_room = r
	return best_room

func _try_accept_or_takeover_quick_match_room(match_room: Dictionary) -> void:
	var q_mode := current_queue_mode
	is_searching_quick_match = false
	if _can_take_over_solo_room(match_room):
		var r_code: String = str(match_room.get("code", "")).strip_edges().to_upper()
		if not r_code.is_empty() and not _qm_skip_takeover_codes.has(r_code):
			_qm_skip_takeover_codes.append(r_code)
		_qm_takeover_queue_mode = q_mode
		_qm_takeover_wait_timer = 4.5
		is_quick_match_hosted_room = true
		emit_signal("room_join_target_ready", {
			"action": "auto_host_quick_match",
			"queue_mode": q_mode
		})
		return
	emit_signal("room_join_target_ready", match_room)

# ------------------------------------------------------------------------------
# Команды клиента к диспетчеру
# ------------------------------------------------------------------------------
func _is_window_focused_and_visible() -> bool:
	if not _app_focused:
		return false
	if DisplayServer.get_name() != "headless":
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
			return false
		if not DisplayServer.window_is_focused():
			return false
	return true

func _should_auto_poll_rooms() -> bool:
	if not _room_browser_active:
		return false
	if not _hosted_room.is_empty():
		return false
	if is_searching_quick_match:
		return false
	if not _pending_join_code.is_empty():
		return false
	return _is_window_focused_and_visible()

func set_room_browser_active(active: bool) -> void:
	if _room_browser_active == active:
		return
	_room_browser_active = active
	if active:
		_room_browser_unchanged_streak = 0
		_room_browser_interval_sec = ROOM_BROWSER_FAST_INTERVAL_SEC
		_room_browser_poll_timer = ROOM_BROWSER_FAST_INTERVAL_SEC
		_room_browser_lan_timer = ROOM_BROWSER_LAN_INTERVAL_SEC

func is_room_browser_active() -> bool:
	return _room_browser_active

func get_room_browser_interval_sec() -> float:
	return _room_browser_interval_sec

func is_room_browser_paused_by_focus() -> bool:
	return _room_browser_active and not _is_window_focused_and_visible()

func request_room_list() -> void:
	_room_browser_unchanged_streak = 0
	_room_browser_interval_sec = ROOM_BROWSER_FAST_INTERVAL_SEC
	_room_browser_poll_timer = ROOM_BROWSER_FAST_INTERVAL_SEC
	_room_browser_lan_timer = ROOM_BROWSER_LAN_INTERVAL_SEC
	if _ws_connected:
		_send_ws_all({"type": "list_rooms", "hash": _cloud_rooms_hash})
	elif not _ws_connecting:
		connect_dispatcher()
	_broadcast_lan_packet({"type": "lan_query_rooms"})
	_rebuild_cached_rooms(false)

func _sanitize_room_payload(payload: Dictionary) -> void:
	for k in ["title", "room_name", "name"]:
		if payload.has(k):
			var s := str(payload[k]).replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
			if s.length() > 32:
				s = s.substr(0, 32)
			payload[k] = s
	if payload.has("host_name"):
		var hn := str(payload["host_name"]).replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
		if hn.length() > 20:
			hn = hn.substr(0, 20)
		payload["host_name"] = hn

func register_hosted_room(room_data: Dictionary) -> void:
	var now_msec: int = Time.get_ticks_msec()
	var incoming_code: String = str(room_data.get("code", ""))
	if not incoming_code.is_empty() and incoming_code != str(_hosted_room.get("code", "")) and (now_msec - _last_room_create_msec) < 3500:
		return
	_last_room_create_msec = now_msec
	if not _ws_connected:
		connect_dispatcher()
	_duplicate_host_sockets.clear()
	_room_confirmed_once = false
	var payload := room_data.duplicate()
	_sanitize_room_payload(payload)
	payload["host_client_id"] = my_client_id
	payload["external_ip"] = external_ip
	payload["external_port"] = external_port
	if not payload.has("host_score"):
		payload["host_score"] = get_local_host_score()
	_hosted_room = payload
	_host_heartbeat_timer = 12.0
	_room_confirm_retry_timer = ROOM_CONFIRM_RETRY_SEC
	_log_net(1, "register_hosted_room", {"code": str(payload.get("code", "")), "mode": str(payload.get("mode_key", "")), "public": bool(payload.get("is_public", true))})
	_send_ws_all({
		"type": "create_room",
		"room": payload
	})
	_broadcast_lan_packet({
		"type": "lan_room_announce",
		"room": payload
	})

func update_hosted_room(room_data: Dictionary) -> void:
	var payload := room_data.duplicate()
	_sanitize_room_payload(payload)
	payload["host_client_id"] = my_client_id
	payload["external_ip"] = external_ip
	payload["external_port"] = external_port
	if not payload.has("host_score"):
		payload["host_score"] = get_local_host_score()
	_hosted_room = payload
	if int(payload.get("players", 1)) > 1:
		is_quick_match_hosted_room = false
		_qm_takeover_wait_timer = 0.0
	if bool(payload.get("is_started", false)):
		is_quick_match_hosted_room = false
		_qm_takeover_wait_timer = 0.0
		_send_ws_all({"type": "close_room", "code": str(payload.get("code", "")), "host_client_id": my_client_id})
		_broadcast_lan_packet({"type": "lan_room_close", "code": str(payload.get("code", ""))})
		return
	_send_ws_all({
		"type": "update_room",
		"room": payload
	})
	_broadcast_lan_packet({
		"type": "lan_room_announce",
		"room": payload
	})

func unregister_hosted_room(room_code: String = "") -> void:
	var c := room_code if not room_code.is_empty() else str(_hosted_room.get("code", ""))
	_hosted_room.clear()
	_duplicate_host_sockets.clear()
	_room_confirmed_once = false
	_room_confirm_retry_timer = 0.0
	_last_room_create_msec = -10000
	is_quick_match_hosted_room = false
	_qm_takeover_wait_timer = 0.0
	if not c.is_empty() and _known_rooms.has(c):
		_known_rooms.erase(c)
		_rebuild_cached_rooms()
	_send_ws_all({
		"type": "close_room",
		"code": c,
		"host_client_id": my_client_id
	})
	_broadcast_lan_packet({
		"type": "lan_room_close",
		"code": c
	})

func request_join_by_code(code: String) -> void:
	var clean := code.strip_edges().to_upper()
	if clean.is_empty():
		emit_signal("room_error_received", I18nScript.t("Enter room code (for example, OBI-581)"))
		return
	if not clean.begins_with("OBI-") and clean.length() == 3 and clean.is_valid_int():
		clean = "OBI-" + clean

	# Если комната уже известна в кэше — подключаемся мгновенно!
	if _known_rooms.has(clean):
		var r_cached: Dictionary = _known_rooms[clean].get("room", {})
		if not r_cached.is_empty() and not bool(r_cached.get("is_started", false)):
			_log_net(1, "join_code_cache_hit", {"code": clean})
			emit_signal("room_join_target_ready", r_cached)
			return

	_log_net(1, "join_code_requested", {"code": clean})
	_join_req_seq += 1
	_pending_join_req_id = "jr_%d" % _join_req_seq
	_pending_join_code = clean
	_pending_join_timer = JOIN_CODE_TIMEOUT_SEC
	_pending_join_retry_timer = JOIN_CODE_RETRY_INTERVAL_SEC
	if not _ws_connected:
		connect_dispatcher()
	_send_ws_all({
		"type": "join_room",
		"code": clean,
		"req_id": _pending_join_req_id,
		"client_id": my_client_id
	})
	_broadcast_lan_packet({
		"type": "lan_join_code",
		"code": clean
	})

func start_quick_match(queue_mode: String, _player_name: String, needed_players: int = 2) -> void:
	_log_net(1, "quick_match_started", {"queue_mode": queue_mode, "needed": needed_players})
	is_searching_quick_match = true
	current_queue_mode = queue_mode
	_qm_needed_players = needed_players
	_qm_skip_takeover_codes.clear()
	_qm_jumped_room_codes.clear()
	_qm_handover_attempts = 0
	_qm_failed_handover = false
	_qm_takeover_wait_timer = 0.0
	if not _ws_connected:
		connect_dispatcher()

	# Проверяем сразу, есть ли уже открытая комната нужного режима
	var immediate := _find_matching_open_room(queue_mode)
	if not immediate.is_empty():
		_try_accept_or_takeover_quick_match_room(immediate)
		return

	_qm_search_timer = 1.2 + randf_range(0.0, 0.4)
	_qm_lan_Broadcast_timer = 0.0
	_qm_ws_poll_timer = 0.2
	emit_signal("quick_match_status", true, queue_mode, 1, needed_players, I18nScript.t("Searching for an open room or opponent..."))
	_send_ws_all({"type": "list_rooms"})
	_broadcast_lan_packet({"type": "lan_query_rooms"})
	_broadcast_lan_packet({
		"type": "lan_qm_seek",
		"queue_mode": queue_mode,
		"needed": needed_players,
		"host_score": get_local_host_score()
	})

func cancel_quick_match() -> void:
	is_searching_quick_match = false
	current_queue_mode = ""
	_qm_handover_attempts = 0
	_qm_failed_handover = false
	emit_signal("quick_match_status", false, "", 0, 0, I18nScript.t("Search cancelled"))

func notify_quick_match_handover_failed(failed_code: String = "") -> void:
	_qm_failed_handover = true
	_qm_takeover_wait_timer = 0.0
	var clean := failed_code.strip_edges().to_upper()
	if not clean.is_empty():
		if not _qm_jumped_room_codes.has(clean):
			_qm_jumped_room_codes.append(clean)
		if not _qm_skip_takeover_codes.has(clean):
			_qm_skip_takeover_codes.append(clean)
	_log_net(2, "quick_match_handover_failed", {"code": clean, "attempts": _qm_handover_attempts})

func send_webrtc_signal(target_client_id: String, signal_data: Dictionary, room_code: String = "") -> void:
	var msg: Dictionary = {
		"type": "signal",
		"target_id": target_client_id,
		"client_id": my_client_id,
		"payload": signal_data
	}
	if not room_code.is_empty():
		msg["room_code"] = room_code.strip_edges().to_upper()
	_send_ws_all(msg)

## Запрашивает временные TURN-ключи у диспетчера (Этап 4.1). Кэшируется на сессию:
## повторный запрос уходит только если ключа нет или он скоро истечёт; после отказа — пауза 60 с.
func request_turn_credentials() -> void:
	var now: int = Time.get_ticks_msec()
	if _turn_request_pending and now - _turn_request_msec < 10000:
		return
	if has_valid_turn_credentials(300):
		emit_signal("turn_credentials_received", true, "")
		return
	if _turn_last_fail_msec > 0 and now - _turn_last_fail_msec < 60000:
		return
	_turn_request_pending = true
	_turn_request_msec = now
	_send_ws_all({"type": "turn_credentials_request"})

func has_valid_turn_credentials(min_left_sec: int = 0) -> bool:
	return not turn_ice_servers.is_empty() and Time.get_ticks_msec() + min_left_sec * 1000 < turn_expires_msec

func is_turn_request_pending() -> bool:
	return _turn_request_pending

func set_webrtc_signal_polling(enabled: bool, is_host_role: bool = false) -> void:
	_webrtc_poll_active = enabled
	_webrtc_poll_host_mode = is_host_role
	if not enabled:
		_webrtc_poll_boost_timer = 0.0
		_webrtc_poll_timer = 0.0
	else:
		_webrtc_poll_timer = 0.1

func boost_webrtc_signal_polling(duration_sec: float = 8.0) -> void:
	if _webrtc_poll_active:
		_webrtc_poll_boost_timer = maxf(_webrtc_poll_boost_timer, duration_sec)
		_webrtc_poll_timer = minf(_webrtc_poll_timer, 0.05)

func send_udp_punch_signal(target_client_id: String, room_code: String, client_ip: String, client_port: int) -> void:
	_send_ws_all({
		"type": "signal",
		"target_id": target_client_id,
		"client_id": my_client_id,
		"room_code": room_code.strip_edges().to_upper(),
		"payload": {
			"kind": "udp_punch",
			"ip": client_ip,
			"port": client_port,
			"room_code": room_code.strip_edges().to_upper()
		}
	})

# ------------------------------------------------------------------------------
# Обработка ответов от диспетчера
# ------------------------------------------------------------------------------
func _handle_server_message(msg: Dictionary, source_ws: WebSocketPeer = null) -> void:
	var t: String = str(msg.get("type", ""))
	match t:
		"pong":
			pass
		"rooms_unchanged":
			var unchanged_hash: String = str(msg.get("hash", ""))
			if not unchanged_hash.is_empty():
				_cloud_rooms_hash = unchanged_hash
			var now_ms_unchanged: int = Time.get_ticks_msec()
			for k_code in _known_rooms.keys():
				var entry: Dictionary = _known_rooms[k_code]
				if bool(entry.get("from_cloud", false)):
					entry["seen_msec"] = now_ms_unchanged
			_room_browser_unchanged_streak += 1
			_room_browser_interval_sec = minf(
				ROOM_BROWSER_MAX_INTERVAL_SEC,
				ROOM_BROWSER_FAST_INTERVAL_SEC + float(_room_browser_unchanged_streak) * ROOM_BROWSER_INTERVAL_STEP_SEC
			)
			emit_signal("room_browser_checked", false, _room_browser_interval_sec)
		"rooms_list":
			var prev_fp: String = _last_rooms_fingerprint
			var was_init: bool = _has_emitted_rooms_once
			_cloud_rooms_hash = str(msg.get("hash", ""))
			var arr = msg.get("rooms", [])
			if arr is Array:
				var seen_cloud_codes: Dictionary = {}
				for item in arr:
					if item is Dictionary:
						var item_code: String = str((item as Dictionary).get("code", "")).strip_edges().to_upper()
						if not item_code.is_empty():
							seen_cloud_codes[item_code] = true
						_ingest_room_entry(item, true)
				if is_using_cloud and source_ws != null:
					var my_hosted_code: String = str(_hosted_room.get("code", "")).strip_edges().to_upper()
					var now_ms_list: int = Time.get_ticks_msec()
					var stale_codes: Array[String] = []
					for k_code in _known_rooms.keys():
						var code_str: String = str(k_code)
						if seen_cloud_codes.has(code_str) or code_str == my_hosted_code:
							continue
						var entry: Dictionary = _known_rooms[code_str]
						var r_entry: Dictionary = entry.get("room", {})
						if bool(r_entry.get("is_public", true)) and not r_entry.has("lan_sender_ip"):
							if now_ms_list - int(entry.get("seen_msec", 0)) > 4000:
								stale_codes.append(code_str)
					for sc in stale_codes:
						_known_rooms.erase(sc)
				_rebuild_cached_rooms(false)
				var changed: bool = (not was_init) or (_last_rooms_fingerprint != prev_fp)
				if changed:
					_room_browser_unchanged_streak = 0
					_room_browser_interval_sec = ROOM_BROWSER_FAST_INTERVAL_SEC
				else:
					_room_browser_unchanged_streak += 1
					_room_browser_interval_sec = minf(
						ROOM_BROWSER_MAX_INTERVAL_SEC,
						ROOM_BROWSER_FAST_INTERVAL_SEC + float(_room_browser_unchanged_streak) * ROOM_BROWSER_INTERVAL_STEP_SEC
					)
				emit_signal("room_browser_checked", changed, _room_browser_interval_sec)
		"room_created":
			var r = msg.get("room", {})
			if r is Dictionary:
				var wanted_code: String = str(_hosted_room.get("code", "")).strip_edges().to_upper()
				var returned_code: String = str(r.get("code", "")).strip_edges().to_upper()
				if not wanted_code.is_empty() and returned_code != wanted_code:
					if _ws_pool.size() > 1 or _room_confirmed_once:
						# Этот сокет попал в тот же изолят Cloudflare, где другой наш сокет уже зарегистрировал wanted_code.
						# Сразу закрываем лишнюю копию на этом сокете!
						if source_ws != null:
							if not _duplicate_host_sockets.has(source_ws):
								_duplicate_host_sockets.append(source_ws)
							if source_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
								source_ws.send_text(JSON.stringify({"type": "close_room"}))
						return
					elif not returned_code.is_empty():
						_hosted_room["code"] = returned_code
				if not str(r.get("owner_cid", "")).is_empty() and not _hosted_room.is_empty():
					_hosted_room["owner_cid"] = str(r.get("owner_cid", ""))
				_ingest_room_entry(r)
				if not _room_confirmed_once:
					_room_confirmed_once = true
					_room_confirm_retry_timer = 0.0
					_log_net(1, "dispatcher_room_confirmed", {"code": returned_code})
					emit_signal("room_created_confirmed", r)
		"join_target":
			var r = msg.get("room", {})
			if r is Dictionary:
				var c := str(r.get("code", "")).strip_edges().to_upper()
				if _known_rooms.has(c):
					var prev_r: Dictionary = _known_rooms[c].get("room", {})
					if prev_r.has("lan_sender_ip") and not r.has("lan_sender_ip"):
						r["lan_sender_ip"] = prev_r["lan_sender_ip"]
				if not _pending_join_code.is_empty() and c == _pending_join_code:
					_pending_join_code = ""
					_pending_join_req_id = ""
					_pending_join_retry_timer = 0.0
					is_searching_quick_match = false
					_log_net(1, "dispatcher_join_target_ready", {"code": c})
					emit_signal("room_join_target_ready", r)
				elif is_searching_quick_match:
					_pending_join_code = ""
					_pending_join_retry_timer = 0.0
					_try_accept_or_takeover_quick_match_room(r)
		"signal":
			var from_id: String = str(msg.get("from_id", ""))
			var payload = msg.get("payload", {})
			if payload is Dictionary:
				if str(payload.get("kind", "")) == "udp_punch":
					var p_ip: String = str(payload.get("ip", "")).strip_edges()
					var p_port: int = int(payload.get("port", 0))
					var p_code: String = str(payload.get("room_code", "")).strip_edges().to_upper()
					if p_port > 0 and p_ip.is_valid_ip_address():
						emit_signal("udp_punch_requested", from_id, p_ip, p_port, p_code)
				else:
					emit_signal("webrtc_signal_received", from_id, payload)
		"turn_credentials":
			_turn_request_pending = false
			if bool(msg.get("ok", false)) and msg.get("ice_servers", []) is Array:
				turn_ice_servers = msg.get("ice_servers", [])
				turn_has_relay = bool(msg.get("has_turn", false))
				turn_expires_msec = Time.get_ticks_msec() + int(msg.get("ttl_sec", 0)) * 1000
				_log_net(1, "ice_credentials_received", {"servers": turn_ice_servers.size(), "has_turn": turn_has_relay})
				emit_signal("turn_credentials_received", true, "")
			else:
				turn_has_relay = false
				var turn_reason: String = str(msg.get("reason", "turn_unavailable"))
				_turn_last_fail_msec = Time.get_ticks_msec()
				_log_net(2, "turn_credentials_failed", {"reason": turn_reason})
				emit_signal("turn_credentials_received", false, turn_reason)
		"error":
			var err_req_id: String = str(msg.get("req_id", ""))
			if not err_req_id.is_empty() and err_req_id != _pending_join_req_id:
				return
			# Если мы ищем комнату по коду — игнорируем одиночные ответы "не найдена",
			# пока не истечёт _pending_join_timer или не придёт join_target
			if not _pending_join_code.is_empty():
				return
			var reason: String = str(msg.get("reason", I18nScript.t("Dispatcher error")))
			_log_net(2, "dispatcher_server_error", {"reason": reason})
			emit_signal("room_error_received", reason)

# ==============================================================================
# Встроенный локальный WebSocket-диспетчер (резерв при отсутствии интернета)
# ==============================================================================
func _ensure_local_dispatcher_running() -> void:
	if _local_tcp_server != null and _local_tcp_server.is_listening():
		return
	var srv := TCPServer.new()
	if srv.listen(LOCAL_WS_PORT, "127.0.0.1") == OK:
		_local_tcp_server = srv
	else:
		_local_tcp_server = null

func _poll_local_dispatcher_server() -> void:
	if _local_tcp_server == null or not _local_tcp_server.is_listening():
		return

	while _local_tcp_server.is_connection_available():
		var tcp_conn := _local_tcp_server.take_connection()
		if tcp_conn != null:
			var ws_peer := WebSocketPeer.new()
			if ws_peer.accept_stream(tcp_conn) == OK:
				var cid := "local_%d" % _next_local_id
				_next_local_id += 1
				_local_ws_peers[cid] = ws_peer

	var dead_ids: Array[String] = []
	for cid in _local_ws_peers.keys():
		var peer: WebSocketPeer = _local_ws_peers[cid]
		peer.poll()
		var st := peer.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while peer.get_available_packet_count() > 0:
				var raw := peer.get_packet().get_string_from_utf8()
				var data = JSON.parse_string(raw)
				if data is Dictionary:
					_local_srv_handle_msg(cid, data)
		elif st == WebSocketPeer.STATE_CLOSED:
			dead_ids.append(cid)

	for cid in dead_ids:
		_local_ws_peers.erase(cid)
		_local_srv_remove_rooms_by_owner(cid)

func _local_srv_send(cid: String, msg: Dictionary) -> void:
	if _local_ws_peers.has(cid):
		var peer: WebSocketPeer = _local_ws_peers[cid]
		if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			peer.send_text(JSON.stringify(msg))

func _compute_local_rooms_hash(public_list: Array) -> String:
	if public_list.is_empty():
		return "local_empty_0"
	var parts: Array[String] = []
	for item in public_list:
		if item is Dictionary:
			var r: Dictionary = item
			parts.append("%s|%s|%s|%s|%s|%d|%d" % [
				str(r.get("code", "")),
				str(r.get("room_name", "")),
				str(r.get("mode_key", "")),
				"1" if bool(r.get("is_serious", false)) else "0",
				str(r.get("map_name", "")),
				int(r.get("players", 1)),
				int(r.get("max_players", 8))
			])
	parts.sort()
	return "%d_%d" % [(";".join(parts)).hash(), parts.size()]

func _local_srv_broadcast_rooms() -> void:
	var public_list: Array = []
	for code in _local_rooms.keys():
		var r: Dictionary = _local_rooms[code]
		if bool(r.get("is_public", true)) and not bool(r.get("is_started", false)):
			public_list.append(r)
	var packet := {"type": "rooms_list", "rooms": public_list, "hash": _compute_local_rooms_hash(public_list)}
	for cid in _local_ws_peers.keys():
		_local_srv_send(cid, packet)

func _local_srv_handle_msg(cid: String, msg: Dictionary) -> void:
	var t: String = str(msg.get("type", ""))
	match t:
		"ping":
			_local_srv_send(cid, {"type": "pong", "ts": int(msg.get("ts", 0))})
		"list_rooms":
			var public_list: Array = []
			for code in _local_rooms.keys():
				var r: Dictionary = _local_rooms[code]
				if bool(r.get("is_public", true)) and not bool(r.get("is_started", false)):
					public_list.append(r)
			var h: String = _compute_local_rooms_hash(public_list)
			var client_h: String = str(msg.get("hash", "")).strip_edges()
			if not client_h.is_empty() and client_h == h:
				_local_srv_send(cid, {"type": "rooms_unchanged", "hash": h})
			else:
				_local_srv_send(cid, {"type": "rooms_list", "rooms": public_list, "hash": h})
		"create_room":
			var r_in = msg.get("room", {})
			if not (r_in is Dictionary):
				return
			_local_srv_remove_rooms_by_owner(cid)
			var code: String = str(r_in.get("code", "")).strip_edges().to_upper()
			if code.is_empty():
				code = "OBI-%d" % (100 + (randi() % 900))
			var room_entry: Dictionary = r_in.duplicate()
			room_entry["code"] = code
			room_entry["owner_cid"] = cid
			_local_rooms[code] = room_entry
			_local_srv_send(cid, {"type": "room_created", "room": room_entry})
			_local_srv_broadcast_rooms()
		"update_room":
			var r_up = msg.get("room", {})
			if not (r_up is Dictionary):
				return
			var u_code: String = str(r_up.get("code", "")).strip_edges().to_upper()
			if u_code.is_empty():
				return
			if _local_rooms.has(u_code) and _local_rooms[u_code].get("owner_cid") == cid:
				var merged: Dictionary = (_local_rooms[u_code] as Dictionary).duplicate()
				merged.merge(r_up, true)
				merged["code"] = u_code
				merged["owner_cid"] = cid
				_local_rooms[u_code] = merged
				_local_srv_broadcast_rooms()
		"close_room":
			_local_srv_remove_rooms_by_owner(cid)
			_local_srv_broadcast_rooms()
		"join_room":
			var req_id: String = str(msg.get("req_id", ""))
			var code: String = str(msg.get("code", "")).strip_edges().to_upper()
			if _local_rooms.has(code):
				_local_srv_send(cid, {"type": "join_target", "req_id": req_id, "room": _local_rooms[code]})
			else:
				_local_srv_send(cid, {"type": "error", "req_id": req_id, "reason": I18nScript.t("Room with code %s was not found.") % code})
		"turn_credentials_request":
			_local_srv_send(cid, {
				"type": "turn_credentials",
				"ok": true,
				"has_turn": false,
				"ice_servers": [{"urls": ["stun:stun.l.google.com:19302"]}],
				"ttl_sec": 3600
			})
		"signal":
			var target_id: String = str(msg.get("target_id", ""))
			if _local_ws_peers.has(target_id):
				_local_srv_send(target_id, {"type": "signal", "from_id": cid, "payload": msg.get("payload", {})})

func _local_srv_remove_rooms_by_owner(cid: String) -> void:
	var to_remove: Array[String] = []
	for code in _local_rooms.keys():
		if _local_rooms[code].get("owner_cid") == cid:
			to_remove.append(code)
	for code in to_remove:
		_local_rooms.erase(code)

func _log_net(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"NET", lvl, evt, data)
