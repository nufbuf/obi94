extends SceneTree
## Автотест Этапа 4 П6: разделы настроек (camera_hud, graphics, audio, gameplay, system).

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const SettingsScreenScript := preload("res://ui/settings/settings_screen.gd")
const CollapsibleSectionScript := preload("res://ui/components/collapsible_section.gd")
const InfoTipButtonScript := preload("res://ui/components/info_tip_button.gd")
const CrosshairSettingsPanelScript := preload("res://scripts/ui/crosshair_settings_panel.gd")
const HudSettingsPanelScript := preload("res://ui/components/hud_settings_panel.gd")
const SoundSettingsPanelScript := preload("res://scripts/ui/sound_settings_panel.gd")
const FlightSoundSettingsPanelScript := preload("res://scripts/ui/flight_sound_settings_panel.gd")
const SpawnPitchPreviewScript := preload("res://scripts/ui/spawn_pitch_preview.gd")

const TEST_CFG := "user://test_p6_stage4_settings.cfg"

var _cleanup_nodes: Array[Node] = []
var _ss_backup: Node = null


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _cleanup() -> void:
	paused = false
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	if _ss_backup != null and is_instance_valid(_ss_backup):
		_ss_backup.name = "SettingsService"
	_ss_backup = null
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _swap_in_test_settings() -> Node:
	var existing: Node = root.get_node_or_null("SettingsService")
	if existing != null and _ss_backup == null:
		_ss_backup = existing
		existing.name = "_SettingsServiceBackup"
	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_cleanup_nodes.append(ss)
	return ss


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("--- Running test_p6_stage4_settings_tabs.gd ---")
	await process_frame
	var ss: Node = _swap_in_test_settings()
	await process_frame

	var scr: Control = SettingsScreenScript.new()
	scr.visible = true
	root.add_child(scr)
	_cleanup_nodes.append(scr)
	await process_frame

	# 1. Камера и HUD: SpawnPitchPreview, Crosshair (спойлер свёрнут), HudSettingsPanel (16:9 AspectRatioContainer)
	scr.select_section("camera_hud")
	await process_frame
	var cam_page: Control = scr._section_pages.get("camera_hud") as Control
	if not _check(cam_page != null and cam_page is TabContainer, "camera_hud page must be TabContainer"):
		return
	var previews: Array = cam_page.find_children("", "SpawnPitchPreview", true, false)
	if not _check(previews.size() == 1, "camera_hud must contain SpawnPitchPreview"):
		return

	# Tilt работает в PAUSE_SOLO и обновляет SettingsService
	scr.set_context(SettingsScreenScript.Context.PAUSE_SOLO)
	var tilt_sliders: Array = []
	for s in cam_page.find_children("", "HSlider", true, false):
		var hs := s as HSlider
		if hs != null and is_equal_approx(hs.min_value, 0.0) and is_equal_approx(hs.max_value, 65.0) and is_equal_approx(hs.step, 1.0):
			tilt_sliders.append(hs)
	if not _check(tilt_sliders.size() == 1, "camera_hud must have Tilt slider 0..65"):
		return
	(tilt_sliders[0] as HSlider).value = 42.0
	if not _check(is_equal_approx(float(ss.camera_angle), 42.0), "Tilt slider must update SettingsService.camera_angle in PAUSE_SOLO"):
		return

	var xh_panel: Control = null
	var hud_panel: Control = null
	for ch in cam_page.get_children():
		if ch.get_script() == CrosshairSettingsPanelScript:
			xh_panel = ch as Control
		elif ch.get_script() == HudSettingsPanelScript:
			hud_panel = ch as Control
	if not _check(xh_panel != null and xh_panel.advanced_section != null, "CrosshairSettingsPanel must expose advanced_section"):
		return
	if not _check(not xh_panel.advanced_section.expanded, "CrosshairSettingsPanel.advanced_section must start collapsed"):
		return
	if not _check(hud_panel != null, "camera_hud must embed HudSettingsPanel"):
		return
	var hud_aspect := hud_panel.find_child("PreviewAspectContainer", true, false) as AspectRatioContainer
	if not _check(hud_aspect != null and absf(hud_aspect.ratio - (16.0 / 9.0)) < 0.02, "HudSettingsPanel must wrap preview in 16:9 AspectRatioContainer"):
		return
	if not _check(hud_panel._preview_clip != null and (hud_panel._preview_clip.size_flags_horizontal & Control.SIZE_EXPAND_FILL) != 0, "HudSettingsPanel._preview_clip must expand horizontally"):
		return

	# 2. Экран и графика: спойлер расширенных свёрнут по умолчанию + поиск раскрывает его
	scr.set_context(SettingsScreenScript.Context.MAIN_MENU)
	var gfx_page: Control = scr._section_pages.get("graphics") as Control
	var gfx_adv := gfx_page.find_child("GraphicsAdvancedSection", true, false) as CollapsibleSectionScript
	if not _check(gfx_adv != null and not gfx_adv.expanded, "GraphicsAdvancedSection must start collapsed"):
		return
	var hits_vsync: Array[Dictionary] = scr.search_settings("vsync")
	if not _check(not hits_vsync.is_empty() and str(hits_vsync[0].get("section_id", "")) == "graphics", "Search 'vsync' must find graphics entry"):
		return
	scr.open_search_result(hits_vsync[0])
	if not _check(scr.active_section_id == "graphics" and gfx_adv.expanded, "open_search_result('vsync') must switch to graphics and expand GraphicsAdvancedSection"):
		return

	# 3. Звук: SoundSettingsPanel спойлер свёрнут по умолчанию; FlightSoundSettingsPanel доступен в паузе
	var snd_panel_nodes: Array = scr.find_children("", "ScrollContainer", true, false)
	var snd_panel: Control = null
	var flight_snd: Control = null
	for n in snd_panel_nodes:
		if n.get_script() == SoundSettingsPanelScript:
			snd_panel = n as Control
		elif n.get_script() == FlightSoundSettingsPanelScript:
			flight_snd = n as Control
	if not _check(snd_panel != null and snd_panel.advanced_effects_section != null, "SoundSettingsPanel must expose advanced_effects_section"):
		return
	if not _check(not snd_panel.advanced_effects_section.expanded, "SoundSettingsPanel.advanced_effects_section must start collapsed"):
		return
	if not _check(flight_snd != null and flight_snd.process_mode == Node.PROCESS_MODE_ALWAYS, "FlightSoundSettingsPanel must have PROCESS_MODE_ALWAYS for pause mode"):
		return
	scr.set_context(SettingsScreenScript.Context.PAUSE_SOLO)
	scr.open_tab("flight_sound")
	if not _check(scr.active_section_id == "audio" and scr._audio_tabs.current_tab == 1 and not scr._audio_tabs.is_tab_hidden(1), "Flight sound subtab must be accessible in PAUSE_SOLO"):
		return

	# 4. Игра и профиль: крупное превью Карты мира (>= 280px) и контекстное скрытие
	scr.set_context(SettingsScreenScript.Context.MAIN_MENU)
	var gp_page: Control = scr._section_pages.get("gameplay") as Control
	var wm_prev := gp_page.find_child("WorldMapPreviewPanel", true, false) as PanelContainer
	if not _check(wm_prev != null and wm_prev.custom_minimum_size.y >= 280.0, "WorldMapPreviewPanel must have large height (>= 280 px), got %s" % str(wm_prev.custom_minimum_size if wm_prev else Vector2.ZERO)):
		return
	var hits_rings: Array[Dictionary] = scr.search_settings("кольца")
	if not _check(not hits_rings.is_empty() and str(hits_rings[0].get("section_id", "")) == "gameplay", "Search 'кольца' must match freeze rings in gameplay"):
		return

	# 5. Система и справка: 4 подвкладки, карточка GEPRC Mark5 6S, полная справка, лимиты
	var sys_tabs: TabContainer = scr._system_tabs
	if not _check(sys_tabs != null and sys_tabs.get_tab_count() == 4, "SystemSubTabs must have 4 subtabs"):
		return
	var drone_slot := sys_tabs.find_child("DronePhotoSlot", true, false)
	if not _check(drone_slot != null, "System drone tab must contain DronePhotoSlot"):
		return
	var hits_help_modes: Array[Dictionary] = scr.search_settings("режимы")
	if not _check(not hits_help_modes.is_empty() and str(hits_help_modes[0].get("section_id", "")) == "system", "Search 'режимы' must match full help in system"):
		return
	var hits_facts: Array[Dictionary] = scr.search_settings("mark5")
	if not _check(not hits_facts.is_empty() and str(hits_facts[0].get("section_id", "")) == "system", "Search 'mark5' must match GEPRC Mark5 card"):
		return

	# 6. Покрытие подсказками InfoTipButton во всех новых разделах
	var tip_count: int = 0
	for b in scr.find_children("", "Button", true, false):
		if b.get_script() == InfoTipButtonScript:
			tip_count += 1
	if not _check(tip_count >= 12, "SettingsScreen must have rich InfoTipButton coverage (>= 12), got %d" % tip_count):
		return

	_cleanup()
	print("✅ test_p6_stage4_settings_tabs.gd PASSED")
	quit(0)
