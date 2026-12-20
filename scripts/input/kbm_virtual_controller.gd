class_name KbmVirtualController
extends RefCounted

## Чистая модель управления клавиатурой и мышью:
## - Пресет 0 (по умолчанию): воображаемый квадрат (см + DPI / калибровка px) без автовозврата + кнопка центра
## - 4-клавишный ASDF Yaw с быстрой автоцентровкой при отпускании
## - Газ на колёсике мыши (сглаженный по throttle_smooth_ms) + резервные клавиши + сброс в 0

const PRESET_SQUARE_ASDF: int = 0
const PRESET_VIRTUAL_STICK: int = 1
const PRESET_FPS_IMPULSE: int = 2

const CM_PER_INCH: float = 2.54
const MIN_SQUARE_PX: float = 40.0

var preset: int = PRESET_SQUARE_ASDF
var square_size_cm: float = 10.0
var mouse_dpi: int = 800
var square_calibrated_px: float = 0.0
var mouse_deadzone: float = 0.02

var mouse_sens: float = 1.0
var mouse_sens_x: float = 1.0
var mouse_sens_y: float = 1.0
var auto_center: float = 2.5

var yaw_strong: float = 1.0
var yaw_weak: float = 0.35
var yaw_ramp_speed: float = 20.0

var wheel_steps_full: int = 10
var throttle_smooth_ms: float = 35.0

var invert_pitch: bool = false
var invert_roll: bool = false
var invert_yaw: bool = false
var invert_throttle: bool = false

var axis_scheme: int = 0
var sens_roll: float = 1.0
var sens_pitch: float = 1.0
var sens_yaw: float = 1.0
var sens_throttle: float = 1.0

var _mouse_pos_px: Vector2 = Vector2.ZERO
var _fps_impulse_px: Vector2 = Vector2.ZERO
var _fps_stick: Vector2 = Vector2.ZERO

var _yaw_target: float = 0.0
var _yaw_current: float = 0.0
var _yaw_keys_state: Dictionary = {
	"strong_l": false,
	"strong_r": false,
	"weak_l": false,
	"weak_r": false,
}

var _throttle_target: float = 0.0
var _throttle_current: float = 0.0
var _thr_up_held: bool = false
var _thr_down_held: bool = false

var _last_mouse_norm: Vector2 = Vector2.ZERO
var _last_channels: Dictionary = {"throttle": -1.0, "yaw": 0.0, "pitch": 0.0, "roll": 0.0}


func configure(cfg: Dictionary) -> void:
	preset = clampi(int(cfg.get("preset", preset)), PRESET_SQUARE_ASDF, PRESET_FPS_IMPULSE)
	square_size_cm = clampf(float(cfg.get("square_size_cm", square_size_cm)), 2.0, 40.0)
	mouse_dpi = clampi(int(cfg.get("mouse_dpi", mouse_dpi)), 100, 25600)
	var raw_cal_px: float = float(cfg.get("square_calibrated_px", square_calibrated_px))
	square_calibrated_px = 0.0 if raw_cal_px <= 0.0 else clampf(raw_cal_px, MIN_SQUARE_PX, 10000.0)
	mouse_deadzone = clampf(float(cfg.get("mouse_deadzone", mouse_deadzone)), 0.0, 0.25)

	mouse_sens = clampf(float(cfg.get("mouse_sens", mouse_sens)), 0.1, 5.0)
	mouse_sens_x = clampf(float(cfg.get("mouse_sens_x", mouse_sens_x)), 0.1, 5.0)
	mouse_sens_y = clampf(float(cfg.get("mouse_sens_y", mouse_sens_y)), 0.1, 5.0)
	auto_center = clampf(float(cfg.get("auto_center", auto_center)), 0.0, 20.0)

	yaw_strong = clampf(float(cfg.get("yaw_strong", yaw_strong)), 0.1, 1.0)
	yaw_weak = clampf(float(cfg.get("yaw_weak", yaw_weak)), 0.05, 1.0)
	yaw_ramp_speed = clampf(float(cfg.get("yaw_ramp_speed", yaw_ramp_speed)), 1.0, 100.0)

	wheel_steps_full = clampi(int(cfg.get("wheel_steps_full", wheel_steps_full)), 2, 100)
	throttle_smooth_ms = clampf(float(cfg.get("throttle_smooth_ms", throttle_smooth_ms)), 0.0, 500.0)

	invert_pitch = bool(cfg.get("invert_pitch", invert_pitch))
	invert_roll = bool(cfg.get("invert_roll", invert_roll))
	invert_yaw = bool(cfg.get("invert_yaw", invert_yaw))
	invert_throttle = bool(cfg.get("invert_throttle", invert_throttle))

	axis_scheme = clampi(int(cfg.get("axis_scheme", axis_scheme)), 0, 2)
	sens_roll = clampf(float(cfg.get("sens_roll", sens_roll)), 0.1, 5.0)
	sens_pitch = clampf(float(cfg.get("sens_pitch", sens_pitch)), 0.1, 5.0)
	sens_yaw = clampf(float(cfg.get("sens_yaw", sens_yaw)), 0.1, 5.0)
	sens_throttle = clampf(float(cfg.get("sens_throttle", sens_throttle)), 0.1, 5.0)

	var half_side: float = get_square_side_px() * 0.5
	_mouse_pos_px.x = clampf(_mouse_pos_px.x, -half_side, half_side)
	_mouse_pos_px.y = clampf(_mouse_pos_px.y, -half_side, half_side)
	_recompute_yaw_target()


func get_square_side_px() -> float:
	if square_calibrated_px >= MIN_SQUARE_PX:
		return square_calibrated_px
	return maxf(MIN_SQUARE_PX, (square_size_cm / CM_PER_INCH) * float(mouse_dpi))


func feed_mouse_motion(relative: Vector2) -> void:
	var dx: float = relative.x * mouse_sens * mouse_sens_x
	var dy: float = -relative.y * mouse_sens * mouse_sens_y
	if preset == PRESET_FPS_IMPULSE:
		_fps_impulse_px += Vector2(dx, dy)
		return
	var half_side: float = get_square_side_px() * 0.5
	_mouse_pos_px.x = clampf(_mouse_pos_px.x + dx, -half_side, half_side)
	_mouse_pos_px.y = clampf(_mouse_pos_px.y + dy, -half_side, half_side)


func recenter_mouse() -> void:
	_mouse_pos_px = Vector2.ZERO
	_fps_impulse_px = Vector2.ZERO
	_fps_stick = Vector2.ZERO
	_last_mouse_norm = Vector2.ZERO


func set_yaw_keys(strong_l: bool, strong_r: bool, weak_l: bool, weak_r: bool) -> void:
	_yaw_keys_state["strong_l"] = strong_l
	_yaw_keys_state["strong_r"] = strong_r
	_yaw_keys_state["weak_l"] = weak_l
	_yaw_keys_state["weak_r"] = weak_r
	_recompute_yaw_target()


func _recompute_yaw_target() -> void:
	var left_mag: float = maxf(
		yaw_strong if bool(_yaw_keys_state.get("strong_l", false)) else 0.0,
		yaw_weak if bool(_yaw_keys_state.get("weak_l", false)) else 0.0
	)
	var right_mag: float = maxf(
		yaw_strong if bool(_yaw_keys_state.get("strong_r", false)) else 0.0,
		yaw_weak if bool(_yaw_keys_state.get("weak_r", false)) else 0.0
	)
	_yaw_target = clampf(right_mag - left_mag, -1.0, 1.0)


func feed_wheel(direction: int, factor: float = 1.0) -> void:
	if direction == 0:
		return
	var sign_dir: int = 1 if direction > 0 else -1
	var dir: int = -sign_dir if invert_throttle else sign_dir
	var step_val: float = (1.0 / float(maxi(2, wheel_steps_full))) * maxf(0.1, factor)
	_throttle_target = clampf(_throttle_target + float(dir) * step_val, 0.0, 1.0)


func set_throttle_keys(up_held: bool, down_held: bool) -> void:
	_thr_up_held = up_held
	_thr_down_held = down_held


func cut_throttle() -> void:
	_throttle_target = 0.0
	_throttle_current = 0.0


func reset_state(keep_throttle: bool = false) -> void:
	recenter_mouse()
	_yaw_target = 0.0
	_yaw_current = 0.0
	_yaw_keys_state["strong_l"] = false
	_yaw_keys_state["strong_r"] = false
	_yaw_keys_state["weak_l"] = false
	_yaw_keys_state["weak_r"] = false
	_thr_up_held = false
	_thr_down_held = false
	if not keep_throttle:
		cut_throttle()


func _apply_deadzone(v: float, dz: float) -> float:
	var d: float = clampf(dz, 0.0, 0.25)
	if d <= 0.0:
		return clampf(v, -1.0, 1.0)
	var mag: float = absf(v)
	if mag <= d:
		return 0.0
	return signf(v) * clampf((mag - d) / (1.0 - d), 0.0, 1.0)


func step(delta: float) -> Dictionary:
	var dt: float = maxf(0.0, delta)
	var half_side: float = maxf(1.0, get_square_side_px() * 0.5)
	var mouse_raw_norm: Vector2 = Vector2.ZERO

	if preset == PRESET_FPS_IMPULSE:
		var target_x: float = clampf((_fps_impulse_px.x * 0.0035) / maxf(dt, 0.001) * 0.05, -1.0, 1.0)
		var target_y: float = clampf((_fps_impulse_px.y * 0.0035) / maxf(dt, 0.001) * 0.05, -1.0, 1.0)
		_fps_stick.x = move_toward(_fps_stick.x, target_x, 35.0 * dt)
		_fps_stick.y = move_toward(_fps_stick.y, target_y, 35.0 * dt)
		_fps_impulse_px = Vector2.ZERO
		mouse_raw_norm = _fps_stick
	else:
		if preset == PRESET_VIRTUAL_STICK and auto_center > 0.0 and dt > 0.0:
			var return_px: float = auto_center * half_side * dt
			_mouse_pos_px.x = move_toward(_mouse_pos_px.x, 0.0, return_px)
			_mouse_pos_px.y = move_toward(_mouse_pos_px.y, 0.0, return_px)
		mouse_raw_norm = Vector2(
			clampf(_mouse_pos_px.x / half_side, -1.0, 1.0),
			clampf(_mouse_pos_px.y / half_side, -1.0, 1.0)
		)

	var mx: float = _apply_deadzone(mouse_raw_norm.x, mouse_deadzone)
	var my: float = _apply_deadzone(mouse_raw_norm.y, mouse_deadzone)
	_last_mouse_norm = Vector2(mx, my)

	if dt > 0.0:
		_yaw_current = move_toward(_yaw_current, _yaw_target, yaw_ramp_speed * dt)
	else:
		_yaw_current = _yaw_target

	if _thr_up_held != _thr_down_held and dt > 0.0:
		if _thr_up_held:
			_throttle_target = clampf(_throttle_target + 0.8 * sens_throttle * dt, 0.0, 1.0)
		else:
			_throttle_target = clampf(_throttle_target - 1.2 * sens_throttle * dt, 0.0, 1.0)

	if throttle_smooth_ms <= 0.5 or dt <= 0.0:
		_throttle_current = _throttle_target
	else:
		var tau: float = throttle_smooth_ms / 1000.0
		var alpha: float = 1.0 - exp(-dt / maxf(0.0001, tau))
		_throttle_current = lerpf(_throttle_current, _throttle_target, alpha)

	var out_thr: float = clampf(_throttle_current * 2.0 - 1.0, -1.0, 1.0)
	var out_pit: float = my
	var out_rol: float = mx
	var out_yaw: float = _yaw_current

	if axis_scheme == 1:
		out_yaw = mx
		out_rol = _yaw_current
	elif axis_scheme == 2:
		out_rol = clampf(mx * 0.85 + _yaw_current, -1.0, 1.0)
		out_yaw = clampf(mx * 0.55, -1.0, 1.0)

	if invert_pitch:
		out_pit = -out_pit
	if invert_roll:
		out_rol = -out_rol
	if invert_yaw:
		out_yaw = -out_yaw

	_last_channels = {
		"throttle": clampf(out_thr, -1.0, 1.0),
		"yaw": clampf(out_yaw, -1.0, 1.0),
		"pitch": clampf(out_pit, -1.0, 1.0),
		"roll": clampf(out_rol, -1.0, 1.0),
	}
	return _last_channels.duplicate()


func get_state_snapshot() -> Dictionary:
	return {
		"preset": preset,
		"square_side_px": get_square_side_px(),
		"mouse_pos_px": _mouse_pos_px,
		"mouse_norm": _last_mouse_norm,
		"throttle": float(_last_channels.get("throttle", -1.0)),
		"throttle_unit": clampf(_throttle_current, 0.0, 1.0),
		"throttle_target": clampf(_throttle_target, 0.0, 1.0),
		"yaw": float(_last_channels.get("yaw", 0.0)),
		"pitch": float(_last_channels.get("pitch", 0.0)),
		"roll": float(_last_channels.get("roll", 0.0)),
		"yaw_keys": _yaw_keys_state.duplicate(),
	}
