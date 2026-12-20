shader_type canvas_item;
render_mode unshaded;

// Параметры интенсивности эффектов
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float glitch_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float low_hp_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 vignette_color : source_color = vec4(0.85, 0.08, 0.05, 1.0);

// Псевдослучайный шум
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// Если эффекты отключены — мгновенный отброс фрагмента без нагрузки на GPU
	if (vignette_intensity <= 0.0001 && glitch_intensity <= 0.0001 && low_hp_pulse <= 0.0001) {
		COLOR = vec4(0.0);
		discard;
	} else {
		vec2 uv = SCREEN_UV;
		vec2 center_offset = uv - vec2(0.5);
		float dist = length(center_offset);

		// 1. Расчет периферийной виньетки (центр экрана чистый)
		float vig = smoothstep(0.35, 0.80, dist) * vignette_intensity;

		// 2. Пульсация при низком уровне HP (<30%)
		if (low_hp_pulse > 0.0001) {
			float pulse = sin(TIME * 5.0) * 0.5 + 0.5;
			float low_vig = smoothstep(0.32, 0.78, dist) * low_hp_pulse * (0.28 + 0.32 * pulse);
			vig = max(vig, low_vig);
		}

		vec3 fx_col = vignette_color.rgb;
		float alpha = clamp(vig * vignette_color.a, 0.0, 1.0);

		// 3. FPV-помехи, аналоговые сканлинии и шум развертки при ударе (без тяжелого чтения текстуры экрана)
		if (glitch_intensity > 0.0001) {
			float scanline = sin(uv.y * 300.0 + TIME * 20.0) * 0.5 + 0.5;
			float grain = hash(uv * 120.0 + vec2(TIME * 80.0, TIME * 40.0));
			float noise_factor = glitch_intensity * (0.35 + 0.35 * grain * scanline);
			alpha = max(alpha, noise_factor);
			fx_col = mix(fx_col, vec3(0.92, 0.96, 1.0), grain * 0.5);
		}

		COLOR = vec4(fx_col, alpha);
	}
}
