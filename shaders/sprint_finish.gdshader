shader_type spatial;
render_mode cull_disabled, blend_mix;

// Полупрозрачная голубая зона финиша с тонким контуром и компактной центральной эмблемой
uniform vec4 body_color : source_color = vec4(0.12, 0.55, 0.98, 0.15);
uniform vec4 border_color : source_color = vec4(0.25, 0.88, 1.0, 0.95);
uniform vec4 emblem_white : source_color = vec4(0.98, 0.99, 1.0, 0.85);
uniform vec4 emblem_black : source_color = vec4(0.06, 0.08, 0.12, 0.70);

// Фиксированный размер эмблемы в метрах (не деформируется при масштабировании фигуры)
uniform float emblem_size_m : hint_range(0.2, 2.0) = 0.80;
uniform float border_thickness : hint_range(0.01, 0.15) = 0.035;

varying vec3 v_local_pos;
varying vec3 v_local_normal;

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = NORMAL;
}

void fragment() {
	// 1. Тонкий деликатный френелевский контур по краю силуэта
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.2);

	// 2. Тонкая рамка по UV-граням фигуры
	vec2 edge_dist = min(UV, vec2(1.0) - UV);
	float min_edge = min(edge_dist.x, edge_dist.y);
	float face_border = 1.0 - smoothstep(0.0, border_thickness, min_edge);

	// Итоговый тонкий контур
	float outline = clamp(fresnel * 0.85 + face_border * 0.9, 0.0, 1.0);

	// 3. Центральная эмблема финиша (шахматный флаг в круглой рамке фиксированного размера в метрах)
	// Используем локальные метрические координаты и локальную нормаль (в fragment() встроенный NORMAL уже в view-space)
	vec3 ln = abs(v_local_normal);
	vec2 proj_coords;
	if (ln.z >= ln.x && ln.z >= ln.y) {
		proj_coords = v_local_pos.xy;
	} else if (ln.x >= ln.y) {
		proj_coords = v_local_pos.zy;
	} else {
		proj_coords = v_local_pos.xz;
	}
	float r_center = length(proj_coords);
	float emblem_r = emblem_size_m * 0.5;

	float in_emblem = 1.0 - smoothstep(emblem_r - 0.02, emblem_r, r_center);
	float emblem_ring = smoothstep(emblem_r - 0.04, emblem_r - 0.01, r_center) * (1.0 - smoothstep(emblem_r - 0.01, emblem_r + 0.02, r_center));

	// Шахматка внутри эмблемы
	vec2 check_grid = floor((proj_coords / emblem_size_m + 0.5) * 6.0);
	float is_white = mod(check_grid.x + check_grid.y, 2.0);
	vec4 check_col = (is_white > 0.5) ? emblem_white : emblem_black;

	// Мягкая пульсация для гоночного эффекта
	float pulse = 0.88 + 0.12 * sin(TIME * 3.5);

	// Сборка цвета
	vec3 base_rgb = mix(body_color.rgb, border_color.rgb, outline * 0.7);
	float base_a = mix(body_color.a, border_color.a, outline * 0.65);

	// Наложение центральной эмблемы
	vec3 final_rgb = mix(base_rgb, check_col.rgb, in_emblem * check_col.a);
	final_rgb = mix(final_rgb, border_color.rgb * 1.3, emblem_ring);
	float final_a = max(base_a, in_emblem * check_col.a * 0.9);
	final_a = max(final_a, emblem_ring * 0.95);

	ALBEDO = final_rgb;
	ALPHA = clamp(final_a, 0.0, 1.0);
	ROUGHNESS = 0.15;
	METALLIC = 0.1;

	// Свечение только на тонких контурах и ободе эмблемы
	vec3 emiss = border_color.rgb * (outline * 1.6 + emblem_ring * 2.2);
	if (in_emblem > 0.5 && is_white > 0.5) {
		emiss += emblem_white.rgb * 0.5;
	}
	EMISSION = emiss * pulse;
}
