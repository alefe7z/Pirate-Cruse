shader_type spatial;
render_mode cull_disabled;

global uniform float noite;

varying vec3 superficie;

float amostra(vec2 p) {
	vec3 a = fract(p.xyx * 0.1031);
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float ruido(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	vec2 peso = f * f * (3.0 - 2.0 * f);
	return mix(mix(amostra(base), amostra(base + vec2(1.0, 0.0)), peso.x),
		mix(amostra(base + vec2(0.0, 1.0)), amostra(base + vec2(1.0)), peso.x), peso.y);
}

void vertex() {
	superficie = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 coordenada = superficie.xz + superficie.y * vec2(0.34, 0.68);
	float pigmento = ruido(coordenada * 2.0) * 0.60 + ruido(coordenada * 9.0) * 0.26
		+ ruido(coordenada * 31.0) * 0.14;
	ALBEDO = COLOR.rgb * mix(0.78, 1.00, pigmento);
	// Janelas (cor de vidro da paleta) acendem com luz quente à noite.
	float vidro = 1.0 - smoothstep(0.03, 0.08, distance(COLOR.rgb, vec3(0.085, 0.24, 0.30)));
	float chama = 0.85 + 0.15 * ruido(vec2(TIME * 1.3, superficie.x + superficie.z));
	EMISSION = vec3(1.0, 0.62, 0.26) * vidro * noite * 2.6 * chama;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
}
