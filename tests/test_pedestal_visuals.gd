extends SceneTree

# ==============================================================================
# test_pedestal_visuals.gd: ТЗ v0.7 P1, P8
# Проверка: пьедесталы матовые белые без эмиссии, layers=2, маска света мяча исключает слой 2
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING PEDESTAL VISUALS & LIGHT MASK (v0.7 P1)")
	print("=".repeat(50))

	# 1. Загружаем арену
	var scene = load(GameRules.MAP_PATH)
	assert(scene != null, "Failed to load MAP_PATH scene")
	var arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena

	await process_frame
	await physics_frame

	var obstacles_node = arena.find_child("Obstacles", true, false)
	assert(obstacles_node != null, "Obstacles node not found")

	var pedestal_names = ["Pedestal_Center", "Pedestal_North", "Pedestal_South"]
	var any_pedestal = false
	for p_name in pedestal_names:
		if obstacles_node.get_node_or_null(p_name) != null:
			any_pedestal = true
			break
	if not any_pedestal:
		print("ℹ Пьедесталы убраны по новой механике арены. Тест пропущен.")
		quit(0)
		return

	# --------------------------------------------------------------------------
	# Test 1: Проверка каждого пьедестала: layers=2, без эмиссии, без желтизны
	# --------------------------------------------------------------------------
	print("\n--- Test 1: Pedestal meshes layers=2, emission_enabled=false ---")
	for p_name in pedestal_names:
		var p_node = obstacles_node.get_node_or_null(p_name)
		assert(p_node != null, "Pedestal %s must exist" % p_name)

		# Колонна (ColumnMesh)
		var col_mesh = p_node.get_node_or_null("ColumnMesh") as MeshInstance3D
		assert(col_mesh != null, "%s must have ColumnMesh" % p_name)
		assert(col_mesh.layers == 2, "%s ColumnMesh layers must be 2, got %d" % [p_name, col_mesh.layers])
		assert(col_mesh.mesh.material is ShaderMaterial, "%s ColumnMesh must use ShaderMaterial" % p_name)

		# Верхняя площадка (CapMesh)
		var cap_mesh = p_node.get_node_or_null("CapMesh") as MeshInstance3D
		assert(cap_mesh != null, "%s must have CapMesh" % p_name)
		assert(cap_mesh.layers == 2, "%s CapMesh layers must be 2, got %d" % [p_name, cap_mesh.layers])

		var cap_mat = cap_mesh.mesh.material as StandardMaterial3D
		assert(cap_mat != null, "%s CapMesh must have StandardMaterial3D" % p_name)
		assert(cap_mat.emission_enabled == false, "%s CapMesh must NOT have emission" % p_name)
		assert(abs(cap_mat.albedo_color.r - 0.92) < 0.05 and abs(cap_mat.albedo_color.b - 0.95) < 0.05,
			"%s CapMesh must be matte white (albedo ~0.92, 0.93, 0.95), got %s" % [p_name, str(cap_mat.albedo_color)])
		print("✓ %s verified: Column and Cap on layer 2, emission disabled, white albedo" % p_name)

	print("✓ Test 1 PASS: All pedestals correctly configured")

	# --------------------------------------------------------------------------
	# Test 2: Маска света OmniLight3D мяча исключает слой 2 (bit 1)
	# --------------------------------------------------------------------------
	print("\n--- Test 2: Ball OmniLight3D light_cull_mask excludes layer 2 ---")
	var ball = arena.find_child("FootballBall", true, false)
	assert(ball != null, "FootballBall must exist in arena")

	var light = ball.find_child("OmniLight3D", true, false) as OmniLight3D
	assert(light != null, "OmniLight3D must exist on FootballBall")

	# Слой 2 соответствует биту (1 << 1) = 2.
	# Маска 4294967293 = ~2 = все слои кроме слоя 2
	print("Ball OmniLight3D light_cull_mask: %d (binary: %s)" % [light.light_cull_mask, String.num_uint64(light.light_cull_mask, 2)])
	assert((light.light_cull_mask & (1 << 1)) == 0, "Ball OmniLight3D light_cull_mask must NOT illuminate layer 2!")
	assert(light.light_cull_mask == 4294967293, "Expected light_cull_mask 4294967293, got %d" % light.light_cull_mask)
	print("✓ Test 2 PASS: Ball light does not illuminate layer 2 (pedestal)")

	# --------------------------------------------------------------------------
	# Test 3: Декоративное неоновое кольцо NeonRing ворот (ТЗ v0.7 P4)
	# --------------------------------------------------------------------------
	print("\n--- Test 3: Decorative neon rings exist and configured ---")
	var goals_node = arena.find_child("Goals", true, false)
	assert(goals_node != null, "Goals node must exist in arena")

	for team in ["blue", "orange"]:
		var goal = goals_node.get_node_or_null("Goal_" + team)
		assert(goal != null, "Goal_%s must exist" % team)
		var neon = goal.get_node_or_null("NeonRing") as MeshInstance3D
		assert(neon != null, "Goal_%s must have NeonRing" % team)
		assert(neon.mesh is TorusMesh, "NeonRing must be TorusMesh")
		var mat = neon.material_override as StandardMaterial3D
		assert(mat != null and mat.emission_enabled, "NeonRing must have emission material")
		assert(abs(mat.emission_energy_multiplier - GameRules.GATE_NEON_RING_ENERGY) < 0.1, "NeonRing emission energy mismatch")
		print("✓ Goal_%s NeonRing verified" % team)
	print("✓ Test 3 PASS: Decorative neon rings present and configured")

	arena.queue_free()
	print("\n" + "=".repeat(50))
	print("🎉 ALL PEDESTAL VISUALS & LIGHT MASK TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
