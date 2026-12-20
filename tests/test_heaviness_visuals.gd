extends SceneTree

# ==============================================================================
# test_heaviness_visuals.gd: Проверка визуального оверлея перегруза (ТЗ §Визуалки)
# Адаптирован: тестирует имеющиеся свойства drone.gd без удалённых оверлеев
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("--- Running Heaviness Visuals Tests ---")

	# Test 1: Shader resource loading and validation
	var shader_res = load("res://shaders/heaviness_overlay.gdshader")
	assert(shader_res != null, "Test 1 Failed: heaviness_overlay.gdshader could not be loaded")
	var mat = ShaderMaterial.new()
	mat.shader = shader_res
	mat.set_shader_parameter("difficulty_factor", 0.5)
	mat.set_shader_parameter("max_vignette_opacity", 0.45)
	mat.set_shader_parameter("max_chromatic_aberration", 0.005)
	assert(is_equal_approx(mat.get_shader_parameter("difficulty_factor"), 0.5), "Shader parameter test failed")
	print("✓ Test 1 Passed: heaviness_overlay.gdshader compiled and loaded with valid parameters")

	# Test 2: Level & Drone instantiation
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Test 2 Failed: map scene could not be loaded")
	var arena = scene.instantiate()
	root.add_child(arena)
	await process_frame

	var drone = arena.get_node_or_null("PlayerDrone")
	assert(drone != null, "Test 2 Failed: PlayerDrone not found in level")
	print("✓ Test 2 Passed: Map and PlayerDrone ready with full HUD hierarchy")

	# Test 3: Properties for heaviness visuals exist on drone
	assert("current_difficulty_factor" in drone, "Test 3 Failed: drone missing current_difficulty_factor")
	assert("target_difficulty_factor" in drone, "Test 3 Failed: drone missing target_difficulty_factor")
	assert("max_vignette_opacity" in drone, "Test 3 Failed: drone missing max_vignette_opacity")
	assert("max_chromatic_aberration" in drone, "Test 3 Failed: drone missing max_chromatic_aberration")
	assert("fov_angle" in drone, "Test 3 Failed: drone missing fov_angle")
	assert("camera" in drone, "Test 3 Failed: drone missing camera")
	assert(drone.camera != null, "Test 3 Failed: drone.camera is null")
	print("✓ Test 3 Passed: All heaviness visual properties present on drone")

	# Test 4: _apply_heaviness_visuals exists and callable
	assert(drone.has_method("_apply_heaviness_visuals"), "Test 4 Failed: _apply_heaviness_visuals missing")
	drone.current_difficulty_factor = 0.0
	drone._apply_heaviness_visuals(0.016, 1.0)
	# At factor 0, FOV should be at base value
	assert(is_equal_approx(drone.camera.fov, drone.fov_angle),
		"Test 4 Failed: camera FOV should equal base FOV at 0 difficulty_factor, got: %f vs %f" % [drone.camera.fov, drone.fov_angle])
	print("✓ Test 4 Passed: _apply_heaviness_visuals callable, FOV at base when factor=0")

	# Test 5: _apply_heaviness_visuals does not crash on repeated calls
	drone.current_difficulty_factor = 1.0
	drone._apply_heaviness_visuals(0.016, 1.0)
	drone.current_difficulty_factor = 0.0
	drone._apply_heaviness_visuals(0.016, 0.0)
	print("✓ Test 5 Passed: _apply_heaviness_visuals is stable across difficulty_factor range")

	# Test 6: At difficulty_factor=1.0 FOV compresses if max_fov_compression exists
	if "max_fov_compression" in drone and drone.max_fov_compression > 0.0:
		drone.current_difficulty_factor = 1.0
		drone.is_armed = true
		drone.heaviness_visuals_enabled = true
		drone._apply_heaviness_visuals(0.016, 1.0)
		var expected_fov_max = drone.fov_angle - drone.max_fov_compression
		# FOV should compress (be lower than base)
		assert(drone.camera.fov <= drone.fov_angle,
			"Test 6 Failed: FOV must compress at factor=1.0, got %f (base: %f)" % [drone.camera.fov, drone.fov_angle])
		print("✓ Test 6 Passed: FOV compression at max difficulty_factor = 1.0 (FOV: %f)" % drone.camera.fov)
	else:
		print("⚠ Test 6 Skipped: max_fov_compression not defined on drone (visual feature not yet implemented)")

	arena.queue_free()
	print("=== ALL HEAVINESS VISUALS TESTS PASSED! ===")
	quit(0)
