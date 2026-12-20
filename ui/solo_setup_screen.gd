class_name SoloSetupScreen
extends Control

## SoloSetupScreen: Меню создания одиночной игры
## Удобное меню с выбором команды, интервала смены сторон, тумблерами мяча,
## ботами, настройкой хитбокса и скрываемой детальной информацией.

signal start_requested(team: String, mode_idx: int, map_path: String)
signal cancelled()

const GameRulesScript = preload("res://autoload/game_rules.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const LabeledToggleScene = preload("res://ui/components/labeled_toggle.tscn")
const HitboxPreviewWidgetScript = preload("res://ui/components/hitbox_preview_widget.gd")
const EmblemChoiceButtonScript = preload("res://ui/components/emblem_choice_button.gd")

const TEX_TEAM_ORANGE_SVG_PATH := "res://ui/icons/modes/football_team_orange.svg"
const TEX_TEAM_BLUE_SVG_PATH := "res://ui/icons/modes/football_team_blue.svg"
const PATH_TEAM_ORANGE_PNG := "res://ui/icons/modes/football_team_orange.png"
const PATH_TEAM_BLUE_PNG := "res://ui/icons/modes/football_team_blue.png"

const COL_BLUE = Color(0.20, 0.55, 1.00)
const COL_ORANGE = Color(1.00, 0.55, 0.15)
const COL_TEXT = UI.TEXT_PRIMARY
const COL_MUTED = UI.TEXT_SECONDARY

const SWAP_INTERVAL_VALUES = [60.0, 120.0, 180.0, 300.0, 600.0, 900.0]
const SWAP_INTERVAL_NAMES = ["1 minute", "2 minutes", "3 minutes", "5 minutes (default)", "10 minutes", "15 minutes"]

var _selected_team: String = "blue"
var _selected_mode: int = 2 # 4v4

var _btn_blue: EmblemChoiceButtonScript
var _btn_orange: EmblemChoiceButtonScript
var _opt_map: OptionButton
var _map_paths: Array[String] = []

var _spin_duration: SpinBox
var _chk_infinite_time: CheckBox
var _opt_swap_interval: OptionButton
var _chk_exploding_ball: LabeledToggle
var _chk_knockout_ball: LabeledToggle
var _opt_goal_mode: OptionButton
var _opt_anti_bus_mode: OptionButton

var _chk_bots: CheckBox
var _spin_bots_own: SpinBox
var _spin_bots_enemy: SpinBox
var _opt_bot_diff: OptionButton
var _hitbox_widget: HitboxPreviewWidgetScript

var _btn_toggle_details: Button
var _details_container: VBoxContainer
var _tbl_rules: GridContainer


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
	if _hitbox_widget and ss_vis and "solo_touch_radius" in ss_vis:
		_hitbox_widget.set_radius_no_signal(float(ss_vis.solo_touch_radius))
	if _opt_anti_bus_mode and ss_vis and "solo_anti_bus_mode" in ss_vis:
		_opt_anti_bus_mode.select(GameRulesScript.clamp_anti_bus_mode(int(ss_vis.solo_anti_bus_mode)))
		_update_anti_bus_tooltip()
		_rebuild_rules_table()
	_refresh_selection()


func _load_team_emblem(png_override_path: String, svg_path: String) -> Texture2D:
	if ResourceLoader.exists(png_override_path):
		var custom_tex := load(png_override_path) as Texture2D
		if custom_tex != null:
			return custom_tex
	if ResourceLoader.exists(svg_path):
		var imported_tex := load(svg_path) as Texture2D
		if imported_tex != null:
			return imported_tex
	if FileAccess.file_exists(svg_path):
		var svg_text := FileAccess.get_file_as_string(svg_path)
		if not svg_text.is_empty():
			var img := Image.new()
			if img.load_svg_from_string(svg_text, 2.0) == OK and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	theme = UITheme
	var ss = get_node_or_null("/root/SettingsService")

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = UI.OVERLAY_DIM
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelWindow"
	card.custom_minimum_size = Vector2(1100, 0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	# Заголовок
	var title := Label.new()
	title.text = tr("SOLO MATCH // FOOTBALL")
	title.theme_type_variation = &"LabelSection"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# Двухколоночный макет: слева выбор команды с эмблемами, справа строки настроек
	var body_hbox := HBoxContainer.new()
	body_hbox.add_theme_constant_override("separation", UI.SPACE_24)
	vbox.add_child(body_hbox)

	# --- Левая колонка: Команда ---
	var team_panel := PanelContainer.new()
	team_panel.theme_type_variation = &"PanelCard"
	team_panel.custom_minimum_size = Vector2(236, 0)
	body_hbox.add_child(team_panel)

	var team_vbox := VBoxContainer.new()
	team_vbox.add_theme_constant_override("separation", 12)
	team_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	team_panel.add_child(team_vbox)

	var team_hdr := Label.new()
	team_hdr.text = tr("TEAM")
	team_hdr.theme_type_variation = &"LabelHudCaption"
	team_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	team_vbox.add_child(team_hdr)

	var team_list := VBoxContainer.new()
	team_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	team_list.alignment = BoxContainer.ALIGNMENT_CENTER
	team_list.add_theme_constant_override("separation", 18)
	team_vbox.add_child(team_list)

	var tex_orange := _load_team_emblem(PATH_TEAM_ORANGE_PNG, TEX_TEAM_ORANGE_SVG_PATH)
	var tex_blue := _load_team_emblem(PATH_TEAM_BLUE_PNG, TEX_TEAM_BLUE_SVG_PATH)

	_btn_orange = EmblemChoiceButtonScript.new()
	_btn_orange.setup(tr("ORANGE"), "", tex_orange, COL_ORANGE, 122.0)
	_btn_orange.tooltip_text = tr("Play as the Orange team")
	_btn_orange.pressed.connect(func(): _on_team_selected("orange"))
	team_list.add_child(_btn_orange)

	_btn_blue = EmblemChoiceButtonScript.new()
	_btn_blue.setup(tr("BLUE"), "", tex_blue, COL_BLUE, 122.0)
	_btn_blue.tooltip_text = tr("Play as the Blue team")
	_btn_blue.pressed.connect(func(): _on_team_selected("blue"))
	team_list.add_child(_btn_blue)

	# --- Правая колонка: Настройки матча ---
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 5)
	body_hbox.add_child(right_vbox)

	# Строка 1: Арена матча
	var row_map := _make_row(right_vbox)
	row_map.add_child(_make_row_label(tr("Match Arena:"), 126.0))

	_opt_map = OptionButton.new()
	_opt_map.theme_type_variation = &"OptionButtonDefault"
	_opt_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_map.custom_minimum_size = Vector2(320, 34)
	row_map.add_child(_opt_map)
	_populate_maps()

	# Строка 2: Время матча + Бесконечное время + Смена сторон
	var row_time := _make_row(right_vbox)
	row_time.add_child(_make_row_label(tr("Match Time:"), 126.0))

	_spin_duration = SpinBox.new()
	_spin_duration.min_value = 1
	_spin_duration.max_value = 60
	_spin_duration.step = 1
	_spin_duration.suffix = tr(" min")
	_spin_duration.custom_minimum_size = Vector2(110, 34)
	row_time.add_child(_spin_duration)

	_chk_infinite_time = CheckBox.new()
	_chk_infinite_time.text = tr("Infinite time")
	row_time.add_child(_chk_infinite_time)

	row_time.add_child(_make_spacer())

	var swap_lbl := Label.new()
	swap_lbl.text = tr("Side swap:")
	swap_lbl.add_theme_color_override("font_color", COL_MUTED)
	row_time.add_child(swap_lbl)

	_opt_swap_interval = OptionButton.new()
	_opt_swap_interval.custom_minimum_size = Vector2(175, 34)
	for name_str in SWAP_INTERVAL_NAMES:
		_opt_swap_interval.add_item(tr(name_str))
	_opt_swap_interval.select(3) # 5 минут по умолчанию
	row_time.add_child(_opt_swap_interval)

	if ss:
		if "solo_duration_min" in ss:
			_spin_duration.value = clampi(int(ss.solo_duration_min), 1, 60)
		else:
			_spin_duration.value = 5
		if "solo_infinite_mode" in ss:
			_chk_infinite_time.button_pressed = ss.solo_infinite_mode
		if "solo_infinite_swap_interval" in ss:
			var idx = SWAP_INTERVAL_VALUES.find(float(ss.solo_infinite_swap_interval))
			if idx >= 0:
				_opt_swap_interval.select(idx)
	else:
		_spin_duration.value = 5

	_spin_duration.editable = not _chk_infinite_time.button_pressed
	_opt_swap_interval.disabled = not _chk_infinite_time.button_pressed
	_chk_infinite_time.toggled.connect(func(pressed: bool):
		_spin_duration.editable = not pressed
		_opt_swap_interval.disabled = not pressed
	)

	# Строка 3: Боты (тумблер + в команде + у соперника + сложность)
	var row_bots := _make_row(right_vbox)
	_chk_bots = CheckBox.new()
	_chk_bots.text = tr("Bots")
	_chk_bots.custom_minimum_size = Vector2(90, 34)
	_chk_bots.toggled.connect(_on_bots_toggled)
	row_bots.add_child(_chk_bots)

	row_bots.add_child(_make_spacer())

	var lbl_b1 := Label.new()
	lbl_b1.text = tr("Teammates:")
	lbl_b1.add_theme_color_override("font_color", COL_MUTED)
	row_bots.add_child(lbl_b1)

	_spin_bots_own = SpinBox.new()
	_spin_bots_own.min_value = 0
	_spin_bots_own.max_value = 3
	_spin_bots_own.step = 1
	_spin_bots_own.value = 3
	_spin_bots_own.custom_minimum_size = Vector2(84, 34)
	row_bots.add_child(_spin_bots_own)

	var lbl_b2 := Label.new()
	lbl_b2.text = tr("Opponents:")
	lbl_b2.add_theme_color_override("font_color", COL_MUTED)
	row_bots.add_child(lbl_b2)

	_spin_bots_enemy = SpinBox.new()
	_spin_bots_enemy.min_value = 0
	_spin_bots_enemy.max_value = 4
	_spin_bots_enemy.step = 1
	_spin_bots_enemy.value = 4
	_spin_bots_enemy.custom_minimum_size = Vector2(84, 34)
	row_bots.add_child(_spin_bots_enemy)

	_opt_bot_diff = OptionButton.new()
	_opt_bot_diff.custom_minimum_size = Vector2(146, 34)
	_opt_bot_diff.add_item(tr("Easy"))
	_opt_bot_diff.add_item(tr("Medium"))
	_opt_bot_diff.add_item(tr("Pro"))
	_opt_bot_diff.select(1)
	row_bots.add_child(_opt_bot_diff)

	if ss and "solo_bots_enabled" in ss:
		_chk_bots.button_pressed = ss.solo_bots_enabled
		if ss.solo_bots_enabled:
			if "solo_bots_own" in ss:
				_spin_bots_own.value = clampi(int(ss.solo_bots_own), 0, 3)
			if "solo_bots_enemy" in ss:
				_spin_bots_enemy.value = clampi(int(ss.solo_bots_enemy), 0, 4)
			if "solo_bot_difficulty" in ss:
				_opt_bot_diff.select(clampi(int(ss.solo_bot_difficulty), 0, 2))
	_on_bots_toggled(_chk_bots.button_pressed)

	# Строка 4: Модификатор — Взрывающийся мяч
	var row_exp_ball := _make_row(right_vbox)
	_chk_exploding_ball = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_exploding_ball.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chk_exploding_ball.custom_minimum_size = Vector2(0, 32)
	_chk_exploding_ball.label_text = "Exploding ball (explodes carrier if held > 10 s)"
	if ss and "solo_exploding_ball" in ss:
		_chk_exploding_ball.button_pressed = ss.solo_exploding_ball
	row_exp_ball.add_child(_chk_exploding_ball)

	# Строка 5: Модификатор — Отбирание мяча
	var row_ko_ball := _make_row(right_vbox)
	_chk_knockout_ball = LabeledToggleScene.instantiate() as LabeledToggle
	_chk_knockout_ball.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chk_knockout_ball.custom_minimum_size = Vector2(0, 32)
	_chk_knockout_ball.label_text = "Ball steal (direct intercept instead of knock-loose)"
	if ss and "solo_knockout_ball" in ss:
		_chk_knockout_ball.button_pressed = not ss.solo_knockout_ball
	row_ko_ball.add_child(_chk_knockout_ball)

	# Строка 5.5: Способ гола и Защита ворот (в одну компактную строку)
	var row_modes := _make_row(right_vbox)
	var lbl_goal_mode := Label.new()
	lbl_goal_mode.text = tr("Goal scoring:")
	lbl_goal_mode.add_theme_color_override("font_color", COL_MUTED)
	row_modes.add_child(lbl_goal_mode)

	_opt_goal_mode = OptionButton.new()
	_opt_goal_mode.custom_minimum_size = Vector2(180, 34)
	_opt_goal_mode.add_item(tr("Drone & throw"))
	_opt_goal_mode.add_item(tr("Drone only"))
	_opt_goal_mode.add_item(tr("Throw only"))
	var init_goal_mode: int = GameRulesScript.clamp_goal_scoring_mode(int(ss.solo_goal_scoring_mode)) if (ss and "solo_goal_scoring_mode" in ss) else 0
	_opt_goal_mode.select(init_goal_mode)
	row_modes.add_child(_opt_goal_mode)

	row_modes.add_child(_make_spacer())

	var lbl_anti_bus := Label.new()
	lbl_anti_bus.text = tr("Goal defense:")
	lbl_anti_bus.add_theme_color_override("font_color", COL_MUTED)
	row_modes.add_child(lbl_anti_bus)

	_opt_anti_bus_mode = OptionButton.new()
	_opt_anti_bus_mode.name = "OptSoloAntiBusMode"
	_opt_anti_bus_mode.custom_minimum_size = Vector2(180, 34)
	var ab_popup: PopupMenu = _opt_anti_bus_mode.get_popup()
	for ab_i in range(3):
		_opt_anti_bus_mode.add_item(GameRulesScript.get_anti_bus_mode_title(ab_i))
		ab_popup.set_item_tooltip(ab_i, GameRulesScript.get_anti_bus_mode_desc(ab_i))
	var init_ab_mode: int = GameRulesScript.clamp_anti_bus_mode(int(ss.solo_anti_bus_mode)) if (ss and "solo_anti_bus_mode" in ss) else 0
	_opt_anti_bus_mode.select(init_ab_mode)
	_opt_anti_bus_mode.item_selected.connect(func(_idx: int):
		_update_anti_bus_tooltip()
		_rebuild_rules_table()
	)
	row_modes.add_child(_opt_anti_bus_mode)
	_update_anti_bus_tooltip()

	# Строка 6: Длинная плашка «Хитбокс касания игроков»
	_hitbox_widget = HitboxPreviewWidgetScript.new()
	var init_solo_touch: float = float(ss.solo_touch_radius) if (ss and "solo_touch_radius" in ss) else GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT
	_hitbox_widget.setup(init_solo_touch, true)
	right_vbox.add_child(_hitbox_widget)

	# Строка 7: Раскрываемая детальная информация о правилах режима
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
	details_scroll.custom_minimum_size = Vector2(0, 126)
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

	# --- Кнопки действий (Назад слева, В полёт справа) ---
	var act_hbox := HBoxContainer.new()
	act_hbox.add_theme_constant_override("separation", UI.SPACE_16)
	vbox.add_child(act_hbox)

	var btn_cancel := _make_action_btn(tr("BACK"), AcidMenuButton.VariantKind.SECONDARY)
	btn_cancel.custom_minimum_size = Vector2(180, UI.BTN_H)
	btn_cancel.pressed.connect(func(): cancelled.emit())
	act_hbox.add_child(btn_cancel)

	act_hbox.add_child(_make_spacer())

	var btn_start := _make_action_btn(tr("FLY"), AcidMenuButton.VariantKind.PRIMARY)
	btn_start.custom_minimum_size = Vector2(240, UI.BTN_H)
	btn_start.pressed.connect(_on_start_pressed)
	act_hbox.add_child(btn_start)


func _make_row(parent: VBoxContainer) -> HBoxContainer:
	var panel := PanelContainer.new()
	var sb := ChamferStyleBox.new()
	sb.cut_size = UI.CUT_SM
	sb.border_width = 1.0
	sb.fill_color = Color(0.105, 0.108, 0.125, 1.0)
	sb.border_color = Color(UI.BORDER_DEFAULT, 0.65)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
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


func _on_team_selected(team: String) -> void:
	_selected_team = team
	_refresh_selection()


func _refresh_selection() -> void:
	if _btn_orange:
		_btn_orange.is_selected = (_selected_team == "orange")
	if _btn_blue:
		_btn_blue.is_selected = (_selected_team == "blue")


func _on_bots_toggled(enabled: bool) -> void:
	_spin_bots_own.editable = enabled
	_spin_bots_enemy.editable = enabled
	_opt_bot_diff.disabled = not enabled


func _populate_maps() -> void:
	if not _opt_map:
		return
	var prev_idx := _opt_map.selected
	var prev_path := _map_paths[prev_idx] if (prev_idx >= 0 and prev_idx < _map_paths.size()) else ""
	UIIcons.populate_map_option_button(
		_opt_map,
		CustomMapIOScript.list_maps(),
		_map_paths,
		prev_path,
		true,
		CustomMapIOScript.BUILTIN,
		"Standard Arena (Classic)"
	)

	var popup: PopupMenu = _opt_map.get_popup()
	popup.min_size = Vector2i(360, 0)
	popup.max_size = Vector2i(1000, 280)


func _update_anti_bus_tooltip() -> void:
	var ab_idx: int = GameRulesScript.clamp_anti_bus_mode(_opt_anti_bus_mode.selected if _opt_anti_bus_mode else 0)
	var desc: String = GameRulesScript.get_anti_bus_mode_desc(ab_idx)
	if _opt_anti_bus_mode:
		_opt_anti_bus_mode.tooltip_text = "%s:\n%s" % [GameRulesScript.get_anti_bus_mode_title(ab_idx), desc]


func _rebuild_rules_table() -> void:
	if not _tbl_rules:
		return
	for c in _tbl_rules.get_children():
		c.queue_free()

	var ab_idx: int = GameRulesScript.clamp_anti_bus_mode(_opt_anti_bus_mode.selected if _opt_anti_bus_mode else 0)
	var ab_summary: String = "%s — %s" % [GameRulesScript.get_anti_bus_mode_title(ab_idx), GameRulesScript.get_anti_bus_mode_desc(ab_idx).replace("\n", " ")]
	var rules = [
		[tr("Match duration:"), tr("10 minutes (3 min overtime, golden goal)")],
		[tr("Side swap:"), tr("At minute 5 (or selected interval)")],
		[tr("Ball passing:"), tr("Allowed to teammates")],
		[tr("Carrier slowdown:"), tr("-15% max speed")],
		[tr("Ball hold limit:"), tr("Warning at 7 s / Drop (or explode) at 10 s")],
		[tr("Drone respawn:"), tr("3 seconds after crash")],
		[tr("Goal ring diameter:"), tr("2.8 m (2 drone diameters)")],
		[tr("Goal defense:"), ab_summary],
	]

	for r in rules:
		var k := Label.new()
		k.text = r[0]
		k.theme_type_variation = &"LabelCaption"
		_tbl_rules.add_child(k)

		var v := Label.new()
		v.text = r[1]
		v.theme_type_variation = &"LabelCaption"
		v.add_theme_color_override("font_color", COL_TEXT)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tbl_rules.add_child(v)


func _on_start_pressed() -> void:
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_4V4
	var map_p: String = ""
	if _opt_map and _opt_map.selected >= 0 and _opt_map.selected < _map_paths.size():
		map_p = _map_paths[_opt_map.selected]

	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		ss.solo_duration_min = int(_spin_duration.value) if _spin_duration else 5
		ss.solo_infinite_mode = _chk_infinite_time != null and _chk_infinite_time.button_pressed
		if _opt_swap_interval and _opt_swap_interval.selected >= 0 and _opt_swap_interval.selected < SWAP_INTERVAL_VALUES.size():
			ss.solo_infinite_swap_interval = SWAP_INTERVAL_VALUES[_opt_swap_interval.selected]
		ss.solo_exploding_ball = _chk_exploding_ball != null and _chk_exploding_ball.button_pressed
		GameRulesScript.exploding_ball_enabled = ss.solo_exploding_ball
		ss.solo_knockout_ball = not (_chk_knockout_ball != null and _chk_knockout_ball.button_pressed)
		GameRulesScript.knockout_ball_enabled = ss.solo_knockout_ball
		ss.solo_goal_scoring_mode = GameRulesScript.clamp_goal_scoring_mode(_opt_goal_mode.selected if _opt_goal_mode else 0)
		GameRulesScript.goal_scoring_mode = ss.solo_goal_scoring_mode
		ss.solo_anti_bus_mode = GameRulesScript.clamp_anti_bus_mode(_opt_anti_bus_mode.selected if _opt_anti_bus_mode else 0)
		GameRulesScript.anti_bus_mode = ss.solo_anti_bus_mode

		ss.solo_bots_enabled = _chk_bots != null and _chk_bots.button_pressed
		ss.solo_bots_own = int(_spin_bots_own.value) if _spin_bots_own else 0
		ss.solo_bots_enemy = int(_spin_bots_enemy.value) if _spin_bots_enemy else 0
		ss.solo_bot_difficulty = _opt_bot_diff.selected if _opt_bot_diff else 1
		if _hitbox_widget:
			ss.solo_touch_radius = GameRulesScript.clamp_player_touch_radius(_hitbox_widget.get_radius())
		ss.save_settings()
	if _hitbox_widget:
		GameRulesScript.player_touch_radius = GameRulesScript.clamp_player_touch_radius(_hitbox_widget.get_radius())

	start_requested.emit(_selected_team, _selected_mode, map_p)


func _make_action_btn(txt: String, kind: int) -> Button:
	var btn := MenuButtonScene.instantiate() as AcidMenuButton
	btn.text = txt
	btn.variant = kind
	return btn


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
