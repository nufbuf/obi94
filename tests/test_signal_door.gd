extends SceneTree

# ==============================================================================
# test_signal_door.gd: Тестирование механики сигнальных дверей и рамок
# ==============================================================================

class MockDrone extends CharacterBody3D:
	var is_dead := false
	var died_count := 0
	func die() -> void:
		is_dead = true
		died_count += 1

class MockBall extends CharacterBody3D:
	var ball_radius: float = 0.25
	func _init() -> void:
		name = "FootballBall"
		collision_layer = 4

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING SIGNAL DOORS & FRAMES (sig_door_* & sig_frame_*)")
	print("=".repeat(50))

	var IO = preload("res://scripts/maps/custom_map_io.gd")
	var SignalGateScript = preload("res://scripts/maps/signal_gate.gd")
	var SignalFrameScript = preload("res://scripts/maps/signal_frame.gd")

	# Test 1: Регистрация типов в CustomMapIO
	print("\n--- Test 1: Type registration in CustomMapIO ---")
	assert(IO.TYPES.has("sig_door_sq"), "TYPES must contain sig_door_sq")
	assert(IO.TYPES.has("sig_door_circle"), "TYPES must contain sig_door_circle")
	assert(IO.TYPES.has("sig_frame_sq"), "TYPES must contain sig_frame_sq")
	assert(IO.TYPES.has("sig_frame_circle"), "TYPES must contain sig_frame_circle")
	assert(IO.TYPE_NAMES.has("sig_door_sq"), "TYPE_NAMES must contain sig_door_sq")
	assert(IO.TYPE_NAMES.has("sig_door_circle"), "TYPE_NAMES must contain sig_door_circle")
	assert(IO.TYPE_NAMES.has("sig_frame_sq"), "TYPE_NAMES must contain sig_frame_sq")
	assert(IO.TYPE_NAMES.has("sig_frame_circle"), "TYPE_NAMES must contain sig_frame_circle")
	print("✅ Test 1 PASS: All 4 signal door & frame types registered successfully")

	# Test 2: Базовые размеры и ограничение масштаба (толщина зафиксирована)
	print("\n--- Test 2: Base sizes & scale constraints ---")
	var b_door_sq: Vector3 = IO.base_size_for_type("sig_door_sq")
	var b_door_cir: Vector3 = IO.base_size_for_type("sig_door_circle")
	var b_frame_sq: Vector3 = IO.base_size_for_type("sig_frame_sq")
	var b_frame_cir: Vector3 = IO.base_size_for_type("sig_frame_circle")
	assert(b_door_sq == Vector3(4.0, 4.0, 0.24), "b_door_sq must be (4, 4, 0.24)")
	assert(b_door_cir == Vector3(4.0, 4.0, 0.24), "b_door_cir must be (4, 4, 0.24)")
	assert(b_frame_sq == Vector3(4.0, 4.0, 0.24), "b_frame_sq must be (4, 4, 0.24)")
	assert(b_frame_cir == Vector3(4.0, 4.0, 0.24), "b_frame_cir must be (4, 4, 0.24)")

	var cl_sq = IO.clamp_obj_scale("sig_door_sq", Vector3(0.001, 0.001, 10.0))
	assert(is_equal_approx(cl_sq.z, 1.0), "Signal gate thickness scale must always be locked to 1.0")
	var cl_cir = IO.clamp_obj_scale("sig_door_circle", Vector3(2.0, 2.0, 5.0))
	assert(is_equal_approx(cl_cir.z, 1.0), "Signal circle thickness scale must always be locked to 1.0")
	print("✅ Test 2 PASS: Scale constraints verified (Z locked to 1.0, min size clamped)")

	# Test 3: Генерация мешей
	print("\n--- Test 3: Mesh creation ---")
	var m_d_sq: Mesh = IO.make_mesh("sig_door_sq", Vector3.ONE)
	var m_d_cir: Mesh = IO.make_mesh("sig_door_circle", Vector3.ONE)
	var m_f_sq: Mesh = IO.make_mesh("sig_frame_sq", Vector3.ONE)
	var m_f_cir: Mesh = IO.make_mesh("sig_frame_circle", Vector3.ONE)
	assert(m_d_sq != null and m_d_cir != null and m_f_sq != null and m_f_cir != null, "All meshes must be created")
	assert(is_equal_approx(m_d_sq.get_aabb().size.z, 0.24), "Thickness must be 0.24m")
	assert(is_equal_approx(m_d_cir.get_aabb().size.z, 0.24), "Thickness must be 0.24m")
	print("✅ Test 3 PASS: Signal door and frame meshes created with correct dimensions")

	# Test 4: Связка рамки и двери по sig_id и запуск обратного отсчёта
	print("\n--- Test 4: Linked pair trigger & countdown ---")
	var gate = SignalGateScript.new()
	root.add_child(gate)
	gate.setup("sig_door_sq", Vector3.ONE, Color.VIOLET, m_d_sq, 1, 3.0)

	var frame = SignalFrameScript.new()
	root.add_child(frame)
	frame.setup("sig_frame_sq", Vector3.ONE, Color.CYAN, m_f_sq, 1, 3.0)

	assert(gate._state == SignalGateScript.State.IDLE, "Gate must start in IDLE")
	assert(gate.collision_layer == 0, "Gate must be passable in IDLE")
	assert(gate._lbl_front.text == "№1", "Gate must show pair number №1 in IDLE")
	assert(frame._lbl_front.text == "№1", "Frame must show pair number №1")
	assert(gate._lbl_front.modulate == Color(1.0, 0.55, 0.10, 1.0), "Signal gate label must be orange, got %s" % str(gate._lbl_front.modulate))
	assert(frame._lbl_front.modulate == Color(1.0, 0.55, 0.10, 1.0), "Signal frame label must be orange, got %s" % str(frame._lbl_front.modulate))
	assert(gate._lbl_front.double_sided == false, "Gate front label must be single-sided")
	assert(gate._lbl_back.double_sided == false, "Gate back label must be single-sided")
	assert(frame._lbl_front.double_sided == false, "Frame front label must be single-sided")
	assert(frame._lbl_back.double_sided == false, "Frame back label must be single-sided")

	# Симулируем касание рамки дроном
	var mock_drone = MockDrone.new()
	root.add_child(mock_drone)
	mock_drone.collision_layer = 2
	frame._on_body_entered(mock_drone)

	# Дверь должна перейти в режим COUNTDOWN на 3.0 секунды
	assert(gate._state == SignalGateScript.State.COUNTDOWN, "Gate must transition to COUNTDOWN after frame touched")
	assert(is_equal_approx(gate._time_left, 3.0), "Gate countdown must start at 3.0s")
	assert(bool(gate._shader_mat.get_shader_parameter("circle_visible")) == true, "Circle must be visible during COUNTDOWN")
	assert(bool(gate._shader_mat.get_shader_parameter("is_solid")) == false, "Gate must remain passable during COUNTDOWN")

	# Прокручиваем 1.5 секунды (половина отсчёта)
	gate._process(1.5)
	assert(is_equal_approx(gate._time_left, 1.5), "Time left must be 1.5s")
	var c_col_mid: Vector3 = gate._shader_mat.get_shader_parameter("circle_color")
	assert(c_col_mid.x > 0.4 and c_col_mid.y > 0.4, "Circle must turn yellowish at midpoint")

	# Завершаем оставшиеся 1.6 секунды -> переход в CLOSED (дверь захлопнулась!)
	gate._process(1.6)
	assert(gate._state == SignalGateScript.State.CLOSED, "Gate must transition to CLOSED when countdown finishes")
	assert(gate.collision_layer == 1, "Gate must become solid (collision layer 1)")
	assert(bool(gate._shader_mat.get_shader_parameter("is_solid")) == true, "Gate shader must be solid")
	assert(gate._lbl_front.visible == true, "Player count label must be visible when CLOSED")
	print("✅ Test 4 PASS: Linked frame triggered door, 3.0s countdown executed, circle shrunk green->red")

	# Test 5: Сокрушение дрона внутри закрывающейся сигнальной двери
	print("\n--- Test 5: Lethal crush when door closes on drone ---")
	gate._open_door() # Возвращаем в IDLE
	assert(gate._state == SignalGateScript.State.IDLE, "Gate returned to IDLE")
	mock_drone.position = gate.position # Дрон застрял внутри зоны двери
	gate._on_body_entered(mock_drone)
	gate.trigger_activation()
	gate._process(3.1) # Время вышло -> дверь материализуется
	assert(mock_drone.is_dead == true, "Drone inside signal door zone MUST DIE when door materializes!")
	assert(mock_drone.died_count == 1, "Mock drone die() called once")
	print("✅ Test 5 PASS: Drone crushed and killed inside closing signal door")

	# Test 6: Спавн объектов в редакторе (editor ghost / StaticBody3D)
	print("\n--- Test 6: Editor object building ---")
	var o_door := {"type": "sig_door_sq", "pos": [0, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 0, 1, 1], "sig_id": 2, "sig_delay": 4.5}
	var ed_door = IO.build_object(o_door, true, false, true, true)
	assert(ed_door != null, "Editor signal door must build")
	assert(ed_door.name == "SignalGate", "Editor door name must be SignalGate")
	var lbl_found := false
	for ch in ed_door.get_children():
		if ch is Label3D and (ch as Label3D).text == "№2":
			lbl_found = true
			break
	assert(lbl_found, "Editor signal door must show pair label №2")

	var o_frame := {"type": "sig_frame_circle", "pos": [5, 0, 0], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [0, 1, 1, 1], "sig_id": 2, "sig_delay": 4.5}
	var ed_frame = IO.build_object(o_frame, true, false, true, true)
	assert(ed_frame != null, "Editor signal frame must build")
	assert(ed_frame.name == "SignalFrame", "Editor frame name must be SignalFrame")
	print("✅ Test 6 PASS: Editor signal door and frame objects built with pair labels")

	gate.queue_free()
	frame.queue_free()
	mock_drone.queue_free()
	ed_door.queue_free()
	ed_frame.queue_free()

	# Test 7: Реакция сигнальной рамки на мяч и выталкивание мяча при закрытии сигнальной двери
	print("\n--- Test 7: Ball trigger on SignalFrame & ejection in SignalGate ---")
	var sig_gate = SignalGateScript.new()
	root.add_child(sig_gate)
	sig_gate.setup("sig_door_sq", Vector3.ONE, Color.VIOLET, m_d_sq, 1, 3.0)

	var sig_frame = SignalFrameScript.new()
	root.add_child(sig_frame)
	sig_frame.setup("sig_frame_sq", Vector3.ONE, Color.CYAN, m_f_sq, 1, 3.0)

	var mock_ball = MockBall.new()
	root.add_child(mock_ball)

	# 1. Мяч проходит через сигнальную рамку -> запуск countdown на двери
	sig_frame._on_body_entered(mock_ball)
	assert(sig_gate._state == SignalGateScript.State.COUNTDOWN, "Ball must trigger COUNTDOWN on signal gate via frame")

	# 2. Мяч внутри сигнальной двери при закрытии (+Z)
	mock_ball.position = Vector3(0.0, 0.0, 0.05)
	sig_gate._close_door()
	assert(sig_gate._state == SignalGateScript.State.CLOSED, "Signal gate must close")
	assert(mock_ball.position.z >= 0.37, "Ball must be pushed to +Z side of signal gate, got %f" % mock_ball.position.z)
	assert(mock_ball.velocity.z > 0.0, "Ball must have outward velocity along +Z")

	# 3. Мяч внутри сигнальной двери при закрытии (-Z)
	sig_gate._open_door()
	mock_ball.position = Vector3(0.0, 0.0, -0.05)
	mock_ball.velocity = Vector3(0.0, 0.0, 10.0)
	sig_gate._close_door()
	assert(mock_ball.position.z <= -0.37, "Ball must be pushed to -Z side of signal gate, got %f" % mock_ball.position.z)
	assert(mock_ball.velocity.z < 0.0, "Ball must have outward velocity along -Z")

	sig_gate.queue_free()
	sig_frame.queue_free()
	mock_ball.queue_free()
	print("✅ Test 7 PASS: Ball triggers SignalFrame and is cleanly ejected when SignalGate closes")

	print("\n" + "=".repeat(50))
	print("   ALL SIGNAL DOOR TESTS PASSED SUCCESSFULLY!")
	print("=".repeat(50))
	quit(0)
