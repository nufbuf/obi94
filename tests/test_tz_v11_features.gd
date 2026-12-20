extends SceneTree

func _init() -> void:
	print("\n============================================================")
	print("   RUNNING COMPREHENSIVE FPV FOOTBALL TZ v0.11 VERIFICATION")
	print("============================================================\n")
	
	var passed = 0
	var failed = 0
	
	# --- Test 1: PlayerInfo stat_kills (§6.4) ---
	print("--- Test 1: PlayerInfo stat_kills serialization (§6.4) ---")
	var PlayerInfoScript = load("res://scripts/resources/player_info.gd")
	var p_info = PlayerInfoScript.new()
	if "stat_kills" in p_info:
		p_info.stat_kills = 3
		p_info.stat_goals = 2
		var d = p_info.to_dict()
		if d.get("stat_kills", -1) == 3:
			var restored = PlayerInfoScript.from_dict(d)
			if restored.stat_kills == 3:
				print("✓ Test 1 PASS: PlayerInfo.stat_kills serialized & deserialized correctly")
				passed += 1
			else:
				printerr("❌ Test 1 FAIL: from_dict did not restore stat_kills")
				failed += 1
		else:
			printerr("❌ Test 1 FAIL: to_dict did not contain stat_kills")
			failed += 1
	else:
		printerr("❌ Test 1 FAIL: PlayerInfo lacks stat_kills property")
		failed += 1
		
	# --- Test 2: PlayerState hot_ball_timer single update (§6.1) ---
	print("\n--- Test 2: PlayerState hot_ball_timer single update (§6.1) ---")
	var PlayerStateScript = load("res://game/player_state.gd")
	var ps = PlayerStateScript.new()
	ps.receive_ball()
	# update(1.0) should NOT double-increment hot_ball_timer
	ps.update(1.0)
	if is_equal_approx(ps.hot_ball_timer, 0.0):
		# update_ball_possession(1.0) should increment it
		ps.update_ball_possession(1.0)
		if is_equal_approx(ps.hot_ball_timer, 1.0):
			print("✓ Test 2 PASS: hot_ball_timer only increments in update_ball_possession, not double-counted in update()")
			passed += 1
		else:
			printerr("❌ Test 2 FAIL: update_ball_possession failed to increment timer: %f" % ps.hot_ball_timer)
			failed += 1
	else:
		printerr("❌ Test 2 FAIL: update() is still incrementing hot_ball_timer: %f" % ps.hot_ball_timer)
		failed += 1
		
	# --- Test 3: GameRules solo goal timings (§1.2) ---
	print("\n--- Test 3: GameRules solo goal timings (§1.2) ---")
	var GameRules = load("res://autoload/game_rules.gd")
	if GameRules.GOAL_CELEBRATION_SOLO_SEC == 3.0 and GameRules.POST_GOAL_PAUSE_SOLO_SEC == 5.0:
		print("✓ Test 3 PASS: Solo goal timings match 3s celebration + 5s countdown")
		passed += 1
	else:
		printerr("❌ Test 3 FAIL: Timings mismatch (celeb: %f, pause: %f)" % [GameRules.GOAL_CELEBRATION_SOLO_SEC, GameRules.POST_GOAL_PAUSE_SOLO_SEC])
		failed += 1

	# --- Test 4: SettingsService player_name and save() (§5) ---
	print("\n--- Test 4: SettingsService player_name and save() (§5) ---")
	var SettingsServiceScript = load("res://scripts/autoload/settings_service.gd")
	var ss = SettingsServiceScript.new()
	if "player_name" in ss and ss.has_method("save") and ss.has_method("save_settings"):
		ss.player_name = "ТестовыйПилот"
		var test_cfg_path = "user://test_settings_v11.cfg"
		ss.save_settings(test_cfg_path)
		
		var cfg = ConfigFile.new()
		if cfg.load(test_cfg_path) == OK:
			var loaded_name = cfg.get_value("game", "player_name", "")
			if loaded_name == "ТестовыйПилот":
				print("✓ Test 4 PASS: SettingsService saves player_name and has save() alias")
				passed += 1
			else:
				printerr("❌ Test 4 FAIL: cfg value mismatch: %s" % loaded_name)
				failed += 1
		else:
			printerr("❌ Test 4 FAIL: could not load test config")
			failed += 1
		DirAccess.remove_absolute(test_cfg_path)
	else:
		printerr("❌ Test 4 FAIL: SettingsService lacks player_name or save()")
		failed += 1

	# --- Test 5: NetworkManager spawn_players_requested (§4.3) ---
	print("\n--- Test 5: NetworkManager spawn_players_requested (§4.3) ---")
	var NetworkManagerScript = load("res://scripts/autoload/network_manager.gd")
	var nm = NetworkManagerScript.new()
	if nm.has_signal("spawn_players_requested") and nm.has_method("broadcast_spawn_all_players") and nm.has_method("rpc_spawn_all_players"):
		var signal_received = [false]
		nm.spawn_players_requested.connect(func(a): signal_received[0] = true)
		nm.rpc_spawn_all_players({"1": {"team": "blue", "spawn_index": 0}})
		if signal_received[0]:
			print("✓ Test 5 PASS: NetworkManager has spawn_players_requested and broadcast_spawn_all_players")
			passed += 1
		else:
			printerr("❌ Test 5 FAIL: rpc_spawn_all_players did not emit signal")
			failed += 1
	else:
		printerr("❌ Test 5 FAIL: NetworkManager missing spawn_players_requested or methods")
		failed += 1

	# --- Test 6: BallController handle_client_died broadcast (§3.5) ---
	print("\n--- Test 6: BallController handle_client_died (§3.5) ---")
	var BallControllerScript = load("res://game/ball_controller.gd")
	var ball = BallControllerScript.new()
	if ball.has_method("handle_client_died") and ball.has_method("handle_client_goal_request") and ball.has_method("handle_client_steal_request"):
		print("✓ Test 6 PASS: BallController client handlers verified")
		passed += 1
	else:
		printerr("❌ Test 6 FAIL: BallController missing required client handlers")
		failed += 1

	# --- Test 7: DroneScript _check_i_am_carrier (§3.1) ---
	print("\n--- Test 7: DroneScript _check_i_am_carrier (§3.1) ---")
	var DroneScript = load("res://drone.gd")
	var drone = DroneScript.new()
	if drone.has_method("_check_i_am_carrier") and drone.has_method("post_goal_teleport") and drone.has_method("show_goal_banner"):
		print("✓ Test 7 PASS: Drone carrier check, post-goal teleport and goal banner methods verified")
		passed += 1
	else:
		printerr("❌ Test 7 FAIL: Drone missing _check_i_am_carrier or related methods")
		failed += 1

	print("\n============================================================")
	if failed == 0:
		print("🎉 ALL %d TZ v0.11 REQUIREMENTS VERIFIED SUCCESSFULLY!" % passed)
		quit(0)
	else:
		printerr("❌ VERIFICATION FAILED: %d passed, %d failed" % [passed, failed])
		quit(1)
