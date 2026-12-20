extends SceneTree

# ==============================================================================
# test_oneway_door.gd: Тестирование односторонних фиолетовых дверей
# ==============================================================================

class MockDrone extends CharacterBody3D:
	var is_dead := false
	func die() -> void:
		is_dead = true

class MockBall extends CharacterBody3D:
	func _init() -> void:
		name = "FootballBall"
		collision_layer = 4

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING ONEWAY DOORS (oneway_door_sq & oneway_door_circle)")
	print("=".repeat(50))

	var IO = preload("res://scripts/maps/custom_map_io.gd")
	var OnewayDoorScript = preload("res://scripts/maps/oneway_door.gd")

	# Test 1: Регистрация типов в CustomMapIO
	print("\n--- Test 1: Type registration in CustomMapIO ---")
	assert(IO.TYPES.has("oneway_door_sq"), "TYPES must contain oneway_door_sq")
	assert(IO.TYPES.has("oneway_door_circle"), "TYPES must contain oneway_door_circle")
	assert(IO.TYPE_NAMES.has("oneway_door_sq"), "TYPE_NAMES must contain oneway_door_sq")
	assert(IO.TYPE_NAMES.has("oneway_door_circle"), "TYPE_NAMES must contain oneway_door_circle")
	print("✅ Test 1 PASS: Both oneway door types registered successfully")

	# Test 2: Базовые размеры и толщина
	print("\n--- Test 2: Base sizes & scale constraints ---")
	var b_sq: Vector3 = IO.base_size_for_type("oneway_door_sq")
	var b_cir: Vector3 = IO.base_size_for_type("oneway_door_circle")
	assert(b_sq == Vector3(4.0, 4.0, 0.24), "b_sq must be (4, 4, 0.24)")
	assert(b_cir == Vector3(4.0, 4.0, 0.24), "b_cir must be (4, 4, 0.24)")

	var cl_sq = IO.clamp_obj_scale("oneway_door_sq", Vector3(1.0, 1.0, 10.0))
	assert(cl_sq.z > 0.0, "Oneway door scale must be positive")
	print("✅ Test 2 PASS: Base sizes and scale verified")

	# Test 3: Генерация мешей
	print("\n--- Test 3: Mesh creation ---")
	var m_sq: Mesh = IO.make_mesh("oneway_door_sq", Vector3.ONE)
	assert(m_sq != null, "m_sq must not be null")
	var m_cir: Mesh = IO.make_mesh("oneway_door_circle", Vector3.ONE)
	assert(m_cir != null, "m_cir must not be null")
	print("✅ Test 3 PASS: Meshes generated successfully")

	# Test 4: Поведение OnewayDoor и односторонний пролёт
	print("\n--- Test 4: OnewayDoor logic and directional passing ---")
	var door = OnewayDoorScript.new()
	root.add_child(door)
	door.setup("oneway_door_sq", Vector3.ONE, Color.WHITE, m_sq, 7)

	# По умолчанию дверь твёрдая
	assert(door.collision_layer == 1, "Door collision_layer must be 1 (solid) by default")
	assert(door.door_id == 7, "Door ID must be 7")
	assert(door._lbl_id_front.text == "№7", "Front label must show №7")
	assert(door._lbl_id_back.text == "№7", "Back label must show №7")

	var drone = MockDrone.new()
	root.add_child(drone)

	# А. Подлёт со стороны входа (+Z): z = 1.0
	drone.position = door.position + Vector3(0.0, 0.0, 1.0)
	door._on_body_entered(drone)
	assert(door.get_collision_exceptions().has(drone), "Drone entering from +Z must be allowed to pass (collision exception added)")

	# Б. Дрон пролетает насквозь и выходит сзади (-Z): z = -0.5
	drone.position = door.position + Vector3(0.0, 0.0, -0.5)
	door._physics_process(0.016)
	assert(not door.get_collision_exceptions().has(drone), "After passing completely to -Z, collision exception must be removed (door becomes solid behind)")

	# В. Попытка влететь обратно с обратной стороны (-Z): z = -1.0
	drone.position = door.position + Vector3(0.0, 0.0, -1.0)
	door._on_body_entered(drone)
	assert(not door.get_collision_exceptions().has(drone), "Drone approaching from -Z must NOT be granted collision exception (blocked by solid wall)")

	print("✅ Test 4 PASS: One-way passing mechanics verified (+Z passes, -Z blocked)")

	# Test 5: Спавн через CustomMapIO
	print("\n--- Test 5: CustomMapIO build_object ---")
	var obj_dict := {
		"type": "oneway_door_sq",
		"pos": [0.0, 2.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"color": [1.0, 1.0, 1.0, 1.0],
		"door_id": 3
	}
	var game_node = IO.build_object(obj_dict, true, false, false, false)
	assert(game_node is StaticBody3D, "Game node must be StaticBody3D")
	assert(game_node.is_in_group("oneway_doors"), "Game node must be in oneway_doors group")

	var ed_node = IO.build_object(obj_dict, true, false, false, true)
	assert(ed_node.name == "OnewayDoor", "Editor node name must be OnewayDoor")
	print("✅ Test 5 PASS: build_object in game and editor modes verified")

	print("\n" + "=".repeat(50))
	print("   ALL ONEWAY DOOR TESTS PASSED!")
	print("=".repeat(50) + "\n")

	# Очистка
	door.queue_free()
	drone.queue_free()
	game_node.queue_free()
	ed_node.queue_free()
	quit()
