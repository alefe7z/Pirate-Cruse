shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 agua_rasa : source_color = vec4(0.10, 0.80, 0.84, 1.0);
uniform vec4 agua_profunda : source_color = vec4(0.02, 0.46, 0.82, 1.0);
uniform vec4 verde_agua : source_color = vec4(0.30, 0.92, 0.78, 1.0);
uniform vec4 agua_abissal : source_color = vec4(0.03, 0.22, 0.58, 1.0);
uniform vec4 horizonte_mar : source_color = vec4(0.03, 0.24, 0.62, 1.0);
uniform vec4 reflexo_claro : source_color = vec4(0.62, 0.84, 0.96, 1.0);
uniform float contraste : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float brilho_da_rede : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float cristas_brancas : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float brilho_do_sol : hint_range(0.0, 3.0, 0.01) = 1.0;

// Profundidade real da cena: água rasa clara junto a objetos submersos e
// espuma de interseção (cais, estacas, rochas, praia, casco do navio).
uniform sampler2D textura_profundidade : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 cor_rasa : source_color = vec4(0.18, 0.90, 0.86, 1.0);
uniform float distancia_rasa : hint_range(0.1, 40.0) = 5.0;
uniform float espuma_borda : hint_range(0.0, 5.0) = 0.34;
uniform float espuma_corte : hint_range(0.0, 1.0) = 0.45;
uniform float linhas_distancia : hint_range(0.0, 10.0) = 2.8;
uniform float linhas_quantidade : hint_range(1.0, 8.0) = 3.0;
uniform float linhas_velocidade : hint_range(0.0, 5.0) = 1.1;
uniform float linhas_largura : hint_range(0.01, 0.5) = 0.16;
// Disco de sol toon (corte duro) refletido nas cristas.
uniform float disco_do_sol : hint_range(0.0, 0.05) = 0.006;
// Cáusticas celulares na água rasa e faíscas duras de micro-ondulação.
uniform vec4 cor_causticas : source_color = vec4(0.72, 1.0, 1.0, 1.0);
uniform float causticas : hint_range(0.0, 1.0) = 0.45;
uniform float escala_causticas : hint_range(0.05, 2.0) = 0.55;
uniform float limiar_faiscas : hint_range(0.9, 0.999) = 0.985;
uniform float intensidade_faiscas : hint_range(0.0, 3.0) = 1.4;
uniform vec4 espuma : source_color = vec4(0.94, 0.99, 1.0, 1.0);
uniform float intensidade_ondas : hint_range(0.0, 1.6, 0.01) = 1.0;
uniform float velocidade_ondas : hint_range(0.0, 2.0, 0.01) = 1.0;
// Navegação: o navio fica na origem e o mar desliza por baixo dele.
uniform vec2 origem_mar = vec2(0.0);
uniform float rumo_mar = 0.0;
uniform float rastro : hint_range(0.0, 1.0) = 0.0;

global uniform vec4 luz_do_dia;
global uniform float agitacao;
global uniform float tempo_do_mar;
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

// Distância à semente mais próxima (x) e à borda entre células (y).
vec2 celulas(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 r = o + vec2(amostra(base + o), amostra(base + o + 17.3)) - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return vec2(sqrt(d1), sqrt(d2) - sqrt(d1));
}

// Height and local slopes of each wave group, in metres.
vec3 onda(vec2 p, vec2 direcao, float amplitude, float fase) {
	float argumento = dot(p, direcao) + fase;
	return vec3(sin(argumento), cos(argumento) * direcao) * amplitude;
}

// Marulho: ondas longas e regulares. A mesma fórmula está em navegacao.gd
// (altura_do_marulho) para o navio subir e descer junto com elas.
vec3 marulho(vec2 p) {
	float a = agitacao;
	vec3 m1 = onda(p, vec2(0.082, 0.046), 0.42 * a, -0.86 * tempo_do_mar);
	vec3 m2 = onda(p, vec2(-0.051, 0.097), 0.24 * a, -0.73 * tempo_do_mar + 1.7);
	vec3 m3 = onda(p, vec2(0.140, -0.060), 0.13 * a, -1.12 * tempo_do_mar + 4.1);
	return m1 + m2 + m3;
}

vec3 corpo_das_ondas(vec2 p, float t) {
	float corrente = ruido(p * 0.061 + vec2(0.023, -0.028) * t);
	float cruzada = ruido(p.yx * 0.092 + vec2(11.7, 3.3) + vec2(-0.028, 0.019) * t);
	float grupo = mix(0.46, 1.13, ruido(p * 0.028 - vec2(0.035, 0.020) * t));
	vec3 longa = onda(p, vec2(0.37, 0.66), 0.22, corrente * 5.1 - 1.61 * t);
	vec3 lateral = onda(p, vec2(-0.83, 0.34), 0.135, cruzada * 6.5 - 1.94 * t);
	vec3 curta = onda(p, vec2(1.18, 0.25), 0.078, corrente * -5.7 + cruzada * 3.2 + 2.83 * t);
	vec3 miuda = onda(p, vec2(-0.41, -1.46), 0.050, cruzada * 6.4 - 3.19 * t);
	return (longa + lateral + curta + miuda) * grupo * intensidade_ondas * agitacao + marulho(p);
}

void vertex() {
	trecho = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	mundo = para_o_mundo(trecho);
	float suporte_da_malha = 1.0 - smoothstep(90.0, 220.0, length(trecho));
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
	float distancia = length(VERTEX);
	float longe = smoothstep(12.0, 240.0, distancia);
	float perto = 1.0 - smoothstep(10.0, 90.0, distancia);

	// Cores: turquesa perto, azul vivo no meio e azul profundo no horizonte,
	// com "mares" aleatórios de verde-água claro e de azul mais escuro.
	float manchas_grandes = ruido(mundo * 0.010) * 0.55 + ruido(mundo * 0.027 + 5.3) * 0.30 + ruido(mundo * 0.07 - 2.1) * 0.15;
	float baixio = smoothstep(0.56, 0.78, manchas_grandes);
	float fossa = 1.0 - smoothstep(0.22, 0.40, manchas_grandes);
	vec3 agua = mix(agua_rasa.rgb, agua_profunda.rgb, smoothstep(0.30, 0.62, manchas_grandes * 0.6 + longe * 0.55));
	agua = mix(agua, verde_agua.rgb, baixio * (1.0 - longe) * 0.75);
	agua = mix(agua, agua_abissal.rgb, fossa * 0.7);
	agua = mix(agua, horizonte_mar.rgb, smoothstep(0.25, 1.0, longe) * 0.9);

	// Contraste das ondas: cristas claras e vales mais escuros e frios.
	float altura_onda = ondulacao.x / (0.35 * intensidade_ondas + 0.01);
	agua *= 1.0 + clamp(altura_onda, -1.0, 1.0) * 0.20 * contraste;
	agua = mix(agua, agua * vec3(0.55, 0.66, 0.95), smoothstep(0.0, -0.9, altura_onda) * 0.45 * contraste);
	float tom = 1.0 + (micro - 0.5) * 0.08;
	agua = mix(agua * tom, reflexo_claro.rgb, horizonte_suave * 0.28 * (1.0 - longe * 0.6));

	// Rede de luz: linhas brancas finas que se deformam com a água.
	vec2 deriva = vec2(ruido(mundo * 0.17 + t * 0.12), ruido(mundo * 0.15 - t * 0.10 + 7.0)) * 3.4
		+ vec2(ruido(mundo * 0.6 + t * 0.3), ruido(mundo * 0.55 - t * 0.25 + 3.0)) * 0.9;
	vec2 rede_a = celulas(mundo * 0.36 + deriva + vec2(0.05, 0.03) * t);
	vec2 rede_b = celulas(mundo * 0.71 - deriva * 0.8 + vec2(-0.04, 0.06) * t);
	float rede = (1.0 - smoothstep(0.006, 0.045, rede_a.y)) * 0.8 + (1.0 - smoothstep(0.004, 0.03, rede_b.y)) * 0.3;
	float quebra = smoothstep(0.35, 0.75, ruido(mundo * 0.55 + vec2(t * 0.2, 0.0))) * smoothstep(0.30, 0.70, ruido(mundo * 0.08 + 3.0) + baixio * 0.35);
	rede *= detalhe_visivel * (1.0 - longe) * quebra;
	agua = mix(agua, espuma.rgb, clamp(rede, 0.0, 1.0) * 0.42 * brilho_da_rede);

	// Cristas brancas espalhadas, alongadas no sentido das ondas.
	vec2 risco_uv = vec2(mundo.x * 0.30 + mundo.y * 0.17, mundo.y * 1.6 - mundo.x * 0.35);
	float crista = smoothstep(mix(0.9, 0.2, clamp(agitacao - 0.6, 0.0, 1.0)), 0.95, altura_onda) * smoothstep(0.62, 0.86, ruido(risco_uv + vec2(t * 0.35, 0.0)));
	float carneirinhos = smoothstep(0.86, 0.96, ruido(risco_uv * 0.55 + vec2(-t * 0.2, 9.0))) * smoothstep(0.1, 0.6, longe);
	agua = mix(agua, espuma.rgb, clamp(crista * 0.85 + carneirinhos * 0.7, 0.0, 1.0) * cristas_brancas);

	// Caminho de sol: faixa de reflexo e cintilações que estouram em brilho.
	vec3 refletido = reflect(-vista, normal_agua);
	float alinhado = clamp(dot(refletido, sol), 0.0, 1.0);
	float caminho = pow(alinhado, 90.0) * 0.9 + pow(alinhado, 18.0) * 0.18;
	vec2 grade = mundo * 2.2;
	vec2 celula_brilho = floor(grade);
	vec2 ponto = vec2(amostra(celula_brilho + 3.1), amostra(celula_brilho + 8.7));
	float pisca = pow(0.5 + 0.5 * sin(t * (3.0 + amostra(celula_brilho) * 6.0) + amostra(celula_brilho + 1.3) * 40.0), 6.0);
	float raio_brilho = 0.10 + 0.25 * longe;
	float faisca = (1.0 - smoothstep(0.0, raio_brilho, length(fract(grade) - ponto))) * pisca;
	float onde_brilha = smoothstep(0.55, 0.95, alinhado) + step(0.992, amostra(celula_brilho + 5.5)) * 0.35;
	vec3 cor_do_sol = vec3(1.0, 0.97, 0.88);
	agua += cor_do_sol * (caminho * 0.9 + faisca * onde_brilha * 2.6) * brilho_do_sol * (1.0 - noite) * smoothstep(-0.05, 0.1, sol.y);

	float casco = length((trecho - vec2(-0.85, 0.0)) / vec2(10.65, 4.30));
	float variacao_do_casco = (ruido(trecho * 0.48 + vec2(0.29, -0.10) * t) - 0.5) * 0.085;
	float franja = 1.0 - smoothstep(0.012, 0.084, abs(casco - 1.0 + variacao_do_casco));
	float manchas = smoothstep(0.32, 0.77, ruido(mundo * 0.85 + vec2(0.39, -0.16) * t));
	vec2 reflexos_em_movimento = mundo * 0.31 + vec2(0.13, -0.12) * t;
	float mascara_de_luz = smoothstep(0.40, 0.76, ruido(reflexos_em_movimento));
	agua = mix(agua, espuma.rgb, smoothstep(0.21, 0.78, especular) * mascara_de_luz * detalhe_visivel * 0.25);
	// Rastro: espuma que se abre atrás da popa (+X) conforme a velocidade.
	float atras = trecho.x - 17.0;
	float abertura = 2.6 + max(atras, 0.0) * 0.16;
	float esteira = smoothstep(0.0, 3.0, atras) * (1.0 - smoothstep(25.0, 25.0 + 120.0 * rastro, atras));
	esteira *= 1.0 - smoothstep(abertura * 0.55, abertura, abs(trecho.y));
	float borbulha = smoothstep(0.38, 0.70, ruido(mundo * 1.3 + vec2(0.0, 0.5) * t));
	float laterais = 1.0 - smoothstep(0.0, 0.10, abs(casco - 1.0 + variacao_do_casco) - 0.05 - 0.25 * rastro);
	float espuma_rastro = clamp(esteira * borbulha + laterais * manchas * step(0.01, rastro), 0.0, 1.0) * rastro;
	// Profundidade linear do que está atrás da água (visão), em metros.
	float bruta = texture(textura_profundidade, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, bruta) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, bruta);
#endif
	vec4 atras_da_agua = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	atras_da_agua.xyz /= atras_da_agua.w;
	float coluna = FRONT_FACING ? max(-atras_da_agua.z - (-VERTEX.z), 0.0) : 1000.0;
	// Converte a distância ao longo do olhar em altura aproximada de água.
	coluna *= clamp(abs(vista.y), 0.15, 1.0);
	float raso = 1.0 - smoothstep(0.0, distancia_rasa, coluna);
	agua = mix(agua, cor_rasa.rgb, raso * 0.75);
	// Cáusticas: duas redes celulares cruzadas, só onde dá para ver o fundo.
	vec2 c1 = celulas(mundo * escala_causticas + vec2(t * 0.05, t * 0.036));
	vec2 c2 = celulas(mundo * escala_causticas * 1.35 - vec2(t * 0.04, -t * 0.056) + c1 * 0.3);
	float rede_c = step(0.86, 1.0 - min(c1.y - c1.x, c2.y - c2.x) * 3.2);
	agua = mix(agua, cor_causticas.rgb, rede_c * raso * causticas * (1.0 - noite * 0.7));

	// Espuma sólida recortada por ruído + linhas paralelas que pulsam.
	float ruido_borda = ruido(mundo * 0.9 + vec2(t * 0.25, -t * 0.18));
	float limite = espuma_borda * (1.0 - espuma_corte + espuma_corte * ruido_borda) * (0.7 + 0.3 * agitacao);
	float espuma_contato = 1.0 - smoothstep(limite * 0.85, limite, coluna);
	float faixa = clamp(coluna / max(linhas_distancia, 0.001), 0.0, 1.0);
	float pulso = fract(faixa * linhas_quantidade - t * linhas_velocidade * 0.25);
	float linhas = step(1.0 - linhas_largura, pulso) * (1.0 - faixa) * step(limite, coluna);
	linhas *= step(0.4, ruido(mundo * 0.5 - t * 0.1) + 0.2);
	float espuma_total = max(espuma_contato, linhas * 0.9);

	// Disco de sol: reflexo toon com borda dura nas faces voltadas para a luz.
	float disco = step(1.0 - disco_do_sol, alinhado) * smoothstep(0.0, 0.4, altura_onda + 0.3);
	agua += cor_do_sol * disco * 1.6 * brilho_do_sol * (1.0 - noite) * smoothstep(-0.05, 0.1, sol.y);

	// Faíscas: normal perturbada por micro-ondulação, reflexo com corte duro.
	vec2 micro_f = vec2(ruido(mundo * 2.3 + vec2(t * 0.9, 0.0)), ruido(mundo * 2.3 - vec2(0.0, t * 0.9))) - 0.5;
	vec3 n_micro = normalize(vec3(micro_f.x * 0.5, 1.0, micro_f.y * 0.5));
	float pico = max(dot(reflect(-vista, n_micro), sol), 0.0);
	float faisca_dura = step(limiar_faiscas, pico) * (1.0 - espuma_total);
	agua += cor_do_sol * faisca_dura * intensidade_faiscas * brilho_do_sol * (1.0 - noite) * smoothstep(-0.05, 0.1, sol.y);

	ALBEDO = mix(agua, espuma.rgb, clamp(max(franja * manchas * 0.52 + espuma_rastro * 0.8, espuma_total), 0.0, 0.95));
	ALBEDO *= luz_do_dia.rgb;
	// Caminho de luar: brilho prateado que cintila na direção da lua.
	vec3 lua = normalize(direcao_da_lua);
	float luar = pow(clamp(dot(reflect(-vista, normal_agua), lua), 0.0, 1.0), 60.0);
	float faiscas = smoothstep(0.55, 0.9, ruido(mundo * 2.3 + vec2(0.4, -0.3) * t));
	ALBEDO += vec3(0.80, 0.88, 1.0) * luar * (0.35 + 1.4 * faiscas) * noite * step(0.0, lua.y);
	ALPHA = FRONT_FACING ? clamp(mix(0.93, 0.995, prof) - raso * 0.18 + espuma_total, 0.0, 1.0) : 0.57;
}
