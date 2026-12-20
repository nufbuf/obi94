shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;

// Плазменная стена-ограничитель: проявляется сферическим пятном при подлёте или лёгкой сеткой вдали
uniform vec4 zone_color : source_color = vec4(0.12, 0.48, 0.92, 1.0);
uniform float alpha_base : hint_range(0.15, 1.0) = 0.28;
uniform float flow_speed : hint_range(0.0, 2.0) = 0.55;
uniform float pattern_scale : hint_range(0.02, 2.0) = 0.14;
uniform float emission_mult : hint_range(0.0, 4.0) = 1.45;
uniform float fade_near : hint_range(0.5, 30.0) = 3.0;
uniform float fade_far : hint_range(2.0, 250.0) = 25.0;
uniform float always_visible : hint_range(0.0, 1.0) = 0.0;
uniform bool simple_mode = false;

varying vec3 world_pos;
varying vec3 world_normal;

vec2 rot2d(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

vec2 fluid_current(vec2 p, float t) {
	vec2 q;
	q.x = sin(p.y * 1.35 + t * 0.72) * 0.52 + cos(p.x * 1.10 - t * 0.54) * 0.48;
	q.y = cos(p.x * 1.42 + t * 0.61) * 0.52 + sin(p.y * 1.25 - t * 0.81) * 0.48;
	return q;
}

vec3 sample_zone_plasma(float t, vec3 base_col) {
	vec3 c0 = base_col * 0.12;
	vec3 c1 = base_col * 0.38;
	vec3 c2 = base_col * 0.80;
	vec3 c3 = mix(base_col, vec3(1.0), 0.22);
	vec3 c4 = mix(base_col, vec3(1.0), 0.68);
	t = clamp(t, 0.0, 1.0);
	if (t < 0.28) {
		return mix(c0, c1, smoothstep(0.0, 0.28, t));
	} else if (t < 0.58) {
		return mix(c1, c2, smoothstep(0.28, 0.58, t));
	} else if (t < 0.82) {
		return mix(c2, c3, smoothstep(0.58, 0.82, t));
	}
	return mix(c3, c4, smoothstep(0.82, 1.0, t));
}

float far_grid_mask(vec3 wp, vec3 wn, float dist) {
	float cell = 10.0;
	vec3 n = abs(wn);
	vec3 g = abs(fract(wp / cell - 0.5) - 0.5) * cell;
	float line_w = clamp(0.18 + dist * 0.0025, 0.18, 1.4);
	float gx = (1.0 - smoothstep(0.0, line_w, g.x)) * (1.0 - n.x);
	float gy = (1.0 - smoothstep(0.0, line_w, g.y)) * (1.0 - n.y);
	float gz = (1.0 - smoothstep(0.0, line_w, g.z)) * (1.0 - n.z);
	return clamp(max(max(gx, gy), gz), 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float za = clamp(alpha_base, 0.15, 1.0);
	float cam_dist = distance(world_pos, CAMERA_POSITION_WORLD);
	float prox = 1.0 - smoothstep(min(fade_near, fade_far * 0.5), max(fade_near + 0.5, fade_far), cam_dist);
	if (simple_mode) {
		if (prox <= 0.002 && always_visible < 0.5) {
			discard;
		}
		float fresnel_s = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
		if (prox <= 0.002) {
			float far_a_s = clamp(za * (0.16 + fresnel_s * 0.28), 0.05, 0.60);
			ALBEDO = zone_color.rgb * emission_mult;
			ALPHA = far_a_s;
		} else {
			float grad_s = clamp(0.45 + 0.55 * fresnel_s, 0.0, 1.0);
			vec3 simple_col = mix(zone_color.rgb * 0.72, mix(zone_color.rgb, vec3(1.0), 0.25), grad_s);
			float simple_a = clamp(za * (0.55 + 0.45 * fresnel_s), 0.15, 0.85);
			if (always_visible >= 0.5) {
				float far_a_s = clamp(za * (0.16 + fresnel_s * 0.28), 0.05, 0.60);
				ALBEDO = mix(zone_color.rgb * 0.85, simple_col, prox) * emission_mult;
				ALPHA = mix(far_a_s, simple_a, prox);
			} else {
				ALBEDO = simple_col * emission_mult;
				ALPHA = simple_a * prox;
			}
		}
	} else if (prox <= 0.002) {
		if (always_visible < 0.5) {
			discard;
		}
		float grid = far_grid_mask(world_pos, world_normal, cam_dist);
		float fresnel_far = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
		float far_fill = max(grid * 0.70, fresnel_far * 0.35);
		float far_a = clamp(max(0.15 * far_fill, za * (0.12 + grid * 0.55 + fresnel_far * 0.25)), 0.04, 0.75);
		ALBEDO = mix(zone_color.rgb * 0.85, vec3(1.0), grid * 0.22) * emission_mult;
		ALPHA = far_a;
	} else {
		float t = TIME * flow_speed;
		vec2 uv_a = (world_pos.xz + vec2(world_pos.y * 0.67, -world_pos.y * 0.43)) * pattern_scale;

		vec2 p1 = uv_a * 1.15;
		vec2 q1 = fluid_current(p1, t * 0.80);
		vec2 p2 = rot2d(p1 + q1 * 1.25, 0.785);
		vec2 q2 = fluid_current(p2 * 1.30, t * 1.05 + 1.4);
		vec2 p3 = rot2d(p2 + q2 * 1.10, -0.610);

		float h1 = sin(p3.x * 2.1 + p3.y * 1.6 + t * 1.15) * 0.5 + 0.5;
		float h2 = cos(p3.y * 2.2 - p3.x * 1.7 - t * 0.95) * 0.5 + 0.5;
		float h3 = sin((q1.x + q2.y) * 3.4 + t * 1.35) * 0.5 + 0.5;
		float fluid_val = h1 * 0.46 + h2 * 0.36 + h3 * 0.18;

		float caust_a = sin(p3.x * 3.0 + q2.x * 2.0 + t * 0.9);
		float caust_b = cos(p3.y * 3.0 + q1.y * 2.0 - t * 0.9);
		float caustics = pow(clamp(caust_a * caust_b * 0.5 + 0.5, 0.0, 1.0), 2.2) * 0.35;

		float plasma_intensity = clamp(fluid_val * 0.82 + caustics, 0.0, 1.0);
		vec3 plasma_col = sample_zone_plasma(plasma_intensity, zone_color.rgb);

		float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
		float a_plasma = clamp(za * (0.76 + plasma_intensity * 0.48 + fresnel * 0.58), 0.15, 0.96);

		if (always_visible >= 0.5) {
			float grid = far_grid_mask(world_pos, world_normal, cam_dist);
			float far_fill = max(grid * 0.70, fresnel * 0.35);
			float far_a = clamp(max(0.15 * far_fill, za * (0.12 + grid * 0.55 + fresnel * 0.25)), 0.04, 0.75);
			vec3 far_col = mix(zone_color.rgb * 0.85, vec3(1.0), grid * 0.22);
			ALBEDO = mix(far_col, plasma_col * (1.0 + 0.35 * prox), prox) * emission_mult;
			ALPHA = mix(far_a, a_plasma, prox);
		} else {
			ALBEDO = plasma_col * emission_mult * (1.0 + 0.35 * prox);
			ALPHA = a_plasma * prox;
		}
	}
}
