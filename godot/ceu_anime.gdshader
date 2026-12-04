shader_type sky;

uniform sampler2D panorama_nuvens : filter_linear_mipmap, repeat_enable;
uniform vec4 brilho_horizonte : source_color = vec4(0.77, 0.96, 0.99, 1.0);
uniform vec4 azul_horizonte : source_color = vec4(0.20, 0.79, 0.93, 1.0);
uniform vec4 azul_medio : source_color = vec4(0.065, 0.59, 0.835, 1.0);
uniform vec4 azul_zenite : source_color = vec4(0.055, 0.37, 0.70, 1.0);
uniform vec4 nuvem_sombra : source_color = vec4(0.39, 0.66, 0.82, 1.0);
uniform vec4 nuvem_meio_tom : source_color = vec4(0.68, 0.85, 0.93, 1.0);
uniform vec4 nuvem_clara : source_color = vec4(1.0, 0.985, 0.941, 1.0);
uniform float rotacao : hint_range(-0.5, 0.5) = 0.0;

// Ciclo de dia e noite (relogio.gd).
global uniform float noite;
global uniform float crepusculo;
global uniform vec3 direcao_do_sol;
global uniform vec3 direcao_da_lua;
global uniform float giro_das_estrelas;

uniform vec4 noite_horizonte : source_color = vec4(0.10, 0.16, 0.34, 1.0);
uniform vec4 noite_zenite : source_color = vec4(0.012, 0.025, 0.085, 1.0);
uniform vec4 crepusculo_quente : source_color = vec4(1.0, 0.52, 0.30, 1.0);
uniform vec4 crepusculo_rosa : source_color = vec4(0.86, 0.45, 0.58, 1.0);
uniform float brilho_das_estrelas : hint_range(0.0, 6.0) = 3.2;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Estrelas em células de uma grade 3D: tamanho, cor e cintilação variam.
vec3 estrelas(vec3 d, float escala, float limiar, float tempo) {
	vec3 p = d * escala;
	vec3 c = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash3(c);
	if (h < limiar) return vec3(0.0);
	vec3 pos = vec3(hash3(c + 1.7), hash3(c + 9.1), hash3(c + 4.3)) - 0.5;
	float dist = length(f - pos * 0.7);
	float raio = mix(0.06, 0.16, pow((h - limiar) / (1.0 - limiar), 3.0));
	float brilho = smoothstep(raio, 0.0, dist);
	float cintila = 0.65 + 0.35 * sin(tempo * (1.5 + h * 5.0) + h * 40.0);
	vec3 cor = mix(vec3(0.70, 0.80, 1.0), vec3(1.0, 0.88, 0.72), hash3(c + 2.2));
	return cor * brilho * cintila * (0.5 + 2.0 * (h - limiar) / (1.0 - limiar));
}

void sky() {
	float altura = max(0.0, EYEDIR.y);
	vec3 azul = mix(azul_horizonte.rgb, azul_medio.rgb, smoothstep(0.0, 0.46, altura));
	azul = mix(azul, azul_zenite.rgb, smoothstep(0.22, 0.95, altura));
	azul = mix(brilho_horizonte.rgb, azul, smoothstep(0.0, 0.15, pow(altura, 0.74)));

	// Céu da noite: azul profundo no zênite e faixa mais clara no horizonte.
	vec3 escuro = mix(noite_horizonte.rgb, noite_zenite.rgb, smoothstep(0.0, 0.55, pow(altura, 0.8)));
	vec3 ceu = mix(azul, escuro, noite);

	// Crepúsculo: laranja do lado do sol, rosa e lilás do outro lado.
	float lado_do_sol = dot(normalize(EYEDIR.xz + 1e-4), normalize(direcao_do_sol.xz + 1e-4)) * 0.5 + 0.5;
	float faixa_baixa = 1.0 - smoothstep(0.0, 0.42, altura);
	vec3 brasa = mix(crepusculo_rosa.rgb, crepusculo_quente.rgb, pow(lado_do_sol, 1.6));
	ceu = mix(ceu, brasa, crepusculo * faixa_baixa * mix(0.45, 0.95, lado_do_sol));

	// Estrelas e Via Láctea giram com a hora.
	float g = giro_das_estrelas;
	vec3 d = vec3(EYEDIR.x * cos(g) - EYEDIR.z * sin(g), EYEDIR.y, EYEDIR.x * sin(g) + EYEDIR.z * cos(g));
	float visivel = noite * smoothstep(0.0, 0.12, altura);
	vec3 brilho = estrelas(d, 90.0, 0.94, TIME) + estrelas(d, 210.0, 0.965, TIME) * 0.7 + estrelas(d, 420.0, 0.975, TIME) * 0.45;
	vec3 eixo_via = normalize(vec3(0.35, 0.55, -0.76));
	float faixa = exp(-pow(dot(d, eixo_via) / 0.17, 2.0));
	float poeira = ruido3(d * 6.0) * 0.6 + ruido3(d * 14.0) * 0.4;
	float veio_escuro = smoothstep(0.45, 0.7, ruido3(d * 9.0 + 3.0)) * exp(-pow(dot(d, eixo_via) / 0.05, 2.0));
	vec3 via = mix(vec3(0.30, 0.36, 0.62), vec3(0.72, 0.62, 0.78), poeira) * faixa * (0.25 + 0.75 * poeira) * (1.0 - veio_escuro * 0.8);
	ceu += (brilho * brilho_das_estrelas * (1.0 + faixa * 1.5) + via * 0.33) * visivel;

	// Sol: disco e brilho ao redor.
	float olhar_sol = dot(EYEDIR, normalize(direcao_do_sol));
	float disco_sol = smoothstep(0.99955, 0.9997, olhar_sol);
	float aura_sol = pow(max(olhar_sol, 0.0), 220.0) * 0.6 + pow(max(olhar_sol, 0.0), 12.0) * 0.18;
	vec3 cor_sol = mix(vec3(1.0, 0.55, 0.25), vec3(1.0, 0.95, 0.82), smoothstep(0.0, 0.3, direcao_do_sol.y));
	ceu += cor_sol * (disco_sol * 6.0 + aura_sol * (1.0 + crepusculo)) * smoothstep(-0.05, 0.02, EYEDIR.y);

	// Lua: disco com mares escuros, borda suave e halo azulado.
	vec3 lua = normalize(direcao_da_lua);
	float olhar_lua = dot(EYEDIR, lua);
	float tamanho_lua = 0.99935;
	float disco = smoothstep(tamanho_lua - 0.00008, tamanho_lua + 0.00008, olhar_lua);
	vec3 lado_a = normalize(cross(lua, vec3(0.0, 1.0, 0.0)));
	vec3 lado_b = cross(lado_a, lua);
	vec2 na_lua = vec2(dot(EYEDIR, lado_a), dot(EYEDIR, lado_b)) / sqrt(1.0 - tamanho_lua * tamanho_lua);
	float mares = ruido3(vec3(na_lua * 2.2, 1.0)) * 0.6 + ruido3(vec3(na_lua * 6.0, 4.0)) * 0.4;
	float relevo = 0.78 + 0.22 * smoothstep(0.35, 0.65, mares);
	float limbo = 1.0 - 0.35 * pow(clamp(length(na_lua), 0.0, 1.0), 3.0);
	vec3 cor_lua = vec3(1.0, 0.97, 0.88) * relevo * limbo;
	float halo = pow(max(olhar_lua, 0.0), 900.0) * 0.55 + pow(max(olhar_lua, 0.0), 60.0) * 0.16;
	float mostra_lua = smoothstep(-0.03, 0.03, EYEDIR.y) * clamp(noite * 1.3 + 0.15, 0.0, 1.0);
	ceu = mix(ceu, cor_lua * 2.4, disco * mostra_lua);
	ceu += vec3(0.55, 0.68, 1.0) * halo * mostra_lua * noite;

	// R stores opacity and G stores premultiplied light for clean filtered edges.
	float azimute = atan(EYEDIR.z, EYEDIR.x) / TAU + 0.5 + rotacao;
	float elevacao = asin(clamp(altura, 0.0, 1.0)) / (PI * 0.5);
	vec2 nuvens = texture(panorama_nuvens, vec2(fract(azimute), 1.0 - elevacao)).rg;
	float luz = nuvens.g / max(nuvens.r, 0.001);
	vec3 tinta = mix(nuvem_sombra.rgb, nuvem_meio_tom.rgb, smoothstep(0.14, 0.55, luz));
	tinta = mix(tinta, nuvem_clara.rgb, smoothstep(0.47, 0.88, luz));
	tinta = mix(tinta, brilho_horizonte.rgb, 0.26 * (1.0 - smoothstep(0.018, 0.20, altura)));
	// Nuvens à noite: corpo azul-acinzentado com borda prateada pela lua.
	vec3 tinta_noite = mix(vec3(0.05, 0.07, 0.14), vec3(0.20, 0.25, 0.40), smoothstep(0.2, 0.9, luz));
	tinta_noite += vec3(0.45, 0.52, 0.70) * pow(max(olhar_lua, 0.0), 8.0) * smoothstep(0.3, 0.9, luz) * 0.8;
	vec3 tinta_crep = mix(vec3(0.50, 0.30, 0.42), vec3(1.0, 0.66, 0.46), smoothstep(0.2, 0.85, luz) * (0.4 + 0.6 * lado_do_sol));
	tinta = mix(tinta, tinta_crep, crepusculo * 0.8);
	tinta = mix(tinta, tinta_noite, noite);
	COLOR = mix(ceu, tinta, nuvens.r * smoothstep(0.008, 0.052, altura));
}
