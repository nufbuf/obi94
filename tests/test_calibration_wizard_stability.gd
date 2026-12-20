extends SceneTree

# ==============================================================================
# test_calibration_wizard_stability.gd: Тестирование стабильности мастера калибровки (ТЗ Задача A, 14.1)
# ==============================================================================

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING CALIBRATION WIZARD STABILITY & ANTI-FALSE-DETECT")
	print("=".repeat(50))

	var input_router_script = load("res://scripts/autoload/input_router.gd")
	var input_router = input_router_script.new()
	input_router.name = "InputRouter"
	root.add_child(input_router)
	input_router.device_id = 0

	var mock_axes: Dictionary = {
		0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0,
		4: 0.0, 5: 0.0, 6: 0.0, 7: 0.0
	}
	input_router.debug_axis_provider = func(_dev: int, axis: int) -> float:
		return float(mock_axes.get(axis, 0.0))

	var wizard_script = preload("res://ui/calibration_wizard.gd")
	var wizard = wizard_script.new()
	root.add_child(wizard)
	await process_frame

	# 1. При открытии мастера состояние READY, оси не назначены
	wizard.start_wizard()
	assert(wizard.current_state == wizard.WizardState.READY, "Should start in READY")
	assert(wizard.detected_thr_axis == -1, "No axis should be detected yet")
	print("✓ 1. Wizard in READY, no axes assigned")

	# 2. В READY тики не вызывают детекцию
	wizard._process(1.0)
	assert(wizard.current_state == wizard.WizardState.READY, "Ticks in READY shouldn't advance step")
	print("✓ 2. Ticks in READY do not advance step")

	# 3. Нажимаем Начать калибровку -> переходим на STEP_THR
	wizard.next_step_or_apply()
	assert(wizard.current_state == wizard.WizardState.STEP_THR, "Should advance to STEP_THR")
	print("✓ 3. Advanced to STEP_THR on explicit start")

	# 4. Неподвижные стики 5 секунд -> первый шаг НЕ завершается
	for _i in range(50):
		wizard._process(0.1) # всего 5.0 секунд
	assert(wizard.current_state == wizard.WizardState.STEP_THR, "5s idle must NOT finish STEP_THR")
	assert(wizard.detected_thr_axis == -1, "Throttle axis still unassigned after 5s idle")
	print("✓ 4. 5 seconds of idle sticks does NOT trigger step completion")

	# 5. Однокадровый скачок (1 frame spike, 0.016s) не засчитывается
	mock_axes[1] = 1.0
	wizard._process(0.016)
	mock_axes[1] = 0.0
	wizard._process(0.016)
	assert(wizard.current_state == wizard.WizardState.STEP_THR, "Single frame spike must NOT finish step")
	assert(wizard.detected_thr_axis == -1, "Throttle axis still unassigned after spike")
	print("✓ 5. Single frame spike does NOT trigger detection")

	# 6. Кратковременное отклонение меньше 0.35 с (например 0.25 с) не засчитывается
	mock_axes[1] = 1.0
	wizard._process(0.25)
	mock_axes[1] = 0.0 # сброс в центр
	wizard._process(0.1)
	assert(wizard.current_state == wizard.WizardState.STEP_THR, "Sub-threshold hold time does NOT finish step")
	assert(wizard.detected_thr_axis == -1, "Throttle axis still unassigned")
	print("✓ 6. Sub-threshold hold time (<0.35s) resets and does not finish step")

	# 7. Устойчивое отклонение >= 0.45 в течение >= 0.35 с засчитывается
	mock_axes[1] = -1.0 # Throttle up
	wizard._process(0.40)
	assert(wizard.current_state == wizard.WizardState.STEP_YAW, "Sustained hold must finish step and advance to STEP_YAW")
	assert(wizard.detected_thr_axis == 1, "Throttle axis must be 1")
	assert(wizard.detected_thr_inv == true, "Throttle inv must be true")
	print("✓ 7. Sustained hold >= 0.35s successfully triggered detection")
	mock_axes[1] = 0.0

	# 8. Отмена мастера сбрасывает состояние и вызывает wizard_cancelled
	var cancelled = [false]
	wizard.wizard_cancelled.connect(func(): cancelled[0] = true)
	wizard.cancel_wizard()
	assert(cancelled[0], "cancel_wizard must emit wizard_cancelled")
	assert(wizard.current_state == wizard.WizardState.IDLE, "State must be IDLE after cancel")
	print("✓ 8. Cancel resets state and emits wizard_cancelled")

	wizard.queue_free()
	input_router.queue_free()

	print("\n==================================================")
	print("🎉 ALL CALIBRATION WIZARD STABILITY TESTS PASSED!")
	print("==================================================")
	quit(0)
