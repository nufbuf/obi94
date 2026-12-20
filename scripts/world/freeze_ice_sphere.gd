class_name FreezeIceSphere
extends Node3D

# ==============================================================================
# FreezeIceSphere — 3D ледяная сфера с сосульками для режима «Заморозка» (П5б, Этап 3)
# - Единый кэшированный low-poly ArrayMesh (сфера R=1.15 м + 10 сосулек, без коллизии)
# - Лёгкие spatial-шейдеры без refraction/transmission и без динамических ламп (120 Гц Forward+)
# - 3D-индикатор прогресса разморозки над сферой (кольцо + %) и мигание post_unfreeze_invuln
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const SPHERE_LON_SEGMENTS: int = 12
const SPHERE_LAT_SEGMENTS: int = 8
const ICICLE_SIDES: int = 5
const ICICLE_COUNT: int = 10

static var _cached_ice_mesh: ArrayMesh = null
static var _cached_ice_mat: ShaderMaterial = null
static var _cached_invuln_mat: ShaderMaterial = null
static var _cached_ring_mesh: QuadMesh = null
static var _cached_ring_shader: Shader = null
static var _cached_unit_circle_mesh: ArrayMesh = null

var ice_mesh: MeshInstance3D = null
var _last_invuln_tenths: int = -1
var invuln_mesh: MeshInstance3D = null
var indicator_root: Node3D = null
var progress_ring: MeshInstance3D = null
var progress_label: Label3D = null
var rescue_rings_root: Node3D = null
var inner_zone_ring: MeshInstance3D = null
var outer_flyby_ring: MeshInstance3D = null
var status_note_label: Label3D = null
var shield_label: Label3D = null

var _ring_mat: ShaderMaterial = null
var _inner_zone_mat: StandardMaterial3D = null
var _outer_flyby_mat: StandardMaterial3D = null
var _nodes_ready: bool = false

var is_frozen_visual: bool = false
var current_sphere_radius: float = GameRulesScript.FREEZE_ICE_SPHERE_RADIUS
var _unfreeze_progress: float = 0.0
var _show_indicator: bool = false
var _rescue_rings_allowed: bool = false
var _anti_camp_active: bool = false
var _note_timer: float = 0.0
var _invuln_active: bool = false
var _invuln_timer: float = 0.0
var _blink_acc: float = 0.0


static func get_cached_ice_mesh() -> ArrayMesh:
	if _cached_ice_mesh != null:
		return _cached_ice_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var radius: float = GameRulesScript.FREEZE_ICE_SPHERE_RADIUS
	# 1. Low-poly UV sphere
	for lat in range(SPHERE_LAT_SEGMENTS):
		var v0: float = float(lat) / float(SPHERE_LAT_SEGMENTS)
		var v1: float = float(lat + 1) / float(SPHERE_LAT_SEGMENTS)
		var theta0: float = v0 * PI
		var theta1: float = v1 * PI
		for lon in range(SPHERE_LON_SEGMENTS):
			var u0: float = float(lon) / float(SPHERE_LON_SEGMENTS)
			var u1: float = float(lon + 1) / float(SPHERE_LON_SEGMENTS)
			var phi0: float = u0 * TAU
			var phi1: float = u1 * TAU

			var p00: Vector3 = _sphere_point(radius, theta0, phi0)
			var p10: Vector3 = _sphere_point(radius, theta1, phi0)
			var p11: Vector3 = _sphere_point(radius, theta1, phi1)
			var p01: Vector3 = _sphere_point(radius, theta0, phi1)

			if lat > 0:
				_add_tri(st, p00, p01, p11)
			if lat < SPHERE_LAT_SEGMENTS - 1:
				_add_tri(st, p00, p11, p10)

	# 2. 10 детерминированных процедурных сосулек по нижней и экваториальной части сферы (всегда строго вниз)
	var icicle_specs: Array = [
		# Нижние сосульки (свисают вниз под сферой)
		{"dir": Vector3(0.0, -1.0, 0.0), "base_r": 0.19, "len": 0.72},
		{"dir": Vector3(0.45, -0.86, 0.22), "base_r": 0.14, "len": 0.56},
		{"dir": Vector3(-0.42, -0.88, -0.20), "base_r": 0.15, "len": 0.58},
		{"dir": Vector3(0.18, -0.88, -0.44), "base_r": 0.13, "len": 0.50},
		{"dir": Vector3(-0.24, -0.87, 0.43), "base_r": 0.14, "len": 0.52},
		# Боковые и экваториальные сосульки (тоже свисают строго вниз)
		{"dir": Vector3(0.86, -0.30, 0.41), "base_r": 0.14, "len": 0.48},
		{"dir": Vector3(-0.84, -0.28, -0.46), "base_r": 0.14, "len": 0.46},
		{"dir": Vector3(0.32, -0.25, -0.91), "base_r": 0.13, "len": 0.45},
		{"dir": Vector3(-0.36, -0.22, 0.90), "base_r": 0.13, "len": 0.44},
		{"dir": Vector3(0.72, -0.22, -0.66), "base_r": 0.12, "len": 0.40},
	]
	for spec in icicle_specs:
		var anchor_dir: Vector3 = (spec["dir"] as Vector3).normalized()
		var anchor: Vector3 = anchor_dir * (radius * 0.92)
		var spike_dir: Vector3 = Vector3.DOWN
		var base_r: float = float(spec["base_r"])
		var spike_len: float = float(spec["len"])
		_add_icicle_cone(st, anchor, spike_dir, base_r, spike_len)

	st.generate_normals()
	_cached_ice_mesh = st.commit()
	return _cached_ice_mesh


static func _sphere_point(r: float, theta: float, phi: float) -> Vector3:
	var sin_t: float = sin(theta)
	return Vector3(
		r * sin_t * cos(phi),
		r * cos(theta),
		r * sin_t * sin(phi)
	)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _add_icicle_cone(st: SurfaceTool, base_center: Vector3, dir: Vector3, base_r: float, length: float) -> void:
	var n_dir: Vector3 = dir.normalized()
	var up_ref: Vector3 = Vector3.FORWARD if absf(n_dir.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var tangent: Vector3 = n_dir.cross(up_ref).normalized()
	var bitangent: Vector3 = n_dir.cross(tangent).normalized()
	var tip: Vector3 = base_center + n_dir * length
	var ring: Array[Vector3] = []
	for i in range(ICICLE_SIDES):
		var ang: float = TAU * float(i) / float(ICICLE_SIDES)
		ring.append(base_center + (tangent * cos(ang) + bitangent * sin(ang)) * base_r)
	for i in range(ICICLE_SIDES):
		var next_i: int = (i + 1) % ICICLE_SIDES
		_add_tri(st, ring[i], ring[next_i], tip)
		_add_tri(st, base_center, ring[next_i], ring[i])


static func _get_ice_material() -> ShaderMaterial:
	if _cached_ice_mat != null:
		return _cached_ice_mat
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec4 base_color : source_color = vec4(0.32, 0.80, 1.0, 0.30);
uniform vec4 rim_color : source_color = vec4(0.78, 0.96, 1.0, 0.72);

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.3);
	vec3 col = mix(base_color.rgb, rim_color.rgb, fresnel);
	ALBEDO = col;
	EMISSION = col * (0.28 + fresnel * 0.55);
	ALPHA = clamp(mix(base_color.a, rim_color.a, fresnel), 0.18, 0.76);
}
"""
	_cached_ice_mat = ShaderMaterial.new()
	_cached_ice_mat.shader = sh
	return _cached_ice_mat


static func _get_invuln_material() -> ShaderMaterial:
	if _cached_invuln_mat != null:
		return _cached_invuln_mat
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform vec4 halo_color : source_color = vec4(0.55, 0.94, 1.0, 0.55);

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.6);
	ALBEDO = halo_color.rgb;
	ALPHA = fresnel * halo_color.a;
}
"""
	_cached_invuln_mat = ShaderMaterial.new()
	_cached_invuln_mat.shader = sh
	return _cached_invuln_mat


static func _get_ring_mesh() -> QuadMesh:
	if _cached_ring_mesh != null:
		return _cached_ring_mesh
	_cached_ring_mesh = QuadMesh.new()
	_cached_ring_mesh.size = Vector2(0.62, 0.62)
	return _cached_ring_mesh


static func get_cached_unit_circle_mesh() -> ArrayMesh:
	if _cached_unit_circle_mesh != null:
		return _cached_unit_circle_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	const SEGS: int = 48
	const STEP: float = TAU / float(SEGS)
	for i in range(SEGS):
		var a0: float = float(i) * STEP
		var a1: float = float(i + 1) * STEP
		st.add_vertex(Vector3(cos(a0), 0.0, sin(a0)))
		st.add_vertex(Vector3(cos(a1), 0.0, sin(a1)))
	_cached_unit_circle_mesh = st.commit()
	return _cached_unit_circle_mesh


static func _get_ring_shader() -> Shader:
	if _cached_ring_shader != null:
		return _cached_ring_shader
	_cached_ring_shader = Shader.new()
	_cached_ring_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, cull_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 bg_color : source_color = vec4(0.06, 0.14, 0.24, 0.65);
uniform vec4 fill_color : source_color = vec4(0.35, 0.92, 1.0, 0.95);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring_mask = smoothstep(0.56, 0.60, r) * (1.0 - smoothstep(0.84, 0.88, r));
	if (ring_mask < 0.01) {
		discard;
	}
	float angle = atan(p.x, -p.y);
	if (angle < 0.0) {
		angle += 6.28318530718;
	}
	float frac = angle / 6.28318530718;
	float active = step(frac, clamp(progress, 0.0, 1.0));
	vec4 col = mix(bg_color, fill_color, active);
	ALBEDO = col.rgb;
	ALPHA = col.a * ring_mask;
}
"""
	return _cached_ring_shader


func _ready() -> void:
	_ensure_nodes()
	var ss: Node = get_node_or_null("/root/SettingsService")
	if ss != null and ss.has_signal("gameplay_options_changed") and not ss.gameplay_options_changed.is_connected(_sync_indicator_visibility):
		ss.gameplay_options_changed.connect(_sync_indicator_visibility)


func _ensure_nodes() -> void:
	if _nodes_ready:
		return
	_nodes_ready = true

	var shared_mesh: ArrayMesh = get_cached_ice_mesh()

	ice_mesh = MeshInstance3D.new()
	ice_mesh.name = "IceMesh"
	ice_mesh.mesh = shared_mesh
	ice_mesh.material_override = _get_ice_material()
	ice_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ice_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ice_mesh.visible = false
	add_child(ice_mesh)

	invuln_mesh = MeshInstance3D.new()
	invuln_mesh.name = "InvulnHaloMesh"
	invuln_mesh.mesh = shared_mesh
	invuln_mesh.scale = Vector3.ONE * 1.07
	invuln_mesh.material_override = _get_invuln_material()
	invuln_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	invuln_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	invuln_mesh.visible = false
	add_child(invuln_mesh)

	indicator_root = Node3D.new()
	indicator_root.name = "UnfreezeIndicator"
	indicator_root.position = Vector3(0.0, GameRulesScript.FREEZE_ICE_SPHERE_RADIUS + 0.45, 0.0)
	indicator_root.visible = false
	add_child(indicator_root)

	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = _get_ring_shader()
	_ring_mat.set_shader_parameter("progress", 0.0)

	progress_ring = MeshInstance3D.new()
	progress_ring.name = "ProgressRing"
	progress_ring.mesh = _get_ring_mesh()
	progress_ring.material_override = _ring_mat
	progress_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	progress_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	indicator_root.add_child(progress_ring)

	progress_label = Label3D.new()
	progress_label.name = "ProgressLabel"
	progress_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	progress_label.no_depth_test = true
	progress_label.fixed_size = true
	progress_label.pixel_size = 0.0018
	progress_label.font_size = 38
	progress_label.render_priority = 30
	progress_label.position = Vector3(0.0, 0.44, 0.0)
	progress_label.modulate = Color(0.75, 0.96, 1.0, 1.0)
	progress_label.outline_modulate = Color(0.04, 0.08, 0.14, 0.95)
	progress_label.outline_size = 10
	progress_label.text = "❄ 0%"
	indicator_root.add_child(progress_label)

	rescue_rings_root = Node3D.new()
	rescue_rings_root.name = "RescueRings"
	rescue_rings_root.visible = false
	add_child(rescue_rings_root)

	var circle_mesh: ArrayMesh = get_cached_unit_circle_mesh()
	_inner_zone_mat = StandardMaterial3D.new()
	_inner_zone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_inner_zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_inner_zone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_inner_zone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_inner_zone_mat.albedo_color = Color(0.35, 0.95, 1.0, 0.72)

	inner_zone_ring = MeshInstance3D.new()
	inner_zone_ring.name = "InnerRescueRing"
	inner_zone_ring.mesh = circle_mesh
	inner_zone_ring.scale = Vector3.ONE * GameRulesScript.FREEZE_UNFREEZE_RADIUS
	inner_zone_ring.material_override = _inner_zone_mat
	inner_zone_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner_zone_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	rescue_rings_root.add_child(inner_zone_ring)

	_outer_flyby_mat = StandardMaterial3D.new()
	_outer_flyby_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outer_flyby_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_outer_flyby_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_outer_flyby_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_outer_flyby_mat.albedo_color = Color(0.72, 1.0, 0.28, 0.42)

	outer_flyby_ring = MeshInstance3D.new()
	outer_flyby_ring.name = "OuterFlybyRing"
	outer_flyby_ring.mesh = circle_mesh
	outer_flyby_ring.scale = Vector3.ONE * GameRulesScript.FREEZE_FLYBY_RADIUS
	outer_flyby_ring.material_override = _outer_flyby_mat
	outer_flyby_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outer_flyby_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	rescue_rings_root.add_child(outer_flyby_ring)

	status_note_label = Label3D.new()
	status_note_label.name = "StatusNoteLabel"
	status_note_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_note_label.no_depth_test = true
	status_note_label.fixed_size = true
	status_note_label.pixel_size = 0.0017
	status_note_label.font_size = 32
	status_note_label.render_priority = 31
	status_note_label.position = Vector3(0.0, GameRulesScript.FREEZE_ICE_SPHERE_RADIUS + 1.25, 0.0)
	status_note_label.modulate = Color(0.85, 1.0, 0.55, 1.0)
	status_note_label.outline_modulate = Color(0.04, 0.08, 0.14, 0.95)
	status_note_label.outline_size = 9
	status_note_label.visible = false
	add_child(status_note_label)

	shield_label = Label3D.new()
	shield_label.name = "ShieldLabel"
	shield_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	shield_label.no_depth_test = true
	shield_label.fixed_size = true
	shield_label.pixel_size = 0.0016
	shield_label.font_size = 30
	shield_label.render_priority = 31
	shield_label.position = Vector3(0.0, 1.25, 0.0)
	shield_label.modulate = Color(0.58, 0.96, 1.0, 1.0)
	shield_label.outline_modulate = Color(0.04, 0.08, 0.14, 0.95)
	shield_label.outline_size = 9
	shield_label.text = I18nScript.t("🛡 SHIELD")
	shield_label.visible = false
	add_child(shield_label)

	sync_radius_to_hitbox()


func sync_radius_to_hitbox(target_radius: float = -1.0) -> void:
	var r: float = GameRulesScript.get_player_touch_radius() if target_radius <= 0.0 else maxf(0.1, target_radius)
	var base_r: float = maxf(0.01, GameRulesScript.FREEZE_ICE_SPHERE_RADIUS)
	var s: float = r / base_r
	current_sphere_radius = r
	if ice_mesh:
		ice_mesh.scale = Vector3.ONE * s
	if invuln_mesh:
		invuln_mesh.scale = Vector3.ONE * (s * 1.07)
	if indicator_root:
		indicator_root.position = Vector3(0.0, r + 0.45, 0.0)
	if status_note_label:
		status_note_label.position = Vector3(0.0, r + 1.25, 0.0)
	if shield_label:
		shield_label.position = Vector3(0.0, maxf(1.25, r + 0.25), 0.0)


func _lock_world_upright() -> void:
	if is_inside_tree():
		global_transform = Transform3D(Basis.IDENTITY, global_position)
	else:
		transform.basis = Basis.IDENTITY


func set_frozen(active: bool) -> void:
	_ensure_nodes()
	is_frozen_visual = active
	if ice_mesh:
		ice_mesh.visible = active
	if active:
		sync_radius_to_hitbox()
		_lock_world_upright()
		_invuln_active = false
		_invuln_timer = 0.0
		if invuln_mesh:
			invuln_mesh.visible = false
		if shield_label:
			shield_label.visible = false
	else:
		_anti_camp_active = false
		_note_timer = 0.0
		if status_note_label:
			status_note_label.visible = false
	_sync_indicator_visibility()


func set_rescue_rings_visible(vis: bool) -> void:
	_ensure_nodes()
	_rescue_rings_allowed = vis
	_sync_indicator_visibility()


func set_anti_camp_active(active: bool) -> void:
	_ensure_nodes()
	_anti_camp_active = active and is_frozen_visual
	if _inner_zone_mat:
		_inner_zone_mat.albedo_color = Color(1.0, 0.72, 0.25, 0.85) if _anti_camp_active else Color(0.35, 0.95, 1.0, 0.72)
	if _anti_camp_active:
		if status_note_label:
			status_note_label.text = I18nScript.t("🔥 ANTI-CAMPING: ICE MELTING")
			status_note_label.modulate = Color(1.0, 0.78, 0.30, 1.0)
			status_note_label.visible = true
	elif _note_timer <= 0.0 and status_note_label:
		status_note_label.visible = false


func flash_status_note(text: String, col: Color = Color(0.55, 1.0, 0.72, 1.0), duration: float = 1.6) -> void:
	_ensure_nodes()
	if not status_note_label:
		return
	status_note_label.text = text
	status_note_label.modulate = col
	status_note_label.visible = true
	_note_timer = maxf(0.2, duration)


func set_unfreeze_progress(progress: float, show_indicator: bool = true) -> void:
	_ensure_nodes()
	_unfreeze_progress = clampf(progress, 0.0, 1.0)
	_show_indicator = show_indicator
	if _ring_mat:
		_ring_mat.set_shader_parameter("progress", _unfreeze_progress)
	if progress_label:
		var pct: int = int(round(_unfreeze_progress * 100.0))
		progress_label.text = "❄ %d%%" % pct
	_sync_indicator_visibility()


func set_invuln_active(active: bool, time_left: float = 0.0) -> void:
	_ensure_nodes()
	_invuln_active = active and not is_frozen_visual
	_invuln_timer = maxf(0.0, time_left) if _invuln_active else 0.0
	_blink_acc = 0.0
	if _invuln_active:
		sync_radius_to_hitbox()
		_lock_world_upright()
	if invuln_mesh:
		invuln_mesh.visible = _invuln_active
	if shield_label:
		shield_label.visible = _invuln_active
		if _invuln_active and _invuln_timer > 0.0:
			_last_invuln_tenths = int(round(_invuln_timer * 10.0))
			shield_label.text = I18nScript.t("🛡 SHIELD %.1fs") % _invuln_timer
		else:
			_last_invuln_tenths = -1


func reset_visuals() -> void:
	_ensure_nodes()
	is_frozen_visual = false
	_unfreeze_progress = 0.0
	_show_indicator = false
	_rescue_rings_allowed = false
	_anti_camp_active = false
	_note_timer = 0.0
	_invuln_active = false
	_invuln_timer = 0.0
	_blink_acc = 0.0
	if ice_mesh:
		ice_mesh.visible = false
	if invuln_mesh:
		invuln_mesh.visible = false
	if _ring_mat:
		_ring_mat.set_shader_parameter("progress", 0.0)
	if progress_label:
		progress_label.text = "❄ 0%"
	if indicator_root:
		indicator_root.visible = false
	if rescue_rings_root:
		rescue_rings_root.visible = false
	if status_note_label:
		status_note_label.visible = false
	if shield_label:
		shield_label.visible = false


func _sync_indicator_visibility() -> void:
	if indicator_root:
		indicator_root.visible = is_frozen_visual and _show_indicator
	if rescue_rings_root:
		var rings_setting: bool = true
		var ss: Node = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
		if ss != null and "freeze_show_rescue_rings" in ss:
			rings_setting = bool(ss.freeze_show_rescue_rings)
		rescue_rings_root.visible = is_frozen_visual and _rescue_rings_allowed and rings_setting


func _process(delta: float) -> void:
	if not _nodes_ready:
		return
	if is_frozen_visual or _invuln_active:
		_lock_world_upright()
		if not is_equal_approx(current_sphere_radius, GameRulesScript.get_player_touch_radius()):
			sync_radius_to_hitbox()
	if _note_timer > 0.0:
		_note_timer = maxf(0.0, _note_timer - delta)
		if _note_timer <= 0.0 and status_note_label:
			if _anti_camp_active and is_frozen_visual:
				status_note_label.text = I18nScript.t("🔥 ANTI-CAMPING: ICE MELTING")
				status_note_label.modulate = Color(1.0, 0.78, 0.30, 1.0)
				status_note_label.visible = true
			else:
				status_note_label.visible = false
	if _invuln_active:
		if _invuln_timer > 0.0:
			_invuln_timer = maxf(0.0, _invuln_timer - delta)
			if shield_label:
				var tenths: int = int(round(_invuln_timer * 10.0))
				if tenths != _last_invuln_tenths:
					_last_invuln_tenths = tenths
					shield_label.text = I18nScript.t("🛡 SHIELD %.1fs") % _invuln_timer
			if _invuln_timer <= 0.0:
				_invuln_active = false
				if invuln_mesh:
					invuln_mesh.visible = false
				if shield_label:
					shield_label.visible = false
				return
		_blink_acc += delta
		if invuln_mesh:
			invuln_mesh.visible = (int(floor(_blink_acc * 10.0)) % 2) == 0
	elif invuln_mesh and invuln_mesh.visible:
		invuln_mesh.visible = false
	elif shield_label and shield_label.visible:
		shield_label.visible = false
