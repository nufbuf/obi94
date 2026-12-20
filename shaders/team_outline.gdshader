shader_type spatial;
render_mode cull_front, unshaded;

// Тонкая командная обводка вокруг дрона (Inverted Hull)
// Этап 7 ТЗ: cull_mode = CULL_FRONT, VERTEX += NORMAL * outline_width (0.015)
// Синяя команда: #2F6BFF (alpha ~0.70), Оранжевая команда: #FF8A1F (alpha ~0.70)

uniform vec4 outline_color : source_color = vec4(0.184, 0.420, 1.0, 0.70);
uniform float outline_width : hint_range(0.0, 0.1) = 0.015;

void vertex() {
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
	ALPHA = outline_color.a;
}
