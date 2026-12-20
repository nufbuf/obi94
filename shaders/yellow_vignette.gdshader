shader_type canvas_item;

// Жёлтая виньетка при подборе энергии (ТЗ Задача 3)
// Прозрачный центр, жёлтые края, плавный переход
uniform vec4 vignette_color : source_color = vec4(1.0, 0.85, 0.1, 1.0);
uniform float inner_radius : hint_range(0.0, 1.0) = 0.45;
uniform float outer_radius : hint_range(0.0, 1.5) = 0.95;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv_centered = UV - vec2(0.5);
	float d = length(uv_centered);
	float edge = smoothstep(inner_radius, outer_radius, d);
	COLOR = vec4(vignette_color.rgb, edge * intensity * vignette_color.a);
}
