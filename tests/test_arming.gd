extends SceneTree

# ==============================================================================
# test_arming.gd: Проверка армирования пульта и клавиатуры (ТЗ B4.2, 6)
# ==============================================================================

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING DRONE ARMING LOGIC (ТЗ B4.2)")
	print("=".repeat(50))

	# 1. Обеспечиваем наличие InputRouter
	var input_router = root.get_node_or_null("InputRouter")
	if not input_router:
		var input_router_script = load("res://scripts/autoload/input_router.gd")
		input_router = input_router_script.new()
		input_router.name = "InputRouter"
		root.add_child(input_router)
	input_router.device_id = 0

	# 2. Загружаем арену
	const GameRules = preload("res://autoload/game_rules.gd")
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load MAP_PATH scene")
	var arena = scene.instantiate()
	root.add_child(arena)

	await process_frame
	await physics_frame

	var drone = arena.get_node_or_null("PlayerDrone")
	assert(drone != null, "PlayerDrone node not found in arena")
	print("✓ Arena and PlayerDrone initialized")

	# --------------------------------------------------------------------------
	# Test 1: При высоком газе без опускания ниже ARM_LOW дрон НЕ армируется
	# --------------------------------------------------------------------------
	print("\n--- Test 1: Throttle stays high without lowering → stays DISARMED ---")
	var state = {"thr": 0.5} # norm_throttle = (0.5+1)/2 = 0.75 > ARM_LOW (0.15)
	input_router.debug_axis_provider = func(_dev: int, axis: int) -> float:
		if axis == drone.axis_throttle:
			return -state.thr if drone.inv_throttle else state.thr
		return 0.0

	drone.reset_drone()
	for i in range(10):
		await physics_frame

	assert(drone.is_armed == false, "Drone must NOT arm if throttle was never below ARM_LOW")
	assert(drone.arm_ready == false, "arm_ready must remain false")
	print("✅ Test 1 PASS: Drone stays DISARMED when throttle never drops below ARM_LOW")

	# --------------------------------------------------------------------------
	# Test 2: Опускание газа ниже ARM_LOW → arm_ready = true, затем газ вверх → ARMED
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Throttle lowered below 15% (READY), then raised above 20% (ARMED) ---")
	state.thr = -1.0 # 0% throttle, norm_throttle = 0.0 <= ARM_LOW (0.15)
	for i in range(5):
		await physics_frame

	assert(drone.arm_ready == true, "arm_ready must be true when throttle drops below ARM_LOW")
	assert(drone.is_armed == false, "Drone should not yet be armed until throttle is raised")
	print("✓ Throttle at zero → arm_ready = true (READY state)")

	# Поднимаем газ выше ARM_HIGH (0.20)
	state.thr = 1.0 # 100% throttle, norm_throttle = 1.0 >= ARM_HIGH (0.20)
	await physics_frame
	assert(drone.is_armed == true, "Drone must be ARMED after throttle raised above ARM_HIGH")
	print("✓ Throttle raised → is_armed = true (ARMED)")

	# Даем 30 физических кадров — тяга должна поднять дрон
	var initial_y = drone.global_position.y
	for i in range(35):
		await physics_frame

	var y_diff = drone.global_position.y - initial_y
	print("Altitude change after 35 frames: %+.2f m (velocity.y = %+.2f m/s)" % [y_diff, drone.velocity.y])
	assert(drone.velocity.y > 0.0 or y_diff > 0.1, "Drone altitude/velocity must increase when ARMED with full throttle")
	print("✅ Test 2 PASS: Drone successfully armed and gained altitude/velocity")

	# --------------------------------------------------------------------------
	# Test 3: Без пульта дрон не армируется; с провайдером армируется корректно
	# --------------------------------------------------------------------------
	print("\n--- Test 3: No device cannot arm; debug_axis_provider arms correctly ---")
	drone.reset_drone()
	assert(drone.is_armed == false and drone.arm_ready == false, "reset_drone must reset arming flags")

	input_router.debug_axis_provider = Callable()
	input_router.device_id = -1
	assert(not input_router.has_device(), "No device must make has_device() false")

	for i in range(5):
		await physics_frame

	assert(drone.arm_ready == false, "arm_ready should remain false when no device connected")
	assert(drone.is_armed == false, "Drone should not be armed without device")

	# Подаём стики через debug_axis_provider
	# 1. Газ в ноль
	state.thr = -1.0
	input_router.debug_axis_provider = func(_dev: int, axis: int) -> float:
		if axis == drone.axis_throttle:
			return -state.thr if drone.inv_throttle else state.thr
		return 0.0

	for i in range(5):
		await physics_frame

	assert(drone.arm_ready == true, "arm_ready should be true when throttle is at minimum")
	assert(drone.is_armed == false, "Drone should not be armed yet")

	# 2. Поднимаем газ (100% throttle)
	state.thr = 1.0
	await physics_frame
	assert(drone.is_armed == true, "Drone must be ARMED after throttle raised above ARM_HIGH")

	initial_y = drone.global_position.y
	for i in range(35):
		await physics_frame

	assert(drone.velocity.y > 0.0 or drone.global_position.y > initial_y + 0.1, "Drone must gain altitude with armed throttle")
	print("✅ Test 3 PASS: Arming with controller works correctly; no-device blocks arming")

	# Восстанавливаем состояние
	input_router.debug_axis_provider = Callable()
	arena.queue_free()

	print("\n" + "=".repeat(50))
	print("🎉 ALL DRONE ARMING TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
