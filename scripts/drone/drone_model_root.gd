class_name DroneModelRoot
extends Node3D
## Корневой узел процедурной 3D-модели дрона (Этап 6 ТЗ).
## Вынесенный класс (не inner class) обеспечивает корректную работу has_method() в Godot 4.

var _ctrl: Node = null

func _get_ctrl() -> Node:
	if _ctrl != null and is_instance_valid(_ctrl):
		return _ctrl
	_ctrl = get_node_or_null("PropellerController")
	return _ctrl

## Вращение пропеллеров: делегирует в дочерний PropellerController
func spin_propellers(delta: float, throttle: float = 1.0) -> void:
	var ctrl = _get_ctrl()
	if ctrl and ctrl.has_method("spin_propellers"):
		ctrl.spin_propellers(delta, throttle)

## Устанавливает командный цвет деталей
func set_team_color(col: Color) -> void:
	var ctrl = _get_ctrl()
	if ctrl and ctrl.has_method("set_team_color"):
		ctrl.set_team_color(col)

## Переключает визуальный стиль в погибший (серый) / живой
func set_dead_visual(dead: bool) -> void:
	var ctrl = _get_ctrl()
	if ctrl and ctrl.has_method("set_dead_visual"):
		ctrl.set_dead_visual(dead)
