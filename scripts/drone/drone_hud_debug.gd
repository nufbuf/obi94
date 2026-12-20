extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

var d

var _kbd_debug_cache: int = -1
var _gpu_name: String = ""
var _render_method: String = ""
var _telemetry_timer: float = 0.0
const TELEMETRY_INTERVAL: float = 0.15  # обновлять тяжелые метрики ~6-7 раз в секунду
var _cached_input_router: Node = null
var _cached_fps_counter: Node = null

var _system_hint_label: Label = null
var _system_info_panel: Control = null
var _fps_line_label: Label = null
var _phys_line_label: Label = null
var _latency_warn_label: Label = null

const UI_THEME = preload("res://ui/theme/ui_theme.tres")

var _speed_plate: Control = null
var _speed_value_lbl: Label = null
var _speed_scale_ctrl: Control = null
var _last_speed_kmh: int = -1
var _last_scale_speed_kmh: float = -1.0
var _current_speed_kmh_f: float = 0.0
var detailed_mode: bool = false
var simple_flight_mode: bool = false

var _stick_hud_panel: Control = null
var _stick_hud_root: Control = null
var _stick_left_dot: Control = null
var _stick_right_dot: Control = null
var _stick_left_dot_inner: Control = null
var _stick_right_dot_inner: Control = null
var last_stick_input: Vector4 = Vector4.ZERO
var _kbm_square_hud: KbmSquareHudControl = null
var _kbm_square_enabled: bool = true
var _kbm_square_deadzone: float = 0.02


class KbmSquareHudControl extends Control:
	const SQUARE_SIZE: float = 112.0
	const PAD: float = 12.0
	const FLASH_SPEED: float = 4.0

	var stick_pos: Vector2 = Vector2.ZERO
	var deadzone: float = 0.02
	var flash_alpha: float = 0.0
	var _drawn_pos: Vector2 = Vector2(999.0, 999.0)
	var _drawn_deadzone: float = -1.0
	var _drawn_flash: float = -1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(SQUARE_SIZE + PAD * 2.0, SQUARE_SIZE + PAD * 2.0)

	func trigger_recenter_flash() -> void:
		flash_alpha = 1.0
		if visible:
			queue_redraw()

	func update_state(pos: Vector2, dz: float, should_show: bool, delta: float) -> void:
		if visible != should_show:
			visible = should_show
			if should_show:
				_drawn_pos = Vector2(999.0, 999.0)
			else:
				flash_alpha = 0.0
				return
		if not visible:
			return
		var clamped_pos: Vector2 = Vector2(clampf(pos.x, -1.0, 1.0), clampf(pos.y, -1.0, 1.0))
		var clamped_dz: float = clampf(dz, 0.0, 0.25)
		if flash_alpha > 0.0:
			flash_alpha = maxf(0.0, flash_alpha - FLASH_SPEED * maxf(0.0, delta))
		var needs_redraw: bool = not _drawn_pos.is_equal_approx(clamped_pos) \
			or not is_equal_approx(_drawn_deadzone, clamped_dz) \
			or not is_equal_approx(_drawn_flash, flash_alpha)
		stick_pos = clamped_pos
		deadzone = clamped_dz
		if needs_redraw:
			_drawn_pos = clamped_pos
			_drawn_deadzone = clamped_dz
			_drawn_flash = flash_alpha
			queue_redraw()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var half: float = SQUARE_SIZE * 0.5
		var rect := Rect2(center - Vector2(half, half), Vector2(SQUARE_SIZE, SQUARE_SIZE))

		var border_col: Color = Color(1.0, 1.0, 1.0, 0.24)
		if flash_alpha > 0.0:
			border_col = border_col.lerp(Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.85), flash_alpha)
		draw_rect(rect, border_col, false, 1.2)

		# Уголки рамки для читаемости на любом небе/арене
		var corner_len: float = 10.0
		var corner_col: Color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, lerpf(0.38, 0.95, flash_alpha))
		var tl: Vector2 = rect.position
		var tr: Vector2 = rect.position + Vector2(rect.size.x, 0.0)
		var bl: Vector2 = rect.position + Vector2(0.0, rect.size.y)
		var br: Vector2 = rect.position + rect.size
		draw_line(tl, tl + Vector2(corner_len, 0.0), corner_col, 1.6)
		draw_line(tl, tl + Vector2(0.0, corner_len), corner_col, 1.6)
		draw_line(tr, tr + Vector2(-corner_len, 0.0), corner_col, 1.6)
		draw_line(tr, tr + Vector2(0.0, corner_len), corner_col, 1.6)
		draw_line(bl, bl + Vector2(corner_len, 0.0), corner_col, 1.6)
		draw_line(bl, bl + Vector2(0.0, -corner_len), corner_col, 1.6)
		draw_line(br, br + Vector2(-corner_len, 0.0), corner_col, 1.6)
		draw_line(br, br + Vector2(0.0, -corner_len), corner_col, 1.6)

		# Перекрестие центра
		var cross_col: Color = Color(1.0, 1.0, 1.0, 0.22)
		draw_line(center + Vector2(-5.0, 0.0), center + Vector2(5.0, 0.0), cross_col, 1.0)
		draw_line(center + Vector2(0.0, -5.0), center + Vector2(0.0, 5.0), cross_col, 1.0)

		if deadzone > 0.005:
			draw_arc(center, deadzone * half, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.16), 1.0, true)

		var dot_pt: Vector2 = center + Vector2(stick_pos.x, -stick_pos.y) * half
		if stick_pos.length() > 0.03:
			draw_line(center, dot_pt, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.35), 1.2, true)
		draw_circle(dot_pt, 4.5, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.88))
		draw_circle(dot_pt, 2.0, Color(1.0, 1.0, 1.0, 0.92))

		if flash_alpha > 0.01:
			var ring_r: float = lerpf(16.0, 6.0, flash_alpha)
			draw_arc(center, ring_r, 0.0, TAU, 24, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, flash_alpha * 0.9), 2.0, true)

class StickTrailCanvas extends Control:
	const MAX_POINTS: int = 48
	var dot_node: Control = null
	var _pts: Array[Vector2] = []
	var _ages: Array[float] = []
	var _ss: Node = null
	var _enabled: bool = true
	var _max_age: float = 0.6

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		_ss = get_node_or_null("/root/SettingsService")
		_sync_settings()
		if _ss and _ss.has_signal("hud_visual_settings_changed"):
			if not _ss.hud_visual_settings_changed.is_connected(_sync_settings):
				_ss.hud_visual_settings_changed.connect(_sync_settings)

	func _sync_settings() -> void:
		if _ss:
			_enabled = bool(_ss.stick_trail_enabled)
			_max_age = clampf(float(_ss.stick_trail_length_sec), 0.15, 2.0)
		if not _enabled:
			_pts.clear()
			_ages.clear()
			queue_redraw()

	func _process(delta: float) -> void:
		if not _enabled or not is_visible_in_tree() or dot_node == null or not is_instance_valid(dot_node):
			if not _pts.is_empty():
				_pts.clear()
				_ages.clear()
				queue_redraw()
			return
		var max_age: float = maxf(0.05, _max_age)
		var i: int = _ages.size() - 1
		while i >= 0:
			_ages[i] += delta
			if _ages[i] >= max_age:
				_pts.remove_at(i)
				_ages.remove_at(i)
			i -= 1
		var center_pos: Vector2 = dot_node.position + dot_node.size * 0.5
		if _pts.is_empty():
			_pts.append(center_pos)
			_ages.append(0.0)
		else:
			var last_pos: Vector2 = _pts[_pts.size() - 1]
			var dist_sq: float = last_pos.distance_squared_to(center_pos)
			if dist_sq > 676.0: # > 26 px: резкий скачок (перемотка/респавн) — сбрасываем хвост
				_pts.clear()
				_ages.clear()
				_pts.append(center_pos)
				_ages.append(0.0)
			elif dist_sq >= 2.25: # >= 1.5 px: добавляем точку
				_pts.append(center_pos)
				_ages.append(0.0)
				if _pts.size() > MAX_POINTS:
					_pts.remove_at(0)
					_ages.remove_at(0)
			else:
				_ages[_ages.size() - 1] = 0.0
		queue_redraw()

	func _draw() -> void:
		if not _enabled or _pts.size() < 2:
			return
		var max_age: float = maxf(0.05, _max_age)
		var n: int = _pts.size()
		# Один проход сглаживания (Chaikin) для плавной монолитной кривой без изломов и точек
		var draw_pts := PackedVector2Array()
		var draw_cols := PackedColorArray()
		var base_col := UI.ACCENT_PRIMARY
		var alpha0: float = clampf(1.0 - _ages[0] / max_age, 0.0, 1.0) * 0.78
		draw_pts.append(_pts[0])
		draw_cols.append(Color(base_col.r, base_col.g, base_col.b, alpha0))
		for k in range(n - 1):
			var p0: Vector2 = _pts[k]
			var p1: Vector2 = _pts[k + 1]
			var a0: float = clampf(1.0 - _ages[k] / max_age, 0.0, 1.0) * 0.78
			var a1: float = clampf(1.0 - _ages[k + 1] / max_age, 0.0, 1.0) * 0.78
			if k > 0:
				draw_pts.append(p0.lerp(p1, 0.25))
				draw_cols.append(Color(base_col.r, base_col.g, base_col.b, lerpf(a0, a1, 0.25)))
			if k < n - 2:
				draw_pts.append(p0.lerp(p1, 0.75))
				draw_cols.append(Color(base_col.r, base_col.g, base_col.b, lerpf(a0, a1, 0.75)))
		var alpha_last: float = clampf(1.0 - _ages[n - 1] / max_age, 0.0, 1.0) * 0.78
		draw_pts.append(_pts[n - 1])
		draw_cols.append(Color(base_col.r, base_col.g, base_col.b, alpha_last))
		if draw_pts.size() >= 2:
			draw_polyline_colors(draw_pts, draw_cols, 2.5, true)

static func attach_stick_trail(outer: Control, dot: Control) -> void:
	if not outer or not dot:
		return
	var trail := StickTrailCanvas.new()
	trail.name = "TrailCanvas"
	trail.dot_node = dot
	outer.add_child(trail)
	outer.move_child(trail, dot.get_index())
const _STICK_SQUARE_SIZE: float = 60.0
const _STICK_DOT_SIZE: float = 8.0
const _STICK_MARGIN: float = 14.0

func _init(p_drone) -> void:
	d = p_drone
	_gpu_name = RenderingServer.get_video_adapter_name()
	_render_method = ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus").capitalize()

func _is_kbd_debug() -> bool:
	if _kbd_debug_cache != -1:
		return _kbd_debug_cache == 1
	_kbd_debug_cache = 0
	for a in OS.get_cmdline_args():
		if a == "--kbd-debug":
			_kbd_debug_cache = 1
	for a in OS.get_cmdline_user_args():
		if a == "--kbd-debug":
			_kbd_debug_cache = 1
	return _kbd_debug_cache == 1

func _make_stick_square(parent: Node, anchor_offset_x: float, label_text: String) -> Control:
	var outer = Control.new()
	outer.name = label_text + "_Outer"
	outer.custom_minimum_size = Vector2(_STICK_SQUARE_SIZE, _STICK_SQUARE_SIZE)
	outer.anchor_left = 0.5
	outer.anchor_right = 0.5
	outer.anchor_top = 1.0
	outer.anchor_bottom = 1.0
	outer.offset_left  = anchor_offset_x - _STICK_SQUARE_SIZE * 0.5
	outer.offset_right = anchor_offset_x + _STICK_SQUARE_SIZE * 0.5
	outer.offset_top   = -(_STICK_SQUARE_SIZE + 20.0)
	outer.offset_bottom = -20.0
	outer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	outer.grow_vertical   = Control.GROW_DIRECTION_BEGIN
	parent.add_child(outer)

	var border_panel = Panel.new()
	border_panel.name = "Border"
	border_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sbox = ChamferStyleBox.new()
	sbox.fill_color = UI.HUD_PLATE_BG_SOLID
	sbox.border_color = UI.BORDER_DEFAULT
	sbox.border_width = 1.5
	sbox.cut_size = 4.0
	sbox.corner_brackets = true
	border_panel.add_theme_stylebox_override("panel", sbox)
	outer.add_child(border_panel)

	var hline = ColorRect.new()
	hline.name = "HLine"
	hline.color = Color(1, 1, 1, 0.15)
	hline.anchor_left = 0.0
	hline.anchor_right = 1.0
	hline.anchor_top = 0.5
	hline.anchor_bottom = 0.5
	hline.offset_top = -0.5
	hline.offset_bottom = 0.5
	outer.add_child(hline)

	var vline = ColorRect.new()
	vline.name = "VLine"
	vline.color = Color(1, 1, 1, 0.15)
	vline.anchor_left = 0.5
	vline.anchor_right = 0.5
	vline.anchor_top = 0.0
	vline.anchor_bottom = 1.0
	vline.offset_left = -0.5
	vline.offset_right = 0.5
	outer.add_child(vline)

	var dot = ColorRect.new()
	dot.name = "Dot"
	dot.color = UI.ACCENT_PRIMARY
	dot.custom_minimum_size = Vector2(_STICK_DOT_SIZE, _STICK_DOT_SIZE)
	dot.size = Vector2(_STICK_DOT_SIZE, _STICK_DOT_SIZE)
	dot.position = Vector2(
		(_STICK_SQUARE_SIZE - _STICK_DOT_SIZE) * 0.5,
		(_STICK_SQUARE_SIZE - _STICK_DOT_SIZE) * 0.5
	)
	outer.add_child(dot)
	outer.set_meta("dot_node", dot)
	attach_stick_trail(outer, dot)

	var lbl = Label.new()
	lbl.name = "Caption"
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl.anchor_left = 0.5
	lbl.anchor_right = 0.5
	lbl.anchor_top = 1.0
	lbl.anchor_bottom = 1.0
	lbl.offset_left = -50.0
	lbl.offset_right = 50.0
	lbl.offset_top = 2.0
	lbl.offset_bottom = 18.0
	lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	outer.add_child(lbl)

	return outer

func _setup_stick_hud() -> void:
	var hud = d.get_node_or_null("HUD")
	if not hud or _stick_hud_root:
		return
	_stick_hud_root = Control.new()
	_stick_hud_root.name = "SticksHudRoot"
	_stick_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick_hud_root.anchor_left = 0.5
	_stick_hud_root.anchor_right = 0.5
	_stick_hud_root.anchor_top = 1.0
	_stick_hud_root.anchor_bottom = 1.0
	_stick_hud_root.offset_left = -74.0
	_stick_hud_root.offset_right = 74.0
	_stick_hud_root.offset_top = -94.0
	_stick_hud_root.offset_bottom = -14.0
	hud.add_child(_stick_hud_root)

	_stick_left_dot  = _make_stick_square(_stick_hud_root, -44.0, "THR/YAW")
	_stick_right_dot = _make_stick_square(_stick_hud_root, +44.0, "PIT/ROL")
	_stick_left_dot_inner = _stick_left_dot.get_node_or_null("Dot") as Control if _stick_left_dot else null
	_stick_right_dot_inner = _stick_right_dot.get_node_or_null("Dot") as Control if _stick_right_dot else null

	if _speed_plate == null:
		_speed_plate = _build_speedometer_widget()
		hud.add_child(_speed_plate)
	if _kbm_square_hud == null:
		_kbm_square_hud = KbmSquareHudControl.new()
		_kbm_square_hud.name = "KbmSquareHud"
		_kbm_square_hud.anchor_left = 0.5
		_kbm_square_hud.anchor_right = 0.5
		_kbm_square_hud.anchor_top = 0.5
		_kbm_square_hud.anchor_bottom = 0.5
		_kbm_square_hud.offset_left = -68.0
		_kbm_square_hud.offset_right = 68.0
		_kbm_square_hud.offset_top = -68.0
		_kbm_square_hud.offset_bottom = 68.0
		_kbm_square_hud.visible = false
		hud.add_child(_kbm_square_hud)
	var ss = d.get_node_or_null("/root/SettingsService")
	if ss:
		if ss.has_signal("hud_visual_settings_changed") and not ss.hud_visual_settings_changed.is_connected(_apply_hud_alpha_settings):
			ss.hud_visual_settings_changed.connect(_apply_hud_alpha_settings)
		if ss.has_signal("kbm_settings_changed") and not ss.kbm_settings_changed.is_connected(_sync_kbm_square_settings):
			ss.kbm_settings_changed.connect(_sync_kbm_square_settings)
	var ir: Node = d.get_node_or_null("/root/InputRouter")
	if ir and ir.has_signal("kbm_recentered") and not ir.kbm_recentered.is_connected(_on_kbm_recentered):
		ir.kbm_recentered.connect(_on_kbm_recentered)
	var vp: Viewport = d.get_viewport()
	if vp and not vp.size_changed.is_connected(_apply_hud_alpha_settings):
		vp.size_changed.connect(_apply_hud_alpha_settings)
	if not d.tree_exiting.is_connected(_on_drone_exiting_cleanup):
		d.tree_exiting.connect(_on_drone_exiting_cleanup)
	_sync_kbm_square_settings()
	_apply_hud_alpha_settings()

func _sync_kbm_square_settings() -> void:
	if not is_instance_valid(d):
		return
	var ss: Node = d.get_node_or_null("/root/SettingsService")
	if ss:
		if "kbm_show_square_hud" in ss:
			_kbm_square_enabled = bool(ss.kbm_show_square_hud)
		if "kbm_mouse_deadzone" in ss:
			_kbm_square_deadzone = clampf(float(ss.kbm_mouse_deadzone), 0.0, 0.25)

func _on_kbm_recentered() -> void:
	if _kbm_square_hud and is_instance_valid(_kbm_square_hud):
		_kbm_square_hud.trigger_recenter_flash()

func update_kbm_square_hud(delta: float) -> void:
	if not _kbm_square_hud or not is_instance_valid(_kbm_square_hud) or not is_instance_valid(d):
		return
	var use_kbm_now: bool = bool(d._last_use_kbm) if ("_last_use_kbm" in d) else false
	var replay_on: bool = (d.mod_replay != null and bool(d.mod_replay._replay_active))
	var pause_on: bool = d.is_paused or (d.pause_menu != null and is_instance_valid(d.pause_menu) and d.pause_menu.visible)
	var wiz_on: bool = (d.calibration_wizard != null and is_instance_valid(d.calibration_wizard) and d.calibration_wizard.visible)
	var end_on: bool = (d.end_game_scoreboard != null and is_instance_valid(d.end_game_scoreboard) and d.end_game_scoreboard.visible) \
		or (d.match_end_ui != null and is_instance_valid(d.match_end_ui) and d.match_end_ui.visible)
	var should_show: bool = _kbm_square_enabled and use_kbm_now and not d.is_dead and not pause_on and not replay_on and not wiz_on and not end_on
	var pos := Vector2(d._hud_stick_rol, d._hud_stick_pit)
	var ir: Node = d._get_input_router() if d.has_method("_get_input_router") else d.get_node_or_null("/root/InputRouter")
	if ir and ir.has_method("get_kbm_mouse_norm"):
		pos = ir.get_kbm_mouse_norm()
	_kbm_square_hud.update_state(pos, _kbm_square_deadzone, should_show, delta)

func _on_drone_exiting_cleanup() -> void:
	if is_instance_valid(d):
		var vp: Viewport = d.get_viewport()
		if vp and vp.size_changed.is_connected(_apply_hud_alpha_settings):
			vp.size_changed.disconnect(_apply_hud_alpha_settings)
	var ss = d.get_node_or_null("/root/SettingsService") if is_instance_valid(d) else null
	if ss:
		if ss.has_signal("hud_visual_settings_changed") and ss.hud_visual_settings_changed.is_connected(_apply_hud_alpha_settings):
			ss.hud_visual_settings_changed.disconnect(_apply_hud_alpha_settings)
		if ss.has_signal("kbm_settings_changed") and ss.kbm_settings_changed.is_connected(_sync_kbm_square_settings):
			ss.kbm_settings_changed.disconnect(_sync_kbm_square_settings)
	var ir: Node = d.get_node_or_null("/root/InputRouter") if is_instance_valid(d) else null
	if ir and ir.has_signal("kbm_recentered") and ir.kbm_recentered.is_connected(_on_kbm_recentered):
		ir.kbm_recentered.disconnect(_on_kbm_recentered)

func set_simple_flight_mode(enabled: bool) -> void:
	simple_flight_mode = enabled
	_apply_system_info_visibility()
	_apply_hud_alpha_settings()

func _get_hud_viewport_size() -> Vector2:
	if not is_instance_valid(d):
		return Vector2(1920.0, 1080.0)
	var vp: Viewport = d.get_viewport()
	if vp:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0:
			return sz
	return Vector2(1920.0, 1080.0)

func _apply_hud_alpha_settings() -> void:
	if not is_instance_valid(d):
		return
	var ss = d.get_node_or_null("/root/SettingsService")
	if not ss:
		return
	var vp_size: Vector2 = _get_hud_viewport_size()
	var sticks_on: bool = true
	if "hud_sticks_enabled" in ss:
		sticks_on = bool(ss.get("hud_sticks_enabled"))
	elif "show_sticks" in ss:
		sticks_on = bool(ss.get("show_sticks"))
	var sticks_cfg: Dictionary = ss.get_hud_widget_cfg("sticks") if ss.has_method("get_hud_widget_cfg") else {"scale": 1.0, "alpha": ss.hud_alpha_sticks, "offset": Vector2.ZERO}
	var sticks_sc: float = clampf(float(sticks_cfg.get("scale", 1.0)), 0.5, 2.0)
	var a_sticks: float = clampf(float(sticks_cfg.get("alpha", 1.0)), 0.1, 1.0)
	if _stick_hud_root and is_instance_valid(_stick_hud_root):
		var sticks_off_raw: Vector2 = ss.virtual_offset_to_viewport(sticks_cfg.get("offset", Vector2.ZERO), vp_size) if ss.has_method("virtual_offset_to_viewport") else Vector2.ZERO
		var sticks_pivot := Vector2(74.0, 80.0)
		var sticks_base_pos := Vector2(vp_size.x * 0.5 - 74.0, vp_size.y - 94.0)
		var sticks_base_size := Vector2(148.0, 80.0)
		var sticks_off: Vector2 = ss.clamp_control_offset_to_viewport(sticks_base_pos, sticks_base_size, sticks_pivot, sticks_sc, sticks_off_raw, vp_size) if ss.has_method("clamp_control_offset_to_viewport") else Vector2.ZERO
		_stick_hud_root.visible = sticks_on
		_stick_hud_root.modulate.a = a_sticks
		_stick_hud_root.pivot_offset = sticks_pivot
		_stick_hud_root.scale = Vector2(sticks_sc, sticks_sc)
		_stick_hud_root.offset_left = -74.0 + sticks_off.x
		_stick_hud_root.offset_right = 74.0 + sticks_off.x
		_stick_hud_root.offset_top = -94.0 + sticks_off.y
		_stick_hud_root.offset_bottom = -14.0 + sticks_off.y
	if _stick_left_dot and is_instance_valid(_stick_left_dot):
		_stick_left_dot.visible = sticks_on
		_stick_left_dot.modulate.a = 1.0
	if _stick_right_dot and is_instance_valid(_stick_right_dot):
		_stick_right_dot.visible = sticks_on
		_stick_right_dot.modulate.a = 1.0
	if _speed_plate and is_instance_valid(_speed_plate):
		var spd_cfg: Dictionary = ss.get_hud_widget_cfg("speed") if ss.has_method("get_hud_widget_cfg") else {"scale": 1.0, "alpha": ss.hud_alpha_speed, "offset": Vector2.ZERO}
		var spd_sc: float = clampf(float(spd_cfg.get("scale", 1.0)), 0.5, 2.0)
		var spd_al: float = clampf(float(spd_cfg.get("alpha", 1.0)), 0.1, 1.0)
		var spd_off_raw: Vector2 = ss.virtual_offset_to_viewport(spd_cfg.get("offset", Vector2.ZERO), vp_size) if ss.has_method("virtual_offset_to_viewport") else Vector2.ZERO
		var spd_pivot := Vector2(0.0, 110.0)
		var spd_base_pos := Vector2(float(UI.HUD_SAFE_MARGIN), vp_size.y - 126.0)
		var spd_base_size := Vector2(220.0, 110.0)
		var spd_off: Vector2 = ss.clamp_control_offset_to_viewport(spd_base_pos, spd_base_size, spd_pivot, spd_sc, spd_off_raw, vp_size) if ss.has_method("clamp_control_offset_to_viewport") else Vector2.ZERO
		_speed_plate.visible = true
		_speed_plate.modulate.a = spd_al
		_speed_plate.pivot_offset = spd_pivot
		_speed_plate.scale = Vector2(spd_sc, spd_sc)
		_speed_plate.offset_left = float(UI.HUD_SAFE_MARGIN) + spd_off.x
		_speed_plate.offset_right = float(UI.HUD_SAFE_MARGIN + 220) + spd_off.x
		_speed_plate.offset_top = -126.0 + spd_off.y
		_speed_plate.offset_bottom = -float(UI.HUD_SAFE_MARGIN) + spd_off.y

func _build_speedometer_widget() -> Control:
	var panel := PanelContainer.new()
	panel.name = "SpeedHudPlate"
	panel.theme = UI_THEME
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = float(UI.HUD_SAFE_MARGIN)
	panel.offset_right = float(UI.HUD_SAFE_MARGIN + 220)
	panel.offset_top = -126.0
	panel.offset_bottom = -float(UI.HUD_SAFE_MARGIN)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var sbox := ChamferStyleBox.new()
	sbox.fill_color = UI.HUD_PLATE_BG_SOLID
	sbox.border_color = UI.BORDER_DEFAULT
	sbox.border_width = 1.5
	sbox.cut_size = 10.0
	sbox.corner_brackets = true
	sbox.content_margin_left = 12.0
	sbox.content_margin_right = 12.0
	sbox.content_margin_top = 6.0
	sbox.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", sbox)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)

	var cap := Label.new()
	cap.text = "/// SPEED \\\\\\"
	cap.theme_type_variation = &"LabelHudCaption"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 10)
	cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(cap)

	var val_row := HBoxContainer.new()
	val_row.alignment = BoxContainer.ALIGNMENT_CENTER
	val_row.add_theme_constant_override("separation", 6)
	val_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(val_row)

	_speed_value_lbl = Label.new()
	_speed_value_lbl.text = "0"
	_speed_value_lbl.theme_type_variation = &"LabelHudNumber"
	_speed_value_lbl.add_theme_font_size_override("font_size", 36)
	_speed_value_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_speed_value_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val_row.add_child(_speed_value_lbl)

	var unit_lbl := Label.new()
	unit_lbl.text = "KM/H"
	unit_lbl.theme_type_variation = &"LabelHudCaption"
	unit_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	unit_lbl.add_theme_font_size_override("font_size", 13)
	unit_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	unit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val_row.add_child(unit_lbl)

	_speed_scale_ctrl = Control.new()
	_speed_scale_ctrl.custom_minimum_size = Vector2(190, 28)
	_speed_scale_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_scale_ctrl.draw.connect(_on_draw_speed_scale)
	vb.add_child(_speed_scale_ctrl)

	return panel

func _on_draw_speed_scale() -> void:
	if not _speed_scale_ctrl:
		return
	var w: float = _speed_scale_ctrl.size.x
	var pad_x: float = 10.0
	var track_w: float = maxf(20.0, w - pad_x * 2.0)
	var tick_y: float = 10.0
	var max_kmh: float = 200.0

	# Мелкие и крупные деления шкалы 0..200 (шаг 10, крупные каждые 50)
	var font: Font = _speed_scale_ctrl.get_theme_default_font()
	for step_i in range(21):
		var t: float = float(step_i) / 20.0
		var x: float = pad_x + t * track_w
		var is_major: bool = (step_i % 5 == 0)
		var h: float = 7.0 if is_major else 4.0
		var col: Color = Color(UI.TEXT_SECONDARY.r, UI.TEXT_SECONDARY.g, UI.TEXT_SECONDARY.b, 0.85 if is_major else 0.45)
		_speed_scale_ctrl.draw_line(Vector2(x, tick_y), Vector2(x, tick_y + h), col, 1.4 if is_major else 1.0)
		if is_major and font:
			var txt := str(step_i * 10)
			var t_sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
			_speed_scale_ctrl.draw_string(font, Vector2(x - t_sz.x * 0.5, tick_y + 16.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(UI.TEXT_SECONDARY.r, UI.TEXT_SECONDARY.g, UI.TEXT_SECONDARY.b, 0.8))

	# Лаймовый треугольный указатель сверху шкалы
	var ratio: float = clampf(_current_speed_kmh_f / max_kmh, 0.0, 1.0)
	var px: float = pad_x + ratio * track_w
	var tri := PackedVector2Array([
		Vector2(px, tick_y - 1.5),
		Vector2(px - 4.5, tick_y - 8.5),
		Vector2(px + 4.5, tick_y - 8.5)
	])
	_speed_scale_ctrl.draw_colored_polygon(tri, UI.ACCENT_PRIMARY)

func _update_stick_hud(raw_thr: float, raw_yaw: float, raw_pit: float, raw_rol: float) -> void:
	last_stick_input = Vector4(raw_thr, raw_yaw, raw_pit, raw_rol)
	var half: float = (_STICK_SQUARE_SIZE - _STICK_DOT_SIZE) * 0.5
	if _stick_left_dot_inner and is_instance_valid(_stick_left_dot_inner):
		var pos_l := Vector2(
			half + clampf(raw_yaw, -1.0, 1.0) * half,
			half - clampf(raw_thr, -1.0, 1.0) * half
		)
		if not _stick_left_dot_inner.position.is_equal_approx(pos_l):
			_stick_left_dot_inner.position = pos_l
	elif _stick_left_dot and is_instance_valid(_stick_left_dot):
		_stick_left_dot_inner = _stick_left_dot.get_node_or_null("Dot") as Control

	if _stick_right_dot_inner and is_instance_valid(_stick_right_dot_inner):
		var pos_r := Vector2(
			half + clampf(raw_rol, -1.0, 1.0) * half,
			half - clampf(raw_pit, -1.0, 1.0) * half
		)
		if not _stick_right_dot_inner.position.is_equal_approx(pos_r):
			_stick_right_dot_inner.position = pos_r
	elif _stick_right_dot and is_instance_valid(_stick_right_dot):
		_stick_right_dot_inner = _stick_right_dot.get_node_or_null("Dot") as Control

static func _get_cached_dot_node(outer: Control) -> Control:
	if not outer or not is_instance_valid(outer):
		return null
	if outer.has_meta(&"dot_node"):
		var cached = outer.get_meta(&"dot_node")
		if cached is Control and is_instance_valid(cached):
			return cached as Control
	var found := outer.get_node_or_null("Dot") as Control
	if found:
		outer.set_meta(&"dot_node", found)
	return found

static func update_stick_nodes(left_node: Control, right_node: Control, raw_thr: float, raw_yaw: float, raw_pit: float, raw_rol: float) -> void:
	var half: float = (_STICK_SQUARE_SIZE - _STICK_DOT_SIZE) * 0.5

	var dot_l := _get_cached_dot_node(left_node)
	if dot_l:
		var pos_l := Vector2(
			half + clampf(raw_yaw, -1.0, 1.0) * half,
			half - clampf(raw_thr, -1.0, 1.0) * half
		)
		if not dot_l.position.is_equal_approx(pos_l):
			dot_l.position = pos_l

	var dot_r := _get_cached_dot_node(right_node)
	if dot_r:
		var pos_r := Vector2(
			half + clampf(raw_rol, -1.0, 1.0) * half,
			half - clampf(raw_pit, -1.0, 1.0) * half
		)
		if not dot_r.position.is_equal_approx(pos_r):
			dot_r.position = pos_r

func _setup_system_panel() -> void:
	var hud = d.get_node_or_null("HUD")
	if not hud:
		return

	if not _system_hint_label:
		_system_hint_label = Label.new()
		_system_hint_label.name = "SystemHintLabel"
		_system_hint_label.text = I18nScript.t("System info — F3 or H")
		_system_hint_label.position = Vector2(16, 14)
		_system_hint_label.add_theme_font_size_override("font_size", 12)
		_system_hint_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.6))
		_system_hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		_system_hint_label.add_theme_constant_override("outline_size", 3)
		hud.add_child(_system_hint_label)

	if not _system_info_panel:
		var panel = PanelContainer.new()
		panel.name = "SystemInfoPanel"
		panel.theme = UI_THEME
		panel.position = Vector2(16, 14)
		panel.custom_minimum_size = Vector2(360, 0)

		var sbox = ChamferStyleBox.new()
		sbox.fill_color = Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.90)
		sbox.border_color = UI.BORDER_DEFAULT
		sbox.border_width = 2.0
		sbox.cut_size = UI.CUT_BTN
		sbox.corner_brackets = true
		sbox.content_margin_left = 12
		sbox.content_margin_right = 12
		sbox.content_margin_top = 10
		sbox.content_margin_bottom = 10
		panel.add_theme_stylebox_override("panel", sbox)
		hud.add_child(panel)
		_system_info_panel = panel

		var main_vbox = VBoxContainer.new()
		main_vbox.name = "MainVBox"
		main_vbox.add_theme_constant_override("separation", 6)
		panel.add_child(main_vbox)

		# Header
		var header_hbox = HBoxContainer.new()
		var title_lbl = Label.new()
		title_lbl.text = I18nScript.t("DIAGNOSTICS")
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		header_hbox.add_child(title_lbl)

		var spacer = Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_hbox.add_child(spacer)

		var key_lbl = Label.new()
		key_lbl.text = "[F3 / F4 / H]"
		key_lbl.add_theme_font_size_override("font_size", 11)
		key_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		header_hbox.add_child(key_lbl)
		main_vbox.add_child(header_hbox)

		var div1 = ColorRect.new()
		div1.custom_minimum_size = Vector2(0, 1)
		div1.color = UI.BORDER_DEFAULT
		main_vbox.add_child(div1)

		# FPS & Physics indicators
		var perf_vbox = VBoxContainer.new()
		perf_vbox.add_theme_constant_override("separation", 2)

		_fps_line_label = Label.new()
		_fps_line_label.name = "FpsLineLabel"
		_fps_line_label.add_theme_font_size_override("font_size", 14)
		perf_vbox.add_child(_fps_line_label)

		_phys_line_label = Label.new()
		_phys_line_label.name = "PhysLineLabel"
		_phys_line_label.add_theme_font_size_override("font_size", 11)
		_phys_line_label.add_theme_color_override("font_color", Color(0.65, 0.75, 0.85, 0.9))
		perf_vbox.add_child(_phys_line_label)

		_latency_warn_label = Label.new()
		_latency_warn_label.name = "LatencyWarnLabel"
		_latency_warn_label.add_theme_font_size_override("font_size", 11)
		_latency_warn_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.22, 0.98))
		_latency_warn_label.visible = false
		perf_vbox.add_child(_latency_warn_label)
		main_vbox.add_child(perf_vbox)

		# Telemetry content label (d.tilt_label)
		if d.tilt_label and d.tilt_label.get_parent() == hud:
			d.tilt_label.reparent(main_vbox)
			d.tilt_label.position = Vector2.ZERO
		elif not d.tilt_label:
			d.tilt_label = Label.new()
			d.tilt_label.name = "Label"
			main_vbox.add_child(d.tilt_label)
		d.tilt_label.add_theme_font_size_override("font_size", 11)
		d.tilt_label.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95, 0.95))
		d.tilt_label.add_theme_constant_override("line_spacing", 3)

	_apply_system_info_visibility()

func _get_input_router() -> Node:
	if _cached_input_router == null or not is_instance_valid(_cached_input_router):
		_cached_input_router = d.get_node_or_null("/root/InputRouter")
	return _cached_input_router


func _get_fps_counter() -> Node:
	if _cached_fps_counter == null or not is_instance_valid(_cached_fps_counter):
		_cached_fps_counter = d.get_node_or_null("/root/FpsCounter")
	return _cached_fps_counter


func _apply_system_info_visibility() -> void:
	var ss = d.get_node_or_null("/root/SettingsService")
	var is_visible: bool = ss.show_system_info if ss and "show_system_info" in ss else false
	if _system_info_panel:
		_system_info_panel.visible = is_visible
	if _system_hint_label:
		_system_hint_label.visible = (not is_visible) and (not simple_flight_mode)
	if is_visible:
		var router = _get_input_router()
		var r_id = router.device_id if router else -1
		update_telemetry_hud(r_id, 0.0, true)

var _arm_hint_timer: float = 0.0

func _update_arm_hint_text(router, effective_id: int, thr_pct: int) -> void:
	var ax_info := ""
	var axis_fmt: String = I18nScript.t("Axis %d: %+.2f  ")
	for i in range(4):
		var av: float = router.get_axis(i) if router else Input.get_joy_axis(effective_id, i)
		ax_info += axis_fmt % [i, av]
	var cur_v: float = router.get_axis(d.axis_throttle) if router else 0.0
	if d.arm_ready:
		d._arm_hint_label.text = I18nScript.t("[OK] READY TO LAUNCH: raise throttle to start (Throttle %d%%)\n[Throttle listens to Axis %d = %+.2f] | %s") % [thr_pct, d.axis_throttle, cur_v, ax_info]
	else:
		d._arm_hint_label.text = I18nScript.t("[!] MOTORS OFF: lower throttle down (Throttle %d%%)\n[Throttle listens to Axis %d = %+.2f, Inv: %s] | %s") % [thr_pct, d.axis_throttle, cur_v, str(d.inv_throttle), ax_info]

func update_telemetry_hud(dev_id: int, delta: float = 0.0, force: bool = false) -> void:
	var thr_pct = int(round(d.current_throttle * 100.0))
	var speed_ms = d.velocity.length()
	var hp_int = int(round(d.current_hp))
	_current_speed_kmh_f = speed_ms * 3.6
	if _speed_plate and is_instance_valid(_speed_plate) and _speed_plate.is_visible_in_tree():
		var kmh := int(round(_current_speed_kmh_f))
		if kmh != _last_speed_kmh:
			_last_speed_kmh = kmh
			if _speed_value_lbl:
				_speed_value_lbl.text = str(kmh)
		if _speed_scale_ctrl and _speed_scale_ctrl.is_inside_tree() and _speed_scale_ctrl.is_visible_in_tree():
			var clamped_kmh: float = clampf(_current_speed_kmh_f, 0.0, 200.0)
			if force or absf(clamped_kmh - _last_scale_speed_kmh) >= 0.5 or ((clamped_kmh == 0.0 or clamped_kmh == 200.0) and clamped_kmh != _last_scale_speed_kmh):
				_last_scale_speed_kmh = clamped_kmh
				_speed_scale_ctrl.queue_redraw()

	var router = _get_input_router()
	var has_pad = router.has_device() if router else false
	var effective_id = dev_id if dev_id != -1 else (router.device_id if router else -1)
	var kbd_debug = _is_kbd_debug()

	if d._arm_hint_label:
		d._arm_hint_label.visible = false

	if _system_info_panel and not _system_info_panel.visible:
		return
	if not d.tilt_label:
		return

	_telemetry_timer += delta
	if not force and _telemetry_timer < TELEMETRY_INTERVAL:
		return
	_telemetry_timer = 0.0

	var fps_ctr = _get_fps_counter()
	if fps_ctr:
		if _fps_line_label and fps_ctr.has_method("get_fps_text"):
			_fps_line_label.text = fps_ctr.get_fps_text()
			_fps_line_label.add_theme_color_override("font_color", fps_ctr.get_fps_color())
		if _phys_line_label and fps_ctr.has_method("get_physics_text"):
			_phys_line_label.text = fps_ctr.get_physics_text()
		if _latency_warn_label and fps_ctr.has_method("get_latency_warning"):
			var warn_txt: String = fps_ctr.get_latency_warning()
			var was_vis: bool = _latency_warn_label.visible
			var text_changed: bool = (_latency_warn_label.text != warn_txt)
			if text_changed:
				_latency_warn_label.text = warn_txt
			var now_vis: bool = not warn_txt.is_empty()
			_latency_warn_label.visible = now_vis
			if (was_vis != now_vis or text_changed) and _system_info_panel:
				_system_info_panel.reset_size()

	var arm_status: String
	if d.is_armed:
		arm_status = "[OK] ARMED"
	elif d.arm_ready:
		arm_status = I18nScript.t("[READY] raise throttle above 20%")
	else:
		arm_status = I18nScript.t("[OFF] DISARMED — lower throttle below 15%")

	var pad_line: String = ""
	if has_pad and effective_id != -1:
		var pad_name = router.get_device_name() if router else Input.get_joy_name(effective_id)
		pad_line = I18nScript.t("Controller: %s [id %d]") % [pad_name, effective_id]
	else:
		pad_line = I18nScript.t("Controller: NOT FOUND — connect a controller (ESC → Settings → Controller)")

	var calib_line = I18nScript.t("Sticks: Thr %+.2f · Yaw %+.2f · Pit %+.2f · Rol %+.2f") % [
		d._dbg_thr, d._dbg_yaw, d._dbg_pit, d._dbg_rol
	]

	var map_summary: String = ""
	if d.has_meta("map_info_summary"):
		map_summary = str(d.get_meta("map_info_summary", ""))
	elif d.is_inside_tree() and d.get_tree() and d.get_tree().current_scene and d.get_tree().current_scene.has_meta("map_info_summary"):
		map_summary = str(d.get_tree().current_scene.get_meta("map_info_summary", ""))

	var lines: Array[String] = []
	if not map_summary.is_empty():
		lines.append(I18nScript.t("Map: %s") % map_summary)
	lines.append("──────────────────────────────────────")
	if detailed_mode:
		# Замеры производительности через неблокирующие системные счетчики
		var proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var phys_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var ram_mb: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
		var vram_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var obj_count: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		var scale_pct: int = int(round(d.get_viewport().scaling_3d_scale * 100.0))

		lines.append(I18nScript.t("GPU: %s [%s]") % [_gpu_name, _render_method])
		lines.append(I18nScript.t("Frame: %.1f ms · Physics %.1f ms") % [proc_ms, phys_ms])
		var vsync_lbl: String = fps_ctr.get_vsync_label() if (fps_ctr and fps_ctr.has_method("get_vsync_label")) else "?"
		var low_lat_lbl: String = fps_ctr.get_low_latency_text() if (fps_ctr and fps_ctr.has_method("get_low_latency_text")) else "?"
		var mon_hz: float = fps_ctr.get_monitor_hz() if (fps_ctr and fps_ctr.has_method("get_monitor_hz")) else 60.0
		var lim_txt: String = I18nScript.t("unlimited") if Engine.max_fps <= 0 else ("%d FPS" % Engine.max_fps)
		lines.append(I18nScript.t("Latency: V-Sync %s · Limit %s · Low Latency %s · Display %.0f Hz") % [vsync_lbl, lim_txt, low_lat_lbl, mon_hz])
		lines.append(I18nScript.t("Scene: Render objects %d (incl. UI) · Draw calls %d · Scale %d%%") % [obj_count, draw_calls, scale_pct])
		lines.append(I18nScript.t("Memory: RAM %.0f MB (engine) · VRAM %.0f MB (scene)") % [ram_mb, vram_mb])
		lines.append("──────────────────────────────────────")
		lines.append(I18nScript.t("Status: %s") % arm_status)
		lines.append(I18nScript.t("HP: %d%% · Throttle: %d%% · Speed: %.1f m/s (%d km/h)") % [hp_int, thr_pct, speed_ms, int(round(speed_ms * 3.6))])
		lines.append(pad_line)
		lines.append(calib_line)

		if has_pad and effective_id != -1:
			var raw_axes: Array[String] = []
			for i in range(8):
				var ax_v = router.get_axis(i) if router else Input.get_joy_axis(effective_id, i)
				raw_axes.append("%+.2f" % ax_v)
			lines.append(I18nScript.t("Raw axes 0..7: %s") % " ".join(raw_axes))

		if fps_ctr and fps_ctr.has_method("get_spike_text"):
			var spk: String = fps_ctr.get_spike_text()
			if spk != "":
				lines.append("[!] " + spk)

		lines.append("──────────────────────────────────────")
		var is_multiplayer = d.has_node("/root/NetworkManager") and d.get_node("/root/NetworkManager").is_network_active
		var bottom_line = I18nScript.t("[F3] Compact · [F4] Hide · [F11] Spike log · [ESC] Menu")
		if not is_multiplayer:
			bottom_line += I18nScript.t(" · [Backspace] Reset drone")
		lines.append(bottom_line)
	else:
		lines.append(I18nScript.t("Status: %s") % arm_status)
		lines.append(I18nScript.t("HP: %d%% · Speed: %d km/h") % [hp_int, int(round(speed_ms * 3.6))])
		lines.append(pad_line)
		lines.append("──────────────────────────────────────")
		lines.append(I18nScript.t("[F4] Detailed info · [F3 / H] Hide · [ESC] Menu"))

	d.tilt_label.text = "\n".join(lines)
	if force and _system_info_panel:
		_system_info_panel.reset_size()
