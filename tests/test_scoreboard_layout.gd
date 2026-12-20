extends SceneTree

const NetScoreboardScript := preload("res://scripts/ui/net_scoreboard.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")

var _nodes_to_free: Array[Node] = []
var _orig_root_size: Vector2i = Vector2i(1920, 1080)
var _orig_scale_mode: Window.ContentScaleMode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
var _orig_scale_aspect: Window.ContentScaleAspect = Window.CONTENT_SCALE_ASPECT_EXPAND
var _orig_scale_size: Vector2i = Vector2i(1920, 1080)
var _orig_play_mode: int = 0


func _cleanup() -> void:
	for n in _nodes_to_free:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes_to_free.clear()
	if root != null:
		root.size = _orig_root_size
		root.content_scale_mode = _orig_scale_mode
		root.content_scale_aspect = _orig_scale_aspect
		root.content_scale_size = _orig_scale_size
	GameRulesScript.play_mode = _orig_play_mode


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_4v4_players() -> Array:
	var list: Array = []
	for i in range(4):
		var p_name: String = "VeryLongPilotNickname_AlphaBravo_%d" % i if i == 0 else "СинийПилот_%d" % (i + 1)
		list.append({
			"peer_id": 100 + i,
			"player_name": p_name,
			"team": "blue",
			"is_bot": i > 0,
			"is_host": i == 0,
			"ping_ms": 0 if i == 0 else 45,
			"goals": 5 - i,
			"assists": i,
			"passes": 12 + i,
			"steals": 4 + i,
			"time_with_ball": 42.5 + float(i) * 3.0,
			"deaths": i,
		})
	for i in range(4):
		var o_name: String = "ОранжКомандирСверхдлинныйНикнейм_%d" % i if i == 0 else "ОранжБот_%d" % (i + 1)
		list.append({
			"peer_id": 200 + i,
			"player_name": o_name,
			"team": "orange",
			"is_bot": i > 0,
			"is_host": false,
			"ping_ms": 62 + i * 10,
			"goals": 4 - i,
			"assists": i,
			"passes": 9 + i,
			"steals": 3 + i,
			"time_with_ball": 31.0 + float(i) * 2.5,
			"deaths": i + 1,
		})
	return list


func _make_duel_players() -> Array:
	return [
		{
			"peer_id": 1,
			"player_name": "DuelChampion_WithExtremelyLongNickname_36Ch",
			"team": "blue",
			"is_bot": false,
			"is_host": true,
			"ping_ms": 0,
			"duel_score": 18,
			"duel_runner_sec": 124.0,
			"duel_chaser_sec": 98.0,
			"deaths": 3,
		},
		{
			"peer_id": 2,
			"player_name": "OpponentRunner_LongNameTest",
			"team": "orange",
			"is_bot": false,
			"is_host": false,
			"ping_ms": 58,
			"duel_score": 11,
			"duel_runner_sec": 95.0,
			"duel_chaser_sec": 130.0,
			"deaths": 5,
		},
	]


func _verify_columns_aligned(vb: VBoxContainer, expected_cols: int, header_idx: int, first_row_idx: int, label_ctx: String) -> bool:
	if not _check(vb != null and vb.get_child_count() > first_row_idx, "%s: missing rows in vbox" % label_ctx):
		return false
	var header_row: HBoxContainer = vb.get_child(header_idx) as HBoxContainer
	var data_row: HBoxContainer = vb.get_child(first_row_idx) as HBoxContainer
	if not _check(header_row != null and data_row != null, "%s: header or data row is null" % label_ctx):
		return false
	if not _check(header_row.get_child_count() == expected_cols and data_row.get_child_count() == expected_cols, "%s: expected %d columns, got %d/%d" % [label_ctx, expected_cols, header_row.get_child_count(), data_row.get_child_count()]):
		return false
	for i in range(expected_cols):
		var h_ctrl: Control = header_row.get_child(i) as Control
		var r_ctrl: Control = data_row.get_child(i) as Control
		if not _check(h_ctrl != null and r_ctrl != null, "%s: col %d null" % [label_ctx, i]):
			return false
		var h_rect: Rect2 = h_ctrl.get_global_rect()
		var r_rect: Rect2 = r_ctrl.get_global_rect()
		if not _check(absf(h_rect.position.x - r_rect.position.x) <= 2.0, "%s: col %d x mismatch %.1f vs %.1f" % [label_ctx, i, h_rect.position.x, r_rect.position.x]):
			return false
		if not _check(absf(h_rect.size.x - r_rect.size.x) <= 2.0, "%s: col %d width mismatch %.1f vs %.1f" % [label_ctx, i, h_rect.size.x, r_rect.size.x]):
			return false
	return true


func _verify_layout_fit(sb: Control, vp_size: Vector2, is_duel: bool, expect_end_buttons: bool, label_ctx: String) -> bool:
	var panel: PanelContainer = sb.main_panel
	var scroll: ScrollContainer = sb._scroll
	var tables_vbox: VBoxContainer = sb._tables_vbox
	if not _check(panel != null and scroll != null and tables_vbox != null, "%s: missing core nodes" % label_ctx):
		return false

	var panel_rect: Rect2 = panel.get_global_rect()
	if not _check(panel_rect.position.x >= 8.0 and panel_rect.position.y >= 8.0, "%s: panel top-left clipped %s in %s" % [label_ctx, str(panel_rect.position), str(vp_size)]):
		return false
	if not _check(panel_rect.end.x <= vp_size.x - 8.0 and panel_rect.end.y <= vp_size.y - 8.0, "%s: panel bottom-right %s exceeds vp %s" % [label_ctx, str(panel_rect.end), str(vp_size)]):
		return false

	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	if not _check(tables_vbox.size.y <= scroll.size.y + 1.0, "%s: vertical overflow tables=%.1f scroll=%.1f" % [label_ctx, tables_vbox.size.y, scroll.size.y]):
		return false
	if not _check(vbar == null or not vbar.visible, "%s: unexpected vertical scrollbar visible" % label_ctx):
		return false
	if not _check(tables_vbox.size.x <= scroll.size.x + 1.0, "%s: horizontal overflow tables_w=%.1f scroll_w=%.1f" % [label_ctx, tables_vbox.size.x, scroll.size.x]):
		return false

	if expect_end_buttons:
		var btn_lobby: Button = sb.btn_lobby
		var btn_quit: Button = sb.btn_quit
		if not _check(sb.bottom_btn_box.visible and btn_lobby.visible and btn_quit.visible, "%s: end game buttons must be visible" % label_ctx):
			return false
		for b in [btn_lobby, btn_quit]:
			var b_rect: Rect2 = b.get_global_rect()
			if not _check(b_rect.size.y >= 44.0, "%s: button %s height %.1f < 44" % [label_ctx, b.name, b_rect.size.y]):
				return false
			if not _check(panel_rect.encloses(b_rect.grow(-0.5)), "%s: button %s %s outside panel %s" % [label_ctx, b.name, str(b_rect), str(panel_rect)]):
				return false
			if not _check(b_rect.end.y <= vp_size.y - 8.0, "%s: button %s outside viewport %s" % [label_ctx, b.name, str(vp_size)]):
				return false

	if is_duel:
		return _verify_columns_aligned(sb.vbox_duel, 6, 0, 2, label_ctx + " [Duel]")
	if not _verify_columns_aligned(sb.vbox_blue, 8, 1, 3, label_ctx + " [Blue]"):
		return false
	return _verify_columns_aligned(sb.vbox_orange, 8, 1, 3, label_ctx + " [Orange]")


func _create_test_viewport(vp_size: Vector2i, use_expand_base: bool) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = vp_size
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if use_expand_base:
		sv.size_2d_override_stretch = true
		var aspect: float = float(vp_size.x) / maxf(1.0, float(vp_size.y))
		var base_aspect: float = 1920.0 / 1080.0
		if aspect < base_aspect:
			sv.size_2d_override = Vector2i(1920, int(round(1920.0 / aspect)))
		else:
			sv.size_2d_override = Vector2i(int(round(1080.0 * aspect)), 1080)
	root.add_child(sv)
	_nodes_to_free.append(sv)
	return sv


func _run_case_in_viewport(vp_size: Vector2i, use_expand_base: bool, end_game: bool, is_duel: bool, tech_win: bool, label_ctx: String) -> bool:
	var sv := _create_test_viewport(vp_size, use_expand_base)
	var sb: Control = NetScoreboardScript.new(end_game)
	sv.add_child(sb)
	sb.visible = true

	var players: Array = _make_duel_players() if is_duel else _make_4v4_players()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL if is_duel else GameRulesScript.PlayMode.FOOTBALL
	var snap := {
		"is_duel": is_duel,
		"blue_score": 18 if is_duel else 5,
		"orange_score": 11 if is_duel else 3,
		"winner": "blue",
		"in_overtime": not is_duel and end_game,
		"tech_win": tech_win,
		"end_reason": "Техническая победа: соперник покинул матч до окончания основного времени (очень длинная причина завершения)" if (end_game and (tech_win or is_duel)) else "",
		"players": players,
	}
	sb.update_from_snapshot(snap)
	await process_frame
	await process_frame

	var logical_sz: Vector2 = Vector2(sv.size_2d_override) if use_expand_base else Vector2(sv.size)
	var ok := _verify_layout_fit(sb, logical_sz, is_duel, end_game, label_ctx)
	sv.get_parent().remove_child(sv)
	_nodes_to_free.erase(sv)
	sv.free()
	return ok


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   TESTING STAGE 3: RESPONSIVE NETSCOREBOARD LAYOUT (O1)")
	print("=".repeat(60))

	if root != null:
		_orig_root_size = root.size
		_orig_scale_mode = root.content_scale_mode
		_orig_scale_aspect = root.content_scale_aspect
		_orig_scale_size = root.content_scale_size
	_orig_play_mode = GameRulesScript.play_mode

	# 1. Чистая математика compute_layout_metrics на всех целевых разрешениях
	var metric_cases: Array[Vector2] = [
		Vector2(1920, 1080),
		Vector2(1600, 900),
		Vector2(1280, 720),
		Vector2(1024, 768),
		Vector2(1920, 1440),
		Vector2(2560, 1080),
	]
	for vp in metric_cases:
		var m: Dictionary = NetScoreboardScript.compute_layout_metrics(vp)
		var pw: float = float(m["panel_w"])
		var ph: float = float(m["max_panel_h"])
		var mx: float = float(m["margin_x"])
		var my: float = float(m["margin_y"])
		if not _check(pw <= vp.x - mx * 2.0 + 0.5 and pw <= NetScoreboardScript.MAX_PANEL_WIDTH, "panel_w %.1f invalid for %s" % [pw, str(vp)]):
			return
		if not _check(ph <= vp.y - my * 2.0 + 0.5 and ph >= 240.0, "max_panel_h %.1f invalid for %s" % [ph, str(vp)]):
			return
	var m_720: Dictionary = NetScoreboardScript.compute_layout_metrics(Vector2(1280, 720))
	var m_1080: Dictionary = NetScoreboardScript.compute_layout_metrics(Vector2(1920, 1080))
	if not _check(bool(m_720["compact"]) and not bool(m_1080["compact"]), "compact flag must be true at 720p and false at 1080p"):
		return
	print("✅ Test 1 PASS: compute_layout_metrics across 6 viewport sizes")

	# 2. Реальный layout на 1920x1080, 1600x900, 1280x720, 1024x768 (Disabled & Expand)
	var sizes: Array[Vector2i] = [
		Vector2i(1920, 1080),
		Vector2i(1600, 900),
		Vector2i(1280, 720),
		Vector2i(1024, 768),
	]
	for sz in sizes:
		var tag := "%dx%d" % [sz.x, sz.y]
		if not await _run_case_in_viewport(sz, false, false, false, false, "Football 4v4 Tab " + tag):
			return
		if not await _run_case_in_viewport(sz, false, true, false, true, "Football 4v4 EndGame TechWin " + tag):
			return
		if not await _run_case_in_viewport(sz, false, true, true, false, "Duel EndGame " + tag):
			return
		if not await _run_case_in_viewport(sz, false, false, false, false, "DemoScoreboard Football " + tag):
			return
		if not await _run_case_in_viewport(sz, false, false, true, false, "DemoScoreboard Duel " + tag):
			return

	# Проверка canvas_items + expand (1024x768 -> 1920x1440)
	if not await _run_case_in_viewport(Vector2i(1024, 768), true, true, false, true, "Football 4v4 EndGame Expand 1024x768"):
		return
	if not await _run_case_in_viewport(Vector2i(1024, 768), true, true, true, false, "Duel EndGame Expand 1024x768"):
		return
	print("✅ Test 2 PASS: Football 4v4, TechWin, Duel & DemoScoreboard fit at 1080p/900p/720p/1024x768")

	# 3. Живой ресайз (имитация Alt+Enter / смены окна): 1920x1080 -> 1024x768 -> 1920x1080
	var live_sv := _create_test_viewport(Vector2i(1920, 1080), false)
	var live_sb: Control = NetScoreboardScript.new(true)
	live_sv.add_child(live_sb)
	live_sb.visible = true
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	live_sb.update_from_snapshot({
		"is_duel": false,
		"blue_score": 4,
		"orange_score": 2,
		"winner": "orange",
		"in_overtime": true,
		"tech_win": true,
		"end_reason": "Матч завершён досрочно из-за выхода команды",
		"players": _make_4v4_players(),
	})
	await process_frame
	await process_frame
	if not _verify_layout_fit(live_sb, Vector2(1920, 1080), false, true, "LiveResize initial 1920x1080"):
		return
	var ping_count_before: int = live_sb._ping_labels_by_pid.size()
	var av_count_before: int = live_sb._avatar_widgets_by_pid.size()

	live_sv.size = Vector2i(1024, 768)
	await process_frame
	await process_frame
	if not _verify_layout_fit(live_sb, Vector2(1024, 768), false, true, "LiveResize shrunk 1024x768"):
		return
	if not _check(live_sb._ping_labels_by_pid.size() == ping_count_before and live_sb._avatar_widgets_by_pid.size() == av_count_before, "LiveResize must preserve ping and avatar widget references"):
		return
	for pid_k in live_sb._ping_labels_by_pid.keys():
		if not _check(is_instance_valid(live_sb._ping_labels_by_pid[pid_k]), "Ping label invalid after resize"):
			return

	live_sv.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	if not _verify_layout_fit(live_sb, Vector2(1920, 1080), false, true, "LiveResize restored 1920x1080"):
		return

	# Также проверяем работу напрямую на root (как в реальном окне с canvas_items + expand)
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	var root_sb: Control = NetScoreboardScript.new(true)
	root.add_child(root_sb)
	_nodes_to_free.append(root_sb)
	root_sb.visible = true
	root_sb.update_from_snapshot({
		"is_duel": false,
		"blue_score": 2,
		"orange_score": 1,
		"winner": "blue",
		"in_overtime": false,
		"tech_win": false,
		"end_reason": "",
		"players": _make_4v4_players(),
	})
	await process_frame
	await process_frame
	if not _verify_layout_fit(root_sb, root.get_visible_rect().size, false, true, "RootWindow 4v4 EndGame"):
		return

	print("✅ Test 3 PASS: Live resize (1080p -> 1024x768 -> 1080p) & RootWindow check")

	_cleanup()
	print("🎉 ALL STAGE 3 SCOREBOARD LAYOUT TESTS PASSED!")
	quit(0)
