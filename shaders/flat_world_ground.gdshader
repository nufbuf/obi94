shader_type spatial;
render_mode cull_back, fog_disabled;

// Бесконечная земля плоского мира: сетка 1м / 10м / 100м + центральный ориентир + бесшовный переход в горизонт
uniform vec3 base_color : source_color = vec3(0.22, 0.25, 0.28);
uniform vec3 line_1m_color : source_color = vec3(0.30, 0.35, 0.40);
uniform vec3 line_10m_color : source_color = vec3(0.45, 0.53, 0.62);
uniform vec3 line_100m_color : source_color = vec3(0.68, 0.78, 0.88);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.80, 0.93);
uniform vec3 night_horizon_color : source_color = vec3(0.04, 0.05, 0.07);
uniform float night_mode : hint_range(0.0, 1.0) = 0.0;
uniform float fade_start = 2000.0;
uniform float fade_end = 4600.0;
uniform bool simple_grid = false;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Аналитический бокс-фильтр (Pristine Grid) без муара и мерцания на острых углах
float grid_line(vec2 p, float cell, float width_m) {
	vec2 c = p / cell;
	vec2 uv_ddx = dFdx(c);
	vec2 uv_ddy = dFdy(c);
	vec2 uv_deriv = max(vec2(length(vec2(uv_ddx.x, uv_ddy.x)), length(vec2(uv_ddx.y, uv_ddy.y))), vec2(1e-5));
	vec2 line_w = clamp(vec2(width_m / cell), vec2(0.0), vec2(1.0));
	vec2 draw_w = clamp(line_w, uv_deriv, vec2(0.5));
	vec2 line_aa = uv_deriv * 1.5;
	vec2 grid_uv = 1.0 - abs(fract(c) * 2.0 - 1.0);
	vec2 grid2 = 1.0 - smoothstep(draw_w - line_aa, draw_w + line_aa, grid_uv);
	grid2 *= clamp(line_w / draw_w, 0.0, 1.0);
	grid2 = mix(grid2, line_w, clamp(uv_deriv * 2.0 - 1.0, 0.0, 1.0));
	return mix(grid2.x, 1.0, grid2.y);
}

void fragment() {
	vec2 uv = wpos.xz;
	vec2 ddx_uv = dFdx(uv);
	vec2 ddy_uv = dFdy(uv);
	float fw_max = max(length(vec2(ddx_uv.x, ddy_uv.x)), length(vec2(ddx_uv.y, ddy_uv.y)));

	// 10 м сетка (основное ощущение скорости на средней высоте)
	float l10 = grid_line(uv, 10.0, 0.09) * (1.0 - smoothstep(0.18, 0.45, fw_max / 10.0));
	// 100 м сетка (ориентир на большой высоте)
	float l100 = grid_line(uv, 100.0, 0.45) * (1.0 - smoothstep(0.25, 0.65, fw_max / 100.0));

	vec3 col = base_color;
	if (!simple_grid) {
		// 1 м сетка (для бреющего полёта у земли)
		float l1 = grid_line(uv, 1.0, 0.025) * (1.0 - smoothstep(0.12, 0.35, fw_max));
		col = mix(col, line_1m_color, l1 * 0.45);
	}
	col = mix(col, line_10m_color, l10 * 0.70);
	col = mix(col, line_100m_color, l100 * 0.90);

	// Стартовый круг в центре (0, 0) радиусом 12 м
	float r = length(uv);
	float fw_r = max(fwidth(r), 1e-4);
	float ring_w = max(0.22, fw_r * 1.5);
	float ring = (1.0 - smoothstep(ring_w * 0.5, ring_w * 0.5 + fw_r * 1.5, abs(r - 12.0))) * (1.0 - smoothstep(2.0, 4.5, fw_r));
	col = mix(col, vec3(0.35, 0.72, 0.98), ring * 0.65);

	// Растворение края плоскости в дымку строго на горизонте (без двойного освещения)
	float cam_dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	float fog_t = pow(smoothstep(fade_start, fade_end, cam_dist), 1.4);
	vec3 h_col = mix(horizon_color, night_horizon_color, night_mode);

	ALBEDO = mix(col, vec3(0.0), fog_t);
	SPECULAR = simple_grid ? 0.0 : mix(0.25, 0.0, fog_t);
	ROUGHNESS = simple_grid ? 1.0 : mix(0.88, 1.0, fog_t);
	EMISSION = h_col * fog_t;
}
