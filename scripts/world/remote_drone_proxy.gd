class_name RemoteDroneProxy
extends Node3D

# ==============================================================================
# RemoteDroneProxy — Представление удалённого дрона в мультиплеере
# Реализует:
#   - Моделирование классов через DroneModelBuilder (Этап 6)
#   - Командную обводку Inverted Hull (Этап 7)
#   - X-Ray видимость силуэта союзников сквозь стены (Этап 8.1)
#   - Динамическое масштабирование ников союзников по дистанции (Этап 8.2)
# ==============================================================================

const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")
const DroneMeshModelScript = preload("res://scripts/world/drone_mesh_model.gd")
const DroneTrailScript = preload("res://scripts/drone_trail.gd")
const DroneSoundScript = preload("res://scripts/drone/drone_sound.gd")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")
const DroneCollisionHullScript = preload("res://scripts/drone/drone_collision_hull.gd")
const GameRulesScript = preload("res://autoload/game_rules.gd")
const FreezeIceSphereScript = preload("res://scripts/world/freeze_ice_sphere.gd")
const NICK_FONT: Font = preload("res://ui/fonts/Oswald-Bold.ttf")

static var _col_bot_sphere_mesh: SphereMesh = null
static var _col_player_hull_mesh: ArrayMesh = null
static var _hitbox_unit_sphere_mesh: ArrayMesh = null
static var _col_mat: ShaderMaterial = null
static var _col_shader: Shader = null
static var _hitbox_mat_normal: StandardMaterial3D = null
static var _hitbox_mat_shrunk: StandardMaterial3D = null
static var _hitbox_shader: Shader = null
static var _hitbox_shader_mat_normal: ShaderMaterial = null
static var _hitbox_shader_mat_shrunk: ShaderMaterial = null

# Дистанции и размеры шрифта никнеймов (ТЗ 8.2)
const NICK_NEAR_DIST: float = 15.0
const NICK_FAR_DIST: float = 120.0
const NICK_HIDE_DIST: float = 120.0
const NICK_MAX_SIZE: float = 18.0
const NICK_MIN_VISIBLE_SIZE: float = 8.0
## Отступ значка мяча над ником в долях высоты экрана (постоянный на экране)
const ICON_SCREEN_OFFSET: float = 0.055

# Параметры адаптивной аватарки над дроном
const AVATAR_BASE_PIXEL_SIZE: float = 0.00105
const BALL_ICON_BASE_PIXEL_SIZE: float = 0.0017
const AVATAR_NEAR_DIST: float = 12.0
const AVATAR_FAR_DIST: float = 100.0
const AVATAR_NEAR_SCALE: float = 1.22
const AVATAR_FAR_SCALE: float = 0.58

# X-Ray ящик для союзников отключён, чтобы не перекрывать чистый дизайн дрона (ники видны сквозь стены)
const TEAMMATE_XRAY_ENABLED: bool = false

# Базовый масштаб отображения
const BASE_PROXY_SCALE: float = 1.5
const LOD_SIMPLE_ENTER_DIST_SQ: float = 18.0 * 18.0
const LOD_SIMPLE_EXIT_DIST_SQ: float = 17.5 * 17.5

const TEAM_COLORS = {
	"blue": Color(0.15, 0.75, 1.00),
	"orange": Color(1.00, 0.541, 0.122)
}

var peer_id: int = 0
var player_name: String = "Player"
var team: String = "blue"
var class_id: String = "hybrid"
var is_teammate: bool = true
var is_bot_proxy: bool = false
var avatar_hash: String = ""
var is_initialized: bool = false

# Алиасы свойств для совместимости с кодом проверки дронов
var current_team: String:
	get: return team
var net_peer_id: int:
	get: return peer_id

const PlayerStateScript = preload("res://game/player_state.gd")
var player_state: PlayerState = PlayerState.new()
var is_dead: bool = false
var is_frozen: bool = false
var unfreeze_progress: float = 0.0
var post_unfreeze_invuln: float = 0.0
var freeze_ice_sphere: Node3D = null

var target_pos: Vector3 = Vector3.ZERO
var target_rot: Quaternion = Quaternion.IDENTITY
var target_vel: Vector3 = Vector3.ZERO
var target_thr: float = 0.0
var _net_extrap_time: float = 0.0
var _pos_err: Vector3 = Vector3.ZERO
var current_sticks: Vector4 = Vector4.ZERO
var spawn_transform: Transform3D = Transform3D.IDENTITY
var health: float = 100.0
var current_hp: float:
	get: return health
	set(val):
		health = val
		if health <= 0.0:
			is_dead = true
var current_energy: int = 0

var drone_model: Node3D = null
var _near_model: Node3D = null
var _far_model: Node3D = null
var _is_far_lod: bool = false
var _built_with_prop_blur: bool = true
var name_label: Label3D = null
var avatar_sprite: Sprite3D = null
var duel_role_label: Label3D = null
var skull_label: Sprite3D = null
var ball_icon_label: Sprite3D = null
var beacon_light: OmniLight3D = null

# Силуэт X-Ray для союзников сквозь стены (ТЗ 8.1)
var xray_mesh: MeshInstance3D = null
var xray_mat: StandardMaterial3D = null
var collision_debug_mesh: MeshInstance3D = null
var hitbox_debug_mesh: MeshInstance3D = null
var trail: GPUParticles3D = null
var drone_sound: DroneSound = null
var _ss: Node = null
var _nm: Node = null
var _nm_checked: bool = false
var _sfx: Node = null
var _gr: Node = null
var _sound_telemetry_acc: float = 0.0
var _marker_lod_acc: float = 0.0
var _marker_lod_init: bool = false
var _cached_marker_dist: float = 0.0
var _cached_cam_fov: float = -1.0
var _cached_tan_half: float = 0.7002075
var _cached_av_scale: float = 1.0
var _cached_role_sc: float = 1.0
var _cached_nick_alpha: float = 1.0
var _ally_avatar_mode: int = 0
var _show_enemy_avatar: bool = true
var _avatar_scale_mult: float = 1.0
var _ball_icon_scale_mult: float = 1.0
var _show_drone_collision: bool = false
var _show_drone_hitbox: bool = false
var spectator_hide_debug_meshes: bool = false
var _anti_bus_shrunk: bool = false
var _anti_bus_shrunk_authoritative: bool = false
var _last_hitbox_radius: float = -1.0
var _last_hitbox_shrunk: bool = false
var _anti_bus_client_probe_acc: float = 0.0
var _visual_color_override: Color = Color(-1.0, -1.0, -1.0, -1.0)

## Расчёт динамического размера шрифта по формуле ТЗ 8.2
static func calculate_nick_font_size(dist: float) -> float:
	if dist > NICK_HIDE_DIST:
		return 0.0
	if dist <= NICK_NEAR_DIST:
		return NICK_MAX_SIZE
	var t = (dist - NICK_NEAR_DIST) / (NICK_FAR_DIST - NICK_NEAR_DIST)
	var sz = lerp(NICK_MAX_SIZE, NICK_MIN_VISIBLE_SIZE, clamp(t, 0.0, 1.0))
	if sz < NICK_MIN_VISIBLE_SIZE:
		return 0.0
	return sz

## Расчёт адаптивного масштаба аватарки над дроном по дистанции до камеры.
static func calculate_avatar_distance_scale(dist: float) -> float:
	var t: float = clampf((dist - AVATAR_NEAR_DIST) / maxf(1.0, AVATAR_FAR_DIST - AVATAR_NEAR_DIST), 0.0, 1.0)
	return lerpf(AVATAR_NEAR_SCALE, AVATAR_FAR_SCALE, t)

func get_model_scale() -> float:
	return DroneModelBuilderScript.get_class_scale(class_id) * BASE_PROXY_SCALE

func _ready() -> void:
	_ensure_all_nodes()
	_bind_avatar_services()

func _ensure_all_nodes() -> void:
	if name_label != null:
		return

	var col: Color = _get_visual_color()

	# 1. Сборка 3D-модели класса с корректным масштабом (ТЗ 6.1, 6.2, 6.3)
	_build_or_update_model()

	# 2. Командный источник света
	beacon_light = OmniLight3D.new()
	beacon_light.name = "BeaconLight"
	beacon_light.light_color = col
	beacon_light.light_energy = 3.5
	beacon_light.omni_range = 8.0
	beacon_light.omni_attenuation = 1.0
	beacon_light.visible = false  # FPS: свет включается только у носителя мяча (см. set_has_ball)
	add_child(beacon_light)

	# 3. X-Ray силуэт для союзников (ТЗ 8.1: no_depth_test = true, alpha ~0.40)
	_setup_xray_silhouette(col)

	trail = DroneTrailScript.new()
	trail.name = "DroneTrail"
	add_child(trail)

	drone_sound = DroneSoundScript.new()
	drone_sound.name = "DroneSound"
	drone_sound.relation = DroneSoundScript.Relation.ALLY if is_teammate else DroneSoundScript.Relation.ENEMY
	add_child(drone_sound)
	trail.set_team_color(col)

	# 5. 3D Name Tag над дроном (чистый контрастный ник в цвете команды)
	name_label = Label3D.new()
	name_label.name = "NameTag"
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.top_level = true
	name_label.no_depth_test = is_teammate or _is_duel_mode()  # Сквозь стены только для союзников (ТЗ 8.1) или в Дуэли
	name_label.render_priority = 10
	name_label.position = Vector3(0.0, 0.50, 0.0)
	name_label.font = NICK_FONT
	name_label.font_size = 44
	name_label.fixed_size = true  # постоянный размер на экране независимо от дистанции
	name_label.pixel_size = 0.00145
	name_label.modulate = col.lerp(Color.WHITE, 0.58)
	name_label.outline_modulate = Color(0.04, 0.05, 0.08, 0.96)
	name_label.outline_size = 12
	_update_name_text()
	name_label.visible = is_teammate and not _is_duel_mode()
	add_child(name_label)

	# 6. Значок черепа над сбитым дроном (не виден сквозь стены)
	skull_label = UIIcons.make_sprite_3d("skull", 0.013, Color(1.0, 0.35, 0.35), false, 12, false)
	skull_label.name = "SkullLabel"
	skull_label.top_level = true
	skull_label.position = Vector3(0.0, 0.55, 0.0)
	skull_label.visible = false
	add_child(skull_label)

	# 7. Значок мяча у несущего мяч игрока
	ball_icon_label = UIIcons.make_sprite_3d("ball_carrier", BALL_ICON_BASE_PIXEL_SIZE, Color.WHITE, true, 13, true)
	ball_icon_label.name = "BallIconLabel"
	ball_icon_label.top_level = true
	ball_icon_label.position = Vector3(0.0, 0.82, 0.0)
	ball_icon_label.visible = false
	add_child(ball_icon_label)

	# 8. Адаптивная ролевая метка (оранжевый/синий круг строго над ником) для Дуэли
	duel_role_label = Label3D.new()
	duel_role_label.name = "DuelRoleLabel"
	duel_role_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	duel_role_label.top_level = true
	duel_role_label.no_depth_test = true
	duel_role_label.ignore_occlusion_culling = true
	duel_role_label.render_priority = 120
	duel_role_label.position = Vector3(0.0, 0.82, 0.0)
	duel_role_label.text = "●"
	duel_role_label.font_size = 42
	duel_role_label.fixed_size = true
	duel_role_label.pixel_size = 0.0022
	duel_role_label.modulate = col
	duel_role_label.outline_modulate = Color(0, 0, 0, 0.95)
	duel_role_label.outline_size = 10
	duel_role_label.visible = false
	add_child(duel_role_label)

	# 9. Спрайт аватарки игрока/бота над дроном с рамкой цвета команды
	avatar_sprite = Sprite3D.new()
	avatar_sprite.name = "AvatarSprite"
	avatar_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	avatar_sprite.top_level = true
	avatar_sprite.fixed_size = true
	avatar_sprite.pixel_size = AVATAR_BASE_PIXEL_SIZE
	avatar_sprite.render_priority = 11
	avatar_sprite.shaded = false
	avatar_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	avatar_sprite.visible = false
	add_child(avatar_sprite)
	_refresh_avatar_texture()

	# 10. Опциональная отладочная визуализация коллизии и хитбокса касания (O6)
	_ensure_debug_caches()
	collision_debug_mesh = MeshInstance3D.new()
	collision_debug_mesh.name = "CollisionDebugMesh"
	collision_debug_mesh.mesh = _get_collision_debug_mesh()
	collision_debug_mesh.material_override = _col_mat
	collision_debug_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	collision_debug_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	collision_debug_mesh.visible = false
	add_child(collision_debug_mesh)

	hitbox_debug_mesh = MeshInstance3D.new()
	hitbox_debug_mesh.name = "HitboxDebugMesh"
	hitbox_debug_mesh.mesh = _hitbox_unit_sphere_mesh
	hitbox_debug_mesh.material_override = _hitbox_shader_mat_normal
	hitbox_debug_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hitbox_debug_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	hitbox_debug_mesh.visible = false
	add_child(hitbox_debug_mesh)

	# 11. Ледяная сфера режима «Заморозка» (П5б, Этап 3)
	if freeze_ice_sphere == null:
		freeze_ice_sphere = FreezeIceSphereScript.new()
		freeze_ice_sphere.name = "FreezeIceSphere"
		add_child(freeze_ice_sphere)

func _exit_tree() -> void:
	if _ss != null and is_instance_valid(_ss):
		if _ss.has_signal("avatar_settings_changed") and _ss.avatar_settings_changed.is_connected(_refresh_avatar_settings):
			_ss.avatar_settings_changed.disconnect(_refresh_avatar_settings)
		if _ss.has_signal("gameplay_options_changed") and _ss.gameplay_options_changed.is_connected(_refresh_debug_visual_settings):
			_ss.gameplay_options_changed.disconnect(_refresh_debug_visual_settings)
		if _ss.has_signal("display_settings_changed") and _ss.display_settings_changed.is_connected(_on_display_settings_changed):
			_ss.display_settings_changed.disconnect(_on_display_settings_changed)
	if _nm != null and is_instance_valid(_nm):
		if _nm.has_signal("avatars_updated") and _nm.avatars_updated.is_connected(_on_avatars_updated):
			_nm.avatars_updated.disconnect(_on_avatars_updated)

func _bind_avatar_services() -> void:
	if not is_inside_tree():
		return
	if _gr == null:
		_gr = get_node_or_null("/root/GameRules")
	if _ss == null:
		_ss = get_node_or_null("/root/SettingsService")
	if _ss != null and _ss.has_signal("avatar_settings_changed"):
		if not _ss.avatar_settings_changed.is_connected(_refresh_avatar_settings):
			_ss.avatar_settings_changed.connect(_refresh_avatar_settings)
	if _ss != null and _ss.has_signal("gameplay_options_changed"):
		if not _ss.gameplay_options_changed.is_connected(_refresh_debug_visual_settings):
			_ss.gameplay_options_changed.connect(_refresh_debug_visual_settings)
	if _ss != null and _ss.has_signal("display_settings_changed"):
		if not _ss.display_settings_changed.is_connected(_on_display_settings_changed):
			_ss.display_settings_changed.connect(_on_display_settings_changed)
	_refresh_avatar_settings()
	_refresh_debug_visual_settings()
	if _nm == null:
		_nm = get_node_or_null("/root/NetworkManager")
	if _nm != null and "players" in _nm and _nm.players.has(peer_id):
		var p_entry = _nm.players[peer_id]
		if p_entry != null and "is_bot" in p_entry:
			is_bot_proxy = bool(p_entry.is_bot)
	if _nm != null and _nm.has_signal("avatars_updated"):
		if not _nm.avatars_updated.is_connected(_on_avatars_updated):
			_nm.avatars_updated.connect(_on_avatars_updated)
	_refresh_avatar_texture()

func _refresh_avatar_settings() -> void:
	if _ss == null and is_inside_tree():
		_ss = get_node_or_null("/root/SettingsService")
	if _ss != null:
		if "avatar_ally_display_mode" in _ss:
			_ally_avatar_mode = clampi(int(_ss.avatar_ally_display_mode), 0, 3)
		if "avatar_show_enemy" in _ss:
			_show_enemy_avatar = bool(_ss.avatar_show_enemy)
		if "avatar_overhead_scale" in _ss:
			_avatar_scale_mult = clampf(float(_ss.avatar_overhead_scale), 0.6, 1.6)
		if "ball_carrier_icon_scale" in _ss:
			_ball_icon_scale_mult = clampf(float(_ss.ball_carrier_icon_scale), 0.4, 1.8)
	if ball_icon_label != null:
		ball_icon_label.scale = Vector3(_ball_icon_scale_mult, _ball_icon_scale_mult, _ball_icon_scale_mult)

static func _get_hitbox_shader() -> Shader:
	if _hitbox_shader != null:
		return _hitbox_shader
	_hitbox_shader = Shader.new()
	_hitbox_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform;

uniform vec4 base_color : source_color = vec4(1.0, 0.88, 0.22, 1.0);
varying float v_alpha;

void vertex() {
	vec3 center_w = MODEL_MATRIX[3].xyz;
	float R = max(length(MODEL_MATRIX[0].xyz), 0.01);
	vec3 to_cam = CAMERA_POSITION_WORLD - center_w;
	float dist = max(length(to_cam), 0.001);
	vec3 dir_c = to_cam / dist;
	vec3 cam_fwd = -INV_VIEW_MATRIX[2].xyz;
	float focus = smoothstep(0.92, 0.992, dot(cam_fwd, -dir_c));
	float near_fade = smoothstep(R * 0.78, R * 1.18, dist);
	float far_fade = mix(1.0, 0.30, smoothstep(12.0, 44.0, dist));
	float dist_fade = near_fade * far_fade;

	vec3 world_pos;
	if (COLOR.r > 0.5) {
		vec3 up_ref = abs(dir_c.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 right_c = normalize(cross(up_ref, dir_c));
		vec3 up_c = cross(dir_c, right_c);
		float ratio = clamp(R / max(dist, R * 1.02), 0.0, 0.96);
		float r_tan = R * sqrt(max(0.04, 1.0 - ratio * ratio));
		float z_tan = R * ratio;
		world_pos = center_w + dir_c * z_tan + (right_c * VERTEX.x + up_c * VERTEX.y) * r_tan;
		v_alpha = mix(0.30, 0.86, focus) * dist_fade;
	} else {
		vec3 eq_dir = normalize(vec3(VERTEX.x, 0.0, VERTEX.z) + vec3(0.0001, 0.0, 0.0));
		world_pos = center_w + vec3(VERTEX.x, 0.0, VERTEX.z) * R;
		float back_fade = mix(0.26, 1.0, smoothstep(-0.25, 0.35, dot(eq_dir, dir_c)));
		v_alpha = mix(0.11, 0.38, focus) * back_fade * dist_fade;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_pos, 1.0);
}

void fragment() {
	ALBEDO = base_color.rgb;
	ALPHA = clamp(v_alpha, 0.0, 1.0);
}
"""
	return _hitbox_shader

static func _get_col_shader() -> Shader:
	if _col_shader != null:
		return _col_shader
	_col_shader = Shader.new()
	_col_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform vec4 rim_color : source_color = vec4(0.15, 1.0, 0.45, 1.0);

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.3);
	float dist = length(CAMERA_POSITION_WORLD - NODE_POSITION_WORLD);
	float dist_fade = 1.0 - smoothstep(12.0, 26.0, dist);
	ALBEDO = rim_color.rgb;
	ALPHA = rim * 0.58 * dist_fade;
}
"""
	return _col_shader

static func _ensure_debug_caches() -> void:
	if _col_bot_sphere_mesh == null:
		_col_bot_sphere_mesh = SphereMesh.new()
		_col_bot_sphere_mesh.radius = GameRulesScript.DRONE_RADIUS
		_col_bot_sphere_mesh.height = GameRulesScript.DRONE_RADIUS * 2.0
		_col_bot_sphere_mesh.radial_segments = 16
		_col_bot_sphere_mesh.rings = 8
	if _col_player_hull_mesh == null:
		_col_player_hull_mesh = _build_player_hull_debug_mesh()
	if _hitbox_unit_sphere_mesh == null:
		_hitbox_unit_sphere_mesh = _build_hitbox_wireframe_sphere_mesh()
	if _col_mat == null:
		_col_mat = ShaderMaterial.new()
		_col_mat.shader = _get_col_shader()
		_col_mat.render_priority = -1
		_col_mat.set_shader_parameter("rim_color", Color(0.15, 1.0, 0.45, 1.0))
	if _hitbox_mat_normal == null:
		_hitbox_mat_normal = StandardMaterial3D.new()
		_hitbox_mat_normal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hitbox_mat_normal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hitbox_mat_normal.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_hitbox_mat_normal.cull_mode = BaseMaterial3D.CULL_DISABLED
		_hitbox_mat_normal.albedo_color = Color(1.0, 0.88, 0.22, 0.65)
	if _hitbox_mat_shrunk == null:
		_hitbox_mat_shrunk = StandardMaterial3D.new()
		_hitbox_mat_shrunk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hitbox_mat_shrunk.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hitbox_mat_shrunk.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_hitbox_mat_shrunk.cull_mode = BaseMaterial3D.CULL_DISABLED
		_hitbox_mat_shrunk.albedo_color = Color(1.0, 0.28, 0.28, 0.78)
	if _hitbox_shader_mat_normal == null:
		_hitbox_shader_mat_normal = ShaderMaterial.new()
		_hitbox_shader_mat_normal.shader = _get_hitbox_shader()
		_hitbox_shader_mat_normal.render_priority = -1
		_hitbox_shader_mat_normal.set_shader_parameter("base_color", Color(1.0, 0.88, 0.22, 1.0))
	if _hitbox_shader_mat_shrunk == null:
		_hitbox_shader_mat_shrunk = ShaderMaterial.new()
		_hitbox_shader_mat_shrunk.shader = _get_hitbox_shader()
		_hitbox_shader_mat_shrunk.render_priority = -1
		_hitbox_shader_mat_shrunk.set_shader_parameter("base_color", Color(1.0, 0.28, 0.28, 1.0))

static func _build_hitbox_wireframe_sphere_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	# 1. Силуэтное кольцо (R=1.0 -> касательный контур к камере)
	const SIL_SEGS: int = 48
	const SIL_STEP: float = TAU / float(SIL_SEGS)
	const COL_SILHOUETTE := Color(1.0, 0.0, 0.0, 1.0)
	for i in range(SIL_SEGS):
		var a0: float = float(i) * SIL_STEP
		var a1: float = float(i + 1) * SIL_STEP
		st.set_color(COL_SILHOUETTE)
		st.add_vertex(Vector3(cos(a0), sin(a0), 0.0))
		st.set_color(COL_SILHOUETTE)
		st.add_vertex(Vector3(cos(a1), sin(a1), 0.0))
	# 2. Мировой горизонтальный экватор XZ (R=0.0 -> не крутится с креном/тангажом)
	const EQ_SEGS: int = 36
	const EQ_STEP: float = TAU / float(EQ_SEGS)
	const COL_EQUATOR := Color(0.0, 1.0, 0.0, 1.0)
	for i in range(EQ_SEGS):
		var a0: float = float(i) * EQ_STEP
		var a1: float = float(i + 1) * EQ_STEP
		st.set_color(COL_EQUATOR)
		st.add_vertex(Vector3(cos(a0), 0.0, sin(a0)))
		st.set_color(COL_EQUATOR)
		st.add_vertex(Vector3(cos(a1), 0.0, sin(a1)))
	return st.commit()

static func _build_player_hull_debug_mesh() -> ArrayMesh:
	var pts: PackedVector3Array = DroneCollisionHullScript.build_hull_points()
	var segs: int = DroneCollisionHullScript.HULL_SEGMENTS
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h: float = GameRulesScript.DRONE_HULL_HEIGHT * 0.5
	var top_center := Vector3(0.0, half_h, 0.0)
	var bot_center := Vector3(0.0, -half_h, 0.0)
	for i in range(segs):
		var nxt: int = (i + 1) % segs
		var t0: Vector3 = pts[i]
		var t1: Vector3 = pts[nxt]
		var m0: Vector3 = pts[segs + i]
		var m1: Vector3 = pts[segs + nxt]
		var b0: Vector3 = pts[segs * 2 + i]
		var b1: Vector3 = pts[segs * 2 + nxt]
		# Верхняя крышка
		st.add_vertex(top_center); st.add_vertex(t0); st.add_vertex(t1)
		# Верхняя фаска
		st.add_vertex(t0); st.add_vertex(m0); st.add_vertex(m1)
		st.add_vertex(t0); st.add_vertex(m1); st.add_vertex(t1)
		# Нижняя фаска
		st.add_vertex(m0); st.add_vertex(b0); st.add_vertex(b1)
		st.add_vertex(m0); st.add_vertex(b1); st.add_vertex(m1)
		# Нижняя крышка
		st.add_vertex(bot_center); st.add_vertex(b1); st.add_vertex(b0)
	st.generate_normals()
	return st.commit()

func _get_collision_debug_mesh() -> Mesh:
	_ensure_debug_caches()
	return _col_bot_sphere_mesh if is_bot_proxy else _col_player_hull_mesh

func set_anti_bus_shrunk(shrunk: bool) -> void:
	_anti_bus_shrunk = shrunk
	_anti_bus_shrunk_authoritative = true
	_update_debug_meshes(false)

func get_effective_touch_hitbox_radius() -> float:
	var base_r: float = GameRulesScript.get_player_touch_radius()
	if _anti_bus_shrunk and GameRulesScript.is_football():
		return minf(base_r, GameRulesScript.ANTI_BUS_TACKLE_SHRINK_RADIUS)
	return base_r

func _refresh_debug_visual_settings() -> void:
	_ensure_debug_caches()
	if _ss == null and is_inside_tree():
		_ss = get_node_or_null("/root/SettingsService")
	if _ss != null:
		if "show_drone_collision" in _ss:
			_show_drone_collision = bool(_ss.show_drone_collision)
		if "show_drone_hitbox" in _ss:
			_show_drone_hitbox = bool(_ss.show_drone_hitbox)
		if "drone_hitbox_color" in _ss and _hitbox_mat_normal != null:
			var hcol: Color = _ss.drone_hitbox_color
			_hitbox_mat_normal.albedo_color = Color(hcol.r, hcol.g, hcol.b, 0.65)
			if _hitbox_shader_mat_normal != null:
				_hitbox_shader_mat_normal.set_shader_parameter("base_color", Color(hcol.r, hcol.g, hcol.b, 1.0))
	_update_debug_meshes(true)

func set_spectator_hide_debug_meshes(hidden: bool) -> void:
	if spectator_hide_debug_meshes == hidden:
		return
	spectator_hide_debug_meshes = hidden
	_update_debug_meshes(false)


func _update_debug_meshes(force_mesh_update: bool = false) -> void:
	var alive: bool = not is_dead and health > 0.0 and not spectator_hide_debug_meshes
	if collision_debug_mesh != null:
		if force_mesh_update:
			collision_debug_mesh.mesh = _get_collision_debug_mesh()
		collision_debug_mesh.visible = alive and _show_drone_collision
	if hitbox_debug_mesh != null:
		var show_hb: bool = alive and _show_drone_hitbox and not is_frozen
		hitbox_debug_mesh.visible = show_hb
		if show_hb:
			var r: float = get_effective_touch_hitbox_radius()
			if not is_equal_approx(r, _last_hitbox_radius):
				_last_hitbox_radius = r
				hitbox_debug_mesh.scale = Vector3(r, r, r)
			if force_mesh_update or _anti_bus_shrunk != _last_hitbox_shrunk:
				_last_hitbox_shrunk = _anti_bus_shrunk
				hitbox_debug_mesh.material_override = _hitbox_shader_mat_shrunk if _anti_bus_shrunk else _hitbox_shader_mat_normal

func _probe_client_anti_bus_shrink() -> void:
	var parent_n: Node = get_parent()
	if parent_n == null or not is_inside_tree():
		return
	var my_pos: Vector3 = global_position
	var enter_r: float = GameRulesScript.get_anti_bus_zone_enter_radius()
	if GameRulesScript.is_behind_goal_backwall(my_pos, team) or GameRulesScript.get_goal_zone_distance(my_pos, team) > enter_r:
		_anti_bus_shrunk = false
		return
	var def_count: int = 0
	for ch in parent_n.get_children():
		if not (ch is Node3D) or not is_instance_valid(ch):
			continue
		var ch_team: String = ""
		if "team" in ch:
			ch_team = str(ch.team)
		elif "current_team" in ch:
			ch_team = str(ch.current_team)
		if ch_team != team:
			continue
		if "is_dead" in ch and bool(ch.is_dead):
			continue
		if "is_armed" in ch and not bool(ch.is_armed):
			continue
		var p: Vector3 = (ch as Node3D).global_position
		if not GameRulesScript.is_behind_goal_backwall(p, team) and GameRulesScript.get_goal_zone_distance(p, team) <= enter_r:
			def_count += 1
			if def_count >= 2:
				break
	_anti_bus_shrunk = (def_count >= 2)

func _on_avatars_updated(_avatars: Dictionary) -> void:
	_refresh_avatar_texture()

func _get_visual_color() -> Color:
	if _visual_color_override.r >= 0.0:
		return _visual_color_override
	return TEAM_COLORS.get(team, Color(0.15, 0.75, 1.0))

func set_visual_color_override(col: Color) -> void:
	_visual_color_override = col
	set_team_color(col)

func clear_visual_color_override() -> void:
	_visual_color_override = Color(-1.0, -1.0, -1.0, -1.0)
	set_team_color(_get_visual_color())

func _refresh_avatar_texture(override_col: Color = Color(-1.0, -1.0, -1.0, -1.0)) -> void:
	if avatar_sprite == null:
		return
	var col: Color = override_col if override_col.r >= 0.0 else _get_visual_color()
	var resolved_hash: String = ""
	if not is_bot_proxy:
		if _nm != null and _nm.has_method("get_peer_avatar_hash"):
			resolved_hash = str(_nm.get_peer_avatar_hash(peer_id))
		if resolved_hash.is_empty():
			resolved_hash = avatar_hash
	avatar_sprite.texture = AvatarServiceScript.get_framed_3d_texture(resolved_hash, col, is_bot_proxy)

func _is_duel_mode() -> bool:
	if _gr == null and is_inside_tree():
		_gr = get_node_or_null("/root/GameRules")
	return _gr != null and _gr.has_method("is_duel") and _gr.is_duel()

func _should_show_xray() -> bool:
	return ((is_teammate and TEAMMATE_XRAY_ENABLED) or has_ball) and not is_dead and health > 0.0

func _setup_xray_silhouette(col: Color) -> void:
	xray_mesh = MeshInstance3D.new()
	xray_mesh.name = "XRaySilhouette"

	var is_duel_m: bool = _is_duel_mode()
	var box := BoxMesh.new()
	box.size = Vector3(0.55, 0.24, 0.55) if is_duel_m else Vector3(0.40, 0.12, 0.40)
	xray_mesh.mesh = box
	xray_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	xray_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	xray_mesh.ignore_occlusion_culling = true

	xray_mat = StandardMaterial3D.new()
	xray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	xray_mat.no_depth_test = true
	xray_mat.render_priority = 5
	xray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	xray_mat.albedo_color = Color(col.r, col.g, col.b, 0.65 if is_duel_m else 0.40) # alpha = 0.40 по ТЗ 8.1

	xray_mesh.material_override = xray_mat
	xray_mesh.visible = _should_show_xray()
	add_child(xray_mesh)

func _is_potato_preset() -> bool:
	if _ss == null and is_inside_tree():
		_ss = get_node_or_null("/root/SettingsService")
	if _ss == null:
		return false
	if _ss.has_method("is_potato_preset"):
		return bool(_ss.call("is_potato_preset"))
	if "graphics_quality_preset" in _ss:
		return int(_ss.get("graphics_quality_preset")) == 5
	return false

func _on_display_settings_changed() -> void:
	var potato: bool = _is_potato_preset()
	var want_blur: bool = not potato
	if want_blur != _built_with_prop_blur and is_instance_valid(_near_model):
		_build_or_update_model()
	if beacon_light:
		beacon_light.visible = has_ball and not is_dead and health > 0.0 and not potato

func _apply_lod_state(use_far: bool) -> void:
	_is_far_lod = use_far
	if is_instance_valid(_near_model):
		_near_model.visible = not use_far
	if is_instance_valid(_far_model):
		_far_model.visible = use_far
	drone_model = _far_model if (use_far and is_instance_valid(_far_model)) else _near_model

func _update_lod(cam: Camera3D) -> void:
	if cam == null:
		return
	var dist_sq: float = global_position.distance_squared_to(cam.global_position)
	if not _is_far_lod and dist_sq >= LOD_SIMPLE_ENTER_DIST_SQ:
		_apply_lod_state(true)
	elif _is_far_lod and dist_sq < LOD_SIMPLE_EXIT_DIST_SQ:
		_apply_lod_state(false)

func _build_or_update_model() -> void:
	if is_instance_valid(_near_model):
		_near_model.queue_free()
		_near_model = null
	if is_instance_valid(_far_model):
		_far_model.queue_free()
		_far_model = null
	drone_model = null

	var sc: float = get_model_scale()
	var offset_y: float = DroneModelBuilderScript.get_visual_center_offset_y(sc)
	var with_blur: bool = not _is_potato_preset()
	_built_with_prop_blur = with_blur

	# Гибридный LOD: < 18 м детальный cinewhoop (без blur на Картошке), >= 18 м 1-мешевый LOD
	_near_model = DroneModelBuilderScript.build_cinewhoop(class_id, false, with_blur)
	_near_model.name = "DroneVisualModel"
	_near_model.scale = Vector3(sc, sc, sc)
	_near_model.position.y = offset_y
	add_child(_near_model)

	_far_model = DroneModelBuilderScript.build_simple(class_id)
	_far_model.name = "DroneVisualModelLOD"
	_far_model.scale = Vector3(sc, sc, sc)
	_far_model.position.y = offset_y
	add_child(_far_model)

	var col: Color = _get_visual_color()
	for m in [_near_model, _far_model]:
		if m.has_method("set_team_color"):
			m.set_team_color(col)
		if is_dead and m.has_method("set_dead_visual"):
			m.set_dead_visual(true)

	_apply_lod_state(_is_far_lod)

	# Обводка Inverted Hull отключена ради FPS: команду показывает эмиссия модели (ТЗ 7.1)

func _update_name_text() -> void:
	if not name_label:
		return
	# TZ v0.9 §13.5: показывать только ник, без названия команды (команда различается цветом)
	name_label.text = player_name

func set_is_teammate(val: bool) -> void:
	if is_teammate == val and name_label != null:
		return
	is_teammate = val
	if name_label:
		name_label.no_depth_test = is_teammate or _is_duel_mode()
		name_label.visible = is_teammate and not _is_duel_mode() and not is_dead
	if xray_mesh:
		xray_mesh.visible = _should_show_xray()
	if drone_sound:
		drone_sound.set_relation(DroneSoundScript.Relation.ALLY if is_teammate else DroneSoundScript.Relation.ENEMY)
	if freeze_ice_sphere and freeze_ice_sphere.has_method("set_unfreeze_progress"):
		freeze_ice_sphere.set_unfreeze_progress(unfreeze_progress, is_teammate and is_frozen)
	if freeze_ice_sphere and freeze_ice_sphere.has_method("set_rescue_rings_visible"):
		freeze_ice_sphere.set_rescue_rings_visible(is_teammate and is_frozen)

func set_initial_transform(trans: Transform3D) -> void:
	global_transform = trans
	spawn_transform = trans
	target_pos = trans.origin
	target_rot = trans.basis.get_rotation_quaternion()
	_pos_err = Vector3.ZERO
	_net_extrap_time = 0.0
	is_initialized = true
	visible = true

## Удобный метод инициализации прокси (алиас set_player_info) — используется тестами и внешним кодом
func setup_proxy(p_id: int, p_name: String, p_team: String, p_class_id: String = "hybrid") -> void:
	set_player_info(p_id, p_name, p_team, p_class_id)

func set_player_info(p_id: int, p_name: String, p_team: String, p_class_id: String = "hybrid", p_is_bot: bool = false, p_avatar_hash: String = "") -> void:
	peer_id = p_id
	player_name = p_name
	team = p_team
	var resolved_is_bot: bool = p_is_bot or (p_id >= 9000 and p_id < 9100)
	if is_inside_tree():
		if _nm == null:
			_nm = get_node_or_null("/root/NetworkManager")
		if _nm != null and "players" in _nm and _nm.players.has(p_id):
			var p_entry = _nm.players[p_id]
			if p_entry != null and "is_bot" in p_entry:
				resolved_is_bot = bool(p_entry.is_bot)
	is_bot_proxy = resolved_is_bot
	avatar_hash = p_avatar_hash
	if not p_class_id.is_empty():
		class_id = p_class_id
	_log_net(1, "proxy_setup", {"peer_id": p_id, "name": p_name, "team": p_team, "class_id": class_id})

	_ensure_all_nodes()
	_bind_avatar_services()

	var col: Color = _get_visual_color()

	if name_label:
		_update_name_text()
		name_label.modulate = col.lerp(Color.WHITE, 0.58)
		name_label.no_depth_test = is_teammate or _is_duel_mode()
		name_label.visible = is_teammate and not _is_duel_mode() and not is_dead
	if duel_role_label:
		duel_role_label.modulate = col

	if beacon_light:
		beacon_light.light_color = col

	if trail:
		trail.set_team_color(col)
	if xray_mat:
		xray_mat.albedo_color = Color(col.r, col.g, col.b, 0.65 if _is_duel_mode() else 0.40)
	if xray_mesh:
		xray_mesh.visible = _should_show_xray()
	if drone_sound:
		drone_sound.set_relation(DroneSoundScript.Relation.ALLY if is_teammate else DroneSoundScript.Relation.ENEMY)

	_refresh_avatar_texture()
	_build_or_update_model()
	_update_debug_meshes(true)

func set_team_color(col: Color) -> void:
	if beacon_light:
		beacon_light.light_color = col
	if trail and trail.has_method("set_team_color"):
		trail.set_team_color(col)
	if xray_mat:
		xray_mat.albedo_color = Color(col.r, col.g, col.b, 0.65 if _is_duel_mode() else 0.40)
	if name_label:
		name_label.modulate = col.lerp(Color.WHITE, 0.58)
	if duel_role_label:
		duel_role_label.modulate = col
	if avatar_sprite:
		_refresh_avatar_texture(col)
	for m in [_near_model, _far_model]:
		if is_instance_valid(m) and m.has_method("set_team_color"):
			m.set_team_color(col)
	if is_instance_valid(drone_model) and drone_model != _near_model and drone_model != _far_model:
		if drone_model.has_method("set_team_color"):
			drone_model.set_team_color(col)

func apply_team_swap(new_team: String, is_tm: bool) -> void:
	team = new_team
	is_teammate = is_tm
	var col = TEAM_COLORS.get(team, Color(0.15, 0.75, 1.0))
	set_team_color(col)
	set_is_teammate(is_tm)
	_update_name_text()
	var brain = get_node_or_null("BotBrain")
	if brain and "team" in brain:
		brain.team = new_team

func die() -> void:
	if not is_dead:
		is_dead = true
		is_frozen = false
		unfreeze_progress = 0.0
		post_unfreeze_invuln = 0.0
		health = 0.0
		_log_net(1, "proxy_died", {"peer_id": peer_id, "name": player_name})
		if player_state:
			player_state.die()
		if freeze_ice_sphere and freeze_ice_sphere.has_method("reset_visuals"):
			freeze_ice_sphere.reset_visuals()
		DroneModelBuilderScript.spawn_explosion(get_parent() if get_parent() else self, global_position, false)
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_drone_explosion"):
			sfx.play_drone_explosion(global_position, false)
		for m in [_near_model, _far_model]:
			if is_instance_valid(m):
				if m.has_method("set_dead_visual"):
					m.set_dead_visual(true)
				DroneModelBuilderScript.remove_outline(m)
		if skull_label:
			skull_label.visible = true
		if name_label:
			name_label.visible = false
		if avatar_sprite:
			avatar_sprite.visible = false
		if ball_icon_label:
			ball_icon_label.visible = false
		if beacon_light:
			beacon_light.visible = false
		if xray_mesh:
			xray_mesh.visible = false
		if collision_debug_mesh:
			collision_debug_mesh.visible = false
		if hitbox_debug_mesh:
			hitbox_debug_mesh.visible = false
		if trail and trail.has_method("clear_trail"):
			trail.clear_trail()
		var tree = get_tree()
		if tree and tree.root:
			var kf = tree.root.find_child("KillFeed", true, false)
			if kf and kf.has_method("add_event"):
				kf.add_event(-1, net_peer_id, "crash")

var has_ball: bool = false

func set_has_ball(val: bool) -> void:
	has_ball = val
	if player_state:
		if val and not player_state.has_ball:
			player_state.pickup_ball()
		elif not val and player_state.has_ball:
			player_state.lose_ball()
	if xray_mesh:
		# Виден сквозь стены если союзник ИЛИ если является носителем мяча (ДОК §4)
		xray_mesh.visible = _should_show_xray()
	if ball_icon_label:
		ball_icon_label.visible = has_ball and not is_dead and health > 0.0
	if beacon_light:
		beacon_light.visible = has_ball and not is_dead and health > 0.0 and not _is_potato_preset()
		beacon_light.light_energy = 6.0 if has_ball else 3.5
		beacon_light.omni_range = 12.0 if has_ball else 8.0

func set_frozen_state(frozen: bool, progress: float = 0.0, invuln: float = 0.0) -> void:
	_ensure_all_nodes()
	is_frozen = frozen
	unfreeze_progress = clampf(progress, 0.0, 1.0) if frozen else 0.0
	post_unfreeze_invuln = maxf(0.0, invuln) if not frozen else 0.0
	if player_state:
		player_state.is_frozen = frozen
	if frozen:
		target_vel = Vector3.ZERO
	if freeze_ice_sphere:
		if freeze_ice_sphere.has_method("sync_radius_to_hitbox"):
			freeze_ice_sphere.sync_radius_to_hitbox()
		if freeze_ice_sphere.has_method("set_frozen"):
			freeze_ice_sphere.set_frozen(frozen)
		if freeze_ice_sphere.has_method("set_unfreeze_progress"):
			freeze_ice_sphere.set_unfreeze_progress(unfreeze_progress, is_teammate and frozen)
		if freeze_ice_sphere.has_method("set_rescue_rings_visible"):
			freeze_ice_sphere.set_rescue_rings_visible(is_teammate and frozen)
		if freeze_ice_sphere.has_method("set_invuln_active"):
			freeze_ice_sphere.set_invuln_active(post_unfreeze_invuln > 0.0 and not frozen, post_unfreeze_invuln)
	_update_debug_meshes(false)


func set_unfreeze_progress(progress: float) -> void:
	_ensure_all_nodes()
	unfreeze_progress = clampf(progress, 0.0, 1.0)
	if freeze_ice_sphere and freeze_ice_sphere.has_method("set_unfreeze_progress"):
		freeze_ice_sphere.set_unfreeze_progress(unfreeze_progress, is_teammate and is_frozen)
	if freeze_ice_sphere and freeze_ice_sphere.has_method("set_rescue_rings_visible"):
		freeze_ice_sphere.set_rescue_rings_visible(is_teammate and is_frozen)


func reset_drone(_full_reset: bool = false) -> void:
	is_dead = false
	is_frozen = false
	spectator_hide_debug_meshes = false
	unfreeze_progress = 0.0
	post_unfreeze_invuln = 0.0
	health = 100.0
	set_has_ball(false)
	target_vel = Vector3.ZERO
	_pos_err = Vector3.ZERO
	_net_extrap_time = 0.0
	if player_state:
		player_state.respawn()
	if freeze_ice_sphere and freeze_ice_sphere.has_method("reset_visuals"):
		freeze_ice_sphere.reset_visuals()
	if trail and trail.has_method("clear_trail"):
		trail.clear_trail()
	for m in [_near_model, _far_model]:
		if is_instance_valid(m) and m.has_method("set_dead_visual"):
			m.set_dead_visual(false)
	if drone_model or is_instance_valid(_near_model) or is_instance_valid(_far_model):
		var col: Color = _get_visual_color()
		set_team_color(col)
	if skull_label:
		skull_label.visible = false
	if xray_mesh:
		xray_mesh.visible = _should_show_xray()
	_anti_bus_shrunk = false
	_anti_bus_shrunk_authoritative = false
	_update_debug_meshes(true)

func apply_network_state(state: Dictionary) -> void:
	var was_initialized: bool = is_initialized
	var was_dead: bool = is_dead
	if not is_initialized:
		is_initialized = true
		visible = true
		_log_net(1, "proxy_first_state", {"peer_id": peer_id})
	if state.has("pos"):
		var cur_pos: Vector3 = global_position if is_inside_tree() else position
		target_pos = state["pos"]
		_net_extrap_time = 0.0
		var snap_dist: float = cur_pos.distance_to(target_pos)
		if not was_initialized or cur_pos == Vector3.ZERO or snap_dist > 20.0:
			if was_initialized and cur_pos != Vector3.ZERO and snap_dist > 20.0:
				_log_net(2, "proxy_pos_snap", {"peer_id": peer_id, "dist": snappedf(snap_dist, 0.1)})
				_log_net_bb( "proxy_snap", "pid=%d dist=%.1f" % [peer_id, snap_dist])
			_pos_err = Vector3.ZERO
			if is_inside_tree():
				global_position = target_pos
			else:
				position = target_pos
		else:
			_pos_err = cur_pos - target_pos
	if state.has("rot"):
		target_rot = state["rot"]
	if state.has("vel"):
		target_vel = state["vel"]
	if state.has("thr"):
		target_thr = float(state["thr"])
	if state.has("is_dead"):
		is_dead = bool(state["is_dead"])
	if state.has("hp"):
		health = float(state["hp"])
		if health <= 0.0:
			is_dead = true
		if xray_mesh:
			xray_mesh.visible = _should_show_xray()
	if state.has("has_ball"):
		var nm_hb: Node = _get_nm()
		if nm_hb == null or not nm_hb.is_host:
			set_has_ball(bool(state["has_ball"]))
	if state.has("is_frozen"):
		var nm_fr: Node = _get_nm()
		if nm_fr == null or not nm_fr.is_network_active or not nm_fr.is_host:
			var next_fr: bool = bool(state["is_frozen"])
			if next_fr != is_frozen:
				set_frozen_state(next_fr, unfreeze_progress, post_unfreeze_invuln)
	if was_initialized and not was_dead and is_dead:
		if not is_instance_valid(_sfx) and is_inside_tree():
			_sfx = get_node_or_null("/root/SfxService")
		if is_instance_valid(_sfx) and _sfx.has_method("play_drone_explosion"):
			_sfx.play_drone_explosion(global_position if is_inside_tree() else position, false)

func _get_nm() -> Node:
	if is_instance_valid(_nm):
		return _nm
	if is_inside_tree():
		_nm = get_node_or_null("/root/NetworkManager")
		_nm_checked = (_nm != null)
	return _nm

func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	if player_state:
		player_state.update(delta)
	if post_unfreeze_invuln > 0.0 and not is_frozen:
		post_unfreeze_invuln = maxf(0.0, post_unfreeze_invuln - delta)

	# Предсказание движения по скорости между сетевыми пакетами (до 100 мс) + error-decay без отставания
	if not is_frozen and _net_extrap_time < 0.10 and target_vel.length_squared() > 0.0001:
		var extrap_dt: float = minf(delta, 0.10 - _net_extrap_time)
		target_pos += target_vel * extrap_dt
	_net_extrap_time += delta

	if _pos_err.length_squared() > 625.0:
		_pos_err = Vector3.ZERO
	else:
		_pos_err *= exp(-19.0 * delta)
		if _pos_err.length_squared() < 1e-6:
			_pos_err = Vector3.ZERO
	global_position = target_pos + _pos_err

	var smooth_k: float = 1.0 - exp(-20.0 * delta)
	var cur_q = global_transform.basis.get_rotation_quaternion()
	global_transform.basis = Basis(cur_q.slerp(target_rot, smooth_k))

	if trail:
		trail.set_active(Vector3.ZERO if is_frozen else target_vel)
	var is_dead_now: bool = (is_dead or health <= 0.0)
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	_update_lod(cam)

	# Вращение пропеллеров и звук полёта (только пока дрон жив и не заморожен)
	if not is_dead_now and not is_frozen:
		if not _is_far_lod and is_instance_valid(_near_model) and _near_model.has_method("spin_propellers"):
			_near_model.spin_propellers(delta, max(0.25, target_thr))
		if drone_sound:
			if drone_sound._is_stopped:
				drone_sound.start_sound()
				_sound_telemetry_acc = 1.0 / 60.0
			_sound_telemetry_acc += delta
			if _sound_telemetry_acc >= 1.0 / 60.0:
				_sound_telemetry_acc = 0.0
				var est_rates := Vector3(current_sticks.z, current_sticks.y, current_sticks.x) * 450.0
				drone_sound.update_full_telemetry(target_thr, target_vel, Basis(target_rot.normalized()), est_rates)
	else:
		if drone_sound and not drone_sound._is_stopped:
			drone_sound.stop_sound()
		_sound_telemetry_acc = 0.0

	var is_duel_m: bool = _is_duel_mode()
	var is_football_m: bool = GameRulesScript.is_football()
	if not is_dead_now and _show_drone_hitbox:
		if not _anti_bus_shrunk_authoritative and is_football_m and GameRulesScript.anti_bus_mode != GameRulesScript.AntiBusMode.FOUR_SEC_RULE:
			_anti_bus_client_probe_acc += delta
			if _anti_bus_client_probe_acc >= 0.15:
				_anti_bus_client_probe_acc = 0.0
				_probe_client_anti_bus_shrink()
		elif not is_football_m and _anti_bus_shrunk:
			_anti_bus_shrunk = false
	var any_debug_vis: bool = (collision_debug_mesh != null and collision_debug_mesh.visible) or (hitbox_debug_mesh != null and hitbox_debug_mesh.visible)
	if _show_drone_collision or _show_drone_hitbox or any_debug_vis:
		_update_debug_meshes(false)
	_marker_lod_acc += delta
	_update_overhead_markers(cam, is_dead_now, is_duel_m)


## Обновление 3D-меток над дроном (без аллокаций в _process).
## Позиции обновляются каждый кадр (чтобы ники не двоились), а расчёт дистанции/масштаба/LOD/alpha — до 30 Гц.
func _update_overhead_markers(cam: Camera3D, is_dead_now: bool, is_duel_m: bool) -> void:
	if is_dead_now:
		if skull_label:
			if not skull_label.visible:
				skull_label.visible = true
			skull_label.global_position = global_position + Vector3(0.0, 0.55, 0.0)
		if name_label and name_label.visible:
			name_label.visible = false
		if avatar_sprite and avatar_sprite.visible:
			avatar_sprite.visible = false
		if ball_icon_label and ball_icon_label.visible:
			ball_icon_label.visible = false
		if duel_role_label and duel_role_label.visible:
			duel_role_label.visible = false
		return

	if skull_label and skull_label.visible:
		skull_label.visible = false

	if cam == null:
		if duel_role_label and duel_role_label.visible != is_duel_m:
			duel_role_label.visible = is_duel_m
		if ball_icon_label:
			var want_b: bool = has_ball and not is_duel_m
			if ball_icon_label.visible != want_b:
				ball_icon_label.visible = want_b
		return

	var refresh_lod: bool = (not _marker_lod_init) or (_marker_lod_acc >= 1.0 / 30.0)
	if refresh_lod:
		_marker_lod_init = true
		_marker_lod_acc = 0.0
		_cached_marker_dist = global_position.distance_to(cam.global_position)
		if not is_equal_approx(cam.fov, _cached_cam_fov):
			_cached_cam_fov = cam.fov
			_cached_tan_half = tan(deg_to_rad(cam.fov) * 0.5)
		_cached_av_scale = calculate_avatar_distance_scale(_cached_marker_dist) * _avatar_scale_mult
		_cached_role_sc = clampf(1.25 - _cached_marker_dist * 0.008, 0.85, 1.30)
		if _ss != null and _ss.has_method("get_marker_alpha"):
			_cached_nick_alpha = _ss.get_marker_alpha(_cached_marker_dist, 10.0, 90.0, 0.28)
		else:
			_cached_nick_alpha = 1.0

	var screen_h_world: float = maxf(0.01, _cached_marker_dist * 2.0 * _cached_tan_half)
	var cam_up: Vector3 = cam.global_transform.basis.y
	var nick_screen_off: float = clampf(0.036 * screen_h_world, 0.28, 2.6)
	var nick_pos: Vector3 = global_position + cam_up * nick_screen_off
	var av_scale: float = _cached_av_scale

	if is_duel_m:
		if name_label and name_label.visible:
			name_label.visible = false
		var duel_pos: Vector3 = global_position + Vector3(0.0, 0.55, 0.0)
		if duel_role_label:
			if not duel_role_label.visible:
				duel_role_label.visible = true
			duel_role_label.global_position = duel_pos
			if refresh_lod:
				duel_role_label.scale = Vector3(_cached_role_sc, _cached_role_sc, _cached_role_sc)
		if avatar_sprite:
			if avatar_sprite.visible != _show_enemy_avatar:
				avatar_sprite.visible = _show_enemy_avatar
			if avatar_sprite.visible:
				if not avatar_sprite.no_depth_test:
					avatar_sprite.no_depth_test = true
				if not avatar_sprite.ignore_occlusion_culling:
					avatar_sprite.ignore_occlusion_culling = true
				if refresh_lod:
					avatar_sprite.scale = Vector3(av_scale, av_scale, av_scale)
				avatar_sprite.global_position = duel_pos + cam_up * ((0.036 + 0.020 * av_scale) * screen_h_world)
		if ball_icon_label and ball_icon_label.visible:
			ball_icon_label.visible = false
	else:
		if duel_role_label and duel_role_label.visible:
			duel_role_label.visible = false
		if is_teammate:
			var show_name: bool = (_ally_avatar_mode == 0 or _ally_avatar_mode == 2)
			var show_av: bool = (_ally_avatar_mode == 0 or _ally_avatar_mode == 1)
			if name_label:
				if not name_label.no_depth_test:
					name_label.no_depth_test = true
				name_label.global_position = nick_pos
				if not name_label.fixed_size:
					name_label.fixed_size = true
					name_label.pixel_size = 0.0014
				if refresh_lod:
					name_label.scale = Vector3.ONE
				if name_label.visible != show_name:
					name_label.visible = show_name
			if avatar_sprite:
				if avatar_sprite.visible != show_av:
					avatar_sprite.visible = show_av
				if show_av:
					if not avatar_sprite.no_depth_test:
						avatar_sprite.no_depth_test = true
					if not avatar_sprite.ignore_occlusion_culling:
						avatar_sprite.ignore_occlusion_culling = true
					if refresh_lod:
						avatar_sprite.scale = Vector3(av_scale, av_scale, av_scale)
					if show_name:
						avatar_sprite.global_position = nick_pos + cam_up * ((0.034 + 0.020 * av_scale) * screen_h_world)
					else:
						avatar_sprite.global_position = nick_pos + cam_up * (0.012 * av_scale * screen_h_world)
		else:
			if name_label and name_label.visible:
				name_label.visible = false
			if avatar_sprite:
				if avatar_sprite.visible != _show_enemy_avatar:
					avatar_sprite.visible = _show_enemy_avatar
				if avatar_sprite.visible:
					if avatar_sprite.no_depth_test:
						avatar_sprite.no_depth_test = false
					if avatar_sprite.ignore_occlusion_culling:
						avatar_sprite.ignore_occlusion_culling = false
					if refresh_lod:
						avatar_sprite.scale = Vector3(av_scale, av_scale, av_scale)
					avatar_sprite.global_position = nick_pos + cam_up * (0.012 * av_scale * screen_h_world)
		if ball_icon_label:
			if ball_icon_label.visible != has_ball:
				ball_icon_label.visible = has_ball
			if ball_icon_label.visible:
				if refresh_lod:
					ball_icon_label.scale = Vector3(_ball_icon_scale_mult, _ball_icon_scale_mult, _ball_icon_scale_mult)
				if avatar_sprite != null and avatar_sprite.visible:
					ball_icon_label.global_position = avatar_sprite.global_position + cam_up * ((0.020 + 0.018 * av_scale + 0.014 * _ball_icon_scale_mult) * screen_h_world)
				elif name_label != null and name_label.visible:
					ball_icon_label.global_position = nick_pos + cam_up * (ICON_SCREEN_OFFSET * screen_h_world)
				else:
					ball_icon_label.global_position = nick_pos + cam_up * (0.016 * screen_h_world)

	if refresh_lod and _ss != null and _ss.has_method("get_marker_alpha"):
		var ma: float = _cached_nick_alpha
		if name_label and not is_equal_approx(name_label.modulate.a, ma):
			name_label.modulate.a = ma
			name_label.outline_modulate.a = ma * 0.9
		if avatar_sprite and not is_equal_approx(avatar_sprite.modulate.a, ma):
			avatar_sprite.modulate.a = ma
		if ball_icon_label and not is_equal_approx(ball_icon_label.modulate.a, ma):
			ball_icon_label.modulate.a = ma
		if duel_role_label and not is_equal_approx(duel_role_label.modulate.a, ma):
			duel_role_label.modulate.a = ma
			duel_role_label.outline_modulate.a = ma * 0.95

func _log_net(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"NET", lvl, evt, data)

func _log_net_bb(tag: String, msg: String) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.blackbox(&"NET", tag, msg)
