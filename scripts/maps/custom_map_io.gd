extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

const AuthorCrypto := preload("res://scripts/maps/author_crypto.gd")
const TextureLib := preload("res://scripts/maps/texture_lib.gd")
const TextureStore := preload("res://scripts/maps/texture_store.gd")
const DecalPackLib := preload("res://scripts/maps/painter/decal_pack_lib.gd")
const ArenaTextureGen := preload("res://scripts/maps/arena_texture_gen.gd")
const TextureSpherePreview := preload("res://scripts/maps/texture_sphere_preview.gd")
const BuiltinMaps := preload("res://scripts/maps/builtin_maps.gd")

const CFG := "user://workshop.cfg"
const EXT := "obimap"
const FORMAT_VERSION := 2
const OPT2_PARTS_VERSION := 3
const OPT2_FORMAT_PARTS := 4
const OPT2_MAX_INST := 1000000
const MAX_OBJECTS := 5000000
# MAX_OBJECTS — только предел безопасности при чтении файла. Реальный предел добавления — по pct: OPT2_ADD_BLOCK_PCT (opt2_can_add).
const OPT2_WARN_PCT := 80.0
const OPT2_ADD_BLOCK_PCT := 200.0
# pct = 100 * сумма(W * x / B). Опорная карта «50 000 простых объектов» (obj=50000, shapes=50000):
# Для справки: лимит увеличен в 5 раз для масштабных карт и стресс-тестов.
const OPT2_W_OBJ := 0.40
const OPT2_B_OBJ := 150000.0
const OPT2_W_SHP := 0.57
const OPT2_B_SHP := 150000.0
const OPT2_W_DRW := 0.08
const OPT2_B_DRW := 6000.0
const OPT2_W_TRI := 0.07
const OPT2_B_TRI := 50000000.0
const OPT2_W_LMP := 0.10
const OPT2_W_HVY := 0.15
const OPT2_B_HVY := 7500.0
const OPT2_UNIT_SIMPLE := 100.0 * (OPT2_W_OBJ / OPT2_B_OBJ + OPT2_W_SHP / OPT2_B_SHP)
const OPT2_UNIT_HEAVY := 100.0 * (OPT2_W_OBJ / OPT2_B_OBJ + OPT2_W_SHP / OPT2_B_SHP + OPT2_W_DRW / OPT2_B_DRW + OPT2_W_TRI * 1500.0 / OPT2_B_TRI + OPT2_W_HVY / OPT2_B_HVY)
const OPT2_NAMES := {"glow": "Glow", "lamp": "Lamp", "inst": "Parts"}
static var opt2_last: Dictionary = {}
static var opt2_dirty: bool = true
static var opt2_ver: int = 0
static var opt2_no_limit: bool = false

const MAPS_META_INDEX_PATH := "user://maps_meta_index.cache"
const MAPS_META_INDEX_VER := 2
static var _maps_meta_cache: Dictionary = {}
static var _maps_index_loaded: bool = false
static var _maps_cache_dirty: bool = false
static var _last_maps_dir_sig: String = ""
static var _last_maps_list: Array = []
static var _maps_list_mutex: Mutex = Mutex.new()
static var _list_maps_task_id: int = -1

static func invalidate_maps_cache(path: String = "") -> void:
	_maps_list_mutex.lock()
	if path.is_empty():
		_maps_cache_dirty = true
		_last_maps_dir_sig = ""
	else:
		_maps_meta_cache.erase(path)
		_last_maps_dir_sig = ""
	_maps_list_mutex.unlock()
const MAX_LIGHTS := 32
const OPT_CARVED_EXACT_MAX_TRIS := 1000
const OPT_CARVED_CELL_MIN := 0.1
const OPT_CARVED_GRID_MAX := 40
const OPT_CARVED_BOX_MAX := 400
const OPT_CARVED_FILL := true
const OPT_CARVED_LOD_MIN_TRIS := 4000
const OPT_CARVED_LOD_DIV := 64.0
const OPT_CARVED_LOD_DIST := 40.0
# S4: потолок числа форм столкновения на один объект carved/baked-faces. Больше — слияние боксов, потом один общий бокс.
const OPT2_SHAPES_MAX := 16
# S4: порог слияния боксов по ступеням (доля пустого объёма в объединённом боксе): от точного к грубому.
const OPT2_MERGE_WASTE: Array = [0.08, 0.22, 0.45, 0.70]
# S4: сетка боксов carved: пробуем по порядку, пока боксов не станет <= OPT_CARVED_BOX_MAX.
const OPT2_GRID_STEPS: Array = [24, 12, 6]
# S4: малый carved-объект (<= DRONE_COLL_SIZE) с числом треугольников <= этого сохраняет точную concave-форму с отверстиями/выемками.
const OPT2_CARVED_EXACT_MAX_TRIS := 512
# Порог размера дрона (диаметр ~0.44м + запас). Объекты <= этого получают простую коллизию.
const DRONE_COLL_SIZE := 0.5
# Потолок треугольников для точной concave-коллизии крупных объектов (> DRONE_COLL_SIZE).
const OPT2_BIG_COLL_MAX_TRIS := 3000
# S4: типы без коллизии вообще (читается в opt2_coll_allowed).
const OPT2_NO_COLL_TYPES: Array = ["light", "spawn", "drone", "duel_spawn_1", "duel_spawn_2", "duel_zone_box"]
const MAX_LIGHT_ENERGY := 64.0
const MAX_LIGHT_RANGE := 200.0
const DESC_MAX := 200
const BUILTIN := "builtin"
const BUILTIN_DUEL := "builtin:duel"
const BUILTIN_FREEZE := "builtin:freeze"
const BUILTIN_FREE_FLIGHT := "builtin:free_flight"
const BUILTIN_MAP_CODE := "OBI-FPV"
const BUILTIN_AUTHOR_ID := "OBI-FPV"
const TYPES := ["block", "column", "slab", "sphere", "ramp", "wall", "beam", "cone", "pyramid", "prism", "hexcol", "hemisphere", "capsule", "ring", "drone", "mannequin", "light", "baked", "disc", "stick", "text", "carved", "octa", "diamond", "frustum", "roof", "pentcol", "octcol", "pillar", "tile", "gate_sq", "gate_circle", "sig_door_sq", "sig_door_circle", "sig_frame_sq", "sig_frame_circle", "pattern_door_sq", "pattern_door_circle", "pattern_frame_sq", "pattern_frame_circle", "oneway_door_sq", "oneway_door_circle", "duel_role_door_orange_sq", "duel_role_door_orange_circle", "duel_role_door_blue_sq", "duel_role_door_blue_circle", "pipe", "duel_spawn_1", "duel_spawn_2", "duel_zone_box", "freeze_spawn_blue", "freeze_spawn_orange"]
const TYPE_NAMES := {"block": "Block", "column": "Column", "slab": "Slab", "sphere": "Sphere", "ramp": "Ramp", "wall": "Wall", "beam": "Beam", "cone": "Cone", "pyramid": "Pyramid", "prism": "Prism", "hexcol": "Hexagon", "hemisphere": "Hemisphere", "capsule": "Capsule", "ring": "Ring Gate", "pipe": "Pipe", "drone": "Drone (bounds)", "mannequin": "Mannequin (180 cm)", "light": "Light", "baked": "Baked template", "disc": "Disc", "stick": "Stick", "text": "Text", "carved": "Carved object", "octa": "Octahedron", "diamond": "Gem", "frustum": "Frustum", "roof": "Roof", "pentcol": "Pentagon", "octcol": "Octagon", "pillar": "Pillar", "tile": "Panel", "gate_sq": "Airlock (square)", "gate_circle": "Airlock (circle)", "sig_door_sq": "Signal door (sq)", "sig_door_circle": "Signal door (circle)", "sig_frame_sq": "Signal frame (sq)", "sig_frame_circle": "Signal frame (circle)", "pattern_door_sq": "Pattern door (sq)", "pattern_door_circle": "Pattern door (circle)", "pattern_frame_sq": "Pattern frame (sq)", "pattern_frame_circle": "Pattern frame (circle)", "oneway_door_sq": "One-way door (sq)", "oneway_door_circle": "One-way door (circle)", "duel_role_door_orange_sq": "Role door orange (sq)", "duel_role_door_orange_circle": "Role door orange (circle)", "duel_role_door_blue_sq": "Role door blue (sq)", "duel_role_door_blue_circle": "Role door blue (circle)", "duel_spawn_1": "Player 1 Spawn", "duel_spawn_2": "Player 2 Spawn", "duel_zone_box": "Shrink Zone (box)", "freeze_spawn_blue": "Blue Spawn (4)", "freeze_spawn_orange": "Orange Spawn (4)"}
const FREEZE_SPAWN_SLOT_OFFSETS: Array[Vector3] = [
	Vector3(-4.5, 0.65, 0.0),
	Vector3(-1.5, 0.65, 0.0),
	Vector3(1.5, 0.65, 0.0),
	Vector3(4.5, 0.65, 0.0),
]
const MIN_MAP_OBJECT_SIZE: float = 0.11
const MIN_MAP_OBJECT_THICKNESS: float = 0.04
const MIN_GATE_THICKNESS: float = 0.01
const PIPE_WALL_DEFAULT: float = 0.15
const MAIN_MENU := "res://scenes/main_menu.tscn"
const ARENA_MIN := Vector3(-50.0, 0.0, -50.0)
const ARENA_MAX := Vector3(50.0, 100.0, 50.0)

const WORLD_MODE_ARENA := "arena"
const WORLD_MODE_OPEN := "open"
const DEFAULT_OPEN_BOUNDS_SIZE := Vector3(1000.0, 250.0, 1000.0)
const OPEN_UNBOUNDED_LIMIT: float = 1000000.0

const BOUNDS_SHAPE_BOX := "box"
const BOUNDS_SHAPE_SPHERE := "sphere"
const BOUNDS_SHAPE_CYLINDER := "cylinder"
const BOUNDS_SHAPES := [BOUNDS_SHAPE_BOX, BOUNDS_SHAPE_SPHERE, BOUNDS_SHAPE_CYLINDER]
const BOUNDS_MIN_SIZE := Vector3(10.0, 8.0, 10.0)
const BOUNDS_MAX_SIZE := Vector3(4000.0, 2000.0, 4000.0)
const DUEL_ZONE_MODE_WALL := "wall"
const DUEL_ZONE_MODE_SHRINK := "shrink"
const DUEL_SHRINK_R0_MIN: float = 15.0
const DUEL_SHRINK_R0_MAX: float = 1000.0
const DUEL_SHRINK_R0_DEFAULT: float = 80.0
const OPEN_ENV_SUN_ELEV_DEFAULT: float = 90.0
const OPEN_ENV_SUN_ELEV_MIN: float = 1.0
const OPEN_ENV_SUN_ELEV_MAX: float = 180.0
const OPEN_ENV_SUN_AZIM_DEFAULT: float = 32.0
const OPEN_ENV_CLOUDS_ENABLED_DEFAULT: bool = true
const OPEN_ENV_CLOUDS_MOVING_DEFAULT: bool = true
const OPEN_ENV_CLOUDS_DENSITY_DEFAULT: float = 0.50
const OPEN_ENV_CLOUDS_SEED_DEFAULT: int = 0

static var active_arena_min := Vector3(-50.0, 0.0, -50.0)
static var active_arena_max := Vector3(50.0, 100.0, 50.0)
static var active_world_bounded: bool = true
static var active_world_mode: String = WORLD_MODE_ARENA
static var active_bounds_enabled: bool = true
static var active_bounds_shape: String = BOUNDS_SHAPE_BOX
static var active_bounds_pos: Vector3 = Vector3(0.0, 50.0, 0.0)
static var active_bounds_size: Vector3 = Vector3(100.0, 100.0, 100.0)
static var active_bounds_rot: Vector3 = Vector3.ZERO
static var active_bounds_ceiling: bool = true
static var active_bounds_fade_dist: float = 25.0
static var active_bounds_duel_mode: String = DUEL_ZONE_MODE_WALL
static var active_bounds_shrink_r0: float = DUEL_SHRINK_R0_DEFAULT
static var active_bounds_shrink_r_min: float = 0.0
static var active_bounds_transform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 50.0, 0.0))
static var active_bounds_inv_transform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, -50.0, 0.0))

static func make_bounds_transform(pos: Vector3, rot_deg: Vector3, shape: String = BOUNDS_SHAPE_BOX) -> Transform3D:
	var r := rot_deg
	if shape == BOUNDS_SHAPE_CYLINDER:
		r.x = 0.0
		r.z = 0.0
	var basis := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
	return Transform3D(basis, pos)

static func _sync_active_bounds_state(enabled: bool, shape: String, pos: Vector3, size: Vector3, rot_deg: Vector3, has_ceiling: bool, fade_dist: float, duel_mode: String, shrink_r0: float = DUEL_SHRINK_R0_DEFAULT, shrink_r_min: float = 0.0) -> void:
	active_bounds_enabled = enabled
	active_bounds_shape = shape
	active_bounds_pos = pos
	active_bounds_size = size
	active_bounds_rot = Vector3(0.0, rot_deg.y, 0.0) if shape == BOUNDS_SHAPE_CYLINDER else rot_deg
	active_bounds_ceiling = has_ceiling
	active_bounds_fade_dist = fade_dist
	active_bounds_duel_mode = duel_mode
	active_bounds_shrink_r0 = shrink_r0
	active_bounds_shrink_r_min = shrink_r_min
	active_bounds_transform = make_bounds_transform(active_bounds_pos, active_bounds_rot, active_bounds_shape)
	active_bounds_inv_transform = active_bounds_transform.affine_inverse()

static func set_active_arena_size(sz: Vector3) -> void:
	active_world_mode = WORLD_MODE_ARENA
	active_world_bounded = true
	var hx: float = maxf(sz.x * 0.5, 12.5)
	var hy: float = maxf(sz.y, 12.0)
	var hz: float = maxf(sz.z * 0.5, 20.0)
	active_arena_min = Vector3(-hx, 0.0, -hz)
	active_arena_max = Vector3(hx, hy, hz)
	_sync_active_bounds_state(true, BOUNDS_SHAPE_BOX, Vector3(0.0, hy * 0.5, 0.0), Vector3(hx * 2.0, hy, hz * 2.0), Vector3.ZERO, true, 25.0, DUEL_ZONE_MODE_WALL)

static func set_active_arena_bounds_dict(b_raw: Dictionary) -> void:
	var b := normalize_bounds(b_raw)
	active_world_mode = WORLD_MODE_OPEN
	var enabled: bool = bool(b["enabled"])
	active_world_bounded = enabled
	var shape: String = str(b["shape"])
	var pos_arr: Array = b["pos"]
	var sz_arr: Array = b["size"]
	var rot_arr: Array = b["rot"]
	var pos := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	var sz := Vector3(float(sz_arr[0]), float(sz_arr[1]), float(sz_arr[2]))
	var rot_deg := Vector3(float(rot_arr[0]), float(rot_arr[1]), float(rot_arr[2]))
	var has_ceiling: bool = bool(b["ceiling"])
	var fade_dist: float = float(b["fade_dist"])
	var duel_mode: String = str(b["duel_zone_mode"])
	var shrink_r0: float = float(b.get("shrink_r0", DUEL_SHRINK_R0_DEFAULT))
	var shrink_r_min: float = float(b.get("shrink_r_min", 0.0))
	_sync_active_bounds_state(enabled, shape, pos, sz, rot_deg, has_ceiling, fade_dist, duel_mode, shrink_r0, shrink_r_min)
	if not enabled:
		active_arena_min = Vector3(-OPEN_UNBOUNDED_LIMIT, 0.0, -OPEN_UNBOUNDED_LIMIT)
		active_arena_max = Vector3(OPEN_UNBOUNDED_LIMIT, OPEN_UNBOUNDED_LIMIT, OPEN_UNBOUNDED_LIMIT)
		return
	var basis := active_bounds_transform.basis
	var h := sz * 0.5
	var bx := basis.x
	var by := basis.y
	var bz := basis.z
	var ext := Vector3(
		absf(bx.x) * h.x + absf(by.x) * h.y + absf(bz.x) * h.z,
		absf(bx.y) * h.x + absf(by.y) * h.y + absf(bz.y) * h.z,
		absf(bx.z) * h.x + absf(by.z) * h.y + absf(bz.z) * h.z
	)
	active_arena_min = pos - ext
	active_arena_max = pos + ext
	if shape == BOUNDS_SHAPE_BOX and not has_ceiling:
		active_arena_max.y = OPEN_UNBOUNDED_LIMIT

static func get_active_bounds_dict() -> Dictionary:
	return {
		"enabled": active_bounds_enabled,
		"shape": active_bounds_shape,
		"pos": [active_bounds_pos.x, active_bounds_pos.y, active_bounds_pos.z],
		"size": [active_bounds_size.x, active_bounds_size.y, active_bounds_size.z],
		"rot": [active_bounds_rot.x, active_bounds_rot.y, active_bounds_rot.z],
		"ceiling": active_bounds_ceiling,
		"fade_dist": active_bounds_fade_dist,
		"duel_zone_mode": active_bounds_duel_mode,
		"shrink_r0": active_bounds_shrink_r0,
		"shrink_r_min": active_bounds_shrink_r_min
	}

static func set_active_arena_bounds(enabled: bool, sz: Vector3, has_ceiling: bool = true) -> void:
	var sx: float = clampf(sz.x, BOUNDS_MIN_SIZE.x, BOUNDS_MAX_SIZE.x)
	var sy: float = clampf(sz.y, BOUNDS_MIN_SIZE.y, BOUNDS_MAX_SIZE.y)
	var s_z: float = clampf(sz.z, BOUNDS_MIN_SIZE.z, BOUNDS_MAX_SIZE.z)
	set_active_arena_bounds_dict({
		"enabled": enabled,
		"shape": BOUNDS_SHAPE_BOX,
		"pos": [0.0, sy * 0.5, 0.0],
		"size": [sx, sy, s_z],
		"rot": [0.0, 0.0, 0.0],
		"ceiling": has_ceiling,
		"fade_dist": active_bounds_fade_dist,
		"duel_zone_mode": active_bounds_duel_mode,
		"shrink_r0": active_bounds_shrink_r0,
		"shrink_r_min": active_bounds_shrink_r_min
	})

static func get_world_mode(data: Dictionary) -> String:
	return WORLD_MODE_OPEN if str(data.get("world_mode", WORLD_MODE_ARENA)) == WORLD_MODE_OPEN else WORLD_MODE_ARENA

static func get_default_bounds() -> Dictionary:
	return {
		"enabled": true,
		"shape": BOUNDS_SHAPE_BOX,
		"pos": [0.0, DEFAULT_OPEN_BOUNDS_SIZE.y * 0.5, 0.0],
		"size": [DEFAULT_OPEN_BOUNDS_SIZE.x, DEFAULT_OPEN_BOUNDS_SIZE.y, DEFAULT_OPEN_BOUNDS_SIZE.z],
		"rot": [0.0, 0.0, 0.0],
		"ceiling": true,
		"fade_dist": 25.0,
		"duel_zone_mode": DUEL_ZONE_MODE_WALL,
		"shrink_r0": DUEL_SHRINK_R0_DEFAULT,
		"shrink_r_min": 0.0
	}

static func get_default_open_env() -> Dictionary:
	return {
		"sun_elevation": OPEN_ENV_SUN_ELEV_DEFAULT,
		"sun_azimuth": OPEN_ENV_SUN_AZIM_DEFAULT,
		"clouds_enabled": OPEN_ENV_CLOUDS_ENABLED_DEFAULT,
		"clouds_moving": OPEN_ENV_CLOUDS_MOVING_DEFAULT,
		"clouds_density": OPEN_ENV_CLOUDS_DENSITY_DEFAULT,
		"clouds_seed": OPEN_ENV_CLOUDS_SEED_DEFAULT
	}

static func normalize_open_env(raw_env: Variant) -> Dictionary:
	var out := get_default_open_env()
	if raw_env is Dictionary:
		var d := raw_env as Dictionary
		var elev_v: Variant = d.get("sun_elevation", OPEN_ENV_SUN_ELEV_DEFAULT)
		if elev_v is int or elev_v is float:
			out["sun_elevation"] = clampf(float(elev_v), OPEN_ENV_SUN_ELEV_MIN, OPEN_ENV_SUN_ELEV_MAX)
		var azim_v: Variant = d.get("sun_azimuth", OPEN_ENV_SUN_AZIM_DEFAULT)
		if azim_v is int or azim_v is float:
			out["sun_azimuth"] = fposmod(float(azim_v), 360.0)
		if d.has("clouds_enabled"):
			out["clouds_enabled"] = bool(d["clouds_enabled"])
		if d.has("clouds_moving"):
			out["clouds_moving"] = bool(d["clouds_moving"])
		var dens_v: Variant = d.get("clouds_density", OPEN_ENV_CLOUDS_DENSITY_DEFAULT)
		if dens_v is int or dens_v is float:
			out["clouds_density"] = clampf(float(dens_v), 0.0, 1.0)
		var seed_v: Variant = d.get("clouds_seed", OPEN_ENV_CLOUDS_SEED_DEFAULT)
		if seed_v is int or seed_v is float:
			out["clouds_seed"] = clampi(int(seed_v), 0, 999999)
	return out

static func get_open_env(data: Dictionary) -> Dictionary:
	return normalize_open_env(data.get("open_env", {}))

static func _find_legacy_duel_zone_box(data: Dictionary) -> Dictionary:
	var objs = data.get("objects", [])
	if not (objs is Array):
		return {}
	for item in (objs as Array):
		if item is Dictionary:
			var d := item as Dictionary
			if str(d.get("type", d.get("t", ""))) == "duel_zone_box":
				return d
	return {}

static func _map_has_duel_zone_box(data: Dictionary) -> bool:
	return not _find_legacy_duel_zone_box(data).is_empty()

static func normalize_bounds(raw_bounds: Dictionary, map_data: Dictionary = {}) -> Dictionary:
	var def := get_default_bounds()
	var legacy_box: Dictionary = _find_legacy_duel_zone_box(map_data) if not map_data.is_empty() else {}
	var shape_str: String = str(raw_bounds.get("shape", def["shape"]))
	if not BOUNDS_SHAPES.has(shape_str):
		shape_str = BOUNDS_SHAPE_BOX
	var sz_arr = raw_bounds.get("size", def["size"])
	var sx: float = DEFAULT_OPEN_BOUNDS_SIZE.x
	var sy: float = DEFAULT_OPEN_BOUNDS_SIZE.y
	var sz: float = DEFAULT_OPEN_BOUNDS_SIZE.z
	if sz_arr is Array and sz_arr.size() >= 3:
		sx = clampf(float(sz_arr[0]), BOUNDS_MIN_SIZE.x, BOUNDS_MAX_SIZE.x)
		sy = clampf(float(sz_arr[1]), BOUNDS_MIN_SIZE.y, BOUNDS_MAX_SIZE.y)
		sz = clampf(float(sz_arr[2]), BOUNDS_MIN_SIZE.z, BOUNDS_MAX_SIZE.z)
	var duel_mode_str: String = ""
	if raw_bounds.has("duel_zone_mode"):
		var raw_dm: String = str(raw_bounds["duel_zone_mode"])
		if raw_dm == DUEL_ZONE_MODE_SHRINK or raw_dm == DUEL_ZONE_MODE_WALL:
			duel_mode_str = raw_dm
	if duel_mode_str.is_empty():
		if not map_data.is_empty() and get_map_type(map_data) == MAP_TYPE_DUEL and not legacy_box.is_empty():
			duel_mode_str = DUEL_ZONE_MODE_SHRINK
		else:
			duel_mode_str = DUEL_ZONE_MODE_WALL
	var px: float = 0.0
	var py: float = sy * 0.5
	var pz: float = 0.0
	var pos_arr = raw_bounds.get("pos", null)
	if not (pos_arr is Array and (pos_arr as Array).size() >= 3) and duel_mode_str == DUEL_ZONE_MODE_SHRINK and not legacy_box.is_empty():
		pos_arr = legacy_box.get("pos", null)
	if pos_arr is Array and (pos_arr as Array).size() >= 3:
		px = clampf(float(pos_arr[0]), -100000.0, 100000.0)
		py = clampf(float(pos_arr[1]), -100000.0, 100000.0)
		pz = clampf(float(pos_arr[2]), -100000.0, 100000.0)
	var rx: float = 0.0
	var ry: float = 0.0
	var rz: float = 0.0
	var rot_arr = raw_bounds.get("rot", null)
	if rot_arr is Array and rot_arr.size() >= 3:
		rx = float(rot_arr[0])
		ry = float(rot_arr[1])
		rz = float(rot_arr[2])
	if shape_str == BOUNDS_SHAPE_CYLINDER:
		rx = 0.0
		rz = 0.0
	var has_ceiling: bool = true
	if shape_str == BOUNDS_SHAPE_BOX:
		if absf(rx) > 0.01 or absf(rz) > 0.01:
			has_ceiling = true
		elif raw_bounds.has("ceiling"):
			has_ceiling = bool(raw_bounds["ceiling"])
		else:
			has_ceiling = bool(def["ceiling"])
	var shrink_r0: float = DUEL_SHRINK_R0_DEFAULT
	if raw_bounds.has("shrink_r0"):
		shrink_r0 = float(raw_bounds["shrink_r0"])
	elif not legacy_box.is_empty() and float(legacy_box.get("duel_zone_r0", 0.0)) > 0.0:
		shrink_r0 = float(legacy_box.get("duel_zone_r0", DUEL_SHRINK_R0_DEFAULT))
	shrink_r0 = clampf(shrink_r0, DUEL_SHRINK_R0_MIN, DUEL_SHRINK_R0_MAX)
	var shrink_r_min: float = 0.0
	if raw_bounds.has("shrink_r_min"):
		shrink_r_min = float(raw_bounds["shrink_r_min"])
	elif not legacy_box.is_empty() and legacy_box.has("duel_zone_r_min"):
		shrink_r_min = float(legacy_box.get("duel_zone_r_min", 0.0))
	shrink_r_min = clampf(shrink_r_min, 0.0, shrink_r0)
	return {
		"enabled": bool(raw_bounds.get("enabled", def["enabled"])),
		"shape": shape_str,
		"pos": [px, py, pz],
		"size": [sx, sy, sz],
		"rot": [rx, ry, rz],
		"ceiling": has_ceiling,
		"fade_dist": clampf(float(raw_bounds.get("fade_dist", def["fade_dist"])), 5.0, 60.0),
		"duel_zone_mode": duel_mode_str,
		"shrink_r0": shrink_r0,
		"shrink_r_min": shrink_r_min
	}

static func get_bounds(data: Dictionary) -> Dictionary:
	var raw = data.get("bounds", {})
	return normalize_bounds(raw if raw is Dictionary else {}, data)

static func get_duel_zone_mode(data: Dictionary) -> String:
	return str(get_bounds(data).get("duel_zone_mode", DUEL_ZONE_MODE_WALL))

static func _resolve_bounds_params(bounds_dict: Dictionary) -> Dictionary:
	if bounds_dict.is_empty():
		return {
			"enabled": active_bounds_enabled,
			"shape": active_bounds_shape,
			"size": active_bounds_size,
			"ceiling": active_bounds_ceiling,
			"xf": active_bounds_transform,
			"inv_xf": active_bounds_inv_transform
		}
	var b := normalize_bounds(bounds_dict)
	var pos_arr: Array = b["pos"]
	var sz_arr: Array = b["size"]
	var rot_arr: Array = b["rot"]
	var pos := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	var sz := Vector3(float(sz_arr[0]), float(sz_arr[1]), float(sz_arr[2]))
	var rot_deg := Vector3(float(rot_arr[0]), float(rot_arr[1]), float(rot_arr[2]))
	var shape: String = str(b["shape"])
	var xf := make_bounds_transform(pos, rot_deg, shape)
	return {
		"enabled": bool(b["enabled"]),
		"shape": shape,
		"size": sz,
		"ceiling": bool(b["ceiling"]),
		"xf": xf,
		"inv_xf": xf.affine_inverse()
	}

static func _closest_point_on_ellipse_2d(p: Vector2, r: Vector2) -> Vector2:
	var rx: float = absf(r.x)
	var ry: float = absf(r.y)
	if rx <= 1e-5 or ry <= 1e-5:
		return Vector2.ZERO
	var ax: float = absf(p.x)
	var ay: float = absf(p.y)
	var q: float = (ax / rx) * (ax / rx) + (ay / ry) * (ay / ry)
	if q <= 1.0:
		return p
	var rx2: float = rx * rx
	var ry2: float = ry * ry
	var k0: float = rx * ax
	var k1: float = ry * ay
	var t_lo: float = 0.0
	var t_hi: float = maxf(k0, k1) * 2.0 + 1.0
	for _i in range(32):
		var v0: float = k0 / (t_hi + rx2)
		var v1: float = k1 / (t_hi + ry2)
		if v0 * v0 + v1 * v1 - 1.0 <= 0.0:
			break
		t_hi *= 2.0
	var t: float = clampf(maxf(rx * (ax - rx), ry * (ay - ry)), t_lo, t_hi)
	for _iter in range(32):
		var d0: float = t + rx2
		var d1: float = t + ry2
		var u0: float = k0 / d0
		var u1: float = k1 / d1
		var g: float = u0 * u0 + u1 * u1 - 1.0
		if absf(g) < 1e-10:
			break
		if g > 0.0:
			t_lo = t
		else:
			t_hi = t
		var dg: float = -2.0 * ((u0 * u0) / d0 + (u1 * u1) / d1)
		var t_next: float = (t - g / dg) if dg < -1e-18 else 0.5 * (t_lo + t_hi)
		if t_next <= t_lo or t_next >= t_hi:
			t = 0.5 * (t_lo + t_hi)
		else:
			t = t_next
	var cx: float = rx2 * ax / (t + rx2)
	var cy: float = ry2 * ay / (t + ry2)
	return Vector2(-cx if p.x < 0.0 else cx, -cy if p.y < 0.0 else cy)

static func _closest_point_on_ellipsoid_3d(p: Vector3, r: Vector3) -> Vector3:
	var rx: float = absf(r.x)
	var ry: float = absf(r.y)
	var rz: float = absf(r.z)
	if rx <= 1e-5 or ry <= 1e-5 or rz <= 1e-5:
		return Vector3.ZERO
	var ax: float = absf(p.x)
	var ay: float = absf(p.y)
	var az: float = absf(p.z)
	var q: float = (ax / rx) * (ax / rx) + (ay / ry) * (ay / ry) + (az / rz) * (az / rz)
	if q <= 1.0:
		return p
	var rx2: float = rx * rx
	var ry2: float = ry * ry
	var rz2: float = rz * rz
	var k0: float = rx * ax
	var k1: float = ry * ay
	var k2: float = rz * az
	var t_lo: float = 0.0
	var t_hi: float = maxf(k0, maxf(k1, k2)) * 2.0 + 1.0
	for _i in range(32):
		var v0: float = k0 / (t_hi + rx2)
		var v1: float = k1 / (t_hi + ry2)
		var v2: float = k2 / (t_hi + rz2)
		if v0 * v0 + v1 * v1 + v2 * v2 - 1.0 <= 0.0:
			break
		t_hi *= 2.0
	var t: float = clampf(maxf(rx * (ax - rx), maxf(ry * (ay - ry), rz * (az - rz))), t_lo, t_hi)
	for _iter in range(32):
		var d0: float = t + rx2
		var d1: float = t + ry2
		var d2: float = t + rz2
		var u0: float = k0 / d0
		var u1: float = k1 / d1
		var u2: float = k2 / d2
		var g: float = u0 * u0 + u1 * u1 + u2 * u2 - 1.0
		if absf(g) < 1e-10:
			break
		if g > 0.0:
			t_lo = t
		else:
			t_hi = t
		var dg: float = -2.0 * ((u0 * u0) / d0 + (u1 * u1) / d1 + (u2 * u2) / d2)
		var t_next: float = (t - g / dg) if dg < -1e-18 else 0.5 * (t_lo + t_hi)
		if t_next <= t_lo or t_next >= t_hi:
			t = 0.5 * (t_lo + t_hi)
		else:
			t = t_next
	var cx: float = rx2 * ax / (t + rx2)
	var cy: float = ry2 * ay / (t + ry2)
	var cz: float = rz2 * az / (t + rz2)
	return Vector3(-cx if p.x < 0.0 else cx, -cy if p.y < 0.0 else cy, -cz if p.z < 0.0 else cz)

static func get_point_outside_bounds_depth(world_pos: Vector3, bounds_dict: Dictionary = {}) -> float:
	var bp := _resolve_bounds_params(bounds_dict)
	if not bool(bp["enabled"]):
		return 0.0
	var local: Vector3 = (bp["inv_xf"] as Transform3D) * world_pos
	var h: Vector3 = (bp["size"] as Vector3) * 0.5
	var shape: String = str(bp["shape"])
	var has_ceiling: bool = bool(bp["ceiling"])
	if shape == BOUNDS_SHAPE_SPHERE:
		if h.x <= 1e-5 or h.y <= 1e-5 or h.z <= 1e-5:
			return local.length()
		var q: float = (local.x / h.x) * (local.x / h.x) + (local.y / h.y) * (local.y / h.y) + (local.z / h.z) * (local.z / h.z)
		if q <= 1.0:
			return 0.0
		return local.distance_to(_closest_point_on_ellipsoid_3d(local, h))
	if shape == BOUNDS_SHAPE_CYLINDER:
		var dy_cyl: float = maxf(absf(local.y) - h.y, 0.0)
		var p2 := Vector2(local.x, local.z)
		var c2 := _closest_point_on_ellipse_2d(p2, Vector2(h.x, h.z))
		var dxz: float = p2.distance_to(c2)
		return sqrt(dxz * dxz + dy_cyl * dy_cyl)
	var dx: float = maxf(absf(local.x) - h.x, 0.0)
	var dz: float = maxf(absf(local.z) - h.z, 0.0)
	var dy: float = maxf(absf(local.y) - h.y, 0.0) if has_ceiling else maxf(-h.y - local.y, 0.0)
	return Vector3(dx, dy, dz).length()

static func is_point_inside_bounds(world_pos: Vector3, margin: float = 0.0, bounds_dict: Dictionary = {}) -> bool:
	var bp := _resolve_bounds_params(bounds_dict)
	if not bool(bp["enabled"]):
		return true
	var m: float = maxf(margin, 0.0)
	var local: Vector3 = (bp["inv_xf"] as Transform3D) * world_pos
	var h: Vector3 = (bp["size"] as Vector3) * 0.5
	var shape: String = str(bp["shape"])
	var has_ceiling: bool = bool(bp["ceiling"])
	if shape == BOUNDS_SHAPE_SPHERE:
		var irx: float = maxf(h.x - m, 0.0)
		var iry: float = maxf(h.y - m, 0.0)
		var irz: float = maxf(h.z - m, 0.0)
		if irx <= 1e-5 or iry <= 1e-5 or irz <= 1e-5:
			return local.length_squared() <= 1e-8
		var q: float = (local.x / irx) * (local.x / irx) + (local.y / iry) * (local.y / iry) + (local.z / irz) * (local.z / irz)
		return q <= 1.0 + 1e-5
	if shape == BOUNDS_SHAPE_CYLINDER:
		var irx_c: float = maxf(h.x - m, 0.0)
		var ihy_c: float = maxf(h.y - m, 0.0)
		var irz_c: float = maxf(h.z - m, 0.0)
		if absf(local.y) > ihy_c + 1e-5:
			return false
		if irx_c <= 1e-5 or irz_c <= 1e-5:
			return Vector2(local.x, local.z).length_squared() <= 1e-8
		var qc: float = (local.x / irx_c) * (local.x / irx_c) + (local.z / irz_c) * (local.z / irz_c)
		return qc <= 1.0 + 1e-5
	var ihx: float = maxf(h.x - m, 0.0)
	var ihy: float = maxf(h.y - m, 0.0)
	var ihz: float = maxf(h.z - m, 0.0)
	if absf(local.x) > ihx + 1e-5 or absf(local.z) > ihz + 1e-5:
		return false
	if has_ceiling:
		return absf(local.y) <= ihy + 1e-5
	return local.y >= -ihy - 1e-5

static func clamp_point_inside_bounds(world_pos: Vector3, margin: float = 0.0, bounds_dict: Dictionary = {}) -> Vector3:
	var bp := _resolve_bounds_params(bounds_dict)
	if not bool(bp["enabled"]):
		return world_pos
	var m: float = maxf(margin, 0.0)
	var xf: Transform3D = bp["xf"] as Transform3D
	var local: Vector3 = (bp["inv_xf"] as Transform3D) * world_pos
	var h: Vector3 = (bp["size"] as Vector3) * 0.5
	var shape: String = str(bp["shape"])
	var has_ceiling: bool = bool(bp["ceiling"])
	if shape == BOUNDS_SHAPE_SPHERE:
		var ir := Vector3(maxf(h.x - m, 0.0), maxf(h.y - m, 0.0), maxf(h.z - m, 0.0))
		if ir.x <= 1e-5 or ir.y <= 1e-5 or ir.z <= 1e-5:
			return xf.origin
		return xf * _closest_point_on_ellipsoid_3d(local, ir)
	if shape == BOUNDS_SHAPE_CYLINDER:
		var irx_c: float = maxf(h.x - m, 0.0)
		var ihy_c: float = maxf(h.y - m, 0.0)
		var irz_c: float = maxf(h.z - m, 0.0)
		var cy_c: float = clampf(local.y, -ihy_c, ihy_c)
		var c2 := Vector2.ZERO if (irx_c <= 1e-5 or irz_c <= 1e-5) else _closest_point_on_ellipse_2d(Vector2(local.x, local.z), Vector2(irx_c, irz_c))
		return xf * Vector3(c2.x, cy_c, c2.y)
	var ihx: float = maxf(h.x - m, 0.0)
	var ihy: float = maxf(h.y - m, 0.0)
	var ihz: float = maxf(h.z - m, 0.0)
	var cx: float = clampf(local.x, -ihx, ihx)
	var cz: float = clampf(local.z, -ihz, ihz)
	var cy: float = clampf(local.y, -ihy, ihy) if has_ceiling else maxf(local.y, -ihy)
	return xf * Vector3(cx, cy, cz)

const GOAL_KEEP_OUT_RADIUS: float = 4.5
const BALL_KEEP_OUT_RADIUS: float = 2.2
const KEEP_OUT: Array = []
static var active_keep_out: Array = [
	[Vector3(0.0, 7.5, -40.0), GOAL_KEEP_OUT_RADIUS],
	[Vector3(0.0, 7.5, 40.0), GOAL_KEEP_OUT_RADIUS],
	[Vector3(0.0, 7.5, 0.0), BALL_KEEP_OUT_RADIUS],
	[Vector3(0.0, 7.5, -10.0), BALL_KEEP_OUT_RADIUS],
	[Vector3(0.0, 7.5, 10.0), BALL_KEEP_OUT_RADIUS]
]

static func update_keep_out_zones(goal_blue_pos: Vector3, goal_orange_pos: Vector3, ball_spawns_dict: Dictionary) -> void:
	if active_map_type != MAP_TYPE_FOOTBALL:
		active_keep_out = []
		return
	var zones: Array = [
		[goal_blue_pos, GOAL_KEEP_OUT_RADIUS],
		[goal_orange_pos, GOAL_KEEP_OUT_RADIUS]
	]
	for k in ["start", "blue", "orange"]:
		if ball_spawns_dict.has(k):
			var bp = ball_spawns_dict[k]
			if bp is Vector3:
				zones.append([bp, BALL_KEEP_OUT_RADIUS])
			elif bp is Array and bp.size() >= 3:
				zones.append([Vector3(float(bp[0]), float(bp[1]), float(bp[2])), BALL_KEEP_OUT_RADIUS])
	active_keep_out = zones

const MAP_TYPE_FOOTBALL := "football"
const MAP_TYPE_DUEL := "duel"
const MAP_TYPE_FREEZE := "freeze"
const MAP_TYPE_FREE_FLIGHT := "free_flight"

static var pending_mode: String = ""
static var pending_path: String = ""
static var pending_name: String = ""
static var pending_map_type: String = MAP_TYPE_FOOTBALL
static var pending_world_mode: String = ""
static var pending_simple_flight: bool = false
static var active_map_type: String = MAP_TYPE_FOOTBALL
static var pending_json: String = ""

static func default_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").path_join("custom_maps")
	return OS.get_executable_path().get_base_dir().path_join("maps")

static var _cached_maps_dir: String = ""

static func _sanitize_workshop_cfg() -> void:
	if not FileAccess.file_exists(CFG):
		return
	var cfg := ConfigFile.new()
	if cfg.load(CFG) != OK:
		return
	if cfg.has_section_key("editor", "templates"):
		cfg.erase_section_key("editor", "templates")
		cfg.save(CFG)

static func maps_dir() -> String:
	if _cached_maps_dir != "" and DirAccess.dir_exists_absolute(_cached_maps_dir):
		return _cached_maps_dir
	_sanitize_workshop_cfg()
	var d := ""
	var cfg := _get_pref_cfg()
	d = str(cfg.get_value("paths", "maps_dir", ""))
	if d == "":
		d = default_dir()
	DirAccess.make_dir_recursive_absolute(d)
	if not DirAccess.dir_exists_absolute(d):
		d = "user://maps"
		DirAccess.make_dir_recursive_absolute(d)
	_cached_maps_dir = d
	return _cached_maps_dir

static func real_dir() -> String:
	return ProjectSettings.globalize_path(maps_dir())

static var _pref_cfg: ConfigFile = null

static func _get_pref_cfg() -> ConfigFile:
	if _pref_cfg == null:
		_sanitize_workshop_cfg()
		_pref_cfg = ConfigFile.new()
		_pref_cfg.load(CFG)
	return _pref_cfg

static func set_maps_dir(p: String) -> void:
	_cached_maps_dir = p
	invalidate_maps_cache()
	var cfg := _get_pref_cfg()
	cfg.set_value("paths", "maps_dir", p)
	cfg.save(CFG)

static func pref_get(section: String, key: String, default_value):
	return _get_pref_cfg().get_value(section, key, default_value)

static func pref_save() -> void:
	if _pref_cfg != null:
		_pref_cfg.save(CFG)

static func pref_set(section: String, key: String, value, auto_save: bool = true) -> void:
	var cfg := _get_pref_cfg()
	cfg.set_value(section, key, value)
	if auto_save:
		cfg.save(CFG)

static func safe_filename(map_name: String) -> String:
	var s := map_name.strip_edges()
	for ch in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", "."]:
		s = s.replace(ch, "_")
	if s.is_empty():
		s = "map"
	return s

static func unique_path(map_name: String) -> String:
	var dir := maps_dir()
	var base := safe_filename(map_name)
	var p := "%s/%s.%s" % [dir, base, EXT]
	var i := 1
	while FileAccess.file_exists(p):
		p = "%s/%s_%d.%s" % [dir, base, i, EXT]
		i += 1
	return p

static func normalize_map_type(mt: String) -> String:
	var low: String = mt.strip_edges().to_lower()
	if low == MAP_TYPE_DUEL:
		return MAP_TYPE_DUEL
	if low == MAP_TYPE_FREEZE:
		return MAP_TYPE_FREEZE
	if low == MAP_TYPE_FREE_FLIGHT:
		return MAP_TYPE_FREE_FLIGHT
	return MAP_TYPE_FOOTBALL

static func get_map_type(data_or_meta: Dictionary) -> String:
	return normalize_map_type(str(data_or_meta.get("map_type", MAP_TYPE_FOOTBALL)))

static func new_map(map_name: String, creator: String, map_type: String = MAP_TYPE_FOOTBALL, world_mode: String = WORLD_MODE_OPEN) -> Dictionary:
	var mt := normalize_map_type(map_type)
	var wm := WORLD_MODE_OPEN if world_mode == WORLD_MODE_OPEN else WORLD_MODE_ARENA
	var aid: String = BUILTIN_AUTHOR_ID if creator.strip_edges().to_upper() == "OBI-FPV" else AuthorCrypto.get_my_author_id()
	var d := {"version": FORMAT_VERSION, "map_type": mt, "world_mode": wm, "name": map_name.strip_edges(), "creator": creator, "author_id": aid, "created": int(Time.get_unix_time_from_system()), "description": "", "protected": true, "objects": []}
	if wm == WORLD_MODE_OPEN:
		d["bounds"] = get_default_bounds()
	return d

static func _log_map(lvl: StringName, event: String, data: Dictionary = {}) -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		_log_map.call_deferred(lvl, event, data.duplicate(true))
		return
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gl: Node = (ml as SceneTree).root.get_node_or_null("GameLog")
		if gl != null:
			gl.call(lvl, &"MAP", event, data)

static func read_map(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_log_map(&"warn", "map_file_missing", {"path": path})
		return {}
	if opt2_is_obi_file(path):
		return opt2_read_obi(path)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_log_map(&"error", "map_read_open_failed", {"path": path, "err": FileAccess.get_open_error()})
		return {}
	var txt := f.get_as_text().strip_edges()
	f.close()
	if txt.is_empty():
		_log_map(&"warn", "map_file_empty", {"path": path})
		return {}
	var data = JSON.parse_string(txt)
	if typeof(data) != TYPE_DICTIONARY:
		_log_map(&"error", "map_json_parse_failed", {"path": path})
		return {}
	var d: Dictionary = data
	if not d.has("creator") or not d.has("name") or not (d.get("objects") is Array):
		_log_map(&"warn", "map_json_invalid_schema", {"path": path})
		return {}
	var csha: String = str(d.get("_content_sha", d.get("content_sha", "")))
	if csha.is_empty():
		csha = compute_fallback_content_sha(path, d)
	var aid: String = str(d.get("_author_id", d.get("author_id", "")))
	if aid.is_empty():
		aid = compute_fallback_author_id(str(d.get("creator", "")), d, path)
	d["_content_sha"] = csha
	d["content_sha"] = csha
	d["_author_id"] = aid
	d["author_id"] = aid
	if d.has("decals"):
		var cln_decals: Array = clean_decals_array(d["decals"])
		if cln_decals.is_empty():
			d.erase("decals")
		else:
			d["decals"] = cln_decals
	return d

## Ник создателя неизменяем: при записи берётся из уже существующего файла.
static func write_map(path: String, data: Dictionary, compact: bool = false, compile: bool = false) -> bool:
	maps_dir()
	var big: bool = compact or (data.get("objects", []) as Array).size() > 5000
	var old: Dictionary = {} if big else read_map(path)
	var old_meta: Dictionary = ObiContainer.read_file_meta(path) if FileAccess.file_exists(path) else {}
	if not old.is_empty():
		data["creator"] = old["creator"]
		data["created"] = old.get("created", data.get("created", 0))
	elif not old_meta.is_empty():
		if old_meta.has("creator"):
			data["creator"] = str(old_meta["creator"])
		if old_meta.has("created"):
			data["created"] = int(old_meta["created"])
	var aid: String = str(old_meta.get("author_id", ""))
	if aid.is_empty():
		aid = str(data.get("author_id", data.get("_author_id", "")))
	if aid.is_empty():
		aid = BUILTIN_AUTHOR_ID if str(data.get("creator", "")).strip_edges().to_upper() == "OBI-FPV" else AuthorCrypto.get_my_author_id()
	data["author_id"] = aid
	data["description"] = str(data.get("description", "")).substr(0, DESC_MAX)
	data["version"] = opt2_version_for(data)
	if opt2_wants_container(data):
		return opt2_write_container(path, data)
	for oo in (data.get("objects", []) as Array):
		var ov = (oo as Dictionary).get("v")
		if ov is PackedFloat32Array:
			var pv: PackedFloat32Array = ov
			var ar: Array = []
			ar.resize(pv.size())
			for ii in range(pv.size()):
				ar[ii] = snappedf(pv[ii], 0.0002)
			(oo as Dictionary)["v"] = ar
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_log_map(&"error", "map_write_open_failed", {"path": path, "err": FileAccess.get_open_error()})
		return false
	var opt_txt: String = JSON.stringify(data, "" if big else "\t")
	f.store_string(opt_txt)
	f.close()
	if compile and (data.get("objects", []) as Array).size() >= OPT_COMPILE_MIN:
		opt_compile_write(path, opt_txt)
	var fb_sha := compute_fallback_content_sha(path, data)
	data["content_sha"] = fb_sha
	data["_content_sha"] = fb_sha
	invalidate_maps_cache(path)
	_log_map(&"debug", "map_write_ok", {"path": path, "objects": (data.get("objects", []) as Array).size()})
	return true

const OPT_COMPILE_MIN := 0
const OPT_FORMAT_V3 := 3
const OPT_SIDECAR_EXT := "obic"

static func opt_sidecar_path(path: String) -> String:
	return path.get_basename() + "." + OPT_SIDECAR_EXT

const OPT2_CONT_MIN_OBJS := 5000
static var opt2_bp_container: bool = false

static func opt2_is_obi_file(path: String) -> bool:
	var h := FileAccess.open(path, FileAccess.READ)
	if h == null:
		return false
	var m: PackedByteArray = h.get_buffer(4)
	h.close()
	return ObiContainer.is_container(m)

static func opt2_wants_container(_data: Dictionary) -> bool:
	return true

static func opt2_flat_to_soup(flat) -> PackedVector3Array:
	var n: int = flat.size() / 3
	var out := PackedVector3Array()
	out.resize(n)
	for i in range(n):
		out[i] = Vector3(float(flat[i * 3]), float(flat[i * 3 + 1]), float(flat[i * 3 + 2]))
	return out

static func opt2_soup_to_flat(soup: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(soup.size() * 3)
	for i in range(soup.size()):
		out[i * 3] = soup[i].x
		out[i * 3 + 1] = soup[i].y
		out[i * 3 + 2] = soup[i].z
	return out

static func _quantize_obj_dict(o: Dictionary) -> Dictionary:
	var oc: Dictionary = o
	var copied := false
	var ov = oc.get("v")
	if ov is PackedFloat32Array or ov is Array:
		if ov.size() >= 9 and ov.size() % 3 == 0:
			oc = oc.duplicate()
			copied = true
			oc.erase("v")
			oc["vq"] = ObiContainer.quantize_soup(opt2_flat_to_soup(ov))
		elif ov is Array:
			oc = oc.duplicate()
			copied = true
			oc["v"] = PackedFloat32Array(ov)
	var puv = oc.get("paint_uv")
	if puv is Array:
		if not copied:
			oc = oc.duplicate()
			copied = true
		oc["paint_uv"] = PackedFloat32Array(puv)
	if oc.get("parts") is Array:
		if not copied:
			oc = oc.duplicate()
			copied = true
		oc["parts"] = _quantize_obj_list(oc["parts"] as Array)
	return oc

static func _quantize_obj_list(src: Array) -> Array:
	var objs: Array = []
	objs.resize(src.size())
	for i in range(src.size()):
		var o = src[i]
		if o is Dictionary:
			objs[i] = _quantize_obj_dict(o as Dictionary)
		else:
			objs[i] = o
	return objs

static func _dequantize_obj_dict(o: Dictionary) -> void:
	if o.has("vq"):
		var q = o["vq"]
		o.erase("vq")
		if q is Dictionary:
			o["v"] = opt2_soup_to_flat(ObiContainer.dequantize_soup(q))
	if o.get("parts") is Array:
		_dequantize_obj_list(o["parts"] as Array)

static func _dequantize_obj_list(objs: Array) -> void:
	for i in range(objs.size()):
		var o = objs[i]
		if o is Dictionary:
			_dequantize_obj_dict(o as Dictionary)

static func opt2_write_container(path: String, data: Dictionary) -> bool:
	Opt2Prof.b("io.write")
	var ok: bool = _opt2_write_container(path, data)
	Opt2Prof.e("io.write")
	return ok

static func _opt2_write_container(path: String, data: Dictionary) -> bool:
	var objs: Array = _quantize_obj_list(data.get("objects", []))
	var pl: Dictionary = data.duplicate()
	for tmp_k in ["_sig_status", "_author_id", "_content_sha", "_protected", "_foreign_lock"]:
		pl.erase(tmp_k)
	var want_protect: bool = bool(data.get("protected", false))
	if want_protect:
		pl["protected"] = true
	else:
		pl.erase("protected")
	if pl.has("decals"):
		var cln_decals_w: Array = clean_decals_array(pl["decals"])
		if cln_decals_w.is_empty():
			pl.erase("decals")
		else:
			pl["decals"] = cln_decals_w
	pl["objects"] = objs
	if pl.get("parts") is Dictionary:
		var parts_copy: Dictionary = (pl["parts"] as Dictionary).duplicate()
		for pid in parts_copy:
			if parts_copy[pid] is Dictionary:
				var pd: Dictionary = (parts_copy[pid] as Dictionary).duplicate()
				if pd.get("objs") is Array:
					pd["objs"] = _quantize_obj_list(pd["objs"] as Array)
				parts_copy[pid] = pd
		pl["parts"] = parts_copy
	if pl.get("hotbar") is Array:
		var hb_src: Array = pl["hotbar"]
		var hb_out: Array = []
		hb_out.resize(hb_src.size())
		for hi in range(hb_src.size()):
			var h_it = hb_src[hi]
			if h_it is Dictionary and (h_it as Dictionary).get("tpl") is Dictionary:
				var hd: Dictionary = (h_it as Dictionary).duplicate()
				var td: Dictionary = (hd["tpl"] as Dictionary).duplicate()
				if td.get("objects") is Array:
					td["objects"] = _quantize_obj_list(td["objects"] as Array)
				hd["tpl"] = td
				hb_out[hi] = hd
			else:
				hb_out[hi] = h_it
		pl["hotbar"] = hb_out
	var aid: String = str(data.get("author_id", data.get("_author_id", "")))
	if aid.is_empty():
		aid = BUILTIN_AUTHOR_ID if str(data.get("creator", "")).strip_edges().to_upper() == "OBI-FPV" else AuthorCrypto.get_my_author_id()
	pl["author_id"] = aid
	var meta := {"name": str(data.get("name", "")), "creator": str(data.get("creator", "")), "author_id": aid, "map_type": get_map_type(data), "count": objs.size(), "created": int(data.get("created", 0)), "description": str(data.get("description", "")).substr(0, DESC_MAX), "protected": want_protect}
	var sign_key: CryptoKey = AuthorCrypto.get_or_create_key() if want_protect else null
	var bytes: PackedByteArray = ObiContainer.pack("map", pl, meta, sign_key)
	if bytes.is_empty():
		_log_map(&"error", "map_obi_pack_failed", {"path": path})
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_log_map(&"error", "map_obi_write_open_failed", {"path": path, "err": FileAccess.get_open_error()})
		return false
	f.store_buffer(bytes)
	f.close()
	var sc := opt_sidecar_path(path)
	if FileAccess.file_exists(sc):
		DirAccess.remove_absolute(sc)
	var written_meta := ObiContainer.read_file_meta(path)
	var w_sha := str(written_meta.get("content_sha", ""))
	if w_sha.is_empty():
		w_sha = compute_fallback_content_sha(path, data)
	data["content_sha"] = w_sha
	data["_content_sha"] = w_sha
	invalidate_maps_cache(path)
	_log_map(&"debug", "map_obi_write_ok", {"path": path, "objects": objs.size(), "bytes": bytes.size()})
	return true

static func opt2_read_obi(path: String) -> Dictionary:
	Opt2Prof.b("io.read")
	var r: Dictionary = _opt2_read_obi(path)
	Opt2Prof.e("io.read")
	return r

static func _opt2_read_obi(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_log_map(&"error", "map_obi_read_open_failed", {"path": path, "err": FileAccess.get_open_error()})
		return {}
	if f.get_length() > ObiContainer.MAX_FILE:
		_log_map(&"warn", "map_obi_too_large", {"path": path, "size": f.get_length()})
		f.close()
		return {}
	var bytes: PackedByteArray = f.get_buffer(f.get_length())
	f.close()
	var u: Dictionary = ObiContainer.unpack(bytes)
	if not bool(u["ok"]) or str(u["kind"]) != "map":
		_log_map(&"error", "map_obi_unpack_failed", {"path": path, "kind": str(u.get("kind", "")), "ok": bool(u.get("ok", false))})
		return {}
	var d: Dictionary = u["payload"]
	if not d.has("creator") or not d.has("name") or not (d.get("objects") is Array):
		_log_map(&"warn", "map_obi_invalid_schema", {"path": path})
		return {}
	if d.has("parts") and d["parts"] is Dictionary:
		var pd_map: Dictionary = d["parts"]
		for pid in pd_map:
			if pd_map[pid] is Dictionary and (pd_map[pid] as Dictionary).get("objs") is Array:
				_dequantize_obj_list((pd_map[pid] as Dictionary)["objs"] as Array)
		var part_err: String = PartLib.validate(pd_map)
		if part_err != "":
			_log_map(&"warn", "map_obi_parts_invalid", {"path": path, "err": part_err})
			return {}
	if d.get("hotbar") is Array:
		for h_it in (d["hotbar"] as Array):
			if h_it is Dictionary and (h_it as Dictionary).get("tpl") is Dictionary:
				var td: Dictionary = (h_it as Dictionary)["tpl"]
				if td.get("objects") is Array:
					_dequantize_obj_list(td["objects"] as Array)
	if d.has("textures"):
		if d["textures"] is Dictionary:
			TextureLib.validate(d["textures"], true)
		else:
			d.erase("textures")
	if d.has("decals"):
		var cln_decals_r: Array = clean_decals_array(d["decals"])
		if cln_decals_r.is_empty():
			d.erase("decals")
		else:
			d["decals"] = cln_decals_r
	var objs: Array = d["objects"]
	if not opt2_no_limit and objs.size() > MAX_OBJECTS:
		_log_map(&"warn", "map_obi_too_many_objects", {"path": path, "count": objs.size()})
		return {}
	_dequantize_obj_list(objs)
	var meta_d: Dictionary = u.get("meta", {}) if u.get("meta") is Dictionary else {}
	var csha: String = str(u.get("content_sha", ""))
	if csha.is_empty():
		csha = str(meta_d.get("content_sha", d.get("content_sha", "")))
	if csha.is_empty():
		csha = compute_fallback_content_sha(path, d)
	var aid: String = str(u.get("author_id", ""))
	if aid.is_empty():
		aid = str(meta_d.get("author_id", d.get("author_id", "")))
	if aid.is_empty():
		aid = compute_fallback_author_id(str(d.get("creator", "")), d, path)
	d["_sig_status"] = str(u.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
	d["_author_id"] = aid
	d["author_id"] = aid
	d["_content_sha"] = csha
	d["content_sha"] = csha
	d["protected"] = bool(meta_d.get("protected", d.get("protected", false)))
	return d

static func opt2_bp_payload(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var bytes: PackedByteArray = f.get_buffer(mini(f.get_length(), BP_MAX_BYTES))
	f.close()
	var u: Dictionary = ObiContainer.unpack(bytes)
	if not bool(u["ok"]) or str(u["kind"]) != "part":
		return {}
	var pl: Dictionary = u["payload"]
	if pl.get("bp") is Dictionary:
		return pl["bp"]
	return {}

static func _opt_src_sig(path: String) -> Array:
	var sf := FileAccess.open(path, FileAccess.READ)
	if sf == null:
		return []
	var n: int = sf.get_length()
	sf.close()
	return [n, FileAccess.get_modified_time(path)]

## Компиляция: рядом с .obimap пишется .obic (var + zstd). JSON не меняется и остаётся источником истины.
static func opt_compile_write(path: String, txt: String) -> bool:
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var sig: Array = _opt_src_sig(path)
	if sig.is_empty():
		return false
	var cf := FileAccess.open_compressed(opt_sidecar_path(path), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if cf == null:
		return false
	var fmt: int = OPT_FORMAT_V3
	var ppts = (parsed as Dictionary).get("parts")
	if ppts is Dictionary and not (ppts as Dictionary).is_empty():
		fmt = OPT2_FORMAT_PARTS
	cf.store_var({"fmt": fmt, "src_len": sig[0], "src_mtime": sig[1], "data": parsed})
	cf.close()
	return true

## Для игры: компилированный блок, если он совпадает с JSON по длине и времени; иначе обычный read_map.
static func opt_read_compiled(path: String) -> Dictionary:
	var sp := opt_sidecar_path(path)
	if FileAccess.file_exists(sp):
		var sig: Array = _opt_src_sig(path)
		if not sig.is_empty():
			var cf := FileAccess.open_compressed(sp, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
			if cf != null:
				var c = cf.get_var()
				cf.close()
				if c is Dictionary and (int(c.get("fmt", 0)) == OPT_FORMAT_V3 or int(c.get("fmt", 0)) == OPT2_FORMAT_PARTS) and int(c.get("src_len", -1)) == int(sig[0]) and int(c.get("src_mtime", -1)) == int(sig[1]):
					var d = c.get("data")
					if d is Dictionary and d.has("creator") and d.has("name") and d.get("objects") is Array:
						opt2_norm_parts(d)
						return d
	var rm: Dictionary = read_map(path)
	opt2_norm_parts(rm)
	return rm

static func opt_parse_net(js: String) -> Dictionary:
	var parsed = JSON.parse_string(js)
	if parsed is Dictionary and parsed.get("objects") is Array:
		opt2_norm_parts(parsed)
		return parsed
	_log_map(&"warn", "map_net_parse_failed", {"len": js.length()})
	return {}

static func opt2_norm_parts(d: Dictionary) -> void:
	if d.has("parts") and not (d["parts"] is Dictionary):
		d.erase("parts")
	if d.has("decals"):
		var cln_decals_n: Array = clean_decals_array(d["decals"])
		if cln_decals_n.is_empty():
			d.erase("decals")
		else:
			d["decals"] = cln_decals_n

## Загрузка: привязывает PartLib к словарю деталей карты. Возврат "" = ок, иначе предупреждение (детали отброшены).
static func opt2_parts_setup(data: Dictionary) -> String:
	var pt = data.get("parts")
	var out_warn := ""
	if pt == null:
		PartLib.set_parts({})
	elif not (pt is Dictionary):
		data.erase("parts")
		PartLib.set_parts({})
		out_warn = I18nScript.t("Parts block corrupted: parts not loaded")
	else:
		var err: String = PartLib.validate(pt)
		if err != "":
			var empty := {}
			data["parts"] = empty
			PartLib.set_parts(empty)
			out_warn = I18nScript.t("Parts not loaded: ") + err
		else:
			PartLib.set_parts(pt)
	var tw := opt2_textures_setup(data)
	if out_warn == "" and tw != "":
		out_warn = tw
	return out_warn

static func opt2_textures_setup(data: Dictionary) -> String:
	TextureStore.ensure_loader_hook()
	var tx = data.get("textures")
	if tx == null:
		TextureLib.set_textures({})
		return ""
	if not (tx is Dictionary):
		data.erase("textures")
		TextureLib.set_textures({})
		return I18nScript.t("Textures block corrupted: textures not loaded")
	var err: String = TextureLib.validate(tx, is_runtime_game_mode())
	if err != "":
		var empty := {}
		data["textures"] = empty
		TextureLib.set_textures(empty)
		return I18nScript.t("Textures not loaded: ") + err
	TextureLib.set_textures(tx as Dictionary)
	return ""

static func opt2_ensure_textures(data: Dictionary) -> Dictionary:
	TextureStore.ensure_loader_hook()
	var tx = data.get("textures")
	if not (tx is Dictionary):
		tx = {}
		data["textures"] = tx
	TextureLib.set_textures(tx as Dictionary)
	return tx as Dictionary

## Редактор: гарантирует data["parts"] и привязывает PartLib к нему.
static func opt2_ensure_parts(data: Dictionary) -> Dictionary:
	var pt = data.get("parts")
	if not (pt is Dictionary):
		pt = {}
		data["parts"] = pt
	PartLib.set_parts(pt)
	return pt

static func opt2_inst_count(objs: Array) -> int:
	var n := 0
	for o in objs:
		if o is Dictionary and str((o as Dictionary).get("type", "")) == "inst":
			n += 1
	return n

static func opt2_version_for(data: Dictionary) -> int:
	var pt = data.get("parts")
	if pt is Dictionary and not (pt as Dictionary).is_empty():
		return OPT2_PARTS_VERSION
	var v := int(data.get("version", FORMAT_VERSION))
	return FORMAT_VERSION if v >= OPT2_PARTS_VERSION else v

static func opt2_build_inst(o: Dictionary, with_collision: bool, ghost: bool, editor: bool, grid: bool = true) -> Node3D:
	Opt2Prof.b("inst.build")
	var id := str(o.get("part", ""))
	var body: Node3D
	if with_collision:
		body = StaticBody3D.new()
	else:
		body = Node3D.new()
	body.name = "Obj"
	var sc := clamp_obj_scale(str(o.get("type", "block")), vec3(o.get("scale"), Vector3.ONE))
	var raw_ltid: String = lib_tex_of(o)
	var override_paint: bool = (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var has_own_paint := (not override_paint) and has_own_paint_data(o)
	var ltid := "" if has_own_paint else raw_ltid
	if PartLib.has_part(id):
		var exp_objs: Array = PartLib.expand(id)
		var inst_is_glass := is_glass_of(o)
		var parts_painted := (not inst_is_glass) and (not has_own_paint) and (not override_paint) and _parts_have_paint(exp_objs)
		var pms: Dictionary = PartLib.meshes_for(id)
		var pm_op: ArrayMesh = pms["opaque"]
		var pm_gl: ArrayMesh = pms["glass"]
		var has_op: bool = pm_op != null and pm_op.get_surface_count() > 0
		var has_gl: bool = pm_gl != null and pm_gl.get_surface_count() > 0
		var col := glass_color_of(o) if (o.has("color") or inst_is_glass) else Color.WHITE
		if ghost:
			col.a = 0.45
		if has_op:
			var mi := MeshInstance3D.new()
			mi.name = "Obj"
			mi.mesh = pm_op
			mi.transform = Transform3D(Basis.from_scale(sc), Vector3.ZERO)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if inst_is_glass:
				mi.material_override = get_glass_material(col, true, not ghost)
			else:
				var mat := StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = true
				mat.albedo_color = col
				mat.roughness = 0.8
				if col.a < 0.999:
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				if (editor or grid) and pm_op.surface_get_array_len(0) <= 10000:
					var vsm := grid_material_vc(4)
					_fit_shell(vsm, pm_op.get_aabb())
					mat.next_pass = vsm
				mi.material_override = mat
				if has_own_paint:
					apply_painted_material_to_mesh(mi, o, sc, "inst", col, ghost, grid and not ghost, not editor and not ghost, null, editor)
				elif parts_painted:
					mi.visible = false
				elif ltid != "":
					var l_tint: Color = col if bool(o.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, col.a)
					var l_sc: float = clampf(float(o.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
					var l_rand: bool = bool(o.get("tex_random", true))
					var smat_lib := TextureLib.get_object_material(ltid, l_tint, l_sc, is_gloss_of(o), clampf(float(o.get("glow", 0.0)), 0.0, 100.0), col.a < 0.999 or ghost, false, false, not editor and not ghost, l_rand, tex_rot_of(o), editor)
					if smat_lib != null:
						mi.material_override = smat_lib
			if opt_vis_enabled and not editor and not ghost:
				var pm_bb := pm_op.get_aabb()
				var pm_d := maxf(pm_bb.size.x * sc.x, maxf(pm_bb.size.y * sc.y, pm_bb.size.z * sc.z))
				var vis_end := opt_vis_end(pm_d)
				if vis_end > 0.0:
					mi.visibility_range_end = vis_end
					mi.visibility_range_end_margin = OPT_VIS_MARGIN
			body.add_child(mi)
		if has_gl:
			var gmi := MeshInstance3D.new()
			gmi.name = "GlassMesh" if has_op else "Obj"
			gmi.mesh = pm_gl
			gmi.transform = Transform3D(Basis.from_scale(sc), Vector3.ZERO)
			gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			gmi.material_override = get_glass_material(col, true, not ghost)
			if opt_vis_enabled and not editor and not ghost:
				var gl_bb := pm_gl.get_aabb()
				var gl_d := maxf(gl_bb.size.x * sc.x, maxf(gl_bb.size.y * sc.y, gl_bb.size.z * sc.z))
				var gl_vis := opt_vis_end(gl_d)
				if gl_vis > 0.0:
					gmi.visibility_range_end = gl_vis
					gmi.visibility_range_end_margin = OPT_VIS_MARGIN
			body.add_child(gmi)

		if parts_painted:
			for sub_obj in exp_objs:
				if sub_obj is Dictionary and has_own_paint_data(sub_obj):
					var p_vis := build_object(sub_obj, false, ghost, grid, editor)
					p_vis.position = sc * vec3(sub_obj.get("pos"), Vector3.ZERO)
					p_vis.basis = Basis.from_scale(sc) * Basis.from_euler(vec3(sub_obj.get("rot"), Vector3.ZERO) * (PI / 180.0))
					body.add_child(p_vis)

		if with_collision:
			for sh in PartLib.shapes_for(id):
				var shd: Dictionary = sh
				var cs := CollisionShape3D.new()
				var orig_shape: Shape3D = shd["shape"]
				var sh_xf: Transform3D = shd["xf"]
				if is_equal_approx(sc.x, 1.0) and is_equal_approx(sc.y, 1.0) and is_equal_approx(sc.z, 1.0):
					cs.shape = orig_shape
					cs.transform = sh_xf
				elif orig_shape is BoxShape3D:
					var bs := BoxShape3D.new()
					bs.size = (orig_shape as BoxShape3D).size * sc
					cs.shape = bs
					cs.transform = Transform3D(sh_xf.basis, sh_xf.origin * sc)
				elif orig_shape is SphereShape3D:
					var ss := SphereShape3D.new()
					ss.radius = (orig_shape as SphereShape3D).radius * maxf(sc.x, maxf(sc.y, sc.z))
					cs.shape = ss
					cs.transform = Transform3D(sh_xf.basis, sh_xf.origin * sc)
				elif orig_shape is ConvexPolygonShape3D:
					var cv := ConvexPolygonShape3D.new()
					var pts := (orig_shape as ConvexPolygonShape3D).points.duplicate()
					for pi in range(pts.size()):
						pts[pi] *= sc
					cv.points = pts
					cs.shape = cv
					cs.transform = Transform3D(sh_xf.basis, sh_xf.origin * sc)
				elif orig_shape is ConcavePolygonShape3D:
					var ccv := ConcavePolygonShape3D.new()
					var fcs := (orig_shape as ConcavePolygonShape3D).get_faces().duplicate()
					for fi in range(fcs.size()):
						fcs[fi] *= sc
					ccv.set_faces(fcs)
					cs.shape = ccv
					cs.transform = Transform3D(sh_xf.basis, sh_xf.origin * sc)
				else:
					cs.shape = orig_shape
					cs.transform = Transform3D(sh_xf.basis * Basis.from_scale(sc), sh_xf.origin * sc)
				body.add_child(cs)
	body.position = vec3(o.get("pos"), Vector3.ZERO)
	var rot = o.get("rot")
	if rot is Array:
		body.rotation_degrees = vec3(rot, Vector3.ZERO)
	else:
		body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
	body.scale = Vector3.ONE
	Opt2Prof.e("inst.build")
	return body

static func _ensure_maps_index_loaded() -> void:
	if _maps_index_loaded:
		return
	_maps_index_loaded = true
	if not FileAccess.file_exists(MAPS_META_INDEX_PATH):
		return
	var f := FileAccess.open(MAPS_META_INDEX_PATH, FileAccess.READ)
	if f == null:
		return
	var data = f.get_var()
	f.close()
	if data is Dictionary and int(data.get("ver", 0)) == MAPS_META_INDEX_VER and data.get("items") is Dictionary:
		var raw_items: Dictionary = data["items"]
		for k in raw_items:
			var item = raw_items[k]
			if item is Dictionary and item.get("entry") is Dictionary:
				_maps_meta_cache[str(k)] = {
					"mtime": int(item.get("mtime", 0)),
					"size": int(item.get("size", 0)),
					"entry": (item["entry"] as Dictionary).duplicate(false)
				}

static func _save_maps_index() -> void:
	var f := FileAccess.open(MAPS_META_INDEX_PATH, FileAccess.WRITE)
	if f != null:
		f.store_var({"ver": MAPS_META_INDEX_VER, "items": _maps_meta_cache})
		f.close()

static func _extract_json_str(txt: String, key: String, fallback: String = "") -> String:
	var rx := RegEx.new()
	rx.compile('"' + key + '"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"')
	var m := rx.search(txt)
	if m == null:
		return fallback
	var parsed = JSON.parse_string('"' + m.get_string(1) + '"')
	return str(parsed) if parsed is String else fallback

static func _extract_json_int(txt: String, key: String, fallback: int = 0) -> int:
	var rx := RegEx.new()
	rx.compile('"' + key + '"\\s*:\\s*(-?\\d+)')
	var m := rx.search(txt)
	return int(m.get_string(1)) if m != null else fallback

static func _extract_json_bool(txt: String, key: String, fallback: bool = false) -> bool:
	var rx := RegEx.new()
	rx.compile('"' + key + '"\\s*:\\s*(true|false)')
	var m := rx.search(txt)
	return (m.get_string(1) == "true") if m != null else fallback

static func _count_json_objects_fast(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var total := 0
	var carry := ""
	while not f.eof_reached():
		var chunk_bytes := f.get_buffer(262144)
		if chunk_bytes.is_empty():
			break
		var s := carry + chunk_bytes.get_string_from_ascii()
		var pos := 0
		while true:
			var idx := s.find('"pos"', pos)
			if idx < 0:
				break
			total += 1
			pos = idx + 5
		carry = s.substr(maxi(0, s.length() - 8))
	f.close()
	return total

static func _read_json_map_meta_fast(path: String, fn: String, f_sz: int) -> Dictionary:
	if f_sz <= 65536:
		var d := read_map(path)
		if d.is_empty():
			return {}
		var d_creator := str(d.get("creator", "Unknown"))
		var d_sha := str(d.get("_content_sha", d.get("content_sha", "")))
		if d_sha.is_empty():
			d_sha = compute_fallback_content_sha(path, d)
		var d_aid := str(d.get("_author_id", d.get("author_id", "")))
		if d_aid.is_empty():
			d_aid = compute_fallback_author_id(d_creator, d, path)
		return {
			"path": path,
			"name": str(d.get("name", fn.get_basename())),
			"creator": d_creator,
			"map_type": get_map_type(d),
			"count": (d.get("objects", []) as Array).size(),
			"created": int(d.get("created", 0)),
			"file_size": f_sz,
			"description": str(d.get("description", "")).substr(0, DESC_MAX),
			"protected": bool(d.get("protected", false)),
			"author_id": d_aid,
			"content_sha": d_sha,
			"has_sig": false
		}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var actual_sz := int(f.get_length())
	var head_txt := f.get_buffer(mini(32768, actual_sz)).get_string_from_utf8()
	var tail_txt := ""
	if actual_sz > 32768:
		f.seek(maxi(0, actual_sz - 32768))
		tail_txt = f.get_buffer(mini(32768, actual_sz)).get_string_from_utf8()
	f.close()
	var obj_pos := head_txt.find('"objects"')
	var head_meta := head_txt.substr(0, obj_pos) if obj_pos >= 0 else head_txt
	var tail_rb := tail_txt.rfind("]")
	var tail_meta := tail_txt.substr(tail_rb + 1) if tail_rb >= 0 else ""
	var meta_txt := head_meta + "\n" + tail_meta
	var m_name := _extract_json_str(meta_txt, "name", "")
	var m_creator := _extract_json_str(meta_txt, "creator", "")
	if m_name.is_empty() and m_creator.is_empty():
		return _read_json_map_meta_fast(path, fn, 0)
	if m_name.is_empty():
		m_name = fn.get_basename()
	if m_creator.is_empty():
		m_creator = "Unknown"
	var m_type := _extract_json_str(meta_txt, "map_type", MAP_TYPE_FOOTBALL)
	var m_created := _extract_json_int(meta_txt, "created", 0)
	var m_desc := _extract_json_str(meta_txt, "description", "").substr(0, DESC_MAX)
	var m_prot := _extract_json_bool(meta_txt, "protected", false)
	var m_aid := _extract_json_str(meta_txt, "author_id", "")
	var m_sha := _extract_json_str(meta_txt, "content_sha", "")
	var m_count := _extract_json_int(meta_txt, "count", -1)
	if m_count < 0:
		m_count = _count_json_objects_fast(path)
	var seed_d := {"name": m_name, "creator": m_creator, "count": m_count, "created": m_created, "author_id": m_aid}
	if m_sha.is_empty():
		m_sha = compute_fallback_content_sha(path, seed_d)
	if m_aid.is_empty():
		m_aid = compute_fallback_author_id(m_creator, seed_d, path)
	return {
		"path": path,
		"name": m_name,
		"creator": m_creator,
		"map_type": normalize_map_type(m_type),
		"count": m_count,
		"created": m_created,
		"file_size": actual_sz,
		"description": m_desc,
		"protected": m_prot,
		"author_id": m_aid,
		"content_sha": m_sha,
		"has_sig": false
	}

static func read_map_meta_entry(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var fn := path.get_file()
	var f_sz: int = 0
	var f_chk := FileAccess.open(path, FileAccess.READ)
	if f_chk:
		f_sz = f_chk.get_length()
		f_chk.close()
	var m_meta := ObiContainer.read_file_meta(path)
	if not m_meta.is_empty():
		var m_creator := str(m_meta.get("creator", "Unknown"))
		var m_sha := str(m_meta.get("content_sha", ""))
		if m_sha.is_empty():
			m_sha = compute_fallback_content_sha(path, m_meta)
		var m_aid := str(m_meta.get("author_id", ""))
		if m_aid.is_empty():
			m_aid = compute_fallback_author_id(m_creator, m_meta, path)
		return {
			"path": path,
			"name": str(m_meta.get("name", fn.get_basename())),
			"creator": m_creator,
			"map_type": get_map_type(m_meta),
			"count": int(m_meta.get("count", 0)),
			"created": int(m_meta.get("created", 0)),
			"file_size": f_sz,
			"description": str(m_meta.get("description", "")).substr(0, DESC_MAX),
			"protected": bool(m_meta.get("protected", false)),
			"author_id": m_aid,
			"content_sha": m_sha,
			"has_sig": m_meta.has("sig")
		}
	return _read_json_map_meta_fast(path, fn, f_sz)

static func list_maps() -> Array:
	_maps_list_mutex.lock()
	var out: Array = []
	var dir := maps_dir()
	var da := DirAccess.open(dir)
	if da == null:
		_maps_list_mutex.unlock()
		return out
	_ensure_maps_index_loaded()
	var files: Array[Dictionary] = []
	var sig_parts := PackedStringArray([dir])
	var seen_paths: Dictionary = {}
	for fn in da.get_files():
		if fn.get_extension() == EXT:
			var p := dir.path_join(fn)
			var mtime := FileAccess.get_modified_time(p)
			files.append({"fn": fn, "path": p, "mtime": mtime})
			sig_parts.append("%s|%d" % [fn, mtime])
			seen_paths[p] = true
	var dir_sig := ";".join(sig_parts)
	if not _maps_cache_dirty and dir_sig == _last_maps_dir_sig:
		var cached_out: Array = []
		for item in _last_maps_list:
			cached_out.append((item as Dictionary).duplicate(false))
		_maps_list_mutex.unlock()
		return cached_out

	var index_changed := false
	for fi in files:
		var fn: String = str(fi["fn"])
		var p: String = str(fi["path"])
		var mtime: int = int(fi["mtime"])
		var cached_rec = _maps_meta_cache.get(p, null)
		if not _maps_cache_dirty and cached_rec is Dictionary and mtime > 0 and int(cached_rec.get("mtime", -1)) == mtime and cached_rec.get("entry") is Dictionary:
			var c_entry: Dictionary = cached_rec["entry"]
			if not str(c_entry.get("content_sha", "")).is_empty() and not str(c_entry.get("author_id", "")).is_empty():
				out.append(c_entry.duplicate(false))
				continue
		var entry: Dictionary = read_map_meta_entry(p)
		var f_sz: int = int(entry.get("file_size", 0))
		if not entry.is_empty():
			out.append(entry.duplicate(false))
			if mtime > 0:
				_maps_meta_cache[p] = {"mtime": mtime, "size": f_sz, "entry": entry.duplicate(false)}
				index_changed = true

	var prefix := dir if dir.ends_with("/") else dir + "/"
	var to_erase: Array[String] = []
	for k in _maps_meta_cache:
		var ks := str(k)
		if ks.begins_with(prefix) and not seen_paths.has(ks):
			to_erase.append(ks)
	for k in to_erase:
		_maps_meta_cache.erase(k)
		index_changed = true

	if index_changed:
		_save_maps_index()

	_last_maps_dir_sig = dir_sig
	_last_maps_list = []
	for item in out:
		_last_maps_list.append((item as Dictionary).duplicate(false))
	_maps_cache_dirty = false
	_maps_list_mutex.unlock()
	return out

static func list_maps_async(tree: SceneTree) -> Array:
	if tree == null:
		return list_maps()
	if _list_maps_task_id >= 0:
		var wait_tid := _list_maps_task_id
		while _list_maps_task_id == wait_tid and not WorkerThreadPool.is_task_completed(wait_tid):
			await tree.process_frame
		if _list_maps_task_id == wait_tid:
			WorkerThreadPool.wait_for_task_completion(wait_tid)
			_list_maps_task_id = -1
	AuthorCrypto.get_my_author_id()
	var dir := maps_dir()
	var da := DirAccess.open(dir)
	if da != null and not _maps_cache_dirty and not _last_maps_dir_sig.is_empty():
		var sig_parts := PackedStringArray([dir])
		for fn in da.get_files():
			if fn.get_extension() == EXT:
				var p := dir.path_join(fn)
				sig_parts.append("%s|%d" % [fn, FileAccess.get_modified_time(p)])
		if ";".join(sig_parts) == _last_maps_dir_sig:
			return list_maps()
	var res_box: Array = [[]]
	var tid := WorkerThreadPool.add_task(func() -> void:
		res_box[0] = list_maps()
	)
	if tid < 0:
		return list_maps()
	_list_maps_task_id = tid
	while not WorkerThreadPool.is_task_completed(tid):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(tid)
	if _list_maps_task_id == tid:
		_list_maps_task_id = -1
	var res = res_box[0]
	return res if res is Array else []

static func save_copy(d: Dictionary) -> String:
	var dst := unique_path(str(d["name"]))
	var c := d
	if d.get("parts") is Dictionary and not (d["parts"] as Dictionary).is_empty():
		c = d.duplicate(false)
		var pr: Dictionary = (d["parts"] as Dictionary).duplicate(true)
		PartLib.prune_unused(pr, d.get("objects", []))
		c["parts"] = pr
	if not write_map(dst, c):
		return ""
	return dst

## Проверяет, является ли карта защищённой другим автором (или с нарушенной подписью защиты).
static func is_foreign_protected(data: Dictionary, my_author_id: String) -> bool:
	var st: String = str(data.get("_sig_status", AuthorCrypto.SIG_UNSIGNED))
	var aid: String = str(data.get("_author_id", ""))
	if st == AuthorCrypto.SIG_VALID:
		return aid != "" and aid != my_author_id
	if st == AuthorCrypto.SIG_INVALID and bool(data.get("protected", false)):
		return true
	return false

static func is_extra_builtin_id(path_or_id: String) -> bool:
	return BuiltinMaps.is_extra_builtin_id(path_or_id)

## Проверяет, относится ли путь или метаданные к стандартной арене или встроенной карте.
static func is_builtin_map_ref(path_or_name: String, data_or_meta: Dictionary = {}) -> bool:
	if bool(data_or_meta.get("builtin", false)):
		return true
	var p: String = path_or_name.strip_edges()
	var dp: String = str(data_or_meta.get("path", data_or_meta.get("map_path", ""))).strip_edges()
	if p == BUILTIN or dp == BUILTIN:
		return true
	if BuiltinMaps.is_extra_builtin_id(p) or BuiltinMaps.is_extra_builtin_id(dp):
		return true
	if p.ends_with("test_arena/map.tscn") or dp.ends_with("test_arena/map.tscn"):
		return true
	if (p == "Standard Arena" or p == "Стандартная арена" or p == "Стадион Кибер-Арена" or p == BuiltinMaps.NAME_FOOTBALL or str(data_or_meta.get("name", data_or_meta.get("map_name", ""))).strip_edges() in ["Standard Arena", "Стандартная арена", "Стадион Кибер-Арена", BuiltinMaps.NAME_FOOTBALL]) and not bool(data_or_meta.get("is_custom_map", false)):
		if p.is_empty() or p == "Standard Arena" or p == "Стандартная арена" or p == "Стадион Кибер-Арена" or p == BuiltinMaps.NAME_FOOTBALL or p == BUILTIN or p.ends_with(".tscn"):
			return true
	return false

## Вычисляет стабильный SHA-256 код содержимого для старых карт без content_sha.
static func compute_fallback_content_sha(path: String, data_or_meta: Dictionary = {}) -> String:
	if is_builtin_map_ref(path, data_or_meta):
		return BUILTIN_MAP_CODE
	if not path.is_empty() and FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var flen: int = int(f.get_length())
			var ctx := HashingContext.new()
			ctx.start(HashingContext.HASH_SHA256)
			ctx.update(str(flen).to_utf8_buffer())
			if flen <= 262144:
				ctx.update(f.get_buffer(flen))
			else:
				ctx.update(f.get_buffer(131072))
				f.seek(flen - 131072)
				ctx.update(f.get_buffer(131072))
			f.close()
			return ctx.finish().hex_encode().to_upper()
	var objs_raw = data_or_meta.get("objects", null)
	if objs_raw is Array:
		var payload_seed := {
			"name": str(data_or_meta.get("name", data_or_meta.get("map_name", ""))),
			"creator": str(data_or_meta.get("creator", "")),
			"count": (objs_raw as Array).size(),
			"created": int(data_or_meta.get("created", 0)),
			"objects": objs_raw
		}
		return ObiContainer.hash_bytes(var_to_bytes(payload_seed)).to_upper()
	var obj_cnt: int = int(data_or_meta.get("count", 0))
	var seed_str := "%s|%s|%d|%d" % [
		str(data_or_meta.get("name", data_or_meta.get("map_name", ""))),
		str(data_or_meta.get("creator", "")),
		obj_cnt,
		int(data_or_meta.get("created", 0))
	]
	var ctx2 := HashingContext.new()
	ctx2.start(HashingContext.HASH_SHA256)
	ctx2.update(seed_str.to_utf8_buffer())
	return ctx2.finish().hex_encode().to_upper()

## Вычисляет стабильный 12-символьный код автора, если author_id отсутствует в старой карте.
static func compute_fallback_author_id(creator_name: String, data_or_meta: Dictionary = {}, path: String = "") -> String:
	if is_builtin_map_ref(path, data_or_meta) or creator_name.strip_edges().to_upper() == "OBI-FPV":
		return BUILTIN_AUTHOR_ID
	var existing := str(data_or_meta.get("author_id", data_or_meta.get("_author_id", ""))).strip_edges()
	if not existing.is_empty():
		return existing
	var clean_creator: String = creator_name.strip_edges()
	if clean_creator.is_empty() or clean_creator == "Unknown" or clean_creator == "Неизвестен":
		var my_id: String = AuthorCrypto.get_my_author_id()
		if not my_id.is_empty():
			return my_id
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("obi_author:" + clean_creator.to_lower()).to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, AuthorCrypto.AUTHOR_ID_LEN).to_upper()

## Возвращает короткий читаемый код карты из SHA-256 содержимого (или OBI-FPV для стандартной арены).
static func get_map_code(data: Dictionary) -> String:
	if is_builtin_map_ref(str(data.get("path", "")), data):
		return BUILTIN_MAP_CODE
	var sha: String = str(data.get("_content_sha", data.get("content_sha", "")))
	if sha.is_empty():
		sha = compute_fallback_content_sha(str(data.get("path", "")), data)
	return AuthorCrypto.format_code(sha, 4, 8)

## Возвращает короткий читаемый код автора карты (или OBI-FPV для стандартной арены).
static func get_author_code(data: Dictionary) -> String:
	if is_builtin_map_ref(str(data.get("path", "")), data):
		return BUILTIN_AUTHOR_ID
	var aid: String = str(data.get("_author_id", data.get("author_id", "")))
	if aid.is_empty():
		aid = compute_fallback_author_id(str(data.get("creator", "")), data, str(data.get("path", "")))
	return AuthorCrypto.format_code(aid)

## Возвращает метаданные стандартной арены для каталога Мастерской и индексов.
static func builtin_map_meta() -> Dictionary:
	var b_map: Dictionary = builtin_map()
	return {
		"path": BUILTIN,
		"name": I18nScript.t(BuiltinMaps.NAME_FOOTBALL),
		"creator": "OBI-FPV",
		"author_id": BUILTIN_AUTHOR_ID,
		"content_sha": BUILTIN_MAP_CODE,
		"map_type": MAP_TYPE_FOOTBALL,
		"count": (b_map.get("objects", []) as Array).size(),
		"created": 0,
		"description": I18nScript.t("Open cyber-stadium in a flat world with neon markings, clear goal corridors, and side boards."),
		"builtin": true
	}

## Возвращает метаданные всех встроенных карт (футбол, дуэль, заморозка, свободный полёт).
static func builtin_maps_meta() -> Array[Dictionary]:
	var out: Array[Dictionary] = [builtin_map_meta()]
	out.append_array(BuiltinMaps.get_builtin_meta_list())
	return out

## Загружает данные встроенной карты по её ID (builtin, builtin:duel, builtin:freeze, builtin:free_flight).
static func load_builtin_map(path_or_id: String) -> Dictionary:
	var p: String = path_or_id.strip_edges()
	if p == BUILTIN:
		return builtin_map()
	if BuiltinMaps.is_extra_builtin_id(p):
		return BuiltinMaps.build_map(p, func(m_name: String, creator: String, m_type: String, w_mode: String) -> Dictionary:
			return new_map(m_name, creator, m_type, w_mode)
		)
	return {}

## Возвращает дополнительные встроенные карты (дуэль, заморозка, свободный полёт) + пользовательские карты с диска.
static func list_maps_with_extra_builtins() -> Array:
	var out: Array = []
	out.append_array(BuiltinMaps.get_builtin_meta_list())
	out.append_array(list_maps())
	return out

## Определяет content_sha (map_code) и author_id для карты по пути, названию или словарю данных.
static func resolve_map_codes(map_path: String, map_name: String = "", map_data: Dictionary = {}) -> Dictionary:
	var clean_path: String = map_path.strip_edges()
	var clean_name: String = map_name.strip_edges()
	if is_builtin_map_ref(clean_path, map_data) or ((clean_name == "Standard Arena" or clean_name == "Стандартная арена") and map_data.is_empty() and (clean_path.is_empty() or clean_path == BUILTIN or clean_path.ends_with(".tscn"))):
		return {"content_sha": BUILTIN_MAP_CODE, "map_code": BUILTIN_MAP_CODE, "author_id": BUILTIN_AUTHOR_ID}

	var csha: String = str(map_data.get("_content_sha", map_data.get("content_sha", ""))).strip_edges()
	var aid: String = str(map_data.get("_author_id", map_data.get("author_id", ""))).strip_edges()
	var creator: String = str(map_data.get("creator", "")).strip_edges()
	var disk_path: String = ""

	if not clean_path.is_empty():
		if FileAccess.file_exists(clean_path):
			disk_path = clean_path
		else:
			var cand: String = maps_dir().path_join(clean_path.get_file())
			if FileAccess.file_exists(cand):
				disk_path = cand

	if (csha.is_empty() or aid.is_empty() or creator.is_empty()) and not disk_path.is_empty():
		var f_meta := ObiContainer.read_file_meta(disk_path)
		if not f_meta.is_empty():
			if csha.is_empty():
				csha = str(f_meta.get("content_sha", "")).strip_edges()
			if aid.is_empty():
				aid = str(f_meta.get("author_id", "")).strip_edges()
			if creator.is_empty():
				creator = str(f_meta.get("creator", "")).strip_edges()

	if csha.is_empty() or aid.is_empty():
		var maps_list := list_maps()
		var matched: Dictionary = {}
		if not clean_path.is_empty():
			var fname: String = clean_path.get_file()
			for cm in maps_list:
				var cmp: String = str(cm.get("path", ""))
				if cmp == clean_path or (not fname.is_empty() and cmp.get_file() == fname):
					matched = cm
					break
		if matched.is_empty() and not clean_name.is_empty():
			for cm in maps_list:
				if str(cm.get("name", "")).strip_edges() == clean_name:
					matched = cm
					break
		if not matched.is_empty():
			if disk_path.is_empty():
				disk_path = str(matched.get("path", ""))
			if csha.is_empty():
				csha = str(matched.get("content_sha", "")).strip_edges()
			if aid.is_empty():
				aid = str(matched.get("author_id", "")).strip_edges()
			if creator.is_empty():
				creator = str(matched.get("creator", "")).strip_edges()

	if csha.is_empty():
		var fallback_dict: Dictionary = map_data if not map_data.is_empty() else {"name": clean_name, "creator": creator}
		csha = compute_fallback_content_sha(disk_path, fallback_dict)
	if aid.is_empty():
		aid = compute_fallback_author_id(creator, map_data, disk_path)

	return {"content_sha": csha, "map_code": csha, "author_id": aid}

## Возвращает "" при успехе, иначе текст ошибки.
static func import_file(src: String) -> String:
	var xt := src.get_extension().to_lower()
	if xt == "obipart" or xt == "obipack":
		return PartStore.import_to_library(src)
	if opt2_is_obi_file(src):
		var f := FileAccess.open(src, FileAccess.READ)
		if f != null and f.get_length() <= ObiContainer.MAX_FILE:
			var raw_bytes: PackedByteArray = f.get_buffer(f.get_length())
			f.close()
			var u: Dictionary = ObiContainer.unpack(raw_bytes)
			if bool(u["ok"]) and str(u["kind"]) == "map" and str(u["sig_status"]) == AuthorCrypto.SIG_VALID:
				var d_chk := read_map(src)
				if d_chk.is_empty():
					return I18nScript.t("File is corrupted or not a map")
				maps_dir()
				var dst := unique_path(str(d_chk.get("name", src.get_file().get_basename())))
				var wf := FileAccess.open(dst, FileAccess.WRITE)
				if wf == null:
					return I18nScript.t("Failed to save file")
				wf.store_buffer(raw_bytes)
				wf.close()
				invalidate_maps_cache(dst)
				_log_map(&"info", "map_import_obi_ok", {"src": src, "dst": dst})
				return ""
	var d := read_map(src)
	if d.is_empty():
		_log_map(&"warn", "map_import_corrupt", {"src": src})
		return I18nScript.t("File is corrupted or not a map")
	var saved_dst: String = save_copy(d)
	if saved_dst == "":
		_log_map(&"error", "map_import_save_failed", {"src": src})
		return I18nScript.t("Failed to save file")
	_log_map(&"info", "map_import_ok", {"src": src, "dst": saved_dst})
	return ""

const BP_EXT := "obibp"
const BP_MAX_BYTES := 33554432
const BP_MAX_TAGS := 8

static func parse_tags(s: String) -> Array:
	var out: Array = []
	for t in s.replace(",", " ").replace(";", " ").split(" ", false):
		var k: String = t.strip_edges().trim_prefix("#").to_lower().substr(0, 24)
		if k != "" and not out.has(k) and out.size() < BP_MAX_TAGS:
			out.append(k)
	return out

static func tags_text(tags) -> String:
	var parts := PackedStringArray()
	if tags is Array:
		for t in tags:
			parts.append("#" + str(t))
	return " ".join(parts)

static func groups_for(objs: Array, all_groups: Dictionary) -> Dictionary:
	var out := {}
	for o in objs:
		var g = (o as Dictionary).get("group", [])
		if g is Array:
			for gid in g:
				out[str(gid)] = str(all_groups.get(str(gid), I18nScript.t("Group")))
	return out

static func _v3(a, fb: Vector3) -> Array:
	var v := vec3(a, fb)
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]

static func bp_pack(bp_name: String, tags, objs: Array, groups: Dictionary) -> Dictionary:
	var out_objs: Array = []
	for src in objs:
		var o: Dictionary = src
		var t := str(o.get("type", "block"))
		if not TYPES.has(t) or t == "drone" or t == "baked":
			continue
		var c := glass_color_of(o)
		var col: Array = [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001)]
		if c.a < 0.999:
			col.append(snappedf(c.a, 0.001))
		var e := {"type": t, "pos": _v3(o.get("pos"), Vector3.ZERO), "rot": _v3(o.get("rot"), Vector3.ZERO), "scale": _v3(o.get("scale"), Vector3.ONE), "color": col}
		if bool(o.get("glass", false)):
			e["glass"] = true
		if o.has("tex"):
			e["tex"] = clampi(int(o["tex"]), 0, 4)
		if o.has("glow"):
			e["glow"] = clampf(float(o["glow"]), 0.0, 100.0)
		if t == "light" or o.has("lt"):
			e["energy"] = clampf(float(o.get("energy", 2.0)), 0.0, MAX_LIGHT_ENERGY)
			e["range"] = clampf(float(o.get("range", 8.0)), 0.5, MAX_LIGHT_RANGE)
			e["lmode"] = int(o.get("lmode", 0))
			e["focus"] = o.get("focus", 45.0)
			e["dir"] = o.get("dir", [0.0, -1.0, 0.0])
		if o.has("lt"):
			e["lt"] = 1
		if t == "text":
			e["text"] = str(o.get("text", "Text"))
			e["font"] = str(o.get("font", ""))
			e["fsize"] = o.get("fsize", 1.0)
			e["depth"] = o.get("depth", 0.2)
		if t == "carved":
			e["v"] = o.get("v", [])
		if o.has("paint_webp") and str(o.get("paint_webp", "")) != "":
			e["paint_webp"] = str(o["paint_webp"])
		if o.has("paint_png") and str(o.get("paint_png", "")) != "":
			e["paint_png"] = str(o["paint_png"])
		if o.has("paint_glow_webp") and str(o.get("paint_glow_webp", "")) != "":
			e["paint_glow_webp"] = str(o["paint_glow_webp"])
		if o.has("paint_filter"):
			e["paint_filter"] = str(o["paint_filter"])
		if o.has("paint_layered"):
			e["paint_layered"] = bool(o["paint_layered"])
		if o.has("paint_max_dim"):
			e["paint_max_dim"] = int(o["paint_max_dim"])
		if o.has("paint_uv"):
			e["paint_uv"] = o["paint_uv"]
		if o.has("paint_box"):
			e["paint_box"] = bool(o["paint_box"])
		if o.has("paint_size"):
			e["paint_size"] = o["paint_size"]
		if o.has("paint_unwrapped"):
			e["paint_unwrapped"] = bool(o["paint_unwrapped"])
		if o.has("paint_v"):
			e["paint_v"] = int(o["paint_v"])
		if o.has("paint_density"):
			e["paint_density"] = float(o["paint_density"])
		if o.has("keep_grid"):
			e["keep_grid"] = bool(o["keep_grid"])
		if o.has("gloss"):
			e["gloss"] = bool(o["gloss"])
		if o.has("tex_id") and str(o.get("tex_id", "")) != "":
			e["tex_id"] = str(o["tex_id"])
			if o.has("tex_scale"):
				e["tex_scale"] = float(o["tex_scale"])
			if o.has("tex_rot") and tex_rot_of(o) > 0.01:
				e["tex_rot"] = tex_rot_of(o)
			if o.has("tex_tint"):
				e["tex_tint"] = bool(o["tex_tint"])
			if o.has("tex_random"):
				e["tex_random"] = bool(o["tex_random"])
			if o.has("tex_override_paint"):
				e["tex_override_paint"] = bool(o["tex_override_paint"])
		if str(o.get("name", "")) != "":
			e["name"] = str(o["name"]).substr(0, 32)
		var g = o.get("group", [])
		if g is Array and g.size() > 0:
			e["group"] = g.duplicate()
		out_objs.append(e)
	return {"bp": 1, "name": bp_name.substr(0, 32), "tags": tags if tags is Array else [], "groups": groups_for(out_objs, groups), "objects": out_objs}

static func bp_write(path: String, d: Dictionary) -> bool:
	if path.get_extension() != BP_EXT:
		path += "." + BP_EXT
	if opt2_bp_container:
		var opt2_bb: PackedByteArray = ObiContainer.pack("part", {"bp": d}, {"name": str(d.get("name", ""))})
		if not opt2_bb.is_empty():
			var opt2_bf := FileAccess.open(path, FileAccess.WRITE)
			if opt2_bf != null:
				opt2_bf.store_buffer(opt2_bb)
				opt2_bf.close()
				return true
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d))
	f.close()
	return true

static func bp_read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	if f.get_length() > BP_MAX_BYTES:
		f.close()
		return {}
	var data = null
	if ObiContainer.is_container(f.get_buffer(4)):
		f.close()
		data = opt2_bp_payload(path)
	else:
		f.seek(0)
		data = JSON.parse_string(f.get_as_text())
		f.close()
	if typeof(data) != TYPE_DICTIONARY or not (data.get("objects") is Array):
		return {}
	var objs: Array = []
	var lights := 0
	for src in data["objects"]:
		if objs.size() >= MAX_OBJECTS:
			break
		if not (src is Dictionary):
			continue
		var t := str(src.get("type", ""))
		if not TYPES.has(t) or t == "drone":
			continue
		if t == "light" or src.has("lt"):
			if lights >= MAX_LIGHTS:
				if t == "light":
					continue
				src.erase("lt")
			else:
				lights += 1
		objs.append(src)
	if objs.is_empty():
		return {}
	var gr: Dictionary = {}
	if data.get("groups") is Dictionary:
		gr = data["groups"]
	return {"name": str(data.get("name", I18nScript.t("Blueprint"))).substr(0, 32), "tags": parse_tags(tags_text(data.get("tags", []))), "groups": gr, "objects": objs}

static func builtin_map() -> Dictionary:
	return BuiltinMaps.build_map(BUILTIN, func(m_name: String, creator: String, m_type: String, w_mode: String) -> Dictionary:
		return new_map(m_name, creator, m_type, w_mode)
	)

static func _mk(t: String, p: Vector3, s: Vector3, r: float = 0.0) -> Dictionary:
	return {"type": t, "pos": [p.x, p.y, p.z], "rot": [0.0, r, 0.0], "scale": [s.x, s.y, s.z], "color": [0.72, 0.75, 0.78, 1.0]}

static func _frame(out: Array, c: Vector3, w: float, h: float) -> void:
	out.append(_mk("block", c + Vector3(0.0, h * 0.5 + 0.3, 0.0), Vector3((w + 1.2) * 0.5, 0.3, 0.3)))
	out.append(_mk("block", c - Vector3(0.0, h * 0.5 + 0.3, 0.0), Vector3((w + 1.2) * 0.5, 0.3, 0.3)))
	out.append(_mk("block", c + Vector3(w * 0.5 + 0.3, 0.0, 0.0), Vector3(0.3, h * 0.5, 0.3)))
	out.append(_mk("block", c - Vector3(w * 0.5 + 0.3, 0.0, 0.0), Vector3(0.3, h * 0.5, 0.3)))

static func builtin_objects() -> Array:
	var out: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			out.append(_mk("block", Vector3(12.0 * sx, 6.0, 10.0 * sz), Vector3(1.5, 1.5, 1.5)))
			out.append(_mk("slab", Vector3(9.0 * sx, 13.0, 28.0 * sz), Vector3(1.5, 1.5, 1.5)))
			out.append(_mk("block", Vector3(5.0 * sx, 20.5, 20.0 * sz), Vector3(0.75, 4.5, 0.75)))
			out.append(_mk("block", Vector3(28.1 * sx, 4.5, 14.0 * sz), Vector3(2.1, 4.5, 0.3)))
			out.append(_mk("block", Vector3(28.1 * sx, 20.5, 34.0 * sz), Vector3(2.1, 4.5, 0.3)))
			out.append(_mk("block", Vector3(20.0 * sx, 12.0, 46.0 * sz), Vector3(5.0, 0.4, 0.4)))
			out.append(_mk("slab", Vector3(16.0 * sx, 9.0, 38.0 * sz), Vector3(1.5, 1.25, 0.75), 30.0 * sx * sz))
			out.append(_mk("block", Vector3(26.0 * sx, 3.0, 24.0 * sz), Vector3(0.4, 3.0, 0.4)))
			_frame(out, Vector3(22.0 * sx, 8.0, 6.0 * sz), 4.0, 4.0)
		out.append(_mk("block", Vector3(8.0 * sx, 1.5, 0.0), Vector3(0.4, 1.5, 5.0)))
	for sz in [-1.0, 1.0]:
		out.append(_mk("block", Vector3(0.0, 11.5, 18.0 * sz), Vector3(5.0, 0.4, 0.4)))
		_frame(out, Vector3(0.0, 8.0, 26.0 * sz), 5.0, 5.0)
	return out

static func vec3(a, fallback: Vector3) -> Vector3:
	if a is Vector3:
		return a
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback

static func v3_from(a, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return vec3(a, fallback)

static func to_color(a) -> Color:
	if a is Array and a.size() >= 3:
		var alpha := 1.0
		if a.size() > 3:
			alpha = float(a[3])
		return Color(float(a[0]), float(a[1]), float(a[2]), alpha)
	return Color(0.8, 0.8, 0.8)

const DRONE_BUILDER = preload("res://scripts/drone/drone_model_builder.gd")
const AIRLOCK_DOOR_SCRIPT = preload("res://scripts/maps/airlock_door.gd")
const AIRLOCK_SHADER = preload("res://shaders/airlock_door.gdshader")
const SIGNAL_GATE_SCRIPT = preload("res://scripts/maps/signal_gate.gd")
const SIGNAL_GATE_SHADER = preload("res://shaders/signal_gate.gdshader")
const SIGNAL_FRAME_SCRIPT = preload("res://scripts/maps/signal_frame.gd")
const SIGNAL_FRAME_SHADER = preload("res://shaders/signal_frame.gdshader")
const PATTERN_GATE_SCRIPT = preload("res://scripts/maps/pattern_gate.gd")
const PATTERN_FRAME_SCRIPT = preload("res://scripts/maps/pattern_frame.gd")
const ONEWAY_DOOR_SCRIPT = preload("res://scripts/maps/oneway_door.gd")
const ONEWAY_DOOR_SHADER = preload("res://shaders/oneway_door.gdshader")
const ROLE_DOOR_SCRIPT = preload("res://scripts/maps/role_door.gd")
const SmartPathLine = preload("res://scripts/maps/smart_path_line.gd")
const LAYERED_PAINT_SHADER: Shader = preload("res://shaders/object_paint_layered.gdshader")
const PAINT_WEBP_QUALITY := 0.85
const PAINT_GLOW_WEBP_QUALITY := 0.82
const MEDIA_BUDGET_BYTES: int = 8 * 1024 * 1024
const MEDIA_BUDGET_MB: float = 8.0
const MAX_MAP_DECALS: int = 64
const DECAL_CULL_MASK: int = 1
const ACTOR_VISUAL_LAYER: int = 4
const DECAL_DEFAULT_DEPTH: float = 0.35
const DECAL_MIN_DEPTH: float = 0.08
const DECAL_MAX_DEPTH: float = 1.50
static var _decal_id_seq: int = 0
static var _decal_flip_tex_cache: Dictionary = {}
const GRID_CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.5);
uniform float cell = 0.5;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	VERTEX += NORMAL * 0.003;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = abs(wnrm);
	vec2 uv = wpos.xy;
	if (n.y >= n.x && n.y >= n.z) {
		uv = wpos.xz;
	} else if (n.x >= n.z) {
		uv = wpos.zy;
	}
	vec2 q = uv / cell;
	vec2 g = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(0.0001));
	float l = 1.0 - clamp(min(g.x, g.y), 0.0, 1.0);
	ALBEDO = line_color.rgb;
	ALPHA = l * line_color.a;
}
"""
static var _grid_shader: Shader = null

static func grid_tint(c: Color) -> Color:
	return Color(c.r * 0.55, c.g * 0.55, c.b * 0.55, 0.5)

const SAND_CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.5);
uniform float cell = 0.5;
varying vec3 wpos;
varying vec3 wnrm;
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void vertex() {
	VERTEX += NORMAL * 0.003;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = abs(wnrm);
	vec2 uv = wpos.xy;
	if (n.y >= n.x && n.y >= n.z) {
		uv = wpos.xz;
	} else if (n.x >= n.z) {
		uv = wpos.zy;
	}
	vec2 q = uv / cell * 16.0;
	vec2 fw = fwidth(q);
	float px = max(fw.x, fw.y);
	float g = h21(floor(q));
	float g2 = h21(floor(q * 0.5) + 17.0);
	float l = smoothstep(0.5, 0.9, g) * 0.8 + smoothstep(0.75, 1.0, g2) * 0.5;
	l = clamp(l, 0.0, 1.0) * (1.0 - clamp(px - 0.6, 0.0, 1.0));
	ALBEDO = line_color.rgb;
	ALPHA = l * line_color.a;
}
"""
static var _sand_shader: Shader = null
static var _surface_style := -1

static func surface_style() -> int:
	if _surface_style < 0:
		_surface_style = int(pref_get("editor", "surface_style", 0))
	return _surface_style

static func set_surface_style(v: int) -> void:
	_surface_style = v
	pref_set("editor", "surface_style", v)

const TEX_NAMES := ["No texture", "Gloss", "Matte (grain)", "Sand", "Grid", "Stripes", "Checkerboard", "Brick", "Dots", "Carbon", "Metal", "Concrete", "Honeycomb"]
static var _pat_shader: Shader = null
const PAT_CODE := """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.5);
uniform float cell = 0.5;
uniform float shell = 0.004;
uniform int pattern = 4;
uniform bool use_vc = false;
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 vcol;
varying float vpat;
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void vertex() {
	VERTEX += NORMAL * max(shell, 0.0035);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (use_vc) {
		vcol = vec4(pow(COLOR.rgb * 0.55, vec3(2.2)), COLOR.a * 0.5);
		vpat = UV2.x > 0.001 ? UV2.x * 16.0 : float(pattern);
	} else {
		vcol = line_color;
		vpat = float(pattern);
	}
}
void fragment() {
	vec3 blend = abs(wnrm);
	blend = pow(blend, vec3(4.0));
	float bsum = blend.x + blend.y + blend.z;
	blend = bsum > 0.0001 ? blend / bsum : vec3(0.0, 1.0, 0.0);

	int p = int(vpat + 0.5);
	float l = 0.0;
	float avg = 0.5;
	float fadef = 0.0;

	if (p == 4) {
		vec3 n = abs(wnrm);
		vec2 uv = wpos.xy;
		if (n.y >= n.x && n.y >= n.z) {
			uv = wpos.xz;
		} else if (n.x >= n.z) {
			uv = wpos.zy;
		}
		vec2 q = uv / cell;
		vec2 fw = max(fwidth(q), vec2(0.0001));
		vec2 g = abs(fract(q) - 0.5);
		float half_w = 0.035;
		vec2 edge1 = vec2(0.5 - half_w);
		vec2 edge0 = edge1 - fw * 1.5;
		vec2 line = smoothstep(edge0, edge1, g);
		l = max(line.x, line.y);
		avg = 0.15;
		fadef = clamp((max(fw.x, fw.y) - 0.2) * 3.0, 0.0, 1.0);
	} else {
		vec3 n = abs(wnrm);
		vec2 uv = wpos.xy;
		if (n.y >= n.x && n.y >= n.z) {
			uv = wpos.xz;
		} else if (n.x >= n.z) {
			uv = wpos.zy;
		}
		vec2 q = uv / cell;
		vec2 fw = max(fwidth(q), vec2(0.0001));
		float px = max(fw.x, fw.y);
		fadef = clamp((px - 0.25) * 2.0, 0.0, 1.0);
		if (p == 3) {
			vec2 s = q * 16.0;
			float a = h21(floor(s));
			float b = h21(floor(s * 0.5) + 17.0);
			l = clamp(smoothstep(0.5, 0.9, a) * 0.8 + smoothstep(0.75, 1.0, b) * 0.5, 0.0, 1.0);
			l *= 1.0 - clamp(px * 16.0 - 0.6, 0.0, 1.0);
			fadef = 0.0;
		} else if (p == 2) {
			l = h21(floor(q * 40.0)) * 0.6 * (1.0 - clamp(px * 40.0 - 0.6, 0.0, 1.0));
			fadef = 0.0;
		} else if (p == 5) {
			float s = fract((q.x + q.y) * 0.5);
			float e = max(px * 0.5, 0.002);
			l = smoothstep(0.5 - e, 0.5, s) - smoothstep(1.0 - e, 1.0, s);
		} else if (p == 6) {
			vec2 c = floor(q);
			l = mod(c.x + c.y, 2.0);
		} else if (p == 7) {
			vec2 b = q * vec2(0.5, 1.0);
			b.x += 0.5 * mod(floor(b.y), 2.0);
			vec2 f = fract(b);
			l = max(step(f.x, 0.04 + px * 0.25), step(f.y, 0.08 + px * 0.5));
			avg = 0.2;
		} else if (p == 8) {
			float d = length(fract(q) - 0.5);
			float e = max(px, 0.01);
			l = 1.0 - smoothstep(0.28 - e, 0.28 + e, d);
			avg = 0.25;
		} else if (p == 9) {
			vec2 c = floor(q * 2.0);
			vec2 f = fract(q * 2.0);
			l = (mod(c.x + c.y, 2.0) > 0.5 ? f.x : f.y) * 0.8;
			avg = 0.4;
		} else if (p == 10) {
			l = h21(vec2(floor(q.x * 60.0), 3.0)) * 0.6 * (1.0 - clamp(px * 60.0 - 0.6, 0.0, 1.0));
			fadef = 0.0;
		} else if (p == 11) {
			vec2 s = q * 3.0;
			vec2 i = floor(s);
			vec2 f = fract(s);
			f = f * f * (3.0 - 2.0 * f);
			float nz = mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
			l = nz * 0.7 * (1.0 - clamp(px * 3.0 - 1.0, 0.0, 1.0));
			fadef = 0.0;
		} else if (p == 12) {
			vec2 r = vec2(1.0, 1.7320508);
			vec2 h = r * 0.5;
			vec2 a = mod(q, r) - h;
			vec2 b = mod(q - h, r) - h;
			vec2 gv = dot(a, a) < dot(b, b) ? a : b;
			vec2 ag = abs(gv);
			float d = max(dot(ag, vec2(0.5, 0.8660254)), ag.x);
			float e = max(px, 0.01);
			l = smoothstep(0.44 - e, 0.44 + e, d);
			avg = 0.2;
		}
	}
	l = mix(l, avg, fadef);
	ALBEDO = vcol.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = clamp(l, 0.0, 1.0) * vcol.a;
}
"""

static func pat_shader() -> Shader:
	if _pat_shader == null:
		_pat_shader = Shader.new()
		_pat_shader.code = PAT_CODE
	return _pat_shader

const UI_TEX_OPTIONS := [
	{"name": "No texture", "id": 0},
	{"name": "Grid", "id": 4},
	{"name": "Gloss", "id": 1}
]

static func tex_of(o: Dictionary) -> int:
	if bool(o.get("gloss", false)):
		if has_own_paint_data(o):
			return 4 if bool(o.get("keep_grid", false)) else 1
	var raw_t := int(o.get("tex", 4))
	if raw_t == 0:
		return 0
	if raw_t == 1:
		return 1
	return 4

static func is_gloss_of(o: Dictionary) -> bool:
	return bool(o.get("gloss", false)) or int(o.get("tex", 4)) == 1

const GLASS_ALPHA_MIN := 0.05
const GLASS_ALPHA_MAX := 0.95
const GLASS_DEFAULT_ALPHA := 0.35
const GLASS_ROUGHNESS := 0.10
const GLASS_METALLIC := 0.05
const GLASS_SPECULAR := 0.85

static func is_glass_supported_type(t: String) -> bool:
	if t == "light" or t == "drone" or t == "spawn":
		return false
	if t.begins_with("gate_") or t.begins_with("sig_") or t.begins_with("pattern_") or t.begins_with("oneway_") or t.begins_with("duel_") or t.begins_with("freeze_spawn_"):
		return false
	return t == "carved" or t == "baked" or t == "inst" or TYPES.has(t)

static func is_glass_of(o: Dictionary) -> bool:
	if not (o is Dictionary):
		return false
	var t := str(o.get("type", "block"))
	if not is_glass_supported_type(t):
		return false
	if bool(o.get("glass", false)):
		return true
	var col_raw = o.get("color")
	if col_raw is Array and (col_raw as Array).size() > 3:
		return float((col_raw as Array)[3]) < 0.999
	return false

static func glass_color_of(o: Dictionary) -> Color:
	var col := to_color(o.get("color"))
	if bool(o.get("glass", false)):
		if col.a >= 0.999:
			col.a = GLASS_DEFAULT_ALPHA
		else:
			col.a = clampf(col.a, GLASS_ALPHA_MIN, GLASS_ALPHA_MAX)
	return col

const PAINT_POTATO_MAX_DIM := 256
static var runtime_game_mode: bool = false

static func set_runtime_game_mode(enabled: bool) -> void:
	runtime_game_mode = enabled
	TextureLib.runtime_game_mode = enabled

static func is_runtime_game_mode() -> bool:
	if not runtime_game_mode:
		return false
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var cs := (ml as SceneTree).current_scene
		if cs != null and cs.scene_file_path.ends_with("map_editor.tscn"):
			return false
	return true

static func _is_potato_preset() -> bool:
	return TextureLib.is_potato_preset()

static func get_glass_material(col: Color, vertex_color: bool = false, cacheable: bool = true) -> StandardMaterial3D:
	var potato: bool = _is_potato_preset()
	var mkey := "glass|%s|%d|%d" % [col.to_html(true), 1 if vertex_color else 0, 1 if potato else 0]
	if cacheable and _opt_mat_cache.has(mkey):
		return _opt_mat_cache[mkey]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.roughness = GLASS_ROUGHNESS
	if potato:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
	else:
		mat.metallic = GLASS_METALLIC
		mat.metallic_specular = GLASS_SPECULAR
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	if vertex_color:
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
	mat.set_meta("is_glass", true)
	mat.set_meta("alpha", true)
	if cacheable:
		if _opt_mat_cache.size() > OPT_MAT_CACHE_MAX:
			_opt_mat_cache.clear()
		_opt_mat_cache[mkey] = mat
	return mat

static func _parts_all_glass(parts: Array, depth: int = 0) -> bool:
	if depth > 4 or parts.is_empty():
		return false
	var any := false
	for p in parts:
		if not (p is Dictionary):
			continue
		var pd := p as Dictionary
		var pt := str(pd.get("type", "block"))
		if pt == "light" or pt == "drone" or pt == "spawn":
			continue
		any = true
		if is_glass_of(pd):
			continue
		if pt == "baked":
			if not _parts_all_glass(pd.get("parts", []), depth + 1):
				return false
			continue
		if pt == "inst":
			var pid := str(pd.get("part", ""))
			if pid.is_empty() or not PartLib.has_part(pid) or not _parts_all_glass(PartLib.expand(pid), depth + 1):
				return false
			continue
		return false
	return any

static func lib_tex_of(o: Dictionary) -> String:
	var tid: String = str(o.get("tex_id", ""))
	return tid if TextureLib.id_ok(tid) else ""

static func tex_rot_of(o: Dictionary) -> float:
	if not o.has("tex_rot"):
		return 0.0
	var r: float = fposmod(float(o.get("tex_rot", 0.0)), 360.0)
	if r >= 359.99 or r < 0.01:
		return 0.0
	return r

static func get_paint_b64(o: Dictionary) -> String:
	if o.has("paint_webp"):
		var wb: String = str(o.get("paint_webp", ""))
		if not wb.is_empty():
			return wb
	if o.has("paint_png"):
		var pb: String = str(o.get("paint_png", ""))
		if not pb.is_empty():
			return pb
	return ""

static func has_own_paint_data(o: Dictionary) -> bool:
	return not get_paint_b64(o).is_empty()

static func get_paint_filter(o: Dictionary) -> String:
	if o.has("paint_filter"):
		var flt: String = str(o.get("paint_filter", "")).strip_edges().to_lower()
		return "nearest" if flt == "nearest" else "linear"
	if o.has("paint_webp") and not str(o.get("paint_webp", "")).is_empty():
		return "linear"
	return "nearest"

static func is_paint_layered(o: Dictionary) -> bool:
	if o.has("paint_layered"):
		return bool(o.get("paint_layered", false))
	return false

static func encode_paint_image(img: Image, filter_mode: String = "linear") -> Dictionary:
	if img == null or img.is_empty():
		return {}
	var work := img
	if work.get_format() != Image.FORMAT_RGBA8:
		work = img.duplicate() as Image
		work.convert(Image.FORMAT_RGBA8)
	var flt := "nearest" if filter_mode.strip_edges().to_lower() == "nearest" else "linear"
	var key := "paint_webp"
	var fmt := "webp"
	var buf := PackedByteArray()
	if flt == "nearest":
		buf = work.save_webp_to_buffer(false)
	else:
		if work == img:
			work = img.duplicate() as Image
		PixelPainter.bleed_transparent_rgb(work, 2)
		buf = work.save_webp_to_buffer(true, PAINT_WEBP_QUALITY)
	if buf.is_empty():
		key = "paint_png"
		fmt = "png"
		buf = work.save_png_to_buffer()
	if buf.is_empty():
		return {}
	return {
		"key": key,
		"b64": Marshalls.raw_to_base64(buf),
		"bytes": buf.size(),
		"fmt": fmt,
	}

static func decode_paint_image_bytes(buf: PackedByteArray) -> Image:
	if buf.is_empty():
		return null
	var img := Image.new()
	var err: Error = ERR_INVALID_DATA
	if buf.size() >= 12 and buf[0] == 0x52 and buf[1] == 0x49 and buf[2] == 0x46 and buf[3] == 0x46:
		err = img.load_webp_from_buffer(buf)
	elif buf.size() >= 8 and buf[0] == 0x89 and buf[1] == 0x50 and buf[2] == 0x4E and buf[3] == 0x47:
		err = img.load_png_from_buffer(buf)
	else:
		err = img.load_webp_from_buffer(buf)
		if err != OK:
			err = img.load_png_from_buffer(buf)
	if err != OK or img.is_empty():
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img

static func get_paint_glow_b64(o: Dictionary) -> String:
	if o.has("paint_glow_webp"):
		var gb: String = str(o.get("paint_glow_webp", ""))
		if not gb.is_empty():
			return gb
	return ""

static func has_any_neon_pixels(glow_img: Image) -> bool:
	if glow_img == null or glow_img.is_empty():
		return false
	var data: PackedByteArray = glow_img.get_data()
	var n := data.size()
	if n == 0:
		return false
	var step := 1
	match glow_img.get_format():
		Image.FORMAT_R8, Image.FORMAT_L8:
			step = 1
		Image.FORMAT_RG8, Image.FORMAT_LA8:
			step = 2
		Image.FORMAT_RGB8:
			step = 3
		Image.FORMAT_RGBA8:
			step = 4
		_:
			var tmp := glow_img.duplicate() as Image
			tmp.convert(Image.FORMAT_R8)
			data = tmp.get_data()
			n = data.size()
			step = 1
	var i := 0
	while i < n:
		if data[i] >= 4:
			return true
		i += step
	return false

static func encode_paint_glow_image(glow_img: Image) -> String:
	if glow_img == null or glow_img.is_empty() or not has_any_neon_pixels(glow_img):
		return ""
	var work := glow_img.duplicate() as Image
	if work.get_format() != Image.FORMAT_RGB8:
		work.convert(Image.FORMAT_RGB8)
	var buf: PackedByteArray = work.save_webp_to_buffer(true, PAINT_GLOW_WEBP_QUALITY)
	if buf.is_empty():
		buf = work.save_png_to_buffer()
	if buf.is_empty():
		return ""
	return Marshalls.raw_to_base64(buf)

static func decode_paint_glow_image_bytes(buf: PackedByteArray) -> Image:
	if buf.is_empty():
		return null
	var img := Image.new()
	var err: Error = ERR_INVALID_DATA
	if buf.size() >= 12 and buf[0] == 0x52 and buf[1] == 0x49 and buf[2] == 0x46 and buf[3] == 0x46:
		err = img.load_webp_from_buffer(buf)
	elif buf.size() >= 8 and buf[0] == 0x89 and buf[1] == 0x50 and buf[2] == 0x4E and buf[3] == 0x47:
		err = img.load_png_from_buffer(buf)
	else:
		err = img.load_webp_from_buffer(buf)
		if err != OK:
			err = img.load_png_from_buffer(buf)
	if err != OK or img.is_empty():
		return null
	if img.get_format() != Image.FORMAT_R8:
		img.convert(Image.FORMAT_R8)
	return img

static func is_obj_painted(o: Dictionary) -> bool:
	if has_own_paint_data(o):
		return true
	var t: String = str(o.get("type", ""))
	if t == "baked":
		return _parts_have_paint(o.get("parts", []))
	if t == "inst":
		var pid: String = str(o.get("part", ""))
		if not pid.is_empty() and PartLib.has_part(pid):
			return _parts_have_paint(PartLib.expand(pid))
	return false

static func _sh(code: String) -> String:
	return code.replace("VERTEX += NORMAL * 0.003;", "VERTEX += NORMAL * shell;").replace("uniform float cell = 0.5;", "uniform float cell = 0.5;\nuniform float shell = 0.003;")

static func _tex_surface(mat: StandardMaterial3D, tx: int, force_gloss: bool = false) -> void:
	if tx == 1 or force_gloss:
		mat.roughness = 0.08
		mat.metallic = 0.15
		mat.metallic_specular = 1.0
	else:
		mat.roughness = 0.8
		mat.metallic = 0.0
		mat.metallic_specular = 0.5

static func _fit_shell(sm: ShaderMaterial, bb: AABB) -> void:
	var d: float = maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	sm.set_shader_parameter("shell", clampf(d * 0.003, 0.0035, 0.015))
	sm.set_shader_parameter("cell", 0.5 * clampf(d, 0.02, 1.0))

static func apply_tex(mat: StandardMaterial3D, tx: int, col: Color, grid: bool, mesh: Mesh, force_gloss: bool = false) -> void:
	_tex_surface(mat, tx, force_gloss)
	mat.next_pass = null
	if grid and tx == 4 and opt_scene_count <= OPT_GRID_OFF_COUNT:
		var sm := grid_material(col, 4)
		_fit_shell(sm, mesh.get_aabb())
		mat.next_pass = sm

static func grid_material(c: Color, _tx: int = 4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = pat_shader()
	m.set_shader_parameter("line_color", grid_tint(c))
	m.set_shader_parameter("pattern", 4)
	return m

static func can_place(p: Vector3, size: Vector3) -> bool:
	if p.x < active_arena_min.x or p.x > active_arena_max.x or p.y < active_arena_min.y or p.y > active_arena_max.y or p.z < active_arena_min.z or p.z > active_arena_max.z:
		return false
	if active_map_type == MAP_TYPE_FOOTBALL:
		var rad := maxf(size.x, maxf(size.y, size.z)) * 0.5
		for k in active_keep_out:
			if p.distance_to(k[0]) < float(k[1]) + rad:
				return false
	return true

static func can_place_box(p: Vector3, b: Basis, half: Vector3, off: Vector3) -> bool:
	if p.x < active_arena_min.x or p.x > active_arena_max.x or p.y < active_arena_min.y or p.y > active_arena_max.y or p.z < active_arena_min.z or p.z > active_arena_max.z:
		return false
	if active_map_type == MAP_TYPE_FOOTBALL:
		var bo := b.orthonormalized()
		var c: Vector3 = p + bo * off
		var bt := bo.transposed()
		for k in active_keep_out:
			var kc: Vector3 = k[0]
			var d: Vector3 = bt * (kc - c)
			var q := Vector3(maxf(absf(d.x) - half.x, 0.0), maxf(absf(d.y) - half.y, 0.0), maxf(absf(d.z) - half.z, 0.0))
			if q.length() < float(k[1]):
				return false
	return true

const BAKE_ANISO := ["column", "sphere", "cone", "pyramid", "prism", "hexcol", "hemisphere", "capsule", "ring", "pipe", "disc", "stick", "octa", "diamond", "frustum", "pentcol", "octcol", "mannequin"]

static var _mesh_cache: Dictionary = {}
static var _conv_cache: Dictionary = {}
static var _carved_mesh_cache: Dictionary = {}
static var _carved_shape_cache: Dictionary = {}
static var _paint_img_cache: Dictionary = {}
static var _paint_tex_cache: Dictionary = {}
static var _paint_glow_tex_cache: Dictionary = {}
static var _paint_comp_tex_cache: Dictionary = {}
static var _paint_layered_shader_alpha: Shader = null
static var _paint_layered_mat_cache: Dictionary = {}
static var _paint_legacy_mat_cache: Dictionary = {}
static var _paint_mesh_cache: Dictionary = {}

static func _b64_decoded_byte_size(b64: String) -> int:
	var n: int = b64.length()
	if n <= 0:
		return 0
	var pad := 0
	if b64.ends_with("=="):
		pad = 2
	elif b64.ends_with("="):
		pad = 1
	return maxi(0, (n * 3) / 4 - pad)

static func _calc_paint_budget_recursive(objs: Array, parts_dict: Dictionary, seen_paint: Dictionary, stats: Dictionary, depth: int = 0) -> void:
	if depth > 6:
		return
	for raw_o in objs:
		if not (raw_o is Dictionary):
			continue
		var o := raw_o as Dictionary
		var b64 := get_paint_b64(o)
		if not b64.is_empty():
			stats["paint_objects_count"] = int(stats["paint_objects_count"]) + 1
			var pk := "%d|%d" % [hash(b64), b64.length()]
			if not seen_paint.has(pk):
				seen_paint[pk] = true
				stats["paint_unique_count"] = int(stats["paint_unique_count"]) + 1
				stats["paint_bytes"] = int(stats["paint_bytes"]) + _b64_decoded_byte_size(b64)
		var gb64 := get_paint_glow_b64(o)
		if not gb64.is_empty():
			var gk := "g|%d|%d" % [hash(gb64), gb64.length()]
			if not seen_paint.has(gk):
				seen_paint[gk] = true
				stats["paint_bytes"] = int(stats["paint_bytes"]) + _b64_decoded_byte_size(gb64)
		if o.get("parts") is Array:
			_calc_paint_budget_recursive(o["parts"] as Array, parts_dict, seen_paint, stats, depth + 1)
		if str(o.get("type", "")) == "inst":
			var pid := str(o.get("part", ""))
			if parts_dict.has(pid) and parts_dict[pid] is Dictionary:
				var p_objs = (parts_dict[pid] as Dictionary).get("objs", [])
				if p_objs is Array:
					_calc_paint_budget_recursive(p_objs as Array, parts_dict, seen_paint, stats, depth + 1)

## Расчёт бюджета медиа-веса карты (текстуры + уникальная краска + наклейки, ориентир <= 8 МБ и <= 64 наклейки).
static func calc_media_budget(data: Dictionary) -> Dictionary:
	var stats := {
		"textures_bytes": 0,
		"textures_count": 0,
		"paint_bytes": 0,
		"paint_unique_count": 0,
		"paint_objects_count": 0,
		"decals_bytes": 0,
		"decals_count": 0,
	}
	if data is Dictionary:
		var tdict = data.get("textures", {})
		if tdict is Dictionary:
			for k in (tdict as Dictionary):
				var rec = (tdict as Dictionary)[k]
				if rec is Dictionary:
					stats["textures_count"] = int(stats["textures_count"]) + 1
					var rdict := rec as Dictionary
					if rdict.has("img") and rdict["img"] is PackedByteArray:
						stats["textures_bytes"] = int(stats["textures_bytes"]) + (rdict["img"] as PackedByteArray).size()
					else:
						stats["textures_bytes"] = int(stats["textures_bytes"]) + _b64_decoded_byte_size(str(rdict.get("img_b64", "")))
		var parts_dict: Dictionary = data.get("parts", {}) if data.get("parts") is Dictionary else {}
		var seen_paint := {}
		if data.get("objects") is Array:
			_calc_paint_budget_recursive(data["objects"] as Array, parts_dict, seen_paint, stats, 0)
		var decals = data.get("decals", [])
		if decals is Array:
			var seen_decal_inline := {}
			stats["decals_count"] = (decals as Array).size()
			for d_raw in (decals as Array):
				if d_raw is Dictionary:
					var dd := d_raw as Dictionary
					var inline_b64 := str(dd.get("webp", dd.get("img_b64", "")))
					if not inline_b64.is_empty():
						var dk := "%d|%d" % [hash(inline_b64), inline_b64.length()]
						if not seen_decal_inline.has(dk):
							seen_decal_inline[dk] = true
							stats["decals_bytes"] = int(stats["decals_bytes"]) + _b64_decoded_byte_size(inline_b64)
	var total_bytes: int = int(stats["textures_bytes"]) + int(stats["paint_bytes"]) + int(stats["decals_bytes"])
	var total_mb: float = float(total_bytes) / 1048576.0
	var ratio: float = float(total_bytes) / float(MEDIA_BUDGET_BYTES)
	var d_cnt: int = int(stats["decals_count"])
	var status := "ok"
	if total_bytes > MEDIA_BUDGET_BYTES or d_cnt > MAX_MAP_DECALS:
		status = "over"
	elif ratio >= 0.75 or d_cnt >= 48:
		status = "warn"
	return {
		"total_bytes": total_bytes,
		"total_mb": total_mb,
		"budget_bytes": MEDIA_BUDGET_BYTES,
		"budget_mb": MEDIA_BUDGET_MB,
		"ratio": ratio,
		"status": status,
		"textures_bytes": int(stats["textures_bytes"]),
		"textures_count": int(stats["textures_count"]),
		"paint_bytes": int(stats["paint_bytes"]),
		"paint_unique_count": int(stats["paint_unique_count"]),
		"paint_objects_count": int(stats["paint_objects_count"]),
		"decals_bytes": int(stats["decals_bytes"]),
		"decals_count": d_cnt,
		"decals_limit": MAX_MAP_DECALS,
	}


# ==============================================================================
# Наклейки (Decal из TextureLib и стартового пака DecalPackLib)
# ==============================================================================

static func make_decal_id() -> String:
	_decal_id_seq += 1
	var rnd: int = (int(Time.get_ticks_usec()) ^ int(randi()) ^ (_decal_id_seq * 2654435761)) & 0x7FFFFFFF
	return "d_%08x" % rnd


static func _clean_vec3_arr(raw: Variant, fallback: Vector3) -> Vector3:
	var v: Vector3 = vec3(raw, fallback)
	if not is_finite(v.x) or not is_finite(v.y) or not is_finite(v.z):
		return fallback
	return Vector3(clampf(v.x, -4096.0, 4096.0), clampf(v.y, -4096.0, 4096.0), clampf(v.z, -4096.0, 4096.0))


static func clean_decal_dict(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw as Dictionary
	var pack_id: String = str(src.get("pack_id", "")).strip_edges()
	var tex_id: String = str(src.get("tex_id", "")).strip_edges().to_lower()
	var has_pack: bool = DecalPackLib.is_pack_id(pack_id)
	var has_tex: bool = (not has_pack) and TextureLib.id_ok(tex_id)
	if not has_pack and not has_tex:
		return {}

	var did: String = str(src.get("id", "")).strip_edges()
	if did.is_empty():
		did = make_decal_id()
	else:
		did = did.substr(0, 24)

	var p: Vector3 = _clean_vec3_arr(src.get("pos"), Vector3.ZERO)
	var r: Vector3 = _clean_vec3_arr(src.get("rot"), Vector3.ZERO)
	r = Vector3(wrapf(r.x, -180.0, 180.0), wrapf(r.y, -180.0, 180.0), wrapf(r.z, -180.0, 180.0))
	var sz: Vector3 = _clean_vec3_arr(src.get("size"), Vector3(1.5, DECAL_DEFAULT_DEPTH, 1.5))
	sz = Vector3(
		clampf(absf(sz.x), 0.05, 64.0),
		clampf(absf(sz.y), DECAL_MIN_DEPTH, DECAL_MAX_DEPTH),
		clampf(absf(sz.z), 0.05, 64.0)
	)

	var blend_v: float = float(src.get("blend", 0.0))
	if not is_finite(blend_v):
		blend_v = 0.0
	blend_v = clampf(blend_v, 0.0, 1.0)

	var op_v: float = float(src.get("opacity", 1.0))
	if not is_finite(op_v):
		op_v = 1.0
	op_v = clampf(op_v, 0.05, 1.0)

	var neon_on: bool = bool(src.get("neon", false))
	var neon_e: float = float(src.get("neon_energy", 1.8))
	if not is_finite(neon_e):
		neon_e = 1.8
	neon_e = clampf(neon_e, 0.2, 4.0)

	var out: Dictionary = {
		"id": did,
		"pos": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)],
		"rot": [snappedf(r.x, 0.01), snappedf(r.y, 0.01), snappedf(r.z, 0.01)],
		"size": [snappedf(sz.x, 0.001), snappedf(sz.y, 0.001), snappedf(sz.z, 0.001)],
		"blend": snappedf(blend_v, 0.01),
		"opacity": snappedf(op_v, 0.01),
		"neon": neon_on,
		"neon_energy": snappedf(neon_e, 0.05),
		"flip_x": bool(src.get("flip_x", false)),
		"flip_y": bool(src.get("flip_y", false)),
	}
	if has_pack:
		out["pack_id"] = pack_id
	else:
		out["tex_id"] = tex_id

	if src.has("tint"):
		var tc: Color = to_color(src.get("tint"))
		if not tc.is_equal_approx(Color.WHITE):
			out["tint"] = [snappedf(tc.r, 0.005), snappedf(tc.g, 0.005), snappedf(tc.b, 0.005), snappedf(tc.a, 0.005)]

	return out


static func clean_decals_array(raw: Variant) -> Array:
	if not (raw is Array):
		return []
	var out: Array = []
	var seen_ids: Dictionary = {}
	for item in (raw as Array):
		if out.size() >= MAX_MAP_DECALS:
			break
		var cln: Dictionary = clean_decal_dict(item)
		if cln.is_empty():
			continue
		var did: String = str(cln["id"])
		if seen_ids.has(did):
			did = make_decal_id()
			cln["id"] = did
		seen_ids[did] = true
		out.append(cln)
	return out


static func resolve_decal_image(d: Dictionary) -> Image:
	if not (d is Dictionary):
		return null
	var pack_id: String = str(d.get("pack_id", ""))
	if DecalPackLib.is_pack_id(pack_id):
		return DecalPackLib.get_sticker_image(pack_id)
	var tex_id: String = str(d.get("tex_id", ""))
	if TextureLib.id_ok(tex_id):
		var rec: Dictionary = TextureLib.get_tex_rec(tex_id)
		if not rec.is_empty():
			return TextureLib.decode_image(rec)
	return null


static func resolve_decal_texture(d: Dictionary) -> ImageTexture:
	if not (d is Dictionary):
		return null
	var fx: bool = bool(d.get("flip_x", false))
	var fy: bool = bool(d.get("flip_y", false))
	var pack_id: String = str(d.get("pack_id", ""))
	var tex_id: String = str(d.get("tex_id", ""))
	var base_key := ""
	var base_tex: ImageTexture = null
	if DecalPackLib.is_pack_id(pack_id):
		base_key = "pack:" + pack_id
		base_tex = DecalPackLib.get_sticker_texture(pack_id)
	elif TextureLib.id_ok(tex_id):
		var rec: Dictionary = TextureLib.get_tex_rec(tex_id)
		var sha: String = str(rec.get("content_sha", tex_id))
		base_key = "tex:" + tex_id + ":" + sha.substr(0, 12)
		base_tex = TextureLib.get_image_texture(tex_id)
	if base_tex == null:
		return null
	if not fx and not fy:
		return base_tex
	var fkey := "%s|%d%d" % [base_key, 1 if fx else 0, 1 if fy else 0]
	if _decal_flip_tex_cache.has(fkey):
		var cached = _decal_flip_tex_cache[fkey]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var img: Image = resolve_decal_image(d)
	if img == null or img.is_empty():
		return base_tex
	if fx:
		img.flip_x()
	if fy:
		img.flip_y()
	img.generate_mipmaps()
	var ftex := ImageTexture.create_from_image(img)
	if ftex == null:
		return base_tex
	if _decal_flip_tex_cache.size() >= 64:
		_decal_flip_tex_cache.clear()
	_decal_flip_tex_cache[fkey] = ftex
	return ftex


static func apply_decal_node_props(decal: Decal, d: Dictionary, pivot_offset: Vector3 = Vector3.ZERO, preview_only: bool = false) -> bool:
	if decal == null or not (d is Dictionary):
		return false
	var tex: ImageTexture = resolve_decal_texture(d)
	if tex == null:
		return false
	var pos_v: Vector3 = _clean_vec3_arr(d.get("pos"), Vector3.ZERO) - pivot_offset
	var rot_v: Vector3 = _clean_vec3_arr(d.get("rot"), Vector3.ZERO)
	var sz_v: Vector3 = _clean_vec3_arr(d.get("size"), Vector3(1.5, DECAL_DEFAULT_DEPTH, 1.5))
	var w: float = clampf(absf(sz_v.x), 0.05, 64.0)
	var depth: float = clampf(absf(sz_v.y), DECAL_MIN_DEPTH, DECAL_MAX_DEPTH)
	var h: float = clampf(absf(sz_v.z), 0.05, 64.0)
	var blend_v: float = clampf(float(d.get("blend", 0.0)), 0.0, 1.0)
	var op_v: float = clampf(float(d.get("opacity", 1.0)), 0.05, 1.0)
	var tint_c: Color = to_color(d["tint"]) if d.has("tint") else Color.WHITE

	decal.texture_albedo = tex
	decal.position = pos_v
	decal.rotation_degrees = rot_v
	decal.size = Vector3(w, depth, h)
	decal.albedo_mix = lerpf(1.0, 0.50, blend_v)
	decal.modulate = Color(tint_c.r, tint_c.g, tint_c.b, clampf(op_v * lerpf(1.0, 0.80, blend_v), 0.02, 1.0))
	decal.normal_fade = 0.35
	decal.upper_fade = 0.25
	decal.lower_fade = 0.25

	if bool(d.get("neon", false)):
		decal.texture_emission = tex
		decal.emission_energy = clampf(float(d.get("neon_energy", 1.8)), 0.2, 4.0)
	else:
		decal.texture_emission = null
		decal.emission_energy = 0.0

	decal.cull_mask = DECAL_CULL_MASK
	decal.distance_fade_enabled = not preview_only
	decal.distance_fade_begin = clampf(maxf(w, h) * 18.0, 35.0, 95.0)
	decal.distance_fade_length = 15.0
	return true


static func build_decal_node(d: Dictionary, pivot_offset: Vector3 = Vector3.ZERO, preview_only: bool = false) -> Decal:
	var decal := Decal.new()
	var did: String = str(d.get("id", ""))
	if not did.is_empty():
		decal.name = "Decal_" + did
		decal.set_meta("decal_id", did)
	if not apply_decal_node_props(decal, d, pivot_offset, preview_only):
		decal.queue_free()
		return null
	return decal


static func build_decals(host: Node, decals: Array, preview_only: bool = false) -> Node3D:
	if host == null:
		return null
	var prev := host.get_node_or_null("MapDecals")
	if prev != null:
		host.remove_child(prev)
		prev.queue_free()
	var cln: Array = clean_decals_array(decals)
	if cln.is_empty():
		return null
	var root := Node3D.new()
	root.name = "MapDecals"
	host.add_child(root)
	for dd in cln:
		var node := build_decal_node(dd as Dictionary, Vector3.ZERO, preview_only)
		if node != null:
			root.add_child(node)
	return root

## Пошаговая сборка декалей с бюджетом времени на кадр, чтобы анимация загрузки не замирала.
static func build_decals_async(host: Node, decals: Array, tree: SceneTree, preview_only: bool = false, slice_budget_usec: int = 8000) -> Node3D:
	if host == null or not is_instance_valid(host) or tree == null:
		return null
	var prev := host.get_node_or_null("MapDecals")
	if prev != null:
		host.remove_child(prev)
		prev.queue_free()
	var cln: Array = clean_decals_array(decals)
	if cln.is_empty():
		return null
	var root := Node3D.new()
	root.name = "MapDecals"
	host.add_child(root)
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var slice_start_usec: int = Time.get_ticks_usec()
	for dd in cln:
		var node := build_decal_node(dd as Dictionary, Vector3.ZERO, preview_only)
		if node != null:
			root.add_child(node)
		if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
			await tree.process_frame
			if not is_instance_valid(host) or not host.is_inside_tree():
				return null
			slice_start_usec = Time.get_ticks_usec()
	return root

static func _decode_paint_image_b64(b64: String) -> Image:
	if b64 == "":
		return null
	var buf := Marshalls.base64_to_raw(b64)
	return decode_paint_image_bytes(buf)

static func get_cached_paint_image(b64: String) -> Image:
	if b64 == "":
		return null
	var key := "%d|%d" % [hash(b64), b64.length()]
	if _paint_img_cache.has(key):
		return _paint_img_cache[key]
	var img := _decode_paint_image_b64(b64)
	if img == null:
		return null
	if _paint_img_cache.size() > 512:
		_paint_img_cache.clear()
	_paint_img_cache[key] = img
	return img

static func _get_runtime_paint_image_nocache(b64: String) -> Image:
	var key := "%d|%d" % [hash(b64), b64.length()]
	if _paint_img_cache.has(key):
		return _paint_img_cache[key]
	return _decode_paint_image_b64(b64)

static func get_cached_paint_tex(b64: String, with_mipmaps: bool = true) -> ImageTexture:
	if b64 == "":
		return null
	var game_mode: bool = is_runtime_game_mode()
	var downscale_potato: bool = game_mode and _is_potato_preset()
	var key := "%d|%d|%d|%d" % [hash(b64), b64.length(), 1 if with_mipmaps else 0, 1 if downscale_potato else 0]
	if _paint_tex_cache.has(key):
		var cached = _paint_tex_cache[key]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var img := _get_runtime_paint_image_nocache(b64) if game_mode else get_cached_paint_image(b64)
	if img == null:
		return null
	var tex_img := img
	var duplicated := false
	if downscale_potato:
		var iw: int = tex_img.get_width()
		var ih: int = tex_img.get_height()
		var imax: int = maxi(iw, ih)
		if imax > PAINT_POTATO_MAX_DIM:
			if not duplicated:
				tex_img = img.duplicate() as Image
				duplicated = true
			var sc: float = float(PAINT_POTATO_MAX_DIM) / float(imax)
			var interp: Image.Interpolation = Image.INTERPOLATE_BILINEAR if with_mipmaps else Image.INTERPOLATE_NEAREST
			tex_img.resize(maxi(1, int(round(float(iw) * sc))), maxi(1, int(round(float(ih) * sc))), interp)
	if with_mipmaps and not tex_img.has_mipmaps():
		if not duplicated and not game_mode:
			tex_img = img.duplicate() as Image
			duplicated = true
		PixelPainter.bleed_transparent_rgb(tex_img, 2)
		tex_img.generate_mipmaps()
	var itex := ImageTexture.create_from_image(tex_img)
	if _paint_tex_cache.size() > 512:
		_paint_tex_cache.clear()
	_paint_tex_cache[key] = itex
	return itex

static func get_cached_paint_glow_tex(b64: String) -> ImageTexture:
	if b64.is_empty():
		return null
	var key := "%d|%d" % [hash(b64), b64.length()]
	if _paint_glow_tex_cache.has(key):
		var cached = _paint_glow_tex_cache[key]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var buf := Marshalls.base64_to_raw(b64)
	var img := decode_paint_glow_image_bytes(buf)
	if img == null:
		return null
	var itex := ImageTexture.create_from_image(img)
	if _paint_glow_tex_cache.size() > 512:
		_paint_glow_tex_cache.clear()
	_paint_glow_tex_cache[key] = itex
	return itex

## Создаёт или возвращает из кэша единую текстуру (базовый цвет + рисунок поверх), чтобы рендерить в 1 непрозрачный проход без next_pass!
static func get_cached_composited_paint_tex(b64: String, base_col: Color, with_mipmaps: bool = false) -> ImageTexture:
	if b64 == "":
		return null
	var key := "%d|%d|%s|%d" % [hash(b64), b64.length(), base_col.to_html(false), 1 if with_mipmaps else 0]
	if _paint_comp_tex_cache.has(key):
		var cached = _paint_comp_tex_cache[key]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var game_mode: bool = is_runtime_game_mode()
	var src_img := _get_runtime_paint_image_nocache(b64) if game_mode else get_cached_paint_image(b64)
	if src_img == null:
		return null
	var w := src_img.get_width()
	var h := src_img.get_height()
	var bg := Image.create(w, h, false, Image.FORMAT_RGBA8)
	bg.fill(Color(base_col.r, base_col.g, base_col.b, 1.0))
	bg.blend_rect(src_img, Rect2i(0, 0, w, h), Vector2i.ZERO)
	if with_mipmaps:
		bg.generate_mipmaps()
	var itex := ImageTexture.create_from_image(bg)
	if _paint_comp_tex_cache.size() > 512:
		_paint_comp_tex_cache.clear()
	_paint_comp_tex_cache[key] = itex
	return itex

static func _get_layered_paint_shader(alpha_mode: bool) -> Shader:
	if not alpha_mode:
		return LAYERED_PAINT_SHADER
	if _paint_layered_shader_alpha != null:
		return _paint_layered_shader_alpha
	var code: String = LAYERED_PAINT_SHADER.code.replace(
		"ALBEDO = final_col;",
		"ALBEDO = final_col;\n\tALPHA = max(base_tint.a, paint.a);"
	)
	var sh := Shader.new()
	sh.code = code
	_paint_layered_shader_alpha = sh
	return sh

static func get_cached_layered_paint_material(o: Dictionary, col: Color, ghost: bool = false, cacheable: bool = true, ignore_tier_cap: bool = false) -> ShaderMaterial:
	var b64 := get_paint_b64(o)
	if b64.is_empty():
		return null
	var flt := get_paint_filter(o)
	var use_nearest: bool = (flt == "nearest")
	var itex := get_cached_paint_tex(b64, not use_nearest)
	if itex == null:
		return null
	var raw_ltid: String = lib_tex_of(o)
	var override_paint: bool = (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var ltid: String = "" if override_paint else raw_ltid
	var base_tex: ImageTexture = TextureLib.get_image_texture(ltid) if not ltid.is_empty() else null
	var use_base_tex: bool = (base_tex != null)
	var l_sc: float = clampf(float(o.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
	var l_rot: float = tex_rot_of(o)
	var want_ap: bool = bool(o.get("tex_random", true))
	var use_ap: bool = want_ap if ignore_tier_cap else (want_ap and TextureLib.is_anti_pattern_allowed())
	var gloss_v: bool = is_gloss_of(o)
	var glow_v: float = clampf(float(o.get("glow", 0.0)), 0.0, 100.0)
	var base_tint: Color = (col if bool(o.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, col.a)) if use_base_tex else col
	var alpha_mode: bool = base_tint.a < 0.999 or ghost
	var glow_b64: String = get_paint_glow_b64(o)
	var mkey := ""
	if cacheable:
		var base_sha := ""
		if use_base_tex:
			var rec := TextureLib.get_tex_rec(ltid)
			base_sha = str(rec.get("content_sha", ltid)).substr(0, 16)
		mkey = "%d|%d|%d|%d|%s|%s|%.3f|%.1f|%s|%d|%.2f|%d|%d|%d|%d" % [
			hash(b64),
			b64.length(),
			hash(glow_b64) if not glow_b64.is_empty() else 0,
			glow_b64.length(),
			ltid,
			base_sha,
			snappedf(l_sc, 0.005),
			snappedf(l_rot, 0.5),
			base_tint.to_html(true),
			1 if gloss_v else 0,
			snappedf(glow_v, 0.1),
			1 if alpha_mode else 0,
			1 if use_nearest else 0,
			1 if want_ap else 0,
			1 if ignore_tier_cap else 0,
		]
		if _paint_layered_mat_cache.has(mkey):
			var cmat = _paint_layered_mat_cache[mkey]
			if cmat is ShaderMaterial:
				var csm := cmat as ShaderMaterial
				csm.set_shader_parameter("use_anti_pattern", use_ap)
				return csm
	var smat := ShaderMaterial.new()
	smat.shader = _get_layered_paint_shader(alpha_mode)
	smat.set_shader_parameter("use_base_tex", use_base_tex)
	if use_base_tex:
		smat.set_shader_parameter("base_tex", base_tex)
	smat.set_shader_parameter("base_uv_scale", l_sc)
	smat.set_shader_parameter("base_uv_rot", l_rot)
	smat.set_shader_parameter("use_anti_pattern", use_ap)
	smat.set_shader_parameter("base_tint", base_tint)
	smat.set_shader_parameter("roughness_val", 0.12 if gloss_v else 0.82)
	smat.set_shader_parameter("metallic_val", 0.15 if gloss_v else 0.0)
	smat.set_shader_parameter("base_specular", 0.85 if gloss_v else 0.5)
	smat.set_shader_parameter("glow_strength", glow_v)
	smat.set_shader_parameter("paint_use_nearest", use_nearest)
	if use_nearest:
		smat.set_shader_parameter("paint_tex_nearest", itex)
	else:
		smat.set_shader_parameter("paint_tex_linear", itex)
	smat.set_shader_parameter("paint_roughness", 0.16 if gloss_v else 0.88)
	smat.set_shader_parameter("paint_specular", 0.75 if gloss_v else 0.12)
	if not glow_b64.is_empty():
		var glow_itex := get_cached_paint_glow_tex(glow_b64)
		if glow_itex != null:
			smat.set_shader_parameter("paint_glow_tex", glow_itex)
	smat.set_meta("is_paint_layered", true)
	smat.set_meta("want_anti_pattern", want_ap)
	smat.set_meta("paint_hash", hash(b64))
	smat.set_meta("tex_id", ltid)
	if not ignore_tier_cap:
		TextureLib.register_anti_pattern_material(smat)
	if cacheable and not mkey.is_empty():
		if _paint_layered_mat_cache.size() >= 512:
			_paint_layered_mat_cache.clear()
		_paint_layered_mat_cache[mkey] = smat
	return smat

static func base_size_for_type(type: String) -> Vector3:
	match type:
		"slab": return Vector3(4.0, 0.4, 4.0)
		"wall": return Vector3(4.0, 4.0, 0.4)
		"beam": return Vector3(6.0, 0.4, 0.4)
		"pillar": return Vector3(1.0, 4.0, 1.0)
		"tile": return Vector3(4.0, 0.1, 4.0)
		"ramp", "roof": return Vector3(4.0, 2.0, 4.0)
		"column": return Vector3(0.5, 4.0, 0.5)
		"sphere": return Vector3(2.0, 2.0, 2.0)
		"hemisphere": return Vector3(2.0, 1.0, 2.0)
		"cone", "prism", "hexcol", "frustum", "pentcol", "octcol": return Vector3(1.0, 2.0, 1.0)
		"pyramid": return Vector3(1.5, 3.0, 1.5)
		"capsule": return Vector3(0.5, 4.0, 0.5)
		"disc": return Vector3(2.0, 0.2, 2.0)
		"stick": return Vector3(0.08, 4.0, 0.08)
		"ring": return Vector3(2.0, 0.5, 2.0)
		"pipe": return Vector3(2.0, 4.0, 2.0)
		"octa", "diamond": return Vector3(2.0, 2.0, 2.0)
		"drone": return Vector3(0.44, 0.44, 0.44)
		"mannequin": return Vector3(0.64, 1.80, 0.28)
		"light": return Vector3(0.6, 0.6, 0.6)
		"duel_spawn_1", "duel_spawn_2": return Vector3(0.64, 0.64, 0.64)
		"freeze_spawn_blue", "freeze_spawn_orange": return Vector3(11.6, 0.36, 2.8)
		"duel_zone_box": return Vector3(20.0, 20.0, 20.0)
		"gate_sq", "gate_circle", "sig_door_sq", "sig_door_circle", "sig_frame_sq", "sig_frame_circle", "pattern_door_sq", "pattern_door_circle", "pattern_frame_sq", "pattern_frame_circle", "oneway_door_sq", "oneway_door_circle", "duel_role_door_orange_sq", "duel_role_door_orange_circle", "duel_role_door_blue_sq", "duel_role_door_blue_circle": return Vector3(4.0, 4.0, 0.24)
		_: return Vector3(2.0, 2.0, 2.0)

static func is_freeze_spawn_type(t: String) -> bool:
	return t == "freeze_spawn_blue" or t == "freeze_spawn_orange"

static func clamp_obj_scale(type: String, s: Vector3) -> Vector3:
	if type == "drone" or type == "light":
		return s.clamp(Vector3(0.05, 0.05, 0.05), Vector3(1000.0, 1000.0, 1000.0))
	if type == "freeze_spawn_blue" or type == "freeze_spawn_orange":
		return Vector3.ONE
	if type == "gate_sq" or type == "gate_circle" or type.begins_with("sig_") or type.begins_with("pattern_") or type.begins_with("oneway_") or type.begins_with("duel_role_door_"):
		var base := base_size_for_type(type)
		var min_x := DRONE_COLL_SIZE / base.x
		var min_y := DRONE_COLL_SIZE / base.y
		var min_z := MIN_GATE_THICKNESS / base.z
		return Vector3(
			clampf(absf(s.x), min_x, 1000.0),
			clampf(absf(s.y), min_y, 1000.0),
			clampf(absf(s.z), min_z, 1000.0)
		)
	var base := base_size_for_type(type)
	var sz := (base * s).abs()
	var is_thin := (type == "slab" or type == "wall" or type == "tile" or type == "beam" or type == "stick")
	var min_thick := MIN_MAP_OBJECT_THICKNESS if is_thin else MIN_MAP_OBJECT_SIZE
	sz.x = maxf(sz.x, min_thick)
	sz.y = maxf(sz.y, min_thick)
	sz.z = maxf(sz.z, min_thick)
	var mx := maxf(sz.x, maxf(sz.y, sz.z))
	if mx < MIN_MAP_OBJECT_SIZE:
		var k := MIN_MAP_OBJECT_SIZE / maxf(mx, 0.001)
		sz *= k
	var clamped_s := sz / base
	return clamped_s.max(Vector3(0.005, 0.005, 0.005))

static func get_parts_min_scale(parts: Array) -> float:
	var req_scale := 0.02
	for p in parts:
		if not (p is Dictionary):
			continue
		var ty := str(p.get("type", "block"))
		var sc := clamp_obj_scale(ty, vec3(p.get("scale"), Vector3.ONE))
		var base := base_size_for_type(ty)
		if ty == "carved" and p.has("v"):
			var v = p["v"]
			if v is PackedFloat32Array or v is Array:
				var min_v := Vector3(INF, INF, INF)
				var max_v := Vector3(-INF, -INF, -INF)
				for k in range(0, v.size() - 2, 3):
					var pt := Vector3(float(v[k]), float(v[k + 1]), float(v[k + 2]))
					min_v = min_v.min(pt)
					max_v = max_v.max(pt)
				if min_v.x != INF:
					base = (max_v - min_v).max(Vector3(0.01, 0.01, 0.01))
		elif ty == "baked" and p.has("parts"):
			var sub_req: float = get_parts_min_scale(p["parts"])
			req_scale = maxf(req_scale, sub_req)
			continue
		var eff := (base * sc).abs()
		var mx := maxf(eff.x, maxf(eff.y, eff.z))
		var is_thin := (ty == "slab" or ty == "wall" or ty == "tile" or ty == "beam" or ty == "carved" or ty == "stick")
		var min_lim := MIN_MAP_OBJECT_THICKNESS * 0.5 if is_thin else MIN_MAP_OBJECT_SIZE * 0.5
		var mn := minf(eff.x, minf(eff.y, eff.z))
		var s_for_mx := (MIN_MAP_OBJECT_SIZE * 0.5) / maxf(mx, 0.001)
		var s_for_mn := min_lim / maxf(mn, 0.001)
		var part_req := maxf(s_for_mx, s_for_mn)
		req_scale = maxf(req_scale, part_req)
	return clampf(req_scale, 0.02, 1.0)

static func make_mesh(type: String, s: Vector3) -> Mesh:
	s = clamp_obj_scale(type, s)
	var ck := "%s|%.3f|%.3f|%.3f" % [type, s.x, s.y, s.z]
	if _mesh_cache.has(ck):
		return _mesh_cache[ck]
	if _mesh_cache.size() > 3000:
		_mesh_cache.clear()
	var m: Mesh
	if BAKE_ANISO.has(type):
		m = _aniso(_make_mesh_raw(type, Vector3.ONE), s)
	else:
		m = _make_mesh_raw(type, s)
	_mesh_cache[ck] = m
	return m

static func _aniso(m: Mesh, k: Vector3) -> ArrayMesh:
	var a: Array = m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in range(v.size()):
		v[i] = v[i] * k
		n[i] = (n[i] / k).normalized()
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return am

static func pipe_wall_of(o: Dictionary) -> float:
	return clampf(float(o.get("pipe_wall", PIPE_WALL_DEFAULT)), 0.02, 0.95)

static func make_pipe_mesh(s: Vector3, wall: float = PIPE_WALL_DEFAULT) -> Mesh:
	s = clamp_obj_scale("pipe", s)
	var w := clampf(wall, 0.02, 0.95)
	var ck := "pipe|%.3f|%.3f|%.3f|%.3f" % [s.x, s.y, s.z, w]
	if _mesh_cache.has(ck):
		return _mesh_cache[ck]
	if _mesh_cache.size() > 3000:
		_mesh_cache.clear()
	var m: Mesh = _aniso(_make_pipe_mesh(24, Vector3.ONE, w), s)
	_mesh_cache[ck] = m
	return m

static func _make_pipe_mesh(rad_segs: int, s: Vector3 = Vector3.ONE, wall: float = PIPE_WALL_DEFAULT) -> ArrayMesh:
	const R_OUT := 1.0
	const HALF_H := 2.0
	var r_in := clampf(R_OUT - wall, 0.05, 0.98)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	var step := TAU / float(rad_segs)
	for i in range(rad_segs):
		var a0 := step * float(i)
		var a1 := step * float(i + 1)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var u0 := float(i) / float(rad_segs)
		var u1 := float(i + 1) / float(rad_segs)
		var n0 := Vector3(c0, 0.0, s0)
		var n1 := Vector3(c1, 0.0, s1)
		var p0t := Vector3(R_OUT * c0, HALF_H, R_OUT * s0) * s
		var p1t := Vector3(R_OUT * c1, HALF_H, R_OUT * s1) * s
		var p0b := Vector3(R_OUT * c0, -HALF_H, R_OUT * s0) * s
		var p1b := Vector3(R_OUT * c1, -HALF_H, R_OUT * s1) * s
		vs.append_array(PackedVector3Array([p1t, p0t, p1b, p0t, p0b, p1b]))
		ns.append_array(PackedVector3Array([n1, n0, n1, n0, n0, n1]))
		uvs.append_array(PackedVector2Array([Vector2(u1, 0.0), Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0)]))
		var q0t := Vector3(r_in * c0, HALF_H, r_in * s0) * s
		var q1t := Vector3(r_in * c1, HALF_H, r_in * s1) * s
		var q0b := Vector3(r_in * c0, -HALF_H, r_in * s0) * s
		var q1b := Vector3(r_in * c1, -HALF_H, r_in * s1) * s
		vs.append_array(PackedVector3Array([q1t, q1b, q0t, q0t, q1b, q0b]))
		ns.append_array(PackedVector3Array([-n1, -n1, -n0, -n0, -n1, -n0]))
		uvs.append_array(PackedVector2Array([Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 0.0), Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)]))
		var uv_p0 := Vector2(0.5 + 0.5 * c0, 0.5 + 0.5 * s0)
		var uv_p1 := Vector2(0.5 + 0.5 * c1, 0.5 + 0.5 * s1)
		var uv_q0 := Vector2(0.5 + 0.5 * (r_in / R_OUT) * c0, 0.5 + 0.5 * (r_in / R_OUT) * s0)
		var uv_q1 := Vector2(0.5 + 0.5 * (r_in / R_OUT) * c1, 0.5 + 0.5 * (r_in / R_OUT) * s1)
		vs.append_array(PackedVector3Array([q0t, p0t, p1t, q0t, p1t, q1t]))
		ns.append_array(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]))
		uvs.append_array(PackedVector2Array([uv_q0, uv_p0, uv_p1, uv_q0, uv_p1, uv_q1]))
		vs.append_array(PackedVector3Array([q0b, p1b, p0b, q0b, q1b, p1b]))
		ns.append_array(PackedVector3Array([Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN]))
		uvs.append_array(PackedVector2Array([uv_q0, uv_p1, uv_p0, uv_q0, uv_q1, uv_p1]))
	var ix := PackedInt32Array()
	ix.resize(vs.size())
	for j in range(vs.size()):
		ix[j] = j
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return am

static func _make_mannequin_mesh() -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ixs := PackedInt32Array()
	var add_part := func(m: Mesh, xf: Transform3D) -> void:
		var a: Array = m.surface_get_arrays(0)
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var puv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var base := vs.size()
		var nmat := xf.basis.inverse().transposed()
		for i in range(pv.size()):
			vs.append(xf * pv[i])
			ns.append((nmat * pn[i]).normalized())
			uvs.append(puv[i] if i < puv.size() else Vector2.ZERO)
		var pix = a[Mesh.ARRAY_INDEX]
		if pix != null:
			for idx in (pix as PackedInt32Array):
				ixs.append(base + idx)
		else:
			for i in range(pv.size()):
				ixs.append(base + i)
	# Голова (верх ровно +0.90)
	var head := SphereMesh.new()
	head.radius = 0.095
	head.height = 0.23
	head.radial_segments = 10
	head.rings = 5
	add_part.call(head, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.785, 0.0)))
	# Шея
	var neck := CylinderMesh.new()
	neck.top_radius = 0.052
	neck.bottom_radius = 0.058
	neck.height = 0.11
	neck.radial_segments = 8
	neck.rings = 1
	add_part.call(neck, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.635, 0.0)))
	# Торс
	var torso := CylinderMesh.new()
	torso.top_radius = 0.19
	torso.bottom_radius = 0.145
	torso.height = 0.44
	torso.radial_segments = 10
	torso.rings = 1
	add_part.call(torso, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.62)), Vector3(0.0, 0.37, 0.0)))
	# Таз
	var pelvis := CylinderMesh.new()
	pelvis.top_radius = 0.15
	pelvis.bottom_radius = 0.155
	pelvis.height = 0.16
	pelvis.radial_segments = 10
	pelvis.rings = 1
	add_part.call(pelvis, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.68)), Vector3(0.0, 0.08, 0.0)))
	# Ноги и ступни (низ ровно -0.90, рост 1.80 м)
	var leg := CylinderMesh.new()
	leg.top_radius = 0.075
	leg.bottom_radius = 0.048
	leg.height = 0.90
	leg.radial_segments = 8
	leg.rings = 1
	var foot := BoxMesh.new()
	foot.size = Vector3(0.095, 0.07, 0.22)
	var arm := CapsuleMesh.new()
	arm.radius = 0.046
	arm.height = 0.60
	arm.radial_segments = 8
	arm.rings = 2
	for side in [-1.0, 1.0]:
		add_part.call(leg, Transform3D(Basis.IDENTITY, Vector3(side * 0.092, -0.44, 0.0)))
		add_part.call(foot, Transform3D(Basis.IDENTITY, Vector3(side * 0.092, -0.865, -0.05)))
		add_part.call(arm, Transform3D(Basis(Vector3.FORWARD, -side * 0.12), Vector3(side * 0.24, 0.28, 0.0)))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = ixs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

static func _make_mesh_raw(type: String, s: Vector3) -> Mesh:
	s = clamp_obj_scale(type, s)
	var d_max := maxf(s.x, maxf(s.y, s.z))
	var rad_hi: int = 16 if d_max >= 1.5 else (12 if d_max >= 0.8 else (8 if d_max >= 0.35 else 6))
	var sph_rings: int = 8 if d_max >= 1.5 else (6 if d_max >= 0.8 else (4 if d_max >= 0.35 else 3))
	if type == "mannequin":
		return _make_mannequin_mesh()
	if type == "drone":
		var dr := SphereMesh.new()
		dr.radius = 0.22
		dr.height = 0.44
		dr.radial_segments = 6
		dr.rings = 2
		return dr
	if type == "light":
		var lm := SphereMesh.new()
		lm.radius = 0.3
		lm.height = 0.6
		lm.radial_segments = 6
		lm.rings = 2
		return lm
	if type == "duel_spawn_1" or type == "duel_spawn_2":
		var ds := SphereMesh.new()
		ds.radius = 0.32 * maxf(s.x, s.z)
		ds.height = 0.64 * s.y
		ds.radial_segments = 16
		ds.rings = 8
		return ds
	if type == "freeze_spawn_blue" or type == "freeze_spawn_orange":
		var fp := BoxMesh.new()
		fp.size = Vector3(11.6, 0.36, 2.8)
		return fp
	if type == "duel_zone_box":
		var dz := BoxMesh.new()
		dz.size = Vector3(20.0, 20.0, 20.0) * s
		return dz
	if type == "gate_circle" or type == "sig_door_circle" or type == "sig_frame_circle" or type == "pattern_door_circle" or type == "pattern_frame_circle" or type == "oneway_door_circle" or type == "duel_role_door_orange_circle" or type == "duel_role_door_blue_circle":
		var c := CylinderMesh.new()
		c.radial_segments = 48
		c.rings = 1
		c.top_radius = 2.0
		c.bottom_radius = 2.0
		c.height = 0.24
		var a: Array = c.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var rot := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		for i in range(v.size()):
			var p := rot * v[i]
			p.x *= s.x
			p.y *= s.y
			p.z *= s.z
			v[i] = p
			var norm := rot.basis * n[i]
			n[i] = norm.normalized()
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = null
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return am
	if type == "column":
		var c := CylinderMesh.new()
		c.radial_segments = rad_hi
		c.rings = 1
		var r := 0.25 * (s.x + s.z)
		c.top_radius = r
		c.bottom_radius = r
		c.height = 4.0 * s.y
		return c
	if type == "sphere":
		var sp := SphereMesh.new()
		sp.radial_segments = rad_hi
		sp.rings = sph_rings
		sp.radius = s.x
		sp.height = 2.0 * s.y
		return sp
	if type == "ramp":
		var p := PrismMesh.new()
		p.left_to_right = 1.0
		p.size = Vector3(4.0, 2.0, 4.0) * s
		return p
	if type == "cone":
		var cn := CylinderMesh.new()
		cn.radial_segments = rad_hi
		cn.rings = 1
		cn.top_radius = 0.0
		cn.bottom_radius = 0.5 * (s.x + s.z)
		cn.height = 2.0 * s.y
		return cn
	if type == "pyramid":
		var py := CylinderMesh.new()
		py.radial_segments = 4
		py.rings = 1
		py.top_radius = 0.0
		py.bottom_radius = 0.75 * (s.x + s.z)
		py.height = 3.0 * s.y
		return py
	if type == "prism" or type == "hexcol":
		var pr := CylinderMesh.new()
		pr.rings = 1
		pr.radial_segments = 3 if type == "prism" else 6
		pr.top_radius = 0.5 * (s.x + s.z)
		pr.bottom_radius = pr.top_radius
		pr.height = 2.0 * s.y
		return pr
	if type == "hemisphere":
		var hs := SphereMesh.new()
		hs.radial_segments = rad_hi
		hs.rings = sph_rings
		hs.is_hemisphere = true
		hs.radius = s.x
		hs.height = s.y
		return hs
	if type == "capsule":
		var cp := CapsuleMesh.new()
		cp.radial_segments = rad_hi
		cp.rings = 3 if d_max >= 1.5 else (2 if d_max >= 0.6 else 1)
		cp.radius = 0.25 * (s.x + s.z)
		cp.height = maxf(4.0 * s.y, 2.0 * cp.radius)
		return cp
	if type == "disc":
		var dc := CylinderMesh.new()
		dc.radial_segments = rad_hi
		dc.rings = 1
		dc.top_radius = 1.0
		dc.bottom_radius = 1.0
		dc.height = 0.2
		return dc
	if type == "stick":
		var stk := CylinderMesh.new()
		stk.radial_segments = maxi(rad_hi, 8)
		stk.rings = 1
		var r := 0.02 * (s.x + s.z)
		stk.top_radius = r
		stk.bottom_radius = r
		stk.height = 4.0 * s.y
		return stk
	if type == "ring":
		var tr := TorusMesh.new()
		tr.inner_radius = 0.75 * (s.x + s.z)
		tr.outer_radius = 1.0 * (s.x + s.z)
		tr.rings = 12 if d_max >= 1.0 else 8
		tr.ring_segments = 6 if d_max >= 1.0 else 4
		return tr
	if type == "pipe":
		return _make_pipe_mesh(24 if d_max >= 0.8 else 16, s)
	if type == "octa" or type == "diamond":
		var oc := SphereMesh.new()
		oc.radial_segments = 4 if type == "octa" else 6
		oc.rings = 2
		oc.radius = 1.0 * s.x
		oc.height = 2.0 * s.y
		return oc
	if type == "frustum":
		var fr := CylinderMesh.new()
		fr.radial_segments = 24
		fr.rings = 1
		fr.top_radius = 0.25 * (s.x + s.z)
		fr.bottom_radius = 0.5 * (s.x + s.z)
		fr.height = 2.0 * s.y
		return fr
	if type == "pentcol" or type == "octcol":
		var pc := CylinderMesh.new()
		pc.rings = 1
		pc.radial_segments = 5 if type == "pentcol" else 8
		pc.top_radius = 0.5 * (s.x + s.z)
		pc.bottom_radius = pc.top_radius
		pc.height = 2.0 * s.y
		return pc
	if type == "roof":
		var rf := PrismMesh.new()
		rf.left_to_right = 0.5
		rf.size = Vector3(4.0, 2.0, 4.0) * s
		return rf
	var b := BoxMesh.new()
	if type == "slab":
		b.size = Vector3(4.0, 0.4, 4.0) * s
	elif type == "wall":
		b.size = Vector3(4.0, 4.0, 0.4) * s
	elif type == "beam":
		b.size = Vector3(6.0, 0.4, 0.4) * s
	elif type == "pillar":
		b.size = Vector3(1.0, 4.0, 1.0) * s
	elif type == "tile":
		b.size = Vector3(4.0, 0.1, 4.0) * s
	elif type == "gate_sq" or type == "sig_door_sq" or type == "sig_frame_sq" or type == "pattern_door_sq" or type == "pattern_frame_sq" or type == "oneway_door_sq" or type == "duel_role_door_orange_sq" or type == "duel_role_door_blue_sq":
		b.size = Vector3(4.0, 4.0, 0.24) * s
	else:
		b.size = Vector3(2.0, 2.0, 2.0) * s
	return b

static var _font_cache: Dictionary = {}

static func make_font(path: String) -> Font:
	if _font_cache.has(path):
		return _font_cache[path]
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Noto Sans CJK SC", "Microsoft YaHei", "PingFang SC", "SimHei", "Noto Sans", "Arial", "sans-serif"])
	sf.allow_system_fallback = true
	var res: Font = sf
	if path != "" and FileAccess.file_exists(path):
		var ff := FontFile.new()
		if ff.load_dynamic_font(path) == OK:
			var fb: Array[Font] = [sf]
			ff.fallbacks = fb
			res = ff
	_font_cache[path] = res
	return res

static func make_text_mesh(o: Dictionary) -> Mesh:
	var s := clamp_obj_scale("text", vec3(o.get("scale"), Vector3.ONE))
	var txt := str(o.get("text", "Text")).substr(0, 48)
	if txt.strip_edges() == "":
		txt = "?"
	var fp := str(o.get("font", ""))
	var fs := clampf(float(o.get("fsize", 1.0)), MIN_MAP_OBJECT_SIZE, 20.0)
	var dp := clampf(float(o.get("depth", 0.2)), MIN_MAP_OBJECT_THICKNESS, 5.0)
	var ck := "text|%s|%s|%.3f|%.3f|%.3f|%.3f|%.3f" % [txt, fp, fs, dp, s.x, s.y, s.z]
	if _mesh_cache.has(ck):
		return _mesh_cache[ck]
	if _mesh_cache.size() > 3000:
		_mesh_cache.clear()
	var tm := TextMesh.new()
	tm.text = txt
	tm.font = _opt_font(fp)
	tm.font_size = 96
	tm.pixel_size = fs / 96.0
	tm.depth = dp
	tm.curve_step = 2.5
	if tm.get_surface_count() == 0:
		tm.text = "?"
	var m: Mesh = _aniso(tm, s)
	_mesh_cache[ck] = m
	return m

static func _opt_cb_idx(p: Vector3, lo: Vector3, inv: float, gx: int, gy: int, gz: int) -> int:
	var ix := clampi(floori((p.x - lo.x) * inv) + 1, 1, gx - 2)
	var iy := clampi(floori((p.y - lo.y) * inv) + 1, 1, gy - 2)
	var iz := clampi(floori((p.z - lo.z) * inv) + 1, 1, gz - 2)
	return ix + gx * (iy + gy * iz)

static func opt2_coll_allowed(o: Dictionary) -> bool:
	if bool(o.get("nc", false)):
		return false
	return not OPT2_NO_COLL_TYPES.has(str(o.get("type", "block")))

static func opt2_wants_coll(o: Dictionary) -> bool:
	if not opt2_coll_allowed(o):
		return false
	var t := str(o.get("type", "block"))
	if t == "carved" or t == "baked":
		return true
	if _tiny_skip:
		var s := clamp_obj_scale(t, vec3(o.get("scale"), Vector3.ONE))
		if maxf(s.x, maxf(s.y, s.z)) < TINY_COLLIDE:
			return false
	return true

static func opt2_box_shape(sz: Vector3) -> BoxShape3D:
	var key := "b2|%.3f|%.3f|%.3f" % [sz.x, sz.y, sz.z]
	if _opt_shape_cache.has(key):
		return _opt_shape_cache[key]
	if _opt_shape_cache.size() > 4000:
		_opt_shape_cache.clear()
	var bs := BoxShape3D.new()
	bs.size = sz
	_opt_shape_cache[key] = bs
	return bs

static func opt2_carved_verts(o: Dictionary) -> PackedVector3Array:
	var raw = o.get("v", [])
	var sc := vec3(o.get("scale"), Vector3.ONE)
	var vs := PackedVector3Array()
	if raw is Array or raw is PackedFloat32Array:
		var tn: int = int(raw.size() / 9)
		vs.resize(tn * 3)
		for t in range(tn):
			vs[t * 3] = Vector3(float(raw[t * 9]), float(raw[t * 9 + 1]), float(raw[t * 9 + 2])) * sc
			vs[t * 3 + 1] = Vector3(float(raw[t * 9 + 3]), float(raw[t * 9 + 4]), float(raw[t * 9 + 5])) * sc
			vs[t * 3 + 2] = Vector3(float(raw[t * 9 + 6]), float(raw[t * 9 + 7]), float(raw[t * 9 + 8])) * sc
	return vs

static func opt2_merge_boxes(bxs: Array) -> Array:
	var n := bxs.size()
	if n <= 1:
		return bxs
	var los := PackedVector3Array()
	var his := PackedVector3Array()
	los.resize(n)
	his.resize(n)
	for i in range(n):
		var bc: Vector3 = bxs[i][0]
		var bh: Vector3 = (bxs[i][1] as Vector3) * 0.5
		los[i] = bc - bh
		his[i] = bc + bh
	var alive := PackedByteArray()
	alive.resize(n)
	alive.fill(1)
	var left := n
	var weld_gap := 0.06
	for pass_i in range(OPT2_MERGE_WASTE.size()):
		var wmax: float = float(OPT2_MERGE_WASTE[pass_i])
		if pass_i >= 2 and left <= OPT2_SHAPES_MAX:
			break
		var merged_any := true
		while merged_any:
			merged_any = false
			for i2 in range(n):
				if alive[i2] == 0:
					continue
				for j in range(i2 + 1, n):
					if alive[j] == 0:
						continue
					if pass_i < 2:
						if los[i2].x > his[j].x + weld_gap or his[i2].x < los[j].x - weld_gap:
							continue
						if los[i2].y > his[j].y + weld_gap or his[i2].y < los[j].y - weld_gap:
							continue
						if los[i2].z > his[j].z + weld_gap or his[i2].z < los[j].z - weld_gap:
							continue
					var ulo: Vector3 = los[i2].min(los[j])
					var uhi: Vector3 = his[i2].max(his[j])
					var us: Vector3 = uhi - ulo
					var uv: float = maxf(us.x * us.y * us.z, 1e-6)
					var sa: Vector3 = his[i2] - los[i2]
					var sb: Vector3 = his[j] - los[j]
					var fill: float = sa.x * sa.y * sa.z + sb.x * sb.y * sb.z
					if uv - fill <= wmax * uv:
						los[i2] = ulo
						his[i2] = uhi
						alive[j] = 0
						left -= 1
						merged_any = true
			if pass_i >= 1 or left <= 1:
				break
	if left > OPT2_SHAPES_MAX and n > 0:
		var glo: Vector3 = los[0]
		var ghi: Vector3 = his[0]
		for i3 in range(1, n):
			if alive[i3] == 1:
				glo = glo.min(los[i3])
				ghi = ghi.max(his[i3])
		var gext: Vector3 = (ghi - glo).max(Vector3(0.01, 0.01, 0.01))
		var gstep: Vector3 = gext / 3.0
		var gcells: Dictionary = {}
		for i3 in range(n):
			if alive[i3] == 0:
				continue
			var cen: Vector3 = (los[i3] + his[i3]) * 0.5 - glo
			var gk := Vector3i(clampi(floori(cen.x / gstep.x), 0, 2), clampi(floori(cen.y / gstep.y), 0, 2), clampi(floori(cen.z / gstep.z), 0, 2))
			if not gcells.has(gk):
				gcells[gk] = [los[i3], his[i3]]
			else:
				var ge: Array = gcells[gk]
				ge[0] = (ge[0] as Vector3).min(los[i3])
				ge[1] = (ge[1] as Vector3).max(his[i3])
		var gout: Array = []
		for gk2 in gcells:
			var ge2: Array = gcells[gk2]
			var glo2: Vector3 = ge2[0]
			var ghi2: Vector3 = ge2[1]
			gout.append([(glo2 + ghi2) * 0.5, ghi2 - glo2])
		return gout
	var out: Array = []
	for i4 in range(n):
		if alive[i4] == 1:
			out.append([(los[i4] + his[i4]) * 0.5, his[i4] - los[i4]])
	return out

static func opt2_shapes_from_verts(vs: PackedVector3Array) -> Array:
	var out: Array = []
	var n := vs.size()
	if n < 3:
		return out
	Opt2Prof.b("coll.build")
	var lo: Vector3 = vs[0]
	var hi: Vector3 = vs[0]
	for i in range(1, n):
		var p: Vector3 = vs[i]
		lo = lo.min(p)
		hi = hi.max(p)
	var ext := hi - lo
	var max_ext := maxf(ext.x, maxf(ext.y, ext.z))
	var tri_cnt := int(n / 3)
	if _tiny_skip and max_ext < TINY_COLLIDE:
		pass
	elif max_ext <= DRONE_COLL_SIZE:
		# Малый carved-объект: сохраняем точную concave-форму с отверстиями/выемками
		# при умеренном числе полигонов (кэшируется в _carved_shape_cache ради FPS).
		if tri_cnt <= OPT2_CARVED_EXACT_MAX_TRIS:
			var cs_s := ConcavePolygonShape3D.new()
			cs_s.backface_collision = true
			cs_s.set_faces(vs)
			out.append({"shape": cs_s, "xf": Transform3D.IDENTITY})
		else:
			var lod_s := opt_carved_lod_faces(vs)
			if lod_s.size() >= 3 and int(lod_s.size() / 3) <= OPT2_CARVED_EXACT_MAX_TRIS:
				var cs_l := ConcavePolygonShape3D.new()
				cs_l.backface_collision = true
				cs_l.set_faces(lod_s)
				out.append({"shape": cs_l, "xf": Transform3D.IDENTITY})
			elif lod_s.size() >= 3:
				var cv_l := ConvexPolygonShape3D.new()
				cv_l.points = lod_s
				out.append({"shape": cv_l, "xf": Transform3D.IDENTITY})
			else:
				var cv_s := ConvexPolygonShape3D.new()
				cv_s.points = vs
				out.append({"shape": cv_s, "xf": Transform3D.IDENTITY})
	elif tri_cnt <= OPT2_BIG_COLL_MAX_TRIS:
		# Крупнее дрона: точная concave-коллизия по полигонам, чтобы дрон мог залетать
		# во впадины, карманы и огибать форму
		var cs := ConcavePolygonShape3D.new()
		cs.backface_collision = true
		cs.set_faces(vs)
		out.append({"shape": cs, "xf": Transform3D.IDENTITY})
	else:
		# Очень плотный крупный меш: пробуем LOD
		var coll_faces := opt_carved_lod_faces(vs)
		if coll_faces.size() >= 3 and int(coll_faces.size() / 3) <= OPT2_BIG_COLL_MAX_TRIS:
			var cs := ConcavePolygonShape3D.new()
			cs.backface_collision = true
			cs.set_faces(coll_faces)
			out.append({"shape": cs, "xf": Transform3D.IDENTITY})
		else:
			# Защита FPS при экстремальном числе полигонов: деление на боксы
			var bxs: Array = []
			for gm in OPT2_GRID_STEPS:
				bxs = opt_carved_boxes(vs, int(gm))
				if not bxs.is_empty():
					break
			if bxs.size() > OPT2_SHAPES_MAX:
				bxs = opt2_merge_boxes(bxs)
			if bxs.is_empty():
				bxs = [[(lo + hi) * 0.5, ext]]
			for bx in bxs:
				var bc: Vector3 = bx[0]
				var bsz: Vector3 = (bx[1] as Vector3).max(Vector3(0.02, 0.02, 0.02))
				out.append({"shape": opt2_box_shape(bsz), "xf": Transform3D(Basis.IDENTITY, bc)})
	Opt2Prof.e("coll.build")
	return out

static func opt2_shapes_from_bake(ck: Array, ct: Array, faces: PackedVector3Array) -> Array:
	Opt2Prof.b("coll.build")
	var out: Array = _opt_build_cols(ck, ct)
	Opt2Prof.e("coll.build")
	if faces.size() >= 3:
		out.append_array(opt2_shapes_from_verts(faces))
	return out

static func opt2_shapes_for(o: Dictionary) -> Array:
	if not opt2_wants_coll(o):
		return []
	var type := str(o.get("type", "block"))
	if type == "carved":
		var raw = o.get("v", [])
		var sc := vec3(o.get("scale"), Vector3.ONE)
		var sh_key := "%d|%.3f|%.3f|%.3f" % [hash(raw), sc.x, sc.y, sc.z]
		if _carved_shape_cache.has(sh_key):
			return _carved_shape_cache[sh_key]
		var res_sh := opt2_shapes_from_verts(opt2_carved_verts(o))
		if _carved_shape_cache.size() > 1500:
			_carved_shape_cache.clear()
		_carved_shape_cache[sh_key] = res_sh
		return res_sh
	if type == "baked":
		var g := _bake_new()
		var xf := Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)
		Opt2Prof.b("coll.build")
		for part in o.get("parts", []):
			_bake_one(g, part, xf, true)
		Opt2Prof.e("coll.build")
		var cols: Array = opt2_shapes_from_bake(g.ck, g.ct, g.cf)
		if cols.is_empty():
			var b_mesh := make_baked_base_mesh(o)
			if b_mesh != null:
				var ab := b_mesh.get_aabb()
				if ab.size.length_squared() > 1e-6:
					cols.append({"shape": opt2_box_shape(ab.size.max(Vector3(MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE))), "xf": Transform3D(Basis.IDENTITY, ab.get_center())})
		return cols
	Opt2Prof.b("coll.build")
	var out: Array = []
	if type == "text":
		var tm: Mesh = make_text_mesh(o)
		if tm != null and tm.get_surface_count() > 0:
			var ab: AABB = tm.get_aabb()
			out.append({"shape": opt2_box_shape(ab.size.max(Vector3(0.02, 0.02, 0.02))), "xf": Transform3D(Basis.IDENTITY, ab.get_center())})
	else:
		if not TYPES.has(type):
			type = "block"
		var s := vec3(o.get("scale"), Vector3.ONE).max(Vector3(0.002, 0.002, 0.002))
		if _opt_shape_cache.size() > 4000:
			_opt_shape_cache.clear()
		var sh_p: Shape3D = _fast_shape(type, s, _opt_shape_cache)
		var org: Vector3 = _fast_shape_offset(type, s, sh_p)
		out.append({"shape": sh_p, "xf": Transform3D(Basis.IDENTITY, org)})
	Opt2Prof.e("coll.build")
	return out

static func opt_carved_boxes(vs: PackedVector3Array, grid_max: int = OPT_CARVED_GRID_MAX) -> Array:
	var out: Array = []
	var n := vs.size()
	if n < 3:
		return out
	var lo: Vector3 = vs[0]
	var hi: Vector3 = vs[0]
	for i in range(1, n):
		var p: Vector3 = vs[i]
		lo = lo.min(p)
		hi = hi.max(p)
	var ext := hi - lo
	var cell := maxf(OPT_CARVED_CELL_MIN, maxf(ext.x, maxf(ext.y, ext.z)) / float(maxi(grid_max, 2)))
	var inv := 1.0 / cell
	var gx := floori(ext.x * inv) + 3
	var gy := floori(ext.y * inv) + 3
	var gz := floori(ext.z * inv) + 3
	var sxy := gx * gy
	var g := PackedByteArray()
	g.resize(gx * gy * gz)
	g.fill(0)
	for t in range(int(n / 3)):
		var a: Vector3 = vs[t * 3]
		var b: Vector3 = vs[t * 3 + 1]
		var c: Vector3 = vs[t * 3 + 2]
		var ab := b - a
		var ac := c - a
		var m := maxf(ab.length(), maxf(ac.length(), (ab - ac).length()))
		var st := clampi(int(ceil(m * inv * 2.0)), 1, 96)
		var fs := 1.0 / float(st)
		for i2 in range(st + 1):
			for j2 in range(st + 1 - i2):
				var q := a + ab * (float(i2) * fs) + ac * (float(j2) * fs)
				g[_opt_cb_idx(q, lo, inv, gx, gy, gz)] = 1
	var stack := PackedInt32Array()
	stack.push_back(0)
	g[0] = 2
	while stack.size() > 0:
		var cur: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var cx := cur % gx
		var cy := int(cur / gx) % gy
		var cz := int(cur / sxy)
		if cx > 0 and g[cur - 1] == 0:
			g[cur - 1] = 2
			stack.push_back(cur - 1)
		if cx < gx - 1 and g[cur + 1] == 0:
			g[cur + 1] = 2
			stack.push_back(cur + 1)
		if cy > 0 and g[cur - gx] == 0:
			g[cur - gx] = 2
			stack.push_back(cur - gx)
		if cy < gy - 1 and g[cur + gx] == 0:
			g[cur + gx] = 2
			stack.push_back(cur + gx)
		if cz > 0 and g[cur - sxy] == 0:
			g[cur - sxy] = 2
			stack.push_back(cur - sxy)
		if cz < gz - 1 and g[cur + sxy] == 0:
			g[cur + sxy] = 2
			stack.push_back(cur + sxy)
	if OPT_CARVED_FILL:
		for i3 in range(g.size()):
			if g[i3] == 0:
				g[i3] = 1
	for z in range(1, gz - 1):
		for y in range(1, gy - 1):
			for x in range(1, gx - 1):
				var c0 := x + gx * (y + gy * z)
				if g[c0] != 1:
					continue
				var w := 1
				while x + w < gx - 1 and g[c0 + w] == 1:
					w += 1
				var h := 1
				while y + h < gy - 1:
					var okr := true
					var rb := c0 + gx * h
					for k in range(w):
						if g[rb + k] != 1:
							okr = false
							break
					if not okr:
						break
					h += 1
				var d := 1
				while z + d < gz - 1:
					var okp := true
					var pb := c0 + sxy * d
					for yy in range(h):
						for k2 in range(w):
							if g[pb + gx * yy + k2] != 1:
								okp = false
								break
						if not okp:
							break
					if not okp:
						break
					d += 1
				for zz in range(d):
					for yy2 in range(h):
						for xx in range(w):
							g[c0 + sxy * zz + gx * yy2 + xx] = 3
				var bsz := Vector3(w, h, d) * cell
				out.append([lo + Vector3(x - 1, y - 1, z - 1) * cell + bsz * 0.5, bsz])
				if out.size() > OPT_CARVED_BOX_MAX:
					return []
	return out

static func opt_carved_lod_faces(vs: PackedVector3Array) -> PackedVector3Array:
	var n := vs.size()
	var out := PackedVector3Array()
	if n < 3:
		return out
	var lo: Vector3 = vs[0]
	var hi: Vector3 = vs[0]
	for i in range(1, n):
		var p: Vector3 = vs[i]
		lo = lo.min(p)
		hi = hi.max(p)
	var ext := hi - lo
	var cell := maxf(0.05, maxf(ext.x, maxf(ext.y, ext.z)) / OPT_CARVED_LOD_DIV)
	var inv := 1.0 / cell
	var sums := {}
	var cnts := {}
	var ks: Array = []
	ks.resize(n)
	for i2 in range(n):
		var p2: Vector3 = vs[i2]
		var k := Vector3i(floori(p2.x * inv), floori(p2.y * inv), floori(p2.z * inv))
		ks[i2] = k
		var cur: Vector3 = sums.get(k, Vector3.ZERO)
		sums[k] = cur + p2
		cnts[k] = int(cnts.get(k, 0)) + 1
	for t in range(int(n / 3)):
		var k0: Vector3i = ks[t * 3]
		var k1: Vector3i = ks[t * 3 + 1]
		var k2: Vector3i = ks[t * 3 + 2]
		if k0 == k1 or k1 == k2 or k0 == k2:
			continue
		var s0: Vector3 = sums[k0]
		var s1: Vector3 = sums[k1]
		var s2: Vector3 = sums[k2]
		out.push_back(s0 / float(cnts[k0]))
		out.push_back(s1 / float(cnts[k1]))
		out.push_back(s2 / float(cnts[k2]))
	return out

static func make_carved_mesh(raw_v: Variant, raw_uv: Variant = null, sc: Vector3 = Vector3.ONE, psz_in: Variant = null) -> ArrayMesh:
	var uv_hash := hash(raw_uv) if (raw_uv is Array or raw_uv is PackedFloat32Array) else 0
	var c_key := "%d|%d|%.3f|%.3f|%.3f" % [hash(raw_v), uv_hash, sc.x, sc.y, sc.z]
	if _carved_mesh_cache.has(c_key):
		return _carved_mesh_cache[c_key]
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	if raw_v is Array or raw_v is PackedFloat32Array:
		var tn: int = mini(OPT2_BIG_COLL_MAX_TRIS, int(raw_v.size() / 9))
		vs.resize(tn * 3)
		ns.resize(tn * 3)
		for t in range(tn):
			var a := Vector3(float(raw_v[t * 9]), float(raw_v[t * 9 + 1]), float(raw_v[t * 9 + 2])) * sc
			var b := Vector3(float(raw_v[t * 9 + 3]), float(raw_v[t * 9 + 4]), float(raw_v[t * 9 + 5])) * sc
			var c := Vector3(float(raw_v[t * 9 + 6]), float(raw_v[t * 9 + 7]), float(raw_v[t * 9 + 8])) * sc
			var fn := (c - a).cross(b - a)
			var nn := fn.normalized() if fn.length_squared() > 1e-12 else Vector3.UP
			vs[t * 3] = a
			vs[t * 3 + 1] = b
			vs[t * 3 + 2] = c
			ns[t * 3] = nn
			ns[t * 3 + 1] = nn
			ns[t * 3 + 2] = nn
		if tn > 12:
			# Усредняем нормали только на плавных изгибах (<= ~41°) с весом угла при вершине, чтобы не заваливать острые края
			var face_ns: Array[Vector3] = []
			face_ns.resize(tn)
			var v_faces := {}
			for t in range(tn):
				face_ns[t] = ns[t * 3]
				for j in range(3):
					var p := vs[t * 3 + j]
					var e1 := vs[t * 3 + ((j + 1) % 3)] - p
					var e2 := vs[t * 3 + ((j + 2) % 3)] - p
					var w: float = e1.angle_to(e2) if (e1.length_squared() > 1e-12 and e2.length_squared() > 1e-12) else 1.0
					if not v_faces.has(p):
						v_faces[p] = []
					(v_faces[p] as Array).append([t, w])
			for t in range(tn):
				var fn := face_ns[t]
				for j in range(3):
					var idx := t * 3 + j
					var p := vs[idx]
					var acc := Vector3.ZERO
					for nw in (v_faces.get(p, []) as Array):
						var fn2 := face_ns[int(nw[0])]
						if fn.dot(fn2) >= 0.75:
							acc += fn2 * float(nw[1])
					if acc.length_squared() > 1e-12:
						ns[idx] = acc.normalized()
	var am := ArrayMesh.new()
	if vs.size() >= 3:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		var uvs: PackedVector2Array
		if (raw_uv is Array or raw_uv is PackedFloat32Array) and raw_uv.size() >= vs.size() * 2:
			if raw_uv.size() == vs.size() * 2:
				uvs = PixelPainter.from_flat_uv(raw_uv)
			else:
				uvs = PixelPainter.from_flat_uv(raw_uv.slice(0, vs.size() * 2))
		else:
			var aabb := AABB()
			aabb.position = vs[0]
			for vi in vs:
				aabb = aabb.expand(vi)
			var psz: Vector3 = aabb.size
			if psz_in != null:
				psz = vec3(psz_in, aabb.size)
			uvs = generate_box_atlas_uvs(vs, ns, aabb, psz)
		arr[Mesh.ARRAY_TEX_UV] = uvs
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if _carved_mesh_cache.size() > 1500:
		_carved_mesh_cache.clear()
	_carved_mesh_cache[c_key] = am
	return am

static func _build_carved(o: Dictionary, with_collision: bool, ghost: bool, grid: bool, editor: bool = false) -> Node3D:
	if _preview_only_mode:
		with_collision = false
	var raw = o.get("v", [])
	var sc := vec3(o.get("scale"), Vector3.ONE)
	var is_glass := is_glass_of(o)
	var col := glass_color_of(o)
	if ghost:
		col.a = clampf(col.a, 0.12, 0.90) if is_glass else 0.45
	var vs := opt2_carved_verts(o)
	var raw_uv = o.get("paint_uv", [])
	var am := make_carved_mesh(raw, raw_uv, sc, o.get("paint_size"))
	var body: Node3D = StaticBody3D.new() if with_collision else Node3D.new()
	body.name = "Obj"
	var mi := MeshInstance3D.new()
	mi.mesh = am
	var am_bb := am.get_aabb()
	var am_d := maxf(am_bb.size.x, maxf(am_bb.size.y, am_bb.size.z))
	if opt_vis_enabled and not editor and not ghost:
		var vis_end := opt_vis_end(am_d)
		if vis_end > 0.0:
			mi.visibility_range_end = vis_end
			mi.visibility_range_end_margin = OPT_VIS_MARGIN
	var raw_ltid: String = "" if is_glass else lib_tex_of(o)
	var override_paint: bool = (not is_glass) and (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var has_paint: bool = (not is_glass) and (not override_paint) and has_own_paint_data(o)
	var layered_paint: bool = has_paint and is_paint_layered(o)
	var glow_v: float = clampf(float(o.get("glow", 0.0)), 0.0, 100.0)
	var tx_v: int = tex_of(o)
	var gloss_v: bool = is_gloss_of(o)
	var ltid: String = "" if has_paint else raw_ltid
	var smat_lib: ShaderMaterial = null
	if ltid != "":
		var l_tint: Color = col if bool(o.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, col.a)
		var l_sc: float = clampf(float(o.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
		var l_rand: bool = bool(o.get("tex_random", true))
		smat_lib = TextureLib.get_object_material(ltid, l_tint, l_sc, gloss_v, glow_v, col.a < 0.999 or ghost, true, false, not ghost, l_rand, tex_rot_of(o), editor)
	if is_glass:
		if glow_v <= 0.0:
			mi.material_override = get_glass_material(col, false, not ghost)
		else:
			var gkey := "glass|%s|g%.2f" % [col.to_html(true), glow_v]
			var gmat: StandardMaterial3D = null
			if not ghost and _opt_mat_cache.has(gkey):
				gmat = _opt_mat_cache[gkey]
			if gmat == null:
				gmat = get_glass_material(col, false, false)
				_apply_glow(gmat, o, col)
				if not ghost:
					if _opt_mat_cache.size() > OPT_MAT_CACHE_MAX:
						_opt_mat_cache.clear()
					_opt_mat_cache[gkey] = gmat
			mi.material_override = gmat
	elif smat_lib != null:
		mi.material_override = smat_lib
	elif layered_paint:
		apply_painted_material_to_mesh(mi, o, sc, "carved", col, ghost, grid and not ghost, not ghost, null, editor)
	else:
		var mat: StandardMaterial3D = null
		var mkey := ""
		if not ghost:
			var p_b64 := get_paint_b64(o) if has_paint else ""
			var p_hash := hash(p_b64) if has_paint else 0
			var k_grid := 1 if (grid and ((not has_paint and tx_v == 4) or (has_paint and bool(o.get("keep_grid", false))))) else 0
			mkey = "cv|%s|%d|%d|%d|%.3f|%.2f|%d|%s" % [col.to_html(true), tx_v, 1 if gloss_v else 0, k_grid, glow_v, snappedf(am_d, 0.05), p_hash, get_paint_filter(o) if has_paint else ""]
			if _opt_mat_cache.has(mkey):
				mat = _opt_mat_cache[mkey]
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.albedo_color = col
			mat.roughness = 0.8
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			if col.a < 0.999:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			apply_tex(mat, tx_v, col, grid and not ghost, am, gloss_v)
			_apply_glow(mat, o, col)
			if has_paint:
				_apply_painted_tex(mi, mat, o, sc, "carved", grid and not ghost)
			if mkey != "":
				if _opt_mat_cache.size() > OPT_MAT_CACHE_MAX:
					_opt_mat_cache.clear()
				_opt_mat_cache[mkey] = mat
		elif has_paint:
			# Меш am уже построен с правильными UV в _carved_mesh_cache
			pass
		mi.material_override = mat
	if am_bb.size.length() < 2.5 or col.a < 0.999 or is_glass:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(mi)
	if with_collision and vs.size() >= 3 and opt2_wants_coll(o):
		var sh_key := "%d|%.3f|%.3f|%.3f" % [hash(raw), sc.x, sc.y, sc.z]
		var shapes_list: Array = []
		if _carved_shape_cache.has(sh_key):
			shapes_list = _carved_shape_cache[sh_key]
		else:
			shapes_list = opt2_shapes_from_verts(vs)
			if _carved_shape_cache.size() > 1500:
				_carved_shape_cache.clear()
			_carved_shape_cache[sh_key] = shapes_list
		for sd in shapes_list:
			var bcs := CollisionShape3D.new()
			bcs.shape = sd["shape"]
			bcs.transform = sd["xf"]
			body.add_child(bcs)
		if shapes_list.is_empty() and am_bb.size.length_squared() > 1e-6:
			var fb_shape := BoxShape3D.new()
			fb_shape.size = am_bb.size.max(Vector3(MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE))
			var bcs := CollisionShape3D.new()
			bcs.shape = fb_shape
			bcs.transform = Transform3D(Basis.IDENTITY, am_bb.get_center())
			body.add_child(bcs)
	if not ghost and not _preview_only_mode and int(vs.size() / 3) >= OPT_CARVED_LOD_MIN_TRIS:
		var lvs := opt_carved_lod_faces(vs)
		if lvs.size() >= 3 and lvs.size() < vs.size():
			var lns := PackedVector3Array()
			lns.resize(lvs.size())
			for lt in range(int(lvs.size() / 3)):
				var ln := Plane(lvs[lt * 3], lvs[lt * 3 + 1], lvs[lt * 3 + 2]).normal
				lns[lt * 3] = ln
				lns[lt * 3 + 1] = ln
				lns[lt * 3 + 2] = ln
			var larr: Array = []
			larr.resize(Mesh.ARRAY_MAX)
			larr[Mesh.ARRAY_VERTEX] = lvs
			larr[Mesh.ARRAY_NORMAL] = lns
			var lam := ArrayMesh.new()
			lam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, larr)
			mi.visibility_range_end = OPT_CARVED_LOD_DIST
			var lmi := MeshInstance3D.new()
			lmi.name = "OptLod"
			lmi.mesh = lam
			lmi.material_override = mi.material_override
			lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			lmi.visibility_range_begin = OPT_CARVED_LOD_DIST
			body.add_child(lmi)
	body.position = vec3(o.get("pos"), Vector3.ZERO)
	body.rotation_degrees = vec3(o.get("rot"), Vector3.ZERO)
	return body

static func _build_light(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var body: Node3D
	if with_collision and editor:
		var sb := StaticBody3D.new()
		sb.collision_layer = 8
		sb.collision_mask = 0
		body = sb
	else:
		body = Node3D.new()
	body.name = "Obj"
	if editor or ghost:
		var mi := MeshInstance3D.new()
		mi.mesh = make_mesh("light", Vector3.ONE)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(col.r, col.g, col.b, 0.4)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		if editor and not ghost:
			mi.add_to_group("light_sphere")
		body.add_child(mi)
		var bs_mi := MeshInstance3D.new()
		var bs_cyl := CylinderMesh.new()
		bs_cyl.top_radius = 0.12
		bs_cyl.bottom_radius = 0.12
		bs_cyl.height = 0.25
		bs_mi.mesh = bs_cyl
		bs_mi.material_override = mat
		bs_mi.position = Vector3(0.0, -0.38, 0.0)
		if editor and not ghost:
			bs_mi.add_to_group("light_sphere")
		body.add_child(bs_mi)
		if with_collision and editor:
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_convex_shape()
			body.add_child(cs)
	if not ghost and (with_collision or not editor):
		var lamp := make_lamp(o, col, editor)
		if lamp != null:
			body.add_child(lamp)
	body.position = vec3(o.get("pos"), Vector3.ZERO)
	body.rotation_degrees = vec3(o.get("rot"), Vector3.ZERO)
	return body

static func make_lamp(_o: Dictionary, _col: Color, _arrow: bool = false) -> Light3D:
	# Кастомный динамический свет удалён ради максимальной производительности (Apex style)
	return null

static func _dir_arrow() -> Node3D:
	var h := Node3D.new()
	h.name = "DirArrow"
	h.add_to_group("light_sphere")
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.2, 0.5, 1.0)
	mat.no_depth_test = true
	var sh := CylinderMesh.new()
	sh.top_radius = 0.025
	sh.bottom_radius = 0.025
	sh.height = 1.5
	var a := MeshInstance3D.new()
	a.mesh = sh
	a.material_override = mat
	a.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	a.position = Vector3(0.0, 0.0, -0.75)
	h.add_child(a)
	var tp := CylinderMesh.new()
	tp.top_radius = 0.0
	tp.bottom_radius = 0.12
	tp.height = 0.3
	var b := MeshInstance3D.new()
	b.mesh = tp
	b.material_override = mat
	b.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	b.position = Vector3(0.0, 0.0, -1.65)
	h.add_child(b)
	return h

static func _is_lamp(p: Dictionary) -> bool:
	return str(p.get("type", "")) == "light" or p.has("lt")

static func _lamp_at(p: Dictionary, xf: Transform3D) -> Node3D:
	var b := Basis.from_euler(vec3(p.get("rot"), Vector3.ZERO) * (PI / 180.0))
	var tr := xf * Transform3D(b, vec3(p.get("pos"), Vector3.ZERO))
	var holder := Node3D.new()
	holder.name = "Lamp"
	holder.transform = Transform3D(tr.basis.orthonormalized(), tr.origin)
	var lcol := to_color(p.get("color"))
	if _opt_lamp_cap and _opt_lamp_n >= MAX_LIGHTS:
		var mk := MeshInstance3D.new()
		mk.mesh = _opt_marker()
		mk.material_override = _opt_marker_material(lcol)
		mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mk)
		return holder
	_opt_lamp_n += 1
	var lamp := make_lamp(p, lcol)
	if lamp != null:
		holder.add_child(lamp)
	return holder

static func _add_lamps(body: Node3D, parts: Array, xf: Transform3D) -> void:
	for part in parts:
		var pd: Dictionary = part
		if _is_lamp(pd):
			body.add_child(_lamp_at(pd, xf))

static func _apply_glow(mat: StandardMaterial3D, o: Dictionary, col: Color) -> void:
	var g := clampf(float(o.get("glow", 0.0)), 0.0, 100.0)
	if g <= 0.0:
		return
	mat.emission_enabled = true
	mat.emission = Color(col.r, col.g, col.b)
	mat.emission_energy_multiplier = g * 0.16

static func _build_airlock_gate(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "gate_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var gate_id := int(o.get("gate_id", o.get("sig_id", 1)))
	var arm_time := float(o.get("airlock_arm_time", 0.5))
	var close_time := float(o.get("airlock_close_time", 12.0))
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "Gate"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var smat := ShaderMaterial.new()
		smat.shader = AIRLOCK_SHADER
		smat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("accent_color", Vector3(0.95, 0.78, 0.12))
		smat.set_shader_parameter("alpha", 0.38)
		smat.set_shader_parameter("emission_mult", 0.5)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle_door", type == "gate_circle")
		smat.set_shader_parameter("is_solid", false)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55

			var lbl_f := Label3D.new()
			lbl_f.text = "№%d" % gate_id
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = Color(1.0, 0.85, 0.25, 1.0)
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = "№%d" % gate_id
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = Color(1.0, 0.85, 0.25, 1.0)
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)
		
		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var door = AIRLOCK_DOOR_SCRIPT.new()
		door.name = "AirlockDoor"
		door.setup(type, s, col, mesh, gate_id, arm_time, close_time)
		door.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			door.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			door.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return door

static func _build_signal_gate(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "sig_door_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var pair_id := int(o.get("sig_id", 1))
	var delay := float(o.get("sig_delay", 3.0))
	var sig_close_time := float(o.get("sig_close_time", 12.0))
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "SignalGate"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var smat := ShaderMaterial.new()
		smat.shader = SIGNAL_GATE_SHADER
		smat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("accent_color", Vector3(0.76, 0.56, 1.0))
		smat.set_shader_parameter("alpha", 0.38)
		smat.set_shader_parameter("emission_mult", 0.6)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle_door", type == "sig_door_circle")
		smat.set_shader_parameter("is_solid", false)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55

			var lbl_f := Label3D.new()
			lbl_f.text = "№%d" % pair_id
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = Color(0.82, 0.66, 1.0, 1.0)
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = "№%d" % pair_id
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = Color(0.82, 0.66, 1.0, 1.0)
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)
		
		if editor:
			var sline := SmartPathLine.new()
			sline.name = "SignalPathLine"
			sline.set_line_color(Color(0.76, 0.56, 1.0, 0.85))
			body.add_child(sline)
			body.set_meta("path_line", sline)
		
		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var door = SIGNAL_GATE_SCRIPT.new()
		door.name = "SignalGate"
		door.setup(type, s, col, mesh, pair_id, delay, sig_close_time)
		door.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			door.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			door.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return door

static func _build_signal_frame(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "sig_frame_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var pair_id := int(o.get("sig_id", 1))
	var delay := float(o.get("sig_delay", 3.0))
	var sig_close_time := float(o.get("sig_close_time", 12.0))
	var sig_col := col
	if sig_col.is_equal_approx(Color(0.8, 0.8, 0.8)) or sig_col.is_equal_approx(Color.WHITE):
		sig_col = Color(0.76, 0.56, 1.0, 1.0)
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "SignalFrame"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var smat := ShaderMaterial.new()
		smat.shader = SIGNAL_FRAME_SHADER
		smat.set_shader_parameter("frame_color", Vector3(sig_col.r, sig_col.g, sig_col.b))
		var plasma_a: float = float(o.get("plasma_alpha", o.get("alpha", 0.4)))
		smat.set_shader_parameter("alpha", plasma_a)
		smat.set_shader_parameter("emission_mult", 0.9)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle", type == "sig_frame_circle")
		smat.set_shader_parameter("is_triggered", false)
		smat.set_shader_parameter("is_pattern", false)
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55

			var lbl_f := Label3D.new()
			lbl_f.text = "№%d" % pair_id
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = Color(0.82, 0.66, 1.0, 1.0)
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = "№%d" % pair_id
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = Color(0.82, 0.66, 1.0, 1.0)
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)
		
		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var frame = SIGNAL_FRAME_SCRIPT.new()
		frame.name = "SignalFrame"
		var plasma_a: float = float(o.get("plasma_alpha", o.get("alpha", 0.4)))
		frame.setup(type, s, sig_col, mesh, pair_id, delay, plasma_a)
		frame.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			frame.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			frame.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return frame

static func _build_pattern_gate(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "pattern_door_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var pair_id := int(o.get("sig_id", o.get("pattern_id", 1)))
	var timeout := float(o.get("sig_delay", o.get("pattern_timeout", 12.0)))
	var open_time := float(o.get("open_duration", o.get("pattern_open_duration", 7.0)))
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "PatternGate"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var smat := ShaderMaterial.new()
		smat.shader = SIGNAL_GATE_SHADER
		smat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("accent_color", Vector3(0.32, 0.88, 0.55))
		var plasma_a: float = float(o.get("plasma_alpha", o.get("alpha", 0.4)))
		smat.set_shader_parameter("alpha", plasma_a)
		smat.set_shader_parameter("emission_mult", 0.7)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle_door", type == "pattern_door_circle")
		smat.set_shader_parameter("is_solid", true)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55

			var lbl_f := Label3D.new()
			lbl_f.text = "№%d" % pair_id
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = Color(0.42, 0.92, 0.62, 1.0)
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = "№%d" % pair_id
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = Color(0.42, 0.92, 0.62, 1.0)
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)
		
		if editor:
			var sline := SmartPathLine.new()
			sline.name = "PatternPathLine"
			sline.set_line_color(Color(0.32, 0.88, 0.55, 0.85))
			sline.visible = bool(o.get("show_line", true))
			body.add_child(sline)
			body.set_meta("path_line", sline)
		
		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var door = PATTERN_GATE_SCRIPT.new()
		door.name = "PatternGate"
		door.setup(type, s, col, mesh, pair_id, timeout, open_time)
		door.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			door.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			door.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return door

static func _build_pattern_frame(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "pattern_frame_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var pair_id := int(o.get("sig_id", o.get("pattern_id", 1)))
	var step_idx := int(o.get("step_index", 1))
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "PatternFrame"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var smat := ShaderMaterial.new()
		smat.shader = SIGNAL_FRAME_SHADER
		smat.set_shader_parameter("frame_color", Vector3(0.32, 0.88, 0.55))
		var plasma_a: float = float(o.get("plasma_alpha", o.get("alpha", 0.4)))
		smat.set_shader_parameter("alpha", plasma_a)
		smat.set_shader_parameter("emission_mult", 0.9)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle", type == "pattern_frame_circle")
		smat.set_shader_parameter("is_triggered", false)
		smat.set_shader_parameter("is_pattern", true)
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55

			var has_label: bool = (step_idx == 1)
			var txt: String = ("№%d" % pair_id) if has_label else ""

			var lbl_f := Label3D.new()
			lbl_f.text = txt
			lbl_f.visible = has_label
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = Color(0.42, 0.92, 0.62, 1.0)
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = txt
			lbl_b.visible = has_label
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = Color(0.42, 0.92, 0.62, 1.0)
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)
		
		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var frame = PATTERN_FRAME_SCRIPT.new()
		frame.name = "PatternFrame"
		var plasma_a: float = float(o.get("plasma_alpha", o.get("alpha", 0.4)))
		frame.setup(type, s, col, mesh, pair_id, step_idx, plasma_a)
		frame.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			frame.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			frame.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return frame

static func _build_oneway_door(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "oneway_door_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var door_id := int(o.get("door_id", o.get("sig_id", 1)))
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "OnewayDoor"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var smat := ShaderMaterial.new()
		smat.shader = ONEWAY_DOOR_SHADER
		smat.set_shader_parameter("door_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("accent_color", Vector3(0.72, 0.15, 0.95))
		smat.set_shader_parameter("alpha", 0.38)
		smat.set_shader_parameter("emission_mult", 0.65)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle_door", type == "oneway_door_circle")
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55

			var lbl_f := Label3D.new()
			lbl_f.text = "№%d" % door_id
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = Color(0.85, 0.45, 1.0, 1.0)
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = "№%d" % door_id
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = Color(0.85, 0.45, 1.0, 1.0)
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)
		
		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var door = ONEWAY_DOOR_SCRIPT.new()
		door.name = "OnewayDoor"
		door.setup(type, s, col, mesh, door_id)
		door.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			door.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			door.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return door

static func _build_role_door(o: Dictionary, col: Color, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var type := str(o.get("type", "duel_role_door_orange_sq"))
	var s := clamp_obj_scale(type, vec3(o.get("scale"), Vector3.ONE))
	var mesh := make_mesh(type, s)
	var door_id := int(o.get("door_id", o.get("sig_id", 1)))
	var default_role := "blue" if type.contains("_blue_") else "orange"
	var door_role := str(o.get("role_door_team", default_role))
	var cooldown := float(o.get("role_door_cooldown", 3.0))
	if editor or ghost or _preview_only_mode:
		var body: Node3D = StaticBody3D.new() if (with_collision and not _preview_only_mode) else Node3D.new()
		body.name = "RoleDoor"
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var is_blue := (door_role == "blue")
		var d_col := Color(0.80, 0.88, 0.96) if is_blue else Color(0.95, 0.85, 0.78)
		var a_col := Color(0.15, 0.75, 1.0) if is_blue else Color(1.0, 0.52, 0.14)
		var smat := ShaderMaterial.new()
		smat.shader = AIRLOCK_SHADER
		smat.set_shader_parameter("door_color", d_col)
		smat.set_shader_parameter("accent_color", a_col)
		smat.set_shader_parameter("alpha", 0.42)
		smat.set_shader_parameter("emission_mult", 0.65)
		smat.set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
		smat.set_shader_parameter("is_circle_door", type.ends_with("_circle"))
		smat.set_shader_parameter("is_solid", false)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		if with_collision and not _preview_only_mode:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_convex_shape()
			body.add_child(cs)
		if not _preview_only_mode:
			var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
			var target_h: float = min_dim * 0.16
			var px: float = target_h / 96.0
			var z_off: float = 0.24 * s.z * 0.5 + 0.04
			var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55
			var lbl_col := Color(0.25, 0.80, 1.0, 1.0) if is_blue else Color(1.0, 0.58, 0.15, 1.0)

			var lbl_f := Label3D.new()
			lbl_f.text = "№%d" % door_id
			lbl_f.font_size = 96
			lbl_f.pixel_size = px
			lbl_f.outline_size = 28
			lbl_f.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_f.modulate = lbl_col
			lbl_f.position = Vector3(0.0, y_top, z_off)
			lbl_f.double_sided = false
			lbl_f.render_priority = 6
			lbl_f.outline_render_priority = 5
			body.add_child(lbl_f)

			var lbl_b := Label3D.new()
			lbl_b.text = "№%d" % door_id
			lbl_b.font_size = 96
			lbl_b.pixel_size = px
			lbl_b.outline_size = 28
			lbl_b.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			lbl_b.modulate = lbl_col
			lbl_b.position = Vector3(0.0, y_top, -z_off)
			lbl_b.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl_b.double_sided = false
			lbl_b.render_priority = 6
			lbl_b.outline_render_priority = 5
			body.add_child(lbl_b)

		body.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			body.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return body
	else:
		var door = ROLE_DOOR_SCRIPT.new()
		door.name = "RoleDoor"
		door.setup(type, s, col, mesh, door_id, door_role, cooldown)
		door.position = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		if rot is Array:
			door.rotation_degrees = vec3(rot, Vector3.ZERO)
		else:
			door.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		return door

static func update_airlock_labels(node: Node3D, s: Vector3) -> void:
	if node == null:
		return
	if node.has_method("update_size"):
		node.call("update_size", s)
		return
	var mi := node.get_child(0) as MeshInstance3D if node.get_child_count() > 0 and node.get_child(0) is MeshInstance3D else null
	if mi and mi.material_override is ShaderMaterial:
		(mi.material_override as ShaderMaterial).set_shader_parameter("door_size", Vector2(4.0 * s.x, 4.0 * s.y))
	var min_dim: float = minf(4.0 * s.x, 4.0 * s.y)
	var target_h: float = min_dim * 0.16
	var px: float = target_h / 96.0
	var z_off: float = 0.24 * s.z * 0.5 + 0.04
	var y_top: float = (4.0 * s.y * 0.5) * 0.83 - target_h * 0.55
	for ch in node.get_children():
		if ch is Label3D:
			var l3d := ch as Label3D
			l3d.font_size = 96
			l3d.pixel_size = px
			l3d.outline_size = 28
			l3d.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)
			l3d.double_sided = false
			l3d.render_priority = 6
			l3d.outline_render_priority = 5
			l3d.position.y = y_top
			if l3d.position.z >= 0.0:
				l3d.position.z = z_off
				l3d.rotation_degrees = Vector3.ZERO
			else:
				l3d.position.z = -z_off
				l3d.rotation_degrees = Vector3(0.0, 180.0, 0.0)

static func _build_duel_marker(o: Dictionary, type: String, ghost: bool, editor: bool) -> Node3D:
	var s := vec3(o.get("scale"), Vector3.ONE)
	var base_sz := base_size_for_type(type)
	var final_sz := base_sz * s.abs()
	var pos := vec3(o.get("pos"), Vector3.ZERO)
	var rot_arr = o.get("rot")
	var rot_deg := vec3(rot_arr, Vector3.ZERO) if rot_arr is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
	var is_spawn := (type == "duel_spawn_1" or type == "duel_spawn_2")
	if is_spawn:
		rot_deg = Vector3(0.0, rot_deg.y, 0.0)

	if not editor and not ghost:
		var node := Node3D.new()
		node.name = "DuelMarker_" + type
		node.position = pos
		node.rotation_degrees = rot_deg
		if type == "duel_spawn_1":
			node.add_to_group("duel_spawn_1")
		elif type == "duel_spawn_2":
			node.add_to_group("duel_spawn_2")
		elif type == "duel_zone_box":
			node.add_to_group("duel_zone_boxes")
			node.set_meta("box_size", final_sz)
			node.set_meta("duel_zone_r0", float(o.get("duel_zone_r0", 0.0)))
			node.set_meta("duel_zone_r_min", float(o.get("duel_zone_r_min", 0.0)))
		return node

	var body := StaticBody3D.new()
	body.name = "DuelMarker_" + type
	var mi := MeshInstance3D.new()
	if is_spawn:
		var sp := SphereMesh.new()
		sp.radial_segments = 16
		sp.rings = 8
		sp.radius = 0.32 * maxf(absf(s.x), absf(s.z))
		sp.height = 0.64 * absf(s.y)
		mi.mesh = sp
	else:
		var bm := BoxMesh.new()
		bm.size = final_sz
		mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if type == "duel_spawn_1":
		mat.albedo_color = Color(1.0, 0.52, 0.08, 0.45 if ghost else 0.78)
	elif type == "duel_spawn_2":
		mat.albedo_color = Color(0.20, 0.68, 1.0, 0.45 if ghost else 0.78)
	else:
		mat.albedo_color = Color(0.10, 0.35, 0.95, 0.16 if ghost else 0.24)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(mi)

	if is_spawn:
		var arrow_root := Node3D.new()
		arrow_root.name = "SpawnDirArrow"
		var arrow_mat := StandardMaterial3D.new()
		arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if type == "duel_spawn_1":
			arrow_mat.albedo_color = Color(1.0, 0.74, 0.22, 0.55 if ghost else 0.95)
		else:
			arrow_mat.albedo_color = Color(0.40, 0.86, 1.0, 0.55 if ghost else 0.95)

		var shaft_mi := MeshInstance3D.new()
		shaft_mi.name = "ArrowShaft"
		var shaft_mesh := CylinderMesh.new()
		shaft_mesh.top_radius = 0.05
		shaft_mesh.bottom_radius = 0.05
		shaft_mesh.height = 0.65
		shaft_mesh.radial_segments = 12
		shaft_mi.mesh = shaft_mesh
		shaft_mi.material_override = arrow_mat
		shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		shaft_mi.position = Vector3(0.0, 0.0, -0.62)
		shaft_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		arrow_root.add_child(shaft_mi)

		var tip_mi := MeshInstance3D.new()
		tip_mi.name = "ArrowTip"
		var tip_mesh := CylinderMesh.new()
		tip_mesh.top_radius = 0.0
		tip_mesh.bottom_radius = 0.14
		tip_mesh.height = 0.34
		tip_mesh.radial_segments = 14
		tip_mi.mesh = tip_mesh
		tip_mi.material_override = arrow_mat
		tip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tip_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		tip_mi.position = Vector3(0.0, 0.0, -1.10)
		tip_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		arrow_root.add_child(tip_mi)

		body.add_child(arrow_root)

	if not ghost:
		var cs := CollisionShape3D.new()
		if is_spawn:
			var sph := SphereShape3D.new()
			sph.radius = 0.32 * maxf(absf(s.x), maxf(absf(s.y), absf(s.z)))
			cs.shape = sph
		else:
			var tri_sh: ConcavePolygonShape3D = (mi.mesh as BoxMesh).create_trimesh_shape()
			tri_sh.backface_collision = true
			cs.shape = tri_sh
		body.add_child(cs)

	if not ghost:
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 64
		lbl.outline_size = 16
		lbl.outline_modulate = Color(0, 0, 0, 1)
		if type == "duel_spawn_1":
			lbl.text = I18nScript.t("PLAYER 1 SPAWN")
			lbl.modulate = Color(1.0, 0.65, 0.2)
		elif type == "duel_spawn_2":
			lbl.text = I18nScript.t("PLAYER 2 SPAWN")
			lbl.modulate = Color(0.35, 0.75, 1.0)
		else:
			lbl.text = I18nScript.t("SHRINK ZONE SPHERE")
			lbl.modulate = Color(0.45, 0.80, 1.0)
		lbl.position = Vector3(0.0, final_sz.y * 0.5 + 0.35, 0.0) if is_spawn else Vector3.ZERO
		body.add_child(lbl)

	body.position = pos
	body.rotation_degrees = rot_deg
	return body

static func _build_freeze_spawn_pad(o: Dictionary, type: String, with_collision: bool, ghost: bool, editor: bool) -> Node3D:
	var is_blue: bool = (type == "freeze_spawn_blue")
	var pos := vec3(o.get("pos"), Vector3.ZERO)
	var rot_arr = o.get("rot")
	var rot_deg := vec3(rot_arr, Vector3.ZERO) if rot_arr is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
	rot_deg = Vector3(0.0, rot_deg.y, 0.0)

	var base_size := Vector3(11.6, 0.36, 2.8)
	var root: Node3D = StaticBody3D.new() if (with_collision or editor) else Node3D.new()
	root.name = "FreezeSpawn_" + type
	if not editor and not ghost:
		root.add_to_group(type)

	var accent_col: Color = Color(0.18, 0.72, 1.0) if is_blue else Color(1.0, 0.54, 0.14)
	var base_mi := MeshInstance3D.new()
	base_mi.name = "PlatformMesh"
	var base_bm := BoxMesh.new()
	base_bm.size = base_size
	base_mi.mesh = base_bm
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.11, 0.13, 0.17, 0.45 if ghost else 1.0)
	base_mat.roughness = 0.55
	base_mat.metallic = 0.25
	if ghost:
		base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	base_mi.material_override = base_mat
	if ghost:
		base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(base_mi)

	var trim_mi := MeshInstance3D.new()
	trim_mi.name = "TeamAccentStrip"
	var trim_bm := BoxMesh.new()
	trim_bm.size = Vector3(11.72, 0.10, 2.92)
	trim_mi.mesh = trim_bm
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.55 if ghost else 0.95)
	trim_mat.emission_enabled = true
	trim_mat.emission = accent_col
	trim_mat.emission_energy_multiplier = 0.65
	if ghost:
		trim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trim_mi.material_override = trim_mat
	trim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trim_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(trim_mi)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.50 if ghost else 0.92)
	pad_mat.emission_enabled = true
	pad_mat.emission = accent_col
	pad_mat.emission_energy_multiplier = 0.95
	if ghost:
		pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var arrow_mat: StandardMaterial3D = null
	if editor or ghost:
		arrow_mat = StandardMaterial3D.new()
		arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var arrow_col: Color = accent_col.lightened(0.22)
		arrow_mat.albedo_color = Color(arrow_col.r, arrow_col.g, arrow_col.b, 0.55 if ghost else 0.95)

	for i in range(FREEZE_SPAWN_SLOT_OFFSETS.size()):
		var off: Vector3 = FREEZE_SPAWN_SLOT_OFFSETS[i]
		var disc_mi := MeshInstance3D.new()
		disc_mi.name = "PadDisc_%d" % i
		var disc_m := CylinderMesh.new()
		disc_m.top_radius = 0.85
		disc_m.bottom_radius = 0.92
		disc_m.height = 0.04
		disc_m.radial_segments = 20
		disc_mi.mesh = disc_m
		disc_mi.material_override = pad_mat
		disc_mi.position = Vector3(off.x, 0.20, off.z)
		disc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(disc_mi)

		var mk := Marker3D.new()
		mk.name = "Slot_%d" % i
		mk.position = off
		root.add_child(mk)

		if editor or ghost:
			var sp_mi := MeshInstance3D.new()
			sp_mi.name = "SlotIndicator_%d" % i
			var sp_m := SphereMesh.new()
			sp_m.radius = 0.24
			sp_m.height = 0.48
			sp_m.radial_segments = 14
			sp_m.rings = 6
			sp_mi.mesh = sp_m
			var sp_mat := StandardMaterial3D.new()
			sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sp_mat.albedo_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.45 if ghost else 0.72)
			sp_mi.material_override = sp_mat
			sp_mi.position = off
			sp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sp_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			root.add_child(sp_mi)

			var slot_dir := Node3D.new()
			slot_dir.name = "SlotDir_%d" % i
			slot_dir.position = off

			var shaft_mi := MeshInstance3D.new()
			shaft_mi.name = "ArrowShaft"
			var shaft_m := CylinderMesh.new()
			shaft_m.top_radius = 0.045
			shaft_m.bottom_radius = 0.045
			shaft_m.height = 0.56
			shaft_m.radial_segments = 10
			shaft_mi.mesh = shaft_m
			shaft_mi.material_override = arrow_mat
			shaft_mi.position = Vector3(0.0, 0.0, -0.52)
			shaft_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shaft_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			slot_dir.add_child(shaft_mi)

			var tip_mi := MeshInstance3D.new()
			tip_mi.name = "ArrowTip"
			var tip_m := CylinderMesh.new()
			tip_m.top_radius = 0.0
			tip_m.bottom_radius = 0.13
			tip_m.height = 0.30
			tip_m.radial_segments = 12
			tip_mi.mesh = tip_m
			tip_mi.material_override = arrow_mat
			tip_mi.position = Vector3(0.0, 0.0, -0.96)
			tip_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			tip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tip_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			slot_dir.add_child(tip_mi)

			root.add_child(slot_dir)

	if editor or ghost:
		var main_arrow := Node3D.new()
		main_arrow.name = "SpawnDirArrow"
		main_arrow.position = Vector3(0.0, 0.38, -1.40)

		var m_shaft := MeshInstance3D.new()
		m_shaft.name = "ArrowShaft"
		var m_shaft_mesh := CylinderMesh.new()
		m_shaft_mesh.top_radius = 0.10
		m_shaft_mesh.bottom_radius = 0.10
		m_shaft_mesh.height = 1.10
		m_shaft_mesh.radial_segments = 14
		m_shaft.mesh = m_shaft_mesh
		m_shaft.material_override = arrow_mat
		m_shaft.position = Vector3(0.0, 0.0, -0.55)
		m_shaft.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		m_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m_shaft.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		main_arrow.add_child(m_shaft)

		var m_tip := MeshInstance3D.new()
		m_tip.name = "ArrowTip"
		var m_tip_mesh := CylinderMesh.new()
		m_tip_mesh.top_radius = 0.0
		m_tip_mesh.bottom_radius = 0.30
		m_tip_mesh.height = 0.65
		m_tip_mesh.radial_segments = 16
		m_tip.mesh = m_tip_mesh
		m_tip.material_override = arrow_mat
		m_tip.position = Vector3(0.0, 0.0, -1.35)
		m_tip.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		m_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m_tip.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		main_arrow.add_child(m_tip)

		root.add_child(main_arrow)

	if (with_collision or editor) and not ghost:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = base_size
		cs.shape = bs
		root.add_child(cs)

	if editor and not ghost:
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 64
		lbl.outline_size = 16
		lbl.outline_modulate = Color(0, 0, 0, 1)
		lbl.text = I18nScript.t("BLUE SPAWN (4)") if is_blue else I18nScript.t("ORANGE SPAWN (4)")
		lbl.modulate = accent_col
		lbl.position = Vector3(0.0, 1.65, 0.0)
		root.add_child(lbl)

	root.position = pos
	root.rotation_degrees = rot_deg
	return root

static func build_object(o: Dictionary, with_collision: bool = true, ghost: bool = false, grid: bool = true, editor: bool = false) -> Node3D:
	if _preview_only_mode:
		with_collision = false
	var type := str(o.get("type", "block"))
	if type == "inst":
		return opt2_build_inst(o, with_collision, ghost, editor, grid)
	if not TYPES.has(type):
		type = "block"
	var s := vec3(o.get("scale"), Vector3.ONE)
	var is_glass := is_glass_of(o)
	var col := glass_color_of(o)
	if ghost:
		col.a = clampf(col.a, 0.12, 0.90) if is_glass else 0.45
	if type == "light":
		return _build_light(o, col, with_collision, ghost, editor)
	if type == "baked":
		return _build_baked(o, with_collision, ghost, grid, editor)
	if type == "carved":
		return _build_carved(o, with_collision, ghost, grid, editor)
	if type == "gate_sq" or type == "gate_circle":
		return _build_airlock_gate(o, col, with_collision, ghost, editor)
	if type == "sig_door_sq" or type == "sig_door_circle":
		return _build_signal_gate(o, col, with_collision, ghost, editor)
	if type == "sig_frame_sq" or type == "sig_frame_circle":
		return _build_signal_frame(o, col, with_collision, ghost, editor)
	if type == "pattern_door_sq" or type == "pattern_door_circle":
		return _build_pattern_gate(o, col, with_collision, ghost, editor)
	if type == "pattern_frame_sq" or type == "pattern_frame_circle":
		return _build_pattern_frame(o, col, with_collision, ghost, editor)
	if type == "oneway_door_sq" or type == "oneway_door_circle":
		return _build_oneway_door(o, col, with_collision, ghost, editor)
	if type.begins_with("duel_role_door_"):
		return _build_role_door(o, col, with_collision, ghost, editor)
	if type == "duel_spawn_1" or type == "duel_spawn_2" or type == "duel_zone_box":
		return _build_duel_marker(o, type, ghost, editor)
	if type == "freeze_spawn_blue" or type == "freeze_spawn_orange":
		return _build_freeze_spawn_pad(o, type, with_collision, ghost, editor)
	var body: Node3D
	if with_collision:
		body = StaticBody3D.new()
	else:
		body = Node3D.new()
	body.name = "Obj"
	var mesh: Mesh = make_text_mesh(o) if type == "text" else (make_pipe_mesh(s, pipe_wall_of(o)) if type == "pipe" else make_mesh(type, s))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mesh_bb: AABB = mesh.get_aabb()
	var mesh_d: float = maxf(mesh_bb.size.x, maxf(mesh_bb.size.y, mesh_bb.size.z))
	if opt_vis_enabled and not editor and not ghost and type != "drone" and type != "text":
		var vis_end: float = opt_vis_end(mesh_d)
		if vis_end > 0.0:
			mi.visibility_range_end = vis_end
			mi.visibility_range_end_margin = OPT_VIS_MARGIN
	var glow_v: float = clampf(float(o.get("glow", 0.0)), 0.0, 100.0)
	var raw_ltid: String = "" if (type == "drone" or is_glass) else lib_tex_of(o)
	var override_paint: bool = (not is_glass) and (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var has_paint: bool = (not is_glass) and (not override_paint) and has_own_paint_data(o)
	var layered_paint: bool = has_paint and is_paint_layered(o)
	var tx_v: int = tex_of(o)
	var gloss_v: bool = is_gloss_of(o)
	var cacheable: bool = (not editor) and (not ghost) and type != "drone"
	var ltid: String = "" if has_paint else raw_ltid
	var smat_lib: ShaderMaterial = null
	if ltid != "":
		var l_tint: Color = col if bool(o.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, col.a)
		var l_sc: float = clampf(float(o.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
		var l_rand: bool = bool(o.get("tex_random", true))
		smat_lib = TextureLib.get_object_material(ltid, l_tint, l_sc, gloss_v, glow_v, col.a < 0.999 or ghost, false, false, cacheable, l_rand, tex_rot_of(o), editor)
	if is_glass:
		if glow_v <= 0.0:
			mi.material_override = get_glass_material(col, false, cacheable)
		else:
			var gkey := "glass|%s|g%.2f" % [col.to_html(true), glow_v]
			var gmat: StandardMaterial3D = null
			if cacheable and _opt_mat_cache.has(gkey):
				gmat = _opt_mat_cache[gkey]
			if gmat == null:
				gmat = get_glass_material(col, false, false)
				if type != "drone":
					_apply_glow(gmat, o, col)
				if cacheable:
					if _opt_mat_cache.size() > OPT_MAT_CACHE_MAX:
						_opt_mat_cache.clear()
					_opt_mat_cache[gkey] = gmat
			mi.material_override = gmat
	elif smat_lib != null:
		mi.material_override = smat_lib
	elif layered_paint:
		apply_painted_material_to_mesh(mi, o, s, type, col, ghost, grid and not ghost, cacheable, null, editor)
	else:
		var mkey := ""
		var mat: StandardMaterial3D = null
		if cacheable:
			var p_b64 := get_paint_b64(o) if has_paint else ""
			var p_hash := hash(p_b64) if has_paint else 0
			var k_grid := 1 if (grid and ((not has_paint and tx_v == 4) or (has_paint and bool(o.get("keep_grid", false))))) else 0
			mkey = "%s|%d|%d|%d|%.3f|%.3f|%d|%s" % [col.to_html(true), tx_v, 1 if gloss_v else 0, k_grid, glow_v, snappedf(mesh_d, 0.05), p_hash, get_paint_filter(o) if has_paint else ""]
			if _opt_mat_cache.has(mkey):
				mat = _opt_mat_cache[mkey]
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.albedo_color = col
			mat.roughness = 0.9
			if col.a < 0.999:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			apply_tex(mat, tx_v, mat.albedo_color, grid and not ghost, mesh, gloss_v)
			if type != "drone":
				_apply_glow(mat, o, col)
			if has_paint:
				_apply_painted_tex(mi, mat, o, s, type, grid and not ghost)
			if cacheable:
				if _opt_mat_cache.size() > OPT_MAT_CACHE_MAX:
					_opt_mat_cache.clear()
				_opt_mat_cache[mkey] = mat
		elif has_paint:
			_update_painted_mesh_only(mi, o, s, type)
		mi.material_override = mat
	if mesh_d < 2.0 or type == "tile" or type == "drone" or type == "text" or type == "stick" or type == "disc" or glow_v > 0.0 or col.a < 0.999 or is_glass:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if type == "drone":
		mi.visible = false
	body.add_child(mi)
	if not ghost and not editor and not _preview_only_mode and _is_occlusion_culling_enabled() and (type == "block" or type == "wall" or type == "slab") and col.a >= 0.999 and not is_glass:
		var face_area := maxf(mesh_bb.size.x * mesh_bb.size.y, maxf(mesh_bb.size.x * mesh_bb.size.z, mesh_bb.size.y * mesh_bb.size.z))
		var min_dim := minf(mesh_bb.size.x, minf(mesh_bb.size.y, mesh_bb.size.z))
		if face_area >= 4.0 and min_dim >= 0.08:
			var occ := OccluderInstance3D.new()
			var box_occ := BoxOccluder3D.new()
			box_occ.size = mesh_bb.size
			occ.occluder = box_occ
			occ.position = mesh_bb.get_center()
			body.add_child(occ)
	if with_collision:
		if type == "drone":
			var dcs := CollisionShape3D.new()
			var d_box := BoxShape3D.new()
			d_box.size = Vector3(0.55, 0.22, 0.55) * s
			dcs.shape = d_box
			body.add_child(dcs)
		elif type != "drone":
			if type == "ring" or type == "pipe" or type == "text":
				var tcs := CollisionShape3D.new()
				var tsh := ConcavePolygonShape3D.new()
				tsh.set_faces(mesh.get_faces())
				tsh.backface_collision = true
				tcs.shape = tsh
				body.add_child(tcs)
			else:
				var cs := CollisionShape3D.new()
				var ck := "%s|%.3f|%.3f|%.3f" % [type, s.x, s.y, s.z]
				if not _conv_cache.has(ck):
					if _conv_cache.size() > 3000:
						_conv_cache.clear()
					_conv_cache[ck] = mesh.create_convex_shape()
				cs.shape = _conv_cache[ck]
				body.add_child(cs)
	if o.has("lt") and not ghost:
		var lamp := make_lamp(o, col, editor)
		if lamp != null:
			body.add_child(lamp)
	if type == "drone":
		var dm := DRONE_BUILDER.build("hybrid")
		dm.scale = s
		for ch in dm.find_children("", "GeometryInstance3D", true, false):
			(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(dm)
	body.position = vec3(o.get("pos"), Vector3.ZERO)
	var rot = o.get("rot")
	if rot is Array:
		body.rotation_degrees = vec3(rot, Vector3.ZERO)
	else:
		body.rotation_degrees = Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
	return body

static func _update_painted_mesh_only(mi: MeshInstance3D, o: Dictionary, s: Vector3, type: String) -> void:
	var pv := int(o.get("paint_v", 2))
	var pv_pad := PixelPainter.box_pad_for_paint_v(pv)
	var is_smart := pv >= 4
	var max_dim := int(o.get("paint_max_dim", 0))
	var msig := "%s|%.2f,%.2f,%.2f|%s|v%d|m%d%s" % [type, s.x, s.y, s.z, str(o.get("paint_size", "")), pv, max_dim, ("|w%.3f" % pipe_wall_of(o) if type == "pipe" else "")]
	if mi != null and mi.mesh != null and mi.has_meta("paint_mesh_sig") and str(mi.get_meta("paint_mesh_sig")) == msig:
		return
	if mi != null:
		mi.set_meta("paint_mesh_sig", msig)
	if bool(o.get("paint_box", true)) and bool(o.get("paint_unwrapped", false)) and PixelPainter.is_box_type(type) and type != "carved":
		var bsz := PixelPainter.get_box_size(type, s)
		var psz := bsz
		if o.has("paint_size"):
			psz = vec3(o["paint_size"], bsz)
		var eff_max := max_dim if max_dim > 0 else PixelPainter.calc_smart_canvas_max_dim(psz)
		if mi != null:
			mi.mesh = PixelPainter.create_unwrapped_box_mesh(bsz, psz, pv_pad, eff_max if is_smart else 2048, is_smart)
	elif bool(o.get("paint_box", false)) and not o.has("paint_uv") and (type == "baked" or type == "inst" or not PixelPainter.is_box_type(type)) and mi != null and mi.mesh is ArrayMesh:
		var am := mi.mesh as ArrayMesh
		if am.get_surface_count() > 0:
			var arr := am.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
			var psz := vec3(o.get("paint_size"), am.get_aabb().size)
			var eff_max2 := max_dim if max_dim > 0 else PixelPainter.calc_smart_canvas_max_dim(psz)
			var box_uvs := generate_box_atlas_uvs(vs, ns, am.get_aabb(), psz, pv_pad, eff_max2 if is_smart else 2048, is_smart)
			arr[Mesh.ARRAY_TEX_UV] = box_uvs
			var new_am := ArrayMesh.new()
			new_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mi.mesh = new_am
	elif type == "carved":
		# Меш carved уже построен с paint_uv в _build_carved (_carved_mesh_cache)
		var raw_uv = o.get("paint_uv", [])
		if (raw_uv is Array or raw_uv is PackedFloat32Array) and raw_uv.size() > 0:
			var raw = o.get("v", [])
			var sc := vec3(o.get("scale"), Vector3.ONE)
			var c_key := "%d|%d|%.3f|%.3f|%.3f" % [hash(raw), hash(raw_uv), sc.x, sc.y, sc.z]
			if mi != null:
				if _carved_mesh_cache.has(c_key):
					mi.mesh = _carved_mesh_cache[c_key]
				else:
					var cm := PixelPainter.create_unwrapped_carved_mesh(raw, raw_uv)
					_carved_mesh_cache[c_key] = cm
					mi.mesh = cm
	else:
		var raw_uv = o.get("paint_uv", [])
		if (raw_uv is Array or raw_uv is PackedFloat32Array) and raw_uv.size() > 0:
			if mi != null:
				mi.mesh = PixelPainter.create_unwrapped_complex_mesh(type, s, raw_uv, o)
		elif bool(o.get("paint_unwrapped", false)) and mi != null and mi.mesh != null:
			var eff_max3 := max_dim if max_dim > 0 else PixelPainter.calc_smart_canvas_max_dim(mi.mesh.get_aabb().size)
			var unwrap_res := PixelPainter.unwrap_mesh_charts(mi.mesh, eff_max3 if is_smart else 2048, is_smart)
			mi.mesh = unwrap_res["mesh"]

static func _configure_legacy_painted_mat(mat: StandardMaterial3D, o: Dictionary, base_col: Color, ref_mesh: Mesh, grid_allowed: bool) -> bool:
	var b64: String = get_paint_b64(o)
	if b64 == "":
		return false
	var flt: String = get_paint_filter(o)
	var use_linear: bool = (flt == "linear")
	var itex := get_cached_composited_paint_tex(b64, base_col, use_linear)
	if itex == null:
		return false
	var tx: int = tex_of(o)
	var gloss_v: bool = is_gloss_of(o)
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = Color(1.0, 1.0, 1.0, base_col.a)
	mat.albedo_texture = itex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if use_linear else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if base_col.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tex_surface(mat, tx, gloss_v)
	_apply_glow(mat, o, base_col)
	var keep_g := bool(o.get("keep_grid", false))
	if grid_allowed and keep_g and opt_scene_count <= OPT_GRID_OFF_COUNT:
		var sm := grid_material(base_col, 4)
		if ref_mesh != null:
			_fit_shell(sm, ref_mesh.get_aabb())
		mat.next_pass = sm
	else:
		mat.next_pass = null
	return true

static func apply_painted_material_to_mesh(mi: MeshInstance3D, o: Dictionary, s: Vector3, type: String, col: Color, ghost: bool = false, grid_allowed: bool = true, cacheable: bool = false, mesh_for_grid: Mesh = null, ignore_tier_cap: bool = false) -> Material:
	if mi != null:
		_update_painted_mesh_only(mi, o, s, type)
	if is_paint_layered(o):
		var smat := get_cached_layered_paint_material(o, col, ghost, cacheable, ignore_tier_cap)
		if mi != null and smat != null:
			mi.material_override = smat
		return smat
	var b64: String = get_paint_b64(o)
	if b64.is_empty():
		return null
	var ref_mesh: Mesh = mi.mesh if mi != null else mesh_for_grid
	var mesh_d: float = 0.0
	if ref_mesh != null:
		var bb := ref_mesh.get_aabb()
		mesh_d = maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	var flt := get_paint_filter(o)
	var tx_v := tex_of(o)
	var gloss_v := is_gloss_of(o)
	var keep_g := bool(o.get("keep_grid", false))
	var glow_v := clampf(float(o.get("glow", 0.0)), 0.0, 100.0)
	var mkey := ""
	if cacheable and not ghost:
		mkey = "%d|%d|%s|%d|%d|%d|%.2f|%.2f|%s" % [hash(b64), b64.length(), col.to_html(true), tx_v, 1 if gloss_v else 0, 1 if (grid_allowed and keep_g) else 0, glow_v, snappedf(mesh_d, 0.05), flt]
		if _paint_legacy_mat_cache.has(mkey):
			var cmat = _paint_legacy_mat_cache[mkey]
			if cmat is StandardMaterial3D:
				if mi != null:
					mi.material_override = cmat
				return cmat as StandardMaterial3D
	var lmat := StandardMaterial3D.new()
	if not _configure_legacy_painted_mat(lmat, o, col, ref_mesh, grid_allowed and not ghost):
		return null
	if cacheable and not ghost and not mkey.is_empty():
		if _paint_legacy_mat_cache.size() >= 512:
			_paint_legacy_mat_cache.clear()
		_paint_legacy_mat_cache[mkey] = lmat
	if mi != null:
		mi.material_override = lmat
	return lmat

static func _apply_painted_tex(mi: MeshInstance3D, mat: StandardMaterial3D, o: Dictionary, s: Vector3, type: String, grid_allowed: bool = true) -> void:
	if not has_own_paint_data(o):
		return
	if is_paint_layered(o):
		apply_painted_material_to_mesh(mi, o, s, type, to_color(o.get("color")), false, grid_allowed, false)
		return
	_update_painted_mesh_only(mi, o, s, type)
	var base_col := to_color(o.get("color"))
	_configure_legacy_painted_mat(mat, o, base_col, mi.mesh if mi != null else null, grid_allowed)

static func generate_box_atlas_uvs(vs: PackedVector3Array, ns: PackedVector3Array, aabb: AABB, layout_sz: Vector3 = Vector3.ZERO, pad: int = 2, max_atlas_size: int = 2048, target_fill: bool = false) -> PackedVector2Array:
	var count := vs.size()
	var uvs := PackedVector2Array()
	uvs.resize(count)
	if count == 0:
		return uvs

	var sz_x := maxf(aabb.size.x, 0.001)
	var sz_y := maxf(aabb.size.y, 0.001)
	var sz_z := maxf(aabb.size.z, 0.001)
	var box_sz := aabb.size if layout_sz.length_squared() < 0.001 else layout_sz
	var layout := PixelPainter.calc_uniform_box_layout(box_sz, pad, max_atlas_size, target_fill)
	var img_w_f := float(layout["img_w"])
	var img_h_f := float(layout["img_h"])
	var rects: Array = layout["rects"]

	var uv_min: Array[Vector2] = []
	var uv_max: Array[Vector2] = []
	for i in range(6):
		var r: Rect2i = rects[i]
		uv_min.append(Vector2(float(r.position.x) / img_w_f, float(r.position.y) / img_h_f))
		uv_max.append(Vector2(float(r.position.x + r.size.x) / img_w_f, float(r.position.y + r.size.y) / img_h_f))

	var has_ns := ns.size() >= count
	for i in range(count):
		var p := vs[i]
		var n: Vector3
		if has_ns:
			n = ns[i]
		else:
			var t_st := (i / 3) * 3
			if t_st + 2 < count:
				var fn := (vs[t_st + 1] - vs[t_st]).cross(vs[t_st + 2] - vs[t_st])
				n = fn.normalized() if fn.length_squared() > 1e-12 else Vector3.UP
			else:
				n = Vector3.UP
		var ax := absf(n.x)
		var ay := absf(n.y)
		var az := absf(n.z)

		var f_idx := 0
		var u_rel := 0.0
		var v_rel := 0.0

		if ay >= ax and ay >= az:
			if n.y >= 0.0:
				f_idx = 0 # Top (+Y)
				u_rel = (p.x - aabb.position.x) / sz_x
				v_rel = (p.z - aabb.position.z) / sz_z
			else:
				f_idx = 1 # Bottom (-Y)
				u_rel = (p.x - aabb.position.x) / sz_x
				v_rel = (aabb.position.z + sz_z - p.z) / sz_z
		elif az >= ax and az >= ay:
			if n.z >= 0.0:
				f_idx = 2 # Front (+Z)
				u_rel = (p.x - aabb.position.x) / sz_x
				v_rel = (aabb.position.y + sz_y - p.y) / sz_y
			else:
				f_idx = 3 # Back (-Z)
				u_rel = (aabb.position.x + sz_x - p.x) / sz_x
				v_rel = (aabb.position.y + sz_y - p.y) / sz_y
		else:
			if n.x < 0.0:
				f_idx = 4 # Left (-X)
				u_rel = (p.z - aabb.position.z) / sz_z
				v_rel = (aabb.position.y + sz_y - p.y) / sz_y
			else:
				f_idx = 5 # Right (+X)
				u_rel = (aabb.position.z + sz_z - p.z) / sz_z
				v_rel = (aabb.position.y + sz_y - p.y) / sz_y

		u_rel = clampf(u_rel, 0.0, 1.0)
		v_rel = clampf(v_rel, 0.0, 1.0)
		var u0: Vector2 = uv_min[f_idx]
		var u1: Vector2 = uv_max[f_idx]
		uvs[i] = Vector2(u0.x + (u1.x - u0.x) * u_rel, u0.y + (u1.y - u0.y) * v_rel)

	return uvs


static var _vc_shaders: Dictionary = {}

static func grid_material_vc(_tx: int = 4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = pat_shader()
	m.set_shader_parameter("use_vc", true)
	m.set_shader_parameter("pattern", _tx)
	return m

const BAKE_CHUNK := 250.0
const GRID_MAX_OBJECTS := 7500
const OPT_FAST_MIN := 300
const OPT_GLOW_FAST := true
const OPT_TEXT_FAST := true
static var _opt_lamp_cap := false
static var _opt_lamp_n := 0
static var _opt_glow_shaders: Dictionary = {}
static var _opt_font_cache: Dictionary = {}
static var _opt_marker_mesh: Mesh = null
const OPT_FREEZE_MIN := 150
const OPT_FREEZE_CHUNK := 16.0
const TINY_COLLIDE := 0.005
const OPT_BAKED_COMPOSITE := true
const OPT_COL_GROUP_MIN := 2
const OPT_COL_CELL := 1.0
const OPT_BAKE_VIS_END := 0.0
static var _opt_shape_cache: Dictionary = {}
static var _opt_ubox_cache: Dictionary = {}
static var _tiny_skip := false
static var _preview_only_mode := false
static var _unit_cache: Dictionary = {}
const OPT_VIS_TIERS: Array = [[0.25, 30.0], [0.6, 60.0], [1.5, 110.0]]
const OPT_VIS_MARGIN := 3.0
const OPT_GRID_OFF_COUNT := 200000
const OPT_LAMP_FADE_MIN := 30.0
const OPT_LAMP_FADE_LEN := 12.0
const OPT_MAT_CACHE_MAX := 2000
static var opt_vis_enabled: bool = true
static var opt_scene_count: int = 0
static var _opt_lamp_count: int = 0
static var _opt_mat_cache: Dictionary = {}

static func _is_occlusion_culling_enabled(host: Node = null) -> bool:
	if host != null and is_instance_valid(host) and host.is_inside_tree():
		var vp := host.get_viewport()
		if vp != null:
			return vp.use_occlusion_culling
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var root_vp := (ml as SceneTree).root
		if root_vp != null:
			return root_vp.use_occlusion_culling
	return false

static func _get_vis_range_mult() -> float:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var root_node := (ml as SceneTree).root
		if root_node != null:
			var ss := root_node.get_node_or_null("SettingsService")
			if ss != null and ss.has_method("get_vis_range_mult"):
				return clampf(float(ss.get_vis_range_mult()), 0.25, 1.0)
	return 1.0

static func clear_runtime_caches() -> void:
	_decal_flip_tex_cache.clear()
	_mesh_cache.clear()
	_conv_cache.clear()
	_carved_mesh_cache.clear()
	_carved_shape_cache.clear()
	_paint_img_cache.clear()
	_paint_tex_cache.clear()
	_paint_glow_tex_cache.clear()
	_paint_comp_tex_cache.clear()
	_paint_layered_mat_cache.clear()
	_paint_legacy_mat_cache.clear()
	_paint_mesh_cache.clear()
	_font_cache.clear()
	_opt_font_cache.clear()
	_opt_shape_cache.clear()
	_opt_ubox_cache.clear()
	_unit_cache.clear()
	_opt_mat_cache.clear()
	_baked_cost_cache.clear()
	TextureLib.clear_caches()
	ArenaTextureGen.clear_caches()
	TextureSpherePreview.clear_mem_cache()

static func opt_vis_end(size: float) -> float:
	var mult: float = _get_vis_range_mult()
	for t in OPT_VIS_TIERS:
		if size < float(t[0]):
			return float(t[1]) * mult
	return 0.0

static func opt_set_scene_count(n: int) -> void:
	opt_scene_count = n

static func opt_lamps_reset() -> void:
	_opt_lamp_count = 0

static func _opt_lamp_gone() -> void:
	_opt_lamp_count = maxi(0, _opt_lamp_count - 1)

static func _opt_lamp_enter(lt: Light3D) -> void:
	if not is_instance_valid(lt):
		return
	if _opt_lamp_count >= MAX_LIGHTS:
		lt.visible = false
		return
	_opt_lamp_count += 1
	lt.tree_exited.connect(_opt_lamp_gone, CONNECT_ONE_SHOT)

static func opt_stats(objs: Array, parts: Dictionary = {}) -> Dictionary:
	var c := opt2_cost(objs, parts)
	return {"objects": c["objs"], "groups": c["draw"], "tris": c["tris"], "shapes": c["shapes"], "lamps": c["lights"], "heavy": c["heavy"], "inst": c["inst"], "pct": c["pct"], "level": c["level"], "top": c["top"]}

static func opt_load_pct(st: Dictionary) -> float:
	if st.has("pct"):
		return float(st["pct"])
	return opt2_pct(int(st.get("objects", 0)), int(st.get("groups", 0)), int(st.get("tris", 0)), int(st.get("shapes", 0)), int(st.get("lamps", 0)), int(st.get("heavy", 0)))

static func opt2_pct(n: int, draw: int, tris: int, shapes: int, lights: int, heavy: int) -> float:
	var s := OPT2_W_OBJ * float(n) / OPT2_B_OBJ
	s += OPT2_W_SHP * float(shapes) / OPT2_B_SHP
	s += OPT2_W_DRW * float(draw) / OPT2_B_DRW
	s += OPT2_W_TRI * float(tris) / OPT2_B_TRI
	s += OPT2_W_LMP * float(lights) / float(MAX_LIGHTS)
	s += OPT2_W_HVY * float(heavy) / OPT2_B_HVY
	return maxf(s * 100.0, 0.0)

static func opt2_level(pct: float) -> int:
	return 0 if pct < OPT2_WARN_PCT else (1 if pct < 100.0 else 2)

static func opt2_lamps_of(od: Dictionary) -> int:
	var t := str(od.get("type", ""))
	if t == "light" or od.has("lt"):
		return 1
	if t == "baked":
		var n := 0
		for bp in od.get("parts", []):
			if bp is Dictionary and (str((bp as Dictionary).get("type", "")) == "light" or (bp as Dictionary).has("lt")):
				n += 1
		return n
	return 0

static func opt2_is_heavy(od: Dictionary) -> bool:
	var t := str(od.get("type", ""))
	return t == "carved" or t == "baked" or t == "text" or float(od.get("glow", 0.0)) > 0.0

static var _baked_cost_cache: Dictionary = {}

static func _baked_cost_of(od: Dictionary, parts: Dictionary, tri_t: Dictionary, depth: int = 0) -> Vector2i:
	if depth > 4:
		return Vector2i(12, 1)
	var parr = od.get("parts", [])
	if not (parr is Array) or (parr as Array).is_empty():
		return Vector2i(12, 1)
	var pa: Array = parr
	var p0: Dictionary = pa[0] if pa[0] is Dictionary else {}
	var p1: Dictionary = pa[pa.size() - 1] if pa[pa.size() - 1] is Dictionary else {}
	var v0 = p0.get("v", [])
	var v1 = p1.get("v", [])
	var sz0: int = v0.size() if (v0 is Array or v0 is PackedFloat32Array or v0 is PackedVector3Array) else 0
	var sz1: int = v1.size() if (v1 is Array or v1 is PackedFloat32Array or v1 is PackedVector3Array) else 0
	var ckey := Vector4i(pa.size(), hash(p0.get("pos", [])) ^ hash(p0.get("type", "")) ^ sz0, hash(p1.get("pos", [])) ^ hash(p1.get("type", "")) ^ sz1, depth)
	if _baked_cost_cache.has(ckey):
		return _baked_cost_cache[ckey]
	var bt := 0
	var bs := 0
	for bp in pa:
		if not (bp is Dictionary):
			continue
		var bpd: Dictionary = bp
		var bty := str(bpd.get("type", "block"))
		if bty == "light" or bty == "drone":
			continue
		if bty == "carved":
			var raw = bpd.get("v", [])
			var tn: int = int(raw.size() / 9) if (raw is Array or raw is PackedFloat32Array) else (int(raw.size() / 3) if raw is PackedVector3Array else 0)
			bt += maxi(tn, 1)
			bs += 1
			continue
		if bty == "text":
			bt += 300
			bs += 1
			continue
		if bty == "baked":
			var sub := _baked_cost_of(bpd, parts, tri_t, depth + 1)
			bt += sub.x
			bs += sub.y
			continue
		if bty == "inst" or str(bpd.get("t", "")) == "inst":
			var pid := str(bpd.get("part", ""))
			var pd = parts.get(pid)
			if pd is Dictionary and (pd as Dictionary).get("cost") is Dictionary:
				var cs: Dictionary = (pd as Dictionary)["cost"]
				bt += int(cs.get("tris", 12))
				bs += int(cs.get("shapes", 1))
			else:
				bt += 12
				bs += 1
			continue
		if not TYPES.has(bty):
			bty = "block"
		var bsc := vec3(bpd.get("scale"), Vector3.ONE)
		var beff := maxf(bsc.x, maxf(bsc.y, bsc.z))
		var blod := 0 if beff < 0.4 else (1 if beff < 0.9 else (3 if beff >= 2.0 else 2))
		var btkey := "%s|%d" % [bty, blod]
		if not tri_t.has(btkey):
			tri_t[btkey] = int(float((_unit_tris(bty, blod)[0] as PackedVector3Array).size()) / 3.0)
		bt += int(tri_t[btkey])
		bs += 1
	var eff_shps: int = maxi(bs, 1)
	if bs > OPT_COL_GROUP_MIN:
		eff_shps = mini(bs, OPT_COL_GROUP_MIN + int(sqrt(float(bs)) * 2.0))
	var res := Vector2i(maxi(bt, 12), eff_shps)
	if _baked_cost_cache.size() > 2000:
		_baked_cost_cache.clear()
	_baked_cost_cache[ckey] = res
	return res

static func opt2_cost(objs: Array, parts: Dictionary = {}) -> Dictionary:
	Opt2Prof.b("cost.calc")
	var ti_map := {}
	for k in range(TYPES.size()):
		ti_map[TYPES[k]] = k
	var tri_t := {}
	var groups := {}
	var inst_seen := {}
	var by := {}
	var n := 0
	var draw := 0
	var tris := 0
	var shapes := 0
	var lights := 0
	var heavy := 0
	var ninst := 0
	for o in objs:
		var od: Dictionary = o
		var t := str(od.get("type", ""))
		var is_inst: bool = t == "inst" or str(od.get("t", "")) == "inst"
		if t == "drone" or bool(od.get("cutter", false)):
			continue
		n += 1
		var key := t
		var o_draw := 0
		var o_tris := 0
		var o_shp := 0
		var o_hvy := 0
		var o_lmp := opt2_lamps_of(od)
		var has_glow: bool = float(od.get("glow", 0.0)) > 0.0
		if is_inst:
			key = "inst"
			ninst += 1
			var pid := str(od.get("part", ""))
			var pd = parts.get(pid)
			var cs: Dictionary = {"draw": 1, "tris": 12, "shapes": 1}
			if pd is Dictionary and (pd as Dictionary).get("cost") is Dictionary:
				cs = (pd as Dictionary)["cost"]
			o_tris = int(cs.get("tris", 12))
			o_shp = int(cs.get("shapes", 1))
			if not inst_seen.has(pid):
				inst_seen[pid] = true
				o_draw = int(cs.get("draw", 1))
		elif t == "light":
			key = "lamp"
		else:
			if t == "carved":
				var raw = od.get("v", [])
				var tn: int = int(raw.size() / 9) if (raw is Array or raw is PackedFloat32Array) else 0
				o_tris = tn
				o_shp = 1 if tn <= OPT_CARVED_EXACT_MAX_TRIS else clampi(int(tn / 100), 8, OPT_CARVED_BOX_MAX)
			elif t == "baked":
				var bcs := _baked_cost_of(od, parts, tri_t, 0)
				o_tris = bcs.x
				o_shp = bcs.y
			elif t == "text":
				o_tris = 300
				o_shp = 1
			else:
				var tt := t if TYPES.has(t) else "block"
				var osc := vec3(od.get("scale"), Vector3.ONE)
				var oeff := maxf(osc.x, maxf(osc.y, osc.z))
				var olod := 0 if oeff < 0.4 else (1 if oeff < 0.9 else (3 if oeff >= 2.0 else 2))
				var tkey := "%s|%d" % [tt, olod]
				if not tri_t.has(tkey):
					tri_t[tkey] = int(float((_unit_tris(tt, olod)[0] as PackedVector3Array).size()) / 3.0)
				o_tris = int(tri_t[tkey])
				o_shp = 1
			if t == "carved" or t == "baked" or t == "text" or has_glow:
				o_hvy = 1
				o_draw = 1
				if has_glow and t != "carved" and t != "baked" and t != "text":
					key = "glow"
			elif od.has("lt"):
				o_draw = 1
				key = "lamp"
			else:
				var cx := 512
				var cy := 512
				var cz := 512
				var pa: Array = od.get("pos", [])
				if pa.size() >= 3:
					cx = clampi(floori(float(pa[0]) / BAKE_CHUNK), -512, 511) + 512
					cy = clampi(floori(float(pa[1]) / BAKE_CHUNK), -512, 511) + 512
					cz = clampi(floori(float(pa[2]) / BAKE_CHUNK), -512, 511) + 512
				var tp := 1 if float(od.get("alpha", 1.0)) < 0.999 else 0
				var gk: int = (cx << 40) | (cy << 30) | (cz << 20) | (int(ti_map.get(t, 63)) << 1) | tp
				if not groups.has(gk):
					groups[gk] = true
					o_draw = 1
		draw += o_draw
		tris += o_tris
		shapes += o_shp
		lights += o_lmp
		heavy += o_hvy
		var ba: Array = by.get(key, [])
		if ba.is_empty():
			ba = [0, 0, 0, 0, 0, 0]
			by[key] = ba
		ba[0] += 1
		ba[1] += o_shp
		ba[2] += o_tris
		ba[3] += o_draw
		ba[4] += o_lmp
		ba[5] += o_hvy
	var pct := opt2_pct(n, draw, tris, shapes, lights, heavy)
	var top_k := ""
	var top_p := -1.0
	for bk in by.keys():
		var bb: Array = by[bk]
		var kp := opt2_pct(int(bb[0]), int(bb[3]), int(bb[2]), int(bb[1]), int(bb[4]), int(bb[5]))
		if kp > top_p:
			top_p = kp
			top_k = str(bk)
	var top := ""
	if top_k != "":
		var top_lbl: String = I18nScript.t(str(OPT2_NAMES[top_k]), &"opt2_name") if OPT2_NAMES.has(top_k) and top_k == "glow" else I18nScript.t(str(OPT2_NAMES.get(top_k, TYPE_NAMES.get(top_k, top_k))))
		top = I18nScript.t("main contributor: %s ×%d") % [top_lbl, int((by[top_k] as Array)[0])]
	Opt2Prof.e("cost.calc")
	return {"objs": n, "draw": draw, "tris": tris, "shapes": shapes, "lights": lights, "heavy": heavy, "inst": ninst, "pct": pct, "level": opt2_level(pct), "top": top, "src": objs.size()}

static func opt2_can_add(cur: Dictionary, add_simple: int, add_heavy: int = 0) -> bool:
	if opt2_no_limit:
		return true
	var p := float(cur.get("pct", 0.0)) + float(add_simple) * OPT2_UNIT_SIMPLE + float(add_heavy) * OPT2_UNIT_HEAVY
	return p <= OPT2_ADD_BLOCK_PCT

static func opt2_refresh(data: Dictionary) -> Dictionary:
	opt2_last = opt2_cost(data.get("objects", []), data.get("parts", {}))
	opt2_dirty = false
	opt2_ver += 1
	return opt2_last

static func opt2_current(data: Dictionary) -> Dictionary:
	var objs: Array = data.get("objects", [])
	if opt2_last.is_empty() or int(opt2_last.get("src", -1)) != objs.size():
		opt2_refresh(data)
	return opt2_last

static func opt2_bump(o: Dictionary, parts: Dictionary = {}) -> void:
	if opt2_last.is_empty():
		return
	var c := opt2_cost([o], parts)
	for k in ["objs", "tris", "shapes", "lights", "heavy", "inst"]:
		opt2_last[k] = int(opt2_last.get(k, 0)) + int(c[k])
	if int(c["heavy"]) > 0 or int(c["lights"]) > 0:
		opt2_last["draw"] = int(opt2_last.get("draw", 0)) + int(c["draw"])
	opt2_last["src"] = int(opt2_last.get("src", 0)) + 1
	var pct := opt2_pct(int(opt2_last["objs"]), int(opt2_last["draw"]), int(opt2_last["tris"]), int(opt2_last["shapes"]), int(opt2_last["lights"]), int(opt2_last["heavy"]))
	opt2_last["pct"] = pct
	opt2_last["level"] = opt2_level(pct)
	opt2_ver += 1

class _Bake:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var alpha := false
	var cf := PackedVector3Array()
	var u := PackedVector2Array()
	var mx := 0
	var max_s := 0.0
	var ck: Array = []
	var ct: Array = []

static func _unit_tris(t: String, lod: int = -1) -> Array:
	var key := "%s|%d" % [t, lod] if lod >= 0 else t
	if _unit_cache.has(key):
		return _unit_cache[key]
	var sz := Vector3.ONE
	if lod == 0:
		sz = Vector3(0.25, 0.25, 0.25)
	elif lod == 1:
		sz = Vector3(0.6, 0.6, 0.6)
	elif lod == 3:
		sz = Vector3(2.5, 2.5, 2.5)
	var actual_sz := clamp_obj_scale(t, sz)
	var arr: Array = _make_mesh_raw(t, actual_sz).surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if lod >= 0 and t != "disc" and t != "mannequin" and t != "drone" and t != "light" and not actual_sz.is_equal_approx(Vector3.ONE):
		var inv_sz := Vector3.ONE / actual_sz
		for vi in range(vs.size()):
			vs[vi] = vs[vi] * inv_sz
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if ix.is_empty():
		_unit_cache[key] = [vs, ns]
		return _unit_cache[key]
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	ov.resize(ix.size())
	on.resize(ix.size())
	for j in range(ix.size()):
		ov[j] = vs[ix[j]]
		on[j] = ns[ix[j]]
	_unit_cache[key] = [ov, on]
	return _unit_cache[key]

static func _chunk_buf(chunk_map: Dictionary, p: Vector3, tx: int = 4) -> _Bake:
	const PLAY_BAKE_CHUNK := 28.0
	var key := Vector4i(floori(p.x / PLAY_BAKE_CHUNK), floori(p.y / PLAY_BAKE_CHUNK), floori(p.z / PLAY_BAKE_CHUNK), tx)
	if not chunk_map.has(key):
		chunk_map[key] = _Bake.new()
	return chunk_map[key]

static func _bake_new() -> _Bake:
	return _Bake.new()

static func _opt_unit_box(t: String) -> AABB:
	if _opt_ubox_cache.has(t):
		return _opt_ubox_cache[t]
	var tri: PackedVector3Array = _unit_tris(t)[0]
	if tri.is_empty():
		return AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var bb := AABB(tri[0], Vector3.ZERO)
	for p in tri:
		bb = bb.expand(p)
	_opt_ubox_cache[t] = bb
	return bb

static func _opt_part_col(t: String, tr: Transform3D) -> Dictionary:
	var lx: float = tr.basis.x.length()
	var ly: float = tr.basis.y.length()
	var lz: float = tr.basis.z.length()
	if lx < 0.0001 or ly < 0.0001 or lz < 0.0001:
		return {}
	var nx: Vector3 = tr.basis.x / lx
	var ny: Vector3 = tr.basis.y / ly
	var nz: Vector3 = tr.basis.z / lz
	var ortho: bool = absf(nx.dot(ny)) < 0.01 and absf(nx.dot(nz)) < 0.01 and absf(ny.dot(nz)) < 0.01 and nx.cross(ny).dot(nz) > 0.0
	if ortho:
		var sc_o := Vector3(lx, ly, lz)
		var sh_o: Shape3D = _fast_shape(t, sc_o, _opt_shape_cache)
		var nb_o := Basis(nx, ny, nz)
		var org_o: Vector3 = tr.origin + nb_o * _fast_shape_offset(t, sc_o, sh_o)
		return {"shape": sh_o, "xf": Transform3D(nb_o, org_o)}
	if t == "ring" or t == "pipe":
		var tri: PackedVector3Array = _unit_tris(t, 0)[0]
		var pw: PackedVector3Array = tr * tri
		var cc := ConcavePolygonShape3D.new()
		cc.backface_collision = false
		cc.set_faces(pw)
		return {"shape": cc, "xf": Transform3D.IDENTITY}
	var tri_arr: Array = _unit_tris(t, 0)
	if not tri_arr.is_empty() and (tri_arr[0] as PackedVector3Array).size() >= 3:
		var pw: PackedVector3Array = tr * (tri_arr[0] as PackedVector3Array)
		var cv := ConvexPolygonShape3D.new()
		cv.points = pw
		return {"shape": cv, "xf": Transform3D.IDENTITY}
	var ub: AABB = _opt_unit_box(t)
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	for k in range(8):
		var cp: Vector3 = tr * (ub.position + ub.size * Vector3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1)))
		mn = mn.min(cp)
		mx = mx.max(cp)
	var bsz: Vector3 = (mx - mn).max(Vector3(0.02, 0.02, 0.02))
	return {"shape": opt2_box_shape(bsz), "xf": Transform3D(Basis.IDENTITY, (mn + mx) * 0.5)}

static func _opt_is_axis_aligned(b: Basis) -> bool:
	var ax := b.x.normalized()
	var ay := b.y.normalized()
	var az := b.z.normalized()
	var mx := maxf(absf(ax.x), maxf(absf(ax.y), absf(ax.z)))
	var my := maxf(absf(ay.x), maxf(absf(ay.y), absf(ay.z)))
	var mz := maxf(absf(az.x), maxf(absf(az.y), absf(az.z)))
	return mx > 0.995 and my > 0.995 and mz > 0.995

static func _opt_build_cols(ck: Array, ct: Array) -> Array:
	var out: Array = []
	var n: int = ck.size()
	if n == 0:
		return out
	for i in range(n):
		var t: String = ck[i]
		var tr: Transform3D = ct[i]
		var c_part: Dictionary = _opt_part_col(t, tr)
		if not c_part.is_empty():
			out.append(c_part)
	return out

static func _bake_one(g: _Bake, o: Dictionary, xf: Transform3D, comp: bool = false, skip_coll: bool = false, skip_vis: bool = false) -> void:
	var t := str(o.get("type", "block"))
	if t == "light" or t == "drone" or t == "text":
		return
	if t == "baked":
		var sub_xf := xf * Transform3D(Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)
		for part in o.get("parts", []):
			if part is Dictionary:
				_bake_one(g, part, sub_xf, comp, skip_coll, skip_vis)
		return
	if t == "inst":
		var pid := str(o.get("part", ""))
		if PartLib.has_part(pid):
			var sub_xf := xf * Transform3D(Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)
			for sub_obj in PartLib.expand(pid):
				if sub_obj is Dictionary:
					_bake_one(g, sub_obj, sub_xf, comp, skip_coll, skip_vis)
		return
	if t == "carved":
		var raw = o.get("v", [])
		if not (raw is Array or raw is PackedFloat32Array) or raw.size() < 9:
			return
		var s := vec3(o.get("scale"), Vector3.ONE)
		var tr := xf * Transform3D(Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO))
		var tn: int = int(raw.size() / 9)
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		pv.resize(tn * 3)
		pn.resize(tn * 3)
		for it in range(tn):
			var a := tr * (Vector3(float(raw[it * 9]), float(raw[it * 9 + 1]), float(raw[it * 9 + 2])) * s)
			var b := tr * (Vector3(float(raw[it * 9 + 3]), float(raw[it * 9 + 4]), float(raw[it * 9 + 5])) * s)
			var c := tr * (Vector3(float(raw[it * 9 + 6]), float(raw[it * 9 + 7]), float(raw[it * 9 + 8])) * s)
			var nn := Plane(a, b, c).normal
			if nn.length_squared() < 1e-12:
				nn = Vector3.UP
			pv[it * 3] = a
			pv[it * 3 + 1] = b
			pv[it * 3 + 2] = c
			pn[it * 3] = nn
			pn[it * 3 + 1] = nn
			pn[it * 3 + 2] = nn
		if not _preview_only_mode and tn > 12 and g.v.size() < 90000:
			var norm_map := {}
			for it2 in range(tn):
				var a2 := pv[it2 * 3]
				var b2 := pv[it2 * 3 + 1]
				var c2 := pv[it2 * 3 + 2]
				var fn2 := pn[it2 * 3]
				if not norm_map.has(a2): norm_map[a2] = []
				norm_map[a2].append(fn2)
				if not norm_map.has(b2): norm_map[b2] = []
				norm_map[b2].append(fn2)
				if not norm_map.has(c2): norm_map[c2] = []
				norm_map[c2].append(fn2)
			for i_v in range(pv.size()):
				var p_norm := pn[i_v]
				var neighbors: Array = norm_map.get(pv[i_v], [])
				var avg := Vector3.ZERO
				for n_fn in neighbors:
					if p_norm.dot(n_fn) > 0.65:
						avg += n_fn
				if avg.length_squared() > 1e-12:
					pn[i_v] = avg.normalized()
		var col := glass_color_of(o)
		var cc := PackedColorArray()
		cc.resize(pv.size())
		cc.fill(col)
		if not skip_vis:
			g.v.append_array(pv)
			g.n.append_array(pn)
			g.c.append_array(cc)
		if not _preview_only_mode and not skip_coll and opt2_coll_allowed(o) and pv.size() >= 3:
			var clo := pv[0]
			var chi := pv[0]
			for iv2 in range(1, pv.size()):
				var p_v := pv[iv2]
				clo = clo.min(p_v)
				chi = chi.max(p_v)
			var cext := chi - clo
			var cmax := maxf(cext.x, maxf(cext.y, cext.z))
			if _tiny_skip and cmax < TINY_COLLIDE:
				pass
			else:
				g.cf.append_array(pv)
		var tx := tex_of(o)
		var uu := PackedVector2Array()
		uu.resize(pv.size())
		uu.fill(Vector2(float(tx) / 16.0, 0.0))
		if not skip_vis:
			g.u.append_array(uu)
		g.mx = maxi(g.mx, tx)
		var eff_carved_s := maxf(s.x, maxf(s.y, s.z)) * maxf(tr.basis.x.length(), maxf(tr.basis.y.length(), tr.basis.z.length()))
		g.max_s = maxf(g.max_s, eff_carved_s)
		if col.a < 0.999 or is_glass_of(o):
			g.alpha = true
		return
	if not TYPES.has(t):
		t = "block"
	var s := clamp_obj_scale(t, vec3(o.get("scale"), Vector3.ONE))
	var k := s
	var tr := xf * Transform3D(Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(k), Vector3.ZERO)
	var eff_scale := maxf(tr.basis.x.length(), maxf(tr.basis.y.length(), tr.basis.z.length()))
	g.max_s = maxf(g.max_s, eff_scale)
	var custom_pipe := (t == "pipe" and o.has("pipe_wall"))
	var lod := 0 if eff_scale < 0.4 else (1 if eff_scale < 0.9 else (3 if eff_scale >= 2.0 else 2))
	var tri: Array
	if custom_pipe:
		var parr: Array = _make_pipe_mesh(24 if eff_scale >= 0.8 else 16, Vector3.ONE, pipe_wall_of(o)).surface_get_arrays(0)
		tri = [parr[Mesh.ARRAY_VERTEX], parr[Mesh.ARRAY_NORMAL]]
	else:
		tri = _unit_tris(t, lod)
	var nb := Transform3D(tr.basis.inverse().transposed(), Vector3.ZERO)
	var pv: PackedVector3Array = tr * (tri[0] as PackedVector3Array)
	var pn: PackedVector3Array = nb * (tri[1] as PackedVector3Array)
	var col := glass_color_of(o)
	var cc := PackedColorArray()
	cc.resize(pv.size())
	cc.fill(col)
	var big_enough: bool = maxf(tr.basis.x.length(), maxf(tr.basis.y.length(), tr.basis.z.length())) >= TINY_COLLIDE
	var coll_ok: bool = not _preview_only_mode and opt2_coll_allowed(o) and not skip_coll
	if coll_ok and not (_tiny_skip and not big_enough):
		if custom_pipe:
			g.cf.append_array(pv)
		else:
			g.ck.append(t)
			g.ct.append(tr)
	var tx := tex_of(o)
	var uu := PackedVector2Array()
	uu.resize(pv.size())
	uu.fill(Vector2(float(tx) / 16.0, 0.0))
	if not skip_vis:
		g.v.append_array(pv)
		g.n.append_array(pn)
		g.c.append_array(cc)
		g.u.append_array(uu)
	g.mx = maxi(g.mx, tx)
	if col.a < 0.999 or is_glass_of(o):
		g.alpha = true

static func _bake_finish(g: _Bake, skip_index: bool = false) -> Dictionary:
	if g.v.is_empty():
		if not g.ck.is_empty() or not g.cf.is_empty():
			return {"mesh": ArrayMesh.new(), "faces": g.cf, "alpha": g.alpha, "mx": g.mx, "max_s": g.max_s, "ck": g.ck, "ct": g.ct, "v_cnt": 0}
		return {}
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = g.v
	a[Mesh.ARRAY_NORMAL] = g.n
	a[Mesh.ARRAY_COLOR] = g.c
	a[Mesh.ARRAY_TEX_UV2] = g.u
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	if g.v.size() > 0 and not skip_index and not _preview_only_mode:
		var st := SurfaceTool.new()
		st.create_from(am, 0)
		st.index()
		var indexed_mesh := st.commit()
		if indexed_mesh != null and indexed_mesh.get_surface_count() > 0:
			am = indexed_mesh
	return {"mesh": am, "faces": g.cf, "alpha": g.alpha, "mx": g.mx, "max_s": g.max_s, "ck": g.ck, "ct": g.ct, "v_cnt": g.v.size()}

static func _bake_node(res: Dictionary, with_collision: bool, grid: bool, tx: int = 4, editor: bool = false) -> Node3D:
	var body: Node3D = StaticBody3D.new() if with_collision else Node3D.new()
	body.name = "Obj"
	var mi := MeshInstance3D.new()
	mi.mesh = res["mesh"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var chunk_max_s := float(res.get("max_s", 1.0))
	if opt_vis_enabled and not editor and chunk_max_s > 0.0 and chunk_max_s < 0.6:
		mi.visibility_range_end = 60.0 if chunk_max_s < 0.25 else 95.0
		mi.visibility_range_end_margin = OPT_VIS_MARGIN
	elif not editor:
		mi.visibility_range_end = OPT_BAKE_VIS_END
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var mat: StandardMaterial3D
	if bool(res.get("alpha", false)):
		mat = get_glass_material(Color.WHITE, true, false)
	else:
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.8
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		_tex_surface(mat, tx)
		var v_cnt: int = int(res.get("v_cnt", 0))
		if grid and tx >= 2 and v_cnt <= 25000 and int(res.get("mx", 0)) >= 2:
			var vsm := grid_material_vc(tx)
			_fit_shell(vsm, (res["mesh"] as Mesh).get_aabb())
			mat.next_pass = vsm
	mi.material_override = mat
	body.add_child(mi)
	if with_collision:
		var cols: Array = opt2_shapes_from_bake(res.get("ck", []), res.get("ct", []), res["faces"])
		for c in cols:
			var ccs := CollisionShape3D.new()
			ccs.shape = c["shape"]
			ccs.transform = c["xf"]
			body.add_child(ccs)
		if cols.is_empty():
			var aabb: AABB = (res["mesh"] as Mesh).get_aabb() if res.has("mesh") and res["mesh"] is Mesh else AABB()
			if aabb.size.length_squared() > 1e-6:
				var fb_shape := BoxShape3D.new()
				fb_shape.size = aabb.size.max(Vector3(MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE))
				var fb_ccs := CollisionShape3D.new()
				fb_ccs.shape = fb_shape
				fb_ccs.transform = Transform3D(Basis.IDENTITY, aabb.get_center())
				body.add_child(fb_ccs)
	return body

static func _parts_have_paint(parts: Array) -> bool:
	for p in parts:
		if p is Dictionary:
			if has_own_paint_data(p):
				return true
			if str(p.get("type", "")) == "baked" and _parts_have_paint(p.get("parts", [])):
				return true
	return false

static func make_baked_base_mesh(o: Dictionary, s: Vector3 = Vector3.ZERO) -> ArrayMesh:
	var g := _bake_new()
	var sc := s if s.length_squared() > 0.001 else vec3(o.get("scale"), Vector3.ONE)
	var xf := Transform3D(Basis.from_scale(sc), Vector3.ZERO)
	for part in o.get("parts", []):
		if part is Dictionary:
			_bake_one(g, part, xf, true, true)
	var res := _bake_finish(g)
	if res.has("mesh") and res["mesh"] is ArrayMesh:
		return res["mesh"]
	return ArrayMesh.new()

static func make_inst_base_mesh(o: Dictionary, s: Vector3 = Vector3.ZERO) -> ArrayMesh:
	var pid := str(o.get("part", ""))
	if PartLib.has_part(pid):
		var pm := PartLib.mesh_for(pid)
		var sc := s if s.length_squared() > 0.001 else vec3(o.get("scale"), Vector3.ONE)
		if is_equal_approx(sc.x, 1.0) and is_equal_approx(sc.y, 1.0) and is_equal_approx(sc.z, 1.0):
			return pm
		var am := ArrayMesh.new()
		if pm != null and pm.get_surface_count() > 0:
			var arr := pm.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var scaled_vs := PackedVector3Array()
			scaled_vs.resize(vs.size())
			for i in range(vs.size()):
				scaled_vs[i] = vs[i] * sc
			arr[Mesh.ARRAY_VERTEX] = scaled_vs
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			return am
	return ArrayMesh.new()

static func _bake_split(g_op: _Bake, g_gl: _Bake, o: Dictionary, xf: Transform3D, comp: bool = false, skip_coll: bool = false, skip_vis: bool = false, force_glass: bool = false) -> void:
	var t := str(o.get("type", "block"))
	if t == "light" or t == "drone" or t == "text":
		return
	var cur_glass := force_glass or is_glass_of(o)
	if t == "baked":
		var sub_xf := xf * Transform3D(Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)
		for part in o.get("parts", []):
			if part is Dictionary:
				_bake_split(g_op, g_gl, part, sub_xf, comp, skip_coll, skip_vis, cur_glass)
		return
	if t == "inst":
		var pid := str(o.get("part", ""))
		if PartLib.has_part(pid):
			var sub_xf := xf * Transform3D(Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)
			for sub_obj in PartLib.expand(pid):
				if sub_obj is Dictionary:
					_bake_split(g_op, g_gl, sub_obj, sub_xf, comp, skip_coll, skip_vis, cur_glass)
		return
	var target_g := g_gl if cur_glass else g_op
	var leaf := o
	if cur_glass and not is_glass_of(o):
		leaf = o.duplicate()
		leaf["glass"] = true
	_bake_one(target_g, leaf, xf, comp, skip_coll, skip_vis)

static func _build_baked(o: Dictionary, with_collision: bool, ghost: bool, grid: bool, editor: bool = false) -> Node3D:
	if _preview_only_mode:
		with_collision = false
	var baked_force_glass := is_glass_of(o)
	var raw_ltid: String = "" if baked_force_glass else lib_tex_of(o)
	var override_paint: bool = (not baked_force_glass) and (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var has_own_paint := (not baked_force_glass) and (not override_paint) and has_own_paint_data(o)
	var parts: Array = o.get("parts", [])
	var parts_painted := (not baked_force_glass) and (not has_own_paint) and (not override_paint) and _parts_have_paint(parts)
	var xf := Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)

	var g_op := _bake_new()
	var g_gl := _bake_new()
	for part in parts:
		if part is Dictionary:
			var is_p: bool = parts_painted and has_own_paint_data(part) and not is_glass_of(part)
			_bake_split(g_op, g_gl, part, xf, true, not with_collision, is_p, baked_force_glass)

	var res_op := _bake_finish(g_op, _preview_only_mode)
	var res_gl := _bake_finish(g_gl, _preview_only_mode)
	var bp0: Array = parts
	var tx: int = clampi(int(o.get("tex", int((bp0[0] as Dictionary).get("tex", 4)) if bp0.size() > 0 else 4)), 0, TEX_NAMES.size() - 1)
	var all_ck: Array = []
	var all_ct: Array = []
	var all_faces := PackedVector3Array()
	if not with_collision or opt2_wants_coll(o):
		all_ck.append_array(res_op.get("ck", []) as Array)
		all_ck.append_array(res_gl.get("ck", []) as Array)
		all_ct.append_array(res_op.get("ct", []) as Array)
		all_ct.append_array(res_gl.get("ct", []) as Array)
		all_faces.append_array(res_op.get("faces", PackedVector3Array()) as PackedVector3Array)
		all_faces.append_array(res_gl.get("faces", PackedVector3Array()) as PackedVector3Array)

	var op_v_cnt: int = int(res_op.get("v_cnt", 0))
	var gl_v_cnt: int = int(res_gl.get("v_cnt", 0))
	var body: Node3D = null
	if op_v_cnt > 0:
		var node_res := res_op.duplicate()
		node_res["ck"] = all_ck
		node_res["ct"] = all_ct
		node_res["faces"] = all_faces
		node_res["alpha"] = false
		body = _bake_node(node_res, with_collision, grid, tx, editor)
	elif gl_v_cnt > 0:
		var gl_res := res_gl.duplicate()
		gl_res["ck"] = all_ck
		gl_res["ct"] = all_ct
		gl_res["faces"] = all_faces
		gl_res["alpha"] = true
		body = _bake_node(gl_res, with_collision, false, tx, editor)
		if body.get_child_count() > 0 and body.get_child(0) is MeshInstance3D:
			var gmi_only := body.get_child(0) as MeshInstance3D
			var gcol_only := Color(1.0, 1.0, 1.0, 0.45) if ghost else Color.WHITE
			gmi_only.material_override = get_glass_material(gcol_only, true, not ghost)
	elif not all_ck.is_empty() or not all_faces.is_empty():
		var col_res := {"mesh": ArrayMesh.new(), "faces": all_faces, "alpha": false, "mx": 0, "max_s": 1.0, "ck": all_ck, "ct": all_ct, "v_cnt": 0}
		body = _bake_node(col_res, with_collision, grid, tx, editor)
		if body.get_child_count() > 0 and body.get_child(0) is MeshInstance3D:
			var base_mi := body.get_child(0) as MeshInstance3D
			base_mi.mesh = make_baked_base_mesh(o)
			base_mi.visible = false
	else:
		body = StaticBody3D.new() if with_collision else Node3D.new()
		body.name = "Obj"
		var base_mi := MeshInstance3D.new()
		base_mi.name = "Obj"
		base_mi.mesh = make_baked_base_mesh(o)
		base_mi.visible = not parts_painted
		base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		body.add_child(base_mi)
		if with_collision and opt2_wants_coll(o):
			var cols: Array = opt2_shapes_from_bake(all_ck, all_ct, all_faces)
			for c in cols:
				var ccs := CollisionShape3D.new()
				ccs.shape = c["shape"]
				ccs.transform = c["xf"]
				body.add_child(ccs)
			if cols.is_empty():
				var ab := base_mi.mesh.get_aabb() if base_mi.mesh != null else AABB()
				if ab.size.length_squared() > 1e-6:
					var fb_shape := BoxShape3D.new()
					fb_shape.size = ab.size.max(Vector3(MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE, MIN_MAP_OBJECT_SIZE))
					var fb_ccs := CollisionShape3D.new()
					fb_ccs.shape = fb_shape
					fb_ccs.transform = Transform3D(Basis.IDENTITY, ab.get_center())
					body.add_child(fb_ccs)

	if op_v_cnt > 0 and gl_v_cnt > 0:
		var gmi := MeshInstance3D.new()
		gmi.name = "GlassMesh"
		gmi.mesh = res_gl["mesh"]
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var gl_max_s := float(res_gl.get("max_s", 1.0))
		if opt_vis_enabled and not editor and gl_max_s > 0.0 and gl_max_s < 0.6:
			gmi.visibility_range_end = 60.0 if gl_max_s < 0.25 else 95.0
			gmi.visibility_range_end_margin = OPT_VIS_MARGIN
		var gcol := Color(1.0, 1.0, 1.0, 0.45) if ghost else Color.WHITE
		gmi.material_override = get_glass_material(gcol, true, not ghost)
		body.add_child(gmi)

	if parts_painted:
		for part in parts:
			if part is Dictionary and has_own_paint_data(part) and not is_glass_of(part):
				var p_vis := build_object(part, false, ghost, grid, editor)
				p_vis.position = xf * vec3(part.get("pos"), Vector3.ZERO)
				p_vis.basis = Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)) * Basis.from_euler(vec3(part.get("rot"), Vector3.ZERO) * (PI / 180.0))
				body.add_child(p_vis)

	var first_mi: MeshInstance3D = null
	for ch in body.get_children():
		if ch is MeshInstance3D:
			first_mi = ch as MeshInstance3D
			break
	if first_mi == null:
		var dummy_mi := MeshInstance3D.new()
		dummy_mi.name = "Obj"
		dummy_mi.mesh = make_baked_base_mesh(o)
		dummy_mi.visible = not parts_painted
		dummy_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dummy_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		body.add_child(dummy_mi)
		body.move_child(dummy_mi, 0)
	elif body.get_child(0) != first_mi:
		body.move_child(first_mi, 0)

	if not ghost:
		_add_lamps(body, bp0, xf)
	body.position = vec3(o.get("pos"), Vector3.ZERO)
	body.rotation_degrees = vec3(o.get("rot"), Vector3.ZERO)
	if has_own_paint:
		var bmi := body.get_node_or_null("Obj") as MeshInstance3D
		if bmi == null and body.get_child_count() > 0 and body.get_child(0) is MeshInstance3D:
			bmi = body.get_child(0) as MeshInstance3D
		if bmi != null:
			var bcol_p: Color = to_color(o.get("color"))
			if ghost:
				bcol_p.a = 0.45
			apply_painted_material_to_mesh(bmi, o, vec3(o.get("scale"), Vector3.ONE), "baked", bcol_p, ghost, grid and not ghost, (not editor) and (not ghost), null, editor)
	elif raw_ltid != "" and not parts_painted:
		var bmi_l := body.get_node_or_null("Obj") as MeshInstance3D
		if bmi_l == null and body.get_child_count() > 0 and body.get_child(0) is MeshInstance3D:
			bmi_l = body.get_child(0) as MeshInstance3D
		if bmi_l != null:
			var bcol: Color = to_color(o.get("color"))
			if ghost:
				bcol.a = 0.45
			var l_tint: Color = bcol if bool(o.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, bcol.a)
			var l_sc: float = clampf(float(o.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
			var l_rand: bool = bool(o.get("tex_random", true))
			var smat_b := TextureLib.get_object_material(raw_ltid, l_tint, l_sc, is_gloss_of(o), clampf(float(o.get("glow", 0.0)), 0.0, 100.0), bcol.a < 0.999 or ghost, false, false, not editor and not ghost, l_rand, tex_rot_of(o), editor)
			if smat_b != null:
				bmi_l.visible = true
				bmi_l.material_override = smat_b
	return body

const FAST_CHUNK := 16.0

static func _fast_shape(t: String, s: Vector3, cache: Dictionary) -> Shape3D:
	var key := "%s|%.3f|%.3f|%.3f" % [t, s.x, s.y, s.z]
	if cache.has(key):
		return cache[key]
	var ub: AABB = _opt_unit_box(t)
	var bsz: Vector3 = (ub.size * s).max(Vector3(0.02, 0.02, 0.02))
	var max_dim := maxf(bsz.x, maxf(bsz.y, bsz.z))
	var sh: Shape3D
	if t == "ring" or t == "pipe":
		var tri_r: PackedVector3Array = _unit_tris(t, 0)[0]
		var sp_r := PackedVector3Array()
		sp_r.resize(tri_r.size())
		for i in range(tri_r.size()):
			sp_r[i] = tri_r[i] * s
		var cs := ConcavePolygonShape3D.new()
		cs.backface_collision = false
		cs.set_faces(sp_r)
		sh = cs
	elif t == "block" or t == "slab" or t == "wall" or t == "beam" or t == "pillar" or t == "tile":
		var bs := BoxShape3D.new()
		bs.size = bsz
		sh = bs
	elif t == "sphere" and absf(bsz.x - bsz.y) <= 0.15 * max_dim and absf(bsz.x - bsz.z) <= 0.15 * max_dim:
		var sps := SphereShape3D.new()
		sps.radius = (bsz.x + bsz.y + bsz.z) / 6.0
		sh = sps
	elif t == "capsule" and absf(bsz.x - bsz.z) <= 0.15 * maxf(bsz.x, bsz.z) and bsz.y >= maxf(bsz.x, bsz.z):
		var cps := CapsuleShape3D.new()
		cps.radius = 0.25 * (bsz.x + bsz.z)
		cps.height = maxf(bsz.y, 2.0 * cps.radius)
		sh = cps
	elif (t == "column" or t == "stick" or t == "disc") and absf(bsz.x - bsz.z) <= 0.15 * maxf(bsz.x, bsz.z):
		var cys := CylinderShape3D.new()
		cys.radius = 0.25 * (bsz.x + bsz.z)
		cys.height = bsz.y
		sh = cys
	else:
		var tri: PackedVector3Array = _unit_tris(t, 0)[0]
		var umin := ub.size.max(Vector3(0.001, 0.001, 0.001))
		var eff_s := s.max(Vector3(0.02, 0.02, 0.02) / umin)
		var sp := PackedVector3Array()
		sp.resize(tri.size())
		for i in range(tri.size()):
			sp[i] = tri[i] * eff_s
		var cv := ConvexPolygonShape3D.new()
		cv.points = sp
		sh = cv
	cache[key] = sh
	return sh

static func _fast_shape_offset(t: String, s: Vector3, sh: Shape3D) -> Vector3:
	if sh is BoxShape3D:
		return _opt_unit_box(t).get_center() * s
	return Vector3.ZERO

const PAINT_BATCH_CHUNK := 64.0

static func _collect_ltex_instance(ltex_groups: Dictionary, ltex_bufs: Dictionary, t: String, ck: Vector3i, o: Dictionary, b: Basis, p: Vector3) -> bool:
	var ltid: String = lib_tex_of(o)
	if ltid == "" or (not bool(o.get("tex_override_paint", false)) and has_own_paint_data(o)):
		return false
	if t == "text" or t == "drone" or t == "light" or t == "baked" or t == "carved" or t == "inst" or (t == "pipe" and o.has("pipe_wall")) or not TYPES.has(t):
		return false
	if not TextureLib.has_tex(ltid):
		return false
	var col: Color = to_color(o.get("color"))
	var al: int = 1 if col.a < 0.999 else 0
	var lsc: float = snappedf(clampf(float(o.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0), 0.05)
	var lrot: float = snappedf(tex_rot_of(o), 1.0)
	if lrot >= 359.5:
		lrot = 0.0
	var gloss: bool = is_gloss_of(o)
	var gl: int = clampi(roundi(float(o.get("glow", 0.0))), 0, 100)
	var l_rand: bool = bool(o.get("tex_random", true))
	var lcol: Color = col if bool(o.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, col.a)
	var lkey: String = "%d|%d|%d|%s|%s|%.2f|%d|%d|%d|%d|%.0f" % [ck.x, ck.y, ck.z, t, ltid, lsc, 1 if gloss else 0, gl, al, 1 if l_rand else 0, lrot]
	if not ltex_groups.has(lkey):
		ltex_groups[lkey] = [t, ltid, lsc, gloss, gl, al, l_rand, lrot]
		ltex_bufs[lkey] = PackedFloat32Array()
	var buf: PackedFloat32Array = ltex_bufs[lkey]
	buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z, lcol.r, lcol.g, lcol.b, lcol.a]))
	return true

static func _emit_ltex_multimeshes(host: Node, ltex_groups: Dictionary, ltex_bufs: Dictionary, meshes: Dictionary = {}) -> void:
	if ltex_groups.is_empty():
		return
	var lmats: Dictionary = {}
	for lkey in ltex_groups:
		var lg: Array = ltex_groups[lkey]
		var gt: String = str(lg[0])
		var ltid: String = str(lg[1])
		var lsc: float = float(lg[2])
		var lgloss: bool = bool(lg[3])
		var lgl: int = int(lg[4])
		var lal: int = int(lg[5])
		var l_rand: bool = bool(lg[6]) if lg.size() > 6 else true
		var lrot: float = float(lg[7]) if lg.size() > 7 else 0.0
		var lbuf: PackedFloat32Array = ltex_bufs[lkey]
		if lbuf.is_empty():
			continue
		var mkey: String = "%s|%.2f|%d|%d|%d|%d|%.0f" % [ltid, lsc, 1 if lgloss else 0, lgl, lal, 1 if l_rand else 0, lrot]
		if not lmats.has(mkey):
			var lmat: Material = TextureLib.get_object_material(ltid, Color.WHITE, lsc, lgloss, float(lgl), lal == 1, false, true, true, l_rand, lrot)
			if lmat == null:
				var fb := StandardMaterial3D.new()
				fb.vertex_color_use_as_albedo = true
				fb.vertex_color_is_srgb = true
				fb.roughness = 0.8
				if lal == 1:
					fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				lmat = fb
			lmats[mkey] = lmat
		if not meshes.has(gt):
			meshes[gt] = _make_mesh_raw(gt, Vector3.ONE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[gt]
		mm.instance_count = lbuf.size() >> 4
		mm.buffer = lbuf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = lmats[mkey]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		host.add_child(mmi)

static func _get_or_build_painted_mesh_for_batch(o: Dictionary, t: String, s: Vector3) -> Dictionary:
	var pv := int(o.get("paint_v", 2))
	var pv_pad := PixelPainter.box_pad_for_paint_v(pv)
	var is_smart := pv >= 4
	var max_d := int(o.get("paint_max_dim", 0))
	var raw_uv = o.get("paint_uv", [])
	var has_uv: bool = (raw_uv is Array or raw_uv is PackedFloat32Array) and raw_uv.size() > 0
	var mesh_key := ""
	var bake_scale := true
	if t == "inst":
		var pid := str(o.get("part", ""))
		if not PartLib.has_part(pid):
			return {}
		if has_uv:
			mesh_key = "inst|%s|uv%d|%.2f,%.2f,%.2f" % [pid, hash(raw_uv), s.x, s.y, s.z]
		elif bool(o.get("paint_box", false)):
			bake_scale = false
			mesh_key = "inst|%s|bx|v%d|m%d|%s" % [pid, pv, max_d, str(o.get("paint_size", ""))]
		elif bool(o.get("paint_unwrapped", false)):
			bake_scale = false
			mesh_key = "inst|%s|uw|m%d" % [pid, max_d]
		else:
			bake_scale = false
			mesh_key = "inst|%s|raw" % pid
	elif t == "baked":
		var ph := hash(o.get("parts", []))
		if has_uv:
			mesh_key = "baked|%d|uv%d|%.2f,%.2f,%.2f" % [ph, hash(raw_uv), s.x, s.y, s.z]
		elif bool(o.get("paint_box", false)):
			bake_scale = false
			mesh_key = "baked|%d|bx|v%d|m%d|%s" % [ph, pv, max_d, str(o.get("paint_size", ""))]
		elif bool(o.get("paint_unwrapped", false)):
			bake_scale = false
			mesh_key = "baked|%d|uw|m%d" % [ph, max_d]
		else:
			bake_scale = false
			mesh_key = "baked|%d|raw" % ph
	elif PixelPainter.is_box_type(t) and t != "carved":
		var bsz := PixelPainter.get_box_size(t, s)
		var psz := vec3(o.get("paint_size"), bsz)
		var eff_max := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(psz)
		mesh_key = "box|%s|%.2f,%.2f,%.2f|%s|v%d|m%d" % [t, s.x, s.y, s.z, str(o.get("paint_size", "")), pv, eff_max if is_smart else 2048]
	elif t == "carved":
		var raw = o.get("v", [])
		mesh_key = "carved|%d|%d|%.2f,%.2f,%.2f" % [hash(raw), hash(raw_uv), s.x, s.y, s.z]
	elif TYPES.has(t) and t != "drone" and t != "text" and not (t == "pipe" and o.has("pipe_wall")):
		if has_uv:
			mesh_key = "%s|uv%d|%.2f,%.2f,%.2f" % [t, hash(raw_uv), s.x, s.y, s.z]
		elif bool(o.get("paint_unwrapped", false)):
			mesh_key = "%s|uw|m%d|%.2f,%.2f,%.2f" % [t, max_d, s.x, s.y, s.z]
		else:
			mesh_key = "%s|raw|%.2f,%.2f,%.2f" % [t, s.x, s.y, s.z]
	else:
		return {}

	if _paint_mesh_cache.has(mesh_key):
		var cm = _paint_mesh_cache[mesh_key]
		if cm is Mesh:
			return {"mesh": cm, "mesh_key": mesh_key, "bake_scale": bake_scale}

	var built: Mesh = null
	if t == "inst":
		var pid2 := str(o.get("part", ""))
		if has_uv:
			built = PixelPainter.create_unwrapped_complex_mesh("inst", s, raw_uv, o)
		else:
			var pm := PartLib.mesh_for(pid2)
			if pm != null and pm.get_surface_count() > 0:
				if bool(o.get("paint_box", false)):
					var arr := pm.surface_get_arrays(0)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
					var psz := vec3(o.get("paint_size"), pm.get_aabb().size)
					var eff_max := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(psz)
					arr[Mesh.ARRAY_TEX_UV] = generate_box_atlas_uvs(vs, ns, pm.get_aabb(), psz, pv_pad, eff_max if is_smart else 2048, is_smart)
					var new_am := ArrayMesh.new()
					new_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
					built = new_am
				elif bool(o.get("paint_unwrapped", false)):
					var eff_max_u := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(pm.get_aabb().size)
					built = PixelPainter.unwrap_mesh_charts(pm, eff_max_u if is_smart else 2048, is_smart).get("mesh")
				else:
					built = pm
	elif t == "baked":
		if has_uv:
			built = PixelPainter.create_unwrapped_complex_mesh("baked", s, raw_uv, o)
		else:
			var bm := make_baked_base_mesh(o, Vector3.ONE)
			if bm != null and bm.get_surface_count() > 0:
				if bool(o.get("paint_box", false)):
					var arr_b := bm.surface_get_arrays(0)
					var vs_b: PackedVector3Array = arr_b[Mesh.ARRAY_VERTEX]
					var ns_b: PackedVector3Array = arr_b[Mesh.ARRAY_NORMAL] if arr_b.size() > Mesh.ARRAY_NORMAL and arr_b[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
					var psz_b := vec3(o.get("paint_size"), bm.get_aabb().size)
					var eff_max_b := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(psz_b)
					arr_b[Mesh.ARRAY_TEX_UV] = generate_box_atlas_uvs(vs_b, ns_b, bm.get_aabb(), psz_b, pv_pad, eff_max_b if is_smart else 2048, is_smart)
					var new_bm := ArrayMesh.new()
					new_bm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_b)
					built = new_bm
				elif bool(o.get("paint_unwrapped", false)):
					var eff_max_bu := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(bm.get_aabb().size)
					built = PixelPainter.unwrap_mesh_charts(bm, eff_max_bu if is_smart else 2048, is_smart).get("mesh")
				else:
					built = bm
	elif PixelPainter.is_box_type(t) and t != "carved":
		var bsz2 := PixelPainter.get_box_size(t, s)
		var psz2 := vec3(o.get("paint_size"), bsz2)
		var eff_max2 := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(psz2)
		built = PixelPainter.create_unwrapped_box_mesh(bsz2, psz2, pv_pad, eff_max2 if is_smart else 2048, is_smart)
	elif t == "carved":
		built = make_carved_mesh(o.get("v", []), raw_uv, s, o.get("paint_size"))
	else:
		if has_uv:
			built = PixelPainter.create_unwrapped_complex_mesh(t, s, raw_uv, o)
		elif bool(o.get("paint_unwrapped", false)):
			var base_pm := make_mesh(t, s)
			var eff_max_p := max_d if max_d > 0 else PixelPainter.calc_smart_canvas_max_dim(base_pm.get_aabb().size)
			built = PixelPainter.unwrap_mesh_charts(base_pm, eff_max_p if is_smart else 2048, is_smart).get("mesh")
		else:
			built = make_mesh(t, s)

	if built == null or built.get_surface_count() == 0:
		return {}
	if _paint_mesh_cache.size() >= 512:
		_paint_mesh_cache.clear()
	_paint_mesh_cache[mesh_key] = built
	return {"mesh": built, "mesh_key": mesh_key, "bake_scale": bake_scale}

static func _collect_single_painted_part(o: Dictionary, parent_xf: Transform3D, use_grid: bool, out_items: Array) -> bool:
	if o.has("lt") or bool(o.get("hid", false)):
		return false
	var t := str(o.get("type", "block"))
	if t == "spawn" or t == "light" or t == "drone" or t == "text" or t.begins_with("gate_") or t.begins_with("sig_") or t.begins_with("pattern_") or t.begins_with("oneway_") or t.begins_with("duel_"):
		return false
	var s := clamp_obj_scale(t, vec3(o.get("scale"), Vector3.ONE)) if TYPES.has(t) else vec3(o.get("scale"), Vector3.ONE)
	var minfo := _get_or_build_painted_mesh_for_batch(o, t, s)
	if minfo.is_empty():
		return false
	var mesh: Mesh = minfo["mesh"]
	var mat: Material = apply_painted_material_to_mesh(null, o, s, t, to_color(o.get("color")), false, use_grid, true, mesh)
	if mat == null:
		return false
	var obj_xf: Transform3D = parent_xf * _opt2_obj_xf(o)
	if not bool(minfo["bake_scale"]):
		obj_xf = obj_xf * Transform3D(Basis.from_scale(s), Vector3.ZERO)
	out_items.append({"mesh": mesh, "mesh_key": str(minfo["mesh_key"]), "mat": mat, "xf": obj_xf})
	return true

static func _collect_painted_instance(paint_groups: Dictionary, paint_bufs: Dictionary, o: Dictionary, parent_xf: Transform3D, use_grid: bool) -> bool:
	if o.has("lt") or bool(o.get("hid", false)):
		return false
	var t := str(o.get("type", "block"))
	if t == "spawn" or t == "light" or t == "drone" or t == "text" or t.begins_with("gate_") or t.begins_with("sig_") or t.begins_with("pattern_") or t.begins_with("oneway_") or t.begins_with("duel_"):
		return false
	var raw_ltid: String = lib_tex_of(o)
	var override_paint: bool = (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var has_own: bool = (not override_paint) and has_own_paint_data(o)
	var items: Array = []
	if has_own:
		if not _collect_single_painted_part(o, parent_xf, use_grid, items):
			return false
	elif t == "inst" and not override_paint:
		var pid := str(o.get("part", ""))
		if not PartLib.has_part(pid):
			return false
		var exp_objs: Array = PartLib.expand(pid)
		if exp_objs.is_empty() or not _parts_have_paint(exp_objs):
			return false
		var isc := clamp_obj_scale("inst", vec3(o.get("scale"), Vector3.ONE))
		var xf := parent_xf * _opt2_obj_xf(o) * Transform3D(Basis.from_scale(isc), Vector3.ZERO)
		for sub_o in exp_objs:
			if not (sub_o is Dictionary) or not has_own_paint_data(sub_o as Dictionary):
				return false
			if not _collect_single_painted_part(sub_o as Dictionary, xf, use_grid, items):
				return false
	elif t == "baked" and not override_paint:
		var parts: Array = o.get("parts", [])
		if parts.is_empty() or not _parts_have_paint(parts):
			return false
		var bsc := vec3(o.get("scale"), Vector3.ONE)
		var bxf := parent_xf * _opt2_obj_xf(o) * Transform3D(Basis.from_scale(bsc), Vector3.ZERO)
		for part in parts:
			if not (part is Dictionary) or not has_own_paint_data(part as Dictionary):
				return false
			if not _collect_single_painted_part(part as Dictionary, bxf, use_grid, items):
				return false
	else:
		return false

	for it in items:
		var xf_i: Transform3D = it["xf"]
		var p: Vector3 = xf_i.origin
		var b: Basis = xf_i.basis
		var ck := Vector3i(floori(p.x / PAINT_BATCH_CHUNK), floori(p.y / PAINT_BATCH_CHUNK), floori(p.z / PAINT_BATCH_CHUNK))
		var mat_i: Material = it["mat"]
		var gkey := "%d|%d|%d|%s|%d" % [ck.x, ck.y, ck.z, str(it["mesh_key"]), mat_i.get_instance_id()]
		if not paint_groups.has(gkey):
			paint_groups[gkey] = [it["mesh"], mat_i]
			paint_bufs[gkey] = PackedFloat32Array()
		var pbuf: PackedFloat32Array = paint_bufs[gkey]
		pbuf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z]))
		paint_bufs[gkey] = pbuf
	return true

static func _emit_painted_multimeshes(host: Node, paint_groups: Dictionary, paint_bufs: Dictionary) -> void:
	if paint_groups.is_empty():
		return
	for gkey in paint_groups:
		var pg: Array = paint_groups[gkey]
		var mesh: Mesh = pg[0]
		var mat: Material = pg[1]
		var buf: PackedFloat32Array = paint_bufs.get(gkey, PackedFloat32Array())
		if buf.is_empty() or mesh == null or mat == null:
			continue
		var cnt: int = int(buf.size() / 12)
		if cnt == 1:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.transform = Transform3D(
				Basis(Vector3(buf[0], buf[4], buf[8]), Vector3(buf[1], buf[5], buf[9]), Vector3(buf[2], buf[6], buf[10])),
				Vector3(buf[3], buf[7], buf[11])
			)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			host.add_child(mi)
		else:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = false
			mm.mesh = mesh
			mm.instance_count = cnt
			mm.buffer = buf
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			host.add_child(mmi)

static func _fast_build(host: Node3D, objs: Array, rest: Array, small_map: bool = false) -> void:
	var groups := {}
	var bufs := {}
	var ltex_groups := {}
	var ltex_bufs := {}
	var paint_groups := {}
	var paint_bufs := {}
	var use_grid_fast: bool = objs.size() <= OPT_GRID_OFF_COUNT
	var bodies := {}
	var shapes := {}
	var tgroups := {}
	var tshapes := {}
	var igroups := {}
	var ishapes := {}
	var rids: Array = []
	var space: RID = host.get_world_3d().space
	var d2r := PI / 180.0
	for src in objs:
		if not (src is Dictionary):
			continue
		var o: Dictionary = src
		var t := str(o.get("type", "block"))
		if t == "spawn":
			continue
		var gv := float(o.get("glow", 0.0))
		if t == "inst":
			var iid0 := str(o.get("part", ""))
			if not PartLib.has_part(iid0):
				continue
			var raw_ltid0 := lib_tex_of(o)
			var ovr_p0 := (raw_ltid0 != "") and bool(o.get("tex_override_paint", false))
			var has_own_p0 := (not ovr_p0) and has_own_paint_data(o)
			var parts_p0 := (not has_own_p0) and (not ovr_p0) and _parts_have_paint(PartLib.expand(iid0))
			if not has_own_p0 and not parts_p0 and raw_ltid0 != "":
				rest.append(o)
				continue
			var ip := vec3(o.get("pos"), Vector3.ZERO)
			var irot = o.get("rot")
			var ire: Vector3 = vec3(irot, Vector3.ZERO) if irot is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
			var irb := Basis.from_euler(ire * d2r)
			var isc := vec3(o.get("scale"), Vector3.ONE).clamp(Vector3(0.005, 0.005, 0.005), Vector3(1000.0, 1000.0, 1000.0))
			var ib := irb * Basis.from_scale(isc)
			var ick := Vector3i(floori(ip.x / FAST_CHUNK), floori(ip.y / FAST_CHUNK), floori(ip.z / FAST_CHUNK))
			if has_own_p0 or parts_p0:
				if not _collect_painted_instance(paint_groups, paint_bufs, o, Transform3D.IDENTITY, use_grid_fast):
					rest.append(o)
					continue
				if opt2_wants_coll(o):
					if not bodies.has(ick):
						var inb_p := PhysicsServer3D.body_create()
						PhysicsServer3D.body_set_mode(inb_p, PhysicsServer3D.BODY_MODE_STATIC)
						PhysicsServer3D.body_set_space(inb_p, space)
						PhysicsServer3D.body_set_collision_layer(inb_p, 1)
						PhysicsServer3D.body_set_collision_mask(inb_p, 0)
						bodies[ick] = inb_p
						rids.append(inb_p)
					if not ishapes.has(iid0):
						ishapes[iid0] = PartLib.shapes_for(iid0)
					for ish_p in (ishapes[iid0] as Array):
						var ishd_p: Dictionary = ish_p
						PhysicsServer3D.body_add_shape(bodies[ick], (ishd_p["shape"] as Shape3D).get_rid(), Transform3D(ib, ip) * (ishd_p["xf"] as Transform3D))
				continue
			var inst_glass := is_glass_of(o)
			var icol := glass_color_of(o) if (o.has("color") or inst_glass) else Color.WHITE
			var ial0 := 1 if (inst_glass or icol.a < 0.999) else 0
			if not bodies.has(ick):
				var inb := PhysicsServer3D.body_create()
				PhysicsServer3D.body_set_mode(inb, PhysicsServer3D.BODY_MODE_STATIC)
				PhysicsServer3D.body_set_space(inb, space)
				PhysicsServer3D.body_set_collision_layer(inb, 1)
				PhysicsServer3D.body_set_collision_mask(inb, 0)
				bodies[ick] = inb
				rids.append(inb)
			var ikey := "%s|%d|%d|%d|%d" % [iid0, ick.x, ick.y, ick.z, ial0]
			if not igroups.has(ikey):
				igroups[ikey] = {"id": iid0, "al": ial0, "buf": PackedFloat32Array()}
			var ibf: PackedFloat32Array = (igroups[ikey] as Dictionary)["buf"]
			ibf.append_array(PackedFloat32Array([ib.x.x, ib.y.x, ib.z.x, ip.x, ib.x.y, ib.y.y, ib.z.y, ip.y, ib.x.z, ib.y.z, ib.z.z, ip.z, icol.r, icol.g, icol.b, icol.a]))
			(igroups[ikey] as Dictionary)["buf"] = ibf
			if not ishapes.has(iid0):
				ishapes[iid0] = PartLib.shapes_for(iid0)
			for ish in (ishapes[iid0] as Array):
				var ishd: Dictionary = ish
				PhysicsServer3D.body_add_shape(bodies[ick], (ishd["shape"] as Shape3D).get_rid(), Transform3D(ib, ip) * (ishd["xf"] as Transform3D))
			continue
		if t == "baked":
			var raw_ltid_b := lib_tex_of(o)
			var ovr_pb := (raw_ltid_b != "") and bool(o.get("tex_override_paint", false))
			var has_own_pb := (not ovr_pb) and has_own_paint_data(o)
			var parts_pb := (not has_own_pb) and (not ovr_pb) and _parts_have_paint(o.get("parts", []))
			if (has_own_pb or parts_pb) and _collect_painted_instance(paint_groups, paint_bufs, o, Transform3D.IDENTITY, use_grid_fast):
				if opt2_wants_coll(o):
					var bp := vec3(o.get("pos"), Vector3.ZERO)
					var bck := Vector3i(floori(bp.x / FAST_CHUNK), floori(bp.y / FAST_CHUNK), floori(bp.z / FAST_CHUNK))
					if not bodies.has(bck):
						var bnb := PhysicsServer3D.body_create()
						PhysicsServer3D.body_set_mode(bnb, PhysicsServer3D.BODY_MODE_STATIC)
						PhysicsServer3D.body_set_space(bnb, space)
						PhysicsServer3D.body_set_collision_layer(bnb, 1)
						PhysicsServer3D.body_set_collision_mask(bnb, 0)
						bodies[bck] = bnb
						rids.append(bnb)
					var boxf := _opt2_obj_xf(o)
					for bsh in opt2_shapes_for(o):
						var bshd: Dictionary = bsh
						PhysicsServer3D.body_add_shape(bodies[bck], (bshd["shape"] as Shape3D).get_rid(), boxf * (bshd["xf"] as Transform3D))
				continue
			rest.append(o)
			continue
		var raw_ltid_p := lib_tex_of(o)
		var ovr_pp := (raw_ltid_p != "") and bool(o.get("tex_override_paint", false))
		var has_own_pp := (not ovr_pp) and has_own_paint_data(o)
		if t == "light" or t == "drone" or t == "carved" or (t == "pipe" and o.has("pipe_wall")) or o.has("lt"):
			rest.append(o)
			continue
		if has_own_pp:
			if t == "text" or not TYPES.has(t) or not _collect_painted_instance(paint_groups, paint_bufs, o, Transform3D.IDENTITY, use_grid_fast):
				rest.append(o)
				continue
			var ps_p := clamp_obj_scale(t, vec3(o.get("scale"), Vector3.ONE))
			if opt2_wants_coll(o) and not (_tiny_skip and maxf(ps_p.x, maxf(ps_p.y, ps_p.z)) < TINY_COLLIDE):
				var pp_pos := vec3(o.get("pos"), Vector3.ZERO)
				var pck := Vector3i(floori(pp_pos.x / FAST_CHUNK), floori(pp_pos.y / FAST_CHUNK), floori(pp_pos.z / FAST_CHUNK))
				if not bodies.has(pck):
					var pnb := PhysicsServer3D.body_create()
					PhysicsServer3D.body_set_mode(pnb, PhysicsServer3D.BODY_MODE_STATIC)
					PhysicsServer3D.body_set_space(pnb, space)
					PhysicsServer3D.body_set_collision_layer(pnb, 1)
					PhysicsServer3D.body_set_collision_mask(pnb, 0)
					bodies[pck] = pnb
					rids.append(pnb)
				var prb := Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * d2r)
				var psh := _fast_shape(t, ps_p, shapes)
				var psh_off := _fast_shape_offset(t, ps_p, psh)
				PhysicsServer3D.body_add_shape(bodies[pck], psh.get_rid(), Transform3D(prb, pp_pos + prb * psh_off))
			continue
		var is_glass := is_glass_of(o)
		var has_lib_tex: bool = (not is_glass) and (lib_tex_of(o) != "")
		if small_map and not has_lib_tex and not is_glass and _opt_has_tex(o):
			rest.append(o)
			continue
		if t == "text" and (gv > 0.0 or has_lib_tex or not OPT_TEXT_FAST):
			rest.append(o)
			continue
		if t != "text" and gv > 0.0 and not has_lib_tex and not OPT_GLOW_FAST:
			rest.append(o)
			continue
		if t != "text" and not TYPES.has(t):
			t = "block"
		var s := clamp_obj_scale(t, vec3(o.get("scale"), Vector3.ONE))
		var k := s
		var p := vec3(o.get("pos"), Vector3.ZERO)
		var rb := Basis.from_euler(vec3(o.get("rot"), Vector3.ZERO) * d2r)
		var b := rb * Basis.from_scale(k)
		var col := glass_color_of(o)
		var al := 1 if (is_glass or col.a < 0.999) else 0
		var ck := Vector3i(floori(p.x / FAST_CHUNK), floori(p.y / FAST_CHUNK), floori(p.z / FAST_CHUNK))
		if not bodies.has(ck):
			var nb := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(nb, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_space(nb, space)
			PhysicsServer3D.body_set_collision_layer(nb, 1)
			PhysicsServer3D.body_set_collision_mask(nb, 0)
			bodies[ck] = nb
			rids.append(nb)
		if has_lib_tex:
			if _collect_ltex_instance(ltex_groups, ltex_bufs, t, ck, o, b, p):
				if not (_tiny_skip and maxf(s.x, maxf(s.y, s.z)) < TINY_COLLIDE):
					var lsh := _fast_shape(t, s, shapes)
					var lsh_off := _fast_shape_offset(t, s, lsh)
					PhysicsServer3D.body_add_shape(bodies[ck], lsh.get_rid(), Transform3D(rb, p + rb * lsh_off))
				continue
			rest.append(o)
			continue
		if t == "text":
			var tm: Mesh = make_text_mesh(o)
			var tk := "%d|%d|%d|%s|%d" % [ck.x, ck.y, ck.z, col.to_html(true), al]
			if not tgroups.has(tk):
				var nst := SurfaceTool.new()
				nst.begin(Mesh.PRIMITIVE_TRIANGLES)
				tgroups[tk] = [nst, col, al]
			var tst0: SurfaceTool = tgroups[tk][0]
			if tm.get_surface_count() > 0:
				tst0.append_from(tm, 0, Transform3D(rb, p))
			if _tiny_skip and maxf(s.x, maxf(s.y, s.z)) < TINY_COLLIDE:
				continue
			var ab: AABB = tm.get_aabb()
			var bsz: Vector3 = ab.size.max(Vector3(0.02, 0.02, 0.02))
			var bk := "%.3f|%.3f|%.3f" % [bsz.x, bsz.y, bsz.z]
			if not tshapes.has(bk):
				var nbx := BoxShape3D.new()
				nbx.size = bsz
				tshapes[bk] = nbx
			var bsh: BoxShape3D = tshapes[bk]
			PhysicsServer3D.body_add_shape(bodies[ck], bsh.get_rid(), Transform3D(rb, p) * Transform3D(Basis.IDENTITY, ab.get_center()))
			continue
		var gl := 0
		if gv > 0.0:
			gl = clampi(roundi(gv), 1, 100)
		var gk := Vector4i(ck.x, ck.y, ck.z, TYPES.find(t) * 2 + al + gl * 100)
		if not groups.has(gk):
			groups[gk] = [t, al, gl]
			bufs[gk] = PackedFloat32Array()
		var buf: PackedFloat32Array = bufs[gk]
		buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z, col.r, col.g, col.b, col.a]))
		if _tiny_skip and maxf(s.x, maxf(s.y, s.z)) < TINY_COLLIDE:
			continue
		var sh := _fast_shape(t, s, shapes)
		var sh_off := _fast_shape_offset(t, s, sh)
		PhysicsServer3D.body_add_shape(bodies[ck], sh.get_rid(), Transform3D(rb, p + rb * sh_off))
	var mats := {}
	var meshes := {}
	for gk in groups:
		var g: Array = groups[gk]
		var gt := str(g[0])
		var ga: int = g[1]
		var gg: int = g[2]
		var buf2: PackedFloat32Array = bufs[gk]
		var mk: int = gg * 2 + ga
		if not mats.has(mk):
			if gg > 0:
				mats[mk] = _opt_glow_material(ga, gg)
			elif ga == 1:
				mats[mk] = get_glass_material(Color.WHITE, true, true)
			else:
				var mat := StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = true
				mat.roughness = 0.8
				if small_map:
					_opt_fast_shell(mat)
				mats[mk] = mat
		if not meshes.has(gt):
			meshes[gt] = _make_mesh_raw(gt, Vector3.ONE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[gt]
		mm.instance_count = buf2.size() >> 4
		mm.buffer = buf2
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats[mk]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		host.add_child(mmi)
	_emit_ltex_multimeshes(host, ltex_groups, ltex_bufs, meshes)
	_emit_painted_multimeshes(host, paint_groups, paint_bufs)
	for tk2 in tgroups:
		var tg: Array = tgroups[tk2]
		var tst: SurfaceTool = tg[0]
		var tmesh: ArrayMesh = tst.commit()
		if tmesh == null or tmesh.get_surface_count() == 0:
			continue
		var tmi := MeshInstance3D.new()
		tmi.mesh = tmesh
		tmi.material_override = _opt_text_material(tg[1], int(tg[2]))
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		host.add_child(tmi)
	host.set_meta("fast_shapes", shapes)
	host.set_meta("opt_text_shapes", tshapes)
	Opt2Prof.b("inst.build")
	var imats := {}
	for ik in igroups:
		var ig: Dictionary = igroups[ik]
		var ibuf: PackedFloat32Array = ig["buf"]
		if ibuf.is_empty():
			continue
		var ims: Dictionary = PartLib.meshes_for(str(ig["id"]))
		var pm_op: ArrayMesh = ims["opaque"]
		var pm_gl: ArrayMesh = ims["glass"]
		var ial: int = ig["al"]
		var emit_im := func(imesh: ArrayMesh, is_gl_surf: bool) -> void:
			if imesh == null or imesh.get_surface_count() == 0:
				return
			var eff_al: int = 1 if (is_gl_surf or ial == 1) else 0
			if not imats.has(eff_al):
				if eff_al == 1:
					imats[eff_al] = get_glass_material(Color.WHITE, true, true)
				else:
					var imat := StandardMaterial3D.new()
					imat.vertex_color_use_as_albedo = true
					imat.vertex_color_is_srgb = true
					imat.roughness = 0.8
					if small_map:
						_opt_fast_shell(imat)
					imats[eff_al] = imat
			var imm := MultiMesh.new()
			imm.transform_format = MultiMesh.TRANSFORM_3D
			imm.use_colors = true
			imm.mesh = imesh
			imm.instance_count = ibuf.size() >> 4
			imm.buffer = ibuf
			var immi := MultiMeshInstance3D.new()
			immi.multimesh = imm
			immi.material_override = imats[eff_al]
			immi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			immi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			host.add_child(immi)
		emit_im.call(pm_op, false)
		emit_im.call(pm_gl, true)
	host.set_meta("opt2_inst_shapes", ishapes)
	Opt2Prof.e("inst.build")
	host.tree_exiting.connect(func():
		for r in rids:
			PhysicsServer3D.free_rid(r)
	)

static func _opt_has_tex(o: Dictionary) -> bool:
	var tx = tex_of(o)
	if tx == null:
		return false
	if tx is String:
		return tx != ""
	if tx is int or tx is float:
		return tx > 0
	if tx is Dictionary or tx is Array:
		return not tx.is_empty()
	return true

static func _opt_fast_shell(_mat: Material) -> void:
	pass

static func _opt_count_lights(objs: Array) -> int:
	var n := 0
	for src in objs:
		if src is Dictionary:
			n += opt2_lamps_of(src as Dictionary)
	return n

static func _opt_glow_material(al: int, gl: int) -> ShaderMaterial:
	if not _opt_glow_shaders.has(al):
		var code := "shader_type spatial;\n"
		code += "uniform float glow = 1.0;\n"
		code += "vec3 opt_lin(vec3 c) {\n"
		code += "	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), vec3(1.0) - step(vec3(0.04045), c));\n"
		code += "}\n"
		code += "void fragment() {\n"
		code += "	vec3 c = opt_lin(COLOR.rgb);\n"
		code += "	ALBEDO = c;\n"
		code += "	ROUGHNESS = 0.8;\n"
		code += "	EMISSION = c * glow;\n"
		if al == 1:
			code += "	ALPHA = COLOR.a;\n"
		code += "}\n"
		var sh := Shader.new()
		sh.code = code
		_opt_glow_shaders[al] = sh
	var gkey := "g|%d|%d" % [al, gl]
	if _opt_mat_cache.has(gkey):
		return _opt_mat_cache[gkey]
	if _opt_mat_cache.size() > 512:
		_opt_mat_cache.clear()
	var m := ShaderMaterial.new()
	m.shader = _opt_glow_shaders[al]
	m.set_shader_parameter("glow", float(gl) * 0.16)
	_opt_mat_cache[gkey] = m
	return m

static func _opt_text_material(col: Color, al: int) -> StandardMaterial3D:
	var key := "t|%s|%d" % [col.to_html(true), al]
	if _opt_mat_cache.has(key):
		return _opt_mat_cache[key]
	if _opt_mat_cache.size() > 512:
		_opt_mat_cache.clear()
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.8
	if al == 1:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_opt_mat_cache[key] = m
	return m

static func _opt_marker_material(col: Color) -> StandardMaterial3D:
	var key := "m|%s" % col.to_html(false)
	if _opt_mat_cache.has(key):
		return _opt_mat_cache[key]
	if _opt_mat_cache.size() > 512:
		_opt_mat_cache.clear()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b)
	m.emission_enabled = true
	m.emission = Color(col.r, col.g, col.b)
	m.emission_energy_multiplier = 2.0
	_opt_mat_cache[key] = m
	return m

static func _opt_marker() -> Mesh:
	if _opt_marker_mesh == null:
		var sm := SphereMesh.new()
		sm.radius = 0.1
		sm.height = 0.2
		sm.radial_segments = 8
		sm.rings = 4
		_opt_marker_mesh = sm
	return _opt_marker_mesh

static func _opt_font(fp: String):
	if not _opt_font_cache.has(fp):
		_opt_font_cache[fp] = make_font(fp)
	return _opt_font_cache[fp]

static func build_all(host: Node, objs: Array, skip_lights: bool = false, preview_only: bool = false) -> void:
	Opt2Prof.b("build.all")
	var prev_preview := _preview_only_mode
	_preview_only_mode = preview_only
	_tiny_skip = true
	opt_set_scene_count(objs.size())
	opt_lamps_reset()
	_opt_lamp_cap = true
	_opt_lamp_n = 0
	_build_all_legacy(host, objs, skip_lights, preview_only)
	_opt_lamp_cap = false
	_tiny_skip = false
	_preview_only_mode = prev_preview
	Opt2Prof.e("build.all")

## Пошаговая сборка геометрии и физики карты с бюджетом ~8 мс на кадр для плавной анимации загрузки.
static func build_all_async(host: Node, objs: Array, tree: SceneTree, _skip_lights: bool = false, preview_only: bool = false, progress_cb: Callable = Callable(), slice_budget_usec: int = 8000) -> bool:
	if host == null or not is_instance_valid(host) or tree == null:
		return false
	Opt2Prof.b("build.all")
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var prev_preview: bool = _preview_only_mode
	_preview_only_mode = preview_only
	_tiny_skip = true
	var total: int = objs.size()
	opt_set_scene_count(total)
	opt_lamps_reset()
	_opt_lamp_cap = true
	_opt_lamp_n = 0

	var op := {}
	var tr := {}
	var inst_mats := {}
	var col_chunks := {}
	var ltex_batches: Array = [{}, {}]
	var paint_batches: Array = [{}, {}]
	var use_grid: bool = total <= OPT_GRID_OFF_COUNT
	var slice_start_usec: int = Time.get_ticks_usec()

	Opt2Prof.b("build.items")
	for i in range(total):
		var obj_v = objs[i]
		if obj_v is Dictionary:
			var od_i: Dictionary = obj_v
			var ot_i: String = str(od_i.get("type", "block"))
			var is_big_baked: bool = ot_i == "baked" and float(od_i.get("glow", 0.0)) <= 0.0 and not is_glass_of(od_i) and not has_own_paint_data(od_i) and lib_tex_of(od_i) == "" and (od_i.get("parts", []) as Array).size() > 60 and not _parts_have_paint(od_i.get("parts", []))
			if is_big_baked:
				var cp_b := vec3(od_i.get("pos"), Vector3.ZERO)
				var oxf_b := _opt2_obj_xf(od_i)
				var xf_b := oxf_b * Transform3D(Basis.from_scale(vec3(od_i.get("scale"), Vector3.ONE)), Vector3.ZERO)
				var stack_b: Array = []
				var top_parts: Array = od_i.get("parts", [])
				for pi in range(top_parts.size() - 1, -1, -1):
					var tp = top_parts[pi]
					if tp is Dictionary:
						stack_b.append([tp, xf_b, false])
				var part_step: int = 0
				while not stack_b.is_empty():
					var item_b: Array = stack_b.pop_back()
					var pd_b: Dictionary = item_b[0]
					var cur_xf_b: Transform3D = item_b[1]
					var fg_b: bool = bool(item_b[2]) or is_glass_of(pd_b)
					var pt_b: String = str(pd_b.get("type", "block"))
					if pt_b == "baked":
						var sub_xf_b := cur_xf_b * Transform3D(Basis.from_euler(vec3(pd_b.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(pd_b.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(pd_b.get("scale"), Vector3.ONE)), Vector3.ZERO)
						var sub_parts: Array = pd_b.get("parts", [])
						for si in range(sub_parts.size() - 1, -1, -1):
							if sub_parts[si] is Dictionary:
								stack_b.append([sub_parts[si], sub_xf_b, fg_b])
					elif pt_b == "inst":
						var pid_b := str(pd_b.get("part", ""))
						if PartLib.has_part(pid_b):
							var sub_xf_inst := cur_xf_b * Transform3D(Basis.from_euler(vec3(pd_b.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(pd_b.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(pd_b.get("scale"), Vector3.ONE)), Vector3.ZERO)
							var exp_parts: Array = PartLib.expand(pid_b)
							for ei in range(exp_parts.size() - 1, -1, -1):
								if exp_parts[ei] is Dictionary:
									stack_b.append([exp_parts[ei], sub_xf_inst, fg_b])
					else:
						var leaf_b := pd_b
						if fg_b and not is_glass_of(pd_b):
							leaf_b = pd_b.duplicate()
							leaf_b["glass"] = true
						var pm_leaf: Dictionary = tr if fg_b else op
						_bake_one(_chunk_buf(pm_leaf, cp_b, tex_of(leaf_b)), leaf_b, cur_xf_b, true, true)
					part_step += 1
					if not is_headless and part_step >= 16 and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
						part_step = 0
						_preview_only_mode = prev_preview
						_opt_lamp_cap = false
						_tiny_skip = false
						if progress_cb.is_valid() and total > 0:
							progress_cb.call(0.55 * float(i + 1) / float(total), I18nScript.t("Building geometry (%d / %d)...") % [i + 1, total])
						await tree.process_frame
						if not is_instance_valid(host) or not host.is_inside_tree():
							Opt2Prof.e("build.items")
							Opt2Prof.e("build.all")
							return false
						_preview_only_mode = preview_only
						_opt_lamp_cap = true
						_tiny_skip = true
						slice_start_usec = Time.get_ticks_usec()
				if not preview_only and opt2_wants_coll(od_i):
					var bshs: Array = opt2_shapes_for(od_i)
					if not bshs.is_empty():
						var ck16_b := Vector3i(floori(cp_b.x / FAST_CHUNK), floori(cp_b.y / FAST_CHUNK), floori(cp_b.z / FAST_CHUNK))
						if not col_chunks.has(ck16_b):
							col_chunks[ck16_b] = [[], [], []]
						var ce_b: Array = col_chunks[ck16_b]
						for bsh in bshs:
							var bshd: Dictionary = bsh
							var wxf_b: Transform3D = oxf_b * (bshd["xf"] as Transform3D)
							if bshd["shape"] is BoxShape3D and _opt_is_axis_aligned(wxf_b.basis):
								var bsz_loc: Vector3 = (bshd["shape"] as BoxShape3D).size
								var bsz_w := Vector3(
									absf(wxf_b.basis.x.x) * bsz_loc.x + absf(wxf_b.basis.y.x) * bsz_loc.y + absf(wxf_b.basis.z.x) * bsz_loc.z,
									absf(wxf_b.basis.x.y) * bsz_loc.x + absf(wxf_b.basis.y.y) * bsz_loc.y + absf(wxf_b.basis.z.y) * bsz_loc.z,
									absf(wxf_b.basis.x.z) * bsz_loc.x + absf(wxf_b.basis.y.z) * bsz_loc.y + absf(wxf_b.basis.z.z) * bsz_loc.z
								)
								(ce_b[0] as Array).append("block")
								(ce_b[1] as Array).append(Transform3D(Basis.from_scale(bsz_w * 0.5), wxf_b.origin))
							else:
								(ce_b[2] as Array).append({"shape": bshd["shape"], "xf": wxf_b})
			else:
				_build_legacy_item(host, od_i, op, tr, inst_mats, col_chunks, use_grid, preview_only, ltex_batches, paint_batches)
		if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
			_preview_only_mode = prev_preview
			_opt_lamp_cap = false
			_tiny_skip = false
			if progress_cb.is_valid() and total > 0:
				progress_cb.call(0.55 * float(i + 1) / float(total), I18nScript.t("Building geometry (%d / %d)...") % [i + 1, total])
			await tree.process_frame
			if not is_instance_valid(host) or not host.is_inside_tree():
				Opt2Prof.e("build.items")
				Opt2Prof.e("build.all")
				return false
			_preview_only_mode = preview_only
			_opt_lamp_cap = true
			_tiny_skip = true
			slice_start_usec = Time.get_ticks_usec()
	Opt2Prof.e("build.items")

	if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
		_preview_only_mode = prev_preview
		_opt_lamp_cap = false
		_tiny_skip = false
		if progress_cb.is_valid():
			progress_cb.call(0.57, I18nScript.t("Building textures and paint..."))
		await tree.process_frame
		if not is_instance_valid(host) or not host.is_inside_tree():
			Opt2Prof.e("build.all")
			return false
		_preview_only_mode = preview_only
		_opt_lamp_cap = true
		_tiny_skip = true
		slice_start_usec = Time.get_ticks_usec()
	Opt2Prof.b("build.ltex")
	_emit_ltex_multimeshes(host, ltex_batches[0] as Dictionary, ltex_batches[1] as Dictionary)
	Opt2Prof.e("build.ltex")

	if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
		_preview_only_mode = prev_preview
		_opt_lamp_cap = false
		_tiny_skip = false
		if progress_cb.is_valid():
			progress_cb.call(0.61, I18nScript.t("Building textures and paint..."))
		await tree.process_frame
		if not is_instance_valid(host) or not host.is_inside_tree():
			Opt2Prof.e("build.all")
			return false
		_preview_only_mode = preview_only
		_opt_lamp_cap = true
		_tiny_skip = true
		slice_start_usec = Time.get_ticks_usec()
	Opt2Prof.b("build.paint")
	_emit_painted_multimeshes(host, paint_batches[0] as Dictionary, paint_batches[1] as Dictionary)
	Opt2Prof.e("build.paint")

	Opt2Prof.b("build.bake")
	var total_vis: int = op.size() + tr.size()
	var vis_done: int = 0
	for chunk_map in [op, tr]:
		for key in chunk_map:
			var res := _bake_finish(chunk_map[key], preview_only)
			if not res.is_empty():
				host.add_child(_bake_node(res, false, use_grid, (key as Vector4i).w))
			vis_done += 1
			if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
				_preview_only_mode = prev_preview
				_opt_lamp_cap = false
				_tiny_skip = false
				if progress_cb.is_valid() and total_vis > 0:
					progress_cb.call(0.62 + 0.22 * float(vis_done) / float(total_vis), I18nScript.t("Baking chunks (%d / %d)...") % [vis_done, total_vis])
				await tree.process_frame
				if not is_instance_valid(host) or not host.is_inside_tree():
					Opt2Prof.e("build.bake")
					Opt2Prof.e("build.all")
					return false
				_preview_only_mode = preview_only
				_opt_lamp_cap = true
				_tiny_skip = true
				slice_start_usec = Time.get_ticks_usec()
	Opt2Prof.e("build.bake")

	if not preview_only:
		Opt2Prof.b("build.coll")
		var total_col: int = col_chunks.size()
		var col_done: int = 0
		for ck16 in col_chunks:
			var ce2: Array = col_chunks[ck16]
			var cols16: Array = _opt_build_cols(ce2[0], ce2[1])
			cols16.append_array(ce2[2] as Array)
			if not cols16.is_empty():
				var sbody := StaticBody3D.new()
				for c16 in cols16:
					var ccs16 := CollisionShape3D.new()
					ccs16.shape = c16["shape"]
					ccs16.transform = c16["xf"]
					sbody.add_child(ccs16)
				host.add_child(sbody)
			col_done += 1
			if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
				_preview_only_mode = prev_preview
				_opt_lamp_cap = false
				_tiny_skip = false
				if progress_cb.is_valid() and total_col > 0:
					progress_cb.call(0.84 + 0.16 * float(col_done) / float(total_col), I18nScript.t("Building physics (%d / %d)...") % [col_done, total_col])
				await tree.process_frame
				if not is_instance_valid(host) or not host.is_inside_tree():
					Opt2Prof.e("build.coll")
					Opt2Prof.e("build.all")
					return false
				_preview_only_mode = preview_only
				_opt_lamp_cap = true
				_tiny_skip = true
				slice_start_usec = Time.get_ticks_usec()
		Opt2Prof.e("build.coll")

	_opt_lamp_cap = false
	_tiny_skip = false
	_preview_only_mode = prev_preview
	Opt2Prof.e("build.all")
	if progress_cb.is_valid():
		progress_cb.call(1.0, I18nScript.t("Geometry ready"))
	return true

static func _build_legacy_item(host: Node, src: Variant, op: Dictionary, tr: Dictionary, inst_mats: Dictionary, col_chunks: Dictionary, use_grid: bool, preview_only: bool, ltex_batches: Array = [], paint_batches: Array = []) -> void:
	if not (src is Dictionary):
		return
	var o: Dictionary = src
	var t := str(o.get("type", "block"))
	if t == "spawn" or t == "light":
		return
	if preview_only and (t == "drone" or t == "duel_spawn_1" or t == "duel_spawn_2" or t == "duel_zone_box"):
		return
	if t == "drone" or t == "text" or t == "gate_sq" or t == "gate_circle" or t.begins_with("sig_") or t.begins_with("pattern_") or t.begins_with("oneway_") or t.begins_with("duel_role_door_") or t == "duel_spawn_1" or t == "duel_spawn_2" or t == "duel_zone_box" or t == "freeze_spawn_blue" or t == "freeze_spawn_orange":
		host.add_child(build_object(o, not preview_only, false, use_grid, false))
		return
	var obj_is_glass: bool = is_glass_of(o)
	var raw_ltid: String = "" if obj_is_glass else lib_tex_of(o)
	var override_paint: bool = (not obj_is_glass) and (raw_ltid != "") and bool(o.get("tex_override_paint", false))
	var has_own_paint: bool = (not obj_is_glass) and (not override_paint) and has_own_paint_data(o)
	var has_paint_parts := false
	if not obj_is_glass and not has_own_paint and not override_paint:
		if t == "baked":
			has_paint_parts = _parts_have_paint(o.get("parts", []))
		elif t == "inst":
			has_paint_parts = _parts_have_paint(PartLib.expand(str(o.get("part", ""))))
	var has_lib_tex: bool = raw_ltid != ""
	var is_complex_ltex: bool = (not has_own_paint) and (not has_paint_parts) and has_lib_tex and (t == "baked" or t == "inst" or t == "carved" or (t == "pipe" and o.has("pipe_wall")))
	var is_special_vis: bool = float(o.get("glow", 0.0)) > 0.0 or has_own_paint or has_paint_parts or is_complex_ltex
	if is_special_vis:
		var paint_batched := false
		if paint_batches.size() >= 2 and (has_own_paint or has_paint_parts) and not o.has("lt") and not bool(o.get("hid", false)):
			paint_batched = _collect_painted_instance(paint_batches[0] as Dictionary, paint_batches[1] as Dictionary, o, Transform3D.IDENTITY, use_grid)
		if not paint_batched:
			host.add_child(build_object(o, false, false, use_grid, false))
	var cp := vec3(o.get("pos"), Vector3.ZERO)
	var is_buried: bool = false
	var ck16 := Vector3i(floori(cp.x / FAST_CHUNK), floori(cp.y / FAST_CHUNK), floori(cp.z / FAST_CHUNK))
	if t == "baked":
		var oxf := _opt2_obj_xf(o)
		var xf := oxf * Transform3D(Basis.from_scale(vec3(o.get("scale"), Vector3.ONE)), Vector3.ZERO)
		if not is_special_vis:
			for part in o.get("parts", []):
				if part is Dictionary:
					var pd: Dictionary = part
					var part_glass := obj_is_glass or is_glass_of(pd)
					var leaf_pd := pd
					if obj_is_glass and not is_glass_of(pd):
						leaf_pd = pd.duplicate()
						leaf_pd["glass"] = true
					var pm: Dictionary = tr if part_glass else op
					_bake_one(_chunk_buf(pm, cp, tex_of(leaf_pd)), leaf_pd, xf, true, true)
		if not preview_only and not is_buried and opt2_wants_coll(o):
			var bshs: Array = opt2_shapes_for(o)
			if not bshs.is_empty():
				if not col_chunks.has(ck16):
					col_chunks[ck16] = [[], [], []]
				var ce_b: Array = col_chunks[ck16]
				for bsh in bshs:
					var bshd: Dictionary = bsh
					var wxf: Transform3D = oxf * (bshd["xf"] as Transform3D)
					if bshd["shape"] is BoxShape3D and _opt_is_axis_aligned(wxf.basis):
						var bsz_loc: Vector3 = (bshd["shape"] as BoxShape3D).size
						var bsz_w: Vector3 = Vector3(
							absf(wxf.basis.x.x) * bsz_loc.x + absf(wxf.basis.y.x) * bsz_loc.y + absf(wxf.basis.z.x) * bsz_loc.z,
							absf(wxf.basis.x.y) * bsz_loc.x + absf(wxf.basis.y.y) * bsz_loc.y + absf(wxf.basis.z.y) * bsz_loc.z,
							absf(wxf.basis.x.z) * bsz_loc.x + absf(wxf.basis.y.z) * bsz_loc.y + absf(wxf.basis.z.z) * bsz_loc.z
						)
						(ce_b[0] as Array).append("block")
						(ce_b[1] as Array).append(Transform3D(Basis.from_scale(bsz_w * 0.5), wxf.origin))
					else:
						(ce_b[2] as Array).append({"shape": bshd["shape"], "xf": wxf})
	elif t == "inst":
		var pid := str(o.get("part", ""))
		if PartLib.has_part(pid):
			var isc := clamp_obj_scale("inst", vec3(o.get("scale"), Vector3.ONE))
			var xf := _opt2_obj_xf(o) * Transform3D(Basis.from_scale(isc), Vector3.ZERO)
			if not is_special_vis:
				var pms: Dictionary = PartLib.meshes_for(pid)
				var pm_op: ArrayMesh = pms["opaque"]
				var pm_gl: ArrayMesh = pms["glass"]
				var has_pm_op: bool = pm_op != null and pm_op.get_surface_count() > 0
				var has_pm_gl: bool = pm_gl != null and pm_gl.get_surface_count() > 0
				if has_pm_op or has_pm_gl:
					var col: Color = glass_color_of(o) if (o.has("color") or obj_is_glass) else Color.WHITE
					if has_pm_op:
						var mi := MeshInstance3D.new()
						mi.mesh = pm_op
						mi.transform = xf
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
						if obj_is_glass or col.a < 0.999:
							mi.material_override = get_glass_material(col, true, true)
						else:
							var mat_key := "%s_%s" % [pid, col.to_html()]
							var imat: StandardMaterial3D = inst_mats.get(mat_key)
							if imat == null:
								imat = StandardMaterial3D.new()
								imat.vertex_color_use_as_albedo = true
								imat.vertex_color_is_srgb = true
								imat.roughness = 0.8
								imat.cull_mode = BaseMaterial3D.CULL_BACK
								imat.albedo_color = col
								if use_grid and pm_op.surface_get_array_len(0) <= 10000 and not imat.next_pass:
									var vsm := grid_material_vc(4)
									_fit_shell(vsm, pm_op.get_aabb())
									imat.next_pass = vsm
								inst_mats[mat_key] = imat
							mi.material_override = imat
						if opt_vis_enabled:
							var pm_bb := pm_op.get_aabb()
							var pm_max_d := maxf(pm_bb.size.x * isc.x, maxf(pm_bb.size.y * isc.y, pm_bb.size.z * isc.z))
							var vis_end := opt_vis_end(pm_max_d)
							if vis_end > 0.0:
								mi.visibility_range_end = vis_end
								mi.visibility_range_end_margin = OPT_VIS_MARGIN
						host.add_child(mi)
					if has_pm_gl:
						var gmi := MeshInstance3D.new()
						gmi.mesh = pm_gl
						gmi.transform = xf
						gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
						gmi.material_override = get_glass_material(col, true, true)
						if opt_vis_enabled:
							var gl_bb := pm_gl.get_aabb()
							var gl_max_d := maxf(gl_bb.size.x * isc.x, maxf(gl_bb.size.y * isc.y, gl_bb.size.z * isc.z))
							var gl_vis := opt_vis_end(gl_max_d)
							if gl_vis > 0.0:
								gmi.visibility_range_end = gl_vis
								gmi.visibility_range_end_margin = OPT_VIS_MARGIN
						host.add_child(gmi)
				else:
					for sub_o in PartLib.expand(pid):
						if sub_o is Dictionary:
							var sub_d: Dictionary = sub_o
							var pmd: Dictionary = tr if (obj_is_glass or is_glass_of(sub_d)) else op
							_bake_one(_chunk_buf(pmd, cp, tex_of(sub_d)), sub_d, xf, true, true)
			if not preview_only and not is_buried and opt2_wants_coll(o):
				var ishs: Array = PartLib.shapes_for(pid)
				if not ishs.is_empty():
					if not col_chunks.has(ck16):
						col_chunks[ck16] = [[], [], []]
					var ce_i: Array = col_chunks[ck16]
					for sh in ishs:
						var shd: Dictionary = sh
						var wxf_i: Transform3D = xf * (shd["xf"] as Transform3D)
						if shd["shape"] is BoxShape3D and _opt_is_axis_aligned(wxf_i.basis):
							var isz_loc: Vector3 = (shd["shape"] as BoxShape3D).size
							var isz_w: Vector3 = Vector3(
								absf(wxf_i.basis.x.x) * isz_loc.x + absf(wxf_i.basis.y.x) * isz_loc.y + absf(wxf_i.basis.z.x) * isz_loc.z,
								absf(wxf_i.basis.x.y) * isz_loc.x + absf(wxf_i.basis.y.y) * isz_loc.y + absf(wxf_i.basis.z.y) * isz_loc.z,
								absf(wxf_i.basis.x.z) * isz_loc.x + absf(wxf_i.basis.y.z) * isz_loc.y + absf(wxf_i.basis.z.z) * isz_loc.z
							)
							(ce_i[0] as Array).append("block")
							(ce_i[1] as Array).append(Transform3D(Basis.from_scale(isz_w * 0.5), wxf_i.origin))
						else:
							(ce_i[2] as Array).append({"shape": shd["shape"], "xf": wxf_i})
	else:
		if not is_special_vis:
			var pt_vis_t := t if TYPES.has(t) else "block"
			var ltex_ok: bool = false
			if has_lib_tex and ltex_batches.size() >= 2:
				var lps := clamp_obj_scale(pt_vis_t, vec3(o.get("scale"), Vector3.ONE))
				var lxf := _opt2_obj_xf(o) * Transform3D(Basis.from_scale(lps), Vector3.ZERO)
				ltex_ok = _collect_ltex_instance(ltex_batches[0] as Dictionary, ltex_batches[1] as Dictionary, pt_vis_t, ck16, o, lxf.basis, cp)
			if not ltex_ok:
				if has_lib_tex:
					host.add_child(build_object(o, false, false, use_grid, false))
				else:
					var om: Dictionary = tr if obj_is_glass else op
					_bake_one(_chunk_buf(om, cp, tex_of(o)), o, Transform3D.IDENTITY, false, true)
		if not preview_only and not is_buried and opt2_wants_coll(o):
			if not col_chunks.has(ck16):
				col_chunks[ck16] = [[], [], []]
			var ce: Array = col_chunks[ck16]
			if t == "carved":
				var cshs: Array = opt2_shapes_for(o)
				var oxf_c := _opt2_obj_xf(o)
				for csh in cshs:
					var cshd: Dictionary = csh
					var wxf_c: Transform3D = oxf_c * (cshd["xf"] as Transform3D)
					if cshd["shape"] is BoxShape3D and _opt_is_axis_aligned(wxf_c.basis):
						var csz_loc: Vector3 = (cshd["shape"] as BoxShape3D).size
						var csz_w: Vector3 = Vector3(
							absf(wxf_c.basis.x.x) * csz_loc.x + absf(wxf_c.basis.y.x) * csz_loc.y + absf(wxf_c.basis.z.x) * csz_loc.z,
							absf(wxf_c.basis.x.y) * csz_loc.x + absf(wxf_c.basis.y.y) * csz_loc.y + absf(wxf_c.basis.z.y) * csz_loc.z,
							absf(wxf_c.basis.x.z) * csz_loc.x + absf(wxf_c.basis.y.z) * csz_loc.y + absf(wxf_c.basis.z.z) * csz_loc.z
						)
						(ce[0] as Array).append("block")
						(ce[1] as Array).append(Transform3D(Basis.from_scale(csz_w * 0.5), wxf_c.origin))
					else:
						(ce[2] as Array).append({"shape": cshd["shape"], "xf": wxf_c})
			else:
				var pt_type := t if TYPES.has(t) else "block"
				var ps := clamp_obj_scale(pt_type, vec3(o.get("scale"), Vector3.ONE))
				if not (_tiny_skip and maxf(ps.x, maxf(ps.y, ps.z)) < TINY_COLLIDE):
					var ptr := _opt2_obj_xf(o) * Transform3D(Basis.from_scale(ps), Vector3.ZERO)
					(ce[0] as Array).append(pt_type)
					(ce[1] as Array).append(ptr)
				if _is_occlusion_culling_enabled(host) and (pt_type == "block" or pt_type == "wall" or pt_type == "slab") and to_color(o.get("color")).a >= 0.999 and not obj_is_glass:
					var ubox := _opt_unit_box(pt_type)
					var bsz := ubox.size * ps
					var f_area := maxf(bsz.x * bsz.y, maxf(bsz.x * bsz.z, bsz.y * bsz.z))
					if f_area >= 4.0 and minf(bsz.x, minf(bsz.y, bsz.z)) >= 0.08:
						var occ := OccluderInstance3D.new()
						var box_occ := BoxOccluder3D.new()
						box_occ.size = bsz
						occ.occluder = box_occ
						occ.transform = _opt2_obj_xf(o) * Transform3D(Basis.IDENTITY, ubox.get_center() * ps)
						host.add_child(occ)

static func _build_all_legacy(host: Node, objs: Array, _skip_lights: bool = false, preview_only: bool = false) -> void:
	var op := {}
	var tr := {}
	var inst_mats := {}
	var col_chunks := {}
	var ltex_batches: Array = [{}, {}]
	var paint_batches: Array = [{}, {}]
	var use_grid: bool = objs.size() <= OPT_GRID_OFF_COUNT
	for src in objs:
		_build_legacy_item(host, src, op, tr, inst_mats, col_chunks, use_grid, preview_only, ltex_batches, paint_batches)
	Opt2Prof.b("build.ltex")
	_emit_ltex_multimeshes(host, ltex_batches[0] as Dictionary, ltex_batches[1] as Dictionary)
	Opt2Prof.e("build.ltex")
	_emit_painted_multimeshes(host, paint_batches[0] as Dictionary, paint_batches[1] as Dictionary)
	for chunk_map in [op, tr]:
		for key in chunk_map:
			var res := _bake_finish(chunk_map[key], preview_only)
			if not res.is_empty():
				host.add_child(_bake_node(res, false, use_grid, (key as Vector4i).w))
	if not preview_only:
		for ck16 in col_chunks:
			var ce2: Array = col_chunks[ck16]
			var cols16: Array = _opt_build_cols(ce2[0], ce2[1])
			cols16.append_array(ce2[2] as Array)
			if not cols16.is_empty():
				var sbody := StaticBody3D.new()
				for c16 in cols16:
					var ccs16 := CollisionShape3D.new()
					ccs16.shape = c16["shape"]
					ccs16.transform = c16["xf"]
					sbody.add_child(ccs16)
				host.add_child(sbody)

## Пошаговая сборка только визуальной геометрии превью с бюджетом до 4 мс на кадр.
static func build_all_preview_async(host: Node, objs: Array, tree: SceneTree, abort_check: Callable = Callable(), progress_cb: Callable = Callable()) -> bool:
	if host == null or not is_instance_valid(host) or tree == null:
		return false
	var op := {}
	var tr := {}
	var inst_mats := {}
	var col_chunks := {}
	var ltex_batches: Array = [{}, {}]
	var paint_batches: Array = [{}, {}]
	var use_grid: bool = objs.size() <= OPT_GRID_OFF_COUNT
	var total := objs.size()

	_tiny_skip = true
	opt_set_scene_count(total)
	opt_lamps_reset()
	_opt_lamp_cap = true
	_opt_lamp_n = 0
	_preview_only_mode = true

	var slice_start_usec := Time.get_ticks_usec()
	for i in range(total):
		var obj_v = objs[i]
		if obj_v is Dictionary:
			var od_i: Dictionary = obj_v
			var ot_i: String = str(od_i.get("type", "block"))
			if ot_i == "baked" and float(od_i.get("glow", 0.0)) <= 0.0 and not is_glass_of(od_i) and not has_own_paint_data(od_i) and (od_i.get("parts", []) as Array).size() > 60 and not _parts_have_paint(od_i.get("parts", [])):
				var cp_b := vec3(od_i.get("pos"), Vector3.ZERO)
				var xf_b := _opt2_obj_xf(od_i) * Transform3D(Basis.from_scale(vec3(od_i.get("scale"), Vector3.ONE)), Vector3.ZERO)
				var stack_b: Array = []
				var top_parts: Array = od_i.get("parts", [])
				for pi in range(top_parts.size() - 1, -1, -1):
					var tp = top_parts[pi]
					if tp is Dictionary:
						stack_b.append([tp, xf_b, false])
				var part_step := 0
				while not stack_b.is_empty():
					var item_b: Array = stack_b.pop_back()
					var pd_b: Dictionary = item_b[0]
					var cur_xf_b: Transform3D = item_b[1]
					var fg_b: bool = bool(item_b[2]) or is_glass_of(pd_b)
					var pt_b: String = str(pd_b.get("type", "block"))
					if pt_b == "baked":
						var sub_xf_b := cur_xf_b * Transform3D(Basis.from_euler(vec3(pd_b.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(pd_b.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(pd_b.get("scale"), Vector3.ONE)), Vector3.ZERO)
						var sub_parts: Array = pd_b.get("parts", [])
						for si in range(sub_parts.size() - 1, -1, -1):
							if sub_parts[si] is Dictionary:
								stack_b.append([sub_parts[si], sub_xf_b, fg_b])
					elif pt_b == "inst":
						var pid_b := str(pd_b.get("part", ""))
						if PartLib.has_part(pid_b):
							var sub_xf_inst := cur_xf_b * Transform3D(Basis.from_euler(vec3(pd_b.get("rot"), Vector3.ZERO) * (PI / 180.0)), vec3(pd_b.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(vec3(pd_b.get("scale"), Vector3.ONE)), Vector3.ZERO)
							var exp_parts: Array = PartLib.expand(pid_b)
							for ei in range(exp_parts.size() - 1, -1, -1):
								if exp_parts[ei] is Dictionary:
									stack_b.append([exp_parts[ei], sub_xf_inst, fg_b])
					else:
						var leaf_b := pd_b
						if fg_b and not is_glass_of(pd_b):
							leaf_b = pd_b.duplicate()
							leaf_b["glass"] = true
						var pm_leaf: Dictionary = tr if fg_b else op
						_bake_one(_chunk_buf(pm_leaf, cp_b, tex_of(leaf_b)), leaf_b, cur_xf_b, true, true)
					part_step += 1
					if part_step >= 16 and Time.get_ticks_usec() - slice_start_usec >= 3800:
						part_step = 0
						_preview_only_mode = false
						_opt_lamp_cap = false
						_tiny_skip = false
						if progress_cb.is_valid() and total > 0:
							progress_cb.call(45.0 + 10.0 * float(i + 1) / float(total))
						await tree.process_frame
						if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host) or not host.is_inside_tree():
							return false
						_tiny_skip = true
						_opt_lamp_cap = true
						_preview_only_mode = true
						slice_start_usec = Time.get_ticks_usec()
			else:
				_build_legacy_item(host, od_i, op, tr, inst_mats, col_chunks, use_grid, true, ltex_batches, paint_batches)
		if Time.get_ticks_usec() - slice_start_usec >= 3800:
			_preview_only_mode = false
			_opt_lamp_cap = false
			_tiny_skip = false
			if progress_cb.is_valid() and total > 0:
				progress_cb.call(45.0 + 10.0 * float(i + 1) / float(total))
			await tree.process_frame
			if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host) or not host.is_inside_tree():
				return false
			_tiny_skip = true
			_opt_lamp_cap = true
			_preview_only_mode = true
			slice_start_usec = Time.get_ticks_usec()

	Opt2Prof.b("build.ltex")
	_emit_ltex_multimeshes(host, ltex_batches[0] as Dictionary, ltex_batches[1] as Dictionary)
	Opt2Prof.e("build.ltex")
	_emit_painted_multimeshes(host, paint_batches[0] as Dictionary, paint_batches[1] as Dictionary)
	for chunk_map in [op, tr]:
		for key in chunk_map:
			var res := _bake_finish(chunk_map[key], true)
			if not res.is_empty():
				host.add_child(_bake_node(res, false, use_grid, (key as Vector4i).w))
			if Time.get_ticks_usec() - slice_start_usec >= 3800:
				_preview_only_mode = false
				_opt_lamp_cap = false
				_tiny_skip = false
				await tree.process_frame
				if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host) or not host.is_inside_tree():
					return false
				_tiny_skip = true
				_opt_lamp_cap = true
				_preview_only_mode = true
				slice_start_usec = Time.get_ticks_usec()

	_preview_only_mode = false
	_opt_lamp_cap = false
	_tiny_skip = false
	return true

static func _opt_freezable(o: Dictionary, t: String, tex0) -> bool:
	return opt2_freeze_kind(o, t, tex0) != ""

static func opt2_freeze_kind(o: Dictionary, t: String, tex0) -> String:
	if has_own_paint_data(o) or bool(o.get("paint_unwrapped", false)):
		return ""
	if t == "spawn" or t == "light" or t == "drone" or t == "inst" or t == "gate_sq" or t == "gate_circle" or t.begins_with("sig_") or t.begins_with("pattern_") or t.begins_with("oneway_") or t.begins_with("duel_role_door_") or t == "duel_spawn_1" or t == "duel_spawn_2" or t == "duel_zone_box" or t == "freeze_spawn_blue" or t == "freeze_spawn_orange" or not TYPES.has(t):
		return ""
	if o.has("lt") or bool(o.get("hid", false)):
		return ""
	if t == "baked":
		if _parts_have_paint(o.get("parts", [])):
			return ""
		for pt in o.get("parts", []):
			if pt is Dictionary and _is_lamp(pt):
				return ""
		return "rid"
	if t == "carved" or t == "text" or (t == "pipe" and o.has("pipe_wall")):
		return "rid"
	if lib_tex_of(o) != "" and not is_glass_of(o):
		return "rid"
	if is_glass_of(o):
		if float(o.get("glow", 0.0)) > 0.0:
			return "rid"
		return "mm"
	var tx := str(tex_of(o))
	if tx != str(tex0) and tx != "" and tx != "0":
		return ""
	if float(o.get("glow", 0.0)) > 0.0:
		return "rid"
	return "mm"

static func _opt2_obj_xf(o: Dictionary) -> Transform3D:
	var rot = o.get("rot")
	var re: Vector3 = vec3(rot, Vector3.ZERO) if rot is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
	return Transform3D(Basis.from_euler(re * (PI / 180.0)), vec3(o.get("pos"), Vector3.ZERO))

static func _opt2_rid_walk(n: Node, parent_xf: Transform3D, out: Array) -> void:
	var xf := parent_xf
	if n is Node3D:
		xf = parent_xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.visible:
			out.append({"mesh": mi.mesh, "xf": xf, "mat": mi.material_override})
	for c in n.get_children():
		_opt2_rid_walk(c, xf, out)

static func _opt2_rid_parts(o: Dictionary, grid: bool) -> Array:
	var out: Array = []
	var n: Node3D = build_object(o, false, false, grid, false)
	if n != null:
		_opt2_rid_walk(n, Transform3D.IDENTITY, out)
		n.free()
	return out

static func opt2_rid_fill(chunk: Dictionary, o: Dictionary) -> bool:
	var parts: Array = _opt2_rid_parts(o, bool(chunk["grid"]))
	if parts.is_empty():
		return false
	for r in chunk["r_insts"]:
		RenderingServer.free_rid(r)
	var insts: Array = []
	var keep: Array = []
	var hx: Transform3D = chunk["hx"]
	for pt in parts:
		var mesh: Mesh = pt["mesh"]
		var inst: RID = RenderingServer.instance_create2(mesh.get_rid(), chunk["scen"])
		RenderingServer.instance_set_transform(inst, hx * (pt["xf"] as Transform3D))
		var mat: Material = pt["mat"]
		if mat != null:
			RenderingServer.instance_geometry_set_material_override(inst, mat.get_rid())
		keep.append(mesh)
		keep.append(mat)
		insts.append(inst)
	var bd: RID = chunk["body"]
	var nsh := 0
	if opt2_wants_coll(o):
		var shs: Array = opt2_shapes_for(o)
		if not shs.is_empty():
			if not bd.is_valid():
				bd = PhysicsServer3D.body_create()
				PhysicsServer3D.body_set_mode(bd, PhysicsServer3D.BODY_MODE_STATIC)
				PhysicsServer3D.body_set_space(bd, chunk["space"])
				PhysicsServer3D.body_set_collision_layer(bd, 1)
				PhysicsServer3D.body_set_collision_mask(bd, 0)
				(chunk["rids"] as Array).append(bd)
				chunk["body"] = bd
			else:
				PhysicsServer3D.body_clear_shapes(bd)
			var oxf := _opt2_obj_xf(o)
			for sd in shs:
				var sh: Shape3D = sd["shape"]
				PhysicsServer3D.body_add_shape(bd, sh.get_rid(), oxf * (sd["xf"] as Transform3D))
				keep.append(sh)
				nsh += 1
	if nsh == 0 and bd.is_valid():
		PhysicsServer3D.body_clear_shapes(bd)
	chunk["r_insts"] = insts
	chunk["keep"] = keep
	chunk["nsh"] = nsh
	chunk["sig"] = o.hash()
	return true

static func opt2_rid_add(res: Dictionary, host: Node3D, i: int, o: Dictionary, grid: bool) -> void:
	if not res.has("rid_chunks"):
		res["rid_chunks"] = []
		host.tree_exiting.connect(func():
			for c in res["rid_chunks"]:
				for r in c["r_insts"]:
					RenderingServer.free_rid(r)
				c["r_insts"] = []
		)
	var w3: World3D = host.get_world_3d()
	var chunk := {"rid": true, "body": RID(), "r_insts": [], "keep": [], "nsh": 0, "grid": grid, "rids": res["rids"], "scen": w3.scenario, "space": w3.space, "hx": host.global_transform, "sig": 0}
	if not opt2_rid_fill(chunk, o):
		return
	(res["rid_chunks"] as Array).append(chunk)
	var bd: RID = chunk["body"]
	if bd.is_valid():
		var lst: Array = []
		for si in range(int(chunk["nsh"])):
			lst.append(i)
		(res["by_shape"] as Dictionary)[bd] = lst
	(res["map"] as Dictionary)[i] = {"chunk": chunk, "shape_idx": 0, "kind": "rid"}

static func opt2_rid_refresh(chunk: Dictionary, o: Dictionary) -> bool:
	var t := str(o.get("type", "block"))
	if opt2_freeze_kind(o, t, tex_of({})) == "":
		return false
	if int(chunk.get("sig", 0)) != o.hash():
		if not opt2_rid_fill(chunk, o):
			return false
	opt_chunk_set_live(chunk, 0, true)
	return true

static func opt2_rid_free(chunk: Dictionary) -> void:
	for r in chunk.get("r_insts", []):
		RenderingServer.free_rid(r)
	chunk["r_insts"] = []
	var bd: RID = chunk.get("body", RID())
	if bd.is_valid():
		var lst = chunk.get("rids")
		if lst is Array:
			(lst as Array).erase(bd)
		PhysicsServer3D.free_rid(bd)
	chunk["body"] = RID()
	chunk["nsh"] = 0
	chunk["keep"] = []

static func opt2_rid_free_all(res: Dictionary) -> void:
	for c in res.get("rid_chunks", []):
		for r in c["r_insts"]:
			RenderingServer.free_rid(r)
		c["r_insts"] = []
	res["rid_chunks"] = []


static func opt_freeze_build(host: Node3D, objs: Array, skip_idx: Dictionary = {}) -> Dictionary:
	var res := {"map": {}, "bodies": {}, "by_shape": {}, "rids": [], "nodes": [], "shapes": {}}
	var fmap: Dictionary = res["map"]
	var bodies: Dictionary = res["bodies"]
	var by_shape: Dictionary = res["by_shape"]
	var rids: Array = res["rids"]
	var nodes: Array = res["nodes"]
	var shapes: Dictionary = res["shapes"]
	var groups := {}
	var bufs := {}
	var mms := {}
	var chunks := {}
	res["mms"] = mms
	var space: RID = host.get_world_3d().space
	var d2r := PI / 180.0
	var tex0 = tex_of({})
	var smin := Vector3(0.002, 0.002, 0.002)
	var smax := Vector3(1000.0, 1000.0, 1000.0)
	for i in range(objs.size()):
		if skip_idx.has(i):
			continue
		var src = objs[i]
		if not (src is Dictionary):
			continue
		var o: Dictionary = src
		var t := str(o.get("type", "block"))
		var fkind := opt2_freeze_kind(o, t, tex0)
		if fkind == "":
			continue
		if fkind == "rid":
			opt2_rid_add(res, host, i, o, objs.size() <= GRID_MAX_OBJECTS)
			continue
		if not TYPES.has(t):
			t = "block"
		var s: Vector3 = vec3(o.get("scale"), Vector3.ONE).clamp(smin, smax)
		var p: Vector3 = vec3(o.get("pos"), Vector3.ZERO)
		var rot = o.get("rot")
		var re: Vector3 = vec3(rot, Vector3.ZERO) if rot is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
		var rb := Basis.from_euler(re * d2r)
		var b := rb * Basis.from_scale(s)
		var is_glass := is_glass_of(o)
		var col := glass_color_of(o)
		var al := 1 if (is_glass or col.a < 0.999) else 0
		var ck := Vector3i(floori(p.x / OPT_FREEZE_CHUNK), floori(p.y / OPT_FREEZE_CHUNK), floori(p.z / OPT_FREEZE_CHUNK))
		var eff_s := maxf(s.x, maxf(s.y, s.z))
		var flod := 0 if eff_s < 0.35 else (1 if eff_s < 0.8 else 2)
		var gk := Vector4i(ck.x, ck.y, ck.z, (TYPES.find(t) * 2 + al) * 4 + flod)
		if not groups.has(gk):
			groups[gk] = [t, al, flod]
			bufs[gk] = PackedFloat32Array()
		var buf: PackedFloat32Array = bufs[gk]
		var inst_i: int = buf.size() >> 4
		buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z, col.r, col.g, col.b, col.a]))
		if not bodies.has(ck):
			var nb := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(nb, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_space(nb, space)
			PhysicsServer3D.body_set_collision_layer(nb, 1)
			PhysicsServer3D.body_set_collision_mask(nb, 0)
			bodies[ck] = nb
			rids.append(nb)
			by_shape[nb] = []
			chunks[ck] = {"body": nb, "inst": {}, "xf": {}, "mms": mms, "shapes": shapes, "ck": ck}
		var bd: RID = bodies[ck]
		var sh := _fast_shape(t, s, shapes)
		var sh_off := _fast_shape_offset(t, s, sh)
		PhysicsServer3D.body_add_shape(bd, sh.get_rid(), Transform3D(rb, p + rb * sh_off))
		var lst: Array = by_shape[bd]
		var ch: Dictionary = chunks[ck]
		(ch["inst"] as Dictionary)[lst.size()] = [gk, inst_i]
		(ch["xf"] as Dictionary)[lst.size()] = Transform3D(b, p)
		fmap[i] = {"chunk": ch, "shape_idx": lst.size()}
		lst.append(i)
	var mats := {}
	var meshes := {}
	for gk in groups:
		var g: Array = groups[gk]
		var gt := str(g[0])
		var ga: int = g[1]
		var glod: int = g[2]
		var buf2: PackedFloat32Array = bufs[gk]
		if not mats.has(ga):
			if ga == 1:
				mats[ga] = get_glass_material(Color.WHITE, true, true)
			else:
				var mat := StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = true
				mat.roughness = 0.8
				mat.cull_mode = BaseMaterial3D.CULL_BACK
				mats[ga] = mat
		var mkey := "%s|%d" % [gt, glod]
		if not meshes.has(mkey):
			var tri_l: Array = _unit_tris(gt, glod)
			var am_l := ArrayMesh.new()
			var arr_l: Array = []
			arr_l.resize(Mesh.ARRAY_MAX)
			arr_l[Mesh.ARRAY_VERTEX] = tri_l[0]
			arr_l[Mesh.ARRAY_NORMAL] = tri_l[1]
			am_l.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_l, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			meshes[mkey] = am_l
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[mkey]
		mm.instance_count = buf2.size() >> 4
		mm.buffer = buf2
		mms[gk] = mm
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats[ga]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if glod == 0:
			mmi.visibility_range_end = 55.0
			mmi.visibility_range_end_margin = OPT_VIS_MARGIN
		elif glod == 1:
			mmi.visibility_range_end = 95.0
			mmi.visibility_range_end_margin = OPT_VIS_MARGIN
		host.add_child(mmi)
		nodes.append(mmi)
	host.set_meta("opt_freeze_shapes", shapes)
	host.tree_exiting.connect(func():
		for r in res["rids"]:
			PhysicsServer3D.free_rid(r)
	)
	return res

## Пошаговая заморозка объектов редактора с бюджетом ~8 мс на кадр.
static func opt_freeze_build_async(host: Node3D, objs: Array, tree: SceneTree, skip_idx: Dictionary = {}, progress_cb: Callable = Callable(), slice_budget_usec: int = 8000) -> Dictionary:
	if host == null or not is_instance_valid(host) or tree == null:
		return {}
	var res := {"map": {}, "bodies": {}, "by_shape": {}, "rids": [], "nodes": [], "shapes": {}}
	var fmap: Dictionary = res["map"]
	var bodies: Dictionary = res["bodies"]
	var by_shape: Dictionary = res["by_shape"]
	var rids: Array = res["rids"]
	var nodes: Array = res["nodes"]
	var shapes: Dictionary = res["shapes"]
	var groups := {}
	var bufs := {}
	var mms := {}
	var chunks := {}
	res["mms"] = mms
	var space: RID = host.get_world_3d().space
	var d2r := PI / 180.0
	var tex0 = tex_of({})
	var smin := Vector3(0.002, 0.002, 0.002)
	var smax := Vector3(1000.0, 1000.0, 1000.0)
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var slice_start_usec: int = Time.get_ticks_usec()
	var total_objs: int = objs.size()
	for i in range(total_objs):
		if skip_idx.has(i):
			continue
		var src = objs[i]
		if not (src is Dictionary):
			continue
		var o: Dictionary = src
		var t := str(o.get("type", "block"))
		var fkind := opt2_freeze_kind(o, t, tex0)
		if fkind == "":
			continue
		if fkind == "rid":
			opt2_rid_add(res, host, i, o, total_objs <= GRID_MAX_OBJECTS)
		else:
			if not TYPES.has(t):
				t = "block"
			var s: Vector3 = vec3(o.get("scale"), Vector3.ONE).clamp(smin, smax)
			var p: Vector3 = vec3(o.get("pos"), Vector3.ZERO)
			var rot = o.get("rot")
			var re: Vector3 = vec3(rot, Vector3.ZERO) if rot is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
			var rb := Basis.from_euler(re * d2r)
			var b := rb * Basis.from_scale(s)
			var is_glass := is_glass_of(o)
			var col := glass_color_of(o)
			var al := 1 if (is_glass or col.a < 0.999) else 0
			var ck := Vector3i(floori(p.x / OPT_FREEZE_CHUNK), floori(p.y / OPT_FREEZE_CHUNK), floori(p.z / OPT_FREEZE_CHUNK))
			var eff_s := maxf(s.x, maxf(s.y, s.z))
			var flod := 0 if eff_s < 0.35 else (1 if eff_s < 0.8 else 2)
			var gk := Vector4i(ck.x, ck.y, ck.z, (TYPES.find(t) * 2 + al) * 4 + flod)
			if not groups.has(gk):
				groups[gk] = [t, al, flod]
				bufs[gk] = PackedFloat32Array()
			var buf: PackedFloat32Array = bufs[gk]
			var inst_i: int = buf.size() >> 4
			buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z, col.r, col.g, col.b, col.a]))
			if not bodies.has(ck):
				var nb := PhysicsServer3D.body_create()
				PhysicsServer3D.body_set_mode(nb, PhysicsServer3D.BODY_MODE_STATIC)
				PhysicsServer3D.body_set_space(nb, space)
				PhysicsServer3D.body_set_collision_layer(nb, 1)
				PhysicsServer3D.body_set_collision_mask(nb, 0)
				bodies[ck] = nb
				rids.append(nb)
				by_shape[nb] = []
				chunks[ck] = {"body": nb, "inst": {}, "xf": {}, "mms": mms, "shapes": shapes, "ck": ck}
			var bd: RID = bodies[ck]
			var sh := _fast_shape(t, s, shapes)
			var sh_off := _fast_shape_offset(t, s, sh)
			PhysicsServer3D.body_add_shape(bd, sh.get_rid(), Transform3D(rb, p + rb * sh_off))
			var lst: Array = by_shape[bd]
			var ch: Dictionary = chunks[ck]
			(ch["inst"] as Dictionary)[lst.size()] = [gk, inst_i]
			(ch["xf"] as Dictionary)[lst.size()] = Transform3D(b, p)
			fmap[i] = {"chunk": ch, "shape_idx": lst.size()}
			lst.append(i)
		if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
			if progress_cb.is_valid() and total_objs > 0:
				progress_cb.call(0.75 * float(i + 1) / float(total_objs))
			await tree.process_frame
			if not is_instance_valid(host) or not host.is_inside_tree():
				for r_ab in rids:
					if (r_ab as RID).is_valid():
						PhysicsServer3D.free_rid(r_ab as RID)
				for mn_ab in nodes:
					if is_instance_valid(mn_ab):
						(mn_ab as Node).queue_free()
				return {}
			slice_start_usec = Time.get_ticks_usec()

	var mats := {}
	var meshes := {}
	var total_groups: int = groups.size()
	var g_done: int = 0
	for gk in groups:
		var g: Array = groups[gk]
		var gt := str(g[0])
		var ga: int = g[1]
		var glod: int = g[2]
		var buf2: PackedFloat32Array = bufs[gk]
		if not mats.has(ga):
			if ga == 1:
				mats[ga] = get_glass_material(Color.WHITE, true, true)
			else:
				var mat := StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = true
				mat.roughness = 0.8
				mat.cull_mode = BaseMaterial3D.CULL_BACK
				mats[ga] = mat
		var mkey := "%s|%d" % [gt, glod]
		if not meshes.has(mkey):
			var tri_l: Array = _unit_tris(gt, glod)
			var am_l := ArrayMesh.new()
			var arr_l: Array = []
			arr_l.resize(Mesh.ARRAY_MAX)
			arr_l[Mesh.ARRAY_VERTEX] = tri_l[0]
			arr_l[Mesh.ARRAY_NORMAL] = tri_l[1]
			am_l.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_l, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			meshes[mkey] = am_l
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[mkey]
		mm.instance_count = buf2.size() >> 4
		mm.buffer = buf2
		mms[gk] = mm
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats[ga]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if glod == 0:
			mmi.visibility_range_end = 55.0
			mmi.visibility_range_end_margin = OPT_VIS_MARGIN
		elif glod == 1:
			mmi.visibility_range_end = 95.0
			mmi.visibility_range_end_margin = OPT_VIS_MARGIN
		host.add_child(mmi)
		nodes.append(mmi)
		g_done += 1
		if not is_headless and Time.get_ticks_usec() - slice_start_usec >= slice_budget_usec:
			if progress_cb.is_valid() and total_groups > 0:
				progress_cb.call(0.75 + 0.25 * float(g_done) / float(total_groups))
			await tree.process_frame
			if not is_instance_valid(host) or not host.is_inside_tree():
				for r_ab2 in rids:
					if (r_ab2 as RID).is_valid():
						PhysicsServer3D.free_rid(r_ab2 as RID)
				for mn_ab2 in nodes:
					if is_instance_valid(mn_ab2):
						(mn_ab2 as Node).queue_free()
				return {}
			slice_start_usec = Time.get_ticks_usec()

	host.set_meta("opt_freeze_shapes", shapes)
	host.tree_exiting.connect(func():
		for r in res["rids"]:
			PhysicsServer3D.free_rid(r)
	)
	if progress_cb.is_valid():
		progress_cb.call(1.0)
	return res

static func opt_chunk_set_live(chunk: Dictionary, shape_idx: int, live: bool) -> void:
	if chunk.has("rid"):
		var rb: RID = chunk["body"]
		if rb.is_valid():
			for si in range(int(chunk["nsh"])):
				PhysicsServer3D.body_set_shape_disabled(rb, si, not live)
		for ri in chunk["r_insts"]:
			RenderingServer.instance_set_visible(ri, live)
		return
	PhysicsServer3D.body_set_shape_disabled(chunk["body"], shape_idx, not live)
	var ref: Array = (chunk["inst"] as Dictionary).get(shape_idx, [])
	if ref.is_empty():
		return
	var mm = (chunk["mms"] as Dictionary).get(ref[0])
	if mm == null:
		return
	if live:
		mm.set_instance_transform(int(ref[1]), (chunk["xf"] as Dictionary)[shape_idx])
	else:
		mm.set_instance_transform(int(ref[1]), Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))

static func opt_chunk_refresh(chunk: Dictionary, shape_idx: int, o: Dictionary) -> bool:
	if chunk.has("rid"):
		return opt2_rid_refresh(chunk, o)
	var t := str(o.get("type", "block"))
	if opt2_freeze_kind(o, t, tex_of({})) != "mm":
		return false
	var ref: Array = (chunk["inst"] as Dictionary).get(shape_idx, [])
	if ref.is_empty():
		return false
	var mm = (chunk["mms"] as Dictionary).get(ref[0])
	if mm == null:
		return false
	var is_glass := is_glass_of(o)
	var col := glass_color_of(o)
	var al := 1 if (is_glass or col.a < 0.999) else 0
	var s: Vector3 = clamp_obj_scale(t, vec3(o.get("scale"), Vector3.ONE))
	var eff_s := maxf(s.x, maxf(s.y, s.z))
	var flod := 0 if eff_s < 0.35 else (1 if eff_s < 0.8 else 2)
	if (ref[0] as Vector4i).w != (TYPES.find(t) * 2 + al) * 4 + flod:
		return false
	var p: Vector3 = vec3(o.get("pos"), Vector3.ZERO)
	var rot = o.get("rot")
	var re: Vector3 = vec3(rot, Vector3.ZERO) if rot is Array else Vector3(0.0, float(o.get("rot_y", 0.0)), 0.0)
	var rb := Basis.from_euler(re * (PI / 180.0))
	if Vector3i(floori(p.x / OPT_FREEZE_CHUNK), floori(p.y / OPT_FREEZE_CHUNK), floori(p.z / OPT_FREEZE_CHUNK)) != (chunk["ck"] as Vector3i):
		return false
	var sh := _fast_shape(t, s, chunk["shapes"])
	var sh_off := _fast_shape_offset(t, s, sh)
	var bd: RID = chunk["body"]
	PhysicsServer3D.body_set_shape(bd, shape_idx, sh.get_rid())
	PhysicsServer3D.body_set_shape_transform(bd, shape_idx, Transform3D(rb, p + rb * sh_off))
	PhysicsServer3D.body_set_shape_disabled(bd, shape_idx, false)
	var xf := Transform3D(rb * Basis.from_scale(s), p)
	mm.set_instance_transform(int(ref[1]), xf)
	mm.set_instance_color(int(ref[1]), col)
	(chunk["xf"] as Dictionary)[shape_idx] = xf
	return true
