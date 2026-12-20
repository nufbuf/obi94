class_name LobbyScreen
extends Control

const GameRules = preload("res://autoload/game_rules.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TrustStore = preload("res://scripts/maps/trust_store.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const ConfirmDialogScene = preload("res://ui/components/confirm_dialog.tscn")
const NoiseGrainTex = preload("res://ui/textures/noise_grain.png")
const PlayerCardScreenScene = preload("res://scenes/ui/player_card_screen.tscn")
const HitboxPreviewWidgetScript = preload("res://ui/components/hitbox_preview_widget.gd")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const _FONT_LOBBY_BOLD: FontFile = preload("res://ui/fonts/Oswald-Bold.ttf")

signal leave_lobby_requested
signal start_game_requested

var lbl_status: Label = null
var lbl_host_ip: Label = null
var lbl_room_code: Label = null
var btn_copy_code: Button = null
var lbl_player_count: Label = null
var lbl_map_security: Label = null
var btn_start_game: Button = null
var btn_ready_toggle: Button = null
var btn_join_blue: Button = null
var btn_join_orange: Button = null
var chk_bots: CheckBox = null
var _confirm_kick: AcidConfirmDialog = null
var _pending_kick_peer_id: int = -1
var chk_exploding_ball: CheckBox = null
var chk_knockout_ball: CheckBox = null
var _goal_mode_box: HBoxContainer = null
var opt_goal_mode: OptionButton = null
var _anti_bus_box: HBoxContainer = null
var opt_anti_bus_mode: OptionButton = null
var spin_duel_duration: SpinBox = null
var chk_duel_infinite: CheckBox = null
var chk_duel_explode_on_touch: CheckBox = null
var spin_duel_zone_radius: SpinBox = null
var lbl_duel_respawn: Label = null
var spin_duel_respawn_delay: SpinBox = null
var duel_fatigue_row: VBoxContainer = null
var spin_duel_fatigue_max_pct: SpinBox = null
var spin_duel_fatigue_ramp_sec: SpinBox = null
var lbl_duel_fatigue_hint: Label = null
var hitbox_widget: HitboxPreviewWidgetScript = null

var blue_slots_container: VBoxContainer = null
var orange_slots_container: VBoxContainer = null
var teams_split_hbox: HBoxContainer = null
var duel_players_card: PanelContainer = null
var duel_slots_container: VBoxContainer = null
var btn_random_team: Button = null

var chat_box: RichTextLabel = null
var chat_input: LineEdit = null
var _root_panel: PanelContainer = null
var _main_vbox: VBoxContainer = null
var _duel_left_chat_slot: VBoxContainer = null
var _chat_panel: PanelContainer = null
var _btn_copy_ip: Button = null
var _player_card_overlay: Control = null
var _lbl_afk_timer: Label = null
var _afk_pill_panel: PanelContainer = null
var _afk_last_shown_sec: int = -1
var _serious_badge_panel: PanelContainer = null
var _lbl_serious_badge: Label = null
var _serious_badge_cached_state: int = -1
var _opt_match_type: OptionButton = null
var _ping_labels: Dictionary = {} # peer_id (int) -> Label
var _avatar_widgets: Dictionary = {} # peer_id (int) -> PanelContainer

# Новые элементы шапки, колонок, подсказок и микро-анимаций
var _mode_badge_icon: TextureRect = null
var _lbl_lobby_title: Label = null
var _code_pill_panel: PanelContainer = null
var _code_pill_icon: TextureRect = null
var _ip_pill_panel: PanelContainer = null
var _lbl_blue_count: Label = null
var _lbl_orange_count: Label = null
var _lbl_start_hint: Label = null
var _lbl_host_controls_badge: Label = null
var _football_rules_box: HFlowContainer = null
var _duel_rules_box: VBoxContainer = null
var _free_flight_rules_box: VBoxContainer = null
var chk_free_flight_god_mode: CheckBox = null
var _freeze_tag_rules_box: VBoxContainer = null
var spin_freeze_rounds: SpinBox = null
var spin_freeze_round_sec: SpinBox = null
var spin_freeze_unfreeze_sec: SpinBox = null
var chk_freeze_respawn: CheckBox = null
var spin_freeze_respawn_sec: SpinBox = null
var _blue_card_title_lbl: Label = null
var _orange_card_title_lbl: Label = null
var _duration_row: HBoxContainer = null
var _duel_card_title_lbl: Label = null
var _duel_card_sub_lbl: Label = null
var _sep_rules_before_hitbox: HSeparator = null

var _copy_code_feedback_timer: float = 0.0
var _copy_ip_feedback_timer: float = 0.0
var _open_tween: Tween = null
var _ready_pulse_tween: Tween = null
var _start_pulse_tween: Tween = null
var _was_can_start: bool = false
var _last_ready_state: bool = false

# Кэш стилей слотов и бейджей (устраняет лишние аллокации в update_lobby_view)
var _slot_style_self: ChamferStyleBox = null
var _slot_style_other: ChamferStyleBox = null
var _slot_style_hover: ChamferStyleBox = null
var _slot_style_empty: ChamferStyleBox = null
var _badge_style_serious: ChamferStyleBox = null
var _badge_style_casual: ChamferStyleBox = null

var is_local_ready: bool = false
var _map_paths: Array[String] = []
var _last_populated_play_mode: int = -1
var _last_populated_was_host: bool = false
var _lobby_sec_cache: Dictionary = {} # path -> {"mtime": int, "text": String, "color": Color}

const COPY_FEEDBACK_SEC: float = 1.6
const DURATION_VALUES: Array[float] = [60.0, 120.0, 300.0, 600.0, 900.0, 1800.0]


func _ready() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_build_ui()
	_connect_network_signals()
	visibility_changed.connect(_on_lobby_visibility_changed)
	update_lobby_view()


func _on_lobby_visibility_changed() -> void:
	if not visible:
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_host:
		_populate_maps()


func _process(delta: float) -> void:
	if not visible or not is_inside_tree():
		return
	_refresh_afk_ui()
	if _copy_code_feedback_timer > 0.0:
		_copy_code_feedback_timer = maxf(0.0, _copy_code_feedback_timer - delta)
		if _copy_code_feedback_timer <= 0.0 and btn_copy_code:
			btn_copy_code.text = tr("COPY")
			btn_copy_code.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	if _copy_ip_feedback_timer > 0.0:
		_copy_ip_feedback_timer = maxf(0.0, _copy_ip_feedback_timer - delta)
		if _copy_ip_feedback_timer <= 0.0 and _btn_copy_ip:
			_btn_copy_ip.text = tr("COPY IP")
			_btn_copy_ip.add_theme_color_override("font_color", UI.TEXT_PRIMARY)


func _make_chamfer_style(fill: Color, border: Color, border_w: float = 1.5, cut: float = UI.CUT_SM, corners: int = ChamferStyleBox.CornerMask.ALL, brackets: bool = false, pad_x: float = 12.0, pad_y: float = 8.0) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = border_w
	sb.cut_size = cut
	sb.cut_corners = corners
	sb.corner_brackets = brackets
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _apply_chamfer_btn_styles(btn: Button, fill_norm: Color, border_norm: Color, fill_hover: Color, border_hover: Color, text_norm: Color, text_hover: Color, cut: float = UI.CUT_TOOLTIP, pad_x: float = 10.0, pad_y: float = 4.0) -> void:
	var st_n := _make_chamfer_style(fill_norm, border_norm, 1.5, cut, ChamferStyleBox.CornerMask.ALL, false, pad_x, pad_y)
	var st_h := _make_chamfer_style(fill_hover, border_hover, 1.5, cut, ChamferStyleBox.CornerMask.ALL, false, pad_x, pad_y)
	var st_p := _make_chamfer_style(UI.BG_MAIN, border_hover, 1.5, cut, ChamferStyleBox.CornerMask.ALL, false, pad_x, pad_y)
	var st_d := _make_chamfer_style(UI.BG_PANEL_ALT, Color(UI.BORDER_DEFAULT, 0.45), 1.0, cut, ChamferStyleBox.CornerMask.ALL, false, pad_x, pad_y)
	btn.add_theme_stylebox_override("normal", st_n)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("focus", st_h)
	btn.add_theme_stylebox_override("pressed", st_p)
	btn.add_theme_stylebox_override("disabled", st_d)
	btn.add_theme_color_override("font_color", text_norm)
	btn.add_theme_color_override("font_hover_color", text_hover)
	btn.add_theme_color_override("font_focus_color", text_hover)
	btn.add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", UI.TEXT_DISABLED)


func _ensure_cached_styles() -> void:
	if _slot_style_self == null:
		_slot_style_self = _make_chamfer_style(Color("#1A1F14"), UI.ACCENT_PRIMARY, 2.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 6.0)
	if _slot_style_other == null:
		_slot_style_other = _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 6.0)
	if _slot_style_hover == null:
		_slot_style_hover = _make_chamfer_style(Color("#24262B"), UI.BORDER_HOVER, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 6.0)
	if _slot_style_empty == null:
		_slot_style_empty = _make_chamfer_style(UI.BG_MAIN, Color(UI.BORDER_DEFAULT, 0.45), 1.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 6.0)
	if _badge_style_serious == null:
		_badge_style_serious = _make_chamfer_style(Color(0.24, 0.09, 0.06), Color(1.0, 0.42, 0.21), 1.5, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 4.0)
	if _badge_style_casual == null:
		_badge_style_casual = _make_chamfer_style(Color(0.08, 0.14, 0.18), Color(0.35, 0.72, 0.90), 1.5, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 4.0)


func _play_open_fade() -> void:
	if not is_inside_tree() or _root_panel == null:
		return
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_root_panel.modulate.a = 0.0
	_open_tween = create_tween()
	_open_tween.set_ease(Tween.EASE_OUT)
	_open_tween.set_trans(Tween.TRANS_QUAD)
	_open_tween.tween_property(_root_panel, "modulate:a", 1.0, UI.ANIM_OPEN)


func _pulse_control_once(ctrl: Control, tween_slot: String) -> void:
	if ctrl == null or not is_inside_tree() or not visible or not ctrl.visible:
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	var cur_tw: Tween = _ready_pulse_tween if tween_slot == "ready" else _start_pulse_tween
	if cur_tw != null and cur_tw.is_valid():
		cur_tw.kill()
	var tw := create_tween()
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_QUAD)
	tw.tween_property(ctrl, "scale", Vector2(1.03, 1.03), 0.08)
	tw.tween_property(ctrl, "scale", Vector2.ONE, 0.10)
	if tween_slot == "ready":
		_ready_pulse_tween = tw
	else:
		_start_pulse_tween = tw


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()
	_ensure_cached_styles()
	_serious_badge_cached_state = -1

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UITheme
	bg.color = UI.BG_MAIN
	add_child(bg)

	var noise := TextureRect.new()
	noise.set_anchors_preset(Control.PRESET_FULL_RECT)
	noise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	noise.texture = NoiseGrainTex
	noise.stretch_mode = TextureRect.STRETCH_TILE
	add_child(noise)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", UI.SAFE_MARGIN)
	margin.add_theme_constant_override("margin_top", UI.SAFE_MARGIN)
	margin.add_theme_constant_override("margin_right", UI.SAFE_MARGIN)
	margin.add_theme_constant_override("margin_bottom", UI.SAFE_MARGIN)
	add_child(margin)

	_root_panel = PanelContainer.new()
	_root_panel.theme_type_variation = &"PanelWindow"
	_root_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_root_panel)

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", UI.SPACE_16)
	_root_panel.add_child(root_vb)

	# ==========================================================================
	# 1. ЕДИНАЯ ЧИСТАЯ ШАПКА ЛОББИ
	# ==========================================================================
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_vb.add_child(top_bar)

	_mode_badge_icon = TextureRect.new()
	_mode_badge_icon.texture = UIIcons.get_mode_badge_texture(false)
	_mode_badge_icon.custom_minimum_size = Vector2(36, 36)
	_mode_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mode_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mode_badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(_mode_badge_icon)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_vb.add_theme_constant_override("separation", 2)
	top_bar.add_child(title_vb)

	_lbl_lobby_title = Label.new()
	_lbl_lobby_title.text = tr("MATCH LOBBY")
	_lbl_lobby_title.theme_type_variation = &"LabelSection"
	_lbl_lobby_title.add_theme_font_size_override("font_size", 28)
	title_vb.add_child(_lbl_lobby_title)

	lbl_status = Label.new()
	lbl_status.text = tr("Mode: LOBBY")
	lbl_status.add_theme_font_size_override("font_size", 13)
	lbl_status.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	title_vb.add_child(lbl_status)

	_serious_badge_panel = PanelContainer.new()
	_serious_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_serious_badge_panel.add_theme_stylebox_override("panel", _badge_style_casual)
	top_bar.add_child(_serious_badge_panel)

	_lbl_serious_badge = Label.new()
	_lbl_serious_badge.text = tr("CASUAL MATCH")
	_lbl_serious_badge.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	_lbl_serious_badge.add_theme_font_size_override("font_size", 14)
	_lbl_serious_badge.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0))
	_serious_badge_panel.add_child(_lbl_serious_badge)

	# Пилл кода комнаты (онлайн открытая / закрытая)
	_code_pill_panel = PanelContainer.new()
	_code_pill_panel.visible = false
	_code_pill_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_code_pill_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 5.0))
	top_bar.add_child(_code_pill_panel)

	var code_hb := HBoxContainer.new()
	code_hb.add_theme_constant_override("separation", 10)
	_code_pill_panel.add_child(code_hb)

	_code_pill_icon = UIIcons.make_icon_rect("globe", 16, UI.ACCENT_PRIMARY)
	_code_pill_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_hb.add_child(_code_pill_icon)

	lbl_room_code = Label.new()
	lbl_room_code.text = ""
	lbl_room_code.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	lbl_room_code.add_theme_font_size_override("font_size", 16)
	lbl_room_code.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	lbl_room_code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	code_hb.add_child(lbl_room_code)

	btn_copy_code = Button.new()
	btn_copy_code.text = tr("COPY")
	UIIcons.set_button_icon(btn_copy_code, "clipboard", 15)
	btn_copy_code.custom_minimum_size = Vector2(138, 32)
	btn_copy_code.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	btn_copy_code.add_theme_font_size_override("font_size", 13)
	_apply_chamfer_btn_styles(btn_copy_code, UI.BG_PANEL, UI.BORDER_DEFAULT, UI.BG_MAIN, UI.ACCENT_PRIMARY, UI.TEXT_PRIMARY, UI.ACCENT_PRIMARY, UI.CUT_TOOLTIP, 10.0, 4.0)
	btn_copy_code.pressed.connect(_on_copy_room_code_pressed)
	code_hb.add_child(btn_copy_code)

	# Пилл IP хоста (только LAN)
	_ip_pill_panel = PanelContainer.new()
	_ip_pill_panel.visible = false
	_ip_pill_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ip_pill_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_HOVER, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 5.0))
	top_bar.add_child(_ip_pill_panel)

	var ip_hb := HBoxContainer.new()
	ip_hb.add_theme_constant_override("separation", 10)
	_ip_pill_panel.add_child(ip_hb)

	var ip_icon := UIIcons.make_icon_rect("network", 16, UI.ACCENT_PRIMARY)
	ip_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ip_hb.add_child(ip_icon)

	lbl_host_ip = Label.new()
	lbl_host_ip.text = tr("Host IP: 127.0.0.1")
	lbl_host_ip.add_theme_font_size_override("font_size", 15)
	lbl_host_ip.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	ip_hb.add_child(lbl_host_ip)

	_btn_copy_ip = Button.new()
	_btn_copy_ip.text = tr("COPY IP")
	UIIcons.set_button_icon(_btn_copy_ip, "clipboard", 15)
	_btn_copy_ip.custom_minimum_size = Vector2(148, 32)
	_btn_copy_ip.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	_btn_copy_ip.add_theme_font_size_override("font_size", 13)
	_apply_chamfer_btn_styles(_btn_copy_ip, UI.BG_PANEL, UI.BORDER_DEFAULT, UI.BG_MAIN, UI.ACCENT_PRIMARY, UI.TEXT_PRIMARY, UI.ACCENT_PRIMARY, UI.CUT_TOOLTIP, 10.0, 4.0)
	_btn_copy_ip.pressed.connect(_on_copy_ip_pressed)
	ip_hb.add_child(_btn_copy_ip)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(top_spacer)

	# Счётчик игроков
	var count_pill := PanelContainer.new()
	count_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count_pill.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 12.0, 6.0))
	top_bar.add_child(count_pill)

	var count_hb := HBoxContainer.new()
	count_hb.add_theme_constant_override("separation", 6)
	count_pill.add_child(count_hb)

	var users_ic := UIIcons.make_icon_rect("users", 16, UI.ACCENT_PRIMARY)
	users_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count_hb.add_child(users_ic)

	lbl_player_count = Label.new()
	lbl_player_count.text = tr("Players: 1/10")
	lbl_player_count.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	lbl_player_count.add_theme_font_size_override("font_size", 16)
	lbl_player_count.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	count_hb.add_child(lbl_player_count)

	# AFK-индикатор хоста
	_afk_pill_panel = PanelContainer.new()
	_afk_pill_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_afk_pill_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 6.0))
	top_bar.add_child(_afk_pill_panel)

	var afk_hb := HBoxContainer.new()
	afk_hb.add_theme_constant_override("separation", 6)
	_afk_pill_panel.add_child(afk_hb)

	var afk_ic := UIIcons.make_icon_rect("timer", 15, UI.TEXT_SECONDARY)
	afk_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	afk_hb.add_child(afk_ic)

	_lbl_afk_timer = Label.new()
	_lbl_afk_timer.text = tr("AFK: 10:00")
	_lbl_afk_timer.tooltip_text = tr("Time until the room auto-closes if the host is inactive")
	_lbl_afk_timer.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	_lbl_afk_timer.add_theme_font_size_override("font_size", 15)
	_lbl_afk_timer.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	afk_hb.add_child(_lbl_afk_timer)

	var btn_leave := MenuButtonScene.instantiate() as AcidMenuButton
	btn_leave.text = tr("LEAVE")
	btn_leave.variant = AcidMenuButton.VariantKind.DANGER
	btn_leave.custom_minimum_size = Vector2(132, 48)
	btn_leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_leave.pressed.connect(func():
		if chat_box:
			chat_box.clear()
		leave_lobby_requested.emit()
	)
	top_bar.add_child(btn_leave)

	# ==========================================================================
	# 2. ОСНОВНОЕ ТЕЛО: ЛЕВАЯ КОЛОНКА (ИГРОКИ + КНОПКИ) | ПРАВАЯ (НАСТРОЙКИ + ЧАТ)
	# ==========================================================================
	var layout_hbox := HBoxContainer.new()
	layout_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout_hbox.add_theme_constant_override("separation", UI.SPACE_24)
	root_vb.add_child(layout_hbox)

	# --- Левая колонка ---
	var main_vbox := VBoxContainer.new()
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_stretch_ratio = 1.0
	main_vbox.add_theme_constant_override("separation", UI.SPACE_16)
	layout_hbox.add_child(main_vbox)
	_main_vbox = main_vbox

	# Карточки команд (Футбол)
	teams_split_hbox = HBoxContainer.new()
	teams_split_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	teams_split_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	teams_split_hbox.add_theme_constant_override("separation", 18)
	main_vbox.add_child(teams_split_hbox)

	var blue_card := _build_team_card(tr("BLUE TEAM"), Color(0.22, 0.62, 1.0))
	teams_split_hbox.add_child(blue_card.panel)
	blue_slots_container = blue_card.slots
	_lbl_blue_count = blue_card.count_lbl
	_blue_card_title_lbl = blue_card.title_lbl
	btn_join_blue = blue_card.btn_join
	btn_join_blue.pressed.connect(func(): _join_team("blue"))

	var orange_card := _build_team_card(tr("ORANGE TEAM"), Color(1.0, 0.56, 0.14))
	teams_split_hbox.add_child(orange_card.panel)
	orange_slots_container = orange_card.slots
	_lbl_orange_count = orange_card.count_lbl
	_orange_card_title_lbl = orange_card.title_lbl
	btn_join_orange = orange_card.btn_join
	btn_join_orange.pressed.connect(func(): _join_team("orange"))

	# Карточка Дуэли 1 на 1
	duel_players_card = _build_duel_card()
	duel_players_card.visible = false
	main_vbox.add_child(duel_players_card)

	# Нижняя панель действий
	var actions_panel := PanelContainer.new()
	actions_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 16.0, 10.0))
	main_vbox.add_child(actions_panel)

	var actions_hb := HBoxContainer.new()
	actions_hb.add_theme_constant_override("separation", 14)
	actions_panel.add_child(actions_hb)

	var rand_btn := MenuButtonScene.instantiate() as AcidMenuButton
	rand_btn.text = tr("RANDOM TEAM")
	rand_btn.variant = AcidMenuButton.VariantKind.SECONDARY
	rand_btn.custom_minimum_size = Vector2(215, 56)
	rand_btn.pressed.connect(_on_random_team_pressed)
	actions_hb.add_child(rand_btn)
	btn_random_team = rand_btn

	_lbl_start_hint = Label.new()
	_lbl_start_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_start_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lbl_start_hint.clip_text = true
	_lbl_start_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lbl_start_hint.add_theme_font_size_override("font_size", 14)
	_lbl_start_hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	actions_hb.add_child(_lbl_start_hint)

	var ready_btn := MenuButtonScene.instantiate() as AcidMenuButton
	ready_btn.text = tr("✓ READY")
	ready_btn.variant = AcidMenuButton.VariantKind.SECONDARY
	ready_btn.custom_minimum_size = Vector2(180, 56)
	ready_btn.pressed.connect(_on_toggle_ready_pressed)
	actions_hb.add_child(ready_btn)
	btn_ready_toggle = ready_btn

	var start_btn := MenuButtonScene.instantiate() as AcidMenuButton
	start_btn.name = "BtnLobbyStartGame"
	start_btn.text = tr("START MATCH")
	start_btn.variant = AcidMenuButton.VariantKind.PRIMARY
	start_btn.custom_minimum_size = Vector2(215, 56)
	start_btn.pressed.connect(_on_start_game_pressed)
	actions_hb.add_child(start_btn)
	btn_start_game = start_btn

	# --- Правая колонка: Настройки матча + Чат ---
	_duel_left_chat_slot = VBoxContainer.new()
	_duel_left_chat_slot.custom_minimum_size = Vector2(510, 0)
	_duel_left_chat_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duel_left_chat_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_duel_left_chat_slot.size_flags_stretch_ratio = 0.65
	_duel_left_chat_slot.add_theme_constant_override("separation", 10)
	layout_hbox.add_child(_duel_left_chat_slot)

	# Карточка настроек матча
	var settings_card := PanelContainer.new()
	settings_card.theme_type_variation = &"PanelCard"
	settings_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_card.size_flags_stretch_ratio = 1.35
	_duel_left_chat_slot.add_child(settings_card)

	var settings_outer_vb := VBoxContainer.new()
	settings_outer_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_outer_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_outer_vb.add_theme_constant_override("separation", 6)
	settings_card.add_child(settings_outer_vb)

	var settings_hdr_hb := HBoxContainer.new()
	settings_hdr_hb.add_theme_constant_override("separation", 8)
	settings_outer_vb.add_child(settings_hdr_hb)

	var settings_hdr_ic := UIIcons.make_icon_rect("settings", 18, UI.ACCENT_PRIMARY)
	settings_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	settings_hdr_hb.add_child(settings_hdr_ic)

	var settings_hdr_lbl := Label.new()
	settings_hdr_lbl.text = tr("MATCH SETTINGS")
	settings_hdr_lbl.theme_type_variation = &"LabelHudCaption"
	settings_hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_hdr_hb.add_child(settings_hdr_lbl)

	_lbl_host_controls_badge = Label.new()
	_lbl_host_controls_badge.text = tr("HOST CONTROLS")
	_lbl_host_controls_badge.add_theme_font_size_override("font_size", 12)
	_lbl_host_controls_badge.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	settings_hdr_hb.add_child(_lbl_host_controls_badge)

	var settings_scroll := ScrollContainer.new()
	settings_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	settings_outer_vb.add_child(settings_scroll)

	var settings_vbox := VBoxContainer.new()
	settings_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_vbox.add_theme_constant_override("separation", 5)
	settings_scroll.add_child(settings_vbox)

	# Строка: Режим + Тип
	var row_mode_type := HBoxContainer.new()
	row_mode_type.add_theme_constant_override("separation", 8)
	settings_vbox.add_child(row_mode_type)

	var mode_vb := VBoxContainer.new()
	mode_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_vb.size_flags_stretch_ratio = 1.4
	mode_vb.add_theme_constant_override("separation", 2)
	row_mode_type.add_child(mode_vb)

	var lbl_mode := Label.new()
	lbl_mode.text = tr("Mode")
	lbl_mode.add_theme_font_size_override("font_size", 12)
	lbl_mode.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	mode_vb.add_child(lbl_mode)

	var opt_mode := OptionButton.new()
	opt_mode.name = "OptLobbyMode"
	opt_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_mode.custom_minimum_size = Vector2(210, 34)
	opt_mode.add_theme_font_size_override("font_size", 14)
	opt_mode.add_item(tr("1v1 — Duel (Tag)"))
	opt_mode.add_item(tr("1v1 — FPV Football"))
	opt_mode.add_item(tr("2v2 — FPV Football"))
	opt_mode.add_item(tr("4v4 — Full Match"))
	opt_mode.add_item(tr("Free Flight (up to 8)"))
	opt_mode.add_item(tr("Freeze Tag (up to 4v4)"))
	opt_mode.selected = 5 if GameRules.is_freeze_tag() else (4 if GameRules.is_free_flight() else (0 if GameRules.is_duel() else clampi(1 + int(GameRules.current_mode), 1, 3)))
	opt_mode.item_selected.connect(_on_lobby_mode_selected)
	mode_vb.add_child(opt_mode)

	var type_vb := VBoxContainer.new()
	type_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	type_vb.size_flags_stretch_ratio = 1.0
	type_vb.add_theme_constant_override("separation", 2)
	row_mode_type.add_child(type_vb)

	var lbl_match_type := Label.new()
	lbl_match_type.text = tr("Type")
	lbl_match_type.add_theme_font_size_override("font_size", 12)
	lbl_match_type.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	type_vb.add_child(lbl_match_type)

	_opt_match_type = OptionButton.new()
	_opt_match_type.name = "OptLobbyMatchType"
	_opt_match_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_match_type.custom_minimum_size = Vector2(140, 34)
	_opt_match_type.add_theme_font_size_override("font_size", 14)
	_opt_match_type.add_item(tr("Casual"))
	_opt_match_type.add_item(tr("Serious"))
	_opt_match_type.tooltip_text = tr("Casual — leave freely, bots allowed.\nSerious — leaving mid-match = Leave loss, no bots.")
	_opt_match_type.item_selected.connect(_on_match_type_selected)
	type_vb.add_child(_opt_match_type)

	# Строка: Карта + Подпись карты
	var map_vb := VBoxContainer.new()
	map_vb.add_theme_constant_override("separation", 2)
	settings_vbox.add_child(map_vb)

	var map_hb := HBoxContainer.new()
	map_hb.add_theme_constant_override("separation", 8)
	map_vb.add_child(map_hb)

	var lbl_map := Label.new()
	lbl_map.text = tr("Map:")
	lbl_map.add_theme_font_size_override("font_size", 14)
	lbl_map.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	map_hb.add_child(lbl_map)

	var opt_map := OptionButton.new()
	opt_map.name = "OptLobbyMap"
	opt_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_map.custom_minimum_size = Vector2(220, 34)
	opt_map.add_theme_font_size_override("font_size", 14)
	opt_map.item_selected.connect(_on_lobby_map_selected)
	var map_popup: PopupMenu = opt_map.get_popup()
	map_popup.min_size = Vector2i(260, 0)
	map_popup.max_size = Vector2i(1000, 280)
	map_hb.add_child(opt_map)

	var map_sec_hb := HBoxContainer.new()
	map_sec_hb.add_theme_constant_override("separation", 6)
	map_vb.add_child(map_sec_hb)

	var shield_ic := UIIcons.make_icon_rect("shield", 14, UI.TEXT_SECONDARY)
	shield_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	map_sec_hb.add_child(shield_ic)

	lbl_map_security = Label.new()
	lbl_map_security.name = "LblLobbyMapSecurity"
	lbl_map_security.theme_type_variation = &"LabelCaption"
	lbl_map_security.clip_text = true
	lbl_map_security.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_map_security.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_sec_hb.add_child(lbl_map_security)

	# Время матча
	var row_duration := HBoxContainer.new()
	_duration_row = row_duration
	row_duration.add_theme_constant_override("separation", 10)
	settings_vbox.add_child(row_duration)

	var lbl_duration := Label.new()
	lbl_duration.text = tr("Time:")
	lbl_duration.add_theme_font_size_override("font_size", 14)
	row_duration.add_child(lbl_duration)

	spin_duel_duration = SpinBox.new()
	spin_duel_duration.name = "SpinDuelDuration"
	spin_duel_duration.min_value = 1
	spin_duel_duration.max_value = 60
	spin_duel_duration.step = 1
	spin_duel_duration.value = 5
	spin_duel_duration.suffix = tr(" min")
	spin_duel_duration.custom_minimum_size = Vector2(115, 32)
	spin_duel_duration.value_changed.connect(func(val: float):
		var nm_d = get_node_or_null("/root/NetworkManager")
		if nm_d and nm_d.is_host and (not chk_duel_infinite or not chk_duel_infinite.button_pressed):
			nm_d.set_lobby_duration(float(maxi(1, int(val))) * 60.0)
	)
	row_duration.add_child(spin_duel_duration)

	chk_duel_infinite = CheckBox.new()
	chk_duel_infinite.name = "ChkDuelInfinite"
	chk_duel_infinite.text = tr("Infinite time")
	chk_duel_infinite.add_theme_font_size_override("font_size", 15)
	chk_duel_infinite.toggled.connect(func(on: bool):
		if spin_duel_duration:
			spin_duel_duration.editable = not on
		var nm_d = get_node_or_null("/root/NetworkManager")
		if nm_d and nm_d.is_host:
			nm_d.set_lobby_duration(0.0 if on else float(maxi(1, int(spin_duel_duration.value))) * 60.0)
	)
	row_duration.add_child(chk_duel_infinite)

	# Футбольные правила (боты + мяч)
	_football_rules_box = HFlowContainer.new()
	_football_rules_box.add_theme_constant_override("h_separation", 14)
	_football_rules_box.add_theme_constant_override("v_separation", 4)
	settings_vbox.add_child(_football_rules_box)

	chk_bots = CheckBox.new()
	chk_bots.text = tr("Bots")
	chk_bots.visible = false
	chk_bots.add_theme_font_size_override("font_size", 15)
	chk_bots.toggled.connect(_on_bots_toggled)
	_football_rules_box.add_child(chk_bots)

	chk_exploding_ball = CheckBox.new()
	chk_exploding_ball.text = tr("Exploding ball")
	chk_exploding_ball.visible = false
	chk_exploding_ball.add_theme_font_size_override("font_size", 15)
	chk_exploding_ball.toggled.connect(func(on: bool):
		var nm_exp = get_node_or_null("/root/NetworkManager")
		if nm_exp and nm_exp.is_host and nm_exp.has_method("set_lobby_exploding_ball"):
			nm_exp.set_lobby_exploding_ball(on)
	)
	_football_rules_box.add_child(chk_exploding_ball)

	chk_knockout_ball = CheckBox.new()
	chk_knockout_ball.text = tr("Ball steal")
	chk_knockout_ball.tooltip_text = tr("Steal the ball directly on contact instead of knocking it loose")
	chk_knockout_ball.visible = false
	chk_knockout_ball.add_theme_font_size_override("font_size", 15)
	chk_knockout_ball.toggled.connect(func(on: bool):
		var nm_kn = get_node_or_null("/root/NetworkManager")
		if nm_kn and nm_kn.is_host and nm_kn.has_method("set_lobby_knockout_ball"):
			nm_kn.set_lobby_knockout_ball(not on)
	)
	_football_rules_box.add_child(chk_knockout_ball)

	_goal_mode_box = HBoxContainer.new()
	_goal_mode_box.add_theme_constant_override("separation", 6)
	_goal_mode_box.visible = false
	_football_rules_box.add_child(_goal_mode_box)

	var lbl_goal_mode := Label.new()
	lbl_goal_mode.text = tr("Goal:")
	lbl_goal_mode.add_theme_font_size_override("font_size", 14)
	_goal_mode_box.add_child(lbl_goal_mode)

	opt_goal_mode = OptionButton.new()
	opt_goal_mode.custom_minimum_size = Vector2(165, 30)
	opt_goal_mode.add_theme_font_size_override("font_size", 14)
	opt_goal_mode.add_item(tr("Drone & Throw"))
	opt_goal_mode.add_item(tr("Drone only"))
	opt_goal_mode.add_item(tr("Throw only"))
	opt_goal_mode.item_selected.connect(func(idx: int):
		var nm_gm = get_node_or_null("/root/NetworkManager")
		if nm_gm and nm_gm.is_host and nm_gm.has_method("set_lobby_goal_scoring_mode"):
			nm_gm.set_lobby_goal_scoring_mode(idx)
	)
	_goal_mode_box.add_child(opt_goal_mode)

	_anti_bus_box = HBoxContainer.new()
	_anti_bus_box.add_theme_constant_override("separation", 6)
	_anti_bus_box.visible = false
	_football_rules_box.add_child(_anti_bus_box)

	var lbl_anti_bus := Label.new()
	lbl_anti_bus.text = tr("Defense:")
	lbl_anti_bus.add_theme_font_size_override("font_size", 14)
	_anti_bus_box.add_child(lbl_anti_bus)

	opt_anti_bus_mode = OptionButton.new()
	opt_anti_bus_mode.name = "OptLobbyAntiBusMode"
	opt_anti_bus_mode.custom_minimum_size = Vector2(165, 30)
	opt_anti_bus_mode.add_theme_font_size_override("font_size", 14)
	var ab_popup: PopupMenu = opt_anti_bus_mode.get_popup()
	for ab_i in range(3):
		opt_anti_bus_mode.add_item(GameRules.get_anti_bus_mode_title(ab_i))
		ab_popup.set_item_tooltip(ab_i, GameRules.get_anti_bus_mode_desc(ab_i))
	opt_anti_bus_mode.item_selected.connect(func(idx: int):
		var nm_ab = get_node_or_null("/root/NetworkManager")
		if nm_ab and nm_ab.is_host and nm_ab.has_method("set_lobby_anti_bus_mode"):
			nm_ab.set_lobby_anti_bus_mode(idx)
	)
	_anti_bus_box.add_child(opt_anti_bus_mode)

	# Дуэльные правила
	_duel_rules_box = VBoxContainer.new()
	_duel_rules_box.visible = false
	_duel_rules_box.add_theme_constant_override("separation", 8)
	settings_vbox.add_child(_duel_rules_box)

	var duel_top_row := HBoxContainer.new()
	duel_top_row.add_theme_constant_override("separation", 10)
	_duel_rules_box.add_child(duel_top_row)

	chk_duel_explode_on_touch = CheckBox.new()
	chk_duel_explode_on_touch.name = "ChkDuelExplodeOnTouch"
	chk_duel_explode_on_touch.text = tr("Explode on touch")
	chk_duel_explode_on_touch.tooltip_text = tr("When the hunter tags the prey, the prey explodes")
	chk_duel_explode_on_touch.visible = false
	chk_duel_explode_on_touch.add_theme_font_size_override("font_size", 15)
	chk_duel_explode_on_touch.toggled.connect(func(on: bool):
		var nm_de = get_node_or_null("/root/NetworkManager")
		if nm_de and nm_de.is_host and nm_de.has_method("set_lobby_duel_explode_on_touch"):
			nm_de.set_lobby_duel_explode_on_touch(on)
	)
	duel_top_row.add_child(chk_duel_explode_on_touch)

	var duel_sp := Control.new()
	duel_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	duel_top_row.add_child(duel_sp)

	var nm_r_init = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	var init_respawn_sec: int = GameRules.clamp_duel_respawn_delay(int(nm_r_init.duel_respawn_delay_sec)) if (nm_r_init and "duel_respawn_delay_sec" in nm_r_init) else GameRules.DUEL_RESPAWN_DELAY_DEFAULT

	lbl_duel_respawn = Label.new()
	lbl_duel_respawn.text = tr("Respawn CD:")
	lbl_duel_respawn.visible = false
	lbl_duel_respawn.add_theme_font_size_override("font_size", 14)
	duel_top_row.add_child(lbl_duel_respawn)

	spin_duel_respawn_delay = SpinBox.new()
	spin_duel_respawn_delay.name = "SpinDuelRespawnDelay"
	spin_duel_respawn_delay.min_value = GameRules.DUEL_RESPAWN_DELAY_MIN
	spin_duel_respawn_delay.max_value = GameRules.DUEL_RESPAWN_DELAY_MAX
	spin_duel_respawn_delay.step = 1
	spin_duel_respawn_delay.rounded = true
	spin_duel_respawn_delay.suffix = tr(" sec")
	spin_duel_respawn_delay.value = init_respawn_sec
	spin_duel_respawn_delay.custom_minimum_size = Vector2(115, 40)
	spin_duel_respawn_delay.tooltip_text = tr("Player respawn delay in Duel (1–10 sec)")
	spin_duel_respawn_delay.visible = false
	spin_duel_respawn_delay.value_changed.connect(func(val: float):
		var nm_r = get_node_or_null("/root/NetworkManager")
		if not nm_r or not nm_r.is_host:
			return
		var clamped_sec: int = GameRules.clamp_duel_respawn_delay(int(round(val)))
		if nm_r.has_method("set_lobby_duel_respawn_delay"):
			nm_r.set_lobby_duel_respawn_delay(clamped_sec)
	)
	duel_top_row.add_child(spin_duel_respawn_delay)

	spin_duel_zone_radius = SpinBox.new()
	spin_duel_zone_radius.name = "SpinDuelZoneRadius"
	spin_duel_zone_radius.min_value = 0
	spin_duel_zone_radius.max_value = 300
	spin_duel_zone_radius.step = 5
	spin_duel_zone_radius.prefix = tr("Radius: ")
	spin_duel_zone_radius.suffix = tr(" m")
	spin_duel_zone_radius.tooltip_text = tr("Starting zone radius (0 = auto from map bounds)")
	var ss_lz = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	spin_duel_zone_radius.value = ss_lz.duel_zone_radius if (ss_lz and "duel_zone_radius" in ss_lz) else 0.0
	spin_duel_zone_radius.custom_minimum_size = Vector2(150, 40)
	spin_duel_zone_radius.visible = false
	spin_duel_zone_radius.value_changed.connect(func(val: float):
		var ss_z = get_node_or_null("/root/SettingsService")
		if ss_z and "duel_zone_radius" in ss_z:
			ss_z.duel_zone_radius = float(val)
	)
	_duel_rules_box.add_child(spin_duel_zone_radius)

	# Усталость добычи в дуэли (2 компактные строки внутри 510px)
	duel_fatigue_row = VBoxContainer.new()
	duel_fatigue_row.name = "DuelFatigueRow"
	duel_fatigue_row.add_theme_constant_override("separation", 4)
	duel_fatigue_row.visible = false
	_duel_rules_box.add_child(duel_fatigue_row)

	var fatigue_inputs_hb := HBoxContainer.new()
	fatigue_inputs_hb.add_theme_constant_override("separation", 8)
	duel_fatigue_row.add_child(fatigue_inputs_hb)

	var init_f_max: int = GameRules.clamp_duel_slowdown_max_pct(int(nm_r_init.duel_slowdown_max_pct)) if (nm_r_init and "duel_slowdown_max_pct" in nm_r_init) else GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
	var init_f_ramp: int = GameRules.clamp_duel_slowdown_ramp_sec(int(nm_r_init.duel_slowdown_ramp_sec)) if (nm_r_init and "duel_slowdown_ramp_sec" in nm_r_init) else GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT

	var lbl_duel_fatigue_max := Label.new()
	lbl_duel_fatigue_max.text = tr("Fatigue:")
	lbl_duel_fatigue_max.add_theme_font_size_override("font_size", 14)
	fatigue_inputs_hb.add_child(lbl_duel_fatigue_max)

	spin_duel_fatigue_max_pct = SpinBox.new()
	spin_duel_fatigue_max_pct.name = "SpinDuelFatigueMaxPct"
	spin_duel_fatigue_max_pct.min_value = GameRules.DUEL_SLOWDOWN_MAX_PCT_MIN
	spin_duel_fatigue_max_pct.max_value = GameRules.DUEL_SLOWDOWN_MAX_PCT_MAX
	spin_duel_fatigue_max_pct.step = GameRules.DUEL_SLOWDOWN_MAX_PCT_STEP
	spin_duel_fatigue_max_pct.rounded = true
	spin_duel_fatigue_max_pct.suffix = " %"
	spin_duel_fatigue_max_pct.value = init_f_max
	spin_duel_fatigue_max_pct.custom_minimum_size = Vector2(110, 40)
	spin_duel_fatigue_max_pct.tooltip_text = tr("Maximum prey slowdown from fatigue (0% — disabled)")
	spin_duel_fatigue_max_pct.value_changed.connect(func(val: float):
		var nm_f = get_node_or_null("/root/NetworkManager")
		if not nm_f or not nm_f.is_host:
			return
		var clamped_pct: int = GameRules.clamp_duel_slowdown_max_pct(int(round(val)))
		var cur_ramp: int = GameRules.clamp_duel_slowdown_ramp_sec(int(round(spin_duel_fatigue_ramp_sec.value))) if spin_duel_fatigue_ramp_sec else GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT
		if spin_duel_fatigue_ramp_sec:
			spin_duel_fatigue_ramp_sec.editable = (clamped_pct > 0)
		if lbl_duel_fatigue_hint:
			lbl_duel_fatigue_hint.text = tr("0% — disabled") if clamped_pct <= 0 else tr("Recovers 5%/s after 3s rest")
		if nm_f.has_method("set_lobby_duel_slowdown"):
			nm_f.set_lobby_duel_slowdown(clamped_pct, cur_ramp)
	)
	fatigue_inputs_hb.add_child(spin_duel_fatigue_max_pct)

	var lbl_duel_fatigue_ramp := Label.new()
	lbl_duel_fatigue_ramp.text = tr("Ramp time:")
	lbl_duel_fatigue_ramp.add_theme_font_size_override("font_size", 14)
	fatigue_inputs_hb.add_child(lbl_duel_fatigue_ramp)

	spin_duel_fatigue_ramp_sec = SpinBox.new()
	spin_duel_fatigue_ramp_sec.name = "SpinDuelFatigueRampSec"
	spin_duel_fatigue_ramp_sec.min_value = GameRules.DUEL_SLOWDOWN_RAMP_SEC_MIN
	spin_duel_fatigue_ramp_sec.max_value = GameRules.DUEL_SLOWDOWN_RAMP_SEC_MAX
	spin_duel_fatigue_ramp_sec.step = GameRules.DUEL_SLOWDOWN_RAMP_SEC_STEP
	spin_duel_fatigue_ramp_sec.rounded = true
	spin_duel_fatigue_ramp_sec.suffix = tr(" sec")
	spin_duel_fatigue_ramp_sec.value = init_f_ramp
	spin_duel_fatigue_ramp_sec.custom_minimum_size = Vector2(115, 40)
	spin_duel_fatigue_ramp_sec.tooltip_text = tr("Active flight time to reach max fatigue (recovers 5%/s after 3s rest)")
	spin_duel_fatigue_ramp_sec.value_changed.connect(func(val: float):
		var nm_f = get_node_or_null("/root/NetworkManager")
		if not nm_f or not nm_f.is_host:
			return
		var cur_pct: int = GameRules.clamp_duel_slowdown_max_pct(int(round(spin_duel_fatigue_max_pct.value))) if spin_duel_fatigue_max_pct else GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
		var clamped_ramp: int = GameRules.clamp_duel_slowdown_ramp_sec(int(round(val)))
		if nm_f.has_method("set_lobby_duel_slowdown"):
			nm_f.set_lobby_duel_slowdown(cur_pct, clamped_ramp)
	)
	fatigue_inputs_hb.add_child(spin_duel_fatigue_ramp_sec)

	lbl_duel_fatigue_hint = Label.new()
	lbl_duel_fatigue_hint.theme_type_variation = &"LabelCaption"
	lbl_duel_fatigue_hint.text = tr("0% — disabled") if init_f_max <= 0 else tr("Recovers 5%/s after 3s rest")
	duel_fatigue_row.add_child(lbl_duel_fatigue_hint)

	# Правила Свободного полёта
	_free_flight_rules_box = VBoxContainer.new()
	_free_flight_rules_box.visible = false
	_free_flight_rules_box.add_theme_constant_override("separation", 6)
	settings_vbox.add_child(_free_flight_rules_box)

	chk_free_flight_god_mode = CheckBox.new()
	chk_free_flight_god_mode.name = "ChkFreeFlightGodMode"
	chk_free_flight_god_mode.text = tr("Invulnerability (God Mode)")
	chk_free_flight_god_mode.tooltip_text = tr("When enabled, drones take no crash damage; when disabled, respawn in 2s")
	chk_free_flight_god_mode.add_theme_font_size_override("font_size", 15)
	chk_free_flight_god_mode.toggled.connect(func(on: bool):
		var nm_ff = get_node_or_null("/root/NetworkManager")
		if nm_ff and nm_ff.is_host and nm_ff.has_method("set_lobby_free_flight_god_mode"):
			nm_ff.set_lobby_free_flight_god_mode(on)
	)
	_free_flight_rules_box.add_child(chk_free_flight_god_mode)

	# Правила режима «Заморозка»
	_freeze_tag_rules_box = VBoxContainer.new()
	_freeze_tag_rules_box.visible = false
	_freeze_tag_rules_box.add_theme_constant_override("separation", 6)
	settings_vbox.add_child(_freeze_tag_rules_box)

	var fr_row1 := HBoxContainer.new()
	fr_row1.add_theme_constant_override("separation", 8)
	_freeze_tag_rules_box.add_child(fr_row1)

	var lbl_fr_rounds := Label.new()
	lbl_fr_rounds.text = tr("Rounds:")
	lbl_fr_rounds.add_theme_font_size_override("font_size", 14)
	fr_row1.add_child(lbl_fr_rounds)

	spin_freeze_rounds = SpinBox.new()
	spin_freeze_rounds.name = "SpinFreezeRounds"
	spin_freeze_rounds.min_value = GameRules.FREEZE_ROUNDS_MIN
	spin_freeze_rounds.max_value = GameRules.FREEZE_ROUNDS_MAX
	spin_freeze_rounds.step = 2
	spin_freeze_rounds.rounded = true
	spin_freeze_rounds.custom_minimum_size = Vector2(96, 36)
	spin_freeze_rounds.value = int(nm_r_init.freeze_rounds) if (nm_r_init and "freeze_rounds" in nm_r_init) else GameRules.FREEZE_ROUNDS_DEFAULT
	spin_freeze_rounds.value_changed.connect(func(_v: float): _push_freeze_lobby_settings())
	fr_row1.add_child(spin_freeze_rounds)

	var lbl_fr_rsec := Label.new()
	lbl_fr_rsec.text = tr("Round:")
	lbl_fr_rsec.add_theme_font_size_override("font_size", 14)
	fr_row1.add_child(lbl_fr_rsec)

	spin_freeze_round_sec = SpinBox.new()
	spin_freeze_round_sec.name = "SpinFreezeRoundSec"
	spin_freeze_round_sec.min_value = GameRules.FREEZE_ROUND_TIME_MIN
	spin_freeze_round_sec.max_value = GameRules.FREEZE_ROUND_TIME_MAX
	spin_freeze_round_sec.step = 15
	spin_freeze_round_sec.rounded = true
	spin_freeze_round_sec.suffix = tr(" s")
	spin_freeze_round_sec.custom_minimum_size = Vector2(115, 36)
	spin_freeze_round_sec.value = float(nm_r_init.freeze_round_time_sec) if (nm_r_init and "freeze_round_time_sec" in nm_r_init) else GameRules.FREEZE_ROUND_TIME_DEFAULT
	spin_freeze_round_sec.value_changed.connect(func(_v: float): _push_freeze_lobby_settings())
	fr_row1.add_child(spin_freeze_round_sec)

	var fr_row2 := HBoxContainer.new()
	fr_row2.add_theme_constant_override("separation", 8)
	_freeze_tag_rules_box.add_child(fr_row2)

	var lbl_fr_uf := Label.new()
	lbl_fr_uf.text = tr("Unfreeze:")
	lbl_fr_uf.add_theme_font_size_override("font_size", 14)
	fr_row2.add_child(lbl_fr_uf)

	spin_freeze_unfreeze_sec = SpinBox.new()
	spin_freeze_unfreeze_sec.name = "SpinFreezeUnfreezeSec"
	spin_freeze_unfreeze_sec.min_value = GameRules.FREEZE_UNFREEZE_SEC_MIN
	spin_freeze_unfreeze_sec.max_value = GameRules.FREEZE_UNFREEZE_SEC_MAX
	spin_freeze_unfreeze_sec.step = 1
	spin_freeze_unfreeze_sec.rounded = true
	spin_freeze_unfreeze_sec.suffix = tr(" s")
	spin_freeze_unfreeze_sec.custom_minimum_size = Vector2(110, 36)
	spin_freeze_unfreeze_sec.value = float(nm_r_init.freeze_unfreeze_sec) if (nm_r_init and "freeze_unfreeze_sec" in nm_r_init) else GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
	spin_freeze_unfreeze_sec.value_changed.connect(func(_v: float): _push_freeze_lobby_settings())
	fr_row2.add_child(spin_freeze_unfreeze_sec)

	var fr_row3 := HBoxContainer.new()
	fr_row3.add_theme_constant_override("separation", 8)
	_freeze_tag_rules_box.add_child(fr_row3)

	chk_freeze_respawn = CheckBox.new()
	chk_freeze_respawn.name = "ChkFreezeRespawn"
	chk_freeze_respawn.text = tr("Respawn eliminated")
	chk_freeze_respawn.add_theme_font_size_override("font_size", 14)
	chk_freeze_respawn.button_pressed = bool(nm_r_init.freeze_respawn_enabled) if (nm_r_init and "freeze_respawn_enabled" in nm_r_init) else GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT
	chk_freeze_respawn.toggled.connect(func(_on: bool): _push_freeze_lobby_settings())
	fr_row3.add_child(chk_freeze_respawn)

	spin_freeze_respawn_sec = SpinBox.new()
	spin_freeze_respawn_sec.name = "SpinFreezeRespawnSec"
	spin_freeze_respawn_sec.min_value = GameRules.FREEZE_RESPAWN_SEC_MIN
	spin_freeze_respawn_sec.max_value = GameRules.FREEZE_RESPAWN_SEC_MAX
	spin_freeze_respawn_sec.step = 1
	spin_freeze_respawn_sec.rounded = true
	spin_freeze_respawn_sec.suffix = tr(" s")
	spin_freeze_respawn_sec.custom_minimum_size = Vector2(106, 36)
	spin_freeze_respawn_sec.value = float(nm_r_init.freeze_respawn_sec) if (nm_r_init and "freeze_respawn_sec" in nm_r_init) else GameRules.FREEZE_RESPAWN_SEC_DEFAULT
	spin_freeze_respawn_sec.editable = chk_freeze_respawn.button_pressed
	spin_freeze_respawn_sec.value_changed.connect(func(_v: float): _push_freeze_lobby_settings())
	fr_row3.add_child(spin_freeze_respawn_sec)

	# Хитбокс касания
	hitbox_widget = HitboxPreviewWidgetScript.new()
	hitbox_widget.name = "HitboxPreviewWidget"
	var init_net_touch: float = float(nm_r_init.player_touch_radius) if (nm_r_init and "player_touch_radius" in nm_r_init) else GameRules.PLAYER_TOUCH_RADIUS_DEFAULT
	hitbox_widget.setup(init_net_touch, true)
	hitbox_widget.radius_changed.connect(func(val: float):
		var nm_hb = get_node_or_null("/root/NetworkManager")
		if nm_hb and nm_hb.is_host and nm_hb.has_method("set_lobby_player_touch_radius"):
			nm_hb.set_lobby_player_touch_radius(val)
	)
	settings_vbox.add_child(hitbox_widget)

	# Карточка чата
	var chat_panel := PanelContainer.new()
	chat_panel.theme_type_variation = &"PanelCard"
	chat_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_panel.size_flags_stretch_ratio = 0.70
	chat_panel.custom_minimum_size = Vector2(0, 150)
	chat_panel.clip_contents = true
	_duel_left_chat_slot.add_child(chat_panel)
	_chat_panel = chat_panel

	var chat_vb := VBoxContainer.new()
	chat_vb.add_theme_constant_override("separation", UI.SPACE_8)
	chat_panel.add_child(chat_vb)

	var chat_hdr := Label.new()
	chat_hdr.text = tr("LOBBY CHAT")
	chat_hdr.theme_type_variation = &"LabelHudCaption"
	chat_vb.add_child(chat_hdr)

	chat_box = RichTextLabel.new()
	chat_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_box.scroll_following = true
	chat_box.bbcode_enabled = true
	chat_box.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	chat_box.add_theme_font_size_override("normal_font_size", 15)
	chat_vb.add_child(chat_box)

	var chat_input_hb := HBoxContainer.new()
	chat_input_hb.add_theme_constant_override("separation", UI.SPACE_8)
	chat_vb.add_child(chat_input_hb)

	chat_input = LineEdit.new()
	chat_input.placeholder_text = tr("Write a message...")
	chat_input.max_length = 200
	chat_input.custom_minimum_size = Vector2(0, UI.INPUT_H)
	chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_input.text_submitted.connect(_on_chat_submitted)
	chat_input_hb.add_child(chat_input)

	var btn_send := MenuButtonScene.instantiate() as AcidMenuButton
	btn_send.text = "➤"
	btn_send.tooltip_text = tr("Send")
	btn_send.variant = AcidMenuButton.VariantKind.ICON
	btn_send.size_flags_horizontal = Control.SIZE_SHRINK_END
	btn_send.pressed.connect(func(): _on_chat_submitted(chat_input.text))
	chat_input_hb.add_child(btn_send)
	btn_send.custom_minimum_size = Vector2(UI.INPUT_H, UI.INPUT_H)

	_confirm_kick = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	_confirm_kick.theme = UITheme
	_confirm_kick.z_index = 25
	_confirm_kick.confirmed.connect(_on_kick_confirmed)
	add_child(_confirm_kick)

	visibility_changed.connect(func():
		if visible:
			_populate_maps()
			update_lobby_view()
			_play_open_fade()
	)


func _build_team_card(title: String, color: Color) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var fill_col := Color(color.r * 0.08 + 0.05, color.g * 0.08 + 0.05, color.b * 0.08 + 0.06, 0.94)
	panel.add_theme_stylebox_override("panel", _make_chamfer_style(fill_col, color, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 16.0, 14.0))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var top_stripe := ColorRect.new()
	top_stripe.custom_minimum_size = Vector2(0, 3)
	top_stripe.color = color
	vb.add_child(top_stripe)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 8)
	vb.add_child(hdr_hb)

	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", color)
	hdr_hb.add_child(lbl)

	var count_pill := PanelContainer.new()
	count_pill.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, color, 1.0, UI.CUT_XS, ChamferStyleBox.CornerMask.ALL, false, 8.0, 2.0))
	hdr_hb.add_child(count_pill)

	var count_lbl := Label.new()
	count_lbl.text = "0 / 5"
	count_lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	count_lbl.add_theme_font_size_override("font_size", 14)
	count_lbl.add_theme_color_override("font_color", color)
	count_pill.add_child(count_lbl)

	var slots_scroll := ScrollContainer.new()
	slots_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(slots_scroll)

	var slots_vb := VBoxContainer.new()
	slots_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_vb.add_theme_constant_override("separation", 8)
	slots_scroll.add_child(slots_vb)

	var btn_join := MenuButtonScene.instantiate() as AcidMenuButton
	btn_join.text = tr("→ JOIN TEAM")
	btn_join.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_join.custom_minimum_size = Vector2(0, 48)
	vb.add_child(btn_join)

	return {"panel": panel, "slots": slots_vb, "btn_join": btn_join, "count_lbl": count_lbl, "title_lbl": lbl}


func _build_duel_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, Color(1.0, 0.62, 0.22), 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 22.0, 18.0))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var top_stripe := ColorRect.new()
	top_stripe.custom_minimum_size = Vector2(0, 3)
	top_stripe.color = Color(1.0, 0.62, 0.22)
	vb.add_child(top_stripe)

	var lbl := Label.new()
	_duel_card_title_lbl = lbl
	lbl.text = tr("DUEL PLAYERS // 1V1")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30))
	vb.add_child(lbl)

	var sub := Label.new()
	_duel_card_sub_lbl = sub
	sub.text = tr("Roles (Prey / Hunter) are assigned randomly at match start")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(sub)

	var slots_scroll := ScrollContainer.new()
	slots_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(slots_scroll)

	duel_slots_container = VBoxContainer.new()
	duel_slots_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	duel_slots_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	duel_slots_container.alignment = BoxContainer.ALIGNMENT_CENTER
	duel_slots_container.add_theme_constant_override("separation", 10)
	slots_scroll.add_child(duel_slots_container)
	return panel


func _connect_network_signals() -> void:
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	nm.lobby_updated.connect(_on_lobby_updated)
	nm.chat_message.connect(_on_chat_received)
	if nm.has_signal("player_cards_updated"):
		nm.player_cards_updated.connect(_on_player_cards_updated)
	if nm.has_signal("pings_updated"):
		nm.pings_updated.connect(_on_pings_updated)
	if nm.has_signal("avatars_updated"):
		nm.avatars_updated.connect(_on_avatars_updated)
	if nm.has_signal("freeze_lobby_settings_changed"):
		nm.freeze_lobby_settings_changed.connect(func(): update_lobby_view())
	var ss: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss != null and ss.has_signal("avatar_settings_changed"):
		if not ss.avatar_settings_changed.is_connected(_on_avatar_settings_changed):
			ss.avatar_settings_changed.connect(_on_avatar_settings_changed)
	if nm.has_signal("connection_succeeded"):
		nm.connection_succeeded.connect(func() -> void:
			if chat_box:
				chat_box.clear()
		)
	if nm.has_signal("server_disconnected"):
		nm.server_disconnected.connect(func() -> void:
			if chat_box:
				chat_box.clear()
		)


func _on_player_cards_updated(_cards: Dictionary) -> void:
	update_lobby_view()
func _on_lobby_updated(_p_dict: Dictionary) -> void:
	update_lobby_view()


func _on_pings_updated(_pings: Dictionary) -> void:
	if not is_inside_tree() or not visible:
		return
	_refresh_ping_labels()


func _on_avatars_updated(_avatars: Dictionary) -> void:
	if not is_inside_tree() or not visible:
		return
	_refresh_avatar_widgets()


func _on_avatar_settings_changed() -> void:
	if not is_inside_tree() or not visible:
		return
	_refresh_avatar_widgets()


func _on_chat_received(sender: String, text: String) -> void:
	if chat_box:
		chat_box.append_text("[color=#88bbff]%s:[/color] %s\n" % [sender, text])
	if not is_visible_in_tree():
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and str(nm.my_player_name) == sender:
		return
	var ss = get_node_or_null("/root/SettingsService")
	if ss and "lobby_chat_sound_enabled" in ss and not bool(ss.lobby_chat_sound_enabled):
		return
	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("play_sfx_2d"):
		sfx.play_sfx_2d("lobby_chat_ping")


func _on_chat_submitted(text: String) -> void:
	var clean = text.strip_edges()
	if clean.is_empty():
		return
	if clean.length() > 200:
		clean = clean.substr(0, 200)
	if chat_input:
		chat_input.clear()
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		nm.send_chat_message(clean)


func update_lobby_view() -> void:
	if not is_inside_tree() or not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")

	var is_duel := GameRules.is_duel()
	var is_free_flight := GameRules.is_free_flight()
	var is_freeze_tag := GameRules.is_freeze_tag()
	var is_football := GameRules.is_football()
	var is_serious: bool = false if is_free_flight else (bool(nm.is_serious_match) if ("is_serious_match" in nm) else false)

	if _mode_badge_icon:
		if is_freeze_tag:
			_mode_badge_icon.texture = UIIcons.get_map_mode_badge_texture("freeze")
		elif is_free_flight:
			_mode_badge_icon.texture = UIIcons.get_icon("globe")
		else:
			_mode_badge_icon.texture = UIIcons.get_mode_badge_texture(is_duel)

	if _lbl_lobby_title:
		var r_title: String = str(nm.get("current_room_title")).strip_edges() if ("current_room_title" in nm) else ""
		if r_title.is_empty():
			if is_free_flight:
				_lbl_lobby_title.text = tr("LOBBY // FREE FLIGHT")
			elif is_freeze_tag:
				_lbl_lobby_title.text = tr("LOBBY // FREEZE TAG")
			elif is_duel:
				_lbl_lobby_title.text = tr("LOBBY // 1V1 DUEL")
			else:
				_lbl_lobby_title.text = tr("LOBBY // FPV FOOTBALL")
		else:
			_lbl_lobby_title.text = r_title.to_upper()

	var ser_state: int = 1 if is_serious else 0
	if _serious_badge_panel and _lbl_serious_badge and _serious_badge_cached_state != ser_state:
		_serious_badge_cached_state = ser_state
		_serious_badge_panel.add_theme_stylebox_override("panel", _badge_style_serious if is_serious else _badge_style_casual)
		_lbl_serious_badge.text = tr("SERIOUS MATCH") if is_serious else tr("CASUAL MATCH")
		_lbl_serious_badge.add_theme_color_override("font_color", Color(1.0, 0.55, 0.35) if is_serious else Color(0.55, 0.88, 1.0))

	# Пилл кода комнаты или LAN IP
	var r_code: String = str(nm.get("current_room_code")) if ("current_room_code" in nm) else ""
	var r_pub: bool = bool(nm.get("current_room_is_public")) if ("current_room_is_public" in nm) else true
	var has_room_code := not r_code.is_empty()
	if _code_pill_panel:
		_code_pill_panel.visible = has_room_code
	if _code_pill_icon:
		_code_pill_icon.texture = UIIcons.get_icon("globe" if r_pub else "lock")
	if lbl_room_code:
		lbl_room_code.visible = has_room_code
		lbl_room_code.text = (tr("Public • %s") if r_pub else tr("Private • %s")) % r_code
	if btn_copy_code:
		btn_copy_code.visible = has_room_code
	if _ip_pill_panel:
		_ip_pill_panel.visible = not has_room_code and nm.is_host
	if lbl_host_ip:
		lbl_host_ip.visible = not has_room_code and nm.is_host
	if _btn_copy_ip:
		_btn_copy_ip.visible = not has_room_code and nm.is_host

	var start_block_reason: String = ""
	if nm.is_host:
		var opt_map_host = find_child("OptLobbyMap", true, false)
		var need_populate_maps: bool = (
			not _last_populated_was_host
			or _last_populated_play_mode != int(GameRules.play_mode)
			or _map_paths.is_empty()
			or (opt_map_host is OptionButton and (opt_map_host as OptionButton).item_count == 0)
			or (is_duel and not nm.current_map_path.ends_with(".obimap"))
		)
		if need_populate_maps:
			_populate_maps()
		var ip_str = nm.get_best_vpn_ip()
		var type_label = "Radmin VPN" if ip_str.begins_with("26.") else ("ZeroTier" if ip_str.begins_with("10.") else "LAN")
		if lbl_host_ip:
			lbl_host_ip.text = "IP (%s): %s" % [type_label, ip_str]
		if lbl_status:
			if is_free_flight:
				lbl_status.text = tr("You are HOST • Free Flight (friends can join anytime)")
			elif is_freeze_tag:
				lbl_status.text = tr("You are HOST • Freeze Tag (Blue = Hunters in Round 1)")
			elif is_duel:
				lbl_status.text = tr("You are HOST • 1v1 Duel (random roles)")
			else:
				lbl_status.text = tr("You are the room HOST")
		var can_start: bool = nm.can_start_game()
		if not can_start:
			if nm.players.is_empty():
				start_block_reason = tr("No players in the room")
			elif is_free_flight and nm.players.size() > nm.MAX_PLAYERS:
				start_block_reason = tr("Maximum %d players") % nm.MAX_PLAYERS
			elif is_duel and nm.players.size() > 2:
				start_block_reason = tr("Duel supports at most 2 players")
			elif is_duel and not nm.current_map_path.ends_with(".obimap"):
				start_block_reason = tr("Select a Duel map")
			else:
				for pid in nm.players:
					var p = nm.players[pid]
					if not p.is_ready:
						start_block_reason = tr("Waiting for all players to be ready")
						break
					if (is_football or is_freeze_tag) and p.team != "blue" and p.team != "orange":
						start_block_reason = tr("Not all players have selected a team")
						break
		if btn_start_game:
			btn_start_game.visible = true
			btn_start_game.disabled = not can_start
			btn_start_game.tooltip_text = start_block_reason
			if can_start and not _was_can_start:
				_pulse_control_once(btn_start_game, "start")
		_was_can_start = can_start
	else:
		_last_populated_was_host = false
		_was_can_start = false
		if lbl_host_ip:
			lbl_host_ip.text = tr("Connected to host")
		if lbl_status:
			if is_free_flight:
				lbl_status.text = tr("You are CLIENT • Free Flight")
			elif is_freeze_tag:
				lbl_status.text = tr("You are CLIENT • Freeze Tag (role-switching rounds)")
			elif is_duel:
				lbl_status.text = tr("You are CLIENT • 1v1 Duel (random roles)")
			else:
				lbl_status.text = tr("You are a room CLIENT")
		if btn_start_game:
			btn_start_game.visible = false

	if _lbl_host_controls_badge:
		_lbl_host_controls_badge.text = tr("CONTROLS") if nm.is_host else tr("HOST CONTROLS")

	var opt_mode = find_child("OptLobbyMode", true, false)
	if opt_mode is OptionButton:
		opt_mode.visible = true
		opt_mode.disabled = not nm.is_host
		opt_mode.selected = 5 if is_freeze_tag else (4 if is_free_flight else (0 if is_duel else clampi(1 + int(GameRules.current_mode), 1, 3)))

	if _opt_match_type:
		var serious_allowed: bool = GameRules.is_serious_allowed_for_mode()
		_opt_match_type.disabled = not nm.is_host or nm.is_game_started or (not serious_allowed)
		_opt_match_type.select(0 if not serious_allowed else (1 if is_serious else 0))
		_opt_match_type.tooltip_text = tr("Only Casual mode is available for Free Flight") if not serious_allowed else tr("Casual — leave freely, bots allowed.\nSerious — leaving mid-match = Leave loss, no bots.")

	var opt_map_v = find_child("OptLobbyMap", true, false)
	if opt_map_v is OptionButton:
		opt_map_v.disabled = not nm.is_host
		if not nm.is_host:
			opt_map_v.clear()
			opt_map_v.add_item(tr("Standard Arena") if str(nm.current_map_name) == "Стандартная арена" else nm.current_map_name)
			_update_lobby_map_security()

	if _duration_row:
		_duration_row.visible = (not is_free_flight) and (not is_freeze_tag)
	if spin_duel_duration:
		spin_duel_duration.visible = (not is_free_flight) and (not is_freeze_tag)
		spin_duel_duration.editable = nm.is_host and not (chk_duel_infinite and chk_duel_infinite.button_pressed)
		if nm.lobby_match_duration > 0.0:
			spin_duel_duration.set_value_no_signal(clampi(int(round(nm.lobby_match_duration / 60.0)), 1, 60))
	if chk_duel_infinite:
		chk_duel_infinite.visible = (not is_free_flight) and (not is_freeze_tag)
		chk_duel_infinite.disabled = not nm.is_host
		chk_duel_infinite.set_pressed_no_signal(nm.lobby_match_duration <= 0.0)

	if _duel_rules_box:
		_duel_rules_box.visible = is_duel
	if chk_duel_explode_on_touch:
		chk_duel_explode_on_touch.visible = is_duel
		chk_duel_explode_on_touch.disabled = not nm.is_host
		chk_duel_explode_on_touch.set_pressed_no_signal(nm.duel_explode_on_touch if ("duel_explode_on_touch" in nm) else true)
	if spin_duel_zone_radius:
		spin_duel_zone_radius.visible = false
	if duel_fatigue_row:
		duel_fatigue_row.visible = is_duel
	var cur_fatigue_max_pct: int = GameRules.clamp_duel_slowdown_max_pct(int(nm.duel_slowdown_max_pct)) if ("duel_slowdown_max_pct" in nm) else GameRules.DUEL_SLOWDOWN_MAX_PCT_DEFAULT
	var cur_fatigue_ramp_sec: int = GameRules.clamp_duel_slowdown_ramp_sec(int(nm.duel_slowdown_ramp_sec)) if ("duel_slowdown_ramp_sec" in nm) else GameRules.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT
	if spin_duel_fatigue_max_pct:
		spin_duel_fatigue_max_pct.editable = nm.is_host
		spin_duel_fatigue_max_pct.set_value_no_signal(cur_fatigue_max_pct)
	if spin_duel_fatigue_ramp_sec:
		spin_duel_fatigue_ramp_sec.editable = nm.is_host and (cur_fatigue_max_pct > 0)
		spin_duel_fatigue_ramp_sec.set_value_no_signal(cur_fatigue_ramp_sec)
	if lbl_duel_fatigue_hint:
		lbl_duel_fatigue_hint.text = tr("0% — disabled") if cur_fatigue_max_pct <= 0 else tr("Recovers 5%/s after 3s rest")
	var cur_respawn_sec: int = GameRules.clamp_duel_respawn_delay(int(nm.duel_respawn_delay_sec)) if ("duel_respawn_delay_sec" in nm) else GameRules.DUEL_RESPAWN_DELAY_DEFAULT
	if lbl_duel_respawn:
		lbl_duel_respawn.visible = is_duel
	if spin_duel_respawn_delay:
		spin_duel_respawn_delay.visible = is_duel
		spin_duel_respawn_delay.editable = nm.is_host
		spin_duel_respawn_delay.set_value_no_signal(cur_respawn_sec)

	if _football_rules_box:
		_football_rules_box.visible = is_football or is_freeze_tag
	if chk_bots:
		chk_bots.visible = is_football or is_freeze_tag
		chk_bots.disabled = (not nm.is_host) or is_serious
		chk_bots.set_pressed_no_signal(false if is_serious else (nm.bots_enabled if ("bots_enabled" in nm) else false))
		chk_bots.tooltip_text = tr("Bots are disabled in Serious matches") if is_serious else tr("Fill empty slots with bots")
	if chk_exploding_ball:
		chk_exploding_ball.visible = is_football
		chk_exploding_ball.disabled = not nm.is_host
		chk_exploding_ball.set_pressed_no_signal(nm.exploding_ball_enabled if ("exploding_ball_enabled" in nm) else false)
	if chk_knockout_ball:
		chk_knockout_ball.visible = is_football
		chk_knockout_ball.disabled = not nm.is_host
		var knock_on: bool = nm.knockout_ball_enabled if ("knockout_ball_enabled" in nm) else true
		chk_knockout_ball.set_pressed_no_signal(not knock_on)
	if _goal_mode_box:
		_goal_mode_box.visible = is_football
	if opt_goal_mode:
		opt_goal_mode.disabled = not nm.is_host
		var gm_val: int = clampi(int(nm.goal_scoring_mode), 0, 2) if ("goal_scoring_mode" in nm) else 0
		opt_goal_mode.select(gm_val)
	var ab_val: int = GameRules.clamp_anti_bus_mode(int(nm.anti_bus_mode)) if ("anti_bus_mode" in nm) else 0
	if _anti_bus_box:
		_anti_bus_box.visible = is_football
	if opt_anti_bus_mode:
		opt_anti_bus_mode.disabled = not nm.is_host
		opt_anti_bus_mode.select(ab_val)
		opt_anti_bus_mode.tooltip_text = "%s:\n%s" % [GameRules.get_anti_bus_mode_title(ab_val), GameRules.get_anti_bus_mode_desc(ab_val)]
	if _free_flight_rules_box:
		_free_flight_rules_box.visible = is_free_flight
	if chk_free_flight_god_mode:
		chk_free_flight_god_mode.visible = is_free_flight
		chk_free_flight_god_mode.disabled = not nm.is_host
		chk_free_flight_god_mode.set_pressed_no_signal(bool(nm.free_flight_god_mode) if ("free_flight_god_mode" in nm) else true)
	if _freeze_tag_rules_box:
		_freeze_tag_rules_box.visible = is_freeze_tag
	var cur_fr_rounds: int = int(nm.freeze_rounds) if ("freeze_rounds" in nm) else GameRules.FREEZE_ROUNDS_DEFAULT
	var cur_fr_rsec: float = float(nm.freeze_round_time_sec) if ("freeze_round_time_sec" in nm) else GameRules.FREEZE_ROUND_TIME_DEFAULT
	var cur_fr_uf: float = float(nm.freeze_unfreeze_sec) if ("freeze_unfreeze_sec" in nm) else GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
	var cur_fr_resp_en: bool = bool(nm.freeze_respawn_enabled) if ("freeze_respawn_enabled" in nm) else GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT
	var cur_fr_resp_sec: float = float(nm.freeze_respawn_sec) if ("freeze_respawn_sec" in nm) else GameRules.FREEZE_RESPAWN_SEC_DEFAULT
	if spin_freeze_rounds:
		spin_freeze_rounds.editable = nm.is_host
		spin_freeze_rounds.set_value_no_signal(cur_fr_rounds)
	if spin_freeze_round_sec:
		spin_freeze_round_sec.editable = nm.is_host
		spin_freeze_round_sec.set_value_no_signal(cur_fr_rsec)
	if spin_freeze_unfreeze_sec:
		spin_freeze_unfreeze_sec.editable = nm.is_host
		spin_freeze_unfreeze_sec.set_value_no_signal(cur_fr_uf)
	if chk_freeze_respawn:
		chk_freeze_respawn.disabled = not nm.is_host
		chk_freeze_respawn.set_pressed_no_signal(cur_fr_resp_en)
	if spin_freeze_respawn_sec:
		spin_freeze_respawn_sec.editable = nm.is_host and cur_fr_resp_en
		spin_freeze_respawn_sec.set_value_no_signal(cur_fr_resp_sec)
	if hitbox_widget:
		hitbox_widget.visible = not is_free_flight
		hitbox_widget.set_editable(nm.is_host)
		var cur_touch_r: float = float(nm.player_touch_radius) if ("player_touch_radius" in nm) else GameRules.PLAYER_TOUCH_RADIUS_DEFAULT
		hitbox_widget.set_radius_no_signal(cur_touch_r)

	var total_count: int = nm.players.size()
	var ready_count: int = 0
	var blue_count: int = 0
	var orange_count: int = 0
	for pid in nm.players:
		var pl = nm.players[pid]
		if pl.is_ready:
			ready_count += 1
		if str(pl.team) == "blue":
			blue_count += 1
		elif str(pl.team) == "orange":
			orange_count += 1

	var max_team_size: int = 1 if is_duel else (nm.MAX_PER_TEAM if is_freeze_tag else int(GameRules.get_mode_cfg(GameRules.current_mode).get("team_size", 5)))
	var max_players: int = nm.MAX_PLAYERS if (is_free_flight or is_freeze_tag) else (max_team_size * 2)
	if lbl_player_count:
		lbl_player_count.text = tr("Players: %d/%d") % [total_count, max_players]
	if _lbl_blue_count:
		_lbl_blue_count.text = "%d / %d" % [blue_count, max_team_size]
	if _lbl_orange_count:
		_lbl_orange_count.text = "%d / %d" % [orange_count, max_team_size]
	_refresh_afk_ui()

	# Локальный игрок и кнопки действий
	var my_info = nm.get_local_player_info()
	var my_team: String = my_info.team if my_info else "blue"
	is_local_ready = my_info.is_ready if my_info else false

	if btn_ready_toggle:
		var ready_btn := btn_ready_toggle as AcidMenuButton
		if is_local_ready:
			btn_ready_toggle.text = tr("✕ NOT READY")
			if ready_btn:
				ready_btn.variant = AcidMenuButton.VariantKind.SECONDARY
			btn_ready_toggle.add_theme_color_override("font_color", Color(1.0, 0.48, 0.42))
		else:
			btn_ready_toggle.text = tr("✓ READY")
			if ready_btn:
				ready_btn.variant = AcidMenuButton.VariantKind.SECONDARY if nm.is_host else AcidMenuButton.VariantKind.PRIMARY
			if nm.is_host:
				btn_ready_toggle.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			else:
				btn_ready_toggle.remove_theme_color_override("font_color")
		if is_local_ready != _last_ready_state:
			_last_ready_state = is_local_ready
			_pulse_control_once(btn_ready_toggle, "ready")

	if _lbl_start_hint:
		if not start_block_reason.is_empty():
			_lbl_start_hint.text = start_block_reason
			_lbl_start_hint.add_theme_color_override("font_color", Color(1.0, 0.68, 0.30))
		else:
			_lbl_start_hint.text = tr("Ready: %d / %d") % [ready_count, total_count]
			_lbl_start_hint.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if (total_count > 0 and ready_count == total_count) else UI.TEXT_SECONDARY)

	if btn_join_blue:
		btn_join_blue.disabled = (my_team == "blue")
		btn_join_blue.text = tr("✓ YOU ARE HERE") if (my_team == "blue") else tr("→ JOIN TEAM")
	if btn_join_orange:
		btn_join_orange.disabled = (my_team == "orange")
		btn_join_orange.text = tr("✓ YOU ARE HERE") if (my_team == "orange") else tr("→ JOIN TEAM")

	if teams_split_hbox:
		teams_split_hbox.visible = is_football or is_freeze_tag
	if _blue_card_title_lbl:
		_blue_card_title_lbl.text = tr("BLUE • HUNTERS (Round 1)") if is_freeze_tag else tr("BLUE TEAM")
	if _orange_card_title_lbl:
		_orange_card_title_lbl.text = tr("ORANGE • RUNNERS (Round 1)") if is_freeze_tag else tr("ORANGE TEAM")
	if duel_players_card:
		duel_players_card.visible = is_duel or is_free_flight
	if _duel_card_title_lbl:
		_duel_card_title_lbl.text = tr("PLAYERS // FREE FLIGHT (UP TO 8)") if is_free_flight else tr("DUEL PLAYERS // 1V1")
	if _duel_card_sub_lbl:
		_duel_card_sub_lbl.text = tr("Friends can join the room even after flight starts") if is_free_flight else tr("Roles (Prey / Hunter) are assigned randomly at match start")
	if btn_random_team:
		btn_random_team.visible = is_football or is_freeze_tag

	_ping_labels.clear()
	_avatar_widgets.clear()
	if is_free_flight:
		_populate_free_flight_slots(duel_slots_container, nm.players)
	elif is_duel:
		_populate_duel_slots(duel_slots_container, nm.players)
	else:
		_populate_team_slots(blue_slots_container, "blue", nm.players)
		_populate_team_slots(orange_slots_container, "orange", nm.players)


func _attach_slot_hover(slot_p: PanelContainer) -> void:
	slot_p.mouse_filter = Control.MOUSE_FILTER_PASS
	slot_p.mouse_entered.connect(func():
		if is_instance_valid(slot_p) and _slot_style_hover != null:
			slot_p.add_theme_stylebox_override("panel", _slot_style_hover)
	)
	slot_p.mouse_exited.connect(func():
		if is_instance_valid(slot_p) and _slot_style_other != null:
			slot_p.add_theme_stylebox_override("panel", _slot_style_other)
	)


func _make_ready_badge(is_ready: bool, compact: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var fill := Color(0.11, 0.17, 0.10) if is_ready else UI.BG_MAIN
	var brd := UI.ACCENT_PRIMARY if is_ready else UI.BORDER_DEFAULT
	p.add_theme_stylebox_override("panel", _make_chamfer_style(fill, brd, 1.0, UI.CUT_XS, ChamferStyleBox.CornerMask.ALL, false, 8.0, 2.0))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lbl := Label.new()
	lbl.text = tr("✓ READY") if is_ready else (tr("Not ready") if not compact else tr("Waiting"))
	lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
	lbl.add_theme_font_size_override("font_size", 12 if compact else 13)
	lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if is_ready else UI.TEXT_SECONDARY)
	p.add_child(lbl)
	return p


func _populate_duel_slots(container: VBoxContainer, players_dict: Dictionary) -> void:
	if not container:
		return
	_ensure_cached_styles()
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()

	var duel_players: Array = []
	for pid in players_dict:
		duel_players.append(players_dict[pid])

	var my_id := 1
	if has_node("/root/NetworkManager"):
		my_id = get_node("/root/NetworkManager").my_peer_id

	for i in range(2):
		if i == 1:
			var vs_hb := HBoxContainer.new()
			vs_hb.add_theme_constant_override("separation", 12)
			container.add_child(vs_hb)
			var l_sep := HSeparator.new()
			l_sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vs_hb.add_child(l_sep)
			var vs_lbl := Label.new()
			vs_lbl.text = "VS"
			vs_lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
			vs_lbl.add_theme_font_size_override("font_size", 16)
			vs_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30))
			vs_hb.add_child(vs_lbl)
			var r_sep := HSeparator.new()
			r_sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vs_hb.add_child(r_sep)

		var slot_p := PanelContainer.new()
		slot_p.custom_minimum_size = Vector2(0, 62)

		if i < duel_players.size():
			var p = duel_players[i]
			var is_me: bool = (p.peer_id == my_id)
			slot_p.add_theme_stylebox_override("panel", _slot_style_self if is_me else _slot_style_other)
			if not is_me:
				_attach_slot_hover(slot_p)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			slot_p.add_child(hb)

			var idx_lbl := Label.new()
			idx_lbl.text = "%d." % (i + 1)
			idx_lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
			idx_lbl.add_theme_font_size_override("font_size", 16)
			idx_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			hb.add_child(idx_lbl)

			hb.add_child(_create_slot_avatar_widget(p, 38))
			_add_player_name_and_badges(hb, p, is_me)
			if p.is_host:
				hb.add_child(UIIcons.make_icon_rect("crown", 16, Color(1.0, 0.85, 0.25)))

			hb.add_child(_create_slot_ping_label(p))
			hb.add_child(_make_ready_badge(p.is_ready, false))
			_maybe_add_kick_btn(hb, p)
		else:
			slot_p.add_theme_stylebox_override("panel", _slot_style_empty)

			var empty_hb := HBoxContainer.new()
			empty_hb.add_theme_constant_override("separation", 10)
			slot_p.add_child(empty_hb)

			var empty_ic := UIIcons.make_icon_rect("user", 18, UI.TEXT_DISABLED)
			empty_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			empty_hb.add_child(empty_ic)

			var empty_lbl := Label.new()
			empty_lbl.text = tr("%d. Waiting for opponent...") % (i + 1)
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty_lbl.add_theme_color_override("font_color", UI.TEXT_DISABLED)
			empty_lbl.add_theme_font_size_override("font_size", 15)
			empty_hb.add_child(empty_lbl)

		container.add_child(slot_p)


func _populate_free_flight_slots(container: VBoxContainer, players_dict: Dictionary) -> void:
	if not container:
		return
	_ensure_cached_styles()
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()

	var ff_players: Array = []
	for pid in players_dict:
		ff_players.append(players_dict[pid])

	var my_id := 1
	var max_p: int = 8
	if has_node("/root/NetworkManager"):
		var nm_ff = get_node("/root/NetworkManager")
		my_id = nm_ff.my_peer_id
		max_p = nm_ff.MAX_PLAYERS

	for i in range(max_p):
		var slot_p := PanelContainer.new()
		slot_p.custom_minimum_size = Vector2(0, 48)

		if i < ff_players.size():
			var p = ff_players[i]
			var is_me: bool = (p.peer_id == my_id)
			slot_p.add_theme_stylebox_override("panel", _slot_style_self if is_me else _slot_style_other)
			if not is_me:
				_attach_slot_hover(slot_p)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			slot_p.add_child(hb)

			var idx_lbl := Label.new()
			idx_lbl.text = "%d." % (i + 1)
			idx_lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
			idx_lbl.add_theme_font_size_override("font_size", 15)
			idx_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			hb.add_child(idx_lbl)

			hb.add_child(_create_slot_avatar_widget(p, 32))
			_add_player_name_and_badges(hb, p, is_me)
			if p.is_host:
				hb.add_child(UIIcons.make_icon_rect("crown", 16, Color(1.0, 0.85, 0.25)))

			hb.add_child(_create_slot_ping_label(p))
			hb.add_child(_make_ready_badge(p.is_ready, true))
			_maybe_add_kick_btn(hb, p)
		else:
			slot_p.add_theme_stylebox_override("panel", _slot_style_empty)

			var empty_hb := HBoxContainer.new()
			empty_hb.add_theme_constant_override("separation", 10)
			slot_p.add_child(empty_hb)

			var empty_ic := UIIcons.make_icon_rect("user", 16, UI.TEXT_DISABLED)
			empty_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			empty_hb.add_child(empty_ic)

			var empty_lbl := Label.new()
			empty_lbl.text = tr("%d. Open slot") % (i + 1)
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty_lbl.add_theme_color_override("font_color", UI.TEXT_DISABLED)
			empty_lbl.add_theme_font_size_override("font_size", 14)
			empty_hb.add_child(empty_lbl)

		container.add_child(slot_p)


func _populate_team_slots(container: VBoxContainer, team_name: String, players_dict: Dictionary) -> void:
	if not container:
		return
	_ensure_cached_styles()
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()

	var team_players: Array = []
	for pid in players_dict:
		var p = players_dict[pid]
		if p.team == team_name:
			team_players.append(p)

	var my_id := 1
	if has_node("/root/NetworkManager"):
		my_id = get_node("/root/NetworkManager").my_peer_id

	var max_team_size: int = int(GameRules.get_mode_cfg(GameRules.current_mode).get("team_size", 5))
	for i in range(max_team_size):
		var slot_p := PanelContainer.new()
		slot_p.custom_minimum_size = Vector2(0, 52)

		if i < team_players.size():
			var p = team_players[i]
			var is_me: bool = (p.peer_id == my_id)
			slot_p.add_theme_stylebox_override("panel", _slot_style_self if is_me else _slot_style_other)
			if not is_me:
				_attach_slot_hover(slot_p)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 8)
			slot_p.add_child(hb)

			var idx_lbl := Label.new()
			idx_lbl.text = "%d." % (i + 1)
			idx_lbl.add_theme_font_override("font", _FONT_LOBBY_BOLD)
			idx_lbl.add_theme_font_size_override("font_size", 14)
			idx_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			hb.add_child(idx_lbl)

			hb.add_child(_create_slot_avatar_widget(p, 32))

			if p.is_bot:
				var name_lbl := Label.new()
				name_lbl.text = p.player_name
				name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				name_lbl.clip_text = true
				name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				name_lbl.add_theme_font_size_override("font_size", 15)
				name_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
				hb.add_child(name_lbl)
			else:
				_add_player_name_and_badges(hb, p, is_me)
			if p.is_host:
				hb.add_child(UIIcons.make_icon_rect("crown", 15, Color(1.0, 0.85, 0.25)))
			if p.is_bot:
				hb.add_child(UIIcons.make_icon_rect("bot", 15, UI.TEXT_SECONDARY))

			hb.add_child(_create_slot_ping_label(p))
			hb.add_child(_make_ready_badge(p.is_ready, true))
			_maybe_add_kick_btn(hb, p)
		else:
			slot_p.add_theme_stylebox_override("panel", _slot_style_empty)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 8)
			slot_p.add_child(hb)

			var empty_lbl := Label.new()
			empty_lbl.text = tr("%d. Open slot") % (i + 1)
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty_lbl.add_theme_color_override("font_color", UI.TEXT_DISABLED)
			empty_lbl.add_theme_font_size_override("font_size", 14)
			hb.add_child(empty_lbl)

		container.add_child(slot_p)


func _populate_maps() -> void:
	var opt_map = find_child("OptLobbyMap", true, false)
	if not (opt_map is OptionButton):
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and not nm.is_host:
		return
	opt_map.clear()
	var is_duel := GameRules.is_duel()
	var is_free_flight := GameRules.is_free_flight()
	var is_freeze_tag := GameRules.is_freeze_tag()
	if is_free_flight or is_freeze_tag:
		var prev_ff: String = "" if (nm == null or str(nm.current_map_path).is_empty() or str(nm.current_map_path) == GameRules.MAP_PATH) else str(nm.current_map_path)
		UIIcons.populate_map_option_button(
			opt_map,
			CustomMapIOScript.list_maps(),
			_map_paths,
			prev_ff,
			true,
			"",
			tr("Standard Arena"),
			[],
			true
		)
		opt_map.disabled = false
		if nm and nm.is_host and nm.current_map_path.ends_with(".obimap") and not nm.current_map_json.is_empty() and not _map_paths.has(nm.current_map_path):
			_map_paths.append(nm.current_map_path)
			opt_map.add_item(nm.current_map_name)
			opt_map.select(_map_paths.size() - 1)
		var cur_ff: int = opt_map.selected
		if nm and nm.is_host and cur_ff >= 0 and cur_ff < _map_paths.size() and _map_paths[cur_ff] != "__SEP__":
			var target_ff: String = GameRules.MAP_PATH if _map_paths[cur_ff] == "" else str(_map_paths[cur_ff])
			if nm.current_map_path != target_ff:
				nm.set_lobby_map(target_ff, "Стандартная арена" if _map_paths[cur_ff] == "" else opt_map.get_item_text(cur_ff))
	elif is_duel:
		var prev_d: String = str(nm.current_map_path) if (nm and not str(nm.current_map_path).is_empty()) else ""
		UIIcons.populate_map_option_button(
			opt_map,
			CustomMapIOScript.list_maps(),
			_map_paths,
			prev_d,
			false,
			"",
			"",
			[CustomMapIOScript.MAP_TYPE_DUEL],
			true
		)
		if nm and nm.is_host and nm.current_map_path.ends_with(".obimap") and not nm.current_map_json.is_empty() and not _map_paths.has(nm.current_map_path):
			_map_paths.append(nm.current_map_path)
			opt_map.add_icon_item(UIIcons.get_map_mode_badge_texture("duel"), nm.current_map_name)
			opt_map.select(_map_paths.size() - 1)
		if _map_paths.is_empty():
			opt_map.add_item(tr("No Duel maps"))
			opt_map.disabled = true
			if nm and nm.is_host and nm.current_map_path != "":
				nm.set_lobby_map("", tr("No maps"))
		else:
			opt_map.disabled = false
			var cur_d: int = opt_map.selected
			if nm and nm.is_host and cur_d >= 0 and cur_d < _map_paths.size() and _map_paths[cur_d] != "__SEP__" and nm.current_map_path != _map_paths[cur_d]:
				nm.set_lobby_map(_map_paths[cur_d], opt_map.get_item_text(cur_d))
	else:
		var prev_fb: String = "" if (nm == null or str(nm.current_map_path).is_empty() or str(nm.current_map_path) == GameRules.MAP_PATH) else str(nm.current_map_path)
		UIIcons.populate_map_option_button(
			opt_map,
			CustomMapIOScript.list_maps(),
			_map_paths,
			prev_fb,
			true,
			"",
			tr("Standard Arena"),
			[CustomMapIOScript.MAP_TYPE_FOOTBALL],
			true
		)
		opt_map.disabled = false
		if nm and nm.is_host and nm.current_map_path.ends_with(".obimap") and not nm.current_map_json.is_empty() and not _map_paths.has(nm.current_map_path):
			_map_paths.append(nm.current_map_path)
			opt_map.add_icon_item(UIIcons.get_map_mode_badge_texture("football"), nm.current_map_name)
			opt_map.select(_map_paths.size() - 1)
		var cur: int = opt_map.selected
		if nm and nm.is_host and cur >= 0 and cur < _map_paths.size() and _map_paths[cur] != "__SEP__":
			var target_p: String = GameRules.MAP_PATH if _map_paths[cur] == "" else str(_map_paths[cur])
			if nm.current_map_path != target_p:
				nm.set_lobby_map(target_p, "Стандартная арена" if _map_paths[cur] == "" else opt_map.get_item_text(cur))
	var popup: PopupMenu = opt_map.get_popup()
	popup.min_size = Vector2i(190, 0)
	_update_lobby_map_security()
	popup.max_size = Vector2i(1000, 280)
	_last_populated_play_mode = int(GameRules.play_mode)
	_last_populated_was_host = true


func _push_freeze_lobby_settings() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm == null or not nm.is_host:
		return
	var rounds_v: int = int(round(spin_freeze_rounds.value)) if spin_freeze_rounds else GameRules.FREEZE_ROUNDS_DEFAULT
	var rsec_v: float = float(spin_freeze_round_sec.value) if spin_freeze_round_sec else GameRules.FREEZE_ROUND_TIME_DEFAULT
	var uf_v: float = float(spin_freeze_unfreeze_sec.value) if spin_freeze_unfreeze_sec else GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
	var resp_en: bool = bool(chk_freeze_respawn.button_pressed) if chk_freeze_respawn else GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT
	var resp_sec: float = float(spin_freeze_respawn_sec.value) if spin_freeze_respawn_sec else GameRules.FREEZE_RESPAWN_SEC_DEFAULT
	if spin_freeze_respawn_sec:
		spin_freeze_respawn_sec.editable = nm.is_host and resp_en
	if nm.has_method("set_lobby_freeze_settings"):
		nm.set_lobby_freeze_settings(rounds_v, rsec_v, uf_v, resp_en, resp_sec)


func _on_lobby_mode_selected(idx: int) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if not nm or not nm.is_host:
		return
	if idx == 0:
		nm.set_lobby_full_mode(int(GameRules.PlayMode.DUEL), int(GameRules.GameMode.MODE_1V1))
	elif idx == 1:
		nm.set_lobby_full_mode(int(GameRules.PlayMode.FOOTBALL), int(GameRules.GameMode.MODE_1V1))
	elif idx == 2:
		nm.set_lobby_full_mode(int(GameRules.PlayMode.FOOTBALL), int(GameRules.GameMode.MODE_2V2))
	elif idx == 3:
		nm.set_lobby_full_mode(int(GameRules.PlayMode.FOOTBALL), int(GameRules.GameMode.MODE_4V4))
	elif idx == 4:
		nm.set_lobby_full_mode(int(GameRules.PlayMode.FREE_FLIGHT), int(GameRules.GameMode.MODE_4V4))
	else:
		nm.set_lobby_full_mode(int(GameRules.PlayMode.FREEZE_TAG), int(GameRules.GameMode.MODE_4V4))
	_populate_maps()
	update_lobby_view()


func _on_match_type_selected(idx: int) -> void:
	if not GameRules.is_serious_allowed_for_mode():
		if _opt_match_type:
			_opt_match_type.select(0)
		update_lobby_view()
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_host and nm.has_method("set_lobby_serious_match"):
		nm.set_lobby_serious_match(idx == 1)
	update_lobby_view()


func _on_lobby_map_selected(idx: int) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if not nm or not nm.is_host or idx < 0 or idx >= _map_paths.size():
		return
	var p: String = _map_paths[idx]
	if p == "__SEP__":
		return
	var opt_map = find_child("OptLobbyMap", true, false)
	nm.set_lobby_map(GameRules.MAP_PATH if p == "" else p, opt_map.get_item_text(idx))
	_update_lobby_map_security()


func _update_lobby_map_security() -> void:
	if lbl_map_security == null:
		return
	var nm = get_node_or_null("/root/NetworkManager")
	if nm == null:
		lbl_map_security.text = ""
		return
	if not nm.is_host:
		if str(nm.current_map_name).begins_with("Стандартная") or str(nm.current_map_name).begins_with("Standard"):
			lbl_map_security.text = tr("[Standard]")
			lbl_map_security.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		else:
			lbl_map_security.text = tr("[Checked on load]")
			lbl_map_security.add_theme_color_override("font_color", Color(0.85, 0.85, 0.65))
		return
	var p := str(nm.current_map_path)
	if p.is_empty() or p == GameRules.MAP_PATH or not p.ends_with(".obimap"):
		lbl_map_security.text = tr("[Standard]")
		lbl_map_security.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		return
	var mtime := FileAccess.get_modified_time(p)
	var cached_sec = _lobby_sec_cache.get(p, null)
	if cached_sec is Dictionary and mtime > 0 and int(cached_sec.get("mtime", -1)) == mtime:
		lbl_map_security.text = str(cached_sec["text"])
		lbl_map_security.tooltip_text = lbl_map_security.text
		lbl_map_security.add_theme_color_override("font_color", cached_sec["color"])
		return
	var d: Dictionary = CustomMapIOScript.read_map(p)
	if d.is_empty():
		lbl_map_security.text = tr("[Map read error]")
		lbl_map_security.tooltip_text = ""
		lbl_map_security.add_theme_color_override("font_color", UI.STATE_DANGER)
		return
	var st: String = str(d.get("_sig_status", AuthorCrypto.SIG_UNSIGNED))
	var aid: String = str(d.get("_author_id", ""))
	var csha: String = str(d.get("_content_sha", ""))
	var code_txt: String = AuthorCrypto.format_code(csha, 4, 8) if not csha.is_empty() else "-"
	var trust: Dictionary = TrustStore.check_and_remember("map", str(d.get("name", "")), str(d.get("creator", "")), st, aid, csha, bool(d.get("protected", false)))
	var sec_text := ""
	var sec_color := UI.TEXT_SECONDARY
	if bool(trust.get("conflict", false)) or st == AuthorCrypto.SIG_INVALID:
		sec_text = tr("[WARNING: tampered/invalid signature! Code: %s]") % code_txt
		sec_color = UI.STATE_DANGER
	elif st == AuthorCrypto.SIG_VALID:
		sec_text = tr("[Signature OK | ID: %s | Code: %s]") % [AuthorCrypto.format_code(aid), code_txt]
		sec_color = UI.ACCENT_PRIMARY
	else:
		sec_text = tr("[Unsigned | Code: %s]") % code_txt
		sec_color = UI.TEXT_SECONDARY
	lbl_map_security.text = sec_text
	lbl_map_security.tooltip_text = sec_text
	lbl_map_security.add_theme_color_override("font_color", sec_color)
	if mtime > 0:
		_lobby_sec_cache[p] = {"mtime": mtime, "text": sec_text, "color": sec_color}


func _make_slot_badge(text: String, text_col: Color, border_col: Color, tooltip: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, border_col, 1.0, UI.CUT_XS, ChamferStyleBox.CornerMask.ALL, false, 8.0, 2.0))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.tooltip_text = tooltip
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", text_col)
	p.add_child(lbl)
	return p


func _add_player_name_and_badges(hb: HBoxContainer, p: Resource, is_me: bool) -> void:
	var name_btn := Button.new()
	name_btn.text = str(p.player_name)
	name_btn.flat = true
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.custom_minimum_size = Vector2(0, 32)
	name_btn.clip_text = true
	name_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var empty_sb := StyleBoxEmpty.new()
	name_btn.add_theme_stylebox_override("normal", empty_sb)
	name_btn.add_theme_stylebox_override("hover", empty_sb)
	name_btn.add_theme_stylebox_override("pressed", empty_sb)
	name_btn.add_theme_stylebox_override("focus", empty_sb)
	name_btn.add_theme_font_size_override("font_size", 16)
	name_btn.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if is_me else UI.TEXT_PRIMARY)
	name_btn.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	name_btn.tooltip_text = tr("Open player card")
	name_btn.pressed.connect(_open_player_card.bind(int(p.peer_id), str(p.player_name)))
	hb.add_child(name_btn)

	var meta: Dictionary = _get_player_card_meta(int(p.peer_id), is_me)
	var arch: String = str(meta.get("archetype", ""))
	var arch_desc: String = str(meta.get("arch_desc", ""))
	if arch != "":
		var arch_tip := tr("Pilot archetype: %s.\n%s") % [arch, arch_desc if arch_desc != "" else tr("Determined automatically from playstyle in recent matches.")]
		hb.add_child(_make_slot_badge(arch, UI.ACCENT_PRIMARY, Color(0.45, 0.65, 0.15, 0.7), arch_tip))
	var uid_short: String = str(meta.get("code", ""))
	if uid_short != "":
		var code_tip := tr("Unique player code: #%s.\nBound to the profile key (AuthorCrypto) to distinguish the real pilot from an impersonator.") % uid_short
		hb.add_child(_make_slot_badge("#" + uid_short, Color(0.65, 0.85, 1.0), Color(0.25, 0.50, 0.75, 0.65), code_tip))


func _get_player_card_meta(peer_id: int, is_me: bool) -> Dictionary:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	var env: Dictionary = nm.get_player_card(peer_id) if (nm != null and nm.has_method("get_player_card")) else {}
	var mode_key: String = "duel" if GameRules.play_mode == GameRules.PlayMode.DUEL else "football"
	var arch_title: String = ""
	var arch_desc: String = ""
	var aid: String = ""
	if not env.is_empty() and env.get("payload") is Dictionary:
		var pl: Dictionary = env["payload"]
		aid = str(pl.get("author_id", ""))
		var sub: Dictionary = pl.get(mode_key, {}) if pl.get(mode_key) is Dictionary else {}
		var arch_dict: Dictionary = sub.get("archetype", {}) if sub.get("archetype") is Dictionary else {}
		arch_title = str(arch_dict.get("title", ""))
		arch_desc = str(arch_dict.get("desc", ""))
	if is_me and aid == "":
		var stats: Node = get_node_or_null("/root/StatsService")
		if stats != null:
			if stats.has_method("get_author_id"):
				aid = str(stats.get_author_id())
			if arch_title == "" and stats.has_method("get_compact_card_dict"):
				var c: Dictionary = stats.get_compact_card_dict(mode_key)
				var c_arch: Dictionary = c.get("archetype", {}) if c.get("archetype") is Dictionary else {}
				arch_title = str(c_arch.get("title", ""))
				arch_desc = str(c_arch.get("desc", ""))
	var short_code: String = aid.substr(0, 6).to_upper() if aid.length() >= 6 else aid.to_upper()
	return {"archetype": arch_title, "arch_desc": arch_desc, "code": short_code}


func _open_player_card(peer_id: int, peer_name: String) -> void:
	if _player_card_overlay == null:
		_player_card_overlay = PlayerCardScreenScene.instantiate()
		_player_card_overlay.name = "LobbyPlayerCard"
		_player_card_overlay.z_index = 40
		_player_card_overlay.visible = false
		_player_card_overlay.closed.connect(func() -> void:
			_player_card_overlay.visible = false
		)
		add_child(_player_card_overlay)

	var mode_key: String = "duel" if GameRules.is_duel() else "football"
	var nm: Node = get_node_or_null("/root/NetworkManager")
	var my_id: int = nm.my_peer_id if (nm != null and "my_peer_id" in nm) else 1
	if peer_id == my_id:
		if _player_card_overlay.has_method("open_for_lobby_self"):
			_player_card_overlay.open_for_lobby_self(mode_key)
		elif _player_card_overlay.has_method("clear_compare"):
			_player_card_overlay.clear_compare()
	else:
		var card: Dictionary = nm.get_player_card(peer_id) if (nm != null and nm.has_method("get_player_card")) else {}
		if card.is_empty():
			card = {
				"play_mode": mode_key,
				"radar": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
				"trust": "UNVERIFIED",
				"archetype": {"title": tr("No data")},
			}
		if _player_card_overlay.has_method("open_compare_card"):
			var p_av_hash: String = nm.get_peer_avatar_hash(peer_id) if (nm != null and nm.has_method("get_peer_avatar_hash")) else ""
			if p_av_hash.is_empty() and nm != null and nm.players.has(peer_id) and "avatar_hash" in nm.players[peer_id]:
				p_av_hash = str(nm.players[peer_id].avatar_hash)
			_player_card_overlay.open_compare_card(peer_name, card, mode_key, peer_id, p_av_hash)
	_player_card_overlay.visible = true


func _get_slot_avatar_border(p: Resource) -> Color:
	var is_bot: bool = bool(p.is_bot) if "is_bot" in p else false
	if is_bot:
		return Color(0.45, 0.52, 0.60)
	var t: String = str(p.team) if "team" in p else ""
	if t == "blue":
		return Color(0.25, 0.72, 1.0)
	if t == "orange":
		return Color(1.0, 0.56, 0.16)
	return UI.ACCENT_PRIMARY


func _resolve_slot_avatar_texture(p: Resource) -> Texture2D:
	var pid: int = int(p.peer_id) if "peer_id" in p else 0
	var is_bot: bool = bool(p.is_bot) if "is_bot" in p else false
	if is_bot:
		return AvatarServiceScript.get_default_texture(true)
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	if nm != null and nm.has_method("get_peer_avatar_texture"):
		var tex: Texture2D = nm.get_peer_avatar_texture(pid, false)
		if tex == AvatarServiceScript.get_default_texture(false) and "avatar_hash" in p and not str(p.avatar_hash).is_empty():
			return AvatarServiceScript.get_texture_for_hash(str(p.avatar_hash), false)
		return tex
	var h: String = str(p.avatar_hash) if "avatar_hash" in p else ""
	return AvatarServiceScript.get_texture_for_hash(h, false)


func _create_slot_avatar_widget(p: Resource, size_px: int = 32) -> PanelContainer:
	var pid: int = int(p.peer_id) if "peer_id" in p else 0
	var is_bot: bool = bool(p.is_bot) if "is_bot" in p else false
	var w: PanelContainer = AvatarServiceScript.build_avatar_widget(_resolve_slot_avatar_texture(p), size_px, _get_slot_avatar_border(p))
	w.set_meta("is_bot", is_bot)
	w.set_meta("avatar_hash", str(p.avatar_hash) if "avatar_hash" in p else "")
	_avatar_widgets[pid] = w
	return w


func _refresh_avatar_widgets() -> void:
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	for pid_key in _avatar_widgets.keys():
		var w: PanelContainer = _avatar_widgets[pid_key] as PanelContainer
		if w == null or not is_instance_valid(w):
			continue
		var pid: int = int(pid_key)
		var is_bot: bool = bool(w.get_meta("is_bot", false))
		var tex: Texture2D = null
		if is_bot:
			tex = AvatarServiceScript.get_default_texture(true)
		elif nm != null and nm.has_method("get_peer_avatar_texture"):
			tex = nm.get_peer_avatar_texture(pid, false)
		else:
			tex = AvatarServiceScript.get_texture_for_hash(str(w.get_meta("avatar_hash", "")), false)
		AvatarServiceScript.update_avatar_widget(w, tex)


func _create_slot_ping_label(p: Resource) -> Label:
	var pid: int = int(p.peer_id) if "peer_id" in p else 0
	var is_bot: bool = bool(p.is_bot) if "is_bot" in p else false
	var is_host_peer: bool = (bool(p.is_host) if "is_host" in p else false) or (pid == 1 and not is_bot)
	var lbl := Label.new()
	lbl.name = "PingLabel_%d" % pid
	lbl.custom_minimum_size = Vector2(88, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.set_meta("is_bot", is_bot)
	lbl.set_meta("is_host", is_host_peer)
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	_apply_ping_label_style(lbl, pid, is_bot, is_host_peer, nm)
	_ping_labels[pid] = lbl
	return lbl


func _refresh_ping_labels() -> void:
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	for pid_key in _ping_labels.keys():
		var lbl: Label = _ping_labels[pid_key] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		var pid: int = int(pid_key)
		var is_bot: bool = bool(lbl.get_meta("is_bot", false))
		var is_host_peer: bool = bool(lbl.get_meta("is_host", false))
		_apply_ping_label_style(lbl, pid, is_bot, is_host_peer, nm)


func _apply_ping_label_style(lbl: Label, pid: int, is_bot: bool, is_host_peer: bool, nm: Node) -> void:
	var ping_ms: int = 0 if is_host_peer else -1
	if not is_bot and not is_host_peer and nm != null and nm.has_method("get_peer_ping"):
		ping_ms = int(nm.get_peer_ping(pid))
	if nm != null:
		lbl.text = nm.format_ping_text(ping_ms, is_bot, is_host_peer)
		lbl.add_theme_color_override("font_color", nm.get_ping_color(ping_ms, is_bot, is_host_peer))
	else:
		lbl.text = tr("BOT") if is_bot else (tr("0 ms / Host") if is_host_peer else (tr("… ms") if ping_ms < 0 else tr("%d ms") % ping_ms))
		lbl.add_theme_color_override("font_color", Color(0.58, 0.66, 0.76) if is_bot else (Color(0.35, 0.92, 0.48) if is_host_peer else Color(0.62, 0.68, 0.78)))
	if is_bot:
		lbl.tooltip_text = tr("AI bot (runs on host)")
	elif is_host_peer:
		lbl.tooltip_text = tr("Room host (local ping 0 ms)")
	elif ping_ms < 0:
		lbl.tooltip_text = tr("Measuring latency (RTT) to host...")
	else:
		lbl.tooltip_text = tr("Latency (RTT) to host: %d ms") % ping_ms


func _maybe_add_kick_btn(hb: HBoxContainer, p: Resource) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if not nm or not nm.is_host:
		return
	if p.peer_id == 1 or ("is_bot" in p and p.is_bot):
		return
	var btn_kick := Button.new()
	btn_kick.text = "✕"
	btn_kick.tooltip_text = tr("Kick player from room")
	btn_kick.custom_minimum_size = Vector2(32, 30)
	btn_kick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_kick.add_theme_font_size_override("font_size", 14)
	_apply_chamfer_btn_styles(btn_kick, Color(0.24, 0.08, 0.08), UI.STATE_DANGER, UI.STATE_DANGER, UI.STATE_DANGER_HOVER, UI.STATE_DANGER, UI.TEXT_ON_ACCENT, UI.CUT_XS, 6.0, 2.0)
	var target_id: int = int(p.peer_id)
	var target_name: String = str(p.player_name)
	btn_kick.pressed.connect(func():
		_pending_kick_peer_id = target_id
		if _confirm_kick:
			_confirm_kick.open(tr("KICK PLAYER"), tr("Kick player \"%s\" from the room?") % target_name, tr("KICK"))
	)
	hb.add_child(btn_kick)


func _on_kick_confirmed() -> void:
	if _pending_kick_peer_id > 1:
		var nm = get_node_or_null("/root/NetworkManager")
		if nm and nm.is_host and nm.has_method("kick_player"):
			nm.kick_player(_pending_kick_peer_id)
	_pending_kick_peer_id = -1


func _on_lobby_duration_selected(idx: int) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.is_host and idx >= 0 and idx < DURATION_VALUES.size():
		nm.set_lobby_duration(DURATION_VALUES[idx])


func _on_bots_toggled(on: bool) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and "is_serious_match" in nm and bool(nm.is_serious_match):
		if chk_bots:
			chk_bots.set_pressed_no_signal(false)
		return
	if nm and nm.is_host:
		nm.set_lobby_bots(on)


func _join_team(team: String) -> void:
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").request_team(team)


func _on_random_team_pressed() -> void:
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").request_random_team()


func _on_toggle_ready_pressed() -> void:
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		nm.request_set_ready(!is_local_ready)


func _on_start_game_pressed() -> void:
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		if nm.is_host:
			nm.request_start_game()


func _on_copy_ip_pressed() -> void:
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		var ip_str = nm.get_best_vpn_ip()
		DisplayServer.clipboard_set(ip_str)
		if _btn_copy_ip:
			_btn_copy_ip.text = tr("✓ COPIED")
			_btn_copy_ip.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			_copy_ip_feedback_timer = COPY_FEEDBACK_SEC
		if chat_box:
			chat_box.append_text(tr("[color=#ffff66]IP %s copied to clipboard![/color]\n") % ip_str)


func _on_copy_room_code_pressed() -> void:
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		var r_code: String = str(nm.get("current_room_code")) if ("current_room_code" in nm) else ""
		if not r_code.is_empty():
			DisplayServer.clipboard_set(r_code)
			if btn_copy_code:
				btn_copy_code.text = tr("✓ COPIED")
				btn_copy_code.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
				_copy_code_feedback_timer = COPY_FEEDBACK_SEC
			if chat_box:
				chat_box.append_text("[color=#ffd24d]" + UIIcons.bbcode("key", 14, "#ffd24d") + tr(" Room code %s copied to clipboard![/color]\n") % r_code)


func _refresh_afk_ui() -> void:
	if not _lbl_afk_timer:
		return
	var nm = get_node_or_null("/root/NetworkManager")
	var show_afk: bool = nm != null and nm.is_host and nm.is_network_active and not nm.is_game_started
	if _afk_pill_panel:
		_afk_pill_panel.visible = show_afk
	_lbl_afk_timer.visible = show_afk
	if not show_afk:
		_afk_last_shown_sec = -1
		return
	var rem_sec: float = nm.get_host_afk_remaining_sec() if nm.has_method("get_host_afk_remaining_sec") else -1.0
	if rem_sec < 0.0:
		return
	var sec_int: int = int(ceil(rem_sec))
	if sec_int == _afk_last_shown_sec:
		return
	_afk_last_shown_sec = sec_int
	var mins: int = sec_int / 60
	var secs: int = sec_int % 60
	_lbl_afk_timer.text = tr("AFK: %02d:%02d") % [mins, secs]
	_lbl_afk_timer.add_theme_color_override("font_color", UI.STATE_DANGER if sec_int <= 60 else UI.TEXT_SECONDARY)
