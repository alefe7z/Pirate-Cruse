// Wind-swayed grass tufts drawn with MultiMesh. Vertex color alpha = blade height factor.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(0.18, 0.48, 0.22, 1.0);
uniform vec4 tip_color : source_color = vec4(0.55, 0.85, 0.35, 1.0);
uniform float wind_strength = 0.25;

varying float tip;

void vertex() {
	tip = COLOR.a;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(TIME * 1.8 + wp.x * 0.25 + wp.z * 0.18) + sin(TIME * 3.1 + wp.x * 0.6) * 0.3;
	VERTEX.x += w * wind_strength * tip;
	VERTEX.z += w * wind_strength * 0.5 * tip;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = mix(base_color.rgb, tip_color.rgb, tip);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float lit = smoothstep(0.35, 0.65, ATTENUATION);
	DIFFUSE_LIGHT += mix(vec3(0.55, 0.6, 0.8), vec3(1.0), lit) * LIGHT_COLOR / PI;
}
