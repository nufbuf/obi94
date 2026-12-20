extends HBoxContainer

const CrosshairView = preload("res://scripts/ui/crosshair_view.gd")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const LabeledSliderScene = preload("res://ui/components/labeled_slider.tscn")
const LabeledToggleScene = preload("res://ui/components/labeled_toggle.tscn")
const CollapsibleSectionScript = preload("res://ui/components/collapsible_section.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const DEFAULTS := {
	"mark_size_free_ball": 12.0,
	"mark_size_enemy_ball": 12.0,
	"mark_size_team_ball": 12.0,
	"mark_size_ask_pass": 12.0,
	"marker_static_alpha": 1.0,
	"xh_len": 10.0,
	"xh_gap": 0.0,
	"xh_thick": 2.0,
	"xh_dot": 0.0,
	"xh_outline": 0.0,
	"xh_alpha": 0.75,
	"duel_ring_diameter": 28.0,
	"duel_ring_thick": 2.0,
	"duel_ring_outline_thick": 1.0,
	"custom_crosshair_size": 24.0
}

var ss = null
var advanced_section: CollapsibleSectionScript = null
var _sliders: Dictionary = {}
var _chk_t: LabeledToggle = null
var _chk_adaptive_marks: LabeledToggle = null
var _chk_duel_ring: LabeledToggle = null
var _chk_duel_ring_outline: LabeledToggle = null
var _xh_color_row: HBoxContainer = null
var _col_btn: ColorPickerButton = null
var _file_dlg: FileDialog = null
var _pending_marker_kind: int = 0
var _marker_status_labels: Dictionary = {}
var _marker_reset_btns: Dictionary = {}
var _marker_err_lbl: Label = null

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UI.SPACE_16)
	ss = get_node_or_null("/root/SettingsService")
	if ss == null:
		return

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(left_scroll)

	var left_card := PanelContainer.new()
	left_card.theme_type_variation = &"PanelCard"
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left_card)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UI.SPACE_8)
	left_card.add_child(box)

	var right_card := PanelContainer.new()
	right_card.theme_type_variation = &"PanelCard"
	right_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(right_card)

	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", UI.SPACE_8)
	right_card.add_child(right_vb)

	var pv_lbl := Label.new()
	pv_lbl.text = I18nScript.t("PREVIEW")
	pv_lbl.theme_type_variation = &"LabelHudCaption"
	pv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_vb.add_child(pv_lbl)

	var pv = CrosshairView.new()
	pv.preview = true
	pv.custom_minimum_size = Vector2(280, 280)
	pv.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_vb.add_child(pv)

	var bg_lbl := Label.new()
	bg_lbl.text = I18nScript.t("BACKGROUND COLOR")
	bg_lbl.theme_type_variation = &"LabelHudCaption"
	right_vb.add_child(bg_lbl)

	var bg_slider := ColorSpectrumSlider.new()
	bg_slider.custom_minimum_size = Vector2(280, 34)
	bg_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_slider.color_changed.connect(func(c: Color):
		pv.preview_bg_color = c
	)
	right_vb.add_child(bg_slider)

	# Базовые настройки прицела (видны сразу)
	_xh_color_row = HBoxContainer.new()
	_xh_color_row.add_theme_constant_override("separation", UI.SPACE_16)
	var hl := Label.new()
	hl.text = I18nScript.t("Crosshair Color")
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xh_color_row.add_child(hl)
	_col_btn = ColorPickerButton.new()
	_col_btn.color = ss.xh_color
	_col_btn.edit_alpha = false
	_col_btn.custom_minimum_size = Vector2(120, 36)
	_col_btn.focus_mode = Control.FOCUS_NONE
	_col_btn.color_changed.connect(func(c: Color):
		ss.xh_color = c
		_changed()
	)
	_xh_color_row.add_child(_col_btn)
	box.add_child(_xh_color_row)

	_slider(box, I18nScript.t("Line Length"), "xh_len", 0.0, 30.0, 1.0)
	_slider(box, I18nScript.t("Center Gap"), "xh_gap", 0.0, 20.0, 1.0)
	_slider(box, I18nScript.t("Thickness"), "xh_thick", 1.0, 6.0, 1.0)
	_slider(box, I18nScript.t("Center Dot"), "xh_dot", 0.0, 8.0, 1.0)
	_slider(box, I18nScript.t("Opacity"), "xh_alpha", 0.1, 1.0, 0.05)

	_chk_t = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_t.label_text = I18nScript.t("T-shape (no top line)")
	_chk_t.toggled.connect(func(on: bool):
		ss.xh_t = on
		_changed()
	)
	box.add_child(_chk_t)
	_chk_t.button_pressed = ss.xh_t

	# Расширенные настройки прицела, меток мяча и кольца дуэли
	advanced_section = CollapsibleSectionScript.new()
	advanced_section.name = "CrosshairAdvancedSection"
	advanced_section.title_text = I18nScript.t("Advanced crosshair & marker settings")
	advanced_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(advanced_section)
	var adv_box: VBoxContainer = advanced_section.get_content_container()

	_slider(adv_box, I18nScript.t("Outline"), "xh_outline", 0.0, 3.0, 1.0)
	_slider(adv_box, I18nScript.t("Custom crosshair image size"), "custom_crosshair_size", 8.0, 96.0, 1.0)
	_slider(adv_box, I18nScript.t("Marker: free ball"), "mark_size_free_ball", 4.0, 32.0, 1.0)
	_slider(adv_box, I18nScript.t("Marker: enemy ball"), "mark_size_enemy_ball", 4.0, 32.0, 1.0)
	_slider(adv_box, I18nScript.t("Marker: team ball"), "mark_size_team_ball", 4.0, 32.0, 1.0)

	_build_custom_markers_ui(adv_box)

	_chk_adaptive_marks = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_adaptive_marks.label_text = I18nScript.t("Adaptive marker opacity (by distance)")
	_chk_adaptive_marks.toggled.connect(func(on: bool):
		ss.marker_adaptive_alpha = on
		if _sliders.has("marker_static_alpha"):
			(_sliders["marker_static_alpha"] as Control).visible = not on
		_changed()
	)
	adv_box.add_child(_chk_adaptive_marks)
	_chk_adaptive_marks.button_pressed = ss.marker_adaptive_alpha

	_slider(adv_box, I18nScript.t("Static marker opacity"), "marker_static_alpha", 0.10, 1.0, 0.05)
	if _sliders.has("marker_static_alpha"):
		(_sliders["marker_static_alpha"] as Control).visible = not ss.marker_adaptive_alpha

	_update_custom_crosshair_controls_visibility()

	_chk_duel_ring = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_duel_ring.label_text = I18nScript.t("Duel role ring (prey / hunter)")
	_chk_duel_ring.toggled.connect(func(on: bool):
		ss.duel_ring_enabled = on
		_update_duel_ring_controls_visibility()
		_changed()
	)
	adv_box.add_child(_chk_duel_ring)
	_chk_duel_ring.button_pressed = ss.duel_ring_enabled

	_slider(adv_box, I18nScript.t("Ring diameter (Duel)"), "duel_ring_diameter", 12.0, 80.0, 1.0)
	_slider(adv_box, I18nScript.t("Ring thickness (Duel)"), "duel_ring_thick", 1.0, 8.0, 0.5)

	_chk_duel_ring_outline = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_duel_ring_outline.label_text = I18nScript.t("Black ring outline (Duel)")
	_chk_duel_ring_outline.toggled.connect(func(on: bool):
		ss.duel_ring_outline_enabled = on
		_update_duel_ring_controls_visibility()
		_changed()
	)
	adv_box.add_child(_chk_duel_ring_outline)
	_chk_duel_ring_outline.button_pressed = ss.duel_ring_outline_enabled

	_slider(adv_box, I18nScript.t("Ring outline thickness (Duel)"), "duel_ring_outline_thick", 0.5, 4.0, 0.5)
	_update_duel_ring_controls_visibility()

	var rb := MenuButtonScene.instantiate() as AcidMenuButton
	rb.text = I18nScript.t("RESET CROSSHAIR")
	rb.variant = AcidMenuButton.VariantKind.SECONDARY
	rb.focus_mode = Control.FOCUS_NONE
	rb.pressed.connect(_reset)
	box.add_child(rb)
	rb.custom_minimum_size = Vector2(200, 42)

func _slider(parent: Control, cap: String, prop: String, mn: float, mx: float, st: float) -> void:
	var s := LabeledSliderScene.instantiate() as LabeledSlider
	s.label_text = cap
	s.min_value = mn
	s.max_value = mx
	s.step = st
	s.value_suffix = ""
	s.value_decimals = 0 if st >= 1.0 else 2
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	s.value = float(ss.get(prop))
	s.value_changed.connect(func(val: float):
		ss.set(prop, val)
		_changed()
	)
	_sliders[prop] = s

func _update_duel_ring_controls_visibility() -> void:
	var ring_on: bool = ss != null and ss.duel_ring_enabled
	var outline_on: bool = ring_on and ss.duel_ring_outline_enabled
	if _sliders.has("duel_ring_diameter"):
		(_sliders["duel_ring_diameter"] as Control).visible = ring_on
	if _sliders.has("duel_ring_thick"):
		(_sliders["duel_ring_thick"] as Control).visible = ring_on
	if _chk_duel_ring_outline:
		_chk_duel_ring_outline.visible = ring_on
	if _sliders.has("duel_ring_outline_thick"):
		(_sliders["duel_ring_outline_thick"] as Control).visible = outline_on

func _changed() -> void:
	ss.save_settings()
	ss.crosshair_changed.emit()

func _reset() -> void:
	for k in DEFAULTS:
		if _sliders.has(k):
			(_sliders[k] as LabeledSlider).value = float(DEFAULTS[k])
			ss.set(k, float(DEFAULTS[k]))
	_chk_t.button_pressed = false
	ss.xh_t = false
	if _chk_adaptive_marks:
		_chk_adaptive_marks.button_pressed = true
	ss.marker_adaptive_alpha = true
	if _sliders.has("marker_static_alpha"):
		(_sliders["marker_static_alpha"] as Control).visible = false
	ss.xh_color = Color(1.0, 1.0, 1.0)
	_col_btn.color = Color(1.0, 1.0, 1.0)
	if _chk_duel_ring:
		_chk_duel_ring.button_pressed = true
	ss.duel_ring_enabled = true
	if _chk_duel_ring_outline:
		_chk_duel_ring_outline.button_pressed = false
	ss.duel_ring_outline_enabled = false
	_update_duel_ring_controls_visibility()
	_changed()

func _build_custom_markers_ui(parent: Control) -> void:
	var rules_lbl := Label.new()
	rules_lbl.text = I18nScript.t("Custom marker images (PNG, JPG, JPEG, WEBP • up to 512 KB • 16×16..512×512 px):")
	rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules_lbl.theme_type_variation = &"LabelHudCaption"
	parent.add_child(rules_lbl)

	var items: Array = [
		[0, I18nScript.t("Free ball")],
		[2, I18nScript.t("Enemy ball")],
		[1, I18nScript.t("Team ball")],
		[3, I18nScript.t("Crosshair")],
	]
	for item in items:
		var kind: int = int(item[0])
		var title: String = str(item[1])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UI.SPACE_8)
		parent.add_child(row)

		var lbl := Label.new()
		lbl.text = title
		lbl.custom_minimum_size = Vector2(120, 0)
		row.add_child(lbl)

		var st := Label.new()
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st.theme_type_variation = &"LabelHudCaption"
		row.add_child(st)
		_marker_status_labels[kind] = st

		var btn_load := MenuButtonScene.instantiate() as AcidMenuButton
		btn_load.text = I18nScript.t("LOAD")
		btn_load.variant = AcidMenuButton.VariantKind.SECONDARY
		btn_load.focus_mode = Control.FOCUS_NONE
		btn_load.custom_minimum_size = Vector2(115, 32)
		btn_load.pressed.connect(_on_pick_marker_image.bind(kind))
		row.add_child(btn_load)

		var btn_rst := MenuButtonScene.instantiate() as AcidMenuButton
		btn_rst.text = I18nScript.t("RESET")
		btn_rst.variant = AcidMenuButton.VariantKind.SECONDARY
		btn_rst.focus_mode = Control.FOCUS_NONE
		btn_rst.custom_minimum_size = Vector2(85, 32)
		btn_rst.pressed.connect(_on_clear_marker_image.bind(kind))
		row.add_child(btn_rst)
		_marker_reset_btns[kind] = btn_rst

	_marker_err_lbl = Label.new()
	_marker_err_lbl.visible = false
	_marker_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_marker_err_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	parent.add_child(_marker_err_lbl)

	_file_dlg = FileDialog.new()
	_file_dlg.use_native_dialog = true
	_file_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_file_dlg.title = I18nScript.t("Select image")
	_file_dlg.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; %s" % I18nScript.t("Images (PNG, JPG, WEBP)")])
	_file_dlg.file_selected.connect(_on_marker_file_selected)
	add_child(_file_dlg)

	_refresh_custom_markers_ui()

func _update_custom_crosshair_controls_visibility() -> void:
	var has_custom_xh: bool = ss != null and ss.has_method("get_custom_crosshair_texture") and ss.get_custom_crosshair_texture() != null
	for k: String in ["xh_len", "xh_gap", "xh_thick", "xh_dot", "xh_outline"]:
		if _sliders.has(k):
			(_sliders[k] as Control).visible = not has_custom_xh
	if _chk_t:
		_chk_t.visible = not has_custom_xh
	if _xh_color_row:
		_xh_color_row.visible = not has_custom_xh
	if _sliders.has("custom_crosshair_size"):
		(_sliders["custom_crosshair_size"] as Control).visible = has_custom_xh

func _refresh_custom_markers_ui() -> void:
	for k: int in [0, 1, 2, 3]:
		var has_custom: bool = ss != null and ss.has_method("get_custom_marker_texture") and ss.get_custom_marker_texture(k) != null
		if _marker_status_labels.has(k):
			var st := _marker_status_labels[k] as Label
			st.text = I18nScript.t("Custom image") if has_custom else I18nScript.t("Default")
			st.add_theme_color_override("font_color", Color(0.55, 0.96, 0.72) if has_custom else Color(0.75, 0.78, 0.84))
		if _marker_reset_btns.has(k):
			(_marker_reset_btns[k] as Control).visible = has_custom
	_update_custom_crosshair_controls_visibility()

func _on_pick_marker_image(kind: int) -> void:
	_pending_marker_kind = kind
	if _marker_err_lbl:
		_marker_err_lbl.visible = false
	if _file_dlg:
		_file_dlg.popup_centered_ratio(0.6)

func _on_marker_file_selected(path: String) -> void:
	if ss == null or not ss.has_method("set_custom_marker_from_file"):
		return
	var err: String = ss.set_custom_marker_from_file(_pending_marker_kind, path)
	if _marker_err_lbl:
		_marker_err_lbl.text = err
		_marker_err_lbl.visible = not err.is_empty()
	_refresh_custom_markers_ui()

func _on_clear_marker_image(kind: int) -> void:
	if ss == null or not ss.has_method("clear_custom_marker"):
		return
	ss.clear_custom_marker(kind)
	if _marker_err_lbl:
		_marker_err_lbl.visible = false
	_refresh_custom_markers_ui()

class ColorSpectrumSlider extends Control:
	signal color_changed(new_color: Color)

	const ACHROMATIC_SPLIT: float = 0.14
	const TRACK_HEIGHT: float = 16.0
	const TRACK_PAD_X: float = 6.0
	const GRADIENT_STEPS: int = 84

	var value: float = 0.0:
		set(v):
			var clamped: float = clampf(v, 0.0, 1.0)
			if not is_equal_approx(value, clamped):
				value = clamped
				queue_redraw()
				color_changed.emit(sample_color(value))

	var _dragging: bool = false
	var _hovered: bool = false

	func _init() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_NONE

	func _ready() -> void:
		mouse_entered.connect(func():
			_hovered = true
			queue_redraw()
		)
		mouse_exited.connect(func():
			_hovered = false
			queue_redraw()
		)

	static func sample_color(t: float) -> Color:
		var clamped: float = clampf(t, 0.0, 1.0)
		if clamped <= 0.0:
			return UI.BG_MAIN
		if clamped < ACHROMATIC_SPLIT:
			return UI.BG_MAIN.lerp(Color.WHITE, clamped / ACHROMATIC_SPLIT)
		var hue: float = (clamped - ACHROMATIC_SPLIT) / (1.0 - ACHROMATIC_SPLIT)
		return Color.from_hsv(hue, 0.88, 0.95)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_set_from_local_x(mb.position.x)
					accept_event()
				elif _dragging:
					_dragging = false
					queue_redraw()
					accept_event()
		elif event is InputEventMouseMotion and _dragging:
			var mm := event as InputEventMouseMotion
			_set_from_local_x(mm.position.x)
			accept_event()

	func _set_from_local_x(local_x: float) -> void:
		var track_w: float = maxf(1.0, size.x - TRACK_PAD_X * 2.0)
		value = (local_x - TRACK_PAD_X) / track_w

	func _draw() -> void:
		var track_x: float = TRACK_PAD_X
		var track_w: float = maxf(2.0, size.x - TRACK_PAD_X * 2.0)
		var track_y: float = (size.y - TRACK_HEIGHT) * 0.5
		var cut: float = UI.CUT_TRACK

		# Градиент цветовой гаммы (от тёмного и белого к полному спектру)
		var step_w: float = track_w / float(GRADIENT_STEPS)
		for i in range(GRADIENT_STEPS):
			var t0: float = float(i) / float(GRADIENT_STEPS)
			var t1: float = float(i + 1) / float(GRADIENT_STEPS)
			var col: Color = sample_color((t0 + t1) * 0.5)
			var rx: float = track_x + float(i) * step_w
			var rw: float = ceilf(step_w) + 0.5
			if i == GRADIENT_STEPS - 1:
				rw = track_x + track_w - rx
			draw_rect(Rect2(rx, track_y, rw, TRACK_HEIGHT), col)

		# Срез углов цветом карточки для стиля Acid Volt
		var x0: float = track_x
		var x1: float = track_x + track_w
		var y0: float = track_y
		var y1: float = track_y + TRACK_HEIGHT
		draw_colored_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x0 + cut, y0), Vector2(x0, y0 + cut)]), UI.BG_PANEL)
		draw_colored_polygon(PackedVector2Array([Vector2(x1, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut)]), UI.BG_PANEL)
		draw_colored_polygon(PackedVector2Array([Vector2(x1, y1), Vector2(x1 - cut, y1), Vector2(x1, y1 - cut)]), UI.BG_PANEL)
		draw_colored_polygon(PackedVector2Array([Vector2(x0, y1), Vector2(x0 + cut, y1), Vector2(x0, y1 - cut)]), UI.BG_PANEL)

		# Деления сверху и снизу трека
		for i in range(1, 16):
			var tx: float = track_x + track_w * (float(i) / 16.0)
			var tick_h: float = 4.0 if i % 4 == 0 else 2.0
			var tick_col: Color = UI.TEXT_SECONDARY if i % 4 == 0 else UI.BORDER_DEFAULT
			draw_line(Vector2(tx, y0 - tick_h - 1.0), Vector2(tx, y0 - 1.0), tick_col, 1.0)
			draw_line(Vector2(tx, y1 + 1.0), Vector2(tx, y1 + tick_h + 1.0), tick_col, 1.0)

		# Скошенная рамка трека
		var border_col: Color = UI.BORDER_HOVER if (_hovered or _dragging) else UI.BORDER_DEFAULT
		var outline := PackedVector2Array([
			Vector2(x0 + cut, y0),
			Vector2(x1 - cut, y0),
			Vector2(x1, y0 + cut),
			Vector2(x1, y1 - cut),
			Vector2(x1 - cut, y1),
			Vector2(x0 + cut, y1),
			Vector2(x0, y1 - cut),
			Vector2(x0, y0 + cut),
			Vector2(x0 + cut, y0),
		])
		draw_polyline(outline, border_col, UI.BORDER_W, true)

		# Бегунок (два треугольных указателя + центральная риска)
		var kx: float = track_x + track_w * value
		var active: bool = _hovered or _dragging
		var knob_col: Color = UI.ACCENT_PRIMARY if active else UI.TEXT_PRIMARY
		var tri_w: float = 5.5
		var tri_h: float = 6.0

		draw_line(Vector2(kx, y0), Vector2(kx, y1), UI.BG_MAIN, 3.0)
		draw_line(Vector2(kx, y0), Vector2(kx, y1), knob_col, 1.5)

		var top_tri := PackedVector2Array([
			Vector2(kx - tri_w, y0 - tri_h - 1.0),
			Vector2(kx + tri_w, y0 - tri_h - 1.0),
			Vector2(kx, y0 - 1.0),
		])
		draw_colored_polygon(top_tri, knob_col)
		draw_polyline(PackedVector2Array([top_tri[0], top_tri[1], top_tri[2], top_tri[0]]), UI.BG_MAIN, 1.2, true)

		var bot_tri := PackedVector2Array([
			Vector2(kx - tri_w, y1 + tri_h + 1.0),
			Vector2(kx + tri_w, y1 + tri_h + 1.0),
			Vector2(kx, y1 + 1.0),
		])
		draw_colored_polygon(bot_tri, knob_col)
		draw_polyline(PackedVector2Array([bot_tri[0], bot_tri[1], bot_tri[2], bot_tri[0]]), UI.BG_MAIN, 1.2, true)
