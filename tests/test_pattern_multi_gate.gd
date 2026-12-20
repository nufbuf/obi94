extends SceneTree

# ==============================================================================
# test_pattern_multi_gate.gd: Тестирование скрытия рамок других паттерновых дверей
# ==============================================================================

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING MULTI PATTERN GATES & CROSS-VISIBILITY")
	print("=".repeat(50))

	var IO = preload("res://scripts/maps/custom_map_io.gd")
	var PatternGateScript = preload("res://scripts/maps/pattern_gate.gd")
	var PatternFrameScript = preload("res://scripts/maps/pattern_frame.gd")

	var m_d_sq: Mesh = IO.make_mesh("pattern_door_sq", Vector3.ONE)
	var m_f_sq: Mesh = IO.make_mesh("pattern_frame_sq", Vector3.ONE)

	# Создаем Дверь A (id = 10) с двумя рамками (шаги 1 и 2)
	var gate_a: Node3D = PatternGateScript.new()
	root.add_child(gate_a)
	gate_a.setup("pattern_door_sq", Vector3.ONE, Color.WHITE, m_d_sq, 10, 12.0)

	var frame_a1: Node3D = PatternFrameScript.new()
	root.add_child(frame_a1)
	frame_a1.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 10, 1)

	var frame_a2: Node3D = PatternFrameScript.new()
	root.add_child(frame_a2)
	frame_a2.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 10, 2)

	# Создаем Дверь B (id = 20) с двумя рамками (шаги 1 и 2)
	var gate_b: Node3D = PatternGateScript.new()
	root.add_child(gate_b)
	gate_b.setup("pattern_door_sq", Vector3.ONE, Color.WHITE, m_d_sq, 20, 12.0)

	var frame_b1: Node3D = PatternFrameScript.new()
	root.add_child(frame_b1)
	frame_b1.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 20, 1)

	var frame_b2: Node3D = PatternFrameScript.new()
	root.add_child(frame_b2)
	frame_b2.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 20, 2)

	gate_a._init_sequence()
	gate_b._init_sequence()

	# 1. Начальное состояние:
	# У обеих дверей виден только первый шаг (1), шаг 2 скрыт
	print("\n--- Step 1: Initial state ---")
	assert(frame_a1.visible == true, "Gate A step 1 must be visible initially")
	assert(frame_a2.visible == false, "Gate A step 2 must be hidden initially")
	assert(frame_b1.visible == true, "Gate B step 1 must be visible initially")
	assert(frame_b2.visible == false, "Gate B step 2 must be hidden initially")
	print("✅ PASS: Both gates show only their step 1 frames initially")

	# 2. Игрок касается рамки 1 двери A -> начинает проходить дверь A
	print("\n--- Step 2: Player touches Gate A step 1 ---")
	gate_a.on_step_hit(1)
	assert(gate_a.current_step == 1, "Gate A current_step must be 1")
	assert(gate_a.state == PatternGateScript.State.IN_PROGRESS, "Gate A must be IN_PROGRESS")
	
	# Для двери A теперь виден шаг 2
	assert(frame_a1.visible == false, "Gate A step 1 must be hidden after touch")
	assert(frame_a2.visible == true, "Gate A step 2 must be visible")

	# Все рамки двери B ДОЛЖНЫ БЫТЬ СКРЫТЫ, чтобы не путать игрока!
	assert(frame_b1.visible == false, "Gate B step 1 MUST BE HIDDEN while Gate A is in progress")
	assert(frame_b2.visible == false, "Gate B step 2 MUST BE HIDDEN while Gate A is in progress")
	print("✅ PASS: Gate B frames are completely hidden while player is passing Gate A")

	# 3. Время отмены открытия двери A истекает (таймаут 12 секунд)
	print("\n--- Step 3: Cancellation timeout expires on Gate A ---")
	gate_a._physics_process(12.1)
	assert(gate_a.current_step == 0, "Gate A must reset to step 0 on timeout")
	assert(gate_a.state == PatternGateScript.State.LOCKED, "Gate A must reset to LOCKED")

	# После отмены рамки всех дверей должны снова стать видимыми (шаг 1)
	assert(frame_a1.visible == true, "Gate A step 1 must be restored")
	assert(frame_a2.visible == false, "Gate A step 2 must be hidden")
	assert(frame_b1.visible == true, "Gate B step 1 MUST BE VISIBLE again after Gate A timeout")
	assert(frame_b2.visible == false, "Gate B step 2 must remain hidden")
	print("✅ PASS: All other pattern frames become visible again after cancellation timeout")

	# 4. Теперь игрок начинает проходить дверь B
	print("\n--- Step 4: Player touches Gate B step 1 ---")
	gate_b.on_step_hit(1)
	assert(gate_b.current_step == 1, "Gate B current_step must be 1")
	assert(gate_b.state == PatternGateScript.State.IN_PROGRESS, "Gate B must be IN_PROGRESS")

	# Для двери B виден шаг 2
	assert(frame_b1.visible == false, "Gate B step 1 must be hidden")
	assert(frame_b2.visible == true, "Gate B step 2 must be visible")

	# Рамки двери A ДОЛЖНЫ БЫТЬ СКРЫТЫ
	assert(frame_a1.visible == false, "Gate A step 1 MUST BE HIDDEN while Gate B is in progress")
	assert(frame_a2.visible == false, "Gate A step 2 MUST BE HIDDEN while Gate B is in progress")
	print("✅ PASS: Gate A frames are hidden while player is passing Gate B")

	# 5. Игрок завершает дверь B (шаг 2) -> дверь открывается
	print("\n--- Step 5: Player touches Gate B step 2 (opens gate B) ---")
	gate_b.on_step_hit(2)
	assert(gate_b.state == PatternGateScript.State.OPEN, "Gate B must be OPEN")

	# Пока дверь открыта, рамки скрыты
	assert(frame_b1.visible == false, "Gate B step 1 hidden during open")
	assert(frame_b2.visible == false, "Gate B step 2 hidden during open")
	assert(frame_a1.visible == false, "Gate A step 1 hidden while Gate B is open")

	# 6. Время открытия двери B истекает (7 секунд) -> дверь закрывается и сбрасывается
	print("\n--- Step 6: Gate B open duration expires ---")
	gate_b._physics_process(7.1)
	assert(gate_b.state == PatternGateScript.State.LOCKED, "Gate B must reset to LOCKED")

	# Теперь обе двери снова с шагом 1
	assert(frame_a1.visible == true, "Gate A step 1 must be restored after Gate B finishes")
	assert(frame_b1.visible == true, "Gate B step 1 must be restored after Gate B finishes")
	print("✅ PASS: All gates restore step 1 frames after open cycle finishes")

	# Cleanup
	gate_a.queue_free()
	frame_a1.queue_free()
	frame_a2.queue_free()
	gate_b.queue_free()
	frame_b1.queue_free()
	frame_b2.queue_free()

	# 7. Проверка кастомного времени открытия (например, 3.0 секунды)
	print("\n--- Step 7: Custom open_duration (3.0 seconds) ---")
	var gate_c: Node3D = PatternGateScript.new()
	root.add_child(gate_c)
	gate_c.setup("pattern_door_sq", Vector3.ONE, Color.WHITE, m_d_sq, 30, 12.0, 3.0)
	assert(is_equal_approx(gate_c.open_duration, 3.0), "Custom open_duration must be 3.0")

	var frame_c1: Node3D = PatternFrameScript.new()
	root.add_child(frame_c1)
	frame_c1.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 30, 1)
	gate_c._init_sequence()

	# Открываем дверь C (1 шаг)
	gate_c.on_step_hit(1)
	assert(gate_c.state == PatternGateScript.State.OPEN, "Gate C must be OPEN")

	# Проверяем, что через 2.5 секунды дверь еще открыта
	gate_c._physics_process(2.5)
	assert(gate_c.state == PatternGateScript.State.OPEN, "Gate C must still be OPEN after 2.5s (duration is 3.0s)")

	# Проверяем, что через еще 0.6 секунды (итого 3.1с) дверь закрылась
	gate_c._physics_process(0.6)
	assert(gate_c.state == PatternGateScript.State.LOCKED, "Gate C must reset to LOCKED after 3.0s open duration")
	print("✅ PASS: Custom 3.0s open duration verified")

	# Проверяем создание через CustomMapIO с open_duration
	var custom_obj = {
		"type": "pattern_door_sq",
		"pattern_id": 40,
		"pattern_timeout": 10.0,
		"open_duration": 3.0,
		"pos": [0, 0, 0]
	}
	var built_door = IO._build_pattern_gate(custom_obj, Color.WHITE, false, false, false)
	root.add_child(built_door)
	assert(is_equal_approx(built_door.open_duration, 3.0), "CustomMapIO must pass open_duration (3.0) to PatternGate")
	built_door.queue_free()
	gate_c.queue_free()
	frame_c1.queue_free()

	print("\n" + "=".repeat(50))
	print("   ALL MULTI-GATE TESTS PASSED SUCCESSFULLY!")
	print("=".repeat(50) + "\n")
	quit(0)
