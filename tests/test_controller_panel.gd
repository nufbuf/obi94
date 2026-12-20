extends SceneTree

# ==============================================================================
# test_controller_panel.gd: Тестирование панели пульта, пресетов и газа
# ==============================================================================

const ControllerPanel = preload("res://ui/controller_panel.gd")
const RateProfile = preload("res://scripts/resources/rate_profile.gd")

func _init() -> void:
	print("==================================================")
	print("   TESTING CONTROLLER PANEL & PRESETS FIXES       ")
	print("==================================================")

	_test_rate_profile_presets()
	_test_settings_service_throttle_and_profiles()
	_test_controller_panel_build()
	_test_solo_timer_flag()

	print("\n==================================================")
	print("🎉 ALL CONTROLLER PANEL TESTS PASSED!")
	print("==================================================")
	quit(0)


func _test_rate_profile_presets() -> void:
	print("\n--- Тест пресетов RateProfile ---")
	var prof = RateProfile.new()

	# 1. Freestyle preset
	prof.apply_preset("Freestyle")
	assert(prof.roll != null and prof.pitch != null and prof.yaw != null, "Axes configs must exist")
	assert(is_equal_approx(prof.roll.rc_rate, 1.05), "Roll rc_rate must be 1.05")
	assert(is_equal_approx(prof.roll.super_rate, 0.72), "Roll super_rate must be 0.72")
	assert(is_equal_approx(prof.roll.expo, 0.20), "Roll expo must be 0.20")
	assert(is_equal_approx(prof.yaw.rc_rate, 1.00), "Yaw rc_rate must be 1.00")
	assert(is_equal_approx(prof.yaw.super_rate, 0.68), "Yaw super_rate must be 0.68")
	print("✓ Preset 'Freestyle' применился корректно")

	# 2. Racing preset
	prof.apply_preset("Racing")
	assert(is_equal_approx(prof.roll.rc_rate, 0.85), "Racing roll rc_rate")
	assert(is_equal_approx(prof.roll.super_rate, 0.55), "Racing roll super_rate")
	assert(is_equal_approx(prof.roll.expo, 0.35), "Racing roll expo")
	print("✓ Preset 'Racing' применился корректно")

	# 3. Default preset
	prof.apply_preset("Betaflight (Default)")
	assert(is_equal_approx(prof.roll.rc_rate, 1.00), "Default roll rc_rate")
	assert(is_equal_approx(prof.roll.super_rate, 0.70), "Default roll super_rate")
	assert(is_equal_approx(prof.roll.expo, 0.00), "Default roll expo")
	print("✓ Preset 'Betaflight (Default)' применился корректно")


func _test_settings_service_throttle_and_profiles() -> void:
	print("\n--- Тест настроек Throttle и профилей в SettingsService ---")
	var ss = root.get_node_or_null("SettingsService")
	if not ss:
		print("⚠️ SettingsService autoload отсутствует в test SceneTree (пропускаем вызовы autoload)")
		return

	# Проверяем переменные throttle
	assert("throttle_start" in ss, "ss must have throttle_start")
	assert("throttle_end" in ss, "ss must have throttle_end")
	assert("throttle_mid" in ss, "ss must have throttle_mid")
	assert("throttle_expo" in ss, "ss must have throttle_expo")
	assert("throttle_idle" in ss, "ss must have throttle_idle")

	ss.throttle_mid = 55
	ss.throttle_expo = 25
	ss.throttle_idle = 0.05
	ss.save_settings()

	# Сохранение пользовательского профиля
	var test_profile_name = "UnitTestSourceProfile"
	ss.rate_profile.apply_preset("Freestyle")
	ss.save_rate_profile(test_profile_name)

	var list = ss.load_rate_profiles()
	assert(list.has(test_profile_name), "Saved profile must be in loaded list")

	# Удаление профиля
	ss.delete_rate_profile(test_profile_name)
	var list_after = ss.load_rate_profiles()
	assert(not list_after.has(test_profile_name), "Profile must be deleted")
	print("✓ Throttle переменные и методы профилей в SettingsService работают")


func _test_controller_panel_build() -> void:
	print("\n--- Тест сборки ControllerPanel ---")
	var cp = ControllerPanel.new()
	root.add_child(cp)
	cp._ready()

	assert(cp.spin_roll_rc != null, "spin_roll_rc must exist")
	assert(cp.spin_roll_super != null, "spin_roll_super must exist")
	assert(cp.spin_roll_expo != null, "spin_roll_expo must exist")
	assert(cp.curve_preview != null, "curve_preview must exist")
	assert(cp.spin_thr_start != null, "spin_thr_start must exist")
	assert(cp.spin_thr_end != null, "spin_thr_end must exist")
	assert(cp.spin_thr_mid != null, "spin_thr_mid must exist")
	assert(cp.throttle_curve_preview != null, "throttle_curve_preview must exist")
	assert(cp.btn_calibrate != null, "btn_calibrate must exist")
	assert(cp.chk_inv_thr != null, "chk_inv_thr must exist")
	assert(cp.chk_inv_yaw != null, "chk_inv_yaw must exist")
	assert(cp.chk_inv_pit != null, "chk_inv_pit must exist")
	assert(cp.chk_inv_rol != null, "chk_inv_rol must exist")

	# Тест расчета кривой газа
	var t_zero = ControllerPanel.calculate_throttle(0.0, 0.0, 100.0, 60.0, 0.0)
	var t_half = ControllerPanel.calculate_throttle(0.5, 0.0, 100.0, 50.0, 0.0)
	var t_full = ControllerPanel.calculate_throttle(1.0, 0.0, 100.0, 60.0, 0.0)
	assert(is_equal_approx(t_zero, 0.0), "0 stick gives 0 throttle")
	assert(is_equal_approx(t_half, 0.5), "0.5 stick linear gives 0.5 throttle")
	assert(is_equal_approx(t_full, 1.0), "1.0 stick gives 1.0 throttle")

	# Тест сигнала close_requested
	var closed = [false]
	cp.close_requested.connect(func(): closed[0] = true)
	cp.btn_back.pressed.emit()
	assert(closed[0], "close_requested must fire on btn_back pressed")

	cp.queue_free()
	print("✓ ControllerPanel успешно строится кодом и реагирует на события")


func _test_solo_timer_flag() -> void:
	print("\n--- Тест флага solo_mode ---")
	var ss = root.get_node_or_null("SettingsService")
	if ss:
		ss.is_solo_mode = true
		assert(ss.is_solo_mode == true, "is_solo_mode should be true")
		ss.is_solo_mode = false
		assert(ss.is_solo_mode == false, "is_solo_mode should be false")
		print("✓ Флаг is_solo_mode работает корректно")
