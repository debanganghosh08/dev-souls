shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
// Ground mist over standing water (W-GATES, the Sallow): a few flat sheets of slow noise. Each sheet fades
// out toward the rim of its disc, where it meets anything solid (the depth buffer), and close to the eye,
// so walking through it never puts a hard-edged plane across the screen. No textures, no lights.
uniform vec3 colour : source_color = vec3(0.74, 0.76, 0.72);
uniform float density : hint_range(0.0, 1.0) = 0.3;
uniform float radius = 110.0;
uniform float drift = 0.012;
uniform float seed = 0.0;
// Circles (x, z, radius) the mist keeps out of: ground that stands up through it, with rooms dug beneath.
uniform vec3 dry[4];
uniform int dry_count = 0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 world_pos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz / 23.0 + seed;
	float t = TIME * drift;
	float n = noise(p + vec2(t, t * 0.6)) * 0.6 + noise(p * 2.7 - vec2(t * 1.4, 0.0) + 11.0) * 0.4;
	float banks = smoothstep(0.32, 0.78, n);
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float rim = 1.0 - smoothstep(radius * 0.7, radius, distance(world_pos.xz, centre.xz));
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float soft = clamp((VERTEX.z - behind.z) / 1.2, 0.0, 1.0);
	float near = smoothstep(2.5, 16.0, -VERTEX.z);
	float open = 1.0;
	for (int i = 0; i < dry_count; i++) {
		open *= smoothstep(dry[i].z, dry[i].z + 6.0, distance(world_pos.xz, dry[i].xy));
	}
	ALBEDO = colour;
	ALPHA = density * banks * rim * soft * near * open;
}
