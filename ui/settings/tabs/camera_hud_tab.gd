extends RefCounted
## Раздел настроек «Камера и HUD» (камера FPV, базовый HUD, Прицел, Редактор HUD).

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const SpawnPitchPreviewScript = preload("res://scripts/ui/spawn_pitch_preview.gd")
const CrosshairSettingsPanelScript = preload("res://scripts/ui/crosshair_settings_panel.gd")
const HudSettingsPanelScript = preload("res://ui/components/hud_settings_panel.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")


static func build(screen: Control, ss: Node) -> void:
	var cam_tabs := TabContainer.new()
	cam_tabs.name = "CameraHudSubTabs"
	screen._camera_tabs = cam_tabs
	screen._register_page("camera_hud", cam_tabs)

	var scroll_parts: Array = screen._make_scroll_page()
	var tab_cam := scroll_parts[0] as ScrollContainer
	tab_cam.name = I18nScript.t("Camera & HUD")
	var vb := scroll_parts[1] as VBoxContainer
	cam_tabs.add_child(tab_cam)

	var cam_card_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("FPV Camera"))
	var grid_cam: GridContainer = screen._make_grid()
	cam_card_vb.add_child(grid_cam)

	# Единственный HSlider 60..120 step 1 во всём SettingsScreen (контракт test_task_6_fov.gd и test_p6_settings_screen.gd)
	var fov_row: Dictionary = screen._add_slider_to_grid(
		grid_cam,
		I18nScript.t("Field of View (FOV):"),
		SettingsServiceScript.FOV_MIN,
		SettingsServiceScript.FOV_MAX,
		1.0,
		float(ss.fov_angle) if ss != null else 90.0,
		func(v: float) -> String: return "%d°" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null and cur_ss.has_method("set_fov"):
				cur_ss.set_fov(v)
			elif cur_ss != null:
				cur_ss.fov_angle = v
				cur_ss.save_settings(),
		I18nScript.t("FPV camera field of view (60–120°). Updates immediately in menu and pause.")
	)
	screen._register_search("fov", "camera_hud", I18nScript.t("Field of View (FOV)"), PackedStringArray(["fov", "угол", "обзор", "камера", "camera", "angle"]), fov_row["slider"] as Control, 0)

	var tilt_row: Dictionary = screen._add_slider_to_grid(
		grid_cam,
		I18nScript.t("Camera Tilt:"),
		0.0,
		65.0,
		1.0,
		float(ss.camera_angle) if ss != null else 25.0,
		func(v: float) -> String: return "%d°" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null and cur_ss.has_method("set_camera_angle"):
				cur_ss.set_camera_angle(v)
			elif cur_ss != null:
				cur_ss.camera_angle = v
				cur_ss.save_settings(),
		I18nScript.t("FPV camera angle relative to the drone frame (works in menu and pause).")
	)
	screen._register_search("camera_tilt", "camera_hud", I18nScript.t("Camera Tilt"), PackedStringArray(["tilt", "uptilt", "наклон", "камера", "camera", "угол", "angle"]), tilt_row["slider"] as Control, 0)

	screen._add_row_label(grid_cam, I18nScript.t("Lens:"), I18nScript.t("FPV lens optics: off, clean wide-angle, or vignette with chromatic aberration."))
	var opt_lens := OptionButton.new()
	opt_lens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_lens.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	for i in range(SettingsServiceScript.LENS_MODE_NAMES.size()):
		opt_lens.add_item(I18nScript.t(SettingsServiceScript.LENS_MODE_NAMES[i]), i)
	if ss != null:
		opt_lens.selected = clampi(int(ss.lens_mode), 0, SettingsServiceScript.LENS_MODE_NAMES.size() - 1)
	opt_lens.item_selected.connect(func(idx: int) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_lens_mode"):
			cur_ss.set_lens_mode(idx)
	)
	grid_cam.add_child(opt_lens)
	screen._register_search("lens_mode", "camera_hud", I18nScript.t("Lens"), PackedStringArray(["lens", "объектив", "виньетка", "vignette", "хроматика", "chromatic"]), opt_lens, 0)

	var lens_str_row: Dictionary = screen._add_slider_to_grid(
		grid_cam,
		I18nScript.t("Lens Strength:"),
		0.0,
		100.0,
		1.0,
		roundf(float(ss.lens_strength) * 100.0) if ss != null else roundf(SettingsServiceScript.LENS_STRENGTH_DEFAULT * 100.0),
		func(v: float) -> String: return "%d%%" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null and cur_ss.has_method("set_lens_strength"):
				cur_ss.set_lens_strength(v / 100.0),
		I18nScript.t("Intensity of lens distortion, vignette, and chromatic aberration (0–100%).")
	)
	screen._register_search("lens_strength", "camera_hud", I18nScript.t("Lens Strength"), PackedStringArray(["lens", "strength", "сила", "объектив"]), lens_str_row["slider"] as Control, 0)

	var pitch_preview := SpawnPitchPreviewScript.new()
	var spawn_pitch_row: Dictionary = screen._add_slider_to_grid(
		grid_cam,
		I18nScript.t("Spawn Pitch:"),
		SettingsServiceScript.SPAWN_PITCH_MIN,
		SettingsServiceScript.SPAWN_PITCH_MAX,
		1.0,
		float(ss.spawn_pitch_deg) if (ss != null and "spawn_pitch_deg" in ss) else SettingsServiceScript.SPAWN_PITCH_DEFAULT,
		func(v: float) -> String: return "%d°" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			var cur_tilt: float = float(cur_ss.camera_angle) if (cur_ss != null and "camera_angle" in cur_ss) else 25.0
			var cur_fov: float = float(cur_ss.fov_angle) if (cur_ss != null and "fov_angle" in cur_ss) else 90.0
			pitch_preview.set_angles(v, cur_tilt, cur_fov)
			if cur_ss != null and cur_ss.has_method("set_spawn_pitch_deg"):
				cur_ss.set_spawn_pitch_deg(v),
		I18nScript.t("Forward drone pitch on the spawn pad so you look at the horizon with high Tilt.")
	)
	screen._register_search("spawn_pitch", "camera_hud", I18nScript.t("Spawn Pitch"), PackedStringArray(["старт", "наклон", "spawn", "pitch"]), spawn_pitch_row["slider"] as Control, 0)

	screen._add_row_label(grid_cam, I18nScript.t("1st-Person View:"), I18nScript.t("Visual preview of the drone sightline on spawn including Tilt, body pitch, and FOV."))
	pitch_preview.custom_minimum_size = Vector2(320.0, 148.0)
	pitch_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pitch_preview.bind_settings(ss)
	grid_cam.add_child(pitch_preview)

	# Блок HUD
	var hud_card_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Flight Interface (HUD)"))
	var grid_hud: GridContainer = screen._make_grid()
	hud_card_vb.add_child(grid_hud)

	screen._add_row_label(grid_hud, I18nScript.t("HUD Frame:"), I18nScript.t("Decorative Acid Volt tech frame around screen edges in flight."))
	var chk_frame := CheckBox.new()
	chk_frame.text = " " + I18nScript.t("Show tech frame around screen edges")
	chk_frame.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_frame.button_pressed = ss.hud_frame_enabled if ss != null else true
	chk_frame.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.hud_frame_enabled = v
			cur_ss.save_settings()
			cur_ss.hud_visual_settings_changed.emit()
	)
	grid_hud.add_child(chk_frame)
	screen._register_search("hud_frame", "camera_hud", I18nScript.t("HUD Frame"), PackedStringArray(["рамка", "frame", "hud", "интерфейс", "interface"]), chk_frame, 0)

	screen._add_row_label(grid_hud, I18nScript.t("Goal Markers:"), I18nScript.t("Markers for allied and enemy goals visible through obstacles in Football."))
	var chk_gates := CheckBox.new()
	chk_gates.text = " " + I18nScript.t("Show goal markers")
	chk_gates.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_gates.button_pressed = ss.show_gate_markers if ss != null else true
	chk_gates.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.show_gate_markers = v
			cur_ss.save_settings()
	)
	grid_hud.add_child(chk_gates)
	screen._register_search("gate_markers", "camera_hud", I18nScript.t("Goal Markers"), PackedStringArray(["ворота", "goal", "метки", "markers", "футбол", "football"]), chk_gates, 0)

	screen._add_row_label(grid_hud, I18nScript.t("Ball Arrow:"), I18nScript.t("Points toward the ball near the crosshair when it is off-screen."))
	var chk_bda := CheckBox.new()
	chk_bda.text = " " + I18nScript.t("Ball direction arrow near crosshair")
	chk_bda.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_bda.button_pressed = ss.show_ball_dir_arrow if ss != null else true
	chk_bda.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.show_ball_dir_arrow = v
			cur_ss.save_settings()
	)
	grid_hud.add_child(chk_bda)
	screen._register_search("ball_arrow", "camera_hud", I18nScript.t("Ball Arrow"), PackedStringArray(["стрелка", "arrow", "мяч", "ball", "прицел", "crosshair"]), chk_bda, 0)

	screen._add_row_label(grid_hud, I18nScript.t("Chat:"))
	var chk_chat := CheckBox.new()
	chk_chat.text = " " + I18nScript.t("Show chat")
	chk_chat.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_chat.button_pressed = ss.chat_enabled if ss != null else true
	chk_chat.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.chat_enabled = v
			cur_ss.save_settings()
			cur_ss.chat_settings_changed.emit()
	)
	grid_hud.add_child(chk_chat)
	screen._register_search("chat_enabled", "camera_hud", I18nScript.t("Show chat"), PackedStringArray(["чат", "chat", "сообщения", "messages"]), chk_chat, 0)

	screen._add_row_label(grid_hud, I18nScript.t("HUD Sizes & Layout:"), I18nScript.t("Configure size, opacity, and position of chat, kill feed, HP, sticks, and minimap."))
	var btn_open_hud_editor := Button.new()
	btn_open_hud_editor.name = "OpenHudEditorButton"
	btn_open_hud_editor.text = I18nScript.t("Adjust sizes & positions → HUD Editor")
	btn_open_hud_editor.theme_type_variation = &"ButtonSecondary"
	btn_open_hud_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_open_hud_editor.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	btn_open_hud_editor.pressed.connect(func() -> void:
		cam_tabs.current_tab = 2
	)
	grid_hud.add_child(btn_open_hud_editor)

	screen._add_row_label(grid_hud, I18nScript.t("Stick Trail:"), I18nScript.t("Shows movement trails on the mini stick overlay at the bottom of the screen."))
	var chk_trail := CheckBox.new()
	chk_trail.text = " " + I18nScript.t("Stick motion trail")
	chk_trail.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_trail.button_pressed = ss.stick_trail_enabled if ss != null else true
	chk_trail.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.stick_trail_enabled = v
			cur_ss.save_settings()
			cur_ss.hud_visual_settings_changed.emit()
	)
	grid_hud.add_child(chk_trail)

	var trail_len_row: Dictionary = screen._add_slider_to_grid(
		grid_hud,
		I18nScript.t("Stick Trail Length:"),
		0.15, 2.0, 0.05,
		float(ss.stick_trail_length_sec) if ss != null else 0.6,
		func(v: float) -> String: return I18nScript.t("%.2f s") % v,
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null:
				cur_ss.stick_trail_length_sec = v
				cur_ss.save_settings()
				cur_ss.hud_visual_settings_changed.emit()
	)

	var rep_trans_row: Dictionary = screen._add_slider_to_grid(
		grid_hud,
		I18nScript.t("Replay Transparency:"),
		0.0, 100.0, 5.0,
		float(ss.replay_obstacle_transparency) if ss != null else 0.0,
		func(v: float) -> String: return "%d%%" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null:
				cur_ss.replay_obstacle_transparency = v
				cur_ss.save_settings()
				if cur_ss.has_signal("replay_transparency_changed"):
					cur_ss.replay_transparency_changed.emit(),
		I18nScript.t("Makes walls and blocks semi-transparent during replays so drones are easier to see.")
	)
	screen._register_search("replay_transparency", "camera_hud", I18nScript.t("Obstacle transparency in replays"), PackedStringArray(["прозрачность", "transparency", "повтор", "replay", "демка", "demo"]), rep_trans_row["slider"] as Control, 0)

	# Подвкладка 1: Прицел
	var tab_xh := CrosshairSettingsPanelScript.new()
	tab_xh.name = I18nScript.t("Crosshair")
	cam_tabs.add_child(tab_xh)
	screen._register_search("crosshair", "camera_hud", I18nScript.t("Crosshair settings"), PackedStringArray(["прицел", "crosshair", "перекрестие", "reticle"]), tab_xh, 1)
	if tab_xh.advanced_section != null:
		screen._register_search("crosshair_duel_ring", "camera_hud", I18nScript.t("Duel role ring (crosshair)"), PackedStringArray(["кольцо", "ring", "дуэль", "duel", "прицел", "crosshair", "роль", "role"]), tab_xh.advanced_section, 1, [], tab_xh.advanced_section)
		screen._register_search("crosshair_custom_markers", "camera_hud", I18nScript.t("Custom marker & crosshair images"), PackedStringArray(["метки", "markers", "мяч", "ball", "картинка", "image", "прицел", "crosshair"]), tab_xh.advanced_section, 1, [], tab_xh.advanced_section)

	# Подвкладка 2: Редактор HUD
	var tab_hud := HudSettingsPanelScript.new()
	tab_hud.name = I18nScript.t("HUD Editor")
	cam_tabs.add_child(tab_hud)
	tab_hud.sync_preview_mode_from_game()
	screen._register_search("hud_editor", "camera_hud", I18nScript.t("HUD Editor (element layout)"), PackedStringArray(["hud", "редактор", "editor", "позиции", "positions", "виджеты", "widgets", "размер", "size", "масштаб", "scale", "прозрачность", "opacity", "пресеты", "presets"]), tab_hud, 2)
	screen._register_search("hud_sizes", "camera_hud", I18nScript.t("Chat, kill feed & HP sizes"), PackedStringArray(["размер чата", "chat size", "чат", "chat", "размер", "size", "hp", "хп", "здоровье", "health", "килл-таб", "киллтаб", "killfeed", "пропеллер", "prop", "hud"]), tab_hud, 2)
	screen._register_search("minimap_settings", "camera_hud", I18nScript.t("Minimap (Freeze Tag)"), PackedStringArray(["миникарта", "minimap", "заморозка", "freeze", "карта", "map", "hud"]), tab_hud, 2)

	screen._sync_callbacks.append(func() -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		var fov_sl := fov_row["slider"] as HSlider
		fov_sl.set_value_no_signal(cur_ss.fov_angle)
		(fov_row["label"] as Label).text = "%d°" % int(round(fov_sl.value))
		var tilt_sl := tilt_row["slider"] as HSlider
		tilt_sl.set_value_no_signal(cur_ss.camera_angle)
		(tilt_row["label"] as Label).text = "%d°" % int(round(tilt_sl.value))
		opt_lens.selected = clampi(int(cur_ss.lens_mode), 0, SettingsServiceScript.LENS_MODE_NAMES.size() - 1)
		var lens_sl := lens_str_row["slider"] as HSlider
		lens_sl.set_value_no_signal(roundf(float(cur_ss.lens_strength) * 100.0))
		(lens_str_row["label"] as Label).text = "%d%%" % int(round(lens_sl.value))
		var pitch_sl := spawn_pitch_row["slider"] as HSlider
		if "spawn_pitch_deg" in cur_ss:
			pitch_sl.set_value_no_signal(float(cur_ss.spawn_pitch_deg))
			(spawn_pitch_row["label"] as Label).text = "%d°" % int(round(pitch_sl.value))
			pitch_preview.bind_settings(cur_ss)
		chk_frame.set_pressed_no_signal(cur_ss.hud_frame_enabled)
		chk_gates.set_pressed_no_signal(cur_ss.show_gate_markers)
		chk_bda.set_pressed_no_signal(cur_ss.show_ball_dir_arrow)
		chk_chat.set_pressed_no_signal(cur_ss.chat_enabled)
		chk_trail.set_pressed_no_signal(cur_ss.stick_trail_enabled)
		(trail_len_row["slider"] as HSlider).set_value_no_signal(cur_ss.stick_trail_length_sec)
		(trail_len_row["label"] as Label).text = I18nScript.t("%.2f s") % cur_ss.stick_trail_length_sec
		(rep_trans_row["slider"] as HSlider).set_value_no_signal(cur_ss.replay_obstacle_transparency)
		(rep_trans_row["label"] as Label).text = "%d%%" % int(round(cur_ss.replay_obstacle_transparency))
	)
