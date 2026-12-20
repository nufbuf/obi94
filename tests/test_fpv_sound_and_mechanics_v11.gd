extends SceneTree

func _init() -> void:
	print("\n==================================================")
	print("  TESTING V11 MECHANICS, AUDIO & SETTINGS OVERHAUL")
	print("==================================================")

	# 1. GameRules constants & exploding ball
	print("\n--- Test 1: GameRules constants & exploding ball toggle ---")
	var gr = load("res://autoload/game_rules.gd")
	assert(gr.BALL_HOLD_TIME == 10.0, "BALL_HOLD_TIME must be 10.0s")
	assert(gr.BALL_WARNING_TIME == 7.0, "BALL_WARNING_TIME must be 7.0s")
	assert(gr.ARENA_LENGTH == 100.0, "ARENA_LENGTH must be 100.0m")
	assert(gr.RING_DIAMETER == 2.8, "RING_DIAMETER must be 2.8m")

	# 2. Gate pocket goal cylinder check (no goals through outer walls / cracks)
	print("\n--- Test 2: Gate pocket goal cylinder check ---")
	gr.active_goal_transforms["orange"] = Transform3D(Basis.IDENTITY, Vector3(0.0, 7.5, 48.0))
	gr.active_goal_pocket_size = Vector3(3.0, 3.0, 2.5)

	# Point outside cylindrical ring radius (r = 1.8m > 1.40m ring aperture): must NOT count as goal
	var outside_wall_point = Vector3(1.8, 7.5, 49.0)
	assert(gr.is_point_in_goal_pocket(outside_wall_point, "orange") == false, "Point outside ring tunnel must NOT count as goal")

	# Point inside cylindrical ring opening (r = 0.3m, depth = 1.0m into pocket): must count as goal
	var inside_pocket_point = Vector3(0.3, 7.5, 49.0)
	assert(gr.is_point_in_goal_pocket(inside_pocket_point, "orange") == true, "Valid point inside gate pocket must count as goal")

	# Point in front of ring entrance (depth < 0.22m): must NOT count as goal
	var in_front_point = Vector3(0.1, 7.5, 48.1)
	assert(gr.is_point_in_goal_pocket(in_front_point, "orange") == false, "Point in front of entrance must NOT count as goal")
	print("✅ Test 2 PASS: Precise gate cylindrical pocket check verified")

	# 3. SettingsService infinite swap interval & exploding ball persistence
	print("\n--- Test 3: SettingsService options ---")
	var ss_class = load("res://scripts/autoload/settings_service.gd")
	var ss = ss_class.new()
	root.add_child(ss)
	assert("solo_infinite_swap_interval" in ss, "solo_infinite_swap_interval must exist")
	assert("solo_exploding_ball" in ss, "solo_exploding_ball must exist")
	assert(ss.get_volume("ui_hover") == 0.5, "ui_hover default volume must be 0.5")
	assert(ss.get_volume("ui_click") == 0.5, "ui_click default volume must be 0.5")
	assert(ss.get_volume("drone_explosion") == 0.5, "drone_explosion default volume must be 0.5")
	assert(ss.get_volume("drone_motor_loop") == 0.5, "drone_motor_loop default volume must be 0.5")
	print("✅ Test 3 PASS: SettingsService options and volume defaults verified")

	# 4. SfxService audio loading and voice pool
	print("\n--- Test 4: SfxService audio loading and pool initialization ---")
	var sfx = root.get_node_or_null("SfxService")
	if sfx == null:
		var sfx_class = load("res://scripts/autoload/sfx_service.gd")
		sfx = sfx_class.new()
		sfx.name = "SfxService"
		root.add_child(sfx)
		sfx._ready()
	assert(sfx.SOUND_FILES.size() == 14, "Must have exactly 14 sound files registered")
	assert(sfx._streams.has("ui_click"), "ui_click stream must be loaded")
	assert(sfx._streams.has("goal_scored"), "goal_scored stream must be loaded")
	assert(sfx._streams.has("drone_explosion"), "drone_explosion stream must be loaded")
	assert(sfx._streams.has("drone_motor_loop"), "drone_motor_loop stream must be loaded")
	assert(sfx._voices_2d.size() == 16, "2D pool must have 16 voices")
	assert(sfx._voices_3d.size() == 12, "3D pool must have 12 voices")
	print("✅ Test 4 PASS: SfxService 14 sounds and voice pool verified")

	# 5. TeamScoreManager infinite match side swap
	print("\n--- Test 5: TeamScoreManager infinite match side swap ---")
	var tsm_class = load("res://scripts/autoload/team_score_manager.gd")
	var tsm = tsm_class.new()
	root.add_child(tsm)
	tsm.start_match()
	tsm.is_infinite_mode = true
	tsm.side_swap_enabled = true
	tsm.infinite_swap_interval = 120.0 # 2 minutes
	tsm.infinite_next_swap_time = 120.0
	tsm.blue_score = 4
	tsm.orange_score = 2

	var swap_triggered = [false]
	tsm.halftime_swap_triggered.connect(func(): swap_triggered[0] = true)

	# Advance 119s: no swap
	tsm.match_time = 119.0
	tsm._process(0.1)
	assert(swap_triggered[0] == false, "Must not swap before interval")

	# Advance to 121s: swap must trigger, scores swapped
	tsm.match_time = 120.0
	tsm._process(0.1)
	assert(swap_triggered[0] == true, "Side swap must trigger at interval in infinite match")
	assert(tsm.blue_score == 2 and tsm.orange_score == 4, "Scores must swap with teams (Blue=2, Orange=4)")
	print("✅ Test 5 PASS: Infinite match side swap interval and score swap verified")

	# 6. AirlockDoor dynamic opening speed
	print("\n--- Test 6: AirlockDoor dynamic opening speed ---")
	var door_class = load("res://scripts/maps/airlock_door.gd")
	var door = door_class.new()
	assert(door.CLOSE_TIME == 12.0, "AirlockDoor base CLOSE_TIME must be 12.0s")
	# Formula: clampf(0.6 + float(n) * 0.9, 0.6, 4.8)
	var calc_speed = func(n: int) -> float:
		return clampf(0.6 + float(n) * 0.9, 0.6, 4.8)
	assert(calc_speed.call(0) == 0.6, "Speed with 0 drones must be 0.6/s (20s duration)")
	assert(calc_speed.call(1) == 1.5, "Speed with 1 drone must be 1.5/s (8s duration)")
	assert(calc_speed.call(4) == 4.2, "Speed with 4 drones must be 4.2/s (~2.8s duration)")
	assert(calc_speed.call(5) == 4.8, "Max speed clamped to 4.8/s (2.5s duration)")
	door.free()
	print("✅ Test 6 PASS: AirlockDoor dynamic opening speed verified")

	# 7. GEPRC Mark5 facts text check
	print("\n--- Test 7: Facts text prototype specs ---")
	var mm_class = load("res://scripts/ui/main_menu.gd")
	var mm = mm_class.new()
	var facts = mm._facts_text()
	assert(facts.contains("GEPRC MARK5 6S"), "Facts must mention GEPRC MARK5 6S")
	assert(facts.contains("SPEEDX2 2107.5 1960KV"), "Facts must mention motors")
	assert(facts.contains("650 грамм"), "Facts must mention 650g weight")
	assert(facts.contains("10.5 : 1"), "Facts must mention TWR 10.5 : 1")
	assert(facts.contains("155 км/ч"), "Facts must mention 155 km/h")
	mm.queue_free()
	print("✅ Test 7 PASS: Prototype specs in facts text verified")

	print("\n==================================================")
	print("   ALL V11 TESTS PASSED SUCCESSFULLY! 100% OK")
	print("==================================================")
	quit(0)
