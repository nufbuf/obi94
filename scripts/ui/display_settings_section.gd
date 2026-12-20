class_name DisplaySettingsSection
extends Node

## Единый переиспользуемый блок настроек режима окна и разрешения экрана (Вариант А).

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var lbl_window_mode: Label = null
var opt_window_mode: OptionButton = null
var lbl_resolution: Label = null
var opt_resolution: OptionButton = null
var lbl_resolution_hint: Label = null

var _ss: Node = null
var _syncing: bool = false
var _screen_size_override: Vector2i = Vector2i.ZERO


static func attach_to_grid(
	grid: GridContainer,
	settings_service: Node = null,
	label_min_size: Vector2 = Vector2(170, 36),
	control_min_size: Vector2 = Vector2(340, 36)
) -> Node:
	var section := new()
	section.name = "DisplaySettingsSection"
	section._ss = settings_service

	# 1. Режим окна
	var lbl_mode := Label.new()
	lbl_mode.text = I18nScript.t("Window Mode:")
	lbl_mode.custom_minimum_size = label_min_size
	lbl_mode.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(lbl_mode)
	section.lbl_window_mode = lbl_mode

	var opt_mode := OptionButton.new()
	opt_mode.name = "OptWindowMode"
	opt_mode.custom_minimum_size = control_min_size
	opt_mode.tooltip_text = I18nScript.t("Toggle windowed ↔ fullscreen anytime: Alt+Enter.")
	for i in range(SettingsServiceScript.WINDOW_MODE_NAMES.size()):
		opt_mode.add_item(I18nScript.t(SettingsServiceScript.WINDOW_MODE_NAMES[i]), i)
	grid.add_child(opt_mode)
	section.opt_window_mode = opt_mode

	# Добавляем узел секции внутрь OptionButton, чтобы не сбивать колонки GridContainer
	opt_mode.add_child(section)

	# 2. Разрешение экрана (Вариант А)
	var lbl_res := Label.new()
	lbl_res.text = I18nScript.t("Screen Resolution:")
	lbl_res.custom_minimum_size = label_min_size
	lbl_res.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_res.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_child(lbl_res)
	section.lbl_resolution = lbl_res

	var res_box := VBoxContainer.new()
	res_box.add_theme_constant_override("separation", 4)
	res_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(res_box)

	var opt_res := OptionButton.new()
	opt_res.name = "OptResolution"
	opt_res.custom_minimum_size = control_min_size
	res_box.add_child(opt_res)
	section.opt_resolution = opt_res

	var lbl_hint := Label.new()
	lbl_hint.name = "LblResolutionHint"
	lbl_hint.custom_minimum_size = Vector2(control_min_size.x, 0)
	lbl_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_hint.add_theme_font_size_override("font_size", 12)
	lbl_hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	res_box.add_child(lbl_hint)
	section.lbl_resolution_hint = lbl_hint

	opt_mode.item_selected.connect(section._on_window_mode_selected)
	opt_res.item_selected.connect(section._on_resolution_selected)
	opt_mode.visibility_changed.connect(section._on_ui_visibility_changed)

	section._bind_settings_service()
	section.refresh()
	return section


func _ready() -> void:
	if _ss == null:
		_ss = get_node_or_null("/root/SettingsService")
	_bind_settings_service()
	refresh()


func _exit_tree() -> void:
	if _ss != null and is_instance_valid(_ss) and _ss.has_signal("display_settings_changed"):
		if _ss.display_settings_changed.is_connected(refresh):
			_ss.display_settings_changed.disconnect(refresh)


func _bind_settings_service() -> void:
	if _ss == null and is_inside_tree():
		_ss = get_node_or_null("/root/SettingsService")
	if _ss != null and _ss.has_signal("display_settings_changed"):
		if not _ss.display_settings_changed.is_connected(refresh):
			_ss.display_settings_changed.connect(refresh)


func set_screen_size_override(sz: Vector2i) -> void:
	_screen_size_override = sz
	refresh()


func _get_effective_screen_size() -> Vector2i:
	if _screen_size_override.x > 0 and _screen_size_override.y > 0:
		return _screen_size_override
	if _ss != null and _ss.has_method("get_current_screen_size"):
		return _ss.get_current_screen_size()
	return SettingsServiceScript.BASE_VIEWPORT_SIZE


func refresh() -> void:
	if opt_window_mode == null or opt_resolution == null:
		return
	_syncing = true

	var ss: Node = _ss
	if ss == null and is_inside_tree():
		ss = get_node_or_null("/root/SettingsService")
		_ss = ss

	var win_mode: int = SettingsServiceScript.WINDOW_MODE_FULLSCREEN
	var res_idx: int = 2
	if ss != null:
		win_mode = clampi(int(ss.get("window_mode")), 0, SettingsServiceScript.WINDOW_MODE_NAMES.size() - 1)
		res_idx = clampi(int(ss.get("resolution_index")), 0, SettingsServiceScript.STANDARD_RESOLUTIONS.size() - 1)

	var mode_item_idx: int = opt_window_mode.get_item_index(win_mode)
	if mode_item_idx >= 0:
		opt_window_mode.select(mode_item_idx)

	var screen_sz: Vector2i = _get_effective_screen_size()

	if win_mode == SettingsServiceScript.WINDOW_MODE_WINDOWED:
		opt_resolution.disabled = false
		opt_resolution.clear()

		var avail: Array[int] = []
		if ss != null and ss.has_method("get_available_resolution_indices"):
			avail = ss.get_available_resolution_indices(screen_sz)
		else:
			for i in range(SettingsServiceScript.RESOLUTION_NAMES.size()):
				avail.append(i)

		for idx in avail:
			if idx >= 0 and idx < SettingsServiceScript.RESOLUTION_NAMES.size():
				opt_resolution.add_item(I18nScript.t(SettingsServiceScript.RESOLUTION_NAMES[idx]), idx)

		var target_idx: int = res_idx
		if ss != null and ss.has_method("resolve_windowed_resolution_index"):
			target_idx = ss.resolve_windowed_resolution_index(res_idx, screen_sz)

		var res_item_idx: int = opt_resolution.get_item_index(target_idx)
		if res_item_idx >= 0:
			opt_resolution.select(res_item_idx)
		elif opt_resolution.item_count > 0:
			opt_resolution.select(0)

		opt_resolution.tooltip_text = I18nScript.t("Window size in windowed mode (resolutions up to monitor size). Quick toggle: Alt+Enter.")
		if lbl_resolution_hint != null:
			lbl_resolution_hint.text = I18nScript.t("Available resolutions fit your monitor (%d×%d). Alt+Enter — windowed ↔ fullscreen.") % [screen_sz.x, screen_sz.y]
	else:
		opt_resolution.disabled = true
		opt_resolution.clear()
		opt_resolution.add_item(I18nScript.t("%d × %d (native monitor resolution)") % [screen_sz.x, screen_sz.y], -1)
		opt_resolution.select(0)
		opt_resolution.tooltip_text = I18nScript.t("Fullscreen and Borderless modes use native monitor resolution. Use Render Scale (FSR) below to boost FPS.")
		if lbl_resolution_hint != null:
			lbl_resolution_hint.text = I18nScript.t("Using native monitor resolution (%d×%d). Adjust Render Scale (FSR) below for more FPS. Alt+Enter — toggle window.") % [screen_sz.x, screen_sz.y]

	_syncing = false


func _on_window_mode_selected(item_idx: int) -> void:
	if _syncing or _ss == null:
		return
	var mode_id: int = opt_window_mode.get_item_id(item_idx)
	if _ss.has_method("set_window_mode"):
		_ss.set_window_mode(mode_id, true)


func _on_resolution_selected(item_idx: int) -> void:
	if _syncing or _ss == null:
		return
	var res_id: int = opt_resolution.get_item_id(item_idx)
	if res_id >= 0 and _ss.has_method("set_resolution_index"):
		_ss.set_resolution_index(res_id, true)


func _on_ui_visibility_changed() -> void:
	if opt_window_mode != null and opt_window_mode.is_visible_in_tree():
		refresh()
