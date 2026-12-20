shader_type spatial;

uniform vec3 cage[27];
uniform vec3 box_min = vec3(0.0);
uniform vec3 box_size = vec3(1.0);
uniform float rough = 0.6;
uniform float wire_thickness = 1.0;
uniform vec4 wire_color : source_color = vec4(0.12, 0.72, 0.95, 0.85);
uniform bool show_wireframe = true;
uniform bool use_paint_tex = false;
uniform sampler2D paint_tex : source_color, filter_nearest;
instance uniform vec4 tint : source_color = vec4(0.8, 0.8, 0.85, 1.0);

varying vec3 v_barycentric;

vec3 bern(float t) {
	float u = 1.0 - t;
	return vec3(u * u, 2.0 * t * u, t * t);
}

vec3 cage_pt(vec3 w) {
	vec3 sz = max(box_size, vec3(0.0001));
	vec3 q = clamp((w - box_min) / sz, vec3(0.0), vec3(1.0));
	vec3 res = w - (box_min + q * sz);
	vec3 bx = bern(q.x);
	vec3 by = bern(q.y);
	vec3 bz = bern(q.z);
	vec3 r = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		for (int j = 0; j < 3; j++) {
			float wij = bx[i] * by[j];
			for (int k = 0; k < 3; k++) {
				r += cage[i * 9 + j * 3 + k] * (wij * bz[k]);
			}
		}
	}
	return r + res;
}

void vertex() {
	v_barycentric = COLOR.rgb;

	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = cage_pt(w);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(d, 1.0)).xyz;

	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 t1 = abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 t2 = normalize(cross(n, t1));
	t1 = cross(t2, n);
	float eps = 0.015;
	vec3 d_t1 = cage_pt(w + t1 * eps);
	vec3 d_t2 = cage_pt(w + t2 * eps);
	vec3 new_n = normalize(cross(d_t1 - d, d_t2 - d));
	NORMAL = (VIEW_MATRIX * vec4(new_n, 0.0)).xyz;
}

void fragment() {
	vec3 base_col = use_paint_tex ? texture(paint_tex, UV).rgb : tint.rgb;
	if (show_wireframe) {
		vec3 d = fwidth(v_barycentric);
		vec3 a3 = smoothstep(vec3(0.0), d * max(wire_thickness, 0.5), v_barycentric);
		float edge = 1.0 - min(min(a3.x, a3.y), a3.z);
		base_col = mix(base_col, wire_color.rgb, edge * wire_color.a);
	}
	ALBEDO = base_col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
