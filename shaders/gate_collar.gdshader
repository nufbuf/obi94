shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform vec4 team_color : source_color = vec4(0.2, 0.65, 1.0, 1.0);
uniform vec4 frame_color : source_color = vec4(0.12, 0.12, 0.14, 1.0);
uniform float inner_radius = 0.70;
uniform float glow_radius = 0.86;
uniform float quad_size = 3.0;
uniform float fade_width = 0.25;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * quad_size;
	float r = length(p);

	if (r < inner_radius) {
		discard;
	}

	if (r <= glow_radius) {
		ALBEDO = team_color.rgb * 1.5;
		EMISSION = team_color.rgb * 3.0;
		ALPHA = 1.0;
	} else {
		float t = clamp((r - glow_radius) / fade_width, 0.0, 1.0);
		ALBEDO = mix(team_color.rgb * 0.5, frame_color.rgb, t);
		EMISSION = mix(team_color.rgb * 1.0, vec3(0.0), t);
		ALPHA = 1.0;
	}
}
