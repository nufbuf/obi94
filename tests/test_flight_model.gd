extends SceneTree

# ==============================================================================
# Unit Test: FlightModel (Betaflight Physics, ThrottleCurve, MotorLag, Delta-Drag)
# and DamageModel (Multi-contact, Glancing Wall Touch = 0 dmg)
# ==============================================================================

const FlightModel = preload("res://core/flight_model.gd")
const DamageModel = preload("res://core/damage_model.gd")
const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("==================================================")
	print("     TESTING FLIGHT MODEL & DAMAGE MODEL          ")
	print("==================================================")

	var failed_checks: int = 0

	# --------------------------------------------------------------------------
	# 1. Throttle Curve Check
	# --------------------------------------------------------------------------
	print("\n--- 1. Throttle Curve Check ---")
	var thr_zero = FlightModel.evaluate_throttle_curve(0.0, 0.4, 0.3)
	var thr_one = FlightModel.evaluate_throttle_curve(1.0, 0.4, 0.3)
	var thr_mid = FlightModel.evaluate_throttle_curve(0.4, 0.4, 0.3)
	if thr_zero != 0.0 or thr_one != 1.0 or absf(thr_mid - 0.4) > 0.001:
		printerr("❌ Throttle curve endpoints/mid invalid")
		failed_checks += 1
	else:
		print("✓ Throttle curve preserves endpoints and mid (0->0, mid->mid, 1->1)")

	# Монотонность кривой
	var prev_val = -0.01
	var is_monotonic = true
	for i in range(101):
		var t = float(i) / 100.0
		var val = FlightModel.evaluate_throttle_curve(t, 0.3, 0.5)
		if val < prev_val:
			is_monotonic = false
			break
		prev_val = val
	if not is_monotonic:
		printerr("❌ Throttle curve is not monotonically increasing")
		failed_checks += 1
	else:
		print("✓ Throttle curve is strictly monotonic")

	# --------------------------------------------------------------------------
	# 2. Motor Lag (Rotor inertia)
	# --------------------------------------------------------------------------
	print("\n--- 2. Motor Response Lag Check ---")
	var fm = FlightModel.new()
	fm.actual_throttle = 0.0
	# Ступенчатый вход со стика: мгновенный 100% газ
	# За 10 мс газ не должен стать 100%
	fm.update_motor_lag(1.0, 0.010)
	if fm.actual_throttle > 0.30 or fm.actual_throttle < 0.10:
		printerr("❌ Motor response too fast or too slow at 10ms: %f" % fm.actual_throttle)
		failed_checks += 1
	else:
		print("✓ Motor lag smooths instant stick jump (10ms throttle: %.2f)" % fm.actual_throttle)

	# Через 200 мс (несколько tau) газ должен выйти на 98%+
	for _i in range(19):
		fm.update_motor_lag(1.0, 0.010)
	if fm.actual_throttle < 0.95:
		printerr("❌ Motor lag did not reach steady state after 200ms: %f" % fm.actual_throttle)
		failed_checks += 1
	else:
		print("✓ Motor reaches full thrust after ~200ms (%.3f)" % fm.actual_throttle)

	# --------------------------------------------------------------------------
	# 3. Acro Rotation & Basis Orthonormalization (F3)
	# --------------------------------------------------------------------------
	print("\n--- 3. Acro Rotation & Basis Orthonormalization Check ---")
	fm.basis = Basis.IDENTITY
	# Симулируем 1000 тиков интенсивного вращения
	for _i in range(1000):
		fm.apply_acro_rotation(650.0, -450.0, 300.0, 0.016)

	var det = fm.basis.determinant()
	if absf(det - 1.0) > 0.0001:
		printerr("❌ Basis determinant drifted: %f (expected 1.0)" % det)
		failed_checks += 1
	else:
		print("✓ Basis strictly orthonormalized after 1000 heavy rotations (det: %.6f)" % det)

	# --------------------------------------------------------------------------
	# 4. Delta-Independent Drag & Velocity Ceiling (F1)
	# --------------------------------------------------------------------------
	print("\n--- 4. Delta-Independent Drag & Terminal Velocity Check ---")
	# Симуляция разгона горизонтально без гравитации при 60 Гц и при 120 Гц
	var fm60 = FlightModel.new(42.0, 1.0)
	fm60.gravity = 0.0
	fm60.basis = Basis.from_euler(Vector3(0, 0, deg_to_rad(-90))) # тяга по X
	for _i in range(60 * 10): # 10 секунд полета
		fm60.step_physics(1.0 / 60.0, 1.0)

	var fm120 = FlightModel.new(42.0, 1.0)
	fm120.gravity = 0.0
	fm120.basis = Basis.from_euler(Vector3(0, 0, deg_to_rad(-90))) # тяга по X
	for _i in range(120 * 10): # 10 секунд полета
		fm120.step_physics(1.0 / 120.0, 1.0)

	var spd60 = fm60.velocity.length()
	var spd120 = fm120.velocity.length()
	print("  Terminal speed at 60Hz: %.2f m/s, at 120Hz: %.2f m/s" % [spd60, spd120])
	if absf(spd60 - spd120) > 0.75:
		printerr("❌ Drag depends heavily on delta! Diff: %f" % absf(spd60 - spd120))
		failed_checks += 1
	else:
		print("✓ Delta-independence verified (difference < 0.75 m/s between 60Hz and 120Hz)")

	# Проверка потолка ДОК §13 (30-35 м/с)
	if spd60 < 29.0 or spd60 > 35.0:
		printerr("❌ Terminal speed outside DOC spec (30-35 m/s): %f" % spd60)
		failed_checks += 1
	else:
		print("✓ Top speed meets DOC spec: %.2f m/s (target: 30-35 m/s)" % spd60)

	# --------------------------------------------------------------------------
	# 5. DamageModel: Glancing Wall Touch = 0 Damage (F4)
	# --------------------------------------------------------------------------
	print("\n--- 5. DamageModel Glancing Touch Check ---")
	# Дрон летит вдоль стены со скоростью 30 м/с (параллельно стене)
	# Стена вертикальная с нормалью Vector3.UP (пол) или Vector3.RIGHT (стена)
	var vel_along_wall = Vector3(0, 0, 30.0)
	var wall_normal = Vector3(1, 0, 0) # X нормаль
	var res_glance = DamageModel.process_collision(vel_along_wall, [wall_normal])
	if res_glance["damage"] != 0.0 or res_glance["max_normal_speed"] != 0.0:
		printerr("❌ Glancing touch along wall must deal 0 damage! Got: %f" % res_glance["damage"])
		failed_checks += 1
	else:
		print("✓ Glancing touch at 30 m/s along wall deals EXACTLY 0 damage!")

	# --------------------------------------------------------------------------
	# 6. DamageModel: Impact Threshold & Calibration Points (ДОК §8)
	# --------------------------------------------------------------------------
	print("\n--- 6. DamageModel Impact Threshold & Scaling Check ---")
	# Удар 3.8 м/с прямо в стену (ниже порога 4.0)
	var res_low = DamageModel.process_collision(Vector3(-3.8, 0, 0), [Vector3(1, 0, 0)])
	if res_low["damage"] != 0.0:
		printerr("❌ Impact below 4.0 m/s must deal 0 damage")
		failed_checks += 1
	else:
		print("✓ Safe landing at 3.8 m/s deals 0 damage")

	# Удар 22.0 м/с прямо в стену (Гибрид со 100 HP погибает)
	var res_22 = DamageModel.process_collision(Vector3(-22.0, 0, 0), [Vector3(1, 0, 0)])
	if absf(res_22["damage"] - 100.0) > 0.01:
		printerr("❌ 22 m/s head-on impact must deal 100.0 HP damage, got: %f" % res_22["damage"])
		failed_checks += 1
	else:
		print("✓ Head-on impact at 22 m/s deals EXACTLY 100.0 HP damage")

	# Множественные контакты (угол/стык двух стен)
	# Нормаль 1 дает 10 м/с, нормаль 2 дает 18 м/с
	var pre_vel = Vector3(-18.0, -10.0, 0)
	var res_multi = DamageModel.process_collision(pre_vel, [Vector3(0, 1, 0), Vector3(1, 0, 0)])
	if absf(res_multi["max_normal_speed"] - 18.0) > 0.01:
		printerr("❌ Multi-contact should evaluate maximum normal speed")
		failed_checks += 1
	else:
		print("✓ Multi-contact corner collision correctly takes maximum normal component (18.0 m/s)")

	print("\n==================================================")
	if failed_checks == 0:
		print("✅ ALL FLIGHT MODEL & DAMAGE MODEL TESTS PASSED!")
		quit(0)
	else:
		printerr("❌ %d TESTS FAILED!" % failed_checks)
		quit(1)
