// Stylized ocean: gerstner-ish waves, depth bands from the terrain heightmap and shoreline foam.
shader_type spatial;
render_mode cull_disabled, depth_draw_always, specular_disabled;

uniform vec4 shallow_color : source_color = vec4(0.25, 0.85, 0.85, 1.0);
uniform vec4 mid_color : source_color = vec4(0.10, 0.55, 0.78, 1.0);
uniform vec4 deep_color : source_color = vec4(0.05, 0.24, 0.52, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float world_size = 900.0;
uniform float height_scale = 100.0;
uniform float height_offset = -40.0;
uniform float wave_height = 0.35;

varying vec3 world_pos;

float waves(vec2 p, float t) {
	float h = sin(p.x * 0.08 + t * 1.1) * 0.5 + sin(p.y * 0.06 - t * 0.9) * 0.5;
	h += sin((p.x + p.y) * 0.15 + t * 1.7) * 0.25;
	return h * wave_height;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	VERTEX.y += waves(world_pos.xz, t);
	float e = 0.5;
	float hx = waves(world_pos.xz + vec2(e, 0.0), t) - waves(world_pos.xz - vec2(e, 0.0), t);
	float hz = waves(world_pos.xz + vec2(0.0, e), t) - waves(world_pos.xz - vec2(0.0, e), t);
	NORMAL = normalize(vec3(-hx, 2.0 * e, -hz));
}

void fragment() {
	vec2 uv = world_pos.xz / world_size + 0.5;
	float ground = texture(height_map, uv).r * height_scale + height_offset;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) { ground = -40.0; }
	float depth = max(0.0 - ground, 0.0);
	vec3 col = deep_color.rgb;
	col = mix(col, mid_color.rgb, step(depth, 12.0));
	col = mix(col, shallow_color.rgb, step(depth, 3.5));
	float n = noise(world_pos.xz * 0.35 + vec2(TIME * 0.4, TIME * 0.25));
	float foam_line = 0.9 + sin(TIME * 2.0 + depth * 4.0) * 0.35;
	float foam = step(depth + n * 0.6, foam_line);
	float caps = step(0.83, noise(world_pos.xz * 0.12 + TIME * 0.15)) * step(0.82, noise(world_pos.xz * 0.5 - TIME * 0.3));
	col = mix(col, foam_color.rgb, max(foam, caps * 0.8));
	ALBEDO = col;
	ROUGHNESS = 0.2;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALPHA = mix(0.82, 0.97, fres) ;
	ALPHA = max(ALPHA, foam);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += mix(0.6, 1.0, step(0.0, ndl)) * LIGHT_COLOR / PI * ATTENUATION;
	vec3 h = normalize(LIGHT + VIEW);
	float s = step(0.985, dot(NORMAL, h));
	SPECULAR_LIGHT += s * LIGHT_COLOR * 0.6;
}
