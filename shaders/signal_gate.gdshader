shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Цвета и параметры сигнальной двери
uniform vec3 door_color : source_color = vec3(0.85, 0.88, 0.92);
uniform vec3 accent_color : source_color = vec3(1.0, 0.46, 0.06);
uniform float alpha : hint_range(0.0, 1.0) = 0.35;
uniform float emission_mult : hint_range(0.0, 5.0) = 0.6;
uniform vec2 door_size = vec2(4.0, 4.0);
uniform bool is_circle_door = false;
uniform bool is_solid = false;

// Параметры круга-таймера
uniform bool circle_visible = false;
uniform float circle_radius = 0.0;
uniform vec3 circle_color : source_color = vec3(0.15, 1.0, 0.25);

varying vec3 lpos;
varying vec3 lnormal;

void vertex() {
	lpos = VERTEX;
	lnormal = NORMAL;
}

void fragment() {
	bool is_face = abs(lnormal.z) > 0.4;
	
	// Базовые переменные для цвета, свечения и прозрачности
	vec3 col = door_color;
	vec3 em = is_solid ? (door_color * emission_mult) : (door_color * emission_mult * 0.25);
	float a = is_solid ? 1.0 : alpha;
	
	vec3 dark_frame = vec3(0.10, 0.11, 0.14);
	vec3 dark_groove = vec3(0.04, 0.04, 0.06);
	vec3 hazard_orange = accent_color;
	vec3 edge_dark = vec3(0.025, 0.027, 0.035);
	
	if (is_face) {
		vec2 half_sz = max(door_size * 0.5, vec2(0.01));
		vec2 p = lpos.xy;
		vec2 p_norm = p / half_sz;
		float min_dim = min(door_size.x, door_size.y);
		float r_m = length(p);
		
		// -------------------------------------------------------------
		// УНИКАЛЬНЫЙ ПАТТЕРН ДВЕРИ (дизайн шлюза с оранжевыми элементами)
		// -------------------------------------------------------------
		bool is_frame = false;
		bool is_seam = false;
		bool is_hazard = false;
		
		if (is_circle_door) {
			float r_norm = r_m / half_sz.x;
			
			// Внешнее силовое кольцо
			if (r_norm > 0.82) {
				is_frame = true;
				// Зубцы по внешнему периметру (оранжевые)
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
			// КВАДРАТНАЯ СИГНАЛЬНАЯ ДВЕРЬ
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
		
		// -------------------------------------------------------------
		// ГОРИЗОНТАЛЬНАЯ ОРАНЖЕВАЯ ПОЛОСА ПО ЦЕНТРУ
		// -------------------------------------------------------------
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
		
		// Применяем цвета элементов паттерна поверх door_color
		if (is_seam) {
			col = dark_groove;
			em = vec3(0.0);
			if (!is_solid) a = max(a, 0.7);
		} else if (is_hazard) {
			col = hazard_orange;
			em = hazard_orange * (is_solid ? 0.35 : 0.65);
			if (!is_solid) a = max(a, 0.75);
		} else if (is_frame) {
			col = dark_frame;
			em = dark_frame * 0.15;
			if (!is_solid) a = max(a, 0.65);
		}
		
		// -------------------------------------------------------------
		// КРУГ-ТАЙМЕР (таймер обратного отсчёта и времени открытия)
		// -------------------------------------------------------------
		if (circle_visible && circle_radius > 0.005) {
			float fw = max(fwidth(r_m), 0.001);
			float outer_r = circle_radius;
			float border_w = clamp(circle_radius * 0.08, 0.015, 0.045);
			float inner_r = max(outer_r - border_w, 0.0);
			
			if (r_m <= outer_r + fw) {
				float total_mask = 1.0 - smoothstep(outer_r - fw, outer_r + fw, r_m);
				float fill_mask = 1.0 - smoothstep(inner_r - fw, inner_r + fw, r_m);
				
				// Чёрная контрастная обводка
				vec3 black_border = vec3(0.03, 0.03, 0.04);
				// Мягкий цвет круга (без ослепления)
				vec3 fill_c = circle_color * 0.95;
				vec3 fill_em = circle_color * 0.65;
				
				vec3 circle_surface = mix(black_border, fill_c, fill_mask);
				vec3 circle_em = mix(vec3(0.0), fill_em, fill_mask);
				
				col = mix(col, circle_surface, total_mask);
				em = mix(em, circle_em, total_mask);
				a = mix(a, 1.0, total_mask);
			}
		}
	} else {
		// Торцевые рёбра (толщина двери): тёмный металл, хорошо виден даже у прозрачной двери
		col = edge_dark;
		em = vec3(0.0);
		a = is_solid ? 1.0 : 0.92;
	}
	
	// Фаска по краю лицевой стороны: тонкая тёмная кромка создаёт ощущение объёма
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
			a = is_solid ? 1.0 : 0.92;
		}
	}
	
	ALBEDO = col;
	EMISSION = em;
	ALPHA = a;
	ROUGHNESS = is_solid ? 0.35 : 0.2;
	METALLIC = is_solid ? 0.25 : 0.1;
}
