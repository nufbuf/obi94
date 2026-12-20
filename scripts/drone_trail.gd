extends GPUParticles3D

const TRAIL_LIFETIME: float = 0.70
const TRAIL_COLOR: Color = Color(1.0, 1.0, 1.0, 0.80)
const SPEED_THRESHOLD: float = 0.5
const MIN_STEP: float = 0.25
const MAX_STEP: float = 1.20
const TURN_COS_THRESHOLD: float = 0.996
const MAX_POINTS: int = 64
const SUBDIV: int = 4
const HALF_WIDTH: float = 0.08
const NEAR_FADE_START: float = 0.3
const NEAR_FADE_END: float = 1.5
const COLOR_HEAD: Color = Color(0.25, 0.95, 1.0)
const COLOR_TAIL: Color = Color(0.85, 0.3, 1.0)

var is_carrier: bool = false
var is_hot_warning: bool = false
var current_team: String = "blue"
var team_col: Color = Color(0.3, 0.65, 1.0).lightened(0.25)
var team_col_light: Color = Color(0.3, 0.65, 1.0).lightened(0.55)

static var _shared_meshes_by_cfg: Dictionary = {}
static var _shared_shader: Shader = null

var _pts: PackedVector4Array = PackedVector4Array()
var _head_idx: int = 0
var _count: int = 0
var _time: float = 0.0
var _last_push_time: float = -1000.0
var _last_pushed_pos: Vector3 = Vector3.ZERO
var _last_push_dir: Vector3 = Vector3.FORWARD
var _has_last_dir: bool = false
var _active: bool = false
var _was_active: bool = false
var _pts_dirty: bool = false
var _aabb_dirty: bool = false
var _aabb: AABB = AABB()
var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _active_max_points: int = MAX_POINTS
var _active_subdiv: int = SUBDIV
var _linear_mode: bool = false
var _potato_disabled: bool = false
var _hidden_by_potato: bool = false
var _ss_ref: Node = null

func _ready() -> void:
	emitting = false
	_pts.resize(MAX_POINTS)
	_clear_ring_buffer()

	_ensure_shared_resources()

	_mat = ShaderMaterial.new()
	_mat.shader = _shared_shader
	_mat.set_shader_parameter("trail_lifetime", TRAIL_LIFETIME)
	_mat.set_shader_parameter("half_width", HALF_WIDTH)
	_mat.set_shader_parameter("near_fade_start", NEAR_FADE_START)
	_mat.set_shader_parameter("near_fade_end", NEAR_FADE_END)
	_mat.set_shader_parameter("base_alpha", TRAIL_COLOR.a)
	_mat.set_shader_parameter("team_col", team_col)
	_mat.set_shader_parameter("team_col_light", team_col_light)
	_mat.set_shader_parameter("pts", _pts)
	_mat.set_shader_parameter("head_idx", 0)
	_mat.set_shader_parameter("pt_count", 0)
	_mat.set_shader_parameter("max_pts_limit", _active_max_points)
	_mat.set_shader_parameter("linear_mode", _linear_mode)
	_mat.set_shader_parameter("active", false)
	_mat.set_shader_parameter("now_time", 0.0)
	_mat.set_shader_parameter("head_pos_time", Vector4(0.0, 0.0, 0.0, 0.0))

	_mi = MeshInstance3D.new()
	_mi.name = "TrailRibbon"
	_mi.top_level = true
	_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mi.mesh = _get_mesh_for_cfg(_active_max_points, _active_subdiv)
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mi.material_override = _mat
	_mi.visible = false
	add_child(_mi)

	_ss_ref = get_node_or_null("/root/SettingsService")
	if _ss_ref and _ss_ref.has_signal("display_settings_changed") and not _ss_ref.display_settings_changed.is_connected(apply_quality_preset):
		_ss_ref.display_settings_changed.connect(apply_quality_preset)
	apply_quality_preset()

func _exit_tree() -> void:
	if _ss_ref and is_instance_valid(_ss_ref):
		if _ss_ref.has_signal("display_settings_changed") and _ss_ref.display_settings_changed.is_connected(apply_quality_preset):
			_ss_ref.display_settings_changed.disconnect(apply_quality_preset)

func _is_potato_preset(ss: Node) -> bool:
	if ss == null:
		return false
	if ss.has_method("is_potato_preset"):
		return bool(ss.call("is_potato_preset"))
	if "graphics_quality_preset" in ss:
		return int(ss.get("graphics_quality_preset")) == 5
	return false

func apply_quality_preset() -> void:
	if _ss_ref == null and is_inside_tree():
		_ss_ref = get_node_or_null("/root/SettingsService")
	var ss: Node = _ss_ref
	if _is_potato_preset(ss):
		_potato_disabled = true
		_active = false
		emitting = false
		if visible:
			_hidden_by_potato = true
			visible = false
		clear_trail()
		set_process(false)
		return

	_potato_disabled = false
	if _hidden_by_potato:
		visible = true
		_hidden_by_potato = false
	set_process(true)

	var next_pts: int = MAX_POINTS
	var next_subdiv: int = SUBDIV
	var next_linear: bool = false
	var low_gpu: bool = bool(ss.is_low_gpu_mode()) if (ss and ss.has_method("is_low_gpu_mode")) else false
	var gfx_tier: int = int(ss.get_graphics_tier()) if (ss and ss.has_method("get_graphics_tier")) else (0 if low_gpu else 2)
	if low_gpu or gfx_tier <= 0:
		next_pts = 24
		next_subdiv = 1
		next_linear = true
	elif gfx_tier == 1:
		next_pts = 40
		next_subdiv = 2
		next_linear = false

	if next_pts != _active_max_points or next_subdiv != _active_subdiv:
		_active_max_points = next_pts
		_active_subdiv = next_subdiv
		clear_trail()
		if _mi:
			_mi.mesh = _get_mesh_for_cfg(_active_max_points, _active_subdiv)
	_linear_mode = next_linear
	if _mat:
		_mat.set_shader_parameter("max_pts_limit", _active_max_points)
		_mat.set_shader_parameter("linear_mode", _linear_mode)

static func _get_mesh_for_cfg(max_pts: int, subdiv: int) -> ArrayMesh:
	var key: String = "%d_%d" % [max_pts, subdiv]
	if _shared_meshes_by_cfg.has(key):
		return _shared_meshes_by_cfg[key] as ArrayMesh
	var seg_count: int = maxi(max_pts - 1, 1)
	var s_div: int = maxi(subdiv, 1)
	var slice_count: int = seg_count * s_div + 1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.resize(slice_count * 2)
	uvs.resize(slice_count * 2)
	indices.resize(seg_count * s_div * 6)

	for j in range(slice_count):
		var seg_idx: int = mini(j / s_div, seg_count - 1)
		var sub_t: float = 1.0 if j == seg_count * s_div else float(j % s_div) / float(s_div)
		var u_along: float = float(j) / float(seg_count * s_div)
		var vi: int = j * 2
		verts[vi] = Vector3(float(seg_idx), sub_t, -1.0)
		verts[vi + 1] = Vector3(float(seg_idx), sub_t, 1.0)
		uvs[vi] = Vector2(u_along, 0.0)
		uvs[vi + 1] = Vector2(u_along, 1.0)

	var ii: int = 0
	for q in range(seg_count * s_div):
		var i0: int = q * 2
		var i1: int = i0 + 1
		var i2: int = i0 + 2
		var i3: int = i0 + 3
		indices[ii] = i0
		indices[ii + 1] = i1
		indices[ii + 2] = i2
		indices[ii + 3] = i1
		indices[ii + 4] = i3
		indices[ii + 5] = i2
		ii += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shared_meshes_by_cfg[key] = am
	return am

static func _ensure_shared_resources() -> void:
	_get_mesh_for_cfg(MAX_POINTS, SUBDIV)
	if _shared_shader == null:
		_shared_shader = Shader.new()
		_shared_shader.code = _build_shader_code()

static func _build_shader_code() -> String:
	return """shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, depth_draw_never;

const int MAX_PTS = 64;

uniform vec4 pts[64];
uniform int head_idx = 0;
uniform int pt_count = 0;
uniform int max_pts_limit = 64;
uniform bool linear_mode = false;
uniform bool active = false;
uniform vec4 head_pos_time = vec4(0.0);
uniform float now_time = 0.0;
uniform float trail_lifetime = 0.70;
uniform float half_width = 0.08;
uniform float near_fade_start = 0.3;
uniform float near_fade_end = 1.5;
uniform float base_alpha = 0.80;
uniform vec4 team_col : source_color = vec4(0.3, 0.65, 1.0, 1.0);
uniform vec4 team_col_light : source_color = vec4(0.5, 0.8, 1.0, 1.0);

varying float v_t;
varying float v_near;

vec4 get_virtual_pt(int v_idx) {
	int lim = max(max_pts_limit, 2);
	if (active) {
		if (v_idx <= 0) {
			return head_pos_time;
		}
		int clamped = min(v_idx - 1, max(pt_count - 1, 0));
		int r_idx = (head_idx - clamped + lim * 2) % lim;
		return pts[r_idx];
	} else {
		int clamped = clamp(v_idx, 0, max(pt_count - 1, 0));
		int r_idx = (head_idx - clamped + lim * 2) % lim;
		return pts[r_idx];
	}
}

void eval_centripetal_catmull_rom(vec3 p0, vec3 p1, vec3 p2, vec3 p3, float u, out vec3 out_pos, out vec3 out_tan) {
	float d01 = max(sqrt(length(p1 - p0)), 0.01);
	float d12 = max(sqrt(length(p2 - p1)), 0.01);
	float d23 = max(sqrt(length(p3 - p2)), 0.01);

	float t0 = 0.0;
	float t1 = t0 + d01;
	float t2 = t1 + d12;
	float t3 = t2 + d23;
	float t = mix(t1, t2, u);

	float inv01 = 1.0 / (t1 - t0);
	float inv12 = 1.0 / (t2 - t1);
	float inv23 = 1.0 / (t3 - t2);
	float inv02 = 1.0 / (t2 - t0);
	float inv13 = 1.0 / (t3 - t1);

	vec3 A1 = ((t1 - t) * p0 + (t - t0) * p1) * inv01;
	vec3 A2 = ((t2 - t) * p1 + (t - t1) * p2) * inv12;
	vec3 A3 = ((t3 - t) * p2 + (t - t2) * p3) * inv23;

	vec3 B1 = ((t2 - t) * A1 + (t - t0) * A2) * inv02;
	vec3 B2 = ((t3 - t) * A2 + (t - t1) * A3) * inv13;

	out_pos = ((t2 - t) * B1 + (t - t1) * B2) * inv12;

	vec3 dA1 = (p1 - p0) * inv01;
	vec3 dA2 = (p2 - p1) * inv12;
	vec3 dA3 = (p3 - p2) * inv23;

	vec3 dB1 = (A2 - A1 + (t2 - t) * dA1 + (t - t0) * dA2) * inv02;
	vec3 dB2 = (A3 - A2 + (t3 - t) * dA2 + (t - t1) * dA3) * inv13;

	out_tan = (B2 - B1 + (t2 - t) * dB1 + (t - t1) * dB2) * inv12;
}

void vertex() {
	int seg_idx = int(VERTEX.x + 0.5);
	float sub_t = VERTEX.y;
	float side_sign = VERTEX.z;

	int max_segs = active ? pt_count : max(pt_count - 1, 0);
	if (pt_count <= 0 || seg_idx >= max_segs) {
		vec4 p_end = get_virtual_pt(max(max_segs, 0));
		VERTEX = p_end.xyz;
		v_t = 1.0;
		v_near = 0.0;
	} else {
		vec4 vp1 = get_virtual_pt(seg_idx);
		vec4 vp2 = get_virtual_pt(seg_idx + 1);
		vec3 p1 = vp1.xyz;
		vec3 p2 = vp2.xyz;

		vec3 pos;
		vec3 dir;
		vec3 seg_diff = p2 - p1;
		if (linear_mode || dot(seg_diff, seg_diff) < 1e-6) {
			pos = mix(p1, p2, sub_t);
			dir = seg_diff;
		} else {
			vec3 p0 = (seg_idx > 0) ? get_virtual_pt(seg_idx - 1).xyz : (p1 + (p1 - p2));
			vec3 p3 = (seg_idx + 2 <= max_segs) ? get_virtual_pt(seg_idx + 2).xyz : (p2 + (p2 - p1));
			eval_centripetal_catmull_rom(p0, p1, p2, p3, sub_t, pos, dir);
		}

		if (dot(dir, dir) < 1e-8) {
			dir = p2 - p1;
		}
		if (dot(dir, dir) < 1e-8) {
			dir = vec3(0.0, 0.0, 1.0);
		}
		vec3 tangent = normalize(dir);
		vec3 to_cam = CAMERA_POSITION_WORLD - pos;
		vec3 side = cross(tangent, to_cam);
		if (dot(side, side) < 1e-8) {
			side = cross(tangent, vec3(0.0, 1.0, 0.0));
		}
		if (dot(side, side) < 1e-8) {
			side = vec3(1.0, 0.0, 0.0);
		}
		side = normalize(side);

		float birth = mix(vp1.w, vp2.w, sub_t);
		float age = max(now_time - birth, 0.0);
		float t = clamp(age / trail_lifetime, 0.0, 1.0);
		float w = half_width * (1.0 - 0.5 * t) * (1.0 - step(0.999, t));
		VERTEX = pos + side * (side_sign * w);
		v_t = t;
		v_near = clamp((length(to_cam) - near_fade_start) / max(near_fade_end - near_fade_start, 0.001), 0.0, 1.0);
	}
}

void fragment() {
	float d = abs(UV.y - 0.5) * 2.0;
	float edge_aa = 1.0 - smoothstep(1.0 - max(fwidth(d) * 1.5, 0.02), 1.0, d);
	vec3 col = mix(team_col_light.rgb, team_col.rgb, v_t);
	ALBEDO = col;
	ALPHA = (1.0 - v_t) * v_near * base_alpha * edge_aa;
}
"""

func _process(delta: float) -> void:
	if _potato_disabled or not is_visible_in_tree():
		if _count > 0:
			clear_trail()
		if _mi:
			_mi.visible = false
		return

	_time += delta
	var head: Vector3 = global_position

	if _count > 0:
		var teleport_dist: float = maxf(15.0, 120.0 * delta)
		if head.distance_squared_to(_last_pushed_pos) > teleport_dist * teleport_dist:
			clear_trail()

	# Если дрон только что остановился, фиксируем финальную точку чтобы лента не оторвалась
	if _was_active and not _active and _count > 0:
		if head.distance_squared_to(_last_pushed_pos) > 0.0001:
			_push_point(head)
	_was_active = _active

	if _active:
		if _count == 0:
			_push_point(head)
		else:
			var diff: Vector3 = head - _last_pushed_pos
			var dist_sq: float = diff.length_squared()
			var should_push: bool = dist_sq >= MAX_STEP * MAX_STEP
			if not should_push and dist_sq >= MIN_STEP * MIN_STEP:
				var cur_dir: Vector3 = diff / sqrt(dist_sq)
				if not _has_last_dir or cur_dir.dot(_last_push_dir) < TURN_COS_THRESHOLD:
					should_push = true
			if should_push:
				_push_point(head)

	# Отключаем отрисовку, если след полностью истёк
	if _count == 0 or (not _active and (_time - _last_push_time) > TRAIL_LIFETIME):
		if _count > 0:
			_clear_ring_buffer()
			_pts_dirty = true
		_mi.visible = false
		return

	_mi.visible = true

	if _aabb_dirty:
		_recompute_aabb(head)
	elif _active:
		_aabb = _aabb.expand(head)
		_mi.custom_aabb = _aabb.grow(HALF_WIDTH * 2.0)

	if _pts_dirty:
		_mat.set_shader_parameter("pts", _pts)
		_mat.set_shader_parameter("head_idx", _head_idx)
		_mat.set_shader_parameter("pt_count", _count)
		_pts_dirty = false

	_mat.set_shader_parameter("active", _active)
	_mat.set_shader_parameter("now_time", _time)
	_mat.set_shader_parameter("head_pos_time", Vector4(head.x, head.y, head.z, _time))

func _push_point(pos: Vector3) -> void:
	if _count == 0:
		_head_idx = 0
		_count = 1
		_has_last_dir = false
	else:
		var diff: Vector3 = pos - _last_pushed_pos
		var len_sq: float = diff.length_squared()
		if len_sq > 1e-8:
			_last_push_dir = diff / sqrt(len_sq)
			_has_last_dir = true
		_head_idx = (_head_idx + 1) % _active_max_points
		if _count < _active_max_points:
			_count += 1
		else:
			_aabb_dirty = true

	_pts[_head_idx] = Vector4(pos.x, pos.y, pos.z, _time)
	_last_pushed_pos = pos
	_last_push_time = _time
	_pts_dirty = true

	if _count == 1:
		_aabb = AABB(pos, Vector3.ZERO)
		_mi.custom_aabb = _aabb.grow(HALF_WIDTH * 2.0)
	elif not _aabb_dirty:
		_aabb = _aabb.expand(pos)
		_mi.custom_aabb = _aabb.grow(HALF_WIDTH * 2.0)

func _recompute_aabb(head: Vector3) -> void:
	_aabb_dirty = false
	if _count == 0:
		return
	var first_p: Vector4 = _pts[_head_idx]
	var box := AABB(Vector3(first_p.x, first_p.y, first_p.z), Vector3.ZERO)
	for i in range(1, _count):
		var idx: int = (_head_idx - i + _active_max_points) % _active_max_points
		var p: Vector4 = _pts[idx]
		if (_time - p.w) <= TRAIL_LIFETIME:
			box = box.expand(Vector3(p.x, p.y, p.z))
	if _active:
		box = box.expand(head)
	_aabb = box
	_mi.custom_aabb = _aabb.grow(HALF_WIDTH * 2.0)

func _clear_ring_buffer() -> void:
	_head_idx = 0
	_count = 0
	_has_last_dir = false
	_last_push_time = -1000.0
	for i in range(MAX_POINTS):
		_pts[i] = Vector4(0.0, 0.0, 0.0, -1000.0)

func set_team_color(_col: Color) -> void:
	team_col = _col.lightened(0.25)
	team_col_light = _col.lightened(0.55)
	if _mat:
		_mat.set_shader_parameter("team_col", team_col)
		_mat.set_shader_parameter("team_col_light", team_col_light)

func set_team(team: String) -> void:
	current_team = team

func set_carrier_mode(p_is_carrier: bool, p_is_hot: bool = false) -> void:
	is_carrier = p_is_carrier
	is_hot_warning = p_is_hot

func set_active(drone_velocity: Vector3) -> void:
	if _potato_disabled:
		_active = false
		emitting = false
		return
	_active = drone_velocity.length() > SPEED_THRESHOLD

func clear_trail() -> void:
	_clear_ring_buffer()
	_pts_dirty = true
	_aabb_dirty = false
	if _mi:
		_mi.visible = false
	if _mat:
		_mat.set_shader_parameter("pts", _pts)
		_mat.set_shader_parameter("pt_count", 0)
		_mat.set_shader_parameter("head_idx", 0)
