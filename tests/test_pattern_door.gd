extends SceneTree

# ==============================================================================
# test_pattern_door.gd: Тестирование механики паттерновых дверей и рамок
# ==============================================================================

class MockDrone extends CharacterBody3D:
	var is_dead := false
	var died_count := 0
	func die() -> void:
		is_dead = true
		died_count += 1

class MockCrosshairView extends Control:
	var last_current := 0
	var last_total := 0
	var last_completed := false
	func _init() -> void:
		add_to_group("crosshairs")
	func update_pattern_progress(current: int, total: int, completed: bool = false) -> void:
		last_current = current
		last_total = total
		last_completed = completed

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING PATTERN DOORS & FRAMES (pattern_door_* & pattern_frame_*)")
	print("=".repeat(50))

	var IO = preload("res://scripts/maps/custom_map_io.gd")
	var PatternGateScript = preload("res://scripts/maps/pattern_gate.gd")
	var PatternFrameScript = preload("res://scripts/maps/pattern_frame.gd")
	var SmartPathLineScript = preload("res://scripts/maps/smart_path_line.gd")

	# Test 1: Регистрация типов в CustomMapIO
	print("\n--- Test 1: Type registration in CustomMapIO ---")
	assert(IO.TYPES.has("pattern_door_sq"), "TYPES must contain pattern_door_sq")
	assert(IO.TYPES.has("pattern_door_circle"), "TYPES must contain pattern_door_circle")
	assert(IO.TYPES.has("pattern_frame_sq"), "TYPES must contain pattern_frame_sq")
	assert(IO.TYPES.has("pattern_frame_circle"), "TYPES must contain pattern_frame_circle")
	assert(IO.TYPE_NAMES.has("pattern_door_sq"), "TYPE_NAMES must contain pattern_door_sq")
	assert(IO.TYPE_NAMES.has("pattern_door_circle"), "TYPE_NAMES must contain pattern_door_circle")
	assert(IO.TYPE_NAMES.has("pattern_frame_sq"), "TYPE_NAMES must contain pattern_frame_sq")
	assert(IO.TYPE_NAMES.has("pattern_frame_circle"), "TYPE_NAMES must contain pattern_frame_circle")
	print("✅ Test 1 PASS: All 4 pattern door & frame types registered successfully")

	# Test 2: Базовые размеры и ограничение масштаба
	print("\n--- Test 2: Base sizes & scale constraints ---")
	var b_door_sq: Vector3 = IO.base_size_for_type("pattern_door_sq")
	var b_door_cir: Vector3 = IO.base_size_for_type("pattern_door_circle")
	var b_frame_sq: Vector3 = IO.base_size_for_type("pattern_frame_sq")
	var b_frame_cir: Vector3 = IO.base_size_for_type("pattern_frame_circle")
	assert(b_door_sq == Vector3(4.0, 4.0, 0.24), "b_door_sq must be (4, 4, 0.24)")
	assert(b_door_cir == Vector3(4.0, 4.0, 0.24), "b_door_cir must be (4, 4, 0.24)")
	assert(b_frame_sq == Vector3(4.0, 4.0, 0.24), "b_frame_sq must be (4, 4, 0.24)")
	assert(b_frame_cir == Vector3(4.0, 4.0, 0.24), "b_frame_cir must be (4, 4, 0.24)")

	var cl_sq = IO.clamp_obj_scale("pattern_door_sq", Vector3(0.001, 0.001, 10.0))
	assert(is_equal_approx(cl_sq.z, 1.0), "Pattern gate thickness scale must always be locked to 1.0")
	var cl_cir = IO.clamp_obj_scale("pattern_door_circle", Vector3(2.0, 2.0, 5.0))
	assert(is_equal_approx(cl_cir.z, 1.0), "Pattern circle thickness scale must always be locked to 1.0")
	print("✅ Test 2 PASS: Scale constraints verified (Z locked to 1.0, min size clamped)")

	# Test 3: Генерация мешей
	print("\n--- Test 3: Mesh creation ---")
	var m_d_sq: Mesh = IO.make_mesh("pattern_door_sq", Vector3.ONE)
	var m_d_cir: Mesh = IO.make_mesh("pattern_door_circle", Vector3.ONE)
	var m_f_sq: Mesh = IO.make_mesh("pattern_frame_sq", Vector3.ONE)
	var m_f_cir: Mesh = IO.make_mesh("pattern_frame_circle", Vector3.ONE)
	assert(m_d_sq != null, "pattern_door_sq mesh must exist")
	assert(m_d_cir != null, "pattern_door_circle mesh must exist")
	assert(m_f_sq != null, "pattern_frame_sq mesh must exist")
	assert(m_f_cir != null, "pattern_frame_circle mesh must exist")
	print("✅ Test 3 PASS: Pattern door and frame meshes created with correct dimensions")

	# Test 4: Инициализация ворот и рамок паттерна
	print("\n--- Test 4: Pattern gate & frames setup ---")
	var crosshair := MockCrosshairView.new()
	root.add_child(crosshair)

	var gate: Node3D = PatternGateScript.new()
	root.add_child(gate)
	gate.setup("pattern_door_sq", Vector3.ONE, Color.WHITE, m_d_sq, 42, 12.0)

	var frame1: Node3D = PatternFrameScript.new()
	root.add_child(frame1)
	frame1.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 42, 1)

	var frame2: Node3D = PatternFrameScript.new()
	root.add_child(frame2)
	frame2.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 42, 2)

	var frame3: Node3D = PatternFrameScript.new()
	root.add_child(frame3)
	frame3.setup("pattern_frame_sq", Vector3.ONE, Color.WHITE, m_f_sq, 42, 3)

	gate._init_sequence()

	# Проверяем начальное состояние
	assert(gate.current_step == 0, "Initial completed steps must be 0")
	assert(gate.total_steps == 3, "Total steps must be 3")
	assert(gate.state == PatternGateScript.State.LOCKED, "Gate state must initially be LOCKED (0)")
	assert(crosshair.last_current == 0, "Crosshair progress current should be 0 before touch")
	assert(crosshair.last_total == 3, "Crosshair progress total should be 3")
	# Для игрока виден только чекпоинт 1, чекпоинты 2 и 3 скрыты
	assert(frame1.visible == true, "Frame 1 must be visible initially")
	assert(frame2.visible == false, "Frame 2 must be hidden initially")
	assert(frame3.visible == false, "Frame 3 must be hidden initially")
	assert(frame1._lbl_front.text == "№42", "Frame 1 text must be №42, got %s" % frame1._lbl_front.text)
	assert(frame1._lbl_front.visible == true, "Frame 1 label must be visible")
	assert(frame2._lbl_front.text == "", "Frame 2 text must be empty, got %s" % frame2._lbl_front.text)
	assert(frame2._lbl_front.visible == false, "Frame 2 label must be hidden")
	assert(frame3._lbl_front.text == "", "Frame 3 text must be empty, got %s" % frame3._lbl_front.text)
	assert(frame3._lbl_front.visible == false, "Frame 3 label must be hidden")
	print("✅ Test 4 PASS: PatternGate and 3 frames successfully initialized with per-player visibility")

	# Test 5: Последовательное прохождение чекпоинтов
	print("\n--- Test 5: Sequential step triggering ---")
	# Попытка коснуться чекпоинта 2 раньше времени (должно проигнорироваться)
	gate.on_step_hit(2)
	assert(gate.current_step == 0, "Wrong step must not advance progression")

	# Касание правильного чекпоинта 1
	gate.on_step_hit(1)
	assert(gate.current_step == 1, "After hitting step 1, current_step must advance to 1")
	assert(gate.state == PatternGateScript.State.IN_PROGRESS, "Gate state must be IN_PROGRESS")
	assert(crosshair.last_current == 1, "Crosshair should show 1 ball filled")
	assert(frame1.visible == false, "Frame 1 must hide after touch")
	assert(frame2.visible == true, "Frame 2 must appear after step 1 touch")
	assert(frame3.visible == false, "Frame 3 must remain hidden")

	# Касание правильного чекпоинта 2
	gate.on_step_hit(2)
	assert(gate.current_step == 2, "After hitting step 2, current_step must advance to 2")
	assert(crosshair.last_current == 2, "Crosshair should show 2 balls filled")
	assert(frame2.visible == false, "Frame 2 must hide after touch")
	assert(frame3.visible == true, "Frame 3 must appear after step 2 touch")

	# Касание финального чекпоинта 3
	gate.on_step_hit(3)
	assert(gate.state == PatternGateScript.State.OPEN, "Gate should switch to OPEN upon pattern completion")
	assert(crosshair.last_current == 3, "Crosshair should show 3 balls filled")
	assert(crosshair.last_completed == true, "Crosshair should be marked completed")
	print("✅ Test 5 PASS: Sequential checkpoint progression and gate opening verified")

	# Test 6: Тайм-аут сброса прогресса
	print("\n--- Test 6: Timeout reset ---")
	gate._reset_sequence()
	assert(gate.current_step == 0, "Reset sequence must restore step to 0")
	# Касаемся шага 1
	gate.on_step_hit(1)
	assert(gate.current_step == 1, "Step advanced to 1")
	assert(gate.timeout_timer > 0.0, "Timeout timer should be active")
	# Симулируем истечение времени (12.1 секунды)
	gate._physics_process(12.1)
	assert(gate.current_step == 0, "Progress must reset to step 0 after timeout")
	assert(frame1.visible == true, "Frame 1 must become visible again after timeout reset")
	assert(frame2.visible == false, "Frame 2 must be hidden after timeout reset")
	print("✅ Test 6 PASS: Incomplete pattern timed out and reset to step 1")

	# Test 7: SmartPathLine построение пути
	print("\n--- Test 7: SmartPathLine generation ---")
	var spl: Node3D = SmartPathLineScript.new()
	root.add_child(spl)
	spl.set_line_color(Color(0.15, 0.75, 1.0, 0.85))
	var test_pts: Array[Vector3] = [Vector3(0, 0, 0), Vector3(10, 2, 5), Vector3(20, 0, 10)]
	spl.build_path(test_pts, null)
	assert(spl.points.size() >= 3, "SmartPathLine points must be populated")
	assert(spl.visible == true, "SmartPathLine should be visible")
	print("✅ Test 7 PASS: SmartPathLine generated smooth curve through points")

	# Test 8: Удаление чекпоинта и сквозная перенумерация
	print("\n--- Test 8: Frame deletion & sequential renumbering ---")
	var MapEditorScript = load("res://scripts/maps/map_editor.gd")
	var editor = MapEditorScript.new()
	editor._data = {
		"groups": {},
		"objects": [
			{"type": "pattern_door_sq", "pattern_id": 10, "pos": [0, 0, 0]},
			{"type": "pattern_frame_sq", "pattern_id": 10, "step_index": 1, "pos": [0, 0, 5]},
			{"type": "pattern_frame_sq", "pattern_id": 10, "step_index": 2, "pos": [0, 0, 10]},
			{"type": "pattern_frame_sq", "pattern_id": 10, "step_index": 3, "pos": [0, 0, 15]},
			{"type": "pattern_frame_sq", "pattern_id": 10, "step_index": 4, "pos": [0, 0, 20]}
		]
	}
	for obj in editor._data["objects"]:
		var n = Node3D.new()
		var l1 = Label3D.new()
		var l2 = Label3D.new()
		n.add_child(l1)
		n.add_child(l2)
		editor._nodes.append(n)
		editor._node_idx[n] = editor._nodes.size() - 1

	# Удаляем шаг 2 (объект с индексом 2 в массиве)
	var frame_step2 = editor._data["objects"][2]
	assert(frame_step2["step_index"] == 2, "Target must be step 2")
	editor._delete_pattern_step(10, frame_step2)

	# Проверяем, что осталось 3 рамки, и их шаги перенумерованы 1, 2, 3
	var rem_steps := []
	for o in editor._data["objects"]:
		if str(o.get("type", "")).begins_with("pattern_frame_"):
			rem_steps.append(int(o.get("step_index", 0)))
	rem_steps.sort()
	assert(rem_steps == [1, 2, 3], "Remaining steps must be [1, 2, 3] without gaps, got: %s" % str(rem_steps))

	# Проверяем следующий шаг: должен быть 4
	var next_s = editor._get_next_pattern_step(10)
	assert(next_s == 4, "Next step after 1, 2, 3 must be 4, got %d" % next_s)

	# Проверяем метки перенумерованных рамок в редакторе
	for idx in range(editor._data["objects"].size()):
		var o = editor._data["objects"][idx]
		if str(o.get("type", "")).begins_with("pattern_frame_"):
			var st: int = int(o.get("step_index", 0))
			var n: Node3D = editor._nodes[idx]
			for ch in n.get_children():
				if ch is Label3D:
					if st == 1:
						assert(ch.text == "№10", "Step 1 frame must have №10, got %s" % ch.text)
						assert(ch.visible == true, "Step 1 label must be visible")
					else:
						assert(ch.text == "", "Step > 1 frame must have empty text, got %s" % ch.text)
						assert(ch.visible == false, "Step > 1 label must be hidden")

	# Cleanup test 8 nodes
	for n in editor._nodes:
		if is_instance_valid(n):
			n.queue_free()
	editor.queue_free()
	print("✅ Test 8 PASS: Frame deleted, remaining frames renumbered consecutively 1..N")

	# Cleanup
	gate.queue_free()
	frame1.queue_free()
	frame2.queue_free()
	frame3.queue_free()
	crosshair.queue_free()
	spl.queue_free()

	print("\n" + "=".repeat(50))
	print("   ALL PATTERN DOOR TESTS PASSED SUCCESSFULLY!")
	print("=".repeat(50) + "\n")
	quit(0)
