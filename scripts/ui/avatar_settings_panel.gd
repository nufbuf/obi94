class_name AvatarSettingsPanel
extends PanelContainer

## Переиспользуемая UI-секция «Аватарка и отображение над дронами» для главного меню и меню паузы.

const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const AvatarCropDialogScript = preload("res://scripts/ui/avatar_crop_dialog.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var _ss: Node = null
var _syncing: bool = false

var _preview_widget: PanelContainer = null
var _btn_pick: Button = null
var _btn_clear: Button = null
var _lbl_status: Label = null
var _lbl_error: Label = null
var _opt_ally: OptionButton = null
var _chk_enemy: CheckBox = null
var _sl_scale: HSlider = null
var _lbl_scale_val: Label = null
var _sl_ball_scale: HSlider = null
var _lbl_ball_scale_val: Label = null
var _file_dlg: FileDialog = null
var _crop_dialog: CanvasLayer = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_ss = get_node_or_null("/root/SettingsService")
	_build_ui()
	_sync_from_settings()
	if _ss != null and _ss.has_signal("avatar_settings_changed"):
		if not _ss.avatar_settings_changed.is_connected(_sync_from_settings):
			_ss.avatar_settings_changed.connect(_sync_from_settings)
	visibility_changed.connect(_on_visibility_changed)


func _build_ui() -> void:
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL_ALT
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = 1.0
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var hdr := Label.new()
	hdr.text = I18nScript.t("AVATAR & OVERHEAD DISPLAY")
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(hdr)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 14)
	vb.add_child(top_hb)

	_preview_widget = AvatarServiceScript.build_avatar_widget(AvatarServiceScript.get_local_texture(), 72, UI.ACCENT_PRIMARY)
	top_hb.add_child(_preview_widget)

	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", 6)
	top_hb.add_child(right_vb)

	var btn_hb := HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 8)
	right_vb.add_child(btn_hb)

	_btn_pick = Button.new()
	_btn_pick.text = I18nScript.t("Choose avatar...")
	_btn_pick.theme_type_variation = &"ButtonPrimary"
	_btn_pick.custom_minimum_size = Vector2(160, 34)
	_btn_pick.pressed.connect(_on_pick_pressed)
	btn_hb.add_child(_btn_pick)

	_btn_clear = Button.new()
	_btn_clear.text = I18nScript.t("Remove / Reset")
	_btn_clear.theme_type_variation = &"ButtonSecondary"
	_btn_clear.custom_minimum_size = Vector2(145, 34)
	_btn_clear.pressed.connect(_on_clear_pressed)
	btn_hb.add_child(_btn_clear)

	var hint := Label.new()
	hint.text = I18nScript.t("PNG, JPG, WEBP • up to 2 MB • 32×32..4096×4096 • square crop area")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	right_vb.add_child(hint)

	_lbl_status = Label.new()
	_lbl_status.add_theme_font_size_override("font_size", 12)
	right_vb.add_child(_lbl_status)

	_lbl_error = Label.new()
	_lbl_error.visible = false
	_lbl_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_error.add_theme_font_size_override("font_size", 12)
	_lbl_error.add_theme_color_override("font_color", UI.STATE_DANGER)
	vb.add_child(_lbl_error)

	vb.add_child(HSeparator.new())

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	var lbl_ally := Label.new()
	lbl_ally.text = I18nScript.t("Above allies:")
	lbl_ally.custom_minimum_size = Vector2(150, 32)
	lbl_ally.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(lbl_ally)

	_opt_ally = OptionButton.new()
	_opt_ally.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_ally.custom_minimum_size = Vector2(210, 32)
	_opt_ally.add_item(I18nScript.t("Nickname & avatar"), 0)
	_opt_ally.add_item(I18nScript.t("Avatar only"), 1)
	_opt_ally.add_item(I18nScript.t("Nickname only"), 2)
	_opt_ally.add_item(I18nScript.t("Hidden"), 3)
	_opt_ally.item_selected.connect(_on_ally_selected)
	grid.add_child(_opt_ally)

	var lbl_enemy := Label.new()
	lbl_enemy.text = I18nScript.t("Above enemies:")
	lbl_enemy.custom_minimum_size = Vector2(150, 32)
	lbl_enemy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(lbl_enemy)

	_chk_enemy = CheckBox.new()
	_chk_enemy.text = I18nScript.t("Show enemy avatar (no nickname)")
	_chk_enemy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chk_enemy.custom_minimum_size = Vector2(210, 32)
	_chk_enemy.toggled.connect(_on_enemy_toggled)
	grid.add_child(_chk_enemy)

	var lbl_scale := Label.new()
	lbl_scale.text = I18nScript.t("Overhead scale:")
	lbl_scale.custom_minimum_size = Vector2(150, 32)
	lbl_scale.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(lbl_scale)

	var scale_hb := HBoxContainer.new()
	scale_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_hb.custom_minimum_size = Vector2(210, 32)
	scale_hb.add_theme_constant_override("separation", 8)
	grid.add_child(scale_hb)

	_sl_scale = HSlider.new()
	_sl_scale.min_value = 0.6
	_sl_scale.max_value = 1.6
	_sl_scale.step = 0.05
	_sl_scale.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sl_scale.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sl_scale.value_changed.connect(_on_scale_changed)
	scale_hb.add_child(_sl_scale)

	_lbl_scale_val = Label.new()
	_lbl_scale_val.custom_minimum_size = Vector2(48, 0)
	_lbl_scale_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_scale_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scale_hb.add_child(_lbl_scale_val)

	var lbl_ball_scale := Label.new()
	lbl_ball_scale.text = I18nScript.t("Ball carrier icon:")
	lbl_ball_scale.custom_minimum_size = Vector2(150, 32)
	lbl_ball_scale.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(lbl_ball_scale)

	var ball_scale_hb := HBoxContainer.new()
	ball_scale_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ball_scale_hb.custom_minimum_size = Vector2(210, 32)
	ball_scale_hb.add_theme_constant_override("separation", 8)
	grid.add_child(ball_scale_hb)

	_sl_ball_scale = HSlider.new()
	_sl_ball_scale.min_value = 0.4
	_sl_ball_scale.max_value = 1.8
	_sl_ball_scale.step = 0.05
	_sl_ball_scale.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sl_ball_scale.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sl_ball_scale.value_changed.connect(_on_ball_scale_changed)
	ball_scale_hb.add_child(_sl_ball_scale)

	_lbl_ball_scale_val = Label.new()
	_lbl_ball_scale_val.custom_minimum_size = Vector2(48, 0)
	_lbl_ball_scale_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_ball_scale_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ball_scale_hb.add_child(_lbl_ball_scale_val)

	_file_dlg = FileDialog.new()
	_file_dlg.process_mode = Node.PROCESS_MODE_ALWAYS
	_file_dlg.use_native_dialog = true
	_file_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_file_dlg.title = I18nScript.t("Select avatar")
	_file_dlg.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; %s" % I18nScript.t("Images (PNG, JPG, WEBP)")])
	_file_dlg.file_selected.connect(_on_file_selected)
	add_child(_file_dlg)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_sync_from_settings()


func _sync_from_settings() -> void:
	_syncing = true
	var has_custom: bool = AvatarServiceScript.has_local_avatar()
	var tex: Texture2D = AvatarServiceScript.get_local_texture()
	AvatarServiceScript.update_avatar_widget(_preview_widget, tex, true, UI.ACCENT_PRIMARY if has_custom else UI.BORDER_DEFAULT)
	if _btn_clear != null:
		_btn_clear.visible = has_custom
	if _lbl_status != null:
		if has_custom:
			var net_kb: float = float(AvatarServiceScript.get_local_net_bytes().size()) / 1024.0
			_lbl_status.text = I18nScript.t("Custom avatar loaded (net: %.1f KB)") % net_kb
			_lbl_status.add_theme_color_override("font_color", Color(0.55, 0.96, 0.72))
		else:
			_lbl_status.text = I18nScript.t("Using default pilot icon")
			_lbl_status.add_theme_color_override("font_color", UI.TEXT_SECONDARY)

	if _ss != null:
		if _opt_ally != null and "avatar_ally_display_mode" in _ss:
			var idx: int = clampi(int(_ss.avatar_ally_display_mode), 0, 3)
			if _opt_ally.selected != idx:
				_opt_ally.select(idx)
		if _chk_enemy != null and "avatar_show_enemy" in _ss:
			_chk_enemy.set_pressed_no_signal(bool(_ss.avatar_show_enemy))
		if _sl_scale != null and "avatar_overhead_scale" in _ss:
			var sc: float = clampf(float(_ss.avatar_overhead_scale), 0.6, 1.6)
			_sl_scale.set_value_no_signal(sc)
			if _lbl_scale_val != null:
				_lbl_scale_val.text = "%.2fx" % sc
		if _sl_ball_scale != null and "ball_carrier_icon_scale" in _ss:
			var bsc: float = clampf(float(_ss.ball_carrier_icon_scale), 0.4, 1.8)
			_sl_ball_scale.set_value_no_signal(bsc)
			if _lbl_ball_scale_val != null:
				_lbl_ball_scale_val.text = "%.2fx" % bsc
	_syncing = false


func _on_pick_pressed() -> void:
	if _lbl_error != null:
		_lbl_error.visible = false
	if _file_dlg != null:
		_file_dlg.popup_centered_ratio(0.6)


func _ensure_crop_dialog() -> CanvasLayer:
	if _crop_dialog == null or not is_instance_valid(_crop_dialog):
		_crop_dialog = AvatarCropDialogScript.new()
		_crop_dialog.crop_applied.connect(_on_crop_applied)
		_crop_dialog.crop_cancelled.connect(_on_crop_cancelled)
		add_child(_crop_dialog)
	return _crop_dialog


func _on_file_selected(path: String) -> void:
	var src_res: Dictionary = AvatarServiceScript.load_source_image_for_crop(path)
	if not bool(src_res.get("ok", false)):
		if _lbl_error != null:
			_lbl_error.text = I18nScript.t(str(src_res.get("error", "Failed to load avatar.")))
			_lbl_error.visible = true
		return
	if _lbl_error != null:
		_lbl_error.visible = false
	var src_img: Image = src_res.get("image") as Image
	if src_img == null:
		return
	var dlg: CanvasLayer = _ensure_crop_dialog()
	dlg.open_for_image(src_img)


func _on_crop_applied(crop_rect: Rect2i, src_img: Image) -> void:
	var res: Dictionary = AvatarServiceScript.save_cropped_local_image(src_img, crop_rect)
	if not bool(res.get("ok", false)):
		if _lbl_error != null:
			_lbl_error.text = I18nScript.t(str(res.get("error", "Failed to save avatar.")))
			_lbl_error.visible = true
		return
	if _lbl_error != null:
		_lbl_error.visible = false
	if _ss != null and _ss.has_method("notify_local_avatar_changed"):
		_ss.notify_local_avatar_changed()
	_sync_from_settings()


func _on_crop_cancelled() -> void:
	if _lbl_error != null:
		_lbl_error.visible = false


func _on_clear_pressed() -> void:
	AvatarServiceScript.clear_local_avatar()
	if _lbl_error != null:
		_lbl_error.visible = false
	if _ss != null and _ss.has_method("notify_local_avatar_changed"):
		_ss.notify_local_avatar_changed()
	_sync_from_settings()


func _on_ally_selected(index: int) -> void:
	if _syncing or _ss == null:
		return
	if _ss.has_method("set_avatar_ally_display_mode"):
		_ss.set_avatar_ally_display_mode(index)


func _on_enemy_toggled(pressed: bool) -> void:
	if _syncing or _ss == null:
		return
	if _ss.has_method("set_avatar_show_enemy"):
		_ss.set_avatar_show_enemy(pressed)


func _on_scale_changed(val: float) -> void:
	if _lbl_scale_val != null:
		_lbl_scale_val.text = "%.2fx" % val
	if _syncing or _ss == null:
		return
	if _ss.has_method("set_avatar_overhead_scale"):
		_ss.set_avatar_overhead_scale(val)


func _on_ball_scale_changed(val: float) -> void:
	if _lbl_ball_scale_val != null:
		_lbl_ball_scale_val.text = "%.2fx" % val
	if _syncing or _ss == null:
		return
	if _ss.has_method("set_ball_carrier_icon_scale"):
		_ss.set_ball_carrier_icon_scale(val)
