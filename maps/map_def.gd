class_name MapDef
extends RefCounted

# ==============================================================================
# MapDef: Контракт маркеров и геометрии карты (ТЗ раздел 7.3)
# Читает маркеры и зоны из корня сцены карты map.tscn и отдаёт позиционные данные.
# Если обязательный узел отсутствует, выбрасывает понятную ошибку валидации.
# ==============================================================================

var map_node: Node3D = null

# Маркеры спавна игроков (по 4 на команду)
var spawns_blue: Array[Transform3D] = []
var spawns_orange: Array[Transform3D] = []

# Маркеры сфер энергии
var yellow_spawn_points: Array[Vector3] = []
var blue_positions: Dictionary = { # "left", "center", "right" -> Vector3
	"left": Vector3.ZERO,
	"center": Vector3.ZERO,
	"right": Vector3.ZERO
}

# Зоны баз и kill volume
var zone_base_blue: Area3D = null
var zone_base_orange: Area3D = null
var zone_kill_volume: Area3D = null

## Инициализация и валидация структуры карты
static func load_from_node(root_node: Node3D):
	var def = load("res://maps/map_def.gd").new()
	def.map_node = root_node
	def._parse_and_validate()
	return def

func _parse_and_validate() -> void:
	assert(map_node != null, "MapDef: map_node cannot be null")

	# 1. Проверка Spawns/blue_1..4 и Spawns/orange_1..4
	var spawns_node = map_node.get_node_or_null("Spawns")
	assert(spawns_node != null, "MapDef: Missing 'Spawns' node in map scene")

	spawns_blue.clear()
	for i in range(1, 5):
		var node_name = "blue_%d" % i
		var m = spawns_node.get_node_or_null(node_name) as Marker3D
		assert(m != null, "MapDef: Missing required spawn marker 'Spawns/%s'" % node_name)
		spawns_blue.append(m.global_transform)

	spawns_orange.clear()
	for i in range(1, 5):
		var node_name = "orange_%d" % i
		var m = spawns_node.get_node_or_null(node_name) as Marker3D
		assert(m != null, "MapDef: Missing required spawn marker 'Spawns/%s'" % node_name)
		spawns_orange.append(m.global_transform)

	# 2. Yellow сферы (опционально для старой совместимости)
	var yellow_node = map_node.get_node_or_null("Yellow")
	yellow_spawn_points.clear()
	if yellow_node:
		for child in yellow_node.get_children():
			if child is Marker3D and child.name.begins_with("y_"):
				yellow_spawn_points.append(child.global_position)

	# 3. Blue площадки (опционально для старой совместимости)
	var blue_node = map_node.get_node_or_null("Blue")
	if blue_node:
		var b_left = blue_node.get_node_or_null("blue_left") as Marker3D
		var b_center = blue_node.get_node_or_null("blue_center") as Marker3D
		var b_right = blue_node.get_node_or_null("blue_right") as Marker3D
		if b_left: blue_positions["left"] = b_left.global_position
		if b_center: blue_positions["center"] = b_center.global_position
		if b_right: blue_positions["right"] = b_right.global_position

	# 4. Проверка зон баз и kill volume
	var zones_node = map_node.get_node_or_null("Zones")
	assert(zones_node != null, "MapDef: Missing 'Zones' node in map scene")

	zone_base_blue = zones_node.get_node_or_null("base_blue") as Area3D
	zone_base_orange = zones_node.get_node_or_null("base_orange") as Area3D
	zone_kill_volume = zones_node.get_node_or_null("kill_volume") as Area3D

	assert(zone_base_blue != null, "MapDef: Missing 'Zones/base_blue' Area3D")
	assert(zone_base_orange != null, "MapDef: Missing 'Zones/base_orange' Area3D")
	assert(zone_kill_volume != null, "MapDef: Missing 'Zones/kill_volume' Area3D")
