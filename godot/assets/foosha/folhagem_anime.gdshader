shader_type spatial;
// Copa anime: degradê vertical (verde-limão no topo, esmeralda azulado na base),
// luz toon em faixas sobre as normais lisas da copa e balanço de vento.
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D textura_folhas : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 cor_topo : source_color = vec3(0.66, 0.90, 0.26);
uniform vec3 cor_meio : source_color = vec3(0.30, 0.70, 0.24);
uniform vec3 cor_base : source_color = vec3(0.08, 0.40, 0.36);
uniform float base_da_copa = 2.4;
uniform float topo_da_copa = 9.0;
uniform vec3 tom_da_sombra : source_color = vec3(0.40, 0.50, 0.78);
uniform float limiar_da_sombra : hint_range(-0.5, 0.5) = 0.0;
uniform float translucidez : hint_range(0.0, 1.0) = 0.35;
uniform float vento : hint_range(0.0, 0.6) = 0.18;
uniform float rajada : hint_range(0.1, 4.0) = 1.3;
uniform float recorte : hint_range(0.0, 1.0) = 0.5;

varying float altura;

void vertex() {
	altura = clamp((VERTEX.y - base_da_copa) / (topo_da_copa - base_da_copa), 0.0, 1.0);
	vec3 mundo = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float fase = mundo.x * 0.21 + mundo.z * 0.17;
	float peso = altura * altura;
	// Balanço lento da copa inteira + tremor das folhas.
	float lento = sin(TIME * rajada + fase) * 0.7 + sin(TIME * rajada * 2.3 + fase * 1.7) * 0.3;
	float tremor = sin(TIME * 6.0 + dot(VERTEX, vec3(3.1, 2.3, 2.7))) * 0.06;
	VERTEX.x += (lento * vento + tremor * vento) * peso;
	VERTEX.z += (lento * vento * 0.5 + tremor * vento) * peso;
}

void fragment() {
	vec4 t = texture(textura_folhas, UV);
	vec3 degrade = altura < 0.5 ? mix(cor_base, cor_meio, altura * 2.0) : mix(cor_meio, cor_topo, altura * 2.0 - 1.0);
	ALBEDO = degrade * t.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = recorte;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = degrade * translucidez;
}

void light() {
	float faixa = smoothstep(limiar_da_sombra - 0.04, limiar_da_sombra + 0.04, dot(NORMAL, LIGHT) * ATTENUATION);
	DIFFUSE_LIGHT += mix(tom_da_sombra, vec3(1.0), faixa) * LIGHT_COLOR / PI;
}
