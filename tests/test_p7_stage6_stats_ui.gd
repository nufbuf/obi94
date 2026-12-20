extends SceneTree

# ==============================================================================
# test_p7_stage6_stats_ui.gd: Этап 6 П7 — Новый экран Статистики (Acid Volt)
# ==============================================================================

const PlayerCardScreenScene := preload("res://scenes/ui/player_card_screen.tscn")
const StatsServiceScript := preload("res://scripts/autoload/stats_service.gd")
const StoreScript := preload("res://scripts/stats/player_stats_store.gd")
const CalcScript := preload("res://scripts/stats/player_stats_calculator.gd")
const StickHeatmapScript := preload("res://scripts/ui/stick_heatmap_view.gd")

var _nodes_to_free: Array[Node] = []


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _cleanup() -> void:
	for n in _nodes_to_free:
		if n != null and is_instance_valid(n):
			n.free()
	_nodes_to_free.clear()
	for p in [
		"user://test_p7_stage6_ui.obistat",
		"user://test_p7_stage6_ui.obistat.bak",
	]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _make_bins(idx_a: int, count_a: int, ticks: int) -> Array:
	var arr: Array = []
	arr.resize(StoreScript.STICK_BINS)
	arr.fill(0)
	if idx_a >= 0 and idx_a < StoreScript.STICK_CELLS:
		arr[idx_a] = count_a
	arr[StoreScript.STICK_TICKS_IDX] = ticks
	return arr


func _init() -> void:
	print("\n" + "=".repeat(56))
	print("   TESTING P7 STAGE 6: PLAYER CARD STATS UI (ACID VOLT)")
	print("=".repeat(56))

	# --------------------------------------------------------------------------
	# 1. Подготовка тестового StatsService с данными по всем 3 режимам и соло
	# --------------------------------------------------------------------------
	var svc := StatsServiceScript.new()
	svc.name = "StatsService"
	svc.stats_file_path = "user://test_p7_stage6_ui.obistat"
	root.add_child(svc)
	_nodes_to_free.append(svc)

	var now_ts: int = int(Time.get_unix_time_from_system())
	svc.store.data["matches"] = [
		{
			"ts": now_ts - 3600,
			"input": "pad",
			"net": "mp_serious",
			"play_mode": "football",
			"map_id": "arena_1",
			"dur": 240.0,
			"air": 220.0,
			"finished": true,
			"win": "win",
			"score_text": "3:1",
			"goals": 2,
			"assists": 1,
			"poss": 5,
			"poss_sec": 42.0,
			"poss_goals": 2,
			"crashes": 1,
			"clutch": false,
		},
		{
			"ts": now_ts - 2400,
			"input": "pad",
			"net": "mp_casual",
			"play_mode": "duel",
			"map_id": "arena_2",
			"dur": 180.0,
			"air": 170.0,
			"finished": true,
			"win": "win",
			"score_text": "450:320",
			"duel_h_score": 250,
			"duel_h_rounds": 1,
			"duel_v_score": 200,
			"duel_v_rounds": 1,
			"duel_close_sec": 6.5,
			"crashes": 2,
			"clutch": true,
		},
		{
			"ts": now_ts - 1200,
			"input": "kbm",
			"net": "solo",
			"play_mode": "freeze",
			"map_id": "arena_3",
			"dur": 210.0,
			"air": 200.0,
			"finished": true,
			"win": "loss",
			"score_text": "1:2",
			"freeze_freezes": 4,
			"freeze_unfreezes": 2,
			"freeze_times_frozen": 1,
			"freeze_rounds_played": 3,
			"freeze_rounds_won": 1,
			"freeze_hunter_sec": 65.0,
			"crashes": 1,
			"clutch": false,
		},
	]

	# --------------------------------------------------------------------------
	# 2. Инстанцирование на 1280x720 и 1920x1080
	# --------------------------------------------------------------------------
	var screen := PlayerCardScreenScene.instantiate() as PlayerCardScreen
	if screen == null:
		_fail("Failed to instantiate PlayerCardScreen")
		return
	root.add_child(screen)
	_nodes_to_free.append(screen)

	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = sz
		await process_frame
		if screen._avatar_widget == null or not is_instance_valid(screen._avatar_widget):
			_fail("_avatar_widget missing at size %s" % str(sz))
			return
		if screen._radar_chart == null or screen._heatmap_view == null:
			_fail("Core widgets missing at size %s" % str(sz))
			return
		var min_sz: Vector2 = screen.get_combined_minimum_size()
		if min_sz.x > float(sz.x) or min_sz.y > float(sz.y):
			_fail("PlayerCardScreen min size %s exceeds viewport %s" % [str(min_sz), str(sz)])
			return

	# --------------------------------------------------------------------------
	# 3. Переключение Сетевая (+ Все / Обычная / Серьёзная) и Одиночная
	# --------------------------------------------------------------------------
	screen.set_scope_filter("net")
	if not screen._net_subfilter_box.visible:
		_fail("_net_subfilter_box must be visible when scope == 'net'")
		return

	screen.set_scope_filter("solo")
	if screen._net_subfilter_box.visible:
		_fail("_net_subfilter_box must be hidden when scope == 'solo'")
		return

	# На вкладке режима 5-я плитка «ДОИГРАНО» видна только в net + serious
	screen.set_main_tab("football")
	screen.set_scope_filter("solo")
	if (screen._mode_completion_tile["panel"] as Control).visible:
		_fail("Completion KPI must be hidden in solo mode")
		return

	screen.set_scope_filter("net")
	screen.set_net_kind_filter("casual")
	if (screen._mode_completion_tile["panel"] as Control).visible:
		_fail("Completion KPI must be hidden in net + casual")
		return

	screen.set_net_kind_filter("serious")
	if not (screen._mode_completion_tile["panel"] as Control).visible:
		_fail("Completion KPI must be visible in net + serious")
		return

	# --------------------------------------------------------------------------
	# 4. 4 главные вкладки: Обзор, Футбол, Дуэль, Заморозка
	# --------------------------------------------------------------------------
	screen.set_net_kind_filter("all")
	screen.set_main_tab("overview")
	if not screen._overview_view.visible or screen._mode_view.visible:
		_fail("Overview view visibility mismatch")
		return
	if screen._ov_kpi_tiles.size() != 4 or screen._ov_mode_cards.size() != 3:
		_fail("Overview must have 4 KPI tiles and 3 mode mini-cards")
		return

	# Футбол
	screen.set_main_tab("football")
	if screen._overview_view.visible or not screen._mode_view.visible:
		_fail("Mode view must be visible for football")
		return
	if (screen._mode_kpi_tiles[0]["cap"] as Label).text != "ГОЛЫ / МАТЧ":
		_fail("Football KPI[0] mismatch: %s" % (screen._mode_kpi_tiles[0]["cap"] as Label).text)
		return
	if screen._radar_details_grid.get_child_count() != 6:
		_fail("Expected 6 radar detail rows for football, got %d" % screen._radar_details_grid.get_child_count())
		return
	if screen._arch_reasons_vb.get_child_count() < 1:
		_fail("Expected archetype reasons for football")
		return

	# Дуэль
	screen.set_main_tab("duel")
	if (screen._mode_kpi_tiles[0]["cap"] as Label).text != "ОХОТНИК" or (screen._mode_kpi_tiles[1]["cap"] as Label).text != "УБЕГАЮЩИЙ":
		_fail("Duel KPIs mismatch")
		return
	if screen._radar_details_grid.get_child_count() != 6:
		_fail("Expected 6 radar detail rows for duel")
		return

	# Заморозка (в соло у нас есть 1 матч Заморозки)
	screen.set_scope_filter("solo")
	screen.set_main_tab("freeze")
	if (screen._mode_kpi_tiles[0]["cap"] as Label).text != "ЗАМОРОЗКИ" or (screen._mode_kpi_tiles[1]["cap"] as Label).text != "СПАСЕНИЯ":
		_fail("Freeze KPIs mismatch")
		return
	if screen._radar_details_grid.get_child_count() != 6:
		_fail("Expected 6 radar detail rows for freeze")
		return
	if screen._arch_reasons_vb.get_child_count() < 1:
		_fail("Expected archetype reasons for freeze")
		return

	# --------------------------------------------------------------------------
	# 5. Подвкладка Стики, сворачиваемая панель и 2 инсайта StickHeatmapView
	# --------------------------------------------------------------------------
	screen.set_mode_subtab("sticks")
	if not screen._mode_sticks_view.visible:
		_fail("Sticks subtab should be visible")
		return
	if screen._stick_tools_panel.visible:
		_fail("Stick tools panel must be collapsed by default")
		return
	screen._btn_stick_tools_toggle.pressed.emit()
	if not screen._stick_tools_panel.visible:
		_fail("Stick tools panel must expand on toggle button press")
		return

	var hm := screen._heatmap_view as StickHeatmapScript
	var l_bins: Array = _make_bins(64 * 45 + 32, 30, 240) # высокий газ ~71%
	var r_bins: Array = _make_bins(64 * 32 + 56, 30, 240) # крен доминирует
	hm.set_heatmaps(l_bins, r_bins, 120.0)
	var ins: Dictionary = hm.get_insights_texts()
	var thr_txt: String = str(ins.get("throttle", ""))
	var bal_txt: String = str(ins.get("balance", ""))
	if thr_txt.is_empty() or thr_txt == "Нет данных":
		_fail("Expected non-empty throttle insight, got: %s" % thr_txt)
		return
	if bal_txt.is_empty() or bal_txt == "Нет данных":
		_fail("Expected non-empty balance insight, got: %s" % bal_txt)
		return

	# --------------------------------------------------------------------------
	# 6. open_compare_card (football и freeze) и clear_compare
	# --------------------------------------------------------------------------
	screen.open_compare_card("RivalAce", {
		"play_mode": "football",
		"payload": {
			"trust": "VERIFIED",
			"input": "pad",
			"football": {
				"radar": [80.0, 60.0, 55.0, 70.0, 90.0, 50.0],
				"archetype": {"title": "Снайпер", "desc": "Точный", "reasons": ["Голы: 2.0/м"]},
				"summary": {"matches_started": 10, "wins": 7, "losses": 2, "draws": 1, "winrate_pct": 70.0, "goals_per_match": 2.0, "goals_total": 20},
			},
			"freeze": {
				"radar": [75.0, 65.0, 60.0, 80.0, 70.0, 55.0],
				"archetype": {"title": "Охотник льда", "desc": "Морозит", "reasons": ["Заморозки: 3.0/м"]},
				"summary": {"matches_started": 5, "wins": 4, "losses": 1, "draws": 0, "winrate_pct": 80.0, "freeze_freezes_per_match": 3.0, "freeze_freezes_total": 15},
			},
		},
	}, "football", 2, "")
	if screen._lbl_pilot_name.text != "RivalAce":
		_fail("Compare name mismatch: %s" % screen._lbl_pilot_name.text)
		return
	if not screen._btn_clear_compare.visible or not screen._legend_cmp_box.visible:
		_fail("Compare controls/legend must be visible")
		return

	# Переключение на Заморозку в режиме сравнения
	screen.set_main_tab("freeze")
	if screen._lbl_arch_title.text != "Охотник льда":
		_fail("Freeze compare archetype mismatch: %s" % screen._lbl_arch_title.text)
		return

	screen.clear_compare()
	if screen._btn_clear_compare.visible or screen._legend_cmp_box.visible:
		_fail("Compare controls/legend must hide after clear_compare")
		return

	# --------------------------------------------------------------------------
	# 7. Статическая проверка: нет сырого #FF9F1C и StyleBoxFlat в UI-скриптах
	# --------------------------------------------------------------------------
	for fpath: String in ["res://scripts/ui/player_card_screen.gd", "res://scripts/ui/radar_chart.gd", "res://scripts/ui/stick_heatmap_view.gd"]:
		var txt: String = FileAccess.get_file_as_string(fpath)
		if txt.contains("#FF9F1C") or txt.contains("StyleBoxFlat"):
			_fail("Forbidden raw color or StyleBoxFlat found in %s" % fpath)
			return

	print("✅ PASS: P7 Stage 6 PlayerCardScreen UI tests passed")
	_cleanup()
	quit(0)
