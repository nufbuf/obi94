class_name DuelSetupScreen
extends Control

## DuelSetupScreen: Меню создания оффлайн-дуэли «Догонялки 1 на 1»

signal start_requested(role: String, map_path: String)
signal cancelled()

const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const LabeledToggleScene = preload("res://ui/components/labeled_toggle.tscn")
const HitboxPreviewWidgetScript = preload("res://ui/components/hitbox_preview_widget.gd")
const EmblemChoiceButtonScript = preload("res://ui/components/emblem_choice_button.gd")

const TEX_PREY = preload("res://ui/icons/modes/duel_prey_128.png")
const TEX_HUNTER = preload("res://ui/icons/modes/duel_hunter_128.png")

const COL_ORANGE := Color(1.00, 0.55, 0.15)
const COL_BLUE := Color(0.20, 0.55, 1.00)
const COL_TEXT := UI.TEXT_PRIMARY
const COL_MUTED := UI.TEXT_SECONDARY

var _selected_role: String = "orange"
var _btn_orange: EmblemChoiceButtonScript
var _btn_blue: EmblemChoiceButtonScript
var _opt_map: OptionButton
var _map_paths: Array[String] = []
var _lbl_no_maps: Label
var _btn_start: Button

var _spin_duration: SpinBox
var _chk_infinite_time: CheckBox
var _chk_bot: CheckBox
var _opt_bot_diff: OptionButton
var _chk_explode_on_touch: LabeledToggle
var _spin_fatigue_max_pct: SpinBox
var _spin_fatigue_ramp_sec: SpinBox
var _spin_respawn_delay: SpinBox
var _hitbox_widget: HitboxPreviewWidgetScript


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	_refresh_selection()
	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("connect_ui_buttons"):
		sfx.connect_ui_buttons(self)


func _on_visibility_changed() -> void:
	if not visible:
		return
	_populate_maps()
	var ss_vis = get_node_or_null("/root/SettingsService")
	if ss_vis:
		if "duel_start_role" in ss_vis and (ss_vis.duel_start_role == "blue" or ss_vis.duel_start_role == "orange"):
			_selected_role = ss_vis.duel_start_role
		if _hitbox_widget and "duel_touch_radius" in ss_vis:
			_hitbox_widget.set_radius_no_signal(float(ss_vis.duel_touch_radius))
		var f_max: int = GameRules.clamp_duel_slowdown_max_pct(int(ss_vis.duel_slowdown_max_pct)) if ("duel_slowdown_max_pct" in ss_vis) else GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
		var f_ramp: int = GameRules.clamp_duel_slowdown_ramp_sec(int(ss_vis.duel_slowdown_ramp_sec)) if ("duel_slowdown_ramp_sec" in ss_vis) else GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT
		if _spin_fatigue_max_pct:
			_spin_fatigue_max_pct.set_value_no_signal(f_max)
		if _spin_fatigue_ramp_sec:
			_spin_fatigue_ramp_sec.set_value_no_signal(f_ramp)
			_spin_fatigue_ramp_sec.editable = f_max > 0
		var r_sec: int = GameRules.clamp_duel_respawn_delay(int(ss_vis.duel_respawn_delay_sec)) if ("duel_respawn_delay_sec" in ss_vis) else GameRules.DUEL_RESPAWN_DELAY_DEFAULT
		if _spin_respawn_delay:
			_spin_respawn_delay.set_value_no_signal(r_sec)
	_refresh_selection()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	theme = UITheme
	var ss = get_node_or_null("/root/SettingsService")
	if ss and "duel_start_role" in ss and (ss.duel_start_role == "blue" or ss.duel_start_role == "orange"):
		_selected_role = ss.duel_start_role

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = UI.OVERLAY_DIM
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelWindow"
	card.custom_minimum_size = Vector2(1040, 0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", UI.SPACE_16)
	card.add_child(vbox)

	var title := Label.new()
	title.text = tr("1V1 DUEL // HUNT")
	title.theme_type_variation = &"LabelSection"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# Двухколоночный макет: слева круглые роли, справа аккуратные строки настроек
	var body_hbox := HBoxContainer.new()
	body_hbox.add_theme_constant_override("separation", UI.SPACE_24)
	vbox.add_child(body_hbox)

	# --- Левая колонка: Стартовая роль ---
	var role_panel := PanelContainer.new()
	role_panel.theme_type_variation = &"PanelCard"
	role_panel.custom_minimum_size = Vector2(236, 0)
	body_hbox.add_child(role_panel)

	var role_vbox := VBoxContainer.new()
	role_vbox.add_theme_constant_override("separation", 12)
	role_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	role_panel.add_child(role_vbox)

	var role_hdr := Label.new()
	role_hdr.text = tr("STARTING ROLE")
	role_hdr.theme_type_variation = &"LabelHudCaption"
	role_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_vbox.add_child(role_hdr)

	var role_list := VBoxContainer.new()
	role_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_list.alignment = BoxContainer.ALIGNMENT_CENTER
	role_list.add_theme_constant_override("separation", 18)
	role_vbox.add_child(role_list)

	_btn_orange = EmblemChoiceButtonScript.new()
	_btn_orange.setup(tr("PREY"), "", TEX_PREY, COL_ORANGE, 122.0)
	_btn_orange.tooltip_text = tr("Start as Prey (orange): evade the hunter and earn survival points")
	_btn_orange.pressed.connect(func(): _on_role_selected("orange"))
	role_list.add_child(_btn_orange)

	_btn_blue = EmblemChoiceButtonScript.new()
	_btn_blue.setup(tr("HUNTER"), "", TEX_HUNTER, COL_BLUE, 122.0)
	_btn_blue.tooltip_text = tr("Start as Hunter (blue): catch and touch the prey to swap roles")
	_btn_blue.pressed.connect(func(): _on_role_selected("blue"))
	role_list.add_child(_btn_blue)

	# --- Правая колонка: Настройки матча ---
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 8)
	body_hbox.add_child(right_vbox)

	# Строка 1: Карта Дуэли
	var row_map := _make_row(right_vbox)
	var map_lbl := _make_row_label(tr("Duel Map:"), 190.0)
	row_map.add_child(map_lbl)

	_opt_map = OptionButton.new()
	_opt_map.theme_type_variation = &"OptionButtonDefault"
	_opt_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_map.custom_minimum_size = Vector2(280, 42)
	var map_popup: PopupMenu = _opt_map.get_popup()
	map_popup.min_size = Vector2i(360, 0)
	map_popup.max_size = Vector2i(1000, 280)
	row_map.add_child(_opt_map)

	_lbl_no_maps = Label.new()
	_lbl_no_maps.text = tr("No Duel maps found. Create one in the Workshop.")
	_lbl_no_maps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_no_maps.add_theme_color_override("font_color", UI.STATE_DANGER)
	_lbl_no_maps.visible = false
	right_vbox.add_child(_lbl_no_maps)

	# Строка 2: Время матча + Бесконечное время
	var row_time := _make_row(right_vbox)
	row_time.add_child(_make_row_label(tr("Match Time:"), 190.0))

	_spin_duration = SpinBox.new()
	_spin_duration.min_value = 1
	_spin_duration.max_value = 60
	_spin_duration.step = 1
	_spin_duration.suffix = tr(" min")
	_spin_duration.value = ss.duel_duration_min if (ss and "duel_duration_min" in ss) else 5
	_spin_duration.custom_minimum_size = Vector2(144, 40)
	row_time.add_child(_spin_duration)

	row_time.add_child(_make_spacer())

	_chk_infinite_time = CheckBox.new()
	_chk_infinite_time.text = tr("Infinite time (practice)")
	if ss and "duel_infinite_time" in ss:
		_chk_infinite_time.button_pressed = ss.duel_infinite_time
	_chk_infinite_time.toggled.connect(func(on: bool):
		_spin_duration.editable = not on
	)
	_spin_duration.editable = not _chk_infinite_time.button_pressed
	row_time.add_child(_chk_infinite_time)

	# Строка 3: Бот-соперник + Сложность
	var row_bot := _make_row(right_vbox)
	_chk_bot = CheckBox.new()
	_chk_bot.text = tr("Bot opponent")
	_chk_bot.custom_minimum_size = Vector2(190, 40)
	if ss and "duel_bot_enabled" in ss:
		_chk_bot.button_pressed = ss.duel_bot_enabled
	row_bot.add_child(_chk_bot)

	row_bot.add_child(_make_spacer())

	var diff_lbl := Label.new()
	diff_lbl.text = tr("Difficulty:")
	diff_lbl.add_theme_color_override("font_color", COL_MUTED)
	row_bot.add_child(diff_lbl)

	_opt_bot_diff = OptionButton.new()
	_opt_bot_diff.add_item(tr("Easy", &"duel_diff"))
	_opt_bot_diff.add_item(tr("Medium", &"duel_diff"))
	_opt_bot_diff.add_item(tr("Pro"))
	_opt_bot_diff.selected = clampi(ss.duel_bot_difficulty if (ss and "duel_bot_difficulty" in ss) else 1, 0, 2)
	_opt_bot_diff.custom_minimum_size = Vector2(170, 40)
	_opt_bot_diff.disabled = not _chk_bot.button_pressed
	_chk_bot.toggled.connect(func(on: bool):
		_opt_bot_diff.disabled = not on
	)
	row_bot.add_child(_opt_bot_diff)

	# Строка 4: Механика усталости — макс. усталость (%)
	var row_f_max := _make_row(right_vbox)
	row_f_max.add_child(_make_row_label(tr("Max prey fatigue:"), 215.0))

	var init_fatigue_max: int = GameRules.clamp_duel_slowdown_max_pct(int(ss.duel_slowdown_max_pct)) if (ss and "duel_slowdown_max_pct" in ss) else GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
	_spin_fatigue_max_pct = SpinBox.new()
	_spin_fatigue_max_pct.name = "SpinDuelFatigueMaxPct"
	_spin_fatigue_max_pct.min_value = GameRules.DUEL_SLOWDOWN_MAX_PCT_MIN
	_spin_fatigue_max_pct.max_value = GameRules.DUEL_SLOWDOWN_MAX_PCT_MAX
	_spin_fatigue_max_pct.step = GameRules.DUEL_SLOWDOWN_MAX_PCT_STEP
	_spin_fatigue_max_pct.rounded = true
	_spin_fatigue_max_pct.suffix = " %"
	_spin_fatigue_max_pct.value = init_fatigue_max
	_spin_fatigue_max_pct.custom_minimum_size = Vector2(144, 40)
	_spin_fatigue_max_pct.tooltip_text = tr("Maximum prey slowdown from fatigue (0% — fatigue disabled)")
	row_f_max.add_child(_spin_fatigue_max_pct)

	row_f_max.add_child(_make_spacer())

	var fatigue_max_hint := Label.new()
	fatigue_max_hint.text = tr("0% — fatigue disabled")
	fatigue_max_hint.theme_type_variation = &"LabelCaption"
	fatigue_max_hint.add_theme_color_override("font_color", COL_MUTED)
	row_f_max.add_child(fatigue_max_hint)

	# Строка 5: Механика усталости — время уставания (сек)
	var row_f_ramp := _make_row(right_vbox)
	row_f_ramp.add_child(_make_row_label(tr("Fatigue ramp time:"), 215.0))

	var init_fatigue_ramp: int = GameRules.clamp_duel_slowdown_ramp_sec(int(ss.duel_slowdown_ramp_sec)) if (ss and "duel_slowdown_ramp_sec" in ss) else GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT
	_spin_fatigue_ramp_sec = SpinBox.new()
	_spin_fatigue_ramp_sec.name = "SpinDuelFatigueRampSec"
	_spin_fatigue_ramp_sec.min_value = GameRules.DUEL_SLOWDOWN_RAMP_SEC_MIN
	_spin_fatigue_ramp_sec.max_value = GameRules.DUEL_SLOWDOWN_RAMP_SEC_MAX
	_spin_fatigue_ramp_sec.step = GameRules.DUEL_SLOWDOWN_RAMP_SEC_STEP
	_spin_fatigue_ramp_sec.rounded = true
	_spin_fatigue_ramp_sec.suffix = tr(" sec")
	_spin_fatigue_ramp_sec.value = init_fatigue_ramp
	_spin_fatigue_ramp_sec.custom_minimum_size = Vector2(144, 40)
	_spin_fatigue_ramp_sec.tooltip_text = tr("Active flight time until max fatigue (recovers 5%/sec after 3 s rest)")
	_spin_fatigue_ramp_sec.editable = init_fatigue_max > 0
	_spin_fatigue_max_pct.value_changed.connect(func(val: float):
		if _spin_fatigue_ramp_sec:
			_spin_fatigue_ramp_sec.editable = GameRules.clamp_duel_slowdown_max_pct(int(round(val))) > 0
	)
	row_f_ramp.add_child(_spin_fatigue_ramp_sec)

	row_f_ramp.add_child(_make_spacer())

	var fatigue_ramp_hint := Label.new()
	fatigue_ramp_hint.text = tr("Until max slowdown (rest 5%/s)")
	fatigue_ramp_hint.theme_type_variation = &"LabelCaption"
	fatigue_ramp_hint.add_theme_color_override("font_color", COL_MUTED)
	row_f_ramp.add_child(fatigue_ramp_hint)

	# Строка 6: Взрыв при касании (тумблер)
	var row_explode := _make_row(right_vbox)
	_chk_explode_on_touch = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_explode_on_touch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chk_explode_on_touch.custom_minimum_size = Vector2(0, 40)
	_chk_explode_on_touch.label_text = "Explode on touch"
	_chk_explode_on_touch.tooltip_text = tr("When the hunter catches the prey, the prey explodes")
	if ss and "duel_explode_on_touch" in ss:
		_chk_explode_on_touch.button_pressed = ss.duel_explode_on_touch
	row_explode.add_child(_chk_explode_on_touch)

	# Строка 7: КД возрождения (1–10 с)
	var row_respawn := _make_row(right_vbox)
	row_respawn.add_child(_make_row_label(tr("Respawn cooldown:"), 215.0))

	var init_respawn_sec: int = GameRules.clamp_duel_respawn_delay(int(ss.duel_respawn_delay_sec)) if (ss and "duel_respawn_delay_sec" in ss) else GameRules.DUEL_RESPAWN_DELAY_DEFAULT
	_spin_respawn_delay = SpinBox.new()
	_spin_respawn_delay.name = "SpinDuelRespawnDelay"
	_spin_respawn_delay.min_value = GameRules.DUEL_RESPAWN_DELAY_MIN
	_spin_respawn_delay.max_value = GameRules.DUEL_RESPAWN_DELAY_MAX
	_spin_respawn_delay.step = 1
	_spin_respawn_delay.rounded = true
	_spin_respawn_delay.suffix = tr(" sec")
	_spin_respawn_delay.value = init_respawn_sec
	_spin_respawn_delay.custom_minimum_size = Vector2(144, 40)
	_spin_respawn_delay.tooltip_text = tr("Player respawn delay after death in Duel (1–10 sec)")
	row_respawn.add_child(_spin_respawn_delay)

	row_respawn.add_child(_make_spacer())

	var respawn_hint := Label.new()
	respawn_hint.text = tr("After death (1–10 s)")
	respawn_hint.theme_type_variation = &"LabelCaption"
	respawn_hint.add_theme_color_override("font_color", COL_MUTED)
	row_respawn.add_child(respawn_hint)

	# Строка 8: Длинная плашка «Хитбокс касания игроков»
	_hitbox_widget = HitboxPreviewWidgetScript.new()
	var init_duel_touch: float = float(ss.duel_touch_radius) if (ss and "duel_touch_radius" in ss) else GameRules.PLAYER_TOUCH_RADIUS_DEFAULT
	_hitbox_widget.setup(init_duel_touch, false)
	right_vbox.add_child(_hitbox_widget)

	# --- Нижние кнопки ---
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", UI.SPACE_16)
	vbox.add_child(btn_row)

	var btn_cancel := MenuButtonScene.instantiate() as AcidMenuButton
	btn_cancel.text = tr("BACK")
	btn_cancel.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_cancel.custom_minimum_size = Vector2(180, UI.BTN_H)
	btn_cancel.pressed.connect(func(): cancelled.emit())
	btn_row.add_child(btn_cancel)

	btn_row.add_child(_make_spacer())

	_btn_start = MenuButtonScene.instantiate() as AcidMenuButton
	_btn_start.text = tr("START DUEL")
	_btn_start.variant = AcidMenuButton.VariantKind.PRIMARY
	_btn_start.custom_minimum_size = Vector2(240, UI.BTN_H)
	_btn_start.pressed.connect(_on_start_pressed)
	btn_row.add_child(_btn_start)

	_populate_maps()


func _make_row(parent: VBoxContainer) -> HBoxContainer:
	var panel := PanelContainer.new()
	var sb := ChamferStyleBox.new()
	sb.cut_size = UI.CUT_SM
	sb.border_width = 1.0
	sb.fill_color = Color(0.105, 0.108, 0.125, 1.0)
	sb.border_color = Color(UI.BORDER_DEFAULT, 0.65)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	panel.add_child(hbox)
	return hbox


func _make_row_label(text_val: String, min_w: float) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.custom_minimum_size = Vector2(min_w, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lbl


func _make_spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _populate_maps() -> void:
	if not _opt_map:
		return
	var prev_idx := _opt_map.selected
	var prev_path := _map_paths[prev_idx] if (prev_idx >= 0 and prev_idx < _map_paths.size()) else ""
	UIIcons.populate_map_option_button(
		_opt_map,
		CustomMapIOScript.list_maps_with_extra_builtins(),
		_map_paths,
		prev_path,
		false,
		"",
		"",
		[CustomMapIOScript.MAP_TYPE_DUEL]
	)
	var has_maps := not _map_paths.is_empty()
	_opt_map.disabled = not has_maps
	if _lbl_no_maps:
		_lbl_no_maps.visible = not has_maps
	if _btn_start:
		_btn_start.disabled = not has_maps


func _on_role_selected(role: String) -> void:
	_selected_role = role
	_refresh_selection()


func _refresh_selection() -> void:
	if _btn_orange:
		_btn_orange.is_selected = (_selected_role == "orange")
	if _btn_blue:
		_btn_blue.is_selected = (_selected_role == "blue")


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()


func _on_start_pressed() -> void:
	if _map_paths.is_empty():
		return
	var map_idx := clampi(_opt_map.selected, 0, _map_paths.size() - 1)
	var map_path := _map_paths[map_idx]
	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		ss.duel_start_role = _selected_role
		ss.duel_duration_min = int(_spin_duration.value)
		ss.duel_infinite_time = _chk_infinite_time.button_pressed
		ss.duel_bot_enabled = _chk_bot.button_pressed
		ss.duel_bot_difficulty = _opt_bot_diff.selected
		ss.duel_zone_radius = 0.0
		ss.duel_explode_on_touch = _chk_explode_on_touch.button_pressed
		if _spin_fatigue_max_pct:
			ss.duel_slowdown_max_pct = GameRules.clamp_duel_slowdown_max_pct(int(round(_spin_fatigue_max_pct.value)))
		if _spin_fatigue_ramp_sec:
			ss.duel_slowdown_ramp_sec = GameRules.clamp_duel_slowdown_ramp_sec(int(round(_spin_fatigue_ramp_sec.value)))
		if _spin_respawn_delay:
			ss.duel_respawn_delay_sec = GameRules.clamp_duel_respawn_delay(int(round(_spin_respawn_delay.value)))
		if _hitbox_widget:
			ss.duel_touch_radius = GameRules.clamp_player_touch_radius(_hitbox_widget.get_radius())
		ss.save_settings()
	if _spin_respawn_delay:
		GameRules.duel_respawn_delay_sec = GameRules.clamp_duel_respawn_delay(int(round(_spin_respawn_delay.value)))
	if _hitbox_widget:
		GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(_hitbox_widget.get_radius())
	start_requested.emit(_selected_role, map_path)
