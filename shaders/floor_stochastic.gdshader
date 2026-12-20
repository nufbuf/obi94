shader_type spatial;
render_mode cull_back, fog_disabled;

// Быстрый стохастический шейдер пола: планарный XZ-семплинг с анизотропией и бесшовным поворотом гекса-ячеек (анти-паттерн)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool use_normal_map = false;
uniform bool use_emission_map = false;
uniform bool use_anti_pattern = true;
uniform bool use_world_xz = true;

uniform float uv_scale = 0.25;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.8;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float normal_depth : hint_range(0.0, 4.0) = 1.0;
uniform float emission_energy : hint_range(0.0, 8.0) = 1.0;
uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);

uniform bool horizon_fade_enabled = false;
uniform vec3 horizon_color : source_color = vec3(0.66, 0.80, 0.93);
uniform vec3 night_horizon_color : source_color = vec3(0.04, 0.05, 0.07);
uniform float night_mode : hint_range(0.0, 1.0) = 0.0;
uniform float fade_start = 2000.0;
uniform float fade_end = 4600.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 _hash3(vec2 p) {
	p = mod(p, 1024.0);
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

void fragment() {
	vec2 uv = use_world_xz ? (wpos.xz * uv_scale) : UV;
	// Производные вычисляются строго до любых ветвлений
	vec2 duvdx = dFdx(uv);
	vec2 duvdy = dFdy(uv);

	float fog_t = 0.0;
	vec3 h_col = mix(horizon_color, night_horizon_color, night_mode);
	if (horizon_fade_enabled) {
		float cam_dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
		fog_t = pow(smoothstep(fade_start, fade_end, cam_dist), 1.4);
	}

	if (fog_t >= 0.999) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		METALLIC = 0.0;
		EMISSION = h_col;
	} else {
		vec3 albedo_col = vec3(0.0);
		vec3 norm_sum = vec3(0.0, 0.0, 1.0);
		vec3 em_col = vec3(0.0);

		if (use_anti_pattern) {
			vec2 st = vec2(uv.x - uv.y * 0.57735027, uv.y * 1.15470054);
			vec2 i = floor(st);
			vec2 f = fract(st);
			vec2 v1;
			vec2 v2;
			vec2 v3;
			vec3 w;
			if (f.x + f.y < 1.0) {
				v1 = i;
				v2 = i + vec2(1.0, 0.0);
				v3 = i + vec2(0.0, 1.0);
				w = vec3(1.0 - f.x - f.y, f.x, f.y);
			} else {
				v1 = i + vec2(1.0, 1.0);
				v2 = i + vec2(1.0, 0.0);
				v3 = i + vec2(0.0, 1.0);
				w = vec3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
			}
			w = w * w;
			w = w * w;
			w /= max(w.x + w.y + w.z, 1e-5);

			float w_sum = 0.0;
			vec3 n_accum = vec3(0.0);
			vec3 e_accum = vec3(0.0);

			for (int k = 0; k < 3; k++) {
				float wk = (k == 0) ? w.x : ((k == 1) ? w.y : w.z);
				if (wk <= 0.003) {
					continue;
				}
				vec2 vk = (k == 0) ? v1 : ((k == 1) ? v2 : v3);
				vec3 h = _hash3(vk);
				float ang = h.x * 6.2831853;
				float ca = cos(ang);
				float sa = sin(ang);
				mat2 rot = mat2(vec2(ca, sa), vec2(-sa, ca));
				vec2 center = vec2(vk.x + vk.y * 0.5, vk.y * 0.8660254);
				vec2 ruv = rot * (uv - center) + h.yz;
				vec2 rdx = rot * duvdx;
				vec2 rdy = rot * duvdy;

				albedo_col += textureGrad(albedo_tex, ruv, rdx, rdy).rgb * wk;
				if (use_normal_map) {
					vec3 n = textureGrad(normal_tex, ruv, rdx, rdy).rgb * 2.0 - 1.0;
					n.xy = vec2(ca * n.x + sa * n.y, -sa * n.x + ca * n.y);
					n_accum += n * wk;
				}
				if (use_emission_map) {
					e_accum += textureGrad(emission_tex, ruv, rdx, rdy).rgb * wk;
				}
				w_sum += wk;
			}

			float inv_w = 1.0 / max(w_sum, 1e-5);
			albedo_col *= inv_w;
			if (use_normal_map) {
				norm_sum = normalize(n_accum);
			}
			if (use_emission_map) {
				em_col = (e_accum * inv_w) * emission_energy;
			}
		} else {
			albedo_col = textureGrad(albedo_tex, uv, duvdx, duvdy).rgb;
			if (use_normal_map) {
				norm_sum = normalize(textureGrad(normal_tex, uv, duvdx, duvdy).rgb * 2.0 - 1.0);
			}
			if (use_emission_map) {
				em_col = textureGrad(emission_tex, uv, duvdx, duvdy).rgb * emission_energy;
			}
		}

		vec3 final_albedo = albedo_col * tint_color;
		if (use_normal_map) {
			NORMAL_MAP = clamp(norm_sum * 0.5 + 0.5, vec3(0.0), vec3(1.0));
			NORMAL_MAP_DEPTH = normal_depth * (1.0 - fog_t);
		}

		if (horizon_fade_enabled) {
			ALBEDO = mix(final_albedo, vec3(0.0), fog_t);
			SPECULAR = mix(0.25, 0.0, fog_t);
			ROUGHNESS = mix(roughness_val, 1.0, fog_t);
			METALLIC = mix(metallic_val, 0.0, fog_t);
			EMISSION = mix(em_col, h_col, fog_t);
		} else {
			ALBEDO = final_albedo;
			ROUGHNESS = roughness_val;
			METALLIC = metallic_val;
			EMISSION = em_col;
		}
	}
}
