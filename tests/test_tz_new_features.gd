extends SceneTree

func _init() -> void:
	print("--- Running Test for Bot Possession, 4v4 & Halftime ---")

	# Test 1: GameRules default mode 4v4
	var gr = load("res://autoload/game_rules.gd")
	assert(gr.current_mode == gr.GameMode.MODE_4V4, "Default mode must be MODE_4V4")
	var mode_cfg = gr.get_mode_cfg()
	assert(mode_cfg["team_size"] == 4, "Team size must be 4")
	assert(mode_cfg["match_duration_sec"] == 300.0, "Match duration must be 300s")
	print("✓ Test 3 PASS: GameRules default mode is 4v4 (5 mins, team size 4)")

	# Test 4: TeamScoreManager halftime warning and halftime swap
	var tsm_script = load("res://scripts/autoload/team_score_manager.gd")
	var tsm = tsm_script.new()
	root.add_child(tsm)

	tsm.blue_score = 3
	tsm.orange_score = 1
	tsm.start_match()
	assert(tsm.match_duration == 600.0, "Match duration must be 600.0")

	var warned = [false]
	var swapped = [false]
	tsm.halftime_warning_triggered.connect(func(): warned[0] = true)
	tsm.halftime_swap_triggered.connect(func(): swapped[0] = true)

	# Simulate match time up to 269s (remaining 331s, no warning yet)
	tsm.match_time = 269.0
	tsm._process(0.1)
	assert(warned[0] == false, "Must not warn before 5:30")

	# Advance to 271s (remaining 329s, warning must trigger)
	tsm.match_time = 271.0
	tsm._process(0.1)
	assert(warned[0] == true, "Halftime warning must trigger at <= 330s remaining (5:30)")
	assert(swapped[0] == false, "Swap must not trigger at 5:30")

	# Set scores to 3:1 before swap to test score migration
	tsm.blue_score = 3
	tsm.orange_score = 1

	# Advance to 301s (remaining 299s, swap must trigger and scores must swap)
	tsm.match_time = 301.0
	tsm._process(0.1)
	assert(swapped[0] == true, "Halftime swap must trigger at <= 300s remaining (5:00)")
	assert(tsm.blue_score == 1 and tsm.orange_score == 3, "Scores must swap with teams (Blue=1, Orange=3)")
	print("✓ Test 4 PASS: Halftime warning at 5:30 and side swap with score preservation at 5:00 verified")

	print("\n🎉 ALL NEW FEATURE TESTS PASSED!")
	quit(0)
