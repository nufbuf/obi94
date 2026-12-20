extends SceneTree

const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const KillFeedScript = preload("res://ui/kill_feed.gd")
const HudSettingsPanelScript = preload("res://ui/components/hud_settings_panel.gd")
const GameRulesScript = preload("res://autoload/game_rules.gd")
const DroneScene = preload("res://scenes/player_drone.tscn")

const TEST_CFG := "user://test_p4_stage5_hud_layout.cfg"
const TEST_V1_CFG := "user://test_p4_stage5_v1_mig.cfg"

var _failed: int = 0
var _nodes_to_free: Array[Node] = []
var _autoload_ss_backup: Node = null
var _prev_play_mode: int = GameRulesScript.PlayMode.FOOTBALL


func _cleanup() -> void:
	for n in _nodes_to_free:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	if _autoload_ss_backup != null and is_instance_valid(_autoload_ss_backup):
		_autoload_ss_backup.name = "SettingsService"
	_autoload_ss_backup = null
	GameRulesScript.play_mode = _prev_play_mode
	for p in [TEST_CFG, TEST_V1_CFG]:
		var abs_path: String = ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)


func _check(cond: bool, msg: String) -> bool:
	if cond:
		print("✓ " + msg)
		return true
	printerr("❌ FAIL: " + msg)
	_failed += 1
	return false


func _swap_in_test_settings(cfg_path: String = TEST_CFG) -> Node:
	var existing := root.get_node_or_null("SettingsService")
	if existing != null and _autoload_ss_backup == null:
		_autoload_ss_backup = existing
		existing.name = "_SettingsServiceBackup"
	elif existing != null and existing != _autoload_ss_backup:
		existing.name = "_OldTestSS"
	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = cfg_path
	root.add_child(ss)
	_nodes_to_free.append(ss)
	return ss


func _init() -> void:
	print("--- Running test_p4_stage5_hud_layout.gd ---")
	_prev_play_mode = GameRulesScript.play_mode
	await process_frame
	_cleanup()

	# 1. Дефолты и список из 11 виджетов
	var ss: Node = _swap_in_test_settings(TEST_CFG)
	await process_frame
	_check(SettingsServiceScript.HUD_WIDGET_IDS.size() == 11, "Expected 11 HUD_WIDGET_IDS")
	for wid in SettingsServiceScript.HUD_WIDGET_IDS:
		var cfg: Dictionary = ss.get_hud_widget_cfg(wid)
		_check(is_equal_approx(float(cfg.get("scale", 0.0)), 1.0), "Default scale == 1.0 for %s" % wid)
		_check(is_equal_approx(float(cfg.get("alpha", 0.0)), 1.0), "Default alpha == 1.0 for %s" % wid)
		_check(cfg.get("offset", Vector2.ONE) == Vector2.ZERO, "Default offset == Vector2.ZERO for %s" % wid)

	# 2. Запись, зажим границ и сохранение/перезагрузка
	var saved_hp: Dictionary = ss.set_hud_widget_cfg("hp", {"scale": 1.35, "alpha": 0.45, "offset": Vector2(-120.0, -80.0)}, true)
	_check(is_equal_approx(float(saved_hp["scale"]), 1.35) and is_equal_approx(float(saved_hp["alpha"]), 0.45), "set_hud_widget_cfg stores scale/alpha for hp")
	_check((saved_hp["offset"] as Vector2).is_equal_approx(Vector2(-120.0, -80.0)), "Valid hp offset preserved")

	# Экстремальные значения должны зажиматься
	var clamped_speed: Dictionary = ss.set_hud_widget_cfg("speed", {"scale": 5.0, "alpha": 0.01, "offset": Vector2(-9999.0, 9999.0)}, true)
	_check(is_equal_approx(float(clamped_speed["scale"]), 2.0), "Scale clamped to <= 2.0")
	_check(is_equal_approx(float(clamped_speed["alpha"]), 0.1), "Alpha clamped to >= 0.1")
	var spd_off: Vector2 = clamped_speed["offset"]
	var spd_base: Rect2 = SettingsServiceScript.HUD_WIDGET_BASE_RECTS["speed"]
	var spd_piv: Vector2 = SettingsServiceScript.HUD_WIDGET_PIVOTS["speed"]
	var spd_origin: Vector2 = spd_base.position + spd_piv - spd_piv * 2.0 + spd_off
	var spd_end: Vector2 = spd_origin + spd_base.size * 2.0
	_check(spd_origin.x >= SettingsServiceScript.HUD_WIDGET_SAFE_MARGIN - 0.01 and spd_end.y <= 1080.0 - SettingsServiceScript.HUD_WIDGET_SAFE_MARGIN + 0.01, "Offset clamped inside 1920x1080 screen bounds")

	# Зажим на меньшем экране (1280x720)
	var vp_small := Vector2(1280.0, 720.0)
	var small_off: Vector2 = ss.clamp_control_offset_to_viewport(Vector2(16.0, 600.0), Vector2(220.0, 110.0), Vector2(0.0, 110.0), 1.5, Vector2(-300.0, 300.0), vp_small)
	var small_origin := Vector2(16.0, 600.0) + Vector2(0.0, 110.0) - Vector2(0.0, 110.0) * 1.5 + small_off
	var small_end := small_origin + Vector2(220.0, 110.0) * 1.5
	_check(small_origin.x >= 7.99 and small_end.x <= 1272.01 and small_origin.y >= 7.99 and small_end.y <= 712.01, "Viewport clamp keeps widget inside 1280x720")

	# Настройка оставшихся виджетов (в т.ч. независимых дуэльных плашек) и перезагрузка с диска
	ss.set_hud_widget_cfg("sticks", {"scale": 0.85, "alpha": 0.70, "offset": Vector2(40.0, -30.0)}, true)
	ss.set_hud_widget_cfg("football_score", {"scale": 1.15, "alpha": 0.60, "offset": Vector2(20.0, 50.0)}, true)
	ss.set_hud_widget_cfg("duel_self", {"scale": 0.90, "alpha": 0.80, "offset": Vector2(-50.0, -40.0)}, true)
	ss.set_hud_widget_cfg("duel_opp", {"scale": 1.10, "alpha": 0.70, "offset": Vector2(35.0, -25.0)}, true)
	ss.set_hud_widget_cfg("duel_timer", {"scale": 1.20, "alpha": 0.90, "offset": Vector2(0.0, -60.0)}, true)
	ss.set_hud_widget_cfg("duel_bounty", {"scale": 0.80, "alpha": 0.75, "offset": Vector2(15.0, -45.0)}, true)
	ss.set_hud_widget_cfg("duel_slowdown", {"scale": 0.95, "alpha": 0.65, "offset": Vector2(-20.0, 10.0)}, true)
	ss.set_hud_widget_cfg("chat", {"scale": 1.25, "alpha": 0.55, "offset": Vector2(30.0, -20.0)}, true)
	ss.set_hud_widget_cfg("killfeed", {"scale": 0.75, "alpha": 0.65, "offset": Vector2(-40.0, 25.0)}, true)

	var ss_reload: Node = SettingsServiceScript.new()
	ss_reload.save_path = TEST_CFG
	root.add_child(ss_reload)
	_nodes_to_free.append(ss_reload)
	await process_frame
	var reloaded_chat: Dictionary = ss_reload.get_hud_widget_cfg("chat")
	_check(is_equal_approx(float(reloaded_chat["scale"]), 1.25) and is_equal_approx(float(reloaded_chat["alpha"]), 0.55) and (reloaded_chat["offset"] as Vector2).is_equal_approx(Vector2(30.0, -20.0)), "Reloaded chat hud_layout matches saved values")
	_check(is_equal_approx(float(ss_reload.get_hud_widget_cfg("duel_opp")["scale"]), 1.10) and is_equal_approx(float(ss_reload.get_hud_widget_cfg("duel_timer")["scale"]), 1.20), "Reloaded independent duel widgets keep distinct values")
	_check(is_equal_approx(ss_reload.chat_scale, 1.25) and is_equal_approx(ss_reload.hud_hp_scale, 1.35) and is_equal_approx(ss_reload.killfeed_scale, 0.75), "Legacy scale properties synced on load")

	# 3. Обратная совместимость legacy-полей (включая групповой hud_alpha_duel_score / duel_score)
	ss.hud_hp_scale = 1.65
	ss.killfeed_scale = 1.20
	ss.chat_scale = 0.80
	ss.hud_alpha_sticks = 0.35
	ss.hud_alpha_duel_score = 0.45
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("hp")["scale"]), 1.65), "Setting hud_hp_scale updates hud_layout[hp].scale")
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("killfeed")["scale"]), 1.20), "Setting killfeed_scale updates hud_layout[killfeed].scale")
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("chat")["scale"]), 0.80), "Setting chat_scale updates hud_layout[chat].scale")
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("sticks")["alpha"]), 0.35), "Setting hud_alpha_sticks updates hud_layout[sticks].alpha")
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("duel_timer")["alpha"]), 0.45) and is_equal_approx(float(ss.get_hud_widget_cfg("duel_bounty")["alpha"]), 0.45), "Setting hud_alpha_duel_score updates all 5 duel widgets")

	# 4. Сброс одного элемента и сброс всего HUD
	ss.reset_hud_widget("hp", true)
	var hp_after_reset: Dictionary = ss.get_hud_widget_cfg("hp")
	_check(is_equal_approx(float(hp_after_reset["scale"]), 1.0) and is_equal_approx(float(hp_after_reset["alpha"]), 1.0) and hp_after_reset["offset"] == Vector2.ZERO, "reset_hud_widget resets hp to defaults")
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("chat")["scale"]), 0.80), "reset_hud_widget keeps other widgets intact")

	ss.reset_all_hud_widgets(true)
	for wid in SettingsServiceScript.HUD_WIDGET_IDS:
		var wcfg: Dictionary = ss.get_hud_widget_cfg(wid)
		_check(is_equal_approx(float(wcfg["scale"]), 1.0) and is_equal_approx(float(wcfg["alpha"]), 1.0) and wcfg["offset"] == Vector2.ZERO, "reset_all_hud_widgets resets %s" % wid)

	# 5. Миграция v1 -> v2 (старый конфиг с legacy-полями переносится в hud_layout)
	var cfg_v1 := ConfigFile.new()
	cfg_v1.set_value("meta", "schema_version", 1)
	cfg_v1.set_value("ui", "hud_hp_scale", 1.4)
	cfg_v1.set_value("ui", "killfeed_scale", 1.1)
	cfg_v1.set_value("chat", "scale", 0.9)
	cfg_v1.set_value("hud", "alpha_speed", 0.5)
	cfg_v1.set_value("hud", "alpha_football_score", 0.6)
	cfg_v1.set_value("audio", "audio_calibrated_v4", true)
	cfg_v1.save(TEST_V1_CFG)

	var ss_mig: Node = SettingsServiceScript.new()
	ss_mig.save_path = TEST_V1_CFG
	root.add_child(ss_mig)
	_nodes_to_free.append(ss_mig)
	await process_frame
	_check(is_equal_approx(float(ss_mig.get_hud_widget_cfg("hp")["scale"]), 1.4), "v1 migration/load populates hp scale in hud_layout")
	_check(is_equal_approx(float(ss_mig.get_hud_widget_cfg("killfeed")["scale"]), 1.1), "v1 migration/load populates killfeed scale in hud_layout")
	_check(is_equal_approx(float(ss_mig.get_hud_widget_cfg("chat")["scale"]), 0.9), "v1 migration/load populates chat scale in hud_layout")
	_check(is_equal_approx(float(ss_mig.get_hud_widget_cfg("speed")["alpha"]), 0.5), "v1 migration/load populates speed alpha in hud_layout")
	_check(is_equal_approx(float(ss_mig.get_hud_widget_cfg("football_score")["alpha"]), 0.6), "v1 migration/load populates football_score alpha in hud_layout")

	# 6. Применение к KillFeed
	var kf := KillFeedScript.new()
	root.add_child(kf)
	_nodes_to_free.append(kf)
	await process_frame
	ss.set_hud_widget_cfg("killfeed", {"scale": 1.3, "alpha": 0.55, "offset": Vector2(-50.0, 20.0)}, true)
	await process_frame
	_check(is_equal_approx(kf.scale.x, 1.3) and is_equal_approx(kf.modulate.a, 0.55), "KillFeed applies scale and alpha from hud_layout")
	_check(kf.offset_top > 16.0 and kf.offset_right < -16.0, "KillFeed applies offset from hud_layout")

	# 7. Панель настроек HUD (11 элементов, контролы, превью, сброс)
	var hud_panel := HudSettingsPanelScript.new()
	root.add_child(hud_panel)
	_nodes_to_free.append(hud_panel)
	await process_frame
	_check(hud_panel._opt_widget != null and hud_panel._opt_widget.item_count == 11, "HudSettingsPanel lists all 11 HUD widgets")
	hud_panel._select_widget_by_id("chat")
	hud_panel._sl_w_scale.value = 1.45
	hud_panel._sl_w_alpha.value = 0.65
	hud_panel._sl_w_off_x.value = 40.0
	await process_frame
	var panel_chat: Dictionary = ss.get_hud_widget_cfg("chat")
	_check(is_equal_approx(float(panel_chat["scale"]), 1.45) and is_equal_approx(float(panel_chat["alpha"]), 0.65), "HudSettingsPanel updates SettingsService hud_layout")
	_check(hud_panel._pv_chat != null and is_equal_approx(hud_panel._pv_chat.modulate.a, 0.65) and is_equal_approx(hud_panel._pv_chat.scale.x, 1.45), "HudSettingsPanel updates preview widget")
	hud_panel._on_reset_widget_pressed()
	_check(is_equal_approx(float(ss.get_hud_widget_cfg("chat")["scale"]), 1.0), "HudSettingsPanel reset widget button resets chat")

	# 7b. Интерактивный выбор мышкой, перемещение и ресайз за угловые ручки в мини-HUD
	hud_panel.size = Vector2(1200.0, 700.0)
	await process_frame
	var spd_rect: Rect2 = hud_panel._get_preview_widget_rect("speed")
	var spd_center: Vector2 = spd_rect.get_center()
	var mb_down := InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = spd_center
	hud_panel._on_editor_overlay_gui_input(mb_down)
	_check(hud_panel._selected_widget_id() == "speed", "Click on speed preview selects 'speed' in HudSettingsPanel")

	var mm_move := InputEventMouseMotion.new()
	mm_move.position = spd_center + Vector2(50.0, -40.0)
	hud_panel._on_editor_overlay_gui_input(mm_move)
	var mb_up := InputEventMouseButton.new()
	mb_up.button_index = MOUSE_BUTTON_LEFT
	mb_up.pressed = false
	mb_up.position = mm_move.position
	hud_panel._on_editor_overlay_gui_input(mb_up)
	var moved_spd: Dictionary = ss.get_hud_widget_cfg("speed")
	var moved_off: Vector2 = moved_spd["offset"]
	_check(moved_off.x >= 49.0 and moved_off.y <= -39.0, "Mouse drag moves speed offset in SettingsService (got %s)" % str(moved_off))
	_check(is_equal_approx(hud_panel._sl_w_off_x.value, moved_off.x) and is_equal_approx(hud_panel._sl_w_off_y.value, moved_off.y), "Left panel X/Y sliders sync after mouse drag")

	# Тянем за правый верхний угол (handle 1) наружу для увеличения масштаба
	var spd_rect_moved: Rect2 = hud_panel._get_preview_widget_rect("speed").grow(3.0)
	var tr_corner := Vector2(spd_rect_moved.end.x, spd_rect_moved.position.y)
	var mb_r_down := InputEventMouseButton.new()
	mb_r_down.button_index = MOUSE_BUTTON_LEFT
	mb_r_down.pressed = true
	mb_r_down.position = tr_corner
	hud_panel._on_editor_overlay_gui_input(mb_r_down)
	var mm_resize := InputEventMouseMotion.new()
	mm_resize.position = tr_corner + Vector2(60.0, -30.0)
	hud_panel._on_editor_overlay_gui_input(mm_resize)
	var mb_r_up := InputEventMouseButton.new()
	mb_r_up.button_index = MOUSE_BUTTON_LEFT
	mb_r_up.pressed = false
	mb_r_up.position = mm_resize.position
	hud_panel._on_editor_overlay_gui_input(mb_r_up)
	var resized_sc: float = float(ss.get_hud_widget_cfg("speed")["scale"])
	_check(resized_sc > 1.05, "Dragging corner handle resizes speed widget (scale=%.2f)" % resized_sc)
	_check(is_equal_approx(hud_panel._sl_w_scale.value, resized_sc), "Left panel scale slider syncs after corner resize")

	# Клик и перетаскивание одной дуэльной плашки (duel_bounty) не меняет остальные дуэльные плашки
	var bounty_center: Vector2 = hud_panel._get_preview_widget_rect("duel_bounty").get_center()
	var mb_b_down := InputEventMouseButton.new()
	mb_b_down.button_index = MOUSE_BUTTON_LEFT
	mb_b_down.pressed = true
	mb_b_down.position = bounty_center
	hud_panel._on_editor_overlay_gui_input(mb_b_down)
	_check(hud_panel._selected_widget_id() == "duel_bounty", "Click on duel_bounty preview selects 'duel_bounty'")
	var mm_b_move := InputEventMouseMotion.new()
	mm_b_move.position = bounty_center + Vector2(30.0, -30.0)
	hud_panel._on_editor_overlay_gui_input(mm_b_move)
	var mb_b_up := InputEventMouseButton.new()
	mb_b_up.button_index = MOUSE_BUTTON_LEFT
	mb_b_up.pressed = false
	mb_b_up.position = mm_b_move.position
	hud_panel._on_editor_overlay_gui_input(mb_b_up)
	_check((ss.get_hud_widget_cfg("duel_bounty")["offset"] as Vector2).x > 20.0, "Dragging duel_bounty moves duel_bounty")
	_check(ss.get_hud_widget_cfg("duel_self")["offset"] == Vector2.ZERO and ss.get_hud_widget_cfg("duel_timer")["offset"] == Vector2.ZERO, "Dragging duel_bounty does not move duel_self or duel_timer")
	ss.reset_all_hud_widgets(true)

	# 8. Применение к реальному дрону (футбол + дуэль)
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	var drone := DroneScene.instantiate()
	root.add_child(drone)
	_nodes_to_free.append(drone)
	await process_frame
	var drone_hud := drone.get_node_or_null("HUD")
	_check(drone_hud != null, "Drone HUD instantiated")
	var sticks_root := drone_hud.get_node_or_null("SticksHudRoot") as Control
	var speed_plate := drone_hud.get_node_or_null("SpeedHudPlate") as Control
	var hp_widget := drone_hud.get_node_or_null("HealthWidgetBottomRight") as Control
	var fb_panel := drone_hud.get_node_or_null("TeamScoreSidePanel") as Control
	var chat_root := drone_hud.get_node_or_null("ChatRoot") as Control
	_check(sticks_root != null and speed_plate != null and hp_widget != null and fb_panel != null and chat_root != null, "All football HUD roots exist including SticksHudRoot")

	ss.set_hud_widget_cfg("sticks", {"scale": 1.25, "alpha": 0.5, "offset": Vector2(0.0, -30.0)}, true)
	ss.set_hud_widget_cfg("speed", {"scale": 0.85, "alpha": 0.7, "offset": Vector2(20.0, -15.0)}, true)
	ss.set_hud_widget_cfg("hp", {"scale": 1.2, "alpha": 0.6, "offset": Vector2(-15.0, -25.0)}, true)
	ss.set_hud_widget_cfg("football_score", {"scale": 1.1, "alpha": 0.65, "offset": Vector2(25.0, 0.0)}, true)
	ss.set_hud_widget_cfg("chat", {"scale": 1.15, "alpha": 0.75, "offset": Vector2(20.0, -10.0)}, true)
	await process_frame
	_check(is_equal_approx(sticks_root.scale.x, 1.25) and is_equal_approx(sticks_root.modulate.a, 0.5) and sticks_root.offset_top < -94.0, "SticksHudRoot applies scale, alpha and offset")
	_check(is_equal_approx(speed_plate.scale.x, 0.85) and is_equal_approx(speed_plate.modulate.a, 0.7) and speed_plate.offset_left > 16.0, "SpeedHudPlate applies scale, alpha and offset")
	_check(is_equal_approx(hp_widget.scale.x, 1.2) and is_equal_approx(hp_widget.modulate.a, 0.6) and hp_widget.offset_left < -274.0, "HealthWidgetBottomRight applies scale, alpha and offset")
	_check(is_equal_approx(fb_panel.scale.x, 1.1) and is_equal_approx(fb_panel.modulate.a, 0.65) and fb_panel.offset_left > 16.0, "TeamScoreSidePanel applies scale, alpha and offset")
	_check(is_equal_approx(chat_root.modulate.a, 0.75) and chat_root.offset_left > 16.0, "ChatRoot applies scale, alpha and offset")

	# Дуэльный HUD (5 независимых плашек)
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	drone._ensure_duel_hud_nodes(drone_hud)
	ss.set_hud_widget_cfg("duel_self", {"scale": 1.15, "alpha": 0.60, "offset": Vector2(-20.0, -35.0)}, true)
	ss.set_hud_widget_cfg("duel_opp", {"scale": 0.85, "alpha": 0.45, "offset": Vector2(25.0, -15.0)}, true)
	ss.set_hud_widget_cfg("duel_timer", {"scale": 1.30, "alpha": 0.80, "offset": Vector2(0.0, -40.0)}, true)
	ss.set_hud_widget_cfg("duel_bounty", {"scale": 0.90, "alpha": 0.50, "offset": Vector2(15.0, -25.0)}, true)
	ss.set_hud_widget_cfg("duel_slowdown", {"scale": 1.10, "alpha": 0.70, "offset": Vector2(-20.0, 15.0)}, true)
	await process_frame
	var duel_root := drone_hud.get_node_or_null("DuelScoreHUD") as Control
	var d_self := duel_root.get_node_or_null("DuelSelfScorePanel") as Control if duel_root else null
	var d_opp := duel_root.get_node_or_null("DuelOppScorePanel") as Control if duel_root else null
	var d_timer := duel_root.get_node_or_null("DuelTimerPanel") as Control if duel_root else null
	var d_bounty := duel_root.get_node_or_null("DuelBountyPanel") as Control if duel_root else null
	var d_slow := duel_root.get_node_or_null("DuelSlowdownPanel") as Control if duel_root else null
	_check(duel_root != null and d_self != null and d_opp != null and d_timer != null and d_bounty != null and d_slow != null, "All 5 duel HUD panels exist directly under DuelScoreHUD")
	_check(is_equal_approx(d_self.modulate.a, 0.60) and is_equal_approx(d_self.scale.x, 1.15) and d_self.offset_top < -94.0, "DuelSelfScorePanel applies independent scale, alpha and offset")
	_check(is_equal_approx(d_opp.modulate.a, 0.45) and is_equal_approx(d_opp.scale.x, 0.85) and d_opp.offset_left > 90.0, "DuelOppScorePanel applies independent scale, alpha and offset")
	_check(is_equal_approx(d_timer.modulate.a, 0.80) and is_equal_approx(d_timer.scale.x, 1.30) and d_timer.offset_top < -132.0, "DuelTimerPanel applies independent scale, alpha and offset")
	_check(is_equal_approx(d_bounty.modulate.a, 0.50) and is_equal_approx(d_bounty.scale.x, 0.90) and d_bounty.offset_top < -132.0, "DuelBountyPanel applies independent scale, alpha and offset")
	_check(is_equal_approx(d_slow.modulate.a, 0.70) and is_equal_approx(d_slow.scale.x, 1.10) and d_slow.offset_left < -88.0, "DuelSlowdownPanel applies independent scale, alpha and offset")

	_cleanup()
	if _failed > 0:
		printerr("❌ test_p4_stage5_hud_layout.gd FAILED (%d)" % _failed)
		quit(1)
		return
	print("✓ test_p4_stage5_hud_layout.gd PASSED")
	quit(0)
