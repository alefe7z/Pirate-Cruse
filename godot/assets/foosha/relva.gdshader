shader_type spatial;
// Grama anime: pintura contínua com o terreno, base travada, ondas de vento
// coloridas e sombra azulada (mesma luz toon de solo_foosha.gdshader).
render_mode cull_disabled, specular_disabled;

uniform sampler2D ruido_vento : filter_linear_mipmap, repeat_enable;

group_uniforms Cores;
// Igual à cor média da textura de grama do terreno (grama.png).
uniform vec3 cor_base : source_color = vec3(0.23, 0.43, 0.09);
uniform vec3 cor_ponta : source_color = vec3(0.47, 0.72, 0.20);
uniform vec3 cor_rajada : source_color = vec3(0.76, 0.93, 0.36);
uniform vec3 tom_da_sombra : source_color = vec3(0.42, 0.48, 0.72);
uniform float variacao : hint_range(0.0, 1.0) = 0.35;

group_uniforms Vento;
uniform float vento : hint_range(0.0, 2.0) = 1.0;
uniform float velocidade : hint_range(0.0, 2.0) = 0.35;
uniform float forca : hint_range(0.0, 1.0) = 0.22;
uniform float escala : hint_range(0.005, 0.2) = 0.035;
uniform vec2 direcao = vec2(1.0, 0.4);

varying float altura;
varying float onda;
varying float tom;

void vertex() {
	// UV.y = 1 na base e 0 na ponta (o glTF inverte o V do Blender).
	altura = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 dir = normalize(direcao);
	onda = texture(ruido_vento, mundo.xz * escala + dir * TIME * velocidade).r;
	float tremor = sin(dot(mundo.xz, vec2(1.3, 0.92)) - TIME * 5.0) * 0.12;
	float curva = (onda - 0.35 + tremor * onda) * forca * vento * altura * altura;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(dir.x * curva, -abs(curva) * 0.25, dir.y * curva, 0.0)).xyz;
	// Normal para cima, igual ao chão: sem contraste duro entre folhas.
	NORMAL = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	// Variação suave por lâmina vinda da cor do vértice (claro/escuro do pasto).
	tom = dot(COLOR.rgb, vec3(0.3, 0.6, 0.1));
}

void fragment() {
	vec3 cor = mix(cor_base, cor_ponta, smoothstep(0.15, 0.95, altura));
	cor *= mix(1.0, clamp(tom / 0.42, 0.75, 1.25), variacao * altura);
	float faixa = smoothstep(0.58, 0.78, onda) * smoothstep(0.35, 1.0, altura);
	ALBEDO = mix(cor, cor_rajada, faixa * 0.65);
	ROUGHNESS = 1.0;
}

void light() {
	float faixa = smoothstep(-0.03, 0.03, dot(NORMAL, LIGHT) * ATTENUATION);
	DIFFUSE_LIGHT += mix(tom_da_sombra, vec3(1.0), faixa) * LIGHT_COLOR / PI * 0.95;
}
