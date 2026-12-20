shader_type canvas_item;
render_mode unshaded;

// Фактор сложности от энергии: 0.0 (0 энергии) до 1.0 (30 энергии)
uniform float difficulty_factor : hint_range(0.0, 1.0) = 0.0;

// Настраиваемые максимальные пороги эффектов
uniform float max_vignette_opacity : hint_range(0.0, 1.0) = 0.45;
uniform vec4 vignette_color : source_color = vec4(0.01, 0.02, 0.05, 1.0);
uniform vec4 energy_glow_color : source_color = vec4(0.18, 0.58, 1.0, 0.25);

void fragment() {
	if (difficulty_factor <= 0.0001) {
		COLOR = vec4(0.0);
		discard;
	} else {
		vec2 uv = SCREEN_UV;
		vec2 center_offset = uv - vec2(0.5);
		float dist = length(center_offset);

		// Центр экрана (радиус 0.35, т.е. более 70% площади поля зрения) полностью чист!
		// Эффект нарастает строго по краям (от 0.35 до 0.78+)
		float edge_factor = smoothstep(0.35, 0.78, dist) * difficulty_factor;

		// Мягкая периферийная виньетка
		float vig_alpha = edge_factor * max_vignette_opacity;

		// Деликатный энергетический отсвет по самым дальним углам при высокой загрузке
		float corner_glow = smoothstep(0.58, 0.85, dist) * pow(difficulty_factor, 1.4) * energy_glow_color.a;
		vec3 col = mix(vignette_color.rgb, energy_glow_color.rgb, clamp(corner_glow / max(vig_alpha + corner_glow, 0.001), 0.0, 1.0));
		float alpha = clamp(vig_alpha + corner_glow, 0.0, 1.0);

		COLOR = vec4(col, alpha);
	}
}
