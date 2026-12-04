// Cel shading: hard light bands, cool tinted shadows, rim light and a toon specular spot.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform bool use_texture = false;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 shade_color : source_color = vec4(0.42, 0.45, 0.68, 1.0);
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.0;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.03;
uniform float mid_band : hint_range(0.0, 0.5) = 0.12;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.35;
uniform float rim_threshold : hint_range(0.0, 1.0) = 0.62;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.25;
uniform float glossiness = 24.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_color;

void vertex() {
	v_color = use_vertex_color ? COLOR.rgb : vec3(1.0);
}

void fragment() {
	ALBEDO = albedo.rgb * v_color;
	if (use_texture) {
		ALBEDO *= texture(albedo_texture, UV).rgb;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = flash_color.rgb * flash;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float shadow = smoothstep(0.35, 0.65, ATTENUATION);
	float lit = smoothstep(shade_threshold, shade_threshold + shade_softness, ndl) * shadow;
	float bright = smoothstep(0.55, 0.55 + shade_softness, ndl) * shadow;
	vec3 band = mix(shade_color.rgb, vec3(1.0), lit) + vec3(mid_band) * bright;
	DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;

	vec3 h = normalize(LIGHT + VIEW);
	float spec = pow(max(dot(NORMAL, h), 0.0), glossiness);
	spec = smoothstep(0.5, 0.52, spec) * specular_amount * lit;
	float rim = 1.0 - max(dot(VIEW, NORMAL), 0.0);
	rim = smoothstep(rim_threshold - 0.01, rim_threshold + 0.01, rim * pow(max(ndl, 0.0), 0.3)) * rim_amount;
	SPECULAR_LIGHT += (spec + rim) * LIGHT_COLOR / PI * ALBEDO;
}
