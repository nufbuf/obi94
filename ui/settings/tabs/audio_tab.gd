extends RefCounted
## Раздел настроек «Звук» (Общий звук + Звук полёта, работает в меню и в паузе).

const SoundSettingsPanelScript = preload("res://scripts/ui/sound_settings_panel.gd")
const FlightSoundSettingsPanelScript = preload("res://scripts/ui/flight_sound_settings_panel.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")


static func build(screen: Control) -> void:
	var audio_tabs := TabContainer.new()
	audio_tabs.name = "AudioSubTabs"
	screen._audio_tabs = audio_tabs
	screen._register_page("audio", audio_tabs)

	var snd_scroll := ScrollContainer.new()
	snd_scroll.name = I18nScript.t("General Audio")
	snd_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snd_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	snd_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var snd_panel := SoundSettingsPanelScript.new()
	snd_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snd_scroll.add_child(snd_panel)
	audio_tabs.add_child(snd_scroll)

	screen._register_search("sound_general", "audio", I18nScript.t("Volume & main audio buses"), PackedStringArray(["звук", "audio", "громкость", "volume", "музыка", "music", "sfx", "master"]), snd_panel, 0)
	if snd_panel.advanced_effects_section != null:
		screen._register_search("sound_effects", "audio", I18nScript.t("Per-effect volume levels"), PackedStringArray(["эффекты", "effects", "звуки", "sounds", "гол", "goal", "чат", "chat", "взрыв", "explosion", "тест", "test"]), snd_panel.advanced_effects_section, 0, [], snd_panel.advanced_effects_section)

	var flight_snd := FlightSoundSettingsPanelScript.new()
	flight_snd.name = I18nScript.t("Flight Audio")
	audio_tabs.add_child(flight_snd)
	screen._register_search("sound_flight", "audio", I18nScript.t("Flight audio (motors & wind)"), PackedStringArray(["моторы", "motors", "ветер", "wind", "пропеллеры", "props", "звук полёта", "flight audio", "доплер", "doppler"]), flight_snd, 1)
