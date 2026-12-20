extends SceneTree

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const InputRouterScript := preload("res://scripts/autoload/input_router.gd")
const GameRules := preload("res://autoload/game_rules.gd")

const TEST_CFG_PATH := "user://test_p5_stage2_settings.cfg"

var _nodes_to_free: Array[Node] = []
var _router: Node = null
var _ss: Node = null


func _cleanup() -> void:
	if _router and is_instance_valid(_router):
		_router.debug_axis_provider = Callable()
		_router.device_id = -1
		_router.set_live_preview_active(false)
		_router.set_kbm_capture_blocked(false)
		_router.set_flight_capture_override_for_test(false)
		_router.reset_kbm_state(false)
	for i in range(_nodes_to_free.size() - 1, -1, -1):
		var n: Node = _nodes_to_free[i]
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG_PATH)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_mouse_motion(rel: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.relative = rel
	ev.screen_relative = rel
	return ev


func _make_wheel(up: bool, factor: float = 1.0) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.factor = factor
	return ev


func _make_key(code: Key, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.echo = false
	return ev


func _init() -> void:
	print("--- Running test_p5_stage2_router_and_drone_kbm.gd ---")
	await process_frame
	_cleanup()

	_ss = root.get_node_or_null("SettingsService")
	if _ss == null:
		_ss = SettingsServiceScript.new()
		_ss.name = "SettingsService"
		_ss.save_path = TEST_CFG_PATH
		root.add_child(_ss)
		_nodes_to_free.append(_ss)
	else:
		_ss.save_path = TEST_CFG_PATH

	_ss.reset_kbm_to_defaults(false)
	_ss.reset_calibration_range(false)
	_ss.kbm_mouse_deadzone = 0.0
	_ss.kbm_square_calibrated_px = 400.0
	_ss.kbm_throttle_smooth_ms = 0.0
	_ss.kbm_yaw_ramp_speed = 100.0
	_ss.kbm_enabled_mode = 0

	_router = root.get_node_or_null("InputRouter")
	if _router == null:
		_router = InputRouterScript.new()
		_router.name = "InputRouter"
		root.add_child(_router)
		_nodes_to_free.append(_router)
	_router.sync_settings(_ss)
	_router.device_id = -1
	_router.debug_axis_provider = Callable()
	_router.reset_kbm_state(false)

	# ------------------------------------------------------------------
	# 1. InputRouter без дрона (Live Input API + сигнал kbm_recentered)
	# ------------------------------------------------------------------
	var recenter_hits: Array[int] = [0]
	_router.kbm_recentered.connect(func() -> void:
		recenter_hits[0] += 1
	)
	_router.set_live_preview_active(true)
	_router._input(_make_mouse_motion(Vector2(100.0, -50.0)))
	_router._input(_make_wheel(true, 4.0)) # +0.40 -> unit 0.4, norm -0.2
	_router._input(_make_key(KEY_D, true))
	_router._process(0.1)

	var snap: Dictionary = _router.get_live_input_snapshot()
	if not _check(str(snap.get("device_type", "")) == "kbm" and str(snap.get("active_source", "")) == "kbm", "Live Input must report kbm without pad"):
		return
	if not _check(not bool(snap.get("has_pad", true)), "Live Input has_pad must be false without pad"):
		return
	var axes_norm: Dictionary = snap.get("axes_norm", {})
	if not _check(is_equal_approx(float(axes_norm.get("roll", 0.0)), 0.5), "Live Input roll must be +0.5 for +100px in 400px square"):
		return
	if not _check(is_equal_approx(float(axes_norm.get("pitch", 0.0)), 0.25), "Live Input pitch must be +0.25 for -50px in 400px square"):
		return
	if not _check(is_equal_approx(float(axes_norm.get("yaw", 0.0)), 1.0), "Live Input yaw must be +1.0 when D held"):
		return
	if not _check(is_equal_approx(float(axes_norm.get("throttle_unit", 0.0)), 0.4), "Live Input throttle_unit must be 0.4"):
		return
	var sticks: Dictionary = snap.get("sticks", {})
	var stick_l: Vector2 = sticks.get("left", Vector2.ZERO)
	var stick_r: Vector2 = sticks.get("right", Vector2.ZERO)
	if not _check(is_equal_approx(stick_l.x, 1.0) and is_equal_approx(stick_l.y, -0.2), "Mode 2 left stick mismatch"):
		return
	if not _check(is_equal_approx(stick_r.x, 0.5) and is_equal_approx(stick_r.y, 0.25), "Mode 2 right stick mismatch"):
		return
	var kbm_dict: Dictionary = snap.get("kbm", {})
	var keys_held: Dictionary = kbm_dict.get("keys_held", {})
	if not _check(bool(keys_held.get("yaw_strong_r", false)), "keys_held.yaw_strong_r must be true while D held"):
		return

	# Проверка Space (recenter) и X (cut_throttle)
	_router._input(_make_key(KEY_D, false))
	_router._input(_make_key(KEY_SPACE, true))
	_router._input(_make_key(KEY_SPACE, false))
	_router._input(_make_key(KEY_X, true))
	_router._input(_make_key(KEY_X, false))
	_router._process(0.016)
	var snap_after_rec: Dictionary = _router.get_live_input_snapshot()
	var norm_after: Dictionary = snap_after_rec.get("axes_norm", {})
	if not _check(recenter_hits[0] == 1, "Space must emit kbm_recentered once"):
		return
	if not _check(is_equal_approx(float(norm_after.get("roll", 9.0)), 0.0) and is_equal_approx(float(norm_after.get("pitch", 9.0)), 0.0), "Space recenter must zero pitch and roll"):
		return
	if not _check(is_equal_approx(float(norm_after.get("throttle_unit", 9.0)), 0.0), "KEY_X cut_throttle must drop throttle_unit to 0.0"):
		return

	# ------------------------------------------------------------------
	# 2. Переключение пульт (Range) <-> KBM и совместимость has_device()
	# ------------------------------------------------------------------
	if not _check(not _router.has_device(), "has_device() must be false without pad even during KBM"):
		return
	_ss.set_calibration_range_dict({
		"thr_min": -0.6, "thr_center": 0.0, "thr_max": 0.8,
		"yaw_min": -0.5, "yaw_center": 0.1, "yaw_max": 0.9,
		"pit_min": -0.8, "pit_center": 0.0, "pit_max": 0.8,
		"rol_min": -0.7, "rol_center": 0.0, "rol_max": 0.9,
	}, false)
	_router.sync_settings(_ss)
	var pad_axes: Dictionary = {0: 0.9, 1: -0.6, 2: 0.9, 3: 0.0}
	_router.debug_axis_provider = func(_dev: int, ax: int) -> float:
		return float(pad_axes.get(ax, 0.0))
	if not _check(_router.has_device(), "has_device() must be true when debug_axis_provider is set"):
		return
	var pad_sample: Dictionary = _router.sample_flight_channels(0.016, false)
	if not _check(not bool(pad_sample.get("use_kbm", true)), "Active deflected pad must switch from KBM back to pad"):
		return
	if not _check(is_equal_approx(float(pad_sample.get("yaw", 0.0)), 1.0), "Asymmetric Range max 0.9 must normalize yaw to +1.0"):
		return
	if not _check(is_equal_approx(float(pad_sample.get("hud_roll", 0.0)), 1.0), "Asymmetric Range max 0.9 must normalize hud_roll to +1.0"):
		return

	_router.debug_axis_provider = Callable()
	_router.device_id = -1
	_router.set_live_preview_active(false)

	# ------------------------------------------------------------------
	# 3. Защита on_pause_resumed() от warp-прыжка мыши на 2 кадра
	# ------------------------------------------------------------------
	_router.set_flight_capture_override_for_test(true)
	_router.reset_kbm_state(false)
	_router._input(_make_mouse_motion(Vector2(80.0, 0.0)))
	_router.on_pause_resumed()
	# Два кадра после снятия паузы — движение мыши игнорируется
	_router._input(_make_mouse_motion(Vector2(150.0, -150.0)))
	_router._process(0.016)
	_router._input(_make_mouse_motion(Vector2(150.0, -150.0)))
	_router._process(0.016)
	var post_pause: Dictionary = _router.sample_flight_channels(0.016, false)
	if not _check(is_equal_approx(float(post_pause.get("hud_roll", 9.0)), 0.0) and is_equal_approx(float(post_pause.get("pitch", 9.0)), 0.0), "on_pause_resumed() must ignore warp jump for 2 frames"):
		return
	# На 3-й кадр мышь снова принимается
	_router._input(_make_mouse_motion(Vector2(100.0, 0.0)))
	var after_guard: Dictionary = _router.sample_flight_channels(0.016, false)
	if not _check(is_equal_approx(float(after_guard.get("hud_roll", 0.0)), 0.5), "Mouse motion must resume after 2 guard frames"):
		return

	# ------------------------------------------------------------------
	# 4. Живой PlayerDrone в арене: KbmSquareHud, армирование, Roll, без двойного sens, reset, Space
	# ------------------------------------------------------------------
	_router.reset_kbm_state(false)
	var arena_scene: PackedScene = load(GameRules.MAP_PATH)
	if not _check(arena_scene != null, "Failed to load MAP_PATH scene"):
		return
	var arena: Node = arena_scene.instantiate()
	root.add_child(arena)
	_nodes_to_free.append(arena)

	await process_frame
	await physics_frame
	await process_frame

	var drone: Node = arena.get_node_or_null("PlayerDrone")
	if not _check(drone != null, "PlayerDrone not found in arena"):
		return

	# Без событий KBM дрон не должен сам армироваться
	for _i in range(6):
		await physics_frame
	if not _check(not drone.arm_ready and not drone.is_armed, "Drone must stay disarmed before any KBM input"):
		return

	# KbmSquareHud виден на KBM и скрывается при отключении опции или при активном пульте
	await process_frame
	var sq_hud: Control = drone.get_node_or_null("HUD/KbmSquareHud") as Control
	if not _check(sq_hud != null, "HUD/KbmSquareHud must exist"):
		return
	if not _check(sq_hud.visible, "KbmSquareHud must be visible when KBM is active and show_square_hud=true"):
		return

	_ss.kbm_show_square_hud = false
	_ss.kbm_settings_changed.emit()
	await process_frame
	if not _check(not sq_hud.visible, "KbmSquareHud must hide when kbm_show_square_hud=false"):
		return
	_ss.kbm_show_square_hud = true
	_ss.kbm_settings_changed.emit()
	await process_frame
	if not _check(sq_hud.visible, "KbmSquareHud must reappear when kbm_show_square_hud=true"):
		return

	# События KBM: движение мыши вправо (+100px => +0.5 roll) и колесо вверх (+4 щелчка => 0.40 газа)
	var start_basis: Basis = drone.transform.basis
	_router._input(_make_mouse_motion(Vector2(100.0, 0.0)))
	_router._input(_make_wheel(true, 4.0))
	await physics_frame
	await physics_frame
	if not _check(drone.is_armed, "Drone must arm after KBM wheel throttle >= ARM_HIGH"):
		return
	if not _check(drone._hud_stick_rol > 0.4 and drone._dbg_rol < -0.4, "KBM right stick must give +hud_rol and -raw_rol for FlightModel"):
		return

	# Запомним изменение наклона вправо (локальный вектор UP дрона наклоняется в сторону локального RIGHT = start_basis.x)
	for _i in range(10):
		await physics_frame
	var right_dot: float = start_basis.x.dot(drone.transform.basis.y)
	if not _check(right_dot > 0.01, "Drone must bank RIGHT (start_basis.x.dot(basis.y) > 0, got %.4f)" % right_dot):
		return
	var rate_sens1: float = drone.flight_model.current_roll_rate

	# Проверяем отсутствие двойного умножения чувствительности поверх RateMath:
	# kbm_sens_roll = 3.0 не должен умножать угловую скорость на 3 в drone.gd
	drone.reset_drone()
	_ss.kbm_sens_roll = 3.0
	_ss.kbm_settings_changed.emit()
	_router._input(_make_mouse_motion(Vector2(100.0, 0.0)))
	_router._input(_make_wheel(true, 4.0))
	for _i in range(12):
		await physics_frame
	var rate_sens3: float = drone.flight_model.current_roll_rate
	if not _check(absf(rate_sens3 - rate_sens1) < 5.0, "kbm_sens_roll must NOT double-multiply RateMath output (got %.2f vs %.2f)" % [rate_sens3, rate_sens1]):
		return

	# Переключение на пульт (отклонение стика) скрывает KbmSquareHud
	_router.debug_axis_provider = func(_dev: int, ax: int) -> float:
		if ax == drone.axis_throttle:
			return -1.0
		if ax == drone.axis_roll:
			return 0.5
		return 0.0
	await physics_frame
	await process_frame
	if not _check(not sq_hud.visible, "KbmSquareHud must hide when pad is active"):
		return
	_router.debug_axis_provider = Callable()

	# reset_drone() сбрасывает KBM стик/газ и флаги армирования
	drone.reset_drone()
	await physics_frame
	await physics_frame
	if not _check(not drone.is_armed and not drone.arm_ready and is_equal_approx(drone.current_throttle, 0.0), "reset_drone() must reset KBM state and arming (armed=%s ready=%s thr=%.3f)" % [str(drone.is_armed), str(drone.arm_ready), drone.current_throttle]):
		return

	# Контекст Space: в реплее KBM заблокирован, в полёте Space центрирует мышь
	_router._input(_make_mouse_motion(Vector2(120.0, 0.0)))
	await physics_frame
	await physics_frame
	var pre_replay_roll: float = drone._hud_stick_rol
	if not _check(pre_replay_roll > 0.4, "Precondition: mouse should be deflected before replay check"):
		return
	drone.mod_replay._replay_start(true, -1, "TEST", 5.0)
	if not _check(drone.mod_replay._replay_active, "Precondition: _replay_start must activate replay"):
		return
	await physics_frame
	await physics_frame
	_router._input(_make_key(KEY_SPACE, true))
	_router._input(_make_key(KEY_SPACE, false))
	if not _check(_router.get_kbm_mouse_norm().x > 0.4, "Space during active replay must NOT recenter KBM mouse (x=%.3f blocked=%s replay=%s)" % [_router.get_kbm_mouse_norm().x, str(_router._kbm_capture_blocked), str(drone.mod_replay._replay_active)]):
		return
	drone.mod_replay._replay_stop()
	await physics_frame
	await physics_frame
	# После выхода из блокировки (реплей/пауза) on_pause_resumed сбрасывает мышь; отклоним снова и проверим Space в полёте
	await process_frame
	await process_frame
	_router._input(_make_mouse_motion(Vector2(120.0, 0.0)))
	await physics_frame
	await physics_frame
	if not _check(_router.get_kbm_mouse_norm().x > 0.4, "Mouse must deflect again in active flight"):
		return
	_router._input(_make_key(KEY_SPACE, true))
	_router._input(_make_key(KEY_SPACE, false))
	await physics_frame
	await physics_frame
	if not _check(is_equal_approx(_router.get_kbm_mouse_norm().x, 0.0), "Space in active flight must recenter KBM mouse"):
		return

	_cleanup()
	print("✓ test_p5_stage2_router_and_drone_kbm.gd PASSED")
	quit(0)
