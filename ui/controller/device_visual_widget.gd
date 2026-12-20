class_name DeviceVisualWidget
extends Control

## Виджет 3 живых схем устройств ввода (FPV-пульт / Геймпад / Клавиатура+Мышь).
## Работает в режиме 0-оверхед: не имеет _process(), рисуется по push-снапшотам с epsilon-фильтром.

const TAB_FPV := 0
const TAB_GAMEPAD := 1
const TAB_KBM := 2
const EPS := 0.002

const AxisNormalizerScript = preload("res://scripts/input/axis_normalizer.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const BIT_YAW_WEAK_L := 1 << 0
const BIT_YAW_STRONG_L := 1 << 1
const BIT_YAW_STRONG_R := 1 << 2
const BIT_YAW_WEAK_R := 1 << 3
const BIT_THR_UP := 1 << 4
const BIT_THR_DOWN := 1 << 5
const BIT_THR_CUT := 1 << 6
const BIT_RECENTER := 1 << 7

var active_device_tab: int = TAB_FPV
var stick_mode: int = AxisNormalizerScript.MODE_2
var deadzone: float = 0.08
var kbm_mouse_deadzone: float = 0.02
var has_pad: bool = false
var cal_code: int = AxisNormalizerScript.STATUS_NOT_CALIBRATED

var redraw_count: int = 0

var _left_stick: Vector2 = Vector2(0.0, -1.0)
var _right_stick: Vector2 = Vector2.ZERO
var _last_thr_norm: float = -1.0
var _last_yaw_norm: float = 0.0
var _last_pit_norm: float = 0.0
var _last_rol_norm: float = 0.0

var _mouse_norm: Vector2 = Vector2.ZERO
var _throttle_unit: float = 0.0
var _recenter_flash: float = 0.0
var _square_side_px: int = 315
var _keys_mask: int = 0

var _key_labels: Dictionary = {
	"recenter": "SPACE",
	"yaw_strong_l": "S",
	"yaw_strong_r": "D",
	"yaw_weak_l": "A",
	"yaw_weak_r": "F",
	"thr_up": "W",
	"thr_down": "SHIFT",
	"thr_cut": "X",
}

var _dirty_while_hidden: bool = false
var _layout_dirty: bool = true

# Кэшированная геометрия
var _body_rect: Rect2 = Rect2()
var _left_gimbal_center: Vector2 = Vector2.ZERO
var _right_gimbal_center: Vector2 = Vector2.ZERO
var _gimbal_radius: float = 40.0
var _kbm_keys_rect: Rect2 = Rect2()
var _kbm_sq_rect: Rect2 = Rect2()
var _kbm_thr_rect: Rect2 = Rect2()
var _kbm_key_rects: Dictionary = {}


func _init() -> void:
	set_process(false)
	set_process_input(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(360.0, 188.0)
	_sync_neutral_sticks()


func _ready() -> void:
	set_process(false)
	set_process_input(false)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	_recompute_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_dirty = true
		_recompute_layout()
		if is_inside_tree() and is_visible_in_tree() and size.x >= 10.0 and size.y >= 10.0:
			redraw_count += 1
			queue_redraw()


func _on_visibility_changed() -> void:
	set_process(false)
	if is_inside_tree() and is_visible_in_tree() and _dirty_while_hidden:
		_dirty_while_hidden = false
		if _layout_dirty:
			_recompute_layout()
		if size.x >= 10.0 and size.y >= 10.0:
			redraw_count += 1
			queue_redraw()


func _sync_neutral_sticks() -> void:
	var sticks: Dictionary = AxisNormalizerScript.channels_to_sticks(
		stick_mode, _last_thr_norm, _last_yaw_norm, _last_pit_norm, _last_rol_norm
	)
	_left_stick = sticks.get("left", Vector2.ZERO) as Vector2
	_right_stick = sticks.get("right", Vector2.ZERO) as Vector2


func set_device_tab(tab_idx: int) -> void:
	var next_tab: int = clampi(tab_idx, TAB_FPV, TAB_KBM)
	if next_tab == active_device_tab:
		return
	active_device_tab = next_tab
	_layout_dirty = true
	_recompute_layout()
	_request_redraw_if_visible()


func set_stick_mode(mode: int) -> void:
	var next_mode: int = AxisNormalizerScript.clamp_mode(mode)
	if next_mode == stick_mode:
		return
	stick_mode = next_mode
	_sync_neutral_sticks()
	_request_redraw_if_visible()


func set_deadzone(pad_dz: float, kbm_dz: float = -1.0) -> void:
	var next_pad_dz: float = clampf(pad_dz, 0.0, 0.45)
	var next_kbm_dz: float = kbm_mouse_deadzone if kbm_dz < 0.0 else clampf(kbm_dz, 0.0, 0.45)
	if absf(next_pad_dz - deadzone) <= 0.001 and absf(next_kbm_dz - kbm_mouse_deadzone) <= 0.001:
		return
	deadzone = next_pad_dz
	kbm_mouse_deadzone = next_kbm_dz
	_request_redraw_if_visible()


func set_key_bindings(bindings: Dictionary) -> void:
	var next_labels: Dictionary = {
		"recenter": _format_key_code(int(bindings.get("recenter", KEY_SPACE)), "SPACE"),
		"yaw_strong_l": _format_key_code(int(bindings.get("yaw_strong_l", KEY_S)), "S"),
		"yaw_strong_r": _format_key_code(int(bindings.get("yaw_strong_r", KEY_D)), "D"),
		"yaw_weak_l": _format_key_code(int(bindings.get("yaw_weak_l", KEY_A)), "A"),
		"yaw_weak_r": _format_key_code(int(bindings.get("yaw_weak_r", KEY_F)), "F"),
		"thr_up": _format_key_code(int(bindings.get("thr_up", KEY_W)), "W"),
		"thr_down": _format_key_code(int(bindings.get("thr_down", KEY_SHIFT)), "SHIFT"),
		"thr_cut": _format_key_code(int(bindings.get("thr_cut", KEY_X)), "X"),
	}
	var changed: bool = false
	for k: String in next_labels.keys():
		if str(_key_labels.get(k, "")) != str(next_labels[k]):
			changed = true
			break
	if not changed:
		return
	_key_labels = next_labels
	_request_redraw_if_visible()


func _format_key_code(code: int, fallback: String) -> String:
	if code <= 0:
		return fallback
	var s: String = OS.get_keycode_string(code).to_upper()
	if s.is_empty():
		return fallback
	match s:
		"SPACE":
			return "SPACE"
		"SHIFT":
			return "SHIFT"
		"CONTROL":
			return "CTRL"
		"ESCAPE":
			return "ESC"
		"BACKSPACE":
			return "BKSP"
	if s.length() > 6:
		return s.substr(0, 6)
	return s


func get_gimbal_axis_labels() -> Dictionary:
	var m: Dictionary = AxisNormalizerScript.get_mode_mapping(stick_mode)
	return {
		"left_x": _axis_short_name(str(m.get("left_x", "yaw"))),
		"left_y": _axis_short_name(str(m.get("left_y", "throttle"))),
		"right_x": _axis_short_name(str(m.get("right_x", "roll"))),
		"right_y": _axis_short_name(str(m.get("right_y", "pitch"))),
	}


func _axis_short_name(axis_key: String) -> String:
	match axis_key:
		"throttle":
			return "THR"
		"yaw":
			return "YAW"
		"pitch":
			return "PIT"
		"roll":
			return "ROL"
	return axis_key.to_upper()


func _axis_color(axis_short: String) -> Color:
	match axis_short:
		"THR":
			return UI.AXIS_THROTTLE
		"YAW":
			return UI.AXIS_YAW
		"PIT":
			return UI.AXIS_PITCH
		"ROL":
			return UI.AXIS_ROLL
	return UI.ACCENT_PRIMARY


func apply_snapshot(snap: Dictionary, extra_held_mask: int = 0) -> void:
	if snap.is_empty():
		return

	var next_has_pad: bool = bool(snap.get("has_pad", has_pad))
	var cal_v: Variant = snap.get("calibration_status", {})
	var next_cal_code: int = cal_code
	if cal_v is Dictionary:
		next_cal_code = int((cal_v as Dictionary).get("code", cal_code))

	var next_thr: float = _last_thr_norm
	var next_yaw: float = _last_yaw_norm
	var next_pit: float = _last_pit_norm
	var next_rol: float = _last_rol_norm
	var next_left: Vector2 = _left_stick
	var next_right: Vector2 = _right_stick

	var axes_v: Variant = snap.get("axes_norm", null)
	if axes_v is Dictionary:
		var axes: Dictionary = axes_v as Dictionary
		next_thr = clampf(float(axes.get("throttle", -1.0)), -1.0, 1.0)
		next_yaw = clampf(float(axes.get("yaw", 0.0)), -1.0, 1.0)
		next_pit = clampf(float(axes.get("pitch", 0.0)), -1.0, 1.0)
		next_rol = clampf(float(axes.get("roll", 0.0)), -1.0, 1.0)
		var mapped: Dictionary = AxisNormalizerScript.channels_to_sticks(
			stick_mode, next_thr, next_yaw, next_pit, next_rol
		)
		next_left = mapped.get("left", Vector2.ZERO) as Vector2
		next_right = mapped.get("right", Vector2.ZERO) as Vector2
	else:
		var sticks_v: Variant = snap.get("sticks", null)
		if sticks_v is Dictionary:
			var sticks_d: Dictionary = sticks_v as Dictionary
			var lv: Variant = sticks_d.get("left", Vector2.ZERO)
			var rv: Variant = sticks_d.get("right", Vector2.ZERO)
			if lv is Vector2:
				next_left = lv as Vector2
			if rv is Vector2:
				next_right = rv as Vector2

	var next_thr_unit: float = AxisNormalizerScript.throttle_to_unit(next_thr)
	var next_mouse: Vector2 = _mouse_norm
	var next_flash: float = 0.0
	var next_sq_px: int = _square_side_px
	var next_keys_mask: int = extra_held_mask

	var kbm_v: Variant = snap.get("kbm", null)
	if kbm_v is Dictionary:
		var kbm: Dictionary = kbm_v as Dictionary
		var mv: Variant = kbm.get("mouse_norm", Vector2.ZERO)
		if mv is Vector2:
			next_mouse = Vector2(
				clampf((mv as Vector2).x, -1.0, 1.0),
				clampf((mv as Vector2).y, -1.0, 1.0)
			)
		next_flash = maxf(0.0, float(kbm.get("recenter_flash_sec", 0.0)))
		if kbm.has("throttle_unit"):
			next_thr_unit = clampf(float(kbm.get("throttle_unit", next_thr_unit)), 0.0, 1.0)
		next_sq_px = maxi(1, int(round(float(kbm.get("square_side_px", float(_square_side_px))))))
		var held_v: Variant = kbm.get("keys_held", null)
		if held_v is Dictionary:
			var held: Dictionary = held_v as Dictionary
			if bool(held.get("yaw_weak_l", false)):
				next_keys_mask |= BIT_YAW_WEAK_L
			if bool(held.get("yaw_strong_l", false)):
				next_keys_mask |= BIT_YAW_STRONG_L
			if bool(held.get("yaw_strong_r", false)):
				next_keys_mask |= BIT_YAW_STRONG_R
			if bool(held.get("yaw_weak_r", false)):
				next_keys_mask |= BIT_YAW_WEAK_R
			if bool(held.get("thr_up", false)):
				next_keys_mask |= BIT_THR_UP
			if bool(held.get("thr_down", false)):
				next_keys_mask |= BIT_THR_DOWN
			if bool(held.get("thr_cut", false)):
				next_keys_mask |= BIT_THR_CUT
			if bool(held.get("recenter", false)):
				next_keys_mask |= BIT_RECENTER
		if next_flash > 0.0:
			next_keys_mask |= BIT_RECENTER

	var flash_changed: bool = (
		(next_flash > 0.0 and _recenter_flash <= 0.0)
		or (next_flash <= 0.0 and _recenter_flash > 0.0)
		or (next_flash > 0.0 and absf(next_flash - _recenter_flash) > 0.03)
	)
	var sticks_changed: bool = (
		absf(next_left.x - _left_stick.x) > EPS
		or absf(next_left.y - _left_stick.y) > EPS
		or absf(next_right.x - _right_stick.x) > EPS
		or absf(next_right.y - _right_stick.y) > EPS
	)
	var kbm_changed: bool = (
		absf(next_mouse.x - _mouse_norm.x) > EPS
		or absf(next_mouse.y - _mouse_norm.y) > EPS
		or absf(next_thr_unit - _throttle_unit) > EPS
		or next_keys_mask != _keys_mask
		or next_sq_px != _square_side_px
		or flash_changed
	)
	var status_changed: bool = (next_has_pad != has_pad) or (next_cal_code != cal_code)

	var relevant_changed: bool = status_changed
	if active_device_tab == TAB_KBM:
		relevant_changed = relevant_changed or kbm_changed
	else:
		relevant_changed = relevant_changed or sticks_changed

	_last_thr_norm = next_thr
	_last_yaw_norm = next_yaw
	_last_pit_norm = next_pit
	_last_rol_norm = next_rol
	_left_stick = next_left
	_right_stick = next_right
	_mouse_norm = next_mouse
	_throttle_unit = next_thr_unit
	_recenter_flash = next_flash
	_square_side_px = next_sq_px
	_keys_mask = next_keys_mask
	has_pad = next_has_pad
	cal_code = next_cal_code

	if not relevant_changed:
		return
	_request_redraw_if_visible()


func _request_redraw_if_visible() -> void:
	if is_inside_tree() and not is_visible_in_tree():
		_dirty_while_hidden = true
		return
	if size.x < 10.0 or size.y < 10.0:
		return
	redraw_count += 1
	queue_redraw()


func _recompute_layout() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	_layout_dirty = false
	var pad_x: float = 12.0
	var pad_y: float = 10.0
	_body_rect = Rect2(pad_x, pad_y, maxf(10.0, size.x - pad_x * 2.0), maxf(10.0, size.y - pad_y * 2.0))

	if active_device_tab == TAB_FPV:
		var top_margin: float = 20.0
		var bot_margin: float = 18.0
		var avail_h: float = maxf(40.0, _body_rect.size.y - top_margin - bot_margin)
		_gimbal_radius = clampf(minf(_body_rect.size.x * 0.165, avail_h * 0.42), 28.0, 68.0)
		var cy: float = _body_rect.position.y + top_margin + avail_h * 0.52
		_left_gimbal_center = Vector2(_body_rect.position.x + _body_rect.size.x * 0.28, cy)
		_right_gimbal_center = Vector2(_body_rect.position.x + _body_rect.size.x * 0.72, cy)
	elif active_device_tab == TAB_GAMEPAD:
		var avail_h: float = maxf(40.0, _body_rect.size.y - 26.0)
		_gimbal_radius = clampf(minf(_body_rect.size.x * 0.145, avail_h * 0.36), 26.0, 56.0)
		var cy: float = _body_rect.position.y + _body_rect.size.y * 0.50
		_left_gimbal_center = Vector2(_body_rect.position.x + _body_rect.size.x * 0.30, cy)
		_right_gimbal_center = Vector2(_body_rect.position.x + _body_rect.size.x * 0.70, cy)
	else:
		var gap: float = 14.0
		var keys_w: float = maxf(140.0, (_body_rect.size.x - gap) * 0.58)
		var sq_area_w: float = maxf(100.0, _body_rect.size.x - gap - keys_w)
		_kbm_keys_rect = Rect2(_body_rect.position, Vector2(keys_w, _body_rect.size.y))
		var sq_side: float = clampf(minf(sq_area_w - 8.0, _body_rect.size.y - 24.0), 86.0, 152.0)
		var sq_x: float = _kbm_keys_rect.end.x + gap + (sq_area_w - sq_side) * 0.5
		var sq_y: float = _body_rect.position.y + maxf(4.0, (_body_rect.size.y - sq_side - 18.0) * 0.5)
		_kbm_sq_rect = Rect2(sq_x, sq_y, sq_side, sq_side)
		_recompute_kbm_key_rects()


func _recompute_kbm_key_rects() -> void:
	_kbm_key_rects.clear()
	var r: Rect2 = _kbm_keys_rect
	var thr_bar_w: float = 14.0
	var inner_x: float = r.position.x + thr_bar_w + 10.0
	var inner_w: float = maxf(100.0, r.size.x - thr_bar_w - 14.0)
	_kbm_thr_rect = Rect2(r.position.x + 2.0, r.position.y + 8.0, thr_bar_w, maxf(40.0, r.size.y - 16.0))

	var row_gap: float = 8.0
	var col_gap: float = 6.0
	var row_h: float = clampf((r.size.y - 16.0 - row_gap * 2.0) / 3.0, 32.0, 48.0)
	var y0: float = r.position.y + maxf(6.0, (r.size.y - (row_h * 3.0 + row_gap * 2.0)) * 0.5)

	# Ряд 1: Газ (W / SHIFT / X)
	var w3: float = (inner_w - col_gap * 2.0) / 3.0
	_kbm_key_rects["thr_up"] = Rect2(inner_x, y0, w3, row_h)
	_kbm_key_rects["thr_down"] = Rect2(inner_x + w3 + col_gap, y0, w3, row_h)
	_kbm_key_rects["thr_cut"] = Rect2(inner_x + (w3 + col_gap) * 2.0, y0, w3, row_h)

	# Ряд 2: ASDF Yaw
	var y1: float = y0 + row_h + row_gap
	var w4: float = (inner_w - col_gap * 3.0) / 4.0
	_kbm_key_rects["yaw_weak_l"] = Rect2(inner_x, y1, w4, row_h)
	_kbm_key_rects["yaw_strong_l"] = Rect2(inner_x + w4 + col_gap, y1, w4, row_h)
	_kbm_key_rects["yaw_strong_r"] = Rect2(inner_x + (w4 + col_gap) * 2.0, y1, w4, row_h)
	_kbm_key_rects["yaw_weak_r"] = Rect2(inner_x + (w4 + col_gap) * 3.0, y1, w4, row_h)

	# Ряд 3: SPACE Рецентр
	var y2: float = y1 + row_h + row_gap
	_kbm_key_rects["recenter"] = Rect2(inner_x, y2, inner_w, row_h)


func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	if _layout_dirty:
		_recompute_layout()

	match active_device_tab:
		TAB_FPV:
			_draw_fpv_radio()
		TAB_GAMEPAD:
			_draw_gamepad()
		_:
			_draw_kbm()


func _draw_fpv_radio() -> void:
	var font: Font = ThemeDB.fallback_font
	var b: Rect2 = _body_rect
	var shell_x: float = _left_gimbal_center.x - _gimbal_radius - 28.0
	var shell_right: float = _right_gimbal_center.x + _gimbal_radius + 28.0
	var shell_top: float = _left_gimbal_center.y - _gimbal_radius - 24.0
	var shell_bot: float = _left_gimbal_center.y + _gimbal_radius + 26.0
	shell_x = maxf(b.position.x + 2.0, shell_x)
	shell_right = minf(b.end.x - 2.0, shell_right)
	shell_top = maxf(b.position.y + 14.0, shell_top)
	shell_bot = minf(b.end.y - 2.0, shell_bot)

	var cut: float = 14.0
	var pts := PackedVector2Array([
		Vector2(shell_x + cut, shell_top),
		Vector2(shell_right - cut, shell_top),
		Vector2(shell_right, shell_top + cut),
		Vector2(shell_right, shell_bot - cut),
		Vector2(shell_right - cut, shell_bot),
		Vector2(shell_x + cut, shell_bot),
		Vector2(shell_x, shell_bot - cut),
		Vector2(shell_x, shell_top + cut),
	])
	draw_colored_polygon(pts, UI.BG_PANEL_ALT)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, UI.BORDER_DEFAULT, 2.0, true)

	# Антенна и плечевые тумблеры
	var cx: float = (shell_x + shell_right) * 0.5
	draw_line(Vector2(cx, shell_top), Vector2(cx, shell_top - 10.0), UI.BORDER_HOVER, 3.0, true)
	draw_line(Vector2(cx - 22.0, shell_top - 10.0), Vector2(cx + 22.0, shell_top - 10.0), UI.BORDER_HOVER, 3.0, true)
	draw_line(Vector2(shell_x + 26.0, shell_top), Vector2(shell_x + 20.0, shell_top - 8.0), UI.TEXT_SECONDARY, 2.5, true)
	draw_line(Vector2(shell_right - 26.0, shell_top), Vector2(shell_right - 20.0, shell_top - 8.0), UI.TEXT_SECONDARY, 2.5, true)

	# Центральный мини-индикатор Mode + статуса подключения
	var screen_w: float = 76.0
	var screen_h: float = 28.0
	var screen_rect := Rect2(cx - screen_w * 0.5, shell_top + 10.0, screen_w, screen_h)
	draw_rect(screen_rect, UI.BG_MAIN, true)
	draw_rect(screen_rect, UI.BORDER_DEFAULT, false, 1.5)
	var status_col: Color = UI.STATE_SUCCESS if (has_pad and cal_code == AxisNormalizerScript.STATUS_CALIBRATED) else (UI.STATE_WARNING if has_pad else UI.TEXT_SECONDARY)
	draw_circle(Vector2(screen_rect.position.x + 11.0, screen_rect.get_center().y), 4.0, status_col)
	draw_string(font, Vector2(screen_rect.position.x + 20.0, screen_rect.get_center().y + 4.0), "MODE %d" % stick_mode, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.TEXT_PRIMARY)

	var labels: Dictionary = get_gimbal_axis_labels()
	_draw_gimbal(_left_gimbal_center, _gimbal_radius, _left_stick, str(labels["left_x"]), str(labels["left_y"]), I18nScript.t("LEFT"))
	_draw_gimbal(_right_gimbal_center, _gimbal_radius, _right_stick, str(labels["right_x"]), str(labels["right_y"]), I18nScript.t("RIGHT"))


func _draw_gamepad() -> void:
	var font: Font = ThemeDB.fallback_font
	var b: Rect2 = _body_rect
	var cx: float = b.get_center().x
	var cy: float = _left_gimbal_center.y
	var half_w: float = minf(b.size.x * 0.44, (_right_gimbal_center.x - _left_gimbal_center.x) * 0.5 + _gimbal_radius + 46.0)
	var top_y: float = maxf(b.position.y + 8.0, cy - _gimbal_radius - 26.0)
	var bot_y: float = minf(b.end.y - 4.0, cy + _gimbal_radius + 30.0)

	# Силуэт геймпада с рукоятками
	var poly := PackedVector2Array([
		Vector2(cx - half_w * 0.72, top_y + 8.0),
		Vector2(cx - half_w * 0.40, top_y),
		Vector2(cx + half_w * 0.40, top_y),
		Vector2(cx + half_w * 0.72, top_y + 8.0),
		Vector2(cx + half_w * 0.96, cy - 4.0),
		Vector2(cx + half_w, bot_y - 10.0),
		Vector2(cx + half_w * 0.74, bot_y),
		Vector2(cx + half_w * 0.45, cy + _gimbal_radius * 0.85),
		Vector2(cx - half_w * 0.45, cy + _gimbal_radius * 0.85),
		Vector2(cx - half_w * 0.74, bot_y),
		Vector2(cx - half_w, bot_y - 10.0),
		Vector2(cx - half_w * 0.96, cy - 4.0),
	])
	draw_colored_polygon(poly, UI.BG_PANEL_ALT)
	var outline := poly.duplicate()
	outline.append(poly[0])
	draw_polyline(outline, UI.BORDER_DEFAULT, 2.0, true)

	# Бамперы L1/R1 и приглушённые D-pad / ABXY
	draw_line(Vector2(cx - half_w * 0.72, top_y + 2.0), Vector2(cx - half_w * 0.44, top_y - 3.0), UI.BORDER_HOVER, 3.0, true)
	draw_line(Vector2(cx + half_w * 0.44, top_y - 3.0), Vector2(cx + half_w * 0.72, top_y + 2.0), UI.BORDER_HOVER, 3.0, true)

	var dpad_c := Vector2(cx - half_w * 0.68, cy - 10.0)
	draw_rect(Rect2(dpad_c.x - 10.0, dpad_c.y - 3.0, 20.0, 6.0), UI.GHOST_DECOR, true)
	draw_rect(Rect2(dpad_c.x - 3.0, dpad_c.y - 10.0, 6.0, 20.0), UI.GHOST_DECOR, true)

	var abxy_c := Vector2(cx + half_w * 0.68, cy - 10.0)
	for ofs: Vector2 in [Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0)]:
		draw_circle(abxy_c + ofs, 3.2, UI.GHOST_DECOR)

	# Центральный индикатор
	var status_col: Color = UI.STATE_FREEZE if has_pad else UI.TEXT_SECONDARY
	draw_circle(Vector2(cx, top_y + 18.0), 4.0, status_col)
	draw_string(font, Vector2(cx - 26.0, top_y + 34.0), "MODE %d" % stick_mode, HORIZONTAL_ALIGNMENT_CENTER, 52.0, 10, UI.TEXT_SECONDARY)

	var labels: Dictionary = get_gimbal_axis_labels()
	_draw_gimbal(_left_gimbal_center, _gimbal_radius, _left_stick, str(labels["left_x"]), str(labels["left_y"]), "L")
	_draw_gimbal(_right_gimbal_center, _gimbal_radius, _right_stick, str(labels["right_x"]), str(labels["right_y"]), "R")


func _draw_gimbal(center: Vector2, radius: float, stick_val: Vector2, label_x: String, label_y: String, title: String) -> void:
	var font: Font = ThemeDB.fallback_font
	var col_x: Color = _axis_color(label_x)
	var col_y: Color = _axis_color(label_y)

	draw_circle(center, radius, UI.BG_MAIN)
	draw_arc(center, radius, 0.0, TAU, 48, UI.BORDER_DEFAULT, 2.0, true)

	# Пунктирные оси X/Y
	var step_len: float = maxf(6.0, radius * 0.16)
	var steps: int = int(radius / step_len)
	for i in range(1, steps):
		var d: float = float(i) * step_len
		draw_circle(center + Vector2(d, 0.0), 1.4, Color(col_x.r, col_x.g, col_x.b, 0.40))
		draw_circle(center - Vector2(d, 0.0), 1.4, Color(col_x.r, col_x.g, col_x.b, 0.40))
		draw_circle(center + Vector2(0.0, d), 1.4, Color(col_y.r, col_y.g, col_y.b, 0.40))
		draw_circle(center - Vector2(0.0, d), 1.4, Color(col_y.r, col_y.g, col_y.b, 0.40))

	# Кольцо мёртвой зоны (не рисуем на газе, если он вертикальная ось, но лёгкое центральное кольцо полезно)
	var dz_r: float = clampf(deadzone, 0.02, 0.45) * radius
	draw_arc(center, dz_r, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.16), 1.2, true)

	# Точка стика и вектор
	var clamped := stick_val
	if clamped.length() > 1.0:
		clamped = clamped.normalized()
	var pt := center + Vector2(clamped.x, -clamped.y) * (radius - 4.0)
	draw_line(center, pt, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.55), 2.0, true)
	draw_circle(pt, 9.0, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.28))
	draw_circle(pt, 5.5, UI.ACCENT_PRIMARY)
	draw_arc(pt, 5.5, 0.0, TAU, 20, UI.TEXT_PRIMARY, 1.4, true)

	# Подписи осей X и Y + заголовок стика
	draw_string(font, Vector2(center.x - 16.0, center.y - radius - 5.0), label_y, HORIZONTAL_ALIGNMENT_CENTER, 32.0, 11, col_y)
	draw_string(font, Vector2(center.x + radius + 5.0, center.y + 4.0), label_x, HORIZONTAL_ALIGNMENT_LEFT, 36.0, 11, col_x)
	draw_string(font, Vector2(center.x - 28.0, center.y + radius + 14.0), title, HORIZONTAL_ALIGNMENT_CENTER, 56.0, 10, UI.TEXT_SECONDARY)


func _draw_kbm() -> void:
	var font: Font = ThemeDB.fallback_font

	# 1. Вертикальная шкала газа слева
	var tr: Rect2 = _kbm_thr_rect
	draw_rect(tr, UI.BG_MAIN, true)
	draw_rect(tr, UI.BORDER_DEFAULT, false, 1.5)
	var fill_h: float = clampf(_throttle_unit, 0.0, 1.0) * maxf(0.0, tr.size.y - 2.0)
	if fill_h > 0.5:
		draw_rect(Rect2(tr.position.x + 1.0, tr.end.y - 1.0 - fill_h, tr.size.x - 2.0, fill_h), UI.AXIS_THROTTLE, true)

	# 2. Клавиши управления
	_draw_key_cap("thr_up", I18nScript.t("THR +"), UI.AXIS_THROTTLE, (_keys_mask & BIT_THR_UP) != 0)
	_draw_key_cap("thr_down", I18nScript.t("THR -"), UI.AXIS_THROTTLE, (_keys_mask & BIT_THR_DOWN) != 0)
	_draw_key_cap("thr_cut", I18nScript.t("THR 0%"), UI.STATE_DANGER, (_keys_mask & BIT_THR_CUT) != 0)

	_draw_key_cap("yaw_weak_l", "YAW-", UI.AXIS_YAW, (_keys_mask & BIT_YAW_WEAK_L) != 0)
	_draw_key_cap("yaw_strong_l", "YAW--", UI.AXIS_YAW, (_keys_mask & BIT_YAW_STRONG_L) != 0)
	_draw_key_cap("yaw_strong_r", "YAW++", UI.AXIS_YAW, (_keys_mask & BIT_YAW_STRONG_R) != 0)
	_draw_key_cap("yaw_weak_r", "YAW+", UI.AXIS_YAW, (_keys_mask & BIT_YAW_WEAK_R) != 0)

	_draw_key_cap("recenter", I18nScript.t("CENTER MOUSE"), UI.ACCENT_PRIMARY, (_keys_mask & BIT_RECENTER) != 0)

	# 3. Живой квадрат мыши (Roll / Pitch)
	var sq: Rect2 = _kbm_sq_rect
	var c: Vector2 = sq.get_center()
	draw_rect(sq, UI.BG_MAIN, true)
	draw_rect(sq, UI.ACCENT_PRIMARY if _recenter_flash > 0.0 else UI.BORDER_DEFAULT, false, 2.0)

	# Цветные оси Roll / Pitch
	draw_line(Vector2(sq.position.x + 6.0, c.y), Vector2(sq.end.x - 6.0, c.y), Color(UI.AXIS_ROLL.r, UI.AXIS_ROLL.g, UI.AXIS_ROLL.b, 0.35), 1.5)
	draw_line(Vector2(c.x, sq.position.y + 6.0), Vector2(c.x, sq.end.y - 6.0), Color(UI.AXIS_PITCH.r, UI.AXIS_PITCH.g, UI.AXIS_PITCH.b, 0.35), 1.5)

	# Мёртвая зона мыши
	var half_sq: float = maxf(8.0, minf(sq.size.x, sq.size.y) * 0.5 - 8.0)
	var dz_r: float = clampf(kbm_mouse_deadzone, 0.02, 0.4) * half_sq
	draw_arc(c, dz_r, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.22), 1.2, true)
	if _recenter_flash > 0.0:
		draw_arc(c, half_sq * 0.55, 0.0, TAU, 28, UI.ACCENT_PRIMARY, 2.0, true)

	# Вектор и точка мыши
	var pt := Vector2(
		c.x + clampf(_mouse_norm.x, -1.0, 1.0) * half_sq,
		c.y - clampf(_mouse_norm.y, -1.0, 1.0) * half_sq
	)
	draw_line(c, pt, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.6), 2.0, true)
	draw_circle(pt, 5.5, UI.ACCENT_PRIMARY)
	draw_arc(pt, 5.5, 0.0, TAU, 18, UI.TEXT_PRIMARY, 1.3, true)

	draw_string(font, Vector2(sq.position.x, sq.end.y + 14.0), "%d px | ROL / PIT" % _square_side_px, HORIZONTAL_ALIGNMENT_CENTER, sq.size.x, 10, UI.TEXT_SECONDARY)


func _draw_key_cap(action_id: String, sub_label: String, accent: Color, pressed: bool) -> void:
	var r_v: Variant = _kbm_key_rects.get(action_id, null)
	if not (r_v is Rect2):
		return
	var r: Rect2 = r_v as Rect2
	var font: Font = ThemeDB.fallback_font
	var key_txt: String = str(_key_labels.get(action_id, "?"))

	var bg: Color = UI.ACCENT_PRIMARY if pressed else UI.BG_PANEL_ALT
	var border: Color = UI.ACCENT_PRIMARY if pressed else Color(accent.r, accent.g, accent.b, 0.55)
	var main_col: Color = UI.TEXT_ON_ACCENT if pressed else UI.TEXT_PRIMARY
	var sub_col: Color = UI.TEXT_ON_ACCENT if pressed else accent

	draw_rect(r, bg, true)
	draw_rect(r, border, false, 2.0 if pressed else 1.5)
	draw_string(font, Vector2(r.position.x + 2.0, r.position.y + r.size.y * 0.46), key_txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 4.0, 12, main_col)
	draw_string(font, Vector2(r.position.x + 2.0, r.position.y + r.size.y * 0.84), sub_label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 4.0, 9, sub_col)
