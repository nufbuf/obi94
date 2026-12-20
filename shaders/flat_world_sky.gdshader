shader_type sky;

// Оптимизированное небо плоского мира: текстурные объёмные облака, статичное солнце (время суток) и далёкие горы
uniform vec3 sky_top_color : source_color = vec3(0.14, 0.40, 0.78);
uniform vec3 sky_horizon_color : source_color = vec3(0.66, 0.80, 0.93);
uniform vec3 ground_below_color : source_color = vec3(0.66, 0.80, 0.93);
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.86);
uniform vec3 sun_dir_world = vec3(0.4176, 0.6157, 0.6683);
uniform vec3 horizon_glow_color : source_color = vec3(1.0, 0.94, 0.82);
uniform float horizon_glow_strength : hint_range(0.0, 1.5) = 0.15;
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.99, 0.96);
uniform vec3 cloud_shadow_color : source_color = vec3(0.68, 0.77, 0.88);
uniform vec3 night_sky_color : source_color = vec3(0.04, 0.05, 0.07);
uniform float night_mode : hint_range(0.0, 1.0) = 0.0;
uniform bool fast_sky = false;

uniform sampler2D cloud_noise_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform bool clouds_enabled = true;
uniform float cloud_density : hint_range(0.0, 1.0) = 0.50;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.0045;
uniform vec2 cloud_seed_offset = vec2(0.0, 0.0);
uniform float cloud_rot_angle = 0.0;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	// Градиент неба от горизонта к зениту
	float sky_t = pow(clamp(y, 0.0, 1.0), 0.52);
	vec3 sky_col = mix(sky_horizon_color, sky_top_color, sky_t);
	if (y < 0.0) {
		sky_col = mix(sky_horizon_color, ground_below_color, clamp(-y * 5.0, 0.0, 1.0));
	}

	// Солнце и тёплое свечение горизонта в стороне солнца
	vec3 sun_dir = normalize(sun_dir_world);
	float horiz_band = exp(-abs(y) * 7.5);
	float dir_xz_len = length(dir.xz);
	vec2 dir_xz_dir = dir_xz_len > 1e-4 ? (dir.xz / dir_xz_len) : vec2(0.0);
	float sun_xz_len = length(sun_dir.xz);
	vec2 sun_xz_dir = sun_xz_len > 1e-4 ? (sun_dir.xz / sun_xz_len) : vec2(0.0);
	float sun_horiz_dot = max(dot(dir_xz_dir, sun_xz_dir), 0.0);
	float sun_horiz_glow = pow(sun_horiz_dot, 3.0) * horiz_band * horizon_glow_strength * smoothstep(0.0, 0.15, sun_xz_len);
	sky_col = mix(sky_col, horizon_glow_color, clamp(sun_horiz_glow * 0.75, 0.0, 0.85));

	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float sun_vis = smoothstep(-0.02, 0.02, y) * smoothstep(-0.04, 0.03, sun_dir.y);
	float sun_glow = (pow(sun_dot, 8.0) * 0.20 + pow(sun_dot, 64.0) * 0.40) * smoothstep(-0.10, 0.06, sun_dir.y);
	float sun_disc = smoothstep(0.99935, 0.99965, sun_dot) * sun_vis;
	sky_col += sun_color * (sun_glow + sun_disc * 2.5) * (1.0 - night_mode);

	// Быстрые объёмные облака по предрасчитанной RGBA-текстуре (пропускаются в fast_sky и при расчёте Radiance)
	if (!AT_CUBEMAP_PASS && !fast_sky && clouds_enabled && cloud_density > 0.01 && y > 0.015) {
		float dome_y = y + 0.16 * (1.0 - y) * (1.0 - y);
		vec2 base_uv = (dir.xz / max(dome_y, 0.12)) * 0.20;

		float ca = cos(cloud_rot_angle);
		float sa = sin(cloud_rot_angle);
		mat2 c_rot = mat2(vec2(ca, -sa), vec2(sa, ca));
		vec2 rot_uv = c_rot * base_uv;

		vec2 uv1 = rot_uv + cloud_seed_offset + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.37);
		vec2 uv2 = rot_uv * 2.17 + cloud_seed_offset * 1.73 + vec2(0.37, 0.61) + vec2(TIME * cloud_speed * 1.45, -TIME * cloud_speed * 0.28);

		vec3 n1 = texture(cloud_noise_tex, uv1).rgb;
		vec3 n2 = texture(cloud_noise_tex, uv2).rgb;

		float base_shape = n1.r * 0.56 + n1.g * 0.28 + n2.r * 0.16;
		float erode = (n2.b * 0.65 + n1.b * 0.35 - 0.5) * 0.22;
		float raw_density = clamp(base_shape + erode, 0.0, 1.0);

		float cov_lo = mix(0.76, 0.24, cloud_density);
		float cov_hi = min(cov_lo + mix(0.20, 0.32, cloud_density), 0.99);
		float c_alpha = smoothstep(cov_lo, cov_hi, raw_density) * smoothstep(0.015, 0.22, y);

		if (c_alpha > 0.005) {
			vec2 sun_uv_step = c_rot * (sun_dir.xz * 0.022);
			vec2 n_sun = texture(cloud_noise_tex, uv1 + sun_uv_step).rg;
			float macro_here = n1.r * 0.65 + n1.g * 0.35;
			float sun_occ = n_sun.r * 0.65 + n_sun.g * 0.35;
			float edge_lit = clamp(0.55 + (macro_here - sun_occ) * 3.4, 0.0, 1.0);
			float thickness = smoothstep(cov_lo, min(cov_hi + 0.15, 1.0), raw_density);
			float lit_factor = mix(0.85, edge_lit, 0.72) * mix(1.0, 0.72, thickness * (1.0 - edge_lit));

			float silver = pow(sun_dot, 5.0) * (1.0 - thickness * 0.65) * 0.55 + pow(sun_dot, 24.0) * (1.0 - c_alpha * 0.5) * 0.45;
			float sun_above = smoothstep(-0.08, 0.14, sun_dir.y);
			vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, clamp(lit_factor, 0.0, 1.0));
			c_col += sun_color * silver * (0.35 + 0.65 * sun_above);
			c_col = mix(sky_horizon_color, c_col, smoothstep(0.02, 0.28, y));

			float cloud_opacity = mix(0.76, 0.92, cloud_density) * (1.0 - night_mode * 0.85);
			sky_col = mix(sky_col, c_col, c_alpha * cloud_opacity);
		}
	}

	// Далёкие горы у горизонта по каналу A той же текстуры шума (без процедурных циклов)
	float night_mountain_factor = 0.0;
	if (!AT_CUBEMAP_PASS && !fast_sky && y > -0.02 && y < 0.11) {
		float az_u = atan(dir.x, dir.z) * 0.15915494 + 0.5;
		float r1 = texture(cloud_noise_tex, vec2(az_u * 1.0, 0.17)).a;
		float r2 = texture(cloud_noise_tex, vec2(az_u * 2.0 + 0.23, 0.53)).a;
		float r3 = texture(cloud_noise_tex, vec2(az_u * 3.0 + 0.61, 0.81)).a;
		float r3_s = texture(cloud_noise_tex, vec2((az_u + 0.0025) * 3.0 + 0.61, 0.81)).a;

		float h1 = 0.014 + 0.072 * pow(r1, 1.45);
		float h2 = 0.009 + 0.050 * pow(r2, 1.45);
		float h3 = 0.005 + 0.032 * pow(r3, 1.40);
		float h3_s = 0.005 + 0.032 * pow(r3_s, 1.40);

		float m1 = 1.0 - smoothstep(h1 - 0.003, h1 + 0.003, y);
		float m2 = 1.0 - smoothstep(h2 - 0.0025, h2 + 0.0025, y);
		float m3 = 1.0 - smoothstep(h3 - 0.002, h3 + 0.002, y);

		vec3 m_base_dark = mix(sky_horizon_color * 0.58, sky_top_color * 0.72, 0.35);
		vec3 col_m1 = mix(sky_horizon_color, m_base_dark, 0.24);
		vec3 col_m2 = mix(sky_horizon_color, m_base_dark * 0.88, 0.38);
		float slope = clamp((h3_s - h3) * 18.0, -1.0, 1.0);
		float sun_side = dot(dir_xz_dir, sun_xz_dir) * smoothstep(0.0, 0.15, sun_xz_len);
		vec3 sun_rim = sun_color * max(slope * sun_side, 0.0) * (0.06 + 0.06 * horizon_glow_strength) * smoothstep(-0.08, 0.15, sun_dir.y);
		vec3 col_m3 = mix(sky_horizon_color, m_base_dark * 0.75, 0.54) + sun_rim;

		float base_fade = smoothstep(-0.015, 0.025, y);
		float height_mist1 = smoothstep(0.0, 0.030, y);
		float height_mist2 = smoothstep(0.0, 0.022, y);
		float height_mist3 = smoothstep(0.0, 0.016, y);

		sky_col = mix(sky_col, mix(sky_horizon_color, col_m1, height_mist1), m1 * base_fade * 0.70);
		sky_col = mix(sky_col, mix(sky_horizon_color, col_m2, height_mist2), m2 * base_fade * 0.80);
		sky_col = mix(sky_col, mix(sky_horizon_color, col_m3, height_mist3), m3 * base_fade * 0.90);
		night_mountain_factor = max(m1, m3) * base_fade * 0.45;
	}

	// Мягкая дымка строго на линии горизонта
	float haze = exp(-abs(y) * 32.0) * 0.40;
	sky_col = mix(sky_col, sky_horizon_color, haze);

	// Ночной режим (no_std_light)
	vec3 night_mountains = night_sky_color * 1.35;
	vec3 night_final = mix(night_sky_color, night_mountains, night_mountain_factor);
	COLOR = mix(sky_col, night_final, night_mode);
}
