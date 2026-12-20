extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("--- Running test_arena_obstacles.gd ---")

	# 1. Шейдеры загружаются без ошибок
	var shader_grid = load("res://shaders/arena_grid.gdshader")
	assert(shader_grid != null, "arena_grid.gdshader must load successfully")
	var shader_panel = load("res://shaders/facility_panel.gdshader")
	assert(shader_panel != null, "facility_panel.gdshader must load successfully")

	# 2. Инстанцируем карту
	var map_scene = load(GameRules.MAP_PATH)
	var map_inst = map_scene.instantiate()
	root.add_child(map_inst)

	await process_frame
	await physics_frame

	var obstacles_node = map_inst.find_child("Obstacles", true, false)
	assert(obstacles_node != null, "Node 'Obstacles' must exist in map")

	# 3. Список ожидаемых объектов (19 старых + 26 новых = 45 объектов)
	var expected_obstacles = [
		# Старые (19)
		"Block_1", "Block_2", "Block_3", "Block_4",
		"Roof_1", "Roof_2", "Roof_3", "Roof_4",
		"HangPillar_1", "HangPillar_2", "HangPillar_3", "HangPillar_4",
		"LowWall_1", "LowWall_2",
		"PortalFrame_1", "PortalFrame_2",
		# Новые (26, ТЗ v0.7 P2)
		"SideFinLow_1", "SideFinLow_2", "SideFinLow_3", "SideFinLow_4",
		"SideFinHigh_1", "SideFinHigh_2", "SideFinHigh_3", "SideFinHigh_4",
		"EndBeam_1", "EndBeam_2", "EndBeam_3", "EndBeam_4",
		"PortalFrame_3", "PortalFrame_4", "PortalFrame_5", "PortalFrame_6",
		"CenterBar_1", "CenterBar_2",
		"TiltPlate_1", "TiltPlate_2", "TiltPlate_3", "TiltPlate_4",
		"FloorPost_1", "FloorPost_2", "FloorPost_3", "FloorPost_4"
	]

	var nodes: Dictionary = {}
	for name in expected_obstacles:
		var node = obstacles_node.get_node_or_null(name)
		assert(node != null, "Obstacle %s must exist under Obstacles" % name)
		assert(node is StaticBody3D, "Obstacle %s must be StaticBody3D" % name)
		assert(node.collision_layer == 1, "Obstacle %s collision_layer must be 1, got %d" % [name, node.collision_layer])
		nodes[name] = node

	# 4. Проверка материалов: ShaderMaterial с facility_panel.gdshader, без NoiseTexture2D
	for name in expected_obstacles:
		var body = nodes[name] as StaticBody3D
		var meshes = body.find_children("*", "MeshInstance3D", true, false)
		for mi in meshes:
			var mat = mi.mesh.material if mi.mesh else null
			if mat == null:
				mat = mi.material_override
			assert(mat != null, "Mesh in obstacle %s must have material" % name)
			if name.begins_with("Pedestal") and mi.name == "CapMesh":
				# Площадка пьедестала — StandardMaterial3D без эмиссии
				assert(mat is StandardMaterial3D, "Pedestal CapMesh must be StandardMaterial3D")
				assert(not mat.emission_enabled, "Pedestal CapMesh must NOT have emission")
			else:
				# Все остальные препятствия и колонна пьедестала — ShaderMaterial facility_panel
				assert(mat is ShaderMaterial, "Obstacle %s mesh %s must use ShaderMaterial" % [name, mi.name])
				assert(mat.shader == shader_panel, "Obstacle %s must use facility_panel.gdshader" % name)
			# Проверка отсутствия NoiseTexture2D
			assert(not (mat is StandardMaterial3D and mat.albedo_texture is NoiseTexture2D), "Obstacle %s must not use NoiseTexture2D" % name)

	# 5. Симметрия пар и групп (x -> -x, z -> -z)
	# Blocks (±12, 6, ±10)
	assert((nodes["Block_1"].position - Vector3(-12.0, 6.0, -10.0)).length() < 0.01)
	assert((nodes["Block_2"].position - Vector3(12.0, 6.0, -10.0)).length() < 0.01)
	assert((nodes["Block_3"].position - Vector3(-12.0, 6.0, 10.0)).length() < 0.01)
	assert((nodes["Block_4"].position - Vector3(12.0, 6.0, 10.0)).length() < 0.01)

	# Roofs (±9, 13, ±28)
	assert((nodes["Roof_1"].position - Vector3(-9.0, 13.0, -28.0)).length() < 0.01)
	assert((nodes["Roof_2"].position - Vector3(9.0, 13.0, -28.0)).length() < 0.01)
	assert((nodes["Roof_3"].position - Vector3(-9.0, 13.0, 28.0)).length() < 0.01)
	assert((nodes["Roof_4"].position - Vector3(9.0, 13.0, 28.0)).length() < 0.01)

	# HangPillar (±5, 20.5, ±20)
	assert((nodes["HangPillar_1"].position - Vector3(-5.0, 20.5, -20.0)).length() < 0.01)
	assert((nodes["HangPillar_2"].position - Vector3(5.0, 20.5, -20.0)).length() < 0.01)
	assert((nodes["HangPillar_3"].position - Vector3(-5.0, 20.5, 20.0)).length() < 0.01)
	assert((nodes["HangPillar_4"].position - Vector3(5.0, 20.5, 20.0)).length() < 0.01)

	# LowWall (±8, 1.5, 0)
	assert((nodes["LowWall_1"].position - Vector3(-8.0, 1.5, 0.0)).length() < 0.01)
	assert((nodes["LowWall_2"].position - Vector3(8.0, 1.5, 0.0)).length() < 0.01)

	# PortalFrame_1..2 (0, 8, ±26)
	assert((nodes["PortalFrame_1"].position - Vector3(0.0, 8.0, -26.0)).length() < 0.01)
	assert((nodes["PortalFrame_2"].position - Vector3(0.0, 8.0, 26.0)).length() < 0.01)

	# SideFinLow_1..4 (±28.1, 4.5, ±14.0)
	assert((nodes["SideFinLow_1"].position - Vector3(-28.1, 4.5, -14.0)).length() < 0.01)
	assert((nodes["SideFinLow_2"].position - Vector3(28.1, 4.5, -14.0)).length() < 0.01)
	assert((nodes["SideFinLow_3"].position - Vector3(-28.1, 4.5, 14.0)).length() < 0.01)
	assert((nodes["SideFinLow_4"].position - Vector3(28.1, 4.5, 14.0)).length() < 0.01)

	# SideFinHigh_1..4 (±28.1, 20.5, ±34.0)
	assert((nodes["SideFinHigh_1"].position - Vector3(-28.1, 20.5, -34.0)).length() < 0.01)
	assert((nodes["SideFinHigh_2"].position - Vector3(28.1, 20.5, -34.0)).length() < 0.01)
	assert((nodes["SideFinHigh_3"].position - Vector3(-28.1, 20.5, 34.0)).length() < 0.01)
	assert((nodes["SideFinHigh_4"].position - Vector3(28.1, 20.5, 34.0)).length() < 0.01)

	# EndBeam_1..4 (±20.0, 12.0, ±46.0)
	assert((nodes["EndBeam_1"].position - Vector3(-20.0, 12.0, -46.0)).length() < 0.01)
	assert((nodes["EndBeam_2"].position - Vector3(20.0, 12.0, -46.0)).length() < 0.01)
	assert((nodes["EndBeam_3"].position - Vector3(-20.0, 12.0, 46.0)).length() < 0.01)
	assert((nodes["EndBeam_4"].position - Vector3(20.0, 12.0, 46.0)).length() < 0.01)

	# PortalFrame_3..6 ((∓22, 8, ∓6))
	assert((nodes["PortalFrame_3"].position - Vector3(-22.0, 8.0, -6.0)).length() < 0.01)
	assert((nodes["PortalFrame_4"].position - Vector3(22.0, 8.0, -6.0)).length() < 0.01)
	assert((nodes["PortalFrame_5"].position - Vector3(-22.0, 8.0, 6.0)).length() < 0.01)
	assert((nodes["PortalFrame_6"].position - Vector3(22.0, 8.0, 6.0)).length() < 0.01)

	# CenterBar_1..2 (0, 11.5, ±18)
	assert((nodes["CenterBar_1"].position - Vector3(0.0, 11.5, -18.0)).length() < 0.01)
	assert((nodes["CenterBar_2"].position - Vector3(0.0, 11.5, 18.0)).length() < 0.01)

	# TiltPlate_1..4 (±16.0, 9.0, ±38.0)
	assert((nodes["TiltPlate_1"].position - Vector3(-16.0, 9.0, -38.0)).length() < 0.01)
	assert((nodes["TiltPlate_2"].position - Vector3(16.0, 9.0, -38.0)).length() < 0.01)
	assert((nodes["TiltPlate_3"].position - Vector3(-16.0, 9.0, 38.0)).length() < 0.01)
	assert((nodes["TiltPlate_4"].position - Vector3(16.0, 9.0, 38.0)).length() < 0.01)
	assert(abs(nodes["TiltPlate_1"].rotation_degrees.y - 30.0) < 0.1)
	assert(abs(nodes["TiltPlate_2"].rotation_degrees.y - (-30.0)) < 0.1)
	assert(abs(nodes["TiltPlate_3"].rotation_degrees.y - (-30.0)) < 0.1)
	assert(abs(nodes["TiltPlate_4"].rotation_degrees.y - 30.0) < 0.1)

	# FloorPost_1..4 (±26.0, 3.0, ±24.0)
	assert((nodes["FloorPost_1"].position - Vector3(-26.0, 3.0, -24.0)).length() < 0.01)
	assert((nodes["FloorPost_2"].position - Vector3(26.0, 3.0, -24.0)).length() < 0.01)
	assert((nodes["FloorPost_3"].position - Vector3(-26.0, 3.0, 24.0)).length() < 0.01)
	assert((nodes["FloorPost_4"].position - Vector3(26.0, 3.0, 24.0)).length() < 0.01)

	# 6. Проверка зон баз (z ∈ ±[32; 48], |x| <= 10)
	var base_blue_aabb = AABB(Vector3(-10.0, 0.0, -48.0), Vector3(20.0, 25.0, 16.0))
	var base_orange_aabb = AABB(Vector3(-10.0, 0.0, 32.0), Vector3(20.0, 25.0, 16.0))

	for name in expected_obstacles:
		var body = nodes[name] as StaticBody3D
		var shapes = body.find_children("*", "CollisionShape3D", true, false)
		for cs in shapes:
			var shape_3d = cs.shape
			var world_trans = cs.global_transform
			var aabb: AABB
			if shape_3d is BoxShape3D:
				aabb = AABB(-shape_3d.size * 0.5, shape_3d.size)
			elif shape_3d is CylinderShape3D:
				var half_r = shape_3d.radius
				var half_h = shape_3d.height * 0.5
				aabb = AABB(Vector3(-half_r, -half_h, -half_r), Vector3(half_r * 2.0, shape_3d.height, half_r * 2.0))
			else:
				continue
			var world_aabb = world_trans * aabb

			assert(not world_aabb.intersects(base_blue_aabb), "Obstacle %s (%s) intersects Blue base zone!" % [name, cs.name])
			assert(not world_aabb.intersects(base_orange_aabb), "Obstacle %s (%s) intersects Orange base zone!" % [name, cs.name])

	map_inst.queue_free()
	print("✓ test_arena_obstacles.gd PASSED")
	quit(0)
