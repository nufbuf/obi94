class_name FlightSoundSettingsPanel
extends ScrollContainer

## FlightSoundSettingsPanel — Настройки звука полёта FPV-дрона (Acid Volt)
## Включает 6 характеров-пресетов, базовые параметры микса и живой 3.5с демо-манёвр.

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const DroneSoundScript = preload("res://scripts/drone/drone_sound.gd")
const MenuButtonScene = preload("res://ui/components/menu_button.tscn")
const LabeledSliderScene = preload("res://ui/components/labeled_slider.tscn")
const LabeledToggleScene = preload("res://ui/components/labeled_toggle.tscn")
const I18nScript = preload("res://scripts/core/i18n.gd")

const PRESET_ORDER: Array[String] = [
	"Мягкий гул",
	"Классический FPV",
	"Тяжёлый дрон",
	"Лёгкий дрон",
	"Разведчик",
	"Тихий",
]
const PRESET_DISPLAY_NAMES: Dictionary = {
	"Мягкий гул": "Soft Hum",
	"Классический FPV": "Classic FPV",
	"Тяжёлый дрон": "Heavy Quad",
	"Лёгкий дрон": "Light Quad",
	"Разведчик": "Scout",
	"Тихий": "Quiet",
}
const FLYBY_DURATION_SEC: float = 3.5

var ss: Node = null
var _preview_drone_sound = null
var _is_sound_enabled: bool = false
var _current_throttle: float = 0.25
var _current_params: Dictionary = {}

# Публичные элементы (используются тестами и внешним UI)
var slider_throttle: LabeledSlider = null
var btn_sound_toggle: AcidMenuButton = null
var btn_flyby: AcidMenuButton = null
var _preset_cards: Array[Control] = []

# Алиасы обратной совместимости
var _btn_test_toggle: AcidMenuButton = null
var _sl_throttle: LabeledSlider = null
var _sliders: Dictionary = {}
var _tog_motor: LabeledToggle = null
var _tog_wind: LabeledToggle = null
var _tog_limiter: LabeledToggle = null
var _preset_desc_lbl: Label = null

# Состояние демо-сценария манёвра и пролёта
var _flyby_active: bool = false
var _flyby_time: float = 0.0
var _flyby_started_sound: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_load_profile()
	_build_ui()
	_sync_ui_from_params()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	ss = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	_load_profile()
	_init_preview_sound()
	if slider_throttle == null:
		_build_ui()
	_sync_ui_from_params()
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	if not tree_exiting.is_connected(_on_tree_exiting):
		tree_exiting.connect(_on_tree_exiting)


func _load_profile() -> void:
	if ss and ss.has_method("get_flight_sound_profile"):
		_current_params = ss.get_flight_sound_profile()
	else:
		_current_params = SettingsServiceScript.DEFAULT_FLIGHT_SOUND_PROFILE.duplicate(true)


func _get_factory_presets() -> Dictionary:
	if ss and "FACTORY_FLIGHT_SOUND_PRESETS" in ss:
		return ss.FACTORY_FLIGHT_SOUND_PRESETS
	return SettingsServiceScript.FACTORY_FLIGHT_SOUND_PRESETS


func _init_preview_sound() -> void:
	if _preview_drone_sound != null or DroneSoundScript == null:
		return
	_preview_drone_sound = DroneSoundScript.new()
	_preview_drone_sound.name = "PreviewDroneSound"
	_preview_drone_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	_preview_drone_sound.is_preview_mode = true
	_preview_drone_sound.relation = DroneSoundScript.Relation.LOCAL
	add_child(_preview_drone_sound)
	_preview_drone_sound.apply_sound_config(_current_params)
	_preview_drone_sound.set_throttle(_current_throttle)
	_preview_drone_sound.stop_sound()


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", UI.SPACE_16)
	add_child(root)

	# --- Карточка 1: Быстрый тест звука и демо-пролёт ---
	var test_card := PanelContainer.new()
	test_card.theme_type_variation = &"PanelCard"
	test_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(test_card)

	var test_vb := VBoxContainer.new()
	test_vb.add_theme_constant_override("separation", UI.SPACE_16)
	test_card.add_child(test_vb)

	var test_hdr := HBoxContainer.new()
	test_hdr.add_theme_constant_override("separation", UI.SPACE_8)
	test_vb.add_child(test_hdr)

	var test_lbl := Label.new()
	test_lbl.text = I18nScript.t("FLIGHT SOUND PREVIEW")
	test_lbl.theme_type_variation = &"LabelSection"
	test_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_hdr.add_child(test_lbl)

	btn_flyby = MenuButtonScene.instantiate() as AcidMenuButton
	btn_flyby.text = I18nScript.t("TEST MANEUVER / FLYBY")
	UIIcons.set_button_icon(btn_flyby, "rocket", 16)
	btn_flyby.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_flyby.pressed.connect(_on_flyby_pressed)
	test_hdr.add_child(btn_flyby)
	btn_flyby.custom_minimum_size = Vector2(230, 42)

	btn_sound_toggle = MenuButtonScene.instantiate() as AcidMenuButton
	btn_sound_toggle.text = I18nScript.t("START TEST")
	UIIcons.set_button_icon(btn_sound_toggle, "play", 16)
	btn_sound_toggle.variant = AcidMenuButton.VariantKind.PRIMARY
	btn_sound_toggle.pressed.connect(_on_toggle_preview)
	test_hdr.add_child(btn_sound_toggle)
	btn_sound_toggle.custom_minimum_size = Vector2(200, 42)
	_btn_test_toggle = btn_sound_toggle

	slider_throttle = LabeledSliderScene.instantiate() as LabeledSlider
	slider_throttle.label_text = I18nScript.t("Test Throttle")
	slider_throttle.min_value = 0.0
	slider_throttle.max_value = 100.0
	slider_throttle.step = 1.0
	slider_throttle.value_suffix = "%"
	slider_throttle.value_decimals = 0
	test_vb.add_child(slider_throttle)
	slider_throttle.value = roundf(_current_throttle * 100.0)
	slider_throttle.value_changed.connect(func(val_pct: float):
		_current_throttle = clampf(val_pct / 100.0, 0.0, 1.0)
		if _preview_drone_sound and not _flyby_active:
			_preview_drone_sound.set_throttle(_current_throttle)
	)
	_sl_throttle = slider_throttle

	# --- Карточка 2: 6 характеров-пресетов ---
	var presets_card := PanelContainer.new()
	presets_card.theme_type_variation = &"PanelCard"
	presets_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(presets_card)

	var presets_vb := VBoxContainer.new()
	presets_vb.add_theme_constant_override("separation", UI.SPACE_8)
	presets_card.add_child(presets_vb)

	var presets_hdr := Label.new()
	presets_hdr.text = I18nScript.t("SOUND CHARACTER (6 PRESETS)")
	presets_hdr.theme_type_variation = &"LabelSection"
	presets_vb.add_child(presets_hdr)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", UI.SPACE_8)
	grid.add_theme_constant_override("v_separation", UI.SPACE_8)
	presets_vb.add_child(grid)

	var factory_presets := _get_factory_presets()
	_preset_cards.clear()
	for p_name in PRESET_ORDER:
		if not factory_presets.has(p_name):
			continue
		var p_data: Dictionary = factory_presets[p_name]
		var card_btn := MenuButtonScene.instantiate() as AcidMenuButton
		card_btn.text = I18nScript.t(str(PRESET_DISPLAY_NAMES.get(p_name, p_name)))
		card_btn.tooltip_text = I18nScript.t(str(p_data.get("desc", "")))
		card_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_btn.custom_minimum_size = Vector2(0, 46)
		card_btn.variant = AcidMenuButton.VariantKind.SECONDARY
		var icon_key: String = str(p_data.get("icon", "bolt"))
		UIIcons.set_button_icon(card_btn, icon_key, 16)
		card_btn.set_meta("preset_name", p_name)
		card_btn.pressed.connect(_on_preset_selected.bind(p_name))
		grid.add_child(card_btn)
		_preset_cards.append(card_btn)

	_preset_desc_lbl = Label.new()
	_preset_desc_lbl.text = ""
	_preset_desc_lbl.theme_type_variation = &"LabelMuted"
	_preset_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	presets_vb.add_child(_preset_desc_lbl)

	# --- Карточка 3: Базовые параметры ---
	var main_card := PanelContainer.new()
	main_card.theme_type_variation = &"PanelCard"
	main_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(main_card)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", UI.SPACE_8)
	main_card.add_child(main_vb)

	var hdr := Label.new()
	hdr.text = I18nScript.t("BASIC PARAMETERS")
	hdr.theme_type_variation = &"LabelSection"
	main_vb.add_child(hdr)

	_add_slider(main_vb, I18nScript.t("Motor Volume"), "motor_volume", 0.0, 150.0, 1.0, "%", 100.0)
	_add_slider(main_vb, I18nScript.t("Wind Volume"), "wind_volume", 0.0, 150.0, 1.0, "%", 100.0)
	_add_slider(main_vb, I18nScript.t("Motor Pitch"), "pitch_multiplier", 0.5, 1.8, 0.05, "x", 1.0, 2)
	_add_slider(main_vb, I18nScript.t("Sound Softness"), "softness", 0.0, 100.0, 1.0, "%", 100.0)
	_add_slider(main_vb, I18nScript.t("Hearing Distance"), "max_distance", 30.0, 250.0, 5.0, I18nScript.t(" m"), 1.0)
	_add_slider(main_vb, I18nScript.t("Distance Muffle"), "distance_muffle", 0.0, 100.0, 1.0, "%", 100.0)

	_tog_motor = _add_toggle(main_vb, I18nScript.t("Motor sound"), func(on: bool):
		_current_params["enable_motor"] = on
		_apply_and_save()
	)
	_tog_wind = _add_toggle(main_vb, I18nScript.t("Wind sound"), func(on: bool):
		_current_params["enable_wind"] = on
		_apply_and_save()
	)
	_tog_limiter = _add_toggle(main_vb, I18nScript.t("Volume limiter (anti-clipping)"), func(on: bool):
		if ss and ss.has_method("set_sound_limiter_enabled"):
			ss.set_sound_limiter_enabled(on)
	)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", UI.SPACE_16)
	root.add_child(btn_row)

	var btn_reset := MenuButtonScene.instantiate() as AcidMenuButton
	btn_reset.text = I18nScript.t("RESET TO DEFAULTS")
	btn_reset.variant = AcidMenuButton.VariantKind.SECONDARY
	btn_reset.pressed.connect(_on_reset_defaults)
	btn_row.add_child(btn_reset)
	btn_reset.custom_minimum_size = Vector2(240, 44)


func _process(delta: float) -> void:
	if not _flyby_active or _preview_drone_sound == null:
		return

	_flyby_time += delta
	if _flyby_time < 0.9:
		# Фаза 1: резкий разгон и Snap Throttle
		var t_k: float = clampf(_flyby_time / 0.25, 0.0, 1.0)
		var thr: float = lerpf(0.18, 0.95, t_k)
		var spd: float = lerpf(4.0, 26.0, clampf(_flyby_time / 0.9, 0.0, 1.0))
		_preview_drone_sound.clear_proximity_override()
		_preview_drone_sound.set_test_position(1.0, 0.0, false, 1.0)
		_preview_drone_sound.update_full_telemetry(thr, Vector3(0.0, 0.0, -spd), Basis.IDENTITY, Vector3.ZERO)
	elif _flyby_time < 1.8:
		# Фаза 2: акро-флип на сброшенном газе (Airmode + расщепление 4 роторов)
		_preview_drone_sound.update_full_telemetry(0.08, Vector3(0.0, -1.5, -20.0), Basis.IDENTITY, Vector3(720.0, 460.0, 160.0))
	elif _flyby_time < 2.6:
		# Фаза 3: просадка в собственную струю (Propwash)
		_preview_drone_sound.update_full_telemetry(0.72, Vector3(0.0, -9.2, -14.0), Basis.IDENTITY, Vector3(120.0, -80.0, 40.0))
	elif _flyby_time < FLYBY_DURATION_SEC:
		# Фаза 4: скоростной пролёт сквозь ворота мимо ушей с Доплером
		var p_t: float = clampf((_flyby_time - 2.6) / 0.9, 0.0, 1.0)
		var dist_m: float = lerpf(14.0, 2.0, 1.0 - absf(p_t * 2.0 - 1.0))
		_preview_drone_sound.set_proximity_distances(0.7, 0.85, 0.85, 1.1, 4.0)
		_preview_drone_sound.set_test_position(dist_m, lerpf(-0.85, 0.85, p_t), p_t > 0.65, lerpf(1.22, 0.82, p_t))
		_preview_drone_sound.update_full_telemetry(0.88, Vector3(0.0, 0.0, -28.0), Basis.IDENTITY, Vector3.ZERO)
	else:
		_stop_flyby_demo()


func _add_slider(parent: Control, title: String, key: String, mn: float, mx: float, st: float, suffix: String, scale_factor: float, decimals: int = 0) -> void:
	var sl := LabeledSliderScene.instantiate() as LabeledSlider
	sl.label_text = title
	sl.min_value = mn
	sl.max_value = mx
	sl.step = st
	sl.value_suffix = suffix
	sl.value_decimals = decimals
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(sl)
	_sliders[key] = {"slider": sl, "scale": scale_factor}
	sl.value_changed.connect(func(val: float):
		_current_params[key] = val / scale_factor
		_apply_and_save()
	)


func _add_toggle(parent: Control, title: String, cb: Callable) -> LabeledToggle:
	var tog := LabeledToggleScene.instantiate() as LabeledToggle
	tog.label_text = title
	tog.toggled.connect(cb)
	parent.add_child(tog)
	return tog


func _on_preset_selected(p_name: String) -> void:
	var presets := _get_factory_presets()
	if not presets.has(p_name):
		return
	var merged: Dictionary = SettingsServiceScript.DEFAULT_FLIGHT_SOUND_PROFILE.duplicate(true)
	var chosen: Dictionary = presets[p_name]
	for k in chosen:
		if k != "icon" and k != "desc":
			merged[k] = chosen[k]
	merged["template_name"] = p_name
	_current_params = merged
	_sync_ui_from_params()
	_apply_and_save()


func _update_preset_cards_visual() -> void:
	var active_name: String = str(_current_params.get("template_name", ""))
	var presets := _get_factory_presets()
	for card in _preset_cards:
		if card is AcidMenuButton:
			var btn := card as AcidMenuButton
			var p_name: String = str(btn.get_meta("preset_name", ""))
			btn.variant = AcidMenuButton.VariantKind.PRIMARY if p_name == active_name else AcidMenuButton.VariantKind.SECONDARY
	if _preset_desc_lbl:
		if presets.has(active_name):
			_preset_desc_lbl.text = "%s — %s" % [I18nScript.t(str(PRESET_DISPLAY_NAMES.get(active_name, active_name))), I18nScript.t(str(presets[active_name].get("desc", "")))]
		else:
			_preset_desc_lbl.text = I18nScript.t("Custom settings")


func _sync_ui_from_params() -> void:
	for key in _sliders:
		var info: Dictionary = _sliders[key]
		var sl: LabeledSlider = info["slider"]
		var scale_factor: float = float(info["scale"])
		var raw_val: float = float(_current_params.get(key, 0.0))
		sl.set_block_signals(true)
		sl.value = raw_val * scale_factor
		sl.set_block_signals(false)
	if _tog_motor:
		_tog_motor.set_block_signals(true)
		_tog_motor.button_pressed = bool(_current_params.get("enable_motor", true))
		_tog_motor.set_block_signals(false)
	if _tog_wind:
		_tog_wind.set_block_signals(true)
		_tog_wind.button_pressed = bool(_current_params.get("enable_wind", true))
		_tog_wind.set_block_signals(false)
	if _tog_limiter and ss and "sound_limiter_enabled" in ss:
		_tog_limiter.set_block_signals(true)
		_tog_limiter.button_pressed = bool(ss.sound_limiter_enabled)
		_tog_limiter.set_block_signals(false)
	_update_preset_cards_visual()


func _apply_and_save() -> void:
	if _preview_drone_sound:
		_preview_drone_sound.apply_sound_config(_current_params)
	if ss and ss.has_method("set_flight_sound_profile"):
		ss.set_flight_sound_profile(_current_params)


func _on_toggle_preview() -> void:
	if _flyby_active:
		_flyby_started_sound = false
		_stop_flyby_demo()
	_is_sound_enabled = not _is_sound_enabled
	if _is_sound_enabled:
		btn_sound_toggle.text = I18nScript.t("STOP TEST")
		UIIcons.set_button_icon(btn_sound_toggle, "stop", 16)
		btn_sound_toggle.variant = AcidMenuButton.VariantKind.DANGER
		if _preview_drone_sound:
			_preview_drone_sound.apply_sound_config(_current_params)
			_preview_drone_sound.set_throttle(_current_throttle)
			_preview_drone_sound.start_sound()
	else:
		btn_sound_toggle.text = I18nScript.t("START TEST")
		UIIcons.set_button_icon(btn_sound_toggle, "play", 16)
		btn_sound_toggle.variant = AcidMenuButton.VariantKind.PRIMARY
		if _preview_drone_sound:
			_preview_drone_sound.stop_sound()
	btn_sound_toggle.custom_minimum_size = Vector2(200, 42)


func _on_flyby_pressed() -> void:
	if _flyby_active:
		_stop_flyby_demo()
		return
	_flyby_active = true
	_flyby_time = 0.0
	_flyby_started_sound = not _is_sound_enabled
	set_process(true)
	if btn_flyby:
		btn_flyby.text = I18nScript.t("STOP FLYBY")
		UIIcons.set_button_icon(btn_flyby, "stop", 16)
		btn_flyby.variant = AcidMenuButton.VariantKind.DANGER
	if _preview_drone_sound:
		_preview_drone_sound.apply_sound_config(_current_params)
		_preview_drone_sound.start_sound()


func _stop_flyby_demo() -> void:
	_flyby_active = false
	_flyby_time = 0.0
	set_process(false)
	if btn_flyby:
		btn_flyby.text = I18nScript.t("TEST MANEUVER / FLYBY")
		UIIcons.set_button_icon(btn_flyby, "rocket", 16)
		btn_flyby.variant = AcidMenuButton.VariantKind.SECONDARY
	if _preview_drone_sound:
		_preview_drone_sound.clear_proximity_override()
		_preview_drone_sound.set_test_position(1.0, 0.0, false, 1.0)
		_preview_drone_sound.update_full_telemetry(_current_throttle, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
		if _flyby_started_sound and not _is_sound_enabled:
			_preview_drone_sound.stop_sound()
	_flyby_started_sound = false


func _on_reset_defaults() -> void:
	if ss and "DEFAULT_FLIGHT_SOUND_PROFILE" in ss:
		_current_params = ss.DEFAULT_FLIGHT_SOUND_PROFILE.duplicate(true)
	else:
		_current_params = SettingsServiceScript.DEFAULT_FLIGHT_SOUND_PROFILE.duplicate(true)
	_sync_ui_from_params()
	_apply_and_save()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		set_process(false)
		if _flyby_active:
			_stop_flyby_demo()
		if _is_sound_enabled:
			_on_toggle_preview()


func _on_tree_exiting() -> void:
	if _flyby_active:
		_stop_flyby_demo()
	if _preview_drone_sound:
		_preview_drone_sound.stop_sound()
