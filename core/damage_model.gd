class_name DamageModel
extends RefCounted

# ==============================================================================
# FPV Drone Collision & Impact Damage Model (ДОК §3, §8, ТЗ F4)
# Обработка всех контактов за тик, строго нормальная составляющая скорости,
# тест скольжения вдоль стены = 0 урона.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

const BOUNCE: float = GameRules.DRONE_BOUNCE                                 # Коэффициент упругости отскока
const BOUNCE_THRESHOLD_SPEED: float = GameRules.DRONE_BOUNCE_THRESHOLD_SPEED # Порог нормальной скорости для отскока (ниже — плавное скольжение)
const WALL_FRICTION: float = GameRules.DRONE_WALL_FRICTION                   # Сохранение касательной скорости (гашение трением)
const SAFE_TOUCH_SPEED: float = GameRules.DRONE_SAFE_TOUCH_SPEED             # Безопасная скорость касания/посадки (ДОК §8: 4.0 м/с)

## Обработка контактов за один физический тик.
## Принимает входящую скорость дрона до столкновения и массив нормалей всех контактов.
## Возвращает словарь с расчетом:
## - "damage": расчетный урон в HP
## - "max_normal_speed": максимальная скорость соударения с поверхностью по нормали
## - "rebound_velocity": скорость после упругого отскока и трения
## - "primary_normal": преобладающая нормаль соударения
static func process_collision(pre_velocity: Vector3, normals: Array[Vector3]) -> Dictionary:
	if normals.is_empty():
		return {
			"damage": 0.0,
			"max_normal_speed": 0.0,
			"rebound_velocity": pre_velocity,
			"primary_normal": Vector3.ZERO
		}

	var max_normal_speed: float = 0.0
	var primary_normal: Vector3 = Vector3.ZERO

	# Перебираем ВСЕ контакты за текущий тик для исключения проскоков на острых углах и стыках
	for n in normals:
		var normalized_n = n.normalized()
		var v_in: float = pre_velocity.dot(normalized_n)

		# Если скорость направлена в сторону поверхности (v_in < 0)
		if v_in < -0.001:
			var normal_speed: float = -v_in
			if normal_speed > max_normal_speed:
				max_normal_speed = normal_speed
				primary_normal = normalized_n

	# Если все контакты были параллельны (касание вдоль стены) или удалялись
	if max_normal_speed <= 0.001 or primary_normal == Vector3.ZERO:
		return {
			"damage": 0.0,
			"max_normal_speed": 0.0,
			"rebound_velocity": pre_velocity,
			"primary_normal": Vector3.ZERO
		}

	# Расчет урона строго по формуле ДОК v0.3:
	# v_n <= 4 м/с -> 0 урона
	# иначе: 100 * ((v_n - 4) / 18) ^ 1.5
	var damage = GameRules.calculate_impact_damage(max_normal_speed)

	# Расчет отскока:
	# - < 1.8 м/с (BOUNCE_THRESHOLD_SPEED): плавное скольжение без отскока и потери касательной скорости
	# - 1.8..4.0 м/с: плавный переход касательного трения от 1.0 до WALL_FRICTION (без резкого скачка вдвое)
	# - >= 4.0 м/с (SAFE_TOUCH_SPEED): стандартный WALL_FRICTION + упругий отскок
	var v_norm_component = primary_normal * primary_normal.dot(pre_velocity)
	var v_tang_component = pre_velocity - v_norm_component
	var rebound: Vector3
	if max_normal_speed < BOUNCE_THRESHOLD_SPEED:
		rebound = v_tang_component
	else:
		var friction_t: float = clampf(
			(max_normal_speed - BOUNCE_THRESHOLD_SPEED) / (SAFE_TOUCH_SPEED - BOUNCE_THRESHOLD_SPEED),
			0.0,
			1.0
		)
		var tang_retention: float = lerpf(1.0, WALL_FRICTION, friction_t)
		rebound = (v_tang_component * tang_retention) - (v_norm_component * BOUNCE)

	return {
		"damage": damage,
		"max_normal_speed": max_normal_speed,
		"rebound_velocity": rebound,
		"primary_normal": primary_normal
	}
