extends SceneTree

# ==============================================================================
# Unit Test: GEPRC MARK5 6S Real-World Drone Physics Verification
# Tests mass, thrust-to-weight ratio (10.5:1), 30ms motor response, hover point,
# horizontal top speed (140-160 km/h), and Acro gyro dynamics.
# ==============================================================================

const FlightModel = preload("res://core/flight_model.gd")
const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("==================================================")
	print("   TESTING GEPRC MARK5 6S REALISTIC DRONE PHYSICS ")
	print("==================================================")

	var failed_checks: int = 0

	# --------------------------------------------------------------------------
	# 1. Спецификация и физические константы в GameRules
	# --------------------------------------------------------------------------
	print("\n--- 1. GameRules GEPRC MARK5 6S Constants Check ---")
	if not is_equal_approx(GameRules.DRONE_MASS, 0.65):
		printerr("❌ DRONE_MASS must be 0.65 kg (650g AUW with 6S 1400mAh LiPo)")
		failed_checks += 1
	else:
		print("✓ DRONE_MASS verified: 0.65 kg (650g AUW)")

	if not is_equal_approx(GameRules.DRONE_WHEELBASE, 0.225):
		printerr("❌ DRONE_WHEELBASE must be 0.225 m (225mm diagonal frame)")
		failed_checks += 1
	else:
		print("✓ DRONE_WHEELBASE verified: 0.225 m (225mm frame)")

	if not is_equal_approx(GameRules.FLIGHT_MAX_THRUST, 102.6):
		printerr("❌ FLIGHT_MAX_THRUST must be 102.6 m/s² (10.5g acceleration, 6.8 kg thrust)")
		failed_checks += 1
	else:
		var twr = GameRules.FLIGHT_MAX_THRUST / 9.81
		print("✓ FLIGHT_MAX_THRUST verified: %.2f m/s² (TWR: %.1f:1 - true 6S punch-out)" % [GameRules.FLIGHT_MAX_THRUST, twr])

	if not is_equal_approx(GameRules.FLIGHT_MOTOR_RESPONSE, 0.030):
		printerr("❌ FLIGHT_MOTOR_RESPONSE must be 0.030 s (30ms high-torque motor response)")
		failed_checks += 1
	else:
		print("✓ FLIGHT_MOTOR_RESPONSE verified: 30 ms (SPEEDX2 2107.5 1960KV)")

	if not is_equal_approx(GameRules.FLIGHT_HOVER_THROTTLE, 0.27):
		printerr("❌ FLIGHT_HOVER_THROTTLE must be 0.27 (~27% stick for hover)")
		failed_checks += 1
	else:
		print("✓ FLIGHT_HOVER_THROTTLE verified: 27% hover point")

	if not is_equal_approx(GameRules.FLIGHT_THRUST_EXP, 1.8):
		printerr("❌ FLIGHT_THRUST_EXP must be 1.8")
		failed_checks += 1
	else:
		print("✓ FLIGHT_THRUST_EXP verified: 1.8")

	if not is_equal_approx(GameRules.FLIGHT_ROTOR_PLANE_DRAG, 0.90):
		printerr("❌ FLIGHT_ROTOR_PLANE_DRAG must be 0.90")
		failed_checks += 1
	else:
		print("✓ FLIGHT_ROTOR_PLANE_DRAG verified: 0.90")

	if not is_equal_approx(GameRules.FLIGHT_GRAVITY, 9.81):
		printerr("❌ FLIGHT_GRAVITY must be 9.81 m/s² (Liftoff Variant A)")
		failed_checks += 1
	else:
		print("✓ FLIGHT_GRAVITY verified: 9.81 m/s²")

	if not is_equal_approx(GameRules.FLIGHT_DRAG_LINEAR, 0.03):
		printerr("❌ FLIGHT_DRAG_LINEAR must be 0.03 (real 5\" 6S aerodynamics)")
		failed_checks += 1
	else:
		print("✓ FLIGHT_DRAG_LINEAR verified: 0.03")

	if not is_equal_approx(GameRules.FLIGHT_DRAG_QUAD, 0.012):
		printerr("❌ FLIGHT_DRAG_QUAD must be 0.012 (real 5\" 6S aerodynamics)")
		failed_checks += 1
	else:
		print("✓ FLIGHT_DRAG_QUAD verified: 0.012")

	if not is_equal_approx(GameRules.FLIGHT_AXIAL_THRUST_LOSS, 0.0175):
		printerr("❌ FLIGHT_AXIAL_THRUST_LOSS must be 0.0175 (real 5\" 6S aerodynamics)")
		failed_checks += 1
	else:
		print("✓ FLIGHT_AXIAL_THRUST_LOSS verified: 0.0175")

	# --------------------------------------------------------------------------
	# 2. FlightModel: Профиль GEPRC MARK5 6S
	# --------------------------------------------------------------------------
	print("\n--- 2. FlightModel Mark5 Profile Application Check ---")
	var fm = FlightModel.new()
	fm.apply_mark5_profile()

	if not is_equal_approx(fm.max_thrust, 102.6):
		printerr("❌ fm.max_thrust is not 102.6: %f" % fm.max_thrust)
		failed_checks += 1
	else:
		print("✓ FlightModel max_thrust correctly applied (102.6 m/s²)")

	if not is_equal_approx(fm.motor_response_time, 0.030):
		printerr("❌ fm.motor_response_time is not 0.030: %f" % fm.motor_response_time)
		failed_checks += 1
	else:
		print("✓ FlightModel motor response time applied (30 ms)")

	if not is_equal_approx(fm.throttle_mid, 0.27):
		printerr("❌ fm.throttle_mid is not 0.27: %f" % fm.throttle_mid)
		failed_checks += 1
	else:
		print("✓ FlightModel hover throttle mid applied (0.27)")

	# --------------------------------------------------------------------------
	# 3. Скорость установившегося горизонтального полёта (140 - 160 км/ч)
	# --------------------------------------------------------------------------
	print("\n--- 3. Terminal Horizontal Speed Check (Real MARK5: 140-160 km/h) ---")
	var v_term = fm.calculate_terminal_velocity()
	var v_term_kmh = v_term * 3.6
	print("  Calculated terminal speed: %.2f m/s (%.1f km/h)" % [v_term, v_term_kmh])

	if v_term < 39.0 or v_term > 46.0:
		printerr("❌ Terminal speed %.2f m/s is outside realistic 140-160 km/h range" % v_term)
		failed_checks += 1
	else:
		print("✓ Terminal horizontal speed meets real-world MARK5 spec: %.1f km/h (range: 140-160 km/h)" % v_term_kmh)

	# --------------------------------------------------------------------------
	# 4. Моделирование разгона и точки висения
	# --------------------------------------------------------------------------
	print("\n--- 4. Hover Throttle & Punch-Out Simulation Check ---")
	# Висение: при нелинейной тяге винта (thr^1.8) точка висения около ~27% стика
	var thr_for_hover: float = FlightModel.evaluate_throttle_curve(0.27, fm.throttle_mid, fm.throttle_expo)
	var thrust_at_hover: float = pow(thr_for_hover, fm.thrust_curve_exp) * fm.max_thrust
	var thr_low: float = FlightModel.evaluate_throttle_curve(0.15, fm.throttle_mid, fm.throttle_expo)
	var thrust_at_low: float = pow(thr_low, fm.thrust_curve_exp) * fm.max_thrust
	print("  Hover test at 27%% stick: thr=%.3f, thrust=%.2f m/s² (gravity=9.81); at 15%% stick: thrust=%.2f m/s²" % [thr_for_hover, thrust_at_hover, thrust_at_low])
	if thrust_at_hover < 8.0 or thrust_at_hover > 11.5 or thrust_at_low >= 5.0:
		printerr("❌ Hover/low-throttle envelope invalid: hover=%.2f, low=%.2f" % [thrust_at_hover, thrust_at_low])
		failed_checks += 1
	else:
		print("✓ Hover balance verified (~27%% stick) with realistic low-throttle weight (< 5 m/s² at 15%%)")

	# Разгон на 100% газе вертикально (Punch-out)
	var fm_punch = FlightModel.new()
	fm_punch.apply_mark5_profile()
	fm_punch.basis = Basis.IDENTITY # тяга строго вверх (basis.y)
	var dt = 1.0 / 120.0
	for _i in range(120): # 1 секунда полного газа
		fm_punch.step_physics(dt, 1.0)

	var punch_speed = fm_punch.velocity.y
	print("  Vertical speed after 1.0s full throttle: %.2f m/s (%.1f km/h)" % [punch_speed, punch_speed * 3.6])
	if punch_speed < 35.0:
		printerr("❌ 6S punch-out is too weak: %f m/s" % punch_speed)
		failed_checks += 1
	else:
		print("✓ 6S Punch-out verified: explosive vertical climb > 35 m/s (%.1f km/h) in 1 second" % (punch_speed * 3.6))

	# --------------------------------------------------------------------------
	# 5. Динамика отклика моторов (30 мс постоянная времени)
	# --------------------------------------------------------------------------
	print("\n--- 5. Motor Spool-Up Dynamics (30ms tau) ---")
	var fm_motor = FlightModel.new()
	fm_motor.apply_mark5_profile()
	fm_motor.actual_throttle = 0.0

	# 1 tau (30 мс) -> ~63.2% отклика
	for _i in range(3):
		fm_motor.update_motor_lag(1.0, 0.010)
	print("  Throttle at 30ms (1 tau): %.3f (expected ~0.63)" % fm_motor.actual_throttle)
	if fm_motor.actual_throttle < 0.55 or fm_motor.actual_throttle > 0.70:
		printerr("❌ Motor response at 30ms off: %f" % fm_motor.actual_throttle)
		failed_checks += 1
	else:
		print("✓ 30ms motor step response matches first-order exponential filter")

	# 5 tau (150 мс) -> >98%
	for _i in range(12):
		fm_motor.update_motor_lag(1.0, 0.010)
	print("  Throttle at 150ms (5 tau): %.3f" % fm_motor.actual_throttle)
	if fm_motor.actual_throttle < 0.98:
		printerr("❌ Motor failed to reach 98%% thrust at 150ms: %f" % fm_motor.actual_throttle)
		failed_checks += 1
	else:
		print("✓ Full thrust reached in ~150ms")

	# --------------------------------------------------------------------------
	# 6. Acro-вращение и фильтрация гироскопа ICM42688
	# --------------------------------------------------------------------------
	print("\n--- 6. Acro Gyro Filtering & Basis Stability ---")
	var fm_acro = FlightModel.new()
	fm_acro.apply_mark5_profile()
	fm_acro.basis = Basis.IDENTITY

	for _i in range(600):
		fm_acro.apply_acro_rotation(700.0, -500.0, 400.0, 1.0 / 120.0)

	var det = fm_acro.basis.determinant()
	if absf(det - 1.0) > 0.0001:
		printerr("❌ Acro basis determinant drifted: %f" % det)
		failed_checks += 1
	else:
		print("✓ Acro rotation perfectly stable & orthonormalized (det: %.6f)" % det)

	# --------------------------------------------------------------------------
	# 7. Инерционный выбег при сбросе газа (Liftoff Вариант А)
	# --------------------------------------------------------------------------
	print("\n--- 7. Ballistic Coasting Inertia Check (Liftoff Variant A) ---")
	var fm_coast := FlightModel.new()
	fm_coast.apply_mark5_profile()
	fm_coast.basis = Basis.IDENTITY
	fm_coast.velocity = Vector3(0.0, 25.0, 0.0)
	fm_coast.actual_throttle = 0.0
	var coast_height: float = 0.0
	var coast_time: float = 0.0
	var coast_dt: float = 1.0 / 120.0
	while fm_coast.velocity.y > 0.0 and coast_time < 10.0:
		fm_coast.step_physics(coast_dt, 0.0)
		if fm_coast.velocity.y > 0.0:
			coast_height += fm_coast.velocity.y * coast_dt
			coast_time += coast_dt
	print("  Ballistic coast from 25 m/s up: height = %.2f m, apex time = %.2f s" % [coast_height, coast_time])
	if coast_height < 21.0 or coast_height > 25.0 or coast_time < 1.9:
		printerr("❌ Ballistic coasting out of realistic 5\" 6S range (21.0..25.0 m, >=1.9 s): %.2f m / %.2f s" % [coast_height, coast_time])
		failed_checks += 1
	else:
		print("✓ Ballistic coasting inertia matches real 5\" 6S physics")

	# Свободное падение 1.0 с и установившаяся скорость падения (~27 м/с)
	var fm_fall := FlightModel.new()
	fm_fall.apply_mark5_profile()
	fm_fall.basis = Basis.IDENTITY
	fm_fall.velocity = Vector3.ZERO
	fm_fall.actual_throttle = 0.0
	for _i in range(120):
		fm_fall.step_physics(coast_dt, 0.0)
	var fall_1s: float = absf(fm_fall.velocity.y)
	for _i in range(120 * 14):
		fm_fall.step_physics(coast_dt, 0.0)
	var fall_term: float = absf(fm_fall.velocity.y)
	print("  Free fall: 1.0s = %.2f m/s, terminal = %.2f m/s (%.1f km/h)" % [fall_1s, fall_term, fall_term * 3.6])
	if fall_1s < 8.8 or fall_term < 25.0 or fall_term > 30.0:
		printerr("❌ Free fall dynamics unrealistic: 1s=%.2f m/s, terminal=%.2f m/s" % [fall_1s, fall_term])
		failed_checks += 1
	else:
		print("✓ Free fall dynamics realistic (1s >= 8.8 m/s, terminal ~27 m/s)")

	print("\n==================================================")
	if failed_checks == 0:
		print("🎉 ALL GEPRC MARK5 6S REALISTIC PHYSICS CHECKS PASSED!")
		print("==================================================")
		quit(0)
	else:
		printerr("❌ %d CHECKS FAILED!" % failed_checks)
		quit(1)
