class_name DroneFlightStats
extends Resource

# Набор характеристик полёта дрона
@export var max_thrust: float = 42.0        # Тяга моторов (м/с²)
@export var drag: float = 0.018             # Коэффициент сопротивления воздуха
@export var agility_roll: float = 1.0       # Множитель скорости крена (roll)
@export var agility_pitch: float = 1.0      # Множитель скорости тангажа (pitch)
@export var agility_yaw: float = 1.0        # Множитель скорости рыскания (yaw)

func _init(p_thrust: float = 42.0, p_drag: float = 0.018, p_roll: float = 1.0, p_pitch: float = 1.0, p_yaw: float = 1.0) -> void:
	max_thrust = p_thrust
	drag = p_drag
	agility_roll = p_roll
	agility_pitch = p_pitch
	agility_yaw = p_yaw

func duplicate_stats() -> DroneFlightStats:
	var copy = duplicate() as DroneFlightStats
	if copy == null:
		copy = (get_script() as GDScript).new(max_thrust, drag, agility_roll, agility_pitch, agility_yaw)
	return copy

# Статический метод линейной интерполяции между двумя наборами характеристик
static func lerp_stats(a: Resource, b: Resource, weight: float) -> Resource:
	var w = clampf(weight, 0.0, 1.0)
	var script = a.get_script() as GDScript if a else (b.get_script() as GDScript if b else null)
	var res = script.new() if script else null
	if res:
		res.set("max_thrust", lerpf(float(a.get("max_thrust")), float(b.get("max_thrust")), w))
		res.set("drag", lerpf(float(a.get("drag")), float(b.get("drag")), w))
		res.set("agility_roll", lerpf(float(a.get("agility_roll")), float(b.get("agility_roll")), w))
		res.set("agility_pitch", lerpf(float(a.get("agility_pitch")), float(b.get("agility_pitch")), w))
		res.set("agility_yaw", lerpf(float(a.get("agility_yaw")), float(b.get("agility_yaw")), w))
	return res
