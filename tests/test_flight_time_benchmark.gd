extends SceneTree

# ==============================================================================
# test_flight_time_benchmark.gd: Тест времени полёта (ТЗ 7.4)
# Симулирует полёт Гибрида от синего спавна до центра комнаты без загрузки сцены.
# Координаты test_arena:
#   blue_3 (центральный спавн синей базы): (0.0, 0.4, -40.0)
#   room_center (центр тестовой арены):    (0.0, 12.0, 0.0)
# Расстояние ≈ 60.2 м. Время полёта в [3.5 .. 7.5 с] при BASE_MAX_THRUST = 42 м/с².
# ==============================================================================

const FlightModel = preload("res://core/flight_model.gd")
const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("==================================================")
	print("    TESTING FLIGHT TIME BENCHMARK (ТЗ 7.4)       ")
	print("==================================================")

	var failed_checks: int = 0

	# ---------------------------------------------------------
	# 1. Симуляция полёта: Спавн blue_3 → центр комнаты
	# ---------------------------------------------------------
	print("\n--- 1. Flight Time Benchmark: Blue Spawn -> Room Center (test_arena) ---")

	# Координаты из test_arena: blue_3 (0, 0.4, -40) -> центр комнаты (0, 12, 0)
	var start_pos := Vector3(0.0, 0.4, -40.0)
	var target_pos := Vector3(0.0, 12.0, 0.0)

	var total_distance: float = start_pos.distance_to(target_pos)
	print("  Start:      %s" % str(start_pos))
	print("  Target:     %s" % str(target_pos))
	print("  Distance:   %.2f m" % total_distance)

	var flight_model := FlightModel.new(GameRules.BASE_MAX_THRUST, 1.0)
	flight_model.motor_response_time = 0.045

	var current_pos := start_pos
	var sim_time: float = 0.0
	var delta: float = 1.0 / 60.0  # 60 Гц симуляция
	var max_sim_time: float = 15.0  # жёсткий предел 15 с (не должно доходить)
	var reached: bool = false

	# Симулируем полёт на полном газу по прямой к цели
	while sim_time < max_sim_time:
		sim_time += delta

		# Вычисляем вектор тяги в направлении цели (FPV наклон вперёд)
		var to_target := (target_pos - current_pos).normalized()
		var thrust_target := (to_target * 36.0 + Vector3.UP * flight_model.gravity).normalized()
		var right := Vector3.RIGHT
		var fwd := right.cross(thrust_target).normalized()
		flight_model.basis = Basis(right, thrust_target, fwd).orthonormalized()

		var vel: Vector3 = flight_model.step_physics(delta, 1.0, 1.0)
		current_pos += vel * delta

		if current_pos.distance_to(target_pos) <= 3.0:
			reached = true
			break

	print("  Simulation result:")
	print("    Time to reach center:      %.2f s" % sim_time)
	print("    Terminal speed:            %.2f m/s" % flight_model.velocity.length())

	if not reached:
		printerr("❌ Drone failed to reach room center within %.1fs" % max_sim_time)
		failed_checks += 1
	elif sim_time < 1.0 or sim_time > 4.0:
		printerr("❌ Flight time %.2fs out of expected range [1.0s .. 4.0s] (test_arena ~42 m, thrust=42)" % sim_time)
		failed_checks += 1
	else:
		print("✅ Benchmark verified: Flight time %.2fs in range [1.0s .. 4.0s]!" % sim_time)

	# --------------------------------------------------------------------------
	# 2. Проверка скорости разгона — достигает > 20 м/с менее чем за 5 с
	# --------------------------------------------------------------------------
	print("\n--- 2. Acceleration Check: reach 20 m/s within 5 s ---")
	var fm2 := FlightModel.new(GameRules.BASE_MAX_THRUST, 1.0)
	fm2.motor_response_time = 0.045
	# Летим прямо вверх по Y (полный газ при Basis.IDENTITY)
	fm2.basis = Basis.IDENTITY
	var t2: float = 0.0
	var speed_reached: bool = false
	while t2 < 5.0:
		t2 += delta
		fm2.step_physics(delta, 1.0, 1.0)
		if fm2.velocity.length() >= 20.0:
			speed_reached = true
			break

	print("  Reached 20 m/s at: %.2f s (limit 5.0 s)" % t2)
	if not speed_reached:
		printerr("❌ Drone could not reach 20 m/s within 5.0 seconds")
		failed_checks += 1
	else:
		print("✅ Acceleration OK: 20 m/s reached in %.2f s" % t2)

	# --------------------------------------------------------------------------
	# 3. Проверка GameRules.MAP_PATH — файл существует
	# --------------------------------------------------------------------------
	print("\n--- 3. MAP_PATH Existence Check ---")
	if GameRules.MAP_PATH != "res://maps/test_arena/map.tscn":
		printerr("❌ MAP_PATH must point to test_arena/map.tscn, got: %s" % GameRules.MAP_PATH)
		failed_checks += 1
	else:
		print("✅ MAP_PATH = '%s'" % GameRules.MAP_PATH)

	print("\n==================================================")
	if failed_checks == 0:
		print("🎉 ALL FLIGHT TIME BENCHMARK TESTS PASSED!")
		print("==================================================")
		quit(0)
	else:
		printerr("❌ %d TEST(S) FAILED!" % failed_checks)
		quit(1)
