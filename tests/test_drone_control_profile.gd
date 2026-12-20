extends SceneTree

const DroneFlightStats = preload("res://scripts/resources/drone_flight_stats.gd")
const DroneControlProfile = preload("res://scripts/resources/drone_control_profile.gd")

func _init() -> void:
	print("--- Running Drone Control Profile & Energy Difficulty Tests ---")

	var profile = DroneControlProfile.new()

	# Test 1: Difficulty factor at 0 energy == 0.0
	var f0 = profile.calculate_difficulty_factor(0, 30)
	assert(is_equal_approx(f0, 0.0), "Test 1 Failed: Factor at 0 energy should be 0.0, got %f" % f0)
	print("✓ Test 1 Passed: calculate_difficulty_factor(0, 30) == 0.0")

	# Test 2: Difficulty factor at 1 energy == 1/30 (approx 0.0333333)
	var f1 = profile.calculate_difficulty_factor(1, 30)
	var expected_1 = 1.0 / 30.0
	assert(is_equal_approx(f1, expected_1), "Test 2 Failed: Factor at 1 energy should be 1/30, got %f" % f1)
	print("✓ Test 2 Passed: calculate_difficulty_factor(1, 30) == 1/30 (strictly linear +3.33%%)")

	# Test 3: Difficulty factor at 15 energy == 0.5 (exactly 50%)
	var f15 = profile.calculate_difficulty_factor(15, 30)
	assert(is_equal_approx(f15, 0.5), "Test 3 Failed: Factor at 15 energy should be 0.5, got %f" % f15)
	print("✓ Test 3 Passed: calculate_difficulty_factor(15, 30) == 0.5 (half max difficulty)")

	# Test 4: Difficulty factor at 30 energy == 1.0 (100% max penalty)
	var f30 = profile.calculate_difficulty_factor(30, 30)
	assert(is_equal_approx(f30, 1.0), "Test 4 Failed: Factor at 30 energy should be 1.0, got %f" % f30)
	print("✓ Test 4 Passed: calculate_difficulty_factor(30, 30) == 1.0 (full max difficulty)")

	# Test 5: Clamping bounds (<0 and >30)
	var f_neg = profile.calculate_difficulty_factor(-5, 30)
	assert(is_equal_approx(f_neg, 0.0), "Test 5 Failed: Negative energy should clamp to 0.0")
	var f_over = profile.calculate_difficulty_factor(35, 30)
	assert(is_equal_approx(f_over, 1.0), "Test 5 Failed: Overloaded energy should clamp to 1.0")
	print("✓ Test 5 Passed: Boundary clamping verified (< 0 and > 30)")

	# Test 6: Interpolated stats at 0 energy (matches base_stats)
	var stats_0 = profile.evaluate_stats(0.0)
	assert(is_equal_approx(stats_0.max_thrust, profile.base_stats.max_thrust), "Thrust at 0 should match base")
	assert(is_equal_approx(stats_0.drag, profile.base_stats.drag), "Drag at 0 should match base")
	assert(is_equal_approx(stats_0.agility_roll, 1.0), "Roll agility at 0 should be 1.0")
	assert(is_equal_approx(stats_0.agility_pitch, 1.0), "Pitch agility at 0 should be 1.0")
	assert(is_equal_approx(stats_0.agility_yaw, 1.0), "Yaw agility at 0 should be 1.0")
	print("✓ Test 6 Passed: evaluate_stats(0.0) strictly matches base_stats (full freedom)")

	# Test 7: Interpolated stats at 30 energy (matches max_penalty_stats)
	var stats_30 = profile.evaluate_stats(1.0)
	assert(is_equal_approx(stats_30.max_thrust, profile.max_penalty_stats.max_thrust), "Thrust at 1.0 should match penalty")
	assert(is_equal_approx(stats_30.drag, profile.max_penalty_stats.drag), "Drag at 1.0 should match penalty")
	assert(is_equal_approx(stats_30.agility_roll, profile.max_penalty_stats.agility_roll), "Roll agility at 1.0 should match penalty")
	assert(is_equal_approx(stats_30.agility_pitch, profile.max_penalty_stats.agility_pitch), "Pitch agility at 1.0 should match penalty")
	assert(is_equal_approx(stats_30.agility_yaw, profile.max_penalty_stats.agility_yaw), "Yaw agility at 1.0 should match penalty")
	print("✓ Test 7 Passed: evaluate_stats(1.0) strictly matches max_penalty_stats")

	# Test 8: Midpoint stats at 15 energy (factor 0.5)
	var stats_15 = profile.evaluate_stats(0.5)
	var expected_thrust_mid = lerpf(profile.base_stats.max_thrust, profile.max_penalty_stats.max_thrust, 0.5)
	var expected_agility_mid = lerpf(profile.base_stats.agility_roll, profile.max_penalty_stats.agility_roll, 0.5)
	assert(is_equal_approx(stats_15.max_thrust, expected_thrust_mid), "Thrust midpoint failed")
	assert(is_equal_approx(stats_15.agility_roll, expected_agility_mid), "Agility midpoint failed")
	print("✓ Test 8 Passed: evaluate_stats(0.5) strictly matches 50%% lerp midpoint (thrust: %f, agility: %f)" % [stats_15.max_thrust, stats_15.agility_roll])

	print("=== ALL 8 DRONE CONTROL PROFILE TESTS PASSED SUCCESSFULLY! ===")
	quit()
