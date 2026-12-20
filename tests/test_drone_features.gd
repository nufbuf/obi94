extends SceneTree

func _init() -> void:
	print("==================================================")
	print("  TESTING DRONE PHYSICS, TRAIL & TEAM SELECTION")
	print("==================================================")

	const GameRules = preload("res://autoload/game_rules.gd")
	var scene = load(GameRules.MAP_PATH)
	if scene == null:
		printerr("❌ Failed to load map scene")
		quit(1)
		return
	print("✓ Loaded map scene")

	var arena = scene.instantiate()
	if arena == null:
		printerr("❌ Failed to instantiate arena")
		quit(1)
		return

	# Add to tree so all global transforms are valid
	root.add_child(arena)
	await process_frame
	await process_frame

	# 1. PlayerDrone checks
	var drone = arena.get_node_or_null("PlayerDrone")
	if drone == null:
		printerr("❌ Missing PlayerDrone node")
		quit(1)
		return
	print("✓ PlayerDrone node present")

	# Check motion_mode is FLOATING (1), not GROUNDED (0)
	if drone.motion_mode != CharacterBody3D.MOTION_MODE_FLOATING:
		printerr("❌ Drone motion_mode must be MOTION_MODE_FLOATING (1)")
		quit(1)
		return
	print("✓ Drone motion_mode is MOTION_MODE_FLOATING (not tile/grounded)")

	# Check CollisionShape is flat rounded ConvexPolygonShape3D (from DroneCollisionHull)
	var col_shape_node = drone.get_node_or_null("CollisionShape3D")
	if col_shape_node == null or col_shape_node.shape == null:
		printerr("❌ Missing CollisionShape3D")
		quit(1)
		return
	if not (col_shape_node.shape is ConvexPolygonShape3D):
		printerr("❌ Drone collision shape must be ConvexPolygonShape3D, got: " + col_shape_node.shape.get_class())
		quit(1)
		return
	var hull_shape: ConvexPolygonShape3D = col_shape_node.shape as ConvexPolygonShape3D
	if hull_shape.points.size() != 48:
		printerr("❌ Flat drone hull must have 48 points, got: %d" % hull_shape.points.size())
		quit(1)
		return
	print("✓ Drone collision shape is flat ConvexPolygonShape3D (points = %d, radius = %.2f m, height = %.3f m)" % [hull_shape.points.size(), GameRules.DRONE_HULL_RADIUS, GameRules.DRONE_HULL_HEIGHT])

	# 2. Trail check
	var trail = drone.get_node_or_null("DroneTrail")
	if trail == null or not (trail is GPUParticles3D):
		printerr("❌ Missing DroneTrail GPUParticles3D")
		quit(1)
		return
	print("✓ DroneTrail GPUParticles3D present")

	# 3. Team selection UI check
	var team_select = drone.get_node_or_null("HUD/TeamSelectScreen")
	if team_select == null:
		printerr("❌ Missing TeamSelectScreen node")
		quit(1)
		return
	print("✓ TeamSelectScreen UI present")

	# 4. Spawns check
	var blue_spawn = arena.get_node_or_null("Spawns/blue_1")
	var orange_spawn = arena.get_node_or_null("Spawns/orange_1")
	if blue_spawn == null or orange_spawn == null:
		printerr("❌ Missing Blue or Orange spawn marker in Spawns/")
		quit(1)
		return
	print("✓ Both Spawns/blue_1 and Spawns/orange_1 verified:")
	print("    Blue Spawn position: ", blue_spawn.position)
	print("    Orange Spawn position: ", orange_spawn.position)

	# 5. Test team selection switching
	drone.select_team("blue", true)
	if drone.current_team != "blue":
		printerr("❌ Current team should be blue")
		quit(1)
		return
	print("✓ select_team('blue') succeeded, drone position: ", drone.position)
	if drone.position.z >= -35.0:
		printerr("❌ Blue spawn position should be near Z = -40, got: ", drone.position.z)
		quit(1)
		return

	drone.select_team("orange", true)
	if drone.current_team != "orange":
		printerr("❌ Current team should be orange")
		quit(1)
		return
	print("✓ select_team('orange') succeeded, drone position: ", drone.position)
	if drone.position.z <= 35.0:
		printerr("❌ Orange spawn position should be near Z = +40, got: ", drone.position.z)
		quit(1)
		return

	print("✓ Spawn routing verified: Blue at Z~-40, Orange at Z~+40!")
	print("==================================================")
	print("🎉 ALL DRONE PHYSICS & FEATURE TESTS PASSED!")
	print("==================================================")
	quit(0)
