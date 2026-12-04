shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 agua_rasa : source_color = vec4(0.14, 0.62, 0.67, 1.0);
uniform vec4 agua_profunda : source_color = vec4(0.065, 0.29, 0.51, 1.0);
uniform vec4 reflexo_claro : source_color = vec4(0.53, 0.74, 0.88, 1.0);
uniform vec4 espuma : source_color = vec4(0.85, 0.95, 0.97, 1.0);
uniform float intensidade_ondas : hint_range(0.0, 1.6, 0.01) = 1.0;
uniform float velocidade_ondas : hint_range(0.0, 2.0, 0.01) = 1.0;
// Navegação: o navio fica na origem e o mar desliza por baixo dele.
uniform vec2 origem_mar = vec2(0.0);
uniform float rumo_mar = 0.0;
uniform float rastro : hint_range(0.0, 1.0) = 0.0;

global uniform vec4 luz_do_dia;
global uniform float noite;
global uniform vec3 direcao_da_luz;
global uniform vec3 direcao_da_lua;

varying vec2 trecho;
varying vec2 mundo;

vec2 para_o_mundo(vec2 local) {
	float c = cos(rumo_mar);
	float s = sin(rumo_mar);
	return vec2(local.x * c + local.y * s, -local.x * s + local.y * c) + origem_mar;
}

float amostra(vec2 celula) {
	vec3 p = fract(celula.xyx * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float ruido(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	vec2 s = f * f * (3.0 - 2.0 * f);
	float a = mix(amostra(c), amostra(c + vec2(1.0, 0.0)), s.x);
	float b = mix(amostra(c + vec2(0.0, 1.0)), amostra(c + vec2(1.0)), s.x);
	return mix(a, b, s.y);
}

// Height and local slopes of each wave group, in metres.
vec3 onda(vec2 p, vec2 direcao, float amplitude, float fase) {
	float argumento = dot(p, direcao) + fase;
	return vec3(sin(argumento), cos(argumento) * direcao) * amplitude;
}

vec3 corpo_das_ondas(vec2 p, float t) {
	float corrente = ruido(p * 0.061 + vec2(0.023, -0.028) * t);
	float cruzada = ruido(p.yx * 0.092 + vec2(11.7, 3.3) + vec2(-0.028, 0.019) * t);
	float grupo = mix(0.46, 1.13, ruido(p * 0.028 - vec2(0.035, 0.020) * t));
	vec3 longa = onda(p, vec2(0.37, 0.66), 0.22, corrente * 5.1 - 1.61 * t);
	vec3 lateral = onda(p, vec2(-0.83, 0.34), 0.135, cruzada * 6.5 - 1.94 * t);
	vec3 curta = onda(p, vec2(1.18, 0.25), 0.078, corrente * -5.7 + cruzada * 3.2 + 2.83 * t);
	vec3 miuda = onda(p, vec2(-0.41, -1.46), 0.050, cruzada * 6.4 - 3.19 * t);
	return (longa + lateral + curta + miuda) * grupo * intensidade_ondas;
}

void vertex() {
	trecho = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	mundo = para_o_mundo(trecho);
	float suporte_da_malha = 1.0 - smoothstep(65.0, 125.0, length(trecho));
	VERTEX.y += corpo_das_ondas(mundo, TIME * velocidade_ondas).x * suporte_da_malha;
}

void fragment() {
	float t = TIME * velocidade_ondas;
	vec3 ondulacao = corpo_das_ondas(mundo, t);
	vec2 distancia_em_tela = max(abs(dFdx(mundo)), abs(dFdy(mundo)));
	float detalhe_visivel = 1.0 - smoothstep(0.70, 4.0, length(distancia_em_tela));
	float micro = ruido(mundo * 0.72 + vec2(-0.18, 0.19) * t);
	vec2 ripa = vec2(sin(mundo.x * 1.95 + mundo.y * 2.34 + micro * 6.3 - t * 4.7),
		cos(mundo.x * 3.06 - mundo.y * 1.48 + micro * 5.1 + t * 3.8));
	vec2 inclinacao = ondulacao.yz + ripa * (0.031 * detalhe_visivel);
	vec3 normal_agua = normalize(vec3(-inclinacao.x, 1.0, -inclinacao.y));

	vec3 vista = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float horizonte = pow(1.0 - clamp(abs(dot(normal_agua, vista)), 0.0, 1.0), 3.65);
	vec3 sol = normalize(direcao_da_luz);
	float especular = pow(clamp(dot(normal_agua, normalize(sol + vista)), 0.0, 1.0), 19.0);
	float horizonte_suave = smoothstep(0.10, 0.92, horizonte);
	float prof = smoothstep(-97.0, 112.0, mundo.x + 0.22 * mundo.y);
	vec3 agua = mix(agua_rasa.rgb, agua_profunda.rgb, prof);
	float tom = 1.0 + ondulacao.x * 0.37 + (micro - 0.5) * 0.063;
	agua = mix(agua * tom, reflexo_claro.rgb, horizonte_suave * 0.64);


	float casco = length((trecho - vec2(-0.85, 0.0)) / vec2(10.65, 4.30));
	float variacao_do_casco = (ruido(trecho * 0.48 + vec2(0.29, -0.10) * t) - 0.5) * 0.085;
	float franja = 1.0 - smoothstep(0.012, 0.084, abs(casco - 1.0 + variacao_do_casco));
	float manchas = smoothstep(0.32, 0.77, ruido(mundo * 0.85 + vec2(0.39, -0.16) * t));
	vec2 reflexos_em_movimento = mundo * 0.31 + vec2(0.13, -0.12) * t;
	float mascara_de_luz = smoothstep(0.40, 0.76, ruido(reflexos_em_movimento));
	agua = mix(agua, espuma.rgb, smoothstep(0.21, 0.78, especular) * mascara_de_luz * detalhe_visivel * 0.47);
	// Rastro: espuma que se abre atrás da popa (+X) conforme a velocidade.
	float atras = trecho.x - 17.0;
	float abertura = 2.6 + max(atras, 0.0) * 0.16;
	float esteira = smoothstep(0.0, 3.0, atras) * (1.0 - smoothstep(25.0, 25.0 + 120.0 * rastro, atras));
	esteira *= 1.0 - smoothstep(abertura * 0.55, abertura, abs(trecho.y));
	float borbulha = smoothstep(0.38, 0.70, ruido(mundo * 1.3 + vec2(0.0, 0.5) * t));
	float laterais = 1.0 - smoothstep(0.0, 0.10, abs(casco - 1.0 + variacao_do_casco) - 0.05 - 0.25 * rastro);
	float espuma_rastro = clamp(esteira * borbulha + laterais * manchas * step(0.01, rastro), 0.0, 1.0) * rastro;
	ALBEDO = mix(agua, espuma.rgb, clamp(franja * manchas * 0.52 + espuma_rastro * 0.8, 0.0, 0.9));
	ALBEDO *= luz_do_dia.rgb;
	// Caminho de luar: brilho prateado que cintila na direção da lua.
	vec3 lua = normalize(direcao_da_lua);
	float luar = pow(clamp(dot(reflect(-vista, normal_agua), lua), 0.0, 1.0), 60.0);
	float faiscas = smoothstep(0.55, 0.9, ruido(mundo * 2.3 + vec2(0.4, -0.3) * t));
	ALBEDO += vec3(0.80, 0.88, 1.0) * luar * (0.35 + 1.4 * faiscas) * noite * step(0.0, lua.y);
	ALPHA = FRONT_FACING ? mix(0.93, 0.995, prof) : 0.57;
}
