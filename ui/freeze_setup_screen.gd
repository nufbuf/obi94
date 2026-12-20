class_name FreezeSetupScreen
extends Control

## FreezeSetupScreen: Меню настройки одиночной игры в режиме «Заморозка» (П5б, Этап 4)

signal start_requested(start_role: String, map_path: String)
signal cancelled()

const GameRulesScript = preload("res://autoload/game_rules.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const HitboxPreviewWidgetScript = preload("res://ui/components/hitbox_preview_widget.gd")
const EmblemChoiceButtonScript = preload("res://ui/components/emblem_choice_button.gd")

const TEX_RUNNER = preload("res://ui/icons/modes/duel_prey_128.png")
const TEX_HUNTER = preload("res://ui/icons/modes/duel_hunter_128.png")

const COL_BLUE := Color(0.20, 0.72, 1.00)
const COL_ORANGE := Color(1.00, 0.55, 0.15)
const COL_TEXT := UI.TEXT_PRIMARY
const COL_MUTED := UI.TEXT_SECONDARY

static var _mode_icon_tex: Texture2D = null
static var _frost_overlay_runner: Texture2D = null
static var _frost_overlay_hunter: Texture2D = null

var _selected_role: String = "runner"
var _btn_runner: EmblemChoiceButtonScript
var _btn_hunter: EmblemChoiceButtonScript

var _card: PanelContainer
var _opt_map: OptionButton
var _map_paths: Array[String] = []
var _opt_team_size: OptionButton
var _opt_bot_diff: OptionButton
var _spin_rounds: SpinBox
var _spin_round_sec: SpinBox
var _spin_unfreeze_sec: SpinBox
var _chk_respawn: CheckBox
var _spin_respawn_sec: SpinBox
var _hitbox_widget: HitboxPreviewWidgetScript

var _btn_toggle_details: Button
var _details_container: VBoxContainer
var _tbl_rules: GridContainer


static func get_mode_icon_texture() -> Texture2D:
	if _mode_icon_tex != null:
		return _mode_icon_tex
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64" fill="none" stroke-linecap="round" stroke-linejoin="round">' \
		+ '<circle cx="32" cy="32" r="26" fill="#0B1B2B" stroke="#42D9FF" stroke-width="2.5"/>' \
		+ '<path d="M32 11V53M13.8 21.5L50.2 42.5M50.2 21.5L13.8 42.5" stroke="#8CEEFF" stroke-width="3.2"/>' \
		+ '<path d="M26 16L32 21L38 16M26 48L32 43L38 48" stroke="#D8FAFF" stroke-width="2.4"/>' \
		+ '<path d="M16 28L22.5 26.5L21 20M48 36L41.5 37.5L43 44" stroke="#D8FAFF" stroke-width="2.4"/>' \
		+ '<path d="M43 20L41.5 26.5L48 28M21 44L22.5 37.5L16 36" stroke="#D8FAFF" stroke-width="2.4"/>' \
		+ '<polygon points="32,25 38,28.5 38,35.5 32,39 26,35.5 26,28.5" fill="#42D9FF" fill-opacity="0.35" stroke="#FFFFFF" stroke-width="1.8"/>' \
		+ '</svg>'
	var img := Image.new()
	if img.load_svg_from_string(svg, 2.0) == OK and not img.is_empty():
		_mode_icon_tex = ImageTexture.create_from_image(img)
	return _mode_icon_tex


static func get_role_frost_overlay(is_hunter: bool) -> Texture2D:
	if is_hunter and _frost_overlay_hunter != null:
		return _frost_overlay_hunter
	if not is_hunter and _frost_overlay_runner != null:
		return _frost_overlay_runner
	var rim_col: String = "#BCEFFF" if is_hunter else "#7CEBFF"
	var flake_col: String = "#FFFFFF" if is_hunter else "#D8FAFF"
	var crystal_fill: String = "#9CEAFF" if is_hunter else "#42D9FF"
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128" fill="none" stroke-linecap="round" stroke-linejoin="round">' \
		+ '<circle cx="64" cy="64" r="61" stroke="' + rim_col + '" stroke-opacity="0.72" stroke-width="3.2"/>' \
		+ '<circle cx="64" cy="64" r="56.5" stroke="' + flake_col + '" stroke-opacity="0.35" stroke-width="1.5" stroke-dasharray="6 5"/>' \
		+ '<polygon points="64,2 68,14 60,14" fill="' + crystal_fill + '" fill-opacity="0.78" stroke="' + flake_col + '" stroke-width="1.1"/>' \
		+ '<polygon points="48,5 54,15 47,17" fill="' + crystal_fill + '" fill-opacity="0.62"/>' \
		+ '<polygon points="80,5 81,17 74,15" fill="' + crystal_fill + '" fill-opacity="0.62"/>' \
		+ '<polygon points="64,126 68,114 60,114" fill="' + crystal_fill + '" fill-opacity="0.72" stroke="' + flake_col + '" stroke-width="1.1"/>' \
		+ '<polygon points="4,64 15,60 15,68" fill="' + crystal_fill + '" fill-opacity="0.68"/>' \
		+ '<polygon points="124,64 113,60 113,68" fill="' + crystal_fill + '" fill-opacity="0.68"/>' \
		+ '<polygon points="19,25 29,31 24,36" fill="' + crystal_fill + '" fill-opacity="0.68"/>' \
		+ '<polygon points="19,103 24,92 29,97" fill="' + crystal_fill + '" fill-opacity="0.62"/>' \
		+ '<polygon points="109,103 99,97 104,92" fill="' + crystal_fill + '" fill-opacity="0.68"/>' \
		+ '<g stroke="' + flake_col + '" stroke-width="2.0" stroke-opacity="0.95">' \
		+ '<path d="M97 18V36M89.2 22.5L104.8 31.5M104.8 22.5L89.2 31.5"/>' \
		+ '<path d="M94.5 20.5L97 22.8L99.5 20.5M94.5 33.5L97 31.2L99.5 33.5"/>' \
		+ '</g>' \
		+ '<g stroke="' + rim_col + '" stroke-width="1.6" stroke-opacity="0.90">' \
		+ '<path d="M27 89V101M21.8 92L32.2 98M32.2 92L21.8 98"/>' \
		+ '</g>' \
		+ '<g stroke="' + flake_col + '" stroke-width="1.5" stroke-opacity="0.85">' \
		+ '<path d="M26 23V31M22 27H30M98 92V100M94 96H102"/>' \
		+ '</g>' \
		+ '</svg>'
	var img := Image.new()
	if img.load_svg_from_string(svg, 2.0) == OK and not img.is_empty():
		var tex := ImageTexture.create_from_image(img)
		if is_hunter:
			_frost_overlay_hunter = tex
		else:
			_frost_overlay_runner = tex
		return tex
	return null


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
	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		if "freeze_start_role" in ss:
			_selected_role = "hunter" if str(ss.freeze_start_role) == "hunter" else "runner"
		if _opt_team_size and "freeze_team_size" in ss:
			_opt_team_size.select(clampi(int(ss.freeze_team_size), 1, 4) - 1)
		if _opt_bot_diff and "freeze_bot_difficulty" in ss:
			_opt_bot_diff.select(clampi(int(ss.freeze_bot_difficulty), 0, 2))
		if _spin_rounds and "freeze_rounds" in ss:
			_spin_rounds.set_value_no_signal(clampi(int(ss.freeze_rounds), GameRulesScript.FREEZE_ROUNDS_MIN, GameRulesScript.FREEZE_ROUNDS_MAX))
		if _spin_round_sec and "freeze_round_time_sec" in ss:
			_spin_round_sec.set_value_no_signal(clampi(int(ss.freeze_round_time_sec), int(GameRulesScript.FREEZE_ROUND_TIME_MIN), int(GameRulesScript.FREEZE_ROUND_TIME_MAX)))
		if _spin_unfreeze_sec and "freeze_unfreeze_sec" in ss:
			_spin_unfreeze_sec.set_value_no_signal(clampf(float(ss.freeze_unfreeze_sec), GameRulesScript.FREEZE_UNFREEZE_SEC_MIN, GameRulesScript.FREEZE_UNFREEZE_SEC_MAX))
		if _chk_respawn and "freeze_respawn_enabled" in ss:
			_chk_respawn.set_pressed_no_signal(bool(ss.freeze_respawn_enabled))
		if _spin_respawn_sec:
			if "freeze_respawn_sec" in ss:
				_spin_respawn_sec.set_value_no_signal(clampi(int(ss.freeze_respawn_sec), int(GameRulesScript.FREEZE_RESPAWN_SEC_MIN), int(GameRulesScript.FREEZE_RESPAWN_SEC_MAX)))
			_spin_respawn_sec.editable = _chk_respawn.button_pressed if _chk_respawn else true
		if _hitbox_widget and "freeze_touch_radius" in ss:
			_hitbox_widget.set_radius_no_signal(float(ss.freeze_touch_radius))
	_rebuild_rules_table()
	_refresh_selection()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	theme = UITheme
	var ss = get_node_or_null("/root/SettingsService")
	if ss and "freeze_start_role" in ss:
		_selected_role = "hunter" if str(ss.freeze_start_role) == "hunter" else "runner"

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = UI.OVERLAY_DIM
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.theme_type_variation = &"PanelWindow"
	_card.custom_minimum_size = Vector2(980, 0)
	var base_win_sb := get_theme_stylebox("panel", &"PanelWindow")
	if base_win_sb is StyleBox:
		var card_sb := base_win_sb.duplicate() as StyleBox
		card_sb.content_margin_top = 12.0
		card_sb.content_margin_bottom = 12.0
		_card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	_card.add_child(vbox)

	var title := Label.new()
	title.text = tr("SOLO MATCH // FREEZE TAG")
	title.theme_type_variation = &"LabelSection"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var body_hbox := HBoxContainer.new()
	body_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(body_hbox)

	# --- Левая колонка: Стартовая роль в 1-м раунде ---
	var role_panel := PanelContainer.new()
	role_panel.theme_type_variation = &"PanelCard"
	role_panel.custom_minimum_size = Vector2(226, 0)
	body_hbox.add_child(role_panel)

	var role_vbox := VBoxContainer.new()
	role_vbox.add_theme_constant_override("separation", 8)
	role_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	role_panel.add_child(role_vbox)

	var role_hdr := Label.new()
	role_hdr.text = tr("ROUND 1 ROLE")
	role_hdr.theme_type_variation = &"LabelHudCaption"
	role_hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	role_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_vbox.add_child(role_hdr)

	var role_list := VBoxContainer.new()
	role_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_list.alignment = BoxContainer.ALIGNMENT_CENTER
	role_list.add_theme_constant_override("separation", 8)
	role_vbox.add_child(role_list)

	_btn_runner = EmblemChoiceButtonScript.new()
	_btn_runner.setup(tr("RUNNER"), "", TEX_RUNNER, COL_ORANGE, 100.0)
	_btn_runner.set_overlay_texture(get_role_frost_overlay(false))
	_btn_runner.tooltip_text = tr("In round 1 you evade and rescue frozen teammates (roles swap after each round)")
	_btn_runner.pressed.connect(func(): _on_role_selected("runner"))
	role_list.add_child(_btn_runner)

	_btn_hunter = EmblemChoiceButtonScript.new()
	_btn_hunter.setup(tr("HUNTER"), "", TEX_HUNTER, COL_BLUE, 100.0)
	_btn_hunter.set_overlay_texture(get_role_frost_overlay(true))
	_btn_hunter.tooltip_text = tr("In round 1 you chase and freeze opponents on touch (roles swap after each round)")
	_btn_hunter.pressed.connect(func(): _on_role_selected("hunter"))
	role_list.add_child(_btn_hunter)

	# --- Правая колонка: Все настройки в одном окне без пролистывания ---
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.custom_minimum_size = Vector2(680, 0)
	right_vbox.add_theme_constant_override("separation", 6)
	body_hbox.add_child(right_vbox)

	# Секция 1: Арена и команды
	var arena_sec := _make_section_card(right_vbox, tr("ARENA & TEAMS"))

	var row_map := _make_row(arena_sec)
	row_map.add_child(_make_row_label(tr("Match Arena:"), 150.0))

	_opt_map = OptionButton.new()
	_opt_map.theme_type_variation = &"OptionButtonDefault"
	_opt_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_map.custom_minimum_size = Vector2(300, 34)
	row_map.add_child(_opt_map)
	_populate_maps()

	var row_bots := _make_row(arena_sec)
	row_bots.add_child(_make_row_label(tr("Teams (bots):"), 150.0))

	_opt_team_size = OptionButton.new()
	_opt_team_size.custom_minimum_size = Vector2(130, 34)
	_opt_team_size.add_item(tr("1v1"))
	_opt_team_size.add_item(tr("2v2"))
	_opt_team_size.add_item(tr("3v3"))
	_opt_team_size.add_item(tr("4v4"))
	var init_sz: int = clampi(int(ss.freeze_team_size), 1, 4) if (ss and "freeze_team_size" in ss) else 4
	_opt_team_size.select(init_sz - 1)
	row_bots.add_child(_opt_team_size)

	row_bots.add_child(_make_spacer())

	var lbl_diff := Label.new()
	lbl_diff.text = tr("Bot difficulty:")
	lbl_diff.add_theme_color_override("font_color", COL_MUTED)
	row_bots.add_child(lbl_diff)

	_opt_bot_diff = OptionButton.new()
	_opt_bot_diff.custom_minimum_size = Vector2(140, 34)
	_opt_bot_diff.add_item(tr("Easy"))
	_opt_bot_diff.add_item(tr("Medium"))
	_opt_bot_diff.add_item(tr("Pro"))
	var init_diff: int = clampi(int(ss.freeze_bot_difficulty), 0, 2) if (ss and "freeze_bot_difficulty" in ss) else 1
	_opt_bot_diff.select(init_diff)
	row_bots.add_child(_opt_bot_diff)

	# Секция 2: Параметры раундов
	var round_sec := _make_section_card(right_vbox, tr("ROUND & RESCUE SETTINGS"))

	var row_rounds := _make_row(round_sec)
	row_rounds.add_child(_make_row_label(tr("Rounds:"), 150.0))

	_spin_rounds = SpinBox.new()
	_spin_rounds.min_value = GameRulesScript.FREEZE_ROUNDS_MIN
	_spin_rounds.max_value = GameRulesScript.FREEZE_ROUNDS_MAX
	_spin_rounds.step = 1
	_spin_rounds.value = clampi(int(ss.freeze_rounds), GameRulesScript.FREEZE_ROUNDS_MIN, GameRulesScript.FREEZE_ROUNDS_MAX) if (ss and "freeze_rounds" in ss) else GameRulesScript.FREEZE_ROUNDS_DEFAULT
	_spin_rounds.custom_minimum_size = Vector2(110, 34)
	_spin_rounds.value_changed.connect(func(_v: float): _rebuild_rules_table())
	row_rounds.add_child(_spin_rounds)

	row_rounds.add_child(_make_spacer())

	var lbl_rtime := Label.new()
	lbl_rtime.text = tr("Round time:")
	lbl_rtime.add_theme_color_override("font_color", COL_MUTED)
	row_rounds.add_child(lbl_rtime)

	_spin_round_sec = SpinBox.new()
	_spin_round_sec.min_value = GameRulesScript.FREEZE_ROUND_TIME_MIN
	_spin_round_sec.max_value = GameRulesScript.FREEZE_ROUND_TIME_MAX
	_spin_round_sec.step = 15
	_spin_round_sec.suffix = tr(" s")
	_spin_round_sec.value = clampi(int(ss.freeze_round_time_sec), int(GameRulesScript.FREEZE_ROUND_TIME_MIN), int(GameRulesScript.FREEZE_ROUND_TIME_MAX)) if (ss and "freeze_round_time_sec" in ss) else int(GameRulesScript.FREEZE_ROUND_TIME_DEFAULT)
	_spin_round_sec.custom_minimum_size = Vector2(120, 34)
	_spin_round_sec.value_changed.connect(func(_v: float): _rebuild_rules_table())
	row_rounds.add_child(_spin_round_sec)

	var row_uf := _make_row(round_sec)
	row_uf.add_child(_make_row_label(tr("Unfreeze time:"), 150.0))

	_spin_unfreeze_sec = SpinBox.new()
	_spin_unfreeze_sec.min_value = GameRulesScript.FREEZE_UNFREEZE_SEC_MIN
	_spin_unfreeze_sec.max_value = GameRulesScript.FREEZE_UNFREEZE_SEC_MAX
	_spin_unfreeze_sec.step = 0.5
	_spin_unfreeze_sec.suffix = tr(" s")
	_spin_unfreeze_sec.value = clampf(float(ss.freeze_unfreeze_sec), GameRulesScript.FREEZE_UNFREEZE_SEC_MIN, GameRulesScript.FREEZE_UNFREEZE_SEC_MAX) if (ss and "freeze_unfreeze_sec" in ss) else GameRulesScript.FREEZE_UNFREEZE_SEC_DEFAULT
	_spin_unfreeze_sec.custom_minimum_size = Vector2(110, 34)
	_spin_unfreeze_sec.value_changed.connect(func(_v: float): _rebuild_rules_table())
	row_uf.add_child(_spin_unfreeze_sec)

	row_uf.add_child(_make_spacer())

	var lbl_uf_hint := Label.new()
	lbl_uf_hint.text = tr("Zone %.1fm • flyby %.1fm (+22%%) • head start %.0fs") % [GameRulesScript.FREEZE_UNFREEZE_RADIUS, GameRulesScript.FREEZE_FLYBY_RADIUS, GameRulesScript.FREEZE_RUNNER_HEADSTART_SEC]
	lbl_uf_hint.add_theme_font_size_override("font_size", 12)
	lbl_uf_hint.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	row_uf.add_child(lbl_uf_hint)

	var row_respawn := _make_row(round_sec)
	_chk_respawn = CheckBox.new()
	_chk_respawn.text = tr("Respawn eliminated")
	var init_resp_en: bool = bool(ss.freeze_respawn_enabled) if (ss and "freeze_respawn_enabled" in ss) else GameRulesScript.FREEZE_RESPAWN_ENABLED_DEFAULT
	_chk_respawn.button_pressed = init_resp_en
	row_respawn.add_child(_chk_respawn)

	row_respawn.add_child(_make_spacer())

	var lbl_resp_sec := Label.new()
	lbl_resp_sec.text = tr("Respawn timer:")
	lbl_resp_sec.add_theme_color_override("font_color", COL_MUTED)
	row_respawn.add_child(lbl_resp_sec)

	_spin_respawn_sec = SpinBox.new()
	_spin_respawn_sec.min_value = GameRulesScript.FREEZE_RESPAWN_SEC_MIN
	_spin_respawn_sec.max_value = GameRulesScript.FREEZE_RESPAWN_SEC_MAX
	_spin_respawn_sec.step = 5
	_spin_respawn_sec.suffix = tr(" s")
	_spin_respawn_sec.value = clampi(int(ss.freeze_respawn_sec), int(GameRulesScript.FREEZE_RESPAWN_SEC_MIN), int(GameRulesScript.FREEZE_RESPAWN_SEC_MAX)) if (ss and "freeze_respawn_sec" in ss) else int(GameRulesScript.FREEZE_RESPAWN_SEC_DEFAULT)
	_spin_respawn_sec.editable = init_resp_en
	_spin_respawn_sec.custom_minimum_size = Vector2(120, 34)
	_spin_respawn_sec.value_changed.connect(func(_v: float): _rebuild_rules_table())
	_chk_respawn.toggled.connect(func(on: bool):
		_spin_respawn_sec.editable = on
		_rebuild_rules_table()
	)
	row_respawn.add_child(_spin_respawn_sec)

	# Секция 3: Хитбокс касания
	_hitbox_widget = HitboxPreviewWidgetScript.new()
	var init_touch: float = float(ss.freeze_touch_radius) if (ss and "freeze_touch_radius" in ss) else GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT
	_hitbox_widget.setup(init_touch, true)
	right_vbox.add_child(_hitbox_widget)

	# Строка 6: Детальная информация о правилах режима
	_btn_toggle_details = MenuButtonScene.instantiate() as AcidMenuButton
	_btn_toggle_details.text = tr("DETAILED MODE RULES  ▼")
	_btn_toggle_details.variant = AcidMenuButton.VariantKind.GHOST
	right_vbox.add_child(_btn_toggle_details)

	_details_container = VBoxContainer.new()
	_details_container.visible = false
	_details_container.add_theme_constant_override("separation", UI.SPACE_4)
	right_vbox.add_child(_details_container)

	var details_panel := PanelContainer.new()
	var det_sb := ChamferStyleBox.new()
	det_sb.cut_size = UI.CUT_SM
	det_sb.border_width = 1.0
	det_sb.fill_color = UI.BG_PANEL
	det_sb.border_color = Color(UI.BORDER_DEFAULT, 0.7)
	det_sb.content_margin_left = 14.0
	det_sb.content_margin_right = 14.0
	det_sb.content_margin_top = 8.0
	det_sb.content_margin_bottom = 8.0
	details_panel.add_theme_stylebox_override("panel", det_sb)
	_details_container.add_child(details_panel)

	var details_scroll := ScrollContainer.new()
	details_scroll.custom_minimum_size = Vector2(0, 118)
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_panel.add_child(details_scroll)

	_tbl_rules = GridContainer.new()
	_tbl_rules.columns = 2
	_tbl_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tbl_rules.add_theme_constant_override("h_separation", UI.SPACE_16)
	_tbl_rules.add_theme_constant_override("v_separation", 4)
	details_scroll.add_child(_tbl_rules)
	_rebuild_rules_table()

	_btn_toggle_details.pressed.connect(func():
		_details_container.visible = not _details_container.visible
		_btn_toggle_details.text = tr("DETAILED MODE RULES  ▲") if _details_container.visible else tr("DETAILED MODE RULES  ▼")
	)

	# --- Кнопки действий ---
	var act_hbox := HBoxContainer.new()
	act_hbox.add_theme_constant_override("separation", UI.SPACE_16)
	vbox.add_child(act_hbox)

	var btn_cancel := _make_action_btn(tr("BACK"), AcidMenuButton.VariantKind.SECONDARY)
	btn_cancel.custom_minimum_size = Vector2(180, 42)
	btn_cancel.pressed.connect(func(): cancelled.emit())
	act_hbox.add_child(btn_cancel)

	act_hbox.add_child(_make_spacer())

	var btn_start := _make_action_btn(tr("FLY"), AcidMenuButton.VariantKind.PRIMARY)
	btn_start.custom_minimum_size = Vector2(240, 42)
	btn_start.pressed.connect(_on_start_pressed)
	act_hbox.add_child(btn_start)


func _make_section_card(parent: VBoxContainer, title_txt: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelCard"
	var base_card_sb := get_theme_stylebox("panel", &"PanelCard")
	if base_card_sb is StyleBox:
		var sec_sb := base_card_sb.duplicate() as StyleBox
		sec_sb.content_margin_top = 8.0
		sec_sb.content_margin_bottom = 8.0
		panel.add_theme_stylebox_override("panel", sec_sb)
	parent.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = title_txt
	hdr.theme_type_variation = &"LabelHudCaption"
	hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(hdr)
	return vb


func _make_row(parent: VBoxContainer) -> HBoxContainer:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	parent.add_child(hbox)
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


func _on_role_selected(role: String) -> void:
	_selected_role = "hunter" if role == "hunter" else "runner"
	_refresh_selection()


func _refresh_selection() -> void:
	if _btn_runner:
		_btn_runner.is_selected = (_selected_role == "runner")
	if _btn_hunter:
		_btn_hunter.is_selected = (_selected_role == "hunter")


func _populate_maps() -> void:
	if not _opt_map:
		return
	var prev_idx: int = _opt_map.selected
	var prev_path: String = _map_paths[prev_idx] if (prev_idx >= 0 and prev_idx < _map_paths.size()) else ""
	UIIcons.populate_map_option_button(
		_opt_map,
		CustomMapIOScript.list_maps_with_extra_builtins(),
		_map_paths,
		prev_path,
		true,
		CustomMapIOScript.BUILTIN,
		"Standard Arena (Classic)"
	)

	var popup: PopupMenu = _opt_map.get_popup()
	popup.min_size = Vector2i(360, 0)
	popup.max_size = Vector2i(1000, 280)


func _rebuild_rules_table() -> void:
	if not _tbl_rules:
		return
	for c in _tbl_rules.get_children():
		c.queue_free()

	var r_cnt: int = int(_spin_rounds.value) if _spin_rounds else GameRulesScript.FREEZE_ROUNDS_DEFAULT
	var r_sec: int = int(_spin_round_sec.value) if _spin_round_sec else int(GameRulesScript.FREEZE_ROUND_TIME_DEFAULT)
	var uf_sec: float = float(_spin_unfreeze_sec.value) if _spin_unfreeze_sec else GameRulesScript.FREEZE_UNFREEZE_SEC_DEFAULT
	var resp_on: bool = _chk_respawn.button_pressed if _chk_respawn else GameRulesScript.FREEZE_RESPAWN_ENABLED_DEFAULT
	var resp_sec: int = int(_spin_respawn_sec.value) if _spin_respawn_sec else int(GameRulesScript.FREEZE_RESPAWN_SEC_DEFAULT)
	var hp_rule_txt: String = tr("Wall impact damage, slow HP regen; at 0 HP — respawn in %d s (runners max. %d per round)") % [resp_sec, GameRulesScript.FREEZE_RUNNER_MAX_RESPAWNS_PER_ROUND] if resp_on else tr("Wall impact damage, slow HP regen; at 0 HP — spectator until round end")

	var rules: Array = [
		[tr("Rounds & roles:"), tr("%d rounds with role swap after each round (Blue hunts first by default)") % r_cnt],
		[tr("Round duration:"), tr("%d sec (runner head start %.0f s)") % [r_sec, GameRulesScript.FREEZE_RUNNER_HEADSTART_SEC]],
		[tr("Freeze:"), tr("Instant on hitbox touch; hunters cannot be frozen")],
		[tr("Unfreeze:"), tr("%.1f s (%.1f m, flyby %.1f m), checkpoints 33%% and 66%%, flyby boost +22%% and anti-camping") % [uf_sec, GameRulesScript.FREEZE_UNFREEZE_RADIUS, GameRulesScript.FREEZE_FLYBY_RADIUS]],
		[tr("Health & death:"), hp_rule_txt],
		[tr("Round tie:"), tr("Team with the lower total capture time as hunters wins")],
	]
	for r in rules:
		var k := Label.new()
		k.text = str(r[0])
		k.theme_type_variation = &"LabelCaption"
		_tbl_rules.add_child(k)

		var v := Label.new()
		v.text = str(r[1])
		v.theme_type_variation = &"LabelCaption"
		v.add_theme_color_override("font_color", COL_TEXT)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tbl_rules.add_child(v)


func _on_start_pressed() -> void:
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_4V4
	var map_p: String = CustomMapIOScript.BUILTIN
	if _opt_map and _opt_map.selected >= 0 and _opt_map.selected < _map_paths.size():
		map_p = _map_paths[_opt_map.selected]

	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		ss.freeze_start_role = _selected_role
		ss.freeze_team_size = clampi((_opt_team_size.selected + 1) if _opt_team_size else 4, 1, 4)
		ss.freeze_bot_difficulty = clampi(_opt_bot_diff.selected if _opt_bot_diff else 1, 0, 2)
		ss.freeze_rounds = clampi(int(_spin_rounds.value) if _spin_rounds else GameRulesScript.FREEZE_ROUNDS_DEFAULT, GameRulesScript.FREEZE_ROUNDS_MIN, GameRulesScript.FREEZE_ROUNDS_MAX)
		ss.freeze_round_time_sec = clampi(int(_spin_round_sec.value) if _spin_round_sec else int(GameRulesScript.FREEZE_ROUND_TIME_DEFAULT), int(GameRulesScript.FREEZE_ROUND_TIME_MIN), int(GameRulesScript.FREEZE_ROUND_TIME_MAX))
		ss.freeze_unfreeze_sec = snappedf(clampf(float(_spin_unfreeze_sec.value) if _spin_unfreeze_sec else GameRulesScript.FREEZE_UNFREEZE_SEC_DEFAULT, GameRulesScript.FREEZE_UNFREEZE_SEC_MIN, GameRulesScript.FREEZE_UNFREEZE_SEC_MAX), 0.5)
		ss.freeze_respawn_enabled = _chk_respawn.button_pressed if _chk_respawn else GameRulesScript.FREEZE_RESPAWN_ENABLED_DEFAULT
		ss.freeze_respawn_sec = clampi(int(_spin_respawn_sec.value) if _spin_respawn_sec else int(GameRulesScript.FREEZE_RESPAWN_SEC_DEFAULT), int(GameRulesScript.FREEZE_RESPAWN_SEC_MIN), int(GameRulesScript.FREEZE_RESPAWN_SEC_MAX))
		if _hitbox_widget:
			ss.freeze_touch_radius = GameRulesScript.clamp_player_touch_radius(_hitbox_widget.get_radius())
		ss.save_settings()
	if _hitbox_widget:
		GameRulesScript.player_touch_radius = GameRulesScript.clamp_player_touch_radius(_hitbox_widget.get_radius())

	start_requested.emit(_selected_role, map_p)


func _make_action_btn(txt: String, kind: int) -> Button:
	var btn := MenuButtonScene.instantiate() as AcidMenuButton
	btn.text = txt
	btn.variant = kind
	return btn


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
