extends Node3D

# ==============================================================================
# map.gd: ÐšÐ¾Ð½Ñ‚Ñ€Ð¾Ð»Ð»ÐµÑ€ Ñ‚ÐµÑÑ‚Ð¾Ð²Ð¾Ð¹ Ð°Ñ€ÐµÐ½Ñ‹-ÐºÐ¾Ð¼Ð½Ð°Ñ‚Ñ‹ (TestArena)
# Ð’ÐºÐ»ÑŽÑ‡Ð°ÐµÑ‚: Ð¼ÐµÑ‚Ñ€Ð¸Ñ‡ÐµÑÐºÑƒÑŽ ÑÐµÑ‚ÐºÑƒ, ÑÐ¸Ð¼Ð¼ÐµÑ‚Ñ€Ð¸Ñ‡Ð½Ñ‹Ðµ ÐºÐ¾Ð»Ð¾Ð½Ð½Ñ‹ Ð¿Ð°Ñ€Ð°Ð»Ð»Ð°ÐºÑÐ°, ÐºÑƒÐ±Ñ‹ 1Ð¼,
# Ð´Ð²Ð° Ñ†Ð²ÐµÑ‚Ð½Ñ‹Ñ… ÐºÐ¾Ð»ÑŒÑ†Ð° Ð²Ð¾Ñ€Ð¾Ñ‚ (Ð¿Ñ€Ð¾ÑÐ²ÐµÑ‚ 0.70 Ð¼), Ð´Ð²Ðµ Ð·Ð°ÐºÑ€Ñ‹Ñ‚Ñ‹Ðµ ÐºÐ¾Ð¼Ð½Ð°Ñ‚Ñ‹ Ð²Ð¾Ñ€Ð¾Ñ‚,
# Ñ‚Ñ€Ð¸Ð³Ð³ÐµÑ€Ñ‹ ÐºÐ¾Ð¼Ð½Ð°Ñ‚ Ð¸ Ð°Ð²Ñ‚Ð¾Ð¼Ð°Ñ‚Ð¸Ñ‡ÐµÑÐºÐ¸Ð¹ ÑÐ¿Ð°Ð²Ð½ Ð¶Ñ‘Ð»Ñ‚Ð¾Ð³Ð¾ Ð¼ÑÑ‡Ð°.
# ==============================================================================

const MapDef          = preload("res://maps/map_def.gd")
const PauseMenuScript = preload("res://ui/pause_menu.gd")
const GameRulesScript = preload("res://autoload/game_rules.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const LoadingOverlayScript = preload("res://scripts/ui/loading_overlay.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const DEFAULT_ARENA_SIZE: Vector3 = Vector3(100.0, 100.0, 100.0) # ÐšÑƒÐ±Ð¸Ñ‡ÐµÑÐºÐ°Ñ Ð°Ñ€ÐµÐ½Ð° 100x100x100
const MIN_ARENA_SIZE: Vector3 = Vector3(25.0, 12.0, 40.0)
const MAX_ARENA_SIZE: Vector3 = Vector3(150.0, 100.0, 250.0) # ÐœÐ°ÐºÑÐ¸Ð¼Ð°Ð»ÑŒÐ½Ð°Ñ Ð²Ñ‹ÑÐ¾Ñ‚Ð° ÑƒÐ²ÐµÐ»Ð¸Ñ‡ÐµÐ½Ð° Ð²Ð´Ð²Ð¾Ðµ
const ARENA_SIZE: Vector3 = DEFAULT_ARENA_SIZE
const WALL_T: float = 2.0                                # Ð¢Ð¾Ð»Ñ‰Ð¸Ð½Ð° Ð¿Ð»Ð¸Ñ‚ Ð°Ñ€ÐµÐ½Ñ‹

@export var spawn_ball: bool = true

var map_def: MapDef = null
var _pause_menu: Control = null
var custom_mode: bool = false
var custom_objects: Array = []
var custom_decals: Array = []
var editor_mode: bool = false
var demo_mode: bool = false
var preview_only: bool = false
var defer_custom_build: bool = false
var simple_flight_hud: bool = false
var duel_mode: bool = false
var freeze_mode: bool = false
var no_std_light: bool = false
var world_mode: String = "arena"
var bounds_enabled: bool = true
var bounds_shape: String = CustomMapIO.BOUNDS_SHAPE_BOX
var bounds_pos: Vector3 = Vector3(0.0, 125.0, 0.0)
var bounds_size: Vector3 = Vector3(1000.0, 250.0, 1000.0)
var bounds_rot: Vector3 = Vector3.ZERO
var bounds_ceiling: bool = true
var bounds_fade_dist: float = 25.0
var bounds_duel_zone_mode: String = CustomMapIO.DUEL_ZONE_MODE_WALL
var bounds_shrink_r0: float = CustomMapIO.DUEL_SHRINK_R0_DEFAULT
var bounds_shrink_r_min: float = 0.0
var _open_floor_mesh: MeshInstance3D = null
var _open_fog_begin: float = 2000.0
var _open_fog_end: float = 4600.0
var _open_night_mode: float = 0.0
var _open_horizon_color: Color = Color(0.66, 0.80, 0.93)
var open_env: Dictionary = CustomMapIO.get_default_open_env()
static var _cached_open_floor_mesh: ArrayMesh = null
static var _cached_cloud_noise_tex: ImageTexture = null
var _target_open_far: float = 4800.0
var _ceiling_lights: Array[OmniLight3D] = []
var _goal_ring_lights: Array[OmniLight3D] = []
var _goal_pocket_lights: Array[OmniLight3D] = []
var _arena_ceiling_mat: ShaderMaterial = null
var _plasma_bounds_mat: ShaderMaterial = null

var arena_size: Vector3 = DEFAULT_ARENA_SIZE
var goal_blue: Node3D = null
var goal_orange: Node3D = null
var custom_goals: Dictionary = {}
var custom_ball_spawns: Dictionary = {}

var ball_spawns: Dictionary = {
	"start": Vector3(0.0, 7.5, 0.0),
	"blue": Vector3(0.0, 7.5, -12.5),
	"orange": Vector3(0.0, 7.5, 12.5)
}
var _ball_markers: Dictionary = {}

# Ð¡ÑÑ‹Ð»ÐºÐ¸ Ð½Ð° Ð·Ð¾Ð½Ñ‹ Ð²Ð¾Ñ€Ð¾Ñ‚
var goal_room_blue: Area3D = null
var goal_room_orange: Area3D = null

func get_bounds_dict() -> Dictionary:
	return CustomMapIO.normalize_bounds({
		"enabled": bounds_enabled,
		"shape": bounds_shape,
		"pos": [bounds_pos.x, bounds_pos.y, bounds_pos.z],
		"size": [bounds_size.x, bounds_size.y, bounds_size.z],
		"rot": [bounds_rot.x, bounds_rot.y, bounds_rot.z],
		"ceiling": bounds_ceiling,
		"fade_dist": bounds_fade_dist,
		"duel_zone_mode": bounds_duel_zone_mode,
		"shrink_r0": bounds_shrink_r0,
		"shrink_r_min": bounds_shrink_r_min
	})

func apply_custom_world_config(data: Dictionary) -> void:
	if data.is_empty():
		return
	world_mode = CustomMapIO.get_world_mode(data)
	var b: Dictionary = CustomMapIO.get_bounds(data)
	bounds_enabled = bool(b.get("enabled", true))
	bounds_shape = str(b.get("shape", CustomMapIO.BOUNDS_SHAPE_BOX))
	var bpos = b.get("pos", [0.0, 125.0, 0.0])
	if bpos is Array and bpos.size() >= 3:
		bounds_pos = Vector3(float(bpos[0]), float(bpos[1]), float(bpos[2]))
	var bsz = b.get("size", [1000.0, 250.0, 1000.0])
	if bsz is Array and bsz.size() >= 3:
		bounds_size = Vector3(float(bsz[0]), float(bsz[1]), float(bsz[2]))
	var brot = b.get("rot", [0.0, 0.0, 0.0])
	if brot is Array and brot.size() >= 3:
		bounds_rot = Vector3(float(brot[0]), float(brot[1]), float(brot[2]))
	bounds_ceiling = bool(b.get("ceiling", true))
	bounds_fade_dist = float(b.get("fade_dist", 25.0))
	bounds_duel_zone_mode = str(b.get("duel_zone_mode", CustomMapIO.DUEL_ZONE_MODE_WALL))
	bounds_shrink_r0 = float(b.get("shrink_r0", CustomMapIO.DUEL_SHRINK_R0_DEFAULT))
	bounds_shrink_r_min = float(b.get("shrink_r_min", 0.0))
	if data.has("arena_size"):
		var asz = data["arena_size"]
		if asz is Array and asz.size() >= 3:
			arena_size = Vector3(float(asz[0]), float(asz[1]), float(asz[2]))
		elif asz is Vector3:
			arena_size = asz
	if data.has("goals") and data["goals"] is Dictionary:
		custom_goals = data["goals"]
	if data.has("ball_spawns") and data["ball_spawns"] is Dictionary:
		custom_ball_spawns = data["ball_spawns"]
	open_env = CustomMapIO.get_open_env(data)
	if is_inside_tree() and world_mode == CustomMapIO.WORLD_MODE_OPEN:
		apply_open_world_env()

func _init_custom_params() -> void:
	if not custom_ball_spawns.is_empty():
		for k in ["start", "blue", "orange"]:
			if custom_ball_spawns.has(k):
				var p = custom_ball_spawns[k]
				if p is Array and p.size() >= 3:
					ball_spawns[k] = Vector3(float(p[0]), float(p[1]), float(p[2]))
				elif p is Vector3:
					ball_spawns[k] = p

func _ready() -> void:
	get_viewport().use_occlusion_culling = not preview_only
	_init_custom_params()
	# 1. ÐŸÐ¾ÑÑ‚Ñ€Ð¾ÐµÐ½Ð¸Ðµ Ð°Ñ€ÐµÐ½Ñ‹ (Ð³ÐµÐ¾Ð¼ÐµÑ‚Ñ€Ð¸Ñ, Ð¼Ð°Ñ‚ÐµÑ€Ð¸Ð°Ð»Ñ‹, Ð¾ÐºÑ€ÑƒÐ¶ÐµÐ½Ð¸Ðµ, ÑÐ²ÐµÑ‚, ÐºÐ¾Ð»Ð¾Ð½Ð½Ñ‹, ÐºÑƒÐ±Ñ‹ 1Ð¼)
	_build_arena()

	# 2. ÐŸÐ¾ÑÑ‚Ñ€Ð¾ÐµÐ½Ð¸Ðµ Ð²Ð¾Ñ€Ð¾Ñ‚, ÐºÐ¾Ð»ÐµÑ† Ð¸ ÐºÐ¾Ð¼Ð½Ð°Ñ‚ Ð·Ð° Ð½Ð¸Ð¼Ð¸
	var no_goals: bool = duel_mode or freeze_mode or (simple_flight_hud and not editor_mode)
	var build_goals: bool = (not no_goals) and (editor_mode or preview_only or GameRulesScript.has_ball_and_goals())
	if build_goals:
		_build_goals()
		if not preview_only:
			sync_keep_out_zones()
	elif not preview_only:
		CustomMapIO.active_keep_out = []

	# 3. ÐŸÐ¾ÑÑ‚Ñ€Ð¾ÐµÐ½Ð¸Ðµ Ð¼Ð°Ñ€ÐºÐµÑ€Ð¾Ð² (Spawns + Zones)
	if not preview_only:
		_build_markers()

	# 4. Ð’Ð°Ð»Ð¸Ð´Ð°Ñ†Ð¸Ñ MapDef
	if not preview_only:
		map_def = MapDef.load_from_node(self)
		var gl: Node = get_node_or_null("/root/GameLog")
		if gl:
			if map_def == null:
				gl.warn(&"MAP", "arena_mapdef_missing", {"world_mode": world_mode, "custom_mode": custom_mode})
			gl.info(&"MAP", "arena_ready", {"world_mode": world_mode, "custom_mode": custom_mode, "duel_mode": duel_mode, "editor_mode": editor_mode, "custom_objects": custom_objects.size()})

		if editor_mode and not no_goals:
			_build_editor_ball_markers()

	if custom_mode:
		var obs = get_node_or_null("Geometry/Obstacles")
		if obs:
			for ch in obs.get_children():
				if not ch.name.begins_with("Pedestal"):
					ch.free()
				else:
					for pn in ["ColumnMesh", "ColumnShape"]:
						var pc = ch.get_node_or_null(pn)
						if pc:
							pc.free()
		if not defer_custom_build:
			CustomMapIO.build_all(self, custom_objects, false, preview_only)
			if not custom_decals.is_empty():
				CustomMapIO.build_decals(self, custom_decals, preview_only)
		if no_std_light:
			var gm_n := get_node_or_null("Geometry")
			if gm_n:
				for ch_n in gm_n.get_children():
					if str(ch_n.name).begins_with("CeilingLight_") or str(ch_n.name).begins_with("CeilingStrip_"):
						ch_n.free()
			_ceiling_lights.clear()
			var dl_n := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
			if dl_n:
				dl_n.light_energy = 0.0
			var we_n := get_node_or_null("WorldEnvironment") as WorldEnvironment
			if we_n:
				we_n.environment.ambient_light_energy = 0.15
			sync_open_world_night_mode(true)
			_apply_graphics_settings()
	if editor_mode or demo_mode or preview_only:
		return
	if not defer_custom_build:
		finish_gameplay_setup()

func finish_gameplay_setup() -> void:
	if has_node("PauseCanvas"):
		return
	# 5. ÐœÐµÐ½ÑŽ Ð¿Ð°ÑƒÐ·Ñ‹
	var pause_canvas = CanvasLayer.new()
	pause_canvas.name = "PauseCanvas"
	pause_canvas.layer = 100
	pause_canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_canvas)

	_pause_menu = PauseMenuScript.new()
	_pause_menu.name = "PauseMenu"
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_canvas.add_child(_pause_menu)
	_pause_menu.resumed.connect(_on_pause_resumed)

	# 6. Ð¡Ð¿Ð°Ð²Ð½ Ð´Ñ€Ð¾Ð½Ð° Ð´Ð»Ñ Ð¾Ð´Ð¸Ð½Ð¾Ñ‡Ð½Ð¾Ð¹ Ð¸Ð³Ñ€Ñ‹
	if not has_node("PlayerDrone") and not has_node("/root/Match"):
		var ss_drone = get_node_or_null("/root/SettingsService")
		if ss_drone:
			ss_drone.is_solo_mode = true
		var drone_res = load("res://scenes/player_drone.tscn")
		if drone_res:
			var drone = drone_res.instantiate()
			drone.name = "PlayerDrone"
			if simple_flight_hud or GameRulesScript.is_free_flight():
				drone.set("simple_flight_hud", true)
				if GameRulesScript.is_free_flight():
					drone.set("allow_chat_in_simple_hud", true)
			add_child(drone)

	# 7. ÐÐ²Ñ‚Ð¾Ð¼Ð°Ñ‚Ð¸Ñ‡ÐµÑÐºÐ¸Ð¹ ÑÐ¿Ð°Ð²Ð½ Ð¼ÑÑ‡Ð° (Ð¿Ð¾ ÑƒÐ¼Ð¾Ð»Ñ‡Ð°Ð½Ð¸ÑŽ true)
	var should_spawn_ball: bool = spawn_ball and (not duel_mode) and (not freeze_mode) and (not simple_flight_hud) and GameRulesScript.has_ball_and_goals()
	if should_spawn_ball and not has_node("FootballBall"):
		var ball_res = load("res://scenes/world/football_ball.tscn")
		if ball_res:
			var ball = ball_res.instantiate()
			ball.name = "FootballBall"
			ball.position = get_ball_spawn("start")
			add_child(ball)

	# 8. ÐŸÐ¾Ð´ÐºÐ»ÑŽÑ‡ÐµÐ½Ð¸Ðµ Ðº ÑÐ¼ÐµÐ½Ðµ Ñ„Ð°Ð· Ð¼Ð°Ñ‚Ñ‡Ð°
	_connect_phase_listener()
	var _nm_init = get_node_or_null("/root/NetworkManager")
	if _nm_init and _nm_init.is_network_active and GameRulesScript.current_phase == GameRulesScript.MatchPhase.READY_CHECK:
		_on_match_phase_changed(GameRulesScript.MatchPhase.READY_CHECK, 0.0)
	if get_tree() != null and get_tree().current_scene == self:
		LoadingOverlayScript.hide_loading()


func _build_open_floor_mesh(half_extent: float = 5000.0) -> ArrayMesh:
	if _cached_open_floor_mesh != null and is_instance_valid(_cached_open_floor_mesh):
		return _cached_open_floor_mesh
	const N: int = 32
	var cols: int = N + 1
	var vcount: int = cols * cols
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tans := PackedFloat32Array()
	var uvs := PackedVector2Array()
	verts.resize(vcount)
	norms.resize(vcount)
	tans.resize(vcount * 4)
	uvs.resize(vcount)

	var inv_extent: float = 1.0 / maxf(half_extent * 2.0, 1.0)
	var idx: int = 0
	for iz in range(cols):
		var tz: float = -1.0 + 2.0 * float(iz) / float(N)
		var z: float = half_extent * tz * (0.04 + 0.96 * tz * tz)
		var uv_v: float = z * inv_extent + 0.5
		for ix in range(cols):
			var tx: float = -1.0 + 2.0 * float(ix) / float(N)
			var x: float = half_extent * tx * (0.04 + 0.96 * tx * tx)
			verts[idx] = Vector3(x, 0.0, z)
			norms[idx] = Vector3.UP
			uvs[idx] = Vector2(x * inv_extent + 0.5, uv_v)
			var ti: int = idx * 4
			tans[ti] = 1.0
			tans[ti + 1] = 0.0
			tans[ti + 2] = 0.0
			tans[ti + 3] = 1.0
			idx += 1

	var indices := PackedInt32Array()
	indices.resize(N * N * 6)
	var ii: int = 0
	for iz in range(N):
		for ix in range(N):
			var i00: int = iz * cols + ix
			var i10: int = i00 + 1
			var i01: int = i00 + cols
			var i11: int = i01 + 1
			indices[ii] = i00
			indices[ii + 1] = i10
			indices[ii + 2] = i11
			indices[ii + 3] = i00
			indices[ii + 4] = i11
			indices[ii + 5] = i01
			ii += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TANGENT] = tans
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cached_open_floor_mesh = am
	return am


func _build_open_world_floor(geom: Node3D) -> void:
	if not preview_only:
		CustomMapIO.set_active_arena_bounds_dict(get_bounds_dict())
	var mat_floor: Material = _make_default_surface_material("floor")

	var body: Node3D = Node3D.new() if preview_only else StaticBody3D.new()
	body.name = "Floor"
	geom.add_child(body)

	if not preview_only:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var wb := WorldBoundaryShape3D.new()
		wb.plane = Plane(Vector3.UP, 0.0)
		col.shape = wb
		body.add_child(col)

	var mi := MeshInstance3D.new()
	mi.name = "MeshInstance3D"
	mi.mesh = _build_open_floor_mesh(5000.0)
	mi.material_override = mat_floor
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(mi)
	_open_floor_mesh = mi
	_sync_open_floor_shader_params()
	rebuild_open_bounds()

func _process(_delta: float) -> void:
	if world_mode == CustomMapIO.WORLD_MODE_OPEN and _open_floor_mesh and is_instance_valid(_open_floor_mesh):
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp else null
		if cam:
			if editor_mode:
				if cam.far < 4800.0:
					cam.far = 4800.0
			elif absf(cam.far - _target_open_far) > 1.0:
				cam.far = _target_open_far
			var sx: float = snappedf(cam.global_position.x, 10.0)
			var sz: float = snappedf(cam.global_position.z, 10.0)
			_open_floor_mesh.global_position = Vector3(sx, 0.0, sz)

func rebuild_open_bounds() -> void:
	if preview_only:
		return
	var old_b := get_node_or_null("OpenBounds")
	if world_mode != CustomMapIO.WORLD_MODE_OPEN:
		_plasma_bounds_mat = null
		if old_b:
			remove_child(old_b)
			old_b.free()
		return
	CustomMapIO.set_active_arena_bounds_dict(get_bounds_dict())
	var is_duel_active: bool = duel_mode or (not editor_mode and GameRulesScript.is_duel())
	var is_duel_shrink: bool = is_duel_active and bounds_duel_zone_mode == CustomMapIO.DUEL_ZONE_MODE_SHRINK
	if (not editor_mode and is_duel_shrink) or (not bounds_enabled and not (editor_mode and is_duel_shrink)):
		_plasma_bounds_mat = null
		if old_b:
			remove_child(old_b)
			old_b.free()
		return

	var root: Node3D = null
	if editor_mode and old_b is Node3D:
		root = old_b as Node3D
	else:
		if old_b:
			remove_child(old_b)
			old_b.free()
		root = Node3D.new()
		root.name = "OpenBounds"
		add_child(root)
	if editor_mode:
		root.set_meta("match_entity", "map_bounds")

	if editor_mode and is_duel_shrink:
		root.transform = Transform3D(Basis.IDENTITY, bounds_pos)
		_build_duel_shrink_editor_preview(root, bounds_shrink_r0, bounds_shrink_r_min)
		return

	root.transform = CustomMapIO.active_bounds_transform

	var hx: float = maxf(bounds_size.x * 0.5, 5.0)
	var hy: float = maxf(bounds_size.y * 0.5, 4.0)
	var hz: float = maxf(bounds_size.z * 0.5, 5.0)

	if editor_mode:
		_plasma_bounds_mat = null
		_build_open_bounds_wireframe(root, bounds_shape, hx, hy, hz, bounds_ceiling)
		return
	if demo_mode:
		_plasma_bounds_mat = null
		return

	var plasma_mat := ShaderMaterial.new()
	plasma_mat.shader = load("res://shaders/plasma_bounds.gdshader")
	_plasma_bounds_mat = plasma_mat
	_bind_zone_settings_signal()
	apply_zone_settings_to_material()

	if bounds_shape == CustomMapIO.BOUNDS_SHAPE_SPHERE:
		_build_plasma_ellipsoid_visual(root, hx, hy, hz, plasma_mat)
	elif bounds_shape == CustomMapIO.BOUNDS_SHAPE_CYLINDER:
		_build_plasma_cylinder_visual(root, hx, hy, hz, plasma_mat)
	else:
		_build_plasma_box_visual(root, hx, hy, hz, bounds_ceiling, plasma_mat)

	if is_duel_active:
		return

	var body := StaticBody3D.new()
	body.name = "PlasmaWallBody"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("plasma_wall")
	root.add_child(body)

	if bounds_shape == CustomMapIO.BOUNDS_SHAPE_SPHERE:
		_build_ellipsoid_bounds_collision(body, hx, hy, hz)
	elif bounds_shape == CustomMapIO.BOUNDS_SHAPE_CYLINDER:
		_build_cylinder_bounds_collision(body, hx, hy, hz)
	else:
		_build_box_bounds_collision(body, hx, hy, hz, bounds_ceiling)

func _is_bounds_bottom_on_ground(hy: float) -> bool:
	return absf(bounds_pos.y - hy) < 0.05 and absf(bounds_rot.x) < 0.1 and absf(bounds_rot.z) < 0.1

func _add_plasma_quad(parent: Node3D, quad_name: String, pos: Vector3, rot: Vector3, quad_sz: Vector2, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = quad_name
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var qm := QuadMesh.new()
	qm.size = quad_sz
	qm.material = mat
	mi.mesh = qm
	mi.material_override = mat
	parent.add_child(mi)

func _add_bounds_box_shape(body: StaticBody3D, pos: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.transform = Transform3D(basis, pos)
	body.add_child(col)

func _build_plasma_box_visual(root: Node3D, hx: float, hy: float, hz: float, has_ceiling: bool, mat: Material) -> void:
	var wall_h: float = hy * 2.0 if has_ceiling else 1200.0
	var wall_cy: float = 0.0 if has_ceiling else (-hy + wall_h * 0.5)
	_add_plasma_quad(root, "PlasmaPosX", Vector3(hx, wall_cy, 0.0), Vector3(0.0, -PI * 0.5, 0.0), Vector2(hz * 2.0, wall_h), mat)
	_add_plasma_quad(root, "PlasmaNegX", Vector3(-hx, wall_cy, 0.0), Vector3(0.0, PI * 0.5, 0.0), Vector2(hz * 2.0, wall_h), mat)
	_add_plasma_quad(root, "PlasmaPosZ", Vector3(0.0, wall_cy, hz), Vector3(0.0, PI, 0.0), Vector2(hx * 2.0, wall_h), mat)
	_add_plasma_quad(root, "PlasmaNegZ", Vector3(0.0, wall_cy, -hz), Vector3.ZERO, Vector2(hx * 2.0, wall_h), mat)
	if has_ceiling:
		_add_plasma_quad(root, "PlasmaCeiling", Vector3(0.0, hy, 0.0), Vector3(PI * 0.5, 0.0, 0.0), Vector2(hx * 2.0, hz * 2.0), mat)
	if has_ceiling or bounds_pos.y - hy > 0.05:
		var bottom_y: float = (-hy + 0.03) if _is_bounds_bottom_on_ground(hy) else -hy
		_add_plasma_quad(root, "PlasmaBottom", Vector3(0.0, bottom_y, 0.0), Vector3(-PI * 0.5, 0.0, 0.0), Vector2(hx * 2.0, hz * 2.0), mat)

func _build_plasma_ellipsoid_visual(root: Node3D, hx: float, hy: float, hz: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lat_segs: int = 32
	var lon_segs: int = 48
	var ring_pts: Array = []
	var ring_norms: Array = []
	for i in range(lat_segs + 1):
		var v_f: float = float(i) / float(lat_segs)
		var lat: float = -PI * 0.5 + PI * v_f
		var cl: float = cos(lat)
		var sl: float = sin(lat)
		var pts: Array[Vector3] = []
		var norms: Array[Vector3] = []
		pts.resize(lon_segs + 1)
		norms.resize(lon_segs + 1)
		for j in range(lon_segs + 1):
			var lon: float = 0.0 if (j == 0 or j == lon_segs) else (float(j) * TAU / float(lon_segs))
			var c_lon: float = cos(lon)
			var s_lon: float = sin(lon)
			pts[j] = Vector3(hx * cl * c_lon, hy * sl, hz * cl * s_lon)
			norms[j] = Vector3((cl * c_lon) / hx, sl / hy, (cl * s_lon) / hz).normalized()
		ring_pts.append(pts)
		ring_norms.append(norms)
	for i in range(lat_segs):
		var p_cur: Array[Vector3] = ring_pts[i]
		var n_cur: Array[Vector3] = ring_norms[i]
		var p_nxt: Array[Vector3] = ring_pts[i + 1]
		var n_nxt: Array[Vector3] = ring_norms[i + 1]
		var v0: float = float(i) / float(lat_segs)
		var v1: float = float(i + 1) / float(lat_segs)
		for j in range(lon_segs):
			var u0: float = float(j) / float(lon_segs)
			var u1: float = float(j + 1) / float(lon_segs)
			if i > 0:
				st.set_normal(n_cur[j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(p_cur[j])
				st.set_normal(n_nxt[j]); st.set_uv(Vector2(u0, v1)); st.add_vertex(p_nxt[j])
				st.set_normal(n_nxt[j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(p_nxt[j + 1])
			if i < lat_segs - 1:
				st.set_normal(n_cur[j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(p_cur[j])
				st.set_normal(n_nxt[j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(p_nxt[j + 1])
				st.set_normal(n_cur[j + 1]); st.set_uv(Vector2(u1, v0)); st.add_vertex(p_cur[j + 1])
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "PlasmaEllipsoid"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(mi)

func _build_plasma_cylinder_visual(root: Node3D, hx: float, hy: float, hz: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 64
	var bottom_y: float = (-hy + 0.03) if _is_bounds_bottom_on_ground(hy) else -hy
	var top_center := Vector3(0.0, hy, 0.0)
	var bot_center := Vector3(0.0, bottom_y, 0.0)
	for j in range(segs):
		var a0: float = float(j) * TAU / float(segs)
		var a1: float = 0.0 if (j + 1 == segs) else (float(j + 1) * TAU / float(segs))
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var b0 := Vector3(hx * c0, -hy, hz * s0)
		var t0 := Vector3(hx * c0, hy, hz * s0)
		var b1 := Vector3(hx * c1, -hy, hz * s1)
		var t1 := Vector3(hx * c1, hy, hz * s1)
		var n0 := Vector3(c0 / hx, 0.0, s0 / hz).normalized()
		var n1 := Vector3(c1 / hx, 0.0, s1 / hz).normalized()
		var u0: float = float(j) / float(segs)
		var u1: float = float(j + 1) / float(segs)
		# Боковая стенка
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(t0)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(t1)
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(t1)
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(b1)
		# Верхняя крыша
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(top_center)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(c1 * 0.5 + 0.5, s1 * 0.5 + 0.5)); st.add_vertex(t1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(c0 * 0.5 + 0.5, s0 * 0.5 + 0.5)); st.add_vertex(t0)
		# Нижнее дно
		var db0 := Vector3(b0.x, bottom_y, b0.z)
		var db1 := Vector3(b1.x, bottom_y, b1.z)
		st.set_normal(Vector3.DOWN); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(bot_center)
		st.set_normal(Vector3.DOWN); st.set_uv(Vector2(c0 * 0.5 + 0.5, s0 * 0.5 + 0.5)); st.add_vertex(db0)
		st.set_normal(Vector3.DOWN); st.set_uv(Vector2(c1 * 0.5 + 0.5, s1 * 0.5 + 0.5)); st.add_vertex(db1)
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "PlasmaCylinder"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(mi)

func _build_box_bounds_collision(body: StaticBody3D, hx: float, hy: float, hz: float, has_ceiling: bool) -> void:
	var wall_t: float = 2.0
	var half_t: float = wall_t * 0.5
	var wall_h: float = hy * 2.0 if has_ceiling else 1200.0
	var wall_cy: float = 0.0 if has_ceiling else (-hy + wall_h * 0.5)
	_add_bounds_box_shape(body, Vector3(hx + half_t, wall_cy, 0.0), Vector3(wall_t, wall_h + 4.0, hz * 2.0 + 4.0))
	_add_bounds_box_shape(body, Vector3(-(hx + half_t), wall_cy, 0.0), Vector3(wall_t, wall_h + 4.0, hz * 2.0 + 4.0))
	_add_bounds_box_shape(body, Vector3(0.0, wall_cy, hz + half_t), Vector3(hx * 2.0 + 4.0, wall_h + 4.0, wall_t))
	_add_bounds_box_shape(body, Vector3(0.0, wall_cy, -(hz + half_t)), Vector3(hx * 2.0 + 4.0, wall_h + 4.0, wall_t))
	_add_bounds_box_shape(body, Vector3(0.0, -(hy + half_t), 0.0), Vector3(hx * 2.0 + 4.0, wall_t, hz * 2.0 + 4.0))
	if has_ceiling:
		_add_bounds_box_shape(body, Vector3(0.0, hy + half_t, 0.0), Vector3(hx * 2.0 + 4.0, wall_t, hz * 2.0 + 4.0))

func _build_cylinder_bounds_collision(body: StaticBody3D, hx: float, hy: float, hz: float) -> void:
	var wall_t: float = 2.5
	var half_t: float = wall_t * 0.5
	_add_bounds_box_shape(body, Vector3(0.0, hy + half_t, 0.0), Vector3(hx * 2.0 + 4.0, wall_t, hz * 2.0 + 4.0))
	_add_bounds_box_shape(body, Vector3(0.0, -(hy + half_t), 0.0), Vector3(hx * 2.0 + 4.0, wall_t, hz * 2.0 + 4.0))
	var segs: int = 48
	var da: float = TAU / float(segs)
	for i in range(segs):
		var a: float = (float(i) + 0.5) * da
		var ca: float = cos(a)
		var sa: float = sin(a)
		var p := Vector3(hx * ca, 0.0, hz * sa)
		var n_out := Vector3(ca / hx, 0.0, sa / hz).normalized()
		var tangent := Vector3(-hx * sa, 0.0, hz * ca)
		var seg_w: float = maxf(tangent.length() * da * 1.3 + 0.8, 1.0)
		var bx := Vector3.UP.cross(n_out).normalized()
		var panel_basis := Basis(bx, Vector3.UP, n_out)
		_add_bounds_box_shape(body, p + n_out * half_t, Vector3(seg_w, hy * 2.0 + 4.0, wall_t), panel_basis)

func _build_ellipsoid_bounds_collision(body: StaticBody3D, hx: float, hy: float, hz: float) -> void:
	var wall_t: float = 2.5
	var half_t: float = wall_t * 0.5
	var cap_cos: float = cos(deg_to_rad(75.0))
	var cap_sz := Vector3(hx * cap_cos * 2.4 + 2.0, wall_t, hz * cap_cos * 2.4 + 2.0)
	_add_bounds_box_shape(body, Vector3(0.0, hy + half_t, 0.0), cap_sz)
	_add_bounds_box_shape(body, Vector3(0.0, -(hy + half_t), 0.0), cap_sz)
	var d_lat: float = deg_to_rad(15.0)
	var lat_steps: int = 11
	for idx in range(lat_steps):
		var lat_deg: float = -75.0 + float(idx) * 15.0
		var lat: float = deg_to_rad(lat_deg)
		var cl: float = cos(lat)
		var sl: float = sin(lat)
		var lon_count: int = maxi(10, int(round(28.0 * cl)))
		var d_lon: float = TAU / float(lon_count)
		var lon_off: float = 0.5 * d_lon if (idx % 2 == 1) else 0.0
		for j in range(lon_count):
			var lon: float = float(j) * d_lon + lon_off
			var c_lon: float = cos(lon)
			var s_lon: float = sin(lon)
			var p := Vector3(hx * cl * c_lon, hy * sl, hz * cl * s_lon)
			var n_out := Vector3((cl * c_lon) / hx, sl / hy, (cl * s_lon) / hz).normalized()
			var t_lon := Vector3(-hx * cl * s_lon, 0.0, hz * cl * c_lon)
			var t_lat := Vector3(-hx * sl * c_lon, hy * cl, -hz * sl * s_lon)
			var bx := t_lon.normalized() if t_lon.length_squared() > 1e-8 else Vector3.RIGHT
			var by := n_out.cross(bx).normalized()
			var panel_basis := Basis(bx, by, n_out)
			var w_lon: float = maxf(t_lon.length() * d_lon * 1.45 + 0.8, 1.0)
			var h_lat: float = maxf(t_lat.length() * d_lat * 1.45 + 0.8, 1.0)
			_add_bounds_box_shape(body, p + n_out * half_t, Vector3(w_lon, h_lat, wall_t), panel_basis)

func _add_wire_seg_only(a: Vector3, b: Vector3, segs_out: Array) -> void:
	segs_out.append(a)
	segs_out.append(b)

func _add_wire_loop_only(pts: Array[Vector3], segs_out: Array) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	for i in range(n):
		_add_wire_seg_only(pts[i], pts[(i + 1) % n], segs_out)

func _collect_sphere_wire_segments(segs_out: Array, rx: float, ry: float, rz: float, segs: int = 48) -> void:
	var pts_xz: Array[Vector3] = []
	var pts_xy: Array[Vector3] = []
	var pts_yz: Array[Vector3] = []
	var pts_d1: Array[Vector3] = []
	var pts_d2: Array[Vector3] = []
	var pts_p_up: Array[Vector3] = []
	var pts_p_dn: Array[Vector3] = []
	var c45: float = cos(PI * 0.25)
	var s45: float = sin(PI * 0.25)
	for i in range(segs):
		var a: float = float(i) * TAU / float(segs)
		var ca: float = cos(a)
		var sa: float = sin(a)
		pts_xz.append(Vector3(rx * ca, 0.0, rz * sa))
		pts_xy.append(Vector3(rx * ca, ry * sa, 0.0))
		pts_yz.append(Vector3(0.0, ry * sa, rz * ca))
		pts_d1.append(Vector3(rx * ca * c45, ry * sa, rz * ca * s45))
		pts_d2.append(Vector3(rx * ca * c45, ry * sa, -rz * ca * s45))
		pts_p_up.append(Vector3(rx * c45 * ca, ry * s45, rz * c45 * sa))
		pts_p_dn.append(Vector3(rx * c45 * ca, -ry * s45, rz * c45 * sa))
	for loop_pts in [pts_xz, pts_xy, pts_yz, pts_d1, pts_d2, pts_p_up, pts_p_dn]:
		_add_wire_loop_only(loop_pts, segs_out)

func _build_wire_ribbon_mesh(segs: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in range(0, segs.size() - 1, 2):
		var p0: Vector3 = segs[i]
		var p1: Vector3 = segs[i + 1]
		var d: Vector3 = p1 - p0
		if d.length_squared() < 0.000001:
			continue
		var dir: Vector3 = d.normalized()
		verts.push_back(p0); norms.push_back(dir); uvs.push_back(Vector2(-1.0, 0.0))
		verts.push_back(p0); norms.push_back(dir); uvs.push_back(Vector2(1.0, 0.0))
		verts.push_back(p1); norms.push_back(dir); uvs.push_back(Vector2(1.0, 1.0))
		verts.push_back(p0); norms.push_back(dir); uvs.push_back(Vector2(-1.0, 0.0))
		verts.push_back(p1); norms.push_back(dir); uvs.push_back(Vector2(1.0, 1.0))
		verts.push_back(p1); norms.push_back(dir); uvs.push_back(Vector2(-1.0, 1.0))
	var am := ArrayMesh.new()
	if not verts.is_empty():
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _ensure_wire_mesh_node(parent: Node3D, node_name: String, ribbon_mesh: ArrayMesh, core_col: Color, half_w_px: float) -> MeshInstance3D:
	var mi := parent.get_node_or_null(node_name) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = node_name
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.ignore_occlusion_culling = true
		mi.extra_cull_margin = 64.0
		parent.add_child(mi)
	mi.mesh = ribbon_mesh
	var sm := mi.material_override as ShaderMaterial
	if sm == null:
		sm = ShaderMaterial.new()
		sm.shader = load("res://shaders/editor_bounds_wire.gdshader")
		mi.material_override = sm
	sm.set_shader_parameter("core_color", core_col)
	sm.set_shader_parameter("outline_color", Color(0.02, 0.02, 0.04, 0.98))
	sm.set_shader_parameter("half_width_px", half_w_px)
	sm.set_shader_parameter("outline_ratio", 0.50)
	return mi

func _ensure_shell_preview_node(parent: Node3D, node_name: String, mesh: Mesh, pos: Vector3, sc: Vector3, col: Color) -> MeshInstance3D:
	var mi := parent.get_node_or_null(node_name) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = node_name
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.ignore_occlusion_culling = true
		parent.add_child(mi)
	mi.mesh = mesh
	mi.position = pos
	mi.scale = sc
	var mat := mi.material_override as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mi.material_override = mat
	mat.albedo_color = col
	return mi

func _remove_child_if_exists(parent: Node3D, child_name: String) -> void:
	var ch := parent.get_node_or_null(child_name)
	if ch:
		parent.remove_child(ch)
		ch.free()

func _build_duel_shrink_editor_preview(parent: Node3D, r0: float, r_min: float) -> void:
	var is_sel: bool = bool(parent.get_meta("bounds_selected", false))
	var core_col := Color(1.0, 0.88, 0.12, 1.0) if is_sel else Color(0.12, 0.78, 1.0, 0.96)
	var half_w: float = 3.2 if is_sel else 2.4
	var segs_arr: Array = []
	_collect_sphere_wire_segments(segs_arr, r0, r0, r0, 48)
	var cr: float = clampf(r0 * 0.06, 1.5, 8.0)
	_add_wire_seg_only(Vector3(-cr, 0.0, 0.0), Vector3(cr, 0.0, 0.0), segs_arr)
	_add_wire_seg_only(Vector3(0.0, -cr, 0.0), Vector3(0.0, cr, 0.0), segs_arr)
	_add_wire_seg_only(Vector3(0.0, 0.0, -cr), Vector3(0.0, 0.0, cr), segs_arr)
	_ensure_wire_mesh_node(parent, "Wireframe", _build_wire_ribbon_mesh(segs_arr), core_col, half_w)

	var sph := SphereMesh.new()
	sph.radius = r0
	sph.height = r0 * 2.0
	sph.radial_segments = 32
	sph.rings = 16
	var shell_col := Color(1.0, 0.88, 0.12, 0.085) if is_sel else Color(0.12, 0.78, 1.0, 0.04)
	_ensure_shell_preview_node(parent, "ShellPreview", sph, Vector3.ZERO, Vector3.ONE, shell_col)

	if r_min > 0.5:
		var segs_min: Array = []
		_collect_sphere_wire_segments(segs_min, r_min, r_min, r_min, 36)
		_ensure_wire_mesh_node(parent, "ShrinkMinWire", _build_wire_ribbon_mesh(segs_min), Color(1.0, 0.30, 0.16, 0.96), 2.2)
		var sph_min := SphereMesh.new()
		sph_min.radius = r_min
		sph_min.height = r_min * 2.0
		sph_min.radial_segments = 24
		sph_min.rings = 12
		_ensure_shell_preview_node(parent, "ShrinkMinShell", sph_min, Vector3.ZERO, Vector3.ONE, Color(1.0, 0.30, 0.16, 0.07))
	else:
		_remove_child_if_exists(parent, "ShrinkMinWire")
		_remove_child_if_exists(parent, "ShrinkMinShell")
	parent.set_meta("wire_segments", PackedVector3Array(segs_arr))

func _build_open_bounds_wireframe(parent: Node3D, shape: String, hx: float, hy: float, hz: float, show_top: bool) -> void:
	_remove_child_if_exists(parent, "ShrinkMinWire")
	_remove_child_if_exists(parent, "ShrinkMinShell")
	var is_sel: bool = bool(parent.get_meta("bounds_selected", false))
	var core_col := Color(1.0, 0.88, 0.12, 1.0) if is_sel else Color(0.12, 0.78, 1.0, 0.96)
	var half_w: float = 3.2 if is_sel else 2.4
	var shell_col := Color(1.0, 0.88, 0.12, 0.085) if is_sel else Color(0.12, 0.78, 1.0, 0.04)

	var segs_arr: Array = []
	var y_bot: float = (-hy + 0.15) if _is_bounds_bottom_on_ground(hy) else -hy
	if shape == CustomMapIO.BOUNDS_SHAPE_SPHERE:
		_collect_sphere_wire_segments(segs_arr, hx, hy, hz, 48)
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		sph.radial_segments = 32
		sph.rings = 16
		_ensure_shell_preview_node(parent, "ShellPreview", sph, Vector3.ZERO, Vector3(hx, hy, hz), shell_col)
	elif shape == CustomMapIO.BOUNDS_SHAPE_CYLINDER:
		var segs_c: int = 48
		var bot_loop: Array[Vector3] = []
		var mid_loop: Array[Vector3] = []
		var top_loop: Array[Vector3] = []
		for i in range(segs_c):
			var a: float = float(i) * TAU / float(segs_c)
			var px: float = hx * cos(a)
			var pz: float = hz * sin(a)
			bot_loop.append(Vector3(px, y_bot, pz))
			mid_loop.append(Vector3(px, 0.0, pz))
			top_loop.append(Vector3(px, hy, pz))
		_add_wire_loop_only(bot_loop, segs_arr)
		_add_wire_loop_only(mid_loop, segs_arr)
		_add_wire_loop_only(top_loop, segs_arr)
		for k in range(8):
			var ak: float = float(k) * (PI * 0.25)
			var pxk: float = hx * cos(ak)
			var pzk: float = hz * sin(ak)
			_add_wire_seg_only(Vector3(pxk, y_bot, pzk), Vector3(pxk, hy, pzk), segs_arr)
		for cy in [y_bot, hy]:
			_add_wire_seg_only(Vector3(-hx, cy, 0.0), Vector3(hx, cy, 0.0), segs_arr)
			_add_wire_seg_only(Vector3(0.0, cy, -hz), Vector3(0.0, cy, hz), segs_arr)
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.0
		cyl.height = maxf(hy - y_bot, 0.5)
		cyl.radial_segments = 32
		_ensure_shell_preview_node(parent, "ShellPreview", cyl, Vector3(0.0, (y_bot + hy) * 0.5, 0.0), Vector3(hx, 1.0, hz), shell_col)
	else:
		var y_top: float = hy if show_top else (-hy + maxf(bounds_size.y, 80.0))
		var c00 := Vector3(-hx, y_bot, -hz)
		var c10 := Vector3(hx, y_bot, -hz)
		var c11 := Vector3(hx, y_bot, hz)
		var c01 := Vector3(-hx, y_bot, hz)
		var t00 := Vector3(-hx, y_top, -hz)
		var t10 := Vector3(hx, y_top, -hz)
		var t11 := Vector3(hx, y_top, hz)
		var t01 := Vector3(-hx, y_top, hz)
		_add_wire_loop_only([c00, c10, c11, c01], segs_arr)
		for pair in [[c00, t00], [c10, t10], [c11, t11], [c01, t01]]:
			_add_wire_seg_only(pair[0], pair[1], segs_arr)
		if show_top:
			_add_wire_loop_only([t00, t10, t11, t01], segs_arr)
			for cy in [y_bot, y_top]:
				_add_wire_seg_only(Vector3(-hx, cy, 0.0), Vector3(hx, cy, 0.0), segs_arr)
				_add_wire_seg_only(Vector3(0.0, cy, -hz), Vector3(0.0, cy, hz), segs_arr)
		var box_m := BoxMesh.new()
		box_m.size = Vector3(hx * 2.0, maxf(y_top - y_bot, 0.5), hz * 2.0)
		_ensure_shell_preview_node(parent, "ShellPreview", box_m, Vector3(0.0, (y_bot + y_top) * 0.5, 0.0), Vector3.ONE, shell_col)

	_ensure_wire_mesh_node(parent, "Wireframe", _build_wire_ribbon_mesh(segs_arr), core_col, half_w)
	parent.set_meta("wire_segments", PackedVector3Array(segs_arr))

const OPEN_ENV_PALETTE_STOPS: Array = [
	{
		"elev": 1.0,
		"sky_top_color": Color(0.14, 0.22, 0.48),
		"sky_horizon_color": Color(0.88, 0.56, 0.44),
		"sun_color": Color(1.00, 0.62, 0.34),
		"sun_light_color": Color(1.00, 0.68, 0.46),
		"sun_light_energy": 0.85,
		"ambient_color": Color(0.56, 0.48, 0.56),
		"ambient_energy_sky": 0.70,
		"ambient_energy_fast": 0.78,
		"cloud_lit_color": Color(1.00, 0.74, 0.56),
		"cloud_shadow_color": Color(0.46, 0.40, 0.52),
		"horizon_glow_color": Color(1.00, 0.58, 0.32),
		"horizon_glow_strength": 0.95,
	},
	{
		"elev": 10.0,
		"sky_top_color": Color(0.15, 0.31, 0.60),
		"sky_horizon_color": Color(0.86, 0.66, 0.54),
		"sun_color": Color(1.00, 0.76, 0.46),
		"sun_light_color": Color(1.00, 0.80, 0.58),
		"sun_light_energy": 1.10,
		"ambient_color": Color(0.66, 0.60, 0.64),
		"ambient_energy_sky": 0.80,
		"ambient_energy_fast": 0.86,
		"cloud_lit_color": Color(1.00, 0.86, 0.70),
		"cloud_shadow_color": Color(0.56, 0.52, 0.62),
		"horizon_glow_color": Color(1.00, 0.70, 0.40),
		"horizon_glow_strength": 0.82,
	},
	{
		"elev": 45.0,
		"sky_top_color": Color(0.14, 0.40, 0.78),
		"sky_horizon_color": Color(0.68, 0.80, 0.92),
		"sun_color": Color(1.0, 0.95, 0.84),
		"sun_light_color": Color(1.0, 0.96, 0.90),
		"sun_light_energy": 1.35,
		"ambient_color": Color(0.68, 0.78, 0.90),
		"ambient_energy_sky": 0.90,
		"ambient_energy_fast": 0.95,
		"cloud_lit_color": Color(1.0, 0.99, 0.95),
		"cloud_shadow_color": Color(0.68, 0.77, 0.88),
		"horizon_glow_color": Color(1.0, 0.92, 0.78),
		"horizon_glow_strength": 0.18,
	},
	{
		"elev": 90.0,
		"sky_top_color": Color(0.12, 0.44, 0.85),
		"sky_horizon_color": Color(0.66, 0.82, 0.95),
		"sun_color": Color(1.0, 0.98, 0.94),
		"sun_light_color": Color(1.0, 0.99, 0.96),
		"sun_light_energy": 1.45,
		"ambient_color": Color(0.72, 0.82, 0.94),
		"ambient_energy_sky": 0.95,
		"ambient_energy_fast": 1.00,
		"cloud_lit_color": Color(1.0, 1.0, 0.99),
		"cloud_shadow_color": Color(0.72, 0.80, 0.90),
		"horizon_glow_color": Color(0.96, 0.97, 1.0),
		"horizon_glow_strength": 0.05,
	},
	{
		"elev": 130.0,
		"sky_top_color": Color(0.15, 0.39, 0.76),
		"sky_horizon_color": Color(0.74, 0.79, 0.87),
		"sun_color": Color(1.00, 0.92, 0.78),
		"sun_light_color": Color(1.00, 0.93, 0.82),
		"sun_light_energy": 1.30,
		"ambient_color": Color(0.70, 0.74, 0.85),
		"ambient_energy_sky": 0.88,
		"ambient_energy_fast": 0.93,
		"cloud_lit_color": Color(1.00, 0.96, 0.90),
		"cloud_shadow_color": Color(0.66, 0.71, 0.82),
		"horizon_glow_color": Color(1.00, 0.86, 0.66),
		"horizon_glow_strength": 0.30,
	},
	{
		"elev": 160.0,
		"sky_top_color": Color(0.14, 0.26, 0.54),
		"sky_horizon_color": Color(0.88, 0.56, 0.44),
		"sun_color": Color(1.00, 0.64, 0.34),
		"sun_light_color": Color(1.00, 0.68, 0.44),
		"sun_light_energy": 1.05,
		"ambient_color": Color(0.62, 0.52, 0.60),
		"ambient_energy_sky": 0.76,
		"ambient_energy_fast": 0.82,
		"cloud_lit_color": Color(1.00, 0.76, 0.56),
		"cloud_shadow_color": Color(0.48, 0.42, 0.55),
		"horizon_glow_color": Color(1.00, 0.58, 0.30),
		"horizon_glow_strength": 0.92,
	},
	{
		"elev": 172.0,
		"sky_top_color": Color(0.09, 0.16, 0.38),
		"sky_horizon_color": Color(0.68, 0.42, 0.46),
		"sun_color": Color(1.00, 0.52, 0.30),
		"sun_light_color": Color(0.86, 0.58, 0.52),
		"sun_light_energy": 0.75,
		"ambient_color": Color(0.44, 0.39, 0.53),
		"ambient_energy_sky": 0.62,
		"ambient_energy_fast": 0.68,
		"cloud_lit_color": Color(0.94, 0.60, 0.50),
		"cloud_shadow_color": Color(0.34, 0.30, 0.44),
		"horizon_glow_color": Color(1.00, 0.48, 0.28),
		"horizon_glow_strength": 0.95,
	},
	{
		"elev": 180.0,
		"sky_top_color": Color(0.04, 0.07, 0.18),
		"sky_horizon_color": Color(0.24, 0.20, 0.34),
		"sun_color": Color(0.95, 0.48, 0.34),
		"sun_light_color": Color(0.52, 0.50, 0.72),
		"sun_light_energy": 0.50,
		"ambient_color": Color(0.28, 0.28, 0.44),
		"ambient_energy_sky": 0.48,
		"ambient_energy_fast": 0.58,
		"cloud_lit_color": Color(0.62, 0.46, 0.58),
		"cloud_shadow_color": Color(0.20, 0.20, 0.32),
		"horizon_glow_color": Color(0.90, 0.44, 0.34),
		"horizon_glow_strength": 0.62,
	},
]


static func get_cloud_noise_texture() -> ImageTexture:
	if _cached_cloud_noise_tex != null and is_instance_valid(_cached_cloud_noise_tex):
		return _cached_cloud_noise_tex
	const TEX_SZ: int = 256
	var fn_r := FastNoiseLite.new()
	fn_r.noise_type = FastNoiseLite.TYPE_PERLIN
	fn_r.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn_r.fractal_octaves = 4
	fn_r.frequency = 0.014
	fn_r.fractal_gain = 0.52
	fn_r.seed = 101
	var img_r: Image = fn_r.get_seamless_image(TEX_SZ, TEX_SZ, false, false, 0.15, true)

	var fn_g := FastNoiseLite.new()
	fn_g.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn_g.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	fn_g.frequency = 0.024
	fn_g.seed = 202
	var img_g: Image = fn_g.get_seamless_image(TEX_SZ, TEX_SZ, true, false, 0.15, true)

	var fn_b := FastNoiseLite.new()
	fn_b.noise_type = FastNoiseLite.TYPE_PERLIN
	fn_b.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn_b.fractal_octaves = 3
	fn_b.frequency = 0.045
	fn_b.seed = 303
	var img_b: Image = fn_b.get_seamless_image(TEX_SZ, TEX_SZ, false, false, 0.15, true)

	var fn_a := FastNoiseLite.new()
	fn_a.noise_type = FastNoiseLite.TYPE_PERLIN
	fn_a.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	fn_a.fractal_octaves = 4
	fn_a.frequency = 0.020
	fn_a.seed = 404
	var img_a: Image = fn_a.get_seamless_image(TEX_SZ, TEX_SZ, false, false, 0.15, true)

	for ch_img in [img_r, img_g, img_b, img_a]:
		if ch_img.get_format() != Image.FORMAT_L8:
			ch_img.convert(Image.FORMAT_L8)

	var buf_r: PackedByteArray = img_r.get_data()
	var buf_g: PackedByteArray = img_g.get_data()
	var buf_b: PackedByteArray = img_b.get_data()
	var buf_a: PackedByteArray = img_a.get_data()

	var total: int = TEX_SZ * TEX_SZ
	var rgba := PackedByteArray()
	rgba.resize(total * 4)
	for i in range(total):
		var o: int = i * 4
		rgba[o] = buf_r[i]
		rgba[o + 1] = buf_g[i]
		rgba[o + 2] = buf_b[i]
		rgba[o + 3] = buf_a[i]

	var out_img: Image = Image.create_from_data(TEX_SZ, TEX_SZ, false, Image.FORMAT_RGBA8, rgba)
	out_img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(out_img)
	_cached_cloud_noise_tex = tex
	return tex


static func compute_open_env_palette(sun_elevation: float) -> Dictionary:
	var elev: float = clampf(sun_elevation, CustomMapIO.OPEN_ENV_SUN_ELEV_MIN, CustomMapIO.OPEN_ENV_SUN_ELEV_MAX)
	var stop_count: int = OPEN_ENV_PALETTE_STOPS.size()
	if elev <= float(OPEN_ENV_PALETTE_STOPS[0]["elev"]):
		return (OPEN_ENV_PALETTE_STOPS[0] as Dictionary).duplicate()
	if elev >= float(OPEN_ENV_PALETTE_STOPS[stop_count - 1]["elev"]):
		return (OPEN_ENV_PALETTE_STOPS[stop_count - 1] as Dictionary).duplicate()
	for i in range(stop_count - 1):
		var s0: Dictionary = OPEN_ENV_PALETTE_STOPS[i]
		var s1: Dictionary = OPEN_ENV_PALETTE_STOPS[i + 1]
		var e0: float = float(s0["elev"])
		var e1: float = float(s1["elev"])
		if elev <= e1:
			if is_equal_approx(elev, e0):
				return s0.duplicate()
			if is_equal_approx(elev, e1):
				return s1.duplicate()
			var t: float = clampf((elev - e0) / maxf(e1 - e0, 0.0001), 0.0, 1.0)
			return {
				"elev": elev,
				"sky_top_color": (s0["sky_top_color"] as Color).lerp(s1["sky_top_color"] as Color, t),
				"sky_horizon_color": (s0["sky_horizon_color"] as Color).lerp(s1["sky_horizon_color"] as Color, t),
				"sun_color": (s0["sun_color"] as Color).lerp(s1["sun_color"] as Color, t),
				"sun_light_color": (s0["sun_light_color"] as Color).lerp(s1["sun_light_color"] as Color, t),
				"sun_light_energy": lerpf(float(s0["sun_light_energy"]), float(s1["sun_light_energy"]), t),
				"ambient_color": (s0["ambient_color"] as Color).lerp(s1["ambient_color"] as Color, t),
				"ambient_energy_sky": lerpf(float(s0["ambient_energy_sky"]), float(s1["ambient_energy_sky"]), t),
				"ambient_energy_fast": lerpf(float(s0["ambient_energy_fast"]), float(s1["ambient_energy_fast"]), t),
				"cloud_lit_color": (s0["cloud_lit_color"] as Color).lerp(s1["cloud_lit_color"] as Color, t),
				"cloud_shadow_color": (s0["cloud_shadow_color"] as Color).lerp(s1["cloud_shadow_color"] as Color, t),
				"horizon_glow_color": (s0["horizon_glow_color"] as Color).lerp(s1["horizon_glow_color"] as Color, t),
				"horizon_glow_strength": lerpf(float(s0["horizon_glow_strength"]), float(s1["horizon_glow_strength"]), t),
			}
	return (OPEN_ENV_PALETTE_STOPS[3] as Dictionary).duplicate()


func apply_open_world_env_dict(env_dict: Dictionary) -> void:
	open_env = CustomMapIO.normalize_open_env(env_dict)
	apply_open_world_env()


func apply_open_world_env() -> void:
	if world_mode != CustomMapIO.WORLD_MODE_OPEN:
		return
	var env_cfg: Dictionary = CustomMapIO.normalize_open_env(open_env)
	open_env = env_cfg
	var elev: float = float(env_cfg["sun_elevation"])
	var azim: float = float(env_cfg["sun_azimuth"])
	var clouds_en: bool = bool(env_cfg["clouds_enabled"])
	var clouds_mov: bool = bool(env_cfg["clouds_moving"])
	var clouds_dens: float = float(env_cfg["clouds_density"])
	var clouds_seed: int = int(env_cfg["clouds_seed"])

	var pal: Dictionary = compute_open_env_palette(elev)
	var horizon_col: Color = pal["sky_horizon_color"]
	var exact_sun_dir: Vector3 = Basis.from_euler(Vector3(deg_to_rad(-elev), deg_to_rad(azim), 0.0)).z.normalized()

	var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	var shadows_on: bool = bool(ss_fx.shadows_enabled) if (ss_fx and "shadows_enabled" in ss_fx) else true
	var fast_sky: bool = bool(ss_fx.fast_sky_enabled) if (ss_fx and "fast_sky_enabled" in ss_fx) else (not shadows_on)

	var dir_light := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if dir_light:
		dir_light.rotation_degrees = Vector3(-clampf(elev, 5.0, 175.0), azim, 0.0)
		dir_light.light_color = pal["sun_light_color"]
		dir_light.light_energy = 0.0 if no_std_light else float(pal["sun_light_energy"])
		dir_light.shadow_enabled = shadows_on and (not no_std_light) and (elev >= 2.0 and elev <= 178.0)

	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = world_env.environment if world_env else null
	if env:
		env.fog_enabled = not no_std_light
		env.fog_light_color = horizon_col
		if fast_sky:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.10, 0.12, 0.16) if no_std_light else (pal["ambient_color"] as Color)
			env.ambient_light_energy = 0.15 if no_std_light else float(pal["ambient_energy_fast"])
			env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		else:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			env.ambient_light_energy = 0.15 if no_std_light else float(pal["ambient_energy_sky"])

		if env.sky and env.sky.sky_material is ShaderMaterial:
			var smat := env.sky.sky_material as ShaderMaterial
			smat.set_shader_parameter("sky_top_color", pal["sky_top_color"])
			smat.set_shader_parameter("sky_horizon_color", horizon_col)
			smat.set_shader_parameter("ground_below_color", horizon_col)
			smat.set_shader_parameter("sun_color", pal["sun_color"])
			smat.set_shader_parameter("sun_dir_world", exact_sun_dir)
			smat.set_shader_parameter("horizon_glow_color", pal["horizon_glow_color"])
			smat.set_shader_parameter("horizon_glow_strength", float(pal["horizon_glow_strength"]))
			smat.set_shader_parameter("cloud_lit_color", pal["cloud_lit_color"])
			smat.set_shader_parameter("cloud_shadow_color", pal["cloud_shadow_color"])
			smat.set_shader_parameter("night_mode", 1.0 if no_std_light else 0.0)
			smat.set_shader_parameter("fast_sky", fast_sky)
			smat.set_shader_parameter("cloud_noise_tex", get_cloud_noise_texture())
			smat.set_shader_parameter("clouds_enabled", clouds_en)
			smat.set_shader_parameter("cloud_density", clouds_dens)
			smat.set_shader_parameter("cloud_speed", 0.0045 if clouds_mov else 0.0)
			if clouds_seed == 0:
				smat.set_shader_parameter("cloud_seed_offset", Vector2.ZERO)
				smat.set_shader_parameter("cloud_rot_angle", 0.0)
			else:
				var s_f: float = float(clouds_seed)
				var off_x: float = fposmod(s_f * 0.61803399, 1.0)
				var off_y: float = fposmod(s_f * 0.38196601 + 0.17, 1.0)
				var rot_a: float = fposmod(s_f * 2.3999632, TAU)
				smat.set_shader_parameter("cloud_seed_offset", Vector2(off_x, off_y))
				smat.set_shader_parameter("cloud_rot_angle", rot_a)

	_open_horizon_color = horizon_col
	_open_night_mode = 1.0 if no_std_light else 0.0
	_sync_open_floor_shader_params()


func _build_open_world_lighting() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/flat_world_sky.gdshader")
	sky_mat.set_shader_parameter("cloud_noise_tex", get_cloud_noise_texture())
	var sky := Sky.new()
	sky.sky_material = sky_mat
	# Инкрементальное обновление Radiance вместо полного пересчёта 6 граней каждый кадр
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.66, 0.80, 0.93)
	env.fog_depth_begin = 2000.0
	env.fog_depth_end = 4600.0
	env.fog_sky_affect = 0.0

	var light = DirectionalLight3D.new()
	light.name = "DirectionalLight3D"
	light.shadow_enabled = false
	light.directional_shadow_max_distance = 160.0
	light.light_energy = 1.35
	light.light_color = Color(1.0, 0.97, 0.92)
	light.light_specular = 0.35
	light.rotation_degrees = Vector3(-90.0, 32.0, 0.0)
	add_child(light)

	var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss_fx:
		if ss_fx.has_signal("display_settings_changed") and not ss_fx.display_settings_changed.is_connected(_on_display_settings_changed):
			ss_fx.display_settings_changed.connect(_on_display_settings_changed)
		if ss_fx.has_signal("zone_settings_changed") and not ss_fx.zone_settings_changed.is_connected(_on_zone_settings_changed):
			ss_fx.zone_settings_changed.connect(_on_zone_settings_changed)

	var world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	_apply_graphics_settings()

func _bind_zone_settings_signal() -> void:
	var ss_z: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss_z and ss_z.has_signal("zone_settings_changed") and not ss_z.zone_settings_changed.is_connected(_on_zone_settings_changed):
		ss_z.zone_settings_changed.connect(_on_zone_settings_changed)

func _on_zone_settings_changed() -> void:
	apply_zone_settings_to_material()

func _is_potato_preset() -> bool:
	var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss_fx == null:
		return false
	if ss_fx.has_method("is_potato_preset"):
		return bool(ss_fx.is_potato_preset())
	if "graphics_quality_preset" in ss_fx:
		return int(ss_fx.get("graphics_quality_preset")) == 5
	return false

func _sync_surface_simple_grid(mat: Material, potato: bool) -> void:
	if not (mat is ShaderMaterial):
		return
	var sm := mat as ShaderMaterial
	if sm.shader == null:
		return
	var spath: String = sm.shader.resource_path
	if spath.ends_with("flat_world_ground.gdshader") or spath.ends_with("arena_grid.gdshader"):
		sm.set_shader_parameter("simple_grid", potato)

func apply_zone_settings_to_material() -> void:
	if _plasma_bounds_mat == null or not is_instance_valid(_plasma_bounds_mat):
		return
	var ss_z: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	var z_col: Color = Color(0.12, 0.48, 0.92, 1.0)
	var z_alpha: float = 0.28
	var z_vis_dist: float = 0.0
	var z_always: bool = false
	if ss_z != null:
		if "zone_color" in ss_z:
			z_col = Color(ss_z.zone_color.r, ss_z.zone_color.g, ss_z.zone_color.b, 1.0)
		if "zone_alpha" in ss_z:
			z_alpha = clampf(float(ss_z.zone_alpha), 0.15, 1.0)
		if "zone_vis_distance" in ss_z:
			z_vis_dist = float(ss_z.zone_vis_distance)
		if "zone_always_visible" in ss_z:
			z_always = bool(ss_z.zone_always_visible)
	var eff_far: float = clampf(z_vis_dist, 5.0, 250.0) if z_vis_dist > 0.01 else clampf(bounds_fade_dist, 5.0, 60.0)
	_plasma_bounds_mat.set_shader_parameter("zone_color", z_col)
	_plasma_bounds_mat.set_shader_parameter("alpha_base", z_alpha)
	_plasma_bounds_mat.set_shader_parameter("fade_near", 3.0)
	_plasma_bounds_mat.set_shader_parameter("fade_far", eff_far)
	_plasma_bounds_mat.set_shader_parameter("always_visible", 1.0 if z_always else 0.0)
	_plasma_bounds_mat.set_shader_parameter("simple_mode", _is_potato_preset())

func _on_display_settings_changed() -> void:
	_apply_graphics_settings()

func _apply_graphics_settings() -> void:
	var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	var shadows_on: bool = bool(ss_fx.shadows_enabled) if (ss_fx and "shadows_enabled" in ss_fx) else true
	var glow_on: bool = bool(ss_fx.glow_enabled) if (ss_fx and "glow_enabled" in ss_fx) else shadows_on
	var fast_sky: bool = bool(ss_fx.fast_sky_enabled) if (ss_fx and "fast_sky_enabled" in ss_fx) else (not shadows_on)
	var low_gpu: bool = ss_fx.is_low_gpu_mode() if (ss_fx and ss_fx.has_method("is_low_gpu_mode")) else (not shadows_on)
	var esports: bool = ss_fx.is_esports_preset() if (ss_fx and ss_fx.has_method("is_esports_preset")) else false
	var potato: bool = _is_potato_preset()
	var gfx_tier: int = int(ss_fx.get_graphics_tier()) if (ss_fx and ss_fx.has_method("get_graphics_tier")) else (0 if low_gpu else 2)
	var ap_allowed: bool = ss_fx.is_anti_pattern_allowed() if (ss_fx and ss_fx.has_method("is_anti_pattern_allowed")) else (gfx_tier >= 2)
	TextureLib.set_anti_pattern_allowed(ap_allowed)
	var fl_node := _open_floor_mesh if (_open_floor_mesh != null and is_instance_valid(_open_floor_mesh)) else get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
	if fl_node != null and fl_node.material_override is ShaderMaterial:
		var fl_sm := fl_node.material_override as ShaderMaterial
		if fl_sm.has_meta("want_anti_pattern"):
			fl_sm.set_shader_parameter("use_anti_pattern", bool(fl_sm.get_meta("want_anti_pattern", true)) and ap_allowed)
		_sync_surface_simple_grid(fl_sm, potato)
	var geom_node := get_node_or_null("Geometry")
	if geom_node:
		for surf_name in ["Floor", "WallPosX", "WallNegX", "WallPosZ", "WallNegZ"]:
			var surf_mi := geom_node.get_node_or_null("%s/MeshInstance3D" % surf_name) as MeshInstance3D
			if surf_mi:
				var active_mat: Material = surf_mi.get_active_material(0)
				if active_mat != null:
					_sync_surface_simple_grid(active_mat, potato)
	if _plasma_bounds_mat != null and is_instance_valid(_plasma_bounds_mat):
		_plasma_bounds_mat.set_shader_parameter("simple_mode", potato)
	var open_far: float = 4800.0
	if not editor_mode and ss_fx and ss_fx.has_method("get_open_world_camera_far"):
		open_far = float(ss_fx.get_open_world_camera_far())
	_target_open_far = open_far

	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env: Environment = world_env.environment if world_env else null
	var dir_light := get_node_or_null("DirectionalLight3D") as DirectionalLight3D

	if env:
		env.glow_enabled = glow_on

	if world_mode == CustomMapIO.WORLD_MODE_OPEN:
		if env:
			var fog_begin: float = 2000.0
			var fog_end: float = 4600.0
			if _target_open_far <= 1300.0:
				fog_begin = 600.0
				fog_end = 1150.0
			elif _target_open_far <= 1900.0:
				fog_begin = 900.0
				fog_end = 1700.0
			elif _target_open_far <= 2600.0:
				fog_begin = 1200.0
				fog_end = 2250.0
			elif _target_open_far <= 3800.0:
				fog_begin = 1600.0
				fog_end = 3300.0
			_open_fog_begin = fog_begin
			_open_fog_end = fog_end
			env.fog_depth_begin = fog_begin
			env.fog_depth_end = fog_end

		if dir_light and shadows_on and not no_std_light:
			if gfx_tier <= 1:
				dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				dir_light.directional_shadow_max_distance = 80.0
				dir_light.directional_shadow_blend_splits = false
			else:
				dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				dir_light.directional_shadow_max_distance = 160.0
		apply_open_world_env()
	else:
		if _arena_ceiling_mat:
			_arena_ceiling_mat.set_shader_parameter("fast_sky", fast_sky)
		for cl in _ceiling_lights:
			if is_instance_valid(cl):
				cl.visible = (not low_gpu) and (not no_std_light)
		if not no_std_light:
			if env:
				env.ambient_light_energy = 1.85 if low_gpu else 1.5
			if dir_light:
				dir_light.light_energy = 1.2 if low_gpu else 1.1

	for pl in _goal_pocket_lights:
		if is_instance_valid(pl):
			pl.visible = (not low_gpu)
	for rl in _goal_ring_lights:
		if is_instance_valid(rl):
			rl.visible = (not potato) and ((not esports) or no_std_light)

func _exit_tree() -> void:
	var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss_fx:
		if ss_fx.has_signal("display_settings_changed") and ss_fx.display_settings_changed.is_connected(_on_display_settings_changed):
			ss_fx.display_settings_changed.disconnect(_on_display_settings_changed)
		if ss_fx.has_signal("zone_settings_changed") and ss_fx.zone_settings_changed.is_connected(_on_zone_settings_changed):
			ss_fx.zone_settings_changed.disconnect(_on_zone_settings_changed)

func switch_world_mode(new_mode: String, data: Dictionary) -> void:
	apply_custom_world_config(data)
	world_mode = CustomMapIO.WORLD_MODE_OPEN if new_mode == CustomMapIO.WORLD_MODE_OPEN else CustomMapIO.WORLD_MODE_ARENA
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"MAP", "arena_world_mode_switched", {"world_mode": world_mode})
	var obs_saved: Array[Node] = []
	var old_obs := get_node_or_null("Geometry/Obstacles")
	if old_obs:
		for ch in old_obs.get_children():
			old_obs.remove_child(ch)
			obs_saved.append(ch)
	for n_name in ["Geometry", "WorldEnvironment", "DirectionalLight3D", "OpenBounds"]:
		var nd := get_node_or_null(n_name)
		if nd:
			nd.name = n_name + "_old"
			nd.queue_free()
	_build_arena()
	var new_obs := get_node_or_null("Geometry/Obstacles")
	if new_obs:
		for ch in obs_saved:
			new_obs.add_child(ch)
	if no_std_light:
		var dl_n := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
		if dl_n:
			dl_n.light_energy = 0.0
		var we_n := get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we_n and we_n.environment:
			we_n.environment.ambient_light_energy = 0.15
		sync_open_world_night_mode(true)

func sync_open_world_night_mode(is_night: bool) -> void:
	if world_mode != CustomMapIO.WORLD_MODE_OPEN:
		return
	no_std_light = is_night
	apply_open_world_env()

func _build_arena() -> void:
	_ceiling_lights.clear()
	_arena_ceiling_mat = null
	var geom = Node3D.new()
	geom.name = "Geometry"
	add_child(geom)

	if world_mode == CustomMapIO.WORLD_MODE_OPEN:
		_build_open_world_floor(geom)
		_build_open_world_lighting()
		var obs_open = Node3D.new()
		obs_open.name = "Obstacles"
		geom.add_child(obs_open)
		return

	var shader = load("res://shaders/arena_grid.gdshader")
	var shader_clouds = load("res://shaders/ceiling_clouds.gdshader")

	# ÐžÑÐ²ÐµÑ‚Ð»Ñ‘Ð½Ð½Ñ‹Ðµ Ð±Ð°Ð·Ð¾Ð²Ñ‹Ðµ Ñ†Ð²ÐµÑ‚Ð° (T5.1)
	var mat_floor = ShaderMaterial.new()
	mat_floor.shader = shader
	mat_floor.set_shader_parameter("base_color", Color(0.20, 0.21, 0.25))
	mat_floor.set_shader_parameter("line_color", Color(0.35, 0.40, 0.50))
	mat_floor.set_shader_parameter("major_line_color", Color(0.60, 0.70, 0.85))

	var mat_ceiling = ShaderMaterial.new()
	mat_ceiling.shader = shader_clouds
	_arena_ceiling_mat = mat_ceiling

	var mat_wall_x = ShaderMaterial.new()
	mat_wall_x.shader = shader
	mat_wall_x.set_shader_parameter("base_color", Color(0.23, 0.24, 0.28))
	mat_wall_x.set_shader_parameter("line_color", Color(0.35, 0.40, 0.50))
	mat_wall_x.set_shader_parameter("major_line_color", Color(0.55, 0.65, 0.80))

	var mat_wall_neg_z = mat_wall_x
	var mat_wall_pos_z = mat_wall_x
	CustomMapIO.set_active_arena_size(arena_size)

	var X: float = arena_size.x
	var Y: float = arena_size.y
	var Z: float = arena_size.z
	var T: float = WALL_T

	# ÐŸÐ¾Ð», Ð¿Ð¾Ñ‚Ð¾Ð»Ð¾Ðº, Ð±Ð¾ÐºÐ¾Ð²Ñ‹Ðµ Ð¸ Ñ‚Ð¾Ñ€Ñ†ÐµÐ²Ñ‹Ðµ ÑÑ‚ÐµÐ½Ñ‹
	_create_slab(geom, "Floor", Vector3(X + 2.0 * T, T, Z + 2.0 * T), Vector3(0.0, -T / 2.0, 0.0), mat_floor)
	_create_slab(geom, "Ceiling", Vector3(X + 2.0 * T, T, Z + 2.0 * T), Vector3(0.0, Y + T / 2.0, 0.0), mat_ceiling)
	_create_slab(geom, "WallPosX", Vector3(T, Y, Z + 2.0 * T), Vector3(X / 2.0 + T / 2.0, Y / 2.0, 0.0), mat_wall_x)
	_create_slab(geom, "WallNegX", Vector3(T, Y, Z + 2.0 * T), Vector3(-(X / 2.0 + T / 2.0), Y / 2.0, 0.0), mat_wall_x)
	_create_slab(geom, "WallNegZ", Vector3(X + 2.0 * T, Y, T), Vector3(0.0, Y / 2.0, -(Z / 2.0 + T / 2.0)), mat_wall_neg_z)
	_create_slab(geom, "WallPosZ", Vector3(X + 2.0 * T, Y, T), Vector3(0.0, Y / 2.0, Z / 2.0 + T / 2.0), mat_wall_pos_z)

	# ÐžÐºÑ€ÑƒÐ¶ÐµÐ½Ð¸Ðµ Ð¸ ÑÐ²ÐµÑ‚ (T5.1)
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.85, 0.95)
	env.ambient_light_energy = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.05

	# Ð¡Ð²ÐµÑ‡ÐµÐ½Ð¸Ðµ (glow) Ð¾Ñ‚ÐºÐ»ÑŽÑ‡Ð°ÐµÑ‚ÑÑ Ð½Ð° Â«ÐÐ¸Ð·ÐºÐ¸Ñ…Â» Ð½Ð°ÑÑ‚Ñ€Ð¾Ð¹ÐºÐ°Ñ… Ð´Ð»Ñ ÑÐ»Ð°Ð±Ñ‹Ñ… ÐŸÐš
	var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss_fx:
		if ss_fx.has_signal("display_settings_changed") and not ss_fx.display_settings_changed.is_connected(_on_display_settings_changed):
			ss_fx.display_settings_changed.connect(_on_display_settings_changed)

	var world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var light = DirectionalLight3D.new()
	light.name = "DirectionalLight3D"
	light.shadow_enabled = false
	light.light_energy = 1.1
	light.light_specular = 0.3
	light.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	add_child(light)

	# 6 Ð¿Ð¾Ñ‚Ð¾Ð»Ð¾Ñ‡Ð½Ñ‹Ñ… Ð»Ð°Ð¼Ð¿ OmniLight3D (T5.1)
	var cl_y: float = maxf(19.0, Y - 5.0)
	var ceiling_light_positions: Array[Vector3] = [
		Vector3(-14.0, cl_y, -32.0),
		Vector3(14.0, cl_y, -32.0),
		Vector3(-14.0, cl_y, 0.0),
		Vector3(14.0, cl_y, 0.0),
		Vector3(-14.0, cl_y, 32.0),
		Vector3(14.0, cl_y, 32.0)
	]
	for idx in range(ceiling_light_positions.size()):
		var cl = OmniLight3D.new()
		cl.name = "CeilingLight_%d" % (idx + 1)
		cl.light_color = Color(0.85, 0.90, 1.0)
		cl.omni_range = 36.0
		cl.light_energy = 0.8
		cl.light_specular = 0.2
		cl.shadow_enabled = false
		cl.position = ceiling_light_positions[idx]
		geom.add_child(cl)
		_ceiling_lights.append(cl)
	_apply_graphics_settings()

	# ÐŸÑ€ÐµÐ¿ÑÑ‚ÑÑ‚Ð²Ð¸Ñ Ð¸ Ð¿ÑŒÐµÐ´ÐµÑÑ‚Ð°Ð»Ñ‹ (T5.3, T5.4, T5.5)
	var obstacles = Node3D.new()
	obstacles.name = "Obstacles"
	geom.add_child(obstacles)
	if preview_only and custom_mode:
		return

	# ÐŸÑ€ÐµÐ¿ÑÑ‚ÑÑ‚Ð²Ð¸Ñ (T5.5, v0.7 P1, P2)
	# 1. Block_ (Ð¿Ð°Ñ€ÑÑ‰Ð¸Ðµ Ð±Ð»Ð¾ÐºÐ¸ 3x3x3)
	_create_slab(obstacles, "Block_1", Vector3(3.0, 3.0, 3.0), Vector3(-12.0, 6.0, -10.0))
	_create_slab(obstacles, "Block_2", Vector3(3.0, 3.0, 3.0), Vector3(12.0, 6.0, -10.0))
	_create_slab(obstacles, "Block_3", Vector3(3.0, 3.0, 3.0), Vector3(-12.0, 6.0, 10.0))
	_create_slab(obstacles, "Block_4", Vector3(3.0, 3.0, 3.0), Vector3(12.0, 6.0, 10.0))

	# 2. Roof_ (Ð¿Ð»Ð¸Ñ‚Ñ‹-ÐºÑ€Ñ‹ÑˆÐ¸ 6x0.6x6)
	_create_slab(obstacles, "Roof_1", Vector3(6.0, 0.6, 6.0), Vector3(-9.0, 13.0, -28.0))
	_create_slab(obstacles, "Roof_2", Vector3(6.0, 0.6, 6.0), Vector3(9.0, 13.0, -28.0))
	_create_slab(obstacles, "Roof_3", Vector3(6.0, 0.6, 6.0), Vector3(-9.0, 13.0, 28.0))
	_create_slab(obstacles, "Roof_4", Vector3(6.0, 0.6, 6.0), Vector3(9.0, 13.0, 28.0))

	# 3. HangPillar_ (ÐºÐ¾Ð»Ð¾Ð½Ð½Ñ‹ Ñ Ð¿Ð¾Ñ‚Ð¾Ð»ÐºÐ° 1.5x9x1.5)
	_create_slab(obstacles, "HangPillar_1", Vector3(1.5, 9.0, 1.5), Vector3(-5.0, 20.5, -20.0))
	_create_slab(obstacles, "HangPillar_2", Vector3(1.5, 9.0, 1.5), Vector3(5.0, 20.5, -20.0))
	_create_slab(obstacles, "HangPillar_3", Vector3(1.5, 9.0, 1.5), Vector3(-5.0, 20.5, 20.0))
	_create_slab(obstacles, "HangPillar_4", Vector3(1.5, 9.0, 1.5), Vector3(5.0, 20.5, 20.0))

	# 4. LowWall_ (Ð½Ð¸Ð·ÐºÐ¸Ðµ Ð±Ð°Ñ€ÑŒÐµÑ€Ñ‹ 0.8x3x10)
	_create_slab(obstacles, "LowWall_1", Vector3(0.8, 3.0, 10.0), Vector3(-8.0, 1.5, 0.0))
	_create_slab(obstacles, "LowWall_2", Vector3(0.8, 3.0, 10.0), Vector3(8.0, 1.5, 0.0))

	# 5. PortalFrame_ (Ñ€Ð°Ð¼Ñ‹-Ð²Ð¾Ñ€Ð¾Ñ‚Ð°, Ñ†ÐµÐ½Ñ‚Ñ€ (0, 8, Â±26), Ð¿Ñ€Ð¾Ñ‘Ð¼ 5x5, Ñ‚Ð¾Ð»Ñ‰Ð¸Ð½Ð° 0.6, Ð³Ð»ÑƒÐ±Ð¸Ð½Ð° 0.6)
	_create_portal_frame(obstacles, "PortalFrame_1", Vector3(0.0, 8.0, -26.0), Vector2(5.0, 5.0), 0.6, 0.6)
	_create_portal_frame(obstacles, "PortalFrame_2", Vector3(0.0, 8.0, 26.0), Vector2(5.0, 5.0), 0.6, 0.6)

	# 6. SideFinLow_ (Ð½Ð¸Ð·ÐºÐ¸Ðµ Ð±Ð¾ÐºÐ¾Ð²Ñ‹Ðµ Ð¿Ð»Ð°Ð²Ð½Ð¸ÐºÐ¸, 4.2x9.0x0.6, v0.7 P2)
	_create_slab(obstacles, "SideFinLow_1", Vector3(4.2, 9.0, 0.6), Vector3(-28.1, 4.5, -14.0))
	_create_slab(obstacles, "SideFinLow_2", Vector3(4.2, 9.0, 0.6), Vector3(28.1, 4.5, -14.0))
	_create_slab(obstacles, "SideFinLow_3", Vector3(4.2, 9.0, 0.6), Vector3(-28.1, 4.5, 14.0))
	_create_slab(obstacles, "SideFinLow_4", Vector3(4.2, 9.0, 0.6), Vector3(28.1, 4.5, 14.0))

	# 7. SideFinHigh_ (Ð²Ñ‹ÑÐ¾ÐºÐ¸Ðµ Ð±Ð¾ÐºÐ¾Ð²Ñ‹Ðµ Ð¿Ð»Ð°Ð²Ð½Ð¸ÐºÐ¸, 4.2x9.0x0.6, v0.7 P2)
	_create_slab(obstacles, "SideFinHigh_1", Vector3(4.2, 9.0, 0.6), Vector3(-28.1, 20.5, -34.0))
	_create_slab(obstacles, "SideFinHigh_2", Vector3(4.2, 9.0, 0.6), Vector3(28.1, 20.5, -34.0))
	_create_slab(obstacles, "SideFinHigh_3", Vector3(4.2, 9.0, 0.6), Vector3(-28.1, 20.5, 34.0))
	_create_slab(obstacles, "SideFinHigh_4", Vector3(4.2, 9.0, 0.6), Vector3(28.1, 20.5, 34.0))

	# 8. EndBeam_ (Ð±Ð°Ð»ÐºÐ¸ Ñƒ Ñ‚Ð¾Ñ€Ñ†Ð¾Ð², 10.0x0.8x0.8, v0.7 P2)
	_create_slab(obstacles, "EndBeam_1", Vector3(10.0, 0.8, 0.8), Vector3(-20.0, 12.0, -46.0))
	_create_slab(obstacles, "EndBeam_2", Vector3(10.0, 0.8, 0.8), Vector3(20.0, 12.0, -46.0))
	_create_slab(obstacles, "EndBeam_3", Vector3(10.0, 0.8, 0.8), Vector3(-20.0, 12.0, 46.0))
	_create_slab(obstacles, "EndBeam_4", Vector3(10.0, 0.8, 0.8), Vector3(20.0, 12.0, 46.0))

	# 9. PortalFrame_3..6 (Ð¼Ð°Ð»Ñ‹Ðµ Ñ€Ð°Ð¼Ñ‹-Ð²Ð¾Ñ€Ð¾Ñ‚Ð°, Ð¿Ñ€Ð¾Ñ‘Ð¼ 4.0x4.0, Ñ‚Ð¾Ð»Ñ‰Ð¸Ð½Ð° 0.6, Ð³Ð»ÑƒÐ±Ð¸Ð½Ð° 0.6, v0.7 P2)
	_create_portal_frame(obstacles, "PortalFrame_3", Vector3(-22.0, 8.0, -6.0), Vector2(4.0, 4.0), 0.6, 0.6)
	_create_portal_frame(obstacles, "PortalFrame_4", Vector3(22.0, 8.0, -6.0), Vector2(4.0, 4.0), 0.6, 0.6)
	_create_portal_frame(obstacles, "PortalFrame_5", Vector3(-22.0, 8.0, 6.0), Vector2(4.0, 4.0), 0.6, 0.6)
	_create_portal_frame(obstacles, "PortalFrame_6", Vector3(22.0, 8.0, 6.0), Vector2(4.0, 4.0), 0.6, 0.6)

	# 10. CenterBar_1..2 (Ð±Ð°Ð»ÐºÐ¸ Ð½Ð°Ð´ Ñ†ÐµÐ½Ñ‚Ñ€Ð¾Ð¼, 10.0x0.8x0.8, v0.7 P2)
	_create_slab(obstacles, "CenterBar_1", Vector3(10.0, 0.8, 0.8), Vector3(0.0, 11.5, -18.0))
	_create_slab(obstacles, "CenterBar_2", Vector3(10.0, 0.8, 0.8), Vector3(0.0, 11.5, 18.0))

	# 11. TiltPlate_1..4 (Ð½Ð°ÐºÐ»Ð¾Ð½Ð½Ñ‹Ðµ Ð¿Ð»Ð¸Ñ‚Ñ‹, 6.0x0.5x3.0, v0.7 P2)
	var tp1 = _create_slab(obstacles, "TiltPlate_1", Vector3(6.0, 0.5, 3.0), Vector3(-16.0, 9.0, -38.0))
	tp1.rotation_degrees.y = 30.0
	var tp2 = _create_slab(obstacles, "TiltPlate_2", Vector3(6.0, 0.5, 3.0), Vector3(16.0, 9.0, -38.0))
	tp2.rotation_degrees.y = -30.0
	var tp3 = _create_slab(obstacles, "TiltPlate_3", Vector3(6.0, 0.5, 3.0), Vector3(-16.0, 9.0, 38.0))
	tp3.rotation_degrees.y = -30.0
	var tp4 = _create_slab(obstacles, "TiltPlate_4", Vector3(6.0, 0.5, 3.0), Vector3(16.0, 9.0, 38.0))
	tp4.rotation_degrees.y = 30.0

	# 12. FloorPost_1..4 (ÑÑ‚Ð¾Ð¹ÐºÐ¸ Ñƒ ÑÑ‚ÐµÐ½, 0.8x6.0x0.8, v0.7 P2)
	_create_slab(obstacles, "FloorPost_1", Vector3(0.8, 6.0, 0.8), Vector3(-26.0, 3.0, -24.0))
	_create_slab(obstacles, "FloorPost_2", Vector3(0.8, 6.0, 0.8), Vector3(26.0, 3.0, -24.0))
	_create_slab(obstacles, "FloorPost_3", Vector3(0.8, 6.0, 0.8), Vector3(-26.0, 3.0, 24.0))
	_create_slab(obstacles, "FloorPost_4", Vector3(0.8, 6.0, 0.8), Vector3(26.0, 3.0, 24.0))


## Ð‘ÐµÐ»Ñ‹Ð¹ Ñ„ÑƒÑ‚ÑƒÑ€Ð¸ÑÑ‚Ð¸Ñ‡ÐµÑÐºÐ¸Ð¹ Ð¼Ð°Ñ‚ÐµÑ€Ð¸Ð°Ð» Ð¿Ð°Ð½ÐµÐ»ÐµÐ¹ Ð´Ð»Ñ Ð¿Ñ€ÐµÐ¿ÑÑ‚ÑÑ‚Ð²Ð¸Ð¹ (Ð¢Ð— v0.7 P1)
func _make_panel_material(box_size: Vector3 = Vector3.ZERO) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/facility_panel.gdshader")
	m.set_shader_parameter("box_half_size", box_size * 0.5)
	return m


## ÐŸÑŒÐµÐ´ÐµÑÑ‚Ð°Ð» Ð´Ð»Ñ Ð¼ÑÑ‡Ð° (T5.4, v0.7 P1): Ñ†Ð¸Ð»Ð¸Ð½Ð´Ñ€Ð¸Ñ‡ÐµÑÐºÐ°Ñ ÐºÐ¾Ð»Ð¾Ð½Ð½Ð° Ð¸ Ð¼Ð°Ñ‚Ð¾Ð²Ð°Ñ Ð±ÐµÐ»Ð°Ñ Ð¿Ð»Ð¾Ñ‰Ð°Ð´ÐºÐ° (ÑÐ»Ð¾Ð¹ 2)
func _create_pedestal(parent: Node, p_name: String, pos: Vector3, mat_override: Material = null) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.name = p_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	# ÐšÐ¾Ð»Ð¾Ð½Ð½Ð°: CylinderMesh (Ñ€Ð°Ð´Ð¸ÑƒÑ 0.5, Ð²Ñ‹ÑÐ¾Ñ‚Ð° 6.9, Ñ†ÐµÐ½Ñ‚Ñ€ y = 3.45)
	var col_mesh_inst = MeshInstance3D.new()
	col_mesh_inst.name = "ColumnMesh"
	col_mesh_inst.layers = 2
	col_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var cyl_mesh = CylinderMesh.new()
	cyl_mesh.top_radius = 0.5
	cyl_mesh.bottom_radius = 0.5
	cyl_mesh.height = 6.9
	cyl_mesh.material = mat_override if mat_override != null else _make_panel_material()
	col_mesh_inst.mesh = cyl_mesh
	col_mesh_inst.position = Vector3(0.0, 3.45, 0.0)
	body.add_child(col_mesh_inst)

	var col_shape = CollisionShape3D.new()
	col_shape.name = "ColumnShape"
	var cyl_shape = CylinderShape3D.new()
	cyl_shape.radius = 0.5
	cyl_shape.height = 6.9
	col_shape.shape = cyl_shape
	col_shape.position = Vector3(0.0, 3.45, 0.0)
	body.add_child(col_shape)

	# Ð”Ð¸ÑÐº-Ð¿Ð»Ð¾Ñ‰Ð°Ð´ÐºÐ° ÑÐ²ÐµÑ€Ñ…Ñƒ: Ñ€Ð°Ð´Ð¸ÑƒÑ 0.9, Ð²Ñ‹ÑÐ¾Ñ‚Ð° 0.15, Ñ†ÐµÐ½Ñ‚Ñ€ y = 6.975 (v0.7: Ð¼Ð°Ñ‚Ð¾Ð²Ñ‹Ð¹ Ð±ÐµÐ»Ñ‹Ð¹, Ð±ÐµÐ· ÑÐ¼Ð¸ÑÑÐ¸Ð¸)
	var mat_cap = StandardMaterial3D.new()
	mat_cap.albedo_color = Color(0.92, 0.93, 0.95)
	mat_cap.roughness = 0.5
	mat_cap.metallic = 0.0
	mat_cap.emission_enabled = false

	# Ð§Ñ‘Ñ€Ð½Ñ‹Ð¹ ÐºÐ¾Ð½Ñ‚ÑƒÑ€-Ð¾ÐºÐ°Ð½Ñ‚Ð¾Ð²ÐºÐ° Ð²Ð¾ÐºÑ€ÑƒÐ³ Ð¿Ð»Ð¾Ñ‰Ð°Ð´ÐºÐ¸ Ð¿Ð¾Ð´Ð½Ð¾ÑÐ°
	var mat_outline = StandardMaterial3D.new()
	mat_outline.albedo_color = Color(0.08, 0.08, 0.1)
	mat_outline.roughness = 0.9
	mat_outline.metallic = 0.0
	var outline_mesh_inst = MeshInstance3D.new()
	outline_mesh_inst.name = "CapOutlineMesh"
	outline_mesh_inst.layers = 2
	outline_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var outline_mesh = CylinderMesh.new()
	outline_mesh.top_radius = 0.93
	outline_mesh.bottom_radius = 0.93
	outline_mesh.height = 0.154
	outline_mesh.material = mat_outline
	outline_mesh_inst.mesh = outline_mesh
	outline_mesh_inst.position = Vector3(0.0, 6.975, 0.0)
	body.add_child(outline_mesh_inst)

	var cap_mesh_inst = MeshInstance3D.new()
	cap_mesh_inst.name = "CapMesh"
	cap_mesh_inst.layers = 2
	cap_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var cap_mesh = CylinderMesh.new()
	cap_mesh.top_radius = 0.9
	cap_mesh.bottom_radius = 0.9
	cap_mesh.height = 0.15
	cap_mesh.material = mat_cap
	cap_mesh_inst.mesh = cap_mesh
	cap_mesh_inst.position = Vector3(0.0, 6.975, 0.0)
	body.add_child(cap_mesh_inst)

	var cap_shape = CollisionShape3D.new()
	cap_shape.name = "CapShape"
	var cap_cshape = CylinderShape3D.new()
	cap_cshape.radius = 0.9
	cap_cshape.height = 0.15
	cap_shape.shape = cap_cshape
	cap_shape.position = Vector3(0.0, 6.975, 0.0)
	body.add_child(cap_shape)

	parent.add_child(body)
	return body


## Ð Ð°Ð¼Ð° Ð¿Ð¾Ñ€Ñ‚Ð°Ð»Ð° Ð¸Ð· 4 Ð¿Ð»Ð¸Ñ‚ (T5.5)
func _create_portal_frame(parent: Node, frame_name: String, center: Vector3, opening: Vector2, thick: float, depth: float, mat: Material = null) -> Node3D:
	var body: Node3D = Node3D.new() if preview_only else StaticBody3D.new()
	body.name = frame_name
	body.position = center
	if body is StaticBody3D:
		body.collision_layer = 1
		body.collision_mask = 0

	var tb_size = Vector3(opening.x + 2.0 * thick, thick, depth)
	var top_pos = Vector3(0.0, opening.y * 0.5 + thick * 0.5, 0.0)
	var bot_pos = Vector3(0.0, -(opening.y * 0.5 + thick * 0.5), 0.0)
	_add_frame_part(body, tb_size, top_pos, mat)
	_add_frame_part(body, tb_size, bot_pos, mat)

	var lr_size = Vector3(thick, opening.y, depth)
	var left_pos = Vector3(-(opening.x * 0.5 + thick * 0.5), 0.0, 0.0)
	var right_pos = Vector3(opening.x * 0.5 + thick * 0.5, 0.0, 0.0)
	_add_frame_part(body, lr_size, left_pos, mat)
	_add_frame_part(body, lr_size, right_pos, mat)

	parent.add_child(body)
	return body


func _add_frame_part(body: Node3D, part_size: Vector3, part_pos: Vector3, mat: Material = null) -> void:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = part_size
	bm.material = mat if mat != null else _make_panel_material(part_size)
	mi.mesh = bm
	mi.position = part_pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(mi)

	if not preview_only:
		var cs = CollisionShape3D.new()
		var bs = BoxShape3D.new()
		bs.size = part_size
		cs.shape = bs
		cs.position = part_pos
		body.add_child(cs)


func _create_slab(parent: Node, slab_name: String, slab_size: Vector3, slab_pos: Vector3, mat: Material = null) -> Node3D:
	var body: Node3D = Node3D.new() if preview_only else StaticBody3D.new()
	body.name = slab_name
	body.position = slab_pos
	if body is StaticBody3D:
		body.collision_layer = 1
		body.collision_mask = 0

	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "MeshInstance3D"
	var box_mesh = BoxMesh.new()
	box_mesh.size = slab_size
	box_mesh.material = mat if mat != null else _make_panel_material(slab_size)
	mesh_inst.mesh = box_mesh
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(mesh_inst)

	if not preview_only:
		var col_shape = CollisionShape3D.new()
		col_shape.name = "CollisionShape3D"
		var box_shape = BoxShape3D.new()
		box_shape.size = slab_size
		col_shape.shape = box_shape
		body.add_child(col_shape)

	parent.add_child(body)
	return body


## Ð¡Ð¾Ð·Ð´Ð°Ð½Ð¸Ðµ Ñ‚Ð¾Ñ€Ñ†ÐµÐ²Ð¾Ð¹ ÑÑ‚ÐµÐ½Ñ‹ Ñ Ð¿Ñ€Ð¾Ñ‘Ð¼Ð¾Ð¼ Ð´Ð»Ñ ÐºÐ¾Ð»ÑŒÑ†Ð° Ð²Ð¾Ñ€Ð¾Ñ‚ (Ñ‚Ð¾Ð»Ñ‰Ð¸Ð½Ð° END_WALL_T = 0.4 Ð¼, Ð¿Ñ€Ð¾Ñ‘Ð¼ 1.40 Ð¼)
func _create_wall_with_opening(parent: Node, wall_name: String, z_pos: float, mat: Material) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.name = wall_name
	body.position = Vector3(0.0, 0.0, z_pos)
	body.collision_layer = 1
	body.collision_mask = 0

	var X: float = ARENA_SIZE.x
	var Y: float = ARENA_SIZE.y
	var T: float = GameRulesScript.END_WALL_T
	var open_w: float = GameRulesScript.RING_DIAMETER  # 1.40 Ð¼
	var open_h: float = GameRulesScript.RING_DIAMETER  # 1.40 Ð¼
	var open_y: float = GameRulesScript.RING_CENTER_Y  # 7.5 Ð¼

	# 4 ÑÐµÐºÑ†Ð¸Ð¸ ÑÑ‚ÐµÐ½Ñ‹ Ð²Ð¾ÐºÑ€ÑƒÐ³ Ð¿Ñ€Ð¾Ñ‘Ð¼Ð°:
	# Ð›ÐµÐ²Ð°Ñ
	var side_w: float = (X - open_w) * 0.5
	_add_wall_sub_section(body, Vector3(side_w, Y, T), Vector3(-(open_w * 0.5 + side_w * 0.5), Y * 0.5, 0.0), mat)
	# ÐŸÑ€Ð°Ð²Ð°Ñ
	_add_wall_sub_section(body, Vector3(side_w, Y, T), Vector3(open_w * 0.5 + side_w * 0.5, Y * 0.5, 0.0), mat)
	# ÐÐ¸Ð¶Ð½ÑÑ Ð¿Ð¾Ð´ Ð¿Ñ€Ð¾Ñ‘Ð¼Ð¾Ð¼
	var bot_h: float = open_y - open_h * 0.5
	_add_wall_sub_section(body, Vector3(open_w, bot_h, T), Vector3(0.0, bot_h * 0.5, 0.0), mat)
	# Ð’ÐµÑ€Ñ…Ð½ÑÑ Ð½Ð°Ð´ Ð¿Ñ€Ð¾Ñ‘Ð¼Ð¾Ð¼
	var top_h: float = Y - (open_y + open_h * 0.5)
	_add_wall_sub_section(body, Vector3(open_w, top_h, T), Vector3(0.0, open_y + open_h * 0.5 + top_h * 0.5, 0.0), mat)

	parent.add_child(body)
	return body


func _add_wall_sub_section(body: StaticBody3D, s_size: Vector3, s_pos: Vector3, mat: Material) -> void:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = s_size
	bm.material = mat
	mi.mesh = bm
	mi.position = s_pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(mi)

	var cs = CollisionShape3D.new()
	var bs = BoxShape3D.new()
	bs.size = s_size
	cs.shape = bs
	cs.position = s_pos
	body.add_child(cs)


const SPAWN_OFFSETS: Array[Vector3] = [
	Vector3(-2.15, 0.75, -0.15),
	Vector3(2.15, 0.75, -0.15),
	Vector3(-2.15, -0.75, -0.15),
	Vector3(2.15, -0.75, -0.15)
]

func set_arena_size(new_size: Vector3) -> void:
	if world_mode == CustomMapIO.WORLD_MODE_OPEN:
		return
	var X = clampf(new_size.x, MIN_ARENA_SIZE.x, MAX_ARENA_SIZE.x)
	var Y = clampf(new_size.y, MIN_ARENA_SIZE.y, MAX_ARENA_SIZE.y)
	var Z = clampf(new_size.z, MIN_ARENA_SIZE.z, MAX_ARENA_SIZE.z)
	arena_size = Vector3(X, Y, Z)
	CustomMapIO.set_active_arena_size(arena_size)
	var T = WALL_T
	var geom = get_node_or_null("Geometry")
	if geom:
		_update_slab(geom.get_node_or_null("Floor") as StaticBody3D, Vector3(X + 2.0 * T, T, Z + 2.0 * T), Vector3(0.0, -T / 2.0, 0.0))
		_update_slab(geom.get_node_or_null("Ceiling") as StaticBody3D, Vector3(X + 2.0 * T, T, Z + 2.0 * T), Vector3(0.0, Y + T / 2.0, 0.0))
		_update_slab(geom.get_node_or_null("WallPosX") as StaticBody3D, Vector3(T, Y, Z + 2.0 * T), Vector3(X / 2.0 + T / 2.0, Y / 2.0, 0.0))
		_update_slab(geom.get_node_or_null("WallNegX") as StaticBody3D, Vector3(T, Y, Z + 2.0 * T), Vector3(-(X / 2.0 + T / 2.0), Y / 2.0, 0.0))
		_update_slab(geom.get_node_or_null("WallNegZ") as StaticBody3D, Vector3(X + 2.0 * T, Y, T), Vector3(0.0, Y / 2.0, -(Z / 2.0 + T / 2.0)))
		_update_slab(geom.get_node_or_null("WallPosZ") as StaticBody3D, Vector3(X + 2.0 * T, Y, T), Vector3(0.0, Y / 2.0, Z / 2.0 + T / 2.0))

func _update_slab(slab_node: StaticBody3D, new_size: Vector3, new_pos: Vector3) -> void:
	if not slab_node:
		return
	slab_node.position = new_pos
	var mi = slab_node.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mi and mi.mesh is BoxMesh:
		(mi.mesh as BoxMesh).size = new_size
	var cs = slab_node.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs and cs.shape is BoxShape3D:
		(cs.shape as BoxShape3D).size = new_size

## ÐŸÐ¾ÑÑ‚Ñ€Ð¾ÐµÐ½Ð¸Ðµ ÐºÐ¾Ð»ÐµÑ† Ð¸ Ð·Ð°ÐºÑ€Ñ‹Ñ‚Ñ‹Ñ… Ð¼Ð¸Ð½Ð¸-ÐºÐ¾Ð¼Ð½Ð°Ñ‚ Ð²Ð¾Ñ€Ð¾Ñ‚
func _build_goals() -> void:
	_goal_ring_lights.clear()
	_goal_pocket_lights.clear()
	var goals_node = Node3D.new()
	goals_node.name = "Goals"
	add_child(goals_node)

	var def_blue_z = -40.0 * (arena_size.z / DEFAULT_ARENA_SIZE.z)
	var def_orange_z = 40.0 * (arena_size.z / DEFAULT_ARENA_SIZE.z)

	var blue_pos = Vector3(0.0, GameRulesScript.RING_CENTER_Y, def_blue_z)
	var blue_yaw = 180.0
	var orange_pos = Vector3(0.0, GameRulesScript.RING_CENTER_Y, def_orange_z)
	var orange_yaw = 0.0

	if custom_goals.has("blue"):
		var bg = custom_goals["blue"]
		var bp = bg.get("pos", [blue_pos.x, blue_pos.y, blue_pos.z])
		blue_pos = Vector3(float(bp[0]), float(bp[1]), float(bp[2]))
		blue_yaw = float(bg.get("yaw", 180.0))

	if custom_goals.has("orange"):
		var og = custom_goals["orange"]
		var op = og.get("pos", [orange_pos.x, orange_pos.y, orange_pos.z])
		orange_pos = Vector3(float(op[0]), float(op[1]), float(op[2]))
		orange_yaw = float(og.get("yaw", 0.0))

	goal_blue = _build_autonomous_goal(goals_node, "blue", blue_pos, blue_yaw, Color(0.2, 0.65, 1.0))
	goal_orange = _build_autonomous_goal(goals_node, "orange", orange_pos, orange_yaw, Color(1.0, 0.55, 0.15))
	_apply_graphics_settings()

func _build_autonomous_goal(parent: Node, team: String, pos: Vector3, yaw: float, color: Color) -> Node3D:
	var goal = Node3D.new()
	goal.name = "Goal_" + team
	goal.position = pos
	goal.rotation_degrees = Vector3(0.0, yaw, 0.0)
	goal.set_meta("match_entity", "goal_" + team)
	parent.add_child(goal)

	var ring_d: float = GameRulesScript.RING_DIAMETER
	var ring_tube: float = GameRulesScript.RING_TUBE_RADIUS
	var collar_size: float = GameRulesScript.COLLAR_SIZE

	# 1. ÐšÑ€ÑƒÐ³Ð»Ð°Ñ 3D-Ñ€Ð°Ð¼Ð° Ð²Ð¾Ñ€Ð¾Ñ‚, Ð¸Ð´ÐµÐ°Ð»ÑŒÐ½Ð¾ Ð¾Ð±Ñ…Ð²Ð°Ñ‚Ñ‹Ð²Ð°ÑŽÑ‰Ð°Ñ Ð½ÐµÐ¾Ð½Ð¾Ð²Ð¾Ðµ ÐºÐ¾Ð»ÑŒÑ†Ð¾ ÑÐ½Ð°Ñ€ÑƒÐ¶Ð¸
	var portal_frame = Node3D.new()
	portal_frame.name = "CollarFront" # Ð¡Ð¾Ñ…Ñ€Ð°Ð½ÑÐµÐ¼ Ð¸Ð¼Ñ Ð´Ð»Ñ Ð¾Ð±Ñ€Ð°Ñ‚Ð½Ð¾Ð¹ ÑÐ¾Ð²Ð¼ÐµÑÑ‚Ð¸Ð¼Ð¾ÑÑ‚Ð¸
	goal.add_child(portal_frame)

	var frame_d: float = 0.35 # Ð¢Ð¾Ð»Ñ‰Ð¸Ð½Ð° (Ð³Ð»ÑƒÐ±Ð¸Ð½Ð°) 3D-Ñ€Ð°Ð¼Ñ‹
	var mat_frame = StandardMaterial3D.new()
	mat_frame.albedo_color = Color(0.10, 0.11, 0.13)
	mat_frame.metallic = 0.8
	mat_frame.roughness = 0.3

	# Ð˜Ð´ÐµÐ°Ð»ÑŒÐ½Ð¾ ÐºÑ€ÑƒÐ³Ð»Ð°Ñ Ñ‡Ñ‘Ñ€Ð½Ð°Ñ Ñ€Ð°Ð¼ÐºÐ° Ð²Ð¾ÐºÑ€ÑƒÐ³ Ð½ÐµÐ¾Ð½Ð¾Ð²Ð¾Ð³Ð¾ ÐºÐ¾Ð»ÑŒÑ†Ð° (TorusMesh 64 ÑÐµÐ³Ð¼ÐµÐ½Ñ‚Ð°)
	var round_collar = MeshInstance3D.new()
	round_collar.name = "RoundFrame"
	var rc_mesh = TorusMesh.new()
	var ring_outer_r: float = ring_d * 0.5 + 2.0 * ring_tube # Ð’Ð½ÐµÑˆÐ½Ð¸Ð¹ ÐºÑ€Ð°Ð¹ Ð½ÐµÐ¾Ð½Ð¾Ð²Ð¾Ð³Ð¾ ÐºÐ¾Ð»ÑŒÑ†Ð° (1.36 Ð¼)
	rc_mesh.inner_radius = ring_outer_r - 0.02              # ÐŸÐ»Ð¾Ñ‚Ð½Ñ‹Ð¹ ÑÑ‚Ñ‹Ðº Ð²Ð½Ð°Ñ…Ð»Ñ‘ÑÑ‚
	rc_mesh.outer_radius = ring_outer_r + 0.22              # Ð¨Ð¸Ñ€Ð¸Ð½Ð° Ñ‡Ñ‘Ñ€Ð½Ð¾Ð³Ð¾ Ð¾Ð±Ð¾Ð´Ð° 24 ÑÐ¼
	rc_mesh.rings = 32
	rc_mesh.ring_segments = 16
	round_collar.mesh = rc_mesh
	round_collar.material_override = mat_frame
	round_collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	round_collar.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	round_collar.position = Vector3(0.0, 0.0, -frame_d * 0.5 + 0.03) # Ð¡Ð·Ð°Ð´Ð¸ Ð½ÐµÐ¾Ð½Ð° Ð²Ð¾ Ð¸Ð·Ð±ÐµÐ¶Ð°Ð½Ð¸Ðµ Z-fighting
	round_collar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	portal_frame.add_child(round_collar)

	# ÐšÑ€ÑƒÐ³Ð¾Ð²Ð°Ñ ÐºÐ¾Ð»Ð»Ð¸Ð·Ð¸Ñ Ñ€Ð°Ð¼ÐºÐ¸ (16 ÑÐµÐ³Ð¼ÐµÐ½Ñ‚Ð¾Ð² Ð¿Ð¾ ÐºÑ€ÑƒÐ³Ñƒ Ð´Ð»Ñ Ð³Ð»Ð°Ð´ÐºÐ¸Ñ… Ð¾Ñ‚ÑÐºÐ¾ÐºÐ¾Ð² Ð´Ñ€Ð¾Ð½Ð° Ð¸ Ð¼ÑÑ‡Ð°)
	var col_segments: int = 16
	var mid_r: float = ring_outer_r + 0.10
	var seg_w: float = (2.0 * PI * mid_r) / float(col_segments)
	if not preview_only:
		for s_i in range(col_segments):
			var ang: float = float(s_i) * (TAU / float(col_segments))
			var c_body = StaticBody3D.new()
			c_body.name = "FrameCol_%d" % s_i
			c_body.collision_layer = 1
			c_body.collision_mask = 0
			var c_shape = BoxShape3D.new()
			c_shape.size = Vector3(seg_w, 0.24, frame_d)
			var cs = CollisionShape3D.new()
			cs.shape = c_shape
			c_body.add_child(cs)
			c_body.position = Vector3(cos(ang) * mid_r, sin(ang) * mid_r, 0.0)
			c_body.rotation = Vector3(0.0, 0.0, ang + PI * 0.5)
			portal_frame.add_child(c_body)

	# 2. ÐÐµÐ¾Ð½Ð¾Ð²Ð¾Ðµ ÐºÐ¾Ð»ÑŒÑ†Ð¾ (Ð²Ñ‹Ð´Ð²Ð¸Ð½ÑƒÑ‚Ð¾ Ð²Ð¿ÐµÑ€Ñ‘Ð´ Ð½Ð° Z = -0.19, Ð¿Ð¾Ð»Ð½Ð¾ÑÑ‚ÑŒÑŽ Ð²Ð¸Ð´Ð¸Ð¼Ð¾ Ð±ÐµÐ· Ð¼ÐµÑ€Ñ†Ð°Ð½Ð¸Ñ)
	var ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = ring_d * 0.5
	ring_mesh.outer_radius = ring_d * 0.5 + 2.0 * ring_tube
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 16
	var ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = color
	ring_mat.emission_enabled = true
	ring_mat.emission = color
	ring_mat.emission_energy_multiplier = 4.0
	ring_mat.roughness = 0.2

	var ring_inst = MeshInstance3D.new()
	ring_inst.name = "RingVisual"
	ring_inst.mesh = ring_mesh
	ring_inst.material_override = ring_mat
	ring_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ring_inst.position = Vector3(0.0, 0.0, -frame_d * 0.5 - 0.02) # Ð§Ñ‘Ñ‚ÐºÐ¸Ð¹ Ð¾Ñ„Ñ„ÑÐµÑ‚ Ð²Ð¿ÐµÑ€Ñ‘Ð´
	ring_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	goal.add_child(ring_inst)

	var ring_light = OmniLight3D.new()
	ring_light.name = "RingLight"
	ring_light.light_color = color
	ring_light.light_energy = 3.5
	ring_light.omni_range = 10.0
	ring_light.shadow_enabled = false
	ring_light.position = Vector3(0.0, 0.0, -0.4)
	goal.add_child(ring_light)
	_goal_ring_lights.append(ring_light)

	# 3. ÐœÐ¸Ð½Ð¸-ÐºÐ¾Ð¼Ð½Ð°Ñ‚ÐºÐ° (ÐºÐ°Ñ€Ð¼Ð°Ð½) Ð·Ð° ÐºÐ¾Ð»ÑŒÑ†Ð¾Ð¼: Ð³Ð»ÑƒÐ±Ð¸Ð½Ð° 1.8 Ð¼ (Ð²Ð¼ÐµÑ‰Ð°ÐµÑ‚ Ñ€Ð¾Ð²Ð½Ð¾ 1.5 Ð´Ñ€Ð¾Ð½Ð°)
	var pocket_geom = Node3D.new()
	pocket_geom.name = "PocketGeometry"
	goal.add_child(pocket_geom)

	var mat_pocket = StandardMaterial3D.new()
	mat_pocket.albedo_color = Color(color.r * 0.25, color.g * 0.25, color.b * 0.25)
	mat_pocket.roughness = 0.8

	var mat_back = StandardMaterial3D.new()
	mat_back.albedo_color = Color(color.r * 0.25, color.g * 0.25, color.b * 0.25)
	mat_back.roughness = 0.8
	mat_back.emission_enabled = true
	mat_back.emission = color
	mat_back.emission_energy_multiplier = 1.2

	var pw: float = 3.2
	var ph: float = 3.2
	var pd: float = 1.8
	var pt: float = 0.48
	var r_tunnel: float = ring_outer_r + pt * 0.5
	var seg_w_tunnel: float = (TAU * (ring_outer_r + pt)) / 16.0

	# ÐšÑ€ÑƒÐ³Ð»Ñ‹Ð¹ Ñ‚ÑƒÐ½Ð½ÐµÐ»ÑŒ Ð¸Ð· 16 ÑÐµÐ³Ð¼ÐµÐ½Ñ‚Ð¾Ð² Ð±ÐµÐ· ÑƒÐ³Ð»Ð¾Ð²Ñ‹Ñ… Ñ‰ÐµÐ»ÐµÐ¹
	var tunnel_seg_size := Vector3(seg_w_tunnel + 0.04, pt, pd)
	var tunnel_box := BoxMesh.new()
	tunnel_box.size = tunnel_seg_size
	var tunnel_st := SurfaceTool.new()
	tunnel_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s_i in range(16):
		var ang: float = float(s_i) * (TAU / 16.0)
		var p_x: float = cos(ang) * r_tunnel
		var p_y: float = sin(ang) * r_tunnel
		var p_pos := Vector3(p_x, p_y, pd * 0.5)
		var p_rot := Vector3(0.0, 0.0, ang + PI * 0.5)
		tunnel_st.append_from(tunnel_box, 0, Transform3D(Basis.from_euler(p_rot), p_pos))
		if not preview_only:
			var s_body := StaticBody3D.new()
			s_body.name = "TunnelSeg_%d" % s_i
			s_body.position = p_pos
			s_body.rotation = p_rot
			s_body.collision_layer = 1
			s_body.collision_mask = 0
			var s_col := CollisionShape3D.new()
			s_col.name = "CollisionShape3D"
			var s_shape := BoxShape3D.new()
			s_shape.size = tunnel_seg_size
			s_col.shape = s_shape
			s_body.add_child(s_col)
			pocket_geom.add_child(s_body)

	var tunnel_mi := MeshInstance3D.new()
	tunnel_mi.name = "TunnelVisualMesh"
	tunnel_mi.mesh = tunnel_st.commit()
	tunnel_mi.material_override = mat_pocket
	tunnel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tunnel_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pocket_geom.add_child(tunnel_mi)

	# ÐšÑ€ÑƒÐ³Ð»Ð°Ñ Ð·Ð°Ð´Ð½ÑÑ ÑÑ‚ÐµÐ½ÐºÐ° ÐºÐ°Ñ€Ð¼Ð°Ð½Ð° Ð²Ð¾Ñ€Ð¾Ñ‚ (CylinderMesh)
	var back_body: Node3D = Node3D.new() if preview_only else StaticBody3D.new()
	back_body.name = "BackWall"
	back_body.position = Vector3(0.0, 0.0, pd + pt * 0.5)
	back_body.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	if back_body is StaticBody3D:
		back_body.collision_layer = 1
		back_body.collision_mask = 0

	var back_mesh = CylinderMesh.new()
	back_mesh.top_radius = ring_outer_r + pt
	back_mesh.bottom_radius = ring_outer_r + pt
	back_mesh.height = pt
	back_mesh.radial_segments = 32

	var back_mi = MeshInstance3D.new()
	back_mi.mesh = back_mesh
	back_mi.material_override = mat_back
	back_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	back_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	back_body.add_child(back_mi)

	if not preview_only:
		var back_cs = CollisionShape3D.new()
		var back_cyl_shape = CylinderShape3D.new()
		back_cyl_shape.radius = ring_outer_r + pt
		back_cyl_shape.height = pt
		back_cs.shape = back_cyl_shape
		back_body.add_child(back_cs)
	pocket_geom.add_child(back_body)

	var pocket_light = OmniLight3D.new()
	pocket_light.name = "PocketLight"
	pocket_light.light_color = color
	pocket_light.light_energy = 1.8
	pocket_light.omni_range = 4.0
	pocket_light.shadow_enabled = false
	pocket_light.position = Vector3(0.0, 0.0, pd * 0.5)
	goal.add_child(pocket_light)
	_goal_pocket_lights.append(pocket_light)

	# 4. Ð¢Ñ€Ð¸Ð³Ð³ÐµÑ€ Ð²Ð»Ñ‘Ñ‚Ð° Ð² ÐºÐ°Ñ€Ð¼Ð°Ð½ Ð²Ð¾Ñ€Ð¾Ñ‚
	if not preview_only:
		var area = Area3D.new()
		area.name = "GoalRoomTrigger"
		area.position = Vector3(0.0, 0.0, pd * 0.5)
		area.collision_layer = 0
		area.collision_mask = 2

		var col = CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box = BoxShape3D.new()
		box.size = Vector3(pw, ph, pd)
		col.shape = box
		area.add_child(col)
		goal.add_child(area)

		if team == "blue":
			goal_room_blue = area
		else:
			goal_room_orange = area

	# 5. Ð¯ÐºÐ¾Ñ€ÑŒ Ð´Ð»Ñ Ð¼ÐµÑ‚ÐºÐ¸ Ð²Ð¾Ñ€Ð¾Ñ‚ Ð² HUD
	if not preview_only:
		var anchor = Marker3D.new()
		anchor.name = "GateAnchor"
		anchor.position = Vector3(0.0, GameRulesScript.GATE_MARKER_LIFT, 0.0)
		goal.add_child(anchor)

	# 6. Ð ÐµÐ³Ð¸ÑÑ‚Ñ€Ð¸Ñ€ÑƒÐµÐ¼ ÐºÐ°Ñ€Ð¼Ð°Ð½ Ð² GameRules
	if not preview_only:
		GameRulesScript.register_goal_pocket(team, goal.global_transform, Vector3(pw, ph, pd))

	return goal

func _build_markers() -> void:
	var spawns = Node3D.new()
	spawns.name = "Spawns"
	add_child(spawns)

	for team_name in ["blue", "orange"]:
		var goal_node = goal_blue if team_name == "blue" else goal_orange
		var col: Color = Color(0.2, 0.65, 1.0) if team_name == "blue" else Color(1.0, 0.55, 0.15)
		if goal_node == null:
			var def_z_f: float = (-40.0 if team_name == "blue" else 40.0) * (arena_size.z / DEFAULT_ARENA_SIZE.z)
			var base_pos_f := Vector3(0.0, 1.2, def_z_f)
			var yaw_f: float = 180.0 if team_name == "blue" else 0.0
			if custom_goals.has(team_name) and custom_goals[team_name] is Dictionary:
				var cg_d: Dictionary = custom_goals[team_name]
				var gp_arr = cg_d.get("pos", [base_pos_f.x, base_pos_f.y, base_pos_f.z])
				if gp_arr is Array and gp_arr.size() >= 3:
					base_pos_f = Vector3(float(gp_arr[0]), maxf(1.2, float(gp_arr[1])), float(gp_arr[2]))
				yaw_f = float(cg_d.get("yaw", yaw_f))
			var x_limit: float = maxf(2.0, arena_size.x * 0.5 - 2.0) if world_mode != CustomMapIO.WORLD_MODE_OPEN else 12.0
			var x_slots: Array[float] = [-4.5, -1.5, 1.5, 4.5]
			var yaw_rad_f: float = deg_to_rad(yaw_f)
			var rot_basis_f := Basis(Vector3.UP, yaw_rad_f)
			for i_f in range(1, 5):
				var m_f := Marker3D.new()
				m_f.name = "%s_%d" % [team_name, i_f]
				var local_off := Vector3(clampf(x_slots[i_f - 1], -x_limit, x_limit), 0.0, 0.0)
				var sp_pos_f: Vector3 = base_pos_f + (rot_basis_f * local_off)
				if world_mode != CustomMapIO.WORLD_MODE_OPEN:
					sp_pos_f.x = clampf(sp_pos_f.x, -x_limit, x_limit)
				m_f.position = sp_pos_f
				m_f.rotation_degrees = Vector3(0.0, yaw_f, 0.0)
				spawns.add_child(m_f)
			continue
		for i in range(1, 5):
			var offset: Vector3 = SPAWN_OFFSETS[i - 1]
			var shelf := StaticBody3D.new()
			shelf.name = "Shelf_%s_%d" % [team_name, i]
			shelf.position = offset

			# ÐžÑÐ½Ð¾Ð²Ð½Ð°Ñ Ð¿Ð»Ð°Ñ‚Ñ„Ð¾Ñ€Ð¼Ð° (Ñ‚ÐµÐ¼Ð½Ñ‹Ð¹ Ð¼ÐµÑ‚Ð°Ð»Ð»/ÐºÐ°Ñ€Ð±Ð¾Ð½)
			var sh_mesh := MeshInstance3D.new()
			var sh_box := BoxMesh.new()
			sh_box.size = Vector3(0.9, 0.08, 0.9)
			sh_mesh.mesh = sh_box
			var mat_base := StandardMaterial3D.new()
			mat_base.albedo_color = Color(0.12, 0.13, 0.16)
			mat_base.metallic = 0.8
			mat_base.roughness = 0.35
			sh_mesh.material_override = mat_base
			shelf.add_child(sh_mesh)

			# ÐÐµÐ¾Ð½Ð¾Ð²Ñ‹Ð¹ ÐºÐ¾Ð½Ñ‚ÑƒÑ€ Ð¿Ð»Ð°Ñ‚Ñ„Ð¾Ñ€Ð¼Ñ‹
			var trim_mesh := MeshInstance3D.new()
			var tb := BoxMesh.new()
			tb.size = Vector3(0.94, 0.02, 0.94)
			trim_mesh.mesh = tb
			var mat_trim := StandardMaterial3D.new()
			mat_trim.albedo_color = col
			mat_trim.emission_enabled = true
			mat_trim.emission = col
			mat_trim.emission_energy_multiplier = 2.0
			trim_mesh.material_override = mat_trim
			trim_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			trim_mesh.position = Vector3(0.0, -0.02, 0.0)
			shelf.add_child(trim_mesh)

			# ÐŸÐ¾ÑÐ°Ð´Ð¾Ñ‡Ð½Ñ‹Ð¹ Ð´Ð¸ÑÐº (ÑÐ²ÐµÑ‚ÑÑ‰Ð¸Ð¹ÑÑ ÐºÑ€ÑƒÐ³ ÑÐ¿Ð°Ð²Ð½Ð°)
			var pad_mesh := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.32
			cyl.bottom_radius = 0.32
			cyl.height = 0.015
			pad_mesh.mesh = cyl
			var mat_pad := StandardMaterial3D.new()
			mat_pad.albedo_color = col
			mat_pad.emission_enabled = true
			mat_pad.emission = col
			mat_pad.emission_energy_multiplier = 2.8
			mat_pad.roughness = 0.2
			pad_mesh.material_override = mat_pad
			pad_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pad_mesh.position = Vector3(0.0, 0.045, 0.0)
			shelf.add_child(pad_mesh)

			# ÐšÑ€Ð¾Ð½ÑˆÑ‚ÐµÐ¹Ð½ ÐºÑ€ÐµÐ¿Ð»ÐµÐ½Ð¸Ñ Ðº Ñ€Ð°Ð¼Ðµ Ð²Ð¾Ñ€Ð¾Ñ‚
			var bracket := MeshInstance3D.new()
			var br_box := BoxMesh.new()
			br_box.size = Vector3(0.40, 0.06, 0.25)
			bracket.position = Vector3(0.40 if offset.x < 0.0 else -0.40, 0.0, 0.0)
			bracket.mesh = br_box
			bracket.material_override = mat_base
			bracket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shelf.add_child(bracket)

			# Ð¤Ð¸Ð·Ð¸Ñ‡ÐµÑÐºÐ°Ñ ÐºÐ¾Ð»Ð»Ð¸Ð·Ð¸Ñ Ð¿Ð»Ð°Ñ‚Ñ„Ð¾Ñ€Ð¼Ñ‹
			var sh_col := CollisionShape3D.new()
			var sh_shape := BoxShape3D.new()
			sh_shape.size = Vector3(0.9, 0.08, 0.9)
			sh_col.shape = sh_shape
			shelf.add_child(sh_col)

			if goal_node:
				goal_node.add_child(shelf)

			var m = Marker3D.new()
			m.name = "%s_%d" % [team_name, i]
			var spawn_pos = (goal_node.position + (goal_node.basis * (offset + Vector3(0.0, 0.22, 0.0)))) if goal_node else (offset + Vector3(0.0, 0.22, 0.0))
			m.position = spawn_pos
			m.rotation_degrees = Vector3(0.0, 180.0 if team_name == "blue" else 0.0, 0.0)
			spawns.add_child(m)

			var rt := RemoteTransform3D.new()
			rt.position = Vector3(0.0, 0.22, 0.0)
			rt.use_global_coordinates = true
			rt.remote_path = m.get_path()
			shelf.add_child(rt)

	var zones = Node3D.new()
	zones.name = "Zones"
	add_child(zones)

	# Ð—Ð¾Ð½Ñ‹ Ð±Ð°Ð· ÐºÐ¾Ð¼Ð°Ð½Ð´ (Ñ€ÐµÐ¼Ð¾Ð½Ñ‚ Ð² ÑÑ‚Ð°Ñ€Ñ‚Ð¾Ð²Ð¾Ð¹ Ð·Ð¾Ð½Ðµ Ð¿Ð¾ Ð¢Ð— 9.6)
	_create_zone(zones, "base_blue", Vector3(0.0, 7.5, -42.0), Vector3(20.0, 15.0, 16.0))
	_create_zone(zones, "base_orange", Vector3(0.0, 7.5, 42.0), Vector3(20.0, 15.0, 16.0))
	_create_zone(zones, "kill_volume", Vector3(0.0, -60.0, 0.0), Vector3(400.0, 20.0, 400.0))


func _create_zone(parent: Node, zone_name: String, zone_pos: Vector3, zone_size: Vector3) -> Area3D:
	var area = Area3D.new()
	area.name = zone_name
	area.position = zone_pos

	var col = CollisionShape3D.new()
	col.name = "CollisionShape"
	var box = BoxShape3D.new()
	box.size = zone_size
	col.shape = box
	area.add_child(col)

	parent.add_child(area)
	return area


## ÐŸÐ¾Ð»ÑƒÑ‡ÐµÐ½Ð¸Ðµ AABB Ð²Ð½ÑƒÑ‚Ñ€ÐµÐ½Ð½ÐµÐ³Ð¾ Ð¿Ñ€Ð¾ÑÑ‚Ñ€Ð°Ð½ÑÑ‚Ð²Ð° ÐºÐ°Ñ€Ð¼Ð°Ð½Ð° Ð²Ð¾Ñ€Ð¾Ñ‚ ÐºÐ¾Ð¼Ð°Ð½Ð´Ñ‹ (v0.6)
func get_goal_room_aabb(team_room: String) -> AABB:
	return GameRulesScript.goal_pocket_aabb(team_room)

## ÐŸÑ€Ð¾Ð²ÐµÑ€ÐºÐ°: Ð½Ð°Ñ…Ð¾Ð´Ð¸Ñ‚ÑÑ Ð»Ð¸ Ñ‚Ð¾Ñ‡ÐºÐ° Ð²Ð½ÑƒÑ‚Ñ€Ð¸ ÐºÐ°Ñ€Ð¼Ð°Ð½Ð° Ð²Ð¾Ñ€Ð¾Ñ‚ ÑƒÐºÐ°Ð·Ð°Ð½Ð½Ð¾Ð¹ ÐºÐ¾Ð¼Ð°Ð½Ð´Ñ‹?
## team_room: "blue" Ð¸Ð»Ð¸ "orange"
func is_in_goal_room(pos: Vector3, team_room: String) -> bool:
	return GameRulesScript.is_point_in_goal_pocket(pos, team_room)

func get_ball_spawn(type: String) -> Vector3:
	if ball_spawns.has(type):
		return ball_spawns[type]
	return Vector3(0.0, 7.5, 0.0)

func reset_ball_spawns_default() -> void:
	var c = Vector3(0.0, 7.5, 0.0)
	var bp = goal_blue.position if goal_blue else Vector3(0.0, 7.5, -arena_size.z * 0.5)
	var op = goal_orange.position if goal_orange else Vector3(0.0, 7.5, arena_size.z * 0.5)
	c = (bp + op) * 0.5
	c.y = 7.5
	ball_spawns["start"] = c
	ball_spawns["blue"] = c.lerp(bp, 0.25)
	ball_spawns["orange"] = c.lerp(op, 0.25)
	ball_spawns["blue"].y = 7.5
	ball_spawns["orange"].y = 7.5
	_update_ball_spawn_markers()
	sync_keep_out_zones()

func sync_keep_out_zones() -> void:
	if duel_mode or freeze_mode or (not editor_mode and not preview_only and not GameRulesScript.has_ball_and_goals()):
		CustomMapIO.active_keep_out = []
		return
	var gp_b = goal_blue.position if is_instance_valid(goal_blue) else Vector3(0.0, 7.5, -arena_size.z * 0.5)
	var gp_o = goal_orange.position if is_instance_valid(goal_orange) else Vector3(0.0, 7.5, arena_size.z * 0.5)
	CustomMapIO.update_keep_out_zones(gp_b, gp_o, ball_spawns)

func _build_editor_ball_markers() -> void:
	var bm_root = Node3D.new()
	bm_root.name = "BallSpawnMarkers"
	add_child(bm_root)

	var defs = [
		["start", I18nScript.t("Ball: Center"), Color(1.0, 1.0, 1.0)],
		["blue", I18nScript.t("Ball: Blue side"), Color(0.2, 0.65, 1.0)],
		["orange", I18nScript.t("Ball: Orange side"), Color(1.0, 0.55, 0.15)]
	]
	for d in defs:
		var k: String = d[0]
		var title: String = d[1]
		var col: Color = d[2]
		var marker = StaticBody3D.new()
		marker.name = "BallMarker_" + k
		marker.position = ball_spawns.get(k, Vector3(0.0, 7.5, 0.0))
		marker.collision_layer = 1
		marker.collision_mask = 0
		marker.set_meta("match_entity", "ball_" + k)

		var mi = MeshInstance3D.new()
		var sp = SphereMesh.new()
		sp.radius = 0.35
		sp.height = 0.70
		var mat = StandardMaterial3D.new()
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.5
		mi.mesh = sp
		mi.material_override = mat
		marker.add_child(mi)

		var cs = CollisionShape3D.new()
		var sph = SphereShape3D.new()
		sph.radius = 0.5
		cs.shape = sph
		marker.add_child(cs)

		var lbl = Label3D.new()
		lbl.text = title
		lbl.position = Vector3(0.0, 0.6, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = col
		lbl.font_size = 28
		marker.add_child(lbl)

		bm_root.add_child(marker)
		_ball_markers[k] = marker

func get_ball_marker(type: String) -> Node3D:
	return _ball_markers.get(type, null)

func _update_ball_spawn_markers() -> void:
	for k in _ball_markers:
		var m = _ball_markers[k]
		if is_instance_valid(m) and ball_spawns.has(k):
			m.position = ball_spawns[k]

func update_spawn_markers() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _pause_menu and not _pause_menu.visible:
				var is_net = false
				var nm = get_node_or_null("/root/NetworkManager")
				if nm and nm.is_network_active:
					is_net = true
				_pause_menu.open(is_net)
				get_viewport().set_input_as_handled()


func _on_pause_resumed() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm == null or not nm.is_network_active:
		get_tree().paused = false


func _connect_phase_listener() -> void:
	var nm = get_node_or_null("/root/NetworkManager")
	if nm and nm.has_signal("match_phase_changed"):
		if not nm.match_phase_changed.is_connected(_on_match_phase_changed):
			nm.match_phase_changed.connect(_on_match_phase_changed)


func _on_match_phase_changed(phase: int, _timer_val: float) -> void:
	var ball = get_node_or_null("FootballBall")
	if not ball:
		return
	if phase == GameRulesScript.MatchPhase.READY_CHECK:
		if ball.has_method("_is_ball_authority") and ball._is_ball_authority() and ball.carrier != null:
			ball.drop_at(ball.global_position)
		if ball.has_method("set_locked"):
			ball.set_locked(true)
		ball.visible = false
		ball.process_mode = Node.PROCESS_MODE_DISABLED
		return
	ball.visible = true
	ball.process_mode = Node.PROCESS_MODE_INHERIT
	if phase == GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN and ball.has_method("_is_ball_authority") and ball._is_ball_authority():
		if ball.carrier != null:
			ball.drop_at(ball.global_position)
		ball.spawn_at(Vector3(ball.arena_center.x, ball.arena_center.y, 0.0))
	var locked = (phase == GameRulesScript.MatchPhase.READY_CHECK or phase == GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN or phase == GameRulesScript.MatchPhase.GOAL_PAUSED or phase == GameRulesScript.MatchPhase.LOBBY)
	if ball.has_method("set_locked"):
		ball.set_locked(locked)
	elif "collision_layer" in ball:
		ball.collision_layer = 0 if locked else 4

func _sync_open_floor_shader_params() -> void:
	if world_mode != CustomMapIO.WORLD_MODE_OPEN:
		return
	var fl_mi: MeshInstance3D = _open_floor_mesh
	if fl_mi == null or not is_instance_valid(fl_mi):
		fl_mi = get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
	if fl_mi and fl_mi.material_override is ShaderMaterial:
		var fmat := fl_mi.material_override as ShaderMaterial
		fmat.set_shader_parameter("fade_start", _open_fog_begin)
		fmat.set_shader_parameter("fade_end", _open_fog_end)
		fmat.set_shader_parameter("night_mode", _open_night_mode)
		fmat.set_shader_parameter("horizon_color", _open_horizon_color)
		_sync_surface_simple_grid(fmat, _is_potato_preset())


func _make_default_surface_material(surface_key: String) -> Material:
	var potato: bool = _is_potato_preset()
	if world_mode == CustomMapIO.WORLD_MODE_OPEN:
		var smat := ShaderMaterial.new()
		smat.shader = load("res://shaders/flat_world_ground.gdshader")
		smat.set_shader_parameter("simple_grid", potato)
		return smat
	if surface_key == "ceiling":
		var cmat := ShaderMaterial.new()
		cmat.shader = load("res://shaders/ceiling_clouds.gdshader")
		var ss_fx: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
		var fast_sky: bool = bool(ss_fx.fast_sky_enabled) if (ss_fx and "fast_sky_enabled" in ss_fx) else false
		cmat.set_shader_parameter("fast_sky", fast_sky)
		_arena_ceiling_mat = cmat
		return cmat
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/arena_grid.gdshader")
	if surface_key == "floor":
		gmat.set_shader_parameter("base_color", Color(0.20, 0.21, 0.25))
		gmat.set_shader_parameter("line_color", Color(0.35, 0.40, 0.50))
		gmat.set_shader_parameter("major_line_color", Color(0.60, 0.70, 0.85))
	else:
		gmat.set_shader_parameter("base_color", Color(0.23, 0.24, 0.28))
		gmat.set_shader_parameter("line_color", Color(0.35, 0.40, 0.50))
		gmat.set_shader_parameter("major_line_color", Color(0.55, 0.65, 0.80))
	gmat.set_shader_parameter("simple_grid", potato)
	return gmat


func reset_surface_theme(surface_key: String) -> void:
	apply_surface_theme(surface_key, null)


func apply_surface_theme(surface_key: String, mat: Material) -> void:
	if world_mode == CustomMapIO.WORLD_MODE_OPEN and surface_key != "floor":
		return
	var geom = get_node_or_null("Geometry")
	if not geom:
		return
	var node_map := {
		"floor": "Floor",
		"ceiling": "Ceiling",
		"wall_pos_x": "WallPosX",
		"wall_neg_x": "WallNegX",
		"wall_pos_z": "WallPosZ",
		"wall_neg_z": "WallNegZ"
	}
	if surface_key == "walls" or surface_key == "walls_all":
		for wk in ["wall_pos_x", "wall_neg_x", "wall_pos_z", "wall_neg_z"]:
			apply_surface_theme(wk, mat)
		return
	if node_map.has(surface_key):
		var n = geom.get_node_or_null(node_map[surface_key])
		if n:
			var mi = n.get_node_or_null("MeshInstance3D") as MeshInstance3D
			if mi:
				var resolved_mat: Material = mat if mat != null else _make_default_surface_material(surface_key)
				if surface_key == "ceiling" and mat != null:
					_arena_ceiling_mat = null
				if surface_key == "floor" and resolved_mat is ShaderMaterial and (resolved_mat as ShaderMaterial).has_meta("want_anti_pattern"):
					var fl_rsm := resolved_mat as ShaderMaterial
					fl_rsm.set_shader_parameter("use_anti_pattern", bool(fl_rsm.get_meta("want_anti_pattern", true)) and TextureLib.is_anti_pattern_allowed())
				_sync_surface_simple_grid(resolved_mat, _is_potato_preset())
				mi.material_override = resolved_mat
				if surface_key == "floor" and world_mode == CustomMapIO.WORLD_MODE_OPEN:
					_open_floor_mesh = mi
					_sync_open_floor_shader_params()
