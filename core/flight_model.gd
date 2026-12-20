class_name FlightModel
extends RefCounted

# ==============================================================================
# FPV Drone Flight Physical Model (Delta-Drag, ThrottleCurve, MotorLag, Acro)
# Реализация физики полета квадрокоптера Liftoff/Betaflight-style по ТЗ и ДОК §13
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

# Физические константы
var max_thrust: float = 42.0                  # Базовая тяга моторов при 100% газе (м/с²)
var speed_mult: float = 1.00                  # Классовый множитель скорости/тяги (ДОК §4)
var gravity: float = 9.81                     # Ускорение свободного падения (м/с²)

# Аэродинамическое сопротивление воздуха (F1 в ТЗ)
# Независимо от delta: v -= (drag_linear * v + drag_quad * v * |v|) * delta

# Этап 4: Базовые значения drag (схраняются как эталон для apply_inertia_class)
# HYBRID_INERTIA_SCALE = 0.72: для Гибрида drag растёт в 1/0.72 ≈ 1.39× — отклик на 28% быстрее
const DRAG_BASE: float = 0.45
const DRAG_QUAD_BASE: float = 0.024
const HYBRID_INERTIA_SCALE: float = 0.72

var drag_linear: float = 0.45                 # Линейный коэффициент (ламинарное сопротивление)
var drag_quadratic: float = 0.024             # Квадратичный коэффициент (скоростной напор)
var fall_drag_scale: float = 1.0              # Множитель вертикального сопротивления при падении (velocity.y < 0)
var axial_thrust_loss: float = 0.0            # Осевая потеря тяги винтов от набегающего потока (1 / v_pitch)
var thrust_curve_exp: float = 1.0             # Степенная нелинейность тяги винтов (1.0 = линейная, 1.8 = 6S пропеллер)
var rotor_plane_drag: float = 0.0             # Поперечное сопротивление диска вращающихся винтов (H-force)
var speed_limit_ceiling: float = 35.0         # Физический потолок скорости (ДОК §13: 30-35 м/с)

# Лаг моторов (F2 в ТЗ): постоянная времени раскрутки роторов ~30-60 мс
var motor_response_time: float = 0.045        # ~45 мс

# Кривая газа (F2 в ТЗ): диапазон, положение висения, экспонента и холостой ход
var throttle_start: float = 0.0               # Минимальный газ (доля 0..1)
var throttle_end: float = 1.0                 # Максимальный газ (доля 0..1)
var throttle_mid: float = 0.50                # Центр кривой (положение hover)
var throttle_expo: float = 0.00               # Экспонента сглаживания около hover (0.0..1.0)
var throttle_idle: float = 0.0                # Холостой ход при армировании (0.0..0.25)

# Фильтрация угловых скоростей (эмуляция контура Betaflight PID / ICM42688 gyro low-pass ~12 мс)
var gyro_filter_tau: float = 0.012
var current_roll_rate: float = 0.0
var current_pitch_rate: float = 0.0
var current_yaw_rate: float = 0.0

# Текущее динамическое состояние
var velocity: Vector3 = Vector3.ZERO
var basis: Basis = Basis.IDENTITY
var actual_throttle: float = 0.0              # Фактический газ с учетом инерции моторов

func _init(p_max_thrust: float = 42.0, p_speed_mult: float = 1.0) -> void:
	max_thrust = p_max_thrust
	speed_mult = p_speed_mult
	basis = Basis.IDENTITY
	velocity = Vector3.ZERO
	actual_throttle = 0.0

## Применяет эталонные физические параметры FPV-дрона GEPRC MARK5 6S
func apply_mark5_profile() -> void:
	max_thrust = GameRules.FLIGHT_MAX_THRUST
	gravity = GameRules.FLIGHT_GRAVITY
	motor_response_time = GameRules.FLIGHT_MOTOR_RESPONSE
	speed_limit_ceiling = GameRules.FLIGHT_SPEED_LIMIT
	drag_linear = GameRules.FLIGHT_DRAG_LINEAR
	drag_quadratic = GameRules.FLIGHT_DRAG_QUAD
	fall_drag_scale = GameRules.FLIGHT_FALL_DRAG_SCALE
	axial_thrust_loss = GameRules.FLIGHT_AXIAL_THRUST_LOSS
	thrust_curve_exp = GameRules.FLIGHT_THRUST_EXP
	rotor_plane_drag = GameRules.FLIGHT_ROTOR_PLANE_DRAG
	throttle_start = 0.0
	throttle_end = 1.0
	throttle_mid = GameRules.FLIGHT_HOVER_THROTTLE
	throttle_expo = 0.20
	throttle_idle = 0.0

## Применяет классовый множитель инерции к коэффициентам drag.
## Вызывать при смене класса дрона или инициализации.
## inertia_mult: из ClassDef (lightning=0.92, hybrid=1.00, tank=1.08)
func apply_inertia_class(inertia_mult: float) -> void:
	var scale := HYBRID_INERTIA_SCALE * clampf(inertia_mult, 0.5, 2.0)
	# Чем ниже scale — тем выше drag — тем быстрее гасится скорость (меньше инерции)
	drag_linear = DRAG_BASE / scale
	drag_quadratic = DRAG_QUAD_BASE / scale

# ==============================================================================
# 1. Кривая газа (Betaflight / Liftoff style throttle curve)
# ==============================================================================

## Преобразует входное положение стика raw_thr (0..1) через плавную S-кривую mid/expo
static func evaluate_throttle_curve(raw_thr: float, thr_mid: float = 0.5, thr_expo: float = 0.0) -> float:
	var t: float = clampf(raw_thr, 0.0, 1.0)
	var expo: float = clampf(thr_expo, 0.0, 1.0)
	var mid: float = clampf(thr_mid, 0.01, 0.99)

	if expo <= 0.001:
		return t

	# Симметричная C2-гладкая S-кривая через (0,0), (mid, mid) и (1,1) без излома в mid
	if t < mid:
		var d: float = (mid - t) / mid
		return mid * (1.0 - (d * (1.0 - expo) + d * d * d * expo))
	var d: float = (t - mid) / (1.0 - mid)
	return mid + (1.0 - mid) * (d * (1.0 - expo) + d * d * d * expo)


## Преобразует входное положение стика с учётом start, end, mid, expo и холостого хода idle
static func evaluate_throttle_output(
		raw_thr: float,
		thr_start: float = 0.0,
		thr_end: float = 1.0,
		thr_mid: float = 0.5,
		thr_expo: float = 0.0,
		thr_idle: float = 0.0) -> float:
	var curved: float = evaluate_throttle_curve(raw_thr, thr_mid, thr_expo)
	var s_norm: float = clampf(thr_start, 0.0, 1.0)
	var e_norm: float = clampf(thr_end, s_norm, 1.0)
	var idle_floor: float = clampf(thr_idle, 0.0, 0.25)
	var min_out: float = maxf(s_norm, idle_floor)
	var max_out: float = maxf(e_norm, min_out)
	return clampf(lerpf(min_out, max_out, curved), 0.0, 1.0)

# ==============================================================================
# 2. Инерция моторов (Motor lag filter)
# ==============================================================================

## Обновляет фактическую тягу моторов с задержкой реакции роторов (30-60 мс)
func update_motor_lag(target_throttle: float, delta: float) -> float:
	var target = clampf(target_throttle, 0.0, 1.0)
	if delta <= 0.0:
		return actual_throttle

	if motor_response_time <= 0.001:
		actual_throttle = target
	else:
		# Экспоненциальное сглаживание первого порядка
		var alpha: float = 1.0 - exp(-delta / motor_response_time)
		actual_throttle = lerp(actual_throttle, target, alpha)

	return actual_throttle

# ==============================================================================
# 3. Вращение в режиме Acro и ортонормализация базиса (F3)
# ==============================================================================

## Применяет угловые скорости (deg/s) по трем осям и ортонормализует базис
func apply_acro_rotation(roll_rate_deg_s: float, pitch_rate_deg_s: float, yaw_rate_deg_s: float, delta: float) -> Basis:
	if not is_finite(roll_rate_deg_s) or not is_finite(pitch_rate_deg_s) or not is_finite(yaw_rate_deg_s) or not is_finite(delta):
		_log_flight_anomaly("acro_rotation_nan_input", {
			"roll": roll_rate_deg_s,
			"pitch": pitch_rate_deg_s,
			"yaw": yaw_rate_deg_s,
			"delta": delta,
		})
		current_roll_rate = 0.0
		current_pitch_rate = 0.0
		current_yaw_rate = 0.0
		return basis

	var r_roll: float = roll_rate_deg_s
	var r_pitch: float = pitch_rate_deg_s
	var r_yaw: float = yaw_rate_deg_s

	if gyro_filter_tau > 0.001 and delta > 0.0:
		var alpha: float = 1.0 - exp(-delta / gyro_filter_tau)
		current_roll_rate = lerpf(current_roll_rate, roll_rate_deg_s, alpha)
		current_pitch_rate = lerpf(current_pitch_rate, pitch_rate_deg_s, alpha)
		current_yaw_rate = lerpf(current_yaw_rate, yaw_rate_deg_s, alpha)
		r_roll = current_roll_rate
		r_pitch = current_pitch_rate
		r_yaw = current_yaw_rate
	else:
		current_roll_rate = r_roll
		current_pitch_rate = r_pitch
		current_yaw_rate = r_yaw

	if delta <= 0.0:
		return basis

	# Одновременное векторное вращение по 3 осям в локальном пространстве дрона (без зависимости от порядка осей)
	var local_rot: Vector3 = Vector3(
		deg_to_rad(-r_pitch * delta),
		deg_to_rad(-r_yaw * delta),
		deg_to_rad(r_roll * delta)
	)
	var angle: float = local_rot.length()
	if angle > 1e-7:
		var world_rot: Vector3 = basis * local_rot
		basis = basis.rotated(world_rot.normalized(), angle)

	# Ортонормализация для предотвращения накопления погрешности деформации матрицы
	basis = basis.orthonormalized()
	if not basis.is_finite():
		_log_flight_anomaly("acro_basis_not_finite", {})
		basis = Basis.IDENTITY
	return basis

# ==============================================================================
# 4. Линейное движение и сопротивление воздуха с delta (F1)
# ==============================================================================

## Вычисляет шаг линейной скорости за delta с учетом тяги, гравитации и квадратичного drag
func step_physics(delta: float, raw_throttle: float, agility_mult: float = 1.0) -> Vector3:
	if delta <= 0.0:
		return velocity

	# 1. Обработка кривой газа (с start/end/idle) и лага моторов
	var curved_thr: float = evaluate_throttle_output(
		raw_throttle, throttle_start, throttle_end, throttle_mid, throttle_expo, throttle_idle
	)
	update_motor_lag(curved_thr, delta)

	# 2. Вектор тяги направлен строго вдоль локальной вертикали дрона (basis.y) с нелинейностью винта и осевой потерей
	var axial_factor: float = 1.0
	if axial_thrust_loss > 0.0:
		var v_axial: float = velocity.dot(basis.y)
		if v_axial > 0.0:
			axial_factor = maxf(0.0, 1.0 - axial_thrust_loss * v_axial)
	var thrust_frac: float = pow(actual_throttle, thrust_curve_exp) if thrust_curve_exp > 1.001 else actual_throttle
	var effective_thrust: float = thrust_frac * max_thrust * speed_mult * agility_mult * axial_factor
	var thrust_vector: Vector3 = basis.y * effective_thrust
	var gravity_vector: Vector3 = Vector3.DOWN * gravity

	# 3. Интегрирование ускорения
	velocity += (thrust_vector + gravity_vector) * delta

	# 4. Аэродинамическое сопротивление с зависимостью от delta (линейная + квадратичная часть)
	var spd = velocity.length()
	if spd > 0.001:
		var drag_accel = drag_linear + (drag_quadratic * spd)
		var drag_step = clampf(drag_accel * delta, 0.0, 0.999)
		if velocity.y < 0.0 and fall_drag_scale < 0.999:
			var fall_drag_step = clampf(drag_accel * fall_drag_scale * delta, 0.0, 0.999)
			velocity.x -= velocity.x * drag_step
			velocity.z -= velocity.z * drag_step
			velocity.y -= velocity.y * fall_drag_step
		else:
			velocity -= velocity * drag_step

	# 4b. Поперечное сопротивление диска вращающихся винтов (H-force / blade flapping)
	if rotor_plane_drag > 0.0 and actual_throttle > 0.001:
		var v_ax_drag: float = velocity.dot(basis.y)
		var v_plane: Vector3 = velocity - basis.y * v_ax_drag
		var rotor_step: float = clampf(rotor_plane_drag * actual_throttle * delta, 0.0, 0.999)
		velocity -= v_plane * rotor_step

	# 5. Ограничение скорости абсолютным потолком
	if not velocity.is_finite():
		_log_flight_anomaly("step_physics_velocity_nan", {
			"raw_throttle": raw_throttle,
			"actual_throttle": actual_throttle,
			"delta": delta,
		})
		velocity = Vector3.ZERO
		actual_throttle = 0.0
	elif velocity.length() > speed_limit_ceiling:
		velocity = velocity.normalized() * speed_limit_ceiling

	return velocity


func _log_flight_anomaly(event: String, data: Dictionary) -> void:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var gl := (ml as SceneTree).root.get_node_or_null("GameLog")
		if gl and gl.has_method("error"):
			gl.error(&"FLIGHT", event, data)
			if gl.has_method("dump_blackbox"):
				gl.dump_blackbox(event, true)

## Расчет установившейся максимальной горизонтальной скорости (м/с) при полном газе
func calculate_terminal_velocity() -> float:
	var total_thrust: float = max_thrust * speed_mult
	# Равновесие: total_thrust * (1 - axial_thrust_loss * v) = drag_linear * v + drag_quad * v^2
	# drag_quad * v^2 + (drag_linear + total_thrust * axial_thrust_loss) * v - total_thrust = 0
	var b_eff: float = drag_linear + total_thrust * maxf(0.0, axial_thrust_loss)
	if drag_quadratic <= 1e-6:
		if b_eff <= 1e-6:
			return speed_limit_ceiling
		return minf(total_thrust / b_eff, speed_limit_ceiling)
	var d: float = (b_eff * b_eff) - (4.0 * drag_quadratic * (-total_thrust))
	if d < 0.0:
		return speed_limit_ceiling
	var v_term: float = (-b_eff + sqrt(d)) / (2.0 * drag_quadratic)
	return minf(v_term, speed_limit_ceiling)
