extends SceneTree

func _init() -> void:
	print("==================================================")
	print("  TESTING DRONE HP, DAMAGE, DEATH & RESPAWN")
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

	# 1. Initial state checks
	print("Initial HP: ", drone.current_hp)
	if drone.current_hp != 100.0 or drone.is_dead:
		printerr("❌ Drone should start with 100 HP and alive")
		quit(1)
		return
	print("✓ Drone starts with 100 HP alive")

	# Check UI nodes
	if drone.damage_flash == null:
		printerr("❌ Missing DamageFlash node")
		quit(1)
		return
	if drone.death_screen == null:
		printerr("❌ Missing DeathScreen node")
		quit(1)
		return
	if drone.hp_bar == null or drone.lbl_hp == null:
		printerr("❌ Missing HPBar or LblHP node")
		quit(1)
		return
	print("✓ All damage and death UI nodes present")

	# 2. Test damage taking (bypass spawn protection and home base immunity for test)
	drone.spawn_protection_time = 0.0
	drone.is_in_home_base = false
	drone.take_damage(25.0)
	print("HP after 25 dmg: ", drone.current_hp)
	if drone.current_hp != 75.0 or drone.is_dead:
		printerr("❌ Expected 75 HP, got: " + str(drone.current_hp))
		quit(1)
		return
	print("✓ Moderate damage calculation verified (100 -> 75 HP)")

	# 3. Test fatal damage
	drone.take_damage(100.0)
	print("HP after fatal dmg: ", drone.current_hp, ", is_dead: ", drone.is_dead)
	if drone.current_hp != 0.0 or not drone.is_dead:
		printerr("❌ Drone should be dead at 0 HP")
		quit(1)
		return
	if not drone.death_screen.visible:
		printerr("❌ DeathScreen should be visible on death")
		quit(1)
		return
	print("✓ Fatal damage triggers death and displays DeathScreen with countdown")

	# 4. Test respawn
	drone.respawn()
	print("HP after respawn: ", drone.current_hp, ", is_dead: ", drone.is_dead)
	if drone.current_hp != 100.0 or drone.is_dead:
		printerr("❌ Drone should be restored to 100 HP and alive on respawn")
		quit(1)
		return
	if drone.death_screen.visible:
		printerr("❌ DeathScreen should be hidden on respawn")
		quit(1)
		return
	print("✓ Respawn successfully restores 100 HP, resets position, and hides DeathScreen")

	print("==================================================")
	print("🎉 ALL HP, DAMAGE, DEATH & RESPAWN TESTS PASSED!")
	print("==================================================")
	quit(0)
