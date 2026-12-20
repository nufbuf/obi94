class_name AvatarCropDialog
extends CanvasLayer

## Модальное окно интерактивного кадрирования аватарки (перетаскивание + зум 1.0x..4.0x) в стилистике Acid Volt.

const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const I18nScript = preload("res://scripts/core/i18n.gd")

const GROUP_OPEN: StringName = &"avatar_crop_dialog_open"
const CANVAS_SIZE: int = 360
const CROP_BOX_RATIO: float = 0.72

signal crop_applied(crop_rect: Rect2i, src_image: Image)
signal crop_cancelled()


class _CropCanvas extends Control:
	var dialog: AvatarCropDialog = null
	var _dragging: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(CANVAS_SIZE, CANVAS_SIZE)
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_MOVE

	func _gui_input(event: InputEvent) -> void:
		if dialog == null:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE:
				_dragging = mb.pressed
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				dialog.zoom_by_factor(1.12, mb.position)
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				dialog.zoom_by_factor(1.0 / 1.12, mb.position)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			var mm := event as InputEventMouseMotion
			dialog.pan_by_pixels(mm.relative)
			accept_event()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 1.0 or h <= 1.0:
			return
		var box_rect: Rect2 = dialog.get_canvas_crop_box(size) if dialog != null else Rect2(Vector2.ZERO, size)

		# Шахматный фон для наглядности прозрачных PNG
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.07, 0.08, 1.0))
		const CELL: float = 16.0
		var cols: int = ceili(box_rect.size.x / CELL)
		var rows: int = ceili(box_rect.size.y / CELL)
		for ry: int in range(rows):
			for rx: int in range(cols):
				if ((rx + ry) & 1) == 0:
					var cell_pos := box_rect.position + Vector2(float(rx) * CELL, float(ry) * CELL)
					var cell_sz := Vector2(
						minf(CELL, box_rect.end.x - cell_pos.x),
						minf(CELL, box_rect.end.y - cell_pos.y)
					)
					if cell_sz.x > 0.0 and cell_sz.y > 0.0:
						draw_rect(Rect2(cell_pos, cell_sz), Color(0.11, 0.12, 0.14, 1.0))

		if dialog != null and dialog._preview_tex != null:
			var img_rect: Rect2 = dialog.get_canvas_image_rect(size)
			if img_rect.size.x > 0.0 and img_rect.size.y > 0.0:
				draw_texture_rect(dialog._preview_tex, img_rect, false)

		# Затемнение областей за пределами квадратной рамки обрезки
		var dim_col := Color(0.02, 0.03, 0.04, 0.72)
		if box_rect.position.y > 0.0:
			draw_rect(Rect2(0.0, 0.0, w, box_rect.position.y), dim_col)
		if box_rect.end.y < h:
			draw_rect(Rect2(0.0, box_rect.end.y, w, h - box_rect.end.y), dim_col)
		if box_rect.position.x > 0.0:
			draw_rect(Rect2(0.0, box_rect.position.y, box_rect.position.x, box_rect.size.y), dim_col)
		if box_rect.end.x < w:
			draw_rect(Rect2(box_rect.end.x, box_rect.position.y, w - box_rect.end.x, box_rect.size.y), dim_col)

		# Направляющие третей внутри рамки
		var grid_col := Color(1.0, 1.0, 1.0, 0.16)
		for i: int in [1, 2]:
			var gx: float = box_rect.position.x + box_rect.size.x * (float(i) / 3.0)
			var gy: float = box_rect.position.y + box_rect.size.y * (float(i) / 3.0)
			draw_line(Vector2(gx, box_rect.position.y), Vector2(gx, box_rect.end.y), grid_col, 1.0)
			draw_line(Vector2(box_rect.position.x, gy), Vector2(box_rect.end.x, gy), grid_col, 1.0)

		# Рамка обрезки Acid Volt и угловые скобы
		draw_rect(box_rect, UI.ACCENT_PRIMARY, false, 2.0)
		const BR: float = 14.0
		var p0 := box_rect.position
		var p1 := box_rect.end
		draw_line(p0, p0 + Vector2(BR, 0.0), UI.ACCENT_PRIMARY, 3.0)
		draw_line(p0, p0 + Vector2(0.0, BR), UI.ACCENT_PRIMARY, 3.0)
		draw_line(Vector2(p1.x, p0.y), Vector2(p1.x - BR, p0.y), UI.ACCENT_PRIMARY, 3.0)
		draw_line(Vector2(p1.x, p0.y), Vector2(p1.x, p0.y + BR), UI.ACCENT_PRIMARY, 3.0)
		draw_line(Vector2(p0.x, p1.y), Vector2(p0.x + BR, p1.y), UI.ACCENT_PRIMARY, 3.0)
		draw_line(Vector2(p0.x, p1.y), Vector2(p0.x, p1.y - BR), UI.ACCENT_PRIMARY, 3.0)
		draw_line(p1, p1 - Vector2(BR, 0.0), UI.ACCENT_PRIMARY, 3.0)
		draw_line(p1, p1 - Vector2(0.0, BR), UI.ACCENT_PRIMARY, 3.0)


class _MiniCropPreview extends Control:
	var dialog: AvatarCropDialog = null

	func _init() -> void:
		custom_minimum_size = Vector2(96, 96)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.11, 1.0))
		if dialog != null and dialog._preview_tex != null:
			var r: Rect2i = dialog.get_crop_rect()
			if r.size.x > 0 and r.size.y > 0:
				var inner := Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0))
				draw_texture_rect_region(dialog._preview_tex, inner, Rect2(r))
		draw_rect(Rect2(Vector2.ZERO, size), UI.ACCENT_PRIMARY, false, 2.0)


var _src_image: Image = null
var _img_size: Vector2i = Vector2i.ZERO
var _preview_tex: ImageTexture = null
var _zoom: float = 1.0
var _center_uv: Vector2 = Vector2(0.5, 0.5)
var _is_open: bool = false
var _syncing_ui: bool = false
var _tween: Tween = null

var _root: Control = null
var _panel: PanelContainer = null
var _canvas: _CropCanvas = null
var _mini_preview: _MiniCropPreview = null
var _sl_zoom: HSlider = null
var _lbl_zoom: Label = null
var _lbl_info: Label = null
var _btn_reset: Button = null
var _btn_cancel: Button = null
var _btn_apply: Button = null


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_build_ui()


func _exit_tree() -> void:
	if is_in_group(GROUP_OPEN):
		remove_from_group(GROUP_OPEN)


func _build_ui() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.OVERLAY_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"PanelWindow"
	_panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(_panel)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 14)
	_panel.add_child(main_vb)

	# Шапка окна
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	main_vb.add_child(hdr)

	var title := Label.new()
	title.text = I18nScript.t("CROP AVATAR")
	title.theme_type_variation = &"LabelSection"
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var btn_x := Button.new()
	btn_x.text = "✕"
	btn_x.theme_type_variation = &"ButtonIcon"
	btn_x.custom_minimum_size = Vector2(40, 40)
	btn_x.pressed.connect(cancel_crop)
	hdr.add_child(btn_x)

	# Основная рабочая область: слева канвас обрезки, справа превью и зум
	var body_hb := HBoxContainer.new()
	body_hb.add_theme_constant_override("separation", 18)
	main_vb.add_child(body_hb)

	var canvas_frame := PanelContainer.new()
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.05, 0.06, 0.07, 1.0)
	frame_sb.border_color = UI.BORDER_DEFAULT
	frame_sb.set_border_width_all(1)
	frame_sb.set_content_margin_all(2)
	canvas_frame.add_theme_stylebox_override("panel", frame_sb)
	body_hb.add_child(canvas_frame)

	_canvas = _CropCanvas.new()
	_canvas.dialog = self
	canvas_frame.add_child(_canvas)

	var side_vb := VBoxContainer.new()
	side_vb.custom_minimum_size = Vector2(220, 0)
	side_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_vb.add_theme_constant_override("separation", 10)
	body_hb.add_child(side_vb)

	var prev_title := Label.new()
	prev_title.text = I18nScript.t("PREVIEW")
	prev_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prev_title.add_theme_font_size_override("font_size", 13)
	prev_title.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	side_vb.add_child(prev_title)

	_mini_preview = _MiniCropPreview.new()
	_mini_preview.dialog = self
	side_vb.add_child(_mini_preview)

	_lbl_info = Label.new()
	_lbl_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_info.add_theme_font_size_override("font_size", 12)
	_lbl_info.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	side_vb.add_child(_lbl_info)

	side_vb.add_child(HSeparator.new())

	var zoom_hdr := HBoxContainer.new()
	side_vb.add_child(zoom_hdr)

	var zoom_title := Label.new()
	zoom_title.text = I18nScript.t("Zoom:")
	zoom_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_hdr.add_child(zoom_title)

	_lbl_zoom = Label.new()
	_lbl_zoom.text = "1.00x"
	_lbl_zoom.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	zoom_hdr.add_child(_lbl_zoom)

	_sl_zoom = HSlider.new()
	_sl_zoom.min_value = AvatarServiceScript.CROP_MIN_ZOOM
	_sl_zoom.max_value = AvatarServiceScript.CROP_MAX_ZOOM
	_sl_zoom.step = 0.05
	_sl_zoom.value = 1.0
	_sl_zoom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sl_zoom.value_changed.connect(_on_zoom_slider_changed)
	side_vb.add_child(_sl_zoom)

	var hint := Label.new()
	hint.text = I18nScript.t("LMB + drag — pan image\nMouse wheel / slider — zoom")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	side_vb.add_child(hint)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vb.add_child(spacer)

	_btn_reset = Button.new()
	_btn_reset.text = I18nScript.t("RESET VIEW")
	_btn_reset.theme_type_variation = &"ButtonSecondary"
	_btn_reset.custom_minimum_size = Vector2(0, 38)
	_btn_reset.pressed.connect(reset_view)
	side_vb.add_child(_btn_reset)

	# Нижние кнопки действий
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	main_vb.add_child(footer)

	_btn_cancel = Button.new()
	_btn_cancel.text = I18nScript.t("CANCEL")
	_btn_cancel.theme_type_variation = &"ButtonSecondary"
	_btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_cancel.custom_minimum_size = Vector2(180, 44)
	_btn_cancel.pressed.connect(cancel_crop)
	footer.add_child(_btn_cancel)

	_btn_apply = Button.new()
	_btn_apply.text = I18nScript.t("APPLY")
	_btn_apply.theme_type_variation = &"ButtonPrimary"
	_btn_apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_apply.custom_minimum_size = Vector2(220, 44)
	_btn_apply.pressed.connect(apply_crop)
	footer.add_child(_btn_apply)


func open_for_image(src_img: Image, initial_zoom: float = 1.0, initial_center_uv: Vector2 = Vector2(0.5, 0.5)) -> void:
	if src_img == null or src_img.is_empty():
		return
	if _root == null:
		_build_ui()
	_src_image = src_img
	_img_size = Vector2i(src_img.get_width(), src_img.get_height())
	_preview_tex = ImageTexture.create_from_image(src_img)
	set_crop_view(initial_zoom, initial_center_uv)

	_is_open = true
	if not is_in_group(GROUP_OPEN):
		add_to_group(GROUP_OPEN)
	visible = true

	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _root != null and _panel != null:
		_root.modulate.a = 0.0
		_panel.pivot_offset = _panel.size * 0.5
		_panel.scale = Vector2(0.96, 0.96)
		_tween = create_tween()
		_tween.set_parallel(true)
		_tween.set_ease(Tween.EASE_OUT)
		_tween.set_trans(Tween.TRANS_QUAD)
		_tween.tween_property(_root, "modulate:a", 1.0, UI.ANIM_OPEN)
		_tween.tween_property(_panel, "scale", Vector2.ONE, UI.ANIM_OPEN)
	if _btn_apply != null:
		_btn_apply.grab_focus()


func is_dialog_open() -> bool:
	return _is_open and visible


func close_dialog() -> void:
	_is_open = false
	if is_in_group(GROUP_OPEN):
		remove_from_group(GROUP_OPEN)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	visible = false


func set_crop_view(zoom: float, center_uv: Vector2) -> void:
	_zoom = clampf(zoom, AvatarServiceScript.CROP_MIN_ZOOM, AvatarServiceScript.CROP_MAX_ZOOM)
	_center_uv = AvatarServiceScript.clamp_crop_center_uv(_img_size, _zoom, center_uv)
	_refresh_view_ui()


func reset_view() -> void:
	set_crop_view(AvatarServiceScript.CROP_MIN_ZOOM, Vector2(0.5, 0.5))


func get_zoom() -> float:
	return _zoom


func get_center_uv() -> Vector2:
	return _center_uv


func get_crop_rect() -> Rect2i:
	return AvatarServiceScript.compute_crop_rect(_img_size, _zoom, _center_uv)


func get_canvas_crop_box(canvas_sz: Vector2) -> Rect2:
	var box_side: float = roundf(minf(canvas_sz.x, canvas_sz.y) * CROP_BOX_RATIO)
	var box_pos: Vector2 = (canvas_sz - Vector2(box_side, box_side)) * 0.5
	return Rect2(box_pos, Vector2(box_side, box_side))


func _get_ui_scale(canvas_sz: Vector2) -> float:
	if _img_size.x <= 0 or _img_size.y <= 0:
		return 1.0
	var box_side: float = get_canvas_crop_box(canvas_sz).size.x
	var min_side: float = float(mini(_img_size.x, _img_size.y))
	return (box_side * _zoom) / maxf(1.0, min_side)


func get_canvas_image_rect(canvas_sz: Vector2) -> Rect2:
	if _img_size.x <= 0 or _img_size.y <= 0:
		return Rect2()
	var ui_scale: float = _get_ui_scale(canvas_sz)
	var box_center: Vector2 = canvas_sz * 0.5
	var src_center := Vector2(_center_uv.x * float(_img_size.x), _center_uv.y * float(_img_size.y))
	var top_left: Vector2 = box_center - src_center * ui_scale
	var draw_sz := Vector2(float(_img_size.x), float(_img_size.y)) * ui_scale
	return Rect2(top_left, draw_sz)


func pan_by_pixels(delta_px: Vector2) -> void:
	if _img_size.x <= 0 or _img_size.y <= 0:
		return
	var canvas_sz: Vector2 = _canvas.size if (_canvas != null and _canvas.size.x > 1.0) else Vector2(CANVAS_SIZE, CANVAS_SIZE)
	var ui_scale: float = _get_ui_scale(canvas_sz)
	if ui_scale <= 0.0:
		return
	var next_uv := Vector2(
		_center_uv.x - delta_px.x / (float(_img_size.x) * ui_scale),
		_center_uv.y - delta_px.y / (float(_img_size.y) * ui_scale)
	)
	_center_uv = AvatarServiceScript.clamp_crop_center_uv(_img_size, _zoom, next_uv)
	_refresh_view_ui()


func zoom_by_factor(factor: float, focal_canvas_pos: Vector2 = Vector2(-1.0, -1.0)) -> void:
	if _img_size.x <= 0 or _img_size.y <= 0:
		return
	var canvas_sz: Vector2 = _canvas.size if (_canvas != null and _canvas.size.x > 1.0) else Vector2(CANVAS_SIZE, CANVAS_SIZE)
	var old_scale: float = _get_ui_scale(canvas_sz)
	var new_zoom: float = clampf(_zoom * factor, AvatarServiceScript.CROP_MIN_ZOOM, AvatarServiceScript.CROP_MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom):
		return

	var next_uv: Vector2 = _center_uv
	if focal_canvas_pos.x >= 0.0 and focal_canvas_pos.y >= 0.0 and old_scale > 0.0:
		var box_center: Vector2 = canvas_sz * 0.5
		var img_top_left: Vector2 = box_center - Vector2(_center_uv.x * float(_img_size.x), _center_uv.y * float(_img_size.y)) * old_scale
		var src_under_cursor: Vector2 = (focal_canvas_pos - img_top_left) / old_scale
		var box_side: float = get_canvas_crop_box(canvas_sz).size.x
		var min_side: float = float(mini(_img_size.x, _img_size.y))
		var new_scale: float = (box_side * new_zoom) / maxf(1.0, min_side)
		if new_scale > 0.0:
			var new_center_src: Vector2 = src_under_cursor + (box_center - focal_canvas_pos) / new_scale
			next_uv = Vector2(new_center_src.x / float(_img_size.x), new_center_src.y / float(_img_size.y))

	set_crop_view(new_zoom, next_uv)


func apply_crop() -> void:
	if not _is_open:
		return
	var rect: Rect2i = get_crop_rect()
	var img_ref: Image = _src_image
	close_dialog()
	crop_applied.emit(rect, img_ref)


func cancel_crop() -> void:
	if not _is_open:
		return
	close_dialog()
	crop_cancelled.emit()


func _on_zoom_slider_changed(val: float) -> void:
	if _syncing_ui:
		return
	set_crop_view(val, _center_uv)


func _refresh_view_ui() -> void:
	_syncing_ui = true
	if _sl_zoom != null:
		_sl_zoom.set_value_no_signal(_zoom)
	if _lbl_zoom != null:
		_lbl_zoom.text = "%.2fx" % _zoom
	if _lbl_info != null and _img_size.x > 0 and _img_size.y > 0:
		var r: Rect2i = get_crop_rect()
		_lbl_info.text = I18nScript.t("Source: %d×%d px\nCrop: %d×%d px") % [_img_size.x, _img_size.y, r.size.x, r.size.y]
	if _canvas != null:
		_canvas.queue_redraw()
	if _mini_preview != null:
		_mini_preview.queue_redraw()
	_syncing_ui = false


func _input(event: InputEvent) -> void:
	if not is_dialog_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			cancel_crop()
		elif ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			var focused: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			if focused != _btn_cancel and focused != _btn_reset:
				get_viewport().set_input_as_handled()
				apply_crop()
