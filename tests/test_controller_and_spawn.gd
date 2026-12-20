extends SceneTree

func _init() -> void:
	print("==================================================")
	print("  TESTING CONTROLLER POLLING & BLUE ROOM SPAWN ORIENTATION")
	print("==================================================")

	const GameRules = preload("res://autoload/game_rules.gd")
	var scene = load(GameRules.MAP_PATH)
	if scene == null:
		printerr("❌ Failed to load map scene")
		quit(1)
		return

	var arena = scene.instantiate()
	root.add_child(arena)
	await process_frame

	var drone = arena.get_node_or_null("PlayerDrone")
	if drone == null:
		printerr("❌ Missing PlayerDrone node")
		quit(1)
		return

	# ---------------------------------------------------------
	# Test 1: Blue Room Initial Spawn Orientation
	# ---------------------------------------------------------
	print("\n--- Test 1: Blue Room Initial Spawn Orientation ---")
	var forward = -drone.global_transform.basis.z.normalized()
	print("Drone position: ", drone.global_position)
	print("Drone forward vector: ", forward)
	# In Test Arena (Blue spawn Z = -40), looking out into the arena means forward.z > 0.8 (+Z)
	if abs(drone.global_position.z - (-40.0)) > 2.0:
		printerr("❌ Drone in Blue Room must spawn at Z ~ -40, got: ", drone.global_position.z)
		quit(1)
		return
	if forward.z <= 0.8:
		printerr("❌ Drone in Blue Room must look into arena along +Z, got: ", forward)
		quit(1)
		return
	print("✓ Drone spawns in Blue Room at Z = -40 looking OUT into arena along +Z")

	# ---------------------------------------------------------
	# Test 2: Blue Room Reset Orientation
	# ---------------------------------------------------------
	print("\n--- Test 2: Blue Room Reset Drone Orientation ---")
	drone.reset_drone()
	var forward_after_reset = -drone.global_transform.basis.z.normalized()
	print("Drone forward after reset: ", forward_after_reset)
	if abs(drone.global_position.z - (-40.0)) > 2.0:
		printerr("❌ Drone after reset must be at Z ~ -40, got: ", drone.global_position.z)
		quit(1)
		return
	if forward_after_reset.z <= 0.8:
		printerr("❌ Drone after reset must still face arena along +Z, got: ", forward_after_reset)
		quit(1)
		return
	print("✓ Drone preserves +Z facing direction and position after reset_drone()")

	# ---------------------------------------------------------
	# Test 3: Orange Room Orientation
	# ---------------------------------------------------------
	print("\n--- Test 3: Orange Room Spawn Orientation ---")
	drone.select_team("orange", true)
	var forward_orange = -drone.global_transform.basis.z.normalized()
	print("Orange Drone position: ", drone.global_position)
	print("Orange Drone forward vector: ", forward_orange)
	# In Orange Room (Z = +40), looking out into the arena means forward.z < -0.8 (-Z)
	if abs(drone.global_position.z - 40.0) > 2.0:
		printerr("❌ Drone in Orange Room must spawn at Z ~ +40, got: ", drone.global_position.z)
		quit(1)
		return
	if forward_orange.z >= -0.8:
		printerr("❌ Drone in Orange Room must look into arena along -Z, got: ", forward_orange)
		quit(1)
		return
	print("✓ Orange Drone spawns at Z = +40 looking OUT into arena along -Z")

	# ---------------------------------------------------------
	# Test 4: Switch back to Blue Room
	# ---------------------------------------------------------
	print("\n--- Test 4: Switching back to Blue Team ---")
	drone.select_team("blue", true)
	var forward_blue_reselect = -drone.global_transform.basis.z.normalized()
	print("Blue Drone forward vector: ", forward_blue_reselect)
	if abs(drone.global_position.z - (-40.0)) > 2.0:
		printerr("❌ Blue Drone after select_team('blue') must be at Z ~ -40, got: ", drone.global_position.z)
		quit(1)
		return
	if forward_blue_reselect.z <= 0.8:
		printerr("❌ Blue Drone after select_team('blue') must face +Z, got: ", forward_blue_reselect)
		quit(1)
		return
	print("✓ Blue Drone correctly faces +Z after select_team('blue')")

	# ---------------------------------------------------------
	# Test 5: Telemetry HUD & Controller Detection
	# ---------------------------------------------------------
	print("\n--- Test 5: Telemetry HUD & Controller Status while Disarmed ---")
	await process_frame
	await process_frame
	var hud_label = drone.tilt_label
	if hud_label == null:
		printerr("❌ Missing tilt_label")
		quit(1)
		return

	# Панель скрыта по умолчанию (ТЗ v0.7 P7)
	if drone._system_info_panel and drone._system_info_panel.visible:
		printerr("❌ System info panel must be hidden by default")
		quit(1)
		return

	# Открываем панель для проверки телеметрии
	var ss = root.get_node_or_null("SettingsService")
	if ss:
		ss.show_system_info = true
	drone._apply_system_info_visibility()
	await process_frame

	print("HUD label text:\n", hud_label.text)
	if "Looking for device..." in hud_label.text:
		printerr("❌ HUD label should NOT be stuck on 'Looking for device...'")
		quit(1)
		return
	if not ("Пульт:" in hud_label.text):
		printerr("❌ HUD label should contain 'Пульт:'")
		quit(1)
		return
	if not ("DISARMED" in hud_label.text or "ARMED" in hud_label.text or "READY" in hud_label.text):
		printerr("❌ HUD label should display arming status (DISARMED/READY/ARMED)")
		quit(1)
		return
	print("✓ HUD label active, displays live telemetry and controller status while disarmed")

	print("\n==================================================")
	print("🎉 ALL CONTROLLER POLLING & ORIENTATION TESTS PASSED!")
	print("==================================================")
	quit(0)
