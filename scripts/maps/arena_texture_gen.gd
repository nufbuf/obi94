class_name ArenaTextureGen
extends RefCounted

# Быстрый генератор бесшовных процедурных текстур (256x256 с мипмапами) для тем арены.
# Генерация выполняется 1 раз на тему и кэшируется в ArenaThemes.

const TEX_SIZE: int = 256
const TEX_SIZE_POTATO: int = 128
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
static var _tex_cache: Dictionary = {}
static var _floor_shader = preload("res://shaders/floor_stochastic.gdshader")


static func get_effective_tex_size() -> int:
	return TEX_SIZE_POTATO if TextureLib.is_potato_preset() else TEX_SIZE


static func clear_caches() -> void:
	_tex_cache.clear()


# Генерирует и кэширует набор текстур (albedo, опционально normal/emission) для темы
static func get_pattern_textures(theme_id: String, t_data: Dictionary) -> Dictionary:
	var n: int = get_effective_tex_size()
	var cache_key: String = theme_id
	if theme_id == "" or not theme_id in [
		"dark_carbon", "industrial", "forest", "desert", "arctic",
		"lava", "space", "lego_red", "lego_yellow", "steel", "gold", "wood", "marble"
	]:
		cache_key = "%s_%s" % [theme_id, str(t_data.get("color", Color(0.3, 0.3, 0.3)))]
	cache_key = "%s_%d" % [cache_key, n]
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]

	var total: int = n * n
	var albedo_bytes := PackedByteArray()
	albedo_bytes.resize(total * 4)

	var has_height: bool = false
	var heights := PackedFloat32Array()

	var has_emission: bool = false
	var emission_bytes := PackedByteArray()

	match theme_id:
		"dark_carbon":
			has_height = true
			heights.resize(total)
			_gen_carbon(n, albedo_bytes, heights)
		"industrial":
			has_height = true
			heights.resize(total)
			_gen_concrete(n, albedo_bytes, heights)
		"forest":
			_gen_moss(n, albedo_bytes)
		"desert":
			has_height = true
			heights.resize(total)
			_gen_desert(n, albedo_bytes, heights)
		"arctic":
			has_height = true
			heights.resize(total)
			_gen_arctic(n, albedo_bytes, heights)
		"lava":
			has_height = true
			heights.resize(total)
			has_emission = true
			emission_bytes.resize(total * 4)
			_gen_lava(n, albedo_bytes, heights, emission_bytes)
		"space":
			has_emission = true
			emission_bytes.resize(total * 4)
			_gen_space(n, albedo_bytes, emission_bytes)
		"lego_red", "lego_yellow":
			has_height = true
			heights.resize(total)
			var base_col: Color = t_data.get("color", Color(0.85, 0.12, 0.12))
			_gen_lego(n, base_col, albedo_bytes, heights)
		"steel":
			has_height = true
			heights.resize(total)
			_gen_steel(n, albedo_bytes, heights)
		"gold":
			_gen_gold_amber(n, albedo_bytes)
		"wood":
			has_height = true
			heights.resize(total)
			_gen_wood(n, albedo_bytes, heights)
		"marble":
			_gen_marble(n, albedo_bytes)
		_:
			var c: Color = t_data.get("color", Color(0.3, 0.3, 0.3))
			_fill_solid(n, c, albedo_bytes)

	var albedo_img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, albedo_bytes)
	albedo_img.generate_mipmaps()
	var albedo_tex := ImageTexture.create_from_image(albedo_img)

	var normal_tex: ImageTexture = null
	if has_height:
		var normal_strength: float = float(t_data.get("normal_scale", 1.2))
		var normal_img := _heights_to_normal_image(n, heights, normal_strength)
		normal_img.generate_mipmaps()
		normal_tex = ImageTexture.create_from_image(normal_img)

	var emission_tex: ImageTexture = null
	if has_emission:
		var em_img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, emission_bytes)
		em_img.generate_mipmaps()
		emission_tex = ImageTexture.create_from_image(em_img)

	var res := {
		"albedo": albedo_tex,
		"normal": normal_tex,
		"emission": emission_tex,
	}
	_tex_cache[cache_key] = res
	return res


# Создаёт готовый StandardMaterial3D с мировым трипланарным наложением (для стен и объёмных поверхностей)
static func build_pattern_material(theme_id: String, t_data: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = float(t_data.get("roughness", 0.7))
	mat.metallic = float(t_data.get("metallic", 0.0))
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 4.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var uv_scale: float = float(t_data.get("uv_scale", 0.35))
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)

	var tex_pack := get_pattern_textures(theme_id, t_data)
	mat.albedo_texture = tex_pack["albedo"]

	if tex_pack["normal"] != null:
		mat.normal_enabled = true
		mat.normal_scale = float(t_data.get("normal_depth", 1.0))
		mat.normal_texture = tex_pack["normal"]

	if tex_pack["emission"] != null:
		mat.emission_enabled = true
		mat.emission_texture = tex_pack["emission"]
		mat.emission_energy_multiplier = float(t_data.get("emission_energy", 1.8))

	return mat


# Создаёт быстрый планарный материал пола со стохастическим поворотом ячеек (анти-паттерн) и анизотропией
static func build_floor_pattern_material(theme_id: String, t_data: Dictionary, is_open_world: bool) -> ShaderMaterial:
	var tex_pack := get_pattern_textures(theme_id, t_data)
	var smat := ShaderMaterial.new()
	smat.shader = _floor_shader
	smat.set_shader_parameter("albedo_tex", tex_pack["albedo"])
	smat.set_shader_parameter("uv_scale", float(t_data.get("uv_scale", 0.35)))
	smat.set_shader_parameter("roughness_val", float(t_data.get("roughness", 0.7)))
	smat.set_shader_parameter("metallic_val", float(t_data.get("metallic", 0.0)))
	smat.set_shader_parameter("use_anti_pattern", TextureLib.is_anti_pattern_allowed())
	smat.set_shader_parameter("use_world_xz", true)
	smat.set_shader_parameter("horizon_fade_enabled", is_open_world)
	smat.set_meta("want_anti_pattern", true)
	TextureLib.register_anti_pattern_material(smat)

	if tex_pack["normal"] != null:
		smat.set_shader_parameter("use_normal_map", true)
		smat.set_shader_parameter("normal_tex", tex_pack["normal"])
		smat.set_shader_parameter("normal_depth", float(t_data.get("normal_depth", 1.0)))

	if tex_pack["emission"] != null:
		smat.set_shader_parameter("use_emission_map", true)
		smat.set_shader_parameter("emission_tex", tex_pack["emission"])
		smat.set_shader_parameter("emission_energy", float(t_data.get("emission_energy", 1.8)))

	return smat


# --- Базовые быстрые шумы (100% бесшовные) ---

static func _hash2(ix: int, iy: int, seed_val: int) -> float:
	var h: int = ix * 374761393 + iy * 668265263 + seed_val * 1442695041
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0

static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

static func _tile_noise(u: float, v: float, period: int, seed_val: int) -> float:
	var fx: float = u * float(period)
	var fy: float = v * float(period)
	var ix0: int = int(floor(fx))
	var iy0: int = int(floor(fy))
	var tx: float = _smooth(fx - float(ix0))
	var ty: float = _smooth(fy - float(iy0))

	var x0: int = posmod(ix0, period)
	var y0: int = posmod(iy0, period)
	var x1: int = (x0 + 1) % period
	var y1: int = (y0 + 1) % period

	var n00: float = _hash2(x0, y0, seed_val)
	var n10: float = _hash2(x1, y0, seed_val)
	var n01: float = _hash2(x0, y1, seed_val)
	var n11: float = _hash2(x1, y1, seed_val)

	var nx0: float = lerpf(n00, n10, tx)
	var nx1: float = lerpf(n01, n11, tx)
	return lerpf(nx0, nx1, ty)

static func _tile_fbm(u: float, v: float, base_period: int, octaves: int, seed_val: int) -> float:
	var sum: float = 0.0
	var amp: float = 0.5
	var norm: float = 0.0
	var p: int = base_period
	for i in range(octaves):
		sum += amp * _tile_noise(u, v, p, seed_val + i * 31)
		norm += amp
		amp *= 0.5
		p *= 2
	return sum / norm

# Расстояние до границы ячейки Вороного (для трещин льда/лавы)
static func _tile_voronoi_edge(u: float, v: float, period: int, seed_val: int) -> float:
	var fx: float = u * float(period)
	var fy: float = v * float(period)
	var cx: int = int(floor(fx))
	var cy: int = int(floor(fy))
	var d1: float = 10.0
	var d2: float = 10.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx: int = cx + dx
			var ny: int = cy + dy
			var px: int = posmod(nx, period)
			var py: int = posmod(ny, period)
			var ox: float = _hash2(px, py, seed_val) * 0.8 + 0.1
			var oy: float = _hash2(px, py, seed_val + 97) * 0.8 + 0.1
			var vx: float = float(nx) + ox - fx
			var vy: float = float(ny) + oy - fy
			var d: float = sqrt(vx * vx + vy * vy)
			if d < d1:
				d2 = d1
				d1 = d
			elif d < d2:
				d2 = d
	return d2 - d1


static func _put_rgb(bytes: PackedByteArray, idx: int, r: float, g: float, b: float) -> void:
	var off: int = idx * 4
	bytes[off] = clampi(int(r * 255.0), 0, 255)
	bytes[off + 1] = clampi(int(g * 255.0), 0, 255)
	bytes[off + 2] = clampi(int(b * 255.0), 0, 255)
	bytes[off + 3] = 255

static func _fill_solid(n: int, c: Color, bytes: PackedByteArray) -> void:
	for i in range(n * n):
		_put_rgb(bytes, i, c.r, c.g, c.b)

static func _heights_to_normal_image(n: int, heights: PackedFloat32Array, strength: float) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(n * n * 4)
	for y in range(n):
		var ym: int = (y - 1 + n) % n
		var yp: int = (y + 1) % n
		for x in range(n):
			var xm: int = (x - 1 + n) % n
			var xp: int = (x + 1) % n
			var h_l: float = heights[y * n + xm]
			var h_r: float = heights[y * n + xp]
			var h_d: float = heights[ym * n + x]
			var h_u: float = heights[yp * n + x]
			var dx: float = (h_l - h_r) * strength
			var dy: float = (h_d - h_u) * strength
			var len: float = sqrt(dx * dx + dy * dy + 1.0)
			var nx: float = (dx / len) * 0.5 + 0.5
			var ny: float = (dy / len) * 0.5 + 0.5
			var nz: float = (1.0 / len) * 0.5 + 0.5
			_put_rgb(bytes, y * n + x, nx, ny, nz)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, bytes)


# --- Генераторы конкретных тем ---

# 1. Тёмный Карбон (диагональное саржевое плетение 2x2)
static func _gen_carbon(n: int, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	var cells: float = 16.0
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var gx: float = u * cells
			var gy: float = v * cells
			var ix: int = int(floor(gx))
			var iy: int = int(floor(gy))
			var fx: float = gx - float(ix)
			var fy: float = gy - float(iy)

			# Саржевый сдвиг 2x2
			var diag: int = posmod(ix + iy, 4)
			var is_warp: bool = diag < 2
			var fiber: float
			if is_warp:
				fiber = sin(fx * PI) * (0.78 + 0.22 * sin(fy * PI))
			else:
				fiber = sin(fy * PI) * (0.78 + 0.22 * sin(fx * PI))

			var shade: float = 0.055 + fiber * (0.085 if is_warp else 0.055)
			var idx: int = y * n + x
			_put_rgb(bytes, idx, shade, shade * 1.04, shade * 1.12)
			heights[idx] = fiber * (1.0 if is_warp else 0.7)


# 2. Индустриальный Бетон (плиты 2x2 со швами и зернистостью)
static func _gen_concrete(n: int, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var fbm: float = _tile_fbm(u, v, 6, 3, 11)
			var grit: float = _tile_noise(u, v, 48, 23)
			var base: float = 0.27 + fbm * 0.12 + (grit - 0.5) * 0.05

			# Швы плит 2x2
			var su: float = absf(fmod(u * 2.0, 1.0) - 0.5)
			var sv: float = absf(fmod(v * 2.0, 1.0) - 0.5)
			var edge_dist: float = minf(0.5 - su, 0.5 - sv)
			var seam: float = smoothstep(0.0, 0.025, edge_dist)

			var col: float = base * (0.52 + 0.48 * seam)
			var idx: int = y * n + x
			_put_rgb(bytes, idx, col, col * 1.01, col * 1.03)
			heights[idx] = seam * 0.8 + fbm * 0.2


# 3. Лесной Мох / Природа
static func _gen_moss(n: int, bytes: PackedByteArray) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var f1: float = _tile_fbm(u, v, 5, 3, 41)
			var f2: float = _tile_noise(u, v, 32, 57)
			var tuft: float = clampf(f1 * 0.8 + f2 * 0.25, 0.0, 1.0)
			var r: float = lerpf(0.08, 0.22, tuft)
			var g: float = lerpf(0.18, 0.42, tuft)
			var b: float = lerpf(0.07, 0.16, tuft)
			_put_rgb(bytes, y * n + x, r, g, b)


# 4. Золотые Дюны / Пустыня (ветряная песчаная рябь)
static func _gen_desert(n: int, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var warp: float = _tile_fbm(u, v, 3, 2, 73) * 0.6
			var phase: float = (u * 4.0 + v * 2.0 + warp) * TAU
			# Асимметричная волна бархана
			var wave: float = 0.5 + 0.5 * sin(phase + 0.35 * sin(phase))
			var grain: float = _tile_noise(u, v, 40, 89) * 0.06
			var val: float = clampf(wave * 0.85 + grain, 0.0, 1.0)
			var r: float = lerpf(0.62, 0.86, val)
			var g: float = lerpf(0.46, 0.69, val)
			var b: float = lerpf(0.24, 0.40, val)
			var idx: int = y * n + x
			_put_rgb(bytes, idx, r, g, b)
			heights[idx] = val


# 5. Арктический Лёд (трещины + морозная дымка)
static func _gen_arctic(n: int, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var w: float = _tile_fbm(u, v, 4, 2, 101) * 0.05
			var edge: float = _tile_voronoi_edge(fmod(u + w, 1.0), fmod(v + w, 1.0), 5, 109)
			var crack: float = 1.0 - smoothstep(0.0, 0.045, edge)
			var frost: float = _tile_fbm(u, v, 6, 3, 113)
			var r: float = lerpf(0.60, 0.82, frost) + crack * 0.18
			var g: float = lerpf(0.82, 0.94, frost) + crack * 0.06
			var b: float = lerpf(0.94, 1.00, frost)
			var idx: int = y * n + x
			_put_rgb(bytes, idx, r, g, b)
			heights[idx] = 1.0 - crack * 0.7


# 6. Вулканический Базальт / Лава (тёмный камень + светящиеся трещины)
static func _gen_lava(n: int, bytes: PackedByteArray, heights: PackedFloat32Array, em_bytes: PackedByteArray) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var w: float = (_tile_fbm(u, v, 4, 2, 131) - 0.5) * 0.08
			var wu: float = fmod(u + w + 1.0, 1.0)
			var wv: float = fmod(v + w + 1.0, 1.0)
			var edge: float = _tile_voronoi_edge(wu, wv, 5, 139)

			var rock: float = _tile_fbm(u, v, 8, 3, 149)
			var lava_glow: float = 1.0 - smoothstep(0.015, 0.085, edge)
			var core: float = 1.0 - smoothstep(0.0, 0.03, edge)

			# Базальт
			var br: float = 0.07 + rock * 0.08
			var bg: float = 0.06 + rock * 0.06
			var bb: float = 0.07 + rock * 0.06

			# Огненная лава
			var lr: float = lerpf(0.95, 1.0, core)
			var lg: float = lerpf(0.22, 0.82, core)
			var lb: float = lerpf(0.02, 0.25, core)

			var idx: int = y * n + x
			_put_rgb(bytes, idx, lerpf(br, lr, lava_glow), lerpf(bg, lg, lava_glow), lerpf(bb, lb, lava_glow))
			_put_rgb(em_bytes, idx, lr * lava_glow, lg * lava_glow, lb * lava_glow)
			heights[idx] = rock * (1.0 - lava_glow * 0.8)


# 7. Глубокий Космос (туманность + чёткие звёзды)
static func _gen_space(n: int, bytes: PackedByteArray, em_bytes: PackedByteArray) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var neb1: float = _tile_fbm(u, v, 3, 3, 163)
			var neb2: float = _tile_fbm(u, v, 4, 2, 173)
			var neb_mask: float = smoothstep(0.42, 0.82, neb1)

			var r: float = 0.012 + neb_mask * 0.08 * neb2
			var g: float = 0.016 + neb_mask * 0.05 * (1.0 - neb2 * 0.5)
			var b: float = 0.042 + neb_mask * 0.16

			# Мелкие и средние звёзды на сетке 16x16 и 32x32
			var star: float = 0.0
			var star_tint: float = 0.5
			for layer in range(2):
				var grid: float = 16.0 if layer == 0 else 32.0
				var gx: float = u * grid
				var gy: float = v * grid
				var cx: int = int(floor(gx))
				var cy: int = int(floor(gy))
				var seed_l: int = 191 + layer * 43
				if _hash2(cx, cy, seed_l) > (0.62 if layer == 0 else 0.72):
					var ox: float = 0.25 + 0.5 * _hash2(cx, cy, seed_l + 5)
					var oy: float = 0.25 + 0.5 * _hash2(cx, cy, seed_l + 9)
					var dx: float = (gx - float(cx)) - ox
					var dy: float = (gy - float(cy)) - oy
					var rad: float = 0.15 if layer == 0 else 0.11
					var d: float = sqrt(dx * dx + dy * dy)
					var s: float = maxf(0.0, 1.0 - d / rad)
					s = s * s
					if s > star:
						star = s
						star_tint = _hash2(cx, cy, seed_l + 17)

			var sr: float = lerpf(0.75, 1.0, star_tint) * star
			var sg: float = lerpf(0.85, 0.96, star_tint) * star
			var sb: float = lerpf(1.0, 0.78, star_tint) * star

			var idx: int = y * n + x
			_put_rgb(bytes, idx, r + sr, g + sg, b + sb)
			_put_rgb(em_bytes, idx, r * 0.5 + sr, g * 0.5 + sg, b * 0.5 + sb)


# 8. Лего Блок (пупырышки 4x4 + фаска блока)
static func _gen_lego(n: int, base_col: Color, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	var studs: float = 4.0
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var gx: float = fmod(u * studs, 1.0) - 0.5
			var gy: float = fmod(v * studs, 1.0) - 0.5
			var dist: float = sqrt(gx * gx + gy * gy)

			# Пупырышка радиусом 0.29
			var stud_h: float = 1.0 - smoothstep(0.25, 0.30, dist)
			# Лёгкая тень у основания пупырышки
			var ao: float = 1.0 - 0.22 * exp(-pow((dist - 0.31) / 0.05, 2.0))
			# Слабый глянцевый ободок сверху пупырышки
			var rim: float = 0.08 * (1.0 - smoothstep(0.0, 0.04, absf(dist - 0.24)))

			# Граница квадратного блока 2x2 на тайле
			var bu: float = absf(fmod(u * 2.0, 1.0) - 0.5)
			var bv: float = absf(fmod(v * 2.0, 1.0) - 0.5)
			var seam: float = smoothstep(0.0, 0.02, minf(0.5 - bu, 0.5 - bv))

			var shade: float = (0.86 + 0.14 * stud_h) * ao * (0.65 + 0.35 * seam) + rim
			var idx: int = y * n + x
			_put_rgb(bytes, idx, base_col.r * shade, base_col.g * shade, base_col.b * shade)
			heights[idx] = stud_h * 0.85 + seam * 0.15


# 9. Рифлёная Сталь (ромбовидные насечки diamond plate)
static func _gen_steel(n: int, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	var cells: float = 8.0
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var gx: float = u * cells
			var gy: float = v * cells
			var ix: int = int(floor(gx))
			var iy: int = int(floor(gy))
			var fx: float = gx - float(ix) - 0.5
			var fy: float = gy - float(iy) - 0.5

			# Чередование ориентации насечки +45 и -45 градусов
			var rot: float = 0.70710678
			var rx: float
			var ry: float
			if ((ix + iy) & 1) == 0:
				rx = (fx + fy) * rot
				ry = (-fx + fy) * rot
			else:
				rx = (-fx + fy) * rot
				ry = (fx + fy) * rot

			# Вытянутая «чечевица»
			var d: float = sqrt((rx / 0.34) * (rx / 0.34) + (ry / 0.11) * (ry / 0.11))
			var bump: float = 1.0 - smoothstep(0.65, 1.0, d)
			var brush: float = _tile_noise(u, v, 32, 211) * 0.05
			var col: float = 0.40 + brush + bump * 0.22

			var idx: int = y * n + x
			_put_rgb(bytes, idx, col * 0.96, col, col * 1.05)
			heights[idx] = bump


# 10. Золотой Янтарь (слоистые медовые переливы)
static func _gen_gold_amber(n: int, bytes: PackedByteArray) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var f1: float = _tile_fbm(u, v, 3, 3, 223)
			var f2: float = _tile_fbm(fmod(u + f1 * 0.25, 1.0), fmod(v + f1 * 0.25, 1.0), 5, 3, 229)
			var vein: float = pow(1.0 - absf(f2 * 2.0 - 1.0), 3.0)
			var r: float = lerpf(0.68, 0.98, f1 * 0.7 + vein * 0.4)
			var g: float = lerpf(0.42, 0.78, f1 * 0.7 + vein * 0.45)
			var b: float = lerpf(0.06, 0.24, vein)
			_put_rgb(bytes, y * n + x, r, g, b)


# 11. Тёплый Паркет (доски вразбежку + волокна дерева)
static func _gen_wood(n: int, bytes: PackedByteArray, heights: PackedFloat32Array) -> void:
	var rows: int = 4
	var cols: int = 2
	for y in range(n):
		var v: float = float(y) / float(n)
		var fy: float = v * float(rows)
		var ry: int = int(floor(fy))
		var py: float = fy - float(ry)
		var row_shift: float = 0.5 if (ry & 1) == 1 else 0.0

		for x in range(n):
			var u: float = float(x) / float(n)
			var fx: float = fmod(u * float(cols) + row_shift, float(cols))
			var cx: int = int(floor(fx))
			var px: float = fx - float(cx)

			var plank_var: float = (_hash2(cx, ry, 241) - 0.5) * 0.14
			var grain_n: float = _tile_noise(u, v, 8, 251) * 0.2
			var grain: float = 0.5 + 0.5 * sin((py * 18.0 + grain_n * 8.0) * PI)

			# Фаски между досками
			var edge_y: float = smoothstep(0.0, 0.045, minf(py, 1.0 - py))
			var edge_x: float = smoothstep(0.0, 0.025, minf(px, 1.0 - px))
			var seam: float = minf(edge_x, edge_y)

			var tone: float = (0.85 + 0.15 * grain + plank_var) * (0.45 + 0.55 * seam)
			var idx: int = y * n + x
			_put_rgb(bytes, idx, 0.54 * tone, 0.34 * tone, 0.17 * tone)
			heights[idx] = seam * 0.8 + grain * 0.2


# 12. Белый Мрамор (светлый камень с тонкими прожилками)
static func _gen_marble(n: int, bytes: PackedByteArray) -> void:
	for y in range(n):
		var v: float = float(y) / float(n)
		for x in range(n):
			var u: float = float(x) / float(n)
			var warp: float = _tile_fbm(u, v, 3, 3, 263) * 2.2
			var t: float = absf(sin((u * 2.0 + v * 1.0 + warp) * PI))
			var vein: float = 1.0 - smoothstep(0.0, 0.14, t)
			var soft_cloud: float = _tile_fbm(u, v, 4, 2, 271) * 0.05

			var r: float = lerpf(0.93 - soft_cloud, 0.62, vein * 0.85)
			var g: float = lerpf(0.94 - soft_cloud, 0.63, vein * 0.85)
			var b: float = lerpf(0.96 - soft_cloud, 0.66, vein * 0.85)
			_put_rgb(bytes, y * n + x, r, g, b)
