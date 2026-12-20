shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Основные параметры рамки двери
uniform vec3 frame_color : source_color = vec3(0.15, 0.75, 1.0);
uniform float alpha : hint_range(0.0, 1.0) = 0.40;
uniform float emission_mult : hint_range(0.0, 5.0) = 1.0;
uniform vec2 door_size = vec2(4.0, 4.0);
uniform bool is_circle = false;
uniform bool is_triggered = false;
uniform bool is_pattern = false; // true = голубая плазма паттерна, false = оранжевая плазма сигнала

// Параметры толщины контура (0.91 = тонкий изящный контур)
uniform float border_threshold : hint_range(0.70, 0.98) = 0.91;

// Масштаб и скорость плавного перетекания плазмы-воды
uniform float pattern_scale : hint_range(0.05, 3.0) = 0.42;
uniform float flow_speed : hint_range(0.0, 2.0) = 0.75;

varying vec3 lpos;
varying vec3 lnormal;
varying vec2 base_uv;

void vertex() {
	lpos = VERTEX;
	lnormal = NORMAL;
	// Локальные координаты плоскости с органическим фазовым сдвигом от положения в мире
	vec2 world_seed = vec2(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.53, MODEL_MATRIX[3].y * 0.41);
	base_uv = VERTEX.xy * pattern_scale + world_seed;
}

// 2D поворот для разрушения строгой осевой симметрии
vec2 rot2d(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Плавные гармонические течения (как течение воды)
vec2 fluid_current(vec2 p, float t) {
	vec2 q;
	q.x = sin(p.y * 1.35 + t * 0.72) * 0.52 + cos(p.x * 1.10 - t * 0.54) * 0.48;
	q.y = cos(p.x * 1.42 + t * 0.61) * 0.52 + sin(p.y * 1.25 - t * 0.81) * 0.48;
	return q;
}

// Плавная интерполяция 5-ступенчатого градиента (без резких стыков)
vec3 sample_fluid_gradient(float t, vec3 c0, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	t = clamp(t, 0.0, 1.0);
	if (t < 0.28) {
		float f = smoothstep(0.0, 0.28, t);
		return mix(c0, c1, f);
	} else if (t < 0.58) {
		float f = smoothstep(0.28, 0.58, t);
		return mix(c1, c2, f);
	} else if (t < 0.82) {
		float f = smoothstep(0.58, 0.82, t);
		return mix(c2, c3, f);
	} else {
		float f = smoothstep(0.82, 1.0, t);
		return mix(c3, c4, f);
	}
}

void fragment() {
	bool is_face = abs(lnormal.z) > 0.4;
	vec2 half_sz = max(door_size * 0.5, vec2(0.01));
	vec2 p = lpos.xy;
	vec2 p_norm = p / half_sz;
	float r_norm = length(p) / half_sz.x;

	// Определение границы тонкого черного контура рамки
	bool is_border = false;
	float inner_ratio = 0.0; // 0.0 в центре, 1.0 у внутреннего края черного контура

	if (is_face) {
		if (is_circle) {
			if (r_norm > border_threshold) {
				is_border = true;
			} else {
				inner_ratio = clamp(r_norm / border_threshold, 0.0, 1.0);
			}
		} else {
			float edge_max = max(abs(p_norm.x), abs(p_norm.y));
			if (edge_max > border_threshold) {
				is_border = true;
			} else {
				inner_ratio = clamp(edge_max / border_threshold, 0.0, 1.0);
			}
		}
	} else {
		// Торцы 3D-геометрии (боковые грани) всегда входят в черный контур
		is_border = true;
	}

	if (is_border) {
		// -------------------------------------------------------------
		// ТОНКИЙ ЧЁРНЫЙ КОНТУР РАМКИ (матовый темный металл)
		// -------------------------------------------------------------
		vec3 border_col = vec3(0.03, 0.03, 0.04);
		vec3 border_em = vec3(0.0);
		if (is_triggered) {
			vec3 pulse_col = is_pattern ? vec3(0.32, 0.88, 0.55) : vec3(0.76, 0.56, 1.0);
			border_em = pulse_col * 0.45;
		}

		ALBEDO = border_col;
		EMISSION = border_em;
		ALPHA = 1.0;
		ROUGHNESS = 0.45;
		METALLIC = 0.7;
	} else {
		// -------------------------------------------------------------
		// ПЛАВНАЯ ГРАДИЕНТНАЯ ПЛАЗМА-ВОДА
		// -------------------------------------------------------------
		vec3 c0;
		vec3 c1;
		vec3 c2;
		vec3 c3;
		vec3 c4;

		// Проверка темы: мягко-зелёный паттерн или светло-сиреневый сигнал (и поддержка кастомной покраски)
		bool is_default_lilac = distance(frame_color, vec3(0.76, 0.56, 1.0)) < 0.12;
		bool is_default_green = distance(frame_color, vec3(0.32, 0.88, 0.55)) < 0.12;
		bool use_pattern_green = is_pattern || is_default_green;
		float color_saturation = max(frame_color.r, max(frame_color.g, frame_color.b)) - min(frame_color.r, min(frame_color.g, frame_color.b));
		bool is_custom_tint = color_saturation > 0.28 && !use_pattern_green && !is_default_lilac && !(frame_color.r > 0.9 && frame_color.g < 0.55 && frame_color.b < 0.2);

		if (use_pattern_green) {
			// Мягко-зелёная плазма (паттерновая рамка): глубокий изумруд -> мягко-зелёный -> светло-мятный -> белый пик
			c0 = vec3(0.02, 0.16, 0.08);
			c1 = vec3(0.10, 0.48, 0.26);
			c2 = vec3(0.32, 0.88, 0.55);
			c3 = vec3(0.62, 0.98, 0.76);
			c4 = vec3(0.94, 1.00, 0.96);
		} else if (!is_custom_tint) {
			// Светло-сиреневая плазма (сигнальная рамка): тёмно-фиалковый -> сиреневый -> лавандовый -> белый пик
			c0 = vec3(0.12, 0.04, 0.24);
			c1 = vec3(0.42, 0.22, 0.72);
			c2 = vec3(0.76, 0.56, 1.00);
			c3 = vec3(0.90, 0.78, 1.00);
			c4 = vec3(0.98, 0.95, 1.00);
		} else {
			// Пользовательский цвет покраски
			c0 = frame_color * 0.20;
			c1 = frame_color * 0.60;
			c2 = frame_color * 1.10;
			c3 = mix(frame_color * 1.6, vec3(1.0), 0.45);
			c4 = mix(c3, vec3(1.0), 0.75);
		}

		// Время с ускорением при пролёте
		float t = TIME * (is_triggered ? flow_speed * 2.2 : flow_speed);

		// Этап 1: Главные водные потоки (макро-течение)
		vec2 p1 = base_uv * 1.15;
		vec2 q1 = fluid_current(p1, t * 0.80);

		// Этап 2: Завихрения и водовороты с искажением пространства (domain warping)
		vec2 p2 = rot2d(p1 + q1 * 1.30, 0.785);
		vec2 q2 = fluid_current(p2 * 1.35, t * 1.10 + 1.8);

		// Этап 3: Водная рябь, каустика и тонкие случайные переливы
		vec2 p3 = rot2d(p2 + q2 * 1.15, -0.610);
		float h1 = sin(p3.x * 2.1 + p3.y * 1.6 + t * 1.15) * 0.5 + 0.5;
		float h2 = cos(p3.y * 2.2 - p3.x * 1.7 - t * 0.95) * 0.5 + 0.5;
		float h3 = sin((q1.x + q2.y) * 3.6 + t * 1.40) * 0.5 + 0.5;

		float fluid_val = h1 * 0.46 + h2 * 0.36 + h3 * 0.18;

		// Мягкая водная каустика (светящиеся переливающиеся прожилки воды)
		float caust_a = sin(p3.x * 3.0 + q2.x * 2.2 + t * 0.9);
		float caust_b = cos(p3.y * 3.0 + q1.y * 2.2 - t * 0.9);
		float caustics = pow(clamp(caust_a * caust_b * 0.5 + 0.5, 0.0, 1.0), 2.2) * 0.35;

		float plasma_intensity = clamp(fluid_val * 0.82 + caustics, 0.0, 1.0);

		// Выборка богатого 5-ступенчатого градиента
		vec3 plasma_col = sample_fluid_gradient(plasma_intensity, c0, c1, c2, c3, c4);

		// Мягкое свечение плазмы у стыка с черным контуром рамки
		float rim_glow = smoothstep(0.72, 1.0, inner_ratio);

		// Прозрачность и свечение
		float base_a = is_triggered ? 0.35 : 0.22;
		float crest_a = is_triggered ? 0.58 : 0.45;
		float a = clamp((base_a + plasma_intensity * crest_a + rim_glow * 0.16) * (alpha / 0.40), 0.12, 0.92);

		float em_boost = is_triggered ? 2.6 : 1.35;
		vec3 em = (plasma_col * em_boost + c3 * (rim_glow * 0.45)) * emission_mult;

		ALBEDO = plasma_col;
		EMISSION = em;
		ALPHA = a;
		ROUGHNESS = 0.25;
		METALLIC = 0.05;
	}
}
