class_name DemoRecorder extends RefCounted

# ==============================================================================
# DemoRecorder: Непрерывная запись демки матча (0 аллокаций в кадре, 0 лагов)
# ==============================================================================

const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCryptoScript = preload("res://scripts/maps/author_crypto.gd")

const CHUNK_MAX_BYTES: int = 1500000 # ~1.5 MB под 60 секунд записи
const RECORD_HZ: float = 60.0
const RECORD_INTERVAL: float = 1.0 / RECORD_HZ

var _drone: Node = null
var _is_recording: bool = false
var _record_acc: float = 0.0

var _record_buffer: PackedByteArray = PackedByteArray()
var _buf_offset: int = 0

var _compressed_chunks: Array = [] # Array of {"raw_size": int, "bytes": PackedByteArray}
var _active_threads: Array[int] = []

var _total_ticks: int = 0
var _match_start_time: float = 0.0
var _match_start_datetime: String = ""
var _meta_header: Dictionary = {}
var _custom_data_to_save: Dictionary = {}
var _events: Array = [] # Список ключевых событий (голы, смерти, пасы, отборы)
var _chat_messages: Array = [] # История чата матча с точным таймингом
var _known_roster: Dictionary = {} # pid -> Dictionary

var _ball_ref: Node = null
var _last_ball_search: float = 0.0

var _door_nodes: Array[Node] = []
var _last_record_ctx: Dictionary = {}

func _init(p_drone: Node) -> void:
	_drone = p_drone
	_record_buffer.resize(CHUNK_MAX_BYTES)

func is_recording() -> bool:
	return _is_recording


func _resolve_record_context() -> Dictionary:
	var nm = _get_network_manager()
	var is_net: bool = nm != null and nm.is_network_active
	var is_duel_match: bool = GameRules.is_duel()
	var ctx_tag: String = ""
	if _drone != null and is_instance_valid(_drone):
		if _drone.has_meta("demo_record_context"):
			ctx_tag = str(_drone.get_meta("demo_record_context", ""))
		if ctx_tag.is_empty():
			var p: Node = _drone.get_parent()
			if p != null and p.has_meta("demo_record_context"):
				ctx_tag = str(p.get_meta("demo_record_context", ""))
			elif p != null and p.get_parent() != null and p.get_parent().has_meta("demo_record_context"):
				ctx_tag = str(p.get_parent().get_meta("demo_record_context", ""))
		if ctx_tag.is_empty() and _drone.is_inside_tree() and _drone.get_tree() != null:
			var sc: Node = _drone.get_tree().current_scene
			if sc != null and sc.has_meta("demo_record_context"):
				ctx_tag = str(sc.get_meta("demo_record_context", ""))
	var is_editor_test: bool = (ctx_tag == "editor_test")
	var is_workshop_flight: bool = (ctx_tag == "workshop_flight")
	if not is_editor_test and not is_workshop_flight and _drone != null and is_instance_valid(_drone):
		if bool(_drone.get("simple_flight_hud")):
			is_workshop_flight = true
	var record_context: String = "editor_test" if is_editor_test else ("workshop_flight" if is_workshop_flight else "match")
	return {
		"is_duel": is_duel_match,
		"is_freeze_tag": GameRules.is_freeze_tag(),
		"is_network": is_net,
		"is_workshop_flight": is_workshop_flight,
		"is_editor_test": is_editor_test,
		"record_context": record_context,
	}


## Начать запись матча
func start_recording() -> void:
	if _is_recording:
		return
	if GameRules.is_free_flight():
		return
	var ctx: Dictionary = _resolve_record_context()
	_last_record_ctx = ctx
	var ss = _get_settings()
	if ss:
		if ss.has_method("should_record_demo"):
			if not ss.should_record_demo(
				bool(ctx.get("is_duel", false)),
				bool(ctx.get("is_network", false)),
				bool(ctx.get("is_workshop_flight", false)),
				bool(ctx.get("is_editor_test", false)),
				bool(ctx.get("is_freeze_tag", false))
			):
				return
		elif not ss.demos_enabled:
			return

	_is_recording = true
	_total_ticks = 0
	_record_acc = 0.0
	_buf_offset = 0
	_compressed_chunks.clear()
	_events.clear()
	_chat_messages.clear()
	_active_threads.clear()
	_known_roster.clear()
	_custom_data_to_save.clear()

	var nm = _get_network_manager()
	if nm and not nm.chat_message.is_connected(_on_network_chat_message):
		nm.chat_message.connect(_on_network_chat_message)

	_match_start_time = Time.get_ticks_msec() / 1000.0
	var dt_dict := Time.get_datetime_dict_from_system()
	_match_start_datetime = "%04d-%02d-%02d %02d:%02d:%02d" % [
		dt_dict.year, dt_dict.month, dt_dict.day,
		dt_dict.hour, dt_dict.minute, dt_dict.second
	]

	_cache_doors()
	_build_initial_meta()
	var gl: Node = _get_game_log()
	if gl:
		gl.info(&"SYS", "demo_record_start", {"map": str(_meta_header.get("map_name", ""))})

## Вызывается каждый кадр из drone.gd (_process)
func record_tick(delta: float) -> void:
	if not _is_recording or _drone == null or not is_instance_valid(_drone):
		return

	_record_acc += delta
	if _record_acc < RECORD_INTERVAL:
		return
	_record_acc -= RECORD_INTERVAL

	# Если чанк переполнился — отсылаем его на сжатие в фон
	if _buf_offset + 1024 > CHUNK_MAX_BYTES:
		_flush_current_chunk_async()

	_write_tick_binary()
	_total_ticks += 1

## Запись одного тика в бинарный буфер
func _write_tick_binary() -> void:
	var now: float = (Time.get_ticks_msec() / 1000.0) - _match_start_time
	var ts = _get_team_score()
	var clock: float = ts.match_time if ts else 0.0
	var phase: int = int(GameRules.current_phase)
	var b_score: int = ts.blue_score if ts else 0
	var o_score: int = ts.orange_score if ts else 0
	var bounty: int = roundi(float(ts.duel_bounty_pool)) if (ts and "duel_bounty_pool" in ts) else 0
	var zone_r: float = float(ts.duel_zone_radius) if (ts and "duel_zone_radius" in ts) else 0.0
	var f_mgr: Node = _get_freeze_manager() if GameRules.is_freeze_tag() else null
	if f_mgr != null:
		clock = float(f_mgr.get("phase_timer"))
		phase = int(f_mgr.get("phase"))
		var f_wins = f_mgr.get("round_wins")
		if f_wins is Dictionary:
			b_score = int(f_wins.get("blue", 0))
			o_score = int(f_wins.get("orange", 0))
		var fr_idx: int = clampi(int(f_mgr.get("round_index")), 0, 255)
		var fm_rnd: int = clampi(int(f_mgr.get("max_rounds")), 0, 255)
		var fh_bit: int = 1 if str(f_mgr.get("hunter_team")) == "orange" else 0
		bounty = fr_idx | (fm_rnd << 8) | (fh_bit << 16)

	# 1. Заголовок тика v2 (25 байт)
	_record_buffer.encode_float(_buf_offset + 0, now)
	_record_buffer.encode_float(_buf_offset + 4, clock)
	_record_buffer.encode_u8(_buf_offset + 8, phase)
	_record_buffer.encode_s32(_buf_offset + 9, b_score)
	_record_buffer.encode_s32(_buf_offset + 13, o_score)
	_record_buffer.encode_s32(_buf_offset + 17, bounty)
	_record_buffer.encode_float(_buf_offset + 21, zone_r)
	_buf_offset += 25

	# 2. Мяч (15 байт)
	_ensure_ball_ref()
	var b_pos := Vector3.ZERO
	var b_carrier: int = -1
	var b_state: int = 0
	if _ball_ref and is_instance_valid(_ball_ref):
		b_pos = _ball_ref.global_position
		b_carrier = int(_ball_ref.get("carrier_peer_id")) if "carrier_peer_id" in _ball_ref else -1
		b_state = int(_ball_ref.get("current_state")) if "current_state" in _ball_ref else 0

	_record_buffer.encode_float(_buf_offset + 0, b_pos.x)
	_record_buffer.encode_float(_buf_offset + 4, b_pos.y)
	_record_buffer.encode_float(_buf_offset + 8, b_pos.z)
	_record_buffer.encode_s16(_buf_offset + 12, b_carrier)
	_record_buffer.encode_u8(_buf_offset + 14, b_state)
	_buf_offset += 15

	# 3. Дроны (1 байт счётчик + N * 29 байт)
	var remote_map: Dictionary = _drone.remote_drones if ("remote_drones" in _drone) else {}
	var total_drones_count: int = 1 + remote_map.size()
	_record_buffer.encode_u8(_buf_offset, total_drones_count)
	_buf_offset += 1

	# Локальный дрон
	var local_frozen: bool = bool(_drone.get("is_frozen")) if ("is_frozen" in _drone) else false
	_encode_drone_state(
		_drone.net_peer_id if "net_peer_id" in _drone else 1,
		bool(_drone.get("is_dead")),
		bool(_drone.player_state.has_ball) if ("player_state" in _drone and _drone.player_state) else false,
		str(_drone.get("current_team")) == "blue",
		false, # Не бот
		bool(_drone.player_state.pass_window_active) if ("player_state" in _drone and _drone.player_state) else false,
		false,
		int(_drone.get("current_hp")),
		int(_drone.get("current_energy")) if "current_energy" in _drone else 100,
		_drone.global_position,
		_drone.global_transform.basis.get_rotation_quaternion(),
		_drone.mod_hud.last_stick_input if (_drone.mod_hud and "last_stick_input" in _drone.mod_hud) else Vector4.ZERO,
		local_frozen
	)

	# Удалённые дроны / боты
	for pid_val in remote_map:
		var p = remote_map[pid_val]
		if is_instance_valid(p) and p.is_inside_tree():
			var p_dead: bool = bool(p.is_dead) if "is_dead" in p else false
			var p_hb: bool = bool(p.has_ball) if "has_ball" in p else false
			var p_team: bool = (str(p.get("team")) == "blue")
			var p_bot: bool = bool(p.get("is_bot")) if "is_bot" in p else false
			var p_frozen: bool = bool(p.get("is_frozen")) if ("is_frozen" in p) else false
			var p_hp: int = int(p.get("health")) if "health" in p else 100
			var p_st: Vector4 = p.current_sticks if "current_sticks" in p else Vector4(p.get("target_thr") * 2.0 - 1.0, 0, 0, 0)
			var p_rot = p.global_transform.basis.get_rotation_quaternion()
			_encode_drone_state(
				int(pid_val), p_dead, p_hb, p_team, p_bot, false, false,
				p_hp, 100, p.global_position, p_rot, p_st, p_frozen
			)

	# 4. Шлюзы / двери
	_record_buffer.encode_u8(_buf_offset, _door_nodes.size())
	_buf_offset += 1
	for i in range(_door_nodes.size()):
		var dr = _door_nodes[i]
		var st_val: int = 0
		var pct_val: int = 0
		if is_instance_valid(dr):
			if dr.has_method("get_replay_state"):
				var r_st = dr.get_replay_state()
				if r_st is Dictionary:
					st_val = int(r_st.get("state", 0))
					pct_val = clampi(roundi(float(r_st.get("progress", 0.0)) * 255.0), 0, 255)
		_record_buffer.encode_u8(_buf_offset + 0, i)
		_record_buffer.encode_u8(_buf_offset + 1, st_val)
		_record_buffer.encode_u8(_buf_offset + 2, pct_val)
		_buf_offset += 3

func _encode_drone_state(pid: int, dead: bool, hb: bool, is_blue: bool, is_bot: bool, pass_w: bool, hot: bool, hp: int, energy: int, pos: Vector3, rot: Quaternion, sticks: Vector4, is_frozen: bool = false) -> void:
	var flags: int = 0
	if dead: flags |= 1
	if hb: flags |= 2
	if is_blue: flags |= 4
	if is_bot: flags |= 8
	if pass_w: flags |= 16
	if hot: flags |= 32
	if is_frozen: flags |= 64

	_record_buffer.encode_s16(_buf_offset + 0, pid)
	_record_buffer.encode_u8(_buf_offset + 2, flags)
	_record_buffer.encode_u8(_buf_offset + 3, clampi(hp, 0, 255))
	_record_buffer.encode_u8(_buf_offset + 4, clampi(energy, 0, 255))
	_record_buffer.encode_float(_buf_offset + 5, pos.x)
	_record_buffer.encode_float(_buf_offset + 9, pos.y)
	_record_buffer.encode_float(_buf_offset + 13, pos.z)
	DemoFormatScript.encode_quat(_record_buffer, _buf_offset + 17, rot)
	DemoFormatScript.encode_sticks(_record_buffer, _buf_offset + 25, sticks)
	_buf_offset += 29

func _flush_current_chunk_async() -> void:
	if _buf_offset <= 0:
		return
	var raw_chunk: PackedByteArray = _record_buffer.slice(0, _buf_offset)
	_buf_offset = 0

	var task_id = WorkerThreadPool.add_task(func():
		var comp := raw_chunk.compress(FileAccess.COMPRESSION_ZSTD)
		_compressed_chunks.append({
			"raw_size": raw_chunk.size(),
			"bytes": comp
		})
	)
	_active_threads.append(task_id)

## Зарегистрировать ключевое событие для CS2-таймлайна
func add_event(type: String, actor_pid: int = -1, target_pid: int = -1, pos: Vector3 = Vector3.ZERO, desc: String = "") -> void:
	if not _is_recording:
		return
	var t: float = (Time.get_ticks_msec() / 1000.0) - _match_start_time
	if type == "goal":
		for i in range(_events.size() - 1, -1, -1):
			var ev = _events[i]
			if ev is Dictionary and str(ev.get("type", "")) == "goal":
				if absf(t - float(ev.get("t", -10.0))) < 3.0:
					return
				break
	_events.append({
		"t": t,
		"type": type, # "goal", "death", "kill", "pass", "steal", "pickup", "throw"
		"actor": actor_pid,
		"target": target_pid,
		"pos": pos,
		"desc": desc
	})

## Обработчик сообщений чата из NetworkManager
func _on_network_chat_message(sender: String, text: String) -> void:
	add_chat_message(sender, text)

## Зарегистрировать сообщение чата с точным таймингом от начала матча
func add_chat_message(sender: String, text: String, team: String = "") -> void:
	if not _is_recording:
		return
	var t: float = maxf(0.0, (Time.get_ticks_msec() / 1000.0) - _match_start_time)
	var final_team := team
	if final_team.is_empty():
		if sender == "System" or sender == "Система":
			final_team = "system"
		else:
			var nm = _get_network_manager()
			if nm and "players" in nm:
				for pid in nm.players:
					var p_info = nm.players[pid]
					if p_info.player_name == sender:
						final_team = str(p_info.team)
						break
			if final_team.is_empty():
				for r_pid in _known_roster:
					var r_entry = _known_roster[r_pid]
					if r_entry.get("name") == sender:
						final_team = str(r_entry.get("team", ""))
						break
	_chat_messages.append({
		"t": t,
		"sender": sender,
		"text": text,
		"team": final_team
	})

## Остановить запись и сохранить демку на диск в фоне
func stop_and_save() -> void:
	if not _is_recording:
		return
	_is_recording = false

	var nm = _get_network_manager()
	if nm and nm.chat_message.is_connected(_on_network_chat_message):
		nm.chat_message.disconnect(_on_network_chat_message)

	# Сбрасываем последний чанк
	if _buf_offset > 0:
		var last_raw: PackedByteArray = _record_buffer.slice(0, _buf_offset)
		_buf_offset = 0
		var comp := last_raw.compress(FileAccess.COMPRESSION_ZSTD)
		_compressed_chunks.append({
			"raw_size": last_raw.size(),
			"bytes": comp
		})

	# Ожидаем завершения активных фоновых сжатий
	for tid in _active_threads:
		if not WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
	_active_threads.clear()

	if _total_ticks < 60: # Меньше секунды игры — не сохраняем мусор
		var gl_skip: Node = _get_game_log()
		if gl_skip:
			gl_skip.debug(&"SYS", "demo_record_skipped_short", {"ticks": _total_ticks})
		return

	_finalize_meta_and_save_async()

func _finalize_meta_and_save_async() -> void:
	var ss = _get_settings()
	var dest_dir: String = ss.get_resolved_demos_dir() if ss else "user://demos"
	var ts = _get_team_score()

	var b_score: int = ts.blue_score if ts else 0
	var o_score: int = ts.orange_score if ts else 0
	var winner: String = "draw"
	if b_score > o_score: winner = "blue"
	elif o_score > b_score: winner = "orange"

	var f_mgr_end: Node = _get_freeze_manager() if bool(_meta_header.get("is_freeze_tag", false)) else null
	if f_mgr_end != null:
		var fw = f_mgr_end.get("round_wins")
		if fw is Dictionary:
			b_score = int(fw.get("blue", b_score))
			o_score = int(fw.get("orange", o_score))
		var fht = f_mgr_end.get("hunter_total_time")
		var tb: float = float(fht.get("blue", 0.0)) if fht is Dictionary else 0.0
		var to: float = float(fht.get("orange", 0.0)) if fht is Dictionary else 0.0
		_meta_header["hunter_time_blue"] = tb
		_meta_header["hunter_time_orange"] = to
		_meta_header["max_rounds"] = int(f_mgr_end.get("max_rounds"))
		_meta_header["round_index"] = int(f_mgr_end.get("round_index"))
		_meta_header["hunter_team"] = str(f_mgr_end.get("hunter_team"))
		_meta_header["is_tiebreaker"] = bool(f_mgr_end.get("match_won_by_tiebreaker"))
		var mw: String = str(f_mgr_end.get("match_winner"))
		if mw == "blue" or mw == "orange" or mw == "draw":
			winner = mw
		elif b_score > o_score:
			winner = "blue"
		elif o_score > b_score:
			winner = "orange"
		else:
			winner = "draw"

	var dur: float = (Time.get_ticks_msec() / 1000.0) - _match_start_time
	_meta_header["duration_sec"] = dur
	_meta_header["blue_score"] = b_score
	_meta_header["orange_score"] = o_score
	_meta_header["winner"] = winner
	_meta_header["events"] = _events
	_meta_header["chat_messages"] = _chat_messages.duplicate(true)
	if ts:
		_meta_header["duel_zone_active"] = bool(ts.duel_zone_active)
		_meta_header["duel_zone_center"] = ts.duel_zone_center
		_meta_header["duel_zone_r0"] = float(ts.duel_zone_r0)
		_meta_header["duel_zone_r_min"] = float(ts.duel_zone_r_min)
		_meta_header["match_duration"] = float(ts.match_duration)
	var roster_list: Array = _build_roster()
	if f_mgr_end != null and f_mgr_end.has_method("get_player_data"):
		for r_item in roster_list:
			if r_item is Dictionary:
				var r_pid: int = int(r_item.get("pid", 0))
				var fpd: Dictionary = f_mgr_end.get_player_data(r_pid)
				if not fpd.is_empty():
					r_item["freezes"] = int(fpd.get("freezes", 0))
					r_item["unfreezes"] = int(fpd.get("unfreezes", 0))
					r_item["deaths"] = int(fpd.get("deaths", 0))
					r_item["final_score"] = int(fpd.get("freezes", 0)) * 100 + int(fpd.get("unfreezes", 0)) * 75
	if bool(_meta_header.get("is_duel", false)):
		var best_score: int = -1
		var win_name: String = ""
		for r_item in roster_list:
			if r_item is Dictionary:
				var r_team: String = str(r_item.get("team", "blue"))
				var p_sc: int = o_score if r_team == "orange" else b_score
				r_item["final_score"] = p_sc
				if p_sc > best_score:
					best_score = p_sc
					win_name = str(r_item.get("name", ""))
		if b_score != o_score and not win_name.is_empty():
			_meta_header["winner_name"] = win_name
	_meta_header["roster"] = roster_list

	# Если данные карты не успели собраться при старте — пробуем еще раз
	if _custom_data_to_save.is_empty() and bool(_meta_header.get("is_custom_map", false)):
		var mp_str: String = str(_meta_header.get("map_path", ""))
		if mp_str != "" and mp_str != GameRules.MAP_PATH and FileAccess.file_exists(mp_str):
			_custom_data_to_save = CustomMapIOScript.opt_read_compiled(mp_str)
			if _custom_data_to_save.is_empty():
				_custom_data_to_save = CustomMapIOScript.read_map(mp_str)

	var m_codes: Dictionary = CustomMapIOScript.resolve_map_codes(
		str(_meta_header.get("map_path", "")),
		str(_meta_header.get("map_name", "")),
		_custom_data_to_save
	)
	if not str(m_codes.get("map_code", "")).is_empty():
		_meta_header["map_code"] = str(m_codes["map_code"])
	if not str(m_codes.get("author_id", "")).is_empty():
		_meta_header["map_author_id"] = str(m_codes["author_id"])

	# Имя файла: YYYY-MM-DD_HH-MM-SS_MapName_Score.obidemo
	var dt_safe: String = _match_start_datetime.replace(" ", "_").replace(":", "-")
	var map_clean: String = str(_meta_header.get("map_name", "TestArena")).replace(" ", "_")
	var filename: String = "%s_%s_%d-%d.obidemo" % [dt_safe, map_clean, b_score, o_score]
	var full_path: String = dest_dir.path_join(filename)

	var meta_copy = _meta_header.duplicate(true)
	var chunks_copy = _compressed_chunks.duplicate()
	var ticks_copy = _total_ticks
	var custom_data_to_pack = _custom_data_to_save.duplicate(true)

	var gl_ref: Node = _get_game_log()
	if gl_ref:
		gl_ref.info(&"SYS", "demo_record_saving", {"path": full_path, "ticks": ticks_copy, "duration": snappedf(dur, 0.1)})
	WorkerThreadPool.add_task(func():
		if not custom_data_to_pack.is_empty():
			var raw_b: PackedByteArray = var_to_bytes(custom_data_to_pack)
			meta_copy["custom_map_raw_size"] = raw_b.size()
			meta_copy["custom_map_zstd"] = raw_b.compress(FileAccess.COMPRESSION_ZSTD)
			meta_copy["custom_map_data"] = {}
		var ok: bool = DemoFormatScript.write_demo_file(full_path, meta_copy, chunks_copy, ticks_copy)
		if gl_ref:
			if ok:
				gl_ref.info(&"SYS", "demo_record_saved", {"path": full_path})
			else:
				gl_ref.error(&"SYS", "demo_record_save_failed", {"path": full_path})
	)

func _build_initial_meta() -> void:
	var nm = _get_network_manager()
	var is_net: bool = nm != null and nm.is_network_active
	var map_name: String = "Standard Arena"
	var map_path: String = GameRules.MAP_PATH
	var is_custom: bool = false
	var custom_data: Dictionary = {}

	if _drone and _drone.is_inside_tree():
		var sc = _drone.get_tree().current_scene
		if sc:
			if sc.has_meta("custom_map_name"):
				map_name = str(sc.get_meta("custom_map_name"))
				is_custom = true
			if sc.has_meta("custom_map_path"):
				map_path = str(sc.get_meta("custom_map_path"))
			if sc.has_meta("custom_map_data"):
				custom_data = sc.get_meta("custom_map_data")
				is_custom = true
			if sc.get("custom_mode") == true:
				is_custom = true
			if "_data" in sc and sc._data is Dictionary and not (sc._data as Dictionary).is_empty():
				custom_data = sc._data
				is_custom = true
				if sc._data.has("name"):
					map_name = str(sc._data["name"])
			if "_path" in sc and str(sc._path) != "":
				map_path = str(sc._path)

		var parent_node = _drone.get_parent()
		if parent_node:
			if parent_node.has_meta("custom_map_name"):
				map_name = str(parent_node.get_meta("custom_map_name"))
				is_custom = true
			if parent_node.has_meta("custom_map_path"):
				map_path = str(parent_node.get_meta("custom_map_path"))
			if parent_node.has_meta("custom_map_data"):
				custom_data = parent_node.get_meta("custom_map_data")
				is_custom = true
			if parent_node.get("custom_mode") == true:
				is_custom = true
			var gp = parent_node.get_parent()
			if gp:
				if gp.has_meta("custom_map_name") and map_name == "Standard Arena":
					map_name = str(gp.get_meta("custom_map_name"))
					is_custom = true
				if gp.has_meta("custom_map_path") and map_path == GameRules.MAP_PATH:
					map_path = str(gp.get_meta("custom_map_path"))
				if gp.has_meta("custom_map_data") and custom_data.is_empty():
					custom_data = gp.get_meta("custom_map_data")
					is_custom = true

		if is_net and nm and nm.current_map_name != "":
			map_name = nm.current_map_name
			map_path = nm.current_map_path
			if nm.current_map_json != "":
				is_custom = true

		if custom_data.is_empty():
			var pend_p: String = CustomMapIOScript.pending_path
			if pend_p != "" and pend_p != CustomMapIOScript.BUILTIN:
				is_custom = true
				if map_path == GameRules.MAP_PATH:
					map_path = pend_p
				if FileAccess.file_exists(pend_p):
					custom_data = CustomMapIOScript.opt_read_compiled(pend_p)
					if custom_data.is_empty():
						custom_data = CustomMapIOScript.read_map(pend_p)
					if custom_data.has("name") and map_name == "Standard Arena":
						map_name = str(custom_data["name"])

		if custom_data.is_empty() and map_path.ends_with(".obimap") and FileAccess.file_exists(map_path):
			custom_data = CustomMapIOScript.opt_read_compiled(map_path)
			if custom_data.is_empty():
				custom_data = CustomMapIOScript.read_map(map_path)
			if not custom_data.is_empty():
				is_custom = true
				if custom_data.has("name") and map_name == "Standard Arena":
					map_name = str(custom_data["name"])

	_custom_data_to_save = custom_data

	var cam_tilt: float = _drone.camera_tilt_angle if "camera_tilt_angle" in _drone else 25.0
	var cam_fov: float = _drone.fov_angle if "fov_angle" in _drone else 90.0
	var ts = _get_team_score()
	var is_duel_match: bool = GameRules.is_duel()
	var is_freeze_match: bool = GameRules.is_freeze_tag()
	var m_codes: Dictionary = CustomMapIOScript.resolve_map_codes(map_path, map_name, _custom_data_to_save)
	var mode_str: String = "Freeze Tag" if is_freeze_match else ("1v1 Duel" if is_duel_match else str(GameRules.get_mode_cfg(GameRules.current_mode).get("name", "Match")))
	var meta_map_type: String = "freeze" if is_freeze_match else ("duel" if is_duel_match else str(_custom_data_to_save.get("map_type", "football")))
	var rec_ctx: Dictionary = _last_record_ctx if not _last_record_ctx.is_empty() else _resolve_record_context()
	var is_serious_match_flag: bool = is_net and nm != null and bool(nm.get("is_serious_match")) and GameRules.is_serious_allowed_for_mode()
	var net_mode_str: String = "solo" if not is_net else ("mp_serious" if is_serious_match_flag else "mp_casual")
	var record_ctx_str: String = str(rec_ctx.get("record_context", "match"))

	_meta_header = {
		"game_version": GameRules.GAME_VERSION,
		"tick_v2": true,
		"is_duel": is_duel_match,
		"is_freeze_tag": is_freeze_match,
		"play_mode": int(GameRules.play_mode),
		"map_type": meta_map_type,
		"datetime": _match_start_datetime,
		"timestamp": Time.get_unix_time_from_system(),
		"map_name": map_name,
		"map_path": map_path,
		"map_code": str(m_codes.get("map_code", "")),
		"map_author_id": str(m_codes.get("author_id", "")),
		"is_custom_map": is_custom,
		"custom_map_data": {},
		"mode_id": int(GameRules.current_mode),
		"mode_name": mode_str,
		"is_network": is_net,
		"is_serious": is_serious_match_flag,
		"net_mode": net_mode_str,
		"record_context": record_ctx_str,
		"camera_tilt": cam_tilt,
		"fov": cam_fov,
		"humans_count": 1,
		"bots_count": 0,
		"duel_zone_active": bool(ts.duel_zone_active) if ts else false,
		"duel_zone_center": ts.duel_zone_center if ts else Vector3.ZERO,
		"duel_zone_r0": float(ts.duel_zone_r0) if ts else 0.0,
		"duel_zone_r_min": float(ts.duel_zone_r_min) if ts else 0.0,
		"match_duration": float(ts.match_duration) if ts else 0.0
	}
	_build_roster()

func _resolve_player_author_id(pid_int: int, is_local: bool, is_bot: bool) -> String:
	if is_bot:
		return ""
	if is_local:
		return AuthorCryptoScript.get_my_author_id()
	var nm: Node = _get_network_manager()
	if nm != null:
		var card: Dictionary = {}
		if nm.has_method("get_player_card"):
			var c_res = nm.get_player_card(pid_int)
			if c_res is Dictionary:
				card = c_res
		elif "player_cards" in nm and nm.player_cards is Dictionary:
			var c_res2 = nm.player_cards.get(pid_int, {})
			if c_res2 is Dictionary:
				card = c_res2
		if not card.is_empty():
			var pl = card.get("payload", {})
			if pl is Dictionary and not str(pl.get("author_id", "")).is_empty():
				return str(pl.get("author_id", ""))
			if not str(card.get("author_id", "")).is_empty():
				return str(card.get("author_id", ""))
	if _known_roster.has(pid_int):
		var prev = _known_roster[pid_int]
		if prev is Dictionary and not str(prev.get("author_id", "")).is_empty():
			return str(prev.get("author_id", ""))
	return ""

func _build_roster() -> Array:
	# Локальный игрок гарантированно в ростере
	var my_pid: int = _drone.net_peer_id if "net_peer_id" in _drone else 1
	var ss = _get_settings()
	var my_name: String = ss.player_name if ss else "Pilot"
	_known_roster[my_pid] = {
		"pid": my_pid,
		"name": my_name,
		"team": str(_drone.get("current_team")),
		"class_id": "hybrid",
		"is_bot": false,
		"author_id": _resolve_player_author_id(my_pid, true, false)
	}

	# Дополняем текущими удалёнными
	var remote_map: Dictionary = _drone.remote_drones if ("remote_drones" in _drone) else {}
	for pid_val in remote_map:
		var pid_int: int = int(pid_val)
		var p = remote_map[pid_val]
		if is_instance_valid(p):
			var is_bot: bool = bool(p.get("is_bot")) if "is_bot" in p else false
			var p_name: String = str(p.get("player_name")) if "player_name" in p else ("Bot" if is_bot else "Player")
			var p_team: String = str(p.get("team")) if "team" in p else "orange"
			var p_cls: String = str(p.get("class_id")) if "class_id" in p else "hybrid"
			_known_roster[pid_int] = {
				"pid": pid_int,
				"name": p_name,
				"team": p_team,
				"class_id": p_cls,
				"is_bot": is_bot,
				"author_id": _resolve_player_author_id(pid_int, false, is_bot)
			}

	var roster: Array = []
	var humans: int = 0
	var bots: int = 0
	for pid_key in _known_roster:
		var item: Dictionary = _known_roster[pid_key]
		if bool(item.get("is_bot", false)):
			bots += 1
		else:
			humans += 1
		roster.append(item)

	_meta_header["recorder_pid"] = my_pid
	_meta_header["humans_count"] = humans
	_meta_header["bots_count"] = bots
	return roster

func _cache_doors() -> void:
	_door_nodes.clear()
	if _drone and _drone.is_inside_tree():
		var tree = _drone.get_tree()
		if tree:
			for dr in tree.get_nodes_in_group("airlock_doors"):
				if is_instance_valid(dr):
					_door_nodes.append(dr)
			for dr in tree.get_nodes_in_group("signal_gates"):
				if is_instance_valid(dr):
					_door_nodes.append(dr)
			for dr in tree.get_nodes_in_group("pattern_gates"):
				if is_instance_valid(dr):
					_door_nodes.append(dr)

func _ensure_ball_ref() -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	if _ball_ref == null or not is_instance_valid(_ball_ref):
		if now - _last_ball_search >= 0.5:
			_last_ball_search = now
			if _drone and _drone.is_inside_tree() and _drone.get_tree():
				_ball_ref = _drone.get_tree().root.find_child("FootballBall", true, false)

func _get_settings() -> Node:
	if _drone and _drone.is_inside_tree() and _drone.get_tree():
		return _drone.get_tree().root.get_node_or_null("SettingsService")
	return null

func _get_team_score() -> Node:
	if _drone and _drone.is_inside_tree() and _drone.get_tree():
		return _drone.get_tree().root.get_node_or_null("TeamScoreManager")
	return null

func _get_network_manager() -> Node:
	if _drone and _drone.is_inside_tree() and _drone.get_tree():
		return _drone.get_tree().root.get_node_or_null("NetworkManager")
	return null

func _get_game_log() -> Node:
	if _drone and _drone.is_inside_tree() and _drone.get_tree():
		return _drone.get_tree().root.get_node_or_null("GameLog")
	return null


func _get_freeze_manager() -> Node:
	if _drone != null and is_instance_valid(_drone):
		var dm = _drone.get("freeze_tag_manager")
		if dm != null and is_instance_valid(dm):
			return dm
	if _drone and _drone.is_inside_tree() and _drone.get_tree():
		var list := _drone.get_tree().get_nodes_in_group("freeze_tag_manager")
		if not list.is_empty() and is_instance_valid(list[0]):
			return list[0]
	return null
