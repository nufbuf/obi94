class_name NetScoreboard
extends Control

# ==============================================================================
# NetScoreboard: Экран итогов и таблица счёта Tab (ДОК §11, ТЗ 5.7)
# Поддерживает как снимок ScoreKeeper/MatchManager, так и NetworkManager.players.
# ==============================================================================

signal lobby_requested
signal restart_requested
signal quit_requested

const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")

var is_end_game_mode: bool = false
var main_panel: PanelContainer = null
var lbl_title: Label = null
var duel_title_box: HBoxContainer = null
var _duel_win_prefix_lbl: Label = null
var _duel_score_prefix_lbl: Label = null
var _duel_name_frame: PanelContainer = null
var _duel_score_frame: PanelContainer = null
var _duel_winner_name_lbl: Label = null
var _duel_winner_score_lbl: Label = null
var lbl_end_reason: Label = null
var lbl_score: Label = null
var lbl_overtime_badge: Label = null
var vbox_blue: VBoxContainer = null
var vbox_orange: VBoxContainer = null
var blue_panel: PanelContainer = null
var orange_panel: PanelContainer = null
var duel_panel: PanelContainer = null
var vbox_duel: VBoxContainer = null
var bottom_btn_box: HBoxContainer = null
var btn_lobby: Button = null
var btn_quit: Button = null
var _root_vbox: VBoxContainer = null
var _score_box: HBoxContainer = null
var _scroll: ScrollContainer = null
var _tables_vbox: VBoxContainer = null
var _blue_title_lbl: Label = null
var _orange_title_lbl: Label = null
var _blue_card_style: StyleBox = null
var _orange_card_style: StyleBox = null
var _duel_card_style: StyleBox = null
var _panel_style_normal: StyleBox = null
var _panel_style_compact: StyleBox = null
var _is_tech_win_active: bool = false
var _layout_sync_queued: bool = false
var _current_row_sep: int = 8
var _current_row_h: int = 26
var _current_header_h: int = 22
var _current_avatar_px: int = 22
var _ping_labels_by_pid: Dictionary = {} # peer_id (int) -> Label
var _avatar_widgets_by_pid: Dictionary = {} # peer_id (int) -> PanelContainer

# Цвета команд
const COLOR_BLUE = Color(0.25, 0.65, 1.0)
const COLOR_ORANGE = Color(1.0, 0.6, 0.15)
const COLOR_GOLD = Color(1.0, 0.85, 0.25)

# Пропорции колонок (проценты) и предельные габариты окна таблицы
const FOOTBALL_COL_WEIGHTS: Array[float] = [29.0, 13.5, 8.0, 10.5, 8.0, 11.5, 11.0, 8.5]
const FREEZE_COL_WEIGHTS: Array[float] = [30.0, 13.0, 14.0, 15.0, 12.0, 16.0]
const DUEL_COL_WEIGHTS: Array[float] = [28.0, 13.0, 10.0, 19.5, 20.5, 9.0]
const FREE_FLIGHT_COL_WEIGHTS: Array[float] = [46.0, 18.0, 16.0, 20.0]
const MAX_PANEL_WIDTH: float = 1160.0
const MIN_PANEL_WIDTH: float = 640.0


static func compute_layout_metrics(vp_size: Vector2) -> Dictionary:
	var w: float = vp_size.x if vp_size.x >= 320.0 else 1920.0
	var h: float = vp_size.y if vp_size.y >= 240.0 else 1080.0
	var margin_x: float = clampf(w * 0.03, 16.0, 48.0)
	var margin_y: float = clampf(h * 0.03, 16.0, 40.0)
	var max_panel_w: float = floorf(w - margin_x * 2.0)
	if max_panel_w < 320.0:
		max_panel_w = maxf(320.0, floorf(w - 16.0))
	var max_panel_h: float = maxf(240.0, floorf(h - margin_y * 2.0))
	var panel_w: float = minf(MAX_PANEL_WIDTH, max_panel_w)
	var compact: bool = (max_panel_h < 820.0) or (panel_w < 1040.0)
	return {
		"panel_w": panel_w,
		"max_panel_h": max_panel_h,
		"margin_x": margin_x,
		"margin_y": margin_y,
		"compact": compact,
		"panel_pad_x": 16 if compact else 24,
		"panel_pad_y": 14 if compact else 20,
		"root_sep": 6 if compact else 10,
		"tables_sep": 6 if compact else 10,
		"card_pad_x": 10 if compact else 12,
		"card_pad_y": 5 if compact else 8,
		"card_sep": 2 if compact else 3,
		"duel_card_sep": 4 if compact else 6,
		"row_sep": 6 if compact else 8,
		"title_font": 22 if compact else 28,
		"tech_title_font": 19 if compact else 24,
		"duel_prefix_font": 18 if compact else 22,
		"duel_value_font": 20 if compact else 24,
		"end_reason_font": 14 if compact else 16,
		"score_font": 18 if compact else 21,
		"badge_font": 13 if compact else 15,
		"team_title_font": 14 if compact else 16,
		"header_font": 12 if compact else 13,
		"row_font": 13 if compact else 14,
		"row_h": 22 if compact else 26,
		"header_h": 20 if compact else 22,
		"avatar_px": 18 if compact else 22,
		"btn_w": 200 if compact else 220,
		"btn_h": 44 if compact else UI.BTN_H,
		"btn_sep": 16 if compact else 24,
	}


func _init(end_game: bool = false) -> void:
	is_end_game_mode = end_game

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
	mouse_filter = Control.MOUSE_FILTER_STOP if is_end_game_mode else Control.MOUSE_FILTER_IGNORE
	_build_ui()
	if not resized.is_connected(_on_layout_resized):
		resized.connect(_on_layout_resized)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	if nm != null and nm.has_signal("pings_updated") and not nm.pings_updated.is_connected(_on_pings_updated):
		nm.pings_updated.connect(_on_pings_updated)
	if nm != null and nm.has_signal("avatars_updated") and not nm.avatars_updated.is_connected(_on_avatars_updated):
		nm.avatars_updated.connect(_on_avatars_updated)
	var ss: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss != null and ss.has_signal("avatar_settings_changed") and not ss.avatar_settings_changed.is_connected(_on_avatar_settings_changed):
		ss.avatar_settings_changed.connect(_on_avatar_settings_changed)

func set_end_game_mode(end_game: bool) -> void:
	is_end_game_mode = end_game
	mouse_filter = Control.MOUSE_FILTER_STOP if is_end_game_mode else Control.MOUSE_FILTER_IGNORE
	if bottom_btn_box:
		bottom_btn_box.visible = is_end_game_mode
	_apply_responsive_layout()

func _build_ui() -> void:
	for child in get_children():
		child.queue_free()

	var bg_overlay = ColorRect.new()
	bg_overlay.name = "BgOverlay"
	bg_overlay.anchor_left = 0.0
	bg_overlay.anchor_top = 0.0
	bg_overlay.anchor_right = 1.0
	bg_overlay.anchor_bottom = 1.0
	bg_overlay.offset_left = 0.0
	bg_overlay.offset_top = 0.0
	bg_overlay.offset_right = 0.0
	bg_overlay.offset_bottom = 0.0
	bg_overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bg_overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	theme = UITheme
	bg_overlay.color = UI.OVERLAY_DIM
	add_child(bg_overlay)

	var center = CenterContainer.new()
	center.anchor_left = 0.0
	center.anchor_top = 0.0
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.offset_left = 0.0
	center.offset_top = 0.0
	center.offset_right = 0.0
	center.offset_bottom = 0.0
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(center)

	main_panel = PanelContainer.new()
	main_panel.theme_type_variation = &"PanelWindow"
	center.add_child(main_panel)
	if not main_panel.resized.is_connected(_queue_layout_sync):
		main_panel.resized.connect(_queue_layout_sync)

	var base_panel_sb: StyleBox = UITheme.get_stylebox("panel", "PanelWindow")
	if base_panel_sb != null:
		_panel_style_normal = base_panel_sb.duplicate()
		_panel_style_normal.content_margin_left = 24.0
		_panel_style_normal.content_margin_right = 24.0
		_panel_style_normal.content_margin_top = 20.0
		_panel_style_normal.content_margin_bottom = 20.0
		_panel_style_compact = base_panel_sb.duplicate()
		_panel_style_compact.content_margin_left = 16.0
		_panel_style_compact.content_margin_right = 16.0
		_panel_style_compact.content_margin_top = 14.0
		_panel_style_compact.content_margin_bottom = 14.0

	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 10)
	main_panel.add_child(_root_vbox)

	# --- Header ---
	lbl_title = Label.new()
	lbl_title.theme_type_variation = &"LabelSection"
	lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_title.text = tr("MATCH ENDED") if is_end_game_mode else tr("MATCH SCOREBOARD [TAB]")
	_root_vbox.add_child(lbl_title)

	duel_title_box = HBoxContainer.new()
	duel_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	duel_title_box.add_theme_constant_override("separation", 10)
	duel_title_box.visible = false
	_root_vbox.add_child(duel_title_box)

	_duel_win_prefix_lbl = Label.new()
	_duel_win_prefix_lbl.text = tr("WINNER")
	_duel_win_prefix_lbl.add_theme_font_size_override("font_size", 22)
	_duel_win_prefix_lbl.add_theme_color_override("font_color", COLOR_GOLD)
	duel_title_box.add_child(_duel_win_prefix_lbl)

	_duel_name_frame = PanelContainer.new()
	var nf_style := ChamferStyleBox.new()
	nf_style.fill_color = Color(UI.BG_PANEL_ALT.r, UI.BG_PANEL_ALT.g, UI.BG_PANEL_ALT.b, 0.90)
	nf_style.border_color = COLOR_GOLD
	nf_style.border_width = 2.0
	nf_style.cut_size = UI.CUT_SM
	nf_style.corner_brackets = false
	nf_style.content_margin_left = 14.0
	nf_style.content_margin_right = 14.0
	nf_style.content_margin_top = 4.0
	nf_style.content_margin_bottom = 4.0
	_duel_name_frame.add_theme_stylebox_override("panel", nf_style)
	duel_title_box.add_child(_duel_name_frame)

	_duel_winner_name_lbl = Label.new()
	_duel_winner_name_lbl.clip_text = true
	_duel_winner_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_duel_winner_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duel_winner_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_duel_winner_name_lbl.add_theme_font_size_override("font_size", 24)
	_duel_winner_name_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_duel_name_frame.add_child(_duel_winner_name_lbl)

	_duel_score_prefix_lbl = Label.new()
	_duel_score_prefix_lbl.text = tr("WITH SCORE")
	_duel_score_prefix_lbl.add_theme_font_size_override("font_size", 22)
	_duel_score_prefix_lbl.add_theme_color_override("font_color", COLOR_GOLD)
	duel_title_box.add_child(_duel_score_prefix_lbl)

	_duel_score_frame = PanelContainer.new()
	_duel_score_frame.add_theme_stylebox_override("panel", nf_style.duplicate())
	duel_title_box.add_child(_duel_score_frame)

	_duel_winner_score_lbl = Label.new()
	_duel_winner_score_lbl.add_theme_font_size_override("font_size", 24)
	_duel_winner_score_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_duel_score_frame.add_child(_duel_winner_score_lbl)

	lbl_end_reason = Label.new()
	lbl_end_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_end_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_end_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_end_reason.add_theme_font_size_override("font_size", 16)
	lbl_end_reason.add_theme_color_override("font_color", COLOR_GOLD)
	lbl_end_reason.visible = false
	_root_vbox.add_child(lbl_end_reason)

	_score_box = HBoxContainer.new()
	_score_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_box.add_theme_constant_override("separation", 14)
	_root_vbox.add_child(_score_box)

	lbl_score = Label.new()
	lbl_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_score.add_theme_font_size_override("font_size", 21)
	lbl_score.text = tr("BLUE: 0   |   ORANGE: 0")
	_score_box.add_child(lbl_score)

	lbl_overtime_badge = Label.new()
	lbl_overtime_badge.text = tr("[OVERTIME]")
	lbl_overtime_badge.add_theme_font_size_override("font_size", 15)
	lbl_overtime_badge.add_theme_color_override("font_color", UI.STATE_DANGER)
	lbl_overtime_badge.visible = false
	_score_box.add_child(lbl_overtime_badge)

	# --- Tables Scroll Container ---
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vbox.add_child(_scroll)

	_tables_vbox = VBoxContainer.new()
	_tables_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tables_vbox.add_theme_constant_override("separation", 10)
	_scroll.add_child(_tables_vbox)

	# Blue Team Section
	var blue_card = _create_team_section(tr("BLUE TEAM"), COLOR_BLUE)
	_tables_vbox.add_child(blue_card.panel)
	blue_panel = blue_card.panel
	vbox_blue = blue_card.vbox
	_blue_title_lbl = blue_card.title_lbl
	_blue_card_style = blue_card.style

	# Orange Team Section
	var orange_card = _create_team_section(tr("ORANGE TEAM"), COLOR_ORANGE)
	_tables_vbox.add_child(orange_card.panel)
	orange_panel = orange_card.panel
	vbox_orange = orange_card.vbox
	_orange_title_lbl = orange_card.title_lbl
	_orange_card_style = orange_card.style

	# Duel 1v1 Section
	var duel_card = _create_duel_section()
	_tables_vbox.add_child(duel_card.panel)
	duel_panel = duel_card.panel
	vbox_duel = duel_card.vbox
	_duel_card_style = duel_card.style
	duel_panel.visible = false

	# --- Bottom Buttons (End Game) ---
	bottom_btn_box = HBoxContainer.new()
	bottom_btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_btn_box.add_theme_constant_override("separation", 24)
	_root_vbox.add_child(bottom_btn_box)

	btn_lobby = MenuButtonScene.instantiate() as AcidMenuButton
	btn_lobby.name = "BtnLobby"
	btn_lobby.text = tr("TO LOBBY")
	(btn_lobby as AcidMenuButton).variant = AcidMenuButton.VariantKind.PRIMARY
	btn_lobby.custom_minimum_size = Vector2(220, UI.BTN_H)
	btn_lobby.pressed.connect(func(): lobby_requested.emit())
	bottom_btn_box.add_child(btn_lobby)

	btn_quit = MenuButtonScene.instantiate() as AcidMenuButton
	btn_quit.name = "BtnQuit"
	btn_quit.text = tr("MAIN MENU")
	(btn_quit as AcidMenuButton).variant = AcidMenuButton.VariantKind.SECONDARY
	btn_quit.custom_minimum_size = Vector2(220, UI.BTN_H)
	btn_quit.pressed.connect(func(): quit_requested.emit())
	bottom_btn_box.add_child(btn_quit)

	bottom_btn_box.visible = is_end_game_mode
	_apply_responsive_layout()

func _create_team_section(title: String, color: Color) -> Dictionary:
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s := ChamferStyleBox.new()
	s.fill_color = Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.78).lerp(Color(color.r, color.g, color.b, 0.78), 0.08)
	s.border_color = color
	s.border_width = 1.5
	s.cut_size = UI.CUT_SM
	s.corner_brackets = true
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", s)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	panel.add_child(vb)

	var lbl = Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", color)
	vb.add_child(lbl)

	# Заголовок столбцов по FPV-футболу (ДОК §14, ТЗ v0.9 §7.2):
	# Игрок, Пинг, Голы, Ассисты, Пасы, Перехваты, Время с мячом, Смерти
	var header = _create_row([
		{"text": tr("PLAYER"),           "weight": FOOTBALL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": tr("PING"),            "weight": FOOTBALL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("GOALS"),            "weight": FOOTBALL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("ASSISTS"),         "weight": FOOTBALL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("PASSES"),            "weight": FOOTBALL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("STEALS"),       "weight": FOOTBALL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("POSS."),        "weight": FOOTBALL_COL_WEIGHTS[6], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("DEATHS"),          "weight": FOOTBALL_COL_WEIGHTS[7], "align": HORIZONTAL_ALIGNMENT_CENTER}
	], Color(0.75, 0.82, 0.92), 13, false, true)
	vb.add_child(header)

	var sep = HSeparator.new()
	vb.add_child(sep)

	return {"panel": panel, "vbox": vb, "title_lbl": lbl, "style": s}

func _create_duel_section() -> Dictionary:
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s := ChamferStyleBox.new()
	s.fill_color = Color(UI.BG_PANEL_ALT.r, UI.BG_PANEL_ALT.g, UI.BG_PANEL_ALT.b, 0.80)
	s.border_color = COLOR_GOLD
	s.border_width = 1.5
	s.cut_size = UI.CUT_SM
	s.corner_brackets = true
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 8.0
	s.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", s)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	var header = _create_row([
		{"text": tr("NICK"),                      "weight": DUEL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": tr("PING"),                     "weight": DUEL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("SCORE"),                     "weight": DUEL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("PREY TIME (S)"),        "weight": DUEL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("HUNTER TIME (S)"),      "weight": DUEL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("DEATHS"),                   "weight": DUEL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER}
	], Color(0.75, 0.82, 0.92), 13, false, true)
	vb.add_child(header)

	var sep = HSeparator.new()
	vb.add_child(sep)

	return {"panel": panel, "vbox": vb, "style": s}

func _create_row(cols: Array, font_color: Color, font_size: int, _is_bold: bool = false, is_header: bool = false) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.set_meta("is_header", is_header)
	row.add_theme_constant_override("separation", _current_row_sep)
	var cell_h: float = float(_current_header_h if is_header else _current_row_h)

	for c in cols:
		var weight: float = float(c.get("weight", 10.0))
		if c.has("avatar_tex"):
			var cell := HBoxContainer.new()
			cell.name = "PlayerCell"
			cell.clip_contents = true
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.size_flags_stretch_ratio = weight
			cell.custom_minimum_size = Vector2(0.0, cell_h)
			cell.add_theme_constant_override("separation", 6)
			var av_w: PanelContainer = AvatarServiceScript.build_avatar_widget(c["avatar_tex"] as Texture2D, _current_avatar_px, c.get("avatar_border", Color(0.45, 0.50, 0.58)))
			av_w.name = "AvatarWidget"
			cell.add_child(av_w)
			var name_lbl := Label.new()
			if c.has("name"):
				name_lbl.name = str(c["name"])
			name_lbl.text = str(c.get("text", ""))
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.custom_minimum_size = Vector2(0.0, cell_h)
			name_lbl.clip_text = true
			name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			name_lbl.horizontal_alignment = c.get("align", HORIZONTAL_ALIGNMENT_LEFT)
			name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_lbl.add_theme_font_size_override("font_size", font_size)
			name_lbl.add_theme_color_override("font_color", c.get("color", font_color))
			cell.add_child(name_lbl)
			row.add_child(cell)
		else:
			var lbl = Label.new()
			if c.has("name"):
				lbl.name = str(c["name"])
			lbl.text = str(c.get("text", ""))
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.size_flags_stretch_ratio = weight
			lbl.custom_minimum_size = Vector2(0.0, cell_h)
			lbl.clip_text = true
			lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			lbl.horizontal_alignment = c.get("align", HORIZONTAL_ALIGNMENT_LEFT)
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.add_theme_font_size_override("font_size", font_size)
			lbl.add_theme_color_override("font_color", c.get("color", font_color))
			row.add_child(lbl)
	return row

## Обновить данные таблицы из снимка ScoreKeeper/MatchManager или словаря игроков
func update_from_snapshot(snapshot: Dictionary) -> void:
	if not main_panel:
		_build_ui()
	_ping_labels_by_pid.clear()
	_avatar_widgets_by_pid.clear()

	var blue_score = snapshot.get("blue_score", 0)
	var orange_score = snapshot.get("orange_score", 0)
	var winner = snapshot.get("winner", "")
	var in_overtime = snapshot.get("in_overtime", false)
	var players_data = snapshot.get("players", [])
	var end_reason: String = str(snapshot.get("end_reason", ""))
	var is_tech_win: bool = bool(snapshot.get("tech_win", false))
	_is_tech_win_active = is_tech_win

	if lbl_end_reason:
		lbl_end_reason.text = end_reason
		lbl_end_reason.visible = not end_reason.is_empty()
		lbl_end_reason.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if is_tech_win else COLOR_GOLD)

	var gr_ns = get_node_or_null("/root/GameRules") if is_inside_tree() else null
	var has_explicit_mode: bool = snapshot.has("is_free_flight") or snapshot.has("is_duel") or snapshot.has("is_freeze_tag")
	var is_free_flight_mode: bool = bool(snapshot.get("is_free_flight", false)) if has_explicit_mode else (gr_ns != null and gr_ns.has_method("is_free_flight") and gr_ns.is_free_flight())
	if is_free_flight_mode:
		if blue_panel:
			blue_panel.visible = false
		if orange_panel:
			orange_panel.visible = false
		if duel_panel:
			duel_panel.visible = true
		if duel_title_box:
			duel_title_box.visible = false
		if lbl_title:
			lbl_title.visible = true
		if lbl_score:
			lbl_score.visible = false
		if lbl_overtime_badge:
			lbl_overtime_badge.visible = false
		_refresh_free_flight_table(players_data)
		_apply_responsive_layout()
		return
	var is_duel_mode: bool = bool(snapshot.get("is_duel", false)) if has_explicit_mode else (gr_ns != null and gr_ns.has_method("is_duel") and gr_ns.is_duel())
	if is_duel_mode:
		if blue_panel:
			blue_panel.visible = false
		if orange_panel:
			orange_panel.visible = false
		if duel_panel:
			duel_panel.visible = true
		if lbl_score:
			lbl_score.visible = false
		if lbl_overtime_badge:
			lbl_overtime_badge.visible = false
		_refresh_duel_table(players_data, blue_score, orange_score)
		_apply_responsive_layout()
		return

	var is_freeze_tag_mode: bool = bool(snapshot.get("is_freeze_tag", false)) if has_explicit_mode else (gr_ns != null and gr_ns.has_method("is_freeze_tag") and gr_ns.is_freeze_tag())
	if is_freeze_tag_mode:
		_refresh_freeze_tag_scoreboard(snapshot, players_data, blue_score, orange_score, winner, end_reason, is_tech_win)
		_apply_responsive_layout()
		return

	if _blue_title_lbl:
		_blue_title_lbl.text = tr("BLUE TEAM")
	if _orange_title_lbl:
		_orange_title_lbl.text = tr("ORANGE TEAM")
	var fb_hdr: Array = _get_football_header_cols()
	_set_team_header_columns(vbox_blue, fb_hdr)
	_set_team_header_columns(vbox_orange, fb_hdr)

	if blue_panel:
		blue_panel.visible = true
	if orange_panel:
		orange_panel.visible = true
	if duel_panel:
		duel_panel.visible = false
	if duel_title_box:
		duel_title_box.visible = false
	if lbl_title:
		lbl_title.visible = true
	if lbl_score:
		lbl_score.visible = true

	if lbl_score:
		lbl_score.text = tr("BLUE: %d   |   ORANGE: %d") % [blue_score, orange_score]

	if lbl_overtime_badge:
		lbl_overtime_badge.visible = in_overtime

	if is_end_game_mode and lbl_title:
		var tech_prefix: String = tr("TECHNICAL VICTORY — ") if is_tech_win else ""
		if winner == "blue":
			lbl_title.text = tech_prefix + tr("BLUE TEAM WINS!")
			lbl_title.add_theme_color_override("font_color", COLOR_BLUE)
		elif winner == "orange":
			lbl_title.text = tech_prefix + tr("ORANGE TEAM WINS!")
			lbl_title.add_theme_color_override("font_color", COLOR_ORANGE)
		else:
			lbl_title.text = tr("DRAW!")
			lbl_title.add_theme_color_override("font_color", COLOR_GOLD)

	_refresh_team_table(vbox_blue, "blue", players_data)
	_refresh_team_table(vbox_orange, "orange", players_data)
	_apply_responsive_layout()

## ТЗ v12 §3.3-Г: Обновить статус при выходе хоста после завершения матча
func update_host_status(is_host_gone: bool) -> void:
	if is_host_gone:
		if btn_lobby:
			btn_lobby.disabled = true
		if lbl_overtime_badge:
			lbl_overtime_badge.text = tr("Host left the game")
			lbl_overtime_badge.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			lbl_overtime_badge.visible = true
	_apply_responsive_layout()

## Обратная совместимость с форматом update_data(players_dict, b, o, w)
func update_data(players_dict: Dictionary, blue_score: int, orange_score: int, winner: String = "", in_ot: bool = false, end_reason: String = "", is_tech_win: bool = false) -> void:
	var players_list: Array = []
	for pid in players_dict:
		var p = players_dict[pid]
		var d = {}
		if p is Dictionary:
			d = p
		else:
			var p_pid: int = p.peer_id if "peer_id" in p else int(pid)
			var p_is_bot: bool = bool(p.is_bot) if "is_bot" in p else false
			var p_is_host: bool = (bool(p.is_host) if "is_host" in p else false) or (p_pid == 1 and not p_is_bot)
			d = {
				"peer_id": p_pid,
				"player_name": p.player_name if "player_name" in p else tr("Player"),
				"team": p.team if "team" in p else "blue",
				"is_bot": p_is_bot,
				"is_host": p_is_host,
				"avatar_hash": p.avatar_hash if "avatar_hash" in p else "",
				"goals": p.stat_goals if "stat_goals" in p else 0,
				"assists": p.stat_assists if "stat_assists" in p else 0,
				"kills": p.stat_kills if "stat_kills" in p else 0,
				"freezes": p.stat_kills if "stat_kills" in p else 0,
				"unfreezes": p.stat_assists if "stat_assists" in p else 0,
				"passes": p.stat_passes if "stat_passes" in p else 0,
				"steals": p.stat_steals if "stat_steals" in p else 0,
				"time_with_ball": p.stat_time_with_ball if "stat_time_with_ball" in p else 0.0,
				"deaths": p.stat_deaths if "stat_deaths" in p else 0,
				"duel_runner_sec": p.stat_duel_runner_sec if "stat_duel_runner_sec" in p else 0.0,
				"duel_chaser_sec": p.stat_duel_chaser_sec if "stat_duel_chaser_sec" in p else 0.0
			}
		players_list.append(d)

	var snap = {
		"blue_score": blue_score,
		"orange_score": orange_score,
		"winner": winner,
		"in_overtime": in_ot,
		"end_reason": end_reason,
		"tech_win": is_tech_win,
		"players": players_list
	}
	update_from_snapshot(snap)

func _on_pings_updated(_pings: Dictionary) -> void:
	if not visible or is_end_game_mode:
		return
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	for pid_key in _ping_labels_by_pid.keys():
		var lbl: Label = _ping_labels_by_pid[pid_key] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		var pid: int = int(pid_key)
		var is_bot: bool = bool(lbl.get_meta("is_bot", false))
		var is_host_peer: bool = bool(lbl.get_meta("is_host", false))
		var is_net: bool = bool(lbl.get_meta("is_net", false))
		var info := _resolve_ping_display({
			"peer_id": pid,
			"is_bot": is_bot,
			"is_host": is_host_peer
		}, nm, is_net)
		lbl.text = str(info["text"])
		lbl.add_theme_color_override("font_color", info["color"])

func _resolve_ping_display(p: Dictionary, nm: Node, force_net: bool = false) -> Dictionary:
	var pid: int = int(p.get("peer_id", 0))
	var is_bot: bool = bool(p.get("is_bot", false))
	var is_host_peer: bool = bool(p.get("is_host", false)) or (pid == 1 and not is_bot)
	var has_explicit_ping: bool = p.has("ping_ms")
	var is_net: bool = force_net or has_explicit_ping or (nm != null and bool(nm.is_network_active))
	if is_bot:
		return {
			"text": nm.format_ping_text(-1, true, false) if nm != null else tr("BOT"),
			"color": nm.get_ping_color(-1, true, false) if nm != null else Color(0.58, 0.66, 0.76),
			"is_bot": true,
			"is_host": false,
			"is_net": is_net
		}
	if not is_net:
		return {
			"text": "—",
			"color": Color(0.58, 0.66, 0.76),
			"is_bot": false,
			"is_host": is_host_peer,
			"is_net": false
		}
	var ping_ms: int = 0 if is_host_peer else -1
	if not is_host_peer:
		if has_explicit_ping:
			ping_ms = int(p["ping_ms"])
		elif nm != null and nm.has_method("get_peer_ping"):
			ping_ms = int(nm.get_peer_ping(pid))
	var txt: String = nm.format_ping_text(ping_ms, false, is_host_peer) if nm != null else (tr("0 ms / Host") if is_host_peer else (tr("… ms") if ping_ms < 0 else tr("%d ms") % ping_ms))
	var col: Color = nm.get_ping_color(ping_ms, false, is_host_peer) if nm != null else (Color(0.35, 0.92, 0.48) if is_host_peer else Color(0.62, 0.68, 0.78))
	return {
		"text": txt,
		"color": col,
		"is_bot": false,
		"is_host": is_host_peer,
		"is_net": true
	}

func _register_ping_label(row: HBoxContainer, pid: int, ping_info: Dictionary) -> void:
	var ping_lbl: Label = row.get_node_or_null("PingCol") as Label
	if ping_lbl == null:
		return
	ping_lbl.set_meta("is_bot", bool(ping_info.get("is_bot", false)))
	ping_lbl.set_meta("is_host", bool(ping_info.get("is_host", false)))
	ping_lbl.set_meta("is_net", bool(ping_info.get("is_net", false)))
	_ping_labels_by_pid[pid] = ping_lbl


func _on_avatars_updated(_avatars: Dictionary) -> void:
	_refresh_avatar_widgets()


func _on_avatar_settings_changed() -> void:
	_refresh_avatar_widgets()


func _refresh_avatar_widgets() -> void:
	if not visible or is_end_game_mode:
		return
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	for pid_key in _avatar_widgets_by_pid.keys():
		var w: PanelContainer = _avatar_widgets_by_pid[pid_key] as PanelContainer
		if w == null or not is_instance_valid(w):
			continue
		var pid: int = int(pid_key)
		var is_bot: bool = bool(w.get_meta("is_bot", false))
		var av_hash: String = str(w.get_meta("avatar_hash", ""))
		var tex: Texture2D = _resolve_avatar_texture({"peer_id": pid, "is_bot": is_bot, "avatar_hash": av_hash}, nm)
		AvatarServiceScript.update_avatar_widget(w, tex)


func _get_avatar_border_color(p: Dictionary) -> Color:
	if bool(p.get("is_bot", false)):
		return Color(0.45, 0.52, 0.60)
	var t: String = str(p.get("team", ""))
	if t == "blue":
		return COLOR_BLUE
	if t == "orange":
		return COLOR_ORANGE
	return COLOR_GOLD


func _resolve_avatar_texture(p: Dictionary, nm: Node) -> Texture2D:
	var pid: int = int(p.get("peer_id", 0))
	var is_bot: bool = bool(p.get("is_bot", false))
	if is_bot:
		return AvatarServiceScript.get_default_texture(true)
	var av_hash: String = str(p.get("avatar_hash", ""))
	if nm != null and nm.has_method("get_peer_avatar_texture"):
		var tex: Texture2D = nm.get_peer_avatar_texture(pid, false)
		if tex == AvatarServiceScript.get_default_texture(false) and not av_hash.is_empty():
			return AvatarServiceScript.get_texture_for_hash(av_hash, false)
		return tex
	if pid <= 1 and av_hash.is_empty():
		return AvatarServiceScript.get_local_texture()
	return AvatarServiceScript.get_texture_for_hash(av_hash, false)


func _register_avatar_widget(row: HBoxContainer, pid: int, p: Dictionary) -> void:
	var w: PanelContainer = row.get_node_or_null("PlayerCell/AvatarWidget") as PanelContainer
	if w == null:
		return
	w.set_meta("is_bot", bool(p.get("is_bot", false)))
	w.set_meta("avatar_hash", str(p.get("avatar_hash", "")))
	_avatar_widgets_by_pid[pid] = w

func _format_time(sec: float) -> String:
	var total_sec = int(round(sec))
	var m = total_sec / 60
	var s = total_sec % 60
	return "%02d:%02d" % [m, s]

func _get_football_header_cols() -> Array:
	return [
		{"text": tr("PLAYER"),     "weight": FOOTBALL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": tr("PING"),      "weight": FOOTBALL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("GOALS"),      "weight": FOOTBALL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("ASSISTS"),   "weight": FOOTBALL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("PASSES"),      "weight": FOOTBALL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("STEALS"), "weight": FOOTBALL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("POSS."),  "weight": FOOTBALL_COL_WEIGHTS[6], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("DEATHS"),    "weight": FOOTBALL_COL_WEIGHTS[7], "align": HORIZONTAL_ALIGNMENT_CENTER}
	]


func _get_freeze_header_cols() -> Array:
	return [
		{"text": tr("PLAYER"),      "weight": FREEZE_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": tr("PING"),       "weight": FREEZE_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("FREEZES"),  "weight": FREEZE_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("SAVES"), "weight": FREEZE_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("DEATHS"),     "weight": FREEZE_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("SCORE"),       "weight": FREEZE_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER}
	]


func _set_team_header_columns(vb: VBoxContainer, header_cols: Array) -> void:
	if vb == null or vb.get_child_count() < 2:
		return
	var old_hdr: Node = vb.get_child(1)
	if old_hdr != null:
		vb.remove_child(old_hdr)
		old_hdr.queue_free()
	var new_hdr: HBoxContainer = _create_row(header_cols, Color(0.75, 0.82, 0.92), 13, false, true)
	vb.add_child(new_hdr)
	vb.move_child(new_hdr, 1)


func _refresh_freeze_tag_scoreboard(
	snapshot: Dictionary,
	players_data: Array,
	blue_score: int,
	orange_score: int,
	winner: String,
	end_reason: String,
	is_tech_win: bool
) -> void:
	if blue_panel:
		blue_panel.visible = true
	if orange_panel:
		orange_panel.visible = true
	if duel_panel:
		duel_panel.visible = false
	if duel_title_box:
		duel_title_box.visible = false
	if lbl_title:
		lbl_title.visible = true
	if lbl_score:
		lbl_score.visible = true
	if lbl_overtime_badge:
		lbl_overtime_badge.visible = false

	var mgr: Node = null
	if is_inside_tree():
		var mgrs := get_tree().get_nodes_in_group("freeze_tag_manager")
		if not mgrs.is_empty():
			mgr = mgrs[0]

	var wb: int = int(snapshot.get("round_wins_blue", blue_score))
	var wo: int = int(snapshot.get("round_wins_orange", orange_score))
	var r_idx: int = int(snapshot.get("round_index", 1))
	var max_r: int = int(snapshot.get("max_rounds", 6))
	var h_team: String = str(snapshot.get("hunter_team", "blue"))
	var hunt_b: float = float(snapshot.get("hunter_time_blue", 0.0))
	var hunt_o: float = float(snapshot.get("hunter_time_orange", 0.0))
	if mgr != null and is_instance_valid(mgr):
		var wins_v = mgr.get("round_wins")
		if wins_v is Dictionary:
			if not snapshot.has("round_wins_blue"):
				wb = int(wins_v.get("blue", wb))
			if not snapshot.has("round_wins_orange"):
				wo = int(wins_v.get("orange", wo))
		var ht_v = mgr.get("hunter_total_time")
		if ht_v is Dictionary:
			if not snapshot.has("hunter_time_blue"):
				hunt_b = float(ht_v.get("blue", hunt_b))
			if not snapshot.has("hunter_time_orange"):
				hunt_o = float(ht_v.get("orange", hunt_o))
		if not snapshot.has("round_index") and mgr.get("round_index") != null:
			r_idx = int(mgr.get("round_index"))
		if not snapshot.has("max_rounds") and mgr.get("max_rounds") != null:
			max_r = int(mgr.get("max_rounds"))
		if not snapshot.has("hunter_team") and mgr.get("hunter_team") != null:
			h_team = str(mgr.get("hunter_team"))

	if lbl_score:
		lbl_score.text = tr("ROUNDS — BLUE: %d  |  ORANGE: %d   •   HUNT: %s / %s") % [
			wb, wo, _format_time(hunt_b), _format_time(hunt_o)
		]

	if lbl_title:
		if is_end_game_mode:
			var tech_prefix: String = tr("TECHNICAL VICTORY — ") if is_tech_win else ""
			if winner == "blue":
				lbl_title.text = tech_prefix + tr("FREEZE TAG: BLUE TEAM WINS!")
				lbl_title.add_theme_color_override("font_color", COLOR_BLUE)
			elif winner == "orange":
				lbl_title.text = tech_prefix + tr("FREEZE TAG: ORANGE TEAM WINS!")
				lbl_title.add_theme_color_override("font_color", COLOR_ORANGE)
			else:
				lbl_title.text = tr("FREEZE TAG: DRAW!")
				lbl_title.add_theme_color_override("font_color", COLOR_GOLD)
		else:
			lbl_title.text = tr("FREEZE TAG  •  ROUND %d/%d  [TAB]") % [maxi(1, r_idx), maxi(1, max_r)]
			lbl_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)

	if lbl_end_reason and is_end_game_mode and end_reason.is_empty():
		lbl_end_reason.text = tr("Round score: %d : %d  •  Total hunt time: Blue %.1fs / Orange %.1fs") % [wb, wo, hunt_b, hunt_o]
		lbl_end_reason.visible = true
		lbl_end_reason.add_theme_color_override("font_color", COLOR_GOLD)

	if _blue_title_lbl:
		var b_role: String = tr("HUNTERS") if h_team == "blue" else tr("RUNNERS")
		_blue_title_lbl.text = tr("BLUE TEAM  •  %s  •  Hunt time: %s") % [b_role, _format_time(hunt_b)]
	if _orange_title_lbl:
		var o_role: String = tr("HUNTERS") if h_team == "orange" else tr("RUNNERS")
		_orange_title_lbl.text = tr("ORANGE TEAM  •  %s  •  Hunt time: %s") % [o_role, _format_time(hunt_o)]

	var enriched: Array = []
	for raw_p in players_data:
		var p_item: Dictionary = raw_p.duplicate() if raw_p is Dictionary else {}
		var pid: int = int(p_item.get("peer_id", 0))
		if mgr != null and is_instance_valid(mgr) and mgr.has_method("get_player_data"):
			var pd: Dictionary = mgr.get_player_data(pid)
			if not pd.is_empty():
				if not p_item.has("freezes"):
					p_item["freezes"] = int(pd.get("freezes", 0))
				if not p_item.has("unfreezes"):
					p_item["unfreezes"] = int(pd.get("unfreezes", 0))
				if not p_item.has("deaths"):
					p_item["deaths"] = int(pd.get("deaths", 0))
				p_item["freezes"] = maxi(int(p_item.get("freezes", 0)), int(pd.get("freezes", 0)))
				p_item["unfreezes"] = maxi(int(p_item.get("unfreezes", 0)), int(pd.get("unfreezes", 0)))
				p_item["deaths"] = maxi(int(p_item.get("deaths", 0)), int(pd.get("deaths", 0)))
		var fr_c: int = int(p_item.get("freezes", p_item.get("kills", 0)))
		var uf_c: int = int(p_item.get("unfreezes", p_item.get("assists", 0)))
		p_item["freezes"] = fr_c
		p_item["unfreezes"] = uf_c
		p_item["freeze_points"] = int(p_item.get("freeze_points", fr_c * 100 + uf_c * 75))
		enriched.append(p_item)

	var freeze_hdr: Array = _get_freeze_header_cols()
	_set_team_header_columns(vbox_blue, freeze_hdr)
	_set_team_header_columns(vbox_orange, freeze_hdr)
	_refresh_freeze_team_table(vbox_blue, "blue", enriched)
	_refresh_freeze_team_table(vbox_orange, "orange", enriched)


func _refresh_freeze_team_table(vb: VBoxContainer, team_name: String, players_data: Array) -> void:
	if not vb:
		return
	while vb.get_child_count() > 3:
		var c = vb.get_child(vb.get_child_count() - 1)
		vb.remove_child(c)
		c.queue_free()

	var list: Array = []
	for p in players_data:
		if str(p.get("team", "")) == team_name:
			list.append(p)

	list.sort_custom(func(a, b):
		var pa: int = int(a.get("freeze_points", 0))
		var pb: int = int(b.get("freeze_points", 0))
		if pa != pb:
			return pa > pb
		var fa: int = int(a.get("freezes", 0))
		var fb: int = int(b.get("freezes", 0))
		if fa != fb:
			return fa > fb
		return int(a.get("unfreezes", 0)) > int(b.get("unfreezes", 0))
	)

	if list.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = tr("  [No players in team]")
		empty_lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		empty_lbl.add_theme_font_size_override("font_size", 13)
		vb.add_child(empty_lbl)
		return

	var nm_node: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	var my_id: int = int(nm_node.my_peer_id) if nm_node else 1

	var total_freezes: int = 0
	var total_unfreezes: int = 0
	var total_deaths: int = 0
	var total_points: int = 0

	for p in list:
		var pid: int = int(p.get("peer_id", 0))
		var is_me: bool = (pid == my_id)
		var p_name: String = str(p.get("player_name", tr("Player")))
		if p_name.is_empty():
			p_name = tr("Player %d") % pid
		var display_label: String = ("► " + p_name + tr(" (You)")) if is_me else p_name

		var freezes_v: int = int(p.get("freezes", 0))
		var unfreezes_v: int = int(p.get("unfreezes", 0))
		var deaths_v: int = int(p.get("deaths", 0))
		var points_v: int = int(p.get("freeze_points", freezes_v * 100 + unfreezes_v * 75))

		total_freezes += freezes_v
		total_unfreezes += unfreezes_v
		total_deaths += deaths_v
		total_points += points_v

		var row_color: Color = Color(1.0, 1.0, 0.5) if is_me else Color(0.9, 0.92, 0.95)
		var ping_info: Dictionary = _resolve_ping_display(p, nm_node)
		var av_tex: Texture2D = _resolve_avatar_texture(p, nm_node)
		var av_border: Color = _get_avatar_border_color(p)

		var row = _create_row([
			{"text": display_label,              "weight": FREEZE_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT, "avatar_tex": av_tex, "avatar_border": av_border},
			{"name": "PingCol", "text": str(ping_info["text"]), "weight": FREEZE_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": ping_info["color"]},
			{"text": str(freezes_v),             "weight": FREEZE_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": Color(0.45, 0.90, 1.0) if freezes_v > 0 else row_color},
			{"text": str(unfreezes_v),           "weight": FREEZE_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": Color(0.55, 1.0, 0.65) if unfreezes_v > 0 else row_color},
			{"text": str(deaths_v),              "weight": FREEZE_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(points_v),              "weight": FREEZE_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": COLOR_GOLD if points_v > 0 else row_color}
		], row_color, 14)
		_register_ping_label(row, pid, ping_info)
		_register_avatar_widget(row, pid, p)
		vb.add_child(row)

	vb.add_child(HSeparator.new())
	var summary_row = _create_row([
		{"text": tr("TEAM TOTAL:"),    "weight": FREEZE_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": "",                   "weight": FREEZE_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_freezes),   "weight": FREEZE_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_unfreezes), "weight": FREEZE_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_deaths),    "weight": FREEZE_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_points),    "weight": FREEZE_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER}
	], UI.ACCENT_PRIMARY, 14, true)
	vb.add_child(summary_row)


func _refresh_team_table(vb: VBoxContainer, team_name: String, players_data: Array) -> void:
	if not vb:
		return

	# Удаляем старые строки (первые 3: заголовок секции, шапка, разделитель)
	while vb.get_child_count() > 3:
		var c = vb.get_child(vb.get_child_count() - 1)
		vb.remove_child(c)
		c.queue_free()

	var list: Array = []
	for p in players_data:
		var p_team = p.get("team", "")
		if p_team == team_name:
			list.append(p)

	# Сортировка по голам (убывание), ассистам (убывание), перехватам (ТЗ v0.9 §7.4)
	list.sort_custom(func(a, b):
		var ga = a.get("goals", 0)
		var gb = b.get("goals", 0)
		if ga != gb:
			return ga > gb
		var aa = a.get("assists", 0)
		var ab = b.get("assists", 0)
		if aa != ab:
			return aa > ab
		return a.get("steals", 0) > b.get("steals", 0)
	)

	if list.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = tr("  [No players in team]")
		empty_lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		empty_lbl.add_theme_font_size_override("font_size", 13)
		vb.add_child(empty_lbl)
		return

	var my_id = 1
	if is_inside_tree() and has_node("/root/NetworkManager"):
		my_id = get_node("/root/NetworkManager").my_peer_id

	var total_goals: int = 0
	var total_assists: int = 0
	var total_passes: int = 0
	var total_steals: int = 0
	var total_time_ball: float = 0.0
	var total_deaths: int = 0

	for p in list:
		var pid = p.get("peer_id", 0)
		var is_me = (pid == my_id)
		var p_name = p.get("player_name", tr("Player"))
		if p_name.is_empty():
			p_name = tr("Player %d") % pid
		var display_label = p_name
		if is_me:
			display_label = "► " + display_label + tr(" (You)")

		var goals = p.get("goals", 0)
		var assists = p.get("assists", 0)
		var passes = p.get("passes", 0)
		var steals = p.get("steals", 0)
		var time_b = p.get("time_with_ball", 0.0)
		var deaths = p.get("deaths", 0)

		total_goals += goals
		total_assists += assists
		total_passes += passes
		total_steals += steals
		total_time_ball += time_b
		total_deaths += deaths

		var row_color = Color(1.0, 1.0, 0.5) if is_me else Color(0.9, 0.92, 0.95)
		var nm_node: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
		var ping_info: Dictionary = _resolve_ping_display(p, nm_node)
		var av_tex: Texture2D = _resolve_avatar_texture(p, nm_node)
		var av_border: Color = _get_avatar_border_color(p)

		var row = _create_row([
			{"text": display_label,          "weight": FOOTBALL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT, "avatar_tex": av_tex, "avatar_border": av_border},
			{"name": "PingCol", "text": str(ping_info["text"]), "weight": FOOTBALL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": ping_info["color"]},
			{"text": str(goals),             "weight": FOOTBALL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(assists),           "weight": FOOTBALL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(passes),            "weight": FOOTBALL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(steals),            "weight": FOOTBALL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": _format_time(time_b),   "weight": FOOTBALL_COL_WEIGHTS[6], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(deaths),            "weight": FOOTBALL_COL_WEIGHTS[7], "align": HORIZONTAL_ALIGNMENT_CENTER}
		], row_color, 14)
		_register_ping_label(row, int(pid), ping_info)
		_register_avatar_widget(row, int(pid), p)
		vb.add_child(row)

	# Разделитель перед итогом команды
	var total_sep = HSeparator.new()
	vb.add_child(total_sep)

	# Строка итога команды
	var summary_row = _create_row([
		{"text": tr("TEAM TOTAL:"),             "weight": FOOTBALL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": "",                            "weight": FOOTBALL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_goals),              "weight": FOOTBALL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_assists),            "weight": FOOTBALL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_passes),             "weight": FOOTBALL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_steals),             "weight": FOOTBALL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": _format_time(total_time_ball), "weight": FOOTBALL_COL_WEIGHTS[6], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": str(total_deaths),             "weight": FOOTBALL_COL_WEIGHTS[7], "align": HORIZONTAL_ALIGNMENT_CENTER}
	], Color(0.3, 0.95, 0.5), 14, true)
	vb.add_child(summary_row)

func _reset_duel_panel_header(header_cols: Array) -> void:
	if not vbox_duel:
		return
	while vbox_duel.get_child_count() > 0:
		var c = vbox_duel.get_child(vbox_duel.get_child_count() - 1)
		vbox_duel.remove_child(c)
		c.queue_free()
	var header = _create_row(header_cols, Color(0.75, 0.82, 0.92), 13, false, true)
	vbox_duel.add_child(header)
	vbox_duel.add_child(HSeparator.new())


func _refresh_free_flight_table(players_data: Array) -> void:
	if not vbox_duel:
		return
	_reset_duel_panel_header([
		{"text": tr("PLAYER"),    "weight": FREE_FLIGHT_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": tr("PING"),     "weight": FREE_FLIGHT_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("DEATHS"),   "weight": FREE_FLIGHT_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": "GOD MODE", "weight": FREE_FLIGHT_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
	])
	var nm_node: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	var is_net: bool = nm_node != null and bool(nm_node.get("is_network_active"))
	var god_on: bool = bool(nm_node.get("free_flight_god_mode")) if (is_net and "free_flight_god_mode" in nm_node) else true
	if lbl_title:
		lbl_title.text = tr("FREE FLIGHT  •  GOD MODE: %s") % (tr("ON") if god_on else tr("OFF"))
		lbl_title.add_theme_color_override("font_color", COLOR_GOLD if god_on else Color(0.9, 0.92, 0.95))

	var my_id: int = int(nm_node.my_peer_id) if nm_node else 1
	var count: int = mini(players_data.size(), 8)
	for i in range(count):
		var p = players_data[i]
		var pid: int = int(p.get("peer_id", 0))
		var is_me: bool = (pid == my_id)
		var is_host_p: bool = bool(p.get("is_host", false))
		var p_name: String = str(p.get("player_name", ""))
		if p_name.is_empty():
			p_name = tr("Player %d") % pid
		var display_label: String = p_name
		if is_host_p:
			display_label += tr(" [HOST]")
		if is_me:
			display_label = "► " + display_label + tr(" (You)")
		var deaths: int = int(p.get("deaths", p.get("stat_deaths", 0)))
		var row_color: Color = Color(1.0, 1.0, 0.5) if is_me else Color(0.9, 0.92, 0.95)
		var ping_info: Dictionary = _resolve_ping_display(p, nm_node)
		var av_tex: Texture2D = _resolve_avatar_texture(p, nm_node)
		var av_border: Color = _get_avatar_border_color(p)
		var god_txt: String = tr("ON") if god_on else tr("OFF")
		var god_col: Color = Color(0.35, 0.95, 0.55) if god_on else Color(1.0, 0.55, 0.35)
		var row = _create_row([
			{"text": display_label, "weight": FREE_FLIGHT_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT, "avatar_tex": av_tex, "avatar_border": av_border},
			{"name": "PingCol", "text": str(ping_info["text"]), "weight": FREE_FLIGHT_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": ping_info["color"]},
			{"text": str(deaths), "weight": FREE_FLIGHT_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": god_txt, "weight": FREE_FLIGHT_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": god_col},
		], row_color, 14)
		_register_ping_label(row, pid, ping_info)
		_register_avatar_widget(row, pid, p)
		vbox_duel.add_child(row)


func _refresh_duel_table(players_data: Array, blue_score: int, orange_score: int) -> void:
	if not vbox_duel:
		return

	_reset_duel_panel_header([
		{"text": tr("NICK"),                      "weight": DUEL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": tr("PING"),                     "weight": DUEL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("SCORE"),                     "weight": DUEL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("PREY TIME (S)"),        "weight": DUEL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("HUNTER TIME (S)"),      "weight": DUEL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": tr("DEATHS"),                   "weight": DUEL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER}
	])

	var list: Array = []
	for p in players_data:
		var p_team: String = str(p.get("team", ""))
		var p_score: int = int(p.get("duel_score", orange_score if p_team == "orange" else blue_score))
		var item: Dictionary = p.duplicate()
		item["_duel_score"] = p_score
		list.append(item)

	list.sort_custom(func(a, b):
		return int(a.get("_duel_score", 0)) > int(b.get("_duel_score", 0))
	)
	if list.size() > 2:
		list = list.slice(0, 2)

	if is_end_game_mode and lbl_title:
		if list.size() >= 2 and int(list[0].get("_duel_score", 0)) == int(list[1].get("_duel_score", 0)):
			if duel_title_box:
				duel_title_box.visible = false
			lbl_title.visible = true
			lbl_title.text = tr("DRAW! SCORE: %d") % int(list[0].get("_duel_score", 0))
			lbl_title.add_theme_color_override("font_color", COLOR_GOLD)
		elif not list.is_empty():
			var w_pid: int = int(list[0].get("peer_id", 0))
			var w_name: String = str(list[0].get("player_name", ""))
			if w_name.is_empty():
				w_name = tr("Player %d") % w_pid
			var w_score: int = int(list[0].get("_duel_score", 0))
			if duel_title_box and _duel_winner_name_lbl and _duel_winner_score_lbl:
				lbl_title.visible = false
				duel_title_box.visible = true
				_duel_winner_name_lbl.text = w_name
				_duel_winner_score_lbl.text = "%d" % w_score
			else:
				lbl_title.visible = true
				lbl_title.text = tr("%s WINS WITH SCORE %d") % [w_name, w_score]
				lbl_title.add_theme_color_override("font_color", COLOR_GOLD)
		else:
			if duel_title_box:
				duel_title_box.visible = false
			lbl_title.visible = true
			lbl_title.text = tr("MATCH ENDED")
			lbl_title.add_theme_color_override("font_color", COLOR_GOLD)
	elif lbl_title:
		if duel_title_box:
			duel_title_box.visible = false
		lbl_title.visible = true

	var my_id: int = 1
	if is_inside_tree() and has_node("/root/NetworkManager"):
		my_id = get_node("/root/NetworkManager").my_peer_id

	for i in range(list.size()):
		var p = list[i]
		var pid: int = int(p.get("peer_id", 0))
		var is_me: bool = (pid == my_id)
		var p_name: String = str(p.get("player_name", ""))
		if p_name.is_empty():
			p_name = tr("Player %d") % pid
		var display_label: String = p_name
		if is_me:
			display_label = "► " + display_label + tr(" (You)")

		var d_score: int = int(p.get("_duel_score", 0))
		var runner_sec: float = float(p.get("duel_runner_sec", p.get("stat_duel_runner_sec", 0.0)))
		var chaser_sec: float = float(p.get("duel_chaser_sec", p.get("stat_duel_chaser_sec", 0.0)))
		var deaths: int = int(p.get("deaths", p.get("stat_deaths", 0)))

		var row_color: Color = Color(1.0, 1.0, 0.5) if is_me else Color(0.9, 0.92, 0.95)
		var nm_node: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
		var ping_info: Dictionary = _resolve_ping_display(p, nm_node)
		var av_tex: Texture2D = _resolve_avatar_texture(p, nm_node)
		var av_border: Color = _get_avatar_border_color(p)
		var row = _create_row([
			{"text": display_label,                  "weight": DUEL_COL_WEIGHTS[0], "align": HORIZONTAL_ALIGNMENT_LEFT, "avatar_tex": av_tex, "avatar_border": av_border},
			{"name": "PingCol", "text": str(ping_info["text"]), "weight": DUEL_COL_WEIGHTS[1], "align": HORIZONTAL_ALIGNMENT_CENTER, "color": ping_info["color"]},
			{"text": str(d_score),                   "weight": DUEL_COL_WEIGHTS[2], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(int(round(runner_sec))),    "weight": DUEL_COL_WEIGHTS[3], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(int(round(chaser_sec))),    "weight": DUEL_COL_WEIGHTS[4], "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": str(deaths),                    "weight": DUEL_COL_WEIGHTS[5], "align": HORIZONTAL_ALIGNMENT_CENTER}
		], row_color, 14)
		_register_ping_label(row, pid, ping_info)
		_register_avatar_widget(row, pid, p)
		vbox_duel.add_child(row)


func _get_layout_viewport_size() -> Vector2:
	if size.x >= 320.0 and size.y >= 240.0:
		return size
	if is_inside_tree():
		var vp_sz: Vector2 = get_viewport_rect().size
		if vp_sz.x >= 320.0 and vp_sz.y >= 240.0:
			return vp_sz
	return Vector2(1920.0, 1080.0)


func _on_layout_resized() -> void:
	_apply_responsive_layout()


func _on_visibility_changed() -> void:
	if visible:
		_apply_responsive_layout()


func _on_viewport_size_changed() -> void:
	if not (get_parent() is Control) and is_inside_tree():
		_apply_responsive_layout(get_viewport_rect().size)


func _queue_layout_sync() -> void:
	if _layout_sync_queued:
		return
	_layout_sync_queued = true
	call_deferred("_on_deferred_layout_sync")


func _on_deferred_layout_sync() -> void:
	_layout_sync_queued = false
	if main_panel == null or _root_vbox == null or not is_instance_valid(main_panel):
		return
	var metrics: Dictionary = compute_layout_metrics(_get_layout_viewport_size())
	var inner_w: float = maxf(240.0, float(metrics["panel_w"]) - float(metrics["panel_pad_x"]) * 2.0)
	_sync_scroll_height(metrics, inner_w)


func _update_duel_winner_name_width(inner_w: float, font_size: int) -> void:
	if _duel_winner_name_lbl == null:
		return
	var font: Font = _duel_winner_name_lbl.get_theme_font("font")
	var text_w: float = 0.0
	if font != null:
		text_w = font.get_string_size(_duel_winner_name_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	else:
		text_w = float(_duel_winner_name_lbl.text.length()) * float(font_size) * 0.58
	var cap_w: float = clampf(inner_w * 0.36, 150.0, 380.0)
	_duel_winner_name_lbl.custom_minimum_size = Vector2(minf(ceilf(text_w) + 6.0, cap_w), 0.0)


func _apply_card_style_padding(card_style: StyleBox, pad_x: float, pad_y: float) -> void:
	if card_style == null:
		return
	card_style.content_margin_left = pad_x
	card_style.content_margin_right = pad_x
	card_style.content_margin_top = pad_y
	card_style.content_margin_bottom = pad_y


func _apply_rows_density(vb: VBoxContainer, metrics: Dictionary) -> void:
	if vb == null:
		return
	var hdr_font: int = int(metrics["header_font"])
	var row_font: int = int(metrics["row_font"])
	var hdr_h: float = float(metrics["header_h"])
	var row_h: float = float(metrics["row_h"])
	var row_sep: int = int(metrics["row_sep"])
	var av_px: int = int(metrics["avatar_px"])
	for child in vb.get_children():
		if child is HBoxContainer:
			var row: HBoxContainer = child as HBoxContainer
			var is_hdr: bool = bool(row.get_meta("is_header", false))
			var f_sz: int = hdr_font if is_hdr else row_font
			var c_h: float = hdr_h if is_hdr else row_h
			row.add_theme_constant_override("separation", row_sep)
			for cell in row.get_children():
				if cell is Label:
					var c_lbl: Label = cell as Label
					c_lbl.custom_minimum_size = Vector2(0.0, c_h)
					c_lbl.add_theme_font_size_override("font_size", f_sz)
				elif cell is HBoxContainer:
					var c_box: HBoxContainer = cell as HBoxContainer
					c_box.custom_minimum_size = Vector2(0.0, c_h)
					var av_w: PanelContainer = c_box.get_node_or_null("AvatarWidget") as PanelContainer
					if av_w != null:
						av_w.custom_minimum_size = Vector2(av_px, av_px)
					for sub in c_box.get_children():
						if sub is Label:
							var sub_lbl: Label = sub as Label
							sub_lbl.custom_minimum_size = Vector2(0.0, c_h)
							sub_lbl.add_theme_font_size_override("font_size", f_sz)


func _sync_scroll_height(metrics: Dictionary, inner_w: float) -> void:
	if _root_vbox == null or _scroll == null or _tables_vbox == null:
		return
	var root_sep: float = float(metrics["root_sep"])
	var non_scroll_h: float = 0.0
	var visible_children: int = 0
	for child in _root_vbox.get_children():
		if not (child is Control):
			continue
		var ctrl: Control = child as Control
		if not ctrl.visible:
			continue
		visible_children += 1
		if ctrl == _scroll:
			continue
		non_scroll_h += ctrl.get_combined_minimum_size().y
	if visible_children > 1:
		non_scroll_h += float(visible_children - 1) * root_sep

	var panel_pad_y: float = float(metrics["panel_pad_y"])
	var max_panel_h: float = float(metrics["max_panel_h"])
	var max_scroll_h: float = maxf(100.0, floorf(max_panel_h - panel_pad_y * 2.0 - non_scroll_h))
	var content_h: float = ceilf(_tables_vbox.get_combined_minimum_size().y)
	var desired_scroll_h: float = minf(maxf(content_h + 4.0, 96.0), max_scroll_h)
	var target_min := Vector2(inner_w, desired_scroll_h)
	if not _scroll.custom_minimum_size.is_equal_approx(target_min):
		_scroll.custom_minimum_size = target_min


func _apply_responsive_layout(explicit_vp_size: Vector2 = Vector2.ZERO) -> void:
	if main_panel == null or _root_vbox == null:
		return
	var vp_sz: Vector2 = explicit_vp_size if (explicit_vp_size.x >= 320.0 and explicit_vp_size.y >= 240.0) else _get_layout_viewport_size()
	var metrics: Dictionary = compute_layout_metrics(vp_sz)
	var panel_w: float = float(metrics["panel_w"])
	var pad_x: float = float(metrics["panel_pad_x"])
	var inner_w: float = maxf(240.0, panel_w - pad_x * 2.0)
	var compact: bool = bool(metrics["compact"])

	_current_row_sep = int(metrics["row_sep"])
	_current_row_h = int(metrics["row_h"])
	_current_header_h = int(metrics["header_h"])
	_current_avatar_px = int(metrics["avatar_px"])

	main_panel.custom_minimum_size = Vector2(panel_w, 0.0)
	var panel_sb: StyleBox = _panel_style_compact if compact else _panel_style_normal
	if panel_sb != null:
		main_panel.add_theme_stylebox_override("panel", panel_sb)

	_root_vbox.add_theme_constant_override("separation", int(metrics["root_sep"]))
	if _tables_vbox != null:
		_tables_vbox.add_theme_constant_override("separation", int(metrics["tables_sep"]))

	if lbl_title != null:
		var use_tech_font: bool = _is_tech_win_active or lbl_title.text.length() > 34
		lbl_title.add_theme_font_size_override("font_size", int(metrics["tech_title_font"] if use_tech_font else metrics["title_font"]))

	var d_prefix_font: int = int(metrics["duel_prefix_font"])
	var d_val_font: int = int(metrics["duel_value_font"])
	if _duel_win_prefix_lbl != null:
		_duel_win_prefix_lbl.add_theme_font_size_override("font_size", d_prefix_font)
	if _duel_score_prefix_lbl != null:
		_duel_score_prefix_lbl.add_theme_font_size_override("font_size", d_prefix_font)
	if _duel_winner_name_lbl != null:
		_duel_winner_name_lbl.add_theme_font_size_override("font_size", d_val_font)
		_update_duel_winner_name_width(inner_w, d_val_font)
	if _duel_winner_score_lbl != null:
		_duel_winner_score_lbl.add_theme_font_size_override("font_size", d_val_font)

	if lbl_end_reason != null:
		lbl_end_reason.add_theme_font_size_override("font_size", int(metrics["end_reason_font"]))
	if lbl_score != null:
		lbl_score.add_theme_font_size_override("font_size", int(metrics["score_font"]))
	if lbl_overtime_badge != null:
		lbl_overtime_badge.add_theme_font_size_override("font_size", int(metrics["badge_font"]))

	var c_pad_x: float = float(metrics["card_pad_x"])
	var c_pad_y: float = float(metrics["card_pad_y"])
	var team_title_font: int = int(metrics["team_title_font"])
	var card_sep: int = int(metrics["card_sep"])
	var duel_card_sep: int = int(metrics["duel_card_sep"])

	_apply_card_style_padding(_blue_card_style, c_pad_x, c_pad_y)
	_apply_card_style_padding(_orange_card_style, c_pad_x, c_pad_y)
	_apply_card_style_padding(_duel_card_style, c_pad_x, c_pad_y)

	if _blue_title_lbl != null:
		_blue_title_lbl.add_theme_font_size_override("font_size", team_title_font)
	if _orange_title_lbl != null:
		_orange_title_lbl.add_theme_font_size_override("font_size", team_title_font)

	if vbox_blue != null:
		vbox_blue.add_theme_constant_override("separation", card_sep)
		_apply_rows_density(vbox_blue, metrics)
	if vbox_orange != null:
		vbox_orange.add_theme_constant_override("separation", card_sep)
		_apply_rows_density(vbox_orange, metrics)
	if vbox_duel != null:
		vbox_duel.add_theme_constant_override("separation", duel_card_sep)
		_apply_rows_density(vbox_duel, metrics)

	if bottom_btn_box != null:
		bottom_btn_box.add_theme_constant_override("separation", int(metrics["btn_sep"]))
	var btn_sz := Vector2(float(metrics["btn_w"]), float(metrics["btn_h"]))
	if btn_lobby != null:
		btn_lobby.custom_minimum_size = btn_sz
	if btn_quit != null:
		btn_quit.custom_minimum_size = btn_sz

	_sync_scroll_height(metrics, inner_w)
	_queue_layout_sync()
