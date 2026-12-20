class_name SettingsScreen
extends Control
## Единый экран настроек для Главного меню и Паузы (П6, Этап 3).

enum Context { MAIN_MENU, PAUSE_SOLO, PAUSE_NET }

signal back_requested()
signal section_changed(section_id: String)

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const DisplaySettingsSectionScript = preload("res://scripts/ui/display_settings_section.gd")
const ControllerPanelScript = preload("res://ui/controller_panel.gd")
const SettingsSearchIndexScript = preload("res://ui/components/settings_search_index.gd")
const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const CollapsibleSectionScript = preload("res://ui/components/collapsible_section.gd")
const RatesViewScript = preload("res://ui/controller/rates_view.gd")
const CameraHudTabScript = preload("res://ui/settings/tabs/camera_hud_tab.gd")
const GraphicsTabScript = preload("res://ui/settings/tabs/graphics_tab.gd")
const AudioTabScript = preload("res://ui/settings/tabs/audio_tab.gd")
const GameplayTabScript = preload("res://ui/settings/tabs/gameplay_tab.gd")
const SystemTabScript = preload("res://ui/settings/tabs/system_tab.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const ConfirmDialogScene = preload("res://ui/components/confirm_dialog.tscn")
const I18nScript = preload("res://scripts/core/i18n.gd")

const SECTION_DEFS: Array[Dictionary] = [
	{"id": "camera_hud", "title": "Camera & HUD", "icon": "camera"},
	{"id": "controls", "title": "Controls", "icon": "gamepad"},
	{"id": "rates", "title": "Rates", "icon": "chart"},
	{"id": "graphics", "title": "Display & Graphics", "icon": "sparkles"},
	{"id": "audio", "title": "Audio", "icon": "play"},
	{"id": "gameplay", "title": "Gameplay & Profile", "icon": "user"},
	{"id": "system", "title": "System & Help", "icon": "settings"},
]

var context: Context = Context.MAIN_MENU
var controller_panel: Control = null
var search_index: RefCounted = null
var search_input: LineEdit = null
var active_section_id: String = "camera_hud"

var _window_box: PanelContainer = null
var _nav_panel: PanelContainer = null
var _content_host: Control = null
var _btn_back: AcidMenuButton = null
var _btn_reset_all: AcidMenuButton = null
var _confirm_reset: AcidConfirmDialog = null
var _limits_confirm_overlay: Control = null

var _nav_buttons: Dictionary = {}
var _section_pages: Dictionary = {}
var _section_titles: Dictionary = {}
var _entry_contexts: Dictionary = {}
var _sync_callbacks: Array[Callable] = []

var _search_results_panel: PanelContainer = null
var _search_results_vb: VBoxContainer = null
var _highlight_tween: Tween = null
var _highlighted_ctrl: Control = null

var _camera_tabs: TabContainer = null
var _audio_tabs: TabContainer = null
var _system_tabs: TabContainer = null

var _nick_row_lbl: Label = null
var _nick_row_cell: Control = null
var _nick_input: LineEdit = null
var _world_map_section: Control = null
var _training_section: Control = null
var _map_preview_tex: TextureRect = null
var _world_map_tex_provider: Callable = Callable()

var rates_view: Control = null
var _applied_locale: String = ""
var _rebuilding_for_language: bool = false
var _pending_language_rebuild: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UITheme
	set_anchors_preset(Control.PRESET_FULL_RECT)
	search_index = SettingsSearchIndexScript.new()
	_build_ui()
	_applied_locale = I18nScript.normalize_locale(TranslationServer.get_locale())
	set_context(context)
	select_section(active_section_id)
	visibility_changed.connect(_on_visibility_changed)
	item_rect_changed.connect(_update_window_size)
	set_process_input(visible)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		if not is_inside_tree() or _rebuilding_for_language or _pending_language_rebuild or search_index == null:
			return
		var cur_loc: String = I18nScript.normalize_locale(TranslationServer.get_locale())
		if cur_loc == _applied_locale:
			return
		_pending_language_rebuild = true
		call_deferred("_flush_language_rebuild")


func _flush_language_rebuild() -> void:
	_pending_language_rebuild = false
	if not is_inside_tree() or _rebuilding_for_language or search_index == null:
		return
	var cur_loc: String = I18nScript.normalize_locale(TranslationServer.get_locale())
	if cur_loc == _applied_locale:
		return
	_rebuild_for_language(cur_loc)


func _rebuild_for_language(new_locale: String) -> void:
	_rebuilding_for_language = true
	_applied_locale = new_locale

	var saved_ctx: Context = context
	var saved_sec: String = active_section_id
	var saved_search: String = search_input.text if search_input != null else ""
	var saved_cam_tab: int = _camera_tabs.current_tab if _camera_tabs != null else 0
	var saved_aud_tab: int = _audio_tabs.current_tab if _audio_tabs != null else 0
	var saved_sys_tab: int = _system_tabs.current_tab if _system_tabs != null else 0
	var was_visible: bool = visible
	var had_input: bool = is_processing_input()

	if get_tree() != null:
		InfoTipButtonScript.close_open_popups(get_tree())
	if controller_panel != null and is_instance_valid(controller_panel):
		if controller_panel.has_method("is_listening") and controller_panel.is_listening() and controller_panel.has_method("try_handle_escape"):
			controller_panel.try_handle_escape()
	if _limits_confirm_overlay != null and is_instance_valid(_limits_confirm_overlay):
		_limits_confirm_overlay.queue_free()
		_limits_confirm_overlay = null

	_clear_highlight()
	_nav_buttons.clear()
	_section_pages.clear()
	_section_titles.clear()
	_entry_contexts.clear()
	_sync_callbacks.clear()
	if search_index != null:
		search_index.clear()

	controller_panel = null
	search_input = null
	_window_box = null
	_nav_panel = null
	_content_host = null
	_btn_back = null
	_btn_reset_all = null
	_confirm_reset = null
	_search_results_panel = null
	_search_results_vb = null
	_camera_tabs = null
	_audio_tabs = null
	_system_tabs = null
	_nick_row_lbl = null
	_nick_row_cell = null
	_nick_input = null
	_world_map_section = null
	_training_section = null
	_map_preview_tex = null
	rates_view = null

	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_build_ui()
	set_context(saved_ctx)
	select_section(saved_sec)

	if _camera_tabs != null and saved_cam_tab >= 0 and saved_cam_tab < _camera_tabs.get_tab_count():
		_camera_tabs.current_tab = saved_cam_tab
	if _audio_tabs != null and saved_aud_tab >= 0 and saved_aud_tab < _audio_tabs.get_tab_count():
		_audio_tabs.current_tab = saved_aud_tab
	if _system_tabs != null and saved_sys_tab >= 0 and saved_sys_tab < _system_tabs.get_tab_count() and not _system_tabs.is_tab_hidden(saved_sys_tab):
		_system_tabs.current_tab = saved_sys_tab

	_refresh_world_map_preview()
	sync_from_settings()

	if not saved_search.is_empty() and search_input != null:
		search_input.text = saved_search
		_on_search_text_changed(saved_search)

	set_process_input(had_input)
	if was_visible and is_visible_in_tree():
		if saved_sec == "system":
			var lang_btn := find_child("LanguageOptionButton", true, false) as Control
			if lang_btn != null and lang_btn.is_visible_in_tree():
				lang_btn.grab_focus()
			else:
				call_deferred("_focus_active_nav")
		else:
			call_deferred("_focus_active_nav")

	_rebuilding_for_language = false


func set_world_map_texture_provider(provider: Callable) -> void:
	_world_map_tex_provider = provider
	_refresh_world_map_preview()


func set_context(new_ctx: Context) -> void:
	context = new_ctx
	var is_main_menu: bool = (context == Context.MAIN_MENU)
	var is_pause_solo: bool = (context == Context.PAUSE_SOLO)

	if _btn_back != null:
		_btn_back.text = I18nScript.t("BACK TO MENU") if is_main_menu else I18nScript.t("BACK TO PAUSE")

	if _nick_row_lbl != null:
		_nick_row_lbl.visible = is_main_menu
	if _nick_row_cell != null:
		_nick_row_cell.visible = is_main_menu
	if _nick_input != null:
		_nick_input.visible = is_main_menu
	if _world_map_section != null:
		_world_map_section.visible = is_main_menu
	if _training_section != null:
		_training_section.visible = is_pause_solo
	if _btn_reset_all != null:
		_btn_reset_all.visible = is_main_menu

	if _system_tabs != null and _system_tabs.get_tab_count() > 3:
		_system_tabs.set_tab_hidden(3, not is_main_menu)
		if not is_main_menu and _system_tabs.current_tab == 3:
			_system_tabs.current_tab = 0

	if search_input != null and not search_input.text.strip_edges().is_empty():
		_on_search_text_changed(search_input.text)


func select_section(section_id: String) -> void:
	if not _section_pages.has(section_id):
		return
	active_section_id = section_id
	for sid_var in _section_pages.keys():
		var sid: String = str(sid_var)
		var page := _section_pages[sid] as Control
		if page != null:
			page.visible = (sid == section_id)
	for sid_var in _nav_buttons.keys():
		var sid: String = str(sid_var)
		var btn := _nav_buttons[sid] as Button
		if btn != null:
			_style_nav_button(btn, sid == section_id)
	section_changed.emit(section_id)


func open_tab(tab_id: String) -> void:
	var key: String = tab_id.strip_edges().to_lower()
	match key:
		"camera_hud", "camera":
			select_section("camera_hud")
			if _camera_tabs != null:
				_camera_tabs.current_tab = 0
		"crosshair":
			select_section("camera_hud")
			if _camera_tabs != null:
				_camera_tabs.current_tab = 1
		"hud":
			select_section("camera_hud")
			if _camera_tabs != null:
				_camera_tabs.current_tab = 2
		"controls", "controller":
			select_section("controls")
		"rates":
			select_section("rates")
		"graphics", "display":
			select_section("graphics")
		"audio", "sound":
			select_section("audio")
			if _audio_tabs != null:
				_audio_tabs.current_tab = 0
		"flight_sound":
			select_section("audio")
			if _audio_tabs != null:
				_audio_tabs.current_tab = 1
		"gameplay", "game", "profile":
			select_section("gameplay")
		"training":
			select_section("gameplay")
		"system", "logs":
			select_section("system")
			if _system_tabs != null:
				_system_tabs.current_tab = 0
		"facts", "drone":
			select_section("system")
			if _system_tabs != null:
				_system_tabs.current_tab = 1
		"help", "radmin":
			select_section("system")
			if _system_tabs != null:
				_system_tabs.current_tab = 2
		"limits":
			select_section("system")
			if _system_tabs != null and context == Context.MAIN_MENU:
				_system_tabs.current_tab = 3


func sync_from_settings() -> void:
	for cb: Callable in _sync_callbacks:
		if cb.is_valid():
			cb.call()
	_refresh_world_map_preview()


func search_settings(query: String) -> Array[Dictionary]:
	if search_index == null:
		return []
	var raw: Array[Dictionary] = search_index.search(query)
	var out: Array[Dictionary] = []
	for item: Dictionary in raw:
		if _is_entry_allowed_in_context(str(item.get("id", ""))):
			out.append(item)
	return out


func open_search_result(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	var sec_id: String = str(entry.get("section_id", ""))
	if sec_id.is_empty() or not _section_pages.has(sec_id):
		return
	select_section(sec_id)

	var subtab_idx: int = int(entry.get("subtab_index", -1))
	if subtab_idx >= 0:
		match sec_id:
			"camera_hud":
				if _camera_tabs != null and subtab_idx < _camera_tabs.get_tab_count():
					_camera_tabs.current_tab = subtab_idx
			"audio":
				if _audio_tabs != null and subtab_idx < _audio_tabs.get_tab_count():
					_audio_tabs.current_tab = subtab_idx
			"system":
				if _system_tabs != null and subtab_idx < _system_tabs.get_tab_count() and not _system_tabs.is_tab_disabled(subtab_idx):
					_system_tabs.current_tab = subtab_idx

	var adv_sec: Variant = entry.get("advanced_section", null)
	if adv_sec != null and is_instance_valid(adv_sec) and adv_sec.has_method("set_expanded"):
		adv_sec.set_expanded(true, false)

	var ctrl := entry.get("control", null) as Control
	if ctrl != null and is_instance_valid(ctrl):
		call_deferred("_scroll_and_highlight_control", ctrl)

	_hide_search_results()


func try_handle_escape() -> bool:
	if rates_view != null and is_instance_valid(rates_view) and rates_view.has_method("try_handle_escape"):
		if rates_view.try_handle_escape():
			return true
	if controller_panel != null and is_instance_valid(controller_panel) and controller_panel.has_method("try_handle_escape"):
		if controller_panel.try_handle_escape():
			return true

	if is_inside_tree() and get_tree() != null:
		var crop_dlg: Node = get_tree().get_first_node_in_group(&"avatar_crop_dialog_open")
		if crop_dlg != null and is_instance_valid(crop_dlg) and crop_dlg.has_method("cancel_crop"):
			crop_dlg.cancel_crop()
			return true
		if InfoTipButtonScript.close_open_popups(get_tree()):
			return true

	if _limits_confirm_overlay != null and is_instance_valid(_limits_confirm_overlay) and _limits_confirm_overlay.visible:
		_limits_confirm_overlay.queue_free()
		_limits_confirm_overlay = null
		return true

	if _confirm_reset != null and is_instance_valid(_confirm_reset) and _confirm_reset.is_dialog_open():
		_confirm_reset._on_cancel()
		return true

	for child in get_children():
		if child is Window and (child as Window).visible:
			(child as Window).hide()
			return true

	if _search_results_panel != null and _search_results_panel.visible:
		_hide_search_results()
		if search_input != null:
			search_input.text = ""
		return true

	if visible:
		_on_back_pressed()
		return true
	return false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			if try_handle_escape():
				if get_viewport() != null:
					get_viewport().set_input_as_handled()


func _on_visibility_changed() -> void:
	set_process_input(visible)
	if visible:
		_update_window_size()
		sync_from_settings()
		call_deferred("_focus_active_nav")
	else:
		_hide_search_results()
		_clear_highlight()


func _focus_active_nav() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	var owner_vp := get_viewport()
	if owner_vp != null:
		var focused := owner_vp.gui_get_focus_owner()
		if focused != null and is_ancestor_of(focused):
			return
	var btn := _nav_buttons.get(active_section_id, null) as Button
	if btn != null and btn.is_visible_in_tree():
		btn.grab_focus()


func _on_back_pressed() -> void:
	visible = false
	var ss: Node = _get_settings_service()
	if ss != null and ss.has_method("save_settings"):
		ss.save_settings()
	back_requested.emit()


func _get_settings_service() -> Node:
	if is_inside_tree():
		var direct: Node = get_node_or_null("/root/SettingsService")
		if direct != null:
			return direct
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null:
		return (loop as SceneTree).root.get_node_or_null("SettingsService")
	return null


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "SettingsDim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.OVERLAY_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_window_box = PanelContainer.new()
	_window_box.name = "SettingsWindowBox"
	var win_sb := ChamferStyleBox.new()
	win_sb.fill_color = UI.BG_PANEL
	win_sb.border_color = UI.BORDER_DEFAULT
	win_sb.border_width = UI.BORDER_W
	win_sb.cut_size = UI.CUT_PANEL
	win_sb.corner_brackets = true
	win_sb.content_margin_left = 22.0
	win_sb.content_margin_right = 22.0
	win_sb.content_margin_top = 18.0
	win_sb.content_margin_bottom = 18.0
	_window_box.add_theme_stylebox_override("panel", win_sb)
	center.add_child(_window_box)

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", UI.SPACE_16)
	_window_box.add_child(root_vb)

	# --- Верхняя шапка + строка поиска ---
	var header_hb := HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", UI.SPACE_16)
	root_vb.add_child(header_hb)

	var title_lbl := Label.new()
	title_lbl.text = I18nScript.t("SETTINGS")
	title_lbl.theme_type_variation = &"LabelSection"
	header_hb.add_child(title_lbl)

	search_input = LineEdit.new()
	search_input.name = "SettingsSearchInput"
	search_input.placeholder_text = I18nScript.t("Search settings (FOV, mouse, audio, rates, zone...)")
	search_input.clear_button_enabled = true
	search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_input.custom_minimum_size = Vector2(280.0, UI.MIN_CLICK_H)
	search_input.text_changed.connect(_on_search_text_changed)
	search_input.text_submitted.connect(_on_search_submitted)
	header_hb.add_child(search_input)

	var btn_close := Button.new()
	btn_close.name = "BtnCloseSettings"
	btn_close.text = "✕"
	btn_close.tooltip_text = I18nScript.t("Close (Esc)")
	btn_close.theme_type_variation = &"ButtonSecondary"
	btn_close.custom_minimum_size = Vector2(UI.MIN_CLICK_H, UI.MIN_CLICK_H)
	btn_close.pressed.connect(_on_back_pressed)
	header_hb.add_child(btn_close)

	# Панель быстрых результатов поиска
	_search_results_panel = PanelContainer.new()
	_search_results_panel.name = "SearchResultsPanel"
	_search_results_panel.visible = false
	var sr_sb := ChamferStyleBox.new()
	sr_sb.fill_color = UI.BG_PANEL_ALT
	sr_sb.border_color = UI.ACCENT_PRIMARY
	sr_sb.border_width = UI.BORDER_W
	sr_sb.cut_size = UI.CUT_SM
	sr_sb.content_margin_left = 10.0
	sr_sb.content_margin_right = 10.0
	sr_sb.content_margin_top = 8.0
	sr_sb.content_margin_bottom = 8.0
	_search_results_panel.add_theme_stylebox_override("panel", sr_sb)
	root_vb.add_child(_search_results_panel)

	var sr_scroll := ScrollContainer.new()
	sr_scroll.custom_minimum_size = Vector2(0.0, 140.0)
	sr_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sr_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_search_results_panel.add_child(sr_scroll)

	_search_results_vb = VBoxContainer.new()
	_search_results_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_results_vb.add_theme_constant_override("separation", UI.SPACE_4)
	sr_scroll.add_child(_search_results_vb)

	# --- Основное тело: левая навигация + правая рабочая область ---
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", UI.SPACE_16)
	root_vb.add_child(body_hb)

	_nav_panel = PanelContainer.new()
	_nav_panel.custom_minimum_size = Vector2(248.0, 0.0)
	_nav_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var nav_sb := ChamferStyleBox.new()
	nav_sb.fill_color = UI.BG_PANEL_ALT
	nav_sb.border_color = UI.BORDER_DEFAULT
	nav_sb.border_width = 1.5
	nav_sb.cut_size = UI.CUT_SM
	nav_sb.content_margin_left = 10.0
	nav_sb.content_margin_right = 10.0
	nav_sb.content_margin_top = 12.0
	nav_sb.content_margin_bottom = 12.0
	_nav_panel.add_theme_stylebox_override("panel", nav_sb)
	body_hb.add_child(_nav_panel)

	var nav_vb := VBoxContainer.new()
	nav_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_vb.add_theme_constant_override("separation", UI.SPACE_8)
	_nav_panel.add_child(nav_vb)

	for sec_def: Dictionary in SECTION_DEFS:
		var sid: String = str(sec_def["id"])
		var title: String = I18nScript.t(str(sec_def["title"]))
		var icon_name: String = str(sec_def["icon"])
		_section_titles[sid] = title

		var nav_btn := Button.new()
		nav_btn.name = "NavBtn_" + sid
		nav_btn.text = title
		nav_btn.icon = UIIcons.get_icon(icon_name)
		nav_btn.expand_icon = true
		nav_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nav_btn.focus_mode = Control.FOCUS_ALL
		nav_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		nav_btn.custom_minimum_size = Vector2(0.0, 46.0)
		nav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav_btn.pressed.connect(select_section.bind(sid))
		nav_vb.add_child(nav_btn)
		_nav_buttons[sid] = nav_btn

	var nav_spacer := Control.new()
	nav_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_vb.add_child(nav_spacer)

	_btn_back = MenuButtonScene.instantiate() as AcidMenuButton
	_btn_back.name = "BtnSettingsBack"
	_btn_back.text = I18nScript.t("BACK TO MENU")
	_btn_back.variant = AcidMenuButton.VariantKind.SECONDARY
	_btn_back.custom_minimum_size = Vector2(0.0, 48.0)
	_btn_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_back.pressed.connect(_on_back_pressed)
	nav_vb.add_child(_btn_back)

	var nav_chain: Array[Control] = []
	for sec_def: Dictionary in SECTION_DEFS:
		var nb := _nav_buttons.get(str(sec_def["id"]), null) as Control
		if nb != null:
			nav_chain.append(nb)
	nav_chain.append(_btn_back)
	for i: int in range(nav_chain.size()):
		var prev_ctrl: Control = nav_chain[(i - 1 + nav_chain.size()) % nav_chain.size()]
		var next_ctrl: Control = nav_chain[(i + 1) % nav_chain.size()]
		nav_chain[i].focus_neighbor_top = nav_chain[i].get_path_to(prev_ctrl)
		nav_chain[i].focus_neighbor_bottom = nav_chain[i].get_path_to(next_ctrl)

	_content_host = PanelContainer.new()
	_content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var host_sb := ChamferStyleBox.new()
	host_sb.fill_color = UI.BG_PANEL_ALT
	host_sb.border_color = UI.BORDER_DEFAULT
	host_sb.border_width = 1.5
	host_sb.cut_size = UI.CUT_SM
	host_sb.content_margin_left = 14.0
	host_sb.content_margin_right = 14.0
	host_sb.content_margin_top = 12.0
	host_sb.content_margin_bottom = 12.0
	_content_host.add_theme_stylebox_override("panel", host_sb)
	body_hb.add_child(_content_host)

	var ss: Node = _get_settings_service()
	CameraHudTabScript.build(self, ss)
	_build_controls_page(ss)
	_build_rates_page(ss)
	GraphicsTabScript.build(self, ss)
	AudioTabScript.build(self)
	GameplayTabScript.build(self, ss)
	SystemTabScript.build(self, ss)

	_confirm_reset = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	_confirm_reset.name = "ConfirmResetSettingsDialog"
	_confirm_reset.theme = UITheme
	_confirm_reset.z_index = 40
	_confirm_reset.confirmed.connect(_on_reset_all_confirmed)
	add_child(_confirm_reset)

	_update_window_size()


func _update_window_size() -> void:
	if _window_box == null:
		return
	var vp_size: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1920.0, 1080.0)
	var pad_x: float = 32.0 if vp_size.x >= 1600.0 else 14.0
	var pad_y: float = 24.0 if vp_size.y >= 900.0 else 12.0
	var w: float = minf(clampf(vp_size.x - pad_x * 2.0, 920.0, 1740.0), maxf(320.0, vp_size.x - 16.0))
	var h: float = minf(clampf(vp_size.y - pad_y * 2.0, 560.0, 960.0), maxf(240.0, vp_size.y - 16.0))
	_window_box.custom_minimum_size = Vector2(w, h)
	if _nav_panel != null:
		_nav_panel.custom_minimum_size.x = 252.0 if vp_size.x >= 1500.0 else 220.0


func _style_nav_button(btn: Button, is_active: bool) -> void:
	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = Color("#202618") if is_active else UI.BG_PANEL
	sb_n.border_color = UI.ACCENT_PRIMARY if is_active else UI.BORDER_DEFAULT
	sb_n.border_width = UI.BORDER_W if is_active else 1.5
	sb_n.cut_size = UI.CUT_SM
	sb_n.content_margin_left = 14.0
	sb_n.content_margin_right = 12.0
	sb_n.content_margin_top = 8.0
	sb_n.content_margin_bottom = 8.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = Color("#262E1B") if is_active else UI.BG_PANEL_ALT
	sb_h.border_color = UI.ACCENT_PRIMARY if is_active else UI.BORDER_HOVER

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)
	btn.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if is_active else UI.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", UI.ACCENT_PRIMARY)
	btn.add_theme_font_size_override("font_size", 19)


func _register_page(section_id: String, ctrl: Control) -> void:
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctrl.visible = false
	_content_host.add_child(ctrl)
	_section_pages[section_id] = ctrl


func _make_scroll_page() -> Array:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var mg := MarginContainer.new()
	mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mg.add_theme_constant_override("margin_left", 10)
	mg.add_theme_constant_override("margin_right", 14)
	mg.add_theme_constant_override("margin_top", 8)
	mg.add_theme_constant_override("margin_bottom", 14)
	scroll.add_child(mg)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", UI.SPACE_16)
	mg.add_child(vb)
	return [scroll, vb]


func _add_group_card(parent_vb: VBoxContainer, title: String) -> VBoxContainer:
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


func _make_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 12)
	return grid


func _add_row_label(grid: GridContainer, text: String, tip: String = "") -> Label:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(220.0, UI.MIN_CLICK_H)
	hb.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lbl)
	if not tip.is_empty():
		var info := InfoTipButtonScript.new()
		info.custom_minimum_size = Vector2(32.0, 32.0)
		info.setup(tip, text.trim_suffix(":"))
		hb.add_child(info)
	grid.add_child(hb)
	return lbl


func _add_slider_to_grid(
	grid: GridContainer,
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	initial_v: float,
	fmt_cb: Callable,
	on_changed: Callable,
	tip: String = ""
) -> Dictionary:
	_add_row_label(grid, label_text, tip)
	var box := HBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	box.add_theme_constant_override("separation", 10)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = initial_v
	box.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(76.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.text = str(fmt_cb.call(slider.value))
	box.add_child(val_lbl)

	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = str(fmt_cb.call(v))
		on_changed.call(v)
	)
	grid.add_child(box)
	return {"box": box, "slider": slider, "label": val_lbl}


func _register_search(
	p_id: String,
	p_section_id: String,
	p_title: String,
	p_keywords: PackedStringArray,
	p_control: Control,
	p_subtab_idx: int = -1,
	p_allowed_contexts: Array = [],
	p_advanced_section: CollapsibleSectionScript = null
) -> void:
	if search_index != null:
		search_index.register(p_id, p_section_id, p_title, p_keywords, p_control, p_advanced_section, p_subtab_idx)
	if not p_allowed_contexts.is_empty():
		_entry_contexts[p_id] = p_allowed_contexts


func _is_entry_allowed_in_context(entry_id: String) -> bool:
	if not _entry_contexts.has(entry_id):
		return true
	var allowed: Array = _entry_contexts[entry_id]
	return int(context) in allowed


# ─────────────────────────────────────────────────────────────────────────────
# 2. Управление
# ─────────────────────────────────────────────────────────────────────────────
func _build_controls_page(ss: Node) -> void:
	var page := Control.new()
	page.name = "ControlsPage"
	_register_page("controls", page)

	var tab_ctl = ControllerPanelScript.new()
	tab_ctl.name = "ControllerPanel"
	tab_ctl.is_embedded = true
	tab_ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_ctl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if ss != null:
		tab_ctl.ss = ss
	controller_panel = tab_ctl
	page.add_child(tab_ctl)

	_register_search("controls_device", "controls", I18nScript.t("Controls: Radio, Gamepad, Mouse & Keyboard"), PackedStringArray(["мышь", "mouse", "клавиатура", "keyboard", "пульт", "radio", "геймпад", "gamepad", "стик", "stick", "калибровка", "calibration", "оси", "axes", "инверсия", "invert", "бинд", "bind"]), tab_ctl)


# ─────────────────────────────────────────────────────────────────────────────
# 3. Рейты (2 уровня: «Для новичков» / «Для профи» + симметричный график)
# ─────────────────────────────────────────────────────────────────────────────
func _build_rates_page(ss: Node) -> void:
	var scroll_parts: Array = _make_scroll_page()
	var page := scroll_parts[0] as ScrollContainer
	var vb := scroll_parts[1] as VBoxContainer
	_register_page("rates", page)

	rates_view = RatesViewScript.new()
	rates_view.name = "RatesView"
	rates_view.manage_live_preview = true
	vb.add_child(rates_view)
	rates_view.setup(ss, self)

	_register_search(
		"rates_mode",
		"rates",
		I18nScript.t("Rates & response curves (Beginner / Pro)"),
		PackedStringArray(["рейты", "rates", "новичок", "beginner", "профи", "pro", "betaflight", "actual", "чувствительность", "sensitivity", "экспо", "expo"]),
		rates_view.btn_mode_simple
	)
	_register_search(
		"rates_simple_sliders",
		"rates",
		I18nScript.t("Simple sliders & presets (Smooth / Standard / Fast)"),
		PackedStringArray(["плавный", "smooth", "стандарт", "standard", "быстрый", "fast", "скорость вращения", "rotation", "мягкость", "softness", "ощущение газа", "throttle feel"]),
		rates_view.simple_rates_box
	)
	_register_search(
		"rates_pro_table",
		"rates",
		I18nScript.t("Exact Roll / Pitch / Yaw rates & presets"),
		PackedStringArray(["roll", "pitch", "yaw", "rc rate", "super rate", "expo", "связать", "link"]),
		rates_view.pro_rates_box
	)
	_register_search(
		"rates_gyro_response",
		"rates",
		I18nScript.t("Gyro response (filter)"),
		PackedStringArray(["гироскоп", "отклик", "фильтр", "gyro", "response", "filter", "задержка", "latency"]),
		rates_view.opt_gyro_response
	)
	_register_search(
		"rates_throttle_curve",
		"rates",
		I18nScript.t("Throttle curve (Start, End, Mid, Expo, Idle)"),
		PackedStringArray(["газ", "throttle", "кривая", "curve", "mid", "idle", "холостой ход"]),
		rates_view.spin_thr_mid
	)

	_sync_callbacks.append(func() -> void:
		if rates_view != null and is_instance_valid(rates_view):
			rates_view.ss = _get_settings_service()
			rates_view.refresh()
	)


func _refresh_world_map_preview() -> void:
	if _map_preview_tex == null or not is_instance_valid(_map_preview_tex):
		return
	if _world_map_tex_provider.is_valid():
		var tex: Variant = _world_map_tex_provider.call()
		if tex is Texture2D:
			_map_preview_tex.texture = tex as Texture2D


func _open_limits_confirm_dialog(vals: Dictionary, status_lbl: Label) -> void:
	if _limits_confirm_overlay != null and is_instance_valid(_limits_confirm_overlay):
		_limits_confirm_overlay.queue_free()

	var overlay := Control.new()
	overlay.theme = UITheme
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 60
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_limits_confirm_overlay = overlay

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.OVERLAY_DIM
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelWindow"
	panel.custom_minimum_size = Vector2(UI.MODAL_SMALL_W, 0.0)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_16)
	panel.add_child(vb)

	var title := Label.new()
	title.text = I18nScript.t("WARNING: CHANGING SAFETY LIMITS")
	title.theme_type_variation = &"LabelSection"
	title.add_theme_color_override("font_color", UI.STATE_DANGER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var msg := Label.new()
	msg.text = I18nScript.t("Are you sure you want to change the safety limits?\nThis can heavily impact performance and cause the game to freeze.\n\nIf the game freezes, all limits will automatically reset to defaults on the next restart.")
	msg.theme_type_variation = &"LabelBody"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(msg)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", UI.SPACE_16)
	vb.add_child(hb)

	var btn_cancel := Button.new()
	btn_cancel.theme_type_variation = &"ButtonSecondary"
	btn_cancel.text = I18nScript.t("CANCEL")
	btn_cancel.custom_minimum_size = Vector2(160.0, UI.BTN_H)
	btn_cancel.pressed.connect(func() -> void:
		if is_instance_valid(overlay):
			overlay.queue_free()
		_limits_confirm_overlay = null
	)
	hb.add_child(btn_cancel)

	var btn_ok := Button.new()
	btn_ok.theme_type_variation = &"ButtonDanger"
	btn_ok.text = I18nScript.t("CONFIRM (%d)") % 10
	btn_ok.disabled = true
	btn_ok.custom_minimum_size = Vector2(220.0, UI.BTN_H)
	btn_ok.pressed.connect(func() -> void:
		var cur_ss: Node = _get_settings_service()
		if cur_ss != null:
			cur_ss.limit_maps_count = int(vals["maps_count"])
			cur_ss.limit_map_mb = int(vals["map_mb"])
			cur_ss.limit_map_objects = int(vals["map_objects"])
			cur_ss.limit_demos_count = int(vals["demos_count"])
			cur_ss.limit_demo_mb = int(vals["demo_mb"])
			cur_ss.save_settings()
		if is_instance_valid(status_lbl):
			status_lbl.text = I18nScript.t("New limits saved.")
		if is_instance_valid(overlay):
			overlay.queue_free()
		_limits_confirm_overlay = null
	)
	hb.add_child(btn_ok)

	var left_sec: int = 10
	while left_sec > 0 and is_instance_valid(overlay) and is_instance_valid(btn_ok) and is_inside_tree():
		btn_ok.text = I18nScript.t("CONFIRM (%d)") % left_sec
		await get_tree().create_timer(1.0).timeout
		left_sec -= 1
	if is_instance_valid(overlay) and is_instance_valid(btn_ok):
		btn_ok.text = I18nScript.t("CONFIRM")
		btn_ok.disabled = false


func _on_reset_all_confirmed() -> void:
	var cur_ss: Node = _get_settings_service()
	if cur_ss != null and cur_ss.has_method("reset_all_settings"):
		cur_ss.reset_all_settings()
	if is_inside_tree() and get_tree() != null:
		get_tree().reload_current_scene()


# ─────────────────────────────────────────────────────────────────────────────
# Поиск и подсветка пункта
# ─────────────────────────────────────────────────────────────────────────────
func _on_search_text_changed(new_text: String) -> void:
	if _search_results_vb == null or _search_results_panel == null:
		return
	for ch in _search_results_vb.get_children():
		ch.queue_free()

	var q: String = new_text.strip_edges()
	if q.is_empty():
		_search_results_panel.visible = false
		return

	var hits: Array[Dictionary] = search_settings(q)
	_search_results_panel.visible = true
	if hits.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = I18nScript.t("No results found for \"%s\"") % q
		empty_lbl.theme_type_variation = &"LabelCaption"
		empty_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		_search_results_vb.add_child(empty_lbl)
		return

	var max_show: int = mini(hits.size(), 8)
	for i in range(max_show):
		var hit: Dictionary = hits[i]
		var sec_id: String = str(hit.get("section_id", ""))
		var sec_title: String = str(_section_titles.get(sec_id, sec_id))
		var item_title: String = str(hit.get("title", ""))
		var btn := Button.new()
		btn.text = "%s  ›  %s" % [sec_title, item_title]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.theme_type_variation = &"ButtonSecondary"
		btn.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(open_search_result.bind(hit))
		_search_results_vb.add_child(btn)


func _on_search_submitted(new_text: String) -> void:
	var hits: Array[Dictionary] = search_settings(new_text)
	if not hits.is_empty():
		open_search_result(hits[0])


func _hide_search_results() -> void:
	if _search_results_panel != null:
		_search_results_panel.visible = false


func _scroll_and_highlight_control(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var p: Node = ctrl.get_parent()
	while p != null and p != self:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(ctrl)
			break
		p = p.get_parent()

	_clear_highlight()
	_highlighted_ctrl = ctrl
	if is_inside_tree():
		_highlight_tween = create_tween()
		_highlight_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_highlight_tween.tween_property(ctrl, "modulate", Color(1.3, 1.45, 0.75, 1.0), 0.16)
		_highlight_tween.tween_property(ctrl, "modulate", Color.WHITE, 0.35)


func _clear_highlight() -> void:
	if _highlight_tween != null and _highlight_tween.is_valid():
		_highlight_tween.kill()
	_highlight_tween = null
	if _highlighted_ctrl != null and is_instance_valid(_highlighted_ctrl):
		_highlighted_ctrl.modulate = Color.WHITE
	_highlighted_ctrl = null


const RADMIN_GUIDE_EN: String = "[center][b][color=#4DDDFF][font_size=20]HOW TO PLAY ONLINE VIA RADMIN VPN[/font_size][/color][/b][/center]\n[center][color=#4Daacc]The easiest method (works just like Minecraft LAN!)[/color][/center]\n\n[b][color=#44FF88]── STEP 1: Install Radmin VPN (both players) ──[/color][/b]\n\n[color=#ccddee]Radmin VPN connects your PCs into a virtual network without complex port forwarding.[/color]\n\n[color=#aabbcc]  1.[/color] Download for free from the official site: [b]radmin-vpn.com[/b]\n[color=#aabbcc]  2.[/color] Install it and click the big [b]power button[/b]\n[color=#aabbcc]  3.[/color] Radmin will show your personal IP like [b]26.x.x.x[/b]\n\n[b][color=#FFB830]── STEP 2: Who will be the HOST (creates the server) ──[/color][/b]\n\n[color=#aabbcc]  1.[/color] In Radmin VPN click at the top: [b]\"Network\"[/b] → [b]\"Create new network\"[/b]\n[color=#aabbcc]  2.[/color] Choose a Network Name and Password, send them to your friend\n[color=#aabbcc]  3.[/color] In the game click [b]\"MULTIPLAYER\"[/b] → [b]\"HOST SERVER\"[/b]\n[color=#aabbcc]  4.[/color] In the lobby click [b]\"Copy IP\"[/b] (copies your Radmin IP)\n[color=#aabbcc]  5.[/color] Send this IP to your friend and wait for them to join the lobby\n[color=#aabbcc]  6.[/color] Pick teams (Blue / Orange) and click [b]\"START MATCH\"[/b]\n\n[b][color=#FF8844]── STEP 3: Who is joining (CLIENT) ──[/color][/b]\n\n[color=#aabbcc]  1.[/color] In Radmin VPN click: [b]\"Network\"[/b] → [b]\"Join existing network\"[/b]\n[color=#aabbcc]  2.[/color] Enter the Network Name and Password created by the host\n[color=#aabbcc]  3.[/color] In the game click [b]\"MULTIPLAYER\"[/b] → paste the host's IP (26.x.x.x)\n[color=#aabbcc]  4.[/color] Click [b]\"Connect\"[/b] → you will enter the match lobby!\n[color=#aabbcc]  5.[/color] Pick a team and click [b]\"READY\"[/b]\n\n[b][color=#AA88FF]── IF IT DOESN'T CONNECT (CHECKLIST): ──[/color][/b]\n\n[color=#ccddee]  • [b]Windows Firewall:[/b] on first launch make sure to click \"Allow access\" for private and public networks.\n  • [b]Check connection in Radmin:[/b] right-click your friend's name in the network list → [b]\"Ping\"[/b]. If replies come back, the connection works!\n  • [b]Game port:[/b] 7777 UDP (Radmin VPN forwards it automatically)\n  • [b]Local test on 1 PC:[/b] you can run two copies of the game using IP [b]127.0.0.1[/b][/color]"

const DRONE_FACTS_EN: String = "[center][b][color=#4DDDFF][font_size=20]INTERESTING FACTS ABOUT THE IN-GAME DRONE[/font_size][/color][/b][/center]\n\n" + \
	"[b][color=#FFD700]{drone_icon} Physics Prototype: GEPRC MARK5 6S[/color][/b]\n\n" + \
	"[color=#D8E4F0]The flight physics in obi94 are modeled after one of the most iconic and balanced real freestyle drones — [b]GEPRC Mark5 6S (Wide X)[/b].[/color]\n\n" + \
	"[b][color=#6EE7B7]{clipboard_icon} Real prototype specifications:[/color][/b]\n\n" + \
	"• [b]Frame:[/b] Carbon Wide X geometry with [b]225 mm[/b] wheelbase (~350 mm with props).\n" + \
	"• [b]Powertrain:[/b] 4 brushless [b]SPEEDX2 2107.5 1960KV[/b] motors producing up to [b]6.8 kgf (66.7 N)[/b] peak thrust.\n" + \
	"• [b]Battery:[/b] High-voltage LiPo [b]6S (22.2–25.2 V)[/b], 1100–1300 mAh.\n" + \
	"• [b]All-up weight (AUW):[/b] [b]650 grams[/b] (400 g dry drone + 250 g 6S battery).\n" + \
	"• [b]Thrust-to-weight (TWR):[/b] [b]~10.5 : 1[/b] — over 102 m/s² (~10.4 G) acceleration at full throttle!\n" + \
	"• [b]Propellers:[/b] 4-blade 5.1-inch props (Gemfan 5136) for strong bite and instant grip.\n" + \
	"• [b]Speed:[/b] Top level speed [b]155 km/h (43 m/s)[/b], up to [b]180 km/h (50 m/s)[/b] in a vertical dive.\n" + \
	"• [b]Response:[/b] True Acro mode (AirMode) with ICM42688 gyro and 30 ms motor lag."


static func get_radmin_guide_text() -> String:
	var tr_val: String = I18nScript.t("RADMIN_GUIDE_BBCODE")
	return RADMIN_GUIDE_EN if tr_val == "RADMIN_GUIDE_BBCODE" else tr_val


static func get_facts_text() -> String:
	var tr_val: String = I18nScript.t("DRONE_FACTS_BBCODE")
	var raw: String = DRONE_FACTS_EN if tr_val == "DRONE_FACTS_BBCODE" else tr_val
	return raw.replace("{drone_icon}", UIIcons.bbcode("drone", 18, "#FFD700")).replace("{clipboard_icon}", UIIcons.bbcode("clipboard", 18, "#6EE7B7"))
