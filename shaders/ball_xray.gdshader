shader_type spatial;
render_mode cull_front, unshaded, depth_test_disabled, depth_draw_never, blend_mix;

// Адаптивная круговая обводка мяча с чёрным контрастным контуром (видна сквозь препятствия)
uniform vec4 outline_color : source_color = vec4(1.0, 0.92, 0.15, 0.95);
uniform vec4 border_color : source_color = vec4(0.0, 0.0, 0.0, 0.95);
uniform float border_ratio : hint_range(0.05, 0.4) = 0.22;
uniform float base_width : hint_range(0.005, 0.1) = 0.014;
uniform float dist_factor : hint_range(0.001, 0.02) = 0.0045;
uniform float max_width : hint_range(0.05, 1.0) = 0.45;

varying float v_radius;
varying float v_width;

void vertex() {
	v_radius = length(VERTEX);
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float w = clamp(base_width + dist * dist_factor, base_width, max_width);
	v_width = w;
	VERTEX += NORMAL * w;
}

void fragment() {
	float r_inner = v_radius;
	float r_outer = v_radius + v_width;
	float ratio = clamp(r_inner / max(r_outer, 0.001), 0.0, 1.0);
	float cutoff = sqrt(max(0.0, 1.0 - ratio * ratio));
	float ndotv = abs(dot(NORMAL, VIEW));
	float fw = max(fwidth(ndotv), 0.002);
	if (ndotv > cutoff + fw) {
		discard;
	}
	float alpha_edge = 1.0 - smoothstep(cutoff - fw, cutoff + fw, ndotv);

	// Тонкая чёрная обводка по внешнему и внутреннему краю жёлтой полосы
	float t = clamp(ndotv / max(cutoff, 0.001), 0.0, 1.0);
	float outer_border = 1.0 - smoothstep(0.0, border_ratio, t);
	float inner_border = smoothstep(1.0 - border_ratio * 0.75, 1.0, t);
	float is_border = clamp(max(outer_border, inner_border), 0.0, 1.0);

	vec4 col = mix(outline_color, border_color, is_border);
	ALBEDO = col.rgb;
	ALPHA = col.a * alpha_edge;
}
