extends SceneTree

# ==============================================================================
# test_stage5_simple_flight_hud.gd: Тест Этапа 5 (упрощённый HUD полёта)
# ==============================================================================

const DroneScene := preload("res://scenes/player_drone.tscn")
const ArenaScene := preload("res://maps/test_arena/map.tscn")
const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const MainMenuScript := preload("res://scripts/ui/main_menu.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _is_node_hidden(n: Node) -> bool:
	if n == null:
		return true
	if n is CanvasItem:
		return not (n as CanvasItem).visible
	return true

func _initialize() -> void:
	await process_frame
	print("\n" + "=".repeat(54))
	print("   STAGE 5 SIMPLE FLIGHT HUD VERIFICATION")
	print("=".repeat(54))

	var gr: Node = root.get_node_or_null("GameRules")
	var ss: Node = root.get_node_or_null("SettingsService")
	var prev_play_mode: int = int(gr.play_mode) if gr else 0
	var prev_solo_mode: bool = bool(ss.is_solo_mode) if ss else false
	var prev_sys_info: bool = bool(ss.show_system_info) if ss else false
	if ss:
		ss.show_system_info = false

	# 1. Простой HUD в режиме футбола
	if gr:
		gr.play_mode = gr.PlayMode.FOOTBALL
	var host := Node3D.new()
	root.add_child(host)

	var drone_simple = DroneScene.instantiate()
	drone_simple.set("simple_flight_hud", true)
	drone_simple.set("simple_flight_exit_hint", "[F] / Esc — вернуться в редактор")
	host.add_child(drone_simple)

	var hud: Node = drone_simple.get_node_or_null("HUD")
	if not _check(hud != null, "PlayerDrone HUD missing"): return

	var xh := hud.get_node_or_null("Reticle/CrosshairView") as Control
	var spd := hud.get_node_or_null("SpeedHudPlate") as Control
	var st_l := drone_simple.mod_hud._stick_left_dot as Control
	var st_r := drone_simple.mod_hud._stick_right_dot as Control
	var exit_p := hud.get_node_or_null("SimpleFlightExitHint") as Control
	if not _check(xh != null and xh.visible, "CrosshairView must be visible in simple_flight_hud (xh=%s, children=%s)" % [str(xh), str(hud.get_children().map(func(c): return c.name))]): return
	if not _check(spd != null and spd.visible, "SpeedHudPlate must be visible in simple_flight_hud"): return
	if not _check(st_l != null and st_l.visible and st_r != null and st_r.visible, "Stick HUD must be visible in simple_flight_hud"): return
	if not _check(exit_p != null and exit_p.visible, "SimpleFlightExitHint must be visible in simple_flight_hud"): return
	if not _check(drone_simple._simple_flight_exit_lbl.text == "[F] / Esc — вернуться в редактор", "Exit hint text mismatch"): return

	var hp_w := hud.get_node_or_null("HealthWidgetBottomRight") as Control
	if not _check(hp_w != null and hp_w.visible, "HealthWidgetBottomRight must be visible in simple_flight_hud"): return
	var hp_lbl := hp_w.find_child("LblHpNum", true, false) as Label
	if not _check(hp_lbl != null and hp_lbl.text == "100", "HealthWidgetBottomRight initial HP text must be 100"): return
	drone_simple.current_hp = 42.0
	drone_simple.update_hp_display()
	if not _check(hp_lbl.text == "42", "HealthWidgetBottomRight must update HP text in simple_flight_hud (got %s)" % hp_lbl.text): return
	drone_simple.current_hp = 100.0
	drone_simple.update_hp_display()
	if not _check(hp_lbl.text == "100", "HealthWidgetBottomRight must restore HP text to 100"): return

	for hidden_name in ["HealthBarUI", "HudFrameOverlay", "TeamScoreSidePanel", "EnergyCargoUI", "DuelScoreHUD", "KillFeed", "TeamSelectScreen", "InGameScoreboard", "EndGameScoreboard", "BaseWaypointMarkers", "ChannelingUI", "MatchEndUI", "SystemHintLabel", "ChatRoot"]:
		if not _check(_is_node_hidden(hud.get_node_or_null(hidden_name)), "%s must be hidden in simple_flight_hud" % hidden_name): return
	if not _check(_is_node_hidden(hud.get_node_or_null("Reticle/CarryRing")), "CarryRing must be hidden"): return
	if not _check(_is_node_hidden(hud.get_node_or_null("Reticle/BallDirArrow")), "BallDirArrow must be hidden"): return

	# Попытки вызвать матчевые функции не должны открывать скрытый HUD
	drone_simple.toggle_team_select()
	drone_simple._show_in_game_scoreboard(true)
	drone_simple.update_football_ui(0.016)
	if not _check(_is_node_hidden(hud.get_node_or_null("TeamSelectScreen")), "toggle_team_select leaked in simple_flight_hud"): return
	if not _check(_is_node_hidden(hud.get_node_or_null("InGameScoreboard")), "scoreboard leaked in simple_flight_hud"): return

	# Пустая подсказка выхода (режим спринта в редакторе) скрывает плашку выхода
	drone_simple.set("simple_flight_exit_hint", "")
	if not _check(_is_node_hidden(hud.get_node_or_null("SimpleFlightExitHint")), "Empty exit hint must hide SimpleFlightExitHint"): return

	drone_simple.queue_free()

	# 2. Простой HUD в режиме дуэли (не должно быть дуэльных шкал, баннеров и кольца роли)
	if gr:
		gr.play_mode = gr.PlayMode.DUEL
	var drone_duel_simple = DroneScene.instantiate()
	drone_duel_simple.set("simple_flight_hud", true)
	host.add_child(drone_duel_simple)
	var hud_ds: Node = drone_duel_simple.get_node_or_null("HUD")
	var xh_ds := hud_ds.get_node_or_null("Reticle/CrosshairView")
	if not _check(xh_ds != null and str(xh_ds.get("_duel_team")) == "", "Duel crosshair ring must be suppressed in simple_flight_hud"): return
	if not _check(_is_node_hidden(hud_ds.get_node_or_null("DuelScoreHUD")), "DuelScoreHUD must be hidden in simple_flight_hud"): return
	drone_duel_simple._show_duel_role_banner("orange", "TEST")
	if not _check(drone_duel_simple._duel_role_banner == null or not drone_duel_simple._duel_role_banner.visible, "DuelRoleBanner must not show in simple_flight_hud"): return
	drone_duel_simple.queue_free()

	# 3. Обычный матч (simple_flight_hud = false) сохраняет стандартный HUD и динамическое переключение
	if gr:
		gr.play_mode = gr.PlayMode.FOOTBALL
	var drone_std = DroneScene.instantiate()
	host.add_child(drone_std)
	var hud_std: Node = drone_std.get_node_or_null("HUD")
	if not _check(hud_std.get_node_or_null("HealthWidgetBottomRight") != null and hud_std.get_node_or_null("HealthWidgetBottomRight").visible, "Standard HP widget missing/hidden"): return
	if not _check(hud_std.get_node_or_null("TeamScoreSidePanel") != null and hud_std.get_node_or_null("TeamScoreSidePanel").visible, "Standard TeamScoreSidePanel missing/hidden"): return
	if not _check(hud_std.get_node_or_null("BaseWaypointMarkers") != null and hud_std.get_node_or_null("BaseWaypointMarkers").visible, "Standard BaseWaypointMarkers missing/hidden"): return
	if not _check(_is_node_hidden(hud_std.get_node_or_null("SimpleFlightExitHint")), "SimpleFlightExitHint must not show in standard match"): return

	drone_std.set("simple_flight_hud", true)
	if not _check(_is_node_hidden(hud_std.get_node_or_null("TeamScoreSidePanel")), "Dynamic toggle true must hide TeamScoreSidePanel"): return
	if not _check(hud_std.get_node_or_null("HealthWidgetBottomRight") != null and hud_std.get_node_or_null("HealthWidgetBottomRight").visible, "Dynamic toggle true must keep HealthWidgetBottomRight visible"): return
	if not _check(hud_std.get_node_or_null("SimpleFlightExitHint") != null and hud_std.get_node_or_null("SimpleFlightExitHint").visible, "Dynamic toggle true must show SimpleFlightExitHint"): return
	drone_std.set("simple_flight_hud", false)
	if not _check(hud_std.get_node_or_null("TeamScoreSidePanel").visible, "Dynamic toggle false must restore TeamScoreSidePanel"): return
	if not _check(hud_std.get_node_or_null("HealthWidgetBottomRight").visible, "Dynamic toggle false must restore HealthWidgetBottomRight"): return
	if not _check(_is_node_hidden(hud_std.get_node_or_null("SimpleFlightExitHint")), "Dynamic toggle false must hide SimpleFlightExitHint"): return
	drone_std.queue_free()

	# 4. Проброс simple_flight_hud через TestArena -> PlayerDrone (true и false)
	var arena := ArenaScene.instantiate()
	arena.custom_mode = true
	arena.simple_flight_hud = true
	host.add_child(arena)
	var arena_drone := arena.get_node_or_null("PlayerDrone")
	if not _check(arena_drone != null and bool(arena_drone.get("simple_flight_hud")), "TestArena failed to propagate simple_flight_hud to PlayerDrone"): return
	arena.queue_free()

	var arena_std := ArenaScene.instantiate()
	arena_std.custom_mode = true
	host.add_child(arena_std)
	var arena_std_drone := arena_std.get_node_or_null("PlayerDrone")
	if not _check(arena_std_drone != null and not bool(arena_std_drone.get("simple_flight_hud")), "Default TestArena must keep simple_flight_hud = false"): return
	arena_std.queue_free()
	host.queue_free()

	# 5. Флаг CustomMapIO.pending_simple_flight и методы MainMenu
	if not _check("pending_simple_flight" in CustomMapIO, "CustomMapIO.pending_simple_flight missing"): return
	var mm = MainMenuScript.new()
	if not _check(mm.has_method("_on_workshop_play") and mm.has_method("_start_custom"), "MainMenu workshop methods missing"): return
	mm.free()

	CustomMapIO.pending_mode = ""
	CustomMapIO.pending_path = ""
	CustomMapIO.pending_name = ""
	CustomMapIO.pending_simple_flight = false
	if gr:
		gr.play_mode = prev_play_mode
	if ss:
		ss.is_solo_mode = prev_solo_mode
		ss.show_system_info = prev_sys_info

	print("✅ ALL STAGE 5 SIMPLE FLIGHT HUD CHECKS PASSED!")
	quit(0)
