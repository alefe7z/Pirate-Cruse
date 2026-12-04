shader_type spatial;
// Contorno anime (casco invertido): next_pass da pintura da vila.
render_mode cull_front, unshaded, shadows_disabled;

uniform float largura_do_contorno : hint_range(0.0, 0.1) = 0.035;
uniform vec4 cor_do_contorno : source_color = vec4(0.12, 0.08, 0.15, 1.0);
global uniform float noite;

void vertex() {
	// Largura cresce um pouco com a distância para não sumir de longe.
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * largura_do_contorno * clamp(dist * 0.04, 0.6, 3.0);
}

void fragment() {
	ALBEDO = cor_do_contorno.rgb * mix(1.0, 0.5, noite);
}
