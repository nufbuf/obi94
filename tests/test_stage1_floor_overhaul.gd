extends SceneTree

# ==============================================================================
# test_stage1_floor_overhaul.gd: Тест Этапа 1 (оптимизация пола, анти-паттерн
# поворот ячеек, анизотропная фильтрация, сброс на стандартный пол)
# ==============================================================================

const ArenaScene := preload("res://maps/test_arena/map.tscn")
const ArenaThemesScript := preload("res://scripts/maps/arena_themes.gd")
const ArenaTexGenScript := preload("res://scripts/maps/arena_texture_gen.gd")
const CustomMapIOScript := preload("res://scripts/maps/custom_map_io.gd")

const TMP_IMG_PATH := "user://test_stage1_floor_tmp.png"

func _fail(msg: String) -> void:
	_cleanup_tmp()
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _cleanup_tmp() -> void:
	if FileAccess.file_exists(TMP_IMG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_IMG_PATH))

func _has_uniform(sh: Shader, u_name: String) -> bool:
	for u in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == u_name:
			return true
	return false

func _init() -> void:
	print("\n" + "=".repeat(54))
	print("   STAGE 1 FLOOR OVERHAUL VERIFICATION")
	print("=".repeat(54))

	# 1. Загрузка и проверка всех трёх шейдеров
	var sh_stoch := ResourceLoader.load("res://shaders/floor_stochastic.gdshader") as Shader
	var sh_flat := ResourceLoader.load("res://shaders/flat_world_ground.gdshader") as Shader
	var sh_grid := ResourceLoader.load("res://shaders/arena_grid.gdshader") as Shader
	if not _check(sh_stoch != null and not sh_stoch.code.is_empty(), "floor_stochastic.gdshader failed to load"): return
	if not _check(sh_flat != null and not sh_flat.code.is_empty(), "flat_world_ground.gdshader failed to load"): return
	if not _check(sh_grid != null and not sh_grid.code.is_empty(), "arena_grid.gdshader failed to load"): return
	if not _check(_has_uniform(sh_stoch, "albedo_tex") and _has_uniform(sh_stoch, "use_anti_pattern") and _has_uniform(sh_stoch, "horizon_fade_enabled"), "floor_stochastic uniforms missing"): return
	if not _check(_has_uniform(sh_grid, "horizon_fade_enabled") and _has_uniform(sh_grid, "fade_start"), "arena_grid horizon uniforms missing"): return
	print("  ✅ Shaders loaded cleanly")

	# 2. Анизотропия в ArenaTextureGen и кэширование текстур
	var pat_mat := ArenaTexGenScript.build_pattern_material("industrial", ArenaThemesScript.THEMES["industrial"])
	if not _check(pat_mat != null and pat_mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, "Pattern material must use anisotropic filtering"): return
	var tex_pack1 := ArenaTexGenScript.get_pattern_textures("lava", ArenaThemesScript.THEMES["lava"])
	var tex_pack2 := ArenaTexGenScript.get_pattern_textures("lava", ArenaThemesScript.THEMES["lava"])
	if not _check(tex_pack1["albedo"] == tex_pack2["albedo"] and tex_pack1["normal"] != null and tex_pack1["emission"] != null, "Pattern texture cache or maps broken"): return
	print("  ✅ Anisotropic filtering & texture cache OK")

	# 3. Материалы пола ArenaThemes.create_floor_material()
	if not _check(ArenaThemesScript.create_floor_material(ArenaThemesScript.DEFAULT_FLOOR_ID, true) == null, "DEFAULT_FLOOR_ID must return null"): return
	if not _check(ArenaThemesScript.create_floor_material("", false) == null, "Empty floor theme must return null"): return
	for pat_id in ["industrial", "forest", "lava", "wood"]:
		var fm_open := ArenaThemesScript.create_floor_material(pat_id, true) as ShaderMaterial
		var fm_arena := ArenaThemesScript.create_floor_material(pat_id, false) as ShaderMaterial
		if not _check(fm_open != null and fm_open.shader == sh_stoch, "Pattern floor must use floor_stochastic.gdshader: " + pat_id): return
		if not _check(bool(fm_open.get_shader_parameter("use_anti_pattern")) == true, "use_anti_pattern must be true: " + pat_id): return
		if not _check(bool(fm_open.get_shader_parameter("horizon_fade_enabled")) == true, "open floor horizon_fade_enabled must be true: " + pat_id): return
		if not _check(fm_arena != null and bool(fm_arena.get_shader_parameter("horizon_fade_enabled")) == false, "arena floor horizon_fade_enabled must be false: " + pat_id): return
	var fm_grid := ArenaThemesScript.create_floor_material("cyber_blue", true) as ShaderMaterial
	if not _check(fm_grid != null and fm_grid.shader == sh_grid and bool(fm_grid.get_shader_parameter("horizon_fade_enabled")) == true, "Grid floor in open world must use arena_grid with horizon fade"): return
	print("  ✅ ArenaThemes.create_floor_material OK")

	# 4. Пользовательская картинка на полу (load_custom_floor_image_material)
	var tmp_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	tmp_img.fill(Color(0.2, 0.7, 0.4, 1.0))
	var save_err := tmp_img.save_png(TMP_IMG_PATH)
	if not _check(save_err == OK, "Failed to write temp PNG"): return
	var cm_wall := ArenaThemesScript.load_custom_image_material(TMP_IMG_PATH, "tile", 4.0)
	if not _check(cm_wall != null and cm_wall.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, "Custom image wall material must use anisotropic"): return
	var cm_open := ArenaThemesScript.load_custom_floor_image_material(TMP_IMG_PATH, "stretch", 1.0, true) as ShaderMaterial
	var cm_arena_stretch := ArenaThemesScript.load_custom_floor_image_material(TMP_IMG_PATH, "stretch", 1.0, false) as ShaderMaterial
	var cm_arena_tile := ArenaThemesScript.load_custom_floor_image_material(TMP_IMG_PATH, "tile", 8.0, false) as ShaderMaterial
	if not _check(cm_open != null and cm_open.shader == sh_stoch and bool(cm_open.get_shader_parameter("use_world_xz")) == true and bool(cm_open.get_shader_parameter("use_anti_pattern")) == true and bool(cm_open.get_shader_parameter("horizon_fade_enabled")) == true, "Open custom floor must use world XZ + anti-pattern + horizon"): return
	if not _check(cm_arena_stretch != null and bool(cm_arena_stretch.get_shader_parameter("use_world_xz")) == false and bool(cm_arena_stretch.get_shader_parameter("use_anti_pattern")) == false, "Arena stretch floor must use UV without anti-pattern"): return
	if not _check(cm_arena_tile != null and bool(cm_arena_tile.get_shader_parameter("use_world_xz")) == true and bool(cm_arena_tile.get_shader_parameter("use_anti_pattern")) == true, "Arena tile floor must use world XZ + anti-pattern"): return
	print("  ✅ Custom image floor materials OK")

	# 5. Инстанцирование арены в плоском мире: ArrayMesh, winding CW, сброс темы и синхронизация шейдера
	var arena_open := ArenaScene.instantiate()
	arena_open.preview_only = true
	arena_open.custom_mode = true
	arena_open.world_mode = CustomMapIOScript.WORLD_MODE_OPEN
	get_root().add_child(arena_open)
	await process_frame

	var open_mi := arena_open.get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
	if not _check(open_mi != null, "Open world floor MeshInstance3D missing"):
		arena_open.free(); return
	var am := open_mi.mesh as ArrayMesh
	if not _check(am != null, "Open world floor mesh must be ArrayMesh"):
		arena_open.free(); return
	var arr := am.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var tans: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if not _check(verts.size() == 1089 and indices.size() == 2048 * 3, "Open floor ArrayMesh expected 1089 verts & 6144 indices"):
		arena_open.free(); return
	for i in range(verts.size()):
		if not _check(norms[i].distance_to(Vector3.UP) < 0.001, "Floor vertex normal must be Vector3.UP, got: " + str(norms[i])):
			get_root().remove_child(arena_open); arena_open.free(); return
		if not _check(absf(tans[i * 4 + 3] - 1.0) < 0.001, "Floor tangent.w must be +1.0 for +Z binormal"):
			get_root().remove_child(arena_open); arena_open.free(); return
	for t in range(0, indices.size(), 3):
		var p0 := verts[indices[t]]
		var p1 := verts[indices[t + 1]]
		var p2 := verts[indices[t + 2]]
		var face_y := (p2 - p0).cross(p1 - p0).y
		if not _check(face_y > 0.0, "Open floor triangle winding must face +Y (CW)"):
			arena_open.free(); return

	if not _check(open_mi.material_override is ShaderMaterial and (open_mi.material_override as ShaderMaterial).shader == sh_flat, "Default open floor must use flat_world_ground.gdshader"):
		arena_open.free(); return
	arena_open.sync_open_world_night_mode(true)
	arena_open.apply_surface_theme("floor", ArenaThemesScript.create_floor_material("industrial", true))
	var themed_mat := open_mi.material_override as ShaderMaterial
	if not _check(themed_mat != null and themed_mat.shader == sh_stoch and is_equal_approx(float(themed_mat.get_shader_parameter("night_mode")), 1.0), "Applied floor theme must keep night_mode sync"):
		arena_open.free(); return

	arena_open.reset_surface_theme("floor")
	var reset_mat := open_mi.material_override as ShaderMaterial
	if not _check(reset_mat != null and reset_mat.shader == sh_flat and is_equal_approx(float(reset_mat.get_shader_parameter("night_mode")), 1.0), "Reset open floor must restore flat_world_ground.gdshader with night_mode"):
		arena_open.free(); return

	# Проверка apply_map_themes (включая несуществующий файл картинки — не должен портить пол)
	ArenaThemesScript.apply_map_themes(arena_open, {"floor": {"type": "theme", "id": "lava"}})
	if not _check(open_mi.material_override is ShaderMaterial and (open_mi.material_override as ShaderMaterial).shader == sh_stoch, "apply_map_themes theme failed"):
		arena_open.free(); return
	ArenaThemesScript.apply_map_themes(arena_open, {"floor": {"type": "custom", "path": "user://does_not_exist_999.png", "mode": "tile", "repeat": 4}})
	if not _check(open_mi.material_override != null and (open_mi.material_override as ShaderMaterial).shader == sh_stoch, "Missing custom image must not overwrite floor with null"):
		arena_open.free(); return
	ArenaThemesScript.apply_map_themes(arena_open, {"floor": {"type": "theme", "id": ArenaThemesScript.DEFAULT_FLOOR_ID}})
	if not _check(open_mi.material_override is ShaderMaterial and (open_mi.material_override as ShaderMaterial).shader == sh_flat, "apply_map_themes DEFAULT_FLOOR_ID must restore default"):
		arena_open.free(); return

	get_root().remove_child(arena_open)
	arena_open.free()
	print("  ✅ Open world floor mesh, winding, theme sync & reset OK")

	# 6. Инстанцирование закрытой арены: тема и сброс
	var arena_closed := ArenaScene.instantiate()
	arena_closed.preview_only = true
	arena_closed.custom_mode = true
	arena_closed.world_mode = CustomMapIOScript.WORLD_MODE_ARENA
	get_root().add_child(arena_closed)
	await process_frame

	var cl_mi := arena_closed.get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
	if not _check(cl_mi != null and cl_mi.material_override == null and cl_mi.mesh.material is ShaderMaterial and (cl_mi.mesh.material as ShaderMaterial).shader == sh_grid, "Closed arena default floor check failed"):
		arena_closed.free(); return
	arena_closed.apply_surface_theme("floor", ArenaThemesScript.create_floor_material("wood", false))
	if not _check(cl_mi.material_override is ShaderMaterial and (cl_mi.material_override as ShaderMaterial).shader == sh_stoch and bool((cl_mi.material_override as ShaderMaterial).get_shader_parameter("horizon_fade_enabled")) == false, "Closed arena wood floor failed"):
		arena_closed.free(); return
	arena_closed.reset_surface_theme("floor")
	if not _check(cl_mi.material_override is ShaderMaterial and (cl_mi.material_override as ShaderMaterial).shader == sh_grid, "Closed arena reset must restore arena_grid.gdshader"):
		arena_closed.free(); return

	get_root().remove_child(arena_closed)
	arena_closed.free()
	_cleanup_tmp()
	print("  ✅ Closed arena floor theme & reset OK")
	print("✅ STAGE 1 FLOOR OVERHAUL TEST PASSED!")
	quit(0)
