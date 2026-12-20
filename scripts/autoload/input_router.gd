extends Node
# InputRouter: единый конвейер ввода (FPV-пульт / геймпад / клавомышь + Live Input API).

signal device_changed(device_id: int)
signal kbm_recentered()

const AxisNormalizerScript = preload("res://scripts/input/axis_normalizer.gd")
const KbmVirtualControllerScript = preload("res://scripts/input/kbm_virtual_controller.gd")

const IGNORED_NAME_PARTS: PackedStringArray = ["keyboard", "mouse", "touchpad", "consumer control"]
const ACTIVITY_THRESHOLD: float = 0.25
const RECENTER_FLASH_DURATION: float = 0.25
const PAUSE_MOTION_IGNORE_FRAMES: int = 2
const GAMEPAD_NAME_HINTS: PackedStringArray = [
	"xbox", "xinput", "playstation", "dualshock", "dualsense", "ps4", "ps5",
	"switch", "nintendo", "pro controller", "gamepad", "logitech", "8bitdo", "stadia"
]

var device_id: int = -1            # -1 = нет пульта
var debug_axis_provider: Callable = Callable()  # тестовый хук: func(device, axis) -> float
var live_preview_active: bool = false

var _last_active_id: int = -1
var _scan_timer: float = 0.0
var _settings_ref: Node = null

var _kbm: KbmVirtualControllerScript = KbmVirtualControllerScript.new()

# Кэш калибровки (примитивы, без аллокаций в физике)
var _axis_thr: int = 1
var _inv_thr: bool = true
var _thr_half_range: bool = OS.get_name() == "Linux"
var _axis_yaw: int = 0
var _inv_yaw: bool = false
var _axis_pit: int = 3
var _inv_pit: bool = true
var _axis_rol: int = 2
var _inv_rol: bool = true
var _stick_mode: int = 2
var _active_device_tab: int = 0
var _calibrated: bool = false
var _calibrated_guid: String = ""
var _gamepad_direct_mode: bool = true

var _range_thr_min: float = -1.0
var _range_thr_center: float = 0.0
var _range_thr_max: float = 1.0
var _range_yaw_min: float = -1.0
var _range_yaw_center: float = 0.0
var _range_yaw_max: float = 1.0
var _range_pit_min: float = -1.0
var _range_pit_center: float = 0.0
var _range_pit_max: float = 1.0
var _range_rol_min: float = -1.0
var _range_rol_center: float = 0.0
var _range_rol_max: float = 1.0

# Кэш настроек KBM и переназначаемых клавиш полёта
var _kbm_enabled_mode: int = 0
var _kbm_show_square_hud: bool = true
var _kbm_mouse_deadzone: float = 0.02
var _key_recenter: int = KEY_SPACE
var _key_yaw_strong_l: int = KEY_S
var _key_yaw_strong_r: int = KEY_D
var _key_yaw_weak_l: int = KEY_A
var _key_yaw_weak_r: int = KEY_F
var _key_thr_up: int = KEY_W
var _key_thr_down: int = KEY_SHIFT
var _key_thr_cut: int = KEY_X

# Состояние активности KBM и защиты от скачков
var _kbm_capture_blocked: bool = false
var _headless_flight_capture_override: bool = false
var _last_input_is_kbm: bool = false
var _kbm_activity_seen: bool = false
var _kbm_low_throttle_seen: bool = false
var _kbm_recenter_flash: float = 0.0
var _kbm_ignore_motion_frames: int = 0
var _was_mouse_captured: bool = false
var _was_tree_paused: bool = false
var _physics_stepped_this_frame: bool = false

var _kbm_held_yaw_strong_l: bool = false
var _kbm_held_yaw_strong_r: bool = false
var _kbm_held_yaw_weak_l: bool = false
var _kbm_held_yaw_weak_r: bool = false
var _kbm_held_thr_up: bool = false
var _kbm_held_thr_down: bool = false

# Переиспользуемый буфер выборки для _physics_process (без аллокаций на тик)
var _flight_sample: Dictionary = {
	"use_kbm": false,
	"has_pad": false,
	"throttle": -1.0,
	"throttle_unit": 0.0,
	"yaw": 0.0,
	"pitch": 0.0,
	"roll": 0.0,
	"hud_roll": 0.0,
	"kbm_can_arm": false,
	"kbm_low_throttle_seen": false,
	"mouse_norm": Vector2.ZERO,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Минимальная задержка ввода: не копить события пульта/мыши до конца кадра
	Input.use_accumulated_input = false
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	var ss: Node = get_node_or_null("/root/SettingsService")
	_connect_settings_signals(ss)
	sync_settings(ss)
	_refresh_device()
	_was_mouse_captured = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	_was_tree_paused = get_tree().paused if get_tree() != null else false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_kbm_held_keys()


func _connect_settings_signals(ss: Node) -> void:
	if ss == null or not is_instance_valid(ss):
		return
	_settings_ref = ss
	if ss.has_signal("calibration_changed") and not ss.calibration_changed.is_connected(_on_calibration_changed):
		ss.calibration_changed.connect(_on_calibration_changed)
	if ss.has_signal("kbm_settings_changed") and not ss.kbm_settings_changed.is_connected(_on_kbm_settings_changed):
		ss.kbm_settings_changed.connect(_on_kbm_settings_changed)


func _resolve_settings(ss_override: Node = null) -> Node:
	if ss_override != null and is_instance_valid(ss_override):
		_connect_settings_signals(ss_override)
		return ss_override
	if _settings_ref != null and is_instance_valid(_settings_ref):
		return _settings_ref
	if is_inside_tree():
		var ss: Node = get_node_or_null("/root/SettingsService")
		if ss != null:
			_connect_settings_signals(ss)
		return ss
	return null


func _on_calibration_changed() -> void:
	_sync_calibration_cache(_resolve_settings())
	_refresh_device()


func _on_kbm_settings_changed() -> void:
	_sync_kbm_cache(_resolve_settings())


## Синхронизирует кэш калибровки и KBM-настроек из SettingsService.
func sync_settings(ss_override: Node = null) -> void:
	var ss: Node = _resolve_settings(ss_override)
	_sync_calibration_cache(ss)
	_sync_kbm_cache(ss)


func _sync_calibration_cache(ss: Node) -> void:
	if ss == null or not is_instance_valid(ss):
		return
	if "axis_throttle" in ss: _axis_thr = int(ss.axis_throttle)
	if "inv_throttle" in ss: _inv_thr = bool(ss.inv_throttle)
	if "throttle_half_range" in ss: _thr_half_range = bool(ss.throttle_half_range)
	if "axis_yaw" in ss: _axis_yaw = int(ss.axis_yaw)
	if "inv_yaw" in ss: _inv_yaw = bool(ss.inv_yaw)
	if "axis_pitch" in ss: _axis_pit = int(ss.axis_pitch)
	if "inv_pitch" in ss: _inv_pit = bool(ss.inv_pitch)
	if "axis_roll" in ss: _axis_rol = int(ss.axis_roll)
	if "inv_roll" in ss: _inv_rol = bool(ss.inv_roll)
	if "stick_mode" in ss: _stick_mode = AxisNormalizerScript.clamp_mode(int(ss.stick_mode))
	if "active_device_tab" in ss: _active_device_tab = int(ss.active_device_tab)
	if "calibrated" in ss: _calibrated = bool(ss.calibrated)
	if "calibrated_guid" in ss: _calibrated_guid = str(ss.calibrated_guid)
	if "gamepad_direct_mode" in ss: _gamepad_direct_mode = bool(ss.gamepad_direct_mode)

	if "range_thr_min" in ss: _range_thr_min = float(ss.range_thr_min)
	if "range_thr_center" in ss: _range_thr_center = float(ss.range_thr_center)
	if "range_thr_max" in ss: _range_thr_max = float(ss.range_thr_max)
	if "range_yaw_min" in ss: _range_yaw_min = float(ss.range_yaw_min)
	if "range_yaw_center" in ss: _range_yaw_center = float(ss.range_yaw_center)
	if "range_yaw_max" in ss: _range_yaw_max = float(ss.range_yaw_max)
	if "range_pit_min" in ss: _range_pit_min = float(ss.range_pit_min)
	if "range_pit_center" in ss: _range_pit_center = float(ss.range_pit_center)
	if "range_pit_max" in ss: _range_pit_max = float(ss.range_pit_max)
	if "range_rol_min" in ss: _range_rol_min = float(ss.range_rol_min)
	if "range_rol_center" in ss: _range_rol_center = float(ss.range_rol_center)
	if "range_rol_max" in ss: _range_rol_max = float(ss.range_rol_max)


func _sync_kbm_cache(ss: Node) -> void:
	if ss == null or not is_instance_valid(ss):
		return
	if "kbm_enabled_mode" in ss: _kbm_enabled_mode = clampi(int(ss.kbm_enabled_mode), 0, 2)
	if "kbm_show_square_hud" in ss: _kbm_show_square_hud = bool(ss.kbm_show_square_hud)
	if "kbm_mouse_deadzone" in ss: _kbm_mouse_deadzone = clampf(float(ss.kbm_mouse_deadzone), 0.0, 0.25)

	if "kbm_flight_bindings" in ss and ss.kbm_flight_bindings is Dictionary:
		var fb: Dictionary = ss.kbm_flight_bindings
		_key_recenter = int(fb.get("recenter", KEY_SPACE))
		_key_yaw_strong_l = int(fb.get("yaw_strong_l", KEY_S))
		_key_yaw_strong_r = int(fb.get("yaw_strong_r", KEY_D))
		_key_yaw_weak_l = int(fb.get("yaw_weak_l", KEY_A))
		_key_yaw_weak_r = int(fb.get("yaw_weak_r", KEY_F))
		_key_thr_up = int(fb.get("thr_up", KEY_W))
		_key_thr_down = int(fb.get("thr_down", KEY_SHIFT))
		_key_thr_cut = int(fb.get("thr_cut", KEY_X))

	var cfg: Dictionary = {}
	if "kbm_preset" in ss: cfg["preset"] = int(ss.kbm_preset)
	if "kbm_square_size_cm" in ss: cfg["square_size_cm"] = float(ss.kbm_square_size_cm)
	if "kbm_mouse_dpi" in ss: cfg["mouse_dpi"] = int(ss.kbm_mouse_dpi)
	if "kbm_square_calibrated_px" in ss: cfg["square_calibrated_px"] = float(ss.kbm_square_calibrated_px)
	if "kbm_mouse_deadzone" in ss: cfg["mouse_deadzone"] = float(ss.kbm_mouse_deadzone)
	if "kbm_mouse_sens" in ss: cfg["mouse_sens"] = float(ss.kbm_mouse_sens)
	if "kbm_mouse_sens_x" in ss: cfg["mouse_sens_x"] = float(ss.kbm_mouse_sens_x)
	if "kbm_mouse_sens_y" in ss: cfg["mouse_sens_y"] = float(ss.kbm_mouse_sens_y)
	if "kbm_auto_center" in ss: cfg["auto_center"] = float(ss.kbm_auto_center)
	if "kbm_yaw_strong" in ss: cfg["yaw_strong"] = float(ss.kbm_yaw_strong)
	if "kbm_yaw_weak" in ss: cfg["yaw_weak"] = float(ss.kbm_yaw_weak)
	if "kbm_yaw_ramp_speed" in ss: cfg["yaw_ramp_speed"] = float(ss.kbm_yaw_ramp_speed)
	if "kbm_wheel_steps_full" in ss: cfg["wheel_steps_full"] = int(ss.kbm_wheel_steps_full)
	if "kbm_throttle_smooth_ms" in ss: cfg["throttle_smooth_ms"] = float(ss.kbm_throttle_smooth_ms)
	if "kbm_invert_pitch" in ss: cfg["invert_pitch"] = bool(ss.kbm_invert_pitch)
	if "kbm_invert_roll" in ss: cfg["invert_roll"] = bool(ss.kbm_invert_roll)
	if "kbm_invert_yaw" in ss: cfg["invert_yaw"] = bool(ss.kbm_invert_yaw)
	if "kbm_invert_throttle" in ss: cfg["invert_throttle"] = bool(ss.kbm_invert_throttle)
	if "kbm_axis_scheme" in ss: cfg["axis_scheme"] = int(ss.kbm_axis_scheme)
	if "kbm_sens_roll" in ss: cfg["sens_roll"] = float(ss.kbm_sens_roll)
	if "kbm_sens_pitch" in ss: cfg["sens_pitch"] = float(ss.kbm_sens_pitch)
	if "kbm_sens_yaw" in ss: cfg["sens_yaw"] = float(ss.kbm_sens_yaw)
	if "kbm_sens_throttle" in ss: cfg["sens_throttle"] = float(ss.kbm_sens_throttle)
	_kbm.configure(cfg)


## Обновляет маппинг осей пульта напрямую (без аллокаций, для синхронизации с полями дрона).
func set_pad_axis_mapping(thr_ax: int, thr_inv: bool, thr_half: bool, yaw_ax: int, yaw_inv: bool, pit_ax: int, pit_inv: bool, rol_ax: int, rol_inv: bool) -> void:
	_axis_thr = thr_ax
	_inv_thr = thr_inv
	_thr_half_range = thr_half
	_axis_yaw = yaw_ax
	_inv_yaw = yaw_inv
	_axis_pit = pit_ax
	_inv_pit = pit_inv
	_axis_rol = rol_ax
	_inv_rol = rol_inv


func set_live_preview_active(active: bool) -> void:
	if live_preview_active == active:
		return
	live_preview_active = active
	_clear_kbm_held_keys()
	if not active:
		_kbm.recenter_mouse()


func set_kbm_capture_blocked(blocked: bool) -> void:
	if _kbm_capture_blocked == blocked:
		return
	_kbm_capture_blocked = blocked
	if blocked:
		_clear_kbm_held_keys()


func set_flight_capture_override_for_test(enabled: bool) -> void:
	_headless_flight_capture_override = enabled


func prefer_pad_source() -> void:
	_last_input_is_kbm = false


func get_kbm_mouse_norm() -> Vector2:
	return _kbm._last_mouse_norm


func recenter_kbm_mouse() -> void:
	_kbm.recenter_mouse()
	_kbm_recenter_flash = RECENTER_FLASH_DURATION
	kbm_recentered.emit()


func reset_kbm_state(keep_throttle: bool = false) -> void:
	_clear_kbm_held_keys()
	_kbm.reset_state(keep_throttle)
	_kbm_recenter_flash = 0.0
	if not keep_throttle:
		_kbm_activity_seen = false
		_kbm_low_throttle_seen = false


func on_pause_resumed() -> void:
	_clear_kbm_held_keys()
	_kbm.recenter_mouse()
	_kbm_ignore_motion_frames = PAUSE_MOTION_IGNORE_FRAMES


func _clear_kbm_held_keys() -> void:
	_kbm_held_yaw_strong_l = false
	_kbm_held_yaw_strong_r = false
	_kbm_held_yaw_weak_l = false
	_kbm_held_yaw_weak_r = false
	_kbm_held_thr_up = false
	_kbm_held_thr_down = false
	_kbm.set_yaw_keys(false, false, false, false)
	_kbm.set_throttle_keys(false, false)


func _process(delta: float) -> void:
	var is_captured: bool = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var is_paused_now: bool = get_tree().paused if get_tree() != null else false
	if (is_captured and not _was_mouse_captured) or (_was_tree_paused and not is_paused_now):
		on_pause_resumed()
	_was_mouse_captured = is_captured
	_was_tree_paused = is_paused_now

	if _kbm_ignore_motion_frames > 0:
		_kbm_ignore_motion_frames -= 1
	if _kbm_recenter_flash > 0.0:
		_kbm_recenter_flash = maxf(0.0, _kbm_recenter_flash - delta)

	if live_preview_active and not _physics_stepped_this_frame:
		_kbm.step(delta)
	_physics_stepped_this_frame = false

	if device_id != -1:
		return
	_scan_timer += delta
	if _scan_timer < 0.4:
		return
	_scan_timer = 0.0
	_refresh_device()


func _is_text_input_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focus_owner: Control = vp.gui_get_focus_owner()
	return focus_owner != null and focus_owner.is_visible_in_tree() and (focus_owner is LineEdit or focus_owner is TextEdit)


func _can_accept_kbm_event() -> bool:
	if _is_text_input_focused():
		return false
	if live_preview_active:
		return true
	if _kbm_enabled_mode == 2:
		return false
	if _kbm_capture_blocked:
		return false
	if get_tree() != null and get_tree().paused:
		return false
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _headless_flight_capture_override


func _mark_kbm_activity() -> void:
	_last_input_is_kbm = true
	_kbm_activity_seen = true
	if _kbm._throttle_current <= 0.15:
		_kbm_low_throttle_seen = true


func _matches_key(ke: InputEventKey, code: int) -> bool:
	return code > 0 and (ke.keycode == code or ke.physical_keycode == code)


func _input(event: InputEvent) -> void:
	# События приходят только при изменении значения, поэтому покоящийся газ (-1.0)
	# устройство «активным» не делает.
	if event is InputEventJoypadMotion and absf(event.axis_value) >= ACTIVITY_THRESHOLD:
		_last_input_is_kbm = false
		_note_activity(event.device)
		return
	elif event is InputEventJoypadButton and event.pressed:
		_last_input_is_kbm = false
		_note_activity(event.device)
		return

	if not _can_accept_kbm_event():
		return

	if event is InputEventMouseMotion:
		if _kbm_ignore_motion_frames > 0:
			return
		var mm := event as InputEventMouseMotion
		var rel: Vector2 = mm.screen_relative if mm.screen_relative != Vector2.ZERO else mm.relative
		if rel != Vector2.ZERO:
			_kbm.feed_mouse_motion(rel)
			_mark_kbm_activity()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _kbm._throttle_current <= 0.15:
				_kbm_low_throttle_seen = true
			var dir: int = 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			var factor: float = mb.factor if mb.factor > 0.0 else 1.0
			_kbm.feed_wheel(dir, factor)
			_mark_kbm_activity()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.echo:
			return
		var matched: bool = false
		var pressed: bool = ke.pressed
		if _matches_key(ke, _key_yaw_strong_l):
			_kbm_held_yaw_strong_l = pressed
			matched = true
		if _matches_key(ke, _key_yaw_strong_r):
			_kbm_held_yaw_strong_r = pressed
			matched = true
		if _matches_key(ke, _key_yaw_weak_l):
			_kbm_held_yaw_weak_l = pressed
			matched = true
		if _matches_key(ke, _key_yaw_weak_r):
			_kbm_held_yaw_weak_r = pressed
			matched = true
		if matched:
			_kbm.set_yaw_keys(_kbm_held_yaw_strong_l, _kbm_held_yaw_strong_r, _kbm_held_yaw_weak_l, _kbm_held_yaw_weak_r)

		var thr_matched: bool = false
		if _matches_key(ke, _key_thr_up):
			_kbm_held_thr_up = pressed
			thr_matched = true
		if _matches_key(ke, _key_thr_down):
			_kbm_held_thr_down = pressed
			thr_matched = true
		if thr_matched:
			if pressed and _kbm._throttle_current <= 0.15:
				_kbm_low_throttle_seen = true
			_kbm.set_throttle_keys(_kbm_held_thr_up, _kbm_held_thr_down)
			matched = true

		if pressed and _matches_key(ke, _key_thr_cut):
			_kbm.cut_throttle()
			_kbm_low_throttle_seen = true
			matched = true

		if pressed and _matches_key(ke, _key_recenter):
			recenter_kbm_mouse()
			matched = true

		if pressed and matched:
			_mark_kbm_activity()


func _note_activity(id: int) -> void:
	if id == _last_active_id or not (id in _candidates()):
		return
	_last_active_id = id
	_refresh_device()


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	var gl := get_node_or_null("/root/GameLog")
	if gl and gl.is_active(&"INPUT", 1):
		gl.info(&"INPUT", "joy_connection_changed", {
			"id": id,
			"connected": connected,
			"name": Input.get_joy_name(id),
		})
	_refresh_device()


func _candidates() -> Array[int]:
	var res: Array[int] = []
	for id in Input.get_connected_joypads():
		var n: String = Input.get_joy_name(id).to_lower()
		var skip := false
		for part in IGNORED_NAME_PARTS:
			if n.contains(part):
				skip = true
				break
		if not skip:
			res.append(id)
	return res


func _saved_guid() -> String:
	var ss := _resolve_settings()
	return str(ss.device_guid) if ss and "device_guid" in ss else ""


func _refresh_device() -> void:
	var cands := _candidates()
	var chosen := -1
	var guid := _saved_guid()
	if guid != "":
		for id in cands:
			if Input.get_joy_guid(id) == guid:
				chosen = id
				break
	if chosen == -1 and _last_active_id in cands:
		chosen = _last_active_id
	if chosen == -1 and cands.size() > 0:
		chosen = cands[0]
	if chosen != device_id:
		var prev_id: int = device_id
		device_id = chosen
		if device_id != -1:
			_last_input_is_kbm = false
		print("[InputRouter] устройство: id=%d name='%s' guid=%s" % [device_id, get_device_name(), get_device_guid()])
		var gl := get_node_or_null("/root/GameLog")
		if gl:
			var dev_data := {
				"prev_id": prev_id,
				"device_id": device_id,
				"name": get_device_name(),
				"guid": get_device_guid(),
			}
			if device_id == -1 and prev_id != -1:
				gl.warn(&"INPUT", "device_disconnected", dev_data)
			elif gl.is_active(&"INPUT", 1):
				gl.info(&"INPUT", "device_changed", dev_data)
		device_changed.emit(device_id)


func has_device() -> bool:
	if debug_axis_provider.is_valid():
		return true
	return device_id != -1


func get_axis(axis_idx: int) -> float:
	if debug_axis_provider.is_valid():
		return float(debug_axis_provider.call(device_id, axis_idx))
	if not has_device():
		return 0.0
	return Input.get_joy_axis(device_id, axis_idx)


func get_device_name() -> String:
	return Input.get_joy_name(device_id) if device_id != -1 else ""


func get_device_guid() -> String:
	return Input.get_joy_guid(device_id) if device_id != -1 else ""


func is_using_kbm(kbd_debug: bool = false) -> bool:
	if _kbm_enabled_mode == 1:
		return true
	if _kbm_enabled_mode == 2:
		return (not has_device()) and kbd_debug
	return (not has_device()) or _last_input_is_kbm or kbd_debug


func _detect_pad_device_type() -> String:
	if not has_device():
		return "none"
	if debug_axis_provider.is_valid() and device_id == -1:
		return "gamepad" if _active_device_tab == 1 else "fpv"
	if device_id != -1:
		var lower_name: String = Input.get_joy_name(device_id).to_lower()
		for hint: String in GAMEPAD_NAME_HINTS:
			if lower_name.contains(hint):
				return "gamepad"
		if Input.is_joy_known(device_id):
			return "gamepad"
	return "gamepad" if _active_device_tab == 1 else "fpv"


## Единый метод чтения нормализованных каналов управления для _physics_process дрона.
func sample_flight_channels(delta: float, kbd_debug: bool = false) -> Dictionary:
	_physics_stepped_this_frame = true
	var has_pad: bool = has_device()

	var pad_thr: float = -1.0
	var pad_yaw: float = 0.0
	var pad_pit: float = 0.0
	var pad_rol: float = 0.0
	var pad_hud_rol: float = 0.0

	if has_pad:
		pad_thr = AxisNormalizerScript.normalize_throttle_axis(
			get_axis(_axis_thr), _range_thr_min, _range_thr_center, _range_thr_max, _inv_thr, _thr_half_range
		)
		pad_yaw = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_yaw), _range_yaw_min, _range_yaw_center, _range_yaw_max, _inv_yaw
		)
		pad_pit = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_pit), _range_pit_min, _range_pit_center, _range_pit_max, _inv_pit
		)
		pad_rol = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_rol), _range_rol_min, _range_rol_center, _range_rol_max, _inv_rol
		)
		pad_hud_rol = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_rol), _range_rol_min, _range_rol_center, _range_rol_max, false
		)
		if absf(pad_rol) > 0.15 or absf(pad_pit) > 0.15 or absf(pad_yaw) > 0.15 or pad_thr > -0.85:
			_last_input_is_kbm = false

	var use_kbm: bool = is_using_kbm(kbd_debug)
	var out_thr: float = pad_thr
	var out_thr_unit: float = AxisNormalizerScript.throttle_to_unit(pad_thr)
	var out_yaw: float = pad_yaw
	var out_pit: float = pad_pit
	var out_rol: float = pad_rol
	var out_hud_rol: float = pad_hud_rol
	var kbm_can_arm: bool = false

	if use_kbm:
		var kbm_ch: Dictionary = _kbm.step(delta)
		out_thr = float(kbm_ch.get("throttle", -1.0))
		out_thr_unit = AxisNormalizerScript.throttle_to_unit(out_thr)
		out_yaw = float(kbm_ch.get("yaw", 0.0))
		out_pit = float(kbm_ch.get("pitch", 0.0))
		var kbm_rol: float = float(kbm_ch.get("roll", 0.0))
		# В FlightModel.apply_acro_rotation +Z кренит влево, поэтому +roll вправо даём со знаком минус для физики,
		# а для HUD и визуальных стиков оставляем канонический знак (+1 = вправо).
		out_hud_rol = kbm_rol
		out_rol = -kbm_rol
		if _kbm_activity_seen and _kbm._throttle_current <= 0.15:
			_kbm_low_throttle_seen = true
		kbm_can_arm = (_kbm_enabled_mode == 1) or _kbm_activity_seen

	_flight_sample["use_kbm"] = use_kbm
	_flight_sample["has_pad"] = has_pad
	_flight_sample["throttle"] = out_thr
	_flight_sample["throttle_unit"] = out_thr_unit
	_flight_sample["yaw"] = out_yaw
	_flight_sample["pitch"] = out_pit
	_flight_sample["roll"] = out_rol
	_flight_sample["hud_roll"] = out_hud_rol
	_flight_sample["kbm_can_arm"] = kbm_can_arm
	_flight_sample["kbm_low_throttle_seen"] = _kbm_low_throttle_seen
	_flight_sample["mouse_norm"] = _kbm._last_mouse_norm
	return _flight_sample


## Единый снимок состояния ввода (Live Input API) для меню калибровки и будущих схем устройств П6.
func get_live_input_snapshot() -> Dictionary:
	var has_pad: bool = has_device()
	var use_kbm: bool = is_using_kbm(false)
	var active_source: String = "kbm" if use_kbm else ("pad" if has_pad else "none")
	var pad_type: String = _detect_pad_device_type()
	var device_type: String = "kbm" if active_source == "kbm" else (pad_type if active_source == "pad" else "none")

	var axes_raw: Array[float] = []
	axes_raw.resize(8)
	for i: int in range(8):
		axes_raw[i] = get_axis(i) if has_pad else 0.0

	var kbm_snap: Dictionary = _kbm.get_state_snapshot()
	var norm_thr: float = -1.0
	var norm_yaw: float = 0.0
	var norm_pit: float = 0.0
	var norm_rol: float = 0.0

	if active_source == "kbm":
		norm_thr = float(kbm_snap.get("throttle", -1.0))
		norm_yaw = float(kbm_snap.get("yaw", 0.0))
		norm_pit = float(kbm_snap.get("pitch", 0.0))
		norm_rol = float(kbm_snap.get("roll", 0.0))
	elif active_source == "pad":
		norm_thr = AxisNormalizerScript.normalize_throttle_axis(
			get_axis(_axis_thr), _range_thr_min, _range_thr_center, _range_thr_max, _inv_thr, _thr_half_range
		)
		norm_yaw = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_yaw), _range_yaw_min, _range_yaw_center, _range_yaw_max, _inv_yaw
		)
		norm_pit = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_pit), _range_pit_min, _range_pit_center, _range_pit_max, _inv_pit
		)
		norm_rol = AxisNormalizerScript.normalize_centered_axis(
			get_axis(_axis_rol), _range_rol_min, _range_rol_center, _range_rol_max, not _inv_rol
		)

	var sticks: Dictionary = AxisNormalizerScript.channels_to_sticks(_stick_mode, norm_thr, norm_yaw, norm_pit, norm_rol)
	var range_dict: Dictionary = {
		"thr_min": _range_thr_min, "thr_center": _range_thr_center, "thr_max": _range_thr_max,
		"yaw_min": _range_yaw_min, "yaw_center": _range_yaw_center, "yaw_max": _range_yaw_max,
		"pit_min": _range_pit_min, "pit_center": _range_pit_center, "pit_max": _range_pit_max,
		"rol_min": _range_rol_min, "rol_center": _range_rol_center, "rol_max": _range_rol_max,
	}
	var cur_guid: String = get_device_guid()
	var cal_status: Dictionary = AxisNormalizerScript.compute_calibration_status(_calibrated, _calibrated_guid, cur_guid, range_dict)

	return {
		"device_type": device_type,
		"active_source": active_source,
		"has_pad": has_pad,
		"device_id": device_id,
		"device_name": get_device_name(),
		"device_guid": cur_guid,
		"stick_mode": _stick_mode,
		"active_device_tab": _active_device_tab,
		"calibration_status": cal_status,
		"axes_raw": axes_raw,
		"axes_norm": {
			"throttle": norm_thr,
			"throttle_unit": AxisNormalizerScript.throttle_to_unit(norm_thr),
			"yaw": norm_yaw,
			"pitch": norm_pit,
			"roll": norm_rol,
		},
		"sticks": sticks,
		"kbm": {
			"preset": int(kbm_snap.get("preset", 0)),
			"square_side_px": float(kbm_snap.get("square_side_px", 314.96)),
			"mouse_pos_px": kbm_snap.get("mouse_pos_px", Vector2.ZERO),
			"mouse_norm": kbm_snap.get("mouse_norm", Vector2.ZERO),
			"throttle_unit": float(kbm_snap.get("throttle_unit", 0.0)),
			"throttle_target": float(kbm_snap.get("throttle_target", 0.0)),
			"show_square_hud": _kbm_show_square_hud,
			"recenter_flash_sec": _kbm_recenter_flash,
			"keys_held": {
				"yaw_strong_l": _kbm_held_yaw_strong_l,
				"yaw_strong_r": _kbm_held_yaw_strong_r,
				"yaw_weak_l": _kbm_held_yaw_weak_l,
				"yaw_weak_r": _kbm_held_yaw_weak_r,
				"thr_up": _kbm_held_thr_up,
				"thr_down": _kbm_held_thr_down,
			},
		},
	}
