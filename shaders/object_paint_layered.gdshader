shader_type spatial;
render_mode cull_disabled;

// Единый лёгкий шейдер: бесшовная основа (TextureLib или цвет) + слой краски поверх в 1 проход
uniform bool use_base_tex = false;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float base_uv_scale = 0.5;
uniform float base_uv_rot : hint_range(0.0, 360.0) = 0.0;
uniform float blend_sharpness : hint_range(1.0, 12.0) = 4.0;
uniform bool use_anti_pattern = true;
uniform vec4 base_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.8;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float base_specular : hint_range(0.0, 1.0) = 0.5;
uniform float glow_strength : hint_range(0.0, 100.0) = 0.0;

uniform sampler2D paint_tex_linear : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform sampler2D paint_tex_nearest : source_color, filter_nearest, repeat_disable, hint_default_transparent;
uniform bool paint_use_nearest = false;
uniform float paint_roughness : hint_range(0.0, 1.0) = 0.88;
uniform float paint_specular : hint_range(0.0, 1.0) = 0.12;
uniform sampler2D paint_glow_tex : filter_linear, repeat_disable, hint_default_black;
uniform float paint_neon_energy : hint_range(0.0, 8.0) = 2.6;

varying vec3 v_pos;
varying vec3 v_norm;

vec3 _hash3(vec2 p) {
	p = mod(p, 1024.0);
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

void _sample_hex_axis(vec2 uv, vec2 duvdx, vec2 duvdy, float axis_w, inout vec3 acc, inout float acc_w) {
	vec2 st = vec2(uv.x - uv.y * 0.57735027, uv.y * 1.15470054);
	vec2 i = floor(st);
	vec2 f = fract(st);
	vec2 v1;
	vec2 v2;
	vec2 v3;
	vec3 hw;
	if (f.x + f.y < 1.0) {
		v1 = i;
		v2 = i + vec2(1.0, 0.0);
		v3 = i + vec2(0.0, 1.0);
		hw = vec3(1.0 - f.x - f.y, f.x, f.y);
	} else {
		v1 = i + vec2(1.0, 1.0);
		v2 = i + vec2(1.0, 0.0);
		v3 = i + vec2(0.0, 1.0);
		hw = vec3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
	}
	hw = hw * hw;
	hw = hw * hw;
	hw /= max(hw.x + hw.y + hw.z, 1e-5);
	for (int k = 0; k < 3; k++) {
		float wk = (k == 0) ? hw.x : ((k == 1) ? hw.y : hw.z);
		float eff_w = wk * axis_w;
		if (eff_w <= 0.015) {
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
		acc += textureGrad(base_tex, ruv, rdx, rdy).rgb * eff_w;
		acc_w += eff_w;
	}
}

void vertex() {
	vec3 obj_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	v_pos = VERTEX * obj_scale;
	v_norm = normalize(NORMAL / max(obj_scale, vec3(0.0001)));
}

void fragment() {
	vec2 uv_x = v_pos.zy * base_uv_scale;
	vec2 uv_y = v_pos.xz * base_uv_scale;
	vec2 uv_z = v_pos.xy * base_uv_scale;
	if (abs(base_uv_rot) > 0.001) {
		float rad = radians(base_uv_rot);
		float ca = cos(rad);
		float sa = sin(rad);
		mat2 rmat = mat2(vec2(ca, sa), vec2(-sa, ca));
		uv_x = rmat * uv_x;
		uv_y = rmat * uv_y;
		uv_z = rmat * uv_z;
	}

	// Производные вычисляются строго до любых ветвлений
	vec2 dx_x = dFdx(uv_x);
	vec2 dy_x = dFdy(uv_x);
	vec2 dx_y = dFdx(uv_y);
	vec2 dy_y = dFdy(uv_y);
	vec2 dx_z = dFdx(uv_z);
	vec2 dy_z = dFdy(uv_z);

	vec4 paint = paint_use_nearest ? texture(paint_tex_nearest, UV) : texture(paint_tex_linear, UV);

	vec3 base_col = base_tint.rgb;
	if (use_base_tex && paint.a < 0.995) {
		vec3 w = pow(abs(normalize(v_norm)), vec3(blend_sharpness));
		w /= max(w.x + w.y + w.z, 1e-5);
		vec3 tex_col = vec3(0.0);
		if (use_anti_pattern) {
			float acc_w = 0.0;
			if (w.x > 0.015) {
				_sample_hex_axis(uv_x, dx_x, dy_x, w.x, tex_col, acc_w);
			}
			if (w.y > 0.015) {
				_sample_hex_axis(uv_y, dx_y, dy_y, w.y, tex_col, acc_w);
			}
			if (w.z > 0.015) {
				_sample_hex_axis(uv_z, dx_z, dy_z, w.z, tex_col, acc_w);
			}
			tex_col /= max(acc_w, 1e-5);
		} else {
			if (w.x > 0.005) {
				tex_col += textureGrad(base_tex, uv_x, dx_x, dy_x).rgb * w.x;
			}
			if (w.y > 0.005) {
				tex_col += textureGrad(base_tex, uv_y, dx_y, dy_y).rgb * w.y;
			}
			if (w.z > 0.005) {
				tex_col += textureGrad(base_tex, uv_z, dx_z, dy_z).rgb * w.z;
			}
		}
		base_col = tex_col * base_tint.rgb;
	}

	vec3 final_col = mix(base_col, paint.rgb, paint.a);
	ALBEDO = final_col;
	ROUGHNESS = mix(roughness_val, paint_roughness, paint.a);
	METALLIC = mix(metallic_val, 0.0, paint.a);
	SPECULAR = mix(base_specular, paint_specular, paint.a);
	float neon_mask = texture(paint_glow_tex, UV).r;
	vec3 em_col = vec3(0.0);
	if (glow_strength > 0.001) {
		em_col += final_col * (glow_strength * 0.16);
	}
	if (neon_mask > 0.004 && paint.a > 0.01) {
		em_col += paint.rgb * (neon_mask * paint.a * paint_neon_energy);
	}
	EMISSION = em_col;
}
