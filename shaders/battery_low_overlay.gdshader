shader_type canvas_item;
render_mode unshaded;

uniform float charge_pct : hint_range(0.0, 1.0) = 1.0;
// 1.0 = полный, 0.0 = разряжен

void fragment() {
	// Эффект включается только ниже 25% заряда
	float danger = clamp(1.0 - charge_pct / 0.25, 0.0, 1.0);

	if (danger <= 0.0001) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = SCREEN_UV;
		vec2 center_offset = uv - vec2(0.5);
		float dist = length(center_offset);

		// Пульсирующая красная виньетка по краям
		float pulse = (sin(TIME * 3.0) * 0.5 + 0.5);  // 0..1 с частотой ~0.5Hz
		float edge = smoothstep(0.3, 0.75, dist);
		float alpha = edge * danger * mix(0.25, 0.55, pulse);

		COLOR = vec4(0.85, 0.1, 0.05, alpha);
	}
}
