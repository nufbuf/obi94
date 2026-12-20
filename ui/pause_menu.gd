class_name PauseMenu
extends Control

# ==============================================================================
# PauseMenu: Esc-меню в игре (ТЗ 5.4, 5.5)
# Кнопки: «Продолжить», «Настройки», «Выйти в главное меню».
# Приоритетный режим работы: PROCESS_MODE_ALWAYS (работает при paused = true).
# Включает встроенный экран настроек симулятора (графика, звук, управление).
# ==============================================================================

const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
const SettingsScreenScript = preload("res://ui/settings/settings_screen.gd")
const UITheme               = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene       = preload("res://ui/components/menu_button.tscn")
const ConfirmDialogScene    = preload("res://ui/components/confirm_dialog.tscn")

signal resumed()
signal settings_requested()
signal quit_to_menu_requested()

var _main_card: Control = null
var _btn_resume: AcidMenuButton = null
var _settings_panel: Control = null
var _controller_panel: Control = null
var _confirm_quit: AcidConfirmDialog = null
var _in_network: bool = false
var _lbl_serious_warn: Label = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	visibility_changed.connect(_on_pause_visibility_changed)
	tree_exiting.connect(_on_pause_tree_exiting)

func _notify_pause_audio(is_open: bool) -> void:
	var sfx = get_node_or_null("/root/SfxService") if is_inside_tree() else null
	if sfx == null:
		var loop = Engine.get_main_loop()
		if loop is SceneTree and (loop as SceneTree).root:
			sfx = (loop as SceneTree).root.get_node_or_null("SfxService")
	if sfx and sfx.has_method("set_pause_menu_open"):
		sfx.set_pause_menu_open(is_open)

func _on_pause_visibility_changed() -> void:
	_notify_pause_audio(is_visible_in_tree())

func _on_pause_tree_exiting() -> void:
	_notify_pause_audio(false)


# ==============================================================================
# Построение UI
# ==============================================================================

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Затемняющий фон
	var bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = UI.OVERLAY_DIM
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	# 1. Главная карточка меню паузы
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UITheme
	add_child(center)

	_main_card = PanelContainer.new()
	_main_card.theme_type_variation = &"PanelWindow"
	_main_card.custom_minimum_size = Vector2(UI.MODAL_SMALL_W, 0)
	center.add_child(_main_card)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", UI.SPACE_16)
	_main_card.add_child(vbox)

	# Заголовок
	var title = Label.new()
	title.text = tr("PAUSE")
	title.theme_type_variation = &"LabelSection"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	_lbl_serious_warn = Label.new()
	_lbl_serious_warn.text = tr("⚠ SERIOUS MATCH: leaving early counts as a loss (\"Leave\")")
	_lbl_serious_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_serious_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_serious_warn.custom_minimum_size = Vector2(UI.MENU_BTN_W, 0)
	_lbl_serious_warn.add_theme_font_size_override("font_size", 13)
	_lbl_serious_warn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.25))
	_lbl_serious_warn.visible = false
	vbox.add_child(_lbl_serious_warn)

	# Кнопки
	_btn_resume = MenuButtonScene.instantiate() as AcidMenuButton
	_btn_resume.text = tr("RESUME")
	_btn_resume.variant = AcidMenuButton.VariantKind.PRIMARY
	_btn_resume.custom_minimum_size = Vector2(UI.MENU_BTN_W, UI.BTN_H)
	_btn_resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_btn_resume.pressed.connect(_on_resume_pressed)
	vbox.add_child(_btn_resume)

	var btn_settings := MenuButtonScene.instantiate() as AcidMenuButton
	btn_settings.text = tr("SETTINGS")
	btn_settings.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_settings.custom_minimum_size = Vector2(UI.MENU_BTN_W, UI.BTN_H)
	btn_settings.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_settings.pressed.connect(_on_settings_pressed)
	vbox.add_child(btn_settings)

	var btn_logs := MenuButtonScene.instantiate() as AcidMenuButton
	btn_logs.text = tr("LOGS & DEBUG")
	btn_logs.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_logs.custom_minimum_size = Vector2(UI.MENU_BTN_W, UI.BTN_H)
	btn_logs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_logs.pressed.connect(_on_logs_pressed)
	vbox.add_child(btn_logs)

	var btn_quit := MenuButtonScene.instantiate() as AcidMenuButton
	btn_quit.text = tr("QUIT TO MENU")
	btn_quit.variant = AcidMenuButton.VariantKind.DANGER
	btn_quit.custom_minimum_size = Vector2(UI.MENU_BTN_W, UI.BTN_H)
	btn_quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_quit.pressed.connect(_on_quit_pressed)
	vbox.add_child(btn_quit)

	var nav_btns: Array[Button] = [_btn_resume, btn_settings, btn_logs, btn_quit]
	for i in range(nav_btns.size()):
		var prev_b := nav_btns[(i - 1 + nav_btns.size()) % nav_btns.size()]
		var next_b := nav_btns[(i + 1) % nav_btns.size()]
		nav_btns[i].focus_neighbor_top = nav_btns[i].get_path_to(prev_b)
		nav_btns[i].focus_neighbor_bottom = nav_btns[i].get_path_to(next_b)
		nav_btns[i].mouse_entered.connect(func() -> void: nav_btns[i].grab_focus())

	# Подсказка
	var hint = Label.new()
	hint.text = tr("[ESC] — RESUME GAME")
	hint.theme_type_variation = &"LabelCaption"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint)



	# 2. Единое окно настроек (скрыто по умолчанию)
	var settings_screen := SettingsScreenScript.new()
	settings_screen.name = "SettingsScreen"
	settings_screen.context = SettingsScreenScript.Context.PAUSE_SOLO
	settings_screen.visible = false
	settings_screen.back_requested.connect(_on_settings_back_pressed)
	add_child(settings_screen)
	_settings_panel = settings_screen
	_controller_panel = settings_screen.controller_panel

	# 3. Диалог подтверждения выхода
	_confirm_quit = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	_confirm_quit.theme = UITheme
	_confirm_quit.z_index = 20
	_confirm_quit.confirmed.connect(_do_quit_to_menu)
	add_child(_confirm_quit)


# ==============================================================================
# Обработчики
# ==============================================================================

func _input(event: InputEvent) -> void:
	if not visible:
		return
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
			_on_resume_pressed()
			get_viewport().set_input_as_handled()


func _on_resume_pressed() -> void:
	visible = false
	_notify_pause_audio(false)
	if _settings_panel:
		_settings_panel.visible = false
	if _main_card:
		_main_card.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var ir: Node = get_node_or_null("/root/InputRouter")
	if ir and ir.has_method("on_pause_resumed"):
		ir.on_pause_resumed()
	get_tree().paused = false
	resumed.emit()


func _on_settings_pressed() -> void:
	if _main_card:
		_main_card.visible = false
	if _settings_panel:
		_settings_panel.visible = true
	settings_requested.emit()


func _on_logs_pressed() -> void:
	_on_settings_pressed()
	if _settings_panel != null and _settings_panel.has_method("open_tab"):
		_settings_panel.open_tab("logs")


func _on_settings_back_pressed() -> void:
	if _settings_panel:
		_settings_panel.visible = false
	if _main_card:
		_main_card.visible = true
	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		ss.save_settings()


func _on_quit_pressed() -> void:
	if _confirm_quit != null and _confirm_quit.has_method("open"):
		var nm = get_node_or_null("/root/NetworkManager")
		var gr_q = get_node_or_null("/root/GameRules")
		var in_active_match: bool = _in_network and nm != null and nm.is_game_started and (gr_q == null or gr_q.current_phase != gr_q.MatchPhase.ENDED)
		var is_ser: bool = in_active_match and ("is_serious_match" in nm) and bool(nm.is_serious_match)
		if is_ser:
			var msg_ser: String = ""
			if nm.is_host:
				msg_ser = tr("WARNING! This is a Serious Match.\nYou are the host. Leaving early counts as a LOSS (\"Leave\") for YOU and ends the match (other players receive no penalty).\n\nQuit?")
			else:
				msg_ser = tr("WARNING! This is a Serious Match.\nLeaving early counts as an automatic loss (\"Leave\") in your Serious Match stats.\n\nQuit?")
			_confirm_quit.open(tr("LEAVE SERIOUS MATCH"), msg_ser, tr("QUIT (LEAVE)"))
		elif in_active_match:
			var msg_cas: String = tr("Return to main menu?\nLeaving a casual match does not affect your stats.")
			if nm.is_host:
				msg_cas += tr("\n(The match will end for all players.)")
			_confirm_quit.open(tr("EXIT TO MENU"), msg_cas, tr("QUIT"))
		else:
			var msg := tr("Return to main menu?\nThe match will end for all players.") if _in_network else tr("Return to main menu?")
			_confirm_quit.open(tr("EXIT TO MENU"), msg, tr("QUIT"))
	else:
		_do_quit_to_menu()


func _do_quit_to_menu() -> void:
	_notify_pause_audio(false)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var ss_stats = get_node_or_null("/root/StatsService")
	if ss_stats and ss_stats.has_method("handle_local_match_leave"):
		ss_stats.handle_local_match_leave("quit")
	if has_node("/root/NetworkManager"):
		get_node("/root/NetworkManager").disconnect_from_game()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	quit_to_menu_requested.emit()


## Открыть меню паузы
func open(is_network_mode: bool = false) -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	var is_net = is_network_mode or (nm != null and nm.is_network_active)
	_in_network = is_net
	var gr_p = get_node_or_null("/root/GameRules")
	var is_active_serious: bool = is_net and nm != null and nm.is_game_started and ("is_serious_match" in nm) and bool(nm.is_serious_match) and (gr_p == null or gr_p.current_phase != gr_p.MatchPhase.ENDED)
	if _lbl_serious_warn:
		_lbl_serious_warn.visible = is_active_serious
	if is_net:
		var _ss_open = get_node_or_null("/root/SettingsService")
		if _ss_open:
			_ss_open.solo_infinite_hp = false
	if _settings_panel != null and _settings_panel.has_method("set_context"):
		_settings_panel.set_context(SettingsScreenScript.Context.PAUSE_NET if is_net else SettingsScreenScript.Context.PAUSE_SOLO)
	visible = true
	_notify_pause_audio(true)
	if _settings_panel:
		_settings_panel.visible = false
	if _main_card:
		_main_card.visible = true
	if _confirm_quit:
		_confirm_quit.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not is_net:
		get_tree().paused = true
	if _btn_resume != null and is_instance_valid(_btn_resume):
		_btn_resume.call_deferred("grab_focus")
