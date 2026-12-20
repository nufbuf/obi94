extends Node
const I18nScript = preload("res://scripts/core/i18n.gd")

## Автолоад сбора телеметрии стиков (120 Гц) и событий матча для Карточки игрока.

const StoreScript := preload("res://scripts/stats/player_stats_store.gd")
const CalcScript := preload("res://scripts/stats/player_stats_calculator.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")
const AuthorCryptoScript := preload("res://scripts/maps/author_crypto.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")

signal profile_updated()

var store: RefCounted = StoreScript.new()
var session_start_ts: int = 0
var stats_file_path: String = StoreScript.DEFAULT_PATH

const FREE_AUTOSAVE_INTERVAL_SEC: float = 150.0

# Буферы тепловой карты текущей сессии (в RAM без аллокаций на тике)
var _session_left_pad: PackedInt32Array = PackedInt32Array()
var _session_right_pad: PackedInt32Array = PackedInt32Array()
var _session_left_kbm: PackedInt32Array = PackedInt32Array()
var _session_right_kbm: PackedInt32Array = PackedInt32Array()

# Буферы дельты внематчевых полётов (разминка, соло, тест карты) до сброса на диск
var _free_pending_left_pad: PackedInt32Array = PackedInt32Array()
var _free_pending_right_pad: PackedInt32Array = PackedInt32Array()
var _free_pending_left_kbm: PackedInt32Array = PackedInt32Array()
var _free_pending_right_kbm: PackedInt32Array = PackedInt32Array()
var _free_dirty_pad: bool = false
var _free_dirty_kbm: bool = false
var _free_flush_timer: float = 0.0

# Буферы дельты привязки стиков к текущей карте (по уникальному коду)
var _map_pending_left_pad: PackedInt32Array = PackedInt32Array()
var _map_pending_right_pad: PackedInt32Array = PackedInt32Array()
var _map_pending_left_kbm: PackedInt32Array = PackedInt32Array()
var _map_pending_right_kbm: PackedInt32Array = PackedInt32Array()
var _map_dirty_pad: bool = false
var _map_dirty_kbm: bool = false
var _active_map_key: String = ""
var _active_map_code: String = ""
var _active_map_name: String = ""

# Непрерывная траектория стиков (Брезенхем между тиками без аллокаций)
var _has_prev_stick: bool = false
var _prev_stick_ms: int = 0
var _prev_stick_input: String = ""
var _prev_lx: int = 0
var _prev_ly: int = 0
var _prev_rx: int = 0
var _prev_ry: int = 0

# Буферы текущего матча
var _match_active: bool = false
var _match_left: PackedInt32Array = PackedInt32Array()
var _match_right: PackedInt32Array = PackedInt32Array()
var _match_start_ts: int = 0
var _match_input_mode: String = "pad"
var _match_net_mode: String = "solo"
var _match_play_mode: String = "football"
var _match_format: String = "4v4"
var _match_map_id: String = "test_arena"
var _match_dur: float = 0.0
var _match_air_time: float = 0.0
var _match_goals: int = 0
var _match_assists: int = 0
var _match_possessions: int = 0
var _match_possession_time: float = 0.0
var _match_possession_goals: int = 0
var _match_crashes: int = 0
var _match_duel_hunter_score: int = 0
var _match_duel_hunter_rounds: int = 0
var _match_duel_victim_score: int = 0
var _match_duel_victim_rounds: int = 0
var _match_duel_close_sec: float = 0.0
var _match_freeze_freezes: int = 0
var _match_freeze_unfreezes: int = 0
var _match_freeze_times_frozen: int = 0
var _match_freeze_rounds_played: int = 0
var _match_freeze_rounds_won: int = 0
var _match_freeze_hunter_sec: float = 0.0

var _local_owns_ball: bool = false
var _last_carrier_id: int = -1
var _last_carrier_team: String = ""
var _duel_prev_blue: int = 0
var _duel_prev_orange: int = 0
const INPUT_MODE_DETECT_INTERVAL_SEC: float = 0.25

var _duel_close_probe_acc: float = 0.0
var _input_mode_probe_acc: float = INPUT_MODE_DETECT_INTERVAL_SEC
var _duel_last_role: String = ""
var _duel_pre_swap_role: String = ""
var _duel_swap_pending_score: bool = false
var _duel_swap_notified: bool = false

var _net: Node = null
var _tsm: Node = null
var _input_router: Node = null
var _settings: Node = null
var _freeze_mgr: Node = null

func _init() -> void:
	_init_bins(_session_left_pad)
	_init_bins(_session_right_pad)
	_init_bins(_session_left_kbm)
	_init_bins(_session_right_kbm)
	_init_bins(_free_pending_left_pad)
	_init_bins(_free_pending_right_pad)
	_init_bins(_free_pending_left_kbm)
	_init_bins(_free_pending_right_kbm)
	_init_bins(_map_pending_left_pad)
	_init_bins(_map_pending_right_pad)
	_init_bins(_map_pending_left_kbm)
	_init_bins(_map_pending_right_kbm)
	_init_bins(_match_left)
	_init_bins(_match_right)

func _ready() -> void:
	session_start_ts = int(Time.get_unix_time_from_system())
	store.load_signed(stats_file_path)

	_net = get_node_or_null("/root/NetworkManager")
	_tsm = get_node_or_null("/root/TeamScoreManager")
	_input_router = get_node_or_null("/root/InputRouter")
	_settings = get_node_or_null("/root/SettingsService")
	_connect_signals()

func _init_bins(arr: PackedInt32Array) -> void:
	arr.resize(StoreScript.STICK_BINS)
	arr.fill(0)

func _connect_signals() -> void:
	if _net != null:
		if _net.has_signal("game_started"):
			_net.game_started.connect(_on_game_started)
		if _net.has_signal("goal_scored_received"):
			_net.goal_scored_received.connect(_on_goal_scored)
		if _net.has_signal("ball_owner_changed"):
			_net.ball_owner_changed.connect(_on_ball_owner_changed)
		if _net.has_signal("kill_event_received"):
			_net.kill_event_received.connect(_on_kill_event)
		if _net.has_signal("match_phase_changed"):
			_net.match_phase_changed.connect(_on_match_phase_changed)
		if _net.has_signal("duel_roles_swapped"):
			_net.duel_roles_swapped.connect(_on_duel_roles_swapped)
		if _net.has_signal("game_ended"):
			_net.game_ended.connect(_on_network_game_ended)
		if _net.has_signal("lobby_returned"):
			_net.lobby_returned.connect(_on_lobby_returned)
		if _net.has_signal("server_disconnected"):
			_net.server_disconnected.connect(_on_server_disconnected)
	if _tsm != null:
		if _tsm.has_signal("match_ended"):
			_tsm.match_ended.connect(_on_match_ended)
		if _tsm.has_signal("score_changed"):
			_tsm.score_changed.connect(_on_score_changed)
		if _tsm.has_signal("duel_local_roles_swapped"):
			_tsm.duel_local_roles_swapped.connect(_on_duel_local_roles_swapped)

func _detect_input_mode() -> String:
	var kbm_mode: int = 0
	if _settings != null and "kbm_enabled_mode" in _settings:
		kbm_mode = int(_settings.get("kbm_enabled_mode"))
	if kbm_mode == 1:
		return "kbm"
	if kbm_mode == 2:
		return "pad"
	if _input_router != null and _input_router.has_method("has_device"):
		return "pad" if bool(_input_router.has_device()) else "kbm"
	return "kbm"

func _get_local_peer_id() -> int:
	if multiplayer != null and multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1

func _get_local_drone() -> Node:
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree == null or tree.root == null:
		return null
	var dss: Node = tree.root.get_node_or_null("DroneStateSync")
	if dss == null:
		return null
	var raw_drone: Variant = dss.get("_local_drone_ref")
	if is_instance_valid(raw_drone) and raw_drone is Node:
		return raw_drone as Node
	return null

func _get_local_team() -> String:
	if _net != null and "players" in _net:
		var players: Dictionary = _net.get("players")
		var my_id: int = _get_local_peer_id()
		if players.has(my_id):
			var info = players[my_id]
			if info is Dictionary:
				return str(info.get("team", "blue"))
			elif info != null and "team" in info:
				return str(info.get("team"))
	var local_drone: Node = _get_local_drone()
	if local_drone != null and "current_team" in local_drone:
		var dt: String = str(local_drone.get("current_team"))
		if dt == "blue" or dt == "orange":
			return dt
	if _settings != null and _settings.has_method("peek_pending_solo"):
		var ps: Dictionary = _settings.peek_pending_solo()
		var pt: String = str(ps.get("team", ""))
		if pt == "blue" or pt == "orange":
			return pt
	return "blue"

func _get_local_player_name() -> String:
	if _net != null and "players" in _net:
		var players: Dictionary = _net.get("players")
		var my_id: int = _get_local_peer_id()
		if players.has(my_id):
			var info = players[my_id]
			if info is Dictionary:
				return str(info.get("name", ""))
			elif info != null and "name" in info:
				return str(info.get("name"))
	return ""

func _detect_net_mode() -> String:
	var is_mp: bool = false
	if _net != null:
		if "is_network_active" in _net and bool(_net.get("is_network_active")):
			is_mp = true
		elif "players" in _net and (_net.get("players") as Dictionary).size() > 1:
			is_mp = true
	if not is_mp and multiplayer != null and multiplayer.has_multiplayer_peer():
		if not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
			is_mp = true
	if not is_mp:
		return "solo"
	if _net != null and "is_serious_match" in _net and bool(_net.get("is_serious_match")):
		return "mp_serious"
	return "mp_casual"

func _node_is_non_match_flight(n: Node) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	if n.has_meta("demo_record_context"):
		var ctx: String = str(n.get_meta("demo_record_context", ""))
		if ctx == "editor_test" or ctx == "workshop_flight":
			return true
	if "simple_flight_hud" in n and bool(n.get("simple_flight_hud")):
		return true
	return false

## Возвращает true для свободного полёта, теста карты в редакторе и полёта из мастерской.
func is_non_match_flight(context_node: Node = null) -> bool:
	if GameRulesScript.is_free_flight():
		return true
	if _node_is_non_match_flight(context_node):
		return true
	var local_drone: Node = _get_local_drone()
	if local_drone != null:
		if _node_is_non_match_flight(local_drone):
			return true
		var p1: Node = local_drone.get_parent()
		if _node_is_non_match_flight(p1):
			return true
		if p1 != null and _node_is_non_match_flight(p1.get_parent()):
			return true
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null and _node_is_non_match_flight(tree.current_scene):
		return true
	return false

func _detect_map_id() -> String:
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	var scene: Node = tree.current_scene if tree != null else null
	if scene != null:
		if scene.has_meta("custom_map_path"):
			var cp: String = str(scene.get_meta("custom_map_path", ""))
			if not cp.is_empty():
				if cp.ends_with("test_arena/map.tscn"):
					return "test_arena"
				return cp.get_file().get_basename()
		if scene.has_meta("custom_map_name"):
			var cn: String = str(scene.get_meta("custom_map_name", ""))
			if not cn.is_empty() and cn != "Standard Arena" and cn != "Стандартная арена":
				return cn
	var is_net_active: bool = _net != null and "is_network_active" in _net and bool(_net.get("is_network_active"))
	if is_net_active and "current_map_path" in _net:
		var p: String = str(_net.get("current_map_path"))
		if p != "":
			var file_name: String = p.get_file().get_basename()
			if file_name == "map":
				var parent: String = p.get_base_dir().get_file()
				return parent if parent != "" else "test_arena"
			return file_name
	return "test_arena"

func _detect_play_mode() -> String:
	if GameRulesScript.is_freeze_tag():
		return "freeze"
	return "duel" if GameRulesScript.is_duel() else "football"

func _detect_format() -> String:
	if GameRulesScript.is_freeze_tag():
		return "freeze"
	if GameRulesScript.is_duel():
		return "duel"
	match GameRulesScript.current_mode:
		GameRulesScript.GameMode.MODE_1V1: return "1v1"
		GameRulesScript.GameMode.MODE_2V2: return "2v2"
		_: return "4v4"

## Определяет текущую карту (уникальный код и название) из сцены или NetworkManager.
func refresh_active_map() -> void:
	var new_key: String = ""
	var new_code: String = ""
	var new_name: String = ""
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	var scene: Node = tree.current_scene if tree != null else null
	if scene != null and scene.has_meta("custom_map_data"):
		var d = scene.get_meta("custom_map_data")
		if d is Dictionary:
			var sha: String = str(d.get("_content_sha", ""))
			if not sha.is_empty():
				new_code = AuthorCryptoScript.format_code(sha, 4, 8)
			new_name = str(scene.get_meta("custom_map_name", d.get("name", "Custom Map")))
			if not new_code.is_empty():
				new_key = "code:" + new_code
			elif str(scene.get_meta("custom_map_path", "")).ends_with("test_arena/map.tscn"):
				new_key = "builtin:test_arena"
				new_code = "TEST-ARENA"
				new_name = "Standard Arena"
			else:
				new_key = "map:" + new_name
	elif scene != null and "_data" in scene:
		var d = scene.get("_data")
		if d is Dictionary:
			var sha: String = str(d.get("_content_sha", ""))
			if not sha.is_empty():
				new_code = AuthorCryptoScript.format_code(sha, 4, 8)
			new_name = str(d.get("name", "Map Editor"))
			new_key = ("code:" + new_code) if not new_code.is_empty() else ("editor:" + new_name)
	if new_key.is_empty():
		var mid: String = _detect_map_id()
		if mid == "test_arena":
			new_key = "builtin:test_arena"
			new_code = "TEST-ARENA"
			new_name = "Standard Arena"
		else:
			new_key = "map:" + mid
			new_name = mid
	if new_key != _active_map_key and (_map_dirty_pad or _map_dirty_kbm):
		_flush_map_sticks()
	if new_key != _active_map_key:
		_has_prev_stick = false
	_active_map_key = new_key
	_active_map_code = new_code
	_active_map_name = new_name

## Подключает менеджер Заморозки (0 опросов в 120 Гц, работа только через сигналы и кэш-ссылку).
func attach_freeze_tag_manager(mgr: Node) -> void:
	if _freeze_mgr != null and is_instance_valid(_freeze_mgr) and _freeze_mgr != mgr:
		if _freeze_mgr.has_signal("round_started") and _freeze_mgr.is_connected("round_started", Callable(self, "_on_freeze_round_started")):
			_freeze_mgr.disconnect("round_started", Callable(self, "_on_freeze_round_started"))
		if _freeze_mgr.has_signal("match_ended") and _freeze_mgr.is_connected("match_ended", Callable(self, "_on_freeze_match_ended")):
			_freeze_mgr.disconnect("match_ended", Callable(self, "_on_freeze_match_ended"))
	_freeze_mgr = mgr
	if mgr == null or not is_instance_valid(mgr):
		return
	var cb_round := Callable(self, "_on_freeze_round_started")
	var cb_end := Callable(self, "_on_freeze_match_ended")
	if mgr.has_signal("round_started") and not mgr.is_connected("round_started", cb_round):
		mgr.connect("round_started", cb_round)
	if mgr.has_signal("match_ended") and not mgr.is_connected("match_ended", cb_end):
		mgr.connect("match_ended", cb_end)

## Начинает отслеживание одиночного матча (со строгой защитой от тестовых/свободных полётов).
func on_solo_match_started(overrides: Dictionary = {}, context_node: Node = null) -> bool:
	if is_non_match_flight(context_node):
		return false
	if _detect_net_mode() != "solo":
		return false
	var ov: Dictionary = overrides.duplicate()
	ov["net"] = "solo"
	begin_match(ov)
	return true

## Начинает отслеживание нового матча (вызывается сигналом game_started или тестом).
func begin_match(overrides: Dictionary = {}) -> void:
	_has_prev_stick = false
	refresh_active_map()
	_match_active = true
	_match_start_ts = int(overrides.get("ts", Time.get_unix_time_from_system()))
	_match_input_mode = str(overrides.get("input", _detect_input_mode()))
	_match_net_mode = str(overrides.get("net", _detect_net_mode()))
	_match_play_mode = str(overrides.get("play_mode", _detect_play_mode()))
	_match_format = str(overrides.get("format", _detect_format()))
	_match_map_id = str(overrides.get("map_id", _detect_map_id()))
	_match_dur = 0.0
	_match_air_time = 0.0
	_match_goals = 0
	_match_assists = 0
	_match_possessions = 0
	_match_possession_time = 0.0
	_match_possession_goals = 0
	_match_crashes = 0
	_match_duel_hunter_score = 0
	_match_duel_hunter_rounds = 0
	_match_duel_victim_score = 0
	_match_duel_victim_rounds = 0
	_match_duel_close_sec = 0.0
	_match_freeze_freezes = 0
	_match_freeze_unfreezes = 0
	_match_freeze_times_frozen = 0
	_match_freeze_rounds_played = 0
	_match_freeze_rounds_won = 0
	_match_freeze_hunter_sec = 0.0
	_local_owns_ball = false
	_last_carrier_id = -1
	_last_carrier_team = ""
	_duel_prev_blue = 0
	_duel_prev_orange = 0
	_duel_close_probe_acc = 0.0
	_duel_pre_swap_role = ""
	_duel_swap_pending_score = false
	_duel_swap_notified = false
	if _match_play_mode == "duel":
		_duel_last_role = _get_local_team()
		_match_duel_hunter_rounds = 1 if _duel_last_role == "blue" else 0
		_match_duel_victim_rounds = 1 if _duel_last_role == "orange" else 0
		if _tsm != null and "blue_score" in _tsm and "orange_score" in _tsm:
			var cur_b: int = int(_tsm.get("blue_score"))
			var cur_o: int = int(_tsm.get("orange_score"))
			if cur_b > 0 or cur_o > 0:
				_duel_prev_blue = cur_b
				_duel_prev_orange = cur_o
	else:
		_duel_last_role = ""
	if _match_play_mode == "freeze" and (_freeze_mgr == null or not is_instance_valid(_freeze_mgr)):
		if _net != null and "freeze_tag_manager" in _net:
			var nm_mgr = _net.get("freeze_tag_manager")
			if nm_mgr != null and is_instance_valid(nm_mgr):
				attach_freeze_tag_manager(nm_mgr)
	_match_left.fill(0)
	_match_right.fill(0)

func _physics_process(delta: float) -> void:
	if _free_dirty_pad or _free_dirty_kbm:
		_free_flush_timer += delta
		if _free_flush_timer >= FREE_AUTOSAVE_INTERVAL_SEC:
			flush_free_sticks()

	if not _match_active:
		return
	var is_playing: bool = true
	if _match_play_mode == "freeze":
		if _freeze_mgr != null and is_instance_valid(_freeze_mgr):
			is_playing = int(_freeze_mgr.get("phase")) == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING
		else:
			is_playing = false
	elif _tsm != null and "is_match_active" in _tsm:
		is_playing = bool(_tsm.get("is_match_active"))
	if not is_playing:
		return

	_match_dur += delta
	_match_air_time += delta
	if _local_owns_ball:
		_match_possession_time += delta
	if _settings != null or _input_router != null:
		_input_mode_probe_acc += delta
		if _input_mode_probe_acc >= INPUT_MODE_DETECT_INTERVAL_SEC:
			_input_mode_probe_acc = 0.0
			_match_input_mode = _detect_input_mode()

	# В Дуэли считаем время на критической дистанции (<5 м) с частотой ~10 Гц
	if _match_play_mode == "duel":
		_duel_close_probe_acc += delta
		if _duel_close_probe_acc >= 0.1:
			var step_dt: float = _duel_close_probe_acc
			_duel_close_probe_acc = 0.0
			_sample_duel_close_distance(step_dt)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _match_active:
			handle_local_match_leave("wm_close")
		flush_free_sticks()

func _exit_tree() -> void:
	flush_free_sticks()

func _read_calibrated_axis(axis_prop: String, inv_prop: String, default_idx: int) -> float:
	var idx: int = default_idx
	var inv: bool = false
	if _settings != null:
		if axis_prop in _settings:
			idx = int(_settings.get(axis_prop))
		if inv_prop in _settings:
			inv = bool(_settings.get(inv_prop))
	var v: float = float(_input_router.get_axis(idx))
	return -v if inv else v

## Записывает один тик положения стиков (-1..1) в сетку 64x64 непрерывной линией (Брезенхем, 0 аллокаций).
func record_stick_sample(input_mode: String, left: Vector2, right: Vector2) -> void:
	const G: int = StoreScript.STICK_GRID
	const HALF: float = float(G) * 0.5
	const MAX_C: int = G - 1
	var lx: int = clampi(int((clampf(left.x, -1.0, 1.0) + 1.0) * HALF), 0, MAX_C)
	var ly: int = clampi(int((clampf(left.y, -1.0, 1.0) + 1.0) * HALF), 0, MAX_C)
	var rx: int = clampi(int((clampf(right.x, -1.0, 1.0) + 1.0) * HALF), 0, MAX_C)
	var ry: int = clampi(int((clampf(right.y, -1.0, 1.0) + 1.0) * HALF), 0, MAX_C)

	var now_ms: int = Time.get_ticks_msec()
	var continuous: bool = _has_prev_stick and _prev_stick_input == input_mode and (now_ms - _prev_stick_ms) <= 50
	var is_pad: bool = (input_mode == "pad")

	_rasterize_stick_line(true, is_pad, _prev_lx, _prev_ly, lx, ly, continuous)
	_rasterize_stick_line(false, is_pad, _prev_rx, _prev_ry, rx, ry, continuous)
	# Реальный тик (для честного времени налёта): последний элемент массива
	_inc_stick_bin(true, is_pad, StoreScript.STICK_TICKS_IDX, 1)
	_inc_stick_bin(false, is_pad, StoreScript.STICK_TICKS_IDX, 1)

	_has_prev_stick = true
	_prev_stick_ms = now_ms
	_prev_stick_input = input_mode
	_prev_lx = lx
	_prev_ly = ly
	_prev_rx = rx
	_prev_ry = ry

	if not _match_active:
		if is_pad:
			_free_dirty_pad = true
		else:
			_free_dirty_kbm = true
	if is_pad:
		_map_dirty_pad = true
	else:
		_map_dirty_kbm = true

func _inc_stick_bin(is_left: bool, is_pad: bool, idx: int, weight: int) -> void:
	if _match_active:
		if is_left:
			_match_left[idx] += weight
		else:
			_match_right[idx] += weight
	elif is_pad:
		if is_left:
			_free_pending_left_pad[idx] += weight
		else:
			_free_pending_right_pad[idx] += weight
	else:
		if is_left:
			_free_pending_left_kbm[idx] += weight
		else:
			_free_pending_right_kbm[idx] += weight

	if is_pad:
		if is_left:
			_session_left_pad[idx] += weight
			_map_pending_left_pad[idx] += weight
		else:
			_session_right_pad[idx] += weight
			_map_pending_right_pad[idx] += weight
	else:
		if is_left:
			_session_left_kbm[idx] += weight
			_map_pending_left_kbm[idx] += weight
		else:
			_session_right_kbm[idx] += weight
			_map_pending_right_kbm[idx] += weight

func _rasterize_stick_line(is_left: bool, is_pad: bool, x0: int, y0: int, x1: int, y1: int, continuous: bool) -> void:
	const G: int = StoreScript.STICK_GRID
	# Метрика «число проходов»: заход в клетку = +1, скорость и стояние на месте вес не меняют.
	if not continuous:
		_inc_stick_bin(is_left, is_pad, y1 * G + x1, 1)
		return
	if x0 == x1 and y0 == y1:
		return
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var cx: int = x0
	var cy: int = y0
	while true:
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			cx += sx
		if e2 <= dx:
			err += dx
			cy += sy
		_inc_stick_bin(is_left, is_pad, cy * G + cx, 1)
		if cx == x1 and cy == y1:
			break

func _flush_map_sticks() -> void:
	if _active_map_key.is_empty():
		refresh_active_map()
	if _map_dirty_pad:
		store.record_map_stick_samples(_active_map_key, _active_map_code, _active_map_name, "pad", _map_pending_left_pad, _map_pending_right_pad)
		_map_pending_left_pad.fill(0)
		_map_pending_right_pad.fill(0)
		_map_dirty_pad = false
	if _map_dirty_kbm:
		store.record_map_stick_samples(_active_map_key, _active_map_code, _active_map_name, "kbm", _map_pending_left_kbm, _map_pending_right_kbm)
		_map_pending_left_kbm.fill(0)
		_map_pending_right_kbm.fill(0)
		_map_dirty_kbm = false

## Сбрасывает накопленные нематчевые сэмплы стиков на диск с сохранением подписи.
func flush_free_sticks() -> void:
	_has_prev_stick = false
	_free_flush_timer = 0.0
	if not _free_dirty_pad and not _free_dirty_kbm and not _map_dirty_pad and not _map_dirty_kbm:
		return
	var day: String = StoreScript.date_string_from_unix(int(Time.get_unix_time_from_system()))
	if _free_dirty_pad:
		store.record_free_stick_samples(day, "pad", _free_pending_left_pad, _free_pending_right_pad)
		_free_pending_left_pad.fill(0)
		_free_pending_right_pad.fill(0)
		_free_dirty_pad = false
	if _free_dirty_kbm:
		store.record_free_stick_samples(day, "kbm", _free_pending_left_kbm, _free_pending_right_kbm)
		_free_pending_left_kbm.fill(0)
		_free_pending_right_kbm.fill(0)
		_free_dirty_kbm = false
	_flush_map_sticks()
	if store.trust_status == StoreScript.TRUST_VERIFIED:
		store.save_signed(stats_file_path)
	profile_updated.emit()

func _sample_duel_close_distance(step_dt: float) -> void:
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree == null or tree.current_scene == null:
		return
	var local_drone: Node3D = null
	var min_dist: float = 9999.0
	var drones: Array = []
	for child in tree.current_scene.get_children():
		if child is Node3D and child.has_method("get_team"):
			drones.append(child)
			if child.is_multiplayer_authority():
				local_drone = child
	if local_drone == null:
		return
	for d in drones:
		if d != local_drone:
			var dist: float = local_drone.global_position.distance_to((d as Node3D).global_position)
			if dist < min_dist:
				min_dist = dist
	if min_dist < 5.0:
		_match_duel_close_sec += step_dt

func _on_game_started(_assignments: Dictionary) -> void:
	if is_non_match_flight():
		return
	begin_match()

func _on_match_phase_changed(phase: int, _timer_val: float) -> void:
	if phase == GameRulesScript.MatchPhase.PLAYING and not _match_active:
		if is_non_match_flight():
			return
		begin_match()

func _on_goal_scored(scoring_team: String, _blue: int, _orange: int, scorer_name: String = "") -> void:
	if not _match_active:
		return
	var my_team: String = _get_local_team()
	var my_name: String = _get_local_player_name()
	if scoring_team == my_team:
		if _local_owns_ball or (my_name != "" and scorer_name == my_name):
			_match_goals += 1
			_match_possession_goals += 1
		elif _last_carrier_team == my_team and _last_carrier_id == _get_local_peer_id():
			_match_assists += 1
		elif _local_owns_ball:
			_match_possession_goals += 1

func _on_ball_owner_changed(new_owner_peer_id: int, reason: String, _pos: Vector3) -> void:
	if not _match_active:
		return
	var my_id: int = _get_local_peer_id()
	var prev_was_me: bool = _local_owns_ball
	_local_owns_ball = (new_owner_peer_id == my_id)
	if _local_owns_ball and not prev_was_me:
		_match_possessions += 1
		if reason == "pass" and _last_carrier_id > 0 and _last_carrier_id != my_id:
			pass
	if prev_was_me and not _local_owns_ball and new_owner_peer_id > 0 and new_owner_peer_id != my_id and reason == "pass":
		_match_assists += 1
	if new_owner_peer_id > 0:
		_last_carrier_id = new_owner_peer_id
		_last_carrier_team = _get_local_team()

func _on_kill_event(_killer_id: int, victim_id: int, _reason: String) -> void:
	if not _match_active:
		return
	if victim_id == _get_local_peer_id():
		_match_crashes += 1

## Уведомляет StatsService перед обменом очков и ролей в Дуэли, чтобы bounty не перепутался с очками Убегающего.
func notify_duel_scores_swapping() -> void:
	if not _match_active or _match_play_mode != "duel":
		return
	_duel_pre_swap_role = _get_local_team()
	_duel_swap_pending_score = true
	_duel_swap_notified = true

func _handle_duel_role_swap() -> void:
	if not _match_active or _match_play_mode != "duel":
		return
	if _duel_swap_notified:
		_duel_swap_notified = false
	else:
		_duel_pre_swap_role = _duel_last_role if _duel_last_role != "" else ("orange" if _get_local_team() == "blue" else "blue")
		_duel_swap_pending_score = true
	var new_role: String = "orange" if _duel_pre_swap_role == "blue" else "blue"
	var detected: String = _get_local_team()
	if detected == "blue" or detected == "orange":
		if detected != _duel_pre_swap_role:
			new_role = detected
	_duel_last_role = new_role
	if new_role == "blue":
		_match_duel_hunter_rounds += 1
	else:
		_match_duel_victim_rounds += 1

func _on_duel_roles_swapped(_roles: Dictionary) -> void:
	_handle_duel_role_swap()

func _on_duel_local_roles_swapped() -> void:
	_handle_duel_role_swap()

func _on_score_changed(blue: int, orange: int) -> void:
	if not _match_active or _match_play_mode != "duel":
		return
	if _duel_prev_blue == 0 and _duel_prev_orange == 0 and blue == GameRulesScript.DUEL_START_SCORE and orange == GameRulesScript.DUEL_START_SCORE:
		_duel_prev_blue = blue
		_duel_prev_orange = orange
		return
	if _duel_swap_pending_score:
		_duel_swap_pending_score = false
		var bounty: int = maxi(0, orange - _duel_prev_blue)
		if _duel_pre_swap_role == "blue" and bounty > 0:
			_match_duel_hunter_score += bounty
		_duel_prev_blue = blue
		_duel_prev_orange = orange
		return
	var my_team: String = _get_local_team()
	_duel_last_role = my_team
	var d_blue: int = maxi(0, blue - _duel_prev_blue)
	var d_orange: int = maxi(0, orange - _duel_prev_orange)
	_duel_prev_blue = blue
	_duel_prev_orange = orange
	if my_team == "blue":
		if d_blue > 0:
			_match_duel_hunter_score += d_blue
	else:
		if d_orange > 0:
			_match_duel_victim_score += d_orange

static func is_clutch_score(play_mode: String, blue_score: int, orange_score: int) -> bool:
	if play_mode == "duel":
		var max_s: int = maxi(blue_score, orange_score)
		if max_s <= 0:
			return true
		return float(absi(blue_score - orange_score)) <= float(max_s) * 0.10
	return absi(blue_score - orange_score) <= 1

func _on_match_ended(winner: String, blue_score: int, orange_score: int) -> void:
	if not _match_active:
		return
	if _match_play_mode == "freeze":
		return
	var my_team: String = _get_local_team()
	var outcome: String = "draw"
	if winner == my_team:
		outcome = "win"
	elif winner != "" and winner != "draw":
		outcome = "loss"
	var is_clutch: bool = is_clutch_score(_match_play_mode, blue_score, orange_score)
	var score_text: String = "%d:%d" % [blue_score, orange_score]
	finalize_match(true, outcome, score_text, is_clutch)

func _on_freeze_round_started(round_index: int, _max_rounds: int, _hunter_team: String) -> void:
	if is_non_match_flight():
		return
	if not _match_active or (round_index == 1 and _match_net_mode == "solo" and _match_dur > 0.0):
		begin_match({"play_mode": "freeze", "format": "freeze"})

func _collect_freeze_match_stats(summary: Dictionary) -> Dictionary:
	var local_pid: int = _get_local_peer_id()
	var pdata: Dictionary = {}
	if _freeze_mgr != null and is_instance_valid(_freeze_mgr) and _freeze_mgr.has_method("get_player_data"):
		pdata = _freeze_mgr.get_player_data(local_pid)
		if pdata.is_empty():
			var ld: Node = _get_local_drone()
			if ld != null and "net_peer_id" in ld:
				pdata = _freeze_mgr.get_player_data(int(ld.get("net_peer_id")))
	if not pdata.is_empty():
		_match_freeze_freezes = int(pdata.get("freezes", 0))
		_match_freeze_unfreezes = int(pdata.get("unfreezes", 0))
		_match_freeze_times_frozen = int(pdata.get("times_frozen", 0))
		_match_crashes = maxi(_match_crashes, int(pdata.get("deaths", 0)))

	var my_team: String = str(pdata.get("team", ""))
	if my_team != "blue" and my_team != "orange":
		my_team = _get_local_team()

	var rw_raw = summary.get("round_wins", {})
	var rw: Dictionary = rw_raw if rw_raw is Dictionary else {}
	if rw.is_empty() and _freeze_mgr != null and is_instance_valid(_freeze_mgr) and "round_wins" in _freeze_mgr:
		var mgr_rw = _freeze_mgr.get("round_wins")
		if mgr_rw is Dictionary:
			rw = mgr_rw
	var wb: int = int(rw.get("blue", 0))
	var wo: int = int(rw.get("orange", 0))

	var ht_raw = summary.get("hunter_total_time", {})
	var ht: Dictionary = ht_raw if ht_raw is Dictionary else {}
	if ht.is_empty() and _freeze_mgr != null and is_instance_valid(_freeze_mgr) and "hunter_total_time" in _freeze_mgr:
		var mgr_ht = _freeze_mgr.get("hunter_total_time")
		if mgr_ht is Dictionary:
			ht = mgr_ht
	var tb: float = float(ht.get("blue", 0.0))
	var to: float = float(ht.get("orange", 0.0))

	var r_idx: int = int(summary.get("round_index", 0))
	if r_idx <= 0 and _freeze_mgr != null and is_instance_valid(_freeze_mgr) and "round_index" in _freeze_mgr:
		r_idx = int(_freeze_mgr.get("round_index"))

	_match_freeze_rounds_played = maxi(wb + wo, r_idx)
	_match_freeze_rounds_won = wb if my_team == "blue" else wo
	_match_freeze_hunter_sec = tb if my_team == "blue" else to
	return {"my_team": my_team, "wb": wb, "wo": wo}

func _on_freeze_match_ended(winner_team: String, is_tiebreaker: bool, summary: Dictionary) -> void:
	if not _match_active:
		return
	var info: Dictionary = _collect_freeze_match_stats(summary)
	var my_team: String = str(info.get("my_team", "blue"))
	var wb: int = int(info.get("wb", 0))
	var wo: int = int(info.get("wo", 0))
	var outcome: String = "draw"
	if winner_team == my_team:
		outcome = "win"
	elif winner_team != "" and winner_team != "draw":
		outcome = "loss"
	var is_clutch: bool = is_tiebreaker or absi(wb - wo) <= 1
	var score_text: String = ("%d:%d (TB)" % [wb, wo]) if is_tiebreaker else ("%d:%d" % [wb, wo])
	finalize_match(true, outcome, score_text, is_clutch)

func _is_leave_penalized_mode(net_mode: String) -> bool:
	return net_mode == "mp_serious" or net_mode == "mp"

func discard_active_match() -> void:
	if not _match_active:
		return
	_match_active = false
	_flush_map_sticks()
	if store.trust_status == StoreScript.TRUST_VERIFIED:
		store.save_signed(stats_file_path)
	profile_updated.emit()

func handle_local_match_leave(_reason: String = "quit") -> void:
	if not _match_active:
		return
	if GameRulesScript.current_phase == GameRulesScript.MatchPhase.ENDED:
		discard_active_match()
		return
	if _is_leave_penalized_mode(_match_net_mode):
		finalize_match(false, "loss", "Left", false)
	else:
		discard_active_match()

func handle_server_disconnected(was_host_leave: bool) -> void:
	if not _match_active:
		return
	if was_host_leave or GameRulesScript.current_phase == GameRulesScript.MatchPhase.ENDED:
		discard_active_match()
		return
	if _is_leave_penalized_mode(_match_net_mode):
		finalize_match(false, "loss", "Left", false)
	else:
		discard_active_match()

func _on_lobby_returned() -> void:
	if _match_active:
		discard_active_match()

func _on_server_disconnected() -> void:
	var was_host_leave: bool = false
	if _net != null and "last_disconnect_was_host_leave" in _net:
		was_host_leave = bool(_net.get("last_disconnect_was_host_leave"))
	handle_server_disconnected(was_host_leave)

func _on_network_game_ended(stats: Dictionary) -> void:
	if not _match_active:
		return
	var winner: String = str(stats.get("winner", "draw"))
	var b_s: int = int(stats.get("blue", 0))
	var o_s: int = int(stats.get("orange", 0))
	var is_tech: bool = bool(stats.get("tech_win", false))
	if bool(stats.get("is_freeze_tag", false)) or _match_play_mode == "freeze":
		var f_summary: Dictionary = {
			"round_wins": {
				"blue": int(stats.get("round_wins_blue", b_s)),
				"orange": int(stats.get("round_wins_orange", o_s)),
			},
			"hunter_total_time": {
				"blue": float(stats.get("hunter_time_blue", 0.0)),
				"orange": float(stats.get("hunter_time_orange", 0.0)),
			},
			"round_index": int(stats.get("round_index", 0)),
		}
		var info: Dictionary = _collect_freeze_match_stats(f_summary)
		var f_team: String = str(info.get("my_team", _get_local_team()))
		var wb: int = int(info.get("wb", b_s))
		var wo: int = int(info.get("wo", o_s))
		var f_outcome: String = "draw"
		if winner == f_team:
			f_outcome = "win"
		elif winner != "" and winner != "draw":
			f_outcome = "loss"
		var is_tb: bool = bool(stats.get("is_tiebreaker", false))
		var f_clutch: bool = (not is_tech) and (is_tb or absi(wb - wo) <= 1)
		var f_score_text: String = ("Tech win (%d:%d)" % [wb, wo]) if is_tech else (("%d:%d (TB)" % [wb, wo]) if is_tb else ("%d:%d" % [wb, wo]))
		finalize_match(true, f_outcome, f_score_text, f_clutch)
		return
	var my_team: String = _get_local_team()
	var outcome: String = "draw"
	if winner == my_team:
		outcome = "win"
	elif winner != "" and winner != "draw":
		outcome = "loss"
	var is_clutch: bool = (not is_tech) and is_clutch_score(_match_play_mode, b_s, o_s)
	var score_text: String = ("Tech win (%d:%d)" % [b_s, o_s]) if is_tech else ("%d:%d" % [b_s, o_s])
	finalize_match(true, outcome, score_text, is_clutch)

func _on_match_aborted() -> void:
	if not _match_active:
		return
	handle_local_match_leave("aborted")

## Завершает запись матча и сохраняет подписанный профиль на диск.
func finalize_match(finished: bool, outcome: String, score_text: String = "", is_clutch: bool = false) -> void:
	if not _match_active:
		return
	_match_active = false
	if _match_map_id == "test_arena" and is_inside_tree():
		_match_map_id = _detect_map_id()
	if _match_net_mode == "solo":
		var local_drone: Node = _get_local_drone()
		if local_drone != null and "player_state" in local_drone:
			var ps = local_drone.get("player_state")
			if ps != null:
				if _match_play_mode == "football":
					_match_goals = maxi(_match_goals, int(ps.get("goals")))
					_match_assists = maxi(_match_assists, int(ps.get("passes")))
					_match_possession_time = maxf(_match_possession_time, float(ps.get("time_with_ball")))
					_match_crashes = maxi(_match_crashes, int(ps.get("deaths")))
				elif _match_play_mode == "duel":
					_match_crashes = maxi(_match_crashes, int(ps.get("deaths")))
	if _match_play_mode == "duel":
		if _match_duel_hunter_score > 0 and _match_duel_hunter_rounds == 0:
			_match_duel_hunter_rounds = 1
		if _match_duel_victim_score > 0 and _match_duel_victim_rounds == 0:
			_match_duel_victim_rounds = 1
		if _match_duel_hunter_rounds == 0 and _match_duel_victim_rounds == 0:
			_match_duel_hunter_rounds = 1
			_match_duel_victim_rounds = 1

	var rec := {
		"ts": _match_start_ts,
		"input": _match_input_mode,
		"net": _match_net_mode,
		"play_mode": _match_play_mode,
		"format": _match_format,
		"map_id": _match_map_id,
		"win": outcome,
		"finished": finished,
		"score_text": score_text,
		"dur": _match_dur,
		"air_time": _match_air_time,
		"goals": _match_goals,
		"assists": _match_assists,
		"possessions": _match_possessions,
		"possession_time": _match_possession_time,
		"possession_goals": _match_possession_goals,
		"duel_hunter_score": _match_duel_hunter_score,
		"duel_hunter_rounds": _match_duel_hunter_rounds,
		"duel_victim_score": _match_duel_victim_score,
		"duel_victim_rounds": _match_duel_victim_rounds,
		"duel_close_sec": _match_duel_close_sec,
		"crashes": _match_crashes,
		"clutch": is_clutch,
		"freeze_freezes": _match_freeze_freezes,
		"freeze_unfreezes": _match_freeze_unfreezes,
		"freeze_times_frozen": _match_freeze_times_frozen,
		"freeze_rounds_played": _match_freeze_rounds_played,
		"freeze_rounds_won": _match_freeze_rounds_won,
		"freeze_hunter_sec": _match_freeze_hunter_sec,
	}
	store.record_match(rec, _match_left, _match_right)
	_flush_map_sticks()
	# Сохраняем с подписью, если профиль не помечен как чужой/битый
	if store.trust_status == StoreScript.TRUST_VERIFIED:
		store.save_signed(stats_file_path)
	profile_updated.emit()

func get_profile(filter: Dictionary = {}) -> Dictionary:
	var f: Dictionary = filter.duplicate()
	f["session_start_ts"] = session_start_ts
	return CalcScript.compute_profile(store.data, f)

func get_stick_heatmap(input_mode: String = "pad", days_back: int = -1, source: String = "all", map_key: String = "") -> Dictionary:
	if not map_key.is_empty():
		var pend_l := PackedInt32Array()
		var pend_r := PackedInt32Array()
		if map_key == _active_map_key:
			pend_l = _map_pending_left_pad if input_mode == "pad" else _map_pending_left_kbm
			pend_r = _map_pending_right_pad if input_mode == "pad" else _map_pending_right_kbm
		return store.get_map_stick_heatmap(map_key, input_mode, pend_l, pend_r)
	var s_l: PackedInt32Array = _session_left_pad if input_mode == "pad" else _session_left_kbm
	var s_r: PackedInt32Array = _session_right_pad if input_mode == "pad" else _session_right_kbm
	return store.get_stick_heatmap(input_mode, days_back, s_l, s_r, 0, source)

func get_stick_maps_list(input_mode: String = "pad") -> Array:
	return store.get_stick_maps_list(input_mode)

func get_stick_days_list(input_mode: String = "pad") -> Array:
	return store.get_stick_days_list(input_mode)

func _has_nonzero_bins(arr: PackedInt32Array) -> bool:
	for v in arr:
		if v > 0:
			return true
	return false

func _clear_ram_stick_buffers(input_mode: String, clear_session: bool, clear_free_pending: bool, clear_match: bool, map_key_to_clear: String = "") -> bool:
	var changed: bool = false
	var do_pad: bool = (input_mode == "" or input_mode == "pad")
	var do_kbm: bool = (input_mode == "" or input_mode == "kbm")
	if clear_session:
		if do_pad and (_has_nonzero_bins(_session_left_pad) or _has_nonzero_bins(_session_right_pad)):
			_session_left_pad.fill(0)
			_session_right_pad.fill(0)
			changed = true
		if do_kbm and (_has_nonzero_bins(_session_left_kbm) or _has_nonzero_bins(_session_right_kbm)):
			_session_left_kbm.fill(0)
			_session_right_kbm.fill(0)
			changed = true
	if clear_free_pending:
		if do_pad and _free_dirty_pad:
			_free_pending_left_pad.fill(0)
			_free_pending_right_pad.fill(0)
			_free_dirty_pad = false
			changed = true
		if do_kbm and _free_dirty_kbm:
			_free_pending_left_kbm.fill(0)
			_free_pending_right_kbm.fill(0)
			_free_dirty_kbm = false
			changed = true
		if not _free_dirty_pad and not _free_dirty_kbm:
			_free_flush_timer = 0.0
	if clear_match and _match_active:
		if input_mode == "" or _match_input_mode == input_mode:
			if _has_nonzero_bins(_match_left) or _has_nonzero_bins(_match_right):
				_match_left.fill(0)
				_match_right.fill(0)
				changed = true
	if map_key_to_clear == "*" or (not map_key_to_clear.is_empty() and map_key_to_clear == _active_map_key):
		if do_pad and _map_dirty_pad:
			_map_pending_left_pad.fill(0)
			_map_pending_right_pad.fill(0)
			_map_dirty_pad = false
			changed = true
		if do_kbm and _map_dirty_kbm:
			_map_pending_left_kbm.fill(0)
			_map_pending_right_kbm.fill(0)
			_map_dirty_kbm = false
			changed = true
	return changed

func _finalize_stick_delete(removed: int, ram_changed: bool) -> Dictionary:
	if removed > 0:
		var res: Dictionary = store.save_signed(stats_file_path)
		if not bool(res.get("ok", false)):
			return {"ok": false, "removed": removed, "err": str(res.get("err", I18nScript.t("Save error")))}
	if removed > 0 or ram_changed:
		profile_updated.emit()
	return {"ok": true, "removed": removed, "err": ""}

## Очищает данные стиков только текущей сессии (в RAM).
func clear_session_sticks(input_mode: String = "") -> Dictionary:
	_has_prev_stick = false
	var ram_changed: bool = _clear_ram_stick_buffers(input_mode, true, true, true, "")
	if ram_changed:
		profile_updated.emit()
	return {"ok": true, "removed": 1 if ram_changed else 0, "err": ""}

## Удаляет данные стиков за конкретный день (YYYY-MM-DD).
func delete_stick_day(day: String, input_mode: String = "", source: String = "all") -> Dictionary:
	if store.trust_status != StoreScript.TRUST_VERIFIED:
		return {"ok": false, "removed": 0, "err": I18nScript.t("Profile is unverified")}
	var today: String = StoreScript.date_string_from_unix(int(Time.get_unix_time_from_system()))
	var is_today: bool = (day == today)
	var ram_changed: bool = false
	if is_today:
		ram_changed = _clear_ram_stick_buffers(
			input_mode,
			source == "all",
			source == "all" or source == "free",
			source == "all" or source == "matches",
			""
		)
	var removed: int = store.delete_stick_day(day, input_mode, source)
	return _finalize_stick_delete(removed, ram_changed)

## Удаляет данные стиков за последние N дней (или текущую сессию при days_back == 0).
func delete_stick_recent_days(days_back: int, input_mode: String = "", source: String = "all") -> Dictionary:
	if days_back == 0:
		return clear_session_sticks(input_mode)
	if store.trust_status != StoreScript.TRUST_VERIFIED:
		return {"ok": false, "removed": 0, "err": I18nScript.t("Profile is unverified")}
	if days_back < 0:
		return clear_all_stick_data(input_mode, source, true)
	var ram_changed: bool = _clear_ram_stick_buffers(
		input_mode,
		source == "all",
		source == "all" or source == "free",
		source == "all" or source == "matches",
		""
	)
	var removed: int = store.delete_stick_recent_days(days_back, input_mode, source)
	return _finalize_stick_delete(removed, ram_changed)

## Полностью очищает данные стиков за всё время.
func clear_all_stick_data(input_mode: String = "", source: String = "all", include_maps: bool = true) -> Dictionary:
	if store.trust_status != StoreScript.TRUST_VERIFIED:
		return {"ok": false, "removed": 0, "err": I18nScript.t("Profile is unverified")}
	var ram_changed: bool = _clear_ram_stick_buffers(
		input_mode,
		source == "all",
		source == "all" or source == "free",
		source == "all" or source == "matches",
		"*" if include_maps else ""
	)
	var removed: int = store.clear_all_stick_data(input_mode, source, include_maps)
	return _finalize_stick_delete(removed, ram_changed)

## Удаляет накопленные данные стиков для конкретной карты.
func delete_map_stick_data(map_key: String, input_mode: String = "") -> Dictionary:
	if store.trust_status != StoreScript.TRUST_VERIFIED:
		return {"ok": false, "removed": 0, "err": I18nScript.t("Profile is unverified")}
	var ram_changed: bool = _clear_ram_stick_buffers(input_mode, false, false, false, map_key)
	var removed: int = store.delete_map_stick_data(map_key, input_mode)
	return _finalize_stick_delete(removed, ram_changed)

func get_trust_status() -> String:
	return store.trust_status

func get_author_id() -> String:
	return store.owner_author_id

func get_compact_card_dict(play_mode: String = "football") -> Dictionary:
	var prof: Dictionary = get_profile({"input": "pad", "net": "mp", "play_mode": play_mode, "days": -1})
	return {
		"author_id": store.owner_author_id,
		"trust": store.trust_status,
		"play_mode": play_mode,
		"radar": prof.get("radar", []),
		"labels": prof.get("labels", []),
		"archetype": prof.get("archetype", {}),
		"summary": prof.get("summary", {}),
	}
