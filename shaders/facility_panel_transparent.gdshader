shader_type spatial;
render_mode cull_back, depth_draw_always;

// Белый футуристический стиль - полупрозрачный режим для просмотра демок
uniform vec3 base_color : source_color = vec3(0.72, 0.75, 0.78);
uniform vec3 seam_color : source_color = vec3(0.30, 0.33, 0.38);
uniform float panel_size = 2.0;
uniform float seam_width = 0.02;
uniform float tile_variation = 0.04;
uniform vec3 box_half_size = vec3(0.0);
uniform float edge_width = 0.05;
uniform float edge_strength = 0.55;
uniform float alpha : hint_range(0.0, 1.0) = 0.22;

varying vec3 wpos;
varying vec3 wnormal;
varying vec3 lpos;
varying vec3 lnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos = VERTEX;
	lnormal = NORMAL;
}

// 2D хэш для вариации панелей
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Линия шва с антиалиасингом через fwidth
float seam_line(vec2 p, float cell, float width_m) {
	vec2 c = p / cell;
	vec2 fw = max(fwidth(c), vec2(1e-5));
	vec2 hw = vec2(width_m / cell) * 0.5;
	vec2 draw = max(hw, fw * 0.5);
	vec2 d = abs(fract(c + 0.5) - 0.5);
	vec2 l = 1.0 - smoothstep(draw - fw * 0.75, draw + fw * 0.75, d);
	l *= clamp(hw / draw, 0.0, 1.0);
	vec2 far_mix = clamp(fw * 2.0 - 1.0, 0.0, 1.0);
	l = mix(l, hw * 2.0, far_mix);
	return clamp(l.x + l.y - l.x * l.y, 0.0, 1.0);
}

void fragment() {
	vec3 n = abs(wnormal);
	vec2 uv;
	if (n.y > 0.5) {
		uv = wpos.xz;
	} else if (n.x > 0.5) {
		uv = wpos.zy;
	} else {
		uv = wpos.xy;
	}

	// Швы панелей
	float seam = seam_line(uv, panel_size, seam_width);

	// Вариация яркости панелей
	vec2 panel_id = floor(uv / panel_size);
	float h = hash21(panel_id);
	vec3 panel_color = base_color * (1.0 + (h - 0.5) * 2.0 * tile_variation);

	// Кромка по рёбрам бокса
	float edge_mask = 0.0;
	if (box_half_size.x > 0.0 && box_half_size.y > 0.0 && box_half_size.z > 0.0) {
		vec3 d = box_half_size - abs(lpos);
		vec3 ln = abs(lnormal);
		float e;
		if (ln.y > 0.5) {
			e = min(d.x, d.z);
		} else if (ln.x > 0.5) {
			e = min(d.y, d.z);
		} else {
			e = min(d.x, d.y);
		}
		edge_mask = 1.0 - smoothstep(edge_width * 0.5, edge_width, max(e, 0.0));
	}

	float mask = max(seam, edge_mask * edge_strength);
	ALBEDO = mix(panel_color, seam_color, mask);
	ROUGHNESS = 0.55;
	METALLIC = 0.0;
	SPECULAR = 0.35;
	ALPHA = alpha;
}
