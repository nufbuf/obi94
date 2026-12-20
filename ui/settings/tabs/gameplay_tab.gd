extends RefCounted
## Раздел настроек «Игра и профиль» (ник/аватар, повторы, визуал арены и зоны, карта мира, тренировка).

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const AvatarSettingsPanelScript = preload("res://scripts/ui/avatar_settings_panel.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")


static func build(screen: Control, ss: Node) -> void:
	var scroll_parts: Array = screen._make_scroll_page()
	var page := scroll_parts[0] as ScrollContainer
	var vb := scroll_parts[1] as VBoxContainer
	screen._register_page("gameplay", page)

	# 1. Профиль (ник + аватар)
	var prof_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Pilot Profile"))
	var grid_prof: GridContainer = screen._make_grid()
	prof_vb.add_child(grid_prof)

	screen._nick_row_lbl = screen._add_row_label(grid_prof, I18nScript.t("Player Nickname:"), I18nScript.t("Display callsign in lobby and matches (editable in the main menu)."))
	screen._nick_row_cell = screen._nick_row_lbl.get_parent() as Control
	screen._nick_input = LineEdit.new()
	screen._nick_input.name = "NickInput"
	screen._nick_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen._nick_input.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	screen._nick_input.max_length = 16
	screen._nick_input.placeholder_text = I18nScript.t("Pilot")
	if ss != null:
		screen._nick_input.text = ss.player_name
	screen._nick_input.text_changed.connect(func(t: String) -> void:
		var cleaned: String = t.strip_edges()
		var cur_ss: Node = screen._get_settings_service()
		if cleaned.is_empty() or cur_ss == null:
			return
		cur_ss.player_name = cleaned
		cur_ss.save_settings()
		var nm_n: Node = screen.get_node_or_null("/root/NetworkManager") if screen.is_inside_tree() else null
		if nm_n != null:
			nm_n.my_player_name = cleaned
	)
	grid_prof.add_child(screen._nick_input)
	screen._register_search("player_nick", "gameplay", I18nScript.t("Player Nickname"), PackedStringArray(["ник", "nick", "nickname", "имя", "name", "позывной", "callsign", "профиль", "profile"]), screen._nick_input, -1, [0])

	var avatar_panel := AvatarSettingsPanelScript.new()
	prof_vb.add_child(avatar_panel)
	screen._register_search("avatar", "gameplay", I18nScript.t("Pilot avatar & emblem"), PackedStringArray(["аватар", "avatar", "иконка", "icon", "эмблема", "emblem", "профиль", "profile"]), avatar_panel)

	# 2. Повторы и 6 фильтров автозаписи
	var demo_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Replay Recording"))
	var grid_demo: GridContainer = screen._make_grid()
	demo_vb.add_child(grid_demo)

	screen._add_row_label(grid_demo, I18nScript.t("Auto-record Replays:"), I18nScript.t("Automatically saves replays of finished matches and test flights."))
	var chk_demo := CheckBox.new()
	chk_demo.text = " " + I18nScript.t("Automatically save match replays")
	chk_demo.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_demo.button_pressed = ss.demos_enabled
	grid_demo.add_child(chk_demo)
	screen._register_search("demos_enabled", "gameplay", I18nScript.t("Replay Recording (Demos)"), PackedStringArray(["повтор", "replay", "демка", "demo", "реплей", "запись", "record"]), chk_demo)

	screen._add_row_label(grid_demo, I18nScript.t("Replay Filters:"), I18nScript.t("Choose which game modes auto-record replays."))
	var demo_filters_vb := VBoxContainer.new()
	demo_filters_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	demo_filters_vb.add_theme_constant_override("separation", 6)
	grid_demo.add_child(demo_filters_vb)

	var demo_filter_specs: Array[Array] = [
		["demo_rec_football_solo", "Football (solo)"],
		["demo_rec_football_net", "Football (online)"],
		["demo_rec_duel_solo", "Duel (solo)"],
		["demo_rec_duel_net", "Duel (online)"],
		["demo_rec_freeze_solo", "Freeze Tag (solo)"],
		["demo_rec_freeze_net", "Freeze Tag (online)"],
		["demo_rec_workshop_flight", "Workshop flight"],
		["demo_rec_editor_test", "Map editor test"],
	]
	var demo_filter_chks: Array[Dictionary] = []
	for spec: Array in demo_filter_specs:
		var prop_name: String = str(spec[0])
		var f_chk := CheckBox.new()
		f_chk.text = " " + I18nScript.t(str(spec[1]))
		if ss != null:
			f_chk.button_pressed = bool(ss.get(prop_name))
			f_chk.disabled = not ss.demos_enabled
		f_chk.toggled.connect(func(val: bool) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null:
				if cur_ss.has_method("set_demo_record_flag"):
					cur_ss.set_demo_record_flag(prop_name, val)
				else:
					cur_ss.set(prop_name, val)
					cur_ss.save_settings()
		)
		demo_filters_vb.add_child(f_chk)
		demo_filter_chks.append({"prop": prop_name, "chk": f_chk})

	chk_demo.toggled.connect(func(val: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			if cur_ss.has_method("set_demo_record_flag"):
				cur_ss.set_demo_record_flag("demos_enabled", val)
			else:
				cur_ss.demos_enabled = val
				cur_ss.save_settings()
		for item: Dictionary in demo_filter_chks:
			var f_chk := item["chk"] as CheckBox
			if is_instance_valid(f_chk):
				f_chk.disabled = not val
	)
	var sync_demo_ui := func() -> void:
		if not is_instance_valid(chk_demo):
			return
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		chk_demo.set_pressed_no_signal(cur_ss.demos_enabled)
		for item: Dictionary in demo_filter_chks:
			var f_chk := item["chk"] as CheckBox
			if is_instance_valid(f_chk):
				f_chk.set_pressed_no_signal(bool(cur_ss.get(str(item["prop"]))))
				f_chk.disabled = not cur_ss.demos_enabled
	if ss != null and ss.has_signal("demo_record_settings_changed"):
		if not ss.demo_record_settings_changed.is_connected(sync_demo_ui):
			ss.demo_record_settings_changed.connect(sync_demo_ui)
		chk_demo.tree_exited.connect(func() -> void:
			if is_instance_valid(ss) and ss.demo_record_settings_changed.is_connected(sync_demo_ui):
				ss.demo_record_settings_changed.disconnect(sync_demo_ui)
		)
	screen._register_search("demo_filters", "gameplay", I18nScript.t("Replay auto-record filters"), PackedStringArray(["фильтры", "filters", "повторы", "replays", "заморозка", "freeze", "мастерская", "workshop", "редактор", "editor"]), demo_filters_vb)

	# 3. Визуал арены / хитбоксы / зона (единый стиль Acid Volt с (i))
	var arena_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Arena, Hitboxes & Zone"))
	var grid_arena: GridContainer = screen._make_grid()
	arena_vb.add_child(grid_arena)

	screen._add_row_label(grid_arena, I18nScript.t("Drone Collision:"), I18nScript.t("Shows the physical collision hull of other drones and bots."))
	var chk_col := CheckBox.new()
	chk_col.text = " " + I18nScript.t("Show drone collision")
	chk_col.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_col.button_pressed = bool(ss.show_drone_collision) if (ss != null and "show_drone_collision" in ss) else false
	chk_col.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_show_drone_collision"):
			cur_ss.set_show_drone_collision(v)
	)
	grid_arena.add_child(chk_col)

	screen._add_row_label(grid_arena, I18nScript.t("Touch Hitbox:"), I18nScript.t("Displays the tag/touch sphere around drones in Duel and Freeze Tag."))
	var chk_hb := CheckBox.new()
	chk_hb.text = " " + I18nScript.t("Show touch hitbox")
	chk_hb.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_hb.button_pressed = bool(ss.show_drone_hitbox) if (ss != null and "show_drone_hitbox" in ss) else false
	chk_hb.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_show_drone_hitbox"):
			cur_ss.set_show_drone_hitbox(v)
	)
	grid_arena.add_child(chk_hb)
	screen._register_search("hitbox", "gameplay", I18nScript.t("Drone hitbox & collision"), PackedStringArray(["хитбокс", "hitbox", "коллизия", "collision", "касание", "touch"]), chk_hb)

	screen._add_row_label(grid_arena, I18nScript.t("Hitbox Color:"), I18nScript.t("Color of the touch hitbox sphere for practice visibility."))
	var hb_color_btn := ColorPickerButton.new()
	hb_color_btn.edit_alpha = false
	hb_color_btn.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	hb_color_btn.color = ss.drone_hitbox_color if (ss != null and "drone_hitbox_color" in ss) else SettingsServiceScript.DRONE_HITBOX_COLOR_DEFAULT
	hb_color_btn.color_changed.connect(func(col: Color) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_drone_hitbox_color"):
			cur_ss.set_drone_hitbox_color(col)
	)
	grid_arena.add_child(hb_color_btn)

	screen._add_row_label(grid_arena, I18nScript.t("Rescue Rings (Freeze Tag):"), I18nScript.t("Thin rings around frozen allies' ice spheres showing the rescue radius."))
	var chk_rings := CheckBox.new()
	chk_rings.text = " " + I18nScript.t("Show rings around ice spheres")
	chk_rings.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_rings.button_pressed = bool(ss.freeze_show_rescue_rings) if (ss != null and "freeze_show_rescue_rings" in ss) else true
	chk_rings.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_freeze_show_rescue_rings"):
			cur_ss.set_freeze_show_rescue_rings(v)
	)
	grid_arena.add_child(chk_rings)
	screen._register_search("freeze_rings", "gameplay", I18nScript.t("Rescue Rings (Freeze Tag)"), PackedStringArray(["кольца", "rings", "заморозка", "freeze", "сферы", "spheres", "спасение", "rescue"]), chk_rings)

	screen._add_row_label(grid_arena, I18nScript.t("Zone Color:"), I18nScript.t("Color of the arena forcefield border and duel zone."))
	var z_color_btn := ColorPickerButton.new()
	z_color_btn.edit_alpha = false
	z_color_btn.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	z_color_btn.color = ss.zone_color if (ss != null and "zone_color" in ss) else SettingsServiceScript.ZONE_COLOR_DEFAULT
	z_color_btn.color_changed.connect(func(col: Color) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_zone_color"):
			cur_ss.set_zone_color(col)
	)
	grid_arena.add_child(z_color_btn)

	var init_alpha: float = float(ss.zone_alpha) if (ss != null and "zone_alpha" in ss) else SettingsServiceScript.ZONE_ALPHA_DEFAULT
	var z_alpha_row: Dictionary = screen._add_slider_to_grid(
		grid_arena,
		I18nScript.t("Zone Opacity:"),
		15.0, 100.0, 1.0,
		roundf(clampf(init_alpha, SettingsServiceScript.ZONE_ALPHA_MIN, 1.0) * 100.0),
		func(v: float) -> String: return "%d%%" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null and cur_ss.has_method("set_zone_alpha"):
				cur_ss.set_zone_alpha(v / 100.0),
		I18nScript.t("Density of the zone border glow (minimum 15% so the border stays visible).")
	)
	var z_dist_row: Dictionary = screen._add_slider_to_grid(
		grid_arena,
		I18nScript.t("Zone Distance:"),
		0.0, 150.0, 5.0,
		float(ss.zone_vis_distance) if (ss != null and "zone_vis_distance" in ss) else 0.0,
		func(v: float) -> String: return I18nScript.t("Map default") if v <= 0.01 else I18nScript.t("%d m") % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null and cur_ss.has_method("set_zone_vis_distance"):
				cur_ss.set_zone_vis_distance(v),
		I18nScript.t("Distance at which the zone border appears (0 = map default).")
	)
	screen._register_search("zone_visual", "gameplay", I18nScript.t("Zone (color, opacity, distance)"), PackedStringArray(["зона", "zone", "граница", "border", "арена", "arena", "прозрачность", "opacity"]), z_color_btn)

	screen._add_row_label(grid_arena, I18nScript.t("Zone Always Visible:"), I18nScript.t("Keeps a subtle border outline visible even far from the arena edge."))
	var chk_z_always := CheckBox.new()
	chk_z_always.text = " " + I18nScript.t("Subtle outline at distance")
	chk_z_always.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	chk_z_always.button_pressed = bool(ss.zone_always_visible) if (ss != null and "zone_always_visible" in ss) else false
	chk_z_always.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_zone_always_visible"):
			cur_ss.set_zone_always_visible(v)
	)
	grid_arena.add_child(chk_z_always)

	# 4. Блок Карты мира (только MAIN_MENU) + крупное превью по отзыву Этапа 3
	var wm_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("World Map (Main Menu)"))
	screen._world_map_section = wm_vb.get_parent() as Control
	var grid_wm: GridContainer = screen._make_grid()
	wm_vb.add_child(grid_wm)

	screen._add_row_label(grid_wm, I18nScript.t("Privacy:"), I18nScript.t("Hides your online presence marker from other players on the world map."))
	var chk_wm_hide := CheckBox.new()
	chk_wm_hide.text = " " + I18nScript.t("Hide me on the world map")
	chk_wm_hide.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_wm_hide.button_pressed = ss.hide_on_world_map
	chk_wm_hide.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.set_hide_on_world_map(v)
	)
	grid_wm.add_child(chk_wm_hide)

	var init_out: float = float(ss.world_map_outline_brightness) if ss != null else 1.0
	var init_land: float = float(ss.world_map_land_brightness) if ss != null else 1.0
	var wm_out_row: Dictionary = {}
	var wm_land_row: Dictionary = {}
	var wm_both_row: Dictionary = {}

	wm_out_row = screen._add_slider_to_grid(
		grid_wm, I18nScript.t("Map Outlines:"), 0.0, 2.5, 0.05, init_out,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			var sl_l := wm_land_row["slider"] as HSlider
			var avg: float = (v + sl_l.value) * 0.5
			(wm_both_row["slider"] as HSlider).set_value_no_signal(avg)
			(wm_both_row["label"] as Label).text = "%d%%" % int(round(avg * 100.0))
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null:
				cur_ss.set_world_map_outline_brightness(v, true)
	)
	wm_land_row = screen._add_slider_to_grid(
		grid_wm, I18nScript.t("Land Brightness:"), 0.0, 2.5, 0.05, init_land,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			var sl_o := wm_out_row["slider"] as HSlider
			var avg: float = (sl_o.value + v) * 0.5
			(wm_both_row["slider"] as HSlider).set_value_no_signal(avg)
			(wm_both_row["label"] as Label).text = "%d%%" % int(round(avg * 100.0))
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null:
				cur_ss.set_world_map_land_brightness(v, true)
	)
	wm_both_row = screen._add_slider_to_grid(
		grid_wm, I18nScript.t("Overall Map Brightness:"), 0.0, 2.5, 0.05, (init_out + init_land) * 0.5,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			var pct_t: String = "%d%%" % int(round(v * 100.0))
			(wm_out_row["slider"] as HSlider).set_value_no_signal(v)
			(wm_out_row["label"] as Label).text = pct_t
			(wm_land_row["slider"] as HSlider).set_value_no_signal(v)
			(wm_land_row["label"] as Label).text = pct_t
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss != null:
				cur_ss.set_world_map_brightness_both(v, v, true)
	)

	screen._add_row_label(grid_wm, I18nScript.t("Country Borders:"))
	var chk_borders := CheckButton.new()
	chk_borders.text = " " + I18nScript.t("Show country borders")
	chk_borders.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_borders.button_pressed = ss.world_map_show_borders
	chk_borders.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.set_world_map_show_borders(v)
	)
	grid_wm.add_child(chk_borders)

	var wm_pv_cap := Label.new()
	wm_pv_cap.text = I18nScript.t("WORLD MAP PREVIEW")
	wm_pv_cap.theme_type_variation = &"LabelCaption"
	wm_pv_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	wm_vb.add_child(wm_pv_cap)

	var wm_preview_panel := PanelContainer.new()
	wm_preview_panel.name = "WorldMapPreviewPanel"
	wm_preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wm_preview_panel.custom_minimum_size = Vector2(320.0, 320.0)
	var wm_prev_sb := ChamferStyleBox.new()
	wm_prev_sb.fill_color = UI.BG_MAIN
	wm_prev_sb.border_color = UI.BORDER_DEFAULT
	wm_prev_sb.border_width = 1.5
	wm_prev_sb.cut_size = UI.CUT_SM
	wm_prev_sb.corner_brackets = true
	wm_prev_sb.content_margin_left = 10.0
	wm_prev_sb.content_margin_right = 10.0
	wm_prev_sb.content_margin_top = 10.0
	wm_prev_sb.content_margin_bottom = 10.0
	wm_preview_panel.add_theme_stylebox_override("panel", wm_prev_sb)
	wm_vb.add_child(wm_preview_panel)

	var map_tex := TextureRect.new()
	map_tex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_tex.custom_minimum_size = Vector2(300.0, 300.0)
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm_preview_panel.add_child(map_tex)
	screen._map_preview_tex = map_tex
	screen._register_search("world_map", "gameplay", I18nScript.t("World Map (brightness & borders)"), PackedStringArray(["карта", "map", "мир", "world", "глобус", "globe", "страны", "countries", "онлайн", "online"]), chk_wm_hide, -1, [0])

	# 5. Блок Тренировки (только PAUSE_SOLO)
	var train_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Training (Solo Only)"))
	screen._training_section = train_vb.get_parent() as Control
	var train_warn := Label.new()
	train_warn.text = I18nScript.t("Works only in solo play. Automatically disabled in online matches.")
	train_warn.theme_type_variation = &"LabelCaption"
	train_warn.add_theme_color_override("font_color", UI.STATE_WARNING)
	train_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	train_vb.add_child(train_warn)

	var grid_train: GridContainer = screen._make_grid()
	train_vb.add_child(grid_train)
	screen._add_row_label(grid_train, I18nScript.t("Infinite HP:"), I18nScript.t("Disables collision and attack damage in solo mode or against bots."))
	var chk_inf_hp := CheckBox.new()
	chk_inf_hp.text = " " + I18nScript.t("Drone invulnerability")
	chk_inf_hp.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_inf_hp.button_pressed = ss.solo_infinite_hp
	chk_inf_hp.toggled.connect(func(v: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.solo_infinite_hp = v
			cur_ss.save_settings()
	)
	grid_train.add_child(chk_inf_hp)
	screen._register_search("training_hp", "gameplay", I18nScript.t("Training: Infinite HP"), PackedStringArray(["тренировка", "training", "hp", "здоровье", "health", "неуязвимость", "invulnerability"]), chk_inf_hp, -1, [1])

	screen._sync_callbacks.append(func() -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		screen._nick_input.text = cur_ss.player_name
		sync_demo_ui.call()
		if "show_drone_collision" in cur_ss:
			chk_col.set_pressed_no_signal(bool(cur_ss.show_drone_collision))
		if "show_drone_hitbox" in cur_ss:
			chk_hb.set_pressed_no_signal(bool(cur_ss.show_drone_hitbox))
		if "drone_hitbox_color" in cur_ss:
			hb_color_btn.color = cur_ss.drone_hitbox_color
		if "freeze_show_rescue_rings" in cur_ss:
			chk_rings.set_pressed_no_signal(bool(cur_ss.freeze_show_rescue_rings))
		if "zone_color" in cur_ss:
			z_color_btn.color = cur_ss.zone_color
		if "zone_alpha" in cur_ss:
			var z_pct: float = roundf(clampf(float(cur_ss.zone_alpha), SettingsServiceScript.ZONE_ALPHA_MIN, 1.0) * 100.0)
			(z_alpha_row["slider"] as HSlider).set_value_no_signal(z_pct)
			(z_alpha_row["label"] as Label).text = "%d%%" % int(round(z_pct))
		if "zone_vis_distance" in cur_ss:
			var z_d: float = float(cur_ss.zone_vis_distance)
			(z_dist_row["slider"] as HSlider).set_value_no_signal(z_d)
			(z_dist_row["label"] as Label).text = I18nScript.t("Map default") if z_d <= 0.01 else I18nScript.t("%d m") % int(round(z_d))
		if "zone_always_visible" in cur_ss:
			chk_z_always.set_pressed_no_signal(bool(cur_ss.zone_always_visible))
		chk_wm_hide.set_pressed_no_signal(cur_ss.hide_on_world_map)
		(wm_out_row["slider"] as HSlider).set_value_no_signal(cur_ss.world_map_outline_brightness)
		(wm_out_row["label"] as Label).text = "%d%%" % int(round(cur_ss.world_map_outline_brightness * 100.0))
		(wm_land_row["slider"] as HSlider).set_value_no_signal(cur_ss.world_map_land_brightness)
		(wm_land_row["label"] as Label).text = "%d%%" % int(round(cur_ss.world_map_land_brightness * 100.0))
		var avg_wm: float = (float(cur_ss.world_map_outline_brightness) + float(cur_ss.world_map_land_brightness)) * 0.5
		(wm_both_row["slider"] as HSlider).set_value_no_signal(avg_wm)
		(wm_both_row["label"] as Label).text = "%d%%" % int(round(avg_wm * 100.0))
		chk_borders.set_pressed_no_signal(cur_ss.world_map_show_borders)
		chk_inf_hp.set_pressed_no_signal(cur_ss.solo_infinite_hp)
	)
