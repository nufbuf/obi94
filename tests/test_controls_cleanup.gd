extends SceneTree

# ==============================================================================
# test_controls_cleanup.gd: ТЗ v0.7 P7.2, P7.3, P8
# Проверка: W/A/S/D/Space не управляют дроном без --kbd-debug; Backspace в сети игнорируется
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING CONTROLS CLEANUP (v0.7 P7.2, P7.3)")
	print("=".repeat(50))

	# 1. Загружаем арену
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load MAP_PATH scene")
	var arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena

	await process_frame
	await physics_frame

	var drone = arena.find_child("PlayerDrone", true, false)
	assert(drone != null, "PlayerDrone not found in arena")

	# --------------------------------------------------------------------------
	# Test 1: Без флага --kbd-debug метод _is_kbd_debug() возвращает false
	# --------------------------------------------------------------------------
	print("\n--- Test 1: _is_kbd_debug() is false in normal runs ---")
	var is_debug = drone._is_kbd_debug()
	assert(is_debug == false, "_is_kbd_debug() must be false without --kbd-debug flag")
	print("✓ Test 1 PASS: _is_kbd_debug() is false")

	# --------------------------------------------------------------------------
	# Test 2: В сети Backspace ничего не делает (нет сброса дрона)
	# --------------------------------------------------------------------------
	print("\n--- Test 2: KEY_BACKSPACE does nothing in network mode ---")
	var nm = root.get_node_or_null("NetworkManager")
	assert(nm != null, "NetworkManager autoload must exist")

	var initial_net_active = nm.is_network_active
	nm.is_network_active = true

	var test_pos = Vector3(15.0, 10.0, -5.0)
	drone.global_position = test_pos
	await physics_frame

	var ev_bs = InputEventKey.new()
	ev_bs.pressed = true
	ev_bs.keycode = KEY_BACKSPACE
	drone._unhandled_input(ev_bs)
	await physics_frame

	assert((drone.global_position - test_pos).length() < 0.1, "Drone must NOT be reset by Backspace in network mode!")
	print("✓ Test 2 PASS: Backspace ignored in multiplayer")

	# --------------------------------------------------------------------------
	# Test 3: В соло Backspace сбрасывает дрон
	# --------------------------------------------------------------------------
	print("\n--- Test 3: KEY_BACKSPACE resets drone in solo mode ---")
	nm.is_network_active = false
	drone.global_position = test_pos
	await physics_frame

	drone._unhandled_input(ev_bs)
	await physics_frame

	# Дрон должен быть сброшен в комнату спавна (Z ~ -40 для синей команды)
	assert(drone.global_position.z < -35.0, "Drone must be reset to spawn room in solo mode, got Z: %f" % drone.global_position.z)
	print("✓ Test 3 PASS: Backspace resets drone in solo mode")

	# Восстанавливаем состояние
	nm.is_network_active = initial_net_active
	arena.queue_free()

	print("\n" + "=".repeat(50))
	print("🎉 ALL CONTROLS CLEANUP TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
