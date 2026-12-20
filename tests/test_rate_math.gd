extends SceneTree

func _init() -> void:
	print("--- Running Betaflight Rate Tests ---")

	# Test 1: Neutral stick (0.0) -> 0.0 deg/s
	var r0 = RateMath.betaflight_rate(0.0, 1.00, 0.70, 0.00)
	assert(is_equal_approx(r0, 0.0), "Test 1 Failed: betaflight_rate at 0.0 should be 0.0, got %f" % r0)
	print("✓ Test 1 Passed: betaflight_rate(0.0) == 0.0")

	# Test 2: Full stick (1.0) with BF Default (rc_rate=1.00, super_rate=0.70)
	# Expected: 200 * 1.0 / (1.0 - 0.70) = 200 / 0.3 = 666.6666... deg/s
	var r1 = RateMath.betaflight_rate(1.0, 1.00, 0.70, 0.00)
	var expected_max = 200.0 / 0.30
	assert(is_equal_approx(r1, expected_max), "Test 2 Failed: max rate at 1.0 should be ~666.67, got %f" % r1)
	print("✓ Test 2 Passed: betaflight_rate(1.0) == ~666.67 deg/s (matches Betaflight / Liftoff 1:1)")

	# Test 3: Negative full stick (-1.0) -> -666.67 deg/s
	var r_neg1 = RateMath.betaflight_rate(-1.0, 1.00, 0.70, 0.00)
	assert(is_equal_approx(r_neg1, -expected_max), "Test 3 Failed: negative max rate should be -666.67, got %f" % r_neg1)
	print("✓ Test 3 Passed: betaflight_rate(-1.0) == -666.67 deg/s")

	# Test 4: Expo effect: expo softens center without altering full-stick max rate
	var r_half_linear = RateMath.betaflight_rate(0.5, 1.00, 0.70, 0.00)
	var r_half_expo = RateMath.betaflight_rate(0.5, 1.00, 0.70, 0.20)
	assert(r_half_expo < r_half_linear, "Test 4 Failed: expo should reduce sensitivity at mid-stick")
	var r1_expo = RateMath.betaflight_rate(1.0, 1.00, 0.70, 0.20)
	assert(is_equal_approx(r1_expo, expected_max), "Test 4 Failed: expo must NOT change max rate at full deflection")
	print("✓ Test 4 Passed: Expo softens mid-stick while preserving max rate")

	# Test 5: Super Rate from max rate roundtrip
	var target_max = 800.0
	var calc_super = RateMath.super_rate_from_max_rate(1.00, target_max)
	var verify_max = RateMath.betaflight_max_rate(1.00, calc_super)
	assert(abs(verify_max - target_max) < 1.0, "Test 5 Failed: super_rate_from_max_rate roundtrip failed: got %f" % verify_max)
	print("✓ Test 5 Passed: super_rate_from_max_rate roundtrip accurate (target: 800, got: %f)" % verify_max)

	# Test 6: Deadband tests
	assert(is_equal_approx(RateMath.apply_deadband(0.0, 0.08), 0.0), "Deadband 0.0 failed")
	assert(is_equal_approx(RateMath.apply_deadband(0.05, 0.08), 0.0), "Deadband 0.05 failed")
	assert(is_equal_approx(RateMath.apply_deadband(-0.05, 0.08), 0.0), "Deadband -0.05 failed")
	assert(is_equal_approx(RateMath.apply_deadband(0.08, 0.08), 0.0), "Deadband 0.08 boundary failed")
	assert(is_equal_approx(RateMath.apply_deadband(-0.08, 0.08), 0.0), "Deadband -0.08 boundary failed")
	assert(is_equal_approx(RateMath.apply_deadband(1.0, 0.08), 1.0), "Deadband 1.0 failed")
	assert(is_equal_approx(RateMath.apply_deadband(-1.0, 0.08), -1.0), "Deadband -1.0 failed")
	print("✓ Test 6 Passed: apply_deadband edge cases and normalization verified")

	# Test 7: RateAxisConfig properties and helpers
	var axis = RateAxisConfig.new()
	axis.rc_rate = 1.00
	axis.super_rate = 0.70
	axis.expo = 0.15
	assert(is_equal_approx(round(axis.get_max_rate()), 667.0), "RateAxisConfig get_max_rate failed: got %f" % axis.get_max_rate())
	axis.set_max_rate(1000.0)
	assert(axis.super_rate > 0.70, "RateAxisConfig set_max_rate failed to increase super_rate")
	assert(is_equal_approx(round(axis.get_max_rate()), 1000.0), "RateAxisConfig set_max_rate roundtrip failed")
	print("✓ Test 7 Passed: RateAxisConfig helpers and live max_rate calculation verified")

	# Test 8: Serialization to_dict / from_dict
	var prof = RateProfile.new()
	prof.profile_name = "Betaflight (Default)"
	prof.roll.rc_rate = 1.10
	prof.roll.super_rate = 0.72
	prof.roll.expo = 0.18
	var dict_prof = prof.to_dict()
	var restored_prof = RateProfile.from_dict(dict_prof)
	assert(restored_prof.profile_name == "Betaflight (Default)", "Serialization profile_name failed")
	assert(is_equal_approx(restored_prof.roll.rc_rate, 1.10), "Serialization rc_rate failed")
	assert(is_equal_approx(restored_prof.roll.super_rate, 0.72), "Serialization super_rate failed")
	assert(is_equal_approx(restored_prof.roll.expo, 0.18), "Serialization expo failed")
	print("✓ Test 8 Passed: RateProfile serialization to_dict / from_dict verified")

	# Test 9: SettingsService presets, Link Roll & Pitch, and ConfigFile persistence
	var service_script = load("res://scripts/autoload/settings_service.gd")
	var s = service_script.new()
	s._ready()

	# Test preset application
	s.apply_preset("Liftoff Freestyle")
	assert(s.rate_profile.profile_name == "Liftoff Freestyle", "Preset name failed")
	assert(is_equal_approx(s.rate_profile.roll.rc_rate, 1.00), "Freestyle roll rc_rate failed")
	assert(is_equal_approx(s.rate_profile.roll.super_rate, 0.70), "Freestyle roll super_rate failed")
	assert(is_equal_approx(s.rate_profile.roll.expo, 0.15), "Freestyle roll expo failed")

	# Test link roll & pitch
	s.set_link_roll_pitch(true)
	assert(s.rate_profile.pitch == s.rate_profile.roll, "Link failed: pitch should reference roll")
	s.rate_profile.roll.rc_rate = 1.25
	assert(is_equal_approx(s.rate_profile.pitch.rc_rate, 1.25), "Link failed: modifying roll should modify pitch")

	s.set_link_roll_pitch(false)
	assert(s.rate_profile.pitch != s.rate_profile.roll, "Unlink failed: pitch should be distinct duplicate")
	s.rate_profile.roll.rc_rate = 1.30
	assert(is_equal_approx(s.rate_profile.pitch.rc_rate, 1.25), "Unlink failed: pitch should remain 1.25")

	# Test ConfigFile persistence
	var test_cfg_path = "user://test_bf_settings.cfg"
	s.save_path = test_cfg_path
	s.axis_throttle = 1
	s.inv_throttle = true
	s.save_settings()

	var s2 = service_script.new()
	s2.save_path = test_cfg_path
	s2.load_settings()
	assert(s2.axis_throttle == 1, "Saved axis_throttle failed")
	assert(s2.inv_throttle == true, "Saved inv_throttle failed")
	assert(is_equal_approx(s2.rate_profile.roll.rc_rate, 1.30), "Saved roll rc_rate failed")

	if FileAccess.file_exists(test_cfg_path):
		DirAccess.remove_absolute(test_cfg_path)

	print("✓ Test 9 Passed: SettingsService presets, Link Roll & Pitch, and ConfigFile persistence verified")
	print("--- ALL BETAFLIGHT RATE TESTS PASSED SUCCESSFULLY! ---")
	quit(0)
