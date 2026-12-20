extends SceneTree

# ==============================================================================
# test_test_arena_contract.gd: Проверка контракта маркеров и геометрии TestArena
# ==============================================================================

const MapDef = preload("res://maps/map_def.gd")
const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("==================================================")
	print("       TESTING TEST_ARENA CONTRACT                ")
	print("==================================================")

	var map_path = GameRules.MAP_PATH
	assert(map_path == "res://maps/test_arena/map.tscn", "GameRules.MAP_PATH must point to test_arena/map.tscn")
	var map_scene = load(map_path)
	assert(map_scene != null, "❌ Failed to load %s" % map_path)

	var map_inst = map_scene.instantiate() as Node3D
	assert(map_inst != null, "❌ Failed to instantiate test_arena scene")
	root.add_child(map_inst)
	await process_frame
	await physics_frame

	# 1. Валидация через MapDef
	var map_def = MapDef.load_from_node(map_inst)
	assert(map_def != null, "❌ MapDef.load_from_node failed")
	print("✓ MapDef parsed and validated all contract nodes successfully")

	# 2. Проверка зон баз и kill volume
	print("\n--- Testing Base & Kill Zones ---")
	assert(map_def.zone_base_blue != null, "zone_base_blue must exist")
	assert(map_def.zone_base_orange != null, "zone_base_orange != null")
	assert(map_def.zone_kill_volume != null, "zone_kill_volume != null")
	assert(map_def.zone_base_blue.position.y > 0.0, "Blue base zone must be inside arena for repair")
	assert(map_def.zone_base_orange.position.y > 0.0, "Orange base zone must be inside arena for repair")
	assert(map_def.zone_kill_volume.position.y < -50.0, "kill_volume dummy must be far under floor")
	print("✓ Base zones and kill volume properly positioned")

	# 3. Проверка спавнов Blue (4 маркера, внутри объёма комнаты, смотрят на +Z)
	print("\n--- Testing Blue Spawns ---")
	assert(map_def.spawns_blue.size() == 4, "Expected 4 blue spawns, got %d" % map_def.spawns_blue.size())
	for i in range(4):
		var tf = map_def.spawns_blue[i]
		var pos = tf.origin
		print("  Blue spawn %d: pos=%s" % [i + 1, pos])
		assert(abs(pos.x) < 30.0, "Blue spawn X must be inside room, got %f" % pos.x)
		assert(pos.y > 0.0 and pos.y < 25.0, "Blue spawn Y must be inside room, got %f" % pos.y)
		assert(abs(pos.z) < 50.0, "Blue spawn Z must be inside room, got %f" % pos.z)

		var forward = -tf.basis.z.normalized()
		assert(forward.z > 0.9, "Blue spawn must face towards +Z, got forward: %s" % forward)

	# 4. Проверка спавнов Orange (4 маркера, внутри объёма комнаты, смотрят на -Z)
	print("\n--- Testing Orange Spawns ---")
	assert(map_def.spawns_orange.size() == 4, "Expected 4 orange spawns, got %d" % map_def.spawns_orange.size())
	for i in range(4):
		var tf = map_def.spawns_orange[i]
		var pos = tf.origin
		print("  Orange spawn %d: pos=%s" % [i + 1, pos])
		assert(abs(pos.x) < 30.0, "Orange spawn X must be inside room, got %f" % pos.x)
		assert(pos.y > 0.0 and pos.y < 25.0, "Orange spawn Y must be inside room, got %f" % pos.y)
		assert(abs(pos.z) < 50.0, "Orange spawn Z must be inside room, got %f" % pos.z)

		var forward = -tf.basis.z.normalized()
		assert(forward.z < -0.9, "Orange spawn must face towards -Z, got forward: %s" % forward)

	# 5. Проверка коллизий плит
	print("\n--- Testing Geometry Collision Layers ---")
	var geom = map_inst.get_node_or_null("Geometry")
	assert(geom != null, "Geometry node must exist")
	for slab_name in ["Floor", "Ceiling", "WallPosX", "WallNegX", "WallPosZ", "WallNegZ"]:
		var slab = geom.get_node_or_null(slab_name) as StaticBody3D
		assert(slab != null, "Slab '%s' must exist" % slab_name)
		assert(slab.collision_layer == 1, "Slab '%s' must have collision_layer == 1" % slab_name)

	print("✓ All geometry slabs have collision_layer == 1")

	# 6. Проверка ворот, колец и карманов (T1, v0.6)
	print("\n--- Testing Goals, Rings, GateAnchors and Goal Pockets ---")
	var goals_node = map_inst.get_node_or_null("Goals")
	assert(goals_node != null, "Goals node must exist")
	var goal_b = goals_node.get_node_or_null("Goal_blue")
	var goal_o = goals_node.get_node_or_null("Goal_orange")
	assert(goal_b != null and goal_o != null, "Both Goal_blue and Goal_orange must exist")
	assert(goal_b.get_node_or_null("RingVisual") != null, "Goal_blue must have RingVisual")
	assert(goal_o.get_node_or_null("RingVisual") != null, "Goal_orange must have RingVisual")
	assert(goal_b.get_node_or_null("GoalRoomTrigger") != null, "Goal_blue must have GoalRoomTrigger")
	assert(goal_o.get_node_or_null("GoalRoomTrigger") != null, "Goal_orange must have GoalRoomTrigger")
	assert(goal_b.get_node_or_null("GateAnchor") != null, "Goal_blue must have GateAnchor")
	assert(goal_o.get_node_or_null("GateAnchor") != null, "Goal_orange must have GateAnchor")

	assert(goal_b.get_node_or_null("RoomGeometry") == null, "RoomGeometry must be removed")
	assert(goal_o.get_node_or_null("RoomGeometry") == null, "RoomGeometry must be removed")
	assert(goal_b.get_node_or_null("PocketGeometry") != null, "Goal_blue must have PocketGeometry")
	assert(goal_o.get_node_or_null("PocketGeometry") != null, "Goal_orange must have PocketGeometry")

	var pocket_aabb_b = map_inst.get_goal_room_aabb("blue")
	assert(pocket_aabb_b.size == GameRules.GOAL_POCKET_SIZE, "Goal pocket size must match GameRules.GOAL_POCKET_SIZE")

	var ring_mesh_b = goal_b.get_node("RingVisual").mesh as TorusMesh
	assert(abs(ring_mesh_b.inner_radius * 2.0 - GameRules.RING_DIAMETER) < 0.01, "Ring clearance must match GameRules.RING_DIAMETER")
	print("✓ Goals, rings, anchors, and pocket geometries verified")

	map_inst.queue_free()
	print("\n==================================================")
	print("🎉 TEST_ARENA CONTRACT TESTS PASSED!")
	print("==================================================")
	quit(0)
