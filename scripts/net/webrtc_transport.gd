class_name WebRTCTransport
extends Node
## Резервный транспорт WebRTC (Этап 4): один WebRTCMultiplayerPeer на сессию.
## Сигналинг (offer/answer/ICE) идёт через диспетчер (OnlineDispatcherClient.send_webrtc_signal),
## игровой трафик — напрямую между игроками через STUN P2P (и опциональный свой TURN, если задан на сервере).
## Хост: start_host(); клиент: start_client(owner_cid, room_code).

signal handshake_failed(reason: String)

const CONNECT_TIMEOUT_SEC: float = 16.0
const TURN_WAIT_SEC: float = 2.5
const ICE_BATCH_INTERVAL_SEC: float = 0.12
const FALLBACK_STUN: Array = [
	"stun:stun.l.google.com:19302",
	"stun:stun1.l.google.com:19302",
	"stun:stun.cloudflare.com:3478"
]

static var _available_cache: int = -1

var peer: WebRTCMultiplayerPeer = null
var is_host: bool = false
var room_code: String = ""
var last_turn_error_reason: String = ""

var _dispatcher: OnlineDispatcherClient = null
var _conns: Dictionary = {}              # peer_id (int) -> WebRTCPeerConnection
var _cids: Dictionary = {}               # peer_id (int) -> cid игрока в диспетчере
var _remote_desc_set: Dictionary = {}    # peer_id (int) -> bool
var _pending_remote_ice: Dictionary = {} # peer_id (int) -> Array[Dictionary]
var _pending_ice_from: Dictionary = {}   # peer_id (int) -> from_cid (для ранних ICE до offer)
var _pending_ice_out: Dictionary = {}    # peer_id (int) -> Array[Dictionary]
var _queued_offers: Array[Dictionary] = []
var _ice_flush_timer: float = 0.0
var _host_turn_wait_timer: float = 0.0
var _owner_cid: String = ""
var _my_pid: int = 0
var _state: String = "idle"              # idle / wait_turn / connecting / done
var _timer: float = 0.0
var _start_msec: int = 0
var _got_remote_answer: bool = false
var _local_ice_stats: Dictionary = {}
var _remote_ice_stats: Dictionary = {}

## True, если расширение webrtc-native загружено и реально создаёт соединения.
static func is_available() -> bool:
	if _available_cache >= 0:
		return _available_cache == 1
	var ok: bool = false
	if ClassDB.class_exists("WebRTCPeerConnection") and ClassDB.class_exists("WebRTCMultiplayerPeer"):
		var test_conn := WebRTCPeerConnection.new()
		ok = test_conn.initialize({}) == OK
		test_conn.close()
	_available_cache = 1 if ok else 0
	return ok

## Фильтрует TURN TCP/TLS URL (libjuice в webrtc-native поддерживает только STUN и UDP TURN).
static func _sanitize_ice_servers(raw_servers: Array) -> Array:
	var out: Array = []
	var has_stun: bool = false
	for srv in raw_servers:
		if not (srv is Dictionary):
			continue
		var d: Dictionary = srv
		var urls_raw: Variant = d.get("urls", [])
		var urls_arr: Array = []
		if urls_raw is String:
			urls_arr = [urls_raw]
		elif urls_raw is Array:
			urls_arr = urls_raw
		var kept: Array[String] = []
		for u_var in urls_arr:
			var u: String = str(u_var).strip_edges()
			if u.is_empty():
				continue
			var low: String = u.to_lower()
			if low.begins_with("turns:") or low.begins_with("stuns:"):
				continue
			if low.contains("transport=tcp") or low.contains("transport=tls"):
				continue
			if low.begins_with("stun:"):
				has_stun = true
			kept.append(u)
		if kept.is_empty():
			continue
		var entry: Dictionary = {"urls": kept}
		var uname: String = str(d.get("username", ""))
		var cred: String = str(d.get("credential", ""))
		if not uname.is_empty():
			entry["username"] = uname
		if not cred.is_empty():
			entry["credential"] = cred
		out.append(entry)
	if not has_stun:
		out.insert(0, {"urls": FALLBACK_STUN.duplicate()})
	return out

static func _classify_candidate(ice_name: String) -> Dictionary:
	var parts: PackedStringArray = ice_name.strip_edges().split(" ", false)
	var ip: String = parts[4] if parts.size() > 5 else ""
	var ctype: String = "other"
	for i in range(parts.size() - 1):
		if parts[i] == "typ":
			ctype = parts[i + 1].to_lower()
			break
	var ip_low: String = ip.to_lower()
	var skip: bool = false
	if ip_low.begins_with("fe80:") or ip_low.ends_with(".local") or ip_low == "::1":
		skip = true
	elif ip.contains(":") and ctype == "host":
		skip = true
	return {"ip": ip, "type": ctype, "skip": skip}

func _log_net(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"NET", lvl, evt, data)

func set_room_code(new_code: String) -> void:
	var clean: String = new_code.strip_edges().to_upper()
	if not clean.is_empty():
		room_code = clean

func has_usable_turn() -> bool:
	for srv in _build_ice_servers():
		if not (srv is Dictionary):
			continue
		var urls_raw: Variant = (srv as Dictionary).get("urls", [])
		if urls_raw is Array:
			for u_var in urls_raw:
				if str(u_var).to_lower().begins_with("turn:"):
					return true
	return false

func has_got_remote_answer() -> bool:
	return _got_remote_answer

func is_using_turn_relay() -> bool:
	var local_relay_only: bool = int(_local_ice_stats.get("relay", 0)) > 0 \
		and int(_local_ice_stats.get("host", 0)) == 0 \
		and int(_local_ice_stats.get("srflx", 0)) == 0
	var remote_relay_only: bool = int(_remote_ice_stats.get("relay", 0)) > 0 \
		and int(_remote_ice_stats.get("host", 0)) == 0 \
		and int(_remote_ice_stats.get("srflx", 0)) == 0
	return local_relay_only or remote_relay_only

func _is_peer_ready(pid: int) -> bool:
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	if not _conns.has(pid) or not is_instance_valid(_conns[pid]):
		return false
	var conn: WebRTCPeerConnection = _conns[pid] as WebRTCPeerConnection
	if conn == null or conn.get_connection_state() != WebRTCPeerConnection.STATE_CONNECTED:
		return false
	if not peer.has_peer(pid):
		return false
	var pinfo: Dictionary = peer.get_peer(pid)
	if not bool(pinfo.get("connected", false)):
		return false
	var channels: Variant = pinfo.get("channels", [])
	if channels is Array and not (channels as Array).is_empty():
		for ch_var in (channels as Array):
			if ch_var is WebRTCDataChannel:
				if (ch_var as WebRTCDataChannel).get_ready_state() != WebRTCDataChannel.STATE_OPEN:
					return false
			else:
				return false
		return true
	return false

func has_connected_peer(peer_id: int = -1) -> bool:
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	if peer_id > 0:
		return _is_peer_ready(peer_id)
	for pid in _conns:
		if _is_peer_ready(int(pid)):
			return true
	return false

func get_connected_peer_ids() -> Array[int]:
	var out: Array[int] = []
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return out
	for pid in _conns:
		var p: int = int(pid)
		if _is_peer_ready(p):
			out.append(p)
	return out

func start_host(dispatcher: OnlineDispatcherClient, code: String) -> Error:
	_dispatcher = dispatcher
	is_host = true
	room_code = code.strip_edges().to_upper()
	last_turn_error_reason = ""
	_start_msec = Time.get_ticks_msec()
	_got_remote_answer = false
	_local_ice_stats.clear()
	_remote_ice_stats.clear()
	_queued_offers.clear()
	_pending_ice_from.clear()
	peer = WebRTCMultiplayerPeer.new()
	var err: Error = peer.create_server()
	if err != OK:
		return err
	if not _dispatcher.webrtc_signal_received.is_connected(_on_signal):
		_dispatcher.webrtc_signal_received.connect(_on_signal)
	if not _dispatcher.turn_credentials_received.is_connected(_on_turn_ready):
		_dispatcher.turn_credentials_received.connect(_on_turn_ready)
	_dispatcher.request_turn_credentials()
	_host_turn_wait_timer = TURN_WAIT_SEC if _dispatcher.is_turn_request_pending() else 0.0
	_state = "done"
	_update_process_state()
	return OK

func start_client(dispatcher: OnlineDispatcherClient, owner_cid: String, code: String) -> Error:
	_dispatcher = dispatcher
	is_host = false
	room_code = code.strip_edges().to_upper()
	last_turn_error_reason = ""
	_owner_cid = owner_cid
	_my_pid = randi_range(2, 2147483646)
	_start_msec = Time.get_ticks_msec()
	_got_remote_answer = false
	_local_ice_stats.clear()
	_remote_ice_stats.clear()
	_queued_offers.clear()
	_pending_ice_from.clear()
	peer = WebRTCMultiplayerPeer.new()
	var err: Error = peer.create_client(_my_pid)
	if err != OK:
		return err
	if not _dispatcher.webrtc_signal_received.is_connected(_on_signal):
		_dispatcher.webrtc_signal_received.connect(_on_signal)
	if not _dispatcher.turn_credentials_received.is_connected(_on_turn_ready):
		_dispatcher.turn_credentials_received.connect(_on_turn_ready)
	_state = "wait_turn"
	_timer = TURN_WAIT_SEC
	set_process(true)
	_dispatcher.request_turn_credentials()
	if not _dispatcher.is_turn_request_pending():
		call_deferred("_begin_offer")
	return OK

func remove_peer(pid: int) -> void:
	if _conns.has(pid):
		(_conns[pid] as WebRTCPeerConnection).close()
		_conns.erase(pid)
	_cids.erase(pid)
	_remote_desc_set.erase(pid)
	_pending_remote_ice.erase(pid)
	_pending_ice_from.erase(pid)
	_pending_ice_out.erase(pid)

func stop() -> void:
	_flush_all_ice_out()
	set_process(false)
	_state = "idle"
	_host_turn_wait_timer = 0.0
	_queued_offers.clear()
	if _dispatcher != null and is_instance_valid(_dispatcher):
		if _dispatcher.webrtc_signal_received.is_connected(_on_signal):
			_dispatcher.webrtc_signal_received.disconnect(_on_signal)
		if _dispatcher.turn_credentials_received.is_connected(_on_turn_ready):
			_dispatcher.turn_credentials_received.disconnect(_on_turn_ready)
	for pid in _conns:
		(_conns[pid] as WebRTCPeerConnection).close()
	_conns.clear()
	_cids.clear()
	_remote_desc_set.clear()
	_pending_remote_ice.clear()
	_pending_ice_from.clear()
	_pending_ice_out.clear()
	if peer != null:
		peer.close()
		peer = null

func _update_process_state() -> void:
	var needs_proc: bool = (_state != "done" and _state != "idle") \
		or not _pending_ice_out.is_empty() \
		or (is_host and _host_turn_wait_timer > 0.0)
	set_process(needs_proc)

func _ready() -> void:
	_update_process_state()

func _process(delta: float) -> void:
	if not _pending_ice_out.is_empty():
		_ice_flush_timer -= delta
		if _ice_flush_timer <= 0.0:
			_flush_all_ice_out()
	if is_host and _host_turn_wait_timer > 0.0:
		_host_turn_wait_timer -= delta
		if _host_turn_wait_timer <= 0.0:
			_host_turn_wait_timer = 0.0
			_flush_queued_offers()
	if _state == "done" or _state == "idle":
		_update_process_state()
		return
	if _state == "connecting" and peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_flush_all_ice_out()
		_state = "done"
		_update_process_state()
		_log_net(1, "rtc_connected", {
			"code": room_code,
			"elapsed_ms": maxi(0, Time.get_ticks_msec() - _start_msec),
			"has_turn": has_usable_turn(),
			"local_ice": _local_ice_stats,
			"remote_ice": _remote_ice_stats
		})
		return
	_timer -= delta
	if _timer > 0.0:
		return
	match _state:
		"wait_turn":
			_begin_offer()
		"connecting":
			_state = "done"
			_update_process_state()
			var conn: WebRTCPeerConnection = _conns.get(1, null)
			var c_state: int = conn.get_connection_state() if (conn != null and conn.has_method("get_connection_state")) else -1
			var g_state: int = conn.get_gathering_state() if (conn != null and conn.has_method("get_gathering_state")) else -1
			var s_state: int = conn.get_signaling_state() if (conn != null and conn.has_method("get_signaling_state")) else -1
			_log_net(2, "rtc_timeout_diag", {
				"code": room_code,
				"has_turn": has_usable_turn(),
				"got_answer": _got_remote_answer,
				"conn_state": c_state,
				"gathering_state": g_state,
				"signaling_state": s_state,
				"local_ice": _local_ice_stats,
				"remote_ice": _remote_ice_stats
			})
			handshake_failed.emit("webrtc_timeout")

func _on_turn_ready(ok: bool, reason: String) -> void:
	if not ok and not reason.is_empty():
		last_turn_error_reason = reason
	if is_host:
		_host_turn_wait_timer = 0.0
		_flush_queued_offers()
	elif _state == "wait_turn":
		call_deferred("_begin_offer")

func _build_ice_servers() -> Array:
	if _dispatcher != null and not _dispatcher.turn_ice_servers.is_empty():
		return _sanitize_ice_servers(_dispatcher.turn_ice_servers)
	return [{"urls": FALLBACK_STUN.duplicate()}]

func _new_connection(pid: int) -> WebRTCPeerConnection:
	var conn := WebRTCPeerConnection.new()
	var err: Error = conn.initialize({"iceServers": _build_ice_servers()})
	if err != OK:
		push_warning("[WebRTCTransport] initialize failed: %d" % err)
		return null
	conn.session_description_created.connect(_on_local_description.bind(pid, conn))
	conn.ice_candidate_created.connect(_on_local_ice.bind(pid))
	peer.add_peer(conn, pid)
	_conns[pid] = conn
	_remote_desc_set[pid] = false
	return conn

func _begin_offer() -> void:
	if _state != "wait_turn" or peer == null:
		return
	_state = "connecting"
	_timer = CONNECT_TIMEOUT_SEC
	set_process(true)
	var conn := _new_connection(1)
	if conn == null:
		_state = "done"
		_update_process_state()
		handshake_failed.emit("webrtc_init_failed")
		return
	conn.create_offer()

func _on_local_description(type: String, sdp: String, pid: int, conn: WebRTCPeerConnection) -> void:
	conn.set_local_description(type, sdp)
	var target: String = _cids.get(pid, _owner_cid) if is_host else _owner_cid
	if (target.is_empty() and (is_host or room_code.is_empty())) or _dispatcher == null:
		return
	var kind: String = "rtc_offer" if type == "offer" else "rtc_answer"
	_log_net(1, "rtc_offer_sent" if kind == "rtc_offer" else "rtc_answer_sent", {
		"code": room_code,
		"pid": _my_pid if not is_host else pid,
		"has_turn": has_usable_turn()
	})
	_dispatcher.send_webrtc_signal(target, {
		"kind": kind, "pid": _my_pid if not is_host else pid, "type": type, "sdp": sdp, "room_code": room_code
	}, room_code)

func _on_local_ice(media: String, index: int, ice_name: String, pid: int) -> void:
	var info := _classify_candidate(ice_name)
	if bool(info.get("skip", false)):
		return
	var ctype: String = str(info.get("type", "other"))
	_local_ice_stats[ctype] = int(_local_ice_stats.get(ctype, 0)) + 1
	var target: String = _cids.get(pid, _owner_cid) if is_host else _owner_cid
	if target.is_empty() and (is_host or room_code.is_empty()):
		return
	if not _pending_ice_out.has(pid):
		_pending_ice_out[pid] = []
	var arr: Array = _pending_ice_out[pid]
	arr.append({"m": media, "i": index, "n": ice_name})
	if _ice_flush_timer <= 0.0:
		_ice_flush_timer = ICE_BATCH_INTERVAL_SEC
	if arr.size() >= 8:
		_flush_ice_for_peer(pid)
	if not _pending_ice_out.is_empty():
		set_process(true)

func _flush_all_ice_out() -> void:
	if _pending_ice_out.is_empty():
		return
	var keys := _pending_ice_out.keys()
	for pid in keys:
		_flush_ice_for_peer(int(pid))

func _flush_ice_for_peer(pid: int) -> void:
	if not _pending_ice_out.has(pid) or _dispatcher == null:
		_pending_ice_out.erase(pid)
		return
	var items: Array = _pending_ice_out[pid]
	_pending_ice_out.erase(pid)
	if items.is_empty():
		return
	var target: String = _cids.get(pid, _owner_cid) if is_host else _owner_cid
	if target.is_empty() and (is_host or room_code.is_empty()):
		return
	_dispatcher.send_webrtc_signal(target, {
		"kind": "rtc_ice_batch",
		"pid": _my_pid if not is_host else pid,
		"items": items,
		"room_code": room_code
	}, room_code)

func _queue_early_ice(pid: int, from_cid: String, media: String, index: int, ice_name: String) -> void:
	if _pending_ice_from.has(pid) and _pending_ice_from[pid] != from_cid:
		return
	_pending_ice_from[pid] = from_cid
	if not _pending_remote_ice.has(pid):
		_pending_remote_ice[pid] = []
	(_pending_remote_ice[pid] as Array).append({"m": media, "i": index, "n": ice_name})

func _apply_or_queue_ice(pid: int, conn: WebRTCPeerConnection, media: String, index: int, ice_name: String) -> void:
	var info := _classify_candidate(ice_name)
	if bool(info.get("skip", false)):
		return
	if bool(_remote_desc_set.get(pid, false)):
		var ctype: String = str(info.get("type", "other"))
		_remote_ice_stats[ctype] = int(_remote_ice_stats.get(ctype, 0)) + 1
		conn.add_ice_candidate(media, index, ice_name)
	else:
		if not _pending_remote_ice.has(pid):
			_pending_remote_ice[pid] = []
		_pending_remote_ice[pid].append({"m": media, "i": index, "n": ice_name})

func _flush_pending_remote_ice(pid: int, conn: WebRTCPeerConnection) -> void:
	_remote_desc_set[pid] = true
	_pending_ice_from.erase(pid)
	if not _pending_remote_ice.has(pid):
		return
	var list: Array = _pending_remote_ice[pid]
	_pending_remote_ice.erase(pid)
	for item in list:
		var ice_name: String = str(item.get("n", ""))
		var info := _classify_candidate(ice_name)
		if bool(info.get("skip", false)):
			continue
		var ctype: String = str(info.get("type", "other"))
		_remote_ice_stats[ctype] = int(_remote_ice_stats.get(ctype, 0)) + 1
		conn.add_ice_candidate(str(item.get("m", "")), int(item.get("i", 0)), ice_name)

func _flush_queued_offers() -> void:
	if _queued_offers.is_empty():
		return
	var items := _queued_offers.duplicate()
	_queued_offers.clear()
	for entry in items:
		_process_host_offer(str(entry.get("from_cid", "")), entry.get("payload", {}))

func _process_host_offer(from_cid: String, payload: Dictionary) -> void:
	var pid: int = int(payload.get("pid", 0))
	if pid < 2 or _conns.has(pid):
		return
	if _cids.has(pid) and _cids[pid] != from_cid:
		return
	_cids[pid] = from_cid
	var conn := _new_connection(pid)
	if conn != null:
		if _dispatcher != null and _dispatcher.has_method("boost_webrtc_signal_polling"):
			_dispatcher.boost_webrtc_signal_polling(8.0)
		_log_net(1, "rtc_offer_received", {"pid": pid, "code": room_code, "has_turn": has_usable_turn()})
		conn.set_remote_description(str(payload.get("type", "offer")), str(payload.get("sdp", "")))
		_flush_pending_remote_ice(pid, conn)

func _on_signal(from_cid: String, payload: Dictionary) -> void:
	var kind: String = str(payload.get("kind", ""))
	if not kind.begins_with("rtc_"):
		return
	var pcode: String = str(payload.get("room_code", "")).strip_edges().to_upper()
	if not pcode.is_empty() and not room_code.is_empty() and pcode != room_code.strip_edges().to_upper():
		return
	var pid: int = int(payload.get("pid", 0))
	if is_host:
		if pid < 2:
			return
		# pid привязан к cid: чужой cid не может вмешаться в чужую сессию
		if _cids.has(pid) and _cids[pid] != from_cid:
			return
		if kind == "rtc_offer":
			if _conns.has(pid):
				return
			if _host_turn_wait_timer > 0.0 and _dispatcher != null and _dispatcher.is_turn_request_pending():
				_queued_offers.append({"from_cid": from_cid, "payload": payload})
				return
			_process_host_offer(from_cid, payload)
		elif kind == "rtc_ice":
			var media: String = str(payload.get("media", ""))
			var idx: int = int(payload.get("index", 0))
			var ice_n: String = str(payload.get("name", ""))
			if _conns.has(pid):
				_apply_or_queue_ice(pid, _conns[pid], media, idx, ice_n)
			else:
				_queue_early_ice(pid, from_cid, media, idx, ice_n)
		elif kind == "rtc_ice_batch":
			var items = payload.get("items", [])
			if items is Array:
				for it in items:
					if it is Dictionary:
						var m_s: String = str(it.get("m", ""))
						var i_s: int = int(it.get("i", 0))
						var n_s: String = str(it.get("n", ""))
						if _conns.has(pid):
							_apply_or_queue_ice(pid, _conns[pid], m_s, i_s, n_s)
						else:
							_queue_early_ice(pid, from_cid, m_s, i_s, n_s)
	else:
		if pid > 0 and pid != _my_pid:
			return
		if not _conns.has(1):
			return
		var hc: WebRTCPeerConnection = _conns[1]
		if kind == "rtc_answer":
			_got_remote_answer = true
			_log_net(1, "rtc_answer_received", {"code": room_code, "elapsed_ms": maxi(0, Time.get_ticks_msec() - _start_msec)})
			hc.set_remote_description(str(payload.get("type", "answer")), str(payload.get("sdp", "")))
			_flush_pending_remote_ice(1, hc)
		elif kind == "rtc_ice":
			_apply_or_queue_ice(1, hc, str(payload.get("media", "")), int(payload.get("index", 0)), str(payload.get("name", "")))
		elif kind == "rtc_ice_batch":
			var items = payload.get("items", [])
			if items is Array:
				for it in items:
					if it is Dictionary:
						_apply_or_queue_ice(1, hc, str(it.get("m", "")), int(it.get("i", 0)), str(it.get("n", "")))
