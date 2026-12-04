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

void sky() {
	float altura = max(0.0, EYEDIR.y);
	vec3 azul = mix(azul_horizonte.rgb, azul_medio.rgb, smoothstep(0.0, 0.46, altura));
	azul = mix(azul, azul_zenite.rgb, smoothstep(0.22, 0.95, altura));
	azul = mix(brilho_horizonte.rgb, azul, smoothstep(0.0, 0.15, pow(altura, 0.74)));

	// R stores opacity and G stores premultiplied light for clean filtered edges.
	float azimute = atan(EYEDIR.z, EYEDIR.x) / TAU + 0.5 + rotacao;
	float elevacao = asin(clamp(altura, 0.0, 1.0)) / (PI * 0.5);
	vec2 nuvens = texture(panorama_nuvens, vec2(fract(azimute), 1.0 - elevacao)).rg;
	float luz = nuvens.g / max(nuvens.r, 0.001);
	vec3 tinta = mix(nuvem_sombra.rgb, nuvem_meio_tom.rgb, smoothstep(0.14, 0.55, luz));
	tinta = mix(tinta, nuvem_clara.rgb, smoothstep(0.47, 0.88, luz));
	tinta = mix(tinta, brilho_horizonte.rgb, 0.26 * (1.0 - smoothstep(0.018, 0.20, altura)));
	COLOR = mix(azul, tinta, nuvens.r * smoothstep(0.008, 0.052, altura));
}
