shader_type sky;

uniform vec4 horizonte : source_color = vec4(0.62, 0.84, 0.97, 1.0);
uniform vec4 zenite : source_color = vec4(0.17, 0.49, 0.86, 1.0);
uniform vec4 nuvem_clara : source_color = vec4(0.98, 0.99, 1.0, 1.0);
uniform vec4 nuvem_sombra : source_color = vec4(0.78, 0.88, 0.96, 1.0);

float amostra(vec2 c) {
	vec3 p = fract(c.xyx * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float ruido(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	vec2 s = f * f * (3.0 - 2.0 * f);
	return mix(mix(amostra(c), amostra(c + vec2(1.0, 0.0)), s.x),
		mix(amostra(c + vec2(0.0, 1.0)), amostra(c + vec2(1.0)), s.x), s.y);
}

void sky() {
	float altitude = max(0.0, EYEDIR.y);
	vec3 ceu = mix(horizonte.rgb, zenite.rgb, smoothstep(0.0, 0.85, pow(altitude, 0.56)));
	vec2 projecao = EYEDIR.xz * 5.4 / max(0.20, altitude + 0.20);
	float forma = ruido(projecao) * 0.68 + ruido(projecao * 1.9 + 7.2) * 0.23
		+ ruido(projecao * 3.6 - 12.1) * 0.09;
	float mascara = smoothstep(0.51, 0.565, forma);
	vec3 nuvem = mix(nuvem_sombra.rgb, nuvem_clara.rgb, smoothstep(0.58, 0.65, forma));
	COLOR = mix(ceu, nuvem, mascara * smoothstep(0.017, 0.08, altitude));
}
