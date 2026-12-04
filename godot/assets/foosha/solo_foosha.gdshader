shader_type spatial;
render_mode cull_disabled;

// Pintura de Foosha Village.
// A vila chega do Blender só com cores por vértice. Este shader reconhece
// cada tipo de superfície pela cor (relva, terra/areia, madeira, pedra) e
// acrescenta detalhe procedural em coordenadas do mundo, com luz em faixas
// no mesmo estilo anime do navio.

uniform bool e_terreno = false;
uniform float detalhe : hint_range(0.0, 1.5, 0.01) = 1.0;
uniform float faixas_de_luz : hint_range(2.0, 6.0, 1.0) = 3.0;
uniform vec4 sombra_fria : source_color = vec4(0.50, 0.58, 0.78, 1.0);

varying vec3 superficie;
varying vec3 normal_mundo;

float amostra(vec2 p) {
	vec3 a = fract(p.xyx * 0.1031);
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

vec2 amostra2(vec2 p) {
	return vec2(amostra(p), amostra(p + vec2(17.1, 31.7)));
}

float ruido(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	vec2 peso = f * f * (3.0 - 2.0 * f);
	return mix(mix(amostra(base), amostra(base + vec2(1.0, 0.0)), peso.x),
		mix(amostra(base + vec2(0.0, 1.0)), amostra(base + vec2(1.0)), peso.x), peso.y);
}

float fbm(vec2 p) {
	return ruido(p) * 0.52 + ruido(p * 2.03 + 3.1) * 0.29 + ruido(p * 4.11 - 7.4) * 0.19;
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
			vec2 r = o + amostra2(base + o) * 0.85 - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return vec2(sqrt(d1), sqrt(d2) - sqrt(d1));
}

vec3 hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

void vertex() {
	superficie = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Projeção pelo eixo dominante da normal: o padrão não estica nas paredes.
vec2 plano(vec3 p, vec3 n, out float topo) {
	vec3 a = abs(n);
	topo = step(max(a.x, a.z), a.y);
	if (a.y >= max(a.x, a.z)) return p.xz;
	if (a.x >= a.z) return vec2(p.z, p.y);
	return vec2(p.x, p.y);
}

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 c = hsv(base);
	float topo;
	vec2 uv = plano(superficie, normal_mundo, topo);
	float largo = fbm(superficie.xz * 0.11);
	float fino = ruido(uv * 31.0);
	vec3 cor = base * mix(0.86, 1.05, ruido(uv * 2.0) * 0.6 + fino * 0.4);

	// Pesos de cada material a partir da cor do vértice.
	float relva = smoothstep(0.14, 0.19, c.x) * (1.0 - smoothstep(0.42, 0.48, c.x)) * smoothstep(0.22, 0.34, c.y);
	float quente = smoothstep(0.02, 0.05, c.x) * (1.0 - smoothstep(0.13, 0.16, c.x)) * smoothstep(0.22, 0.32, c.y);
	float madeira = (e_terreno ? 0.0 : 1.0) * quente * (1.0 - smoothstep(0.58, 0.66, c.z)) * (1.0 - topo * step(0.5, relva));
	float terra = e_terreno ? quente * (1.0 - relva) : quente * smoothstep(0.56, 0.66, c.z) * topo;
	float pedra = (1.0 - smoothstep(0.20, 0.30, c.y)) * smoothstep(0.38, 0.50, c.z) * (1.0 - smoothstep(0.92, 0.97, c.z));

	// Relva: tufos, manchas de sol e pontinhos de flores silvestres.
	if (relva > 0.01) {
		vec2 tufo = celulas(superficie.xz * 3.2);
		float lamina = ruido(vec2(superficie.x * 9.0 + superficie.z * 2.0, superficie.z * 26.0));
		vec3 escura = base * vec3(0.66, 0.78, 0.70);
		vec3 clara = base * vec3(1.13, 1.10, 0.86);
		vec3 g = mix(escura, base, smoothstep(0.15, 0.65, tufo.x + lamina * 0.35));
		g = mix(g, clara, smoothstep(0.55, 0.80, largo) * 0.75);
		vec2 flor = celulas(superficie.xz * 1.7 + 11.0);
		float ponto = (1.0 - smoothstep(0.035, 0.06, flor.x)) * step(0.82, amostra(floor(superficie.xz * 1.7 + 11.0)));
		g = mix(g, mix(vec3(1.0, 0.93, 0.62), vec3(0.98, 0.96, 0.90), step(0.5, fino)), ponto * topo);
		cor = mix(cor, g, relva * detalhe);
	}

	// Terra e areia: seixos, sulcos de rodas e variação de umidade.
	if (terra > 0.01) {
		vec2 seixo = celulas(uv * 5.5);
		float tom = amostra(floor(uv * 5.5));
		float pedrinha = (1.0 - smoothstep(0.08, 0.16, seixo.x)) * step(0.55, tom);
		vec3 t = base * mix(0.88, 1.06, fbm(uv * 1.4));
		t = mix(t, base * mix(0.72, 1.18, tom), pedrinha * 0.55);
		float sulco = ruido(vec2(uv.x * 0.6, uv.y * 14.0));
		t *= 1.0 - smoothstep(0.66, 0.92, sulco) * 0.06;
		t = mix(t, t * vec3(0.84, 0.80, 0.78), smoothstep(0.60, 0.85, largo) * 0.6);
		cor = mix(cor, t, terra * detalhe);
	}

	// Madeira: veios ondulados, tábuas, nós e bordas mais claras.
	if (madeira > 0.01) {
		vec2 w = topo > 0.5 ? superficie.zx : vec2(uv.x, uv.y);
		float tabua = floor(w.x / 0.21);
		float sorteio = amostra(vec2(tabua, 3.7));
		float onda = fbm(vec2(w.x * 3.0, w.y * 0.35 + sorteio * 9.0)) * 2.6;
		float veio = abs(sin((w.x * 23.0 + onda * 3.4 + sorteio * 6.0)));
		vec3 m = base * mix(0.80, 1.08, sorteio);
		m *= mix(0.80, 1.0, smoothstep(0.0, 0.6, veio));
		vec2 no = celulas(vec2(w.x * 3.0, w.y * 0.9) + sorteio * 5.0);
		m *= 1.0 - (1.0 - smoothstep(0.06, 0.16, no.x)) * step(0.72, amostra(floor(vec2(w.x * 3.0, w.y * 0.9) + sorteio * 5.0))) * 0.38;
		float junta = smoothstep(0.0, 0.012, fract(w.x / 0.21) * 0.21) * smoothstep(0.0, 0.012, (1.0 - fract(w.x / 0.21)) * 0.21);
		m *= mix(0.62, 1.0, mix(1.0, junta, topo));
		m *= 1.0 + ruido(w * vec2(40.0, 3.0)) * 0.06;
		cor = mix(cor, m, madeira * detalhe);
	}

	// Pedra: blocos irregulares com argamassa e musgo nas juntas baixas.
	if (pedra > 0.01) {
		vec2 bloco = celulas(uv * vec2(1.6, 2.6));
		float sorteio = amostra(floor(uv * vec2(1.6, 2.6)));
		vec3 s = base * mix(0.82, 1.10, sorteio) * mix(0.92, 1.04, fbm(uv * 6.0));
		float argamassa = 1.0 - smoothstep(0.03, 0.09, bloco.y);
		s = mix(s, base * vec3(1.12, 1.08, 1.0), argamassa * 0.8);
		float musgo = argamassa * smoothstep(0.55, 0.8, fbm(uv * 3.0)) * (1.0 - smoothstep(0.4, 2.0, superficie.y));
		s = mix(s, vec3(0.36, 0.52, 0.27), musgo * 0.6);
		cor = mix(cor, s, pedra * detalhe);
	}

	ALBEDO = cor;
	ROUGHNESS = mix(0.95, 0.82, madeira);
	SPECULAR = 0.12;
	RIM = 0.18;
	RIM_TINT = 0.6;
}

// Luz em faixas: poucas transições nítidas, como na pintura do navio.
void light() {
	float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float faixa = floor(n * faixas_de_luz + 0.35) / faixas_de_luz;
	faixa = clamp(mix(faixa, n, 0.18), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(sombra_fria.rgb * 0.18, vec3(1.0), faixa) * faixa / PI;
}
