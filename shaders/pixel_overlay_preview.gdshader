shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Предпросмотр наложения картинки в Мастерской покраски на GPU (0 лагов)
// Режимы overlay_mode:
// 0 = PROJECTION, 1 = WRAP_BOX, 2 = WRAP_CYL_SIDE, 3 = WRAP_CYL_CAP, 4 = WRAP_CAPSULE, 5 = WRAP_SPHERE

uniform bool overlay_active = false;
uniform int overlay_mode = 0;
uniform sampler2D overlay_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float mip_lod = 0.0;
uniform float overlay_opacity = 1.0;

uniform vec2 eff_size = vec2(2.0, 2.0);
uniform vec2 overlay_offset = vec2(0.0, 0.0);
uniform bool flip_x = false;
uniform bool flip_y = false;
uniform bool is_tile = false;

uniform vec3 origin_l = vec3(0.0);
uniform vec3 forward_l = vec3(0.0, 0.0, -1.0);
uniform vec3 right_l = vec3(1.0, 0.0, 0.0);
uniform vec3 up_l = vec3(0.0, 1.0, 0.0);

uniform vec3 wrap_ax_u = vec3(1.0, 0.0, 0.0);
uniform vec3 wrap_ax_v = vec3(0.0, 1.0, 0.0);
uniform vec3 wrap_ax_n = vec3(0.0, 0.0, 1.0);
uniform vec4 wrap_rot_dots = vec4(1.0, 0.0, 0.0, 1.0); // x=ru, y=rv, z=uu, w=uv
uniform vec4 wrap_p1 = vec4(1.0);
uniform vec4 wrap_p2 = vec4(0.0);
uniform vec4 wrap_corners = vec4(0.0); // x=wrap_r, y=wrap_l, z=wrap_t, w=wrap_b

varying vec3 v_local_pos;
varying vec3 v_local_nrm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = NORMAL;
}

vec4 sample_overlay_q(vec2 q, float alpha_mult) {
	float u = (q.x - overlay_offset.x) / max(eff_size.x, 0.001) + 0.5;
	float v = -(q.y - overlay_offset.y) / max(eff_size.y, 0.001) + 0.5;
	if (flip_x) {
		u = 1.0 - u;
	}
	if (flip_y) {
		v = 1.0 - v;
	}
	if (is_tile) {
		u = fract(u);
		v = fract(v);
	} else if (u < 0.0 || u >= 1.0 || v < 0.0 || v >= 1.0) {
		return vec4(0.0);
	}
	vec4 c = textureLod(overlay_tex, vec2(u, v), mip_lod);
	c.a *= alpha_mult * overlay_opacity;
	return c;
}

vec2 box_corner_ds_dt(float pu, float z, float hu, float u0, float hv, float v0, float side_sign, float sgn_v) {
	float x_edge = max(0.0, hu - side_sign * pu);
	float r = sqrt(x_edge * x_edge + z * z);
	float s_rel = r > 1e-6 ? ((z * z - x_edge * x_edge) / r) : 0.0;
	float t_rel = r > 1e-6 ? ((2.0 * x_edge * z) / r) : 0.0;
	return vec2((side_sign * hu - u0) + side_sign * s_rel, (sgn_v * hv - v0) + sgn_v * t_rel);
}

vec4 blend_over(vec4 dst, vec4 src) {
	if (src.a <= 0.01) {
		return dst;
	}
	if (dst.a <= 0.01 || src.a >= 0.99) {
		return src;
	}
	float out_a = src.a + dst.a * (1.0 - src.a);
	vec3 out_rgb = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / max(out_a, 0.0001);
	return vec4(out_rgb, out_a);
}

void fragment() {
	if (!overlay_active) {
		discard;
	}

	float nrm_len2 = dot(v_local_nrm, v_local_nrm);
	vec3 nrm = nrm_len2 > 1e-8 ? normalize(v_local_nrm) : vec3(0.0, 1.0, 0.0);
	vec4 out_col = vec4(0.0);

	if (overlay_mode == 0) {
		// Режим прямой проекции
		float facing = dot(nrm, -forward_l);
		if (facing <= 0.05) {
			discard;
		}
		float alpha_mult = smoothstep(0.05, 0.35, facing);
		vec3 d = v_local_pos - origin_l;
		vec2 q = vec2(dot(d, right_l), dot(d, up_l));
		out_col = sample_overlay_q(q, alpha_mult);
	} else if (overlay_mode == 1) {
		// Обёртка коробки
		float hu = wrap_p1.x;
		float hv = wrap_p1.y;
		float hn = wrap_p1.z;
		float perim_u = wrap_p1.w;
		float u0 = wrap_p2.x;
		float v0 = wrap_p2.y;
		int max_k = int(round(wrap_p2.z));
		float ru = wrap_rot_dots.x;
		float rv = wrap_rot_dots.y;
		float uu = wrap_rot_dots.z;
		float uv = wrap_rot_dots.w;

		float pu = clamp(dot(v_local_pos, wrap_ax_u), -hu, hu);
		float pv = clamp(dot(v_local_pos, wrap_ax_v), -hv, hv);
		float pn = clamp(dot(v_local_pos, wrap_ax_n), -hn, hn);
		float nu = dot(nrm, wrap_ax_u);
		float nv = dot(nrm, wrap_ax_v);
		float nn = dot(nrm, wrap_ax_n);

		if (abs(nv) >= abs(nu) && abs(nv) >= abs(nn)) {
			float z = max(0.0, hn - pn);
			float sgn_v = nv > 0.0 ? 1.0 : -1.0;
			bool corner_tb = nv > 0.0 ? (wrap_corners.z > 0.5) : (wrap_corners.w > 0.5);
			bool use_r = corner_tb && (wrap_corners.x > 0.5);
			bool use_l = corner_tb && (wrap_corners.y > 0.5);
			float ds0;
			float dt0;
			if (use_r && use_l) {
				vec2 p_r = box_corner_ds_dt(pu, z, hu, u0, hv, v0, 1.0, sgn_v);
				vec2 p_l = box_corner_ds_dt(pu, z, hu, u0, hv, v0, -1.0, sgn_v);
				float w = smoothstep(-hu, hu, pu);
				ds0 = mix(p_l.x, p_r.x, w);
				dt0 = mix(p_l.y, p_r.y, w);
			} else if (use_r) {
				vec2 p_r = box_corner_ds_dt(pu, z, hu, u0, hv, v0, 1.0, sgn_v);
				ds0 = p_r.x;
				dt0 = p_r.y;
			} else if (use_l) {
				vec2 p_l = box_corner_ds_dt(pu, z, hu, u0, hv, v0, -1.0, sgn_v);
				ds0 = p_l.x;
				dt0 = p_l.y;
			} else {
				ds0 = pu - u0;
				dt0 = (sgn_v * hv - v0) + sgn_v * z;
			}
			vec2 q_cap = vec2(ds0 * ru + dt0 * rv, ds0 * uu + dt0 * uv);
			out_col = blend_over(out_col, sample_overlay_q(q_cap, 1.0));
		} else {
			float ds0;
			bool is_back = false;
			if (nn >= abs(nu)) {
				ds0 = pu - u0;
			} else if (nu >= abs(nn)) {
				ds0 = (hu - u0) + (hn - pn);
			} else if (-nu >= abs(nn)) {
				ds0 = (-hu - u0) - (hn - pn);
			} else {
				is_back = true;
				float s_right = (hu - u0) + 2.0 * hn + (hu - pu);
				ds0 = mod(s_right + 0.5 * perim_u, perim_u) - 0.5 * perim_u;
			}
			float dt0 = pv - v0;
			bool painted = false;
			for (int k = -6; k <= 6; k++) {
				if (k < -max_k || k > max_k) {
					continue;
				}
				float dsk = ds0 + float(k) * perim_u;
				vec2 q = vec2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv);
				vec4 sc = sample_overlay_q(q, 1.0);
				if (sc.a > 0.01) {
					out_col = blend_over(out_col, sc);
					painted = true;
				}
			}
			if (is_back && !painted) {
				float ds_v = pu - u0;
				float dt_v_top = (hv - v0) + 2.0 * hn + (hv - pv);
				vec2 q_top = vec2(ds_v * ru + dt_v_top * rv, ds_v * uu + dt_v_top * uv);
				vec4 sc_top = sample_overlay_q(q_top, 1.0);
				if (sc_top.a > 0.01) {
					out_col = blend_over(out_col, sc_top);
				} else {
					float dt_v_bot = (-hv - v0) - 2.0 * hn - (hv + pv);
					vec2 q_bot = vec2(ds_v * ru + dt_v_bot * rv, ds_v * uu + dt_v_bot * uv);
					out_col = blend_over(out_col, sample_overlay_q(q_bot, 1.0));
				}
			}
		}
	} else if (overlay_mode == 2) {
		// Обёртка цилиндра сбоку
		float rad = wrap_p1.x;
		float circum = wrap_p1.y;
		float y_bot = wrap_p1.z;
		float y_top = wrap_p1.w;
		float orig_y = wrap_p2.x;
		int max_k = int(round(wrap_p2.y));
		float ru = wrap_rot_dots.x;
		float rv = wrap_rot_dots.y;
		float uu = wrap_rot_dots.z;
		float uv = wrap_rot_dots.w;

		float xh = dot(v_local_pos, wrap_ax_u);
		float zh = dot(v_local_pos, wrap_ax_n);
		if (abs(nrm.y) > 0.95) {
			float r_cap = max(rad * 0.985, sqrt(xh * xh + zh * zh));
			float ux = clamp(xh / max(0.001, r_cap), -1.0, 1.0);
			float z_rim = sqrt(max(0.0, r_cap * r_cap - xh * xh));
			float ds_cap = rad * asin(ux);
			float d_cap = max(0.0, z_rim - zh);
			float dt_cap = nrm.y > 0.0 ? ((y_top - orig_y) + d_cap) : ((y_bot - orig_y) - d_cap);
			vec2 q_cap = vec2(ds_cap * ru + dt_cap * rv, ds_cap * uu + dt_cap * uv);
			out_col = blend_over(out_col, sample_overlay_q(q_cap, 1.0));
		} else {
			float dtheta = (abs(xh) + abs(zh)) > 1e-6 ? atan(xh, zh) : 0.0;
			float ds0 = rad * dtheta;
			float dt0 = v_local_pos.y - orig_y;
			for (int k = -6; k <= 6; k++) {
				if (k < -max_k || k > max_k) {
					continue;
				}
				float dsk = ds0 + float(k) * circum;
				vec2 q = vec2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv);
				out_col = blend_over(out_col, sample_overlay_q(q, 1.0));
			}
		}
	} else if (overlay_mode == 3) {
		// Обёртка цилиндра с торца
		float y_rim = wrap_p1.x;
		float sign_n0y = wrap_p1.y;
		if (nrm.y * sign_n0y > 0.9) {
			vec3 d = v_local_pos - origin_l;
			vec2 q = vec2(dot(d, right_l), dot(d, up_l));
			out_col = blend_over(out_col, sample_overlay_q(q, 1.0));
		} else if (abs(nrm.y) <= 0.95) {
			float dy = abs(y_rim - v_local_pos.y);
			vec3 radial = vec3(v_local_pos.x, 0.0, v_local_pos.z);
			vec3 r_dir = dot(radial, radial) > 1e-6 ? normalize(radial) : vec3(0.0, 0.0, 1.0);
			vec3 p_unfolded = vec3(v_local_pos.x, y_rim, v_local_pos.z) + r_dir * dy;
			vec3 d = p_unfolded - origin_l;
			vec2 q = vec2(dot(d, right_l), dot(d, up_l));
			out_col = blend_over(out_col, sample_overlay_q(q, 1.0));
		}
	} else if (overlay_mode == 4) {
		// Обёртка капсулы
		vec3 c_sph = wrap_p1.xyz;
		float r_eq = wrap_p1.w;
		float h_cyl = wrap_p2.x;
		float s_o = wrap_p2.y;
		float circum = wrap_p2.z;
		int max_k = int(round(wrap_p2.w));
		float ru = wrap_rot_dots.x;
		float rv = wrap_rot_dots.y;
		float uu = wrap_rot_dots.z;
		float uv = wrap_rot_dots.w;

		vec3 rel = v_local_pos - c_sph;
		float d_t = dot(rel, wrap_ax_u);
		float d_n = dot(rel, wrap_ax_n);
		float ds0 = r_eq * ((abs(d_t) + abs(d_n)) > 1e-6 ? atan(d_t, d_n) : 0.0);
		float s_p = rel.y;
		if (rel.y > h_cyl) {
			s_p = h_cyl + r_eq * asin(clamp((rel.y - h_cyl) / r_eq, 0.0, 1.0));
		} else if (rel.y < -h_cyl) {
			s_p = -h_cyl - r_eq * asin(clamp((-h_cyl - rel.y) / r_eq, 0.0, 1.0));
		}
		float dt0 = s_p - s_o;
		for (int k = -6; k <= 6; k++) {
			if (k < -max_k || k > max_k) {
				continue;
			}
			float dsk = ds0 + float(k) * circum;
			vec2 q = vec2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv);
			out_col = blend_over(out_col, sample_overlay_q(q, 1.0));
		}
	} else if (overlay_mode == 5) {
		// Сферическая обёртка
		vec3 c_sph = wrap_p1.xyz;
		float r_eq = wrap_p1.w;
		float r_mer = wrap_p2.x;
		float circum = wrap_p2.y;
		int max_k = int(round(wrap_p2.z));
		float ru = wrap_rot_dots.x;
		float rv = wrap_rot_dots.y;
		float uu = wrap_rot_dots.z;
		float uv = wrap_rot_dots.w;

		vec3 to_p = v_local_pos - c_sph;
		vec3 v_dir = dot(to_p, to_p) > 1e-8 ? normalize(to_p) : wrap_ax_n;
		float vt = dot(v_dir, wrap_ax_u);
		float vn = dot(v_dir, wrap_ax_n);
		float lon = (abs(vt) + abs(vn)) > 1e-6 ? atan(vt, vn) : 0.0;
		float lat = asin(clamp(dot(v_dir, wrap_ax_v), -1.0, 1.0));
		float ds0 = r_eq * lon;
		float dt0 = r_mer * lat;
		for (int k = -6; k <= 6; k++) {
			if (k < -max_k || k > max_k) {
				continue;
			}
			float dsk = ds0 + float(k) * circum;
			vec2 q = vec2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv);
			out_col = blend_over(out_col, sample_overlay_q(q, 1.0));
		}
	}

	if (out_col.a <= 0.01) {
		discard;
	}
	ALBEDO = out_col.rgb;
	ALPHA = out_col.a;
}
