class_name FreeFlightSetupScreen
extends Control

## FreeFlightSetupScreen: Меню выбора карты для одиночного «Свободного полёта».

signal start_requested(map_path: String)
signal cancelled()

const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")

var _card: PanelContainer = null
var _opt_map: OptionButton = null
var _map_paths: Array[String] = []
var _btn_start: Button = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("connect_ui_buttons"):
		sfx.connect_ui_buttons(self)


func _on_visibility_changed() -> void:
	if not visible:
		return
	_populate_maps()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	theme = UITheme

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = UI.OVERLAY_DIM
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.theme_type_variation = &"PanelWindow"
	_card.custom_minimum_size = Vector2(680, 0)
	var base_win_sb := get_theme_stylebox("panel", &"PanelWindow")
	if base_win_sb is StyleBox:
		var card_sb := base_win_sb.duplicate() as StyleBox
		card_sb.content_margin_top = 16.0
		card_sb.content_margin_bottom = 16.0
		_card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	_card.add_child(vbox)

	var title := Label.new()
	title.text = tr("SOLO MATCH // FREE FLIGHT")
	title.theme_type_variation = &"LabelSection"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = tr("Free flight on any map with no timer or score")
	subtitle.theme_type_variation = &"LabelCaption"
	subtitle.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	var arena_panel := PanelContainer.new()
	arena_panel.theme_type_variation = &"PanelCard"
	var base_card_sb := get_theme_stylebox("panel", &"PanelCard")
	if base_card_sb is StyleBox:
		var sec_sb := base_card_sb.duplicate() as StyleBox
		sec_sb.content_margin_top = 12.0
		sec_sb.content_margin_bottom = 12.0
		arena_panel.add_theme_stylebox_override("panel", sec_sb)
	vbox.add_child(arena_panel)

	var sec_vb := VBoxContainer.new()
	sec_vb.add_theme_constant_override("separation", 8)
	arena_panel.add_child(sec_vb)

	var sec_hdr := Label.new()
	sec_hdr.text = tr("MAP SELECTION")
	sec_hdr.theme_type_variation = &"LabelHudCaption"
	sec_hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	sec_vb.add_child(sec_hdr)

	var row_map := HBoxContainer.new()
	row_map.add_theme_constant_override("separation", 10)
	sec_vb.add_child(row_map)

	var lbl_map := Label.new()
	lbl_map.text = tr("Map:")
	lbl_map.custom_minimum_size = Vector2(90.0, 0.0)
	lbl_map.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row_map.add_child(lbl_map)

	_opt_map = OptionButton.new()
	_opt_map.name = "OptFreeFlightMap"
	_opt_map.theme_type_variation = &"OptionButtonDefault"
	_opt_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_map.custom_minimum_size = Vector2(340, 36)
	row_map.add_child(_opt_map)
	_populate_maps()

	var act_hbox := HBoxContainer.new()
	act_hbox.add_theme_constant_override("separation", UI.SPACE_16)
	vbox.add_child(act_hbox)

	var btn_cancel := _make_action_btn(tr("BACK"), AcidMenuButton.VariantKind.SECONDARY)
	btn_cancel.custom_minimum_size = Vector2(180, 42)
	btn_cancel.pressed.connect(func(): cancelled.emit())
	act_hbox.add_child(btn_cancel)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_hbox.add_child(spacer)

	_btn_start = _make_action_btn(tr("START FLIGHT"), AcidMenuButton.VariantKind.PRIMARY)
	_btn_start.name = "BtnStartFreeFlight"
	_btn_start.custom_minimum_size = Vector2(240, 42)
	_btn_start.pressed.connect(_on_start_pressed)
	act_hbox.add_child(_btn_start)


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
		"Standard Arena (Classic)",
		[],
		true
	)

	var popup: PopupMenu = _opt_map.get_popup()
	if popup != null:
		popup.min_size = Vector2i(360, 0)
		popup.max_size = Vector2i(1000, 280)


func _on_start_pressed() -> void:
	var selected_path: String = ""
	if _opt_map and _opt_map.selected >= 0 and _opt_map.selected < _map_paths.size():
		var raw_p: String = _map_paths[_opt_map.selected]
		if raw_p != CustomMapIOScript.BUILTIN and raw_p != "__SEP__":
			selected_path = raw_p
	start_requested.emit(selected_path)


func _make_action_btn(txt: String, kind: int) -> Button:
	var btn := MenuButtonScene.instantiate() as AcidMenuButton
	btn.text = txt
	btn.variant = kind
	return btn


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
