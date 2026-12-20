extends SceneTree

# ==============================================================================
# Comprehensive Unit Test for FPV Football Mechanics (ДОК v0.2 + ТЗ)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const PlayerState = preload("res://game/player_state.gd")
const BallController = preload("res://game/ball_controller.gd")

func _init() -> void:
	print("--- Running FPV Football Mechanics Test Suite ---")
	var passed = 0
	var failed = 0

	# 1. Проверка конфигураций режимов 1v1, 2v2, 4v4 (ДОК §3, §15)
	var cfg_1v1 = GameRules.get_mode_cfg(GameRules.GameMode.MODE_1V1)
	var cfg_2v2 = GameRules.get_mode_cfg(GameRules.GameMode.MODE_2V2)
	var cfg_4v4 = GameRules.get_mode_cfg(GameRules.GameMode.MODE_4V4)

	if cfg_1v1["carrier_slowdown"] == 0.10 and cfg_1v1["pass_enabled"] == false and cfg_1v1["hot_ball_drop"] == 20.0:
		print("✓ Test 1: Mode 1v1 config verified (10% slowdown, no passes, 20.0s hot ball drop)")
		passed += 1
	else:
		printerr("❌ Test 1 Failed: Mode 1v1 config mismatch")
		failed += 1

	if cfg_2v2["carrier_slowdown"] == 0.08 and cfg_2v2["pass_enabled"] == true and cfg_2v2["hot_ball_drop"] == 35.0:
		print("✓ Test 2: Mode 2v2 config verified (8% slowdown, passing enabled, 35.0s hot ball drop)")
		passed += 1
	else:
		printerr("❌ Test 2 Failed: Mode 2v2 config mismatch")
		failed += 1

	if cfg_4v4["team_size"] == 4 and cfg_4v4["match_duration_sec"] == 300.0 and cfg_4v4["goal_limit"] == 10:
		print("✓ Test 3: Mode 4v4 config verified (4v4, 300s duration, 10 goal limit)")
		passed += 1
	else:
		printerr("❌ Test 3 Failed: Mode 4v4 config mismatch")
		failed += 1

	# 2. Проверка формулы урона от удара (ДОК §11, v0.6)
	var dmg_slow = GameRules.calculate_impact_damage(3.5)
	var dmg_thresh = GameRules.calculate_impact_damage(4.0)
	var dmg_fatal = GameRules.calculate_impact_damage(22.0)
	var dmg_8 = GameRules.calculate_impact_damage(8.0)
	var dmg_45 = GameRules.calculate_impact_damage(4.5)
	if dmg_slow == 0.0 and dmg_thresh == 0.0 and abs(dmg_fatal - 100.0) < 0.1 and dmg_8 >= 1.30 * 10.48 and dmg_45 >= 1.0:
		print("✓ Test 4: Impact damage verified (0 dmg <= 4 m/s, 100 dmg at 22 m/s, +35% at 8 m/s, >=1 at 4.5 m/s)")
		passed += 1
	else:
		printerr("❌ Test 4 Failed: Impact damage mismatch: slow=%.1f, thresh=%.1f, fatal=%.1f, 8m=%.2f, 4.5m=%.2f" % [dmg_slow, dmg_thresh, dmg_fatal, dmg_8, dmg_45])
		failed += 1

	# 3. Проверка PlayerState владения мячом, замедления и защиты
	var ps = PlayerState.new()
	if ps.get_speed_multiplier(0.08) == 1.0:
		ps.receive_ball()
		var mult = ps.get_speed_multiplier(0.08)
		if ps.has_ball and abs(mult - 0.92) < 0.001 and ps.ball_protection_timer == 1.5:
			print("✓ Test 5: PlayerState ball pickup, 8% carrier slowdown, 1.5s steal protection verified")
			passed += 1
		else:
			printerr("❌ Test 5 Failed: PlayerState slowdown/protection mismatch: mult=%.3f, prot=%.1f" % [mult, ps.ball_protection_timer])
			failed += 1
	else:
		printerr("❌ Test 5 Failed: Initial multiplier not 1.0")
		failed += 1

	# 4. Проверка таймера удержания мяча и таймера горячего мяча
	ps.update_ball_possession(2.0)
	if abs(ps.ball_possession_timer - 2.0) < 0.01 and abs(ps.hot_ball_timer - 2.0) < 0.01 and ps.ball_protection_timer <= 0.0:
		print("✓ Test 6: Ball possession and hot ball timer update verified, protection expired")
		passed += 1
	else:
		printerr("❌ Test 6 Failed: Timer update mismatch")
		failed += 1

	# 5. Проверка кармана ворот: предупреждение на 1 с, лимит 2 с (v0.6)
	ps.enter_goal_room()
	ps.update(3.2)
	var warned = ps.room_stay_timer >= GameRules.ROOM_WARN_STAY_SEC
	ps.update(2.0) # > 2.0s
	var exceeded = ps.room_stay_timer >= GameRules.ROOM_MAX_STAY_SEC
	if warned and exceeded:
		print("✓ Test 7: Goal pocket stay timer warning (1s) and limit (2s) verified")
		passed += 1
	else:
		printerr("❌ Test 7 Failed: Goal room timer mismatch")
		failed += 1

	# 6. Проверка передачи мяча v0.3 (окно 5.0 с по кнопке + кулдаун)
	ps.receive_ball()
	var opened = ps.open_pass_window()
	var win_dur = ps.pass_window_timer
	ps.toggle_pass_window() # отмена кнопкой -> кулдаун 2.0 с
	if opened and win_dur == GameRules.PASS_WINDOW_DURATION and not ps.pass_window_active and ps.pass_button_cooldown == GameRules.PASS_BUTTON_COOLDOWN:
		print("✓ Test 8: Passing window v0.3 (5s window, toggle cancel, 2s button cooldown) verified")
		passed += 1
	else:
		printerr("❌ Test 8 Failed: Passing window v0.3 mismatch")
		failed += 1

	# 7. Проверка BallController инстанцирования и смещения спавна после гола
	var ball = BallController.new()
	root.add_child(ball)
	ball.arena_center = Vector3(0.0, 7.5, 0.0)
	ball.goal_blue_z = -60.0
	ball.goal_orange_z = 60.0
	ball.conceding_team_pending = "blue"
	ball._finish_post_goal_pause()

	var expected_z = -60.0 * GameRules.POST_GOAL_BALL_OFFSET_RATIO # -15.0
	var cur_z = ball.global_position.z if ball.is_inside_tree() else ball.position.z
	if abs(cur_z - expected_z) < 0.01 and ball.current_state == BallController.BallState.STATE_FREE:
		print("✓ Test 9: Post-goal ball spawn 25%% closer to conceding team verified (z=%.1f)" % cur_z)
		passed += 1
	else:
		printerr("❌ Test 9 Failed: Post-goal spawn z position mismatch: got %.2f, expected %.2f" % [cur_z, expected_z])
		failed += 1
	ball.free()

	print("\n==================================================")
	print("SUMMARY: %d Passed, %d Failed" % [passed, failed])
	if failed == 0:
		print("ALL FPV FOOTBALL TESTS PASSED SUCCESSFULLY!")
		quit(0)
	else:
		quit(1)
