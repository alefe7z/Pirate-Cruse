shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float vento : hint_range(0, 2) = 1.0;
varying float altura;

void vertex() {
	altura = 1.0 - UV.y;
	vec2 local = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float rajada = sin(dot(local, vec2(0.67, -0.39)) + TIME * 4.32);
	float tremor = sin(dot(local, vec2(1.3, 0.92)) - TIME * 6.8);
	float flexao = (0.048 + rajada * 0.065 + tremor * 0.013) * altura * altura * vento;
	VERTEX.xz += vec2(1.0, 0.34) * flexao;
}

void fragment() {
	float nervura = 1.0 - smoothstep(0.0, 0.13, abs(UV.x - 0.5));
	ALBEDO = COLOR.rgb * (0.91 + nervura * 0.13);
	ROUGHNESS = 0.85;
	BACKLIGHT = COLOR.rgb * altura * 0.24;
}
