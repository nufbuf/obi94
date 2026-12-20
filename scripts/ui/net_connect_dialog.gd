class_name NetConnectDialog
extends Control

const GameRules = preload("res://autoload/game_rules.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const NoiseGrainTex = preload("res://ui/textures/noise_grain.png")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const FreezeSetupScreenScript = preload("res://ui/freeze_setup_screen.gd")

const TEX_DUEL_MODE: Texture2D = preload("res://ui/icons/modes/duel_mode.png")
const TEX_FOOTBALL_MODE: Texture2D = preload("res://ui/icons/modes/football_mode.png")
const TEX_FOOTBALL_1V1: Texture2D = preload("res://ui/icons/modes/football_1v1.png")
const TEX_FOOTBALL_2V2: Texture2D = preload("res://ui/icons/modes/football_2v2.png")
const TEX_FOOTBALL_4V4: Texture2D = preload("res://ui/icons/modes/football_4v4.png")
const TEX_QS_BASE: Texture2D = preload("res://ui/icons/modes/quick_search_base.png")
const TEX_QS_SWEEP: Texture2D = preload("res://ui/icons/modes/quick_search_sweep.png")
const _FONT_NET_BOLD: FontFile = preload("res://ui/fonts/Oswald-Bold.ttf")

# ==============================================================================
# NetConnectDialog: Меню сетевой игры с 3 вкладками и панелью Быстрого поиска
# 1. Список комнат и серверов (Браузер открытых лобби + создание открытой комнаты)
# 2. Закрытая комната (Приватная игра по 6-значному коду OBI-XXX)
# 3. Локальная сеть / Прямой IP (Radmin VPN / ZeroTier / LAN)
# ==============================================================================

signal host_created
signal joined_server
signal cancelled

var name_input: LineEdit = null
var ip_input: LineEdit = null
var recent_servers_opt: OptionButton = null
var lbl_detected_ips: Label = null
var lbl_status: Label = null
var btn_host: Button = null
var btn_join: Button = null
var btn_paste_ip: Button = null
var btn_copy_my_ip: Button = null

# Вкладки и корневая панель
var _root_panel: PanelContainer = null
var _tab_buttons: Array[Button] = []
var _tab_containers: Array[Control] = []
var _current_tab: int = 0
var _tab_fade_tween: Tween = null
var _open_tween: Tween = null
var _popover_tween: Tween = null

var _lbl_net_badge: Label = null
var _net_badge_dot: TextureRect = null
var _header_avatar_widget: PanelContainer = null
var _cloud_config_panel: PanelContainer = null
var _cloud_config_box: HBoxContainer = null
var _cloud_url_input: LineEdit = null
var _vpn_warning_panel: PanelContainer = null
var _lbl_vpn_warning: Label = null
var _lbl_vpn_hint: Label = null

# Левая панель: Дуэль, Футбол (+ поповер 1V1/2V2/4V4), Заморозка, Быстрый поиск
var _btn_duel_mode: ModeCardButton = null
var _btn_football_mode: ModeCardButton = null
var _btn_freeze_mode: ModeCardButton = null
var _btn_quick_match: ModeCardButton = null
var _btn_quick_match_cta: Button = null
var _qm_action_panel: PanelContainer = null
var _qm_action_style_idle: ChamferStyleBox = null
var _qm_action_style_active: ChamferStyleBox = null
var _lbl_football_fmt_badge: Label = null
var _football_popover: PanelContainer = null
var _popover_backdrop: Control = null
var _football_format_btns: Array[ModeCardButton] = []
var _last_football_qm_index: int = 3
var _qm_mode_buttons: Array[Button] = []
var _selected_qm_index: int = 0
var _selected_qm_serious: bool = false
var _btn_qm_casual: Button = null
var _btn_qm_serious: Button = null
var _lbl_qm_type_hint: Label = null
var _qm_info_panel: PanelContainer = null
var _qm_info_style_idle: ChamferStyleBox = null
var _qm_info_style_active: ChamferStyleBox = null
var _lbl_qm_info: Label = null
var _qm_elapsed_sec: float = 0.0

# Вкладка 1: Список комнат
var _opt_room_filter: OptionButton = null
var _opt_room_type_filter: OptionButton = null
var _lbl_rooms_count: Label = null
var _rooms_scroll: ScrollContainer = null
var _rooms_vbox: VBoxContainer = null
var _btn_refresh_rooms: Button = null
var _lbl_auto_refresh: Label = null
var _refresh_cooldown_timer: float = 0.0
var _auto_refresh_flash_timer: float = 0.0
var _last_ui_rooms_fp: String = "__UNINIT__"
var _last_public_rooms_count: int = 0
var _room_name_input: LineEdit = null
var _opt_create_public_mode: OptionButton = null
var _opt_create_public_serious: OptionButton = null

# Кэш стилей карточек комнат (без лишних аллокаций при обновлении списка)
var _room_card_style_normal: ChamferStyleBox = null
var _room_card_style_hover: ChamferStyleBox = null

const REFRESH_COOLDOWN_SEC: float = 1.5
const COPY_FEEDBACK_SEC: float = 1.5

# Вкладка 2: Закрытая комната по коду
var _code_input: LineEdit = null
var _btn_create_private: Button = null
var _btn_join_code: Button = null
var _opt_create_private_mode: OptionButton = null
var _opt_create_private_serious: OptionButton = null

# Вкладка 3: LAN / IP
var _opt_create_lan_serious: OptionButton = null
var _copy_ip_feedback_timer: float = 0.0
var _radmin_guide_panel: PanelContainer = null

var _is_connecting: bool = false
var _connect_timer: SceneTreeTimer = null
var _connect_attempt_id: int = 0
var _status_clear_timer: float = 0.0
var _qm_info_clear_timer: float = 0.0
var _recent_ips: Array[String] = []
var _is_host_handover_jump: bool = false
var _handover_queue_mode: String = ""
var _last_handover_code: String = ""

const RECENT_SERVERS_PATH = "user://recent_servers.cfg"

const QM_MODES = [
	{"key": "duel_1v1", "icon": "bolt", "short": "DUEL", "title": "1v1 — Duel (Tag)", "desc": "Prey scores points by staying close; hunter steals the role", "play_mode": 1, "game_mode": 0, "needed": 2},
	{"key": "football_1v1", "icon": "ball", "short": "1V1", "title": "1v1 — FPV Football", "desc": "1v1 football arena duel with ball and goals (first to 5)", "play_mode": 0, "game_mode": 0, "needed": 2},
	{"key": "football_2v2", "icon": "ball", "short": "2V2", "title": "2v2 — FPV Football", "desc": "Team 2v2 match with passes and steals (7 minutes)", "play_mode": 0, "game_mode": 1, "needed": 4},
	{"key": "football_4v4", "icon": "ball", "short": "4V4", "title": "4v4 — Full Match", "desc": "Classic team FPV Football 4v4 (10 minutes)", "play_mode": 0, "game_mode": 2, "needed": 8},
	{"key": "free_flight", "icon": "globe", "short": "FREE", "title": "Free Flight (up to 8)", "desc": "Free flight with friends on any map with no score or timer", "play_mode": 2, "game_mode": 2, "needed": 1},
	{"key": "freeze_tag", "icon": "snowflake", "short": "FREEZE", "title": "Freeze Tag (up to 4v4)", "desc": "Team rounds with role switching: freeze by touch and rescue teammates", "play_mode": 3, "game_mode": 2, "needed": 2}
]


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
	_load_recent_servers()
	_build_ui()
	_connect_dispatcher_signals()
	visibility_changed.connect(_on_visibility_changed)
	var ss := get_node_or_null("/root/SettingsService")
	if ss != null and ss.has_signal("avatar_settings_changed"):
		if not ss.avatar_settings_changed.is_connected(_refresh_header_avatar):
			ss.avatar_settings_changed.connect(_refresh_header_avatar)


func _exit_tree() -> void:
	var disp := _get_dispatcher()
	if disp and disp.has_method("set_room_browser_active"):
		disp.set_room_browser_active(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_update_auto_refresh_indicator()


func _process(delta: float) -> void:
	if not visible:
		return
	if _refresh_cooldown_timer > 0.0:
		_refresh_cooldown_timer = maxf(0.0, _refresh_cooldown_timer - delta)
		if _btn_refresh_rooms:
			if _refresh_cooldown_timer <= 0.0:
				_btn_refresh_rooms.disabled = false
				_btn_refresh_rooms.text = tr("Refresh list")
			else:
				_btn_refresh_rooms.text = tr("Refresh (%.1fs)") % _refresh_cooldown_timer
	if _auto_refresh_flash_timer > 0.0:
		_auto_refresh_flash_timer = maxf(0.0, _auto_refresh_flash_timer - delta)
		if _auto_refresh_flash_timer <= 0.0:
			_update_auto_refresh_indicator()
	if _copy_ip_feedback_timer > 0.0:
		_copy_ip_feedback_timer = maxf(0.0, _copy_ip_feedback_timer - delta)
		if _copy_ip_feedback_timer <= 0.0 and btn_copy_my_ip:
			btn_copy_my_ip.text = tr("Copy my IP")
			btn_copy_my_ip.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	if _status_clear_timer > 0.0:
		_status_clear_timer -= delta
		if _status_clear_timer <= 0.0 and not _is_connecting and lbl_status:
			lbl_status.text = ""
	if _qm_info_clear_timer > 0.0:
		_qm_info_clear_timer -= delta
		if _qm_info_clear_timer <= 0.0:
			var disp_qm := _get_dispatcher()
			if (not disp_qm or not disp_qm.is_searching_quick_match) and _lbl_qm_info:
				_lbl_qm_info.text = tr("Ready for quick match")
				_apply_qm_info_panel_state(false)
	var disp := _get_dispatcher()
	if disp and disp.is_searching_quick_match:
		_qm_elapsed_sec += delta
		var mins: int = int(_qm_elapsed_sec) / 60
		var secs: int = int(_qm_elapsed_sec) % 60
		if _lbl_qm_info:
			_lbl_qm_info.text = tr("Searching for players... (%02d:%02d)") % [mins, secs]


func _get_dispatcher() -> Node:
	if is_inside_tree() and has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		if "dispatcher" in nm and nm.dispatcher != null:
			return nm.dispatcher
	return null


func _connect_dispatcher_signals() -> void:
	var disp := _get_dispatcher()
	if disp == null:
		return
	if not disp.dispatcher_status_changed.is_connected(_on_dispatcher_status_changed):
		disp.dispatcher_status_changed.connect(_on_dispatcher_status_changed)
	if not disp.rooms_updated.is_connected(_on_rooms_updated):
		disp.rooms_updated.connect(_on_rooms_updated)
	if disp.has_signal("room_browser_checked") and not disp.room_browser_checked.is_connected(_on_room_browser_checked):
		disp.room_browser_checked.connect(_on_room_browser_checked)
	if not disp.room_join_target_ready.is_connected(_on_room_join_target_ready):
		disp.room_join_target_ready.connect(_on_room_join_target_ready)
	if not disp.room_error_received.is_connected(_on_room_error_received):
		disp.room_error_received.connect(_on_room_error_received)
	if not disp.quick_match_status.is_connected(_on_quick_match_status):
		disp.quick_match_status.connect(_on_quick_match_status)
	if not disp.stun_resolved.is_connected(_on_stun_resolved):
		disp.stun_resolved.connect(_on_stun_resolved)


func _sync_room_browser_active() -> void:
	var disp := _get_dispatcher()
	if disp and disp.has_method("set_room_browser_active"):
		disp.set_room_browser_active(visible and _current_tab == 0 and not _is_connecting)
	_update_auto_refresh_indicator()


func _on_visibility_changed() -> void:
	if visible:
		_is_connecting = false
		_sync_qm_mode_from_game_rules()
		if name_input and has_node("/root/SettingsService"):
			name_input.text = get_node("/root/SettingsService").player_name
		_refresh_header_avatar()
		_refresh_detected_ips()
		_refresh_vpn_warning()
		var disp := _get_dispatcher()
		if disp:
			disp.connect_dispatcher()
			_sync_room_browser_active()
			if _current_tab == 0:
				disp.request_room_list()
			_update_dispatcher_badge()
		if has_node("/root/NetworkManager"):
			var nm_probe = get_node("/root/NetworkManager")
			if nm_probe.has_method("probe_upnp_availability"):
				nm_probe.probe_upnp_availability()
		_play_open_fade()
	else:
		_close_football_popover()
		var disp := _get_dispatcher()
		if disp:
			if disp.has_method("set_room_browser_active"):
				disp.set_room_browser_active(false)
			if disp.is_searching_quick_match:
				disp.cancel_quick_match()
				_update_qm_ui(false, "")
		_update_auto_refresh_indicator()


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


func _load_recent_servers() -> void:
	_recent_ips.clear()
	var cfg = ConfigFile.new()
	if cfg.load(RECENT_SERVERS_PATH) == OK:
		var arr = cfg.get_value("history", "ips", [])
		for s in arr:
			if s is String and not s.is_empty() and not _recent_ips.has(s):
				_recent_ips.append(s)
	if _recent_ips.is_empty():
		_recent_ips.append("127.0.0.1")


func _save_recent_servers() -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("history", "ips", _recent_ips)
	cfg.save(RECENT_SERVERS_PATH)


func _add_recent_ip(ip: String) -> void:
	var clean = ip.strip_edges()
	if clean.is_empty():
		return
	if _recent_ips.has(clean):
		_recent_ips.erase(clean)
	_recent_ips.push_front(clean)
	if _recent_ips.size() > 8:
		_recent_ips.resize(8)
	_save_recent_servers()
	_refresh_recent_options()


func _refresh_recent_options() -> void:
	if not recent_servers_opt:
		return
	recent_servers_opt.clear()
	recent_servers_opt.add_item(tr("— Recent servers —"))
	for ip in _recent_ips:
		recent_servers_opt.add_item(ip)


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


func _apply_chamfer_btn_styles(btn: Button, fill_norm: Color, border_norm: Color, fill_hover: Color, border_hover: Color, text_norm: Color, text_hover: Color, cut: float = UI.CUT_SM, pad_x: float = 14.0, pad_y: float = 6.0) -> void:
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


func _ensure_room_card_styles() -> void:
	if _room_card_style_normal == null:
		_room_card_style_normal = _make_chamfer_style(UI.BG_PANEL, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 10.0)
	if _room_card_style_hover == null:
		_room_card_style_hover = _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_HOVER, 2.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 10.0)


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_tab_buttons.clear()
	_tab_containers.clear()
	_qm_mode_buttons.clear()

	theme = UITheme
	_ensure_room_card_styles()

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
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

	var main_hbox := HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", UI.SPACE_24)
	_root_panel.add_child(main_hbox)

	var left_sidebar := _build_left_sidebar()
	main_hbox.add_child(left_sidebar)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", UI.SPACE_16)
	main_hbox.add_child(vbox)

	# --- Единая шапка правой зоны: заголовок, статус облака, аватар + ник ---
	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(header_hbox)

	var title := Label.new()
	title.text = tr("MULTIPLAYER")
	title.theme_type_variation = &"LabelSection"
	header_hbox.add_child(title)

	var ver_pill := PanelContainer.new()
	ver_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ver_pill.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.0, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 8.0, 4.0))
	header_hbox.add_child(ver_pill)

	var lbl_ver := Label.new()
	lbl_ver.text = "v%s" % GameRules.GAME_VERSION
	lbl_ver.add_theme_font_size_override("font_size", 13)
	lbl_ver.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	ver_pill.add_child(lbl_ver)

	var net_pill := PanelContainer.new()
	net_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	net_pill.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.0, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 4.0))
	header_hbox.add_child(net_pill)

	var net_hb := HBoxContainer.new()
	net_hb.add_theme_constant_override("separation", 6)
	net_pill.add_child(net_hb)

	_net_badge_dot = UIIcons.make_icon_rect("dot_green", 10, Color(0.45, 0.92, 0.65))
	_net_badge_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	net_hb.add_child(_net_badge_dot)

	_lbl_net_badge = Label.new()
	_lbl_net_badge.text = tr("Dispatcher: Auto")
	_lbl_net_badge.add_theme_font_size_override("font_size", 14)
	_lbl_net_badge.add_theme_color_override("font_color", Color(0.45, 0.92, 0.65))
	net_hb.add_child(_lbl_net_badge)

	var btn_cloud_cfg := Button.new()
	btn_cloud_cfg.text = tr("Cloud")
	UIIcons.set_button_icon(btn_cloud_cfg, "settings", 16)
	btn_cloud_cfg.tooltip_text = tr("Configure Cloudflare Worker dispatcher URL (optional)")
	btn_cloud_cfg.custom_minimum_size = Vector2(106, 36)
	btn_cloud_cfg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_cloud_cfg.add_theme_font_size_override("font_size", 14)
	_apply_chamfer_btn_styles(btn_cloud_cfg, UI.BG_PANEL, UI.BORDER_DEFAULT, UI.BG_PANEL_ALT, UI.BORDER_HOVER, UI.TEXT_SECONDARY, UI.TEXT_PRIMARY, UI.CUT_TOOLTIP, 10.0, 4.0)
	btn_cloud_cfg.pressed.connect(func():
		if _cloud_config_panel:
			_cloud_config_panel.visible = not _cloud_config_panel.visible
			if _cloud_config_box:
				_cloud_config_box.visible = _cloud_config_panel.visible
	)
	header_hbox.add_child(btn_cloud_cfg)

	var hdr_spacer := Control.new()
	hdr_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(hdr_spacer)

	# Блок пилота в шапке: аватарка + подпись НИК + поле ввода ника
	var pilot_box := HBoxContainer.new()
	pilot_box.add_theme_constant_override("separation", 8)
	pilot_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_hbox.add_child(pilot_box)

	AvatarServiceScript.ensure_local_loaded()
	var init_av_tex: Texture2D = AvatarServiceScript.get_local_texture() if AvatarServiceScript.has_local_avatar() else AvatarServiceScript.get_default_texture(false)
	_header_avatar_widget = AvatarServiceScript.build_avatar_widget(init_av_tex, 36, UI.ACCENT_PRIMARY)
	_header_avatar_widget.tooltip_text = tr("Your network avatar (configured in Settings → Avatar)")
	pilot_box.add_child(_header_avatar_widget)

	var lbl_name := Label.new()
	lbl_name.text = tr("NICK:")
	lbl_name.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_name.add_theme_font_size_override("font_size", 15)
	lbl_name.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pilot_box.add_child(lbl_name)

	name_input = LineEdit.new()
	name_input.max_length = 20
	name_input.placeholder_text = tr("Player nickname...")
	name_input.custom_minimum_size = Vector2(220, 38)
	name_input.add_theme_font_size_override("font_size", 16)
	if is_inside_tree():
		if has_node("/root/SettingsService"):
			name_input.text = get_node("/root/SettingsService").player_name
		elif has_node("/root/NetworkManager"):
			name_input.text = get_node("/root/NetworkManager").my_player_name
	pilot_box.add_child(name_input)

	# Скрываемая строка настройки Cloudflare Worker URL
	_cloud_config_panel = PanelContainer.new()
	_cloud_config_panel.visible = false
	_cloud_config_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 8.0))
	vbox.add_child(_cloud_config_panel)

	_cloud_config_box = HBoxContainer.new()
	_cloud_config_box.visible = false
	_cloud_config_box.add_theme_constant_override("separation", 10)
	_cloud_config_panel.add_child(_cloud_config_box)

	var lbl_cf := Label.new()
	lbl_cf.text = "Cloudflare WS URL:"
	lbl_cf.add_theme_font_size_override("font_size", 14)
	lbl_cf.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_cloud_config_box.add_child(lbl_cf)

	_cloud_url_input = LineEdit.new()
	_cloud_url_input.placeholder_text = tr("wss://obi94-lobby.your-name.workers.dev (empty = local auto mode)")
	_cloud_url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cloud_url_input.custom_minimum_size = Vector2(0, 36)
	var disp_init := _get_dispatcher()
	if disp_init:
		_cloud_url_input.text = disp_init.cloudflare_ws_url
	_cloud_config_box.add_child(_cloud_url_input)

	var btn_save_cf := Button.new()
	btn_save_cf.text = tr("Apply")
	btn_save_cf.custom_minimum_size = Vector2(115, 36)
	btn_save_cf.add_theme_font_size_override("font_size", 14)
	_apply_chamfer_btn_styles(btn_save_cf, UI.BG_PANEL, UI.ACCENT_PRIMARY, UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY_HOVER, UI.ACCENT_PRIMARY, UI.TEXT_PRIMARY, UI.CUT_TOOLTIP, 12.0, 4.0)
	btn_save_cf.pressed.connect(func():
		var d := _get_dispatcher()
		if d and _cloud_url_input:
			d.save_cloudflare_url(_cloud_url_input.text)
			_cloud_config_box.visible = false
			_cloud_config_panel.visible = false
	)
	_cloud_config_box.add_child(btn_save_cf)

	# --- Предупреждение при активном коммерческом/туннельном VPN ---
	_vpn_warning_panel = PanelContainer.new()
	_vpn_warning_panel.visible = false
	_vpn_warning_panel.add_theme_stylebox_override("panel", _make_chamfer_style(Color(0.24, 0.14, 0.03, 0.92), Color(1.0, 0.68, 0.15, 0.95), 2.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 8.0))
	vbox.add_child(_vpn_warning_panel)

	var vpn_hbox := HBoxContainer.new()
	vpn_hbox.add_theme_constant_override("separation", 10)
	_vpn_warning_panel.add_child(vpn_hbox)

	var vpn_icon := UIIcons.make_icon_rect("warning", 20, Color(1.0, 0.78, 0.2))
	vpn_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vpn_hbox.add_child(vpn_icon)

	_lbl_vpn_warning = Label.new()
	_lbl_vpn_warning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_vpn_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_vpn_warning.add_theme_font_size_override("font_size", 14)
	_lbl_vpn_warning.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	vpn_hbox.add_child(_lbl_vpn_warning)

	var btn_recheck_vpn := Button.new()
	btn_recheck_vpn.text = tr("Check")
	btn_recheck_vpn.custom_minimum_size = Vector2(104, 34)
	btn_recheck_vpn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_recheck_vpn.add_theme_font_size_override("font_size", 13)
	_apply_chamfer_btn_styles(btn_recheck_vpn, UI.BG_PANEL, Color(1.0, 0.68, 0.15, 0.8), UI.BG_PANEL_ALT, UI.BORDER_HOVER, Color(1.0, 0.88, 0.55), UI.TEXT_PRIMARY, UI.CUT_TOOLTIP, 10.0, 4.0)
	btn_recheck_vpn.pressed.connect(_refresh_vpn_warning)
	vpn_hbox.add_child(btn_recheck_vpn)

	# --- Панель 3 вкладок в стилистике Acid Volt (раздел 6.6 STYLE.md) ---
	var tabs_hbox := HBoxContainer.new()
	tabs_hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(tabs_hbox)

	var tab_titles: Array[String] = [
		tr("Room List"),
		tr("Private Room"),
		tr("LAN / IP")
	]
	var tab_icons: Array[String] = ["clipboard", "lock", "network"]
	for i in range(tab_titles.size()):
		var tb := Button.new()
		tb.text = tab_titles[i]
		UIIcons.set_button_icon(tb, tab_icons[i], 18)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, UI.TAB_H)
		tb.add_theme_font_override("font", _FONT_NET_BOLD)
		tb.add_theme_font_size_override("font_size", 18)
		var tab_idx := i
		tb.pressed.connect(func(): _switch_tab(tab_idx))
		tabs_hbox.add_child(tb)
		_tab_buttons.append(tb)

	# Контейнер содержимого вкладок
	var content_holder := MarginContainer.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(content_holder)

	var tab_rooms := _build_tab_server_browser()
	var tab_private := _build_tab_private_room()
	var tab_lan := _build_tab_lan_ip()

	for tc in [tab_rooms, tab_private, tab_lan]:
		tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content_holder.add_child(tc)
		_tab_containers.append(tc)

	_build_football_popover()

	# --- Статус и нижняя панель (Назад слева + подсказка справа) ---
	lbl_status = Label.new()
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_status.add_theme_font_size_override("font_size", 14)
	lbl_status.add_theme_color_override("font_color", UI.STATE_DANGER)
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl_status)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	vbox.add_child(footer)

	var btn_back := MenuButtonScene.instantiate() as AcidMenuButton
	btn_back.text = tr("BACK")
	btn_back.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_back.pressed.connect(func():
		_close_football_popover()
		var d := _get_dispatcher()
		if d and d.is_searching_quick_match:
			d.cancel_quick_match()
		cancelled.emit()
	)
	footer.add_child(btn_back)

	var hint_hbox := HBoxContainer.new()
	hint_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_hbox.alignment = BoxContainer.ALIGNMENT_END
	hint_hbox.add_theme_constant_override("separation", 8)
	footer.add_child(hint_hbox)

	var hint_icon := UIIcons.make_icon_rect("info", 16, UI.TEXT_SECONDARY)
	hint_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_hbox.add_child(hint_icon)

	_lbl_vpn_hint = Label.new()
	_lbl_vpn_hint.text = tr("For a stable online connection, disable VPN (you can keep Radmin VPN for the LAN tab).")
	_lbl_vpn_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_vpn_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_vpn_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_vpn_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_vpn_hint.add_theme_font_size_override("font_size", 13)
	_lbl_vpn_hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	hint_hbox.add_child(_lbl_vpn_hint)

	_switch_tab(0)
	_sync_qm_mode_from_game_rules()
	_refresh_vpn_warning()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _football_popover and _football_popover.visible:
			_close_football_popover()
			return
		var d := _get_dispatcher()
		if d and d.is_searching_quick_match:
			d.cancel_quick_match()
		cancelled.emit()


func _update_tab_titles() -> void:
	if _tab_buttons.is_empty():
		return
	var rooms_title := tr("Room List (%d)") % _last_public_rooms_count if _last_public_rooms_count > 0 else tr("Room List")
	_tab_buttons[0].text = rooms_title


func _switch_tab(idx: int) -> void:
	_close_football_popover()
	_current_tab = clampi(idx, 0, _tab_containers.size() - 1)
	for i in range(_tab_containers.size()):
		var tc: Control = _tab_containers[i]
		tc.visible = (i == _current_tab)
		if i == _current_tab:
			if is_inside_tree():
				if _tab_fade_tween != null and _tab_fade_tween.is_valid():
					_tab_fade_tween.kill()
				tc.modulate.a = 0.0
				_tab_fade_tween = create_tween()
				_tab_fade_tween.set_ease(Tween.EASE_OUT)
				_tab_fade_tween.set_trans(Tween.TRANS_QUAD)
				_tab_fade_tween.tween_property(tc, "modulate:a", 1.0, UI.ANIM_FAST)
			else:
				tc.modulate.a = 1.0

	for i in range(_tab_buttons.size()):
		var b := _tab_buttons[i]
		var active := (i == _current_tab)
		var st := ChamferStyleBox.new()
		st.fill_color = UI.BG_PANEL_ALT if active else UI.BG_PANEL
		st.border_color = UI.BORDER_HOVER if active else UI.BORDER_DEFAULT
		st.border_width = 1.5
		st.cut_size = UI.CUT_SM
		st.cut_corners = ChamferStyleBox.CornerMask.TOP_ONLY
		st.bottom_edge_height = 4.0 if active else 0.0
		st.bottom_edge_color = UI.ACCENT_PRIMARY
		st.content_margin_left = 12.0
		st.content_margin_right = 12.0
		st.content_margin_top = 8.0
		st.content_margin_bottom = 8.0

		var st_hover := ChamferStyleBox.new()
		st_hover.fill_color = UI.BG_PANEL_ALT
		st_hover.border_color = UI.BORDER_HOVER
		st_hover.border_width = 1.5
		st_hover.cut_size = UI.CUT_SM
		st_hover.cut_corners = ChamferStyleBox.CornerMask.TOP_ONLY
		st_hover.bottom_edge_height = 4.0
		st_hover.bottom_edge_color = UI.ACCENT_PRIMARY if active else UI.BORDER_DEFAULT
		st_hover.content_margin_left = 12.0
		st_hover.content_margin_right = 12.0
		st_hover.content_margin_top = 8.0
		st_hover.content_margin_bottom = 8.0

		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st_hover)
		b.add_theme_stylebox_override("focus", st_hover)
		b.add_theme_stylebox_override("pressed", st)
		b.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if active else UI.TEXT_SECONDARY)
		b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY if active else UI.TEXT_PRIMARY)
		b.add_theme_color_override("font_focus_color", UI.ACCENT_PRIMARY if active else UI.TEXT_PRIMARY)

	if not _is_connecting and lbl_status:
		lbl_status.text = ""
		_status_clear_timer = 0.0
	_sync_room_browser_active()
	if _current_tab == 0:
		var d := _get_dispatcher()
		if d:
			d.request_room_list()
			_populate_rooms_table(d.cached_rooms)


# ==============================================================================
# ЛЕВАЯ ПАНЕЛЬ: ДУЭЛЬ / ФУТБОЛ (1V1, 2V2, 4V4) / БЫСТРЫЙ ПОИСК
# ==============================================================================
func _build_left_sidebar() -> Control:
	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(304, 0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, UI.BORDER_DEFAULT, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 16.0, 14.0))

	var side_vb := VBoxContainer.new()
	side_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	side_vb.add_theme_constant_override("separation", 8)
	side_panel.add_child(side_vb)

	# Заголовок левой панели «БЫСТРЫЙ ПОИСК»
	var hdr_box := VBoxContainer.new()
	hdr_box.add_theme_constant_override("separation", 6)
	side_vb.add_child(hdr_box)

	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(0, 3)
	accent_bar.color = UI.ACCENT_PRIMARY
	hdr_box.add_child(accent_bar)

	var lbl_hdr := Label.new()
	lbl_hdr.text = tr("QUICK MATCH")
	lbl_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_hdr.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_hdr.add_theme_font_size_override("font_size", 20)
	lbl_hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	hdr_box.add_child(lbl_hdr)

	var sep := HSeparator.new()
	hdr_box.add_child(sep)

	# Сегментированный переключатель Обычная / Серьёзная в общей chamfer-рамке
	var seg_frame := PanelContainer.new()
	seg_frame.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 3.0, 3.0))
	side_vb.add_child(seg_frame)

	var type_hb := HBoxContainer.new()
	type_hb.add_theme_constant_override("separation", 4)
	seg_frame.add_child(type_hb)

	_btn_qm_casual = Button.new()
	_btn_qm_casual.text = tr("Casual")
	_btn_qm_casual.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_qm_casual.custom_minimum_size = Vector2(0, 34)
	_btn_qm_casual.add_theme_font_override("font", _FONT_NET_BOLD)
	_btn_qm_casual.add_theme_font_size_override("font_size", 14)
	_btn_qm_casual.tooltip_text = tr("Casual match: leave freely, bots allowed")
	_btn_qm_casual.pressed.connect(func():
		_close_football_popover()
		_set_qm_serious(false)
	)
	type_hb.add_child(_btn_qm_casual)

	_btn_qm_serious = Button.new()
	_btn_qm_serious.text = tr("Serious")
	_btn_qm_serious.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_qm_serious.custom_minimum_size = Vector2(0, 34)
	_btn_qm_serious.add_theme_font_override("font", _FONT_NET_BOLD)
	_btn_qm_serious.add_theme_font_size_override("font_size", 14)
	_btn_qm_serious.tooltip_text = tr("Serious match: leaving mid-match = Leave loss, no bots")
	_btn_qm_serious.pressed.connect(func():
		_close_football_popover()
		_set_qm_serious(true)
	)
	type_hb.add_child(_btn_qm_serious)

	_lbl_qm_type_hint = Label.new()
	_lbl_qm_type_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_qm_type_hint.add_theme_font_size_override("font_size", 12)
	side_vb.add_child(_lbl_qm_type_hint)
	_update_qm_serious_ui()

	var lbl_mode_cap := Label.new()
	lbl_mode_cap.text = tr("SELECT MODE")
	lbl_mode_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_mode_cap.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_mode_cap.add_theme_font_size_override("font_size", 12)
	lbl_mode_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	side_vb.add_child(lbl_mode_cap)

	var btns_vb := VBoxContainer.new()
	btns_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btns_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	btns_vb.add_theme_constant_override("separation", 8)
	side_vb.add_child(btns_vb)

	_btn_duel_mode = ModeCardButton.new()
	_btn_duel_mode.custom_minimum_size = Vector2(260, 120)
	_btn_duel_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_duel_mode.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_btn_duel_mode.setup("", "", TEX_DUEL_MODE, 110)
	_btn_duel_mode.auto_fit_icon = true
	_btn_duel_mode.tooltip_text = tr("Mode: 1v1 Duel")
	_btn_duel_mode.pressed.connect(func():
		_close_football_popover()
		_select_qm_mode(0)
	)
	btns_vb.add_child(_btn_duel_mode)

	_btn_football_mode = ModeCardButton.new()
	_btn_football_mode.custom_minimum_size = Vector2(260, 120)
	_btn_football_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_football_mode.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_btn_football_mode.setup("", "", TEX_FOOTBALL_MODE, 110)
	_btn_football_mode.auto_fit_icon = true
	_btn_football_mode.tooltip_text = tr("Mode: Football (click to choose 1V1 / 2V2 / 4V4)")
	_btn_football_mode.pressed.connect(_toggle_football_popover)
	btns_vb.add_child(_btn_football_mode)

	var arrow_lbl := Label.new()
	arrow_lbl.text = "▸"
	arrow_lbl.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	arrow_lbl.offset_left = -16.0
	arrow_lbl.offset_right = -4.0
	arrow_lbl.offset_top = -14.0
	arrow_lbl.offset_bottom = 14.0
	arrow_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow_lbl.add_theme_font_size_override("font_size", 18)
	arrow_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	arrow_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_football_mode.add_child(arrow_lbl)

	# Бейдж выбранного формата футбола внизу карточки
	var fmt_badge_panel := PanelContainer.new()
	fmt_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fmt_badge_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fmt_badge_panel.offset_left = -52.0
	fmt_badge_panel.offset_top = -28.0
	fmt_badge_panel.offset_right = -8.0
	fmt_badge_panel.offset_bottom = -8.0
	fmt_badge_panel.add_theme_stylebox_override("panel", _make_chamfer_style(Color("#0C0D10"), UI.BORDER_DEFAULT, 1.0, UI.CUT_XS, ChamferStyleBox.CornerMask.ALL, false, 6.0, 2.0))
	_btn_football_mode.add_child(fmt_badge_panel)

	_lbl_football_fmt_badge = Label.new()
	_lbl_football_fmt_badge.text = "4V4"
	_lbl_football_fmt_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_football_fmt_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_football_fmt_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_football_fmt_badge.add_theme_font_override("font", _FONT_NET_BOLD)
	_lbl_football_fmt_badge.add_theme_font_size_override("font_size", 12)
	_lbl_football_fmt_badge.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	fmt_badge_panel.add_child(_lbl_football_fmt_badge)

	_btn_freeze_mode = ModeCardButton.new()
	_btn_freeze_mode.custom_minimum_size = Vector2(260, 120)
	_btn_freeze_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_freeze_mode.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_btn_freeze_mode.setup("", tr("FREEZE TAG"), FreezeSetupScreenScript.get_mode_icon_texture(), 92)
	_btn_freeze_mode.auto_fit_icon = true
	_btn_freeze_mode.tooltip_text = tr("Mode: Freeze Tag (up to 4v4)")
	_btn_freeze_mode.pressed.connect(func():
		_close_football_popover()
		_select_qm_mode(5)
	)
	btns_vb.add_child(_btn_freeze_mode)

	var action_sep := HSeparator.new()
	side_vb.add_child(action_sep)

	_qm_action_style_idle = _make_chamfer_style(Color("#141C10"), UI.ACCENT_PRIMARY, 2.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, true, 10.0, 10.0)
	_qm_action_style_active = _make_chamfer_style(Color("#24120E"), Color(1.0, 0.42, 0.21), 2.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, true, 10.0, 10.0)

	_qm_action_panel = PanelContainer.new()
	_qm_action_panel.add_theme_stylebox_override("panel", _qm_action_style_idle)
	side_vb.add_child(_qm_action_panel)

	var action_hb := HBoxContainer.new()
	action_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	action_hb.add_theme_constant_override("separation", 10)
	_qm_action_panel.add_child(action_hb)

	_btn_quick_match = ModeCardButton.new()
	_btn_quick_match.custom_minimum_size = Vector2(72, 72)
	_btn_quick_match.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_quick_match.dim_when_unselected = false
	_btn_quick_match.setup("", "", TEX_QS_BASE, 56)
	_btn_quick_match.setup_radar_sweep(TEX_QS_SWEEP, Vector2(0.5, 0.5), 1.0)
	_btn_quick_match.tooltip_text = tr("Quick match search (click to start / cancel)")
	_btn_quick_match.pressed.connect(func():
		_close_football_popover()
		_on_quick_match_pressed()
	)
	action_hb.add_child(_btn_quick_match)

	_btn_quick_match_cta = Button.new()
	_btn_quick_match_cta.text = tr("FIND MATCH")
	_btn_quick_match_cta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_quick_match_cta.custom_minimum_size = Vector2(0, 72)
	_btn_quick_match_cta.add_theme_font_override("font", _FONT_NET_BOLD)
	_btn_quick_match_cta.add_theme_font_size_override("font_size", 18)
	_btn_quick_match_cta.tooltip_text = tr("Start or cancel quick match search")
	_apply_chamfer_btn_styles(_btn_quick_match_cta, Color("#1E2C12"), UI.ACCENT_PRIMARY, Color("#283B18"), UI.ACCENT_PRIMARY_HOVER, UI.ACCENT_PRIMARY, Color.WHITE, UI.CUT_SM, 10.0, 8.0)
	_btn_quick_match_cta.pressed.connect(func():
		_close_football_popover()
		_on_quick_match_pressed()
	)
	action_hb.add_child(_btn_quick_match_cta)

	_qm_info_style_idle = _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.0, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 6.0)
	_qm_info_style_active = _make_chamfer_style(Color("#1A1E14"), UI.ACCENT_PRIMARY, 1.5, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 6.0)

	_qm_info_panel = PanelContainer.new()
	_qm_info_panel.add_theme_stylebox_override("panel", _qm_info_style_idle)
	side_vb.add_child(_qm_info_panel)

	_lbl_qm_info = Label.new()
	_lbl_qm_info.text = tr("Ready for quick match")
	_lbl_qm_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_qm_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_qm_info.custom_minimum_size = Vector2(180, 0)
	_lbl_qm_info.add_theme_font_size_override("font_size", 13)
	_lbl_qm_info.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_qm_info_panel.add_child(_lbl_qm_info)

	return side_panel


func _build_football_popover() -> void:
	_popover_backdrop = Control.new()
	_popover_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popover_backdrop.z_index = 19
	_popover_backdrop.visible = false
	_popover_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_popover_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_close_football_popover()
	)
	add_child(_popover_backdrop)

	_football_popover = PanelContainer.new()
	_football_popover.z_index = 20
	_football_popover.visible = false
	_football_popover.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, UI.ACCENT_PRIMARY, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 14.0, 12.0))
	add_child(_football_popover)

	var pop_vb := VBoxContainer.new()
	pop_vb.add_theme_constant_override("separation", 8)
	_football_popover.add_child(pop_vb)

	var pop_title := Label.new()
	pop_title.text = tr("SELECT FOOTBALL FORMAT")
	pop_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop_title.add_theme_font_override("font", _FONT_NET_BOLD)
	pop_title.add_theme_font_size_override("font_size", 15)
	pop_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	pop_vb.add_child(pop_title)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	pop_vb.add_child(hb)

	_football_format_btns.clear()
	var fmt_data: Array = [
		{"idx": 1, "tex": TEX_FOOTBALL_1V1, "tip": tr("Football 1v1")},
		{"idx": 2, "tex": TEX_FOOTBALL_2V2, "tip": tr("Football 2v2")},
		{"idx": 3, "tex": TEX_FOOTBALL_4V4, "tip": tr("Football 4v4")}
	]
	for item in fmt_data:
		var fb := ModeCardButton.new()
		fb.custom_minimum_size = Vector2(116, 116)
		fb.setup("", "", item["tex"], 92)
		fb.tooltip_text = str(item["tip"])
		var target_idx: int = int(item["idx"])
		fb.pressed.connect(func():
			_select_qm_mode(target_idx)
			_close_football_popover()
		)
		hb.add_child(fb)
		_football_format_btns.append(fb)


func _toggle_football_popover() -> void:
	if _football_popover == null:
		return
	if _football_popover.visible:
		_close_football_popover()
		return
	if _popover_backdrop:
		_popover_backdrop.visible = true
	_football_popover.visible = true
	if _btn_football_mode:
		_football_popover.global_position = _btn_football_mode.global_position + Vector2(_btn_football_mode.size.x + 14.0, -8.0)
	if is_inside_tree():
		if _popover_tween != null and _popover_tween.is_valid():
			_popover_tween.kill()
		_football_popover.pivot_offset = Vector2(0.0, _football_popover.size.y * 0.5)
		_football_popover.modulate.a = 0.0
		_football_popover.scale = Vector2(0.94, 0.94)
		_popover_tween = create_tween()
		_popover_tween.set_parallel(true)
		_popover_tween.set_ease(Tween.EASE_OUT)
		_popover_tween.set_trans(Tween.TRANS_QUAD)
		_popover_tween.tween_property(_football_popover, "modulate:a", 1.0, UI.ANIM_OPEN)
		_popover_tween.tween_property(_football_popover, "scale", Vector2.ONE, UI.ANIM_OPEN)


func _close_football_popover() -> void:
	if _popover_tween != null and _popover_tween.is_valid():
		_popover_tween.kill()
	if _football_popover:
		_football_popover.visible = false
		_football_popover.modulate.a = 1.0
		_football_popover.scale = Vector2.ONE
	if _popover_backdrop:
		_popover_backdrop.visible = false


func _football_tex_for_index(idx: int) -> Texture2D:
	match idx:
		1: return TEX_FOOTBALL_1V1
		2: return TEX_FOOTBALL_2V2
		3: return TEX_FOOTBALL_4V4
		_: return TEX_FOOTBALL_MODE


func _select_qm_mode(idx: int) -> void:
	var new_idx := clampi(idx, 0, QM_MODES.size() - 1)
	var changed := (new_idx != _selected_qm_index)
	_selected_qm_index = new_idx
	if _selected_qm_index >= 1 and _selected_qm_index <= 3:
		_last_football_qm_index = _selected_qm_index

	var disp := _get_dispatcher()
	if changed and disp and disp.is_searching_quick_match:
		disp.cancel_quick_match()
		_update_qm_ui(false, tr("Search cancelled: mode changed"))

	var m: Dictionary = QM_MODES[_selected_qm_index]
	GameRules.play_mode = int(m["play_mode"]) as GameRules.PlayMode
	GameRules.current_mode = int(m["game_mode"]) as GameRules.GameMode
	if _opt_create_public_mode and _opt_create_public_mode.selected != _selected_qm_index:
		_opt_create_public_mode.selected = _selected_qm_index
	if _opt_create_private_mode and _opt_create_private_mode.selected != _selected_qm_index:
		_opt_create_private_mode.selected = _selected_qm_index

	_sync_serious_controls_for_mode()

	var is_duel := (_selected_qm_index == 0)
	var is_football := (_selected_qm_index >= 1 and _selected_qm_index <= 3)
	var is_freeze := (_selected_qm_index == 5)
	if _btn_duel_mode:
		_btn_duel_mode.is_selected = is_duel
	if _btn_football_mode:
		_btn_football_mode.is_selected = is_football
		_btn_football_mode.set_icon_texture(_football_tex_for_index(_last_football_qm_index))
	if _btn_freeze_mode:
		_btn_freeze_mode.is_selected = is_freeze
	if _lbl_football_fmt_badge:
		var fmt_m: Dictionary = QM_MODES[_last_football_qm_index]
		_lbl_football_fmt_badge.text = tr(str(fmt_m.get("short", "4V4")))
		_lbl_football_fmt_badge.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if is_football else UI.TEXT_SECONDARY)
	for i in range(_football_format_btns.size()):
		_football_format_btns[i].is_selected = (_selected_qm_index == i + 1)


func _populate_create_mode_opt(opt: OptionButton) -> void:
	opt.clear()
	opt.add_icon_item(UIIcons.get_icon("bolt"), tr("1v1 — Duel"))
	opt.add_icon_item(UIIcons.get_icon("ball"), tr("1v1 — Football"))
	opt.add_icon_item(UIIcons.get_icon("ball"), tr("2v2 — Football"))
	opt.add_icon_item(UIIcons.get_icon("ball"), tr("4v4 — Full Match"))
	opt.add_icon_item(UIIcons.get_icon("globe"), tr("Free Flight (up to 8)"))
	opt.add_icon_item(UIIcons.get_map_mode_badge_texture("freeze"), tr("Freeze Tag (up to 4v4)"))
	var popup_m: PopupMenu = opt.get_popup()
	if popup_m != null:
		popup_m.set_item_icon_max_width(5, 18)
	opt.selected = _selected_qm_index
	opt.item_selected.connect(func(idx: int): _select_qm_mode(idx))


func _sync_qm_mode_from_game_rules() -> void:
	var idx: int = 0
	if GameRules.is_free_flight():
		idx = 4
	elif GameRules.is_freeze_tag():
		idx = 5
	elif GameRules.is_duel():
		idx = 0
	else:
		idx = clampi(1 + int(GameRules.current_mode), 1, 3)
	_select_qm_mode(idx)


func _sync_serious_controls_for_mode() -> void:
	var m: Dictionary = QM_MODES[clampi(_selected_qm_index, 0, QM_MODES.size() - 1)]
	var pm := int(m["play_mode"]) as GameRules.PlayMode
	var allow_serious: bool = GameRules.is_serious_allowed_for_mode(pm)
	if not allow_serious:
		_selected_qm_serious = false
	if _btn_qm_serious:
		_btn_qm_serious.disabled = not allow_serious
		_btn_qm_serious.tooltip_text = tr("Only Casual mode is available for Free Flight") if not allow_serious else tr("Serious match: leaving mid-match = Leave loss, no bots")
	_update_qm_serious_ui()
	var lock_tip := tr("Only Casual mode is available for Free Flight")
	if _opt_create_public_serious:
		if not allow_serious:
			_opt_create_public_serious.selected = 0
		_opt_create_public_serious.disabled = not allow_serious
		_opt_create_public_serious.tooltip_text = lock_tip if not allow_serious else tr("Casual — leave freely, bots allowed.\nSerious — leaving mid-match = Leave loss, no bots.")
	if _opt_create_private_serious:
		if not allow_serious:
			_opt_create_private_serious.selected = 0
		_opt_create_private_serious.disabled = not allow_serious
		_opt_create_private_serious.tooltip_text = lock_tip if not allow_serious else ""
	if _opt_create_lan_serious:
		if not allow_serious:
			_opt_create_lan_serious.selected = 0
		_opt_create_lan_serious.disabled = not allow_serious
		_opt_create_lan_serious.tooltip_text = lock_tip if not allow_serious else ""


func _on_create_serious_selected(_idx: int) -> void:
	if not GameRules.is_serious_allowed_for_mode():
		_sync_serious_controls_for_mode()


func _set_qm_serious(serious: bool) -> void:
	if not GameRules.is_serious_allowed_for_mode():
		serious = false
	var changed := (_selected_qm_serious != serious)
	_selected_qm_serious = serious
	var disp := _get_dispatcher()
	if changed and disp and disp.is_searching_quick_match:
		disp.cancel_quick_match()
		_update_qm_ui(false, tr("Search cancelled: match type changed"))
	_update_qm_serious_ui()


func _update_qm_serious_ui() -> void:
	var col_serious := Color(1.0, 0.42, 0.21)
	if _btn_qm_casual:
		var act := not _selected_qm_serious
		if act:
			_apply_chamfer_btn_styles(_btn_qm_casual, Color(0.12, 0.19, 0.12), UI.ACCENT_PRIMARY, Color(0.15, 0.23, 0.15), UI.ACCENT_PRIMARY_HOVER, UI.ACCENT_PRIMARY, UI.ACCENT_PRIMARY_HOVER, UI.CUT_TOOLTIP, 6.0, 4.0)
		else:
			_apply_chamfer_btn_styles(_btn_qm_casual, Color.TRANSPARENT, Color.TRANSPARENT, UI.BG_PANEL, UI.BORDER_DEFAULT, UI.TEXT_SECONDARY, UI.TEXT_PRIMARY, UI.CUT_TOOLTIP, 6.0, 4.0)
	if _btn_qm_serious:
		var act_s := _selected_qm_serious
		if act_s:
			_apply_chamfer_btn_styles(_btn_qm_serious, Color(0.24, 0.09, 0.06), col_serious, Color(0.29, 0.11, 0.07), Color(1.0, 0.55, 0.35), col_serious, Color(1.0, 0.65, 0.45), UI.CUT_TOOLTIP, 6.0, 4.0)
		else:
			_apply_chamfer_btn_styles(_btn_qm_serious, Color.TRANSPARENT, Color.TRANSPARENT, UI.BG_PANEL, UI.BORDER_DEFAULT, UI.TEXT_SECONDARY, UI.TEXT_PRIMARY, UI.CUT_TOOLTIP, 6.0, 4.0)
	if _lbl_qm_type_hint:
		if _selected_qm_serious:
			_lbl_qm_type_hint.text = tr("Leaving = Leave loss • no bots")
			_lbl_qm_type_hint.add_theme_color_override("font_color", Color(1.0, 0.55, 0.35))
		else:
			_lbl_qm_type_hint.text = tr("Leave freely • bots allowed")
			_lbl_qm_type_hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)


func _on_quick_match_pressed() -> void:
	_save_nick()
	var disp := _get_dispatcher()
	if disp == null:
		_update_qm_ui(false, tr("Dispatcher unavailable"))
		return
	if disp.is_searching_quick_match:
		disp.cancel_quick_match()
		_update_qm_ui(false, tr("Search cancelled"))
		return

	var m: Dictionary = QM_MODES[_selected_qm_index]
	GameRules.play_mode = int(m["play_mode"]) as GameRules.PlayMode
	GameRules.current_mode = int(m["game_mode"]) as GameRules.GameMode
	_qm_elapsed_sec = 0.0
	var type_label := tr("Serious") if _selected_qm_serious else tr("Casual")
	_update_qm_ui(true, tr("Searching (%s)...") % type_label)
	var q_key: String = str(m["key"]) + (":serious" if _selected_qm_serious else "")
	disp.start_quick_match(q_key, name_input.text.strip_edges(), int(m["needed"]))


func _apply_qm_info_panel_state(searching: bool) -> void:
	if _qm_info_panel:
		_qm_info_panel.add_theme_stylebox_override("panel", _qm_info_style_active if searching else _qm_info_style_idle)


func _update_qm_ui(searching: bool, info_text: String) -> void:
	_apply_qm_info_panel_state(searching)
	if _lbl_qm_info:
		if not info_text.is_empty():
			_lbl_qm_info.text = info_text
			_qm_info_clear_timer = 0.0 if searching else 4.0
		elif not searching:
			_lbl_qm_info.text = tr("Ready for quick match")
		_lbl_qm_info.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if searching else UI.TEXT_SECONDARY)
	if _qm_action_panel:
		_qm_action_panel.add_theme_stylebox_override("panel", _qm_action_style_active if searching else _qm_action_style_idle)
	if _btn_quick_match_cta:
		if searching:
			_btn_quick_match_cta.text = tr("CANCEL SEARCH")
			_apply_chamfer_btn_styles(_btn_quick_match_cta, Color(0.28, 0.10, 0.07), Color(1.0, 0.42, 0.21), Color(0.35, 0.12, 0.08), Color(1.0, 0.55, 0.35), Color(1.0, 0.55, 0.35), Color.WHITE, UI.CUT_SM, 10.0, 8.0)
		else:
			_btn_quick_match_cta.text = tr("FIND MATCH")
			_apply_chamfer_btn_styles(_btn_quick_match_cta, Color("#1E2C12"), UI.ACCENT_PRIMARY, Color("#283B18"), UI.ACCENT_PRIMARY_HOVER, UI.ACCENT_PRIMARY, Color.WHITE, UI.CUT_SM, 10.0, 8.0)
	if _btn_quick_match:
		_btn_quick_match.is_selected = searching
		_btn_quick_match.set_radar_spinning(searching)


# ==============================================================================
# ВКЛАДКА 1: СПИСОК КОМНАТ И СЕРВЕРОВ (Браузер лобби)
# ==============================================================================
func _build_tab_server_browser() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)

	# Тулбар фильтров и автообновления
	var toolbar_panel := PanelContainer.new()
	toolbar_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 8.0))
	vb.add_child(toolbar_panel)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	toolbar_panel.add_child(top_bar)

	var filter_icon := UIIcons.make_icon_rect("search", 16, UI.TEXT_SECONDARY)
	filter_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(filter_icon)

	_opt_room_filter = OptionButton.new()
	_opt_room_filter.custom_minimum_size = Vector2(185, 38)
	_opt_room_filter.add_theme_font_size_override("font_size", 15)
	_opt_room_filter.add_item(tr("All modes"))
	_opt_room_filter.add_icon_item(UIIcons.get_icon("bolt"), tr("1v1 Duel"))
	_opt_room_filter.add_icon_item(UIIcons.get_icon("ball"), tr("Football 1v1"))
	_opt_room_filter.add_icon_item(UIIcons.get_icon("ball"), tr("Football 2v2"))
	_opt_room_filter.add_icon_item(UIIcons.get_icon("ball"), tr("Football 4v4"))
	_opt_room_filter.add_icon_item(UIIcons.get_icon("globe"), tr("Free Flight"))
	_opt_room_filter.add_icon_item(UIIcons.get_map_mode_badge_texture("freeze"), tr("Freeze Tag"))
	var rf_pop: PopupMenu = _opt_room_filter.get_popup()
	if rf_pop != null:
		rf_pop.set_item_icon_max_width(6, 18)
	_opt_room_filter.item_selected.connect(func(_idx: int):
		var d := _get_dispatcher()
		if d:
			_on_rooms_updated(d.cached_rooms)
	)
	top_bar.add_child(_opt_room_filter)

	_opt_room_type_filter = OptionButton.new()
	_opt_room_type_filter.custom_minimum_size = Vector2(145, 38)
	_opt_room_type_filter.add_theme_font_size_override("font_size", 15)
	_opt_room_type_filter.add_item(tr("All types"))
	_opt_room_type_filter.add_item(tr("Casual"))
	_opt_room_type_filter.add_item(tr("Serious"))
	_opt_room_type_filter.item_selected.connect(func(_idx: int):
		var d := _get_dispatcher()
		if d:
			_on_rooms_updated(d.cached_rooms)
	)
	top_bar.add_child(_opt_room_type_filter)

	_lbl_rooms_count = Label.new()
	_lbl_rooms_count.text = tr("Rooms: 0")
	_lbl_rooms_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_rooms_count.add_theme_font_size_override("font_size", 14)
	_lbl_rooms_count.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	top_bar.add_child(_lbl_rooms_count)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var auto_pill := PanelContainer.new()
	auto_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	auto_pill.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, UI.BORDER_DEFAULT, 1.0, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 5.0))
	top_bar.add_child(auto_pill)

	_lbl_auto_refresh = Label.new()
	_lbl_auto_refresh.text = tr("● Auto 4s")
	_lbl_auto_refresh.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_auto_refresh.add_theme_font_size_override("font_size", 13)
	_lbl_auto_refresh.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_auto_refresh.tooltip_text = tr("Smart auto-refresh: runs only on this tab while the game window is focused.")
	auto_pill.add_child(_lbl_auto_refresh)

	_btn_refresh_rooms = Button.new()
	_btn_refresh_rooms.text = tr("Refresh list")
	UIIcons.set_button_icon(_btn_refresh_rooms, "refresh", 16)
	_btn_refresh_rooms.custom_minimum_size = Vector2(168, 38)
	_btn_refresh_rooms.add_theme_font_size_override("font_size", 14)
	_apply_chamfer_btn_styles(_btn_refresh_rooms, UI.BG_PANEL, UI.BORDER_DEFAULT, UI.BG_PANEL_ALT, UI.BORDER_HOVER, UI.TEXT_PRIMARY, UI.ACCENT_PRIMARY, UI.CUT_TOOLTIP, 12.0, 6.0)
	_btn_refresh_rooms.pressed.connect(_on_manual_refresh_rooms_pressed)
	top_bar.add_child(_btn_refresh_rooms)

	# Центральный список комнат
	var panel_table := PanelContainer.new()
	panel_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_table.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 10.0))
	vb.add_child(panel_table)

	_rooms_scroll = ScrollContainer.new()
	_rooms_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rooms_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_table.add_child(_rooms_scroll)

	_rooms_vbox = VBoxContainer.new()
	_rooms_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_vbox.add_theme_constant_override("separation", 8)
	_rooms_scroll.add_child(_rooms_vbox)

	# Нижняя карточка создания открытой комнаты
	var create_panel := PanelContainer.new()
	create_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 14.0, 10.0))
	vb.add_child(create_panel)

	var create_wrap := HBoxContainer.new()
	create_wrap.add_theme_constant_override("separation", 12)
	create_panel.add_child(create_wrap)

	var create_stripe := ColorRect.new()
	create_stripe.custom_minimum_size = Vector2(4, 0)
	create_stripe.color = UI.ACCENT_PRIMARY
	create_wrap.add_child(create_stripe)

	var create_col := VBoxContainer.new()
	create_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_col.add_theme_constant_override("separation", 8)
	create_wrap.add_child(create_col)

	var lbl_create_hdr := Label.new()
	lbl_create_hdr.text = tr("CREATE A PUBLIC ROOM")
	lbl_create_hdr.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_create_hdr.add_theme_font_size_override("font_size", 14)
	lbl_create_hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	create_col.add_child(lbl_create_hdr)

	var create_bar := HBoxContainer.new()
	create_bar.add_theme_constant_override("separation", 10)
	create_col.add_child(create_bar)

	_room_name_input = LineEdit.new()
	_room_name_input.max_length = 32
	_room_name_input.placeholder_text = tr("Room name (optional)...")
	_room_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_name_input.custom_minimum_size = Vector2(0, 44)
	_room_name_input.add_theme_font_size_override("font_size", 15)
	create_bar.add_child(_room_name_input)

	_opt_create_public_mode = OptionButton.new()
	_opt_create_public_mode.custom_minimum_size = Vector2(215, 44)
	_opt_create_public_mode.add_theme_font_size_override("font_size", 15)
	_populate_create_mode_opt(_opt_create_public_mode)
	create_bar.add_child(_opt_create_public_mode)

	_opt_create_public_serious = OptionButton.new()
	_opt_create_public_serious.custom_minimum_size = Vector2(145, 44)
	_opt_create_public_serious.add_theme_font_size_override("font_size", 15)
	_opt_create_public_serious.add_item(tr("Casual"))
	_opt_create_public_serious.add_item(tr("Serious"))
	_opt_create_public_serious.tooltip_text = tr("Casual — leave freely, bots allowed.\nSerious — leaving mid-match = Leave loss, no bots.")
	_opt_create_public_serious.item_selected.connect(_on_create_serious_selected)
	create_bar.add_child(_opt_create_public_serious)

	var btn_create_public := MenuButtonScene.instantiate() as AcidMenuButton
	btn_create_public.text = tr("CREATE ROOM")
	btn_create_public.variant = AcidMenuButton.VariantKind.PRIMARY
	UIIcons.set_button_icon(btn_create_public, "plus", 18)
	btn_create_public.custom_minimum_size = Vector2(230, 48)
	btn_create_public.pressed.connect(_on_create_public_room_pressed)
	create_bar.add_child(btn_create_public)

	_populate_rooms_table([])
	return vb


func _on_manual_refresh_rooms_pressed() -> void:
	if _refresh_cooldown_timer > 0.0:
		return
	_refresh_cooldown_timer = REFRESH_COOLDOWN_SEC
	if _btn_refresh_rooms:
		_btn_refresh_rooms.disabled = true
		_btn_refresh_rooms.text = tr("Refresh (%.1fs)") % _refresh_cooldown_timer
	var d := _get_dispatcher()
	if d:
		d.request_room_list()
	_update_auto_refresh_indicator()


func _restore_rooms_scroll(scroll_y: int) -> void:
	if _rooms_scroll != null and is_instance_valid(_rooms_scroll):
		_rooms_scroll.scroll_vertical = maxi(0, scroll_y)


func _localize_room_mode_title(base_mkey: String, fallback_title: String) -> String:
	match base_mkey:
		"duel_1v1":
			return tr("1v1 (Duel)")
		"football_1v1":
			return tr("1v1 (Football)")
		"football_2v2":
			return tr("2v2 (Football)")
		"football_4v4":
			return tr("4v4 (Football)")
		"free_flight":
			return tr("Free Flight (up to 8)")
		"freeze_tag":
			return tr("Freeze Tag (up to 4v4)")
	return fallback_title


func _format_room_transport(r: Dictionary) -> String:
	if bool(r.get("is_lan", false)):
		return "LAN"
	var tr: String = str(r.get("transport", "")).to_lower()
	if tr == "webrtc":
		return "WebRTC"
	if tr == "enet":
		return tr("ENet • Cloud")
	return tr("Cloud")


func _populate_rooms_table(rooms: Array) -> void:
	if _rooms_vbox == null:
		return
	_ensure_room_card_styles()

	var total_public: int = 0
	var filter_idx: int = _opt_room_filter.selected if _opt_room_filter else 0
	var filter_keys: Array[String] = ["", "duel_1v1", "football_1v1", "football_2v2", "football_4v4", "free_flight", "freeze_tag"]
	var wanted_key: String = filter_keys[clampi(filter_idx, 0, filter_keys.size() - 1)]
	var type_idx: int = _opt_room_type_filter.selected if _opt_room_type_filter else 0

	var filtered: Array = []
	var fp_parts: Array[String] = []
	for r in rooms:
		if r is Dictionary:
			total_public += 1
			var raw_mkey: String = str(r.get("mode_key", ""))
			var base_mkey: String = raw_mkey.trim_suffix(":serious")
			var r_serious: bool = bool(r.get("is_serious", false)) or raw_mkey.ends_with(":serious")
			if not wanted_key.is_empty() and base_mkey != wanted_key:
				continue
			if type_idx == 1 and r_serious:
				continue
			if type_idx == 2 and not r_serious:
				continue
			filtered.append(r)
			fp_parts.append("%s|%s|%s|%s|%s|%s|%s|%d|%d|%s|%s|%d" % [
				str(r.get("code", "")),
				str(r.get("room_name", "")),
				str(r.get("host_name", "")),
				raw_mkey,
				str(r.get("mode_title", "")),
				"1" if r_serious else "0",
				str(r.get("map_name", "")),
				int(r.get("players", 1)),
				int(r.get("max_players", 8)),
				"1" if bool(r.get("is_lan", false)) else "0",
				str(r.get("transport", "")),
				int(r.get("ping_ms", -1))
			])

	_last_public_rooms_count = total_public
	_update_tab_titles()
	if _lbl_rooms_count:
		if filtered.size() == total_public:
			_lbl_rooms_count.text = tr("Rooms: %d") % total_public
		else:
			_lbl_rooms_count.text = tr("Showing: %d of %d") % [filtered.size(), total_public]

	fp_parts.sort()
	var ui_fp: String = "%d:%d:%s" % [filter_idx, type_idx, ";".join(fp_parts)]
	if ui_fp == _last_ui_rooms_fp:
		return
	_last_ui_rooms_fp = ui_fp

	var prev_scroll: int = _rooms_scroll.scroll_vertical if _rooms_scroll else 0
	for ch in _rooms_vbox.get_children():
		_rooms_vbox.remove_child(ch)
		ch.queue_free()

	if filtered.is_empty():
		var empty_panel := PanelContainer.new()
		empty_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, UI.BORDER_DEFAULT, 1.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 24.0, 32.0))
		_rooms_vbox.add_child(empty_panel)

		var empty_vb := VBoxContainer.new()
		empty_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		empty_vb.add_theme_constant_override("separation", 8)
		empty_panel.add_child(empty_vb)

		var empty_icon := UIIcons.make_icon_rect("globe", 36, UI.TEXT_SECONDARY)
		empty_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty_vb.add_child(empty_icon)

		var empty_title := Label.new()
		empty_title.text = tr("No public rooms match the selected filters") if total_public > 0 else tr("No public rooms available right now")
		empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_title.add_theme_font_override("font", _FONT_NET_BOLD)
		empty_title.add_theme_font_size_override("font_size", 18)
		empty_title.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		empty_vb.add_child(empty_title)

		var empty_sub := Label.new()
		empty_sub.text = tr("Create your own room below or start Quick Match on the left.")
		empty_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_sub.add_theme_font_size_override("font_size", 14)
		empty_sub.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		empty_vb.add_child(empty_sub)

		call_deferred("_restore_rooms_scroll", 0)
		return

	for r in filtered:
		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.add_theme_stylebox_override("panel", _room_card_style_normal)
		row_panel.mouse_entered.connect(func():
			if is_instance_valid(row_panel):
				row_panel.add_theme_stylebox_override("panel", _room_card_style_hover)
		)
		row_panel.mouse_exited.connect(func():
			if is_instance_valid(row_panel):
				row_panel.add_theme_stylebox_override("panel", _room_card_style_normal)
		)
		_rooms_vbox.add_child(row_panel)

		var hb := HBoxContainer.new()
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_theme_constant_override("separation", 12)
		row_panel.add_child(hb)

		var code_str: String = str(r.get("code", "OBI-000"))
		var r_title: String = str(r.get("room_name", tr("Room")))
		var host_n: String = str(r.get("host_name", tr("Host")))
		var raw_mkey: String = str(r.get("mode_key", ""))
		var play_m_int: int = int(r.get("play_mode", 0))
		var is_duel_room: bool = raw_mkey.begins_with("duel") or play_m_int == int(GameRules.PlayMode.DUEL)
		var is_ff_room: bool = raw_mkey.begins_with("free_flight") or play_m_int == int(GameRules.PlayMode.FREE_FLIGHT)
		var is_freeze_room: bool = raw_mkey.begins_with("freeze_tag") or play_m_int == int(GameRules.PlayMode.FREEZE_TAG)
		var mode_t: String = _localize_room_mode_title(raw_mkey.trim_suffix(":serious"), str(r.get("mode_title", "4v4")))
		var raw_map_n: String = str(r.get("map_name", "Стандартная арена"))
		var map_n: String = tr("Standard Arena") if (raw_map_n.is_empty() or raw_map_n == "Стандартная арена") else raw_map_n
		var cur_p: int = int(r.get("players", 1))
		var max_p: int = maxi(1, int(r.get("max_players", 8)))
		var is_full: bool = cur_p >= max_p
		var source_t: String = _format_room_transport(r)
		var ping_ms: int = int(r.get("ping_ms", -1))
		var is_ser: bool = bool(r.get("is_serious", false)) or raw_mkey.ends_with(":serious")

		# Цветная левая кромка типа игры
		var stripe := ColorRect.new()
		stripe.custom_minimum_size = Vector2(4, 0)
		stripe.color = Color(1.0, 0.42, 0.21) if is_ser else Color(0.35, 0.72, 0.90)
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(stripe)

		# Иконка режима
		var mode_icon := TextureRect.new()
		if is_freeze_room:
			mode_icon.texture = UIIcons.get_map_mode_badge_texture("freeze")
		elif is_ff_room:
			mode_icon.texture = UIIcons.get_icon("globe")
		else:
			mode_icon.texture = UIIcons.get_mode_badge_texture(is_duel_room)
		mode_icon.custom_minimum_size = Vector2(28, 28)
		mode_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mode_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mode_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mode_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(mode_icon)

		# Бейджи кода и типа игры
		var badges_vb := VBoxContainer.new()
		badges_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badges_vb.add_theme_constant_override("separation", 4)
		hb.add_child(badges_vb)

		var code_box := PanelContainer.new()
		code_box.add_theme_stylebox_override("panel", _make_chamfer_style(Color("#1A1E14"), UI.ACCENT_PRIMARY, 1.5, UI.CUT_XS, ChamferStyleBox.CornerMask.ALL, false, 8.0, 2.0))
		badges_vb.add_child(code_box)

		var lbl_code := Label.new()
		lbl_code.text = code_str
		lbl_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_code.add_theme_font_override("font", _FONT_NET_BOLD)
		lbl_code.add_theme_font_size_override("font_size", 14)
		lbl_code.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		code_box.add_child(lbl_code)

		var type_box := PanelContainer.new()
		var t_fill := Color(0.24, 0.09, 0.06) if is_ser else Color(0.08, 0.14, 0.18)
		var t_brd := Color(1.0, 0.42, 0.21) if is_ser else Color(0.35, 0.72, 0.90)
		type_box.add_theme_stylebox_override("panel", _make_chamfer_style(t_fill, t_brd, 1.0, UI.CUT_XS, ChamferStyleBox.CornerMask.ALL, false, 8.0, 2.0))
		badges_vb.add_child(type_box)

		var lbl_type := Label.new()
		lbl_type.text = tr("SERIOUS") if is_ser else tr("CASUAL")
		lbl_type.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_type.add_theme_font_size_override("font_size", 11)
		lbl_type.add_theme_color_override("font_color", Color(1.0, 0.55, 0.35) if is_ser else Color(0.55, 0.88, 1.0))
		type_box.add_child(lbl_type)

		# Название и хост + транспорт/пинг
		var title_vb := VBoxContainer.new()
		title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_vb.size_flags_stretch_ratio = 1.6
		title_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_vb.add_theme_constant_override("separation", 3)
		hb.add_child(title_vb)

		var lbl_main := Label.new()
		lbl_main.text = r_title
		lbl_main.clip_text = true
		lbl_main.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl_main.add_theme_font_size_override("font_size", 17)
		lbl_main.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		title_vb.add_child(lbl_main)

		var host_meta := tr("Host: %s  •  %s") % [host_n, source_t]
		if ping_ms >= 0:
			host_meta += tr("  •  %d ms") % ping_ms
		var lbl_host := Label.new()
		lbl_host.text = host_meta
		lbl_host.clip_text = true
		lbl_host.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl_host.add_theme_font_size_override("font_size", 13)
		lbl_host.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		title_vb.add_child(lbl_host)

		# Режим и карта
		var meta_vb := VBoxContainer.new()
		meta_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_vb.size_flags_stretch_ratio = 1.35
		meta_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meta_vb.add_theme_constant_override("separation", 3)
		hb.add_child(meta_vb)

		var lbl_mode := Label.new()
		lbl_mode.text = mode_t
		lbl_mode.clip_text = true
		lbl_mode.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl_mode.add_theme_font_size_override("font_size", 15)
		lbl_mode.add_theme_color_override("font_color", Color(0.35, 0.90, 1.0) if is_freeze_room else (Color(1.0, 0.72, 0.30) if is_duel_room else Color(0.55, 0.88, 1.0)))
		meta_vb.add_child(lbl_mode)

		var lbl_map := Label.new()
		lbl_map.text = tr("Map: %s") % map_n
		lbl_map.clip_text = true
		lbl_map.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl_map.add_theme_font_size_override("font_size", 13)
		lbl_map.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		meta_vb.add_child(lbl_map)

		# Блок заполненности игроками (цифры + мини-полоска)
		var fill_vb := VBoxContainer.new()
		fill_vb.custom_minimum_size = Vector2(76, 0)
		fill_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fill_vb.add_theme_constant_override("separation", 4)
		hb.add_child(fill_vb)

		var lbl_players := Label.new()
		lbl_players.text = "%d / %d" % [cur_p, max_p]
		lbl_players.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_players.add_theme_font_override("font", _FONT_NET_BOLD)
		lbl_players.add_theme_font_size_override("font_size", 18)
		lbl_players.add_theme_color_override("font_color", UI.STATE_DANGER if is_full else UI.ACCENT_PRIMARY)
		fill_vb.add_child(lbl_players)

		var bar_bg := ColorRect.new()
		bar_bg.custom_minimum_size = Vector2(72, 4)
		bar_bg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bar_bg.color = UI.BG_MAIN
		bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill_vb.add_child(bar_bg)

		var bar_fill := ColorRect.new()
		bar_fill.color = UI.STATE_DANGER if is_full else UI.ACCENT_PRIMARY
		bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_fill.anchor_left = 0.0
		bar_fill.anchor_top = 0.0
		bar_fill.anchor_bottom = 1.0
		bar_fill.anchor_right = clampf(float(cur_p) / float(max_p), 0.0, 1.0)
		bar_bg.add_child(bar_fill)

		var btn_enter := MenuButtonScene.instantiate() as AcidMenuButton
		btn_enter.variant = AcidMenuButton.VariantKind.SECONDARY
		btn_enter.text = tr("FULL") if is_full else tr("JOIN →")
		btn_enter.disabled = is_full
		btn_enter.custom_minimum_size = Vector2(150, 48)
		btn_enter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var room_copy: Dictionary = r.duplicate()
		btn_enter.pressed.connect(func():
			_save_nick()
			_join_target_room(room_copy)
		)
		hb.add_child(btn_enter)
	call_deferred("_restore_rooms_scroll", prev_scroll)


func _invalidate_connect_timer() -> void:
	_connect_attempt_id += 1
	_connect_timer = null


func _cancel_quick_match_if_active() -> void:
	_invalidate_connect_timer()
	var disp := _get_dispatcher()
	if disp and disp.is_searching_quick_match:
		disp.cancel_quick_match()
		_update_qm_ui(false, tr("Quick match stopped"))


func _on_create_public_room_pressed() -> void:
	_cancel_quick_match_if_active()
	_is_connecting = false
	_save_nick()
	if _opt_create_public_mode:
		_select_qm_mode(_opt_create_public_mode.selected)
	elif _opt_room_filter and _opt_room_filter.selected > 0:
		_select_qm_mode(_opt_room_filter.selected - 1)
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	var custom_title := _room_name_input.text.strip_edges() if _room_name_input else ""
	var is_ser: bool = (not GameRules.is_free_flight()) and (_opt_create_public_serious != null and _opt_create_public_serious.selected == 1)
	var err: Error = nm.create_online_room(true, "", custom_title, is_ser)
	if err == OK:
		host_created.emit()
	else:
		on_connection_failed(tr("Failed to create room (code %d)") % err)


# ==============================================================================
# ВКЛАДКА 2: ЗАКРЫТАЯ КОМНАТА (По 6-значному коду OBI-XXX)
# ==============================================================================
func _build_tab_private_room() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)

	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", UI.SPACE_24)
	vb.add_child(cols)

	# --- Левая колонка: Создать закрытую комнату ---
	var create_card := PanelContainer.new()
	create_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	create_card.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, UI.BORDER_DEFAULT, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 20.0, 18.0))
	cols.add_child(create_card)

	var create_vb := VBoxContainer.new()
	create_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	create_vb.add_theme_constant_override("separation", 12)
	create_card.add_child(create_vb)

	var c_bar := ColorRect.new()
	c_bar.custom_minimum_size = Vector2(0, 3)
	c_bar.color = UI.ACCENT_PRIMARY
	create_vb.add_child(c_bar)

	var lbl_c_title := Label.new()
	lbl_c_title.text = tr("CREATE A PRIVATE ROOM")
	lbl_c_title.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_c_title.add_theme_font_size_override("font_size", 22)
	lbl_c_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	create_vb.add_child(lbl_c_title)

	var lbl_c_desc := Label.new()
	lbl_c_desc.text = tr("The room is hidden from the public list. You will get a short code like OBI-581 to invite friends.")
	lbl_c_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_c_desc.add_theme_font_size_override("font_size", 15)
	lbl_c_desc.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	create_vb.add_child(lbl_c_desc)

	var priv_mode_vb := VBoxContainer.new()
	priv_mode_vb.add_theme_constant_override("separation", 6)
	create_vb.add_child(priv_mode_vb)

	var lbl_priv_mode := Label.new()
	lbl_priv_mode.text = tr("Room mode")
	lbl_priv_mode.add_theme_font_size_override("font_size", 15)
	lbl_priv_mode.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	priv_mode_vb.add_child(lbl_priv_mode)

	_opt_create_private_mode = OptionButton.new()
	_opt_create_private_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_create_private_mode.custom_minimum_size = Vector2(0, 44)
	_opt_create_private_mode.add_theme_font_size_override("font_size", 16)
	_populate_create_mode_opt(_opt_create_private_mode)
	priv_mode_vb.add_child(_opt_create_private_mode)

	var priv_type_vb := VBoxContainer.new()
	priv_type_vb.add_theme_constant_override("separation", 6)
	create_vb.add_child(priv_type_vb)

	var lbl_priv_type := Label.new()
	lbl_priv_type.text = tr("Match type")
	lbl_priv_type.add_theme_font_size_override("font_size", 15)
	lbl_priv_type.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	priv_type_vb.add_child(lbl_priv_type)

	_opt_create_private_serious = OptionButton.new()
	_opt_create_private_serious.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_create_private_serious.custom_minimum_size = Vector2(0, 44)
	_opt_create_private_serious.add_theme_font_size_override("font_size", 15)
	_opt_create_private_serious.add_item(tr("Casual — leave freely, bots allowed"))
	_opt_create_private_serious.add_item(tr("Serious — leaving = Leave loss, no bots"))
	_opt_create_private_serious.item_selected.connect(_on_create_serious_selected)
	priv_type_vb.add_child(_opt_create_private_serious)

	var c_spacer := Control.new()
	c_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	create_vb.add_child(c_spacer)

	var lbl_c_hint := Label.new()
	lbl_c_hint.text = tr("The room code will be copied to clipboard automatically.")
	lbl_c_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_c_hint.add_theme_font_size_override("font_size", 13)
	lbl_c_hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	create_vb.add_child(lbl_c_hint)

	var btn_priv := MenuButtonScene.instantiate() as AcidMenuButton
	btn_priv.text = tr("CREATE PRIVATE ROOM")
	btn_priv.variant = AcidMenuButton.VariantKind.PRIMARY
	UIIcons.set_button_icon(btn_priv, "key", 18)
	btn_priv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_priv.pressed.connect(_on_create_private_room_pressed)
	create_vb.add_child(btn_priv)
	_btn_create_private = btn_priv

	# --- Правая колонка: Войти по коду ---
	var join_card := PanelContainer.new()
	join_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_card.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, UI.BORDER_DEFAULT, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 20.0, 18.0))
	cols.add_child(join_card)

	var join_vb := VBoxContainer.new()
	join_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_vb.add_theme_constant_override("separation", 12)
	join_card.add_child(join_vb)

	var j_bar := ColorRect.new()
	j_bar.custom_minimum_size = Vector2(0, 3)
	j_bar.color = UI.BORDER_HOVER
	join_vb.add_child(j_bar)

	var lbl_j_title := Label.new()
	lbl_j_title.text = tr("JOIN WITH FRIEND CODE")
	lbl_j_title.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_j_title.add_theme_font_size_override("font_size", 22)
	lbl_j_title.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	join_vb.add_child(lbl_j_title)

	var lbl_j_desc := Label.new()
	lbl_j_desc.text = tr("Enter the 3-digit room code from the host (e.g., 581), or paste the full code from clipboard.")
	lbl_j_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_j_desc.add_theme_font_size_override("font_size", 15)
	lbl_j_desc.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	join_vb.add_child(lbl_j_desc)

	var lbl_code_cap := Label.new()
	lbl_code_cap.text = tr("Invite code")
	lbl_code_cap.add_theme_font_size_override("font_size", 15)
	lbl_code_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	join_vb.add_child(lbl_code_cap)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	join_vb.add_child(code_row)

	var prefix_box := PanelContainer.new()
	prefix_box.custom_minimum_size = Vector2(92, 54)
	prefix_box.add_theme_stylebox_override("panel", _make_chamfer_style(Color("#1A1E14"), UI.ACCENT_PRIMARY, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 14.0, 6.0))
	code_row.add_child(prefix_box)

	var lbl_prefix := Label.new()
	lbl_prefix.text = "OBI-"
	lbl_prefix.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_prefix.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_prefix.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_prefix.add_theme_font_size_override("font_size", 24)
	lbl_prefix.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	prefix_box.add_child(lbl_prefix)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "581"
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_input.custom_minimum_size = Vector2(0, 54)
	_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_input.add_theme_font_override("font", _FONT_NET_BOLD)
	_code_input.add_theme_font_size_override("font_size", 24)
	_code_input.text_changed.connect(_on_code_input_changed)
	_code_input.text_submitted.connect(func(_t: String): _on_join_by_code_pressed())
	code_row.add_child(_code_input)

	var j_spacer := Control.new()
	j_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_vb.add_child(j_spacer)

	var code_btns_hb := HBoxContainer.new()
	code_btns_hb.add_theme_constant_override("separation", 12)
	join_vb.add_child(code_btns_hb)

	var btn_paste_code := MenuButtonScene.instantiate() as AcidMenuButton
	btn_paste_code.text = tr("PASTE")
	btn_paste_code.variant = AcidMenuButton.VariantKind.SECONDARY
	UIIcons.set_button_icon(btn_paste_code, "clipboard", 18)
	btn_paste_code.custom_minimum_size = Vector2(160, 56)
	btn_paste_code.pressed.connect(func():
		var clip := DisplayServer.clipboard_get().strip_edges()
		var digits := _extract_room_code_digits(clip)
		if not digits.is_empty() and _code_input:
			_code_input.text = digits
			_code_input.caret_column = digits.length()
	)
	code_btns_hb.add_child(btn_paste_code)

	var btn_j_code := MenuButtonScene.instantiate() as AcidMenuButton
	btn_j_code.text = tr("JOIN BY CODE →")
	btn_j_code.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_j_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_j_code.pressed.connect(_on_join_by_code_pressed)
	code_btns_hb.add_child(btn_j_code)
	_btn_join_code = btn_j_code

	return vb


func _on_create_private_room_pressed() -> void:
	_cancel_quick_match_if_active()
	_is_connecting = false
	_save_nick()
	if _opt_create_private_mode:
		_select_qm_mode(_opt_create_private_mode.selected)
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	var is_ser: bool = (not GameRules.is_free_flight()) and (_opt_create_private_serious != null and _opt_create_private_serious.selected == 1)
	var err: Error = nm.create_online_room(false, "", "Private Room", is_ser)
	if err == OK:
		DisplayServer.clipboard_set(nm.current_room_code)
		host_created.emit()
	else:
		on_connection_failed(tr("Failed to create private room (code %d)") % err)


func _extract_room_code_digits(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	var obi_idx := s.find("OBI-")
	if obi_idx >= 0:
		s = s.substr(obi_idx + 4)
	elif s.begins_with("OBI"):
		s = s.substr(3)
	var digits := ""
	for i in range(s.length()):
		var ch := s[i]
		if ch >= "0" and ch <= "9":
			digits += ch
			if digits.length() >= 3:
				break
	return digits


func _on_code_input_changed(new_text: String) -> void:
	if _code_input == null:
		return
	var digits := _extract_room_code_digits(new_text)
	if _code_input.text != digits:
		var caret := _code_input.caret_column
		_code_input.text = digits
		_code_input.caret_column = mini(caret, digits.length())


func _on_join_by_code_pressed() -> void:
	_cancel_quick_match_if_active()
	_save_nick()
	if _code_input == null:
		return
	var digits := _extract_room_code_digits(_code_input.text)
	if digits.length() != 3:
		if lbl_status:
			lbl_status.text = tr("Enter the 3 digits of the room code (e.g., 581)")
			lbl_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.30))
		return
	var code := "OBI-" + digits
	var disp := _get_dispatcher()
	if disp:
		lbl_status.text = tr("Searching for room %s...") % code
		lbl_status.add_theme_color_override("font_color", Color(0.35, 0.85, 1.0))
		disp.request_join_by_code(code)


# ==============================================================================
# ВКЛАДКА 3: ЛОКАЛЬНАЯ СЕТЬ / ПРЯМОЙ IP (Radmin VPN / LAN)
# ==============================================================================
func _build_tab_lan_ip() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)

	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", UI.SPACE_24)
	vb.add_child(cols)

	# --- Левая карточка: Хост по IP ---
	var host_card := PanelContainer.new()
	host_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host_card.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, UI.BORDER_DEFAULT, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 18.0, 16.0))
	cols.add_child(host_card)

	var host_sec := VBoxContainer.new()
	host_sec.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host_sec.add_theme_constant_override("separation", 10)
	host_card.add_child(host_sec)

	var h_bar := ColorRect.new()
	h_bar.custom_minimum_size = Vector2(0, 3)
	h_bar.color = UI.ACCENT_PRIMARY
	host_sec.add_child(h_bar)

	var host_header := HBoxContainer.new()
	host_header.add_theme_constant_override("separation", 8)
	host_sec.add_child(host_header)

	var lbl_host_title := Label.new()
	lbl_host_title.text = tr("HOST SERVER (LAN / VPN)")
	lbl_host_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_host_title.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_host_title.add_theme_font_size_override("font_size", 20)
	lbl_host_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	host_header.add_child(lbl_host_title)

	btn_copy_my_ip = Button.new()
	btn_copy_my_ip.text = tr("Copy my IP")
	UIIcons.set_button_icon(btn_copy_my_ip, "clipboard", 16)
	btn_copy_my_ip.custom_minimum_size = Vector2(175, 36)
	btn_copy_my_ip.add_theme_font_size_override("font_size", 14)
	_apply_chamfer_btn_styles(btn_copy_my_ip, UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, UI.BG_PANEL, UI.BORDER_HOVER, UI.TEXT_PRIMARY, UI.ACCENT_PRIMARY, UI.CUT_TOOLTIP, 10.0, 4.0)
	btn_copy_my_ip.pressed.connect(_on_copy_my_ip_pressed)
	host_header.add_child(btn_copy_my_ip)

	var ip_info_box := PanelContainer.new()
	ip_info_box.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, UI.BORDER_DEFAULT, 1.0, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 12.0, 8.0))
	host_sec.add_child(ip_info_box)

	lbl_detected_ips = Label.new()
	lbl_detected_ips.text = tr("Detecting network...")
	lbl_detected_ips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_detected_ips.add_theme_font_size_override("font_size", 14)
	lbl_detected_ips.add_theme_color_override("font_color", Color(0.68, 0.82, 0.92))
	ip_info_box.add_child(lbl_detected_ips)
	_refresh_detected_ips()

	var lan_type_vb := VBoxContainer.new()
	lan_type_vb.add_theme_constant_override("separation", 6)
	host_sec.add_child(lan_type_vb)

	var lbl_lan_type := Label.new()
	lbl_lan_type.text = tr("Match type")
	lbl_lan_type.add_theme_font_size_override("font_size", 14)
	lbl_lan_type.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lan_type_vb.add_child(lbl_lan_type)

	_opt_create_lan_serious = OptionButton.new()
	_opt_create_lan_serious.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_create_lan_serious.custom_minimum_size = Vector2(0, 42)
	_opt_create_lan_serious.add_theme_font_size_override("font_size", 14)
	_opt_create_lan_serious.add_item(tr("Casual — leave freely, bots allowed"))
	_opt_create_lan_serious.add_item(tr("Serious — leaving = Leave loss, no bots"))
	_opt_create_lan_serious.item_selected.connect(_on_create_serious_selected)
	lan_type_vb.add_child(_opt_create_lan_serious)

	var h_spacer := Control.new()
	h_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host_sec.add_child(h_spacer)

	var btn_h := MenuButtonScene.instantiate() as AcidMenuButton
	btn_h.text = tr("HOST SERVER")
	btn_h.variant = AcidMenuButton.VariantKind.PRIMARY
	btn_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_h.pressed.connect(_on_create_host_pressed)
	host_sec.add_child(btn_h)
	btn_host = btn_h

	# --- Правая карточка: Подключение по прямому IP ---
	var join_card := PanelContainer.new()
	join_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_card.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL, UI.BORDER_DEFAULT, 2.0, UI.CUT_PANEL, ChamferStyleBox.CornerMask.ALL, true, 18.0, 16.0))
	cols.add_child(join_card)

	var join_sec := VBoxContainer.new()
	join_sec.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_sec.add_theme_constant_override("separation", 10)
	join_card.add_child(join_sec)

	var j_bar := ColorRect.new()
	j_bar.custom_minimum_size = Vector2(0, 3)
	j_bar.color = UI.BORDER_HOVER
	join_sec.add_child(j_bar)

	var join_header := HBoxContainer.new()
	join_header.add_theme_constant_override("separation", 8)
	join_sec.add_child(join_header)

	var lbl_join_title := Label.new()
	lbl_join_title.text = tr("CONNECT BY IP")
	lbl_join_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_join_title.add_theme_font_override("font", _FONT_NET_BOLD)
	lbl_join_title.add_theme_font_size_override("font_size", 20)
	lbl_join_title.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	join_header.add_child(lbl_join_title)

	recent_servers_opt = OptionButton.new()
	recent_servers_opt.custom_minimum_size = Vector2(195, 36)
	recent_servers_opt.add_theme_font_size_override("font_size", 14)
	recent_servers_opt.item_selected.connect(_on_recent_server_selected)
	join_header.add_child(recent_servers_opt)
	_refresh_recent_options()

	var lbl_ip_cap := Label.new()
	lbl_ip_cap.text = tr("Host IP address (Radmin VPN 26.x.x.x, LAN, or OBI-XXX code)")
	lbl_ip_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_ip_cap.add_theme_font_size_override("font_size", 14)
	lbl_ip_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	join_sec.add_child(lbl_ip_cap)

	ip_input = LineEdit.new()
	ip_input.placeholder_text = tr("Host IP (e.g., 26.202.x.x or 127.0.0.1)")
	ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_input.custom_minimum_size = Vector2(0, 48)
	ip_input.add_theme_font_size_override("font_size", 17)
	if not _recent_ips.is_empty():
		ip_input.text = _recent_ips[0]
	ip_input.text_submitted.connect(func(_t: String): _on_join_pressed())
	join_sec.add_child(ip_input)

	var j_spacer := Control.new()
	j_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_sec.add_child(j_spacer)

	var join_box := HBoxContainer.new()
	join_box.add_theme_constant_override("separation", 12)
	join_sec.add_child(join_box)

	var btn_paste := MenuButtonScene.instantiate() as AcidMenuButton
	btn_paste.text = tr("PASTE")
	btn_paste.variant = AcidMenuButton.VariantKind.SECONDARY
	UIIcons.set_button_icon(btn_paste, "clipboard", 18)
	btn_paste.custom_minimum_size = Vector2(160, 56)
	btn_paste.pressed.connect(_on_paste_ip_pressed)
	join_box.add_child(btn_paste)
	btn_paste_ip = btn_paste

	var btn_j := MenuButtonScene.instantiate() as AcidMenuButton
	btn_j.text = tr("CONNECT")
	btn_j.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_j.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_j.pressed.connect(_on_join_pressed)
	join_box.add_child(btn_j)
	btn_join = btn_j

	# --- Сворачиваемая инструкция по Radmin VPN внизу вкладки ---
	var btn_toggle_guide := Button.new()
	btn_toggle_guide.text = tr("Radmin VPN play guide  ▼")
	UIIcons.set_button_icon(btn_toggle_guide, "book", 16)
	btn_toggle_guide.custom_minimum_size = Vector2(0, 38)
	btn_toggle_guide.add_theme_font_size_override("font_size", 14)
	_apply_chamfer_btn_styles(btn_toggle_guide, UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, UI.BG_PANEL, UI.BORDER_HOVER, UI.TEXT_SECONDARY, UI.TEXT_PRIMARY, UI.CUT_SM, 12.0, 6.0)
	vb.add_child(btn_toggle_guide)

	_radmin_guide_panel = PanelContainer.new()
	_radmin_guide_panel.visible = false
	_radmin_guide_panel.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, 1.5, UI.CUT_SM, ChamferStyleBox.CornerMask.ALL, false, 14.0, 12.0))
	vb.add_child(_radmin_guide_panel)

	var guide_cols := HBoxContainer.new()
	guide_cols.add_theme_constant_override("separation", 16)
	_radmin_guide_panel.add_child(guide_cols)

	var steps_data: Array = [
		{"title": tr("STEP 1: Radmin VPN"), "col": Color(0.30, 0.87, 1.0), "body": tr("• Download radmin-vpn.com (both players)\n• Enable the virtual adapter")},
		{"title": tr("STEP 2: Discord Network"), "col": Color(1.0, 0.72, 0.20), "body": tr("• Open obi94's Discord server\n• Copy network/password → Join")},
		{"title": tr("STEP 3: Connect"), "col": UI.ACCENT_PRIMARY, "body": tr("• Host clicks Host Server and shares IP (26.x.x.x)\n• Port: 7777 UDP • Local: 127.0.0.1")}
	]
	for st_item in steps_data:
		var step_card := PanelContainer.new()
		step_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step_card.add_theme_stylebox_override("panel", _make_chamfer_style(UI.BG_MAIN, UI.BORDER_DEFAULT, 1.0, UI.CUT_TOOLTIP, ChamferStyleBox.CornerMask.ALL, false, 10.0, 8.0))
		guide_cols.add_child(step_card)

		var step_vb := VBoxContainer.new()
		step_vb.add_theme_constant_override("separation", 4)
		step_card.add_child(step_vb)

		var step_hdr := Label.new()
		step_hdr.text = str(st_item["title"])
		step_hdr.add_theme_font_override("font", _FONT_NET_BOLD)
		step_hdr.add_theme_font_size_override("font_size", 14)
		step_hdr.add_theme_color_override("font_color", st_item["col"])
		step_vb.add_child(step_hdr)

		var step_txt := Label.new()
		step_txt.text = str(st_item["body"])
		step_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		step_txt.add_theme_font_size_override("font_size", 13)
		step_txt.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		step_vb.add_child(step_txt)

	btn_toggle_guide.pressed.connect(func():
		_radmin_guide_panel.visible = not _radmin_guide_panel.visible
		btn_toggle_guide.text = tr("Radmin VPN play guide  ▲") if _radmin_guide_panel.visible else tr("Radmin VPN play guide  ▼")
	)

	return vb


# ==============================================================================
# Обработчики сигналов диспетчера, аватарки шапки и STUN
# ==============================================================================
func _refresh_header_avatar() -> void:
	if _header_avatar_widget == null or not is_instance_valid(_header_avatar_widget):
		return
	AvatarServiceScript.ensure_local_loaded()
	var tex: Texture2D = AvatarServiceScript.get_local_texture() if AvatarServiceScript.has_local_avatar() else AvatarServiceScript.get_default_texture(false)
	AvatarServiceScript.update_avatar_widget(_header_avatar_widget, tex)


func _update_dispatcher_badge() -> void:
	if _lbl_net_badge == null:
		return
	var disp := _get_dispatcher()
	if disp == null:
		_lbl_net_badge.text = tr("Dispatcher: Offline")
		_lbl_net_badge.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		if _net_badge_dot:
			_net_badge_dot.modulate = UI.TEXT_SECONDARY
		return
	var mode_str := "Cloudflare" if disp.is_using_cloud else tr("Auto (Local)")
	var stun_str := (" | STUN: %s" % disp.external_ip) if not disp.external_ip.is_empty() else ""
	if disp.is_dispatcher_connected:
		_lbl_net_badge.text = "%s%s" % [mode_str, stun_str]
		_lbl_net_badge.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65))
		if _net_badge_dot:
			_net_badge_dot.modulate = Color(0.45, 0.95, 0.65)
	else:
		_lbl_net_badge.text = tr("Connecting to dispatcher...")
		_lbl_net_badge.add_theme_color_override("font_color", Color(0.95, 0.80, 0.35))
		if _net_badge_dot:
			_net_badge_dot.modulate = Color(0.95, 0.80, 0.35)


func _update_auto_refresh_indicator() -> void:
	if _lbl_auto_refresh == null:
		return
	var disp := _get_dispatcher()
	if disp == null:
		_lbl_auto_refresh.text = tr("Auto-refresh: offline")
		_lbl_auto_refresh.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		return
	if disp.has_method("is_room_browser_paused_by_focus") and disp.is_room_browser_paused_by_focus():
		_lbl_auto_refresh.text = tr("⏸ Paused (window unfocused)")
		_lbl_auto_refresh.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		return
	var sec: int = int(round(disp.get_room_browser_interval_sec())) if disp.has_method("get_room_browser_interval_sec") else 4
	if not disp.is_dispatcher_connected:
		_lbl_auto_refresh.text = tr("● LAN auto")
		_lbl_auto_refresh.add_theme_color_override("font_color", Color(0.55, 0.85, 0.95))
	elif _auto_refresh_flash_timer > 0.0:
		_lbl_auto_refresh.text = tr("● Updated (%ds)") % sec
		_lbl_auto_refresh.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	else:
		_lbl_auto_refresh.text = tr("● Auto %ds") % sec
		_lbl_auto_refresh.add_theme_color_override("font_color", Color(0.55, 0.88, 0.72))


func _on_room_browser_checked(changed: bool, _next_interval_sec: float) -> void:
	if changed:
		_auto_refresh_flash_timer = 1.2
	_update_auto_refresh_indicator()


func _on_dispatcher_status_changed(_connected: bool, _mode_label: String) -> void:
	_update_dispatcher_badge()
	_update_auto_refresh_indicator()


func _on_stun_resolved(_ext_ip: String, _ext_port: int) -> void:
	_update_dispatcher_badge()


func _on_rooms_updated(rooms: Array) -> void:
	_populate_rooms_table(rooms)


func _on_quick_match_status(searching: bool, _q_mode: String, _found: int, _needed: int, status_text: String) -> void:
	_update_qm_ui(searching, status_text)


func _on_room_error_received(reason: String) -> void:
	_log_net(2, "dialog_room_error", {"reason": reason})
	_update_qm_ui(false, "")
	on_connection_failed(reason)


func _on_room_join_target_ready(target_info: Dictionary) -> void:
	_update_qm_ui(false, tr("✓ Match found! Connecting..."))
	var action: String = str(target_info.get("action", ""))
	if action == "auto_host_quick_match":
		_invalidate_connect_timer()
		_is_connecting = false
		_is_host_handover_jump = false
		var q_mode: String = str(target_info.get("queue_mode", "duel_1v1"))
		var is_ser: bool = q_mode.ends_with(":serious")
		var base_q_mode: String = q_mode.trim_suffix(":serious")
		for m in QM_MODES:
			if str(m["key"]) == base_q_mode:
				GameRules.play_mode = int(m["play_mode"]) as GameRules.PlayMode
				GameRules.current_mode = int(m["game_mode"]) as GameRules.GameMode
				break
		if has_node("/root/NetworkManager"):
			var nm = get_node("/root/NetworkManager")
			if nm.create_online_room(true, "", "Quick Match (%s)" % name_input.text.strip_edges(), is_ser) == OK:
				var disp := _get_dispatcher()
				if disp:
					disp.is_quick_match_hosted_room = true
				host_created.emit()
		return
	_join_target_room(target_info)


func _join_target_room(room_dict: Dictionary) -> void:
	if _is_connecting:
		return
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	if nm.is_network_active and not nm.is_host:
		return
	_is_connecting = true
	_sync_room_browser_active()
	_is_host_handover_jump = bool(room_dict.get("is_host_handover", false))
	_handover_queue_mode = str(room_dict.get("handover_queue_mode", room_dict.get("mode_key", "duel_1v1")))
	var code_str: String = str(room_dict.get("code", ""))
	_last_handover_code = code_str if _is_host_handover_jump else ""
	_log_net(1, "dialog_join_target", {"code": code_str, "handover": _is_host_handover_jump})
	lbl_status.text = tr("Connecting to room %s...") % code_str
	lbl_status.add_theme_color_override("font_color", Color(0.35, 0.85, 1.0))

	var err: Error = nm.join_online_target(room_dict)
	if err != OK:
		_is_connecting = false
		_log_net(3, "dialog_join_target_failed", {"code": code_str, "err": err})
		if _is_host_handover_jump:
			_restore_quick_match_host_after_failed_handover()
			return
		on_connection_failed(tr("Failed to open connection to room %s (code %d)") % [code_str, err])
		return

	var timeout_sec: float = nm.get_join_attempt_timeout_sec(_is_host_handover_jump) if nm.has_method("get_join_attempt_timeout_sec") else (4.0 if _is_host_handover_jump else 8.0)
	_invalidate_connect_timer()
	var attempt_id: int = _connect_attempt_id
	_connect_timer = get_tree().create_timer(timeout_sec)
	_connect_timer.timeout.connect(_on_connection_timeout.bind(attempt_id, timeout_sec))


# ==============================================================================
# Стандартные функции LAN / Radmin VPN (Вкладка 3)
# ==============================================================================
func _refresh_vpn_warning() -> void:
	if _vpn_warning_panel == null or _lbl_vpn_warning == null:
		return
	if not is_inside_tree() or not has_node("/root/NetworkManager"):
		_vpn_warning_panel.visible = false
		return
	var nm = get_node("/root/NetworkManager")
	if not nm.has_method("detect_active_vpn"):
		_vpn_warning_panel.visible = false
		return
	var info: Dictionary = nm.detect_active_vpn(true)
	var active: bool = bool(info.get("active", false))
	_vpn_warning_panel.visible = active
	if active:
		var summary: String = str(info.get("summary", "")).strip_edges()
		if summary.is_empty():
			_lbl_vpn_warning.text = tr("Active VPN detected — it may block network connections and P2P gameplay. Disable VPN before playing.")
		else:
			_lbl_vpn_warning.text = tr("Active VPN detected (%s) — it may block network connections and P2P gameplay. Disable VPN before playing.") % summary


func _refresh_detected_ips() -> void:
	if not is_inside_tree() or not has_node("/root/NetworkManager") or lbl_detected_ips == null:
		return
	var nm = get_node("/root/NetworkManager")
	var best_ip = nm.get_best_vpn_ip()
	if best_ip.begins_with("26."):
		lbl_detected_ips.text = tr("Radmin VPN detected: %s\n(share this IP with your friend on Discord)") % best_ip
		lbl_detected_ips.add_theme_color_override("font_color", Color(0.3, 0.95, 0.6))
	elif best_ip.begins_with("10."):
		lbl_detected_ips.text = tr("VPN detected: %s") % best_ip
		lbl_detected_ips.add_theme_color_override("font_color", Color(0.3, 0.95, 0.6))
	else:
		lbl_detected_ips.text = tr("Your IP (LAN): %s\n(for direct internet play use tabs 1–2 or Radmin VPN)") % best_ip
		lbl_detected_ips.add_theme_color_override("font_color", Color(0.9, 0.75, 0.3))


func _on_copy_my_ip_pressed() -> void:
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	var best_ip = nm.get_best_vpn_ip()
	DisplayServer.clipboard_set(best_ip)
	if btn_copy_my_ip:
		btn_copy_my_ip.text = tr("✓ Copied")
		btn_copy_my_ip.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		_copy_ip_feedback_timer = COPY_FEEDBACK_SEC
	if lbl_status:
		lbl_status.text = tr("✓ IP %s copied to clipboard!") % best_ip
		lbl_status.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))
		_status_clear_timer = 3.0


func _on_paste_ip_pressed() -> void:
	var clip = DisplayServer.clipboard_get().strip_edges()
	if not clip.is_empty():
		ip_input.text = clip


func _on_recent_server_selected(idx: int) -> void:
	if idx <= 0:
		return
	var chosen_ip = recent_servers_opt.get_item_text(idx)
	if ip_input and not chosen_ip.is_empty():
		ip_input.text = chosen_ip


func _save_nick() -> void:
	if name_input == null:
		return
	var nick = name_input.text.strip_edges()
	if not nick.is_empty():
		if has_node("/root/SettingsService"):
			var ss = get_node("/root/SettingsService")
			ss.player_name = nick
			ss.save()
		if has_node("/root/NetworkManager"):
			get_node("/root/NetworkManager").request_set_name(nick)


func _on_create_host_pressed() -> void:
	_cancel_quick_match_if_active()
	_is_connecting = false
	_save_nick()
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		var is_ser: bool = (not GameRules.is_free_flight()) and (_opt_create_lan_serious != null and _opt_create_lan_serious.selected == 1)
		var err = nm.create_server(nm.PORT, is_ser)
		if err == OK:
			host_created.emit()
		else:
			lbl_status.text = tr("Failed to host server: code %d") % err
			lbl_status.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))


func _on_join_pressed() -> void:
	if _is_connecting:
		return
	_cancel_quick_match_if_active()
	_save_nick()
	var target_ip = ip_input.text.strip_edges()
	if target_ip.is_empty():
		target_ip = "127.0.0.1"

	if target_ip.to_upper().begins_with("OBI-"):
		var disp := _get_dispatcher()
		if disp:
			disp.request_join_by_code(target_ip.to_upper())
			return

	_add_recent_ip(target_ip)

	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		_is_connecting = true
		if btn_join: btn_join.disabled = true
		if btn_host: btn_host.disabled = true
		lbl_status.text = tr("Connecting to %s:7777...\n(Waiting for server response, 8s timeout)...") % target_ip
		lbl_status.add_theme_color_override("font_color", Color(0.35, 0.85, 1.0))

		_log_net(1, "dialog_join_direct_ip", {"ip": target_ip})
		var err = nm.join_server(target_ip)
		if err != OK:
			_is_connecting = false
			_log_net(3, "dialog_join_direct_failed", {"ip": target_ip, "err": err})
			if btn_join: btn_join.disabled = false
			if btn_host: btn_host.disabled = false
			lbl_status.text = tr("Failed to create socket: code %d") % err
			lbl_status.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			return

		_invalidate_connect_timer()
		var attempt_id: int = _connect_attempt_id
		_connect_timer = get_tree().create_timer(8.0)
		_connect_timer.timeout.connect(_on_connection_timeout.bind(attempt_id, 8.0))


func _on_connection_timeout(attempt_id: int = -1, timeout_sec: float = 8.0) -> void:
	if attempt_id != _connect_attempt_id:
		return
	if _is_connecting:
		_is_connecting = false
		_invalidate_connect_timer()
		_log_net(2, "dialog_connection_timeout", {"timeout_sec": timeout_sec})
		if has_node("/root/NetworkManager"):
			get_node("/root/NetworkManager").disconnect_from_game()
		on_connection_failed(tr("Timeout (%ds): server did not respond.\nCheck that the host lobby is open.") % int(round(timeout_sec)))


func on_connection_succeeded() -> void:
	_log_net(1, "dialog_connection_succeeded", {})
	_is_connecting = false
	_sync_room_browser_active()
	_invalidate_connect_timer()
	_is_host_handover_jump = false
	_status_clear_timer = 0.0
	if btn_join: btn_join.disabled = false
	if btn_host: btn_host.disabled = false
	lbl_status.text = ""
	joined_server.emit()


func on_connection_failed(reason: String) -> void:
	_log_net(2, "dialog_connection_failed", {"reason": reason, "handover": _is_host_handover_jump})
	_is_connecting = false
	_sync_room_browser_active()
	_invalidate_connect_timer()
	if _is_host_handover_jump:
		_restore_quick_match_host_after_failed_handover()
		return
	if btn_join: btn_join.disabled = false
	if btn_host: btn_host.disabled = false
	lbl_status.text = reason
	lbl_status.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	_status_clear_timer = 8.0


func _restore_quick_match_host_after_failed_handover() -> void:
	_log_net(2, "dialog_handover_restored_host", {"queue_mode": _handover_queue_mode, "failed_code": _last_handover_code})
	_invalidate_connect_timer()
	_is_host_handover_jump = false
	_is_connecting = false
	var disp_fail := _get_dispatcher()
	if disp_fail and disp_fail.has_method("notify_quick_match_handover_failed"):
		disp_fail.notify_quick_match_handover_failed(_last_handover_code)
	_last_handover_code = ""
	var q_mode: String = _handover_queue_mode if not _handover_queue_mode.is_empty() else "duel_1v1"
	var is_ser: bool = q_mode.ends_with(":serious")
	var base_q_mode: String = q_mode.trim_suffix(":serious")
	for m in QM_MODES:
		if str(m["key"]) == base_q_mode:
			GameRules.play_mode = int(m["play_mode"]) as GameRules.PlayMode
			GameRules.current_mode = int(m["game_mode"]) as GameRules.GameMode
			break
	if has_node("/root/NetworkManager"):
		var nm = get_node("/root/NetworkManager")
		var p_name := name_input.text.strip_edges() if name_input else str(nm.my_player_name)
		if nm.create_online_room(true, "", "Quick Match (%s)" % p_name, is_ser) == OK:
			var disp := _get_dispatcher()
			if disp:
				disp.is_quick_match_hosted_room = true
			call_deferred("emit_signal", "host_created")


func _log_net(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"NET", lvl, evt, data)
