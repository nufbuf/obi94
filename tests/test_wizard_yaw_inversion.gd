extends SceneTree

# ==============================================================================
# test_wizard_yaw_inversion.gd: Проверка инверсии рыскания мастера калибровки (ТЗ B3, 6)
# ==============================================================================

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING WIZARD YAW INVERSION (ТЗ B3)")
	print("=".repeat(50))

	# 1. Добавляем InputRouter в корень
	var input_router_script = load("res://scripts/autoload/input_router.gd")
	var input_router = input_router_script.new()
	input_router.name = "InputRouter"
	root.add_child(input_router)
	input_router.device_id = 0

	# 2. Мокаем оси через debug_axis_provider
	var mock_axes: Dictionary = {
		0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0,
		4: 0.0, 5: 0.0, 6: 0.0, 7: 0.0
	}
	input_router.debug_axis_provider = func(_dev: int, axis: int) -> float:
		return float(mock_axes.get(axis, 0.0))

	# 3. Создаем мастер калибровки и добавляем в корень
	var wizard_script = preload("res://ui/calibration_wizard.gd")
	var wizard = wizard_script.new()
	root.add_child(wizard)

	# Ждем кадр, чтобы ноды вошли в SceneTree
	await process_frame

	wizard.start_wizard()
	assert(wizard.current_state == wizard.WizardState.READY, "Wizard should be in READY state")
	print("✓ Wizard started and in READY state")

	# Начать калибровку -> переходим на шаг THR
	wizard.next_step_or_apply()
	assert(wizard.current_state == wizard.WizardState.STEP_THR, "Wizard should advance to STEP_THR")
	print("✓ Step 1: Throttle (Газ)")

	# Шаг 1: Газ ВВЕРХ -> ось 1 уходит в -1.0 (дельта -1.0)
	mock_axes[1] = -1.0
	wizard._process(1.5) # больше WIZARD_HOLD_REQUIRED (1.2)
	assert(wizard.detected_thr_axis == 1, "Throttle axis should be 1, got %d" % wizard.detected_thr_axis)
	assert(wizard.detected_thr_inv == true, "Throttle inv should be true (best_delta < 0), got %s" % str(wizard.detected_thr_inv))
	assert(wizard.current_state == wizard.WizardState.STEP_YAW, "Wizard should advance to STEP_YAW")
	print("✅ Step 1 PASS: Throttle axis=1, inv=true")
	mock_axes[1] = 0.0

	# Шаг 2: Рыскание ВЛЕВО -> ось 0 уходит в -1.0 (дельта -1.0)
	# По ТЗ: для STEP_YAW detected_inv = (best_delta > 0.0). При best_delta = -1.0 -> inv = false!
	mock_axes[0] = -1.0
	wizard._process(1.5)
	assert(wizard.detected_yaw_axis == 0, "Yaw axis should be 0, got %d" % wizard.detected_yaw_axis)
	assert(wizard.detected_yaw_inv == false, "Yaw inv should be FALSE for stick LEFT (best_delta < 0), got %s" % str(wizard.detected_yaw_inv))
	assert(wizard.current_state == wizard.WizardState.STEP_PIT, "Wizard should advance to STEP_PIT")
	print("✅ Step 2 PASS: Yaw axis=0, inv=false (yaw inversion bug fixed)")
	mock_axes[0] = 0.0

	# Шаг 3: Тангаж ВВЕРХ -> ось 3 уходит в -1.0 (дельта -1.0)
	mock_axes[3] = -1.0
	wizard._process(1.5)
	assert(wizard.detected_pit_axis == 3, "Pitch axis should be 3, got %d" % wizard.detected_pit_axis)
	assert(wizard.detected_pit_inv == true, "Pitch inv should be true, got %s" % str(wizard.detected_pit_inv))
	assert(wizard.current_state == wizard.WizardState.STEP_ROL, "Wizard should advance to STEP_ROL")
	print("✅ Step 3 PASS: Pitch axis=3, inv=true")
	mock_axes[3] = 0.0

	# Шаг 4: Крен ВПРАВО -> ось 2 уходит в +1.0 (дельта +1.0)
	mock_axes[2] = 1.0
	wizard._process(1.5)
	assert(wizard.detected_rol_axis == 2, "Roll axis should be 2, got %d" % wizard.detected_rol_axis)
	assert(wizard.detected_rol_inv == false, "Roll inv should be false (+1.0 > 0.0), got %s" % str(wizard.detected_rol_inv))
	assert(wizard.current_state == wizard.WizardState.DONE, "Wizard should advance to DONE")
	print("✅ Step 4 PASS: Roll axis=2, inv=false")
	mock_axes[2] = 0.0

	# Проверка завершения
	var completed_args: Array = []
	wizard.wizard_completed.connect(func(t_ax, t_inv, y_ax, y_inv, p_ax, p_inv, r_ax, r_inv, guid):
		completed_args.append_array([t_ax, t_inv, y_ax, y_inv, p_ax, p_inv, r_ax, r_inv, guid])
	)
	wizard.next_step_or_apply() # На шаге DONE это вызывает _apply_and_close()

	assert(completed_args.size() == 9, "wizard_completed should emit 9 arguments")
	assert(completed_args[0] == 1 and completed_args[1] == true, "Throttle mismatch")
	assert(completed_args[2] == 0 and completed_args[3] == false, "Yaw mismatch")
	assert(completed_args[4] == 3 and completed_args[5] == true, "Pitch mismatch")
	assert(completed_args[6] == 2 and completed_args[7] == false, "Roll mismatch")
	print("✅ Wizard completion signal emitted correct calibration values")

	# Очистка
	wizard.queue_free()
	input_router.queue_free()

	print("\n" + "=".repeat(50))
	print("🎉 ALL WIZARD YAW INVERSION TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
