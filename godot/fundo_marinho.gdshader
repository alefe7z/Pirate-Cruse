shader_type spatial;

varying vec3 ponto;

void vertex() {
	ponto = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float distancia = clamp(-ponto.y / 100.0, 0.0, 1.0);
	float areia = sin(ponto.x * 1.24 + 1.7 * sin(ponto.z * 0.41))
		* cos(ponto.z * 1.09 + 1.39 * sin(ponto.x * 0.28));
	float escarpa = sin(ponto.y * 1.15 + ponto.x * 0.068) * sin(ponto.z * 0.193 + ponto.x * 0.17);
	float terreno = clamp(0.55 + areia * 0.20 + escarpa * 0.24, 0.0, 1.0);
	vec3 raso = mix(vec3(0.30, 0.42, 0.38), vec3(0.63, 0.61, 0.44), terreno);
	vec3 profundo = mix(vec3(0.10, 0.19, 0.23), vec3(0.34, 0.41, 0.43), terreno);
	ALBEDO = mix(raso, profundo, smoothstep(0.15, 0.99, distancia));
	ROUGHNESS = 0.86;
	SPECULAR = 0.17;
}
