shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// The face of a waygate (W-GATES): a slow, dark film that turns in on itself, with a pale light moving
// under it. `awake` 0 is a dead gate (a faint grey skin you can see through), 1 a woken one. One quad,
// two noise fetches' worth of arithmetic, no textures.
uniform float awake : hint_range(0.0, 1.0) = 0.0;
uniform vec3 deep : source_color = vec3(0.012, 0.016, 0.03);
uniform vec3 glow : source_color = vec3(0.55, 0.68, 0.95);
uniform float energy = 1.5;
uniform float speed = 0.11;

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

float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.1 + 7.0) * 0.3 + noise(p * 4.3 + 19.0) * 0.15;
}

void fragment() {
	vec2 uv = UV * vec2(2.4, 3.8);
	float t = TIME * speed;
	// Domain warping: the film folds through itself instead of sliding past.
	vec2 warp = vec2(fbm(uv * 0.9 + vec2(t, -t * 0.7)), fbm(uv * 0.9 + vec2(-t * 0.6, t) + 5.2));
	float veil = fbm(uv * 1.3 + warp * 2.2 + vec2(0.0, t * 0.8));
	float threads = smoothstep(0.8, 0.985, 1.0 - abs(veil * 2.0 - 1.0));
	// The opening is an arch: fade to nothing toward the sides and the head so the quad has no edge.
	vec2 c = UV * 2.0 - 1.0;
	float edge = smoothstep(1.0, 0.72, abs(c.x)) * smoothstep(1.0, 0.8, abs(c.y));
	float rim = smoothstep(0.35, 1.0, max(abs(c.x), abs(c.y) * 0.9));
	float shimmer = threads * (0.4 + 0.6 * veil) + 0.05 * veil + rim * 0.14 * (0.6 + 0.4 * sin(TIME * 0.9 + veil * 9.0));
	vec3 lit = deep + glow * energy * shimmer;
	vec3 dead = vec3(0.05, 0.05, 0.055) * (0.6 + 0.4 * veil);
	ALBEDO = mix(dead, lit, awake);
	ALPHA = edge * mix(0.3, 0.93 + 0.07 * threads, awake);
}
