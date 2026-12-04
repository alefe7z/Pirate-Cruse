shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D textura : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 cor_base : source_color = vec4(1.0);
uniform vec4 tinta : source_color = vec4(0.097, 0.13, 0.19, 1.0);
uniform vec4 cor_emitida : source_color = vec4(0.0);
uniform float brilho_emitido = 0.0;
uniform bool usa_cor_dos_vertices = false;
uniform bool contornar = false;
uniform vec3 direcao_do_sol = vec3(-0.446, 0.743, 0.498);
global uniform vec3 direcao_da_luz;
global uniform vec4 luz_do_dia;
global uniform float noite;

void fragment() {
	vec3 fator = usa_cor_dos_vertices ? COLOR.rgb : vec3(1.0);
	vec3 pigmento = texture(textura, UV).rgb * cor_base.rgb * fator;
	vec3 sol = normalize((VIEW_MATRIX * vec4(normalize(direcao_da_luz), 0.0)).xyz);
	float incidencia = dot(NORMAL, sol);
	float borda_da_faixa = clamp(fwidth(incidencia) * 0.45, 0.009, 0.040);
	float meia_luz = smoothstep(0.21 - borda_da_faixa, 0.21 + borda_da_faixa, incidencia);
	float luz = smoothstep(0.59 - borda_da_faixa, 0.59 + borda_da_faixa, incidencia);
	vec3 faixa = mix(vec3(0.54, 0.60, 0.76), vec3(0.81, 0.84, 0.94), meia_luz);
	faixa = mix(faixa, vec3(1.03, 1.00, 0.94), luz);
	float borda = contornar ? 1.0 - smoothstep(0.045, 0.094, abs(dot(NORMAL, VIEW))) : 0.0;
	vec3 pintura = pigmento * faixa * luz_do_dia.rgb + cor_emitida.rgb * min(brilho_emitido * 0.13, 0.39) * (1.0 + noite * 3.0);
	ALBEDO = mix(pintura, tinta.rgb * luz_do_dia.rgb, borda * 0.82);
}
