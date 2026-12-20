extends RefCounted
## Раздел настроек «Экран и графика» (основные сверху + расширенные под спойлером).

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const CollapsibleSectionScript = preload("res://ui/components/collapsible_section.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")


static func build(screen: Control, ss: Node) -> void:
	var scroll_parts: Array = screen._make_scroll_page()
	var page := scroll_parts[0] as ScrollContainer
	var vb := scroll_parts[1] as VBoxContainer
	screen._register_page("graphics", page)

	# Основные настройки окна и качества (видны сразу)
	var card_vb: VBoxContainer = screen._add_group_card(vb, I18nScript.t("Display & Quality"))
	var grid: GridContainer = screen._make_grid()
	card_vb.add_child(grid)

	screen.DisplaySettingsSectionScript.attach_to_grid(grid, ss, Vector2(220.0, UI.MIN_CLICK_H), Vector2(340.0, UI.MIN_CLICK_H))
	screen._register_search("display_mode", "graphics", I18nScript.t("Window mode & resolution"), PackedStringArray(["экран", "display", "разрешение", "resolution", "окно", "window", "полноэкранный", "fullscreen", "alt+enter"]), grid)

	screen._add_row_label(grid, I18nScript.t("Graphics Quality:"), I18nScript.t("Preset adjusts render scale, shadows, glow, sky, and draw distance."))
	var opt_preset := OptionButton.new()
	opt_preset.name = "PresetOption"
	opt_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_preset.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	opt_preset.add_icon_item(UIIcons.get_icon("feather"), I18nScript.t("Potato (Max FPS)"), SettingsServiceScript.GFX_PRESET_POTATO)
	opt_preset.add_icon_item(UIIcons.get_icon("rocket"), I18nScript.t("Esports (Max FPS)"), SettingsServiceScript.GFX_PRESET_ESPORTS)
	opt_preset.add_icon_item(UIIcons.get_icon("bolt"), I18nScript.t("Low (Weak PC / iGPU)"), SettingsServiceScript.GFX_PRESET_LOW)
	opt_preset.add_icon_item(UIIcons.get_icon("balance"), I18nScript.t("Balanced"), SettingsServiceScript.GFX_PRESET_BALANCED)
	opt_preset.add_icon_item(UIIcons.get_icon("sparkles"), I18nScript.t("High"), SettingsServiceScript.GFX_PRESET_HIGH)
	opt_preset.add_icon_item(UIIcons.get_icon("crown"), I18nScript.t("Ultra"), SettingsServiceScript.GFX_PRESET_ULTRA)
	opt_preset.add_icon_item(UIIcons.get_icon("tools"), I18nScript.t("Custom"), SettingsServiceScript.GFX_PRESET_CUSTOM)
	if ss != null:
		var p_idx: int = opt_preset.get_item_index(ss.graphics_quality_preset)
		opt_preset.selected = p_idx if p_idx >= 0 else opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_HIGH)
	grid.add_child(opt_preset)
	screen._register_search("gfx_preset", "graphics", I18nScript.t("Graphics Quality"), PackedStringArray(["графика", "graphics", "качество", "quality", "fps", "картошка", "potato", "киберспорт", "esports", "ультра", "ultra", "тени", "shadows"]), opt_preset)

	var scale_row: Dictionary = screen._add_slider_to_grid(
		grid,
		I18nScript.t("Render Scale (FSR):"),
		50.0, 100.0, 5.0,
		clampf(roundf(float(ss.render_scale) * 100.0), 50.0, 100.0) if ss != null else 100.0,
		func(v: float) -> String: return "%d%%" % int(round(v)),
		func(v: float) -> void:
			var cur_ss: Node = screen._get_settings_service()
			if cur_ss == null:
				return
			opt_preset.selected = opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_CUSTOM)
			cur_ss.set_render_scale(v / 100.0, true),
		I18nScript.t("3D render resolution (FSR upscaling 50–100%). Lowering greatly boosts FPS on weaker GPUs.")
	)
	screen._register_search("render_scale", "graphics", I18nScript.t("Render Scale (FSR)"), PackedStringArray(["fsr", "масштаб", "scale", "рендер", "render", "fps"]), scale_row["slider"] as Control)

	# Расширенные настройки графики (под спойлером)
	var adv_sec := CollapsibleSectionScript.new()
	adv_sec.name = "GraphicsAdvancedSection"
	adv_sec.title_text = I18nScript.t("Advanced Graphics Settings")
	adv_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(adv_sec)

	var adv_grid: GridContainer = screen._make_grid()
	adv_sec.add_content(adv_grid)

	screen._add_row_label(adv_grid, I18nScript.t("Anti-Aliasing:"), I18nScript.t("Smooths jagged edges. FXAA is very light, MSAA 2x gives a sharper image."))
	var opt_aa := OptionButton.new()
	opt_aa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_aa.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	opt_aa.add_item(I18nScript.t("Off (Max FPS)"), 0)
	opt_aa.add_item(I18nScript.t("FXAA (Fast, for weak PCs)"), 1)
	opt_aa.add_item(I18nScript.t("MSAA 2x (High quality)"), 2)
	if ss != null:
		opt_aa.selected = clampi(int(ss.anti_aliasing), 0, 2)
	adv_grid.add_child(opt_aa)
	screen._register_search("anti_aliasing", "graphics", I18nScript.t("Anti-Aliasing"), PackedStringArray(["сглаживание", "anti-aliasing", "aa", "fxaa", "msaa"]), opt_aa, -1, [], adv_sec)

	screen._add_row_label(adv_grid, I18nScript.t("Shadows:"), I18nScript.t("Enables sun and light shadows. Turning off greatly speeds up weak GPUs."))
	var chk_shadows := CheckBox.new()
	chk_shadows.name = "ShadowsCheck"
	chk_shadows.text = " " + I18nScript.t("Enable shadows")
	chk_shadows.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_shadows.button_pressed = bool(ss.shadows_enabled)
	chk_shadows.toggled.connect(func(val: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		opt_preset.selected = opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_CUSTOM)
		cur_ss.set_shadows_enabled(val, true)
	)
	adv_grid.add_child(chk_shadows)
	screen._register_search("shadows_enabled", "graphics", I18nScript.t("Shadows"), PackedStringArray(["тени", "shadows", "свет", "light", "fps"]), chk_shadows, -1, [], adv_sec)

	screen._add_row_label(adv_grid, I18nScript.t("Glow:"), I18nScript.t("Soft glow effect around bright elements and gates."))
	var chk_glow := CheckBox.new()
	chk_glow.name = "GlowCheck"
	chk_glow.text = " " + I18nScript.t("Glow")
	chk_glow.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_glow.button_pressed = bool(ss.glow_enabled)
	chk_glow.toggled.connect(func(val: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		opt_preset.selected = opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_CUSTOM)
		cur_ss.set_glow_enabled(val, true)
	)
	adv_grid.add_child(chk_glow)
	screen._register_search("glow_enabled", "graphics", I18nScript.t("Glow"), PackedStringArray(["свечение", "glow", "bloom", "fps"]), chk_glow, -1, [], adv_sec)

	screen._add_row_label(adv_grid, I18nScript.t("Simple Sky:"), I18nScript.t("Disables volumetric clouds, distant mountains, and sky reflections for faster rendering."))
	var chk_fast_sky := CheckBox.new()
	chk_fast_sky.name = "FastSkyCheck"
	chk_fast_sky.text = " " + I18nScript.t("Simple sky")
	chk_fast_sky.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_fast_sky.button_pressed = bool(ss.fast_sky_enabled)
	chk_fast_sky.toggled.connect(func(val: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		opt_preset.selected = opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_CUSTOM)
		cur_ss.set_fast_sky_enabled(val, true)
	)
	adv_grid.add_child(chk_fast_sky)
	screen._register_search("fast_sky_enabled", "graphics", I18nScript.t("Simple Sky"), PackedStringArray(["небо", "sky", "облака", "clouds", "fast_sky", "fps"]), chk_fast_sky, -1, [], adv_sec)

	screen._add_row_label(adv_grid, I18nScript.t("V-Sync:"), I18nScript.t("Off gives lowest input lag. On removes screen tearing but adds latency."))
	var opt_vsync := OptionButton.new()
	opt_vsync.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_vsync.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	for i in range(SettingsServiceScript.VSYNC_MODE_NAMES.size()):
		opt_vsync.add_item(I18nScript.t(SettingsServiceScript.VSYNC_MODE_NAMES[i]), i)
	if ss != null:
		opt_vsync.selected = clampi(int(ss.vsync_mode), 0, SettingsServiceScript.VSYNC_MODE_NAMES.size() - 1)
	opt_vsync.item_selected.connect(func(idx: int) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.set_vsync_mode(idx)
	)
	adv_grid.add_child(opt_vsync)
	screen._register_search("vsync", "graphics", I18nScript.t("V-Sync"), PackedStringArray(["vsync", "синхронизация", "задержка", "latency", "tearing"]), opt_vsync, -1, [], adv_sec)

	screen._add_row_label(adv_grid, I18nScript.t("FPS Limit:"), I18nScript.t("Caps frame rate to reduce laptop heat or keep stable frame times."))
	var opt_fps := OptionButton.new()
	opt_fps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_fps.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	for i in range(SettingsServiceScript.FPS_LIMIT_LABELS.size()):
		opt_fps.add_item(I18nScript.t(SettingsServiceScript.FPS_LIMIT_LABELS[i]), i)
	if ss != null:
		opt_fps.selected = ss.get_fps_limit_option_index()
	opt_fps.item_selected.connect(func(idx: int) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null and idx >= 0 and idx < SettingsServiceScript.FPS_LIMIT_OPTIONS.size():
			cur_ss.set_fps_limit(SettingsServiceScript.FPS_LIMIT_OPTIONS[idx])
	)
	adv_grid.add_child(opt_fps)
	screen._register_search("fps_limit", "graphics", I18nScript.t("FPS Limit"), PackedStringArray(["fps", "лимит", "limit", "герцовка", "hz"]), opt_fps, -1, [], adv_sec)

	screen._add_row_label(adv_grid, I18nScript.t("Camera Latency:"), I18nScript.t("Removes +8.3 ms drone camera interpolation delay (applies immediately)."))
	var chk_low_lat := CheckBox.new()
	chk_low_lat.text = " " + I18nScript.t("Low latency (no camera interpolation)")
	chk_low_lat.custom_minimum_size = Vector2(320.0, UI.MIN_CLICK_H)
	if ss != null:
		chk_low_lat.button_pressed = ss.low_latency_mode
	chk_low_lat.toggled.connect(func(val: bool) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss != null:
			cur_ss.set_low_latency_mode(val)
	)
	adv_grid.add_child(chk_low_lat)
	screen._register_search("low_latency", "graphics", I18nScript.t("Low camera latency"), PackedStringArray(["отклик", "response", "задержка", "latency", "интерполяция", "interpolation", "low latency"]), chk_low_lat, -1, [], adv_sec)

	opt_preset.item_selected.connect(func(idx: int) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		var pid: int = opt_preset.get_item_id(idx)
		if pid != SettingsServiceScript.GFX_PRESET_CUSTOM:
			cur_ss.set_graphics_preset(pid)
			var pct: float = clampf(roundf(float(cur_ss.render_scale) * 100.0), 50.0, 100.0)
			(scale_row["slider"] as HSlider).set_value_no_signal(pct)
			(scale_row["label"] as Label).text = "%d%%" % int(round(pct))
			opt_aa.selected = clampi(int(cur_ss.anti_aliasing), 0, 2)
			chk_shadows.set_pressed_no_signal(bool(cur_ss.shadows_enabled))
			chk_glow.set_pressed_no_signal(bool(cur_ss.glow_enabled))
			chk_fast_sky.set_pressed_no_signal(bool(cur_ss.fast_sky_enabled))
			chk_low_lat.set_pressed_no_signal(cur_ss.low_latency_mode)
	)

	opt_aa.item_selected.connect(func(idx: int) -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		opt_preset.selected = opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_CUSTOM)
		cur_ss.set_anti_aliasing(idx, true)
	)

	screen._sync_callbacks.append(func() -> void:
		var cur_ss: Node = screen._get_settings_service()
		if cur_ss == null:
			return
		var p_idx: int = opt_preset.get_item_index(cur_ss.graphics_quality_preset)
		opt_preset.selected = p_idx if p_idx >= 0 else opt_preset.get_item_index(SettingsServiceScript.GFX_PRESET_HIGH)
		var pct: float = clampf(roundf(float(cur_ss.render_scale) * 100.0), 50.0, 100.0)
		(scale_row["slider"] as HSlider).set_value_no_signal(pct)
		(scale_row["label"] as Label).text = "%d%%" % int(round(pct))
		opt_aa.selected = clampi(int(cur_ss.anti_aliasing), 0, 2)
		chk_shadows.set_pressed_no_signal(bool(cur_ss.shadows_enabled))
		chk_glow.set_pressed_no_signal(bool(cur_ss.glow_enabled))
		chk_fast_sky.set_pressed_no_signal(bool(cur_ss.fast_sky_enabled))
		opt_vsync.selected = clampi(int(cur_ss.vsync_mode), 0, SettingsServiceScript.VSYNC_MODE_NAMES.size() - 1)
		opt_fps.selected = cur_ss.get_fps_limit_option_index()
		chk_low_lat.set_pressed_no_signal(cur_ss.low_latency_mode)
	)
