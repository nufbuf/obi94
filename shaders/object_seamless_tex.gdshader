shader_type spatial;
render_mode cull_back;

// Быстрый бесшовный трипланарный шейдер текстур для 3D-объектов (поддерживает MeshInstance3D, MultiMeshInstance3D и случайный порядок ячеек)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 0.5;
uniform float uv_rot : hint_range(0.0, 360.0) = 0.0;
uniform float blend_sharpness : hint_range(1.0, 12.0) = 4.0;
uniform bool use_anti_pattern = true;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.8;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float glow_strength : hint_range(0.0, 100.0) = 0.0;
uniform bool use_vertex_color = false;

varying vec3 v_pos;
varying vec3 v_norm;

vec3 _srgb_to_lin(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), vec3(1.0) - step(vec3(0.04045), c));
}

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
		acc += textureGrad(albedo_tex, ruv, rdx, rdy).rgb * eff_w;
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
	vec2 uv_x = v_pos.zy * uv_scale;
	vec2 uv_y = v_pos.xz * uv_scale;
	vec2 uv_z = v_pos.xy * uv_scale;
	if (abs(uv_rot) > 0.001) {
		float rad = radians(uv_rot);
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
			tex_col += textureGrad(albedo_tex, uv_x, dx_x, dy_x).rgb * w.x;
		}
		if (w.y > 0.005) {
			tex_col += textureGrad(albedo_tex, uv_y, dx_y, dy_y).rgb * w.y;
		}
		if (w.z > 0.005) {
			tex_col += textureGrad(albedo_tex, uv_z, dx_z, dy_z).rgb * w.z;
		}
	}

	vec3 vc_lin = use_vertex_color ? _srgb_to_lin(COLOR.rgb) : vec3(1.0);
	vec3 final_col = tex_col * tint_color.rgb * vc_lin;

	ALBEDO = final_col;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	if (glow_strength > 0.001) {
		EMISSION = final_col * (glow_strength * 0.16);
	}
}
