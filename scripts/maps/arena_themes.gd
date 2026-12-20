class_name ArenaThemes
extends RefCounted

# Библиотека 20 встроенных оптимизированных тем арены
const THEMES: Dictionary = {
	"minimal_grey": {
		"name": "Studio Grey (Default)",
		"type": "grid",
		"base_color": Color(0.20, 0.21, 0.25),
		"line_color": Color(0.35, 0.40, 0.50),
		"major_line_color": Color(0.55, 0.65, 0.80)
	},
	"cyber_blue": {
		"name": "Neon Cyberpunk (Blue)",
		"type": "grid",
		"base_color": Color(0.06, 0.08, 0.16),
		"line_color": Color(0.15, 0.50, 0.95),
		"major_line_color": Color(0.30, 0.85, 1.0)
	},
	"cyber_orange": {
		"name": "Retrowave / Synthwave",
		"type": "grid",
		"base_color": Color(0.12, 0.05, 0.14),
		"line_color": Color(0.85, 0.20, 0.55),
		"major_line_color": Color(1.0, 0.65, 0.15)
	},
	"cyber_green": {
		"name": "Matrix (Emerald)",
		"type": "grid",
		"base_color": Color(0.04, 0.09, 0.05),
		"line_color": Color(0.15, 0.75, 0.30),
		"major_line_color": Color(0.40, 1.0, 0.50)
	},
	"cyber_purple": {
		"name": "Purple Neon",
		"type": "grid",
		"base_color": Color(0.09, 0.04, 0.14),
		"line_color": Color(0.55, 0.18, 0.85),
		"major_line_color": Color(0.85, 0.40, 1.0)
	},
	"white_lab": {
		"name": "Hi-Tech White Lab",
		"type": "grid",
		"base_color": Color(0.88, 0.90, 0.94),
		"line_color": Color(0.65, 0.70, 0.78),
		"major_line_color": Color(0.40, 0.60, 0.90)
	},
	"dark_carbon": {
		"name": "Dark Carbon / Graphite",
		"type": "pattern",
		"uv_scale": 0.8,
		"normal_scale": 1.6,
		"normal_depth": 0.9,
		"roughness": 0.35,
		"metallic": 0.25
	},
	"industrial": {
		"name": "Industrial Concrete",
		"type": "pattern",
		"uv_scale": 0.25,
		"normal_scale": 1.4,
		"normal_depth": 0.8,
		"roughness": 0.88,
		"metallic": 0.05
	},
	"forest": {
		"name": "Forest Moss / Nature",
		"type": "pattern",
		"uv_scale": 0.25,
		"roughness": 0.90,
		"metallic": 0.0
	},
	"desert": {
		"name": "Golden Dunes / Desert",
		"type": "pattern",
		"uv_scale": 0.22,
		"normal_scale": 1.5,
		"normal_depth": 0.85,
		"roughness": 0.90,
		"metallic": 0.0
	},
	"arctic": {
		"name": "Arctic Ice",
		"type": "pattern",
		"uv_scale": 0.2,
		"normal_scale": 1.6,
		"normal_depth": 0.9,
		"roughness": 0.16,
		"metallic": 0.08
	},
	"lava": {
		"name": "Volcanic Basalt / Lava",
		"type": "pattern",
		"uv_scale": 0.2,
		"normal_scale": 1.8,
		"normal_depth": 1.0,
		"emission_energy": 2.2,
		"roughness": 0.82,
		"metallic": 0.08
	},
	"space": {
		"name": "Deep Space",
		"type": "pattern",
		"uv_scale": 0.1,
		"emission_energy": 1.4,
		"roughness": 0.55,
		"metallic": 0.0
	},
	"lego_red": {
		"name": "Brick Block Red",
		"type": "pattern",
		"uv_scale": 0.5,
		"normal_scale": 2.2,
		"normal_depth": 1.1,
		"color": Color(0.85, 0.12, 0.12),
		"roughness": 0.28,
		"metallic": 0.0
	},
	"lego_yellow": {
		"name": "Brick Block Yellow",
		"type": "pattern",
		"uv_scale": 0.5,
		"normal_scale": 2.2,
		"normal_depth": 1.1,
		"color": Color(0.95, 0.78, 0.08),
		"roughness": 0.28,
		"metallic": 0.0
	},
	"steel": {
		"name": "Checkered Steel",
		"type": "pattern",
		"uv_scale": 0.6,
		"normal_scale": 2.2,
		"normal_depth": 1.1,
		"roughness": 0.28,
		"metallic": 0.85
	},
	"gold": {
		"name": "Golden Amber",
		"type": "pattern",
		"uv_scale": 0.25,
		"roughness": 0.25,
		"metallic": 0.72
	},
	"wood": {
		"name": "Warm Parquet",
		"type": "pattern",
		"uv_scale": 0.35,
		"normal_scale": 1.6,
		"normal_depth": 0.9,
		"roughness": 0.58,
		"metallic": 0.0
	},
	"marble": {
		"name": "White Marble",
		"type": "pattern",
		"uv_scale": 0.2,
		"roughness": 0.16,
		"metallic": 0.04
	},
	"clouds_sky": {
		"name": "Blue Sky with Clouds",
		"type": "clouds"
	}
}

const DEFAULT_FLOOR_ID: String = "default_floor"
const DEFAULT_FLOOR_NAME: String = "Default floor"

static var _grid_shader = preload("res://shaders/arena_grid.gdshader")
static var _clouds_shader = preload("res://shaders/ceiling_clouds.gdshader")
static var _floor_shader = preload("res://shaders/floor_stochastic.gdshader")
const _TextureGen = preload("res://scripts/maps/arena_texture_gen.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
static var _material_cache: Dictionary = {}
static var _floor_material_cache: Dictionary = {}
static var _custom_tex_cache: Dictionary = {}

# Создание материала темы (с кэшированием для мгновенного повторного использования)
static func create_theme_material(theme_id: String) -> Material:
	if not THEMES.has(theme_id):
		theme_id = "minimal_grey"
	if _material_cache.has(theme_id):
		return _material_cache[theme_id]

	var t_data: Dictionary = THEMES[theme_id]
	var type: String = str(t_data.get("type", "solid"))
	var mat: Material

	if type == "clouds":
		var smat := ShaderMaterial.new()
		smat.shader = _clouds_shader
		mat = smat
	elif type == "grid":
		var gmat := ShaderMaterial.new()
		gmat.shader = _grid_shader
		gmat.set_shader_parameter("base_color", t_data.get("base_color", Color(0.2, 0.2, 0.2)))
		gmat.set_shader_parameter("line_color", t_data.get("line_color", Color(0.4, 0.4, 0.4)))
		gmat.set_shader_parameter("major_line_color", t_data.get("major_line_color", Color(0.6, 0.6, 0.6)))
		mat = gmat
	elif type == "pattern":
		mat = _TextureGen.build_pattern_material(theme_id, t_data)
	else:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = t_data.get("color", Color(0.3, 0.3, 0.3))
		sm.roughness = float(t_data.get("roughness", 0.7))
		sm.metallic = float(t_data.get("metallic", 0.0))
		mat = sm

	_material_cache[theme_id] = mat
	return mat


# Создание материала пола с анти-паттерн поворотом, анизотропией и поддержкой плоского мира
static func create_floor_material(theme_id: String, is_open_world: bool) -> Material:
	if theme_id == "" or theme_id == DEFAULT_FLOOR_ID:
		return null
	if not THEMES.has(theme_id):
		theme_id = "minimal_grey"
	var cache_key := "%s_%d" % [theme_id, 1 if is_open_world else 0]
	var mat: Material = null
	if _floor_material_cache.has(cache_key):
		mat = _floor_material_cache[cache_key]
	else:
		var t_data: Dictionary = THEMES[theme_id]
		var type: String = str(t_data.get("type", "solid"))
		if type == "pattern":
			mat = _TextureGen.build_floor_pattern_material(theme_id, t_data, is_open_world)
		elif type == "grid":
			var gmat := ShaderMaterial.new()
			gmat.shader = _grid_shader
			gmat.set_shader_parameter("base_color", t_data.get("base_color", Color(0.2, 0.2, 0.2)))
			gmat.set_shader_parameter("line_color", t_data.get("line_color", Color(0.4, 0.4, 0.4)))
			gmat.set_shader_parameter("major_line_color", t_data.get("major_line_color", Color(0.6, 0.6, 0.6)))
			gmat.set_shader_parameter("horizon_fade_enabled", is_open_world)
			mat = gmat
		elif type == "clouds":
			var smat := ShaderMaterial.new()
			smat.shader = _clouds_shader
			mat = smat
		else:
			var sm := StandardMaterial3D.new()
			sm.albedo_color = t_data.get("color", Color(0.3, 0.3, 0.3))
			sm.roughness = float(t_data.get("roughness", 0.7))
			sm.metallic = float(t_data.get("metallic", 0.0))
			mat = sm
		_floor_material_cache[cache_key] = mat
	if is_open_world and mat != null:
		return mat.duplicate() as Material
	return mat


# Кэшированная загрузка пользовательского изображения (макс 2048x2048, мипмапы)
static func _load_cached_custom_texture(file_path: String) -> ImageTexture:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return null
	var mtime: int = int(FileAccess.get_modified_time(file_path))
	if _custom_tex_cache.has(file_path):
		var cached: Dictionary = _custom_tex_cache[file_path]
		if int(cached.get("mtime", -1)) == mtime and is_instance_valid(cached.get("tex")):
			return cached["tex"] as ImageTexture
	var img := Image.load_from_file(file_path)
	if img == null or img.is_empty():
		return null

	# Защита FPS: если изображение огромнее 2048, аккуратно масштабируем
	var w := img.get_width()
	var h := img.get_height()
	if w > 2048 or h > 2048:
		var nw := mini(w, 2048)
		var nh := mini(h, 2048)
		img.resize(nw, nh, Image.INTERPOLATE_BILINEAR)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_custom_tex_cache[file_path] = {"mtime": mtime, "tex": tex}
	return tex


# Загрузка пользовательской картинки с защитой FPS (макс 2048x2048, мипмапы, анизотропия)
static func load_custom_image_material(file_path: String, mode: String = "stretch", tile_count: float = 1.0) -> StandardMaterial3D:
	var tex := _load_cached_custom_texture(file_path)
	if tex == null:
		return null

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.8
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var tc := clampf(tile_count, 1.0, 50.0)
	if mode == "tile":
		mat.uv1_scale = Vector3(tc, tc, 1.0)
		mat.texture_repeat = true
	else:
		mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
		mat.texture_repeat = false

	return mat


# Загрузка пользовательской картинки для пола через быстрый шейдер с анти-паттерн поворотом
static func load_custom_floor_image_material(file_path: String, mode: String = "stretch", tile_count: float = 1.0, is_open_world: bool = false) -> Material:
	var tex := _load_cached_custom_texture(file_path)
	if tex == null:
		return null

	var smat := ShaderMaterial.new()
	smat.shader = _floor_shader
	smat.set_shader_parameter("albedo_tex", tex)
	smat.set_shader_parameter("roughness_val", 0.82)
	smat.set_shader_parameter("metallic_val", 0.0)
	smat.set_shader_parameter("horizon_fade_enabled", is_open_world)

	var tc := clampf(tile_count, 1.0, 50.0)
	var want_ap := true
	if is_open_world:
		smat.set_shader_parameter("use_world_xz", true)
		smat.set_shader_parameter("uv_scale", tc * 0.05 if mode == "tile" else 0.05)
	elif mode == "tile":
		smat.set_shader_parameter("use_world_xz", true)
		smat.set_shader_parameter("uv_scale", tc * 0.05)
	else:
		want_ap = false
		smat.set_shader_parameter("use_world_xz", false)
		smat.set_shader_parameter("uv_scale", 1.0)
	smat.set_meta("want_anti_pattern", want_ap)
	smat.set_shader_parameter("use_anti_pattern", want_ap and _is_anti_pattern_allowed())
	TextureLib.register_anti_pattern_material(smat)

	return smat


static func _is_anti_pattern_allowed() -> bool:
	return TextureLib.is_anti_pattern_allowed()


static func sync_floor_anti_pattern_cache() -> void:
	var allowed: bool = _is_anti_pattern_allowed()
	for ck in _floor_material_cache:
		var m = _floor_material_cache[ck]
		if m is ShaderMaterial and (m as ShaderMaterial).shader == _floor_shader:
			var sm := m as ShaderMaterial
			var want_ap: bool = bool(sm.get_meta("want_anti_pattern", true))
			sm.set_shader_parameter("use_anti_pattern", want_ap and allowed)


## Загрузка текстуры из библиотеки на пол через быстрый шейдер с анти-паттерн поворотом
static func load_library_floor_material(tex_id: String, uv_scale: float = 0.25, anti_pattern: bool = true, is_open_world: bool = false) -> Material:
	var tex: ImageTexture = TextureLib.get_image_texture(tex_id)
	if tex == null:
		return null
	var smat := ShaderMaterial.new()
	smat.shader = _floor_shader
	smat.set_shader_parameter("albedo_tex", tex)
	smat.set_shader_parameter("roughness_val", 0.82)
	smat.set_shader_parameter("metallic_val", 0.0)
	smat.set_shader_parameter("horizon_fade_enabled", is_open_world)
	smat.set_shader_parameter("use_world_xz", true)
	smat.set_meta("want_anti_pattern", anti_pattern)
	smat.set_shader_parameter("use_anti_pattern", anti_pattern and _is_anti_pattern_allowed())
	smat.set_shader_parameter("uv_scale", clampf(uv_scale, 0.02, 5.0))
	TextureLib.register_anti_pattern_material(smat)
	return smat


## Проверяет, поддерживает ли материал пола случайную расстановку, и обновляет параметр.
static func set_floor_anti_pattern(mat: Material, enabled: bool, duplicate_if_needed: bool = false) -> Material:
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader == _floor_shader:
		var out_mat: ShaderMaterial = (mat.duplicate() as ShaderMaterial) if duplicate_if_needed else (mat as ShaderMaterial)
		out_mat.set_meta("want_anti_pattern", enabled)
		out_mat.set_shader_parameter("use_anti_pattern", enabled and _is_anti_pattern_allowed())
		TextureLib.register_anti_pattern_material(out_mat)
		return out_mat
	return mat


# Единый загрузчик тем арены и пола (используется в редакторе, катке, демках и превью)
static func apply_map_themes(arena: Node, themes_dict: Variant) -> void:
	if arena == null or not is_instance_valid(arena) or not arena.has_method("apply_surface_theme"):
		return
	if not (themes_dict is Dictionary):
		return
	var is_open: bool = ("world_mode" in arena and str(arena.world_mode) == "open")
	for sk in (themes_dict as Dictionary):
		var sk_str: String = str(sk)
		var tinfo_v = (themes_dict as Dictionary)[sk]
		if not (tinfo_v is Dictionary):
			continue
		var tinfo: Dictionary = tinfo_v
		var ttype: String = str(tinfo.get("type", ""))
		if ttype == "default":
			arena.apply_surface_theme(sk_str, null)
		elif ttype == "theme":
			var tid: String = str(tinfo.get("id", ""))
			if sk_str == "floor":
				if tid == "" or tid == DEFAULT_FLOOR_ID:
					arena.apply_surface_theme("floor", null)
				else:
					var fmat: Material = create_floor_material(tid, is_open)
					if tinfo.has("anti_pattern"):
						fmat = set_floor_anti_pattern(fmat, bool(tinfo["anti_pattern"]), not is_open)
					arena.apply_surface_theme("floor", fmat)
			else:
				arena.apply_surface_theme(sk_str, create_theme_material(tid))
		elif ttype == "custom":
			var fpath: String = str(tinfo.get("path", ""))
			var fmode: String = str(tinfo.get("mode", "stretch"))
			var frep: float = float(tinfo.get("repeat", 1.0))
			var mat: Material = load_custom_floor_image_material(fpath, fmode, frep, is_open) if sk_str == "floor" else load_custom_image_material(fpath, fmode, frep)
			if mat != null:
				if sk_str == "floor" and tinfo.has("anti_pattern"):
					mat = set_floor_anti_pattern(mat, bool(tinfo["anti_pattern"]), false)
				arena.apply_surface_theme(sk_str, mat)
		elif ttype == "lib_tex":
			var ltid: String = str(tinfo.get("tex_id", ""))
			var usc: float = float(tinfo.get("uv_scale", 0.25))
			var ap: bool = bool(tinfo.get("anti_pattern", true))
			var lmat: Material = load_library_floor_material(ltid, usc, ap, is_open) if sk_str == "floor" else TextureLib.get_object_material(ltid, Color.WHITE, usc, false, 0.0, false, false, false, false, ap)
			if lmat != null:
				arena.apply_surface_theme(sk_str, lmat)
