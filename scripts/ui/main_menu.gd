class_name MainMenu
extends Control

# ─────────────────────────────────────────────────────────────────────────────
# Preloads
# ─────────────────────────────────────────────────────────────────────────────
const NetConnectDialogScript  = preload("res://scripts/ui/net_connect_dialog.gd")
const LobbyScreenScript       = preload("res://scripts/ui/lobby_screen.gd")
const SoloSetupScreenScript       = preload("res://ui/solo_setup_screen.gd")
const DuelSetupScreenScript       = preload("res://ui/duel_setup_screen.gd")
const FreezeSetupScreenScript     = preload("res://ui/freeze_setup_screen.gd")
const FreeFlightSetupScreenScript = preload("res://ui/free_flight_setup_screen.gd")
const WorkshopScreenScript    = preload("res://scripts/ui/workshop_screen.gd")
const CustomMapIOScript       = preload("res://scripts/maps/custom_map_io.gd")
const DemosScreenScript       = preload("res://scripts/ui/demos_screen.gd")
const DemoFormatScript        = preload("res://scripts/demo/demo_format.gd")
const DemoViewerScript        = preload("res://scripts/demo/demo_viewer.gd")
const PreviewTrashHelper      = preload("res://scripts/ui/preview_trash_helper.gd")
const PlayerCardScreenScene   = preload("res://scenes/ui/player_card_screen.tscn")
const WorldMapViewScript      = preload("res://scripts/ui/world_map_view.gd")

const GameRules = preload("res://autoload/game_rules.gd")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const SettingsScreenScript = preload("res://ui/settings/settings_screen.gd")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const LoadingOverlayScript = preload("res://scripts/ui/loading_overlay.gd")

# ─────────────────────────────────────────────────────────────────────────────
# UI References
# ─────────────────────────────────────────────────────────────────────────────
static var show_demos_on_load: bool = false

var _net_connect_dialog: NetConnectDialog = null
var _lobby_screen:       LobbyScreen      = null
var _settings_panel:     Control          = null
var _solo_setup:         Control          = null   # SoloSetupScreen
var _duel_setup:         Control          = null   # DuelSetupScreen
var _freeze_setup:       Control          = null   # FreezeSetupScreen
var _free_flight_setup:  Control          = null   # FreeFlightSetupScreen
var _mode_select:        Control          = null
var _pending_flow:       String           = "solo"

const ControllerPanelScript = preload("res://ui/controller_panel.gd")
const UITheme               = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene       = preload("res://ui/components/menu_button.tscn")
const ConfirmDialogScene    = preload("res://ui/components/confirm_dialog.tscn")
const NoiseGrainTex         = preload("res://ui/textures/noise_grain.png")

var _btn_solo:       Button = null
var _btn_net:        Button = null
var _btn_settings:   Button = null
var _btn_quit:       Button = null
var _btn_workshop:   Button = null
var _workshop:       Control = null
var _btn_demos:      Button = null
var _demos_screen:   Control = null
var _btn_player_card: Button = null
var _profile_avatar: PanelContainer = null
var _profile_name_lbl: Label = null
var _profile_sub_lbl: Label = null
var _subtitle_lbl:   Label = null
var _mode_title_lbl: Label = null
var _mode_btn_duel:  ModeCardButton = null
var _mode_btn_football: ModeCardButton = null
var _mode_btn_freeze: ModeCardButton = null
var _mode_btn_free_flight: ModeCardButton = null
var _mode_btn_back:  Button = null
var _player_card:    Control = null
var _center_root:     Control = null
var _menu_margin:     MarginContainer = null
var _outer_vbox:      VBoxContainer = null
var _btn_col:         VBoxContainer = null
var _logo_rect:       TextureRect = null
var _confirm_quit:   AcidConfirmDialog = null
var _menu_btns:       Array[AcidMenuButton] = []

var _version_lbl: Label = null
var _world_map_layer: Control = null
var _world_map_view: Control = null
var _online_count_lbl: Label = null
var _idle_worker_gen: int = 0
var _idle_worker_active: bool = false
var _is_leaving_menu: bool = false

# ─────────────────────────────────────────────────────────────────────────────
# _ready
# ─────────────────────────────────────────────────────────────────────────────
func _make_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0
	ctrl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ctrl.grow_vertical = Control.GROW_DIRECTION_BOTH

func _ready() -> void:
	CustomMapIOScript.set_runtime_game_mode(false)
	CustomMapIOScript.clear_runtime_caches()
	_make_full_rect(self)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	LoadingOverlayScript.hide_loading()

	_build_ui()
	_setup_net_dialogs()
	_connect_network_signals()
	_animate_entrance()
	var sfx := get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("play_lobby_music"):
		sfx.play_lobby_music(0.6)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		call_deferred("_refresh_menu_locale")


func _refresh_menu_locale() -> void:
	if _subtitle_lbl != null and is_instance_valid(_subtitle_lbl):
		_subtitle_lbl.text = tr("COMPETITIVE FPV ARENA")
	if _btn_solo != null and is_instance_valid(_btn_solo):
		_btn_solo.text = tr("PLAY")
	if _btn_net != null and is_instance_valid(_btn_net):
		_btn_net.text = tr("MULTIPLAYER")
	if _btn_workshop != null and is_instance_valid(_btn_workshop):
		_btn_workshop.text = tr("WORKSHOP")
	if _btn_demos != null and is_instance_valid(_btn_demos):
		_btn_demos.text = tr("REPLAYS")
	if _btn_settings != null and is_instance_valid(_btn_settings):
		_btn_settings.text = tr("SETTINGS")
	if _btn_quit != null and is_instance_valid(_btn_quit):
		_btn_quit.text = tr("QUIT")
	if _profile_sub_lbl != null and is_instance_valid(_profile_sub_lbl):
		_profile_sub_lbl.text = tr("PROFILE & STATS")
	_refresh_profile_badge()
	if _mode_title_lbl != null and is_instance_valid(_mode_title_lbl):
		_mode_title_lbl.text = tr("SELECT GAME MODE")
	if _mode_btn_duel != null and is_instance_valid(_mode_btn_duel):
		_mode_btn_duel.set_title(tr("DUEL"))
	if _mode_btn_football != null and is_instance_valid(_mode_btn_football):
		_mode_btn_football.set_title(tr("FOOTBALL"))
	if _mode_btn_freeze != null and is_instance_valid(_mode_btn_freeze):
		_mode_btn_freeze.set_title(tr("FREEZE TAG"))
	if _mode_btn_free_flight != null and is_instance_valid(_mode_btn_free_flight):
		_mode_btn_free_flight.set_title(tr("FREE FLIGHT"))
	if _mode_btn_back != null and is_instance_valid(_mode_btn_back):
		_mode_btn_back.text = tr("BACK")


func _exit_tree() -> void:
	_is_leaving_menu = true
	_idle_worker_gen += 1
	var sfx := get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("stop_lobby_music"):
		sfx.stop_lobby_music(0.25)

# ─────────────────────────────────────────────────────────────────────────────
# UI Build
# ─────────────────────────────────────────────────────────────────────────────
func _build_ui() -> void:
	var bg := ColorRect.new()
	_make_full_rect(bg)
	bg.color = UI.BG_MAIN
	add_child(bg)

	var noise := TextureRect.new()
	_make_full_rect(noise)
	noise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	noise.texture = NoiseGrainTex
	noise.stretch_mode = TextureRect.STRETCH_TILE
	add_child(noise)

	_build_world_map_layer()

	var center_root := Control.new()
	center_root.name = "MainMenuCenterRoot"
	_make_full_rect(center_root)
	center_root.theme = UITheme
	center_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center_root)
	_center_root = center_root

	var menu_root := MarginContainer.new()
	_make_full_rect(menu_root)
	menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_theme_constant_override("margin_left", UI.SAFE_MARGIN)
	menu_root.add_theme_constant_override("margin_top", UI.SAFE_MARGIN)
	menu_root.add_theme_constant_override("margin_right", UI.SAFE_MARGIN)
	menu_root.add_theme_constant_override("margin_bottom", UI.SAFE_MARGIN)
	center_root.add_child(menu_root)
	_menu_margin = menu_root

	_center_root.visibility_changed.connect(func() -> void:
		if _world_map_layer:
			_world_map_layer.visible = _center_root.visible
		if _center_root.visible:
			_refresh_profile_badge()
			_update_menu_layout()
			if has_node("/root/NetworkManager"):
				var nm := get_node("/root/NetworkManager")
				if nm.get("world_map_presence") != null and nm.world_map_presence.has_method("refresh_now"):
					nm.world_map_presence.refresh_now()
	)

	var main_panel := _build_center_panel()
	menu_root.add_child(main_panel)

	var profile_badge := _build_profile_badge()
	center_root.add_child(profile_badge)
	_refresh_profile_badge()
	var ss_prof := get_node_or_null("/root/SettingsService")
	if ss_prof != null and ss_prof.has_signal("avatar_settings_changed") and not ss_prof.avatar_settings_changed.is_connected(_refresh_profile_badge):
		ss_prof.avatar_settings_changed.connect(_refresh_profile_badge)
	resized.connect(_update_menu_layout)
	_update_menu_layout()

	_version_lbl = Label.new()
	_version_lbl.text = "OBI-FPV v%s" % GameRules.GAME_VERSION
	_version_lbl.theme = UITheme
	_version_lbl.theme_type_variation = &"LabelCaption"
	_version_lbl.anchor_left   = 0.0
	_version_lbl.anchor_top    = 1.0
	_version_lbl.anchor_right  = 0.0
	_version_lbl.anchor_bottom = 1.0
	_version_lbl.offset_left   = float(UI.SAFE_MARGIN)
	_version_lbl.offset_top    = -32.0
	_version_lbl.offset_right  = 260.0
	_version_lbl.offset_bottom = -12.0
	add_child(_version_lbl)

	_confirm_quit = ConfirmDialogScene.instantiate()
	_confirm_quit.theme = UITheme
	_confirm_quit.z_index = 25
	_confirm_quit.confirmed.connect(func(): get_tree().quit())
	add_child(_confirm_quit)


func _build_world_map_layer() -> void:
	_world_map_layer = Control.new()
	_make_full_rect(_world_map_layer)
	_world_map_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_world_map_layer)

	_world_map_view = WorldMapViewScript.new()
	_world_map_view.anchor_left   = 0.27
	_world_map_view.anchor_top    = 0.08
	_world_map_view.anchor_right  = 0.97
	_world_map_view.anchor_bottom = 0.90
	_world_map_view.offset_left   = 0.0
	_world_map_view.offset_top    = 0.0
	_world_map_view.offset_right  = 0.0
	_world_map_view.offset_bottom = 0.0
	_world_map_layer.add_child(_world_map_view)

	_online_count_lbl = Label.new()
	_online_count_lbl.theme = UITheme
	_online_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_online_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_online_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_online_count_lbl.anchor_left   = 1.0
	_online_count_lbl.anchor_top    = 1.0
	_online_count_lbl.anchor_right  = 1.0
	_online_count_lbl.anchor_bottom = 1.0
	_online_count_lbl.offset_left   = -240.0
	_online_count_lbl.offset_top    = -40.0
	_online_count_lbl.offset_right  = -float(UI.SAFE_MARGIN)
	_online_count_lbl.offset_bottom = -10.0
	_online_count_lbl.add_theme_font_size_override("font_size", 20)
	_online_count_lbl.add_theme_color_override("font_color", Color("#C8FF1A"))
	_online_count_lbl.add_theme_color_override("font_shadow_color", Color(0.588, 0.749, 0.078, 0.45))
	_online_count_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_online_count_lbl.add_theme_constant_override("shadow_offset_y", 0)
	_online_count_lbl.add_theme_constant_override("shadow_outline_size", 7)
	_online_count_lbl.text = "● 0"
	_world_map_layer.add_child(_online_count_lbl)

	if has_node("/root/NetworkManager"):
		var nm := get_node("/root/NetworkManager")
		var presence: Variant = nm.get("world_map_presence")
		if presence != null and is_instance_valid(presence):
			if presence.has_signal("presence_updated"):
				presence.presence_updated.connect(_on_world_map_presence_updated)
			var pts: Variant = presence.get("cached_points")
			var cnt: int = int(presence.get("online_count"))
			if pts is Array:
				_on_world_map_presence_updated(pts, cnt)

func _on_world_map_presence_updated(points: Array, online_count: int) -> void:
	if _world_map_view != null and is_instance_valid(_world_map_view):
		_world_map_view.set_player_points(points)
	if _online_count_lbl != null and is_instance_valid(_online_count_lbl):
		_online_count_lbl.text = "● %d" % maxi(0, online_count)

func _build_ghost_decor() -> void:
	var layer := Control.new()
	_make_full_rect(layer)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)

	var ghosts := [
		["01", 0.58, 0.14, 180],
		["»",  0.76, 0.36, 220],
		["icon:bolt", 0.54, 0.58, 150],
		["94", 0.72, 0.72, 190],
	]
	for g in ghosts:
		var s: String = str(g[0])
		if s.begins_with("icon:"):
			var tr := UIIcons.make_icon_rect(s.trim_prefix("icon:"), int(g[3]), UI.GHOST_DECOR)
			tr.anchor_left = float(g[1])
			tr.anchor_top  = float(g[2])
			layer.add_child(tr)
		else:
			var lbl := Label.new()
			lbl.text = s
			lbl.theme = UITheme
			lbl.theme_type_variation = &"LabelTitle"
			lbl.add_theme_font_size_override("font_size", int(g[3]))
			lbl.add_theme_color_override("font_color", UI.GHOST_DECOR)
			lbl.anchor_left = float(g[1])
			lbl.anchor_top  = float(g[2])
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			layer.add_child(lbl)


func _load_replaceable_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Texture2D = load(res_path) as Texture2D
		if loaded != null:
			return loaded
	if FileAccess.file_exists(res_path):
		var img := Image.new()
		var err: Error = img.load(ProjectSettings.globalize_path(res_path))
		if err != OK:
			err = img.load(res_path)
		if err == OK and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _build_center_panel() -> Control:
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", UI.GROUP_GAP)
	_outer_vbox = outer

	var logo_vb := VBoxContainer.new()
	logo_vb.add_theme_constant_override("separation", UI.SPACE_4)
	outer.add_child(logo_vb)

	const LOGO_TITLE_PATH: String = "res://ui/textures/logo_title.png"
	var logo_tex: Texture2D = _load_replaceable_texture(LOGO_TITLE_PATH)
	if logo_tex != null:
		var logo_rect := TextureRect.new()
		logo_rect.name = "LogoTitleRect"
		logo_rect.texture = logo_tex
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		logo_rect.custom_minimum_size = Vector2(340, 122)
		logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_vb.add_child(logo_rect)
		_logo_rect = logo_rect
	else:
		var title := Label.new()
		title.text = "OBI-FPV"
		title.theme_type_variation = &"LabelTitle"
		logo_vb.add_child(title)

	var subtitle := Label.new()
	subtitle.text = tr("COMPETITIVE FPV ARENA")
	subtitle.theme_type_variation = &"LabelCaption"
	logo_vb.add_child(subtitle)
	_subtitle_lbl = subtitle

	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", UI.BTN_GAP)
	btn_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn_col.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_col.custom_minimum_size = Vector2(UI.MENU_BTN_W, 0)
	outer.add_child(btn_col)
	_btn_col = btn_col

	_btn_solo = _make_menu_btn(tr("PLAY"), AcidMenuButton.VariantKind.MENU_PRIMARY)
	_btn_solo.pressed.connect(_on_solo_pressed)
	btn_col.add_child(_btn_solo)

	_btn_net = _make_menu_btn(tr("MULTIPLAYER"), AcidMenuButton.VariantKind.MENU_SECONDARY)
	_btn_net.pressed.connect(_on_net_pressed)
	btn_col.add_child(_btn_net)

	_btn_workshop = _make_menu_btn(tr("WORKSHOP"), AcidMenuButton.VariantKind.MENU_SECONDARY)
	_btn_workshop.pressed.connect(_on_workshop_pressed)
	btn_col.add_child(_btn_workshop)

	_btn_demos = _make_menu_btn(tr("REPLAYS"), AcidMenuButton.VariantKind.MENU_SECONDARY)
	_btn_demos.pressed.connect(_on_demos_pressed)
	btn_col.add_child(_btn_demos)

	_btn_settings = _make_menu_btn(tr("SETTINGS"), AcidMenuButton.VariantKind.MENU_SECONDARY)
	_btn_settings.pressed.connect(_on_settings_pressed)
	btn_col.add_child(_btn_settings)

	_btn_quit = _make_menu_btn(tr("QUIT"), AcidMenuButton.VariantKind.MENU_SECONDARY)
	_btn_quit.pressed.connect(_on_quit_pressed)
	btn_col.add_child(_btn_quit)

	_menu_btns = [
		_btn_solo as AcidMenuButton,
		_btn_net as AcidMenuButton,
		_btn_workshop as AcidMenuButton,
		_btn_demos as AcidMenuButton,
		_btn_settings as AcidMenuButton,
		_btn_quit as AcidMenuButton,
	]
	for i in range(_menu_btns.size()):
		var b := _menu_btns[i]
		var prev_b := _menu_btns[(i - 1 + _menu_btns.size()) % _menu_btns.size()]
		var next_b := _menu_btns[(i + 1) % _menu_btns.size()]
		b.focus_neighbor_top = b.get_path_to(prev_b)
		b.focus_neighbor_bottom = b.get_path_to(next_b)
		b.mouse_entered.connect(func() -> void:
			_set_active_menu_btn(b)
		)
		b.mouse_exited.connect(func() -> void:
			if b.has_focus():
				b.release_focus()
			_set_active_menu_btn(null)
		)
		b.focus_entered.connect(_set_active_menu_btn.bind(b))
		b.focus_exited.connect(func() -> void:
			if not b.is_hovered():
				_set_active_menu_btn(null)
		)

	return outer


func _build_profile_badge() -> Button:
	var btn := Button.new()
	btn.name = "ProfileBadgeButton"
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.anchor_left = 1.0
	btn.anchor_top = 0.0
	btn.anchor_right = 1.0
	btn.anchor_bottom = 0.0
	btn.offset_left = -float(UI.SAFE_MARGIN) - 276.0
	btn.offset_top = float(UI.SAFE_MARGIN)
	btn.offset_right = -float(UI.SAFE_MARGIN)
	btn.offset_bottom = float(UI.SAFE_MARGIN) + 64.0
	btn.pressed.connect(_on_player_card_pressed)

	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.92)
	sb_n.border_color = UI.BORDER_DEFAULT
	sb_n.border_width = UI.BORDER_W
	sb_n.cut_size = UI.CUT_SM
	sb_n.content_margin_left = 12.0
	sb_n.content_margin_right = 16.0
	sb_n.content_margin_top = 8.0
	sb_n.content_margin_bottom = 8.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = UI.BG_PANEL_ALT
	sb_h.border_color = UI.ACCENT_PRIMARY

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 12.0
	hb.offset_right = -14.0
	hb.offset_top = 8.0
	hb.offset_bottom = -8.0
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 12)
	btn.add_child(hb)

	_profile_avatar = AvatarServiceScript.build_avatar_widget(AvatarServiceScript.get_local_texture(), 44, UI.ACCENT_PRIMARY)
	hb.add_child(_profile_avatar)

	var txt_vb := VBoxContainer.new()
	txt_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	txt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_vb.add_theme_constant_override("separation", 2)
	hb.add_child(txt_vb)

	_profile_name_lbl = Label.new()
	_profile_name_lbl.text = tr("PILOT")
	_profile_name_lbl.theme_type_variation = &"LabelBody"
	_profile_name_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_profile_name_lbl.clip_text = true
	_profile_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_vb.add_child(_profile_name_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = tr("PROFILE & STATS")
	sub_lbl.theme_type_variation = &"LabelCaption"
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_vb.add_child(sub_lbl)
	_profile_sub_lbl = sub_lbl

	_btn_player_card = btn
	return btn


func _refresh_profile_badge() -> void:
	if _profile_avatar != null and is_instance_valid(_profile_avatar):
		AvatarServiceScript.update_avatar_widget(_profile_avatar, AvatarServiceScript.get_local_texture(), true, UI.ACCENT_PRIMARY)
	if _profile_name_lbl != null and is_instance_valid(_profile_name_lbl):
		var ss_n := get_node_or_null("/root/SettingsService")
		var p_name: String = str(ss_n.player_name) if (ss_n != null and "player_name" in ss_n and not str(ss_n.player_name).strip_edges().is_empty()) else tr("Pilot")
		_profile_name_lbl.text = p_name


func _update_menu_layout() -> void:
	var vp_size: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1920.0, 1080.0)
	var compact: bool = vp_size.y < 820.0
	var safe_m: int = 28 if compact else UI.SAFE_MARGIN

	if _menu_margin != null:
		_menu_margin.add_theme_constant_override("margin_left", safe_m)
		_menu_margin.add_theme_constant_override("margin_top", safe_m)
		_menu_margin.add_theme_constant_override("margin_right", safe_m)
		_menu_margin.add_theme_constant_override("margin_bottom", safe_m)
	if _outer_vbox != null:
		_outer_vbox.add_theme_constant_override("separation", 16 if compact else UI.GROUP_GAP)
	if _btn_col != null:
		_btn_col.add_theme_constant_override("separation", 10 if compact else UI.BTN_GAP)
	if _logo_rect != null:
		_logo_rect.custom_minimum_size = Vector2(310, 68) if compact else Vector2(360, 82)
	var btn_h: int = 58 if compact else UI.MENU_BTN_H
	for b in _menu_btns:
		if b != null and is_instance_valid(b):
			b.custom_minimum_size = Vector2(UI.MENU_BTN_W, btn_h)
	if _btn_player_card != null and is_instance_valid(_btn_player_card):
		_btn_player_card.offset_left = -float(safe_m) - 276.0
		_btn_player_card.offset_top = float(safe_m)
		_btn_player_card.offset_right = -float(safe_m)
		_btn_player_card.offset_bottom = float(safe_m) + 64.0
	if _version_lbl != null and is_instance_valid(_version_lbl):
		_version_lbl.offset_left = float(safe_m)
	if _online_count_lbl != null and is_instance_valid(_online_count_lbl):
		_online_count_lbl.offset_right = -float(safe_m)


func _set_active_menu_btn(target: AcidMenuButton) -> void:
	for b in _menu_btns:
		if b == null or not is_instance_valid(b):
			continue
		var want_primary := (b == target)
		var want_variant := AcidMenuButton.VariantKind.MENU_PRIMARY if want_primary else AcidMenuButton.VariantKind.MENU_SECONDARY
		if b.variant != want_variant:
			b.variant = want_variant
			if want_primary:
				b.modulate = Color(0.82, 1.0, 0.45, 1.0)
				var tw := b.create_tween()
				tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
				tw.set_ease(Tween.EASE_OUT)
				tw.set_trans(Tween.TRANS_QUAD)
				tw.tween_property(b, "modulate", Color.WHITE, UI.ANIM_FAST)
			else:
				b.modulate = Color.WHITE


func _focus_first_menu_btn() -> void:
	_set_active_menu_btn(null)


func _make_menu_btn(p_text: String, kind: int) -> Button:
	var btn := MenuButtonScene.instantiate() as AcidMenuButton
	btn.text = p_text
	btn.variant = kind
	return btn


func _make_main_btn(p_text: String, col: Color, min_h: int, font_sz: int) -> Button:
	var btn = Button.new()
	btn.text = p_text
	btn.custom_minimum_size = Vector2(300, min_h)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", col)

	var s_normal = StyleBoxFlat.new()
	s_normal.bg_color = Color(col.r * 0.08, col.g * 0.08, col.b * 0.08, 0.65)
	s_normal.border_color = Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 0.6)
	s_normal.set_border_width_all(1)
	s_normal.set_corner_radius_all(8)
	s_normal.content_margin_left   = 20.0
	s_normal.content_margin_right  = 20.0
	s_normal.content_margin_top    = 8.0
	s_normal.content_margin_bottom = 8.0
	btn.add_theme_stylebox_override("normal", s_normal)

	var s_hover = StyleBoxFlat.new()
	s_hover.bg_color = Color(col.r * 0.18, col.g * 0.18, col.b * 0.18, 0.9)
	s_hover.border_color = col
	s_hover.set_border_width_all(2)
	s_hover.set_corner_radius_all(8)
	s_hover.content_margin_left   = 20.0
	s_hover.content_margin_right  = 20.0
	s_hover.content_margin_top    = 8.0
	s_hover.content_margin_bottom = 8.0
	btn.add_theme_stylebox_override("hover", s_hover)

	var s_pressed = StyleBoxFlat.new()
	s_pressed.bg_color = Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 1.0)
	s_pressed.border_color = col
	s_pressed.set_border_width_all(2)
	s_pressed.set_corner_radius_all(8)
	s_pressed.content_margin_left   = 20.0
	s_pressed.content_margin_right  = 20.0
	s_pressed.content_margin_top    = 8.0
	s_pressed.content_margin_bottom = 8.0
	btn.add_theme_stylebox_override("pressed", s_pressed)

	return btn


func _radmin_guide_text() -> String:
	return SettingsScreenScript.get_radmin_guide_text()


func _facts_text() -> String:
	return SettingsScreenScript.get_facts_text()



# ─────────────────────────────────────────────────────────────────────────────
# Network dialogs setup
# ─────────────────────────────────────────────────────────────────────────────
func _setup_net_dialogs() -> void:
	_net_connect_dialog = NetConnectDialogScript.new()
	_net_connect_dialog.name    = "NetConnectDialog"
	_net_connect_dialog.visible = false
	_net_connect_dialog.z_index = 10
	_make_full_rect(_net_connect_dialog)
	_net_connect_dialog.host_created.connect(_on_host_created)
	_net_connect_dialog.joined_server.connect(_on_joined_server)
	_net_connect_dialog.cancelled.connect(_on_net_dialog_cancelled)
	add_child(_net_connect_dialog)

	_lobby_screen = LobbyScreenScript.new()
	_lobby_screen.name    = "LobbyScreen"
	_lobby_screen.visible = false
	_lobby_screen.z_index = 10
	_make_full_rect(_lobby_screen)
	_lobby_screen.leave_lobby_requested.connect(_on_leave_lobby)
	_lobby_screen.start_game_requested.connect(_on_lobby_start_game)
	add_child(_lobby_screen)

	_settings_panel = _build_settings_overlay()
	add_child(_settings_panel)

	# Экран выбора стороны/класса для одиночной игры (ТЗ 5.2)
	_solo_setup = SoloSetupScreenScript.new()
	_solo_setup.name = "SoloSetupScreen"
	_solo_setup.visible = false
	_solo_setup.z_index = 15
	_make_full_rect(_solo_setup)
	_solo_setup.start_requested.connect(_on_solo_setup_start)
	_solo_setup.cancelled.connect(_on_solo_setup_cancelled)
	add_child(_solo_setup)

	_duel_setup = DuelSetupScreenScript.new()
	_duel_setup.name = "DuelSetupScreen"
	_duel_setup.visible = false
	_duel_setup.z_index = 15
	_make_full_rect(_duel_setup)
	_duel_setup.start_requested.connect(_on_duel_setup_start)
	_duel_setup.cancelled.connect(_on_duel_setup_cancelled)
	add_child(_duel_setup)

	_freeze_setup = FreezeSetupScreenScript.new()
	_freeze_setup.name = "FreezeSetupScreen"
	_freeze_setup.visible = false
	_freeze_setup.z_index = 15
	_make_full_rect(_freeze_setup)
	_freeze_setup.start_requested.connect(_on_freeze_setup_start)
	_freeze_setup.cancelled.connect(_on_freeze_setup_cancelled)
	add_child(_freeze_setup)

	_free_flight_setup = FreeFlightSetupScreenScript.new()
	_free_flight_setup.name = "FreeFlightSetupScreen"
	_free_flight_setup.visible = false
	_free_flight_setup.z_index = 15
	_make_full_rect(_free_flight_setup)
	_free_flight_setup.start_requested.connect(_on_free_flight_setup_start)
	_free_flight_setup.cancelled.connect(_on_free_flight_setup_cancelled)
	add_child(_free_flight_setup)

	_mode_select = _build_mode_select_overlay()
	add_child(_mode_select)

	_workshop = WorkshopScreenScript.new()
	_workshop.name = "WorkshopScreen"
	_workshop.visible = false
	_workshop.z_index = 15
	_make_full_rect(_workshop)
	_workshop.closed.connect(_on_workshop_closed)
	_workshop.play_requested.connect(_on_workshop_play)
	_workshop.edit_requested.connect(_on_workshop_edit)
	_workshop.new_requested.connect(_on_workshop_new)
	add_child(_workshop)

	_demos_screen = DemosScreenScript.new()
	_demos_screen.name = "DemosScreen"
	_demos_screen.visible = false
	_demos_screen.z_index = 15
	_make_full_rect(_demos_screen)
	_demos_screen.closed.connect(_on_demos_closed)
	_demos_screen.play_demo_requested.connect(_on_play_demo)
	add_child(_demos_screen)

	_player_card = PlayerCardScreenScene.instantiate()
	_player_card.name = "PlayerCardScreen"
	_player_card.visible = false
	_player_card.z_index = 15
	_make_full_rect(_player_card)
	_player_card.closed.connect(_on_player_card_closed)
	add_child(_player_card)

	if show_demos_on_load:
		show_demos_on_load = false
		_on_demos_pressed()


func _build_settings_overlay() -> Control:
	var panel := SettingsScreenScript.new()
	panel.name = "SettingsScreen"
	panel.context = SettingsScreenScript.Context.MAIN_MENU
	panel.visible = false
	panel.z_index = 20
	_make_full_rect(panel)
	panel.set_world_map_texture_provider(func() -> Texture2D:
		if _world_map_view != null and _world_map_view.has_method("get_static_texture"):
			return _world_map_view.get_static_texture()
		return null
	)
	panel.back_requested.connect(_on_settings_back_pressed)
	return panel


func _on_settings_back_pressed() -> void:
	if _settings_panel:
		_settings_panel.visible = false
	if _center_root:
		_center_root.visible = true




func _connect_network_signals() -> void:
	if not has_node("/root/NetworkManager"):
		return
	var nm = get_node("/root/NetworkManager")
	if not nm.game_started.is_connected(_on_game_started):
		nm.game_started.connect(_on_game_started)
	if not nm.connection_succeeded.is_connected(_on_connection_succeeded):
		nm.connection_succeeded.connect(_on_connection_succeeded)
	if not nm.connection_failed.is_connected(_on_connection_failed):
		nm.connection_failed.connect(_on_connection_failed)
	if not nm.connection_rejected.is_connected(_on_connection_rejected):
		nm.connection_rejected.connect(_on_connection_rejected)
	if not nm.server_disconnected.is_connected(_on_server_disconnected):
		nm.server_disconnected.connect(_on_server_disconnected)


func _animate_entrance() -> void:
	modulate.a = 0.0
	var tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(self, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)


# ─────────────────────────────────────────────────────────────────────────────
# Button handlers
# ─────────────────────────────────────────────────────────────────────────────
func _set_play_mode_value(pm: GameRules.PlayMode) -> void:
	GameRules.play_mode = pm
	var gr_n = get_node_or_null("/root/GameRules")
	if gr_n:
		gr_n.play_mode = pm

func _set_play_mode(is_duel_mode: bool) -> void:
	_set_play_mode_value(GameRules.PlayMode.DUEL if is_duel_mode else GameRules.PlayMode.FOOTBALL)

func _build_mode_select_overlay() -> Control:
	var root := ColorRect.new()
	root.name = "ModeSelectOverlay"
	root.theme = UITheme
	root.visible = false
	root.z_index = 15
	root.color = UI.OVERLAY_DIM
	_make_full_rect(root)

	var cc := CenterContainer.new()
	_make_full_rect(cc)
	root.add_child(cc)

	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelWindow"
	card.custom_minimum_size = Vector2(maxf(UI.MODAL_LARGE_W, 960.0), 0)
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_24)
	card.add_child(vb)

	var lbl := Label.new()
	lbl.text = tr("SELECT GAME MODE")
	lbl.theme_type_variation = &"LabelSection"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(lbl)
	_mode_title_lbl = lbl

	var cards_margin := MarginContainer.new()
	cards_margin.add_theme_constant_override("margin_left", 8)
	cards_margin.add_theme_constant_override("margin_right", 8)
	cards_margin.add_theme_constant_override("margin_top", 8)
	cards_margin.add_theme_constant_override("margin_bottom", 8)
	vb.add_child(cards_margin)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 16)
	cards_margin.add_child(hbox)

	var tex_duel := preload("res://ui/icons/modes/duel_mode.png")
	var tex_football := preload("res://ui/icons/modes/football_mode.png")
	var tex_free_flight := UIIcons.get_free_flight_mode_icon()
	var tex_freeze := FreezeSetupScreenScript.get_mode_icon_texture()

	var btn_duel := ModeCardButton.new()
	btn_duel.custom_minimum_size = Vector2(220, 260)
	btn_duel.setup(tr("DUEL"), "", tex_duel, 164)
	btn_duel.pressed.connect(func(): _on_play_mode_selected(GameRules.PlayMode.DUEL))
	hbox.add_child(btn_duel)
	_mode_btn_duel = btn_duel

	var btn_football := ModeCardButton.new()
	btn_football.custom_minimum_size = Vector2(220, 260)
	btn_football.setup(tr("FOOTBALL"), "", tex_football, 164)
	btn_football.pressed.connect(func(): _on_play_mode_selected(GameRules.PlayMode.FOOTBALL))
	hbox.add_child(btn_football)
	_mode_btn_football = btn_football

	var btn_freeze := ModeCardButton.new()
	btn_freeze.custom_minimum_size = Vector2(220, 260)
	btn_freeze.accent_color = UI.STATE_FREEZE
	btn_freeze.setup(tr("FREEZE TAG"), "", tex_freeze, 164)
	btn_freeze.pressed.connect(func(): _on_play_mode_selected(GameRules.PlayMode.FREEZE_TAG))
	hbox.add_child(btn_freeze)
	_mode_btn_freeze = btn_freeze

	var btn_free_flight := ModeCardButton.new()
	btn_free_flight.custom_minimum_size = Vector2(220, 260)
	btn_free_flight.setup(tr("FREE FLIGHT"), "", tex_free_flight, 164)
	btn_free_flight.pressed.connect(func(): _on_play_mode_selected(GameRules.PlayMode.FREE_FLIGHT))
	hbox.add_child(btn_free_flight)
	_mode_btn_free_flight = btn_free_flight

	var mode_btns: Array[ModeCardButton] = [btn_duel, btn_football, btn_freeze, btn_free_flight]
	for mb in mode_btns:
		mb.mouse_entered.connect(func() -> void:
			for other in mode_btns:
				other.is_selected = (other == mb)
		)
		mb.focus_entered.connect(func() -> void:
			for other in mode_btns:
				other.is_selected = (other == mb)
		)
		mb.mouse_exited.connect(func() -> void:
			if not mb.has_focus():
				mb.is_selected = false
		)
		mb.focus_exited.connect(func() -> void:
			if not mb.is_hovered():
				mb.is_selected = false
		)

	var footer := HBoxContainer.new()
	vb.add_child(footer)

	var btn_back := _make_menu_btn(tr("BACK"), AcidMenuButton.VariantKind.SECONDARY)
	_mode_btn_back = btn_back
	btn_back.pressed.connect(func():
		_mode_select.visible = false
		if _center_root:
			_center_root.visible = true
			_focus_first_menu_btn()
	)
	footer.add_child(btn_back)
	return root

func _on_mode_selected(is_duel_mode: bool) -> void:
	_on_play_mode_selected(GameRules.PlayMode.DUEL if is_duel_mode else GameRules.PlayMode.FOOTBALL)

func _on_play_mode_selected(pm: GameRules.PlayMode) -> void:
	_set_play_mode_value(pm)
	if _mode_select:
		_mode_select.visible = false
	if _pending_flow == "solo":
		if pm == GameRules.PlayMode.FREE_FLIGHT:
			if _free_flight_setup:
				_free_flight_setup.visible = true
		elif pm == GameRules.PlayMode.DUEL:
			if _duel_setup:
				_duel_setup.visible = true
		elif pm == GameRules.PlayMode.FREEZE_TAG:
			if _freeze_setup:
				_freeze_setup.visible = true
		else:
			if _solo_setup:
				_solo_setup.visible = true
	else:
		if has_node("/root/SettingsService"):
			get_node("/root/SettingsService").is_solo_mode = false
		if _net_connect_dialog:
			_net_connect_dialog.visible = true
			if _net_connect_dialog.has_method("_refresh_detected_ips"):
				_net_connect_dialog._refresh_detected_ips()

func _on_solo_pressed() -> void:
	_pending_flow = "solo"
	if _center_root:
		_center_root.visible = false
	if _mode_select:
		_mode_select.visible = true


func _on_solo_setup_start(team: String, mode_idx: int, map_path: String = "") -> void:
	_set_play_mode(false)
	CustomMapIOScript.pending_simple_flight = false
	# Сохраняем выбор игрока для использования в map.gd
	CustomMapIOScript.pending_mode = "play"
	CustomMapIOScript.pending_path = map_path if map_path != "" else CustomMapIOScript.BUILTIN
	var scene_to_load: String = "res://scenes/custom_map_play.tscn"
	if has_node("/root/SettingsService"):
		var ss = get_node("/root/SettingsService")
		ss.is_solo_mode = true
		if ss.has_method("set_pending_solo"):
			ss.set_pending_solo(team, mode_idx)
	# Отключаем сеть
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").start_match()
	_fade_and_load(scene_to_load)


func _on_solo_setup_cancelled() -> void:
	if _solo_setup:
		_solo_setup.visible = false
	if _center_root:
		_center_root.visible = true


func _on_duel_setup_start(role: String, map_path: String) -> void:
	_set_play_mode(true)
	CustomMapIOScript.pending_mode = "play"
	CustomMapIOScript.pending_path = map_path
	CustomMapIOScript.pending_simple_flight = false
	if has_node("/root/SettingsService"):
		var ss = get_node("/root/SettingsService")
		ss.is_solo_mode = true
		if ss.has_method("set_pending_solo"):
			ss.set_pending_solo(role, GameRules.GameMode.MODE_1V1)
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").start_match()
	_fade_and_load("res://scenes/custom_map_play.tscn")


func _on_duel_setup_cancelled() -> void:
	if _duel_setup:
		_duel_setup.visible = false
	if _center_root:
		_center_root.visible = true


func _on_freeze_setup_start(start_role: String, map_path: String) -> void:
	_set_play_mode_value(GameRules.PlayMode.FREEZE_TAG)
	CustomMapIOScript.pending_simple_flight = false
	CustomMapIOScript.pending_mode = "play"
	CustomMapIOScript.pending_path = map_path if map_path != "" else CustomMapIOScript.BUILTIN
	var scene_to_load: String = "res://scenes/custom_map_play.tscn"
	var player_team: String = "blue" if start_role == "hunter" else "orange"
	if has_node("/root/SettingsService"):
		var ss = get_node("/root/SettingsService")
		ss.is_solo_mode = true
		if ss.has_method("set_pending_solo"):
			ss.set_pending_solo(player_team, GameRules.GameMode.MODE_4V4)
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").start_match()
	_fade_and_load(scene_to_load)


func _on_freeze_setup_cancelled() -> void:
	if _freeze_setup:
		_freeze_setup.visible = false
	if _center_root:
		_center_root.visible = true


func _on_free_flight_setup_start(map_path: String) -> void:
	_set_play_mode_value(GameRules.PlayMode.FREE_FLIGHT)
	CustomMapIOScript.pending_simple_flight = false
	CustomMapIOScript.pending_mode = "play"
	CustomMapIOScript.pending_path = map_path if map_path != "" else CustomMapIOScript.BUILTIN
	var scene_to_load: String = "res://scenes/custom_map_play.tscn"
	if has_node("/root/SettingsService"):
		get_node("/root/SettingsService").is_solo_mode = true
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").start_match()
	_fade_and_load(scene_to_load)


func _on_free_flight_setup_cancelled() -> void:
	if _free_flight_setup:
		_free_flight_setup.visible = false
	if _center_root:
		_center_root.visible = true


func _on_workshop_pressed() -> void:
	if _center_root:
		_center_root.visible = false
	if _workshop:
		_workshop.visible = true


func _on_workshop_closed() -> void:
	if _workshop:
		_workshop.visible = false
	if _center_root:
		_center_root.visible = true


func _on_demos_pressed() -> void:
	if _center_root:
		_center_root.visible = false
	if _demos_screen:
		_demos_screen.visible = true


func _on_demos_closed() -> void:
	if _demos_screen:
		_demos_screen.visible = false
	if _center_root:
		_center_root.visible = true


func _on_player_card_pressed() -> void:
	if _center_root:
		_center_root.visible = false
	if _player_card:
		_player_card.visible = true


func _on_player_card_closed() -> void:
	if _player_card:
		_player_card.visible = false
	if _center_root:
		_center_root.visible = true


func _on_play_demo(demo_path: String) -> void:
	if _is_leaving_menu:
		return
	_is_leaving_menu = true
	_idle_worker_gen += 1
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"AUDIO_UI", "scene_change_demo", {"path": demo_path})
	var sfx := get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("stop_lobby_music"):
		sfx.stop_lobby_music(0.25)
	await LoadingOverlayScript.show_and_present(tr("LOADING REPLAY"), tr("Opening replay file..."), 8.0)
	if not is_inside_tree():
		return
	DemoViewerScript.pending_demo_path = demo_path
	var n3 := Node3D.new()
	n3.set_script(DemoViewerScript)
	var ps := PackedScene.new()
	ps.pack(n3)
	n3.free()
	var err: Error = get_tree().change_scene_to_packed(ps)
	if err != OK:
		LoadingOverlayScript.hide_loading()
		_is_leaving_menu = false


func _on_workshop_play(path: String) -> void:
	var ws_mt := CustomMapIOScript.MAP_TYPE_FOOTBALL
	if path != CustomMapIOScript.BUILTIN:
		if _workshop and "_map_by_path" in _workshop and _workshop._map_by_path.has(path):
			ws_mt = CustomMapIOScript.get_map_type(_workshop._map_by_path[path])
		else:
			var m_meta := ObiContainer.read_file_meta(path)
			if not m_meta.is_empty():
				ws_mt = CustomMapIOScript.get_map_type(m_meta)
			else:
				var md := CustomMapIOScript.read_map(path)
				ws_mt = CustomMapIOScript.get_map_type(md)
	var is_duel_map := (ws_mt == CustomMapIOScript.MAP_TYPE_DUEL)
	if ws_mt == CustomMapIOScript.MAP_TYPE_FREEZE or ws_mt == CustomMapIOScript.MAP_TYPE_FREE_FLIGHT:
		_set_play_mode_value(GameRules.PlayMode.FREE_FLIGHT)
	else:
		_set_play_mode(is_duel_map)
	if has_node("/root/SettingsService"):
		get_node("/root/SettingsService").is_solo_mode = true
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if is_duel_map and has_node("/root/TeamScoreManager"):
		var ts_ws = get_node("/root/TeamScoreManager")
		ts_ws.reset_match()
		ts_ws.set_meta("force_infinite_once", true)
	_start_custom("play", path, "", true)


func _on_workshop_edit(path: String) -> void:
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").reset_match()
	_start_custom("edit", path, "", false)


func _on_workshop_new(map_name: String, map_type: String = CustomMapIOScript.MAP_TYPE_FOOTBALL, world_mode: String = CustomMapIOScript.WORLD_MODE_OPEN) -> void:
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if has_node("/root/TeamScoreManager"):
		get_node("/root/TeamScoreManager").reset_match()
	CustomMapIOScript.pending_map_type = map_type
	CustomMapIOScript.pending_world_mode = world_mode
	_start_custom("new", "", map_name, false)


func _start_custom(mode: String, path: String, map_name: String, simple_flight: bool = false) -> void:
	CustomMapIOScript.pending_mode = mode
	CustomMapIOScript.pending_path = path
	CustomMapIOScript.pending_name = map_name
	CustomMapIOScript.pending_simple_flight = simple_flight
	if mode == "play":
		_fade_and_load("res://scenes/custom_map_play.tscn")
	else:
		_fade_and_load("res://scenes/map_editor.tscn")


func _on_net_pressed() -> void:
	_pending_flow = "net"
	if _center_root:
		_center_root.visible = false
	if has_node("/root/SettingsService"):
		get_node("/root/SettingsService").is_solo_mode = false
	if _net_connect_dialog:
		_net_connect_dialog.visible = true
		if _net_connect_dialog.has_method("_refresh_detected_ips"):
			_net_connect_dialog._refresh_detected_ips()


func _on_controller_pressed() -> void:
	if _center_root:
		_center_root.visible = false
	var canvas = CanvasLayer.new()
	canvas.name = "ControllerCanvasLayer"
	canvas.layer = 110
	add_child(canvas)

	var panel = ControllerPanelScript.new()
	panel.name = "ControllerPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(panel)

	panel.close_requested.connect(func():
		canvas.queue_free()
		if _center_root:
			_center_root.visible = true
	)


func _on_settings_pressed() -> void:
	if _center_root:
		_center_root.visible = false
	if _settings_panel:
		_settings_panel.visible = true


func _on_quit_pressed() -> void:
	if _confirm_quit != null and _confirm_quit.has_method("open"):
		_confirm_quit.open(tr("QUIT GAME"), tr("Exit to desktop?"), tr("QUIT"))
	else:
		get_tree().quit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			if _confirm_quit != null and _confirm_quit.is_dialog_open():
				_confirm_quit._on_cancel()
				get_viewport().set_input_as_handled()
				return
			if _settings_panel != null and _settings_panel.visible:
				if _settings_panel.has_method("try_handle_escape"):
					_settings_panel.try_handle_escape()
				else:
					_on_settings_back_pressed()
				get_viewport().set_input_as_handled()
				return
			if _mode_select != null and _mode_select.visible:
				_mode_select.visible = false
				if _center_root:
					_center_root.visible = true
					_focus_first_menu_btn()
				get_viewport().set_input_as_handled()
				return


func _unhandled_input(_event: InputEvent) -> void:
	pass


# ─────────────────────────────────────────────────────────────────────────────
# NetConnectDialog callbacks
# ─────────────────────────────────────────────────────────────────────────────
func _on_net_dialog_cancelled() -> void:
	if _net_connect_dialog:
		_net_connect_dialog.visible = false
	if _center_root:
		_center_root.visible = true


func _on_host_created() -> void:
	if _net_connect_dialog:
		_net_connect_dialog.visible = false
	if _lobby_screen:
		_lobby_screen.visible = true
		_lobby_screen.update_lobby_view()


func _on_joined_server() -> void:
	# Пользователь вводит подключение: диалог остаётся открытым и показывает статус
	pass


func _on_connection_succeeded() -> void:
	if _net_connect_dialog and _net_connect_dialog.has_method("on_connection_succeeded"):
		_net_connect_dialog.on_connection_succeeded()
	if _net_connect_dialog:
		_net_connect_dialog.visible = false
	if _lobby_screen:
		_lobby_screen.visible = true
		_lobby_screen.update_lobby_view()


func _on_connection_failed(reason: String = "") -> void:
	var sfx_e := get_node_or_null("/root/SfxService")
	if sfx_e and sfx_e.has_method("play_ui_error"):
		sfx_e.play_ui_error()
	if _net_connect_dialog and _net_connect_dialog.has_method("on_connection_failed"):
		_net_connect_dialog.on_connection_failed(reason)
	if _net_connect_dialog:
		_net_connect_dialog.visible = true


# ─────────────────────────────────────────────────────────────────────────────
# LobbyScreen callbacks
# ─────────────────────────────────────────────────────────────────────────────
func _on_leave_lobby() -> void:
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	if _lobby_screen:
		_lobby_screen.visible = false
	if _net_connect_dialog:
		_net_connect_dialog.visible = false
	if _center_root:
		_center_root.visible = true


func _on_lobby_start_game() -> void:
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").request_start_game()


# ─────────────────────────────────────────────────────────────────────────────
# NetworkManager callbacks
# ─────────────────────────────────────────────────────────────────────────────
func _on_game_started(_assignments: Dictionary) -> void:
	CustomMapIOScript.pending_simple_flight = false
	var nm_g = get_node_or_null("/root/NetworkManager")
	if nm_g and nm_g.current_map_json != "":
		CustomMapIOScript.pending_mode = "net"
		CustomMapIOScript.pending_json = nm_g.current_map_json
		_fade_and_load("res://scenes/custom_map_play.tscn")
		return
	_fade_and_load(GameRules.MAP_PATH)


func _on_connection_rejected(reason: String) -> void:
	var sfx_e := get_node_or_null("/root/SfxService")
	if sfx_e and sfx_e.has_method("play_ui_error"):
		sfx_e.play_ui_error()
	if _lobby_screen:
		_lobby_screen.visible = false
	if _net_connect_dialog:
		_net_connect_dialog.visible = true
		_net_connect_dialog.on_connection_failed(reason)


func _on_server_disconnected() -> void:
	var was_in_lobby := _lobby_screen != null and _lobby_screen.visible
	if _lobby_screen:
		_lobby_screen.visible = false
	if was_in_lobby and _net_connect_dialog:
		if _center_root:
			_center_root.visible = false
		_net_connect_dialog.visible = true
		if _net_connect_dialog.has_method("on_connection_failed"):
			_net_connect_dialog.on_connection_failed(tr("Connection to host was lost (host closed the room)."))
	else:
		if _net_connect_dialog:
			_net_connect_dialog.visible = false
		if _center_root:
			_center_root.visible = true


# ─────────────────────────────────────────────────────────────────────────────
# Scene transition with fade
# ─────────────────────────────────────────────────────────────────────────────
func _fade_and_load(scene_path: String) -> void:
	if _is_leaving_menu:
		return
	_is_leaving_menu = true
	_idle_worker_gen += 1
	var sfx := get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("stop_lobby_music"):
		sfx.stop_lobby_music(0.25)
	var load_title: String = tr("LOADING MATCH")
	var load_status: String = tr("Loading arena...")
	if scene_path.ends_with("map_editor.tscn"):
		load_title = tr("LOADING EDITOR")
		load_status = tr("Preparing map editor...")
	elif scene_path.ends_with("custom_map_play.tscn"):
		load_title = tr("LOADING MAP")
		load_status = tr("Preparing arena...")
	await LoadingOverlayScript.show_and_present(load_title, load_status, 5.0)
	if not is_inside_tree():
		return
	await _change_scene(scene_path)


func _change_scene(scene_path: String) -> void:
	_is_leaving_menu = true
	_idle_worker_gen += 1
	var scr_path := ""
	if scene_path.ends_with("custom_map_play.tscn"):
		scr_path = "res://scripts/maps/custom_map_player.gd"
	elif scene_path.ends_with("map_editor.tscn"):
		scr_path = "res://scripts/maps/map_editor.gd"
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"AUDIO_UI", "scene_change", {"scene": scene_path, "script": scr_path})
	if scr_path != "":
		var scr_res: Resource = await LoadingOverlayScript.load_resource_threaded(scr_path, tr("Loading modules"), 5.0, 12.0)
		if not is_inside_tree():
			return
		if scr_res == null:
			LoadingOverlayScript.hide_loading()
			_is_leaving_menu = false
			return
		var n3 := Node3D.new()
		n3.set_script(scr_res)
		var ps := PackedScene.new()
		ps.pack(n3)
		n3.free()
		var err_p: Error = get_tree().change_scene_to_packed(ps)
		if err_p != OK:
			LoadingOverlayScript.hide_loading()
			_is_leaving_menu = false
		return
	var scn_res: Resource = await LoadingOverlayScript.load_resource_threaded(scene_path, tr("Loading arena scene"), 5.0, 35.0)
	if not is_inside_tree():
		return
	var err_f: Error = ERR_CANT_OPEN
	if scn_res is PackedScene:
		err_f = get_tree().change_scene_to_packed(scn_res as PackedScene)
	else:
		err_f = get_tree().change_scene_to_file(scene_path)
	if err_f != OK:
		LoadingOverlayScript.hide_loading()
		_is_leaving_menu = false


# ─────────────────────────────────────────────────────────────────────────────
# Фоновый Idle-рендерер 5 ракурсов для Мастерской и Повторов в простое меню
# ─────────────────────────────────────────────────────────────────────────────
func _collect_idle_render_candidates() -> Array:
	var out: Array = []
	var seen_dkeys: Dictionary = {}
	var ss := get_node_or_null("/root/SettingsService")
	var max_bytes: int = (int(ss.limit_map_mb) * 1024 * 1024) if ss else (15 * 1024 * 1024)
	var max_objs: int = int(ss.limit_map_objects) if ss else 25000
	var maps_dir_p := CustomMapIOScript.maps_dir()
	PreviewTrashHelper.begin_dir_scan(maps_dir_p)

	var all_maps: Array = CustomMapIOScript.builtin_maps_meta()
	all_maps.append_array(CustomMapIOScript.list_maps())
	var map_by_code: Dictionary = {}
	var map_by_name: Dictionary = {}
	for m in all_maps:
		var is_b: bool = bool(m.get("builtin", false))
		var dk: String = PreviewTrashHelper.cache_key_for_map(m)
		var m_code: String = str(m.get("content_sha", "")).strip_edges().to_upper().replace("-", "")
		var m_name: String = str(m.get("name", "")).strip_edges()
		var mp: String = str(m.get("path", ""))
		if not m_code.is_empty() and not mp.is_empty():
			map_by_code[m_code] = mp
			var short_mc := m_code.substr(0, mini(8, m_code.length()))
			if not short_mc.is_empty():
				map_by_code[short_mc] = mp
		if not m_name.is_empty() and not mp.is_empty():
			map_by_name[m_name] = mp
		if dk.is_empty() or seen_dkeys.has(dk):
			continue
		if not is_b:
			var base_p := mp.get_basename()
			if not PreviewTrashHelper.find_first_custom_preview(base_p).is_empty():
				continue
			if int(m.get("file_size", 0)) > max_bytes or int(m.get("count", 0)) > max_objs:
				continue
		if PreviewTrashHelper.is_render_skipped(dk) or PreviewTrashHelper.has_all_cached_shots(dk):
			continue
		seen_dkeys[dk] = true
		var is_heavy := (not is_b) and (int(m.get("count", 0)) > 150 or int(m.get("file_size", 0)) > 100 * 1024)
		out.append({"dkey": dk, "meta": m, "heavy": is_heavy})

	PreviewTrashHelper.end_dir_scan(maps_dir_p)

	# Добавляем уникальные карты из истории повторов (если локального .obimap нет, но есть встроенная карта)
	var demos_dir: String = ss.get_resolved_demos_dir() if ss else "user://demos"
	DemoFormatScript.ensure_meta_index_loaded()
	var da := DirAccess.open(demos_dir)
	if da != null:
		for fn in da.get_files():
			if not fn.ends_with(".obidemo"):
				continue
			var fp := demos_dir.path_join(fn)
			var mtime := FileAccess.get_modified_time(fp)
			var dm := DemoFormatScript.get_cached_demo_metadata(fp, mtime)
			if dm.is_empty():
				continue
			var mp_ref := str(dm.get("map_path", ""))
			var m_code_raw := str(dm.get("map_code", "")).strip_edges()
			var m_code_norm := m_code_raw.to_upper().replace("-", "")
			var resolved_mp := ""
			if CustomMapIOScript.is_builtin_map_ref(mp_ref, dm) or m_code_norm == "OBIFPV":
				resolved_mp = CustomMapIOScript.BUILTIN
			elif not mp_ref.is_empty() and FileAccess.file_exists(mp_ref):
				resolved_mp = mp_ref
			elif not m_code_norm.is_empty() and map_by_code.has(m_code_norm):
				resolved_mp = str(map_by_code[m_code_norm])
			elif map_by_name.has(str(dm.get("map_name", "")).strip_edges()):
				resolved_mp = str(map_by_name[str(dm.get("map_name", "")).strip_edges()])
			var dk := PreviewTrashHelper.cache_key_for_map(dm, resolved_mp)
			if dk.is_empty() or seen_dkeys.has(dk):
				continue
			if PreviewTrashHelper.is_render_skipped(dk) or PreviewTrashHelper.has_all_cached_shots(dk):
				continue
			if resolved_mp.is_empty() and not bool(dm.get("has_embedded_map", false)):
				continue
			seen_dkeys[dk] = true
			var r_meta := {
				"path": resolved_mp,
				"map_path": resolved_mp,
				"map_name": str(dm.get("map_name", "")),
				"map_type": "duel" if (bool(dm.get("is_duel", false)) or str(dm.get("mode_name", "")).to_lower().contains("дуэл") or str(dm.get("mode_name", "")).to_lower().contains("duel")) else "football",
				"content_sha": m_code_raw,
				"is_custom_map": bool(dm.get("is_custom_map", false)),
				"demo_file_path": fp,
			}
			out.append({"dkey": dk, "meta": r_meta, "heavy": false})

	return out


func _start_idle_preview_worker() -> void:
	# Авто-рендер 3D-сцен при старте/в простое главного меню отключён (Задача 2.2),
	# превью рендерятся поэтапно внутри каталога Мастерской и Повторов.
	return
