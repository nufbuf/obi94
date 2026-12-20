extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

## Встроенные стандартные карты obi94 в плоском мире (world_mode = "open"):
## - Футбол: «Стадион Кибер-Арена» (cyber_blue)
## - Дуэль: «Базальтовый Каньон» (industrial)
## - Заморозка: «Арктическая Станция» (arctic)
## - Свободный полёт: «Золотой Полигон» (desert)

const ID_FOOTBALL: String = "builtin"
const ID_DUEL: String = "builtin:duel"
const ID_FREEZE: String = "builtin:freeze"
const ID_FREE_FLIGHT: String = "builtin:free_flight"

const CODE_FOOTBALL: String = "OBI-FPV"
const CODE_DUEL: String = "OBI-DUEL"
const CODE_FREEZE: String = "OBI-FRZ"
const CODE_FREE_FLIGHT: String = "OBI-FLY"

const AUTHOR_ID: String = "OBI-FPV"

const NAME_FOOTBALL: String = "Cyber-Arena Stadium"
const NAME_DUEL: String = "Basalt Canyon"
const NAME_FREEZE: String = "Arctic Station"
const NAME_FREE_FLIGHT: String = "Golden Proving Ground"

const ALL_EXTRA_IDS: Array[String] = [ID_DUEL, ID_FREEZE, ID_FREE_FLIGHT]


static func is_extra_builtin_id(path_or_id: String) -> bool:
	var p: String = path_or_id.strip_edges()
	return p == ID_DUEL or p == ID_FREEZE or p == ID_FREE_FLIGHT


static func get_builtin_meta_list() -> Array[Dictionary]:
	return [
		{
			"path": ID_DUEL,
			"name": I18nScript.t(NAME_DUEL),
			"creator": AUTHOR_ID,
			"author_id": AUTHOR_ID,
			"content_sha": CODE_DUEL,
			"map_type": "duel",
			"count": _build_duel_objects().size(),
			"created": 0,
			"description": I18nScript.t("Flat world, industrial theme, cylindrical shrinking zone (r=46→7 m), role doors, and cover."),
			"builtin": true,
		},
		{
			"path": ID_FREEZE,
			"name": I18nScript.t(NAME_FREEZE),
			"creator": AUTHOR_ID,
			"author_id": AUTHOR_ID,
			"content_sha": CODE_FREEZE,
			"map_type": "freeze",
			"count": _build_freeze_objects().size(),
			"created": 0,
			"description": I18nScript.t("Flat world, arctic theme, 4v4 team bases, open rescue center, and flanking arches."),
			"builtin": true,
		},
		{
			"path": ID_FREE_FLIGHT,
			"name": I18nScript.t(NAME_FREE_FLIGHT),
			"creator": AUTHOR_ID,
			"author_id": AUTHOR_ID,
			"content_sha": CODE_FREE_FLIGHT,
			"map_type": "free_flight",
			"count": _build_free_flight_objects().size(),
			"created": 0,
			"description": I18nScript.t("Flat world, 240×240 m desert proving ground: 10-gate course, 3 dive towers, slalom, and freestyle park."),
			"builtin": true,
		},
	]


static func build_map(id: String, base_dict_factory: Callable) -> Dictionary:
	var clean_id: String = id.strip_edges()
	if clean_id == ID_FOOTBALL:
		var d: Dictionary = base_dict_factory.call(NAME_FOOTBALL, AUTHOR_ID, "football", "open")
		d["description"] = I18nScript.t("Open cyber-stadium in a flat world with multi-level obstacles up to the ceiling, steel trusses, and neon markings.")
		d["objects"] = _build_football_objects()
		d["builtin"] = true
		d["author_id"] = AUTHOR_ID
		d["_author_id"] = AUTHOR_ID
		d["content_sha"] = CODE_FOOTBALL
		d["_content_sha"] = CODE_FOOTBALL
		d["arena_size"] = [60.0, 24.0, 96.0]
		d["arena_themes"] = {
			"floor": {"type": "theme", "id": "cyber_blue", "anti_pattern": false},
		}
		d["open_env"] = {
			"sun_elevation": 11.0,
			"sun_azimuth": 145.0,
			"clouds_enabled": true,
			"clouds_moving": true,
			"clouds_density": 0.30,
			"clouds_seed": 94,
		}
		d["bounds"] = {
			"enabled": true,
			"shape": "box",
			"pos": [0.0, 10.0, 0.0],
			"size": [62.0, 28.0, 98.0],
			"rot": [0.0, 0.0, 0.0],
			"ceiling": true,
			"fade_dist": 14.0,
			"duel_zone_mode": "wall",
			"shrink_r0": 45.0,
			"shrink_r_min": 0.0,
		}
		d["goals"] = {
			"blue": {"pos": [0.0, 10.0, -44.0], "yaw": 180.0},
			"orange": {"pos": [0.0, 10.0, 44.0], "yaw": 0.0},
		}
		return d

	if clean_id == ID_DUEL:
		var d: Dictionary = base_dict_factory.call(NAME_DUEL, AUTHOR_ID, "duel", "open")
		d["description"] = I18nScript.t("Round industrial reactor arena (r=46→7 m): 4 housings with fly-through tunnels, catwalks, energy ring, and 4 role doors.")
		d["objects"] = _build_duel_objects()
		d["builtin"] = true
		d["author_id"] = AUTHOR_ID
		d["_author_id"] = AUTHOR_ID
		d["content_sha"] = CODE_DUEL
		d["_content_sha"] = CODE_DUEL
		d["arena_themes"] = {
			"floor": {"type": "theme", "id": "industrial", "anti_pattern": true},
		}
		d["open_env"] = {
			"sun_elevation": 12.0,
			"sun_azimuth": 225.0,
			"clouds_enabled": true,
			"clouds_moving": true,
			"clouds_density": 0.45,
			"clouds_seed": 42,
		}
		d["bounds"] = {
			"enabled": true,
			"shape": "cylinder",
			"pos": [0.0, 14.0, 0.0],
			"size": [92.0, 36.0, 92.0],
			"rot": [0.0, 0.0, 0.0],
			"ceiling": true,
			"fade_dist": 16.0,
			"duel_zone_mode": "shrink",
			"shrink_r0": 46.0,
			"shrink_r_min": 7.0,
		}
		return d

	if clean_id == ID_FREEZE:
		var d: Dictionary = base_dict_factory.call(NAME_FREEZE, AUTHOR_ID, "freeze", "open")
		d["description"] = I18nScript.t("Arctic research base 4v4: team platforms, central ice ring on A-frames, 4 modules, and arched flanks.")
		d["objects"] = _build_freeze_objects()
		d["builtin"] = true
		d["author_id"] = AUTHOR_ID
		d["_author_id"] = AUTHOR_ID
		d["content_sha"] = CODE_FREEZE
		d["_content_sha"] = CODE_FREEZE
		d["arena_themes"] = {
			"floor": {"type": "theme", "id": "arctic", "anti_pattern": true},
		}
		d["open_env"] = {
			"sun_elevation": 32.0,
			"sun_azimuth": 110.0,
			"clouds_enabled": true,
			"clouds_moving": true,
			"clouds_density": 0.50,
			"clouds_seed": 17,
		}
		d["bounds"] = {
			"enabled": true,
			"shape": "box",
			"pos": [0.0, 13.0, 0.0],
			"size": [84.0, 34.0, 112.0],
			"rot": [0.0, 0.0, 0.0],
			"ceiling": true,
			"fade_dist": 18.0,
			"duel_zone_mode": "wall",
			"shrink_r0": 50.0,
			"shrink_r_min": 0.0,
		}
		return d

	if clean_id == ID_FREE_FLIGHT:
		var d: Dictionary = base_dict_factory.call(NAME_FREE_FLIGHT, AUTHOR_ID, "free_flight", "open")
		d["description"] = I18nScript.t("Sunny desert FPV proving ground 240×240 m: 10-gate oval course, 3 truss dive towers, slalom, and freestyle park.")
		d["objects"] = _build_free_flight_objects()
		d["builtin"] = true
		d["author_id"] = AUTHOR_ID
		d["_author_id"] = AUTHOR_ID
		d["content_sha"] = CODE_FREE_FLIGHT
		d["_content_sha"] = CODE_FREE_FLIGHT
		d["arena_themes"] = {
			"floor": {"type": "theme", "id": "desert", "anti_pattern": true},
		}
		d["open_env"] = {
			"sun_elevation": 42.0,
			"sun_azimuth": 160.0,
			"clouds_enabled": true,
			"clouds_moving": true,
			"clouds_density": 0.35,
			"clouds_seed": 77,
		}
		d["bounds"] = {
			"enabled": true,
			"shape": "box",
			"pos": [0.0, 58.0, 0.0],
			"size": [240.0, 124.0, 240.0],
			"rot": [0.0, 0.0, 0.0],
			"ceiling": true,
			"fade_dist": 30.0,
			"duel_zone_mode": "wall",
			"shrink_r0": 100.0,
			"shrink_r_min": 0.0,
		}
		return d

	return {}


static func _mk(
	t: String,
	p: Vector3,
	s: Vector3,
	col: Array = [0.68, 0.72, 0.77, 1.0],
	rot: Vector3 = Vector3.ZERO,
	glow: float = 0.0,
	glass: bool = false
) -> Dictionary:
	var d: Dictionary = {
		"type": t,
		"pos": [p.x, p.y, p.z],
		"rot": [rot.x, rot.y, rot.z],
		"scale": [s.x, s.y, s.z],
		"color": col,
	}
	if glow > 0.0:
		d["glow"] = glow
	if glass:
		d["glass"] = true
	return d


static func _box(
	out: Array,
	pos: Vector3,
	full_size: Vector3,
	col: Array,
	rot: Vector3 = Vector3.ZERO,
	glow: float = 0.0,
	glass: bool = false
) -> void:
	out.append(_mk("block", pos, full_size * 0.5, col, rot, glow, glass))


static func _truss_beam_x(
	out: Array,
	y: float,
	z: float,
	half_len_x: float,
	col: Array,
	trim_col: Array
) -> void:
	var full_len: float = half_len_x * 2.0
	_box(out, Vector3(0.0, y + 0.55, z), Vector3(full_len, 0.34, 0.42), col)
	_box(out, Vector3(0.0, y - 0.55, z), Vector3(full_len, 0.34, 0.42), col)
	for px in [-22.5, -7.5, 7.5, 22.5]:
		if absf(px) < half_len_x - 1.0:
			_box(out, Vector3(px, y, z), Vector3(0.30, 0.80, 0.36), trim_col)


static func _truss_beam_z(
	out: Array,
	x: float,
	y: float,
	half_len_z: float,
	col: Array,
	trim_col: Array
) -> void:
	var full_len: float = half_len_z * 2.0
	_box(out, Vector3(x, y + 0.55, 0.0), Vector3(0.42, 0.34, full_len), col)
	_box(out, Vector3(x, y - 0.55, 0.0), Vector3(0.42, 0.34, full_len), col)
	for pz in [-35.0, -24.0, -12.0, 0.0, 12.0, 24.0, 35.0]:
		if absf(pz) < half_len_z - 1.0:
			_box(out, Vector3(x, y, pz), Vector3(0.36, 0.80, 0.30), trim_col)


static func _hex_gate(
	out: Array,
	center: Vector3,
	radius: float,
	yaw_deg: float,
	frame_col: Array,
	neon_col: Array,
	hang_top_y: float
) -> void:
	var rot_basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var outer_r: float = radius + 0.18
	var inner_r: float = radius - 0.14
	var outer_len: float = 2.0 * outer_r * tan(PI / 6.0) + 0.34
	var inner_len: float = 2.0 * inner_r * tan(PI / 6.0) + 0.16
	for i in range(6):
		var deg: float = float(i) * 60.0 + 30.0
		var a: float = deg_to_rad(deg)
		var dir_xy := Vector3(cos(a), sin(a), 0.0)
		var rot_euler := Vector3(0.0, yaw_deg, float(i) * 60.0 + 120.0)
		var p_outer: Vector3 = center + rot_basis * (dir_xy * outer_r)
		var p_inner: Vector3 = center + rot_basis * (dir_xy * inner_r)
		_box(out, p_outer, Vector3(outer_len, 0.42, 0.55), frame_col, rot_euler)
		_box(out, p_inner, Vector3(inner_len, 0.22, 0.62), neon_col, rot_euler, 14.0)
	for sx in [-1.0, 1.0]:
		var attach_local := Vector3(sx * radius * 0.55, radius + 0.20, 0.0)
		var attach_world: Vector3 = center + rot_basis * attach_local
		var hang_h: float = maxf(0.4, hang_top_y - attach_world.y)
		out.append(_mk("stick", Vector3(attach_world.x, attach_world.y + hang_h * 0.5, attach_world.z), Vector3(1.4, hang_h / 4.0, 1.4), frame_col))


static func _double_gate(
	out: Array,
	center_x: float,
	center_z: float,
	yaw_deg: float,
	frame_col: Array,
	neon_col: Array
) -> void:
	var rot_basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var rot_euler := Vector3(0.0, yaw_deg, 0.0)
	var base := Vector3(center_x, 0.0, center_z)
	# Внешний корпус двухъярусной рамки-восьмёрки (просвет 5.4 × 5.0 в каждом окне)
	for sx in [-1.0, 1.0]:
		_box(out, base + rot_basis * Vector3(3.125 * sx, 6.7, 0.0), Vector3(0.85, 13.4, 0.90), frame_col, rot_euler)
	_box(out, base + rot_basis * Vector3(0.0, 0.6, 0.0), Vector3(7.1, 1.2, 0.90), frame_col, rot_euler)
	_box(out, base + rot_basis * Vector3(0.0, 6.8, 0.0), Vector3(7.1, 1.2, 0.90), frame_col, rot_euler)
	_box(out, base + rot_basis * Vector3(0.0, 12.9, 0.0), Vector3(7.1, 1.0, 0.90), frame_col, rot_euler)
	# Неоновые вставки по внутренним кромкам нижнего (Y=1.2..6.2) и верхнего (Y=7.4..12.4) окон
	for win_y in [[1.2, 6.2], [7.4, 12.4]]:
		var y0: float = float(win_y[0])
		var y1: float = float(win_y[1])
		var ym: float = (y0 + y1) * 0.5
		var wh: float = y1 - y0
		_box(out, base + rot_basis * Vector3(0.0, y0 + 0.09, 0.0), Vector3(5.4, 0.18, 0.96), neon_col, rot_euler, 14.0)
		_box(out, base + rot_basis * Vector3(0.0, y1 - 0.09, 0.0), Vector3(5.4, 0.18, 0.96), neon_col, rot_euler, 14.0)
		for sx in [-1.0, 1.0]:
			_box(out, base + rot_basis * Vector3(2.61 * sx, ym, 0.0), Vector3(0.18, wh, 0.96), neon_col, rot_euler, 14.0)


static func _frame(out: Array, c: Vector3, w: float, h: float, col: Array, rot_y: float = 0.0, thick: float = 0.38) -> void:
	var rad: float = deg_to_rad(rot_y)
	var right := Vector3(cos(rad), 0.0, -sin(rad))
	out.append(_mk("block", c + Vector3(0.0, h * 0.5 + thick, 0.0), Vector3((w + thick * 2.0) * 0.5, thick, thick), col, Vector3(0.0, rot_y, 0.0)))
	out.append(_mk("block", c - Vector3(0.0, h * 0.5 + thick, 0.0), Vector3((w + thick * 2.0) * 0.5, thick, thick), col, Vector3(0.0, rot_y, 0.0)))
	out.append(_mk("block", c + right * (w * 0.5 + thick), Vector3(thick, h * 0.5, thick), col, Vector3(0.0, rot_y, 0.0)))
	out.append(_mk("block", c - right * (w * 0.5 + thick), Vector3(thick, h * 0.5, thick), col, Vector3(0.0, rot_y, 0.0)))


static func _build_football_objects() -> Array:
	var out: Array = []
	var hull: Array = [0.10, 0.13, 0.19, 1.0]
	var steel: Array = [0.20, 0.25, 0.34, 1.0]
	var orange: Array = [1.0, 0.48, 0.10, 1.0]
	var blue: Array = [0.16, 0.72, 1.0, 1.0]
	var white_cyan: Array = [0.78, 0.92, 1.0, 1.0]
	var glass_blue: Array = [0.28, 0.68, 1.0, 0.16]
	var glass_orange: Array = [1.0, 0.56, 0.22, 0.16]

	# 1. Периметр арены 60 × 96 м со срезанными 45° углами, бортиками и стеклянным ограждением
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var half_col: Array = orange if sz > 0.0 else blue
			var half_glass: Array = glass_orange if sz > 0.0 else glass_blue
			# Боковые отбойные бортики (половины поля Z=0..±41) + неон + стекло до Y=15.5 м
			_box(out, Vector3(30.0 * sx, 1.2, 20.5 * sz), Vector3(1.4, 2.4, 41.0), hull)
			_box(out, Vector3(29.85 * sx, 2.48, 20.5 * sz), Vector3(1.5, 0.18, 41.0), half_col, Vector3.ZERO, 12.0)
			_box(out, Vector3(30.0 * sx, 8.95, 20.5 * sz), Vector3(0.22, 13.1, 41.0), half_glass, Vector3.ZERO, 0.0, true)
			_box(out, Vector3(30.0 * sx, 15.55, 20.5 * sz), Vector3(0.26, 0.14, 41.0), half_col, Vector3.ZERO, 9.0)

			# Скошенные 45° угловые отбойники и стеклянные углы
			var ang_y: float = 45.0 * sx * sz
			var rot_c := Vector3(0.0, ang_y, 0.0)
			_box(out, Vector3(26.5 * sx, 1.2, 44.5 * sz), Vector3(9.9, 2.4, 1.4), hull, rot_c)
			_box(out, Vector3(26.5 * sx, 2.48, 44.5 * sz), Vector3(9.9, 0.18, 1.5), half_col, rot_c, 12.0)
			_box(out, Vector3(26.5 * sx, 8.95, 44.5 * sz), Vector3(9.9, 13.1, 0.22), half_glass, rot_c, 0.0, true)
			_box(out, Vector3(26.5 * sx, 15.55, 44.5 * sz), Vector3(9.9, 0.14, 0.26), half_col, rot_c, 9.0)

			# Угловые светящиеся пилоны-маяки (Z=±41 на стыке с углом и X=±23 на торце)
			_box(out, Vector3(29.9 * sx, 7.9, 41.0 * sz), Vector3(0.95, 15.8, 0.95), hull)
			_box(out, Vector3(29.35 * sx, 7.9, 41.0 * sz), Vector3(0.22, 14.6, 0.34), half_col, Vector3.ZERO, 14.0)
			_box(out, Vector3(23.0 * sx, 7.9, 47.9 * sz), Vector3(0.95, 15.8, 0.95), hull)
			_box(out, Vector3(23.0 * sx, 7.9, 47.35 * sz), Vector3(0.34, 14.6, 0.22), half_col, Vector3.ZERO, 14.0)

	# Торцевые борты и стеклянные стены по бокам от ворот (чистый проём |X| < 4.6 для keep-out зоны ворот)
	for sz in [-1.0, 1.0]:
		var end_col: Array = orange if sz > 0.0 else blue
		var end_glass: Array = glass_orange if sz > 0.0 else glass_blue
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(13.8 * sx, 1.2, 48.0 * sz), Vector3(18.4, 2.4, 1.4), hull)
			_box(out, Vector3(13.8 * sx, 2.48, 47.85 * sz), Vector3(18.4, 0.18, 1.5), end_col, Vector3.ZERO, 12.0)
			_box(out, Vector3(13.8 * sx, 8.95, 48.0 * sz), Vector3(18.4, 13.1, 0.22), end_glass, Vector3.ZERO, 0.0, true)
			_box(out, Vector3(13.8 * sx, 15.55, 48.0 * sz), Vector3(18.4, 0.14, 0.26), end_col, Vector3.ZERO, 9.0)

		# Декоративная нижняя ниша/подиум с сеткой под воротами (Y=0..4.2, далеко ниже ворот на Y=10.0)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(4.8 * sx, 2.1, 46.5 * sz), Vector3(0.65, 4.2, 2.2), hull)
			_box(out, Vector3(4.42 * sx, 2.1, 45.45 * sz), Vector3(0.18, 4.0, 0.22), end_col, Vector3.ZERO, 14.0)
		_box(out, Vector3(0.0, 4.0, 46.5 * sz), Vector3(10.2, 0.55, 2.2), hull)
		_box(out, Vector3(0.0, 3.72, 45.45 * sz), Vector3(9.0, 0.20, 0.22), end_col, Vector3.ZERO, 14.0)
		_box(out, Vector3(0.0, 2.0, 47.25 * sz), Vector3(8.8, 3.4, 0.16), end_glass, Vector3.ZERO, 0.0, true)

	# 2. Верхний каркас стальных ферм (Y = 19.6..20.8) и вертикальные опоры (защита от перелёта сверху)
	for pz in [-44.0, -18.0, 18.0, 44.0]:
		_truss_beam_x(out, 20.2, pz, 30.0, steel, hull)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(29.5 * sx, 10.4, pz), Vector3(1.1, 20.8, 1.1), hull)
	_truss_beam_x(out, 20.2, 0.0, 30.0, steel, hull)

	for sx in [-1.0, 1.0]:
		_truss_beam_z(out, 10.0 * sx, 20.2, 44.0, steel, hull)
		# Опоры продольных ферм на торцах (стоят далеко сбоку от ворот и спавн-полок)
		for sz in [-1.0, 1.0]:
			_box(out, Vector3(10.0 * sx, 10.4, 44.0 * sz), Vector3(1.05, 20.8, 1.05), hull)

		# Центральные наклонные А-арки на Z=0 по бокам от центрального круга
		_box(out, Vector3(16.5 * sx, 4.25, 0.0), Vector3(1.1, 8.5, 1.3), hull)
		_box(out, Vector3(15.9 * sx, 4.25, 0.0), Vector3(0.18, 7.6, 0.30), white_cyan, Vector3.ZERO, 12.0)
		var slope_rot := Vector3(0.0, 0.0, 29.9 * sx)
		_box(out, Vector3(13.25 * sx, 14.15, 0.0), Vector3(1.1, 13.05, 1.3), hull, slope_rot)
		_box(out, Vector3(12.68 * sx, 13.85, 0.0), Vector3(0.18, 12.1, 0.30), white_cyan, slope_rot, 12.0)

	# 3. Центральное верхнее неоновое кольцо (нижний край Y=11.2 — выше спавна мяча Y=7.5)
	out.append(_mk("ring", Vector3(0.0, 15.2, 0.0), Vector3(2.0, 1.0, 2.0), white_cyan, Vector3(90.0, 0.0, 0.0), 14.0))
	for sx in [-1.0, 1.0]:
		out.append(_mk("stick", Vector3(1.6 * sx, 19.1, 0.0), Vector3(1.4, 0.55, 1.4), steel))

	# 4. Четыре двухъярусные пролётные рамки-«восьмёрки»
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var gc: Array = orange if sz > 0.0 else blue
			_double_gate(out, 14.8 * sx, 20.0 * sz, 0.0, hull, gc)

	# 5. Восемь подвесных неоновых шестиугольников на тросах
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hc: Array = orange if sz > 0.0 else blue
			_hex_gate(out, Vector3(21.5 * sx, 11.5, 18.0 * sz), 2.6, 0.0, hull, hc, 20.0)
			_hex_gate(out, Vector3(22.5 * sx, 10.2, 7.5 * sz), 2.4, 75.0 * sx * sz, hull, hc, 20.0)

	# 6. Наземные тактические препятствия: пилоны, слалом, конусы, щиты-дефлекторы
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var oc: Array = orange if sz > 0.0 else blue
			# Парные высокие пилоны-блокираторы перед штрафной (H=7.2 м)
			_box(out, Vector3(8.8 * sx, 3.6, 26.5 * sz), Vector3(1.35, 7.2, 1.35), hull)
			_box(out, Vector3(8.8 * sx, 3.8, 25.78 * sz), Vector3(0.32, 6.2, 0.16), oc, Vector3.ZERO, 14.0)
			_box(out, Vector3(8.8 * sx, 3.8, 27.22 * sz), Vector3(0.32, 6.2, 0.16), oc, Vector3.ZERO, 14.0)

			# Фланговый слалом (3 средних пилона H=4.6 м)
			var slalom_pts: Array = [
				[17.5, 29.0],
				[21.5, 31.0],
				[25.5, 33.0],
			]
			for sp in slalom_pts:
				var spx: float = float(sp[0]) * sx
				var spz: float = float(sp[1]) * sz
				_box(out, Vector3(spx, 2.3, spz), Vector3(0.95, 4.6, 0.95), hull)
				_box(out, Vector3(spx, 2.4, spz - 0.52 * sz), Vector3(0.24, 3.8, 0.14), oc, Vector3.ZERO, 12.0)

			# Усечённые конусы-тумбы вдоль центральных флангов (H=2.4 м)
			for kz in [4.5, 9.5, 14.5]:
				out.append(_mk("frustum", Vector3(25.5 * sx, 1.2, kz * sz), Vector3(0.95, 1.2, 0.95), steel))

			# Наклонные щиты-дефлекторы
			var defl_rot := Vector3(18.0 * sz, 0.0, 0.0)
			_box(out, Vector3(14.5 * sx, 2.0, 33.5 * sz), Vector3(1.8, 4.2, 0.35), hull, defl_rot)
			_box(out, Vector3(14.5 * sx, 2.0, 33.28 * sz), Vector3(1.4, 3.6, 0.12), oc, defl_rot, 10.0)
			_box(out, Vector3(24.0 * sx, 2.0, 13.5 * sz), Vector3(1.8, 4.2, 0.35), hull, defl_rot)
			_box(out, Vector3(24.0 * sx, 2.0, 13.28 * sz), Vector3(1.4, 3.6, 0.12), oc, defl_rot, 10.0)

	# 7. Неоновая разметка пола (Y = 0.02, толщина 0.04 м)
	_box(out, Vector3(0.0, 0.02, 0.0), Vector3(56.0, 0.04, 0.24), white_cyan, Vector3.ZERO, 9.0)
	var ring_segs: int = 12
	var circle_r: float = 8.5
	var seg_len: float = (TAU * circle_r) / float(ring_segs) + 0.10
	for ci in range(ring_segs):
		var c_ang: float = (float(ci) + 0.5) * (TAU / float(ring_segs))
		var cp := Vector3(cos(c_ang) * circle_r, 0.02, sin(c_ang) * circle_r)
		var c_col: Array = orange if sin(c_ang) >= 0.0 else blue
		_box(out, cp, Vector3(0.24, 0.04, seg_len), c_col, Vector3(0.0, -rad_to_deg(c_ang), 0.0), 9.0)

	for sz in [-1.0, 1.0]:
		var pc: Array = orange if sz > 0.0 else blue
		_box(out, Vector3(0.0, 0.02, 32.0 * sz), Vector3(26.0, 0.04, 0.24), pc, Vector3.ZERO, 9.0)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(13.0 * sx, 0.02, 39.0 * sz), Vector3(0.24, 0.04, 14.0), pc, Vector3.ZERO, 9.0)

	return out


static func _duel_tunnel_block(
	out: Array,
	center_xz: Vector3,
	yaw_deg: float,
	width: float,
	depth: float,
	tunnel_w: float,
	tunnel_h: float,
	upper_h: float,
	concrete_col: Array,
	steel_col: Array
) -> void:
	var rot_basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var rot_euler := Vector3(0.0, yaw_deg, 0.0)
	var side_w: float = maxf(1.2, (width - tunnel_w) * 0.5)
	var side_x: float = tunnel_w * 0.5 + side_w * 0.5
	var base_h: float = tunnel_h + upper_h
	for sx in [-1.0, 1.0]:
		_box(out, center_xz + rot_basis * Vector3(side_x * sx, base_h * 0.5, 0.0), Vector3(side_w, base_h, depth), concrete_col, rot_euler)
		_box(out, center_xz + rot_basis * Vector3((side_x + side_w * 0.5 + 0.35) * sx, tunnel_h * 0.45, 0.0), Vector3(0.75, tunnel_h * 0.9, depth * 0.72), steel_col, rot_euler)
	_box(out, center_xz + rot_basis * Vector3(0.0, tunnel_h + upper_h * 0.5, 0.0), Vector3(tunnel_w, upper_h, depth), concrete_col, rot_euler)
	_box(out, center_xz + rot_basis * Vector3(0.0, base_h + 0.25, 0.0), Vector3(width + 0.4, 0.5, depth + 0.4), steel_col, rot_euler)


static func _duel_role_arch(
	out: Array,
	pos: Vector3,
	yaw_deg: float,
	door_type: String,
	door_col: Array,
	steel_col: Array,
	concrete_col: Array
) -> void:
	var rot_basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var rot_euler := Vector3(0.0, yaw_deg, 0.0)
	var base := Vector3(pos.x, 0.0, pos.z)
	out.append(_mk(door_type, pos, Vector3(2.1, 1.75, 1.4), door_col, rot_euler))
	# Стальная портальная арка вокруг проёма 8.4 × 7.0 м
	for sx in [-1.0, 1.0]:
		_box(out, base + rot_basis * Vector3(4.65 * sx, 4.1, 0.0), Vector3(0.95, 8.2, 1.8), steel_col, rot_euler)
		_box(out, base + rot_basis * Vector3(5.6 * sx, 2.7, 0.0), Vector3(1.1, 5.4, 2.2), concrete_col, rot_euler)
	_box(out, base + rot_basis * Vector3(0.0, 7.85, 0.0), Vector3(10.2, 1.3, 1.8), steel_col, rot_euler)
	_box(out, base + rot_basis * Vector3(0.0, 7.55, 0.0), Vector3(4.2, 0.28, 1.92), door_col, rot_euler, 14.0)


static func _build_duel_objects() -> Array:
	var out: Array = []
	var concrete: Array = [0.46, 0.47, 0.49, 1.0]
	var concrete_dark: Array = [0.30, 0.32, 0.35, 1.0]
	var dark_steel: Array = [0.16, 0.18, 0.22, 1.0]
	var hazard: Array = [1.0, 0.50, 0.10, 1.0]
	var cobalt: Array = [0.16, 0.66, 0.98, 1.0]
	var perimeter_glow: Array = [0.38, 0.72, 0.96, 1.0]

	# 1. Спавны напротив друг друга и стартовые щиты-укрытия (Ракурс 2)
	out.append(_mk("duel_spawn_1", Vector3(0.0, 3.2, 35.0), Vector3.ONE, hazard, Vector3(0.0, 0.0, 0.0)))
	out.append(_mk("duel_spawn_2", Vector3(0.0, 3.2, -35.0), Vector3.ONE, cobalt, Vector3(0.0, 180.0, 0.0)))
	for sz in [-1.0, 1.0]:
		var side_c: Array = hazard if sz > 0.0 else cobalt
		_box(out, Vector3(0.0, 1.6, 29.5 * sz), Vector3(9.6, 3.2, 1.2), dark_steel)
		_box(out, Vector3(0.0, 3.28, 29.5 * sz), Vector3(9.8, 0.20, 1.28), side_c, Vector3.ZERO, 10.0)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(2.8 * sx, 1.7, 30.2 * sz), Vector3(0.75, 3.3, 1.1), concrete_dark, Vector3(14.0 * sz, 0.0, 0.0))

	# 2. Центральное ядро (r <= 7 м свободно по высоте Y=0.3..8.5 м для финала сужения, Ракурсы 1-3)
	out.append(_mk("hexcol", Vector3(0.0, 0.12, 0.0), Vector3(6.8, 0.12, 6.8), dark_steel))
	var c_segs: int = 12
	var c_rad: float = 7.2
	var c_len: float = (TAU * c_rad) / float(c_segs) + 0.08
	for ci in range(c_segs):
		var c_ang: float = (float(ci) + 0.5) * (TAU / float(c_segs))
		_box(out, Vector3(cos(c_ang) * c_rad, 0.02, sin(c_ang) * c_rad), Vector3(0.22, 0.04, c_len), hazard, Vector3(0.0, -rad_to_deg(c_ang), 0.0), 9.0)

	# Парящее центральное индустриальное энергокольцо над центром (разнесены по Y без Z-fighting)
	out.append(_mk("ring", Vector3(0.0, 10.95, 0.0), Vector3(3.15, 1.0, 3.15), dark_steel))
	out.append(_mk("ring", Vector3(0.0, 10.25, 0.0), Vector3(2.90, 1.0, 2.90), hazard, Vector3.ZERO, 16.0))
	out.append(_mk("ring", Vector3(0.0, 14.2, 0.0), Vector3(1.65, 1.0, 1.65), hazard, Vector3.ZERO, 14.0))
	for bi in range(8):
		var b_ang: float = TAU * float(bi) / 8.0
		_box(out, Vector3(cos(b_ang) * 5.4, 10.6, sin(b_ang) * 5.4), Vector3(0.55, 1.15, 0.85), dark_steel, Vector3(0.0, -rad_to_deg(b_ang) + 90.0, 0.0))
	for ti in range(4):
		var t_ang: float = TAU * (float(ti) + 0.5) / 4.0
		out.append(_mk("stick", Vector3(cos(t_ang) * 2.9, 18.6, sin(t_ang) * 2.9), Vector3(1.5, 2.1, 1.5), dark_steel))

	# 6 стройных бетонных колонн по внешнему краю центральной чаши (r = 10.8 м, вне r <= 7 м)
	for ki in range(6):
		var k_ang: float = deg_to_rad(float(ki) * 60.0 + 30.0)
		_box(out, Vector3(cos(k_ang) * 10.8, 3.8, sin(k_ang) * 10.8), Vector3(1.25, 7.6, 1.25), concrete)

	# 3. Четыре разноуровневых бетонных корпуса-реактора со сквозными туннелями к центру (Ракурсы 1 и 2)
	# Корпус 1 (-19, -18): высокая башня с дымовыми трубами и краном
	var y_c1: float = rad_to_deg(atan2(-19.0, -18.0))
	_duel_tunnel_block(out, Vector3(-19.0, 0.0, -18.0), y_c1, 13.0, 13.0, 5.6, 5.0, 6.5, concrete, dark_steel)
	_box(out, Vector3(-20.5, 16.0, -19.5), Vector3(7.2, 9.0, 7.2), concrete, Vector3(0.0, y_c1, 0.0))
	_box(out, Vector3(-20.5, 20.8, -19.5), Vector3(7.6, 0.6, 7.6), dark_steel, Vector3(0.0, y_c1, 0.0))
	out.append(_mk("column", Vector3(-21.8, 22.8, -18.0), Vector3(1.1, 1.1, 1.1), dark_steel))
	out.append(_mk("column", Vector3(-19.5, 23.2, -20.8), Vector3(1.0, 1.3, 1.0), dark_steel))
	_box(out, Vector3(-12.5, 16.8, -11.8), Vector3(1.1, 1.1, 12.5), dark_steel, Vector3(-12.0, y_c1, 0.0))

	# Корпус 2 (+19, -18): бункер с наклонными контрфорсами и краном
	var y_c2: float = rad_to_deg(atan2(19.0, -18.0))
	_duel_tunnel_block(out, Vector3(19.0, 0.0, -18.0), y_c2, 14.0, 13.0, 5.6, 5.0, 6.2, concrete, dark_steel)
	_box(out, Vector3(19.8, 13.0, -18.8), Vector3(8.5, 3.6, 7.5), concrete_dark, Vector3(0.0, y_c2, 0.0))
	_box(out, Vector3(12.5, 15.2, -11.8), Vector3(1.0, 1.0, 12.0), dark_steel, Vector3(-12.0, y_c2, 0.0))

	# Корпус 3 (-19, +18): ступенчатый цех
	var y_c3: float = rad_to_deg(atan2(-19.0, 18.0))
	_duel_tunnel_block(out, Vector3(-19.0, 0.0, 18.0), y_c3, 13.0, 12.0, 5.6, 5.0, 4.6, concrete, dark_steel)
	_box(out, Vector3(-19.8, 11.4, 18.8), Vector3(7.4, 3.6, 6.5), concrete_dark, Vector3(0.0, y_c3, 0.0))

	# Корпус 4 (+19, +18): командный пункт с обзорной рубкой
	var y_c4: float = rad_to_deg(atan2(19.0, 18.0))
	_duel_tunnel_block(out, Vector3(19.0, 0.0, 18.0), y_c4, 13.0, 12.0, 5.6, 5.0, 3.8, concrete, dark_steel)
	_box(out, Vector3(19.5, 10.5, 18.5), Vector3(7.0, 3.4, 6.2), concrete_dark, Vector3(0.0, y_c4, 0.0))
	_box(out, Vector3(19.5, 12.4, 18.5), Vector3(7.6, 0.45, 6.8), dark_steel, Vector3(0.0, y_c4, 0.0))

	# 4. Подвесные стальные эстакады-мостки (Y = 7.4 м) и перекрестные верхние фермы (Y = 23.0 м)
	for sz in [-1.0, 1.0]:
		_box(out, Vector3(0.0, 7.4, 18.0 * sz), Vector3(25.0, 0.65, 2.8), dark_steel)
		_box(out, Vector3(0.0, 8.1, 16.75 * sz), Vector3(25.0, 0.55, 0.20), concrete_dark)
		_box(out, Vector3(0.0, 8.1, 19.25 * sz), Vector3(25.0, 0.55, 0.20), concrete_dark)
		for px in [-6.5, 6.5]:
			_box(out, Vector3(px, 3.6, 18.0 * sz), Vector3(0.7, 7.2, 0.7), dark_steel)
	for sx in [-1.0, 1.0]:
		_box(out, Vector3(19.0 * sx, 7.4, 0.0), Vector3(2.8, 0.65, 24.0), dark_steel)
		_box(out, Vector3(17.75 * sx, 8.1, 0.0), Vector3(0.20, 0.55, 24.0), concrete_dark)
		_box(out, Vector3(20.25 * sx, 8.1, 0.0), Vector3(0.20, 0.55, 24.0), concrete_dark)
		for pz in [-6.0, 6.0]:
			_box(out, Vector3(19.0 * sx, 3.6, pz), Vector3(0.7, 7.2, 0.7), dark_steel)

	# Перекрестные верхние фермы над реактором (Y = 23.0 м)
	for diag_yaw in [45.0, -45.0]:
		var d_rot := Vector3(0.0, diag_yaw, 0.0)
		_box(out, Vector3(0.0, 23.45, 0.0), Vector3(0.65, 0.32, 68.0), dark_steel, d_rot)
		_box(out, Vector3(0.0, 22.55, 0.0), Vector3(0.65, 0.32, 68.0), dark_steel, d_rot)
	_box(out, Vector3(0.0, 22.9, 0.0), Vector3(2.2, 1.2, 2.2), dark_steel)

	# 5. Внешнее кольцо: 4 ролевые двери в стальных арках (r = 39.5 м) и круговой периметр (r = 43.0 м)
	var door_defs: Array = [
		[-1.0, -1.0, "duel_role_door_orange_sq", hazard],
		[-1.0, 1.0, "duel_role_door_orange_sq", hazard],
		[1.0, -1.0, "duel_role_door_blue_sq", cobalt],
		[1.0, 1.0, "duel_role_door_blue_sq", cobalt],
	]
	for dd in door_defs:
		var sx: float = float(dd[0])
		var sz: float = float(dd[1])
		var dt: String = str(dd[2])
		var dc: Array = dd[3]
		var px: float = sx * 39.5 * 0.70710678
		var pz: float = sz * 39.5 * 0.70710678
		var dyaw: float = rad_to_deg(atan2(px, pz))
		_duel_role_arch(out, Vector3(px, 3.7, pz), dyaw, dt, dc, dark_steel, concrete)

	# 16-сегментный низкий круговой борт (r = 43.0 м) со светящейся кромкой купола
	var rim_segs: int = 16
	var rim_r: float = 43.0
	var rim_w: float = (TAU * rim_r) / float(rim_segs) + 0.35
	for ri in range(rim_segs):
		var r_ang: float = (float(ri) + 0.5) * (TAU / float(rim_segs))
		var rx: float = cos(r_ang) * rim_r
		var rz: float = sin(r_ang) * rim_r
		var r_yaw: float = rad_to_deg(atan2(rx, rz))
		_box(out, Vector3(rx, 1.2, rz), Vector3(rim_w, 2.4, 1.1), concrete_dark, Vector3(0.0, r_yaw, 0.0))
		_box(out, Vector3(rx, 2.48, rz), Vector3(rim_w, 0.16, 1.18), perimeter_glow, Vector3(0.0, r_yaw, 0.0), 8.0)

	# 12 тонких стальных башен-мачт по периметру (r = 43.5 м)
	for mi in range(12):
		var m_ang: float = TAU * float(mi) / 12.0
		var mx: float = cos(m_ang) * 43.5
		var mz: float = sin(m_ang) * 43.5
		var mc: Array = hazard if mx < 0.0 else cobalt
		_box(out, Vector3(mx, 6.25, mz), Vector3(0.75, 12.5, 0.75), dark_steel)
		_box(out, Vector3(mx, 12.75, mz), Vector3(0.95, 0.45, 0.95), mc, Vector3.ZERO, 12.0)

	return out


static func _freeze_flank_arch(
	out: Array,
	pos_x: float,
	pos_z: float,
	frame_col: Array,
	neon_col: Array
) -> void:
	for sx in [-1.0, 1.0]:
		_box(out, Vector3(pos_x + 4.15 * sx, 3.8, pos_z), Vector3(0.80, 7.6, 1.10), frame_col)
		_box(out, Vector3(pos_x + 3.66 * sx, 3.6, pos_z), Vector3(0.18, 7.2, 1.18), neon_col, Vector3.ZERO, 12.0)
	_box(out, Vector3(pos_x, 7.6, pos_z), Vector3(9.1, 0.80, 1.10), frame_col)
	_box(out, Vector3(pos_x, 7.11, pos_z), Vector3(7.5, 0.18, 1.18), neon_col, Vector3.ZERO, 12.0)


static func _freeze_shelter_module(
	out: Array,
	cx: float,
	cz: float,
	yaw_deg: float,
	slate_col: Array,
	slate_dark_col: Array,
	frost_col: Array,
	accent_col: Array
) -> void:
	var rot_basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var rot_euler := Vector3(0.0, yaw_deg, 0.0)
	var base := Vector3(cx, 0.0, cz)
	# Основной тёмно-сланцевый корпус 9.0 × 3.4 × 7.5 м
	_box(out, base + rot_basis * Vector3(0.0, 1.7, 0.0), Vector3(9.0, 3.4, 7.5), slate_col, rot_euler)
	# Верхняя надстройка и панель на крыше
	_box(out, base + rot_basis * Vector3(0.0, 4.15, 0.0), Vector3(6.0, 1.5, 4.8), slate_col, rot_euler)
	_box(out, base + rot_basis * Vector3(0.0, 4.98, 0.2), Vector3(4.2, 0.18, 2.8), slate_dark_col, Vector3(12.0, yaw_deg, 0.0))
	# Светлая кромка и антенна
	_box(out, base + rot_basis * Vector3(0.0, 3.45, 0.0), Vector3(9.2, 0.20, 7.7), frost_col, rot_euler)
	_box(out, base + rot_basis * Vector3(2.4, 5.6, -1.5), Vector3(0.16, 1.6, 0.16), frost_col, rot_euler)
	_box(out, base + rot_basis * Vector3(2.4, 6.45, -1.5), Vector3(0.28, 0.22, 0.28), accent_col, rot_euler, 12.0)


static func _build_freeze_objects() -> Array:
	var out: Array = []
	var slate: Array = [0.20, 0.25, 0.32, 1.0]
	var slate_dark: Array = [0.13, 0.16, 0.21, 1.0]
	var frost: Array = [0.86, 0.91, 0.97, 1.0]
	var ice_blue: Array = [0.18, 0.76, 1.0, 1.0]
	var team_orange: Array = [1.0, 0.54, 0.14, 1.0]
	var ice_glass: Array = [0.68, 0.88, 1.0, 0.22]

	# 1. Командные базы 4v4 на торцах (Z = ±44.0 м, чистый коридор вылета, Ракурсы 1 и 2)
	out.append(_mk("freeze_spawn_orange", Vector3(0.0, 0.18, 44.0), Vector3.ONE, team_orange, Vector3(0.0, 0.0, 0.0)))
	out.append(_mk("freeze_spawn_blue", Vector3(0.0, 0.18, -44.0), Vector3.ONE, ice_blue, Vector3(0.0, 180.0, 0.0)))

	for sz in [-1.0, 1.0]:
		var tc: Array = team_orange if sz > 0.0 else ice_blue
		# Боковые кромки площадки (оставляют |X| <= 9.8 м полностью свободными)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(10.5 * sx, 0.7, 44.0 * sz), Vector3(1.1, 1.4, 7.6), slate)
			_box(out, Vector3(10.5 * sx, 1.48, 44.0 * sz), Vector3(1.2, 0.16, 7.7), tc, Vector3.ZERO, 12.0)
			# Антенны-мачты по углам базы
			_box(out, Vector3(10.2 * sx, 3.75, 47.8 * sz), Vector3(0.28, 7.5, 0.28), slate)
			_box(out, Vector3(10.2 * sx, 7.65, 47.8 * sz), Vector3(0.42, 0.30, 0.42), tc, Vector3.ZERO, 14.0)
		# Задний цветной портал-козырёк строго позади спавна (Z = ±49.0 м)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(4.8 * sx, 2.1, 49.0 * sz), Vector3(0.8, 4.2, 1.0), tc)
		_box(out, Vector3(0.0, 4.0, 49.0 * sz), Vector3(10.4, 0.75, 1.0), tc)
		# Центральная взлётная дорожка от базы к площади спасения
		_box(out, Vector3(0.0, 0.02, 26.0 * sz), Vector3(12.0, 0.04, 24.0), frost)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(5.9 * sx, 0.05, 26.0 * sz), Vector3(0.24, 0.04, 24.0), tc, Vector3.ZERO, 8.0)

	# 2. Центральная «Площадь спасения» (открытый круг r <= 12 м, Ракурсы 1 и 2)
	var plaza_segs: int = 12
	var plaza_r: float = 12.5
	var plaza_len: float = (TAU * plaza_r) / float(plaza_segs) + 0.12
	for pi in range(plaza_segs):
		var p_ang: float = (float(pi) + 0.5) * (TAU / float(plaza_segs))
		_box(out, Vector3(cos(p_ang) * plaza_r, 0.02, sin(p_ang) * plaza_r), Vector3(0.32, 0.04, plaza_len), frost, Vector3(0.0, -rad_to_deg(p_ang), 0.0))
	for ai in range(4):
		var a_ang: float = float(ai) * (PI * 0.5)
		_box(out, Vector3(cos(a_ang) * 9.5, 0.02, sin(a_ang) * 9.5), Vector3(0.24, 0.04, 5.0), ice_blue, Vector3(0.0, -rad_to_deg(a_ang) + 90.0, 0.0), 8.0)

	# Большое парящее ледяное кольцо над центром на двух наклонных А-опорах (разнесены по Y без Z-fighting)
	out.append(_mk("ring", Vector3(0.0, 10.75, 0.0), Vector3(5.6, 1.0, 5.6), frost))
	out.append(_mk("ring", Vector3(0.0, 10.05, 0.0), Vector3(5.35, 1.0, 5.35), ice_blue, Vector3.ZERO, 12.0))
	for sx in [-1.0, 1.0]:
		_box(out, Vector3(12.8 * sx, 5.2, 0.0), Vector3(1.15, 11.45, 1.45), slate, Vector3(0.0, 0.0, 24.8 * sx))
		_box(out, Vector3(12.8 * sx, 5.2, 0.0), Vector3(0.22, 10.4, 1.54), ice_blue, Vector3(0.0, 0.0, 24.8 * sx), 10.0)

	# 4 угловых тёмно-сланцевых модуля-бункера вокруг центральной площади
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var mc: Array = team_orange if sz > 0.0 else ice_blue
			var myaw: float = rad_to_deg(atan2(-14.8 * sx, -14.8 * sz))
			_freeze_shelter_module(out, 14.8 * sx, 14.8 * sz, myaw, slate, slate_dark, frost, mc)

	# 3. Симметричные фланговые обходные коридоры (Ракурсы 1, 2, 3)
	for sx in [-1.0, 1.0]:
		# Продольная балка-ферма над фланговым коридором
		_box(out, Vector3(32.5 * sx, 11.5, 0.0), Vector3(0.75, 0.55, 68.0), slate)
		_box(out, Vector3(32.5 * sx, 11.15, 0.0), Vector3(0.24, 0.18, 68.0), ice_blue, Vector3.ZERO, 8.0)
		# Наклонные ледяные ветрозащитные стеклянные экраны вдоль внешней стены фланга
		_box(out, Vector3(37.8 * sx, 3.25, 0.0), Vector3(0.26, 6.5, 68.0), ice_glass, Vector3(0.0, 0.0, -16.0 * sx), 0.0, true)
		_box(out, Vector3(36.9 * sx, 6.45, 0.0), Vector3(0.28, 0.20, 68.0), frost)

		for pz in [-32.0, -16.0, 0.0, 16.0, 32.0]:
			var fc: Array = team_orange if pz > 0.0 else (ice_blue if pz < 0.0 else frost)
			_freeze_flank_arch(out, 32.5 * sx, pz, slate, fc)

		for sz in [-1.0, 1.0]:
			# Наклонные белые ветроотбойники перед входами во фланги
			_box(out, Vector3(21.5 * sx, 2.0, 31.0 * sz), Vector3(6.2, 4.0, 0.65), frost, Vector3(0.0, -25.0 * sx * sz, 0.0))

	# 4. Периметр площадки (X = ±39.5 м, Z = ±52.5 м внутри барьера 84 × 30 × 112 м)
	for sx in [-1.0, 1.0]:
		_box(out, Vector3(39.5 * sx, 1.1, 0.0), Vector3(0.85, 2.2, 105.0), frost)
		for pz in [-40.0, -24.0, -8.0, 8.0, 24.0, 40.0]:
			_box(out, Vector3(39.5 * sx, 1.35, pz), Vector3(1.15, 2.7, 1.15), slate)
	for sz in [-1.0, 1.0]:
		var pc: Array = team_orange if sz > 0.0 else ice_blue
		_box(out, Vector3(0.0, 1.1, 52.5 * sz), Vector3(79.0, 2.2, 0.85), frost)
		for px in [-26.0, -13.0, 13.0, 26.0]:
			_box(out, Vector3(px, 1.35, 52.5 * sz), Vector3(1.15, 2.7, 1.15), slate)
		# 4 высоких угловых маяка-шпиля
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(39.5 * sx, 5.25, 52.5 * sz), Vector3(1.4, 10.5, 1.4), slate)
			_box(out, Vector3(38.75 * sx, 5.25, 51.75 * sz), Vector3(0.28, 9.2, 0.28), pc, Vector3.ZERO, 14.0)

	return out


static func _ff_race_gate(
	out: Array,
	pos: Vector3,
	yaw_deg: float,
	radius_scale: float,
	neon_col: Array,
	dark_col: Array
) -> void:
	var rot_ring := Vector3(90.0, yaw_deg, 0.0)
	out.append(_mk("ring", pos, Vector3(radius_scale, 1.0, radius_scale), neon_col, rot_ring, 14.0))
	var leg_top: float = maxf(0.8, pos.y - radius_scale * 1.45)
	if leg_top > 0.8:
		var rot_b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
		for sx in [-1.0, 1.0]:
			var lp: Vector3 = Vector3(pos.x, 0.0, pos.z) + rot_b * Vector3(radius_scale * 1.35 * sx, leg_top * 0.5, 0.0)
			_box(out, lp, Vector3(0.55, leg_top, 0.55), dark_col, Vector3(0.0, yaw_deg, 0.0))


static func _ff_dive_tower(
	out: Array,
	center_xz: Vector3,
	height: float,
	neon_col: Array,
	dark_col: Array,
	concrete_col: Array
) -> void:
	var half_w: float = 3.8
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(out, Vector3(center_xz.x + half_w * sx, height * 0.5, center_xz.z + half_w * sz), Vector3(0.85, height, 0.85), dark_col)
			_box(out, Vector3(center_xz.x + half_w * sx, 0.7, center_xz.z + half_w * sz), Vector3(1.5, 1.4, 1.5), concrete_col)
	var lvl_y: float = 7.5
	while lvl_y < height - 1.5:
		for sz in [-1.0, 1.0]:
			_box(out, Vector3(center_xz.x, lvl_y, center_xz.z + half_w * sz), Vector3(half_w * 2.0 + 0.6, 0.45, 0.45), dark_col)
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(center_xz.x + half_w * sx, lvl_y, center_xz.z), Vector3(0.45, 0.45, half_w * 2.0 + 0.6), dark_col)
		lvl_y += 7.5
	# Неоновая верхушка башни
	for sz in [-1.0, 1.0]:
		_box(out, Vector3(center_xz.x, height + 0.35, center_xz.z + half_w * sz), Vector3(half_w * 2.0 + 0.9, 0.70, 0.70), neon_col, Vector3.ZERO, 12.0)
	for sx in [-1.0, 1.0]:
		_box(out, Vector3(center_xz.x + half_w * sx, height + 0.35, center_xz.z), Vector3(0.70, 0.70, half_w * 2.0 + 0.9), neon_col, Vector3.ZERO, 12.0)


static func _build_free_flight_objects() -> Array:
	var out: Array = []
	var dark: Array = [0.16, 0.19, 0.24, 1.0]
	var concrete: Array = [0.64, 0.62, 0.58, 1.0]
	var sand_stone: Array = [0.72, 0.60, 0.42, 1.0]
	var solar: Array = [0.12, 0.22, 0.38, 1.0]
	var orange: Array = [1.0, 0.48, 0.10, 1.0]
	var teal: Array = [0.12, 0.78, 0.88, 1.0]
	var lime: Array = [0.30, 0.88, 0.42, 1.0]

	# === 1. ЦЕНТР (0, 0): круглая стартовая площадка и ангары-модули (Ракурс 1) ===
	out.append(_mk("column", Vector3(0.0, 0.08, 0.0), Vector3(40.0, 0.04, 40.0), dark))
	for ai in range(8):
		var a_deg: float = float(ai) * 45.0
		_box(out, Vector3(0.0, 0.17, 0.0) + Basis(Vector3.UP, deg_to_rad(a_deg)) * Vector3(0.0, 0.0, 10.5), Vector3(0.32, 0.04, 14.5), orange, Vector3(0.0, a_deg, 0.0), 9.0)
		var ring_ang: float = (float(ai) + 0.5) * (TAU / 8.0)
		_box(out, Vector3(cos(ring_ang) * 14.0, 0.17, sin(ring_ang) * 14.0), Vector3(0.30, 0.04, 10.8), orange, Vector3(0.0, -rad_to_deg(ring_ang), 0.0), 9.0)
		# 8 низких технических ангаров вокруг круга (оси 0/90/180/270° остаются открытыми проездами)
		var mod_ang: float = deg_to_rad(float(ai) * 45.0 + 22.5)
		var mx: float = cos(mod_ang) * 25.0
		var mz: float = sin(mod_ang) * 25.0
		var myaw: float = rad_to_deg(atan2(-mx, -mz))
		_box(out, Vector3(mx, 1.6, mz), Vector3(6.8, 3.2, 4.4), concrete, Vector3(0.0, myaw, 0.0))
		_box(out, Vector3(mx, 3.3, mz), Vector3(7.1, 0.25, 4.7), dark, Vector3(0.0, myaw, 0.0))

	# === 2. СЕВЕР (Z < -32 м): скоростная замкнутая FPV-трасса (10 крупных светящихся ворот, Ракурсы 1 и 2) ===
	var track_gates: Array = [
		[Vector3(-34.0, 7.5, -42.0), 20.0, orange, 3.4],
		[Vector3(-12.0, 9.0, -48.0), 5.0, teal, 3.6],
		[Vector3(18.0, 8.0, -46.0), -15.0, lime, 3.4],
		[Vector3(46.0, 11.5, -52.0), -55.0, orange, 3.8],
		[Vector3(54.0, 13.5, -70.0), -110.0, teal, 3.6],
		[Vector3(32.0, 9.5, -82.0), -155.0, lime, 3.4],
		[Vector3(4.0, 12.0, -78.0), 175.0, orange, 3.8],
		[Vector3(-24.0, 8.5, -78.0), 150.0, teal, 3.4],
		[Vector3(-50.0, 7.0, -68.0), 115.0, lime, 3.6],
		[Vector3(-54.0, 10.5, -50.0), 65.0, orange, 3.5],
	]
	for gd in track_gates:
		_ff_race_gate(out, gd[0], float(gd[1]), float(gd[3]), gd[2], dark)

	# === 3. ЮГ (Z > +32 м): 3 каркасные башни для дайвинга (18, 28, 40 м) + рампы (Ракурс 1) ===
	_ff_dive_tower(out, Vector3(-24.0, 0.0, 62.0), 18.0, teal, dark, concrete)
	_ff_dive_tower(out, Vector3(0.0, 0.0, 68.0), 28.0, orange, dark, concrete)
	_ff_dive_tower(out, Vector3(24.0, 0.0, 62.0), 40.0, lime, dark, concrete)
	for sx in [-1.0, 1.0]:
		out.append(_mk("ramp", Vector3(44.0 * sx, 2.2, 56.0), Vector3(2.8, 2.2, 3.4), concrete, Vector3(0.0, 35.0 * sx, 0.0)))
		_box(out, Vector3(54.0 * sx, 1.6, 76.0), Vector3(7.5, 0.25, 4.2), solar, Vector3(24.0, 0.0, 0.0))

	# === 4. ВОСТОК (X > +32 м): технический слалом из песчаниковых колонн и арок-лимбо (Ракурс 1) ===
	for row in range(3):
		var rx: float = 46.0 + float(row) * 16.0
		for ci in range(4):
			var cz: float = -24.0 + float(ci) * 16.0 + (4.0 if row % 2 == 1 else -4.0)
			_box(out, Vector3(rx, 6.0, cz), Vector3(1.8, 12.0, 1.8), sand_stone)
			_box(out, Vector3(rx, 12.25, cz), Vector3(2.2, 0.5, 2.2), dark)
	for li in range(4):
		var lz: float = -24.0 + float(li) * 16.0
		var lx: float = 54.0 if li % 2 == 0 else 70.0
		var lc: Array = orange if li % 2 == 0 else teal
		for sz in [-1.0, 1.0]:
			_box(out, Vector3(lx, 2.25, lz + 4.0 * sz), Vector3(0.6, 4.5, 0.6), dark)
		_box(out, Vector3(lx, 4.5, lz), Vector3(0.7, 0.6, 8.6), lc, Vector3.ZERO, 12.0)

	# === 5. ЗАПАД (X < -32 м): индустриальный фристайл-парк (трубы, рампы, П-арки, рамки, Ракурсы 1 и 2) ===
	out.append(_mk("pipe", Vector3(-54.0, 4.5, 14.0), Vector3(4.5, 4.0, 4.5), concrete, Vector3(90.0, 20.0, 0.0)))
	out.append(_mk("pipe", Vector3(-66.0, 4.5, -10.0), Vector3(4.5, 4.0, 4.5), concrete, Vector3(90.0, -25.0, 0.0)))
	out.append(_mk("ramp", Vector3(-42.0, 2.2, 26.0), Vector3(3.0, 2.2, 4.0), concrete, Vector3(0.0, 45.0, 0.0)))
	out.append(_mk("ramp", Vector3(-76.0, 2.6, 26.0), Vector3(3.2, 2.6, 4.2), concrete, Vector3(0.0, -45.0, 0.0)))
	out.append(_mk("ramp", Vector3(-42.0, 2.2, -22.0), Vector3(3.0, 2.2, 4.0), concrete, Vector3(0.0, 135.0, 0.0)))
	out.append(_mk("ramp", Vector3(-76.0, 2.6, -24.0), Vector3(3.2, 2.6, 4.2), concrete, Vector3(0.0, -135.0, 0.0)))
	for pz in [-16.0, 2.0, 20.0]:
		for sx in [-1.0, 1.0]:
			_box(out, Vector3(-56.0 + 6.5 * sx, 6.0, pz), Vector3(0.85, 12.0, 0.85), dark)
		_box(out, Vector3(-56.0, 12.2, pz), Vector3(13.8, 0.9, 0.9), dark)
		_box(out, Vector3(-56.0, 11.65, pz), Vector3(12.2, 0.22, 0.98), teal, Vector3.ZERO, 12.0)
	_frame(out, Vector3(-44.0, 15.0, -4.0), 7.5, 6.0, orange, 25.0, 0.4)
	_frame(out, Vector3(-74.0, 13.5, 6.0), 7.5, 6.0, lime, 85.0, 0.4)
	_frame(out, Vector3(-58.0, 16.5, 32.0), 8.0, 6.0, teal, -20.0, 0.4)

	# === 6. ПЕРИМЕТР ПОЛИГОНА (±100 м, внутри 240 × 124 × 240 м) ===
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# 4 боковых/торцевых сегмента низкого бетонного бордюра с разрывами по осям
			_box(out, Vector3(100.0 * sx, 1.1, 56.0 * sz), Vector3(1.4, 2.2, 88.0), concrete)
			_box(out, Vector3(56.0 * sx, 1.1, 100.0 * sz), Vector3(88.0, 2.2, 1.4), concrete)
			# 4 высокие угловые сигнальные вышки (H = 26 м)
			_box(out, Vector3(100.0 * sx, 13.0, 100.0 * sz), Vector3(3.2, 26.0, 3.2), concrete)
			_box(out, Vector3(100.0 * sx, 26.6, 100.0 * sz), Vector3(4.6, 1.2, 4.6), dark)
			_box(out, Vector3(100.0 * sx, 27.6, 100.0 * sz), Vector3(2.2, 0.8, 2.2), orange, Vector3.ZERO, 14.0)
			# Солнечные панели вдоль периметра
			_box(out, Vector3(92.0 * sx, 1.8, 34.0 * sz), Vector3(4.2, 0.25, 8.0), solar, Vector3(0.0, 0.0, 24.0 * sx))

	return out
