extends SceneTree
## Автотест Этапа 2 П7: редактор HUD (Acid Volt), чистка дублей в Камера и HUD, привязка и debounce.

const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const SettingsScreenScript := preload("res://ui/settings/settings_screen.gd")
const HudSettingsPanelScript := preload("res://ui/components/hud_settings_panel.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")

const TEST_CFG := "user://test_p7_stage2_hud_editor.cfg"

var _cleanup_nodes: Array[Node] = []
var _ss_backup: Node = null
var _prev_play_mode: int = GameRulesScript.PlayMode.FOOTBALL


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
	GameRulesScript.play_mode = _prev_play_mode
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
	print("--- Running test_p7_stage2_hud_editor.gd ---")
	_prev_play_mode = GameRulesScript.play_mode
	await process_frame
	var ss: Node = _swap_in_test_settings()
	await process_frame

	# 1. Переключатель режимов и изоляция hit-test
	var panel: Control = HudSettingsPanelScript.new()
	panel.size = Vector2(1180.0, 660.0)
	root.add_child(panel)
	_cleanup_nodes.append(panel)
	await process_frame

	panel.set_preview_mode("football")
	if not _check(panel._pv_football.visible and not panel._pv_duel.visible and not panel._pv_minimap.visible and not panel._pv_freeze_top.visible, "Football mode shows only football score among mode widgets"):
		return
	var fb_center: Vector2 = panel._get_preview_widget_rect("football_score").get_center()
	panel.set_preview_mode("duel")
	if not _check(panel._pv_duel.visible and not panel._pv_football.visible and not panel._pv_minimap.visible, "Duel mode hides football and minimap"):
		return
	if not _check(panel._hit_test_widget(fb_center) != "football_score", "Hidden football_score must not be hit-tested in duel mode"):
		return

	panel.set_preview_mode("freeze")
	if not _check(panel._pv_minimap.visible and panel._pv_freeze_top.visible and not panel._pv_football.visible and not panel._pv_duel.visible, "Freeze mode shows minimap and freeze top bar preview"):
		return
	var mm_found: bool = false
	for i in range(panel._opt_active_widget.item_count):
		if panel._opt_active_widget.get_item_text(i).contains("Миникарта"):
			mm_found = true
			break
	if not _check(mm_found, "Freeze mode active widget list includes minimap"):
		return

	panel.set_preview_mode("all")
	if not _check(panel._pv_football.visible and panel._pv_duel.visible and panel._pv_minimap.visible and panel._pv_freeze_top.visible, "All mode shows every mode widget"):
		return

	# 2. Пресеты и подтверждение сброса через AcidConfirmDialog
	panel.apply_preset("compact")
	if not _check(is_equal_approx(float(ss.get_hud_widget_cfg("hp")["scale"]), 0.85) and is_equal_approx(float(ss.get_hud_widget_cfg("hp")["alpha"]), 0.90), "Compact preset sets scale=0.85 alpha=0.90"):
		return
	panel.apply_preset("minimal")
	if not _check(is_equal_approx(float(ss.get_hud_widget_cfg("hp")["scale"]), 0.75) and is_equal_approx(float(ss.get_hud_widget_cfg("chat")["alpha"]), 0.55), "Minimal preset sets hp scale=0.75 and secondary alpha=0.55"):
		return

	panel._btn_reset_all.pressed.emit()
	await process_frame
	if not _check(panel._confirm_reset_dialog.is_dialog_open(), "Reset all button opens AcidConfirmDialog"):
		return
	if not _check(is_equal_approx(float(ss.get_hud_widget_cfg("hp")["scale"]), 0.75), "Values stay intact until confirm dialog is accepted"):
		return
	panel._confirm_reset_dialog.confirmed.emit()
	await process_frame
	if not _check(is_equal_approx(float(ss.get_hud_widget_cfg("hp")["scale"]), 1.0) and is_equal_approx(float(ss.get_hud_widget_cfg("chat")["alpha"]), 1.0), "Accepting AcidConfirmDialog resets all HUD widgets"):
		return

	# 3. Магнитная привязка 8 px с направляющими
	panel._select_widget_by_id("speed")
	var spd_rect: Rect2 = panel._get_preview_widget_rect("speed")
	var spd_center: Vector2 = spd_rect.get_center()
	var mb_down := InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = spd_center
	panel._on_editor_overlay_gui_input(mb_down)

	var mm_snap := InputEventMouseMotion.new()
	mm_snap.position = spd_center + Vector2(14.0, 0.0) # base x=16 + 14 = 30 -> прилипает к HUD_SAFE_MARGIN=32
	panel._on_editor_overlay_gui_input(mm_snap)
	if not _check(is_equal_approx(panel._snap_guide_x, float(UI.HUD_SAFE_MARGIN)), "Snap guide X locks to HUD_SAFE_MARGIN (32 px), got %s" % str(panel._snap_guide_x)):
		return
	if not _check(is_equal_approx((ss.get_hud_widget_cfg("speed")["offset"] as Vector2).x, 16.0), "Snapped speed offset.x == 16.0"):
		return

	panel._chk_snap.button_pressed = false
	panel._on_editor_overlay_gui_input(mm_snap)
	if not _check(panel._snap_guide_x < 0.0 and is_equal_approx((ss.get_hud_widget_cfg("speed")["offset"] as Vector2).x, 14.0), "Disabling snap toggle allows free offset without guide"):
		return

	var mb_up := InputEventMouseButton.new()
	mb_up.button_index = MOUSE_BUTTON_LEFT
	mb_up.pressed = false
	mb_up.position = mm_snap.position
	panel._on_editor_overlay_gui_input(mb_up)
	panel._chk_snap.button_pressed = true
	ss.reset_all_hud_widgets(true)

	# 4. Отложенное сохранение (drag_ended / debounce)
	var abs_cfg: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_cfg):
		DirAccess.remove_absolute(abs_cfg)
	panel._select_widget_by_id("hp")
	panel._sl_w_scale.value = 1.35
	panel._sl_w_alpha.value = 0.65
	await process_frame
	if not _check(is_equal_approx(float(ss.get_hud_widget_cfg("hp")["scale"]), 1.35), "Slider updates SettingsService in memory immediately"):
		return
	if not _check(not FileAccess.file_exists(abs_cfg), "Slider value_changed must not write settings.cfg on every tick"):
		return
	panel._sl_w_alpha.drag_ended.emit(true)
	if not _check(FileAccess.file_exists(abs_cfg), "Slider drag_ended flushes pending save to disk"):
		return

	# 5. Ноль перерисовок при скрытии
	panel.visible = false
	await process_frame
	var prev_hp_alpha: float = panel._pv_hp.modulate.a
	ss.set_hud_widget_cfg("hp", {"alpha": 0.35}, false)
	panel._on_external_settings_changed()
	if not _check(panel._dirty_while_hidden and is_equal_approx(panel._pv_hp.modulate.a, prev_hp_alpha), "Hidden HudSettingsPanel skips preview redraw and marks dirty"):
		return
	panel.visible = true
	await process_frame
	if not _check(not panel._dirty_while_hidden and is_equal_approx(panel._pv_hp.modulate.a, 0.35), "Showing HudSettingsPanel applies deferred update"):
		return

	# 6. Проверка на 1280x720 в SettingsScreen: чистка дублей в Камера и HUD, поиск и отсутствие StyleBoxFlat
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(sv)
	_cleanup_nodes.append(sv)

	var scr: Control = SettingsScreenScript.new()
	scr.visible = true
	sv.add_child(scr)
	await process_frame
	scr.select_section("camera_hud")
	await process_frame

	var cam_tabs := scr._section_pages.get("camera_hud") as TabContainer
	if not _check(cam_tabs != null, "camera_hud TabContainer exists"):
		return
	var tab0 := cam_tabs.get_tab_control(0)
	var has_dup_scale_lbl: bool = false
	for lbl_node in tab0.find_children("", "Label", true, false):
		var t: String = (lbl_node as Label).text
		if t.contains("Размер чата") or t.contains("Размер килл-таба") or t.contains("Размер HP"):
			has_dup_scale_lbl = true
			break
	if not _check(not has_dup_scale_lbl, "Camera & HUD tab must not contain duplicate size sliders"):
		return

	var open_hud_btn := tab0.find_child("OpenHudEditorButton", true, false) as Button
	if not _check(open_hud_btn != null and open_hud_btn.size.y >= float(UI.MIN_CLICK_H), "OpenHudEditorButton exists with height >= MIN_CLICK_H"):
		return
	open_hud_btn.pressed.emit()
	await process_frame
	if not _check(cam_tabs.current_tab == 2, "OpenHudEditorButton switches to HUD Editor subtab (2)"):
		return

	for q in ["размер чата", "килл-таб", "hp"]:
		var hits: Array[Dictionary] = scr.search_settings(q)
		if not _check(not hits.is_empty() and str(hits[0].get("section_id", "")) == "camera_hud" and int(hits[0].get("subtab_index", -1)) == 2, "Search '%s' opens HUD Editor subtab (2)" % q):
			return

	var hud_in_scr := cam_tabs.get_tab_control(2) as Control
	var bad_btn: String = ""
	for b in hud_in_scr.find_children("", "Button", true, false):
		var btn := b as Button
		if btn != null and btn.is_visible_in_tree() and btn.size.y < float(UI.MIN_CLICK_H) - 0.5:
			bad_btn = "%s (h=%.1f)" % [btn.name, btn.size.y]
			break
	if not _check(bad_btn.is_empty(), "All visible buttons in HudSettingsPanel at 1280x720 must be >= MIN_CLICK_H, bad: %s" % bad_btn):
		return

	var flat_node: String = ""
	for c in hud_in_scr.find_children("", "PanelContainer", true, false) + hud_in_scr.find_children("", "Panel", true, false):
		var ctrl := c as Control
		if ctrl == null or ctrl.name == "_focus" or str(ctrl.get_path()).contains("PopupMenu"):
			continue
		if ctrl.has_theme_stylebox_override("panel"):
			if ctrl.get_theme_stylebox("panel") is StyleBoxFlat:
				flat_node = str(ctrl.get_path())
				break
	if not _check(flat_node.is_empty(), "HudSettingsPanel must not use raw StyleBoxFlat overrides (found: %s)" % flat_node):
		return

	_cleanup()
	print("✅ test_p7_stage2_hud_editor.gd PASSED")
	quit(0)
