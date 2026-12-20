class_name DroneControlProfile
extends Resource

const DroneFlightStatsScript = preload("res://scripts/resources/drone_flight_stats.gd")

@export var profile_name: String = "Default Energy Difficulty Profile"

# Характеристики при нулевой энергии (difficulty_factor = 0.0): полная свобода, макс. скорость и манёвренность
@export var base_stats: Resource

# Характеристики при максимальной загрузке 30 энергии (difficulty_factor = 1.0): урезанная скорость и манёвренность
@export var max_penalty_stats: Resource

# Скорость сглаживания перехода сложности (единиц фактора сложности в секунду).
# Например, 3.5 означает, что переход от 0 до 1 займёт ~0.28с — без рывков физики.
# 0.0 или меньше = мгновенный переход без сглаживания.
@export var smoothing_speed: float = 3.5

func _init() -> void:
	if base_stats == null:
		# base_stats (0 энергии): тяга 42.0, сопротивление 0.018, манёвренность 100%
		base_stats = DroneFlightStatsScript.new(42.0, 0.018, 1.0, 1.0, 1.0)
	if max_penalty_stats == null:
		# max_penalty_stats (30 энергии): тяга 21.0 (-50%), drag 0.032 (+78%), манёвренность ~50%
		# 1 единица энергии = 1/30 = 3.33% штрафа (линейно), при 15 ед. тяга ~31.5, agility ~0.75
		max_penalty_stats = DroneFlightStatsScript.new(21.0, 0.032, 0.50, 0.50, 0.55)

# Линейная формула расчёта сложности:
# difficulty_factor = current_energy / max_energy (от 0.0 до 1.0)
# Каждая единица энергии добавляет ровно 1/max_energy (1/30) уровня сложности.
func calculate_difficulty_factor(energy: int, max_energy: int = 30) -> float:
	if max_energy <= 0:
		return 0.0
	return clampf(float(energy) / float(max_energy), 0.0, 1.0)

# Интерполяция всех параметров между base_stats и max_penalty_stats по формуле:
# current_param = lerp(base_stats.param, max_penalty_stats.param, difficulty_factor)
func evaluate_stats(difficulty_factor: float) -> Resource:
	var f = clampf(difficulty_factor, 0.0, 1.0)
	var b_stats = base_stats if base_stats != null else DroneFlightStatsScript.new()
	var p_stats = max_penalty_stats if max_penalty_stats != null else DroneFlightStatsScript.new(21.0, 0.032, 0.50, 0.50, 0.55)
	return DroneFlightStatsScript.lerp_stats(b_stats, p_stats, f)
