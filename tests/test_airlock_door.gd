extends SceneTree

# ==============================================================================
# test_airlock_door.gd: Тестирование логики дверей-шлюзов (квадрат и круг)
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
	print("   TESTING AIRLOCK DOORS (gate_sq & gate_circle)")
	print("=".repeat(50))

	var IO = preload("res://scripts/maps/custom_map_io.gd")
	var AirlockDoorScript = preload("res://scripts/maps/airlock_door.gd")

	# Test 1: Наличие типов и имён
	print("\n--- Test 1: Type registration in CustomMapIO ---")
	assert(IO.TYPES.has("gate_sq"), "TYPES must contain gate_sq")
	assert(IO.TYPES.has("gate_circle"), "TYPES must contain gate_circle")
	assert(IO.TYPE_NAMES.has("gate_sq"), "TYPE_NAMES must contain gate_sq")
	assert(IO.TYPE_NAMES.has("gate_circle"), "TYPE_NAMES must contain gate_circle")
	print("✅ Test 1 PASS: gate_sq and gate_circle registered successfully")

	# Test 2: Базовые размеры и блокировка толщины
	print("\n--- Test 2: Base sizes & scale clamping constraints ---")
	var base_sq: Vector3 = IO.base_size_for_type("gate_sq")
	var base_circle: Vector3 = IO.base_size_for_type("gate_circle")
	assert(base_sq == Vector3(4.0, 4.0, 0.24), "base_sq size must be (4, 4, 0.24)")
	assert(base_circle == Vector3(4.0, 4.0, 0.24), "base_circle size must be (4, 4, 0.24)")

	var cl_tiny = IO.clamp_obj_scale("gate_sq", Vector3(0.001, 0.001, 5.0))
	assert(is_equal_approx(cl_tiny.z, 1.0), "Gate thickness scale must always be locked to 1.0")
	var size_in_meters_x = cl_tiny.x * base_sq.x
	var size_in_meters_y = cl_tiny.y * base_sq.y
	assert(size_in_meters_x >= IO.DRONE_COLL_SIZE - 0.001, "Gate width cannot be smaller than drone size")
	assert(size_in_meters_y >= IO.DRONE_COLL_SIZE - 0.001, "Gate height cannot be smaller than drone size")

	var cl_circle_thick = IO.clamp_obj_scale("gate_circle", Vector3(2.0, 3.0, 10.0))
	assert(is_equal_approx(cl_circle_thick.z, 1.0), "Circle thickness scale must always be locked to 1.0")
	print("✅ Test 2 PASS: Scale constraints (locked thickness, min drone size) verified")

	# Test 3: Генерация мешей
	print("\n--- Test 3: Mesh creation ---")
	var mesh_sq: Mesh = IO.make_mesh("gate_sq", Vector3(1.0, 1.0, 1.0))
	assert(mesh_sq != null, "gate_sq mesh must not be null")
	var aabb_sq: AABB = mesh_sq.get_aabb()
	assert(is_equal_approx(aabb_sq.size.z, 0.24), "gate_sq thickness must be 0.24m")

	var mesh_circle: Mesh = IO.make_mesh("gate_circle", Vector3(1.0, 1.0, 1.0))
	assert(mesh_circle != null, "gate_circle mesh must not be null")
	var aabb_circle: AABB = mesh_circle.get_aabb()
	assert(is_equal_approx(aabb_circle.size.z, 0.24), "gate_circle thickness must be 0.24m")
	print("✅ Test 3 PASS: Meshes generated with correct thickness and bounds")

	# Test 4: Логика работы состояний шлюза, шейдера и круга-таймера
	print("\n--- Test 4: AirlockDoor state transitions & shrinking circle timer ---")
	var door = AirlockDoorScript.new()
	root.add_child(door)
	door.setup("gate_sq", Vector3.ONE, Color.CYAN, mesh_sq)

	assert(door._state == AirlockDoorScript.State.IDLE, "Door must start in IDLE")
	assert(door.collision_layer == 0, "Door collision must be 0 (passable) in IDLE")
	assert(bool(door._shader_mat.get_shader_parameter("circle_visible")) == false, "Circle must be hidden in IDLE")
	assert(bool(door._shader_mat.get_shader_parameter("is_solid")) == false, "Must not be solid in IDLE")

	# Симулируем пролёт силуэта дроном насквозь
	var mock_drone = MockDrone.new()
	root.add_child(mock_drone)
	mock_drone.collision_layer = 2
	door._on_body_entered(mock_drone)

	# Время спавна сокращено до 0.5s!
	assert(door._state == AirlockDoorScript.State.ARMING, "Door must transition to ARMING")
	assert(is_equal_approx(door._time_left, 0.5), "ARMING countdown must start at 0.5s")
	assert(bool(door._shader_mat.get_shader_parameter("circle_visible")) == false, "Circle must remain hidden during ARMING")

	# Дрон успешно пролетел сквозь силуэт и находится на расстоянии 5м
	mock_drone.position = Vector3(0.0, 0.0, 5.0)
	door._on_body_exited(mock_drone)

	# Прокручиваем 0.25 сек таймера (половина ARMING)
	door._process(0.25)
	assert(is_equal_approx(door._time_left, 0.25), "Time left must be 0.25s")

	# Завершаем 0.5 сек отсчёта → переход в CLOSED
	door._process(0.26)
	assert(door._state == AirlockDoorScript.State.CLOSED, "Door must transition to CLOSED after 0.5s")
	assert(door.collision_layer == 1, "Door collision must be 1 (solid) when CLOSED")
	assert(bool(door._shader_mat.get_shader_parameter("is_solid")) == true, "Shader must be solid when CLOSED")
	assert(bool(door._shader_mat.get_shader_parameter("circle_visible")) == true, "Circle must become visible when CLOSED")
	assert(door._lbl_front.visible == true, "Front count label must be visible when CLOSED")
	print("DEBUG: lbl render_priority=", door._lbl_front.render_priority, " outline_render_priority=", door._lbl_front.outline_render_priority)
	assert(door._lbl_front.double_sided == false, "Front label must be single-sided")
	assert(door._lbl_back.double_sided == false, "Back label must be single-sided")
	var prev_px: float = door._lbl_front.pixel_size
	door.update_size(Vector3(2.0, 2.0, 1.0))
	assert(door._lbl_front.pixel_size > prev_px, "Label must adapt size when door is scaled up")
	door.update_size(Vector3(1.0, 1.0, 1.0))

	# На старте закрытия: круг большой и зеленый
	var r_start: float = float(door._shader_mat.get_shader_parameter("circle_radius"))
	var c_start: Vector3 = door._shader_mat.get_shader_parameter("circle_color")
	assert(r_start > 1.0, "Circle radius must start big")
	assert(c_start.y > c_start.x, "Circle color must start green (G > R)")

	# Прокручиваем 10 сек (середина при 0 дронов, скорость 0.6/с -> списано 6.0с, осталось 6.0с)
	door._process(10.0)
	var r_mid: float = float(door._shader_mat.get_shader_parameter("circle_radius"))
	var c_mid: Vector3 = door._shader_mat.get_shader_parameter("circle_color")
	assert(r_mid < r_start, "Circle must shrink over time")
	assert(c_mid.x > 0.4 and c_mid.y > 0.4, "Circle color must be yellowish at midpoint")

	# Прокручиваем еще 9.5 сек (осталось 0.5с): круг маленький и красный
	door._process(9.5)
	var r_end: float = float(door._shader_mat.get_shader_parameter("circle_radius"))
	var c_end: Vector3 = door._shader_mat.get_shader_parameter("circle_color")
	assert(r_end < r_mid, "Circle must be tiny near the end")
	assert(c_end.x > c_end.y, "Circle color must become red (R > G)")

	# Завершаем закрытие (0.6 * 1.5 = 0.9с > 0.5с) → переход обратно в IDLE
	door._process(1.5)
	assert(door._state == AirlockDoorScript.State.IDLE, "Door must return to IDLE")
	assert(door.collision_layer == 0, "Door collision must be 0 when IDLE again")
	assert(bool(door._shader_mat.get_shader_parameter("circle_visible")) == false, "Circle must be hidden again in IDLE")
	assert(bool(door._shader_mat.get_shader_parameter("is_solid")) == false, "Must return to transparent silhouette in IDLE")
	assert(door._lbl_front.visible == false, "Front count label must be hidden when IDLE")
	assert(door._lbl_back.visible == false, "Back count label must be hidden when IDLE")
	print("✅ Test 4 PASS: State machine, 0.5s spawn, dynamic countdown, and shrinking green->red circle verified")

	# Test 5: Уничтожение дрона при закрытии шлюза (Crush)
	print("\n--- Test 5: Lethal crush when door closes on drone hitbox ---")
	mock_drone.position = door.position # Помещаем дрон прямо внутрь двери
	door._on_body_entered(mock_drone)
	assert(door._is_inside_door_zone(mock_drone), "Drone must be detected inside door zone")
	assert(door._state == AirlockDoorScript.State.ARMING, "Entering zone should start ARMING")
	assert(mock_drone.is_dead == false, "Drone should not be dead during ARMING")
	door._process(0.51) # Закрываем шлюз через 0.5 сек
	assert(door._state == AirlockDoorScript.State.CLOSED, "Door must close")
	assert(mock_drone.is_dead == true, "Drone inside door zone MUST DIE when door closes!")
	assert(mock_drone.died_count == 1, "Mock drone die() called exactly once")
	print("✅ Test 5 PASS: Lethal crush successfully killed drone inside door zone")

	door.queue_free()
	mock_drone.queue_free()

	# Test 6: Проверка спавна призрака шлюзов в редакторе (отсутствие краша _tint_ghost)
	print("\n--- Test 6: Editor ghost building & ShaderMaterial tinting ---")
	var ghost_circle = IO.build_object({"type": "gate_circle", "scale": [1, 1, 1], "color": [0.2, 0.8, 1.0, 1.0]}, false, true)
	assert(ghost_circle != null, "ghost_circle must not be null")
	var gmi_c := ghost_circle.get_child(0) as MeshInstance3D
	assert(gmi_c.material_override is ShaderMaterial, "Gate ghost must have ShaderMaterial")
	var sm_c := gmi_c.material_override as ShaderMaterial
	sm_c.set_shader_parameter("door_color", Vector3(1.0, 0.15, 0.15))
	assert(sm_c.get_shader_parameter("door_color") == Vector3(1.0, 0.15, 0.15), "Shader door_color must update")

	var ghost_sq = IO.build_object({"type": "gate_sq", "scale": [1, 1, 1], "color": [0.2, 0.8, 1.0, 1.0]}, false, true)
	assert(ghost_sq != null, "ghost_sq must not be null")
	var gmi_s := ghost_sq.get_child(0) as MeshInstance3D
	assert(gmi_s.material_override is ShaderMaterial, "Square gate ghost must have ShaderMaterial")
	ghost_circle.queue_free()
	ghost_sq.queue_free()
	print("✅ Test 6 PASS: Editor ghost building & material tinting verified without crashes")

	# Test 7: Синхронизация шлюзов с реплеем (Replay state recording & apply)
	print("\n--- Test 7: Airlock door replay state sync ---")
	var live_door = IO.build_object({"type": "gate_sq", "scale": [1, 1, 1], "color": [0.85, 0.88, 0.92, 1.0]}, false, false)
	assert(live_door.is_in_group("airlock_doors"), "AirlockDoor must be in group airlock_doors")
	
	# В нетронутом состоянии (IDLE) - дверь прозрачная и круг скрыт
	var st_idle = live_door.get_replay_state()
	assert(st_idle.is_solid == false, "Idle door must be non-solid")
	assert(st_idle.circle_visible == false, "Idle door circle must be hidden")
	
	# При закрытии (CLOSED) - дверь твердая и круг виден
	live_door._close_door()
	var st_closed = live_door.get_replay_state()
	assert(st_closed.is_solid == true, "Closed door must be solid")
	assert(st_closed.circle_visible == true, "Closed door circle must be visible")
	assert(st_closed.circle_radius > 0.0, "Closed door circle radius must be > 0")
	
	# Проверяем, что apply_replay_state воспроизводит состояние без мерцания
	live_door.apply_replay_state(st_idle)
	var sm_test = live_door._shader_mat as ShaderMaterial
	assert(bool(sm_test.get_shader_parameter("is_solid")) == false, "Applied idle is_solid must be false")
	assert(bool(sm_test.get_shader_parameter("circle_visible")) == false, "Applied idle circle_visible must be false")
	
	live_door.apply_replay_state(st_closed)
	assert(bool(sm_test.get_shader_parameter("is_solid")) == true, "Applied closed is_solid must be true")
	assert(bool(sm_test.get_shader_parameter("circle_visible")) == true, "Applied closed circle_visible must be true")
	
	live_door.restore_live_visuals()
	live_door.queue_free()
	print("✅ Test 7 PASS: Replay state correctly records and applies transparent/solid states with circle")

	# Test 8: Реакция шлюза на мяч и выталкивание мяча при закрытии
	print("\n--- Test 8: Ball trigger & ejection when inside closing door ---")
	var ball_door = AirlockDoorScript.new()
	root.add_child(ball_door)
	ball_door.setup("gate_sq", Vector3.ONE, Color.CYAN, mesh_sq)

	var mock_ball = MockBall.new()
	root.add_child(mock_ball)
	mock_ball.position = Vector3(0.0, 0.0, 0.0)

	# 1. Мяч касается шлюза в состоянии IDLE -> переход в ARMING
	ball_door._on_body_entered(mock_ball)
	assert(ball_door._state == AirlockDoorScript.State.ARMING, "Ball must trigger ARMING on airlock door")

	# 2. Мяч находится внутри двери со смещением +Z (0.05м): большая часть объёма спереди (+Z)
	mock_ball.position = Vector3(0.0, 0.0, 0.05)
	ball_door._close_door()
	assert(ball_door._state == AirlockDoorScript.State.CLOSED, "Door must be closed")
	assert(mock_ball.position.z >= 0.37, "Ball must be pushed out to +Z side where volume was largest, got %f" % mock_ball.position.z)
	assert(mock_ball.velocity.z > 0.0, "Ball must have outward velocity along +Z")

	# 3. Мяч со смещением -Z (-0.05м): большая часть объёма сзади (-Z)
	ball_door._open_door()
	mock_ball.position = Vector3(0.0, 0.0, -0.05)
	mock_ball.velocity = Vector3(0.0, 0.0, 10.0)
	ball_door._close_door()
	assert(mock_ball.position.z <= -0.37, "Ball must be pushed out to -Z side where volume was largest, got %f" % mock_ball.position.z)
	assert(mock_ball.velocity.z < 0.0, "Ball must have outward velocity along -Z (bounced)")

	ball_door.queue_free()
	mock_ball.queue_free()
	print("✅ Test 8 PASS: Ball triggers airlock arming and is cleanly ejected to the side with most volume")

	print("\n" + "=".repeat(50))
	print("   ALL AIRLOCK DOOR TESTS PASSED SUCCESSFULLY!")
	print("=".repeat(50))
	quit(0)
