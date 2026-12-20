extends RefCounted
## Раздел настроек «Система и справка» (Логи, Базовый дрон GEPRC Mark5 6S, Справка по игре, Лимиты, Сброс).

const LogSettingsPanelScript = preload("res://scripts/ui/log_settings_panel.gd")
const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const I18nScript = preload("res://scripts/core/i18n.gd")
const DRONE_REF_TEXTURE_PATH := "res://ui/textures/drone_mark5_ref.png"


static func build(screen: Control, ss: Node) -> void:
	var page_vb := VBoxContainer.new()
	page_vb.name = "SystemPage"
	page_vb.add_theme_constant_override("separation", UI.SPACE_16)
	screen._register_page("system", page_vb)

	# Карточка выбора языка над вкладками SystemSubTabs (не сдвигает индексы 0..3)
	var lang_vb: VBoxContainer = screen._add_group_card(page_vb, I18nScript.t("Language"))
	lang_vb.name = "LanguageCard"
	var lang_grid: GridContainer = screen._make_grid()
	lang_vb.add_child(lang_grid)
	screen._add_row_label(
		lang_grid,
		I18nScript.t("Interface Language"),
		I18nScript.t("Switch interface language immediately without restarting the game.")
	)

	var opt_lang := OptionButton.new()
	opt_lang.name = "LanguageOptionButton"
	opt_lang.custom_minimum_size = Vector2(220.0, UI.MIN_CLICK_H)
	opt_lang.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	opt_lang.add_item("English", 0)
	opt_lang.set_item_metadata(0, "en")
	opt_lang.add_item("Русский", 1)
	opt_lang.set_item_metadata(1, "ru")

	var cur_lang: String = I18nScript.normalize_locale(
		str(ss.get("language")) if ss != null and ss.get("language") != null else TranslationServer.get_locale()
	)
	opt_lang.select(1 if cur_lang == "ru" else 0)
	opt_lang.item_selected.connect(func(idx: int) -> void:
		var code: String = str(opt_lang.get_item_metadata(idx))
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and cur_ss.has_method("set_language"):
			cur_ss.set_language(code)
		else:
			I18nScript.apply_locale(code)
	)
	lang_grid.add_child(opt_lang)

	screen._sync_callbacks.append(func() -> void:
		if not is_instance_valid(opt_lang):
			return
		var cur_ss: Node = screen._get_settings_service()
		var loc: String = I18nScript.normalize_locale(
			str(cur_ss.get("language")) if cur_ss != null and cur_ss.get("language") != null else TranslationServer.get_locale()
		)
		opt_lang.select(1 if loc == "ru" else 0)
	)

	screen._register_search(
		"language",
		"system",
		I18nScript.t("Interface Language"),
		PackedStringArray(["language", "locale", "english", "russian", "язык", "локализация", "английский", "русский"]),
		opt_lang,
		-1
	)

	var sys_tabs := TabContainer.new()
	sys_tabs.name = "SystemSubTabs"
	sys_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sys_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen._system_tabs = sys_tabs
	page_vb.add_child(sys_tabs)

	# 0. Логи и отладка
	var tab_logs := LogSettingsPanelScript.new()
	tab_logs.name = I18nScript.t("Logs & Debug")
	sys_tabs.add_child(tab_logs)
	screen._register_search("logs", "system", I18nScript.t("Logs & Debug"), PackedStringArray(["логи", "logs", "отладка", "debug", "log"]), tab_logs, 0)

	# 1. Базовый дрон (GEPRC Mark5 6S) со слотом под фото и таблицей характеристик
	var drone_scroll := _build_drone_specs_scroll(screen)
	sys_tabs.add_child(drone_scroll)

	# 2. Полная справка по игре (режимы, пульт/рейты, сеть/Radmin)
	var help_scroll := _build_full_help_scroll(screen)
	sys_tabs.add_child(help_scroll)

	# 3. Защитные лимиты (только MAIN_MENU)
	var limits_scroll := _build_limits_scroll(screen, ss)
	sys_tabs.add_child(limits_scroll)
	screen._register_search("limits", "system", I18nScript.t("Workshop & Replay Safety Limits"), PackedStringArray(["лимиты", "limits", "мастерская", "workshop", "карты", "maps", "повторы", "replays"]), limits_scroll, 3, [0])

	# Кнопка полного сброса настроек (только MAIN_MENU)
	var danger_bar := HBoxContainer.new()
	danger_bar.alignment = BoxContainer.ALIGNMENT_END
	page_vb.add_child(danger_bar)

	var btn_reset := MenuButtonScene.instantiate() as AcidMenuButton
	btn_reset.name = "BtnResetAllSettings"
	btn_reset.text = I18nScript.t("RESET ALL SETTINGS")
	btn_reset.variant = AcidMenuButton.VariantKind.DANGER
	btn_reset.custom_minimum_size = Vector2(280.0, UI.MIN_CLICK_H)
	btn_reset.pressed.connect(func() -> void:
		if screen._confirm_reset != null:
			screen._confirm_reset.open(
				I18nScript.t("RESET SETTINGS"),
				I18nScript.t("Reset all game and control settings to defaults?\n\nYour saved config (graphics, audio, controls, world map, and limits) will be removed."),
				I18nScript.t("RESET")
			)
	)
	danger_bar.add_child(btn_reset)
	screen._btn_reset_all = btn_reset
	screen._register_search("reset_all", "system", I18nScript.t("Reset all settings"), PackedStringArray(["сброс", "сбросить", "по умолчанию", "default", "reset"]), btn_reset, -1, [0])


static func _build_drone_specs_scroll(screen: Control) -> ScrollContainer:
	var parts: Array = screen._make_scroll_page()
	var scroll := parts[0] as ScrollContainer
	scroll.name = I18nScript.t("Base Drone")
	var vb := parts[1] as VBoxContainer

	var card_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Base Drone (GEPRC Mark5 6S)"))
	card_vb.name = "DroneMark5Card"

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", UI.SPACE_24)
	top_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_vb.add_child(top_hb)

	# Слот под фото прототипа + аккуратный фолбэк в стиле Acid Volt
	var photo_slot := PanelContainer.new()
	photo_slot.name = "DronePhotoSlot"
	photo_slot.custom_minimum_size = Vector2(280.0, 180.0)
	var slot_sb := ChamferStyleBox.new()
	slot_sb.fill_color = UI.BG_MAIN
	slot_sb.border_color = UI.ACCENT_PRIMARY
	slot_sb.border_width = 1.5
	slot_sb.cut_size = UI.CUT_SM
	slot_sb.corner_brackets = true
	slot_sb.content_margin_left = 12.0
	slot_sb.content_margin_right = 12.0
	slot_sb.content_margin_top = 12.0
	slot_sb.content_margin_bottom = 12.0
	photo_slot.add_theme_stylebox_override("panel", slot_sb)
	top_hb.add_child(photo_slot)

	if ResourceLoader.exists(DRONE_REF_TEXTURE_PATH):
		var tex_res: Resource = load(DRONE_REF_TEXTURE_PATH)
		var tex_rect := TextureRect.new()
		tex_rect.name = "DronePhotoTexture"
		tex_rect.texture = tex_res as Texture2D
		tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		photo_slot.add_child(tex_rect)
	else:
		var fb_vb := VBoxContainer.new()
		fb_vb.name = "DronePhotoFallback"
		fb_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		fb_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		fb_vb.add_theme_constant_override("separation", 8)
		photo_slot.add_child(fb_vb)

		var icon_tr := TextureRect.new()
		icon_tr.texture = UIIcons.get_icon("drone")
		icon_tr.modulate = UI.ACCENT_PRIMARY
		icon_tr.custom_minimum_size = Vector2(56.0, 56.0)
		icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		fb_vb.add_child(icon_tr)

		var fb_title := Label.new()
		fb_title.text = "GEPRC MARK5 6S"
		fb_title.theme_type_variation = &"LabelCaption"
		fb_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		fb_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fb_vb.add_child(fb_title)

		var fb_sub := Label.new()
		fb_sub.text = I18nScript.t("Wide X · 5\" 6S Freestyle\nPhysics model reference")
		fb_sub.theme_type_variation = &"LabelCaption"
		fb_sub.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		fb_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fb_vb.add_child(fb_sub)

	var intro_vb := VBoxContainer.new()
	intro_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_vb.add_theme_constant_override("separation", 8)
	top_hb.add_child(intro_vb)

	var intro_hdr := Label.new()
	intro_hdr.text = I18nScript.t("obi94 physics model prototype")
	intro_hdr.theme_type_variation = &"LabelBody"
	intro_hdr.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	intro_vb.add_child(intro_hdr)

	var intro_desc := Label.new()
	intro_desc.text = I18nScript.t("All flight physics (thrust, inertia, drag, 30 ms motor lag, and Acro AirMode) are tuned after the real GEPRC Mark5 6S (Wide X) freestyle drone.")
	intro_desc.theme_type_variation = &"LabelCaption"
	intro_desc.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	intro_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_vb.add_child(intro_desc)

	var specs_grid := GridContainer.new()
	specs_grid.columns = 2
	specs_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	specs_grid.add_theme_constant_override("h_separation", 20)
	specs_grid.add_theme_constant_override("v_separation", 8)
	card_vb.add_child(specs_grid)

	var specs: Array[Array] = [
		[I18nScript.t("Frame"), I18nScript.t("Carbon Wide X, 225 mm wheelbase (~350 mm with props)")],
		[I18nScript.t("Motors"), I18nScript.t("4 × SPEEDX2 2107.5 1960KV, peak thrust up to 6.8 kgf (66.7 N)")],
		[I18nScript.t("Battery"), I18nScript.t("LiPo 6S (22.2–25.2 V), 1100–1300 mAh")],
		[I18nScript.t("All-Up Weight (AUW)"), I18nScript.t("650 g (400 g drone + 250 g 6S battery)")],
		[I18nScript.t("Thrust-to-Weight (TWR)"), I18nScript.t("~10.5 : 1 (acceleration over 102 m/s² / ~10.4 G)")],
		[I18nScript.t("Propellers"), I18nScript.t("4-blade 5.1\" (Gemfan 5136)")],
		[I18nScript.t("Top Speed"), I18nScript.t("155 km/h (43 m/s) level · up to 180 km/h (50 m/s) in a dive")],
		[I18nScript.t("Flight Controller"), I18nScript.t("Acro (AirMode), ICM42688 gyro, 30 ms motor lag")],
	]
	for item: Array in specs:
		var k_lbl := Label.new()
		k_lbl.text = str(item[0]) + ":"
		k_lbl.custom_minimum_size = Vector2(220.0, 28.0)
		k_lbl.theme_type_variation = &"LabelCaption"
		k_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		specs_grid.add_child(k_lbl)

		var v_lbl := Label.new()
		v_lbl.text = str(item[1])
		v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v_lbl.theme_type_variation = &"LabelCaption"
		v_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		v_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		specs_grid.add_child(v_lbl)

	screen._register_search("facts", "system", I18nScript.t("Base Drone (GEPRC Mark5 6S)"), PackedStringArray(["дрон", "drone", "geprc", "mark5", "характеристики", "specs", "факты", "facts", "скорость", "speed"]), card_vb, 1)
	return scroll


static func _build_full_help_scroll(screen: Control) -> ScrollContainer:
	var parts: Array = screen._make_scroll_page()
	var scroll := parts[0] as ScrollContainer
	scroll.name = I18nScript.t("Game Help")
	var vb := parts[1] as VBoxContainer

	# Блок 1: Режимы игры
	var modes_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Game Modes"))
	var mode_entries: Array[Array] = [
		["ball", I18nScript.t("Football (1v1 — 5v5)"), I18nScript.t("Score the ball into the enemy goal with your drone, pass to allies, and watch the possession timer (anti-stall).")],
		["sword", I18nScript.t("Duel (Hunter / Prey)"), I18nScript.t("One pilot is the Hunter, the other is the Prey. Touching flips the score or earns hold-streak points.")],
		["shield", I18nScript.t("Freeze Tag"), I18nScript.t("Hunters freeze runners into ice spheres; free runners can rescue allies by touching the ring around the sphere.")],
		["feather", I18nScript.t("Free Flight & Workshop"), I18nScript.t("Practice tracks without scoring, fly custom maps (.obimap), and test builds from the editor.")],
	]
	for me: Array in mode_entries:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		modes_vb.add_child(hb)
		var ic := TextureRect.new()
		ic.texture = UIIcons.get_icon(str(me[0]))
		ic.modulate = UI.ACCENT_PRIMARY
		ic.custom_minimum_size = Vector2(24.0, 24.0)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(ic)
		var txt_lbl := Label.new()
		txt_lbl.text = "%s — %s" % [str(me[1]), str(me[2])]
		txt_lbl.theme_type_variation = &"LabelCaption"
		txt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hb.add_child(txt_lbl)
	screen._register_search("help_modes", "system", I18nScript.t("Help: Game Modes (Football, Duel, Freeze Tag)"), PackedStringArray(["справка", "help", "режимы", "modes", "футбол", "football", "дуэль", "duel", "заморозка", "freeze", "полёт", "flight"]), modes_vb, 2)

	# Блок 2: Управление, пульт и рейты
	var ctrl_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Controls, Radio & Rates"))
	var ctrl_lbl := Label.new()
	ctrl_lbl.text = I18nScript.t("• Supports FPV radios (Betaflight/Radiomaster/TBS over USB HID), standard gamepads, and keyboard + mouse.\n• If the drone drifts or throttle only kicks in at mid-stick, run the 3-step calibration in Controls.\n• In Rates you can use Beginner mode (simple responsiveness and smoothness) or Pro mode (RC Rate, Super Rate, Expo).")
	ctrl_lbl.theme_type_variation = &"LabelCaption"
	ctrl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctrl_vb.add_child(ctrl_lbl)
	screen._register_search("help_controls", "system", I18nScript.t("Help: Controls, Radio & Rates"), PackedStringArray(["справка", "help", "пульт", "radio", "рейты", "rates", "калибровка", "calibration", "клавиатура", "keyboard", "мышь", "mouse"]), ctrl_vb, 2)

	# Блок 3: Сетевая игра и Radmin VPN
	var net_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Online Play & Radmin VPN"))
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.text = screen.get_radmin_guide_text()
	net_vb.add_child(rt)
	screen._register_search("help", "system", I18nScript.t("Game Help & Radmin VPN"), PackedStringArray(["справка", "help", "помощь", "radmin", "сеть", "network", "vpn", "подключение", "connect"]), net_vb, 2)

	return scroll


static func _build_limits_scroll(screen: Control, ss: Node) -> ScrollContainer:
	var scroll_parts: Array = screen._make_scroll_page()
	var scroll := scroll_parts[0] as ScrollContainer
	scroll.name = I18nScript.t("Limits")
	var vb := scroll_parts[1] as VBoxContainer

	var warn_hb := HBoxContainer.new()
	warn_hb.add_theme_constant_override("separation", 10)
	vb.add_child(warn_hb)

	var warn := Label.new()
	warn.text = I18nScript.t("Workshop and Replay safety limits prevent the game from freezing on huge files. If the game freezes after raising limits, they automatically reset to defaults on the next launch.")
	warn.theme_type_variation = &"LabelCaption"
	warn.add_theme_color_override("font_color", UI.STATE_WARNING)
	warn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_hb.add_child(warn)

	var tip_btn := InfoTipButtonScript.new()
	tip_btn.setup(I18nScript.t("Changing safety limits requires a 10-second confirmation. On a crash, limits reset automatically."), I18nScript.t("Safety Limits"))
	warn_hb.add_child(tip_btn)

	var row_sb := ChamferStyleBox.new()
	row_sb.fill_color = UI.BG_PANEL
	row_sb.border_color = UI.BORDER_DEFAULT
	row_sb.border_width = UI.BORDER_W
	row_sb.cut_size = UI.CUT_SM
	row_sb.content_margin_left = UI.SPACE_16
	row_sb.content_margin_right = UI.SPACE_16
	row_sb.content_margin_top = UI.SPACE_8
	row_sb.content_margin_bottom = UI.SPACE_8

	var make_row := func(title: String, min_v: int, max_v: int, step_v: int, cur_v: int, suf: String) -> SpinBox:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", row_sb)
		vb.add_child(card)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", UI.SPACE_16)
		card.add_child(hb)
		var lbl := Label.new()
		lbl.text = title
		lbl.theme_type_variation = &"LabelBody"
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lbl)
		var sp := SpinBox.new()
		sp.min_value = min_v
		sp.max_value = max_v
		sp.step = step_v
		sp.value = cur_v
		sp.suffix = suf
		sp.custom_minimum_size = Vector2(180.0, UI.INPUT_H)
		hb.add_child(sp)
		return sp

	var sp_maps: SpinBox = make_row.call(I18nScript.t("Max maps in Workshop (default: 500)"), 50, 10000, 50, ss.limit_maps_count if ss != null else 500, I18nScript.t(" pcs"))
	var sp_map_mb: SpinBox = make_row.call(I18nScript.t("Max map size for auto-render (default: 15 MB)"), 1, 500, 1, ss.limit_map_mb if ss != null else 15, I18nScript.t(" MB"))
	var sp_map_objs: SpinBox = make_row.call(I18nScript.t("Max map objects for auto-render (default: 25,000)"), 500, 500000, 500, ss.limit_map_objects if ss != null else 25000, I18nScript.t(" obj"))
	var sp_demos: SpinBox = make_row.call(I18nScript.t("Max replays (default: 500, oldest → trash)"), 50, 10000, 50, ss.limit_demos_count if ss != null else 500, I18nScript.t(" pcs"))
	var sp_demo_mb: SpinBox = make_row.call(I18nScript.t("Max replay file size (default: 50 MB)"), 1, 1000, 5, ss.limit_demo_mb if ss != null else 50, I18nScript.t(" MB"))

	var status_lbl := Label.new()
	status_lbl.theme_type_variation = &"LabelCaption"
	status_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(status_lbl)

	var btn_hb := HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", UI.SPACE_16)
	vb.add_child(btn_hb)

	var btn_apply := Button.new()
	btn_apply.theme_type_variation = &"ButtonPrimary"
	btn_apply.text = I18nScript.t("APPLY LIMITS")
	btn_apply.custom_minimum_size = Vector2(220.0, UI.BTN_H)
	btn_apply.pressed.connect(func() -> void:
		var vals := {
			"maps_count": int(sp_maps.value),
			"map_mb": int(sp_map_mb.value),
			"map_objects": int(sp_map_objs.value),
			"demos_count": int(sp_demos.value),
			"demo_mb": int(sp_demo_mb.value),
		}
		screen._open_limits_confirm_dialog(vals, status_lbl)
	)
	btn_hb.add_child(btn_apply)

	var btn_reset := Button.new()
	btn_reset.theme_type_variation = &"ButtonSecondary"
	btn_reset.text = I18nScript.t("RESET TO DEFAULTS")
	btn_reset.custom_minimum_size = Vector2(240.0, UI.BTN_H)
	btn_reset.pressed.connect(func() -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.reset_limits_to_default()
			sp_maps.value = cur_ss.limit_maps_count
			sp_map_mb.value = cur_ss.limit_map_mb
			sp_map_objs.value = cur_ss.limit_map_objects
			sp_demos.value = cur_ss.limit_demos_count
			sp_demo_mb.value = cur_ss.limit_demo_mb
			status_lbl.text = I18nScript.t("Limits reset to default values.")
	)
	btn_hb.add_child(btn_reset)
	return scroll
