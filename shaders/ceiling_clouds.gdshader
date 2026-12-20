shader_type spatial;
render_mode cull_back, unshaded;

// Мягкое небесное полотно со сглаженными облаками (высокопроизводительный шейдер)
uniform vec3 sky_color : source_color = vec3(0.36, 0.64, 0.92);
uniform vec3 sky_horizon_color : source_color = vec3(0.58, 0.78, 0.96);
uniform vec3 cloud_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 cloud_shadow_color : source_color = vec3(0.78, 0.86, 0.95);
uniform float cloud_scale : hint_range(0.005, 0.1) = 0.028;
uniform float cloud_softness : hint_range(0.1, 0.8) = 0.42;
uniform bool fast_sky = false;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Псевдослучайный градиентный вектор для шума Перлина
vec2 hash_grad(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return -1.0 + 2.0 * fract(sin(p) * 43758.5453123);
}

// Быстрый градиентный 2D-шум с кубической интерполяцией
float perlin_smooth(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);

	float n00 = dot(hash_grad(i + vec2(0.0, 0.0)), f - vec2(0.0, 0.0));
	float n10 = dot(hash_grad(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float n01 = dot(hash_grad(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float n11 = dot(hash_grad(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));

	return 0.5 + 0.5 * mix(mix(n00, n10, u.x), mix(n01, n11, u.x), u.y);
}

void fragment() {
	// Небо с лёгким градиентом
	vec3 base_sky = mix(sky_horizon_color, sky_color, clamp(length(wpos.xz) * 0.015, 0.0, 1.0));
	if (fast_sky) {
		ALBEDO = base_sky;
	} else {
		vec2 uv = wpos.xz * cloud_scale;

		// Быстрый 2-октавный шум (в 4 раза быстрее и без перегрузки шейдера)
		float combined = perlin_smooth(uv) * 0.65 + perlin_smooth(uv * 2.1 + vec2(7.3, 3.1)) * 0.35;

		// Плавный переход облаков
		float edge_lo = 0.48 - cloud_softness * 0.5;
		float edge_hi = 0.52 + cloud_softness * 0.5;
		float cloud_val = smoothstep(edge_lo, edge_hi, combined);

		// Мягкая объёмная светотень
		float shade = smoothstep(0.15, 0.75, cloud_val);
		vec3 c_col = mix(cloud_shadow_color, cloud_color, shade);

		ALBEDO = mix(base_sky, c_col, cloud_val);
	}
}
