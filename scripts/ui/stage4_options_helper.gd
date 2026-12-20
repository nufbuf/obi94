class_name Stage4OptionsHelper
extends RefCounted

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const SpawnPitchPreviewScript = preload("res://scripts/ui/spawn_pitch_preview.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")


static func populate_grid(
	grid: GridContainer,
	ss: Node,
	host_panel: Control,
	label_w: float = 170.0,
	ctrl_w: float = 340.0,
	row_h: float = 36.0
) -> void:
	var val_w: float = 112.0

	var make_label := func(txt: String) -> Label:
		var lbl := Label.new()
		lbl.text = txt
		lbl.custom_minimum_size = Vector2(label_w, row_h)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(lbl)
		return lbl

	# 1. Угол наклона при старте (O7)
	make_label.call(I18nScript.t("Spawn pitch:"))
	var pitch_box := HBoxContainer.new()
	pitch_box.custom_minimum_size = Vector2(ctrl_w, row_h)
	var pitch_slider := HSlider.new()
	pitch_slider.min_value = SettingsServiceScript.SPAWN_PITCH_MIN
	pitch_slider.max_value = SettingsServiceScript.SPAWN_PITCH_MAX
	pitch_slider.step = 1.0
	pitch_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pitch_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pitch_slider.value = float(ss.spawn_pitch_deg) if (ss and "spawn_pitch_deg" in ss) else SettingsServiceScript.SPAWN_PITCH_DEFAULT
	pitch_box.add_child(pitch_slider)
	var lbl_pitch_val := Label.new()
	lbl_pitch_val.custom_minimum_size = Vector2(48.0, 0.0)
	lbl_pitch_val.text = "%d°" % int(round(pitch_slider.value))
	lbl_pitch_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pitch_box.add_child(lbl_pitch_val)
	grid.add_child(pitch_box)

	# 1b. Миниатюра тестовой комнаты от 1-го лица для наглядного наклона при старте
	make_label.call(I18nScript.t("First-person view:"))
	var preview := SpawnPitchPreviewScript.new()
	preview.custom_minimum_size = Vector2(ctrl_w, 132.0)
	preview.bind_settings(ss)
	grid.add_child(preview)

	pitch_slider.value_changed.connect(func(val: float) -> void:
		lbl_pitch_val.text = "%d°" % int(round(val))
		var cur_tilt: float = float(ss.camera_angle) if (ss and "camera_angle" in ss) else 25.0
		var cur_fov: float = float(ss.fov_angle) if (ss and "fov_angle" in ss) else 90.0
		preview.set_angles(val, cur_tilt, cur_fov)
		if ss and ss.has_method("set_spawn_pitch_deg"):
			ss.set_spawn_pitch_deg(val)
	)

	# 2. Показ коллизии дронов (O6)
	make_label.call(I18nScript.t("Drone collision:"))
	var chk_col := CheckBox.new()
	chk_col.text = I18nScript.t(" Show drone collision")
	chk_col.custom_minimum_size = Vector2(ctrl_w, row_h)
	chk_col.button_pressed = bool(ss.show_drone_collision) if (ss and "show_drone_collision" in ss) else false
	chk_col.toggled.connect(func(pressed: bool) -> void:
		if ss and ss.has_method("set_show_drone_collision"):
			ss.set_show_drone_collision(pressed)
	)
	grid.add_child(chk_col)

	# 3. Показ хитбокса касания (O6)
	make_label.call(I18nScript.t("Touch hitbox:"))
	var chk_hb := CheckBox.new()
	chk_hb.text = I18nScript.t(" Show touch hitbox")
	chk_hb.custom_minimum_size = Vector2(ctrl_w, row_h)
	chk_hb.button_pressed = bool(ss.show_drone_hitbox) if (ss and "show_drone_hitbox" in ss) else false
	chk_hb.toggled.connect(func(pressed: bool) -> void:
		if ss and ss.has_method("set_show_drone_hitbox"):
			ss.set_show_drone_hitbox(pressed)
	)
	grid.add_child(chk_hb)

	# 3b. Цвет хитбокса касания
	make_label.call(I18nScript.t("Hitbox color:"))
	var hb_color_btn := ColorPickerButton.new()
	hb_color_btn.edit_alpha = false
	hb_color_btn.custom_minimum_size = Vector2(ctrl_w, row_h)
	hb_color_btn.color = ss.drone_hitbox_color if (ss and "drone_hitbox_color" in ss) else SettingsServiceScript.DRONE_HITBOX_COLOR_DEFAULT
	hb_color_btn.color_changed.connect(func(col: Color) -> void:
		if ss and ss.has_method("set_drone_hitbox_color"):
			ss.set_drone_hitbox_color(col)
	)
	grid.add_child(hb_color_btn)

	# 3c. Кольца вокруг ледяных сфер (Заморозка)
	make_label.call(I18nScript.t("Sphere rings:"))
	var chk_freeze_rings := CheckBox.new()
	chk_freeze_rings.text = I18nScript.t(" Show rings around ice spheres")
	chk_freeze_rings.custom_minimum_size = Vector2(ctrl_w, row_h)
	chk_freeze_rings.button_pressed = bool(ss.freeze_show_rescue_rings) if (ss and "freeze_show_rescue_rings" in ss) else true
	chk_freeze_rings.toggled.connect(func(pressed: bool) -> void:
		if ss and ss.has_method("set_freeze_show_rescue_rings"):
			ss.set_freeze_show_rescue_rings(pressed)
	)
	grid.add_child(chk_freeze_rings)

	# 4. Цвет зоны (O8)
	make_label.call(I18nScript.t("Zone color:"))
	var z_color_btn := ColorPickerButton.new()
	z_color_btn.edit_alpha = false
	z_color_btn.custom_minimum_size = Vector2(ctrl_w, row_h)
	z_color_btn.color = ss.zone_color if (ss and "zone_color" in ss) else SettingsServiceScript.ZONE_COLOR_DEFAULT
	z_color_btn.color_changed.connect(func(col: Color) -> void:
		if ss and ss.has_method("set_zone_color"):
			ss.set_zone_color(col)
	)
	grid.add_child(z_color_btn)

	# 5. Прозрачность зоны (O8, жёсткий минимум 15%)
	make_label.call(I18nScript.t("Zone opacity:"))
	var z_alpha_box := HBoxContainer.new()
	z_alpha_box.custom_minimum_size = Vector2(ctrl_w, row_h)
	var z_alpha_slider := HSlider.new()
	z_alpha_slider.min_value = 15.0
	z_alpha_slider.max_value = 100.0
	z_alpha_slider.step = 1.0
	z_alpha_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	z_alpha_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var init_alpha: float = float(ss.zone_alpha) if (ss and "zone_alpha" in ss) else SettingsServiceScript.ZONE_ALPHA_DEFAULT
	z_alpha_slider.value = roundf(clampf(init_alpha, SettingsServiceScript.ZONE_ALPHA_MIN, 1.0) * 100.0)
	z_alpha_box.add_child(z_alpha_slider)
	var lbl_z_alpha_val := Label.new()
	lbl_z_alpha_val.custom_minimum_size = Vector2(48.0, 0.0)
	lbl_z_alpha_val.text = "%d%%" % int(round(z_alpha_slider.value))
	lbl_z_alpha_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	z_alpha_box.add_child(lbl_z_alpha_val)
	z_alpha_slider.value_changed.connect(func(val: float) -> void:
		lbl_z_alpha_val.text = "%d%%" % int(round(val))
		if ss and ss.has_method("set_zone_alpha"):
			ss.set_zone_alpha(val / 100.0)
	)
	grid.add_child(z_alpha_box)

	# 6. Дальность видимости зоны (O8)
	make_label.call(I18nScript.t("Zone distance:"))
	var z_dist_box := HBoxContainer.new()
	z_dist_box.custom_minimum_size = Vector2(ctrl_w, row_h)
	var z_dist_slider := HSlider.new()
	z_dist_slider.min_value = 0.0
	z_dist_slider.max_value = 150.0
	z_dist_slider.step = 5.0
	z_dist_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	z_dist_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	z_dist_slider.value = float(ss.zone_vis_distance) if (ss and "zone_vis_distance" in ss) else 0.0
	z_dist_box.add_child(z_dist_slider)
	var lbl_z_dist_val := Label.new()
	lbl_z_dist_val.custom_minimum_size = Vector2(val_w, 0.0)
	lbl_z_dist_val.text = _format_zone_dist(z_dist_slider.value)
	lbl_z_dist_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	z_dist_box.add_child(lbl_z_dist_val)
	z_dist_slider.value_changed.connect(func(val: float) -> void:
		lbl_z_dist_val.text = _format_zone_dist(val)
		if ss and ss.has_method("set_zone_vis_distance"):
			ss.set_zone_vis_distance(val)
	)
	grid.add_child(z_dist_box)

	# 7. Зона всегда видна (O8)
	make_label.call(I18nScript.t("Zone always visible:"))
	var chk_z_always := CheckBox.new()
	chk_z_always.text = I18nScript.t(" Lightweight outline at distance")
	chk_z_always.custom_minimum_size = Vector2(ctrl_w, row_h)
	chk_z_always.button_pressed = bool(ss.zone_always_visible) if (ss and "zone_always_visible" in ss) else false
	chk_z_always.toggled.connect(func(pressed: bool) -> void:
		if ss and ss.has_method("set_zone_always_visible"):
			ss.set_zone_always_visible(pressed)
	)
	grid.add_child(chk_z_always)

	if host_panel != null:
		host_panel.visibility_changed.connect(func() -> void:
			if not host_panel.visible or ss == null:
				return
			if "spawn_pitch_deg" in ss:
				pitch_slider.set_value_no_signal(float(ss.spawn_pitch_deg))
				lbl_pitch_val.text = "%d°" % int(round(pitch_slider.value))
				preview.bind_settings(ss)
			if "show_drone_collision" in ss:
				chk_col.set_pressed_no_signal(bool(ss.show_drone_collision))
			if "show_drone_hitbox" in ss:
				chk_hb.set_pressed_no_signal(bool(ss.show_drone_hitbox))
			if "drone_hitbox_color" in ss:
				hb_color_btn.color = ss.drone_hitbox_color
			if "freeze_show_rescue_rings" in ss:
				chk_freeze_rings.set_pressed_no_signal(bool(ss.freeze_show_rescue_rings))
			if "zone_color" in ss:
				z_color_btn.color = ss.zone_color
			if "zone_alpha" in ss:
				var pct: float = roundf(clampf(float(ss.zone_alpha), SettingsServiceScript.ZONE_ALPHA_MIN, 1.0) * 100.0)
				z_alpha_slider.set_value_no_signal(pct)
				lbl_z_alpha_val.text = "%d%%" % int(round(pct))
			if "zone_vis_distance" in ss:
				z_dist_slider.set_value_no_signal(float(ss.zone_vis_distance))
				lbl_z_dist_val.text = _format_zone_dist(z_dist_slider.value)
			if "zone_always_visible" in ss:
				chk_z_always.set_pressed_no_signal(bool(ss.zone_always_visible))
		)


static func _format_zone_dist(val: float) -> String:
	return I18nScript.t("Map default") if val <= 0.01 else I18nScript.t("%d m") % int(round(val))
