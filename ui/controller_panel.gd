class_name ControllerPanel
extends Control

# ==============================================================================
# ControllerPanel: Панель настройки пульта и рейтов (Betaflight / Liftoff Style)
# Делегирует задачи специализированным модулям:
#  - ThrottleCurveView: математика и отрисовка графика газа
#  - ButtonBindingManager: захват кнопок и тумблеров
#  - RateProfilesHelper: пресеты рейтов и диалог сохранения
# ==============================================================================

signal close_requested

const CalibrationWizardScript = preload("res://ui/calibration_wizard.gd")
const ThrottleCurveView = preload("res://ui/controller/throttle_curve_view.gd")
const ButtonBindingManager = preload("res://ui/controller/button_binding_manager.gd")
const RatesViewScript = preload("res://ui/controller/rates_view.gd")
const LiveInputStripScript = preload("res://ui/controller/live_input_strip.gd")
const DeviceVisualWidgetScript = preload("res://ui/controller/device_visual_widget.gd")
const KbmTabBuilderScript = preload("res://ui/controller/kbm_tab_builder.gd")
const CollapsibleSectionScript = preload("res://ui/components/collapsible_section.gd")
const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const RateProfileScript = preload("res://scripts/resources/rate_profile.gd")
const AxisNormalizerScript = preload("res://scripts/input/axis_normalizer.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

## Флаг встраивания во вкладку (скрывает полноэкранный фон и кнопку Назад)
@export var is_embedded: bool = false

# Ссылки на сервисы и менеджеры
var ss: Node = null
var _binding_mgr: ButtonBindingManager = null

# UI элементы - Фон и Навигация
var bg_rect: ColorRect = null
var btn_back: Button = null

# UI элементы - Пульт
var lbl_controller_status: Label = null
var btn_calibrate: Button = null
var slider_deadzone: HSlider = null
var lbl_deadzone_val: Label = null

# UI элементы - Раскладка осей
var lbl_axis_thr: Label = null
var lbl_axis_yaw: Label = null
var lbl_axis_pit: Label = null
var lbl_axis_rol: Label = null
var chk_inv_thr: CheckBox = null
var chk_half_thr: CheckBox = null
var _half_thr_confirm_dialog: ConfirmationDialog = null
var _os_name_override: String = "" # Для автотестов (пусто = реальная OS.get_name())
var chk_inv_yaw: CheckBox = null
var chk_inv_pit: CheckBox = null
var chk_inv_rol: CheckBox = null

# UI элементы - Пресеты и режим рейтов
var opt_rate_mode: OptionButton = null
var _pro_rates_box: VBoxContainer = null
var _simple_rates_box: VBoxContainer = null
var slider_simple_speed: HSlider = null
var lbl_simple_speed_val: Label = null
var slider_simple_softness: HSlider = null
var lbl_simple_softness_val: Label = null
var slider_simple_throttle: HSlider = null
var lbl_simple_throttle_val: Label = null
var opt_presets: OptionButton = null
var btn_apply_preset: Button = null
var btn_save_preset: Button = null
var btn_delete_preset: Button = null
var chk_link_rp: CheckBox = null
var opt_gyro_response: OptionButton = null

# UI элементы - Таблица рейтов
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

var curve_preview: Control = null

# UI элементы - Throttle
var spin_thr_start: Control = null
var spin_thr_end: Control = null
var spin_thr_mid: Control = null
var spin_thr_expo: Control = null
var spin_thr_idle: Control = null
var throttle_curve_preview: Control = null

var rates_view: RatesViewScript = null

# Модальный диалог ввода имени для сохранения
var save_dialog: PanelContainer = null
var save_name_edit: LineEdit = null

# Оверлей калибровки
var wizard_instance: CalibrationWizard = null

# 3 вкладки устройств + Live Input + Живая схема
var active_device_tab: int = 0
var device_tab_buttons: Array[Button] = []
var device_tab_panels: Array[Control] = []
var live_input_strip: LiveInputStripScript = null
var device_visual_widget: DeviceVisualWidgetScript = null
var lbl_status_badge: Label = null
var status_badge_panel: PanelContainer = null
var _badge_sb: ChamferStyleBox = null
var _hero_box: BoxContainer = null
var _fpv_advanced_section: CollapsibleSectionScript = null
var _lbl_visual_title: Label = null
var _lbl_visual_mode_pill: Label = null
var opt_stick_mode_fpv: OptionButton = null
var opt_stick_mode_gamepad: OptionButton = null
var btn_calibrate_range: Button = null
var lbl_gamepad_status: Label = null
var slider_deadzone_gp: HSlider = null
var lbl_deadzone_gp_val: Label = null
var chk_gp_inv_thr: CheckBox = null
var chk_gp_inv_yaw: CheckBox = null
var chk_gp_inv_pit: CheckBox = null
var chk_gp_inv_rol: CheckBox = null
var _kbm_tab: KbmTabBuilderScript = null
var _ui_built: bool = false

# UI элементы - Клавиатура и Мышь (общий режим ввода)
var opt_kbm_enabled: OptionButton = null

# Флаг для подавления рекурсивных обновлений
var _is_updating_ui: bool = false


# ─────────────────────────────────────────────────────────────────────────────
# Формула кривой газа (статический фасад для тестов и внешнего вызова)
# ─────────────────────────────────────────────────────────────────────────────
static func calculate_throttle(stick: float, start_val: float, end_val: float, mid_val: float, expo_val: float) -> float:
	return ThrottleCurveView.calculate_throttle(stick, start_val, end_val, mid_val, expo_val)


func is_listening() -> bool:
	var kbm_measuring: bool = _kbm_tab != null and _kbm_tab.is_measuring_square()
	return (_binding_mgr != null and _binding_mgr.is_listening()) or kbm_measuring


func is_wizard_open() -> bool:
	return wizard_instance != null and is_instance_valid(wizard_instance) and wizard_instance.visible


func try_handle_escape() -> bool:
	if _kbm_tab != null and _kbm_tab.is_measuring_square():
		_kbm_tab.cancel_square_measure()
		return true
	if _binding_mgr != null and _binding_mgr.is_listening():
		_binding_mgr.cancel_listening()
		return true
	if is_wizard_open():
		wizard_instance.cancel_wizard()
		return true
	if rates_view != null and is_instance_valid(rates_view) and rates_view.try_handle_escape():
		return true
	if save_dialog != null and is_instance_valid(save_dialog) and save_dialog.visible:
		save_dialog.hide()
		return true
	if _half_thr_confirm_dialog != null and is_instance_valid(_half_thr_confirm_dialog) and _half_thr_confirm_dialog.visible:
		_half_thr_confirm_dialog.hide()
		return true
	return false


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		set_process(false)
		set_process_input(false)
		return
	if _binding_mgr:
		_binding_mgr.handle_process(delta)
	_sync_live_preview_state()
	var router: Node = _get_input_router()
	if router != null and router.has_method("get_live_input_snapshot"):
		var snap_v: Variant = router.get_live_input_snapshot()
		if snap_v is Dictionary:
			var snap: Dictionary = snap_v as Dictionary
			if live_input_strip != null:
				live_input_strip.apply_snapshot(snap)
			if device_visual_widget != null:
				device_visual_widget.apply_snapshot(snap, _sample_extra_kbm_held_mask())


func _sample_extra_kbm_held_mask() -> int:
	if active_device_tab != 2 or ss == null or not ("kbm_flight_bindings" in ss):
		return 0
	var fb_v: Variant = ss.kbm_flight_bindings
	if not (fb_v is Dictionary):
		return 0
	var fb: Dictionary = fb_v as Dictionary
	var mask: int = 0
	var thr_cut_code: int = int(fb.get("thr_cut", KEY_X))
	if thr_cut_code > 0 and Input.is_key_pressed(thr_cut_code):
		mask |= DeviceVisualWidgetScript.BIT_THR_CUT
	var rec_code: int = int(fb.get("recenter", KEY_SPACE))
	if rec_code > 0 and Input.is_key_pressed(rec_code):
		mask |= DeviceVisualWidgetScript.BIT_RECENTER
	return mask


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		set_process(false)
		set_process_input(false)
		return
	if _kbm_tab != null and _kbm_tab.is_measuring_square():
		_kbm_tab.handle_measure_input(event, get_viewport())
		return
	if _binding_mgr:
		_binding_mgr.handle_input(event, get_viewport())
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		if is_wizard_open():
			wizard_instance.cancel_wizard()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return


func _get_settings_service() -> Node:
	if ss and is_instance_valid(ss):
		return ss
	var loop = Engine.get_main_loop()
	if loop is SceneTree:
		var st = loop as SceneTree
		if st.root and st.root.has_node("SettingsService"):
			return st.root.get_node("SettingsService")
	var p = get_parent()
	while p:
		if p.has_node("SettingsService"):
			return p.get_node("SettingsService")
		p = p.get_parent()
	return null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ss = _get_settings_service()

	if _binding_mgr == null:
		_binding_mgr = ButtonBindingManager.new()
	_binding_mgr.ss = ss

	if ss and ss.has_signal("bindings_changed") and not ss.bindings_changed.is_connected(_refresh_buttons_ui):
		ss.bindings_changed.connect(_refresh_buttons_ui)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	if not resized.is_connected(_update_hero_layout):
		resized.connect(_update_hero_layout)

	if not _ui_built:
		_build_ui()
		_ui_built = true
	_connect_joypad_events()
	_refresh_all()
	_update_hero_layout()
	_sync_live_preview_state()
	_sync_active_processing()


func _get_input_router() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var st := loop as SceneTree
		if st.root != null:
			return st.root.get_node_or_null("InputRouter")
	return null


func _exit_tree() -> void:
	set_process(false)
	set_process_input(false)
	var router: Node = _get_input_router()
	if router != null and router.has_method("set_live_preview_active"):
		router.set_live_preview_active(false)


func _on_visibility_changed() -> void:
	_sync_active_processing()
	_sync_live_preview_state()


func _sync_active_processing() -> void:
	var active: bool = is_inside_tree() and is_visible_in_tree()
	set_process(active)
	set_process_input(active)


func _sync_live_preview_state() -> void:
	var router: Node = _get_input_router()
	if router != null and router.has_method("set_live_preview_active"):
		var should_preview: bool = is_inside_tree() and is_visible_in_tree() and not is_listening()
		router.set_live_preview_active(should_preview)


func _connect_joypad_events() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joypad_connection_changed):
		Input.joy_connection_changed.connect(_on_joypad_connection_changed)


func _on_joypad_connection_changed(_device: int, _connected: bool) -> void:
	_update_joypad_status_label()


func _update_joypad_status_label() -> void:
	var pads = Input.get_connected_joypads()
	var router: Node = _get_input_router()
	var has_router_dev: bool = router != null and router.has_method("has_device") and router.has_device()

	var dev_name_text: String = I18nScript.t("Keyboard + Mouse (no radio connected)")
	var dev_name_color: Color = UI.TEXT_PRIMARY
	var badge_text: String = I18nScript.t("Not connected")
	var badge_color: Color = UI.TEXT_SECONDARY
	var gp_text: String = I18nScript.t("Controller (gamepad) not detected")
	var gp_color: Color = UI.TEXT_SECONDARY

	var pad_name: String = ""
	var pad_guid: String = ""
	var has_any_pad: bool = false

	if pads.size() > 0:
		var pad_id = pads[0]
		pad_name = Input.get_joy_name(pad_id)
		pad_guid = Input.get_joy_guid(pad_id)
		has_any_pad = true
	elif has_router_dev:
		pad_name = str(router.get_device_name()) if router.has_method("get_device_name") else ""
		if pad_name.is_empty():
			pad_name = I18nScript.t("Connected controller")
		pad_guid = str(router.get_device_guid()) if router.has_method("get_device_guid") else ""
		has_any_pad = true

	if has_any_pad:
		dev_name_text = pad_name
		dev_name_color = UI.TEXT_PRIMARY
		if ss and "calibrated" in ss and "calibrated_guid" in ss and ss.has_method("get_calibration_range_dict"):
			var status: Dictionary = AxisNormalizerScript.compute_calibration_status(
				bool(ss.calibrated),
				str(ss.calibrated_guid),
				pad_guid,
				ss.get_calibration_range_dict()
			)
			badge_text = str(status["label"])
			badge_color = UI.STATE_SUCCESS if bool(status["calibrated"]) else UI.STATE_WARNING
			gp_text = I18nScript.t("Connected: %s (%s)") % [pad_name, badge_text]
			gp_color = badge_color
		else:
			badge_text = I18nScript.t("Connected")
			badge_color = UI.STATE_FREEZE
			gp_text = I18nScript.t("Connected: %s") % pad_name
			gp_color = badge_color

	if lbl_controller_status:
		lbl_controller_status.text = dev_name_text
		lbl_controller_status.add_theme_color_override("font_color", dev_name_color)
	if lbl_status_badge:
		lbl_status_badge.text = badge_text
		lbl_status_badge.add_theme_color_override("font_color", badge_color)
	if _badge_sb:
		_badge_sb.border_color = badge_color
	if lbl_gamepad_status:
		lbl_gamepad_status.text = gp_text
		lbl_gamepad_status.add_theme_color_override("font_color", gp_color)


func _apply_segment_tab_style(btn: Button, is_sel: bool) -> void:
	if btn == null:
		return
	btn.set_pressed_no_signal(is_sel)
	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = UI.ACCENT_PRIMARY if is_sel else UI.BG_PANEL_ALT
	sb_n.border_color = UI.ACCENT_PRIMARY if is_sel else UI.BORDER_DEFAULT
	sb_n.border_width = UI.BORDER_W
	sb_n.cut_size = UI.CUT_SM
	sb_n.content_margin_left = 14.0
	sb_n.content_margin_right = 14.0
	sb_n.content_margin_top = 8.0
	sb_n.content_margin_bottom = 8.0

	var sb_h := ChamferStyleBox.new()
	sb_h.fill_color = UI.ACCENT_PRIMARY_HOVER if is_sel else UI.BG_PANEL_ALT
	sb_h.border_color = UI.ACCENT_PRIMARY if is_sel else UI.BORDER_HOVER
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
	var txt_col: Color = UI.TEXT_ON_ACCENT if is_sel else UI.TEXT_SECONDARY
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("font_hover_color", UI.TEXT_ON_ACCENT if is_sel else UI.TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", UI.TEXT_ON_ACCENT if is_sel else UI.TEXT_PRIMARY)


func _update_visual_header_labels() -> void:
	if _lbl_visual_title != null:
		match active_device_tab:
			0:
				_lbl_visual_title.text = I18nScript.t("LIVE VIEW: FPV RADIO")
			1:
				_lbl_visual_title.text = I18nScript.t("LIVE VIEW: CONTROLLER")
			_:
				_lbl_visual_title.text = I18nScript.t("LIVE VIEW: KEYBOARD & MOUSE")
	if _lbl_visual_mode_pill != null:
		if active_device_tab == 2:
			_lbl_visual_mode_pill.text = I18nScript.t("KB + MOUSE")
		else:
			var m: int = int(ss.stick_mode) if (ss and "stick_mode" in ss) else 2
			_lbl_visual_mode_pill.text = "MODE %d" % AxisNormalizerScript.clamp_mode(m)


func _update_hero_layout() -> void:
	if _hero_box == null:
		return
	var narrow: bool = size.x > 10.0 and size.x < 820.0
	if _hero_box.vertical != narrow:
		_hero_box.vertical = narrow


func select_device_tab(idx: int, save: bool = true) -> void:
	active_device_tab = clampi(idx, 0, 2)
	for i in range(device_tab_buttons.size()):
		var btn: Button = device_tab_buttons[i]
		if btn != null:
			_apply_segment_tab_style(btn, i == active_device_tab)
	for i in range(device_tab_panels.size()):
		var pan: Control = device_tab_panels[i]
		if pan != null:
			pan.visible = (i == active_device_tab)
	if btn_calibrate != null:
		btn_calibrate.disabled = (active_device_tab == 2)
		btn_calibrate.tooltip_text = I18nScript.t("For keyboard & mouse, use the square measurement below") if active_device_tab == 2 else I18nScript.t("Start step-by-step stick & range calibration wizard")
	if device_visual_widget != null:
		device_visual_widget.set_device_tab(active_device_tab)
	_update_visual_header_labels()
	if live_input_strip != null:
		live_input_strip.show_kbm_square = (active_device_tab == 2)
	_sync_live_controls_from_settings()
	if save and ss != null and "active_device_tab" in ss and not _is_updating_ui:
		ss.active_device_tab = active_device_tab
		ss.save_settings()
		if ss.has_signal("kbm_settings_changed"):
			ss.kbm_settings_changed.emit()


# ─────────────────────────────────────────────────────────────────────────────
# Построение интерфейса панели
# ─────────────────────────────────────────────────────────────────────────────
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	device_tab_buttons.clear()
	device_tab_panels.clear()

	bg_rect = ColorRect.new()
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.color = Color(0.04, 0.05, 0.07, 0.96)
	bg_rect.visible = not is_embedded
	add_child(bg_rect)

	var scroll = ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 16 if is_embedded else 24)
	margin.add_theme_constant_override("margin_right", 16 if is_embedded else 24)
	margin.add_theme_constant_override("margin_top", 12 if is_embedded else 18)
	margin.add_theme_constant_override("margin_bottom", 16 if is_embedded else 24)
	scroll.add_child(margin)

	var main_vbox = VBoxContainer.new()
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(main_vbox)

	# --- 1. Шапка панели: имя устройства, бейдж статуса, режим, калибровка + 3 сегментные вкладки ---
	if not is_embedded:
		var title_lbl := Label.new()
		title_lbl.text = I18nScript.t("CONTROLS, RADIO & RATES")
		title_lbl.theme_type_variation = &"LabelSection"
		main_vbox.add_child(title_lbl)

	var header_card := PanelContainer.new()
	header_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hdr_sb := ChamferStyleBox.new()
	hdr_sb.fill_color = UI.BG_PANEL_ALT
	hdr_sb.border_color = UI.BORDER_DEFAULT
	hdr_sb.border_width = UI.BORDER_W
	hdr_sb.cut_size = UI.CUT_SM
	hdr_sb.content_margin_left = 14
	hdr_sb.content_margin_right = 14
	hdr_sb.content_margin_top = 10
	hdr_sb.content_margin_bottom = 10
	header_card.add_theme_stylebox_override("panel", hdr_sb)
	main_vbox.add_child(header_card)

	var header_hbox := HBoxContainer.new()
	header_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_theme_constant_override("separation", 10)
	header_card.add_child(header_hbox)

	var dev_icon := UIIcons.make_icon_rect("gamepad", 20, UI.ACCENT_PRIMARY)
	header_hbox.add_child(dev_icon)

	lbl_controller_status = Label.new()
	lbl_controller_status.text = I18nScript.t("Searching for device...")
	lbl_controller_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_controller_status.custom_minimum_size = Vector2(120, 0)
	lbl_controller_status.clip_text = true
	lbl_controller_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_controller_status.add_theme_font_size_override("font_size", 14)
	header_hbox.add_child(lbl_controller_status)

	status_badge_panel = PanelContainer.new()
	status_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge_sb = ChamferStyleBox.new()
	_badge_sb.fill_color = UI.BG_MAIN
	_badge_sb.border_color = UI.TEXT_SECONDARY
	_badge_sb.border_width = 1.5
	_badge_sb.cut_size = UI.CUT_XS
	_badge_sb.content_margin_left = 10
	_badge_sb.content_margin_right = 10
	_badge_sb.content_margin_top = 5
	_badge_sb.content_margin_bottom = 5
	status_badge_panel.add_theme_stylebox_override("panel", _badge_sb)
	header_hbox.add_child(status_badge_panel)

	lbl_status_badge = Label.new()
	lbl_status_badge.text = I18nScript.t("Not connected")
	lbl_status_badge.add_theme_font_size_override("font_size", 12)
	lbl_status_badge.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	status_badge_panel.add_child(lbl_status_badge)

	opt_kbm_enabled = OptionButton.new()
	opt_kbm_enabled.add_item(I18nScript.t("Auto (Radio / KBM)"), 0)
	opt_kbm_enabled.add_item(I18nScript.t("Keyboard & Mouse only"), 1)
	opt_kbm_enabled.add_item(I18nScript.t("Radio / Gamepad only"), 2)
	opt_kbm_enabled.clip_text = true
	opt_kbm_enabled.custom_minimum_size = Vector2(178, 40)
	opt_kbm_enabled.item_selected.connect(func(idx: int):
		if _is_updating_ui or not ss:
			return
		ss.kbm_enabled_mode = idx
		ss.save_settings()
		ss.kbm_settings_changed.emit()
	)
	header_hbox.add_child(opt_kbm_enabled)

	btn_calibrate = MenuButtonScene.instantiate() as AcidMenuButton
	btn_calibrate.text = I18nScript.t("CALIBRATE")
	(btn_calibrate as AcidMenuButton).variant = AcidMenuButton.VariantKind.PRIMARY
	btn_calibrate.custom_minimum_size = Vector2(156, UI.MIN_CLICK_H)
	btn_calibrate.set_meta("no_ui_click", true)
	btn_calibrate.pressed.connect(_open_calibration_wizard)
	header_hbox.add_child(btn_calibrate)

	# --- 2. Сегментный переключатель 3 вкладок устройств ---
	var tabs_hb := HBoxContainer.new()
	tabs_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_hb.add_theme_constant_override("separation", 8)
	main_vbox.add_child(tabs_hb)

	var tab_titles: Array[String] = [I18nScript.t("FPV Radio"), I18nScript.t("Controller (Gamepad)"), I18nScript.t("Keyboard & Mouse")]
	for i in range(tab_titles.size()):
		var t_btn := Button.new()
		t_btn.text = tab_titles[i]
		t_btn.toggle_mode = true
		t_btn.focus_mode = Control.FOCUS_ALL
		t_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.custom_minimum_size = Vector2(0, UI.MIN_CLICK_H)
		var tab_idx: int = i
		t_btn.pressed.connect(func() -> void:
			select_device_tab(tab_idx, true)
		)
		tabs_hb.add_child(t_btn)
		device_tab_buttons.append(t_btn)

	# --- 3. Hero-блок: Живая схема устройства + Live Input ---
	_hero_box = BoxContainer.new()
	_hero_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_box.add_theme_constant_override("separation", 14)
	main_vbox.add_child(_hero_box)

	var visual_card := PanelContainer.new()
	visual_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	visual_card.size_flags_stretch_ratio = 1.15
	visual_card.custom_minimum_size = Vector2(390, 236)
	var vis_sb := ChamferStyleBox.new()
	vis_sb.fill_color = UI.BG_PANEL
	vis_sb.border_color = UI.BORDER_DEFAULT
	vis_sb.border_width = UI.BORDER_W
	vis_sb.cut_size = UI.CUT_PANEL
	vis_sb.corner_brackets = true
	vis_sb.content_margin_left = 12
	vis_sb.content_margin_right = 12
	vis_sb.content_margin_top = 10
	vis_sb.content_margin_bottom = 10
	visual_card.add_theme_stylebox_override("panel", vis_sb)
	_hero_box.add_child(visual_card)

	var vis_vb := VBoxContainer.new()
	vis_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vis_vb.add_theme_constant_override("separation", 6)
	visual_card.add_child(vis_vb)

	var vis_top := HBoxContainer.new()
	vis_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_top.add_theme_constant_override("separation", 8)
	vis_vb.add_child(vis_top)

	_lbl_visual_title = Label.new()
	_lbl_visual_title.text = I18nScript.t("LIVE VIEW: FPV RADIO")
	_lbl_visual_title.add_theme_font_size_override("font_size", 13)
	_lbl_visual_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_lbl_visual_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_top.add_child(_lbl_visual_title)

	_lbl_visual_mode_pill = Label.new()
	_lbl_visual_mode_pill.text = "MODE 2"
	_lbl_visual_mode_pill.add_theme_font_size_override("font_size", 12)
	_lbl_visual_mode_pill.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vis_top.add_child(_lbl_visual_mode_pill)

	device_visual_widget = DeviceVisualWidgetScript.new()
	vis_vb.add_child(device_visual_widget)

	live_input_strip = LiveInputStripScript.new()
	live_input_strip.suppress_inline_kbm_square = true
	live_input_strip.size_flags_stretch_ratio = 1.0
	live_input_strip.custom_minimum_size = Vector2(390, 236)
	_hero_box.add_child(live_input_strip)

	# Прокидываем фасадные ссылки инверсий и мёртвой зоны из LiveInputStrip (для тестов и единого источника)
	chk_inv_thr = live_input_strip.chk_inv_thr
	chk_inv_yaw = live_input_strip.chk_inv_yaw
	chk_inv_pit = live_input_strip.chk_inv_pit
	chk_inv_rol = live_input_strip.chk_inv_rol
	chk_gp_inv_thr = chk_inv_thr
	chk_gp_inv_yaw = chk_inv_yaw
	chk_gp_inv_pit = chk_inv_pit
	chk_gp_inv_rol = chk_inv_rol
	slider_deadzone = live_input_strip.slider_deadzone
	lbl_deadzone_val = live_input_strip.lbl_deadzone_val
	slider_deadzone_gp = slider_deadzone
	lbl_deadzone_gp_val = lbl_deadzone_val
	_connect_live_strip_controls()

	# --- 4. Контейнеры 3 вкладок устройств ---
	var tab_fpv := VBoxContainer.new()
	tab_fpv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_fpv.add_theme_constant_override("separation", 14)
	main_vbox.add_child(tab_fpv)
	device_tab_panels.append(tab_fpv)
	_build_controller_section(tab_fpv)

	var tab_gp := VBoxContainer.new()
	tab_gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_gp.add_theme_constant_override("separation", 14)
	tab_gp.visible = false
	main_vbox.add_child(tab_gp)
	device_tab_panels.append(tab_gp)
	_build_gamepad_tab(tab_gp)

	var tab_kbm := VBoxContainer.new()
	tab_kbm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_kbm.add_theme_constant_override("separation", 14)
	tab_kbm.visible = false
	main_vbox.add_child(tab_kbm)
	device_tab_panels.append(tab_kbm)
	_kbm_tab = KbmTabBuilderScript.new()
	_kbm_tab.build(tab_kbm, self, ss, _binding_mgr)

	var sep_h = HSeparator.new()
	sep_h.add_theme_color_override("color", UI.BORDER_DEFAULT)
	main_vbox.add_child(sep_h)

	# --- 5. Общий блок (Рейты, Кривая газа, Кнопки действий) ---
	var content_hbox = HBoxContainer.new()
	content_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_hbox.add_theme_constant_override("separation", 18)
	main_vbox.add_child(content_hbox)

	var left_col = VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.25
	left_col.add_theme_constant_override("separation", 14)
	left_col.visible = not is_embedded
	content_hbox.add_child(left_col)

	var right_col = VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.add_theme_constant_override("separation", 14)
	content_hbox.add_child(right_col)

	_build_rates_section(left_col)
	_build_buttons_section(right_col)

	# --- 6. Нижняя панель действий ---
	var bot_hbox = HBoxContainer.new()
	bot_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_hbox.add_theme_constant_override("separation", 16)
	main_vbox.add_child(bot_hbox)

	var hint_lbl = Label.new()
	hint_lbl.text = I18nScript.t("✔ All radio, keyboard/mouse, and rate settings save automatically.")
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	bot_hbox.add_child(hint_lbl)

	var bot_spacer = Control.new()
	bot_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_hbox.add_child(bot_spacer)

	btn_back = MenuButtonScene.instantiate() as AcidMenuButton
	btn_back.text = I18nScript.t("BACK")
	(btn_back as AcidMenuButton).variant = AcidMenuButton.VariantKind.SECONDARY
	btn_back.visible = not is_embedded
	btn_back.pressed.connect(func(): close_requested.emit())
	bot_hbox.add_child(btn_back)
	btn_back.custom_minimum_size = Vector2(160, 42)

	_update_joypad_status_label()
	var init_tab: int = int(ss.active_device_tab) if (ss and "active_device_tab" in ss) else 0
	select_device_tab(init_tab, false)


# ─────────────────────────────────────────────────────────────────────────────
# Блок А & C: Рейты, Пресеты и Кривая (фасад поверх RatesView)
# ─────────────────────────────────────────────────────────────────────────────
func _build_rates_section(parent: Control) -> void:
	rates_view = RatesViewScript.new()
	rates_view.name = "RatesView"
	rates_view.manage_live_preview = false
	rates_view.visible = not is_embedded
	parent.add_child(rates_view)
	rates_view.setup(ss, self)

	# Прокидываем фасадные ссылки для обратной совместимости и автотестов
	opt_rate_mode = rates_view.opt_rate_mode
	_pro_rates_box = rates_view.pro_rates_box
	_simple_rates_box = rates_view.simple_rates_box
	slider_simple_speed = rates_view.slider_simple_speed
	lbl_simple_speed_val = rates_view.lbl_simple_speed_val
	slider_simple_softness = rates_view.slider_simple_softness
	lbl_simple_softness_val = rates_view.lbl_simple_softness_val
	slider_simple_throttle = rates_view.slider_simple_throttle
	lbl_simple_throttle_val = rates_view.lbl_simple_throttle_val
	opt_presets = rates_view.opt_presets
	btn_apply_preset = rates_view.btn_apply_preset
	btn_save_preset = rates_view.btn_save_preset
	btn_delete_preset = rates_view.btn_delete_preset
	chk_link_rp = rates_view.chk_link_rp
	opt_gyro_response = rates_view.opt_gyro_response
	lbl_rate_col_1 = rates_view.lbl_rate_col_1
	lbl_rate_col_2 = rates_view.lbl_rate_col_2
	lbl_rate_col_3 = rates_view.lbl_rate_col_3
	spin_roll_rc = rates_view.spin_roll_rc
	spin_roll_super = rates_view.spin_roll_super
	spin_roll_expo = rates_view.spin_roll_expo
	lbl_roll_max = rates_view.lbl_roll_max
	spin_pitch_rc = rates_view.spin_pitch_rc
	spin_pitch_super = rates_view.spin_pitch_super
	spin_pitch_expo = rates_view.spin_pitch_expo
	lbl_pitch_max = rates_view.lbl_pitch_max
	spin_yaw_rc = rates_view.spin_yaw_rc
	spin_yaw_super = rates_view.spin_yaw_super
	spin_yaw_expo = rates_view.spin_yaw_expo
	lbl_yaw_max = rates_view.lbl_yaw_max
	curve_preview = rates_view.curve_preview
	spin_thr_start = rates_view.spin_thr_start
	spin_thr_end = rates_view.spin_thr_end
	spin_thr_mid = rates_view.spin_thr_mid
	spin_thr_expo = rates_view.spin_thr_expo
	spin_thr_idle = rates_view.spin_thr_idle
	throttle_curve_preview = rates_view.throttle_curve_preview
	save_dialog = rates_view.save_dialog
	save_name_edit = rates_view.save_name_edit


# ─────────────────────────────────────────────────────────────────────────────
# Вспомогательный выбор Mode 1–4 и вкладка «Контроллер (геймпад)»
# ─────────────────────────────────────────────────────────────────────────────
func _build_stick_mode_row(parent_vb: VBoxContainer) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent_vb.add_child(row)

	var lbl := Label.new()
	lbl.text = I18nScript.t("Stick layout (Mode 1–4):")
	lbl.custom_minimum_size = Vector2(210, 0)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size = Vector2(0, 36)
	for m in range(1, 5):
		var info: Dictionary = AxisNormalizerScript.get_mode_info(m)
		opt.add_item("%s (%s | %s)" % [str(info["name"]), str(info["left_stick"]), str(info["right_stick"])], m)
	opt.item_selected.connect(func(idx: int) -> void:
		if _is_updating_ui or not ss:
			return
		var mode_val: int = clampi(idx + 1, 1, 4)
		if "stick_mode" in ss:
			ss.stick_mode = mode_val
		ss.save_settings()
		ss.calibration_changed.emit()
		_refresh_all()
	)
	row.add_child(opt)
	return opt


func _connect_live_strip_controls() -> void:
	if live_input_strip == null:
		return
	if chk_inv_thr != null:
		chk_inv_thr.toggled.connect(func(val: bool) -> void:
			_on_axis_invert_toggled("throttle", val)
		)
	if chk_inv_rol != null:
		chk_inv_rol.toggled.connect(func(val: bool) -> void:
			_on_axis_invert_toggled("roll", val)
		)
	if chk_inv_pit != null:
		chk_inv_pit.toggled.connect(func(val: bool) -> void:
			_on_axis_invert_toggled("pitch", val)
		)
	if chk_inv_yaw != null:
		chk_inv_yaw.toggled.connect(func(val: bool) -> void:
			_on_axis_invert_toggled("yaw", val)
		)
	if slider_deadzone != null:
		slider_deadzone.value_changed.connect(_on_live_deadzone_changed)


func _on_axis_invert_toggled(axis_key: String, val: bool) -> void:
	if _is_updating_ui or not ss:
		return
	if active_device_tab == 2:
		match axis_key:
			"throttle":
				if "kbm_invert_throttle" in ss:
					ss.kbm_invert_throttle = val
			"roll":
				if "kbm_invert_roll" in ss:
					ss.kbm_invert_roll = val
			"pitch":
				if "kbm_invert_pitch" in ss:
					ss.kbm_invert_pitch = val
			"yaw":
				if "kbm_invert_yaw" in ss:
					ss.kbm_invert_yaw = val
		ss.save_settings()
		if ss.has_signal("kbm_settings_changed"):
			ss.kbm_settings_changed.emit()
		if _kbm_tab != null:
			_kbm_tab.refresh(ss)
	else:
		match axis_key:
			"throttle":
				ss.inv_throttle = val
			"roll":
				ss.inv_roll = val
			"pitch":
				ss.inv_pitch = val
			"yaw":
				ss.inv_yaw = val
		ss.save_settings()
		ss.calibration_changed.emit()


func _on_live_deadzone_changed(v: float) -> void:
	if _is_updating_ui or not ss:
		return
	if active_device_tab == 2:
		var kbm_dz: float = clampf(v, 0.0, 0.15)
		if "kbm_mouse_deadzone" in ss:
			ss.kbm_mouse_deadzone = kbm_dz
		ss.save_settings()
		if ss.has_signal("kbm_settings_changed"):
			ss.kbm_settings_changed.emit()
		if live_input_strip != null:
			live_input_strip.set_deadzone_display(kbm_dz, true)
		if device_visual_widget != null:
			device_visual_widget.set_deadzone(ss.deadzone, kbm_dz)
		if _kbm_tab != null:
			_kbm_tab.refresh(ss)
	else:
		ss.deadzone = v
		if ss.rate_profile:
			ss.rate_profile.stick_deadband = v
		ss.save_settings()
		ss.calibration_changed.emit()
		if ss.rate_profile:
			ss.profile_changed.emit(ss.rate_profile)
		if live_input_strip != null:
			live_input_strip.set_deadzone_display(v, false)
		if device_visual_widget != null:
			var kbm_dz_cur: float = float(ss.kbm_mouse_deadzone) if ("kbm_mouse_deadzone" in ss) else 0.02
			device_visual_widget.set_deadzone(v, kbm_dz_cur)
		if curve_preview and curve_preview.has_method("set_configs") and ss.rate_profile:
			curve_preview.set_configs(ss.rate_profile.roll, ss.rate_profile.pitch, ss.rate_profile.yaw, v)


func _sync_live_controls_from_settings() -> void:
	if not ss:
		return
	var prev_updating: bool = _is_updating_ui
	_is_updating_ui = true
	var is_kbm: bool = (active_device_tab == 2)
	if is_kbm:
		if chk_inv_thr and "kbm_invert_throttle" in ss:
			chk_inv_thr.set_pressed_no_signal(bool(ss.kbm_invert_throttle))
		if chk_inv_yaw and "kbm_invert_yaw" in ss:
			chk_inv_yaw.set_pressed_no_signal(bool(ss.kbm_invert_yaw))
		if chk_inv_pit and "kbm_invert_pitch" in ss:
			chk_inv_pit.set_pressed_no_signal(bool(ss.kbm_invert_pitch))
		if chk_inv_rol and "kbm_invert_roll" in ss:
			chk_inv_rol.set_pressed_no_signal(bool(ss.kbm_invert_roll))
		var kbm_dz: float = float(ss.kbm_mouse_deadzone) if ("kbm_mouse_deadzone" in ss) else 0.02
		if live_input_strip != null:
			live_input_strip.set_deadzone_display(kbm_dz, true)
	else:
		if chk_inv_thr:
			chk_inv_thr.set_pressed_no_signal(ss.inv_throttle)
		if chk_inv_yaw:
			chk_inv_yaw.set_pressed_no_signal(ss.inv_yaw)
		if chk_inv_pit:
			chk_inv_pit.set_pressed_no_signal(ss.inv_pitch)
		if chk_inv_rol:
			chk_inv_rol.set_pressed_no_signal(ss.inv_roll)
		if live_input_strip != null:
			live_input_strip.set_deadzone_display(ss.deadzone, false)
	if device_visual_widget != null:
		var kbm_dz2: float = float(ss.kbm_mouse_deadzone) if ("kbm_mouse_deadzone" in ss) else 0.02
		device_visual_widget.set_deadzone(ss.deadzone, kbm_dz2)
		if "stick_mode" in ss:
			device_visual_widget.set_stick_mode(int(ss.stick_mode))
		if "kbm_flight_bindings" in ss and ss.kbm_flight_bindings is Dictionary:
			device_visual_widget.set_key_bindings(ss.kbm_flight_bindings as Dictionary)
	_is_updating_ui = prev_updating


func _build_gamepad_tab(parent: Control) -> void:
	var card := _create_card(I18nScript.t("CONTROLLER / GAMEPAD (STANDARD INPUT)"), "gamepad")
	parent.add_child(card)
	var card_vb := card.get_child(0) as VBoxContainer

	lbl_gamepad_status = Label.new()
	lbl_gamepad_status.text = I18nScript.t("Searching for gamepad...")
	lbl_gamepad_status.add_theme_font_size_override("font_size", 13)
	card_vb.add_child(lbl_gamepad_status)

	var note_lbl := Label.new()
	note_lbl.text = I18nScript.t("Direct standard input: throttle and sticks are read directly. Inversion and deadzone are configured in the LIVE INPUT bar above.")
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_lbl.add_theme_font_size_override("font_size", 12)
	note_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	card_vb.add_child(note_lbl)

	opt_stick_mode_gamepad = _build_stick_mode_row(card_vb)

	var gp_btn_hbox := HBoxContainer.new()
	gp_btn_hbox.add_theme_constant_override("separation", 10)
	card_vb.add_child(gp_btn_hbox)

	var btn_gp_range := MenuButtonScene.instantiate() as AcidMenuButton
	btn_gp_range.text = I18nScript.t("MEASURE LIMITS (RANGE)")
	(btn_gp_range as AcidMenuButton).variant = AcidMenuButton.VariantKind.SECONDARY
	btn_gp_range.custom_minimum_size = Vector2(220, UI.MIN_CLICK_H)
	btn_gp_range.set_meta("no_ui_click", true)
	btn_gp_range.pressed.connect(_open_range_calibration)
	gp_btn_hbox.add_child(btn_gp_range)

	_update_joypad_status_label()


# ─────────────────────────────────────────────────────────────────────────────
# Блок E & F: Пульт, калибровка и раскладка осей
# ─────────────────────────────────────────────────────────────────────────────
func _build_controller_section(parent: Control) -> void:
	var card = _create_card(I18nScript.t("STICK LAYOUT & AXES (FPV RADIO)"), "gamepad")
	parent.add_child(card)

	var card_vb = card.get_child(0) as VBoxContainer

	opt_stick_mode_fpv = _build_stick_mode_row(card_vb)

	var hint_top := Label.new()
	hint_top.text = I18nScript.t("Axis inversion and deadzone are in the LIVE INPUT bar above; the calibration wizard is in the header.")
	hint_top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_top.add_theme_font_size_override("font_size", 12)
	hint_top.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	card_vb.add_child(hint_top)

	_fpv_advanced_section = CollapsibleSectionScript.new()
	_fpv_advanced_section.title_text = I18nScript.t("ADVANCED: AXIS CHANNELS, RANGE & HALF-RANGE THROTTLE")
	_fpv_advanced_section.expanded = false
	card_vb.add_child(_fpv_advanced_section)
	var adv_vb: VBoxContainer = _fpv_advanced_section.get_content_container()

	# Таблица назначенных каналов осей (только чтение — назначаются мастером калибровки)
	var grid_ax = GridContainer.new()
	grid_ax.columns = 2
	grid_ax.add_theme_constant_override("h_separation", 24)
	grid_ax.add_theme_constant_override("v_separation", 6)
	adv_vb.add_child(grid_ax)

	var h1 = Label.new(); h1.text = I18nScript.t("Channel"); h1.add_theme_color_override("font_color", UI.TEXT_SECONDARY); grid_ax.add_child(h1)
	var h2 = Label.new(); h2.text = I18nScript.t("Physical Axis"); h2.add_theme_color_override("font_color", UI.TEXT_SECONDARY); grid_ax.add_child(h2)

	var l_th = Label.new(); l_th.text = I18nScript.t("Throttle"); l_th.add_theme_color_override("font_color", UI.AXIS_THROTTLE); grid_ax.add_child(l_th)
	lbl_axis_thr = Label.new(); lbl_axis_thr.text = I18nScript.t("Axis -"); grid_ax.add_child(lbl_axis_thr)

	var l_yw = Label.new(); l_yw.text = I18nScript.t("Yaw"); l_yw.add_theme_color_override("font_color", UI.AXIS_YAW); grid_ax.add_child(l_yw)
	lbl_axis_yaw = Label.new(); lbl_axis_yaw.text = I18nScript.t("Axis -"); grid_ax.add_child(lbl_axis_yaw)

	var l_pt = Label.new(); l_pt.text = I18nScript.t("Pitch"); l_pt.add_theme_color_override("font_color", UI.AXIS_PITCH); grid_ax.add_child(l_pt)
	lbl_axis_pit = Label.new(); lbl_axis_pit.text = I18nScript.t("Axis -"); grid_ax.add_child(lbl_axis_pit)

	var l_ro = Label.new(); l_ro.text = I18nScript.t("Roll"); l_ro.add_theme_color_override("font_color", UI.AXIS_ROLL); grid_ax.add_child(l_ro)
	lbl_axis_rol = Label.new(); lbl_axis_rol.text = I18nScript.t("Axis -"); grid_ax.add_child(lbl_axis_rol)

	var half_thr_row = HBoxContainer.new()
	half_thr_row.add_theme_constant_override("separation", 8)
	adv_vb.add_child(half_thr_row)

	chk_half_thr = CheckBox.new()
	chk_half_thr.name = "HalfThr"
	chk_half_thr.text = I18nScript.t("Half-range throttle 0..1 (Linux / FPV)")
	chk_half_thr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk_half_thr.tooltip_text = I18nScript.t("Enable if your throttle stick reports 0..1 (e.g., on Linux) instead of -1..+1")
	if ss: chk_half_thr.button_pressed = ss.throttle_half_range
	chk_half_thr.toggled.connect(_on_half_thr_toggled)
	half_thr_row.add_child(chk_half_thr)

	var btn_half_tip := InfoTipButtonScript.new()
	btn_half_tip.custom_minimum_size = Vector2(34, 34)
	btn_half_tip.setup(
		I18nScript.t("On some FPV radios (especially on Linux or via USB ExpressLRS / Betaflight), the bottom of the throttle stick reports 0.0 instead of -1.0. If your drone takes off at 50% thrust with throttle down, enable this option."),
		I18nScript.t("Half-range throttle 0..1")
	)
	half_thr_row.add_child(btn_half_tip)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.add_theme_constant_override("separation", 10)
	adv_vb.add_child(btn_hbox)

	btn_calibrate_range = MenuButtonScene.instantiate() as AcidMenuButton
	btn_calibrate_range.text = I18nScript.t("MEASURE LIMITS (RANGE)")
	(btn_calibrate_range as AcidMenuButton).variant = AcidMenuButton.VariantKind.SECONDARY
	btn_calibrate_range.set_meta("no_ui_click", true)
	btn_calibrate_range.pressed.connect(_open_range_calibration)
	btn_hbox.add_child(btn_calibrate_range)
	btn_calibrate_range.custom_minimum_size = Vector2(220, UI.MIN_CLICK_H)


# ─────────────────────────────────────────────────────────────────────────────
# Блок КНОПКИ (T6 + Пас + Запрос паса)
# ─────────────────────────────────────────────────────────────────────────────
func _build_buttons_section(parent: Control) -> void:
	var card = _create_card(I18nScript.t("ACTION BUTTONS"), "gamepad")
	parent.add_child(card)
	var card_vb = card.get_child(0) as VBoxContainer

	var title_lbl = Label.new()
	title_lbl.text = I18nScript.t("Throw ball:")
	title_lbl.add_theme_font_size_override("font_size", 13)
	title_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	card_vb.add_child(title_lbl)

	if _binding_mgr:
		_binding_mgr.slot_labels.clear()
		_binding_mgr.pass_slot_labels.clear()

	for slot_idx in range(3):
		var row = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		card_vb.add_child(row)

		var slot_name = Label.new()
		slot_name.text = I18nScript.t("Slot %d:") % (slot_idx + 1)
		slot_name.custom_minimum_size = Vector2(60, 0)
		slot_name.add_theme_font_size_override("font_size", 12)
		slot_name.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		row.add_child(slot_name)

		var bind_lbl = Label.new()
		bind_lbl.name = "SlotLabel_%d" % slot_idx
		bind_lbl.text = "..."
		bind_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bind_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(bind_lbl)
		if _binding_mgr:
			_binding_mgr.slot_labels.append(bind_lbl)

		var btn_assign = Button.new()
		btn_assign.text = I18nScript.t("Assign")
		btn_assign.theme_type_variation = &"ButtonSecondary"
		btn_assign.custom_minimum_size = Vector2(92, 34)
		btn_assign.add_theme_font_size_override("font_size", 12)
		var s = slot_idx
		btn_assign.pressed.connect(func():
			var router = _get_input_router()
			if _binding_mgr:
				_binding_mgr.start_listening(s, router)
		)
		row.add_child(btn_assign)

		var btn_clear = Button.new()
		btn_clear.text = I18nScript.t("Clear")
		btn_clear.theme_type_variation = &"ButtonSecondary"
		btn_clear.custom_minimum_size = Vector2(80, 34)
		btn_clear.add_theme_font_size_override("font_size", 12)
		btn_clear.pressed.connect(func():
			if is_listening():
				_binding_mgr.cancel_listening()
			if ss:
				ss.clear_throw_binding(s)
		)
		row.add_child(btn_clear)

	var pass_title = Label.new()
	pass_title.text = I18nScript.t("Pass to ally:")
	pass_title.add_theme_font_size_override("font_size", 13)
	pass_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	card_vb.add_child(pass_title)

	for slot_idx in range(3):
		var prow = HBoxContainer.new()
		prow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_theme_constant_override("separation", 8)
		card_vb.add_child(prow)

		var pslot_name = Label.new()
		pslot_name.text = I18nScript.t("Pass %d:") % (slot_idx + 1)
		pslot_name.custom_minimum_size = Vector2(60, 0)
		pslot_name.add_theme_font_size_override("font_size", 12)
		pslot_name.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		prow.add_child(pslot_name)

		var pbind_lbl = Label.new()
		pbind_lbl.name = "PassSlotLabel_%d" % slot_idx
		pbind_lbl.text = "..."
		pbind_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbind_lbl.add_theme_font_size_override("font_size", 12)
		prow.add_child(pbind_lbl)
		if _binding_mgr:
			_binding_mgr.pass_slot_labels.append(pbind_lbl)

		var btn_pass_assign = Button.new()
		btn_pass_assign.text = I18nScript.t("Assign")
		btn_pass_assign.theme_type_variation = &"ButtonSecondary"
		btn_pass_assign.custom_minimum_size = Vector2(92, 34)
		btn_pass_assign.add_theme_font_size_override("font_size", 12)
		var ps: int = slot_idx
		btn_pass_assign.pressed.connect(func():
			var router = _get_input_router()
			if _binding_mgr:
				_binding_mgr.start_listening(ButtonBindingManager.PASS_SLOT_BASE + ps, router)
		)
		prow.add_child(btn_pass_assign)

		var btn_pass_clear = Button.new()
		btn_pass_clear.text = I18nScript.t("Clear")
		btn_pass_clear.theme_type_variation = &"ButtonSecondary"
		btn_pass_clear.custom_minimum_size = Vector2(80, 34)
		btn_pass_clear.add_theme_font_size_override("font_size", 12)
		btn_pass_clear.pressed.connect(func():
			if is_listening():
				_binding_mgr.cancel_listening()
			if ss and ss.has_method("clear_pass_binding"):
				ss.clear_pass_binding(ps)
		)
		prow.add_child(btn_pass_clear)

	var ask_row = HBoxContainer.new()
	ask_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ask_row.add_theme_constant_override("separation", 8)
	card_vb.add_child(ask_row)

	var ask_name = Label.new()
	ask_name.text = I18nScript.t("Request pass:")
	ask_name.custom_minimum_size = Vector2(88, 0)
	ask_name.add_theme_font_size_override("font_size", 12)
	ask_name.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	ask_row.add_child(ask_name)

	var ask_lbl = Label.new()
	ask_lbl.name = "AskPassLabel"
	ask_lbl.text = "..."
	ask_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ask_lbl.add_theme_font_size_override("font_size", 12)
	ask_row.add_child(ask_lbl)
	if _binding_mgr:
		_binding_mgr.ask_pass_label = ask_lbl

	var btn_ask_assign = Button.new()
	btn_ask_assign.text = I18nScript.t("Assign")
	btn_ask_assign.theme_type_variation = &"ButtonSecondary"
	btn_ask_assign.custom_minimum_size = Vector2(92, 34)
	btn_ask_assign.add_theme_font_size_override("font_size", 12)
	btn_ask_assign.pressed.connect(func():
		var router = _get_input_router()
		if _binding_mgr:
			_binding_mgr.start_listening(ButtonBindingManager.ASK_PASS_SLOT, router)
	)
	ask_row.add_child(btn_ask_assign)

	var btn_ask_clear = Button.new()
	btn_ask_clear.text = I18nScript.t("Clear")
	btn_ask_clear.theme_type_variation = &"ButtonSecondary"
	btn_ask_clear.custom_minimum_size = Vector2(80, 34)
	btn_ask_clear.add_theme_font_size_override("font_size", 12)
	btn_ask_clear.pressed.connect(func():
		if is_listening():
			_binding_mgr.cancel_listening()
		if ss and ss.has_method("clear_ask_pass_binding"):
			ss.clear_ask_pass_binding()
	)
	ask_row.add_child(btn_ask_clear)

	var bot_row = HBoxContainer.new()
	bot_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_theme_constant_override("separation", 10)
	card_vb.add_child(bot_row)

	var btn_default = Button.new()
	btn_default.text = I18nScript.t("Default")
	btn_default.theme_type_variation = &"ButtonSecondary"
	btn_default.custom_minimum_size = Vector2(130, 34)
	btn_default.add_theme_font_size_override("font_size", 12)
	btn_default.pressed.connect(func():
		if is_listening():
			_binding_mgr.cancel_listening()
		if ss:
			ss.reset_throw_bindings()
			if ss.has_method("reset_pass_bindings"):
				ss.reset_pass_bindings()
	)
	bot_row.add_child(btn_default)

	var prompt = Label.new()
	prompt.text = I18nScript.t("Click \"Assign\" to bind a button, switch, or key.")
	prompt.add_theme_font_size_override("font_size", 11)
	prompt.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_child(prompt)
	if _binding_mgr:
		_binding_mgr.lbl_prompt = prompt

	_refresh_buttons_ui()


func _refresh_buttons_ui() -> void:
	if _binding_mgr:
		_binding_mgr.refresh_buttons_ui()
	if device_visual_widget != null and ss != null and "kbm_flight_bindings" in ss and ss.kbm_flight_bindings is Dictionary:
		device_visual_widget.set_key_bindings(ss.kbm_flight_bindings as Dictionary)


# ─────────────────────────────────────────────────────────────────────────────
# Синхронизация и обновление полей интерфейса
# ─────────────────────────────────────────────────────────────────────────────
func _refresh_all() -> void:
	if not ss:
		return
	_is_updating_ui = true

	if rates_view != null and is_instance_valid(rates_view):
		rates_view.ss = ss
		rates_view.refresh()

	if "stick_mode" in ss:
		var mode_idx: int = clampi(int(ss.stick_mode) - 1, 0, 3)
		if opt_stick_mode_fpv:
			opt_stick_mode_fpv.select(mode_idx)
		if opt_stick_mode_gamepad:
			opt_stick_mode_gamepad.select(mode_idx)
	_refresh_axis_labels()
	_refresh_buttons_ui()
	_update_joypad_status_label()
	_update_visual_header_labels()

	if opt_kbm_enabled and ss:
		opt_kbm_enabled.select(clampi(int(ss.kbm_enabled_mode), 0, opt_kbm_enabled.item_count - 1))
	if _kbm_tab:
		_kbm_tab.refresh(ss)

	_is_updating_ui = false


func _refresh_axis_labels() -> void:
	if not ss:
		return
	if lbl_axis_thr: lbl_axis_thr.text = I18nScript.t("Axis %d") % ss.axis_throttle
	if lbl_axis_yaw: lbl_axis_yaw.text = I18nScript.t("Axis %d") % ss.axis_yaw
	if lbl_axis_pit: lbl_axis_pit.text = I18nScript.t("Axis %d") % ss.axis_pitch
	if lbl_axis_rol: lbl_axis_rol.text = I18nScript.t("Axis %d") % ss.axis_roll
	if chk_half_thr and ss: chk_half_thr.set_pressed_no_signal(ss.throttle_half_range)
	_sync_live_controls_from_settings()


# ─────────────────────────────────────────────────────────────────────────────
# Калибровка пульта через CalibrationWizard
# ─────────────────────────────────────────────────────────────────────────────
func _ensure_wizard_instance() -> void:
	if not wizard_instance:
		wizard_instance = CalibrationWizardScript.new()
		wizard_instance.name = "ControllerPanelWizard"
		wizard_instance.wizard_completed.connect(_on_wizard_completed)
		wizard_instance.range_calibration_completed.connect(_on_range_calibration_completed)
		wizard_instance.wizard_cancelled.connect(_on_wizard_closed)
		add_child(wizard_instance)


func _open_calibration_wizard() -> void:
	_ensure_wizard_instance()
	wizard_instance.start_wizard(true)


func _open_range_calibration() -> void:
	_ensure_wizard_instance()
	if ss:
		wizard_instance.start_range_calibration(ss.axis_throttle, ss.axis_yaw, ss.axis_pitch, ss.axis_roll)
	else:
		wizard_instance.start_range_calibration()


func _on_range_calibration_completed(ranges: Dictionary) -> void:
	if ss and ss.has_method("set_calibration_range_dict"):
		ss.set_calibration_range_dict(ranges, true)
	_refresh_all()


func _on_wizard_completed(
	thr_axis: int, thr_inv: bool,
	yaw_axis: int, yaw_inv: bool,
	pit_axis: int, pit_inv: bool,
	rol_axis: int, rol_inv: bool,
	guid: String
) -> void:
	if ss:
		ss.axis_throttle = thr_axis
		ss.inv_throttle = thr_inv
		if _get_current_os_name() == "Linux":
			if wizard_instance and "detected_thr_half" in wizard_instance:
				ss.throttle_half_range = wizard_instance.detected_thr_half
		else:
			ss.throttle_half_range = false
		ss.axis_yaw = yaw_axis
		ss.inv_yaw = yaw_inv
		ss.axis_pitch = pit_axis
		ss.inv_pitch = pit_inv
		ss.axis_roll = rol_axis
		ss.inv_roll = rol_inv
		if "calibrated" in ss:
			ss.calibrated = true
		if guid != "":
			ss.device_guid = guid
			if "calibrated_guid" in ss:
				ss.calibrated_guid = guid
		ss.save_settings()
		ss.calibration_changed.emit()
	_refresh_all()


func _on_wizard_closed() -> void:
	_refresh_all()


func _get_current_os_name() -> String:
	return _os_name_override if not _os_name_override.is_empty() else OS.get_name()


func _on_half_thr_toggled(val: bool) -> void:
	if _is_updating_ui:
		return
	if not val:
		if ss:
			ss.throttle_half_range = false
			ss.save_settings()
			ss.calibration_changed.emit()
		return
	var os_name: String = _get_current_os_name()
	if os_name == "Linux":
		if ss:
			ss.throttle_half_range = true
			ss.save_settings()
			ss.calibration_changed.emit()
		return
	if chk_half_thr:
		chk_half_thr.set_pressed_no_signal(false)
	_show_half_thr_os_warning(os_name)


func _show_half_thr_os_warning(os_name: String) -> void:
	if _half_thr_confirm_dialog == null:
		_half_thr_confirm_dialog = ConfirmationDialog.new()
		_half_thr_confirm_dialog.title = I18nScript.t("Linux setting")
		_half_thr_confirm_dialog.ok_button_text = I18nScript.t("Yes, enable")
		_half_thr_confirm_dialog.cancel_button_text = I18nScript.t("No, keep disabled")
		_half_thr_confirm_dialog.dialog_autowrap = true
		_half_thr_confirm_dialog.min_size = Vector2i(460, 0)
		_half_thr_confirm_dialog.confirmed.connect(_on_half_thr_confirmed)
		add_child(_half_thr_confirm_dialog)
	_half_thr_confirm_dialog.dialog_text = I18nScript.t("You are running %s, not Linux.\n\n\"Half-range throttle 0..1\" is normally only needed on Linux. On %s, enabling it disables the lower half of the throttle stick on most radios.\n\nEnable this setting anyway?") % [os_name, os_name]
	_half_thr_confirm_dialog.popup_centered()


func _on_half_thr_confirmed() -> void:
	if chk_half_thr:
		chk_half_thr.set_pressed_no_signal(true)
	if ss:
		ss.throttle_half_range = true
		ss.save_settings()
		ss.calibration_changed.emit()


# ─────────────────────────────────────────────────────────────────────────────
# Вспомогательные методы создания компонентов интерфейса
# ─────────────────────────────────────────────────────────────────────────────
func _create_card(title_text: String, icon_name: String = "") -> PanelContainer:
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb = ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_PANEL
	sb.corner_brackets = true
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	if icon_name != "":
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.add_child(UIIcons.make_icon_rect(icon_name, 18, UI.ACCENT_PRIMARY))
		var lbl = Label.new()
		lbl.text = title_text
		lbl.theme_type_variation = &"LabelSection"
		hb.add_child(lbl)
		vb.add_child(hb)
	else:
		var lbl = Label.new()
		lbl.text = title_text
		lbl.theme_type_variation = &"LabelSection"
		vb.add_child(lbl)

	return panel
