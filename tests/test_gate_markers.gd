extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")
const BaseWaypointMarkers = preload("res://scripts/ui/base_waypoint_markers.gd")

func _init() -> void:
	print("--- Running test_gate_markers.gd ---")
	var map_scene = load(GameRules.MAP_PATH)
	var map_inst = map_scene.instantiate()
	root.add_child(map_inst)

	var markers = BaseWaypointMarkers.new()
	root.add_child(markers)

	await process_frame
	await physics_frame

	markers._update_positions_from_scene()

	# Проверка координат ворот: gate_blue_pos.z ≈ -50, gate_orange_pos.z ≈ +50, y ≈ 9.1, x ≈ 0
	var expected_gate_y = GameRules.RING_CENTER_Y + GameRules.GATE_MARKER_LIFT
	assert(abs(markers.gate_blue_pos.x) < 0.1, "gate_blue_pos.x must be ~0, got %f" % markers.gate_blue_pos.x)
	assert(abs(markers.gate_blue_pos.y - expected_gate_y) < 0.1, "gate_blue_pos.y must be ~%f, got %f" % [expected_gate_y, markers.gate_blue_pos.y])
	assert(abs(markers.gate_blue_pos.z - (-50.0)) < 0.1, "gate_blue_pos.z must be ~-50, got %f" % markers.gate_blue_pos.z)

	assert(abs(markers.gate_orange_pos.x) < 0.1, "gate_orange_pos.x must be ~0, got %f" % markers.gate_orange_pos.x)
	assert(abs(markers.gate_orange_pos.y - expected_gate_y) < 0.1, "gate_orange_pos.y must be ~%f, got %f" % [expected_gate_y, markers.gate_orange_pos.y])
	assert(abs(markers.gate_orange_pos.z - 50.0) < 0.1, "gate_orange_pos.z must be ~50, got %f" % markers.gate_orange_pos.z)

	# Проверка отсутствия base_blue / base_orange в _markers
	assert(not markers._markers.has("base_blue"), "_markers should not have base_blue")
	assert(not markers._markers.has("base_orange"), "_markers should not have base_orange")

	# Проверка визуала меток ворот (ТЗ v0.7 P3, P8)
	var gate_b_item = markers._markers.get("gate_blue")
	assert(gate_b_item != null, "gate_blue marker must exist")
	assert(gate_b_item.dot.custom_minimum_size == Vector2(20, 20), "Gate icon size must be 20x20, got %s" % str(gate_b_item.dot.custom_minimum_size))
	assert(gate_b_item.label.get_theme_constant("outline_size") == 4, "Gate label outline_size must be 4, got %d" % gate_b_item.label.get_theme_constant("outline_size"))

	markers.queue_free()
	map_inst.queue_free()
	print("✓ test_gate_markers.gd PASSED")
	quit(0)
