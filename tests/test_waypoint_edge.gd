extends SceneTree

const BaseWaypointMarkers = preload("res://scripts/ui/base_waypoint_markers.gd")

func _init() -> void:
	print("\n--- Running test_waypoint_edge.gd ---")
	var root_node = Node3D.new()
	root.add_child(root_node)

	var drone = Node3D.new()
	drone.name = "PlayerDrone"
	root_node.add_child(drone)

	var cam = Camera3D.new()
	cam.name = "Camera3D"
	cam.position = Vector3(0, 0, 0)
	drone.add_child(cam)

	var hud = Control.new()
	hud.name = "HUD"
	hud.size = Vector2(1920, 1080)
	drone.add_child(hud)

	var markers = BaseWaypointMarkers.new()
	hud.add_child(markers)

	await process_frame

	var vp_size = markers.get_viewport().get_visible_rect().size
	var cp_item = markers._markers.get("pattern_cp")
	assert(cp_item != null, "pattern_cp marker must exist")
	assert(cp_item.root.visible == false, "pattern_cp must initially be hidden")

	# 1. Активация цели
	markers.set_pattern_target(Vector3(0, 0, -20))
	assert(markers._has_pattern_target == true, "Must have pattern target")

	# 2. Прямо перед камерой: метка видна
	markers._process(0.016)
	assert(cp_item.root.visible == true, "pattern_cp must be visible when target set")

	# 3. Тестирование фиксации на краю экрана (Edge Clamping)
	var test_vp := Vector2(1920.0, 1080.0)

	# Цель справа впереди (угол 45°) -> метка на правом краю
	var pos_right_front = markers._project_to_screen_edge(Vector3(15.0, 0.0, -15.0), test_vp)
	assert(is_equal_approx(pos_right_front.x, test_vp.x - markers.MARGIN_X), "Right-front target must clamp to right edge")

	# Цель справа сзади (угол 135°) -> метка ОБЯЗАНА оставаться на правом краю, а не перескакивать налево!
	var pos_right_back = markers._project_to_screen_edge(Vector3(15.0, 0.0, 15.0), test_vp)
	assert(is_equal_approx(pos_right_back.x, test_vp.x - markers.MARGIN_X), "Right-back target must remain on right edge, not flip!")

	# Цель слева впереди (угол -45°) -> метка на левом краю
	var pos_left_front = markers._project_to_screen_edge(Vector3(-15.0, 0.0, -15.0), test_vp)
	assert(is_equal_approx(pos_left_front.x, markers.MARGIN_X), "Left-front target must clamp to left edge")

	# Цель слева сзади (угол -135°) -> метка ОБЯЗАНА оставаться на левом краю!
	var pos_left_back = markers._project_to_screen_edge(Vector3(-15.0, 0.0, 15.0), test_vp)
	assert(is_equal_approx(pos_left_back.x, markers.MARGIN_X), "Left-back target must remain on left edge, not flip!")

	# Цель снизу сзади -> метка снизу
	var pos_down_back = markers._project_to_screen_edge(Vector3(0.0, -15.0, 15.0), test_vp)
	assert(is_equal_approx(pos_down_back.y, test_vp.y - markers.MARGIN_BOTTOM), "Below-back target must remain on bottom edge")

	# Цель сверху сзади -> метка сверху
	var pos_up_back = markers._project_to_screen_edge(Vector3(0.0, 15.0, 15.0), test_vp)
	assert(is_equal_approx(pos_up_back.y, markers.MARGIN_TOP), "Above-back target must remain on top edge")

	# 4. Сброс цели
	markers.clear_pattern_target()
	assert(markers._has_pattern_target == false, "Must clear pattern target")
	assert(cp_item.root.visible == false, "pattern_cp must be hidden after clear")

	markers.queue_free()
	hud.queue_free()
	cam.queue_free()
	drone.queue_free()
	root_node.queue_free()

	print("✅ test_waypoint_edge.gd PASSED: Off-screen marker edge clamping & no-flip verified")
	quit(0)
