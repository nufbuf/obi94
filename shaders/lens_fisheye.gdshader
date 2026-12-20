shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int lens_mode = 0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	if (lens_mode <= 0 || strength <= 0.001) {
		COLOR = texture(screen_texture, SCREEN_UV);
	} else {
		float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 1e-6);
		vec2 p = SCREEN_UV * 2.0 - vec2(1.0);
		vec2 pa = vec2(p.x * aspect, p.y);
		float rn2 = dot(pa, pa) / max(aspect * aspect + 1.0, 1e-6);
		float k = strength * 0.55;
		vec2 p_src = p * (1.0 + k * rn2) / (1.0 + k);
		vec2 uv = clamp(p_src * 0.5 + vec2(0.5), vec2(0.0), vec2(1.0));

		if (lens_mode == 1) {
			COLOR = texture(screen_texture, uv);
		} else {
			vec2 ca_shift = p * (strength * rn2 * 0.008);
			vec2 uv_r = clamp(uv + ca_shift, vec2(0.0), vec2(1.0));
			vec2 uv_b = clamp(uv - ca_shift, vec2(0.0), vec2(1.0));
			float r = texture(screen_texture, uv_r).r;
			vec4 g_sample = texture(screen_texture, uv);
			float b = texture(screen_texture, uv_b).b;
			float vig = 1.0 - smoothstep(0.35, 1.15, sqrt(rn2)) * (0.42 * strength);
			COLOR = vec4(vec3(r, g_sample.g, b) * vig, g_sample.a);
		}
	}
}
