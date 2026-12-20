class_name WorldMapPresence
extends Node

## Фоновый WebSocket-клиент присутствия для карты мира в главном меню.
## Держит 1 постоянное WebSocket-соединение на всю игровую сессию (1 запрос в квоте Workers),
## мгновенно снимает точку при выходе из игры и переходит в тихий режим вне меню.

signal presence_updated(points: Array, online_count: int)

const VIEW_CHECK_INTERVAL_SEC: float = 1.0
const PING_INTERVAL_SEC: float = 20.0
const MIN_VIEW_REFRESH_GAP_MSEC: int = 3000
const INITIAL_CONNECT_DELAY_SEC: float = 0.2
const CONNECT_TIMEOUT_SEC: float = 10.0
const SILENCE_TIMEOUT_SEC: float = 65.0
const DEFAULT_WS_URL: String = "wss://obi94-lobby.avyvyavayavy.workers.dev"
const CLIENT_ID_PATH: String = "user://world_map_client.id"

var cached_points: Array[Vector2] = []
var online_count: int = 0
var last_fetch_ok: bool = false

var _client_id: String = ""
var _dispatcher: Node = null

var _ws: WebSocketPeer = null
var _ws_opened: bool = false
var _active_ws_url: String = ""
var _reconnect_timer: float = INITIAL_CONNECT_DELAY_SEC
var _view_check_accum: float = 0.0
var _ping_accum: float = 0.0
var _connecting_elapsed: float = 0.0
var _silence_elapsed: float = 0.0
var _last_logged_count: int = -1
var _last_in_menu: bool = false
var _last_view_push_msec: int = -100000

func setup(dispatcher_node: Node) -> void:
	_dispatcher = dispatcher_node

func _log_net(is_warn: bool, event: String, data: Dictionary = {}) -> void:
	if not is_inside_tree() or not has_node("/root/GameLog"):
		return
	var gl := get_node("/root/GameLog")
	if is_warn:
		gl.warn(&"NET", event, data)
	else:
		gl.info(&"NET", event, data)

func _load_or_create_client_id() -> String:
	if FileAccess.file_exists(CLIENT_ID_PATH):
		var saved := FileAccess.get_file_as_string(CLIENT_ID_PATH).strip_edges()
		if not saved.is_empty() and saved.begins_with("wm_"):
			return saved
	var new_id := "wm_%d_%06d" % [int(Time.get_unix_time_from_system()), randi() % 1000000]
	var f := FileAccess.open(CLIENT_ID_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(new_id)
		f.close()
	return new_id

func _ready() -> void:
	_client_id = _load_or_create_client_id()
	_last_in_menu = _is_in_main_menu()

	if has_node("/root/SettingsService"):
		var ss := get_node("/root/SettingsService")
		if ss.has_signal("world_map_privacy_changed"):
			ss.world_map_privacy_changed.connect(_on_privacy_changed)

	set_process(true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_close_gracefully()

func _exit_tree() -> void:
	_close_gracefully()

func _close_gracefully() -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_json({"type": "presence_leave", "client_id": _client_id})
		_ws.poll()
		_ws.close(1000, "quit")
	_ws_opened = false

func refresh_now() -> void:
	if last_fetch_ok:
		presence_updated.emit(cached_points, online_count)
	var now_msec := Time.get_ticks_msec()
	if _ws == null:
		_reconnect_timer = minf(_reconnect_timer, 0.2)
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if not _last_in_menu or (now_msec - _last_view_push_msec) >= MIN_VIEW_REFRESH_GAP_MSEC:
			_last_view_push_msec = now_msec
			_last_in_menu = true
			_silence_elapsed = 0.0
			_send_json({"type": "presence_view", "in_menu": true})

func _get_ws_url() -> String:
	var raw_url := DEFAULT_WS_URL
	if _dispatcher != null and is_instance_valid(_dispatcher):
		var cfg_url: Variant = _dispatcher.get("cloudflare_ws_url")
		if cfg_url is String and not cfg_url.strip_edges().is_empty():
			raw_url = cfg_url.strip_edges()

	var ws_url := raw_url
	if ws_url.begins_with("https://"):
		ws_url = "wss://" + ws_url.substr(8)
	elif ws_url.begins_with("http://"):
		ws_url = "ws://" + ws_url.substr(7)
	while ws_url.ends_with("/"):
		ws_url = ws_url.substr(0, ws_url.length() - 1)
	return ws_url

func _is_hidden_by_privacy() -> bool:
	if has_node("/root/SettingsService"):
		return bool(get_node("/root/SettingsService").hide_on_world_map)
	return false

func _is_in_main_menu() -> bool:
	if not is_inside_tree():
		return false
	var cs := get_tree().current_scene
	return cs != null and cs.scene_file_path.ends_with("main_menu.tscn")

func _on_privacy_changed(hidden: bool) -> void:
	if _client_id.is_empty():
		_client_id = _load_or_create_client_id()
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_json({
			"type": "presence_privacy",
			"client_id": _client_id,
			"hidden": hidden
		})

func _send_json(payload: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(payload))

func _step_watchdog(state: int, delta: float) -> String:
	if state == WebSocketPeer.STATE_CONNECTING:
		_connecting_elapsed += delta
		if _connecting_elapsed >= CONNECT_TIMEOUT_SEC:
			return "connect_timeout"
	elif state == WebSocketPeer.STATE_OPEN:
		_connecting_elapsed = 0.0
		if _last_in_menu:
			_silence_elapsed += delta
			if _silence_elapsed >= SILENCE_TIMEOUT_SEC:
				return "server_silence"
		else:
			_silence_elapsed = 0.0
	return ""

func _force_reconnect(reason: String) -> void:
	_log_net(true, "world_map_watchdog_reconnect", {"reason": reason})
	if _ws != null:
		_ws.close(1000, reason)
	_ws = null
	_ws_opened = false
	_connecting_elapsed = 0.0
	_silence_elapsed = 0.0
	_reconnect_timer = 1.5 + randf() * 2.5

func _connect_ws() -> void:
	var target_url := _get_ws_url()
	if target_url.is_empty():
		_reconnect_timer = 5.0
		return

	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 512 * 1024
	_ws_opened = false
	_connecting_elapsed = 0.0
	_silence_elapsed = 0.0
	_active_ws_url = target_url
	var err := _ws.connect_to_url(target_url)
	if err != OK:
		_log_net(true, "world_map_connect_error", {"err": err, "url": target_url})
		_ws = null
		_reconnect_timer = 2.0 + randf() * 2.5

func _process(delta: float) -> void:
	if _ws == null:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_connect_ws()
		return

	_ws.poll()
	var state := _ws.get_ready_state()
	var wd_reason := _step_watchdog(state, delta)
	if not wd_reason.is_empty():
		_force_reconnect(wd_reason)
		return

	if state == WebSocketPeer.STATE_OPEN:
		if not _ws_opened:
			_ws_opened = true
			_ping_accum = 0.0
			_view_check_accum = 0.0
			_silence_elapsed = 0.0
			_last_in_menu = _is_in_main_menu()
			_last_view_push_msec = Time.get_ticks_msec()
			if _client_id.is_empty():
				_client_id = _load_or_create_client_id()
			_log_net(false, "world_map_connected", {"url": _active_ws_url})
			_send_json({
				"type": "presence_hello",
				"client_id": _client_id,
				"hidden": _is_hidden_by_privacy(),
				"in_menu": _last_in_menu
			})

		while _ws.get_available_packet_count() > 0:
			var raw := _ws.get_packet().get_string_from_utf8()
			_handle_server_message(raw)

		_view_check_accum += delta
		if _view_check_accum >= VIEW_CHECK_INTERVAL_SEC:
			_view_check_accum = 0.0
			var now_in_menu := _is_in_main_menu()
			if now_in_menu != _last_in_menu:
				_last_in_menu = now_in_menu
				if _last_in_menu:
					_silence_elapsed = 0.0
				_last_view_push_msec = Time.get_ticks_msec()
				_send_json({"type": "presence_view", "in_menu": _last_in_menu})

		_ping_accum += delta
		if _ping_accum >= PING_INTERVAL_SEC:
			_ping_accum = 0.0
			_last_in_menu = _is_in_main_menu()
			_send_json({"type": "presence_ping", "in_menu": _last_in_menu})

	elif state == WebSocketPeer.STATE_CLOSED:
		_log_net(true, "world_map_closed", {"was_open": _ws_opened})
		_ws = null
		_ws_opened = false
		_connecting_elapsed = 0.0
		_silence_elapsed = 0.0
		_reconnect_timer = 1.5 + randf() * 2.5

func _handle_server_message(raw: String) -> void:
	if raw.is_empty():
		return
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var dict: Dictionary = parsed
	if str(dict.get("type", "")) != "presence_state":
		return

	var parsed_points: Array[Vector2] = []
	var raw_points: Variant = dict.get("points", [])
	if raw_points is Array:
		for item in raw_points:
			if item is Array and item.size() >= 2:
				var lat := float(item[0])
				var lon := float(item[1])
				if is_finite(lat) and is_finite(lon):
					parsed_points.append(Vector2(lat, lon))
			elif item is Dictionary:
				var lat_d := float(item.get("lat", 0.0))
				var lon_d := float(item.get("lon", 0.0))
				if is_finite(lat_d) and is_finite(lon_d):
					parsed_points.append(Vector2(lat_d, lon_d))

	cached_points = parsed_points
	online_count = int(dict.get("count", parsed_points.size()))
	last_fetch_ok = true
	_silence_elapsed = 0.0
	if online_count != _last_logged_count:
		_last_logged_count = online_count
		_log_net(false, "world_map_presence_count", {"count": online_count, "points": parsed_points.size()})
	presence_updated.emit(cached_points, online_count)
