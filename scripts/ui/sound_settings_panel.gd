extends ScrollContainer

## sound_settings_panel.gd: Настройка громкости всех звуков с кнопками «Тест» и «Стоп»

const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const LabeledSliderScene = preload("res://ui/components/labeled_slider.tscn")
const CollapsibleSectionScript = preload("res://ui/components/collapsible_section.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var _sliders: Dictionary = {}
var advanced_effects_section: CollapsibleSectionScript = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size = Vector2(560, 320)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UI.SPACE_16)
	add_child(box)

	var ss = get_node_or_null("/root/SettingsService")
	var sfx = get_node_or_null("/root/SfxService")

	# 1. Основные шины громкости + кнопка сброса
	var top_card := PanelContainer.new()
	top_card.theme_type_variation = &"PanelCard"
	top_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(top_card)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", UI.SPACE_8)
	top_card.add_child(top_vb)

	var top_hb := HBoxContainer.new()
	top_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_vb.add_child(top_hb)

	var header_lbl := Label.new()
	header_lbl.text = I18nScript.t("MAIN VOLUME BUSES")
	header_lbl.theme_type_variation = &"LabelSection"
	header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(header_lbl)

	var btn_reset_all := MenuButtonScene.instantiate() as AcidMenuButton
	btn_reset_all.text = I18nScript.t("Default")
	btn_reset_all.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_reset_all.pressed.connect(_on_reset_all_to_50)
	top_hb.add_child(btn_reset_all)
	btn_reset_all.custom_minimum_size = Vector2(180, 40)

	var bus_keys: Array[String] = ["master", "sfx", "ui", "motors", "music"]
	for key in bus_keys:
		_create_sound_row(top_vb, key, ss, sfx, false)

	# 2. Баланс дронов в полёте
	var drones_vb := _create_section_card(box, I18nScript.t("DRONE BALANCE IN FLIGHT"))
	var drone_bus_keys: Array[String] = ["drone_local", "drone_ally", "drone_enemy"]
	for key in drone_bus_keys:
		_create_sound_row(drones_vb, key, ss, sfx, false)

	# 3–6. Группированные отдельные звуки игры с кнопкой «Тест» внутри спойлера
	if sfx and "SOUND_TITLES" in sfx:
		advanced_effects_section = CollapsibleSectionScript.new()
		advanced_effects_section.name = "SoundAdvancedEffectsSection"
		advanced_effects_section.title_text = I18nScript.t("Individual effect volumes")
		advanced_effects_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(advanced_effects_section)
		var eff_box: VBoxContainer = advanced_effects_section.get_content_container()

		var match_keys: Array[String] = [
			"goal_scored",
			"pass_send", "pass_receive", "ball_bounce",
			"ball_dropped", "ball_lost", "ball_steal", "ball_knockout_pop",
			"countdown_tick", "countdown_go",
			"match_whistle", "match_overtime",
			"match_victory", "match_defeat", "pass_window_open", "teleport_whoosh"
		]
		var drone_keys: Array[String] = [
			"drone_explosion", "drone_respawn", "damage_hit",
			"drone_arm", "drone_flyby", "duel_touch_kill", "low_hp_beep"
		]
		var door_keys: Array[String] = [
			"door_pass", "door_spawn", "door_despawn", "door_denied"
		]
		var ui_keys: Array[String] = [
			"ui_hover", "ui_click", "ui_confirm", "ui_error",
			"ui_back", "match_found", "lobby_chat_ping", "match_chat_ping", "editor_place"
		]

		var assigned: Dictionary = {}
		var categories := [
			{"id": "match", "title": "MATCH & BALL", "keys": match_keys, "is_fallback": true},
			{"id": "drone", "title": "DRONE & COLLISIONS", "keys": drone_keys, "is_fallback": false},
			{"id": "door", "title": "DOORS & ARENA", "keys": door_keys, "is_fallback": false},
			{"id": "ui", "title": "INTERFACE (UI)", "keys": ui_keys, "is_fallback": false},
		]
		for cat in categories:
			var cat_list: Array[String] = []
			for k in cat["keys"]:
				if sfx.SOUND_TITLES.has(k) and not assigned.has(k):
					cat_list.append(k)
					assigned[k] = true
			if cat["is_fallback"]:
				var all_known := match_keys + drone_keys + door_keys + ui_keys
				for k in sfx.SOUND_TITLES:
					if not assigned.has(k) and not (k in all_known) and k != "drone_motor_loop":
						cat_list.append(str(k))
						assigned[k] = true
			if cat_list.is_empty():
				continue
			var cat_vb := _create_section_card(eff_box, I18nScript.t(str(cat["title"])))
			for sfx_key in cat_list:
				_create_sound_row(cat_vb, sfx_key, ss, sfx, true)
			if cat["id"] == "ui":
				_create_chat_sound_toggle(cat_vb, I18nScript.t("Lobby chat message sound"), "lobby_chat_sound_enabled", ss)
				_create_chat_sound_toggle(cat_vb, I18nScript.t("Match chat message sound"), "match_chat_sound_enabled", ss)

	visibility_changed.connect(_on_visibility_changed)
	tree_exiting.connect(_on_tree_exiting)

func _create_chat_sound_toggle(parent: VBoxContainer, label_text: String, setting_prop: String, ss: Node) -> void:
	var chk := CheckBox.new()
	chk.text = label_text
	chk.button_pressed = bool(ss.get(setting_prop)) if (ss and setting_prop in ss) else true
	chk.toggled.connect(func(on: bool) -> void:
		if ss and setting_prop in ss:
			ss.set(setting_prop, on)
			ss.save_settings()
	)
	parent.add_child(chk)

func _create_section_card(parent: VBoxContainer, section_title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_8)
	card.add_child(vb)

	var lbl := Label.new()
	lbl.text = section_title
	lbl.theme_type_variation = &"LabelSection"
	vb.add_child(lbl)
	return vb

func _on_reset_all_to_50() -> void:
	var ss = get_node_or_null("/root/SettingsService")
	for k in _sliders:
		var s: LabeledSlider = _sliders[k]
		if is_instance_valid(s):
			var def_norm: float = ss.get_default_volume(k) if (ss and ss.has_method("get_default_volume")) else 0.5
			s.value = roundf(def_norm * 100.0)
	if ss:
		ss.save_settings()

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stop_looping_previews()

func _on_tree_exiting() -> void:
	_stop_looping_previews()

func _stop_looping_previews() -> void:
	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("stop_sound_key"):
		sfx.stop_sound_key("drone_motor_loop")
		sfx.stop_sound_key("ball_warning")

func _create_sound_row(parent: VBoxContainer, key: String, ss: Node, sfx: Node, has_test_btn: bool) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", UI.SPACE_8)

	var title := ""
	match key:
		"master":
			title = I18nScript.t("Master Volume")
		"sfx":
			title = I18nScript.t("Match & Arena Effects (SFX)")
		"ui":
			title = I18nScript.t("Interface & Notifications (UI)")
		"motors":
			title = I18nScript.t("Motors & Flybys")
		"music":
			title = I18nScript.t("Music")
		"drone_local":
			title = I18nScript.t("Own drone")
		"drone_ally":
			title = I18nScript.t("Ally drones")
		"drone_enemy":
			title = I18nScript.t("Enemy drones")
		_:
			title = I18nScript.t(str(sfx.SOUND_TITLES.get(key, key))) if sfx else key

	var s := LabeledSliderScene.instantiate() as LabeledSlider
	s.label_text = title
	s.min_value = 0.0
	s.max_value = 100.0
	s.step = 1.0
	s.value_suffix = "%"
	s.value_decimals = 0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cur_vol: float = ss.get_volume(key) if ss else 0.50
	row.add_child(s)
	s.value = roundf(cur_vol * 100.0)
	_sliders[key] = s

	s.value_changed.connect(func(val_pct: float):
		var norm: float = clampf(val_pct / 100.0, 0.0, 1.0)
		if ss:
			ss.set_volume(key, norm)
		if sfx and sfx.has_method("update_active_voice_volume"):
			sfx.update_active_voice_volume(key)
	)

	if has_test_btn:
		var btn_test := MenuButtonScene.instantiate() as AcidMenuButton
		btn_test.text = I18nScript.t("▶ Test")
		btn_test.variant = AcidMenuButton.VariantKind.SECONDARY
		btn_test.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_test.set_meta("no_ui_click", true)
		btn_test.pressed.connect(func():
			if sfx:
				sfx.preview(key)
		)
		row.add_child(btn_test)
		btn_test.custom_minimum_size = Vector2(92, 36)

		if key == "drone_motor_loop" or key == "ball_warning":
			var btn_stop := MenuButtonScene.instantiate() as AcidMenuButton
			btn_stop.text = I18nScript.t("Stop")
			UIIcons.set_button_icon(btn_stop, "stop", 14)
			btn_stop.variant = AcidMenuButton.VariantKind.DANGER
			btn_stop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn_stop.set_meta("no_ui_click", true)
			btn_stop.pressed.connect(func():
				if sfx and sfx.has_method("stop_sound_key"):
					sfx.stop_sound_key(key)
			)
			row.add_child(btn_stop)
			btn_stop.custom_minimum_size = Vector2(92, 36)
		else:
			var spacer_sub := Control.new()
			spacer_sub.custom_minimum_size = Vector2(92, 36)
			row.add_child(spacer_sub)

	parent.add_child(row)
