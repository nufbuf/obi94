shader_type spatial;
render_mode cull_front, unshaded, depth_test_disabled, depth_draw_never, blend_mix;

// Адаптивная обводка носителя мяча с чёрным контрастным контуром (видна сквозь препятствия)
uniform vec4 outline_color : source_color = vec4(1.0, 0.92, 0.15, 0.95);
uniform vec4 border_color : source_color = vec4(0.0, 0.0, 0.0, 0.95);
uniform float border_ratio : hint_range(0.05, 0.4) = 0.22;
uniform float base_width : hint_range(0.005, 0.1) = 0.025;
uniform float dist_factor : hint_range(0.001, 0.02) = 0.0045;
uniform float max_width : hint_range(0.05, 1.0) = 0.45;

void vertex() {
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float w = clamp(base_width + dist * dist_factor, base_width, max_width);
	VERTEX += NORMAL * w;
}

void fragment() {
	float ndotv = abs(dot(NORMAL, VIEW));
	if (ndotv > 0.50) {
		discard;
	}
	float edge = smoothstep(0.50, 0.18, ndotv);

	// Чёрная контрастная окантовка по краям
	float is_border = 1.0 - smoothstep(0.0, border_ratio, ndotv);
	vec4 col = mix(outline_color, border_color, is_border);

	ALBEDO = col.rgb;
	ALPHA = col.a * edge;
}
