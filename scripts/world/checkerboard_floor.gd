## Процедурный шахматный пол — создаёт сетку тайлов для визуального ощущения скорости
## Подключить как дочерний узел Node3D в сцене.
extends Node3D

@export var tile_size: float = 4.0       ## Размер одного тайла (м)
@export var grid_count: int = 30         ## Тайлов в каждую сторону (30 = 120м при tile_size=4)
@export var color_a: Color = Color(0.13, 0.13, 0.18, 1)
@export var color_b: Color = Color(0.20, 0.20, 0.27, 1)

func _ready() -> void:
	_build_floor()

func _build_floor() -> void:
	var mat_a = StandardMaterial3D.new()
	mat_a.albedo_color = color_a
	mat_a.roughness = 0.9
	mat_a.metallic = 0.08

	var mat_b = StandardMaterial3D.new()
	mat_b.albedo_color = color_b
	mat_b.roughness = 0.85
	mat_b.metallic = 0.05

	var mesh = PlaneMesh.new()
	mesh.size = Vector2(tile_size, tile_size)

	var half = (grid_count / 2) * tile_size
	for row in range(grid_count):
		for col in range(grid_count):
			var mi = MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat_a if (row + col) % 2 == 0 else mat_b
			mi.position = Vector3(
				-half + col * tile_size + tile_size * 0.5,
				0.01,   # Чуть выше пола чтобы не z-fight с Room
				-half + row * tile_size + tile_size * 0.5
			)
			# Тени на полу
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(mi)

	# Линии сетки поверх для дополнительного визуального потока
	_add_grid_lines(half)

func _add_grid_lines(half: float) -> void:
	var line_mat = StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.05, 0.05, 0.08, 1)
	line_mat.roughness = 1.0

	var line_mesh_h = BoxMesh.new()
	line_mesh_h.size = Vector3(grid_count * tile_size, 0.015, 0.05)

	var line_mesh_v = BoxMesh.new()
	line_mesh_v.size = Vector3(0.05, 0.015, grid_count * tile_size)

	for i in range(grid_count + 1):
		var pos = -half + i * tile_size

		var mh = MeshInstance3D.new()
		mh.mesh = line_mesh_h
		mh.material_override = line_mat
		mh.position = Vector3(0, 0.02, pos)
		mh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mh)

		var mv = MeshInstance3D.new()
		mv.mesh = line_mesh_v
		mv.material_override = line_mat
		mv.position = Vector3(pos, 0.02, 0)
		mv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mv.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mv)
