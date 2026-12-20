extends Node

## FPS Counter Autoload (ТЗ v0.7 P7)
## Источник данных для системной панели (H):
## Предоставляет FPS, время кадра, цвет индикации, тики физики и статус интерполяции.
## Обновляется каждые 0.25 с. Не рисует собственный интерфейс.

const I18nScript = preload("res://scripts/core/i18n.gd")

const UPDATE_INTERVAL: float = 0.25  # обновляем 4 раза/с

var _fps_text: String = "FPS 0 · 0.0 ms"
var _fps_color: Color = Color(0.25, 1.0, 0.45)
var _physics_text: String = "phys 60 Hz · interp OFF"
const OPT_TOGGLE_KEY: Key = KEY_F10  # переключатель расширенных замеров (F10, чтобы не конфликтовать с F3)
var _opt_enabled: bool = false
const OPT_DUMP_KEY: Key = KEY_F9  # Ctrl+F9 — дамп замеров Opt2Prof в user://opt2_prof.log
var _opt_dump_msg: String = ""
var _timer: float = 0.0
var _monitor_hz: float = 60.0

const SPIKE_LOG_KEY: Key = KEY_F11
const SPIKE_LOG_PATH: String = "user://frame_spikes.log"
const BENCH_KEY: Key = KEY_F9
const BENCH_DURATION_SEC: float = 10.0
const BENCH_WARMUP_SEC: float = 0.25
const BENCH_LOG_PATH: String = "user://bench_gpu.log"
var _spike_log_enabled: bool = false
var _spikes_count_10s: int = 0
var _spike_max_ms: float = 0.0
var _spike_window_timer: float = 0.0
var _spike_text: String = ""
var _gl_ref: Node = null
var _ss_ref: Node = null
var _vsync_label: String = "OFF"
var _low_latency_text: String = "OFF (interp ON)"
var _latency_warning: String = ""
var _mailbox_cap_ticks: int = 0
var _last_gl_spike_ms: int = 0
var _last_gl_phys_warn_ms: int = 0
var _last_gl_mem_warn_ms: int = 0
var _mem_check_timer: float = 0.0
const GL_HEAVY_SPIKE_MS: float = 50.0
const GL_SPIKE_COOLDOWN_MS: int = 3000
const GL_PHYS_WARN_MS: float = 12.0
const GL_MEM_WARN_MB: float = 1024.0

var _bench_active: bool = false
var _bench_elapsed: float = 0.0
var _bench_warmup_elapsed: float = 0.0
var _bench_last_us: int = 0
var _bench_scenario_label: String = ""
var _bench_samples: PackedFloat32Array = PackedFloat32Array()
var _bench_proc_sum_ms: float = 0.0
var _bench_phys_sum_ms: float = 0.0
var _bench_draws_sum: int = 0
var _bench_draws_max: int = 0
var _bench_prims_sum: int = 0
var _bench_objs_sum: int = 0
var _bench_last_summary: String = ""
var _bench_overlay_layer: CanvasLayer = null
var _bench_overlay_panel: PanelContainer = null
var _bench_overlay_label: Label = null
var _bench_overlay_hide_timer: float = 0.0
var _bench_ui_update_timer: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_gl_ref = get_node_or_null("/root/GameLog")
	_ss_ref = get_node_or_null("/root/SettingsService")
	if _ss_ref and _ss_ref.has_signal("display_settings_changed"):
		if not _ss_ref.display_settings_changed.is_connected(_on_display_settings_changed):
			_ss_ref.display_settings_changed.connect(_on_display_settings_changed)
	_monitor_hz = DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 60.0
	if _monitor_hz <= 0.0:
		_monitor_hz = 60.0
	_update_metrics()

func _on_display_settings_changed() -> void:
	_mailbox_cap_ticks = 0
	_update_metrics()

func _process(delta: float) -> void:
	if _bench_active:
		_bench_step()
	elif _bench_overlay_hide_timer > 0.0:
		_bench_overlay_hide_timer -= delta
		if _bench_overlay_hide_timer <= 0.0 and is_instance_valid(_bench_overlay_panel):
			_bench_overlay_panel.visible = false
	if _spike_log_enabled:
		_track_spike(delta)
	elif delta * 1000.0 > GL_HEAVY_SPIKE_MS:
		_log_spike_to_gamelog(delta * 1000.0, false)
	_timer += delta
	if _timer >= UPDATE_INTERVAL:
		_timer = 0.0
		_update_metrics()

func _track_spike(delta: float) -> void:
	_spike_window_timer += delta
	if _spike_window_timer >= 10.0:
		_spike_window_timer = 0.0
		_spikes_count_10s = 0
		_spike_max_ms = 0.0

	var frame_ms: float = delta * 1000.0
	if frame_ms > 15.0:
		_spikes_count_10s += 1
		if frame_ms > _spike_max_ms:
			_spike_max_ms = frame_ms
		_spike_text = I18nScript.t("Spikes: %d · max: %.1f ms") % [_spikes_count_10s, _spike_max_ms]
		var proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var f := FileAccess.open(SPIKE_LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(SPIKE_LOG_PATH) else FileAccess.WRITE)
		if f:
			f.seek_end()
			f.store_line("[%s] FRAME: %.1f ms | proc: %.1f ms | phys: %.1f ms | draw: %d" % [
				Time.get_time_string_from_system(), frame_ms, proc_ms, phys_ms, draws
			])
			f.close()
		_log_spike_to_gamelog(frame_ms, true)

func _update_metrics() -> void:
	var fps := Engine.get_frames_per_second()
	var ms := 0.0
	if fps > 0:
		ms = 1000.0 / float(fps)

	var target_fps: float = _monitor_hz * 0.9  # 90% от частоты монитора

	if float(fps) >= target_fps:
		_fps_color = Color(0.25, 1.0, 0.45)  # зелёный
	elif fps >= 60:
		_fps_color = Color(1.0, 0.85, 0.20)  # жёлтый
	else:
		_fps_color = Color(1.0, 0.30, 0.30)  # красный

	_fps_text = I18nScript.t("FPS %d · %.1f ms") % [fps, ms]

	var phys_hz: int = Engine.physics_ticks_per_second
	var proj_interp_on: bool = bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false))
	if _ss_ref == null or not is_instance_valid(_ss_ref):
		_ss_ref = get_node_or_null("/root/SettingsService")
	var low_lat: bool = bool(_ss_ref.low_latency_mode) if (_ss_ref and "low_latency_mode" in _ss_ref) else false
	var cam_interp_on: bool = proj_interp_on and not low_lat
	_low_latency_text = "%s (interp %s)" % ["ON" if low_lat else "OFF", "ON" if cam_interp_on else "OFF"]

	var req_vsync_mode: int = int(_ss_ref.vsync_mode) if (_ss_ref and "vsync_mode" in _ss_ref) else -1
	var ds_mode: DisplayServer.VSyncMode = DisplayServer.window_get_vsync_mode() if DisplayServer.get_name() != "headless" else DisplayServer.VSYNC_DISABLED
	var is_std_vsync: bool = false
	var mailbox_fallback: bool = false
	match req_vsync_mode:
		0:
			_mailbox_cap_ticks = 0
			_vsync_label = "OFF"
		1:
			if DisplayServer.get_name() != "headless":
				if ds_mode == DisplayServer.VSYNC_ENABLED:
					mailbox_fallback = true
				else:
					var proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
					var refresh_budget_ms: float = 1000.0 / maxf(1.0, _monitor_hz)
					if (Engine.max_fps <= 0 or float(Engine.max_fps) > _monitor_hz + 5.0) and fps > 0 and absf(float(fps) - _monitor_hz) <= 1.5 and proc_ms < refresh_budget_ms * 0.85:
						_mailbox_cap_ticks += 1
					else:
						_mailbox_cap_ticks = 0
					if _mailbox_cap_ticks >= 6:
						mailbox_fallback = true
			if mailbox_fallback:
				_vsync_label = I18nScript.t("MAILBOX→ON (no GPU support)")
				is_std_vsync = true
			else:
				_vsync_label = "MAILBOX"
		2:
			_mailbox_cap_ticks = 0
			_vsync_label = "ON"
			is_std_vsync = true
		_:
			_mailbox_cap_ticks = 0
			match ds_mode:
				DisplayServer.VSYNC_DISABLED:
					_vsync_label = "OFF"
				DisplayServer.VSYNC_MAILBOX:
					_vsync_label = "MAILBOX"
				DisplayServer.VSYNC_ENABLED:
					_vsync_label = "ON"
					is_std_vsync = true
				_:
					_vsync_label = "AUTO"

	if mailbox_fallback:
		_latency_warning = I18nScript.t("⚠ Mailbox not supported by GPU (falling back to V-Sync ON)\nFor lowest latency select V-Sync: Off")
	elif is_std_vsync and _monitor_hz <= 65.0:
		_latency_warning = I18nScript.t("⚠ Standard V-Sync at %.0f Hz (+16..33 ms latency)\nFor lowest latency select V-Sync: Off") % _monitor_hz
	else:
		_latency_warning = ""

	_physics_text = "phys %d Hz · Low Latency %s · V-Sync %s" % [phys_hz, _low_latency_text, _vsync_label]
	if _opt_enabled:
		_physics_text += "\n" + _opt_collect()
	_check_sys_health()


func _log_spike_to_gamelog(frame_ms: float, from_f11: bool) -> void:
	if not _gl_ref or not _gl_ref.is_active(&"SYS", 2):
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_gl_spike_ms < GL_SPIKE_COOLDOWN_MS:
		return
	_last_gl_spike_ms = now_ms
	_gl_ref.warn(&"SYS", "frame_spike", {
		"frame_ms": snappedf(frame_ms, 0.1),
		"proc_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1),
		"phys_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1),
		"f11": from_f11,
	})


func _check_sys_health() -> void:
	if not _gl_ref or not _gl_ref.is_active(&"SYS", 2):
		return
	_mem_check_timer += UPDATE_INTERVAL
	if _mem_check_timer < 5.0:
		return
	_mem_check_timer = 0.0
	var now_ms := Time.get_ticks_msec()
	var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	if phys_ms > GL_PHYS_WARN_MS and now_ms - _last_gl_phys_warn_ms >= 10000:
		_last_gl_phys_warn_ms = now_ms
		_gl_ref.warn(&"SYS", "physics_overload", {
			"phys_ms": snappedf(phys_ms, 0.1),
			"fps": Engine.get_frames_per_second(),
		})
	var static_mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	if static_mem_mb > GL_MEM_WARN_MB and now_ms - _last_gl_mem_warn_ms >= 60000:
		_last_gl_mem_warn_ms = now_ms
		_gl_ref.warn(&"SYS", "high_static_memory", {
			"ram_mb": snappedf(static_mem_mb, 1.0),
		})

func get_fps_text() -> String:
	return _fps_text

func get_fps_color() -> Color:
	return _fps_color

func get_physics_text() -> String:
	return _physics_text

func get_vsync_label() -> String:
	return _vsync_label

func get_low_latency_text() -> String:
	return _low_latency_text

func get_latency_warning() -> String:
	return _latency_warning

func get_monitor_hz() -> float:
	return _monitor_hz

func get_spike_text() -> String:
	return _spike_text

func toggle_spike_logger() -> void:
	_spike_log_enabled = not _spike_log_enabled
	if _spike_log_enabled:
		_spikes_count_10s = 0
		_spike_max_ms = 0.0
		_spike_window_timer = 0.0
		_spike_text = I18nScript.t("Spike logger (F11) ON")
		var f := FileAccess.open(SPIKE_LOG_PATH, FileAccess.WRITE)
		if f:
			f.store_line("=== SPIKE LOG (F11) START: %s ===" % Time.get_datetime_string_from_system())
			f.close()
		print("[FpsCounter] Spike logger ON -> ", SPIKE_LOG_PATH)
		if _gl_ref and _gl_ref.is_active(&"SYS", 1):
			_gl_ref.info(&"SYS", "spike_logger_toggled", {"enabled": true})
	else:
		_spike_text = ""
		print("[FpsCounter] Spike logger OFF")
		if _gl_ref and _gl_ref.is_active(&"SYS", 1):
			_gl_ref.info(&"SYS", "spike_logger_toggled", {"enabled": false})
	_update_metrics()

func opt_toggle() -> void:
	_opt_enabled = not _opt_enabled
	if _opt_enabled:
		Opt2Prof.reset()
	Opt2Prof.enabled = _opt_enabled
	_opt_dump_msg = ""
	_update_metrics()

func opt_is_enabled() -> bool:
	return _opt_enabled

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == OPT_TOGGLE_KEY:
			opt_toggle()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == SPIKE_LOG_KEY:
			toggle_spike_logger()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == OPT_DUMP_KEY and event.ctrl_pressed:
			var dump_path: String = Opt2Prof.dump()
			_opt_dump_msg = I18nScript.t("log: ") + dump_path
			print("[Opt2Prof] ", dump_path)
			_update_metrics()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == BENCH_KEY and not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
			if _bench_active:
				stop_gpu_benchmark(false)
			else:
				start_gpu_benchmark()
			get_viewport().set_input_as_handled()

func _opt_collect() -> String:
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var active: int = int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var engine_name: String = str(ProjectSettings.get_setting("physics/3d/physics_engine", "DEFAULT"))
	var out: String = I18nScript.t("nodes %d · draw %d · poly %d\nphys objects %d · phys %.1f ms · %s") % [nodes, draws, prims, active, phys_ms, engine_name]
	var extra: PackedStringArray = []
	var pairs: float = _opt_mon("PHYSICS_3D_COLLISION_PAIRS")
	if pairs >= 0.0:
		extra.append(I18nScript.t("pairs %d") % int(pairs))
	var mem: float = _opt_mon("MEMORY_STATIC")
	if mem >= 0.0:
		extra.append(I18nScript.t("RAM %.0f MB") % (mem / 1048576.0))
	var vmem: float = _opt_mon("RENDER_VIDEO_MEM_USED")
	if vmem >= 0.0:
		extra.append(I18nScript.t("VRAM %.0f MB") % (vmem / 1048576.0))
	if not extra.is_empty():
		out += "\n" + " · ".join(extra)
	out += "\n" + Opt2Prof.text(8)
	if _opt_dump_msg != "":
		out += "\n" + _opt_dump_msg
	return out

func _opt_mon(mon: String) -> float:
	if not ClassDB.class_has_integer_constant("Performance", mon):
		return -1.0
	return float(Performance.get_monitor(ClassDB.class_get_integer_constant("Performance", mon)))

func is_gpu_benchmark_active() -> bool:
	return _bench_active

func get_last_bench_summary() -> String:
	return _bench_last_summary

func start_gpu_benchmark(custom_label: String = "") -> void:
	_bench_active = true
	_bench_elapsed = 0.0
	_bench_warmup_elapsed = 0.0
	_bench_last_us = Time.get_ticks_usec()
	_bench_ui_update_timer = 0.0
	_bench_overlay_hide_timer = 0.0
	_bench_samples.clear()
	_bench_proc_sum_ms = 0.0
	_bench_phys_sum_ms = 0.0
	_bench_draws_sum = 0
	_bench_draws_max = 0
	_bench_prims_sum = 0
	_bench_objs_sum = 0
	_bench_scenario_label = custom_label if custom_label != "" else _detect_bench_scenario()
	_show_bench_overlay(I18nScript.t("GPU BENCH (F9): %s\nWarmup %.2f s...") % [_bench_scenario_label, BENCH_WARMUP_SEC], Color(1.0, 0.85, 0.25))
	print("[FpsCounter] Starting GPU benchmark (10 s): ", _bench_scenario_label)

func stop_gpu_benchmark(save_result: bool = false) -> void:
	if not _bench_active:
		return
	_bench_active = false
	if save_result and not _bench_samples.is_empty():
		_finish_gpu_benchmark()
	else:
		_show_bench_overlay(I18nScript.t("GPU bench cancelled (F9)"), Color(1.0, 0.45, 0.45))
		_bench_overlay_hide_timer = 3.0
		print("[FpsCounter] GPU benchmark cancelled")

func _bench_step() -> void:
	var now_us: int = Time.get_ticks_usec()
	var dt_sec: float = maxf(0.000001, float(now_us - _bench_last_us) / 1000000.0)
	_bench_last_us = now_us
	if _bench_warmup_elapsed < BENCH_WARMUP_SEC:
		_bench_warmup_elapsed += dt_sec
		return
	_bench_elapsed += dt_sec
	var frame_ms: float = dt_sec * 1000.0
	_bench_samples.append(frame_ms)
	_bench_proc_sum_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_bench_phys_sum_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_bench_draws_sum += draws
	if draws > _bench_draws_max:
		_bench_draws_max = draws
	_bench_prims_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_bench_objs_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))

	_bench_ui_update_timer += dt_sec
	if _bench_ui_update_timer >= 0.2:
		_bench_ui_update_timer = 0.0
		var rem: float = maxf(0.0, BENCH_DURATION_SEC - _bench_elapsed)
		var cur_fps: float = float(_bench_samples.size()) / maxf(0.001, _bench_elapsed)
		_show_bench_overlay(
			I18nScript.t("GPU BENCH (F9): %s\nSampling: %.1f / %.0f s (left %.1f s) · ~%.0f FPS · draw %d") % [
				_bench_scenario_label, minf(_bench_elapsed, BENCH_DURATION_SEC), BENCH_DURATION_SEC, rem, cur_fps, draws
			],
			Color(0.25, 1.0, 0.55)
		)

	if _bench_elapsed >= BENCH_DURATION_SEC:
		_bench_active = false
		_finish_gpu_benchmark()

func _finish_gpu_benchmark() -> void:
	var n: int = _bench_samples.size()
	if n <= 0:
		return
	var sorted: Array[float] = []
	sorted.resize(n)
	var sum_ms: float = 0.0
	for i in range(n):
		var v: float = _bench_samples[i]
		sorted[i] = v
		sum_ms += v
	sorted.sort()
	var total_sec: float = maxf(0.001, sum_ms / 1000.0)
	var avg_fps: float = float(n) / total_sec
	var avg_ms: float = sum_ms / float(n)
	var p95_idx: int = clampi(int(floor(float(n - 1) * 0.95)), 0, n - 1)
	var p99_idx: int = clampi(int(floor(float(n - 1) * 0.99)), 0, n - 1)
	var p95_ms: float = sorted[p95_idx]
	var p99_ms: float = sorted[p99_idx]
	var max_ms: float = sorted[n - 1]
	var p1_low_fps: float = 1000.0 / maxf(0.001, p99_ms)

	var proc_avg: float = _bench_proc_sum_ms / float(n)
	var phys_avg: float = _bench_phys_sum_ms / float(n)
	var draws_avg: int = int(round(float(_bench_draws_sum) / float(n)))
	var prims_avg: int = int(round(float(_bench_prims_sum) / float(n)))
	var objs_avg: int = int(round(float(_bench_objs_sum) / float(n)))
	var ram_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var nodes_cnt: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var vram_mb: float = 0.0
	var gpu_name: String = "headless"
	var vp_size: Vector2 = Vector2.ZERO
	var scale_3d: float = 1.0
	if DisplayServer.get_name() != "headless":
		gpu_name = RenderingServer.get_video_adapter_name()
		vram_mb = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
		var vp: Viewport = get_viewport()
		var win_sz: Vector2i = DisplayServer.window_get_size()
		if win_sz.x > 0 and win_sz.y > 0:
			vp_size = Vector2(win_sz)
		elif vp:
			vp_size = vp.get_visible_rect().size
		if vp:
			scale_3d = vp.scaling_3d_scale

	if _ss_ref == null or not is_instance_valid(_ss_ref):
		_ss_ref = get_node_or_null("/root/SettingsService")
	var preset_name: String = "?"
	if _ss_ref and "graphics_quality_preset" in _ss_ref:
		match int(_ss_ref.graphics_quality_preset):
			0: preset_name = I18nScript.t("Low")
			1: preset_name = I18nScript.t("Balanced")
			2: preset_name = I18nScript.t("High")
			3: preset_name = I18nScript.t("Custom")
			4: preset_name = I18nScript.t("Esports")
			5: preset_name = I18nScript.t("Potato")
			6: preset_name = I18nScript.t("Ultra")
	var lim_txt: String = I18nScript.t("unlimited") if Engine.max_fps <= 0 else ("%d" % Engine.max_fps)

	var summary := (
		I18nScript.t("GPU BENCH DONE: %s\n") % _bench_scenario_label
		+ I18nScript.t("Avg FPS: %.1f | 1%% low FPS: %.1f | Frame: %.2f ms (p95 %.2f / max %.2f)\n") % [avg_fps, p1_low_fps, avg_ms, p95_ms, max_ms]
		+ I18nScript.t("CPU proc %.2f ms · phys %.2f ms | Draw: %d (max %d) · Poly: %d · Objects: %d\n") % [proc_avg, phys_avg, draws_avg, _bench_draws_max, prims_avg, objs_avg]
		+ I18nScript.t("Nodes: %d | RAM: %.1f MB | VRAM: %.1f MB | %dx%d (scale %.2f, %s, V-Sync %s, lim %s)") % [
			nodes_cnt, ram_mb, vram_mb, int(vp_size.x), int(vp_size.y), scale_3d, preset_name, _vsync_label, lim_txt
		]
	)
	_bench_last_summary = summary
	_show_bench_overlay(summary + I18nScript.t("\nLog: ") + ProjectSettings.globalize_path(BENCH_LOG_PATH), Color(0.3, 0.95, 1.0))
	_bench_overlay_hide_timer = 15.0

	var md_row := "| %s | %.1f | %.1f | %.2f / %.2f | %d (max %d) | %d | %.1f | %.1f | %dx%d · %s · %.0f%% |" % [
		_bench_scenario_label, avg_fps, p1_low_fps, avg_ms, max_ms, draws_avg, _bench_draws_max, prims_avg, vram_mb, ram_mb, int(vp_size.x), int(vp_size.y), preset_name, scale_3d * 100.0
	]
	var f := FileAccess.open(BENCH_LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(BENCH_LOG_PATH) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line("=== %s | GPU: %s ===" % [Time.get_datetime_string_from_system(), gpu_name])
		f.store_line(summary)
		f.store_line("MD: " + md_row)
		f.store_line("")
		f.close()
	print("[FpsCounter] ", summary)
	print("[FpsCounter] ", md_row)
	if _gl_ref and _gl_ref.is_active(&"SYS", 1):
		_gl_ref.info(&"SYS", "gpu_benchmark_done", {
			"scenario": _bench_scenario_label,
			"avg_fps": snappedf(avg_fps, 0.1),
			"p1_low_fps": snappedf(p1_low_fps, 0.1),
			"avg_ms": snappedf(avg_ms, 0.01),
			"draws_avg": draws_avg,
			"prims_avg": prims_avg,
			"vram_mb": snappedf(vram_mb, 0.1),
		})

func _detect_bench_scenario() -> String:
	var tree: SceneTree = get_tree()
	var cs: Node = tree.current_scene if tree else null
	if cs == null:
		return I18nScript.t("No active scene")
	var scr: Script = cs.get_script() as Script
	var scr_path: String = scr.resource_path if scr else ""
	if scr_path.ends_with("map_editor.gd") or cs.name == "MapEditor":
		var mname: String = ""
		var d = cs.get("_data")
		if d is Dictionary:
			mname = str((d as Dictionary).get("name", ""))
		if mname == "":
			mname = str(cs.get("_path")).get_file()
		return I18nScript.t("S4 Editor (%s)") % (mname if mname != "" else I18nScript.t("map"))
	var bots: int = tree.get_nodes_in_group("fpv_bots").size()
	if bots > 0:
		return I18nScript.t("S3 Bot match (%d bots)") % bots
	if cs.has_meta("custom_map_name"):
		var mp: String = str(cs.get_meta("custom_map_path", ""))
		if mp != "res://maps/test_arena/map.tscn" and mp != "":
			return I18nScript.t("S2 Dense map (%s)") % str(cs.get_meta("custom_map_name", mp.get_file()))
	if cs.name == "TestArena" or scr_path.ends_with("maps/test_arena/map.gd") or scr_path.ends_with("custom_map_player.gd"):
		return I18nScript.t("S1 Empty arena (test_arena)")
	return I18nScript.t("Scene: %s") % cs.name

func _show_bench_overlay(txt: String, col: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _bench_overlay_layer == null or not is_instance_valid(_bench_overlay_layer):
		_bench_overlay_layer = CanvasLayer.new()
		_bench_overlay_layer.name = "BenchOverlayLayer"
		_bench_overlay_layer.layer = 120
		add_child(_bench_overlay_layer)
		_bench_overlay_panel = PanelContainer.new()
		_bench_overlay_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bench_overlay_panel.position = Vector2(20.0, 20.0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.07, 0.1, 0.86)
		sb.border_color = Color(0.25, 0.9, 0.55, 0.9)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		sb.content_margin_top = 10.0
		sb.content_margin_bottom = 10.0
		_bench_overlay_panel.add_theme_stylebox_override("panel", sb)
		_bench_overlay_layer.add_child(_bench_overlay_panel)
		_bench_overlay_label = Label.new()
		_bench_overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bench_overlay_label.add_theme_font_size_override("font_size", 15)
		_bench_overlay_panel.add_child(_bench_overlay_label)
	if is_instance_valid(_bench_overlay_panel) and is_instance_valid(_bench_overlay_label):
		_bench_overlay_panel.visible = true
		_bench_overlay_label.text = txt
		_bench_overlay_label.add_theme_color_override("font_color", col)

# Заглушка для обратной совместимости
func set_visible_from_settings() -> void:
	pass
