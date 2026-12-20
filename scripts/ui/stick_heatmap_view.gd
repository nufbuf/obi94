class_name StickHeatmapView extends VBoxContainer
const I18nScript = preload("res://scripts/core/i18n.gd")

## Виджет тепловой карты стиков 64x64 (левый и правый) с компактным периодом и инсайтами.

signal period_changed(days_back: int)

const CalcScript = preload("res://scripts/stats/player_stats_calculator.gd")

const PERIOD_VALUES: Array[int] = [0, 7, 30, -1]
const PERIOD_LABELS: Array[String] = ["Session", "7 days", "30 days", "All time"]

var current_days_back: int = -1

var _top_panel: PanelContainer = null
var _hint_lbl: Label = null
var _left_canvas: _StickGridCanvas = null
var _right_canvas: _StickGridCanvas = null
var _period_btns: Array[Button] = []
var _lbl_insight_throttle: Label = null
var _lbl_insight_balance: Label = null

func _ready() -> void:
	add_theme_constant_override("separation", UI.SPACE_8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()

func _build_ui() -> void:
	# Компактная строка выбора периода (чип-кнопки в стиле Acid Volt)
	_top_panel = PanelContainer.new()
	_top_panel.theme_type_variation = &"PanelCard"
	add_child(_top_panel)

	var top_mg := MarginContainer.new()
	top_mg.add_theme_constant_override("margin_left", 12)
	top_mg.add_theme_constant_override("margin_right", 12)
	top_mg.add_theme_constant_override("margin_top", 6)
	top_mg.add_theme_constant_override("margin_bottom", 6)
	_top_panel.add_child(top_mg)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", UI.SPACE_8)
	top_mg.add_child(hdr_hb)

	var title_lbl := Label.new()
	title_lbl.text = I18nScript.t("PERIOD:")
	title_lbl.theme_type_variation = &"LabelCaption"
	title_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr_hb.add_child(title_lbl)

	for i in range(PERIOD_LABELS.size()):
		var btn := Button.new()
		btn.text = I18nScript.t(PERIOD_LABELS[i])
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(0.0, 34.0)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(_on_period_btn_pressed.bind(i))
		hdr_hb.add_child(btn)
		_period_btns.append(btn)

	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_hb.add_child(hdr_sp)

	_hint_lbl = Label.new()
	_hint_lbl.text = ""
	_hint_lbl.theme_type_variation = &"LabelCaption"
	_hint_lbl.add_theme_color_override("font_color", UI.STATE_WARNING)
	_hint_lbl.visible = false
	hdr_hb.add_child(_hint_lbl)

	# Две тепловые карты рядом
	var grids_hb := HBoxContainer.new()
	grids_hb.add_theme_constant_override("separation", UI.SPACE_16)
	grids_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grids_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(grids_hb)

	_left_canvas = _create_stick_card(grids_hb, I18nScript.t("LEFT STICK"), I18nScript.t("Throttle / Yaw"))
	_right_canvas = _create_stick_card(grids_hb, I18nScript.t("RIGHT STICK"), I18nScript.t("Roll / Pitch"))

	# 2 простых инсайта под стиками (средний газ и баланс стика)
	var insights_hb := HBoxContainer.new()
	insights_hb.add_theme_constant_override("separation", UI.SPACE_16)
	insights_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(insights_hb)

	_lbl_insight_throttle = _create_insight_card(insights_hb, I18nScript.t("AVG THROTTLE"))
	_lbl_insight_balance = _create_insight_card(insights_hb, I18nScript.t("RIGHT STICK BALANCE"))

	# Компактная легенда шкалы времени
	var leg_hb := HBoxContainer.new()
	leg_hb.add_theme_constant_override("separation", UI.SPACE_8)
	leg_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(leg_hb)

	var l_low := Label.new()
	l_low.text = I18nScript.t("1 pass")
	l_low.theme_type_variation = &"LabelCaption"
	l_low.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	leg_hb.add_child(l_low)

	var grad_bar := _StickLegendBar.new()
	grad_bar.custom_minimum_size = Vector2(180, 10)
	grad_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leg_hb.add_child(grad_bar)

	var l_mid := Label.new()
	l_mid.text = I18nScript.t("Frequent")
	l_mid.theme_type_variation = &"LabelCaption"
	l_mid.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	leg_hb.add_child(l_mid)

	var l_sep := Label.new()
	l_sep.text = "•"
	l_sep.theme_type_variation = &"LabelCaption"
	l_sep.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	leg_hb.add_child(l_sep)

	var l_peak := Label.new()
	l_peak.text = I18nScript.t("Very frequent (12+ passes)")
	l_peak.theme_type_variation = &"LabelCaption"
	l_peak.add_theme_color_override("font_color", UI.STATE_DANGER_HOVER)
	leg_hb.add_child(l_peak)

	_update_period_highlight()

func _create_insight_card(parent: Control, caption: String) -> Label:
	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 14)
	mg.add_theme_constant_override("margin_right", 14)
	mg.add_theme_constant_override("margin_top", 8)
	mg.add_theme_constant_override("margin_bottom", 8)
	card.add_child(mg)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", UI.SPACE_8)
	mg.add_child(hb)

	var cap := Label.new()
	cap.text = caption + ":"
	cap.theme_type_variation = &"LabelCaption"
	cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	hb.add_child(cap)

	var val := Label.new()
	val.text = I18nScript.t("No data")
	val.theme_type_variation = &"LabelBody"
	val.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val.clip_text = true
	val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hb.add_child(val)
	return val

func _create_stick_card(parent: Control, title: String, subtitle: String) -> _StickGridCanvas:
	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(card)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", UI.SPACE_16)
	mg.add_theme_constant_override("margin_right", UI.SPACE_16)
	mg.add_theme_constant_override("margin_top", UI.SPACE_8)
	mg.add_theme_constant_override("margin_bottom", UI.SPACE_8)
	card.add_child(mg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_4)
	mg.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var lbl_t := Label.new()
	lbl_t.text = title
	lbl_t.theme_type_variation = &"LabelBody"
	lbl_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl_t)

	var lbl_s := Label.new()
	lbl_s.text = subtitle
	lbl_s.theme_type_variation = &"LabelCaption"
	lbl_s.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	hdr.add_child(lbl_s)

	var canvas := _StickGridCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(200, 190)
	vb.add_child(canvas)
	return canvas

func set_period_selector_visible(vis: bool) -> void:
	if _top_panel != null:
		_top_panel.visible = vis

func set_period_days(days_back: int, emit_sig: bool = false) -> void:
	var idx: int = PERIOD_VALUES.find(days_back)
	if idx < 0:
		idx = PERIOD_VALUES.size() - 1
	current_days_back = PERIOD_VALUES[idx]
	_update_period_highlight()
	if emit_sig:
		period_changed.emit(current_days_back)

func set_heatmaps(left_bins: Array, right_bins: Array, tick_hz: float = 120.0, empty_override: String = "") -> void:
	var empty_msg: String = empty_override if not empty_override.is_empty() else (I18nScript.t("No flights in the current session yet") if current_days_back == 0 else I18nScript.t("No data for period"))
	# Время налёта берём из честного счётчика реальных тиков (последний элемент), а не из суммы клеток
	var ticks: int = 0
	if left_bins.size() > PlayerStatsStore.STICK_TICKS_IDX:
		ticks = int(left_bins[PlayerStatsStore.STICK_TICKS_IDX])
	if _left_canvas != null:
		_left_canvas.empty_message = empty_msg
		_left_canvas.set_bins(left_bins)
	if _right_canvas != null:
		_right_canvas.empty_message = empty_msg
		_right_canvas.set_bins(right_bins)

	var ins: Dictionary = CalcScript.compute_stick_insights(left_bins, right_bins)
	if _lbl_insight_throttle != null:
		_lbl_insight_throttle.text = str(ins.get("throttle_text", I18nScript.t("No data")))
		var has_l: bool = bool(ins.get("has_left_data", false))
		_lbl_insight_throttle.add_theme_color_override("font_color", UI.AXIS_THROTTLE if has_l else UI.TEXT_SECONDARY)
	if _lbl_insight_balance != null:
		_lbl_insight_balance.text = str(ins.get("balance_text", I18nScript.t("No data")))
		var has_r: bool = bool(ins.get("has_right_data", false))
		_lbl_insight_balance.add_theme_color_override("font_color", UI.STATE_FREEZE if has_r else UI.TEXT_SECONDARY)

	if _hint_lbl != null:
		var hz: float = maxf(1.0, tick_hz)
		if ticks > 0 and float(ticks) < 15.0 * hz:
			var sec: int = maxi(1, int(roundf(float(ticks) / hz)))
			_hint_lbl.text = I18nScript.t("Low data (~%d sec) — fly longer for an accurate map") % sec
			_hint_lbl.visible = true
		else:
			_hint_lbl.visible = false

func get_insights_texts() -> Dictionary:
	return {
		"throttle": _lbl_insight_throttle.text if _lbl_insight_throttle != null else "",
		"balance": _lbl_insight_balance.text if _lbl_insight_balance != null else "",
	}

func _on_period_btn_pressed(idx: int) -> void:
	if idx < 0 or idx >= PERIOD_VALUES.size():
		return
	var new_days: int = PERIOD_VALUES[idx]
	if new_days == current_days_back:
		return
	current_days_back = new_days
	_update_period_highlight()
	period_changed.emit(current_days_back)

func _style_period_chip(b: Button, active: bool) -> void:
	if b == null:
		return
	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.16) if active else UI.BG_PANEL
	sb_n.border_color = UI.ACCENT_PRIMARY if active else UI.BORDER_DEFAULT
	sb_n.border_width = UI.BORDER_W if active else 1.5
	sb_n.cut_size = UI.CUT_SM
	sb_n.content_margin_left = 12.0
	sb_n.content_margin_right = 12.0
	sb_n.content_margin_top = 4.0
	sb_n.content_margin_bottom = 4.0
	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.24) if active else UI.BG_PANEL_ALT
	sb_h.border_color = UI.ACCENT_PRIMARY if active else UI.BORDER_HOVER
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_h)
	var fg: Color = UI.ACCENT_PRIMARY if active else UI.TEXT_SECONDARY
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY if active else UI.TEXT_PRIMARY)
	b.add_theme_color_override("font_pressed_color", fg)

func _update_period_highlight() -> void:
	var idx: int = PERIOD_VALUES.find(current_days_back)
	if idx < 0:
		idx = PERIOD_VALUES.size() - 1
	for i in range(_period_btns.size()):
		_style_period_chip(_period_btns[i], i == idx)


class _StickGridCanvas extends Control:
	const GRID := 64
	## Сколько проходов считаем «очень часто» (красный). Ниже этого порога шкала линейная.
	const MIN_REF_PASSES := 12
	var empty_message: String = I18nScript.t("No data for period")
	var _bins: Array[int] = []
	var _max_val: int = 0
	var _total_samples: int = 0
	var _ref_val: int = MIN_REF_PASSES

	func set_bins(raw: Array) -> void:
		_bins.resize(GRID * GRID)
		_bins.fill(0)
		_max_val = 0
		_total_samples = 0
		var nonzero := PackedInt32Array()
		var lim: int = mini(raw.size(), GRID * GRID)
		for i in range(lim):
			var v: int = int(raw[i])
			_bins[i] = v
			_total_samples += v
			if v > 0:
				nonzero.append(v)
			if v > _max_val:
				_max_val = v
		# Опора шкалы — 98-й перцентиль (одиночный выброс не гасит остальные клетки)
		_ref_val = MIN_REF_PASSES
		if nonzero.size() > 0:
			nonzero.sort()
			var p_idx: int = clampi(int(float(nonzero.size()) * 0.98), 0, nonzero.size() - 1)
			_ref_val = maxi(MIN_REF_PASSES, nonzero[p_idx])
		queue_redraw()

	func _heat_color(norm: float) -> Color:
		if norm <= 0.001:
			return Color(0.08, 0.085, 0.095, 0.85)
		# Плавный градиент: тёмно-зелёный -> Acid Volt (#C8FF1A) -> оранжево-красный пик
		if norm < 0.55:
			var t: float = norm / 0.55
			return Color(0.08, 0.16, 0.10, 0.95).lerp(UI.ACCENT_PRIMARY, t)
		var t2: float = (norm - 0.55) / 0.45
		return UI.ACCENT_PRIMARY.lerp(UI.STATE_DANGER_HOVER, t2)

	func _draw() -> void:
		var side: float = minf(size.x, size.y) - 8.0
		if side < 40.0:
			return
		var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
		var cell: float = side / float(GRID)

		# Рамка поля
		draw_rect(Rect2(origin, Vector2(side, side)), UI.BG_MAIN, true)

		var ref_span: float = float(maxi(1, _ref_val - 1))
		for by in range(GRID):
			for bx in range(GRID):
				var v: int = _bins[by * GRID + bx] if _bins.size() == GRID * GRID else 0
				# Линейная шкала по числу проходов: 1 проход = заметный минимум, ref и больше = красный
				var norm: float = (0.10 + 0.90 * clampf(float(v - 1) / ref_span, 0.0, 1.0)) if v > 0 else 0.0
				var col: Color = _heat_color(norm)
				# Y=+1.0 (by=15) сверху, Y=-1.0 (by=0) снизу
				var draw_row: int = (GRID - 1) - by
				var pad_px: float = 0.5 if cell >= 6.0 else 0.0
				var rect := Rect2(
					origin.x + float(bx) * cell + pad_px,
					origin.y + float(draw_row) * cell + pad_px,
					maxf(1.0, cell - pad_px * 2.0),
					maxf(1.0, cell - pad_px * 2.0)
				)
				draw_rect(rect, col, true)

		# Оси перекрестия и граница
		var mid := origin + Vector2(side * 0.5, side * 0.5)
		var cross_col := Color(0.95, 0.95, 0.95, 0.25)
		draw_line(Vector2(origin.x, mid.y), Vector2(origin.x + side, mid.y), cross_col, 1.0)
		draw_line(Vector2(mid.x, origin.y), Vector2(mid.x, origin.y + side), cross_col, 1.0)
		draw_rect(Rect2(origin, Vector2(side, side)), UI.BORDER_DEFAULT, false, 1.5)

		if _total_samples == 0:
			var font: Font = get_theme_default_font()
			var sz: Vector2 = font.get_string_size(empty_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
			draw_string(font, mid - Vector2(sz.x * 0.5, -5.0), empty_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.TEXT_SECONDARY)


class _StickLegendBar extends Control:
	func _draw() -> void:
		var steps: int = 24
		var w: float = size.x / float(steps)
		for i in range(steps):
			var norm: float = float(i) / float(steps - 1)
			var col: Color
			if norm < 0.55:
				col = Color(0.08, 0.16, 0.10, 0.95).lerp(UI.ACCENT_PRIMARY, norm / 0.55)
			else:
				col = UI.ACCENT_PRIMARY.lerp(UI.STATE_DANGER_HOVER, (norm - 0.55) / 0.45)
			draw_rect(Rect2(float(i) * w, 0.0, w + 0.5, size.y), col, true)
		draw_rect(Rect2(Vector2.ZERO, size), UI.BORDER_DEFAULT, false, 1.0)
