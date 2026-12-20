class_name LiveInputStrip
extends PanelContainer

## Компактная панель живой телеметрии ввода (Live Input) на базе InputRouter.get_live_input_snapshot().

const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")
const EPS := 0.002

var show_kbm_square: bool = false:
	set(value):
		show_kbm_square = value
		_sync_kbm_square_visibility()

var suppress_inline_kbm_square: bool = false:
	set(value):
		suppress_inline_kbm_square = value
		_sync_kbm_square_visibility()

var last_snapshot: Dictionary = {}

var lbl_source: Label = null
var lbl_thr_pct: Label = null
var lbl_yaw_pct: Label = null
var lbl_pit_pct: Label = null
var lbl_rol_pct: Label = null
var lbl_kbm_meta: Label = null

var chk_inv_thr: CheckBox = null
var chk_inv_rol: CheckBox = null
var chk_inv_pit: CheckBox = null
var chk_inv_yaw: CheckBox = null

var lbl_deadzone_title: Label = null
var btn_deadzone_tip: InfoTipButtonScript = null
var slider_deadzone: HSlider = null
var lbl_deadzone_val: Label = null

var _bar_thr: _AxisBarControl = null
var _bar_yaw: _AxisBarControl = null
var _bar_pit: _AxisBarControl = null
var _bar_rol: _AxisBarControl = null
var _kbm_square_wrap: VBoxContainer = null
var _mini_square: _MiniSquareControl = null

var _cached_source_key: String = ""
var _cached_thr_txt: String = ""
var _cached_rol_txt: String = ""
var _cached_pit_txt: String = ""
var _cached_yaw_txt: String = ""
var _cached_kbm_meta: String = ""


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_PANEL
	sb.corner_brackets = true
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	add_theme_stylebox_override("panel", sb)

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	var top_hb := HBoxContainer.new()
	top_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(top_hb)

	var title_lbl := Label.new()
	title_lbl.text = "LIVE INPUT"
	title_lbl.add_theme_font_size_override("font_size", 13)
	title_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	top_hb.add_child(title_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(spacer)

	lbl_source = Label.new()
	lbl_source.text = I18nScript.t("No signal")
	lbl_source.add_theme_font_size_override("font_size", 12)
	lbl_source.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	top_hb.add_child(lbl_source)

	var body_hb := HBoxContainer.new()
	body_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(body_hb)

	var bars_vb := VBoxContainer.new()
	bars_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars_vb.add_theme_constant_override("separation", 6)
	body_hb.add_child(bars_vb)

	var thr_row: Array = _make_axis_row(
		bars_vb, I18nScript.t("Throttle (Thr)"), true, UI.AXIS_THROTTLE,
		"InvThr", I18nScript.t("Invert throttle (multiply by -1)")
	)
	_bar_thr = thr_row[0] as _AxisBarControl
	lbl_thr_pct = thr_row[1] as Label
	chk_inv_thr = thr_row[2] as CheckBox

	var rol_row: Array = _make_axis_row(
		bars_vb, I18nScript.t("Roll"), false, UI.AXIS_ROLL,
		"InvRol", I18nScript.t("Invert roll (multiply by -1)")
	)
	_bar_rol = rol_row[0] as _AxisBarControl
	lbl_rol_pct = rol_row[1] as Label
	chk_inv_rol = rol_row[2] as CheckBox

	var pit_row: Array = _make_axis_row(
		bars_vb, I18nScript.t("Pitch"), false, UI.AXIS_PITCH,
		"InvPit", I18nScript.t("Invert pitch (multiply by -1)")
	)
	_bar_pit = pit_row[0] as _AxisBarControl
	lbl_pit_pct = pit_row[1] as Label
	chk_inv_pit = pit_row[2] as CheckBox

	var yaw_row: Array = _make_axis_row(
		bars_vb, I18nScript.t("Yaw"), false, UI.AXIS_YAW,
		"InvYaw", I18nScript.t("Invert yaw (multiply by -1)")
	)
	_bar_yaw = yaw_row[0] as _AxisBarControl
	lbl_yaw_pct = yaw_row[1] as Label
	chk_inv_yaw = yaw_row[2] as CheckBox

	_kbm_square_wrap = VBoxContainer.new()
	_kbm_square_wrap.visible = false
	_kbm_square_wrap.add_theme_constant_override("separation", 4)
	body_hb.add_child(_kbm_square_wrap)

	_mini_square = _MiniSquareControl.new()
	_kbm_square_wrap.add_child(_mini_square)

	lbl_kbm_meta = Label.new()
	lbl_kbm_meta.text = I18nScript.t("Square")
	lbl_kbm_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_kbm_meta.add_theme_font_size_override("font_size", 11)
	lbl_kbm_meta.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_kbm_square_wrap.add_child(lbl_kbm_meta)

	var dz_sep := HSeparator.new()
	dz_sep.add_theme_color_override("color", UI.BORDER_DEFAULT)
	root_vb.add_child(dz_sep)

	var dz_hb := HBoxContainer.new()
	dz_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dz_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(dz_hb)

	lbl_deadzone_title = Label.new()
	lbl_deadzone_title.text = I18nScript.t("Deadzone:")
	lbl_deadzone_title.add_theme_font_size_override("font_size", 12)
	lbl_deadzone_title.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	dz_hb.add_child(lbl_deadzone_title)

	btn_deadzone_tip = InfoTipButtonScript.new()
	btn_deadzone_tip.custom_minimum_size = Vector2(30, 30)
	btn_deadzone_tip.setup(
		I18nScript.t("Zone around stick center (or mouse square center) where small noise and jitter are ignored. Increase slightly if the drone drifts with sticks released."),
		I18nScript.t("Deadzone")
	)
	dz_hb.add_child(btn_deadzone_tip)

	slider_deadzone = HSlider.new()
	slider_deadzone.min_value = 0.0
	slider_deadzone.max_value = 0.25
	slider_deadzone.step = 0.01
	slider_deadzone.value = 0.08
	slider_deadzone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider_deadzone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dz_hb.add_child(slider_deadzone)

	lbl_deadzone_val = Label.new()
	lbl_deadzone_val.text = "0.08"
	lbl_deadzone_val.custom_minimum_size = Vector2(44, 0)
	lbl_deadzone_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_deadzone_val.add_theme_font_size_override("font_size", 12)
	lbl_deadzone_val.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	dz_hb.add_child(lbl_deadzone_val)


func _sync_kbm_square_visibility() -> void:
	if _kbm_square_wrap != null:
		_kbm_square_wrap.visible = show_kbm_square and not suppress_inline_kbm_square


func _make_axis_row(
	parent_vb: VBoxContainer,
	label_text: String,
	is_unipolar: bool,
	axis_col: Color,
	chk_name: String,
	chk_tip: String
) -> Array:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	parent_vb.add_child(row)

	var lbl_name := Label.new()
	lbl_name.text = label_text
	lbl_name.custom_minimum_size = Vector2(104, 0)
	lbl_name.add_theme_font_size_override("font_size", 12)
	lbl_name.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	row.add_child(lbl_name)

	var bar := _AxisBarControl.new()
	bar.is_unipolar = is_unipolar
	bar.bar_color = axis_col
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)

	var lbl_pct := Label.new()
	lbl_pct.text = "0%"
	lbl_pct.custom_minimum_size = Vector2(48, 0)
	lbl_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_pct.add_theme_font_size_override("font_size", 12)
	lbl_pct.add_theme_color_override("font_color", axis_col)
	row.add_child(lbl_pct)

	var chk_inv := CheckBox.new()
	chk_inv.name = chk_name
	chk_inv.text = I18nScript.t("Inv")
	chk_inv.tooltip_text = chk_tip
	chk_inv.custom_minimum_size = Vector2(58, 0)
	chk_inv.add_theme_font_size_override("font_size", 11)
	row.add_child(chk_inv)

	return [bar, lbl_pct, chk_inv]


func set_deadzone_display(dz: float, is_kbm: bool = false) -> void:
	var max_v: float = 0.15 if is_kbm else 0.25
	var clamped_dz: float = clampf(dz, 0.0, max_v)
	if slider_deadzone != null:
		slider_deadzone.max_value = max_v
		slider_deadzone.set_value_no_signal(clamped_dz)
	if lbl_deadzone_title != null:
		lbl_deadzone_title.text = I18nScript.t("Mouse deadzone:") if is_kbm else I18nScript.t("Deadzone:")
	if lbl_deadzone_val != null:
		lbl_deadzone_val.text = "%d%%" % int(round(clamped_dz * 100.0)) if is_kbm else str(snappedf(clamped_dz, 0.01))
	if _bar_rol != null:
		_bar_rol.set_deadzone(clamped_dz)
	if _bar_pit != null:
		_bar_pit.set_deadzone(clamped_dz)
	if _bar_yaw != null:
		_bar_yaw.set_deadzone(0.0 if is_kbm else clamped_dz)


func poll_router(router: Node) -> void:
	if router != null and router.has_method("get_live_input_snapshot"):
		var snap: Variant = router.get_live_input_snapshot()
		if snap is Dictionary:
			apply_snapshot(snap as Dictionary)


func apply_snapshot(snap: Dictionary) -> void:
	last_snapshot = snap

	var active_source: String = str(snap.get("active_source", "none"))
	var dev_type: String = str(snap.get("device_type", "none"))
	var src_key: String = "%s:%s" % [active_source, dev_type]
	if lbl_source != null and src_key != _cached_source_key:
		_cached_source_key = src_key
		match active_source:
			"kbm":
				lbl_source.text = I18nScript.t("Keyboard & Mouse")
				lbl_source.add_theme_color_override("font_color", UI.STATE_FREEZE)
			"pad":
				if dev_type == "gamepad":
					lbl_source.text = I18nScript.t("Gamepad")
				else:
					lbl_source.text = I18nScript.t("FPV Radio")
				lbl_source.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			_:
				lbl_source.text = I18nScript.t("No signal")
				lbl_source.add_theme_color_override("font_color", UI.TEXT_SECONDARY)

	var axes_norm_v: Variant = snap.get("axes_norm", {})
	var axes_norm: Dictionary = axes_norm_v if axes_norm_v is Dictionary else {}
	var thr_unit: float = clampf(float(axes_norm.get("throttle_unit", 0.0)), 0.0, 1.0)
	if not axes_norm.has("throttle_unit") and axes_norm.has("throttle"):
		thr_unit = clampf((float(axes_norm.get("throttle", -1.0)) + 1.0) * 0.5, 0.0, 1.0)
	var yaw_val: float = clampf(float(axes_norm.get("yaw", 0.0)), -1.0, 1.0)
	var pit_val: float = clampf(float(axes_norm.get("pitch", 0.0)), -1.0, 1.0)
	var rol_val: float = clampf(float(axes_norm.get("roll", 0.0)), -1.0, 1.0)

	if _bar_thr != null:
		_bar_thr.set_value(thr_unit)
	if _bar_yaw != null:
		_bar_yaw.set_value(yaw_val)
	if _bar_pit != null:
		_bar_pit.set_value(pit_val)
	if _bar_rol != null:
		_bar_rol.set_value(rol_val)

	var thr_txt: String = "%d%%" % int(round(thr_unit * 100.0))
	if lbl_thr_pct != null and thr_txt != _cached_thr_txt:
		_cached_thr_txt = thr_txt
		lbl_thr_pct.text = thr_txt

	var yaw_txt: String = _fmt_signed_pct(yaw_val)
	if lbl_yaw_pct != null and yaw_txt != _cached_yaw_txt:
		_cached_yaw_txt = yaw_txt
		lbl_yaw_pct.text = yaw_txt

	var pit_txt: String = _fmt_signed_pct(pit_val)
	if lbl_pit_pct != null and pit_txt != _cached_pit_txt:
		_cached_pit_txt = pit_txt
		lbl_pit_pct.text = pit_txt

	var rol_txt: String = _fmt_signed_pct(rol_val)
	if lbl_rol_pct != null and rol_txt != _cached_rol_txt:
		_cached_rol_txt = rol_txt
		lbl_rol_pct.text = rol_txt

	var kbm_v: Variant = snap.get("kbm", {})
	var kbm: Dictionary = kbm_v if kbm_v is Dictionary else {}
	var m_norm_v: Variant = kbm.get("mouse_norm", Vector2.ZERO)
	var m_norm: Vector2 = m_norm_v if m_norm_v is Vector2 else Vector2.ZERO
	var flash_sec: float = float(kbm.get("recenter_flash_sec", 0.0))
	if _mini_square != null and _kbm_square_wrap != null and _kbm_square_wrap.visible:
		_mini_square.set_state(m_norm, flash_sec)

	if lbl_kbm_meta != null and _kbm_square_wrap != null and _kbm_square_wrap.visible:
		var side_px: int = int(round(float(kbm.get("square_side_px", 0.0))))
		var held_v: Variant = kbm.get("keys_held", {})
		var held: Dictionary = held_v if held_v is Dictionary else {}
		var tags: Array[String] = []
		if bool(held.get("yaw_weak_l", false)):
			tags.append("Yaw-")
		if bool(held.get("yaw_strong_l", false)):
			tags.append("Yaw--")
		if bool(held.get("yaw_strong_r", false)):
			tags.append("Yaw++")
		if bool(held.get("yaw_weak_r", false)):
			tags.append("Yaw+")
		if bool(held.get("thr_up", false)):
			tags.append(I18nScript.t("Thr+"))
		if bool(held.get("thr_down", false)):
			tags.append(I18nScript.t("Thr-"))
		var held_txt: String = ", ".join(tags) if tags.size() > 0 else I18nScript.t("idle")
		var next_meta: String = "%d px | %s" % [side_px, held_txt]
		if next_meta != _cached_kbm_meta:
			_cached_kbm_meta = next_meta
			lbl_kbm_meta.text = next_meta


func _fmt_signed_pct(val: float) -> String:
	var p: int = int(round(val * 100.0))
	if p > 0:
		return "+%d%%" % p
	return "%d%%" % p


class _AxisBarControl extends Control:
	var is_unipolar: bool = false
	var bar_color: Color = UI.ACCENT_PRIMARY
	var deadzone: float = 0.0
	var value: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(96, 16)

	func set_deadzone(dz: float) -> void:
		var next_dz: float = clampf(dz, 0.0, 0.45)
		if absf(next_dz - deadzone) <= 0.001:
			return
		deadzone = next_dz
		if not is_inside_tree() or is_visible_in_tree():
			queue_redraw()

	func set_value(v: float) -> void:
		var clamped: float = clampf(v, 0.0, 1.0) if is_unipolar else clampf(v, -1.0, 1.0)
		if absf(value - clamped) > 0.002:
			value = clamped
			if not is_inside_tree() or is_visible_in_tree():
				queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UI.BG_MAIN, true)
		draw_rect(r, UI.BORDER_DEFAULT, false, 1.0)
		if is_unipolar:
			var w: float = clampf(value, 0.0, 1.0) * maxf(0.0, size.x - 2.0)
			if w > 0.5:
				draw_rect(Rect2(1.0, 1.0, w, maxf(1.0, size.y - 2.0)), bar_color, true)
		else:
			var cx: float = size.x * 0.5
			var half_w: float = maxf(0.0, cx - 1.0)
			if deadzone > 0.001:
				var dz_w: float = deadzone * half_w
				draw_rect(Rect2(cx - dz_w, 1.0, dz_w * 2.0, maxf(1.0, size.y - 2.0)), UI.GHOST_DECOR, true)
			var fill_w: float = absf(clampf(value, -1.0, 1.0)) * half_w
			if fill_w > 0.5:
				var x0: float = cx if value >= 0.0 else (cx - fill_w)
				var col: Color = bar_color if value >= 0.0 else Color(bar_color.r, bar_color.g, bar_color.b, 0.72)
				draw_rect(Rect2(x0, 1.0, fill_w, maxf(1.0, size.y - 2.0)), col, true)
			draw_line(Vector2(cx, 0.0), Vector2(cx, size.y), UI.TEXT_SECONDARY, 1.0)


class _MiniSquareControl extends Control:
	var mouse_norm: Vector2 = Vector2.ZERO
	var recenter_flash_sec: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(96, 96)

	func set_state(m_norm: Vector2, flash_sec: float) -> void:
		var clamped := Vector2(clampf(m_norm.x, -1.0, 1.0), clampf(m_norm.y, -1.0, 1.0))
		var next_flash: float = maxf(0.0, flash_sec)
		var flash_changed: bool = (
			(next_flash > 0.0 and recenter_flash_sec <= 0.0)
			or (next_flash <= 0.0 and recenter_flash_sec > 0.0)
			or (next_flash > 0.0 and absf(next_flash - recenter_flash_sec) > 0.03)
		)
		var moved: bool = absf(clamped.x - mouse_norm.x) > 0.002 or absf(clamped.y - mouse_norm.y) > 0.002
		if not moved and not flash_changed:
			return
		mouse_norm = clamped
		recenter_flash_sec = next_flash
		if not is_inside_tree() or is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UI.BG_MAIN, true)
		draw_rect(r, UI.BORDER_DEFAULT, false, 1.5)
		var center := size * 0.5
		draw_line(Vector2(center.x, 4.0), Vector2(center.x, size.y - 4.0), Color(1.0, 1.0, 1.0, 0.16), 1.0)
		draw_line(Vector2(4.0, center.y), Vector2(size.x - 4.0, center.y), Color(1.0, 1.0, 1.0, 0.16), 1.0)
		draw_arc(center, minf(size.x, size.y) * 0.08, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.2), 1.0)
		if recenter_flash_sec > 0.0:
			draw_arc(center, minf(size.x, size.y) * 0.32, 0.0, TAU, 24, UI.ACCENT_PRIMARY, 2.0)
		var pad: float = 8.0
		var half_x: float = maxf(1.0, center.x - pad)
		var half_y: float = maxf(1.0, center.y - pad)
		var pt := Vector2(
			center.x + clampf(mouse_norm.x, -1.0, 1.0) * half_x,
			center.y - clampf(mouse_norm.y, -1.0, 1.0) * half_y
		)
		draw_circle(pt, 5.0, UI.ACCENT_PRIMARY)
