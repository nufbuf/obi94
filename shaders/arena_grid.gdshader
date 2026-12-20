shader_type spatial;
render_mode cull_back, fog_disabled;

// Метрическая сетка арены: 1 м мелкая линия, 5 м главная линия (с опциональным растворением к горизонту)
uniform vec3 base_color : source_color = vec3(0.16, 0.17, 0.20);
uniform vec3 line_color : source_color = vec3(0.35, 0.40, 0.50);
uniform vec3 major_line_color : source_color = vec3(0.60, 0.70, 0.85);

uniform float cell_minor = 1.0;          // Мелкая ячейка 1 метр
uniform float cell_major = 5.0;          // Крупная ячейка 5 метров
uniform float line_width_minor = 0.025;  // Толщина мелкой линии
uniform float line_width_major = 0.06;   // Толщина главной отметки 5 м

uniform bool horizon_fade_enabled = false;
uniform vec3 horizon_color : source_color = vec3(0.66, 0.80, 0.93);
uniform vec3 night_horizon_color : source_color = vec3(0.04, 0.05, 0.07);
uniform float night_mode : hint_range(0.0, 1.0) = 0.0;
uniform float fade_start = 2000.0;
uniform float fade_end = 4600.0;
uniform bool simple_grid = false;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Линия сетки с аналитическим бокс-фильтром: не мерцает под острыми углами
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
	vec3 n = abs(wnormal);
	vec2 uv;
	if (n.y > 0.5) { uv = wpos.xz; }
	else if (n.x > 0.5) { uv = wpos.zy; }
	else { uv = wpos.xy; }

	vec2 ddx_uv = dFdx(uv);
	vec2 ddy_uv = dFdy(uv);
	float fw_max = max(length(vec2(ddx_uv.x, ddy_uv.x)), length(vec2(ddx_uv.y, ddy_uv.y)));

	vec3 col = base_color;
	if (!simple_grid) {
		// Мелкая сетка (1 м) с затуханием на расстоянии
		float line_m = grid_line(uv, cell_minor, line_width_minor);
		float minor_fade = 1.0 - smoothstep(0.15, 0.40, fw_max / cell_minor);
		line_m *= minor_fade;
		col = mix(col, line_color, line_m * 0.6);
	}

	// Главная сетка (5 м)
	float line_M = grid_line(uv, cell_major, line_width_major);
	col = mix(col, major_line_color, line_M);

	if (horizon_fade_enabled) {
		float cam_dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
		float fog_t = pow(smoothstep(fade_start, fade_end, cam_dist), 1.4);
		vec3 h_col = mix(horizon_color, night_horizon_color, night_mode);
		ALBEDO = mix(col, vec3(0.0), fog_t);
		SPECULAR = simple_grid ? 0.0 : mix(0.25, 0.0, fog_t);
		ROUGHNESS = simple_grid ? 1.0 : mix(0.9, 1.0, fog_t);
		EMISSION = h_col * fog_t;
	} else {
		ALBEDO = col;
		if (simple_grid) {
			SPECULAR = 0.0;
			ROUGHNESS = 1.0;
		} else {
			ROUGHNESS = 0.9;
		}
	}
}
