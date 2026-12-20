class_name CalibrationWizard
extends Control

# ==============================================================================
# CalibrationWizard: Мастер калибровки радиоаппаратуры / геймпада (ТЗ Задача A)
# ==============================================================================

signal wizard_completed(thr_axis: int, thr_inv: bool, yaw_axis: int, yaw_inv: bool, pit_axis: int, pit_inv: bool, rol_axis: int, rol_inv: bool, guid: String)
signal range_calibration_completed(ranges: Dictionary)
signal wizard_cancelled

const AxisNormalizerScript = preload("res://scripts/input/axis_normalizer.gd")
const StickVisualizerScript = preload("res://scripts/ui/stick_visualizer.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const I18nScript = preload("res://scripts/core/i18n.gd")

enum WizardState { IDLE, READY, STEP_THR, STEP_YAW, STEP_PIT, STEP_ROL, STEP_RANGE, DONE }

const WIZARD_DETECT_THRESHOLD: float = 0.45
const WIZARD_HOLD_REQUIRED: float = 0.35
const SAMPLE_WINDOW_SEC: float = 0.5
const RANGE_CENTER_SAMPLES: int = 15

var current_state: WizardState = WizardState.IDLE
var current_device_id: int = 0
var current_device_guid: String = ""
var stick_mode_override: int = 0 # 0 = брать из SettingsService.stick_mode, 1..4 = переопределение (для тестов)

var _idle_values: Dictionary = {}
var _hold_time: float = 0.0
var _ready_samples: Dictionary = {} # axis -> Array[float]
var _include_range_step: bool = false
var _range_only_mode: bool = false
var _range_captured: bool = false
var _range_track: Dictionary = {} # ch -> {"axis": int, "min": float, "max": float, "samples": Array}
var detected_ranges: Dictionary = {}

var detected_thr_axis: int = -1
var detected_thr_inv: bool = false
var detected_thr_half: bool = false
var _os_name_override: String = "" # Для автотестов (пусто = реальная OS.get_name())
var detected_yaw_axis: int = -1
var detected_yaw_inv: bool = false
var detected_pit_axis: int = -1
var detected_pit_inv: bool = false
var detected_rol_axis: int = -1
var detected_rol_inv: bool = false

var last_check_snapshot: Dictionary = {}

# UI ссылки (совместимость со сценой и автотестами)
var lbl_step: Label = null
var lbl_desc: Label = null
var lbl_status: Label = null
var btn_action: Button = null
var btn_cancel: Button = null
var btn_skip: Button = null
var visualizer: Node = null

# Автономный Acid Volt UI
var _panel: PanelContainer = null
var _vbox: VBoxContainer = null
var _lbl_mode_badge: Label = null
var _stage_pills: Array[PanelContainer] = []
var _stage_labels: Array[Label] = []
var _internal_visualizer: StickVisualizer = null
var _hold_bar: ProgressBar = null
var _check_panel: PanelContainer = null
var _check_bars: Dictionary = {} # ch -> _WizardAxisBar


class _WizardAxisBar extends Control:
	var label_text: String = ""
	var is_unipolar: bool = false
	var bar_color: Color = UI.ACCENT_PRIMARY
	var norm_value: float = 0.0

	func _init(p_label: String, p_unipolar: bool, p_color: Color) -> void:
		label_text = p_label
		is_unipolar = p_unipolar
		bar_color = p_color
		custom_minimum_size = Vector2(180.0, 22.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func set_norm_value(val: float) -> void:
		var clamped: float = clampf(val, 0.0 if is_unipolar else -1.0, 1.0)
		if is_equal_approx(clamped, norm_value):
			return
		norm_value = clamped
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		if size.x < 40.0 or size.y < 14.0:
			return
		var font: Font = ThemeDB.fallback_font
		var lbl_w: float = 92.0
		var pct_w: float = 46.0
		var track_x: float = lbl_w + 6.0
		var track_w: float = maxf(24.0, size.x - track_x - pct_w - 6.0)
		var track_h: float = 10.0
		var track_y: float = (size.y - track_h) * 0.5
		var track_rect := Rect2(track_x, track_y, track_w, track_h)

		draw_string(font, Vector2(0.0, size.y * 0.5 + 4.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, lbl_w, 12, UI.TEXT_PRIMARY)
		draw_rect(track_rect, UI.BG_MAIN, true)
		draw_rect(track_rect, UI.BORDER_DEFAULT, false, 1.0)

		if is_unipolar:
			var fw: float = clampf(norm_value, 0.0, 1.0) * track_w
			if fw > 0.5:
				draw_rect(Rect2(track_x, track_y, fw, track_h), bar_color, true)
			var pct_txt: String = "%d%%" % int(round(clampf(norm_value, 0.0, 1.0) * 100.0))
			draw_string(font, Vector2(track_x + track_w + 6.0, size.y * 0.5 + 4.0), pct_txt, HORIZONTAL_ALIGNMENT_RIGHT, pct_w, 12, UI.TEXT_SECONDARY)
		else:
			var mid_x: float = track_x + track_w * 0.5
			draw_line(Vector2(mid_x, track_y - 1.0), Vector2(mid_x, track_y + track_h + 1.0), UI.TEXT_SECONDARY, 1.0)
			var half_w: float = track_w * 0.5
			var v: float = clampf(norm_value, -1.0, 1.0)
			if absf(v) > 0.005:
				var fx: float = mid_x if v >= 0.0 else (mid_x + v * half_w)
				var fw: float = absf(v) * half_w
				draw_rect(Rect2(fx, track_y, fw, track_h), bar_color, true)
			var pct_txt: String = "%+d%%" % int(round(v * 100.0))
			draw_string(font, Vector2(track_x + track_w + 6.0, size.y * 0.5 + 4.0), pct_txt, HORIZONTAL_ALIGNMENT_RIGHT, pct_w, 12, UI.TEXT_SECONDARY)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UITheme
	z_index = 30
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	if not item_rect_changed.is_connected(_update_panel_layout):
		item_rect_changed.connect(_update_panel_layout)
	_update_active_device()
	_build_internal_ui_if_needed()
	_update_panel_layout()
	_sync_processing()


func _get_autoload(node_name: String) -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null:
		return (loop as SceneTree).root.get_node_or_null(node_name)
	return null


func _on_visibility_changed() -> void:
	_update_panel_layout()
	_sync_processing()


func _sync_processing() -> void:
	var active: bool = is_inside_tree() and is_visible_in_tree() and current_state != WizardState.IDLE
	set_process(active)


func _make_chamfer_box(fill: Color, border: Color, cut: float, border_w: float = UI.BORDER_W, brackets: bool = false) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = border_w
	sb.cut_size = cut
	sb.corner_brackets = brackets
	return sb


func _build_internal_ui_if_needed() -> void:
	if lbl_step != null:
		return
	if has_node("%LblWizardStep"):
		lbl_step = get_node("%LblWizardStep")
		lbl_desc = get_node_or_null("%LblWizardDesc")
		lbl_status = get_node_or_null("%LblWizardStatus")
		btn_action = get_node_or_null("%BtnWizardAction")
		btn_cancel = get_node_or_null("%BtnWizardCancel")
		btn_skip = get_node_or_null("%BtnWizardSkip")
		if visualizer == null:
			visualizer = get_node_or_null("%StickVisualizer")
		if btn_action:
			btn_action.set_meta("no_ui_click", true)
			if not btn_action.pressed.is_connected(next_step_or_apply):
				btn_action.pressed.connect(next_step_or_apply)
		if btn_cancel:
			btn_cancel.set_meta("no_ui_click", true)
			if not btn_cancel.pressed.is_connected(cancel_wizard):
				btn_cancel.pressed.connect(cancel_wizard)
		if btn_skip:
			btn_skip.set_meta("no_ui_click", true)
			if not btn_skip.pressed.is_connected(skip_step):
				btn_skip.pressed.connect(skip_step)
		return

	# Построение автономного UI в стиле Acid Volt
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dimmer := ColorRect.new()
	dimmer.name = "WizardDimmer"
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.84)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "WizardPanel"
	_panel.custom_minimum_size = Vector2(640.0, 0.0)
	var panel_sb := _make_chamfer_box(UI.BG_PANEL, UI.BORDER_DEFAULT, UI.CUT_PANEL, UI.BORDER_PANEL_W, true)
	panel_sb.shadow_enabled = true
	panel_sb.shadow_color = UI.SHADOW_COLOR
	panel_sb.shadow_offset = UI.SHADOW_OFFSET
	panel_sb.content_margin_left = 22.0
	panel_sb.content_margin_right = 22.0
	panel_sb.content_margin_top = 14.0
	panel_sb.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override("panel", panel_sb)
	center.add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 8)
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_vbox)

	# Заголовок + бейдж Mode
	var header_hb := HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 10)
	_vbox.add_child(header_hb)

	var title := Label.new()
	title.text = I18nScript.t("RADIO CALIBRATION WIZARD")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	header_hb.add_child(title)

	var mode_pill := PanelContainer.new()
	var mode_sb := _make_chamfer_box(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY, UI.CUT_XS, 1.5, false)
	mode_sb.content_margin_left = 10.0
	mode_sb.content_margin_right = 10.0
	mode_sb.content_margin_top = 3.0
	mode_sb.content_margin_bottom = 3.0
	mode_pill.add_theme_stylebox_override("panel", mode_sb)
	header_hb.add_child(mode_pill)

	_lbl_mode_badge = Label.new()
	_lbl_mode_badge.text = "MODE 2"
	_lbl_mode_badge.add_theme_font_size_override("font_size", 12)
	_lbl_mode_badge.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	mode_pill.add_child(_lbl_mode_badge)

	# Верхний индикатор 3 этапов: 1. Стики → 2. Пределы (Range) → 3. Проверка (Check)
	var stages_hb := HBoxContainer.new()
	stages_hb.name = "WizardStageBar"
	stages_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	stages_hb.add_theme_constant_override("separation", 6)
	_vbox.add_child(stages_hb)

	_stage_pills.clear()
	_stage_labels.clear()
	var stage_titles: Array[String] = [
		I18nScript.t("1. STICKS"),
		I18nScript.t("2. LIMITS (RANGE)"),
		I18nScript.t("3. VERIFY (CHECK)"),
	]
	for i: int in range(stage_titles.size()):
		if i > 0:
			var arrow := Label.new()
			arrow.text = "→"
			arrow.add_theme_font_size_override("font_size", 14)
			arrow.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			stages_hb.add_child(arrow)

		var pill := PanelContainer.new()
		pill.name = "StagePill%d" % (i + 1)
		var pill_sb := _make_chamfer_box(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, UI.CUT_XS, 1.5, false)
		pill_sb.content_margin_left = 10.0
		pill_sb.content_margin_right = 10.0
		pill_sb.content_margin_top = 4.0
		pill_sb.content_margin_bottom = 4.0
		pill.add_theme_stylebox_override("panel", pill_sb)
		stages_hb.add_child(pill)

		var pill_lbl := Label.new()
		pill_lbl.text = stage_titles[i]
		pill_lbl.add_theme_font_size_override("font_size", 12)
		pill_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		pill.add_child(pill_lbl)

		_stage_pills.append(pill)
		_stage_labels.append(pill_lbl)

	lbl_step = Label.new()
	lbl_step.text = I18nScript.t("Preparing calibration")
	lbl_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_step.add_theme_font_size_override("font_size", 17)
	lbl_step.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_vbox.add_child(lbl_step)

	lbl_desc = Label.new()
	lbl_desc.text = I18nScript.t("Follow the on-screen instructions")
	lbl_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_desc.add_theme_font_size_override("font_size", 13)
	lbl_desc.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_vbox.add_child(lbl_desc)

	# Встроенный живой визуализатор стиков
	var viz_panel := PanelContainer.new()
	viz_panel.name = "WizardVisualizerPanel"
	var viz_sb := _make_chamfer_box(UI.BG_MAIN, UI.BORDER_DEFAULT, UI.CUT_SM, 1.5, false)
	viz_sb.content_margin_left = 8.0
	viz_sb.content_margin_right = 8.0
	viz_sb.content_margin_top = 4.0
	viz_sb.content_margin_bottom = 4.0
	viz_panel.add_theme_stylebox_override("panel", viz_sb)
	_vbox.add_child(viz_panel)

	_internal_visualizer = StickVisualizerScript.new()
	_internal_visualizer.name = "StickVisualizer"
	_internal_visualizer.custom_minimum_size = Vector2(440.0, 172.0)
	_internal_visualizer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viz_panel.add_child(_internal_visualizer)
	if visualizer == null:
		visualizer = _internal_visualizer

	# Полоса прогресса удержания стика на шагах 1..4
	_hold_bar = ProgressBar.new()
	_hold_bar.name = "HoldProgressBar"
	_hold_bar.min_value = 0.0
	_hold_bar.max_value = 100.0
	_hold_bar.value = 0.0
	_hold_bar.show_percentage = false
	_hold_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_hold_bar.visible = false
	var hb_bg := _make_chamfer_box(UI.BG_MAIN, UI.BORDER_DEFAULT, 2.0, 1.0, false)
	var hb_fill := _make_chamfer_box(UI.ACCENT_PRIMARY, UI.ACCENT_PRIMARY, 2.0, 0.0, false)
	_hold_bar.add_theme_stylebox_override("background", hb_bg)
	_hold_bar.add_theme_stylebox_override("fill", hb_fill)
	_vbox.add_child(_hold_bar)

	# Панель 4 живых полос каналов для интерактивного шага 3 (Check)
	_check_panel = PanelContainer.new()
	_check_panel.name = "WizardCheckBarsPanel"
	_check_panel.visible = false
	var chk_sb := _make_chamfer_box(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, UI.CUT_SM, 1.5, false)
	chk_sb.content_margin_left = 12.0
	chk_sb.content_margin_right = 12.0
	chk_sb.content_margin_top = 6.0
	chk_sb.content_margin_bottom = 6.0
	_check_panel.add_theme_stylebox_override("panel", chk_sb)
	_vbox.add_child(_check_panel)

	var chk_grid := GridContainer.new()
	chk_grid.columns = 2
	chk_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk_grid.add_theme_constant_override("h_separation", 18)
	chk_grid.add_theme_constant_override("v_separation", 4)
	_check_panel.add_child(chk_grid)

	_check_bars.clear()
	var bar_thr := _WizardAxisBar.new(I18nScript.t("Throttle (Thr)"), true, UI.AXIS_THROTTLE)
	var bar_rol := _WizardAxisBar.new(I18nScript.t("Roll"), false, UI.AXIS_ROLL)
	var bar_pit := _WizardAxisBar.new(I18nScript.t("Pitch"), false, UI.AXIS_PITCH)
	var bar_yaw := _WizardAxisBar.new(I18nScript.t("Yaw"), false, UI.AXIS_YAW)
	chk_grid.add_child(bar_thr)
	chk_grid.add_child(bar_rol)
	chk_grid.add_child(bar_pit)
	chk_grid.add_child(bar_yaw)
	_check_bars["thr"] = bar_thr
	_check_bars["rol"] = bar_rol
	_check_bars["pit"] = bar_pit
	_check_bars["yaw"] = bar_yaw

	lbl_status = Label.new()
	lbl_status.text = I18nScript.t("Waiting...")
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_status.add_theme_font_size_override("font_size", 13)
	lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
	_vbox.add_child(lbl_status)

	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 10)
	_vbox.add_child(btn_hbox)

	var btn_cancel_acid := AcidMenuButton.new()
	btn_cancel_acid.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_cancel_acid.text = I18nScript.t("Cancel")
	btn_cancel_acid.custom_minimum_size = Vector2(160.0, UI.BTN_H)
	btn_cancel_acid.set_meta("no_ui_click", true)
	btn_cancel_acid.pressed.connect(cancel_wizard)
	btn_hbox.add_child(btn_cancel_acid)
	btn_cancel = btn_cancel_acid

	var btn_skip_acid := AcidMenuButton.new()
	btn_skip_acid.variant = AcidMenuButton.VariantKind.GHOST
	btn_skip_acid.text = I18nScript.t("Skip")
	btn_skip_acid.custom_minimum_size = Vector2(124.0, UI.BTN_H)
	btn_skip_acid.set_meta("no_ui_click", true)
	btn_skip_acid.pressed.connect(skip_step)
	btn_hbox.add_child(btn_skip_acid)
	btn_skip = btn_skip_acid

	var btn_action_acid := AcidMenuButton.new()
	btn_action_acid.variant = AcidMenuButton.VariantKind.PRIMARY
	btn_action_acid.text = I18nScript.t("Start Calibration")
	btn_action_acid.custom_minimum_size = Vector2(204.0, UI.BTN_H)
	btn_action_acid.set_meta("no_ui_click", true)
	btn_action_acid.pressed.connect(next_step_or_apply)
	btn_hbox.add_child(btn_action_acid)
	btn_action = btn_action_acid

	btn_cancel.focus_neighbor_right = btn_cancel.get_path_to(btn_skip)
	btn_skip.focus_neighbor_left = btn_skip.get_path_to(btn_cancel)
	btn_skip.focus_neighbor_right = btn_skip.get_path_to(btn_action)
	btn_action.focus_neighbor_left = btn_action.get_path_to(btn_skip)

	_update_stage_indicator()


func _update_panel_layout() -> void:
	if _panel == null:
		return
	var avail: Vector2 = size
	if (avail.x <= 1.0 or avail.y <= 1.0) and is_inside_tree():
		avail = get_viewport_rect().size
	if avail.x <= 1.0 or avail.y <= 1.0:
		avail = Vector2(1280.0, 720.0)
	var target_w: float = minf(clampf(avail.x - 24.0, 520.0, 760.0), maxf(320.0, avail.x - 12.0))
	_panel.custom_minimum_size = Vector2(target_w, 0.0)
	var compact: bool = avail.y < 640.0
	if _vbox != null:
		_vbox.add_theme_constant_override("separation", 6 if compact else 10)
	if _internal_visualizer != null:
		_internal_visualizer.custom_minimum_size = Vector2(420.0, 148.0 if compact else 196.0)


func get_current_stage_index() -> int:
	match current_state:
		WizardState.IDLE:
			return 0
		WizardState.READY, WizardState.STEP_THR, WizardState.STEP_YAW, WizardState.STEP_PIT, WizardState.STEP_ROL:
			return 1
		WizardState.STEP_RANGE:
			return 2
		WizardState.DONE:
			return 3
	return 0


func _update_stage_indicator() -> void:
	var mode: int = get_active_stick_mode()
	if _lbl_mode_badge != null:
		_lbl_mode_badge.text = "MODE %d" % mode
	if _stage_pills.size() != 3 or _stage_labels.size() != 3:
		return
	var cur_stage: int = get_current_stage_index()
	var base_titles: Array[String] = [
		I18nScript.t("1. STICKS"),
		I18nScript.t("2. LIMITS (RANGE)"),
		I18nScript.t("3. VERIFY (CHECK)"),
	]
	for i: int in range(3):
		var stage_num: int = i + 1
		var pill: PanelContainer = _stage_pills[i]
		var lbl: Label = _stage_labels[i]
		var sb := pill.get_theme_stylebox("panel") as ChamferStyleBox
		var is_active: bool = (stage_num == cur_stage)
		var is_done: bool = (stage_num < cur_stage)
		if stage_num == 2 and not _include_range_step:
			lbl.text = I18nScript.t("2. LIMITS (SKIP)")
			lbl.add_theme_color_override("font_color", UI.TEXT_DISABLED)
			if sb != null:
				sb.fill_color = UI.BG_PANEL
				sb.border_color = UI.BORDER_DEFAULT
		elif is_active:
			lbl.text = base_titles[i]
			lbl.add_theme_color_override("font_color", UI.TEXT_ON_ACCENT)
			if sb != null:
				sb.fill_color = UI.ACCENT_PRIMARY
				sb.border_color = UI.ACCENT_PRIMARY
		elif is_done:
			lbl.text = "✓ " + base_titles[i]
			lbl.add_theme_color_override("font_color", UI.STATE_SUCCESS)
			if sb != null:
				sb.fill_color = Color("#1B2214")
				sb.border_color = UI.STATE_SUCCESS
		else:
			lbl.text = base_titles[i]
			lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			if sb != null:
				sb.fill_color = UI.BG_PANEL_ALT
				sb.border_color = UI.BORDER_DEFAULT


func _sync_visualizer_mode() -> void:
	var mode: int = get_active_stick_mode()
	if visualizer != null and visualizer.has_method("set_stick_mode"):
		visualizer.set_stick_mode(mode)
	if _internal_visualizer != null and _internal_visualizer != visualizer:
		_internal_visualizer.set_stick_mode(mode)


func _clear_visualizer_ranges() -> void:
	if visualizer != null and visualizer.has_method("clear_range_bounds"):
		visualizer.clear_range_bounds()
	if _internal_visualizer != null and _internal_visualizer != visualizer:
		_internal_visualizer.clear_range_bounds()


func _set_visualizer_sticks(left: Vector2, right: Vector2) -> void:
	if visualizer != null and visualizer.has_method("set_stick_positions"):
		visualizer.set_stick_positions(left, right)
	if _internal_visualizer != null and _internal_visualizer != visualizer:
		_internal_visualizer.set_stick_positions(left, right)


func _set_visualizer_highlight(stick_idx: int, dir: Vector2, text: String = "") -> void:
	if visualizer != null and visualizer.has_method("set_highlight"):
		visualizer.set_highlight(stick_idx, dir, text)
	if _internal_visualizer != null and _internal_visualizer != visualizer:
		_internal_visualizer.set_highlight(stick_idx, dir, text)


func _get_axis_value(ax: int) -> float:
	var router: Node = _get_autoload("InputRouter")
	if router:
		return router.get_axis(ax)
	if current_device_id != -1:
		return Input.get_joy_axis(current_device_id, ax)
	return 0.0


func _has_active_device() -> bool:
	var router: Node = _get_autoload("InputRouter")
	if router:
		return router.has_device()
	return current_device_id != -1


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_update_active_device()
	if _has_active_device():
		if lbl_status:
			var router: Node = _get_autoload("InputRouter")
			var dev_name: String = router.get_device_name() if router else Input.get_joy_name(current_device_id)
			lbl_status.text = I18nScript.t("Radio connected: %s") % dev_name
	else:
		if lbl_status:
			lbl_status.text = I18nScript.t("Radio disconnected! Connect a device.")


func _update_active_device() -> void:
	var router: Node = _get_autoload("InputRouter")
	if router and router.device_id != -1:
		current_device_id = router.device_id
		current_device_guid = router.get_device_guid()
	else:
		current_device_id = -1
		current_device_guid = ""


static func get_step_prompt_for_mode(channel: String, mode: int) -> Dictionary:
	var clamped_mode: int = AxisNormalizerScript.clamp_mode(mode)
	var m: Dictionary = AxisNormalizerScript.get_mode_mapping(clamped_mode)
	var stick_idx: int = 1
	if str(m.get("right_x", "")) == channel or str(m.get("right_y", "")) == channel:
		stick_idx = 2
	var stick_up: String = I18nScript.t("LEFT STICK") if stick_idx == 1 else I18nScript.t("RIGHT STICK")
	var stick_acc: String = I18nScript.t("left stick") if stick_idx == 1 else I18nScript.t("right stick")
	match channel:
		"throttle":
			return {
				"stick_idx": stick_idx,
				"dir": Vector2(0, 1),
				"viz_label": I18nScript.t("Throttle"),
				"step_suffix": I18nScript.t("%s UP (Throttle)") % stick_up,
				"desc": I18nScript.t("Push the %s UP all the way and hold") % stick_acc,
			}
		"yaw":
			return {
				"stick_idx": stick_idx,
				"dir": Vector2(-1, 0),
				"viz_label": "Yaw",
				"step_suffix": I18nScript.t("%s LEFT (Yaw)") % stick_up,
				"desc": I18nScript.t("Move the %s LEFT all the way and hold") % stick_acc,
			}
		"pitch":
			return {
				"stick_idx": stick_idx,
				"dir": Vector2(0, 1),
				"viz_label": "Pitch",
				"step_suffix": I18nScript.t("%s UP (Pitch)") % stick_up,
				"desc": I18nScript.t("Push the %s UP all the way and hold") % stick_acc,
			}
		"roll":
			return {
				"stick_idx": stick_idx,
				"dir": Vector2(1, 0),
				"viz_label": "Roll",
				"step_suffix": I18nScript.t("%s RIGHT (Roll)") % stick_up,
				"desc": I18nScript.t("Move the %s RIGHT all the way and hold") % stick_acc,
			}
	return {
		"stick_idx": stick_idx,
		"dir": Vector2.ZERO,
		"viz_label": "",
		"step_suffix": "",
		"desc": "",
	}


func get_active_stick_mode() -> int:
	if stick_mode_override >= AxisNormalizerScript.MODE_1 and stick_mode_override <= AxisNormalizerScript.MODE_4:
		return stick_mode_override
	var ss: Node = _get_autoload("SettingsService")
	if ss and "stick_mode" in ss:
		return AxisNormalizerScript.clamp_mode(int(ss.stick_mode))
	return AxisNormalizerScript.MODE_2


func _resolve_axis_from_settings(prop_name: String, fallback_axis: int) -> int:
	var ss: Node = _get_autoload("SettingsService")
	if ss and prop_name in ss:
		return int(ss.get(prop_name))
	return fallback_axis


func _resolve_bool_from_settings(prop_name: String, fallback_val: bool) -> bool:
	var ss: Node = _get_autoload("SettingsService")
	if ss and prop_name in ss:
		return bool(ss.get(prop_name))
	return fallback_val


func start_wizard(include_range_step: bool = false) -> void:
	_build_internal_ui_if_needed()
	_update_active_device()
	var mode: int = get_active_stick_mode()
	var gl: Node = _get_autoload("GameLog")
	if gl and gl.is_active(&"INPUT", 1):
		gl.info(&"INPUT", "wizard_started", {
			"has_device": _has_active_device(),
			"device_id": current_device_id,
			"guid": current_device_guid,
			"mode": mode,
			"include_range": include_range_step,
		})
	current_state = WizardState.READY
	_include_range_step = include_range_step
	_range_only_mode = false
	_range_captured = false
	_range_track.clear()
	detected_ranges.clear()
	last_check_snapshot.clear()
	detected_thr_axis = -1
	detected_thr_inv = false
	detected_thr_half = false
	detected_yaw_axis = -1
	detected_yaw_inv = false
	detected_pit_axis = -1
	detected_pit_inv = false
	detected_rol_axis = -1
	detected_rol_inv = false
	_idle_values.clear()
	_ready_samples.clear()
	for i in range(8):
		_ready_samples[i] = []
	_hold_time = 0.0

	visible = true
	_sync_visualizer_mode()
	_clear_visualizer_ranges()
	_set_visualizer_highlight(0, Vector2.ZERO)
	_set_visualizer_sticks(Vector2.ZERO, Vector2.ZERO)

	if _check_panel != null:
		_check_panel.visible = false
	if _hold_bar != null:
		_hold_bar.visible = false
		_hold_bar.value = 0.0

	if lbl_step:
		lbl_step.text = I18nScript.t("Preparing calibration (Mode %d)") % mode
	if lbl_desc:
		lbl_desc.text = I18nScript.t("Keep both sticks still, then click \"Start Calibration\".")
	if lbl_status:
		lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
		if _has_active_device():
			lbl_status.text = I18nScript.t("Radio ready. Hold sticks still.")
		else:
			lbl_status.text = I18nScript.t("Radio not detected. Connect a device.")
	if btn_action:
		btn_action.text = I18nScript.t("Start Calibration")
		btn_action.disabled = false
	if btn_skip:
		btn_skip.disabled = true
	_update_stage_indicator()
	_update_panel_layout()
	_sync_processing()


func start_range_calibration(thr_ax: int = -1, yaw_ax: int = -1, pit_ax: int = -1, rol_ax: int = -1) -> void:
	_build_internal_ui_if_needed()
	_update_active_device()
	_include_range_step = true
	_range_only_mode = true
	_range_captured = false
	_range_track.clear()
	detected_ranges.clear()
	last_check_snapshot.clear()
	detected_thr_axis = thr_ax if thr_ax >= 0 else _resolve_axis_from_settings("axis_throttle", 1)
	detected_yaw_axis = yaw_ax if yaw_ax >= 0 else _resolve_axis_from_settings("axis_yaw", 0)
	detected_pit_axis = pit_ax if pit_ax >= 0 else _resolve_axis_from_settings("axis_pitch", 3)
	detected_rol_axis = rol_ax if rol_ax >= 0 else _resolve_axis_from_settings("axis_roll", 2)
	detected_thr_inv = _resolve_bool_from_settings("inv_throttle", false)
	detected_yaw_inv = _resolve_bool_from_settings("inv_yaw", false)
	detected_pit_inv = _resolve_bool_from_settings("inv_pitch", false)
	detected_rol_inv = _resolve_bool_from_settings("inv_roll", false)
	detected_thr_half = _resolve_bool_from_settings("throttle_half_range", false)
	_hold_time = 0.0
	visible = true
	_update_panel_layout()
	_start_step(WizardState.STEP_RANGE)


func cancel_wizard() -> void:
	var gl: Node = _get_autoload("GameLog")
	if gl and gl.is_active(&"INPUT", 1):
		gl.info(&"INPUT", "wizard_cancelled", {"state": int(current_state)})
	current_state = WizardState.IDLE
	_idle_values.clear()
	_ready_samples.clear()
	_range_track.clear()
	_range_captured = false
	_range_only_mode = false
	_hold_time = 0.0
	visible = false
	_clear_visualizer_ranges()
	_set_visualizer_highlight(0, Vector2.ZERO)
	if _check_panel != null:
		_check_panel.visible = false
	if _hold_bar != null:
		_hold_bar.visible = false
	_sync_processing()
	wizard_cancelled.emit()


func next_step_or_apply() -> void:
	if current_state == WizardState.READY:
		_start_calibration_from_ready()
	elif current_state == WizardState.STEP_RANGE:
		_finish_range_step()
	elif current_state == WizardState.DONE:
		_apply_and_close()


func _start_calibration_from_ready() -> void:
	if not _has_active_device():
		if lbl_status:
			lbl_status.add_theme_color_override("font_color", UI.STATE_DANGER)
			lbl_status.text = I18nScript.t("Radio not connected! Cannot start.")
		return

	# Захват устойчивых базовых значений после явного нажатия кнопки
	_idle_values.clear()
	for ax in range(8):
		var samples: Array = _ready_samples.get(ax, [])
		if samples.size() >= 3:
			var sorted := samples.duplicate()
			sorted.sort()
			var mid_idx: int = sorted.size() / 2
			_idle_values[ax] = sorted[mid_idx]
		else:
			_idle_values[ax] = _get_axis_value(ax)

	_start_step(WizardState.STEP_THR)


func skip_step() -> void:
	match current_state:
		WizardState.STEP_THR:
			_start_step(WizardState.STEP_YAW)
		WizardState.STEP_YAW:
			_start_step(WizardState.STEP_PIT)
		WizardState.STEP_PIT:
			_start_step(WizardState.STEP_ROL)
		WizardState.STEP_ROL:
			if _include_range_step:
				_start_step(WizardState.STEP_RANGE)
			else:
				_start_step(WizardState.DONE)
		WizardState.STEP_RANGE:
			if _range_only_mode:
				cancel_wizard()
			else:
				_start_step(WizardState.DONE)


func _init_range_tracking() -> void:
	var thr_ax: int = detected_thr_axis if detected_thr_axis >= 0 else _resolve_axis_from_settings("axis_throttle", 1)
	var yaw_ax: int = detected_yaw_axis if detected_yaw_axis >= 0 else _resolve_axis_from_settings("axis_yaw", 0)
	var pit_ax: int = detected_pit_axis if detected_pit_axis >= 0 else _resolve_axis_from_settings("axis_pitch", 3)
	var rol_ax: int = detected_rol_axis if detected_rol_axis >= 0 else _resolve_axis_from_settings("axis_roll", 2)
	var mapping: Dictionary = {"thr": thr_ax, "yaw": yaw_ax, "pit": pit_ax, "rol": rol_ax}
	_range_track.clear()
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var ax: int = int(mapping[ch])
		var cur: float = clampf(_get_axis_value(ax), -1.0, 1.0)
		_range_track[ch] = {
			"axis": ax,
			"min": cur,
			"max": cur,
			"samples": [cur],
		}


static func _median_clamped(samples: Array, lo: float, hi: float) -> float:
	if samples.is_empty():
		return clampf((lo + hi) * 0.5, lo, hi)
	var sorted: Array = samples.duplicate()
	sorted.sort()
	var mid: float = float(sorted[sorted.size() / 2])
	return clampf(mid, lo, hi)


func _build_detected_ranges() -> Dictionary:
	var out: Dictionary = {}
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var entry: Dictionary = _range_track.get(ch, {})
		var r_min: float = clampf(float(entry.get("min", -1.0)), -1.0, 1.0)
		var r_max: float = clampf(float(entry.get("max", 1.0)), -1.0, 1.0)
		var lo: float = minf(r_min, r_max)
		var hi: float = maxf(r_min, r_max)
		var r_center: float = 0.0
		if ch == "thr":
			r_center = clampf((lo + hi) * 0.5, lo, hi)
		else:
			var samples: Array = entry.get("samples", [])
			r_center = _median_clamped(samples, lo, hi)
		out["%s_min" % ch] = lo
		out["%s_center" % ch] = r_center
		out["%s_max" % ch] = hi
	return out


func _are_all_range_axes_valid() -> bool:
	if _range_track.size() < 4:
		return false
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var entry: Dictionary = _range_track.get(ch, {})
		var lo: float = float(entry.get("min", 0.0))
		var hi: float = float(entry.get("max", 0.0))
		var center: float = clampf((lo + hi) * 0.5, lo, hi)
		if not AxisNormalizerScript.is_axis_range_valid(lo, center, hi):
			return false
	return true


func _finish_range_step() -> void:
	var candidate: Dictionary = _build_detected_ranges()
	if not AxisNormalizerScript.is_range_dict_valid(candidate):
		if lbl_status:
			lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
			lbl_status.text = I18nScript.t("Travel range too small on one axis! Move both sticks to full limits.")
		return
	detected_ranges = candidate
	_range_captured = true
	_start_step(WizardState.DONE)


func _apply_step_prompt(step_num: int, total_steps: int, channel: String) -> void:
	var prompt: Dictionary = get_step_prompt_for_mode(channel, get_active_stick_mode())
	if lbl_step:
		lbl_step.text = I18nScript.t("Step %d of %d: %s") % [step_num, total_steps, str(prompt["step_suffix"])]
	if lbl_desc:
		lbl_desc.text = str(prompt["desc"])
	_set_visualizer_highlight(int(prompt["stick_idx"]), prompt["dir"] as Vector2, str(prompt["viz_label"]))


func _start_step(step: WizardState) -> void:
	current_state = step
	_hold_time = 0.0
	var total_steps: int = 5 if _include_range_step else 4

	_sync_visualizer_mode()
	if step != WizardState.STEP_RANGE:
		_clear_visualizer_ranges()

	if _check_panel != null:
		_check_panel.visible = (step == WizardState.DONE)
	if _hold_bar != null:
		_hold_bar.visible = step in [WizardState.STEP_THR, WizardState.STEP_YAW, WizardState.STEP_PIT, WizardState.STEP_ROL]
		_hold_bar.value = 0.0

	if btn_skip:
		btn_skip.disabled = (step == WizardState.DONE)
	if btn_action:
		if step == WizardState.DONE:
			btn_action.text = I18nScript.t("Apply & Save")
			btn_action.disabled = false
		elif step == WizardState.STEP_RANGE:
			btn_action.text = I18nScript.t("Finish Range")
			btn_action.disabled = true
		else:
			btn_action.text = I18nScript.t("Start Calibration")
			btn_action.disabled = true

	match step:
		WizardState.STEP_THR:
			_apply_step_prompt(1, total_steps, "throttle")
			if lbl_status:
				lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
		WizardState.STEP_YAW:
			_apply_step_prompt(2, total_steps, "yaw")
		WizardState.STEP_PIT:
			_apply_step_prompt(3, total_steps, "pitch")
		WizardState.STEP_ROL:
			_apply_step_prompt(4, total_steps, "roll")
		WizardState.STEP_RANGE:
			_init_range_tracking()
			if lbl_step:
				lbl_step.text = I18nScript.t("Stick Limits (Range)") if _range_only_mode else I18nScript.t("Step 5 of 5: Stick Limits (Range)")
			if lbl_desc:
				lbl_desc.text = I18nScript.t("Move both sticks around all outer corners/edges, then return them to center.")
			if lbl_status:
				lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
				lbl_status.text = I18nScript.t("Measuring limits... Circle both sticks to their full endpoints.")
			_set_visualizer_highlight(0, Vector2.ZERO)
		WizardState.DONE:
			if lbl_step:
				lbl_step.text = I18nScript.t("Step 3: Verify Sticks (Check)")
			if lbl_desc:
				if _range_only_mode:
					lbl_desc.text = I18nScript.t("Limits: Thr [%.2f..%.2f] | Yaw [%.2f..%.2f] | Pitch [%.2f..%.2f] | Roll [%.2f..%.2f]") % [
						float(detected_ranges.get("thr_min", -1.0)), float(detected_ranges.get("thr_max", 1.0)),
						float(detected_ranges.get("yaw_min", -1.0)), float(detected_ranges.get("yaw_max", 1.0)),
						float(detected_ranges.get("pit_min", -1.0)), float(detected_ranges.get("pit_max", 1.0)),
						float(detected_ranges.get("rol_min", -1.0)), float(detected_ranges.get("rol_max", 1.0)),
					]
				else:
					var base_desc: String = I18nScript.t("Thr: Axis %d (Inv: %s) | Yaw: Axis %d (Inv: %s) | Pitch: Axis %d (Inv: %s) | Roll: Axis %d (Inv: %s)") % [
						detected_thr_axis, str(detected_thr_inv),
						detected_yaw_axis, str(detected_yaw_inv),
						detected_pit_axis, str(detected_pit_inv),
						detected_rol_axis, str(detected_rol_inv)
					]
					if _range_captured:
						base_desc += I18nScript.t(" | Range captured")
					lbl_desc.text = base_desc
			_set_visualizer_highlight(0, Vector2.ZERO)
			if lbl_status:
				lbl_status.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
				lbl_status.text = I18nScript.t("Move both sticks to verify directions, then click \"Apply & Save\".")
			_process_check_step()
			if btn_action != null and btn_action.is_visible_in_tree():
				btn_action.grab_focus()
	_update_stage_indicator()
	_sync_processing()


func _process(delta: float) -> void:
	if current_state == WizardState.IDLE:
		return

	if current_state == WizardState.DONE:
		if not _has_active_device():
			if lbl_status:
				lbl_status.add_theme_color_override("font_color", UI.STATE_DANGER)
				lbl_status.text = I18nScript.t("Radio disconnected! Connect a device.")
			return
		_process_check_step()
		return

	if not _has_active_device():
		if lbl_status:
			lbl_status.add_theme_color_override("font_color", UI.STATE_DANGER)
			lbl_status.text = I18nScript.t("Radio disconnected! Connect a device.")
		_hold_time = 0.0
		if _hold_bar != null:
			_hold_bar.value = 0.0
		return

	# В режиме READY собираем фоновые выборки стабильности
	if current_state == WizardState.READY:
		for ax in range(8):
			var arr: Array = _ready_samples.get(ax, [])
			arr.append(_get_axis_value(ax))
			if arr.size() > 30:
				arr.pop_front()
			_ready_samples[ax] = arr
		return

	# Шаг замера пределов (Range)
	if current_state == WizardState.STEP_RANGE:
		_process_range_step()
		return

	var lx: float = _get_axis_value(0)
	var ly: float = _get_axis_value(1)
	var rx: float = _get_axis_value(2)
	var ry: float = _get_axis_value(3)
	_set_visualizer_sticks(Vector2(lx, -ly), Vector2(rx, -ry))

	# Поиск оси с максимальным отклонением от нейтрали
	var best_axis: int = -1
	var best_delta: float = 0.0
	for ax in range(8):
		var base: float = float(_idle_values.get(ax, 0.0))
		var cur: float = _get_axis_value(ax)
		var diff: float = cur - base
		if absf(diff) > WIZARD_DETECT_THRESHOLD and absf(diff) > absf(best_delta):
			best_axis = ax
			best_delta = diff

	if best_axis == -1:
		_hold_time = 0.0
		if _hold_bar != null:
			_hold_bar.value = 0.0
		if lbl_status:
			lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
			lbl_status.text = I18nScript.t("Waiting for stick movement...")
		return

	# Исключаем повторное использование оси
	var used: Array[int] = [detected_thr_axis, detected_yaw_axis, detected_pit_axis, detected_rol_axis]
	if best_axis in used and best_axis != -1:
		if lbl_status:
			lbl_status.add_theme_color_override("font_color", UI.STATE_DANGER)
			lbl_status.text = I18nScript.t("Axis %d was already assigned on a previous step!") % best_axis
		_hold_time = 0.0
		if _hold_bar != null:
			_hold_bar.value = 0.0
		return

	_hold_time += delta
	var progress_pct: int = int(clampf(_hold_time / WIZARD_HOLD_REQUIRED * 100.0, 0.0, 100.0))
	if _hold_bar != null:
		_hold_bar.value = float(progress_pct)
	if lbl_status:
		lbl_status.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		lbl_status.text = I18nScript.t("Axis %d (delta: %+.2f) — Hold... %d%%") % [best_axis, best_delta, progress_pct]

	if _hold_time >= WIZARD_HOLD_REQUIRED:
		# Для Yaw движение влево (дельта < 0 -> inv = false, дельта > 0 -> inv = true)
		var detected_inv: bool = (best_delta > 0.0) if current_state == WizardState.STEP_YAW else (best_delta < 0.0)
		match current_state:
			WizardState.STEP_THR:
				detected_thr_axis = best_axis
				detected_thr_inv = detected_inv
				var base_val: float = float(_idle_values.get(best_axis, 0.0))
				var os_name: String = _os_name_override if not _os_name_override.is_empty() else OS.get_name()
				detected_thr_half = (os_name == "Linux") and absf(base_val) < 0.35 and absf(best_delta) > 0.45
				_start_step(WizardState.STEP_YAW)
			WizardState.STEP_YAW:
				detected_yaw_axis = best_axis
				detected_yaw_inv = detected_inv
				_start_step(WizardState.STEP_PIT)
			WizardState.STEP_PIT:
				detected_pit_axis = best_axis
				detected_pit_inv = detected_inv
				_start_step(WizardState.STEP_ROL)
			WizardState.STEP_ROL:
				detected_rol_axis = best_axis
				detected_rol_inv = detected_inv
				if _include_range_step:
					_start_step(WizardState.STEP_RANGE)
				else:
					_start_step(WizardState.DONE)


func _build_visual_range_bounds(mode: int) -> Dictionary:
	var m: Dictionary = AxisNormalizerScript.get_mode_mapping(mode)
	var ch_to_short := {"throttle": "thr", "yaw": "yaw", "pitch": "pit", "roll": "rol"}
	var inv_map := {
		"thr": detected_thr_inv,
		"yaw": detected_yaw_inv,
		"pit": detected_pit_inv,
		"rol": detected_rol_inv,
	}
	var out: Dictionary = {"valid": {}}
	var valid_dict: Dictionary = {}
	for slot: String in ["left_x", "left_y", "right_x", "right_y"]:
		var full_ch: String = str(m.get(slot, "yaw"))
		var short_ch: String = str(ch_to_short.get(full_ch, "yaw"))
		var entry: Dictionary = _range_track.get(short_ch, {})
		var lo: float = clampf(float(entry.get("min", 0.0)), -1.0, 1.0)
		var hi: float = clampf(float(entry.get("max", 0.0)), -1.0, 1.0)
		var center: float = clampf((lo + hi) * 0.5, lo, hi)
		var is_ok: bool = AxisNormalizerScript.is_axis_range_valid(lo, center, hi)
		valid_dict[slot] = is_ok
		if bool(inv_map.get(short_ch, false)):
			out[slot] = Vector2(-hi, -lo)
		else:
			out[slot] = Vector2(lo, hi)
	out["valid"] = valid_dict
	return out


func _process_range_step() -> void:
	if _range_track.is_empty():
		_init_range_tracking()

	var norm_vals: Dictionary = {"thr": -1.0, "yaw": 0.0, "pit": 0.0, "rol": 0.0}
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var entry: Dictionary = _range_track.get(ch, {})
		var ax: int = int(entry.get("axis", 0))
		var cur: float = clampf(_get_axis_value(ax), -1.0, 1.0)
		var lo: float = minf(float(entry.get("min", cur)), cur)
		var hi: float = maxf(float(entry.get("max", cur)), cur)
		entry["min"] = lo
		entry["max"] = hi
		var samples: Array = entry.get("samples", [])
		samples.append(cur)
		if samples.size() > RANGE_CENTER_SAMPLES:
			samples.pop_front()
		entry["samples"] = samples
		_range_track[ch] = entry

		if ch == "thr":
			norm_vals[ch] = AxisNormalizerScript.normalize_throttle_axis(cur, lo, (lo + hi) * 0.5, hi, detected_thr_inv, detected_thr_half)
		else:
			var inv: bool = detected_yaw_inv if ch == "yaw" else (detected_pit_inv if ch == "pit" else detected_rol_inv)
			norm_vals[ch] = AxisNormalizerScript.normalize_centered_axis(cur, lo, _median_clamped(samples, lo, hi), hi, inv)

	var mode: int = get_active_stick_mode()
	var sticks: Dictionary = AxisNormalizerScript.channels_to_sticks(
		mode,
		float(norm_vals["thr"]),
		float(norm_vals["yaw"]),
		float(norm_vals["pit"]),
		float(norm_vals["rol"])
	)
	_set_visualizer_sticks(sticks["left"] as Vector2, sticks["right"] as Vector2)

	var bounds: Dictionary = _build_visual_range_bounds(mode)
	if visualizer != null and visualizer.has_method("set_range_bounds"):
		visualizer.set_range_bounds(bounds)
	if _internal_visualizer != null and _internal_visualizer != visualizer:
		_internal_visualizer.set_range_bounds(bounds)

	var all_ok: bool = _are_all_range_axes_valid()
	if btn_action:
		btn_action.disabled = not all_ok
	if lbl_status:
		if all_ok:
			lbl_status.add_theme_color_override("font_color", UI.STATE_SUCCESS)
			lbl_status.text = I18nScript.t("All 4 axes captured! Center your sticks and click \"Finish Range\".")
		else:
			lbl_status.add_theme_color_override("font_color", UI.STATE_WARNING)
			var t_e: Dictionary = _range_track["thr"]
			var y_e: Dictionary = _range_track["yaw"]
			var p_e: Dictionary = _range_track["pit"]
			var r_e: Dictionary = _range_track["rol"]
			lbl_status.text = I18nScript.t("Thr[%.2f..%.2f] Yaw[%.2f..%.2f] Pitch[%.2f..%.2f] Roll[%.2f..%.2f]") % [
				float(t_e["min"]), float(t_e["max"]),
				float(y_e["min"]), float(y_e["max"]),
				float(p_e["min"]), float(p_e["max"]),
				float(r_e["min"]), float(r_e["max"]),
			]


func _process_check_step() -> void:
	var thr_ax: int = detected_thr_axis if detected_thr_axis >= 0 else _resolve_axis_from_settings("axis_throttle", 1)
	var yaw_ax: int = detected_yaw_axis if detected_yaw_axis >= 0 else _resolve_axis_from_settings("axis_yaw", 0)
	var pit_ax: int = detected_pit_axis if detected_pit_axis >= 0 else _resolve_axis_from_settings("axis_pitch", 3)
	var rol_ax: int = detected_rol_axis if detected_rol_axis >= 0 else _resolve_axis_from_settings("axis_roll", 2)

	var thr_inv: bool = detected_thr_inv if detected_thr_axis >= 0 else _resolve_bool_from_settings("inv_throttle", false)
	var yaw_inv: bool = detected_yaw_inv if detected_yaw_axis >= 0 else _resolve_bool_from_settings("inv_yaw", false)
	var pit_inv: bool = detected_pit_inv if detected_pit_axis >= 0 else _resolve_bool_from_settings("inv_pitch", false)
	var rol_inv: bool = detected_rol_inv if detected_rol_axis >= 0 else _resolve_bool_from_settings("inv_roll", false)
	var thr_half: bool = detected_thr_half if detected_thr_axis >= 0 else _resolve_bool_from_settings("throttle_half_range", false)

	var ranges: Dictionary = {}
	if _range_captured and not detected_ranges.is_empty():
		ranges = detected_ranges
	else:
		var ss: Node = _get_autoload("SettingsService")
		if ss != null and ss.has_method("get_calibration_range_dict"):
			var r_v: Variant = ss.get_calibration_range_dict()
			if r_v is Dictionary:
				ranges = r_v as Dictionary

	var thr_raw: float = clampf(_get_axis_value(thr_ax), -1.0, 1.0)
	var yaw_raw: float = clampf(_get_axis_value(yaw_ax), -1.0, 1.0)
	var pit_raw: float = clampf(_get_axis_value(pit_ax), -1.0, 1.0)
	var rol_raw: float = clampf(_get_axis_value(rol_ax), -1.0, 1.0)

	var thr: float = AxisNormalizerScript.normalize_throttle_axis(
		thr_raw,
		float(ranges.get("thr_min", -1.0)),
		float(ranges.get("thr_center", 0.0)),
		float(ranges.get("thr_max", 1.0)),
		thr_inv,
		thr_half
	)
	var yaw: float = AxisNormalizerScript.normalize_centered_axis(
		yaw_raw,
		float(ranges.get("yaw_min", -1.0)),
		float(ranges.get("yaw_center", 0.0)),
		float(ranges.get("yaw_max", 1.0)),
		yaw_inv
	)
	var pit: float = AxisNormalizerScript.normalize_centered_axis(
		pit_raw,
		float(ranges.get("pit_min", -1.0)),
		float(ranges.get("pit_center", 0.0)),
		float(ranges.get("pit_max", 1.0)),
		pit_inv
	)
	var rol: float = AxisNormalizerScript.normalize_centered_axis(
		rol_raw,
		float(ranges.get("rol_min", -1.0)),
		float(ranges.get("rol_center", 0.0)),
		float(ranges.get("rol_max", 1.0)),
		rol_inv
	)

	var thr_unit: float = AxisNormalizerScript.throttle_to_unit(thr)
	var sticks: Dictionary = AxisNormalizerScript.channels_to_sticks(get_active_stick_mode(), thr, yaw, pit, rol)
	var left_v: Vector2 = sticks["left"] as Vector2
	var right_v: Vector2 = sticks["right"] as Vector2
	_set_visualizer_sticks(left_v, right_v)

	if _check_bars.has("thr"):
		(_check_bars["thr"] as _WizardAxisBar).set_norm_value(thr_unit)
	if _check_bars.has("rol"):
		(_check_bars["rol"] as _WizardAxisBar).set_norm_value(rol)
	if _check_bars.has("pit"):
		(_check_bars["pit"] as _WizardAxisBar).set_norm_value(pit)
	if _check_bars.has("yaw"):
		(_check_bars["yaw"] as _WizardAxisBar).set_norm_value(yaw)

	last_check_snapshot = {
		"thr": thr,
		"thr_unit": thr_unit,
		"yaw": yaw,
		"pit": pit,
		"rol": rol,
		"left": left_v,
		"right": right_v,
	}


func _apply_and_close() -> void:
	visible = false
	var router: Node = _get_autoload("InputRouter")
	var guid: String = router.get_device_guid() if (router and router.get_device_guid() != "") else current_device_guid
	var gl: Node = _get_autoload("GameLog")
	if gl and gl.is_active(&"INPUT", 1):
		gl.info(&"INPUT", "wizard_completed", {
			"thr": detected_thr_axis,
			"yaw": detected_yaw_axis,
			"pit": detected_pit_axis,
			"rol": detected_rol_axis,
			"thr_half": detected_thr_half,
			"range_captured": _range_captured,
			"range_only": _range_only_mode,
			"guid": guid,
		})
	if _range_captured and not detected_ranges.is_empty():
		range_calibration_completed.emit(detected_ranges.duplicate())
	if not _range_only_mode:
		wizard_completed.emit(
			detected_thr_axis, detected_thr_inv,
			detected_yaw_axis, detected_yaw_inv,
			detected_pit_axis, detected_pit_inv,
			detected_rol_axis, detected_rol_inv,
			guid
		)
	current_state = WizardState.IDLE
	_clear_visualizer_ranges()
	if _check_panel != null:
		_check_panel.visible = false
	if _hold_bar != null:
		_hold_bar.visible = false
	_sync_processing()
