shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Цвета и параметры односторонней двери
uniform vec3 door_color : source_color = vec3(0.85, 0.84, 0.92);
uniform vec3 accent_color : source_color = vec3(0.72, 0.15, 0.95); // Неоново-фиолетовый
uniform float alpha : hint_range(0.0, 1.0) = 0.38;
uniform float emission_mult : hint_range(0.0, 5.0) = 0.65;
uniform vec2 door_size = vec2(4.0, 4.0);
uniform bool is_circle_door = false;

varying vec3 lpos;
varying vec3 lnormal;

void vertex() {
	lpos = VERTEX;
	lnormal = NORMAL;
}

void fragment() {
	bool is_front_face = lnormal.z > 0.4;
	bool is_back_face = lnormal.z < -0.4;
	bool is_face = is_front_face || is_back_face;
	
	// Лицевая сторона (+Z) — прозрачная проходная
	// Задняя сторона (-Z) — монолитная глухая стена
	bool is_solid = is_back_face;
	
	vec3 col = door_color;
	vec3 em = is_solid ? (door_color * emission_mult * 0.25) : (door_color * emission_mult * 0.2);
	float a = is_solid ? 1.0 : alpha;
	
	vec3 dark_frame = vec3(0.10, 0.10, 0.14);
	vec3 dark_groove = vec3(0.04, 0.04, 0.06);
	vec3 hazard_purple = accent_color;
	vec3 edge_dark = vec3(0.025, 0.027, 0.035);
	
	if (is_face) {
		vec2 half_sz = max(door_size * 0.5, vec2(0.01));
		vec2 p = lpos.xy;
		vec2 p_norm = p / half_sz;
		float min_dim = min(door_size.x, door_size.y);
		float r_m = length(p);
		
		// -------------------------------------------------------------
		// УНИКАЛЬНЫЙ ДИЗАЙН ДВЕРИ (шлюз / сигнальная с фиолетовыми вставками)
		// -------------------------------------------------------------
		bool is_frame = false;
		bool is_seam = false;
		bool is_hazard = false;
		
		if (is_circle_door) {
			float r_norm = r_m / half_sz.x;
			
			// Внешнее силовое кольцо
			if (r_norm > 0.82) {
				is_frame = true;
				float ang = atan(p.y, p.x);
				if (abs(sin(ang * 8.0)) > 0.6) {
					is_hazard = true;
				}
			}
			
			// Радиальные гидро-швы и рёбра жёсткости
			float seam_w = 0.035 * min_dim;
			if ((abs(p.x) < seam_w || abs(p.y) < seam_w) && r_m > min_dim * 0.35 && r_norm <= 0.82) {
				is_frame = true;
				if (abs(p.x) < seam_w * 0.3 || abs(p.y) < seam_w * 0.3) {
					is_seam = true;
				}
			}
		} else {
			// КВАДРАТНАЯ ДВЕРЬ
			float edge_max = max(abs(p_norm.x), abs(p_norm.y));
			
			// Внешняя тёмная рама (контур остаётся чёрным)
			if (edge_max > 0.83) {
				is_frame = true;
			} else if (edge_max > 0.78) {
				// Цветная вставка вдоль внутреннего края контура
				is_hazard = true;
			} else if (edge_max > 0.77) {
				// Тонкая внутренняя обводка цветной вставки
				is_frame = true;
			}
		}
		
		// ГОРИЗОНТАЛЬНАЯ ФИОЛЕТОВАЯ ПОЛОСА ПО ЦЕНТРУ
		float stripe_h = 0.055 * min_dim;
		bool in_center_stripe = false;
		if (is_circle_door) {
			if (abs(p.y) < stripe_h * 0.5 && (r_m / half_sz.x) <= 0.82) {
				in_center_stripe = true;
			}
		} else {
			if (abs(p.y) < stripe_h * 0.5 && abs(p_norm.x) <= 0.77) {
				in_center_stripe = true;
			}
		}
		
		if (in_center_stripe) {
			float border_w = 0.007 * min_dim;
			if (abs(p.y) > stripe_h * 0.5 - border_w) {
				is_frame = true;
				is_hazard = false;
				is_seam = false;
			} else {
				is_hazard = true;
				is_frame = false;
				is_seam = false;
			}
		}
		
		// Применяем цвета элементов
		if (is_seam) {
			col = dark_groove;
			em = vec3(0.0);
			if (!is_solid) a = max(a, 0.7);
		} else if (is_hazard) {
			col = hazard_purple;
			em = hazard_purple * (is_solid ? 0.45 : 0.75);
			if (!is_solid) a = max(a, 0.75);
		} else if (is_frame) {
			col = dark_frame;
			em = dark_frame * 0.15;
			if (!is_solid) a = max(a, 0.65);
		}
	} else {
		// Торцевые рёбра (толщина)
		col = edge_dark;
		em = vec3(0.0);
		a = 1.0;
	}
	
	// Фаска по краю лицевой и задней стороны
	if (is_face) {
		vec2 hs = max(door_size * 0.5, vec2(0.01));
		float edge_d;
		if (is_circle_door) {
			edge_d = hs.x - length(lpos.xy);
		} else {
			edge_d = min(hs.x - abs(lpos.x), hs.y - abs(lpos.y));
		}
		float bevel = 0.05 * min(door_size.x, door_size.y);
		if (edge_d < bevel) {
			col = edge_dark;
			em = vec3(0.0);
			a = 1.0;
		}
	}
	
	ALBEDO = col;
	EMISSION = em;
	ALPHA = a;
	ROUGHNESS = is_solid ? 0.35 : 0.2;
	METALLIC = is_solid ? 0.3 : 0.1;
}
