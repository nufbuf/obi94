extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("--- Running test_goal_pocket.gd ---")
	var aabb_blue = GameRules.goal_pocket_aabb("blue")
	var aabb_orange = GameRules.goal_pocket_aabb("orange")

	assert(aabb_blue.size == GameRules.GOAL_POCKET_SIZE, "Blue pocket size mismatch")
	assert(aabb_orange.size == GameRules.GOAL_POCKET_SIZE, "Orange pocket size mismatch")

	# Симметрия по Z
	assert(abs(aabb_blue.get_center().z + aabb_orange.get_center().z) < 0.001, "Pocket centers must be symmetric across Z=0")
	assert(abs(aabb_blue.get_center().x) < 0.001 and abs(aabb_orange.get_center().x) < 0.001, "Pocket centers X must be 0")
	assert(abs(aabb_blue.get_center().y - GameRules.RING_CENTER_Y) < 0.001, "Pocket centers Y must be RING_CENTER_Y")

	# Точка в центре кармана -> true
	assert(GameRules.is_point_in_goal_pocket(aabb_blue.get_center(), "blue"), "Center of blue pocket must be inside")
	assert(GameRules.is_point_in_goal_pocket(aabb_orange.get_center(), "orange"), "Center of orange pocket must be inside")
	assert(not GameRules.is_point_in_goal_pocket(aabb_blue.get_center(), "orange"), "Center of blue pocket cannot be in orange pocket")

	# Точка в арене у стены (z = -49.0) -> false
	var in_arena_point = Vector3(0.0, GameRules.RING_CENTER_Y, -49.0)
	assert(not GameRules.is_point_in_goal_pocket(in_arena_point, "blue"), "Point inside arena must be false")

	# Точка ровно у задней стенки (центр ближе 0.22 м) -> false
	var near_back_wall = Vector3(0.0, GameRules.RING_CENTER_Y, aabb_blue.position.z + 0.1)
	assert(not GameRules.is_point_in_goal_pocket(near_back_wall, "blue"), "Point closer than 0.22m to back wall must be false")

	# Проверка, что в drone.gd и ball_controller.gd нет литералов "59.5" и "50.5"
	for file_path in ["res://drone.gd", "res://game/ball_controller.gd"]:
		var f = FileAccess.open(file_path, FileAccess.READ)
		assert(f != null, "Cannot read %s" % file_path)
		var content = f.get_as_text()
		assert(not content.contains("59.5"), "File %s contains literal 59.5" % file_path)
		assert(not content.contains("50.5"), "File %s contains literal 50.5" % file_path)

	print("✓ test_goal_pocket.gd PASSED")
	quit(0)
