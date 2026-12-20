class_name RatesView
extends VBoxContainer
## Единый экран настройки рейтов: 2 уровня («Для новичков» / «Для профи»),
## симметричный график отклика -100%..+100%, кривая газа и живая телеметрия стика.

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const RateProfileScript = preload("res://scripts/resources/rate_profile.gd")
const RateAxisConfigScript = preload("res://scripts/resources/rate_axis_config.gd")
const RateMathScript = preload("res://scripts/core/rate_math.gd")
const RateCurvePreviewScript = preload("res://scripts/ui/rate_curve_preview.gd")
const ThrottleCurveViewScript = preload("res://ui/controller/throttle_curve_view.gd")
const RateProfilesHelperScript = preload("res://ui/controller/rate_profiles_helper.gd")
const NumericStepperScript = preload("res://ui/components/numeric_stepper.gd")
const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const SIMPLE_PRESETS := {
	"smooth": {"title": "Smooth", "speed": 0.20, "softness": 0.70, "throttle": 0.40},
	"standard": {"title": "Standard", "speed": 0.45, "softness": 0.50, "throttle": 0.50},
	"fast": {"title": "Fast", "speed": 0.78, "softness": 0.25, "throttle": 0.65},
}

var ss: Node = null
var manage_live_preview: bool = false
var _dialog_host: Control = null
var _is_updating_ui: bool = false
var _ui_built: bool = false

# Скрытый синхронизированный OptionButton (для совместимости с ControllerPanel и тестами)
var opt_rate_mode: OptionButton = null

# Сегментные переключатели режима и формулы
var btn_mode_simple: Button = null
var btn_mode_pro: Button = null
var btn_type_bf: Button = null
var btn_type_actual: Button = null

# Контейнеры двух уровней
var simple_rates_box: VBoxContainer = null
var pro_rates_box: VBoxContainer = null

# Простой режим («Для новичков»)
var btn_simple_smooth: Button = null
var btn_simple_standard: Button = null
var btn_simple_fast: Button = null
var slider_simple_speed: HSlider = null
var lbl_simple_speed_val: Label = null
var slider_simple_softness: HSlider = null
var lbl_simple_softness_val: Label = null
var slider_simple_throttle: HSlider = null
var lbl_simple_throttle_val: Label = null

# Профи-режим
var opt_presets: OptionButton = null
var btn_apply_preset: Button = null
var btn_save_preset: Button = null
var btn_delete_preset: Button = null
var chk_link_rp: CheckBox = null
var opt_gyro_response: OptionButton = null

var lbl_rate_col_1: Label = null
var lbl_rate_col_2: Label = null
var lbl_rate_col_3: Label = null

var spin_roll_rc: Control = null
var spin_roll_super: Control = null
var spin_roll_expo: Control = null
var lbl_roll_max: Label = null

var spin_pitch_rc: Control = null
var spin_pitch_super: Control = null
var spin_pitch_expo: Control = null
var lbl_pitch_max: Label = null

var spin_yaw_rc: Control = null
var spin_yaw_super: Control = null
var spin_yaw_expo: Control = null
var lbl_yaw_max: Label = null

# Графики
var curve_preview: Control = null
var throttle_curve_preview: Control = null

# Кривая газа
var spin_thr_start: Control = null
var spin_thr_end: Control = null
var spin_thr_mid: Control = null
var spin_thr_expo: Control = null
var spin_thr_idle: Control = null

# Диалог сохранения
var save_dialog: PanelContainer = null
var save_name_edit: LineEdit = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UI.SPACE_16)


func setup(p_ss: Node, p_dialog_host: Control = null) -> void:
	ss = p_ss
	_dialog_host = p_dialog_host
	_ensure_built()
	_connect_settings_signals()
	refresh()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ss == null:
		ss = _resolve_settings_service()
	_ensure_built()
	_connect_settings_signals()
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	refresh()
	_sync_live_state()


func _exit_tree() -> void:
	set_process(false)
	if manage_live_preview:
		_set_router_live_preview(false)


func _on_visibility_changed() -> void:
	_sync_live_state()


func _sync_live_state() -> void:
	var active: bool = is_inside_tree() and is_visible_in_tree()
	set_process(active)
	if manage_live_preview:
		_set_router_live_preview(active)


func _get_input_router() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var st := loop as SceneTree
		if st.root != null:
			return st.root.get_node_or_null("InputRouter")
	return null


func _set_router_live_preview(active: bool) -> void:
	var router: Node = _get_input_router()
	if router != null and router.has_method("set_live_preview_active"):
		router.set_live_preview_active(active)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		set_process(false)
		return
	var router: Node = _get_input_router()
	if router == null or not router.has_method("get_live_input_snapshot"):
		return
	var snap_v: Variant = router.get_live_input_snapshot()
	if not (snap_v is Dictionary):
		return
	var snap := snap_v as Dictionary
	var axes_v: Variant = snap.get("axes_norm", {})
	if not (axes_v is Dictionary):
		return
	var axes := axes_v as Dictionary
	if curve_preview != null and curve_preview.has_method("set_live_sticks"):
		curve_preview.set_live_sticks(
			float(axes.get("roll", 0.0)),
			float(axes.get("pitch", 0.0)),
			float(axes.get("yaw", 0.0))
		)
	if throttle_curve_preview != null and throttle_curve_preview.has_method("set_live_throttle"):
		var thr_u: float = float(axes.get("throttle_unit", 0.0))
		throttle_curve_preview.set_live_throttle(thr_u)


func try_handle_escape() -> bool:
	if save_dialog != null and is_instance_valid(save_dialog) and save_dialog.visible:
		save_dialog.visible = false
		return true
	return false


func _resolve_settings_service() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var st := loop as SceneTree
		if st.root != null and st.root.has_node("SettingsService"):
			return st.root.get_node("SettingsService")
	return null


func _connect_settings_signals() -> void:
	if ss != null and ss.has_signal("profile_changed"):
		if not ss.profile_changed.is_connected(_on_external_profile_changed):
			ss.profile_changed.connect(_on_external_profile_changed)


func _on_external_profile_changed(_prof: Variant) -> void:
	if not _is_updating_ui:
		refresh()


func _ensure_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	_build_ui()


func _build_ui() -> void:
	# Скрытый совместимый OptionButton (0: Betaflight, 1: Actual, 2: Simple)
	opt_rate_mode = OptionButton.new()
	opt_rate_mode.name = "OptRateMode"
	opt_rate_mode.visible = false
	opt_rate_mode.add_item(I18nScript.t("Pro: Betaflight"), 0)
	opt_rate_mode.add_item(I18nScript.t("Pro: Actual"), 1)
	opt_rate_mode.add_item(I18nScript.t("Beginner (Simple Mode)"), 2)
	opt_rate_mode.item_selected.connect(_on_rate_mode_selected)
	add_child(opt_rate_mode)

	# 1. Карточка выбора уровня: «Для новичков» ↔ «Для профи»
	var mode_vb := _add_card(I18nScript.t("Rate Setup Level"))
	var mode_hb := HBoxContainer.new()
	mode_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_hb.add_theme_constant_override("separation", UI.SPACE_8)
	mode_vb.add_child(mode_hb)

	btn_mode_simple = _make_segment_button(I18nScript.t("BEGINNER"))
	btn_mode_simple.name = "BtnModeSimple"
	btn_mode_simple.pressed.connect(func() -> void: _select_rate_mode(2))
	mode_hb.add_child(btn_mode_simple)

	btn_mode_pro = _make_segment_button(I18nScript.t("PRO"))
	btn_mode_pro.name = "BtnModePro"
	btn_mode_pro.pressed.connect(func() -> void:
		var r_type: int = ss.rate_profile.rate_type if (ss != null and ss.rate_profile != null) else RateProfileScript.RateType.BETAFLIGHT
		_select_rate_mode(1 if r_type == RateProfileScript.RateType.ACTUAL else 0)
	)
	mode_hb.add_child(btn_mode_pro)

	var mode_tip := InfoTipButtonScript.new()
	mode_tip.setup(
		I18nScript.t("\"Beginner\" — ready presets and 3 simple sliders (rotation speed, center softness, and throttle feel).\n\"Pro\" — exact Betaflight / Actual parameters, axis linking, throttle curve, and gyro response."),
		I18nScript.t("Rate Setup Level")
	)
	mode_hb.add_child(mode_tip)

	var mode_desc := Label.new()
	mode_desc.text = I18nScript.t("Start with simple sliders or open exact Betaflight / Actual curves.")
	mode_desc.theme_type_variation = &"LabelCaption"
	mode_desc.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_vb.add_child(mode_desc)

	# 2. Блок «Для новичков»
	simple_rates_box = VBoxContainer.new()
	simple_rates_box.name = "SimpleRatesBox"
	simple_rates_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	simple_rates_box.add_theme_constant_override("separation", UI.SPACE_16)
	add_child(simple_rates_box)
	_build_simple_section(simple_rates_box)

	# 3. Симметричный график отклика -100%..+100% (общий для обоих уровней)
	var chart_vb := _add_card(I18nScript.t("Response Curve (-100% .. +100%)"))
	var chart_hdr_note := Label.new()
	chart_hdr_note.text = I18nScript.t("Shows angular speed (°/s) as the stick moves left/down (-100%) and right/up (+100%).")
	chart_hdr_note.theme_type_variation = &"LabelCaption"
	chart_hdr_note.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	chart_hdr_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chart_vb.add_child(chart_hdr_note)

	curve_preview = RateCurvePreviewScript.new()
	curve_preview.name = "RateCurvePreview"
	curve_preview.custom_minimum_size = Vector2(360.0, 240.0)
	curve_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_vb.add_child(curve_preview)

	# 4. Блок «Для профи»
	pro_rates_box = VBoxContainer.new()
	pro_rates_box.name = "ProRatesBox"
	pro_rates_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pro_rates_box.add_theme_constant_override("separation", UI.SPACE_16)
	add_child(pro_rates_box)
	_build_pro_section(pro_rates_box)
	_build_throttle_section(pro_rates_box)

	# 5. Модальный диалог сохранения пользовательского пресета
	var dlg_parts: Array = RateProfilesHelperScript.build_save_dialog(_on_save_preset_dialog_confirm)
	save_dialog = dlg_parts[0] as PanelContainer
	save_name_edit = dlg_parts[1] as LineEdit
	if _dialog_host != null and is_instance_valid(_dialog_host):
		_dialog_host.add_child(save_dialog)
	else:
		add_child(save_dialog)


func _build_simple_section(parent_vb: VBoxContainer) -> void:
	var card_vb := _add_card_to(parent_vb, I18nScript.t("Quick Setup for Beginners"))

	var pres_lbl := Label.new()
	pres_lbl.text = I18nScript.t("Flight style presets:")
	pres_lbl.theme_type_variation = &"LabelCaption"
	pres_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	card_vb.add_child(pres_lbl)

	var pres_hb := HBoxContainer.new()
	pres_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pres_hb.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(pres_hb)

	btn_simple_smooth = _make_preset_pill(I18nScript.t("Smooth"), I18nScript.t("Calm drone for first flights and filming (low speed, soft center)."))
	btn_simple_smooth.name = "BtnSimpleSmooth"
	btn_simple_smooth.pressed.connect(func() -> void: _apply_simple_preset("smooth"))
	pres_hb.add_child(btn_simple_smooth)

	btn_simple_standard = _make_preset_pill(I18nScript.t("Standard"), I18nScript.t("Balanced rates for practice and freestyle."))
	btn_simple_standard.name = "BtnSimpleStandard"
	btn_simple_standard.pressed.connect(func() -> void: _apply_simple_preset("standard"))
	pres_hb.add_child(btn_simple_standard)

	btn_simple_fast = _make_preset_pill(I18nScript.t("Fast"), I18nScript.t("Sharp acrobatic response and punchy throttle."))
	btn_simple_fast.name = "BtnSimpleFast"
	btn_simple_fast.pressed.connect(func() -> void: _apply_simple_preset("fast"))
	pres_hb.add_child(btn_simple_fast)

	var speed_parts := _build_simple_slider_row(
		card_vb,
		I18nScript.t("Rotation Speed:"),
		35.0,
		I18nScript.t("How fast the drone flips and rolls at full stick deflection (250–950 °/s).")
	)
	slider_simple_speed = speed_parts[0] as HSlider
	lbl_simple_speed_val = speed_parts[1] as Label

	var soft_parts := _build_simple_slider_row(
		card_vb,
		I18nScript.t("Center Softness:"),
		50.0,
		I18nScript.t("Makes the center stick calmer and more precise for holding lines and hitting gates.")
	)
	slider_simple_softness = soft_parts[0] as HSlider
	lbl_simple_softness_val = soft_parts[1] as Label

	var thr_parts := _build_simple_slider_row(
		card_vb,
		I18nScript.t("Throttle Feel:"),
		50.0,
		I18nScript.t("Tunes the throttle midpoint: lower is calmer hover, higher is punchier lift.")
	)
	slider_simple_throttle = thr_parts[0] as HSlider
	lbl_simple_throttle_val = thr_parts[1] as Label


func _make_preset_pill(title: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.tooltip_text = tip
	btn.theme_type_variation = &"ButtonSecondary"
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(110.0, UI.MIN_CLICK_H)
	return btn


func _build_simple_slider_row(parent_vb: VBoxContainer, label_text: String, initial_pct: float, tip: String) -> Array:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", UI.SPACE_8)
	parent_vb.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(190.0, UI.MIN_CLICK_H)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var tip_btn := InfoTipButtonScript.new()
	tip_btn.custom_minimum_size = Vector2(36.0, 36.0)
	tip_btn.setup(tip, label_text.trim_suffix(":"))
	row.add_child(tip_btn)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = initial_pct
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(140.0, 28.0)
	slider.value_changed.connect(_on_simple_rate_changed)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.text = "%d%%" % int(round(initial_pct))
	val_lbl.custom_minimum_size = Vector2(54.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	row.add_child(val_lbl)

	return [slider, val_lbl]


func _build_pro_section(parent_vb: VBoxContainer) -> void:
	var card_vb := _add_card_to(parent_vb, I18nScript.t("Exact Rates (Betaflight / Actual)"))

	# Сегментный выбор формулы Betaflight / Actual
	var type_row := HBoxContainer.new()
	type_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	type_row.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(type_row)

	var lbl_formula := Label.new()
	lbl_formula.text = I18nScript.t("Formula:")
	lbl_formula.custom_minimum_size = Vector2(110.0, UI.MIN_CLICK_H)
	lbl_formula.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	type_row.add_child(lbl_formula)

	btn_type_bf = _make_segment_button("Betaflight")
	btn_type_bf.name = "BtnTypeBetaflight"
	btn_type_bf.pressed.connect(func() -> void: _select_rate_mode(0))
	type_row.add_child(btn_type_bf)

	btn_type_actual = _make_segment_button("Actual")
	btn_type_actual.name = "BtnTypeActual"
	btn_type_actual.pressed.connect(func() -> void: _select_rate_mode(1))
	type_row.add_child(btn_type_actual)

	var type_tip := InfoTipButtonScript.new()
	type_tip.setup(
		I18nScript.t("Betaflight — classic formula (RC Rate, Super Rate, RC Expo).\nActual — modern Betaflight 4.3+ formula (Center °/s, Max °/s, Expo) where max rotation speed is set directly."),
		I18nScript.t("Rate Formula")
	)
	type_row.add_child(type_tip)

	# Пресеты
	var pres_hb := HBoxContainer.new()
	pres_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pres_hb.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(pres_hb)

	var lbl_p := Label.new()
	lbl_p.text = I18nScript.t("Profile:")
	lbl_p.custom_minimum_size = Vector2(82.0, UI.MIN_CLICK_H)
	lbl_p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pres_hb.add_child(lbl_p)

	opt_presets = OptionButton.new()
	opt_presets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_presets.clip_text = true
	opt_presets.custom_minimum_size = Vector2(140.0, UI.MIN_CLICK_H)
	pres_hb.add_child(opt_presets)

	btn_apply_preset = Button.new()
	btn_apply_preset.text = I18nScript.t("Apply")
	btn_apply_preset.theme_type_variation = &"ButtonPrimary"
	btn_apply_preset.custom_minimum_size = Vector2(108.0, UI.MIN_CLICK_H)
	btn_apply_preset.pressed.connect(_on_apply_preset_pressed)
	pres_hb.add_child(btn_apply_preset)

	btn_save_preset = Button.new()
	btn_save_preset.text = I18nScript.t("Save…")
	btn_save_preset.theme_type_variation = &"ButtonSecondary"
	btn_save_preset.custom_minimum_size = Vector2(114.0, UI.MIN_CLICK_H)
	btn_save_preset.pressed.connect(_on_save_preset_dialog_open)
	pres_hb.add_child(btn_save_preset)

	btn_delete_preset = Button.new()
	btn_delete_preset.text = I18nScript.t("Delete")
	btn_delete_preset.theme_type_variation = &"ButtonDanger"
	btn_delete_preset.custom_minimum_size = Vector2(96.0, UI.MIN_CLICK_H)
	btn_delete_preset.pressed.connect(_on_delete_preset_pressed)
	pres_hb.add_child(btn_delete_preset)

	# Связать Roll и Pitch
	var link_hb := HBoxContainer.new()
	link_hb.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(link_hb)

	chk_link_rp = CheckBox.new()
	chk_link_rp.text = " " + I18nScript.t("Link Roll & Pitch (identical values)")
	chk_link_rp.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	chk_link_rp.toggled.connect(_on_link_rp_toggled)
	link_hb.add_child(chk_link_rp)

	var link_tip := InfoTipButtonScript.new()
	link_tip.setup(I18nScript.t("When enabled, changes to Roll are automatically copied to Pitch and vice versa."), I18nScript.t("Link Roll & Pitch"))
	link_hb.add_child(link_tip)

	# Таблица осей: Маркер+Ось | Col1 | Col2 | Col3 | Max °/s
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", UI.SPACE_8)
	grid.add_theme_constant_override("v_separation", UI.SPACE_8)
	card_vb.add_child(grid)

	grid.add_child(_make_col_hdr(I18nScript.t("Axis")))
	lbl_rate_col_1 = _make_col_hdr("RC Rate")
	grid.add_child(lbl_rate_col_1)
	lbl_rate_col_2 = _make_col_hdr("Super Rate")
	grid.add_child(lbl_rate_col_2)
	lbl_rate_col_3 = _make_col_hdr("RC Expo")
	grid.add_child(lbl_rate_col_3)
	grid.add_child(_make_col_hdr(I18nScript.t("Max")))

	# Roll
	grid.add_child(_make_axis_badge("Roll", UI.AXIS_ROLL))
	spin_roll_rc = _make_stepper(0.10, 3.00, 0.05, 2, 1.00)
	spin_roll_super = _make_stepper(0.00, 0.99, 0.01, 2, 0.70)
	spin_roll_expo = _make_stepper(0.00, 1.00, 0.01, 2, 0.00)
	lbl_roll_max = _make_max_label(UI.AXIS_ROLL)
	grid.add_child(spin_roll_rc)
	grid.add_child(spin_roll_super)
	grid.add_child(spin_roll_expo)
	grid.add_child(lbl_roll_max)

	# Pitch
	grid.add_child(_make_axis_badge("Pitch", UI.AXIS_PITCH))
	spin_pitch_rc = _make_stepper(0.10, 3.00, 0.05, 2, 1.00)
	spin_pitch_super = _make_stepper(0.00, 0.99, 0.01, 2, 0.70)
	spin_pitch_expo = _make_stepper(0.00, 1.00, 0.01, 2, 0.00)
	lbl_pitch_max = _make_max_label(UI.AXIS_PITCH)
	grid.add_child(spin_pitch_rc)
	grid.add_child(spin_pitch_super)
	grid.add_child(spin_pitch_expo)
	grid.add_child(lbl_pitch_max)

	# Yaw
	grid.add_child(_make_axis_badge("Yaw", UI.AXIS_YAW))
	spin_yaw_rc = _make_stepper(0.10, 3.00, 0.05, 2, 1.00)
	spin_yaw_super = _make_stepper(0.00, 0.99, 0.01, 2, 0.70)
	spin_yaw_expo = _make_stepper(0.00, 1.00, 0.01, 2, 0.00)
	lbl_yaw_max = _make_max_label(UI.AXIS_YAW)
	grid.add_child(spin_yaw_rc)
	grid.add_child(spin_yaw_super)
	grid.add_child(spin_yaw_expo)
	grid.add_child(lbl_yaw_max)

	(spin_roll_rc as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("roll", "rc", v))
	(spin_roll_super as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("roll", "super", v))
	(spin_roll_expo as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("roll", "expo", v))

	(spin_pitch_rc as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("pitch", "rc", v))
	(spin_pitch_super as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("pitch", "super", v))
	(spin_pitch_expo as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("pitch", "expo", v))

	(spin_yaw_rc as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("yaw", "rc", v))
	(spin_yaw_super as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("yaw", "super", v))
	(spin_yaw_expo as NumericStepperScript).value_changed.connect(func(v: float) -> void: _on_rate_changed("yaw", "expo", v))

	# Отклик гироскопа
	var gyro_hb := HBoxContainer.new()
	gyro_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gyro_hb.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(gyro_hb)

	var lbl_gyro := Label.new()
	lbl_gyro.text = I18nScript.t("Gyro Response:")
	lbl_gyro.custom_minimum_size = Vector2(180.0, UI.MIN_CLICK_H)
	lbl_gyro.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gyro_hb.add_child(lbl_gyro)

	var gyro_tip := InfoTipButtonScript.new()
	gyro_tip.setup(
		I18nScript.t("Gyro filter smoothing in the control loop.\nStandard (12 ms) — smooth flight.\nFast (3 ms) — minimal latency.\nDirect (0 ms) — instant unfiltered response."),
		I18nScript.t("Gyro Response")
	)
	gyro_hb.add_child(gyro_tip)

	opt_gyro_response = OptionButton.new()
	opt_gyro_response.name = "OptGyroResponse"
	opt_gyro_response.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_gyro_response.custom_minimum_size = Vector2(200.0, UI.MIN_CLICK_H)
	for i in range(SettingsServiceScript.GYRO_RESPONSE_NAMES.size()):
		opt_gyro_response.add_item(I18nScript.t(SettingsServiceScript.GYRO_RESPONSE_NAMES[i]), i)
	opt_gyro_response.item_selected.connect(func(idx: int) -> void:
		if _is_updating_ui or ss == null:
			return
		if ss.has_method("set_gyro_response_mode"):
			ss.set_gyro_response_mode(idx)
	)
	gyro_hb.add_child(opt_gyro_response)


func _build_throttle_section(parent_vb: VBoxContainer) -> void:
	var card_vb := _add_card_to(parent_vb, I18nScript.t("Throttle Curve"))

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", UI.SPACE_16)
	card_vb.add_child(split)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_vb.add_theme_constant_override("separation", UI.SPACE_8)
	split.add_child(left_vb)

	spin_thr_start = _make_stepper(0.0, 50.0, 1.0, 0, 0.0, "%")
	_add_thr_row(left_vb, I18nScript.t("Throttle Start:"), spin_thr_start, I18nScript.t("Starting throttle level at the bottom of the stick (0–50%)."))

	spin_thr_end = _make_stepper(50.0, 100.0, 1.0, 0, 100.0, "%")
	_add_thr_row(left_vb, I18nScript.t("Throttle End:"), spin_thr_end, I18nScript.t("Maximum throttle at the top of the stick (50–100%)."))

	spin_thr_mid = _make_stepper(10.0, 90.0, 1.0, 0, 50.0, "%")
	_add_thr_row(left_vb, I18nScript.t("Hover Midpoint (Mid):"), spin_thr_mid, I18nScript.t("Throttle level at mid-stick (where the drone hovers)."))

	spin_thr_expo = _make_stepper(0.0, 100.0, 1.0, 0, 0.0, "%")
	_add_thr_row(left_vb, I18nScript.t("Throttle Expo:"), spin_thr_expo, I18nScript.t("Reduces throttle sensitivity around Mid for finer altitude control."))

	spin_thr_idle = _make_stepper(0.00, 0.20, 0.01, 2, 0.04)
	_add_thr_row(left_vb, I18nScript.t("Idle Thrust:"), spin_thr_idle, I18nScript.t("Minimum motor speed at zero throttle."))

	(spin_thr_start as NumericStepperScript).value_changed.connect(_on_throttle_param_changed)
	(spin_thr_end as NumericStepperScript).value_changed.connect(_on_throttle_param_changed)
	(spin_thr_mid as NumericStepperScript).value_changed.connect(_on_throttle_param_changed)
	(spin_thr_expo as NumericStepperScript).value_changed.connect(_on_throttle_param_changed)
	(spin_thr_idle as NumericStepperScript).value_changed.connect(_on_throttle_param_changed)

	var thr_aspect := AspectRatioContainer.new()
	thr_aspect.ratio = 1.0
	thr_aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	thr_aspect.alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	thr_aspect.custom_minimum_size = Vector2(200.0, 200.0)
	thr_aspect.size_flags_horizontal = Control.SIZE_SHRINK_END
	thr_aspect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	split.add_child(thr_aspect)

	throttle_curve_preview = ThrottleCurveViewScript.create_preview(func() -> Array:
		var t_st: float = (spin_thr_start as NumericStepperScript).value if spin_thr_start != null else 0.0
		var t_en: float = (spin_thr_end as NumericStepperScript).value if spin_thr_end != null else 100.0
		var t_md: float = (spin_thr_mid as NumericStepperScript).value if spin_thr_mid != null else 50.0
		var t_ex: float = (spin_thr_expo as NumericStepperScript).value if spin_thr_expo != null else 0.0
		var t_id: float = (spin_thr_idle as NumericStepperScript).value if spin_thr_idle != null else 0.04
		return [t_st, t_en, t_md, t_ex, t_id]
	)
	throttle_curve_preview.name = "ThrottleCurvePreview"
	throttle_curve_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	throttle_curve_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thr_aspect.add_child(throttle_curve_preview)


func _add_thr_row(parent_vb: VBoxContainer, title: String, stepper: Control, tip: String) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", UI.SPACE_8)
	parent_vb.add_child(row)

	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var tip_btn := InfoTipButtonScript.new()
	tip_btn.custom_minimum_size = Vector2(36.0, 36.0)
	tip_btn.setup(tip, title.trim_suffix(":"))
	row.add_child(tip_btn)

	stepper.custom_minimum_size = Vector2(168.0, UI.MIN_CLICK_H)
	row.add_child(stepper)


func _make_col_hdr(txt: String) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.theme_type_variation = &"LabelCaption"
	lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return lbl


func _make_axis_badge(axis_title: String, col: Color) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", UI.SPACE_8)
	hb.custom_minimum_size = Vector2(144.0, UI.MIN_CLICK_H)

	var bar := ColorRect.new()
	bar.color = col
	bar.custom_minimum_size = Vector2(6.0, 28.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(bar)

	var lbl := Label.new()
	lbl.text = axis_title
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	hb.add_child(lbl)
	return hb


func _make_max_label(col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = "--- °/s"
	lbl.custom_minimum_size = Vector2(82.0, UI.MIN_CLICK_H)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_stepper(p_min: float, p_max: float, p_step: float, p_dec: int, p_val: float, p_suffix: String = "") -> Control:
	var st := NumericStepperScript.new()
	st.min_value = p_min
	st.max_value = p_max
	st.step = p_step
	st.decimals = p_dec
	st.suffix = p_suffix
	st.custom_minimum_size = Vector2(146.0, UI.MIN_CLICK_H)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st.set_value_no_signal(p_val)
	return st


func _make_segment_button(txt: String) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(140.0, UI.MIN_CLICK_H)
	_apply_segment_style(btn, false)
	return btn


func _apply_segment_style(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.set_pressed_no_signal(active)
	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = UI.ACCENT_PRIMARY if active else UI.BG_PANEL_ALT
	sb_n.border_color = UI.ACCENT_PRIMARY if active else UI.BORDER_DEFAULT
	sb_n.border_width = UI.BORDER_W
	sb_n.cut_size = UI.CUT_SM
	sb_n.content_margin_left = 14.0
	sb_n.content_margin_right = 14.0
	sb_n.content_margin_top = 8.0
	sb_n.content_margin_bottom = 8.0

	var sb_h := ChamferStyleBox.new()
	sb_h.fill_color = UI.ACCENT_PRIMARY_HOVER if active else UI.BG_PANEL_ALT
	sb_h.border_color = UI.ACCENT_PRIMARY if active else UI.BORDER_HOVER
	sb_h.border_width = UI.BORDER_W
	sb_h.cut_size = UI.CUT_SM
	sb_h.content_margin_left = 14.0
	sb_h.content_margin_right = 14.0
	sb_h.content_margin_top = 8.0
	sb_h.content_margin_bottom = 8.0

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("pressed", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)
	var text_col: Color = UI.TEXT_ON_ACCENT if active else UI.TEXT_PRIMARY
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)


func _add_card(title: String) -> VBoxContainer:
	return _add_card_to(self, title)


func _add_card_to(parent_vb: VBoxContainer, title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = 1.5
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	card.add_theme_stylebox_override("panel", sb)
	parent_vb.add_child(card)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = title.to_upper()
	hdr.theme_type_variation = &"LabelCaption"
	hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(hdr)
	return vb


func refresh() -> void:
	if ss == null:
		ss = _resolve_settings_service()
	if ss == null:
		return
	_ensure_built()
	_is_updating_ui = true

	RateProfilesHelperScript.populate_presets_dropdown(opt_presets, ss)
	if opt_gyro_response != null and "gyro_response_mode" in ss:
		opt_gyro_response.selected = clampi(int(ss.gyro_response_mode), 0, opt_gyro_response.item_count - 1)
	if chk_link_rp != null and "link_roll_pitch" in ss:
		chk_link_rp.set_pressed_no_signal(bool(ss.link_roll_pitch))

	var is_simple: bool = bool(ss.get("rates_simple_mode")) if "rates_simple_mode" in ss else true
	var r_type: int = ss.rate_profile.rate_type if ss.rate_profile != null else RateProfileScript.RateType.BETAFLIGHT
	var is_actual: bool = (r_type == RateProfileScript.RateType.ACTUAL)

	if opt_rate_mode != null:
		opt_rate_mode.selected = 2 if is_simple else (1 if is_actual else 0)
	_apply_segment_style(btn_mode_simple, is_simple)
	_apply_segment_style(btn_mode_pro, not is_simple)
	_apply_segment_style(btn_type_bf, not is_actual)
	_apply_segment_style(btn_type_actual, is_actual)

	if simple_rates_box != null:
		simple_rates_box.visible = is_simple
	if pro_rates_box != null:
		pro_rates_box.visible = not is_simple

	if lbl_rate_col_1 != null and lbl_rate_col_2 != null and lbl_rate_col_3 != null:
		if is_actual:
			lbl_rate_col_1.text = "Center (°/s)"
			lbl_rate_col_2.text = "Max (°/s)"
			lbl_rate_col_3.text = "Expo"
		else:
			lbl_rate_col_1.text = "RC Rate"
			lbl_rate_col_2.text = "Super Rate"
			lbl_rate_col_3.text = "RC Expo"

	if slider_simple_speed != null and "simple_rotation_speed" in ss:
		var spd_pct: float = roundf(float(ss.simple_rotation_speed) * 100.0)
		slider_simple_speed.set_value_no_signal(spd_pct)
		if lbl_simple_speed_val != null:
			lbl_simple_speed_val.text = "%d%%" % int(spd_pct)
	if slider_simple_softness != null and "simple_center_softness" in ss:
		var soft_pct: float = roundf(float(ss.simple_center_softness) * 100.0)
		slider_simple_softness.set_value_no_signal(soft_pct)
		if lbl_simple_softness_val != null:
			lbl_simple_softness_val.text = "%d%%" % int(soft_pct)
	if slider_simple_throttle != null and "simple_throttle_feel" in ss:
		var thr_pct: float = roundf(float(ss.simple_throttle_feel) * 100.0)
		slider_simple_throttle.set_value_no_signal(thr_pct)
		if lbl_simple_throttle_val != null:
			lbl_simple_throttle_val.text = "%d%%" % int(thr_pct)

	if ss.rate_profile != null:
		var prof: RateProfileScript = ss.rate_profile
		_sync_axis_rate_row(prof.roll, is_actual, spin_roll_rc, spin_roll_super, spin_roll_expo, lbl_roll_max)
		_sync_axis_rate_row(prof.pitch, is_actual, spin_pitch_rc, spin_pitch_super, spin_pitch_expo, lbl_pitch_max)
		_sync_axis_rate_row(prof.yaw, is_actual, spin_yaw_rc, spin_yaw_super, spin_yaw_expo, lbl_yaw_max)
		if curve_preview != null and curve_preview.has_method("set_configs"):
			var db: float = float(ss.deadband) if "deadband" in ss else prof.stick_deadband
			curve_preview.set_configs(prof.roll, prof.pitch, prof.yaw, db, prof.rate_type)

	if spin_thr_start != null:
		(spin_thr_start as NumericStepperScript).set_value_no_signal(float(ss.throttle_start))
	if spin_thr_end != null:
		(spin_thr_end as NumericStepperScript).set_value_no_signal(float(ss.throttle_end))
	if spin_thr_mid != null:
		(spin_thr_mid as NumericStepperScript).set_value_no_signal(float(ss.throttle_mid))
	if spin_thr_expo != null:
		(spin_thr_expo as NumericStepperScript).set_value_no_signal(float(ss.throttle_expo))
	if spin_thr_idle != null:
		(spin_thr_idle as NumericStepperScript).set_value_no_signal(float(ss.throttle_idle))

	if throttle_curve_preview != null and throttle_curve_preview.has_method("refresh_curve"):
		throttle_curve_preview.refresh_curve()

	_is_updating_ui = false


func _sync_axis_rate_row(cfg: RateAxisConfigScript, is_actual: bool, sp_1: Control, sp_2: Control, sp_3: Control, lbl_mx: Label) -> void:
	var n1 := sp_1 as NumericStepperScript
	var n2 := sp_2 as NumericStepperScript
	var n3 := sp_3 as NumericStepperScript
	if n1 == null or n2 == null or n3 == null:
		return
	if is_actual:
		n1.decimals = 0; n1.min_value = 10.0; n1.max_value = 1000.0; n1.step = 10.0
		n2.decimals = 0; n2.min_value = 10.0; n2.max_value = 1998.0; n2.step = 10.0
		n3.decimals = 2; n3.min_value = 0.00; n3.max_value = 1.00; n3.step = 0.01
		if cfg != null:
			n1.set_value_no_signal(cfg.actual_center_rate)
			n2.set_value_no_signal(cfg.actual_max_rate)
			n3.set_value_no_signal(cfg.actual_expo)
	else:
		n1.decimals = 2; n1.min_value = 0.10; n1.max_value = 2.55; n1.step = 0.05
		n2.decimals = 2; n2.min_value = 0.00; n2.max_value = 0.99; n2.step = 0.01
		n3.decimals = 2; n3.min_value = 0.00; n3.max_value = 1.00; n3.step = 0.01
		if cfg != null:
			n1.set_value_no_signal(cfg.rc_rate)
			n2.set_value_no_signal(cfg.super_rate)
			n3.set_value_no_signal(cfg.expo)
	if cfg != null and lbl_mx != null:
		var rt: int = RateProfileScript.RateType.ACTUAL if is_actual else RateProfileScript.RateType.BETAFLIGHT
		lbl_mx.text = "%d °/s" % int(round(cfg.get_max_rate_for_type(rt)))


func _select_rate_mode(idx: int) -> void:
	if opt_rate_mode != null:
		opt_rate_mode.select(idx)
	_on_rate_mode_selected(idx)


func _on_rate_mode_selected(idx: int) -> void:
	if _is_updating_ui or ss == null:
		return
	_is_updating_ui = true
	if idx == 2:
		if ss.has_method("set_rates_simple_mode"):
			ss.set_rates_simple_mode(true)
	else:
		if ss.has_method("set_rates_simple_mode"):
			ss.set_rates_simple_mode(false, false)
		var target_type: int = RateProfileScript.RateType.ACTUAL if idx == 1 else RateProfileScript.RateType.BETAFLIGHT
		if ss.has_method("set_rate_type"):
			ss.set_rate_type(target_type)
	_is_updating_ui = false
	refresh()


func _apply_simple_preset(preset_key: String) -> void:
	if ss == null or not SIMPLE_PRESETS.has(preset_key):
		return
	var p: Dictionary = SIMPLE_PRESETS[preset_key]
	_is_updating_ui = true
	if ss.has_method("set_rates_simple_mode"):
		ss.set_rates_simple_mode(true, false)
	if ss.has_method("apply_simple_rates"):
		ss.apply_simple_rates(float(p["speed"]), float(p["softness"]), float(p["throttle"]), true)
	_is_updating_ui = false
	refresh()


func _on_simple_rate_changed(_val: float) -> void:
	if _is_updating_ui or ss == null:
		return
	var spd: float = slider_simple_speed.value / 100.0 if slider_simple_speed != null else 0.35
	var soft: float = slider_simple_softness.value / 100.0 if slider_simple_softness != null else 0.50
	var thr: float = slider_simple_throttle.value / 100.0 if slider_simple_throttle != null else 0.50
	_is_updating_ui = true
	if ss.has_method("apply_simple_rates"):
		ss.apply_simple_rates(spd, soft, thr, true)
	_is_updating_ui = false
	refresh()


func _on_rate_changed(axis: String, param: String, val: float) -> void:
	if _is_updating_ui or ss == null:
		return
	_is_updating_ui = true
	RateProfilesHelperScript.on_rate_changed(axis, param, val, ss)
	_is_updating_ui = false
	refresh()


func _on_link_rp_toggled(pressed: bool) -> void:
	if _is_updating_ui or ss == null:
		return
	_is_updating_ui = true
	RateProfilesHelperScript.on_link_rp_toggled(pressed, ss)
	_is_updating_ui = false
	refresh()


func _on_throttle_param_changed(_val: float) -> void:
	if _is_updating_ui or ss == null:
		return
	ss.throttle_start = int(round((spin_thr_start as NumericStepperScript).value))
	ss.throttle_end = int(round((spin_thr_end as NumericStepperScript).value))
	ss.throttle_mid = int(round((spin_thr_mid as NumericStepperScript).value))
	ss.throttle_expo = int(round((spin_thr_expo as NumericStepperScript).value))
	ss.throttle_idle = float((spin_thr_idle as NumericStepperScript).value)
	ss.save_settings()
	ss.calibration_changed.emit()
	if throttle_curve_preview != null and throttle_curve_preview.has_method("refresh_curve"):
		throttle_curve_preview.refresh_curve()


func _on_apply_preset_pressed() -> void:
	if ss == null:
		return
	_is_updating_ui = true
	RateProfilesHelperScript.apply_selected_preset(opt_presets, ss)
	_is_updating_ui = false
	refresh()


func _on_save_preset_dialog_open() -> void:
	if save_dialog != null and save_name_edit != null:
		save_name_edit.text = ""
		save_dialog.visible = true
		save_name_edit.grab_focus()


func _on_save_preset_dialog_confirm() -> void:
	if ss == null or save_name_edit == null:
		return
	var p_name: String = save_name_edit.text.strip_edges()
	if not p_name.is_empty():
		_is_updating_ui = true
		ss.save_rate_profile(p_name)
		_is_updating_ui = false
		save_dialog.visible = false
		refresh()


func _on_delete_preset_pressed() -> void:
	if ss == null:
		return
	_is_updating_ui = true
	RateProfilesHelperScript.delete_selected_preset(opt_presets, ss)
	_is_updating_ui = false
	refresh()
