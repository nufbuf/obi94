extends Area3D

# ==============================================================================
# RoomZone — триггерная зона базы для сдачи очков и проведения рейдов.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

@export var room_team: String = "blue"
@export var raid_multiplier: float = GameRules.RAID_MULTIPLIER

func _ready() -> void:
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _on_body_entered(body: Node3D) -> void:
	_handle_visitor(body)

func _on_area_entered(area: Area3D) -> void:
	_handle_visitor(area.get_parent())

func _handle_visitor(target: Node) -> void:
	if not target:
		return
	if target.has_method("on_enter_room"):
		target.on_enter_room(room_team, raid_multiplier)
