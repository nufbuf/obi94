shader_type spatial;

varying vec3 lnrm;

uniform vec3 white_col : source_color = vec3(0.96, 0.97, 1.0);
uniform vec3 black_col : source_color = vec3(0.04, 0.04, 0.05);
uniform float pent_edge = 0.27;
uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;

const vec3 V[12] = vec3[12](
	vec3(0.0, 0.5257311, 0.8506508), vec3(0.0, 0.5257311, -0.8506508),
	vec3(0.0, -0.5257311, 0.8506508), vec3(0.0, -0.5257311, -0.8506508),
	vec3(0.5257311, 0.8506508, 0.0), vec3(0.5257311, -0.8506508, 0.0),
	vec3(-0.5257311, 0.8506508, 0.0), vec3(-0.5257311, -0.8506508, 0.0),
	vec3(0.8506508, 0.0, 0.5257311), vec3(0.8506508, 0.0, -0.5257311),
	vec3(-0.8506508, 0.0, 0.5257311), vec3(-0.8506508, 0.0, -0.5257311)
);

void vertex() {
	lnrm = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(lnrm);
	float m1 = -1.0;
	float m2 = -1.0;
	for (int i = 0; i < 12; i++) {
		float d = dot(n, V[i]);
		if (d > m1) {
			m2 = m1;
			m1 = d;
		} else if (d > m2) {
			m2 = d;
		}
	}
	float diff = m1 - m2;
	float e = fwidth(diff) + 0.004;
	float k = smoothstep(pent_edge - e, pent_edge + e, diff);
	ALBEDO = mix(white_col, black_col, k);
	ROUGHNESS = 0.6;
	EMISSION = vec3(1.0) * glow_strength;
}
