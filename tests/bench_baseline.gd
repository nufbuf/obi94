extends SceneTree

## Эталонный бенчмарк П0/П9: замер 5 повторяемых сценариев (S1–S5).
## Запуск без окна (CPU / загрузка / память):
##   godot --headless --path . -s res://tests/bench_baseline.gd
## Запуск в видимом окне (реальный GPU FPS):
##   godot --path . -s res://tests/bench_baseline.gd
## Необязательные параметры после `--`: --sec=3.0 --warmup=0.5 --only=1 --preset=esports

const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const BotFactory = preload("res://scripts/bots/bot_factory.gd")

const ARENA_SCENE_PATH: String = "res://maps/test_arena/map.tscn"
const CUSTOM_PLAY_SCENE_PATH: String = "res://scenes/custom_map_play.tscn"
const EDITOR_SCENE_PATH: String = "res://scenes/map_editor.tscn"
const DENSE_MAP_RES_PATH: String = "res://custom_maps/Основная карта.obimap"
const LOG_PATH: String = "user://bench_baseline_last.log"
const LOAD_TIMEOUT_SEC: float = 60.0

var _sample_sec: float = 3.0
var _warmup_sec: float = 0.5
var _only_idx: int = 0
var _preset_arg: String = ""
var _preset_applied: bool = false
var _preset_label: String = ""
var _is_headless: bool = true
var _dense_map_path: String = ""
var _saved_ss: Dictionary = {}

func _init() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_sample_sec = 3.0 if _is_headless else 10.0
	_warmup_sec = 1.3 if _is_headless else 1.5
	_parse_args()

	await process_frame
	await process_frame

	_dense_map_path = ProjectSettings.globalize_path(DENSE_MAP_RES_PATH)
	if not FileAccess.file_exists(_dense_map_path):
		_dense_map_path = DENSE_MAP_RES_PATH

	_snapshot_settings()
	_apply_preset_arg()

	var report_lines: Array[String] = []
	var godot_ver: Dictionary = Engine.get_version_info()
	var gpu_name: String = "headless (без GPU)" if _is_headless else RenderingServer.get_video_adapter_name()
	var mode_str: String = "headless (CPU/RAM/загрузка)" if _is_headless else "GPU (видимое окно)"

	report_lines.append("=================================================================")
	report_lines.append("  OBI94 ЭТАЛОННЫЙ ЗАМЕР (%s)" % mode_str)
	report_lines.append("=================================================================")
	report_lines.append("Дата: %s | Godot: %s" % [Time.get_datetime_string_from_system(), str(godot_ver.get("string", "?"))])
	report_lines.append("ОС: %s | CPU: %s (%d потоков)" % [OS.get_name(), OS.get_processor_name(), OS.get_processor_count()])
	report_lines.append("GPU: %s | Замер: %.1f с/сценарий (разогрев %.1f с) | Пресет: %s" % [gpu_name, _sample_sec, _warmup_sec, _preset_label])
	report_lines.append("")

	var results: Array[Dictionary] = []
	var ids_to_run: Array[int] = [1, 2, 3, 4, 5]
	if _only_idx >= 1 and _only_idx <= 5:
		ids_to_run = [_only_idx]

	for sid in ids_to_run:
		var res: Dictionary = await _run_scenario(sid)
		results.append(res)
		report_lines.append(_format_scenario_block(res))

	report_lines.append("### Сводная таблица (Markdown)")
	if _is_headless:
		report_lines.append("| Сценарий | Загрузка, мс | Кадр средн./p95/макс, мс | 0.1% low, мс | Proc / Phys, мс | Узлы | Render Obj | Актив. физ. | RAM, МБ | Примечание |")
		report_lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---|")
		for r in results:
			if not bool(r.get("ok", false)):
				report_lines.append("| %s | ОШИБКА | — | — | — | — | — | — | — | %s |" % [r["title"], str(r.get("error", ""))])
			else:
				report_lines.append("| %s | %.1f | %.2f / %.2f / %.2f | %.2f | %.2f / %.2f | %d | %d | %d | %.1f | %s |" % [
					r["title"], r["load_ms"], r["frame_ms_avg"], r["frame_ms_p95"], r["frame_ms_max"], r["frame_ms_p999"],
					r["proc_ms_avg"], r["phys_ms_avg"], r["nodes"], r["objs_avg"], r["phys_active"], r["ram_mb"], r["note"]
				])
	else:
		report_lines.append("| Сценарий | Загрузка, мс | Avg FPS | 1% low | 0.1% low | Кадр средн./макс, мс | Draw calls | Render Obj | Poly | VRAM (Tex/Buf), МБ | RAM, МБ | Примечание |")
		report_lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|")
		for r in results:
			if not bool(r.get("ok", false)):
				report_lines.append("| %s | ОШИБКА | — | — | — | — | — | — | — | — | — | %s |" % [r["title"], str(r.get("error", ""))])
			else:
				report_lines.append("| %s | %.1f | %.1f | %.1f | %.1f | %.2f / %.2f | %d | %d | %d | %.1f (%.1f/%.1f) | %.1f | %s |" % [
					r["title"], r["load_ms"], r["avg_fps"], r["p1_low_fps"], r["p01_low_fps"], r["frame_ms_avg"], r["frame_ms_max"],
					r["draws_avg"], r["objs_avg"], r["prims_avg"], r["vram_mb"], r["vram_tex_mb"], r["vram_buf_mb"], r["ram_mb"], r["note"]
				])

	var full_text: String = "\n".join(report_lines)
	print("\n" + full_text)

	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f:
		f.store_string(full_text + "\n")
		f.close()
		print("\n[BenchBaseline] Лог сохранён: ", ProjectSettings.globalize_path(LOG_PATH))

	_restore_settings()
	_restore_gfx_settings()
	await process_frame
	await process_frame

	var all_ok: bool = true
	for r in results:
		if not bool(r.get("ok", false)):
			all_ok = false
			break
	quit(0 if all_ok else 1)

func _parse_args() -> void:
	var all_args: PackedStringArray = OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for raw_arg in all_args:
		var a: String = str(raw_arg)
		if a.begins_with("--sec="):
			_sample_sec = maxf(0.5, float(a.substr(6)))
		elif a.begins_with("--warmup="):
			_warmup_sec = maxf(0.1, float(a.substr(9)))
		elif a.begins_with("--only="):
			_only_idx = int(a.substr(7))
		elif a.begins_with("--preset="):
			_preset_arg = a.substr(9).strip_edges()

var _saved_gfx: Dictionary = {}

func _snapshot_settings() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss == null:
		return
	_saved_ss = {
		"solo_bots_enabled": bool(ss.get("solo_bots_enabled")),
		"solo_bots_own": int(ss.get("solo_bots_own")),
		"solo_bots_enemy": int(ss.get("solo_bots_enemy")),
		"solo_bot_difficulty": int(ss.get("solo_bot_difficulty")),
		"is_solo_mode": bool(ss.get("is_solo_mode")),
	}
	_saved_gfx = {
		"graphics_quality_preset": int(ss.get("graphics_quality_preset")),
		"render_scale": float(ss.get("render_scale")),
		"anti_aliasing": int(ss.get("anti_aliasing")),
		"shadows_enabled": bool(ss.get("shadows_enabled")),
		"glow_enabled": bool(ss.get("glow_enabled")),
		"fast_sky_enabled": bool(ss.get("fast_sky_enabled")),
		"low_latency_mode": bool(ss.get("low_latency_mode")),
	}
	if ss.has_method("consume_pending_solo"):
		ss.consume_pending_solo()

func _restore_settings() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss == null or _saved_ss.is_empty():
		return
	for k in _saved_ss:
		ss.set(k, _saved_ss[k])
	if ss.has_method("consume_pending_solo"):
		ss.consume_pending_solo()

func _restore_gfx_settings() -> void:
	if not _preset_applied:
		return
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss == null or _saved_gfx.is_empty():
		return
	for k in _saved_gfx:
		ss.set(k, _saved_gfx[k])
	if ss.has_method("apply_display_settings"):
		ss.call("apply_display_settings")
	if ss.has_method("save_settings"):
		ss.call("save_settings")

func _resolve_preset_id(raw: String) -> int:
	if raw.is_valid_int():
		return int(raw)
	match raw.to_lower():
		"low", "низкие":
			return 0
		"balanced", "баланс":
			return 1
		"high", "высокие":
			return 2
		"custom", "пользовательские":
			return 3
		"esports", "киберспорт":
			return 4
		"potato", "картошка":
			return 5
		"ultra", "ультра":
			return 6
	return -1

func _apply_preset_arg() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss == null:
		_preset_label = "недоступен"
		return
	if _preset_arg == "":
		_preset_label = "текущий (id=%d)" % int(ss.get("graphics_quality_preset"))
		return
	var pid: int = _resolve_preset_id(_preset_arg)
	if pid < 0:
		push_warning("[BenchBaseline] Неизвестный пресет: " + _preset_arg)
		_preset_label = "неизвестный '%s' (оставлен id=%d)" % [_preset_arg, int(ss.get("graphics_quality_preset"))]
		return
	if ss.has_method("set_graphics_preset"):
		ss.call("set_graphics_preset", pid)
		_preset_applied = true
	_preset_label = "%s (id=%d -> факт=%d)" % [_preset_arg, pid, int(ss.get("graphics_quality_preset"))]

func _run_scenario(sid: int) -> Dictionary:
	var title: String = ""
	match sid:
		1: title = "S1. Пустая арена (test_arena)"
		2: title = "S2. Плотная карта (Основная карта)"
		3: title = "S3. Матч с ботами (4v4, 7 ботов)"
		4: title = "S4. Редактор (Основная карта)"
		5: title = "S5. Матч с ботами (5v5, 9 ботов)"

	print("\n[BenchBaseline] >>> Старт: %s" % title)
	_prepare_clean_state()

	var scene_node: Node = null
	var err_msg: String = ""
	var note: String = ""

	Opt2Prof.reset()
	Opt2Prof.enabled = true
	var t_load_us: int = Time.get_ticks_usec()

	match sid:
		1:
			var ss1: Node = root.get_node_or_null("SettingsService")
			if ss1:
				ss1.set("solo_bots_enabled", false)
				ss1.set("is_solo_mode", true)
				if ss1.has_method("consume_pending_solo"):
					ss1.consume_pending_solo()
			var scn1: PackedScene = load(ARENA_SCENE_PATH) as PackedScene
			if scn1 == null:
				err_msg = "Не удалось загрузить " + ARENA_SCENE_PATH
			else:
				scene_node = scn1.instantiate()
				root.add_child(scene_node)
				current_scene = scene_node
				await process_frame
				await physics_frame
				await process_frame
				await physics_frame
				note = "без ботов, встроенная арена"

		2:
			if not FileAccess.file_exists(_dense_map_path):
				err_msg = "Файл карты не найден: " + _dense_map_path
			else:
				var ss2: Node = root.get_node_or_null("SettingsService")
				if ss2:
					ss2.set("solo_bots_enabled", false)
					ss2.set("is_solo_mode", true)
					if ss2.has_method("consume_pending_solo"):
						ss2.consume_pending_solo()
				CustomMapIO.pending_mode = "play"
				CustomMapIO.pending_path = _dense_map_path
				CustomMapIO.pending_simple_flight = false
				var scn2: PackedScene = load(CUSTOM_PLAY_SCENE_PATH) as PackedScene
				if scn2 == null:
					err_msg = "Не удалось загрузить " + CUSTOM_PLAY_SCENE_PATH
				else:
					scene_node = scn2.instantiate()
					root.add_child(scene_node)
					current_scene = scene_node
					var deadline2: int = Time.get_ticks_msec() + int(LOAD_TIMEOUT_SEC * 1000.0)
					var arena_ready2: Node = null
					while Time.get_ticks_msec() < deadline2:
						if not is_instance_valid(scene_node) or current_scene != scene_node:
							err_msg = "Сцена карты прервалась при загрузке"
							break
						var arena_ref = scene_node.get("_arena")
						if arena_ref != null and is_instance_valid(arena_ref) and arena_ref.has_meta("map_info_summary"):
							arena_ready2 = arena_ref
							break
						await process_frame
					if err_msg == "" and arena_ready2 == null:
						err_msg = "Таймаут загрузки плотной карты (>%.0f с)" % LOAD_TIMEOUT_SEC
					if err_msg == "":
						await process_frame
						await physics_frame
						await process_frame
						var mdata = scene_node.get_meta("custom_map_data", {})
						var obj_cnt: int = (mdata.get("objects", []) as Array).size() if mdata is Dictionary else 0
						note = "объектов: %d" % obj_cnt

		3, 5:
			var own_bots: int = 3 if sid == 3 else 4
			var enemy_bots: int = 4 if sid == 3 else 5
			var ss3: Node = root.get_node_or_null("SettingsService")
			if ss3:
				ss3.set("solo_bots_enabled", true)
				ss3.set("solo_bots_own", own_bots)
				ss3.set("solo_bots_enemy", enemy_bots)
				ss3.set("solo_bot_difficulty", 1)
				ss3.set("is_solo_mode", true)
				if ss3.has_method("set_pending_solo"):
					ss3.set_pending_solo("blue", GameRules.GameMode.MODE_4V4)
			var ts3: Node = root.get_node_or_null("TeamScoreManager")
			if ts3 and ts3.has_method("start_match"):
				ts3.start_match()
			var scn3: PackedScene = load(ARENA_SCENE_PATH) as PackedScene
			if scn3 == null:
				err_msg = "Не удалось загрузить " + ARENA_SCENE_PATH
			else:
				scene_node = scn3.instantiate()
				root.add_child(scene_node)
				current_scene = scene_node
				for _i in range(20):
					if get_nodes_in_group("fpv_bots").size() > 0:
						break
					await process_frame
				await physics_frame
				await physics_frame
				var bot_cnt: int = get_nodes_in_group("fpv_bots").size()
				if sid == 5 and bot_cnt > 0 and bot_cnt < 9:
					var bots_existing: Array = get_nodes_in_group("fpv_bots")
					var parent_node: Node = bots_existing[0].get_parent() if is_instance_valid(bots_existing[0]) else scene_node
					var extra_specs: Array = [["blue", true, 4, Vector3(-4.0, 2.5, 22.0)], ["orange", false, 5, Vector3(4.0, 2.5, -22.0)]]
					var next_pid: int = 9008
					for spec in extra_specs:
						if bot_cnt >= 9:
							break
						var proxy := RemoteDroneProxyScript.new()
						proxy.name = "RemoteDrone_%d" % next_pid
						parent_node.add_child(proxy)
						proxy.set_player_info(next_pid, "Бот %d" % (next_pid - 9000), str(spec[0]), "hybrid", true)
						proxy.set_is_teammate(bool(spec[1]))
						proxy.set_initial_transform(Transform3D(Basis.IDENTITY, spec[3] as Vector3))
						BotFactory.attach(proxy, 1, int(spec[2]))
						next_pid += 1
						bot_cnt += 1
					await process_frame
					await physics_frame
					bot_cnt = get_nodes_in_group("fpv_bots").size()
				if bot_cnt <= 0:
					err_msg = "Боты не заспавнились (fpv_bots == 0)"
				else:
					note = "ботов: %d" % bot_cnt

		4:
			if not FileAccess.file_exists(_dense_map_path):
				err_msg = "Файл карты не найден: " + _dense_map_path
			else:
				CustomMapIO.pending_mode = "edit"
				CustomMapIO.pending_path = _dense_map_path
				var scn4: PackedScene = load(EDITOR_SCENE_PATH) as PackedScene
				if scn4 == null:
					err_msg = "Не удалось загрузить " + EDITOR_SCENE_PATH
				else:
					scene_node = scn4.instantiate()
					root.add_child(scene_node)
					current_scene = scene_node
					var deadline4: int = Time.get_ticks_msec() + int(LOAD_TIMEOUT_SEC * 1000.0)
					var total_objs4: int = 0
					while Time.get_ticks_msec() < deadline4:
						if not is_instance_valid(scene_node):
							err_msg = "Редактор был освобождён при загрузке"
							break
						var ed_data = scene_node.get("_data")
						var ed_nodes = scene_node.get("_nodes")
						if ed_data is Dictionary and ed_nodes is Array:
							total_objs4 = (ed_data.get("objects", []) as Array).size()
							var preview_busy: bool = bool(scene_node.get("_preview_capture_busy"))
							if scene_node.is_processing() and (ed_nodes as Array).size() >= total_objs4 and not preview_busy:
								break
						await process_frame
					if err_msg == "" and not scene_node.is_processing():
						err_msg = "Таймаут загрузки карты в редакторе (>%.0f с)" % LOAD_TIMEOUT_SEC
					if err_msg == "":
						await process_frame
						await process_frame
						await process_frame
						var frozen_dict = scene_node.get("_frozen")
						var frozen_cnt: int = (frozen_dict as Dictionary).size() if frozen_dict is Dictionary else 0
						note = "объектов: %d, frozen: %d" % [total_objs4, frozen_cnt]

	var load_ms: float = float(Time.get_ticks_usec() - t_load_us) / 1000.0
	var prof_txt: String = Opt2Prof.text(15)
	Opt2Prof.enabled = false

	if err_msg != "":
		await _cleanup_after_scenario(scene_node)
		return {"id": sid, "title": title, "ok": false, "error": err_msg}

	# Разогрев перед замером
	var warmup_end_us: int = Time.get_ticks_usec() + int(_warmup_sec * 1000000.0)
	while Time.get_ticks_usec() < warmup_end_us:
		await process_frame

	# Основное окно сбора метрик
	var samples := PackedFloat32Array()
	var proc_sum_ms: float = 0.0
	var phys_sum_ms: float = 0.0
	var phys_max_ms: float = 0.0
	var draws_sum: int = 0
	var draws_max: int = 0
	var prims_sum: int = 0
	var objs_sum: int = 0

	var prev_us: int = Time.get_ticks_usec()
	var end_us: int = prev_us + int(_sample_sec * 1000000.0)
	while Time.get_ticks_usec() < end_us or samples.size() < 30:
		await process_frame
		var now_us: int = Time.get_ticks_usec()
		var frame_ms: float = maxf(0.001, float(now_us - prev_us) / 1000.0)
		prev_us = now_us
		samples.append(frame_ms)

		var p_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var ph_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		proc_sum_ms += p_ms
		phys_sum_ms += ph_ms
		if ph_ms > phys_max_ms:
			phys_max_ms = ph_ms

		var dr: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		draws_sum += dr
		if dr > draws_max:
			draws_max = dr
		prims_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		objs_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))

	var n: int = samples.size()
	var sorted: Array[float] = []
	sorted.resize(n)
	var sum_ms: float = 0.0
	for i in range(n):
		var v: float = samples[i]
		sorted[i] = v
		sum_ms += v
	sorted.sort()

	var total_sec: float = maxf(0.001, sum_ms / 1000.0)
	var avg_fps: float = float(n) / total_sec
	var avg_ms: float = sum_ms / float(n)
	var p95_ms: float = sorted[clampi(int(floor(float(n - 1) * 0.95)), 0, n - 1)]
	var p99_ms: float = sorted[clampi(int(floor(float(n - 1) * 0.99)), 0, n - 1)]
	var p999_ms: float = sorted[clampi(int(floor(float(n - 1) * 0.999)), 0, n - 1)]
	var max_ms: float = sorted[n - 1]
	var p1_low_fps: float = 1000.0 / maxf(0.001, p99_ms)
	var p01_low_fps: float = 1000.0 / maxf(0.001, p999_ms)

	var nodes_cnt: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var phys_active: int = int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	var ram_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vram_mb: float = 0.0
	var vram_tex_mb: float = 0.0
	var vram_buf_mb: float = 0.0
	if not _is_headless:
		vram_mb = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
		vram_tex_mb = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
		vram_buf_mb = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0

	var res := {
		"id": sid,
		"title": title,
		"ok": true,
		"load_ms": load_ms,
		"frames": n,
		"avg_fps": avg_fps,
		"p1_low_fps": p1_low_fps,
		"p01_low_fps": p01_low_fps,
		"frame_ms_avg": avg_ms,
		"frame_ms_p95": p95_ms,
		"frame_ms_p99": p99_ms,
		"frame_ms_p999": p999_ms,
		"frame_ms_max": max_ms,
		"proc_ms_avg": proc_sum_ms / float(n),
		"phys_ms_avg": phys_sum_ms / float(n),
		"phys_ms_max": phys_max_ms,
		"nodes": nodes_cnt,
		"phys_active": phys_active,
		"ram_mb": ram_mb,
		"vram_mb": vram_mb,
		"vram_tex_mb": vram_tex_mb,
		"vram_buf_mb": vram_buf_mb,
		"draws_avg": int(round(float(draws_sum) / float(n))),
		"draws_max": draws_max,
		"prims_avg": int(round(float(prims_sum) / float(n))),
		"objs_avg": int(round(float(objs_sum) / float(n))),
		"note": note,
		"opt2prof": prof_txt,
	}

	await _cleanup_after_scenario(scene_node)
	return res

func _prepare_clean_state() -> void:
	CustomMapIO.pending_mode = ""
	CustomMapIO.pending_path = ""
	CustomMapIO.pending_name = ""
	CustomMapIO.pending_simple_flight = false
	CustomMapIO.pending_json = ""
	GameRules.play_mode = GameRules.PlayMode.FOOTBALL
	GameRules.current_mode = GameRules.GameMode.MODE_4V4
	GameRules.current_phase = GameRules.MatchPhase.PLAYING
	var ts: Node = root.get_node_or_null("TeamScoreManager")
	if ts and ts.has_method("reset_match"):
		ts.reset_match()
	var stats: Node = root.get_node_or_null("StatsService")
	if stats and stats.has_method("discard_active_match"):
		stats.discard_active_match()
	var dss: Node = root.get_node_or_null("DroneStateSync")
	if dss and dss.has_method("clear_all_drones"):
		dss.clear_all_drones()

func _cleanup_after_scenario(scene_node: Node) -> void:
	if scene_node != null and is_instance_valid(scene_node):
		scene_node.queue_free()
	current_scene = null
	set_auto_accept_quit(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var sfx: Node = root.get_node_or_null("SfxService")
	if sfx and sfx.has_method("stop_all_sfx"):
		sfx.stop_all_sfx()
	_restore_settings()
	_prepare_clean_state()
	for _i in range(15):
		await process_frame
	for _j in range(4):
		await physics_frame

func _format_scenario_block(r: Dictionary) -> String:
	if not bool(r.get("ok", false)):
		return "--- %s ---\nОШИБКА: %s\n" % [r["title"], str(r.get("error", ""))]
	var lines: Array[String] = []
	lines.append("--- %s (%s) ---" % [r["title"], str(r["note"])])
	lines.append("  Загрузка сцены: %.1f мс | Кадров собрано: %d" % [r["load_ms"], r["frames"]])
	lines.append("  Время кадра: средн. %.2f мс | p95 %.2f мс | p99 %.2f мс | p99.9 %.2f мс | макс %.2f мс" % [
		r["frame_ms_avg"], r["frame_ms_p95"], r["frame_ms_p99"], r["frame_ms_p999"], r["frame_ms_max"]
	])
	if not _is_headless:
		lines.append("  FPS: средн. %.1f | 1%% low %.1f | 0.1%% low %.1f | Draw: %d (макс %d) | Obj: %d | Poly: %d | VRAM: %.1f МБ (Tex %.1f / Buf %.1f)" % [
			r["avg_fps"], r["p1_low_fps"], r["p01_low_fps"], r["draws_avg"], r["draws_max"], r["objs_avg"], r["prims_avg"], r["vram_mb"], r["vram_tex_mb"], r["vram_buf_mb"]
		])
	lines.append("  CPU: proc %.2f мс | phys %.2f мс (макс %.2f мс)" % [
		r["proc_ms_avg"], r["phys_ms_avg"], r["phys_ms_max"]
	])
	lines.append("  Сцена: узлов %d | рендер-объектов %d | актив. физ. объектов %d | RAM %.1f МБ" % [
		r["nodes"], r["objs_avg"], r["phys_active"], r["ram_mb"]
	])
	var prof: String = str(r.get("opt2prof", ""))
	if prof != "" and prof != "замеры: нет данных":
		lines.append("  Opt2Prof (этап загрузки):\n    " + prof.replace("\n", "\n    "))
	lines.append("")
	return "\n".join(lines)
