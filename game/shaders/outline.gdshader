// Inverted-hull ink outline, used as next_pass of the toon material.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.07, 0.05, 0.10, 1.0);
uniform float width = 0.018;

void vertex() {
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * width * clamp(dist * 0.12, 1.0, 4.0);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
