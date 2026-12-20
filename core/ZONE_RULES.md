# Правила зоны: Дрон, физика, управление (`core/` и `drone.gd`)

- Физика 120 Гц с интерполяцией: движение, тяга и вращение только в `_physics_process`, не умножай на `delta` дважды, не меняй `transform` физического тела в `_process`.
- Не меняй константы и формулы `core/flight_model.gd` и `autoload/game_rules.gd` без прямого вопроса пользователю.
- Оси дрона идут через `InputRouter.get_axis()` + калибровку (`drone_calibration.gd`), а НЕ через `InputMap`.
- В `_process`/`_physics_process` не вызывай `get_node`, `find_child`, `get_nodes_in_group` — кэшируй.
- После правок обязательно прогони `py -3 -X utf8 tools/obi.py test --match flight` и `py -3 -X utf8 tools/obi.py test --match yaw_inversion`.
