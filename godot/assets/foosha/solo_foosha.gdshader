shader_type spatial;
render_mode cull_disabled;

global uniform float noite;

// Grama pintada (tools/blender/gerar_grama.py), só no terreno.
uniform bool e_terreno = false;
uniform sampler2D textura_grama : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float escala_grama = 0.55;
uniform float corte_grama : hint_range(0.001, 0.1) = 0.006;
uniform float ruido_tufos : hint_range(0.0, 0.3) = 0.09;
// Toon: sombra azul-arroxeada em faixa dura, variação de tom e luz de borda.
uniform vec3 tom_da_sombra : source_color = vec3(0.42, 0.48, 0.72);
uniform float limiar_da_sombra : hint_range(-0.5, 0.5) = 0.05;
uniform float variacao_de_cor : hint_range(0.0, 0.4) = 0.12;
uniform float luz_de_borda : hint_range(0.0, 1.0) = 0.18;
uniform vec4 verde_de_referencia : source_color = vec4(0.36, 0.60, 0.18, 1.0);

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
	if (e_terreno) {
		// Peso da grama: cores esverdeadas e saturadas do terreno.
		vec3 c = COLOR.rgb;
		// Corte anime: tufos recortados por ruído em vez de degradê borrado.
		float tufos = ruido(superficie.xz * 0.18) * 0.7 + ruido(superficie.xz * 0.6) * 0.3 - 0.5;
		float verde = smoothstep(-corte_grama, corte_grama, c.g - max(c.r, c.b) * 0.92 - 0.045 + tufos * ruido_tufos);
		vec2 uv = superficie.xz * escala_grama;
		// Duas amostras giradas escondem a repetição.
		vec3 g1 = texture(textura_grama, uv).rgb;
		vec3 g2 = texture(textura_grama, vec2(uv.y, -uv.x) * 0.61 + 0.37).rgb;
		vec3 grama = mix(g1, g2, smoothstep(0.35, 0.65, ruido(superficie.xz * 0.05)) * 0.5);
		// O tom do mapa (prado claro ou escuro) tinge a textura.
		vec3 tinta = c / max(verde_de_referencia.rgb, vec3(0.05));
		grama *= clamp(tinta, vec3(0.45), vec3(1.6));
		ALBEDO = mix(ALBEDO, grama, verde);
	}
	if (!e_terreno) {
		// Quebra a repetição de telhas e tábuas com tom no espaço do mundo.
		float desvio = (ruido(superficie.xz * 0.35 + superficie.xy * 0.25) - 0.5) * variacao_de_cor;
		ALBEDO = clamp(ALBEDO * (1.0 + desvio * 2.0), 0.0, 1.0);
	}
	float borda = smoothstep(0.65, 0.95, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * luz_de_borda * (1.0 - noite);
	ALBEDO = clamp(ALBEDO + borda, 0.0, 1.0);
	// Janelas (cor de vidro da paleta) acendem com luz quente à noite.
	float vidro = 1.0 - smoothstep(0.03, 0.08, distance(COLOR.rgb, vec3(0.085, 0.24, 0.30)));
	float chama = 0.85 + 0.15 * ruido(vec2(TIME * 1.3, superficie.x + superficie.z));
	EMISSION = vec3(1.0, 0.62, 0.26) * vidro * noite * 2.6 * chama;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
}

void light() {
	float faixa = smoothstep(limiar_da_sombra - 0.03, limiar_da_sombra + 0.03, dot(NORMAL, LIGHT) * ATTENUATION);
	DIFFUSE_LIGHT += mix(tom_da_sombra, vec3(1.0), faixa) * LIGHT_COLOR / PI * 0.95;
}
