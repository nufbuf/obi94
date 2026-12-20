extends Node
## Централизованная высокопроизводительная система логирования игры obi94.
## Все логи хранятся строго локально в user://logs/ и никуда не отправляются.

enum Level {
	DEBUG = 0,
	INFO = 1,
	WARN = 2,
	ERROR = 3,
}

const CAT_SYS: StringName = &"SYS"
const CAT_NET: StringName = &"NET"
const CAT_MATCH: StringName = &"MATCH"
const CAT_FLIGHT: StringName = &"FLIGHT"
const CAT_INPUT: StringName = &"INPUT"
const CAT_MAP: StringName = &"MAP"
const CAT_AUDIO_UI: StringName = &"AUDIO_UI"

const ALL_CATEGORIES: Array[StringName] = [
	CAT_SYS,
	CAT_NET,
	CAT_MATCH,
	CAT_FLIGHT,
	CAT_INPUT,
	CAT_MAP,
	CAT_AUDIO_UI,
]

const LOGS_ROOT_DIR: String = "user://logs"
const SESSIONS_DIR: String = "user://logs/sessions"
const AI_REPORTS_DIR: String = "user://logs/ai_reports"
const GODOT_LOGS_DIR: String = "user://logs/godot"
const MAX_SESSIONS: int = 12
const MAX_TOTAL_BYTES: int = 30 * 1024 * 1024
const MAX_SESSION_AGE_SEC: int = 7 * 24 * 3600
const MAX_FILE_BYTES: int = 8 * 1024 * 1024
const MAX_QUEUE_SIZE: int = 8192
const BLACKBOX_CAPACITY: int = 1200
const BLACKBOX_DUMP_COOLDOWN_MS: int = 5000
const FLUSH_INTERVAL_MS: int = 400

## Настройки активности (могут меняться из SettingsService).
var enabled: bool = true
var min_level: int = Level.INFO
var _enabled_categories: Dictionary = {}

## Очередь записи в фоновый поток.
var _queue_mutex: Mutex = Mutex.new()
var _pending_queue: Array[Dictionary] = []
var _dropped_debug_count: int = 0

## Кольцевой буфер «чёрного ящика» для высокочастотных данных (физика 120 Гц, сеть 30 Гц).
var _bb_mutex: Mutex = Mutex.new()
var _bb_ring: Array[Dictionary] = []
var _bb_head: int = 0
var _bb_count: int = 0
var _last_bb_dump_ms: int = -100000

## Поток записи и состояние файлов.
var _writer_thread: Thread = Thread.new()
var _wake_semaphore: Semaphore = Semaphore.new()
var _running: bool = false
var _flush_requested: bool = false
var _clear_requested: bool = false
var _flush_done_semaphore: Semaphore = Semaphore.new()
var _session_dir: String = ""
var _session_id: String = ""
var _start_ticks_ms: int = 0
var _file_handles: Dictionary = {}  # key -> FileAccess
var _file_sizes: Dictionary = {}    # key -> int
var _file_rotations: Dictionary = {} # key -> int

## Перехватчик сообщений движка Godot.
var _engine_logger: _GodotEngineLogger = null
var _in_engine_callback: bool = false


class _GodotEngineLogger extends Logger:
	var _owner: Node = null

	func _init(owner_node: Node) -> void:
		_owner = owner_node

	func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		script_backtraces: Array[ScriptBacktrace]
	) -> void:
		if _owner == null or not is_instance_valid(_owner):
			return
		_owner._on_engine_error(function, file, line, code, rationale, error_type, script_backtraces)

	func _log_message(message: String, error: bool) -> void:
		if _owner == null or not is_instance_valid(_owner):
			return
		_owner._on_engine_message(message, error)


func _init() -> void:
	_start_ticks_ms = Time.get_ticks_msec()
	for cat: StringName in ALL_CATEGORIES:
		_enabled_categories[cat] = true

	_bb_ring.resize(BLACKBOX_CAPACITY)

	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var pid: int = OS.get_process_id()
	_session_id = "%04d-%02d-%02d_%02d-%02d-%02d_p%d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
		pid,
	]
	_session_dir = "%s/session_%s" % [SESSIONS_DIR, _session_id]

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_session_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(AI_REPORTS_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GODOT_LOGS_DIR))

	_running = true
	_writer_thread.start(_writer_loop)

	_write_session_header()
	_register_engine_logger()


func _ready() -> void:
	# Периодический сигнал для пробуждения потока записи, если давно не было flush.
	var timer := Timer.new()
	timer.name = "LogFlushTimer"
	timer.wait_time = float(FLUSH_INTERVAL_MS) / 1000.0
	timer.autostart = true
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.timeout.connect(_on_flush_timer)
	add_child(timer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_CRASH:
		info(CAT_SYS, "app_closing", {"notification": what})
		shutdown()


func _exit_tree() -> void:
	shutdown()


## Безопасная остановка фонового потока и сброс всех буферов.
func shutdown() -> void:
	_unregister_engine_logger()
	if not _running:
		return
	_running = false
	_wake_semaphore.post()
	if _writer_thread.is_started():
		_writer_thread.wait_to_finish()


## Быстрая проверка до сборки словаря/строк на стороне вызывающего кода.
func is_active(category: StringName, level: int = Level.INFO) -> bool:
	if not enabled:
		return false
	if level < min_level:
		return false
	return bool(_enabled_categories.get(category, true))


func set_category_enabled(category: StringName, is_on: bool) -> void:
	_enabled_categories[category] = is_on


func is_category_enabled(category: StringName) -> bool:
	return bool(_enabled_categories.get(category, true))


func debug(category: StringName, event: String, data: Dictionary = {}) -> void:
	log_event(category, Level.DEBUG, event, data)


func info(category: StringName, event: String, data: Dictionary = {}) -> void:
	log_event(category, Level.INFO, event, data)


func warn(category: StringName, event: String, data: Dictionary = {}) -> void:
	log_event(category, Level.WARN, event, data)


func error(category: StringName, event: String, data: Dictionary = {}) -> void:
	log_event(category, Level.ERROR, event, data)


## Основной метод записи события (потокобезопасный, без I/O в вызывающем потоке).
func log_event(category: StringName, level: int, event: String, data: Dictionary = {}) -> void:
	if not is_active(category, level):
		return
	if not _running:
		return

	var now_ms: int = Time.get_ticks_msec()
	var time_str: String = Time.get_time_string_from_system()
	var entry: Dictionary = {
		"t": time_str,
		"ms": now_ms - _start_ticks_ms,
		"lvl": level,
		"cat": category,
		"evt": event,
		"data": data,
		"flush": level >= Level.WARN,
	}

	_queue_mutex.lock()
	if _pending_queue.size() >= MAX_QUEUE_SIZE:
		if level <= Level.DEBUG:
			_dropped_debug_count += 1
			_queue_mutex.unlock()
			return
		# Для важных сообщений вытесняем старую запись, если очередь переполнена.
		_pending_queue.pop_front()
	_pending_queue.append(entry)
	_queue_mutex.unlock()

	if level >= Level.ERROR:
		dump_blackbox("error:" + event)
		_wake_semaphore.post()
	elif level >= Level.WARN:
		_wake_semaphore.post()


## Сверхбыстрая запись в кольцевой буфер «чёрного ящика» в памяти (для 120 Гц физики / 30 Гц сети).
func blackbox(category: StringName, tag: String, msg: String) -> void:
	if not enabled:
		return
	var now_ms: int = Time.get_ticks_msec()
	var rec: Dictionary = {
		"ms": now_ms - _start_ticks_ms,
		"cat": category,
		"tag": tag,
		"msg": msg,
	}
	_bb_mutex.lock()
	_bb_ring[_bb_head] = rec
	_bb_head = (_bb_head + 1) % BLACKBOX_CAPACITY
	if _bb_count < BLACKBOX_CAPACITY:
		_bb_count += 1
	_bb_mutex.unlock()


## Возвращает снимок записей «чёрного ящика» в хронологическом порядке.
func get_blackbox_snapshot(max_items: int = BLACKBOX_CAPACITY) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	_bb_mutex.lock()
	var count: int = mini(_bb_count, max_items)
	if count > 0:
		var start_idx: int = (_bb_head - count + BLACKBOX_CAPACITY) % BLACKBOX_CAPACITY
		for i: int in range(count):
			var idx: int = (start_idx + i) % BLACKBOX_CAPACITY
			var item: Variant = _bb_ring[idx]
			if item is Dictionary:
				result.append(item)
	_bb_mutex.unlock()
	return result


## Сбрасывает содержимое «чёрного ящика» в blackbox.log (с защитой от слишком частого дампа).
func dump_blackbox(reason: String = "manual", force: bool = false) -> void:
	if not _running:
		return
	var now_ms: int = Time.get_ticks_msec()
	if not force and (now_ms - _last_bb_dump_ms) < BLACKBOX_DUMP_COOLDOWN_MS:
		return
	_last_bb_dump_ms = now_ms

	var snap: Array[Dictionary] = get_blackbox_snapshot()
	if snap.is_empty():
		return

	var entry: Dictionary = {
		"t": Time.get_time_string_from_system(),
		"ms": now_ms - _start_ticks_ms,
		"lvl": Level.INFO,
		"cat": &"BLACKBOX",
		"evt": "blackbox_dump",
		"data": {"reason": reason, "count": snap.size()},
		"bb_snap": snap,
		"flush": true,
	}
	_queue_mutex.lock()
	_pending_queue.append(entry)
	_queue_mutex.unlock()
	_wake_semaphore.post()


## Принудительно сбрасывает очередь на диск и дожидается завершения записи.
func flush() -> void:
	if not _running:
		return
	_queue_mutex.lock()
	_flush_requested = true
	_queue_mutex.unlock()
	_wake_semaphore.post()
	_flush_done_semaphore.wait()


func get_logs_root_global_path() -> String:
	return ProjectSettings.globalize_path(LOGS_ROOT_DIR)


func get_session_dir_path() -> String:
	return _session_dir


func get_session_global_dir_path() -> String:
	return ProjectSettings.globalize_path(_session_dir)


func _on_flush_timer() -> void:
	if not _running:
		return
	_queue_mutex.lock()
	var has_items: bool = not _pending_queue.is_empty()
	_queue_mutex.unlock()
	if has_items:
		_wake_semaphore.post()


func _register_engine_logger() -> void:
	if _engine_logger == null:
		_engine_logger = _GodotEngineLogger.new(self)
		OS.add_logger(_engine_logger)


func _unregister_engine_logger() -> void:
	if _engine_logger != null:
		OS.remove_logger(_engine_logger)
		_engine_logger = null


func _on_engine_error(
	function: String,
	file: String,
	line: int,
	code: String,
	rationale: String,
	error_type: int,
	script_backtraces: Array[ScriptBacktrace]
) -> void:
	if _in_engine_callback or not _running:
		return
	_in_engine_callback = true

	var cat: StringName = _guess_category_from_path(file)
	var is_warn: bool = (error_type == Logger.ERROR_TYPE_WARNING)
	var lvl: int = Level.WARN if is_warn else Level.ERROR

	var bt_text: String = ""
	if not script_backtraces.is_empty():
		var parts: PackedStringArray = []
		for bt: ScriptBacktrace in script_backtraces:
			if bt != null:
				var fcount: int = bt.get_frame_count()
				for i: int in range(mini(fcount, 5)):
					parts.append("%s:%d(%s)" % [bt.get_frame_file(i), bt.get_frame_line(i), bt.get_frame_function(i)])
		bt_text = " -> ".join(parts)

	var payload: Dictionary = {
		"src": "%s:%d" % [file.get_file(), line],
		"fn": function,
		"code": code,
	}
	if not rationale.is_empty():
		payload["msg"] = rationale
	if not bt_text.is_empty():
		payload["bt"] = bt_text

	log_event(cat, lvl, "engine_warning" if is_warn else "engine_error", payload)
	_in_engine_callback = false


func _on_engine_message(message: String, is_err: bool) -> void:
	if _in_engine_callback or not _running:
		return
	var trimmed: String = message.strip_edges()
	if trimmed.is_empty():
		return
	_in_engine_callback = true
	var cat: StringName = _guess_category_from_message(trimmed)
	var lvl: int = Level.ERROR if is_err else Level.DEBUG
	# Стандартные print-сообщения пишем только если активен DEBUG или это ошибка.
	if is_active(cat, lvl):
		log_event(cat, lvl, "stdout", {"msg": trimmed})
	_in_engine_callback = false


func _guess_category_from_path(path: String) -> StringName:
	var lower: String = path.to_lower()
	if "network" in lower or "drone_state_sync" in lower or "remote_drone" in lower or "dispatcher" in lower or "net_connect" in lower:
		return CAT_NET
	if "match" in lower or "ball" in lower or "score" in lower or "player_state" in lower or "bot_" in lower:
		return CAT_MATCH
	if "drone" in lower or "flight" in lower or "damage" in lower:
		return CAT_FLIGHT
	if "input" in lower or "calibration" in lower:
		return CAT_INPUT
	if "map" in lower or "editor" in lower or "pixel_painter" in lower:
		return CAT_MAP
	if "sfx" in lower or "ui/" in lower or "menu" in lower or "hud" in lower:
		return CAT_AUDIO_UI
	return CAT_SYS


func _guess_category_from_message(msg: String) -> StringName:
	var lower: String = msg.to_lower()
	if "[network" in lower or "[dronestatesync" in lower or "enet" in lower or "rpc" in lower:
		return CAT_NET
	if "[match" in lower or "[ball" in lower or "[bot" in lower:
		return CAT_MATCH
	if "[drone" in lower or "[flight" in lower:
		return CAT_FLIGHT
	if "[input" in lower or "[settings" in lower:
		return CAT_INPUT
	if "[map" in lower or "[custommap" in lower:
		return CAT_MAP
	if "[sfx" in lower or "[ui" in lower:
		return CAT_AUDIO_UI
	return CAT_SYS


func _write_session_header() -> void:
	var app_name: String = str(ProjectSettings.get_setting("application/config/name", "obi94"))
	var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "dev"))
	var godot_ver: Dictionary = Engine.get_version_info()
	var gpu_name: String = ""
	if DisplayServer.get_name() != "headless":
		gpu_name = RenderingServer.get_video_adapter_name()
	else:
		gpu_name = "headless"

	info(CAT_SYS, "session_start", {
		"app": app_name,
		"ver": app_ver,
		"godot": str(godot_ver.get("string", "?")),
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"cpu": OS.get_processor_name(),
		"cores": OS.get_processor_count(),
		"gpu": gpu_name,
		"cmdline": " ".join(OS.get_cmdline_user_args()),
		"session": _session_id,
	})


## Поток записи: просыпается по семафору, дренирует очередь и пишет файлы.
func _writer_loop() -> void:
	_rotate_old_sessions()

	while true:
		_wake_semaphore.wait()

		var batch: Array[Dictionary] = []
		var do_flush_signal: bool = false
		var do_clear: bool = false
		var dropped: int = 0

		_queue_mutex.lock()
		if _clear_requested:
			_clear_requested = false
			do_clear = true
			_pending_queue.clear()
			_dropped_debug_count = 0
		if not do_clear and not _pending_queue.is_empty():
			batch = _pending_queue.duplicate()
			_pending_queue.clear()
		if not do_clear and _dropped_debug_count > 0:
			dropped = _dropped_debug_count
			_dropped_debug_count = 0
		if _flush_requested:
			_flush_requested = false
			do_flush_signal = true
		_queue_mutex.unlock()

		if do_clear:
			_perform_clear_all_logs()
			_flush_done_semaphore.post()
			if not _running:
				break
			continue

		if dropped > 0:
			_write_line("all", "[WARN] [SYS] queue_overflow_dropped_debug=%d\n" % dropped, true)

		var need_flush_all: bool = do_flush_signal
		for entry: Dictionary in batch:
			if entry.has("bb_snap"):
				_write_blackbox_dump(entry)
				need_flush_all = true
				continue

			var line: String = _format_entry(entry)
			var cat: StringName = entry.get("cat", CAT_SYS)
			var is_err_or_warn: bool = bool(entry.get("flush", false))
			if is_err_or_warn:
				need_flush_all = true

			_write_line("all", line, is_err_or_warn)
			_write_line(String(cat).to_lower(), line, is_err_or_warn)

		if need_flush_all or not _running:
			_flush_all_handles()

		if do_flush_signal:
			_flush_done_semaphore.post()

		if not _running:
			# Финальный дренаж, если что-то успело прийти перед самой остановкой.
			_queue_mutex.lock()
			var tail: Array[Dictionary] = _pending_queue.duplicate()
			_pending_queue.clear()
			_queue_mutex.unlock()
			for entry: Dictionary in tail:
				if entry.has("bb_snap"):
					_write_blackbox_dump(entry)
				else:
					var line: String = _format_entry(entry)
					var cat: StringName = entry.get("cat", CAT_SYS)
					_write_line("all", line, false)
					_write_line(String(cat).to_lower(), line, false)
			_close_all_handles()
			break


func _format_entry(entry: Dictionary) -> String:
	var t: String = str(entry.get("t", "00:00:00"))
	var ms: int = int(entry.get("ms", 0))
	var lvl: int = int(entry.get("lvl", Level.INFO))
	var lvl_str: String = _level_to_str(lvl)
	var cat_str: String = str(entry.get("cat", CAT_SYS))
	var evt: String = str(entry.get("evt", ""))
	var data: Dictionary = entry.get("data", {})

	if data.is_empty():
		return "[%s +%dms] [%s] [%s] %s\n" % [t, ms, lvl_str, cat_str, evt]

	var kv_parts: PackedStringArray = []
	for k: Variant in data.keys():
		var v_str: String = str(data[k]).replace("\n", "\\n").replace("\r", "")
		kv_parts.append("%s=%s" % [str(k), v_str])
	return "[%s +%dms] [%s] [%s] %s | %s\n" % [t, ms, lvl_str, cat_str, evt, " ".join(kv_parts)]


func _level_to_str(lvl: int) -> String:
	match lvl:
		Level.DEBUG:
			return "DBG"
		Level.INFO:
			return "INF"
		Level.WARN:
			return "WRN"
		Level.ERROR:
			return "ERR"
	return "INF"


func _write_blackbox_dump(entry: Dictionary) -> void:
	var snap: Array = entry.get("bb_snap", [])
	var data: Dictionary = entry.get("data", {})
	var reason: String = str(data.get("reason", "unknown"))
	var header: String = "=== BLACKBOX DUMP (%s, items=%d, at +%dms) ===\n" % [reason, snap.size(), int(entry.get("ms", 0))]
	_write_line("blackbox", header, false)
	for item: Variant in snap:
		if item is Dictionary:
			var rec: Dictionary = item
			var l: String = "[+%dms] [%s] %s: %s\n" % [
				int(rec.get("ms", 0)),
				str(rec.get("cat", CAT_SYS)),
				str(rec.get("tag", "")),
				str(rec.get("msg", "")).replace("\n", "\\n"),
			]
			_write_line("blackbox", l, false)
	_write_line("blackbox", "=== END BLACKBOX ===\n", true)


func _write_line(stream_key: String, text: String, do_flush: bool) -> void:
	var f: FileAccess = _get_or_open_handle(stream_key)
	if f == null:
		return
	var bytes: PackedByteArray = text.to_utf8_buffer()
	f.store_buffer(bytes)
	var new_size: int = int(_file_sizes.get(stream_key, 0)) + bytes.size()
	_file_sizes[stream_key] = new_size

	if new_size >= MAX_FILE_BYTES:
		_rotate_active_file(stream_key)
	elif do_flush:
		f.flush()


func _get_or_open_handle(stream_key: String) -> FileAccess:
	if _file_handles.has(stream_key):
		return _file_handles[stream_key] as FileAccess

	var path: String = "%s/%s.log" % [_session_dir, stream_key]
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return null
	_file_handles[stream_key] = f
	_file_sizes[stream_key] = 0
	return f


func _rotate_active_file(stream_key: String) -> void:
	if _file_handles.has(stream_key):
		var old_f: FileAccess = _file_handles[stream_key] as FileAccess
		if old_f != null:
			old_f.flush()
			old_f.close()
		_file_handles.erase(stream_key)

	var rot: int = int(_file_rotations.get(stream_key, 0)) + 1
	_file_rotations[stream_key] = rot
	var base_global: String = ProjectSettings.globalize_path("%s/%s.log" % [_session_dir, stream_key])
	var rot_global: String = ProjectSettings.globalize_path("%s/%s.%d.log" % [_session_dir, stream_key, rot])
	DirAccess.rename_absolute(base_global, rot_global)
	_file_sizes[stream_key] = 0


func _flush_all_handles() -> void:
	for k: Variant in _file_handles.keys():
		var f: FileAccess = _file_handles[k] as FileAccess
		if f != null:
			f.flush()


func _close_all_handles() -> void:
	for k: Variant in _file_handles.keys():
		var f: FileAccess = _file_handles[k] as FileAccess
		if f != null:
			f.flush()
			f.close()
	_file_handles.clear()


## Удаляет старые сессии при превышении лимитов по количеству, возрасту или суммарному размеру.
func _rotate_old_sessions() -> void:
	var sessions_global: String = ProjectSettings.globalize_path(SESSIONS_DIR)
	var dir: DirAccess = DirAccess.open(sessions_global)
	if dir == null:
		return

	var sessions: Array[Dictionary] = []
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if dir.current_is_dir() and name.begins_with("session_"):
			var full_path: String = sessions_global.path_join(name)
			if full_path != ProjectSettings.globalize_path(_session_dir):
				var mtime: int = FileAccess.get_modified_time(full_path)
				var sz: int = _calc_dir_size(full_path)
				sessions.append({"name": name, "path": full_path, "mtime": mtime, "size": sz})
		name = dir.get_next()
	dir.list_dir_end()

	# Сортируем от старых к новым.
	sessions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["mtime"]) < int(b["mtime"]))

	var now_unix: int = int(Time.get_unix_time_from_system())
	var total_bytes: int = 0
	for s: Dictionary in sessions:
		total_bytes += int(s["size"])

	var remaining: Array[Dictionary] = []
	for i: int in range(sessions.size()):
		var s: Dictionary = sessions[i]
		var age: int = now_unix - int(s["mtime"])
		var too_old: bool = int(s["mtime"]) > 0 and age > MAX_SESSION_AGE_SEC
		var too_many: bool = (sessions.size() - i) >= MAX_SESSIONS
		var too_big: bool = total_bytes > MAX_TOTAL_BYTES

		if too_old or too_many or too_big:
			_remove_dir_recursive(str(s["path"]))
			total_bytes -= int(s["size"])
		else:
			remaining.append(s)


func _calc_dir_size(dir_path: String) -> int:
	var total: int = 0
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return 0
	d.list_dir_begin()
	var f_name: String = d.get_next()
	while not f_name.is_empty():
		var full: String = dir_path.path_join(f_name)
		if d.current_is_dir():
			total += _calc_dir_size(full)
		else:
			var f: FileAccess = FileAccess.open(full, FileAccess.READ)
			if f != null:
				total += f.get_length()
				f.close()
		f_name = d.get_next()
	d.list_dir_end()
	return total


func _remove_dir_recursive(dir_path: String) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var f_name: String = d.get_next()
	while not f_name.is_empty():
		var full: String = dir_path.path_join(f_name)
		if d.current_is_dir():
			_remove_dir_recursive(full)
		else:
			DirAccess.remove_absolute(full)
		f_name = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(dir_path)


## Очищает все логи (старые сессии и отчёты) и переоткрывает текущую сессию.
func clear_all_logs() -> void:
	_bb_mutex.lock()
	_bb_head = 0
	_bb_count = 0
	for i: int in range(_bb_ring.size()):
		_bb_ring[i] = {}
	_bb_mutex.unlock()

	if not _running:
		return
	_queue_mutex.lock()
	_clear_requested = true
	_queue_mutex.unlock()
	_wake_semaphore.post()
	_flush_done_semaphore.wait()


func _perform_clear_all_logs() -> void:
	_close_all_handles()
	_file_sizes.clear()
	_file_rotations.clear()

	# Очищаем сессии, отчёты ИИ, старые логи Godot и возможные старые файлы в корне.
	for target_dir: String in [SESSIONS_DIR, AI_REPORTS_DIR, GODOT_LOGS_DIR, LOGS_ROOT_DIR]:
		var dir_global: String = ProjectSettings.globalize_path(target_dir)
		var dir: DirAccess = DirAccess.open(dir_global)
		if dir == null:
			continue
		dir.list_dir_begin()
		var item_name: String = dir.get_next()
		while not item_name.is_empty():
			var full: String = dir_global.path_join(item_name)
			if dir.current_is_dir():
				if item_name.begins_with("session_"):
					_remove_dir_recursive(full)
			elif item_name.begins_with("ai_report_") and item_name.ends_with(".txt"):
				DirAccess.remove_absolute(full)
			elif item_name.begins_with("godot") and item_name.ends_with(".log") and item_name != "godot.log":
				DirAccess.remove_absolute(full)
			item_name = dir.get_next()
		dir.list_dir_end()

	if not _session_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_session_dir))
		var reset_line: String = "[%s +%dms] [INF] [SYS] logs_cleared\n" % [
			Time.get_time_string_from_system(),
			Time.get_ticks_msec() - _start_ticks_ms,
		]
		_write_line("all", reset_line, true)


## Формирует компактный .txt отчёт для ИИ: шапка контекста, приоритет ERR/WRN,
## дедупликация повторов (×N), фильтрация по темам и окно blackbox перед проблемой.
func export_for_ai(filter_categories: Array[StringName] = [], max_lines: int = 350) -> String:
	flush()

	var all_lines: PackedStringArray = _read_session_all_lines()
	var cat_filter: Dictionary = {}
	for c: StringName in filter_categories:
		cat_filter[String(c)] = true

	var filtered: Array[Dictionary] = []
	for raw_line: String in all_lines:
		if raw_line.is_empty() or raw_line.begins_with("#"):
			continue
		var parsed: Dictionary = _parse_log_line(raw_line)
		var cat_str: String = str(parsed.get("cat", "SYS"))
		var lvl_str: String = str(parsed.get("lvl", "INF"))
		if not cat_filter.is_empty():
			# Критические ошибки сохраняем всегда, остальные фильтруем по выбранным темам.
			if not cat_filter.has(cat_str) and lvl_str != "ERR":
				continue
		filtered.append(parsed)

	var deduped: Array[Dictionary] = _deduplicate_log_entries(filtered)

	var err_warn_lines: PackedStringArray = []
	for item: Dictionary in deduped:
		var lvl_str: String = str(item.get("lvl", "INF"))
		if lvl_str == "ERR" or lvl_str == "WRN":
			err_warn_lines.append(str(item["display"]))

	var timeline_lines: PackedStringArray = _select_timeline_window(deduped, max_lines)

	var bb_snap: Array[Dictionary] = get_blackbox_snapshot(120)
	var bb_lines: PackedStringArray = _format_deduped_blackbox(bb_snap, cat_filter)

	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d-%02d-%02d_%02d-%02d-%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
	]
	var out_path: String = "%s/ai_report_%s.txt" % [AI_REPORTS_DIR, stamp]
	var out_global: String = ProjectSettings.globalize_path(out_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(AI_REPORTS_DIR))

	var f: FileAccess = FileAccess.open(out_global, FileAccess.WRITE)
	if f == null:
		return ""

	f.store_string(_build_ai_report_header(filter_categories, all_lines.size(), deduped.size()))
	f.store_string("\n## ERRORS AND WARNINGS (%d)\n" % err_warn_lines.size())
	if err_warn_lines.is_empty():
		f.store_string("(none)\n")
	else:
		var cap_ew: int = mini(err_warn_lines.size(), 80)
		var start_ew: int = err_warn_lines.size() - cap_ew
		for i: int in range(start_ew, err_warn_lines.size()):
			f.store_string(err_warn_lines[i] + "\n")

	f.store_string("\n## EVENT TIMELINE (%d of %d after deduplication)\n" % [timeline_lines.size(), deduped.size()])
	if timeline_lines.is_empty():
		f.store_string("(no entries)\n")
	else:
		for l: String in timeline_lines:
			f.store_string(l + "\n")

	f.store_string("\n## BLACKBOX (recent high-frequency events, %d)\n" % bb_lines.size())
	if bb_lines.is_empty():
		f.store_string("(empty)\n")
	else:
		for l: String in bb_lines:
			f.store_string(l + "\n")

	f.flush()
	f.close()
	return out_path


func _build_ai_report_header(filter_categories: Array[StringName], raw_count: int, dedup_count: int) -> String:
	var mode_str: String = "OFF"
	if enabled:
		mode_str = "VERBOSE(DEBUG)" if min_level <= Level.DEBUG else "NORMAL(INFO)"

	var filter_str: String = "ALL"
	if not filter_categories.is_empty():
		var parts: PackedStringArray = []
		for c: StringName in filter_categories:
			parts.append(String(c))
		filter_str = ", ".join(parts)

	var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "dev"))
	var godot_ver: String = Engine.get_version_info().get("string", "unknown")
	var gpu_name: String = RenderingServer.get_video_adapter_name()

	var context_lines: PackedStringArray = [
		"# OBI94 AI LOG REPORT",
		"version=%s | godot=%s | os=%s | gpu=%s" % [app_ver, godot_ver, OS.get_name(), gpu_name],
		"session=%s | uptime_ms=%d | log_mode=%s | filter=%s" % [_session_id, Time.get_ticks_msec() - _start_ticks_ms, mode_str, filter_str],
		"lines_raw=%d | lines_dedup=%d" % [raw_count, dedup_count],
	]

	var ss: Node = get_node_or_null("/root/SettingsService")
	if ss != null:
		var player_n: String = str(ss.get("player_name"))
		var mode_n: String = str(ss.get("selected_mode"))
		context_lines.append("player=%s | solo_mode=%s" % [player_n, mode_n])

	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		var is_net: bool = false
		if nm.has_method("is_network_active"):
			is_net = bool(nm.call("is_network_active"))
		var is_srv: bool = false
		if nm.has_method("is_server"):
			is_srv = bool(nm.call("is_server"))
		context_lines.append("network_active=%s | is_server=%s" % [str(is_net), str(is_srv)])

	var tree: SceneTree = get_tree()
	if tree != null and tree.current_scene != null:
		context_lines.append("scene=%s" % tree.current_scene.scene_file_path)

	return "\n".join(context_lines) + "\n"


func _read_session_all_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	if _session_dir.is_empty():
		return lines
	var all_path: String = ProjectSettings.globalize_path("%s/all.log" % _session_dir)
	if not FileAccess.file_exists(all_path):
		return lines
	var f: FileAccess = FileAccess.open(all_path, FileAccess.READ)
	if f == null:
		return lines
	var content: String = f.get_as_text()
	f.close()
	for line: String in content.split("\n", false):
		lines.append(line.strip_edges(false, true))
	return lines


func _parse_log_line(raw_line: String) -> Dictionary:
	# Формат: [HH:MM:SS +123ms] [LVL] [CAT] event | ...
	var close_ts: int = raw_line.find("] ")
	var ts_part: String = ""
	var rest: String = raw_line
	if raw_line.begins_with("[") and close_ts > 0:
		ts_part = raw_line.substr(0, close_ts + 1)
		rest = raw_line.substr(close_ts + 2)

	var lvl: String = "INF"
	var cat: String = "SYS"
	if rest.begins_with("[") and rest.length() >= 5:
		var close_lvl: int = rest.find("] ")
		if close_lvl > 0:
			lvl = rest.substr(1, close_lvl - 1)
			var after_lvl: String = rest.substr(close_lvl + 2)
			if after_lvl.begins_with("["):
				var close_cat: int = after_lvl.find("] ")
				if close_cat > 0:
					cat = after_lvl.substr(1, close_cat - 1)

	return {
		"raw": raw_line,
		"ts": ts_part,
		"norm": rest,
		"lvl": lvl,
		"cat": cat,
	}


func _deduplicate_log_entries(entries: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in entries:
		var norm: String = str(entry["norm"])
		if not result.is_empty() and str(result[-1]["norm"]) == norm:
			var prev: Dictionary = result[-1]
			var cnt: int = int(prev["count"]) + 1
			prev["count"] = cnt
			prev["display"] = "%s (×%d)" % [str(prev["raw"]), cnt]
		else:
			result.append({
				"raw": str(entry["raw"]),
				"norm": norm,
				"lvl": str(entry["lvl"]),
				"cat": str(entry["cat"]),
				"count": 1,
				"display": str(entry["raw"]),
			})
	return result


func _select_timeline_window(deduped: Array[Dictionary], max_lines: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var n: int = deduped.size()
	if n == 0:
		return out
	if n <= max_lines:
		for item: Dictionary in deduped:
			out.append(str(item["display"]))
		return out

	var keep: PackedByteArray = PackedByteArray()
	keep.resize(n)
	keep.fill(0)

	# 1. Начало сессии (первые 25 строк).
	var head_end: int = mini(25, n)
	for i: int in range(head_end):
		keep[i] = 1

	# 2. Окна по 20 строк перед каждой ошибкой.
	for i: int in range(n):
		if str(deduped[i]["lvl"]) == "ERR":
			var w_start: int = maxi(0, i - 20)
			for j: int in range(w_start, i + 1):
				keep[j] = 1

	# 3. Хвост последних событий до заполнения max_lines.
	var kept_count: int = 0
	for i: int in range(n):
		if keep[i] == 1:
			kept_count += 1
	var tail_budget: int = maxi(40, max_lines - kept_count)
	var tail_start: int = maxi(0, n - tail_budget)
	for i: int in range(tail_start, n):
		keep[i] = 1

	var prev_kept: bool = true
	for i: int in range(n):
		if keep[i] == 1:
			if not prev_kept:
				out.append("... [omitted for brevity] ...")
			out.append(str(deduped[i]["display"]))
			prev_kept = true
		else:
			prev_kept = false
	return out


func _format_deduped_blackbox(snap: Array[Dictionary], cat_filter: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var prev_key: String = ""
	var prev_base: String = ""
	var prev_cnt: int = 0

	for item: Dictionary in snap:
		var cat_str: String = str(item.get("cat", CAT_SYS))
		if not cat_filter.is_empty() and not cat_filter.has(cat_str):
			continue
		var tag: String = str(item.get("tag", ""))
		var msg: String = str(item.get("msg", "")).replace("\n", "\\n")
		var key: String = "%s|%s|%s" % [cat_str, tag, msg]
		var base_line: String = "[+%dms] [%s] %s: %s" % [int(item.get("ms", 0)), cat_str, tag, msg]
		if key == prev_key:
			prev_cnt += 1
		else:
			if prev_cnt > 0:
				out.append("%s (×%d)" % [prev_base, prev_cnt] if prev_cnt > 1 else prev_base)
			prev_key = key
			prev_base = base_line
			prev_cnt = 1

	if prev_cnt > 0:
		out.append("%s (×%d)" % [prev_base, prev_cnt] if prev_cnt > 1 else prev_base)
	return out
