shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, skip_vertex_transform;

uniform vec4 core_color : source_color = vec4(0.12, 0.78, 1.0, 0.96);
uniform vec4 outline_color : source_color = vec4(0.02, 0.02, 0.04, 0.98);
uniform float half_width_px : hint_range(1.0, 12.0) = 2.5;
uniform float outline_ratio : hint_range(0.15, 0.85) = 0.50;

void vertex() {
	vec3 vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 vd = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = normalize(-vp);
	vec3 side = cross(vd, to_cam);
	float slen = length(side);
	side = slen > 0.0001 ? side / slen : vec3(1.0, 0.0, 0.0);
	float d = max(-vp.z, 0.2);
	float px_world = (2.0 * d) / (max(abs(PROJECTION_MATRIX[1][1]), 0.0001) * max(VIEWPORT_SIZE.y, 1.0));
	VERTEX = vp + side * (UV.x * half_width_px * px_world);
}

void fragment() {
	float a = abs(UV.x);
	float t = smoothstep(outline_ratio - 0.10, outline_ratio + 0.10, a);
	vec4 col = mix(core_color, outline_color, t);
	ALBEDO = col.rgb;
	ALPHA = col.a;
}
