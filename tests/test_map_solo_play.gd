extends SceneTree

# ==============================================================================
# test_map_solo_play.gd: Проверка играбельности test_arena в одиночном режиме (Этап 3)
# ==============================================================================

func _init() -> void:
	print("==================================================")
	print("    TESTING TEST_ARENA SOLO PLAY INITIALIZATION   ")
	print("==================================================")

	const GameRules = preload("res://autoload/game_rules.gd")
	var map_scene = load(GameRules.MAP_PATH)
	assert(map_scene != null, "❌ Failed to load map scene")

	var map_inst = map_scene.instantiate() as Node3D
	root.add_child(map_inst)
	await process_frame
	await process_frame

	# 1. Проверяем автоматическое появление PlayerDrone для тренировки/одиночной игры
	var drone = map_inst.get_node_or_null("PlayerDrone")
	assert(drone != null, "❌ PlayerDrone must be automatically spawned in map for solo play")
	print("✓ PlayerDrone successfully spawned in map scene")

	# 2. Проверяем корректное позиционирование на полу синей базы
	var pos = drone.global_position
	print("Drone spawned at: ", pos)
	assert(pos.z <= -35.0 and pos.z >= -45.0, "Drone must spawn on blue base floor (-45 <= Z <= -35), got %f" % pos.z)
	assert(abs(pos.x) <= 10.0, "Drone X must be inside room, got %f" % pos.x)
	assert(pos.y >= 0.0 and pos.y <= 20.0, "Drone Y must be within spawn bounds, got %f" % pos.y)

	# 3. Проверяем Liftoff-армирование и готовность
	assert(drone.is_armed == false, "Drone must start disarmed on the floor")
	assert(drone.current_hp == 100.0, "Drone HP must be full on spawn")

	# 4. Проверяем наличие HUD элементов (HP bar)
	assert(drone.has_node("HUD"), "HUD canvas must exist")
	assert(drone.hp_bar != null, "HPBar must exist")
	print("✓ Drone initial state: full HP, disarmed, HUD ready")

	map_inst.queue_free()

	# 5. Проверяем выбор «Оранжевая + Танк» через SettingsService (ТЗ Задача 1)
	var ss = root.get_node_or_null("SettingsService")
	if not ss:
		var SSClass = load("res://scripts/autoload/settings_service.gd")
		ss = SSClass.new()
		ss.name = "SettingsService"
		root.add_child(ss)
	ss.set_pending_solo("orange", 0)

	var map_inst2 = map_scene.instantiate() as Node3D
	root.add_child(map_inst2)
	await process_frame
	await process_frame

	var drone2 = map_inst2.get_node_or_null("PlayerDrone")
	assert(drone2 != null, "PlayerDrone2 must spawn")
	assert(drone2.current_team == "orange", "Drone team must be orange, got %s" % drone2.current_team)
	assert(drone2.current_hp == 100.0, "Drone HP must be 100, got %f" % drone2.current_hp)
	var pos2 = drone2.global_position
	print("Drone2 (Orange) spawned at: ", pos2, " HP: ", drone2.current_hp)
	assert(pos2.z >= 35.0 and pos2.z <= 45.0, "Drone must spawn on orange base (+35 <= Z <= +45), got %f" % pos2.z)
	print("✓ Orange solo setup verified: correct spawn position, team color, and 100 HP")

	map_inst2.queue_free()
	print("\n==================================================")
	print("🎉 TEST_ARENA SOLO PLAY INITIALIZATION TEST PASSED!")
	print("==================================================")
	quit(0)
