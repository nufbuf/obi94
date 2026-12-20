class_name LogSettingsPanel
extends ScrollContainer

## Панель настроек логирования, прозрачности, очистки и экспорта отчётов для ИИ.

const MenuButtonScene := preload("res://ui/components/menu_button.tscn")
const I18nScript := preload("res://scripts/core/i18n.gd")

const CATEGORY_ITEMS: Array[Dictionary] = [
	{"key": "SYS", "label": "System & FPS (SYS)"},
	{"key": "NET", "label": "Network & Sync (NET)"},
	{"key": "MATCH", "label": "Match, Ball & Bots (MATCH)"},
	{"key": "FLIGHT", "label": "Flight & Physics (FLIGHT)"},
	{"key": "INPUT", "label": "Radio & Calibration (INPUT)"},
	{"key": "MAP", "label": "Maps & Editor (MAP)"},
	{"key": "AUDIO_UI", "label": "Audio & Interface (AUDIO_UI)"},
]

var _ss: Node = null
var _gl: Node = null
var _opt_mode: OptionButton = null
var _opt_export_preset: OptionButton = null
var _cat_checks: Dictionary = {}
var _lbl_status: Label = null
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	_ss = get_node_or_null("/root/SettingsService")
	_gl = get_node_or_null("/root/GameLog")

	_build_ui()
	_sync_from_settings()

	if _ss != null and _ss.has_signal("log_settings_changed"):
		_ss.log_settings_changed.connect(_sync_from_settings)


func _build_ui() -> void:
	var mg := MarginContainer.new()
	mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mg.add_theme_constant_override("margin_left", UI.SPACE_24)
	mg.add_theme_constant_override("margin_right", UI.SPACE_24)
	mg.add_theme_constant_override("margin_top", UI.SPACE_16)
	mg.add_theme_constant_override("margin_bottom", UI.SPACE_16)
	add_child(mg)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", UI.SPACE_16)
	mg.add_child(vb)

	# Честное описание прозрачности
	var info_card := _make_card()
	vb.add_child(info_card)
	var lbl_info := Label.new()
	lbl_info.text = I18nScript.t("Logs are stored only on your PC (user://logs/) and never sent anywhere. They help diagnose disconnects, crashes, and physics bugs with no FPS impact.")
	lbl_info.theme_type_variation = &"LabelBody"
	lbl_info.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_card.add_child(lbl_info)

	# Режим логирования
	var mode_card := _make_card()
	vb.add_child(mode_card)
	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", UI.SPACE_16)
	mode_card.add_child(mode_hb)

	var lbl_mode := Label.new()
	lbl_mode.text = I18nScript.t("Log verbosity:")
	lbl_mode.theme_type_variation = &"LabelBody"
	lbl_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_hb.add_child(lbl_mode)

	_opt_mode = OptionButton.new()
	_opt_mode.custom_minimum_size = Vector2(280, UI.INPUT_H)
	_opt_mode.add_item(I18nScript.t("Off"), 0)
	_opt_mode.add_item(I18nScript.t("Normal (recommended)"), 1)
	_opt_mode.add_item(I18nScript.t("Verbose (for debugging)"), 2)
	_opt_mode.item_selected.connect(_on_mode_selected)
	mode_hb.add_child(_opt_mode)

	# Активные темы (категории)
	var cats_card := _make_card()
	vb.add_child(cats_card)
	var cats_vb := VBoxContainer.new()
	cats_vb.add_theme_constant_override("separation", UI.SPACE_8)
	cats_card.add_child(cats_vb)

	var lbl_cats := Label.new()
	lbl_cats.text = I18nScript.t("Active log categories:")
	lbl_cats.theme_type_variation = &"LabelBody"
	cats_vb.add_child(lbl_cats)

	var cats_grid := GridContainer.new()
	cats_grid.columns = 2
	cats_grid.add_theme_constant_override("h_separation", UI.SPACE_24)
	cats_grid.add_theme_constant_override("v_separation", 6)
	cats_vb.add_child(cats_grid)

	for item: Dictionary in CATEGORY_ITEMS:
		var cat_key: String = str(item["key"])
		var chk := CheckBox.new()
		chk.text = I18nScript.t(str(item["label"]))
		chk.toggled.connect(func(pressed: bool) -> void:
			if _syncing or _ss == null:
				return
			if _ss.has_method("set_log_category"):
				_ss.call("set_log_category", cat_key, pressed)
		)
		cats_grid.add_child(chk)
		_cat_checks[cat_key] = chk

	# Экспорт для ИИ
	var export_card := _make_card()
	vb.add_child(export_card)
	var export_vb := VBoxContainer.new()
	export_vb.add_theme_constant_override("separation", 12)
	export_card.add_child(export_vb)

	var lbl_export := Label.new()
	lbl_export.text = I18nScript.t("Export compact report for AI (.txt):")
	lbl_export.theme_type_variation = &"LabelBody"
	export_vb.add_child(lbl_export)

	var export_hb := HBoxContainer.new()
	export_hb.add_theme_constant_override("separation", 12)
	export_vb.add_child(export_hb)

	_opt_export_preset = OptionButton.new()
	_opt_export_preset.custom_minimum_size = Vector2(260, UI.BTN_H)
	_opt_export_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_export_preset.add_item(I18nScript.t("Topic: All (full report)"), 0)
	_opt_export_preset.add_item(I18nScript.t("Topic: Network (NET + SYS)"), 1)
	_opt_export_preset.add_item(I18nScript.t("Topic: Match (MATCH + NET + SYS)"), 2)
	_opt_export_preset.add_item(I18nScript.t("Topic: Flight (FLIGHT + INPUT + SYS)"), 3)
	export_hb.add_child(_opt_export_preset)

	var btn_export := MenuButtonScene.instantiate() as AcidMenuButton
	btn_export.text = I18nScript.t("EXPORT FOR AI")
	btn_export.variant = AcidMenuButton.VariantKind.PRIMARY
	btn_export.custom_minimum_size = Vector2(220, UI.BTN_H)
	btn_export.pressed.connect(_on_export_pressed)
	export_hb.add_child(btn_export)

	# Папка и очистка
	var actions_hb := HBoxContainer.new()
	actions_hb.add_theme_constant_override("separation", 12)
	vb.add_child(actions_hb)

	var btn_open := MenuButtonScene.instantiate() as AcidMenuButton
	btn_open.text = I18nScript.t("OPEN LOGS FOLDER")
	btn_open.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_open.custom_minimum_size = Vector2(240, UI.BTN_H)
	btn_open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_open.pressed.connect(_on_open_folder_pressed)
	actions_hb.add_child(btn_open)

	var btn_clear := MenuButtonScene.instantiate() as AcidMenuButton
	btn_clear.text = I18nScript.t("CLEAR LOGS")
	btn_clear.variant = AcidMenuButton.VariantKind.DANGER
	btn_clear.custom_minimum_size = Vector2(200, UI.BTN_H)
	btn_clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_clear.pressed.connect(_on_clear_pressed)
	actions_hb.add_child(btn_clear)

	_lbl_status = Label.new()
	_lbl_status.text = ""
	_lbl_status.theme_type_variation = &"LabelCaption"
	_lbl_status.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lbl_status)


func _make_card() -> PanelContainer:
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL_ALT
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_SM
	sb.corner_brackets = false
	sb.content_margin_left = UI.SPACE_16
	sb.content_margin_right = UI.SPACE_16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", sb)
	return card


func _sync_from_settings() -> void:
	if _ss == null:
		return
	_syncing = true
	if _opt_mode != null:
		_opt_mode.selected = clampi(int(_ss.get("log_mode")), 0, 2)
	var cats: Variant = _ss.get("log_categories")
	if cats is Dictionary:
		for cat_key: Variant in _cat_checks.keys():
			var chk: CheckBox = _cat_checks[cat_key] as CheckBox
			if chk != null:
				chk.button_pressed = bool(cats.get(str(cat_key), true))
	_syncing = false


func _on_mode_selected(idx: int) -> void:
	if _syncing or _ss == null:
		return
	if _ss.has_method("set_log_mode"):
		_ss.call("set_log_mode", idx)
	if _lbl_status != null:
		_lbl_status.text = I18nScript.t("Logging mode updated.")


func _on_open_folder_pressed() -> void:
	if _gl == null or not _gl.has_method("get_logs_root_global_path"):
		return
	var root_path: String = str(_gl.call("get_logs_root_global_path"))
	DirAccess.make_dir_recursive_absolute(root_path)
	OS.shell_open(root_path)
	if _lbl_status != null:
		_lbl_status.text = I18nScript.t("Opened folder: %s") % root_path


func _on_clear_pressed() -> void:
	if _gl == null or not _gl.has_method("clear_all_logs"):
		return
	_gl.call("clear_all_logs")
	if _lbl_status != null:
		_lbl_status.text = I18nScript.t("All old logs and reports cleared.")


func _on_export_pressed() -> void:
	if _gl == null or not _gl.has_method("export_for_ai"):
		return
	var preset_idx: int = _opt_export_preset.selected if _opt_export_preset != null else 0
	var cats: Array[StringName] = []
	match preset_idx:
		1:
			cats = [&"NET", &"SYS"]
		2:
			cats = [&"MATCH", &"NET", &"SYS"]
		3:
			cats = [&"FLIGHT", &"INPUT", &"SYS"]

	var out_user_path: String = str(_gl.call("export_for_ai", cats))
	if out_user_path.is_empty():
		if _lbl_status != null:
			_lbl_status.text = I18nScript.t("Failed to create report (check permissions for user://logs/).")
		return
	var out_global: String = ProjectSettings.globalize_path(out_user_path)
	DisplayServer.clipboard_set(out_global)
	if _lbl_status != null:
		_lbl_status.text = I18nScript.t("Report saved (path copied to clipboard): %s") % out_global
