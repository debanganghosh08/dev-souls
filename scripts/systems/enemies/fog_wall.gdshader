shader_type spatial;
// The fog that shuts a boss's arena (W-WEATHER). Three sheets a hand apart (FogWall builds them into one
// mesh, vertex colour r = which sheet), each a slow two-octave noise drifting its own way, so the wall has
// depth and parallax and is never a painted plane. Thick at the foot, ragged at the top, soft where it ends
// (UV2.x runs 0..1 along a wall with ends; a ring has none), soft where it meets ground or stone (depth
// fade) and where the eye comes close. Unshaded: `light` is the hour's own light, handed in, plus a faint
// light of its own so it can be found in the dark. `presence` 0..1 gathers and dissolves it through the noise.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform vec3 colour : source_color = vec3(0.80, 0.82, 0.84);
uniform vec3 light = vec3(0.5);
uniform float gain = 0.45;       // fog is pale, not a lamp: this much of the hour's light comes back off it
uniform float own_light = 0.04;
uniform float density = 0.7;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform float end_fade = 0.0;   // share of the length over which each end thins; 0 for a ring
uniform float soft_metres = 0.8;
uniform float wrap = 0.0;       // a ring: how many broad billows go round it (a whole number); 0 for a wall with ends
uniform float grain = 1.0;      // a small wall wants smaller billows than a ring forty metres across

varying float v_layer;
varying vec3 v_world;

// Not the sin() hash: a lattice point must give the same number from each of the four cells that share it,
// and sin of a large argument does not survive the compiler folding each call its own way.
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Value noise that comes round again after `period` cells along x, so a ring of fog has no seam.
float vnoise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, period);
	float x1 = mod(i.x + 1.0, period);
	return mix(mix(hash(vec2(x0, i.y)), hash(vec2(x1, i.y)), f.x), mix(hash(vec2(x0, i.y + 1.0)), hash(vec2(x1, i.y + 1.0)), f.x), f.y);
}

void vertex() {
	v_layer = COLOR.r;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.x is metres along the wall, UV.y metres up it; UV2.y is 0 at the foot and 1 at the top.
	float slow = TIME * 0.05;
	float period = wrap > 0.0 ? wrap : 4096.0;
	vec2 p = vec2(wrap > 0.0 ? UV2.x * wrap : UV.x * 0.19 * grain, UV.y * 0.24 * grain) + vec2(v_layer * 7.3, v_layer * 3.1);
	float broad = vnoise(p + vec2(slow * (0.6 + v_layer), -slow * 1.3), period);
	float fine = vnoise(p * 3.0 + vec2(-slow * 1.1, -slow * (2.1 + v_layer)) + broad * 0.8, period * 3.0);
	float body = broad * 0.66 + fine * 0.34;
	float up = UV2.y;
	float foot = smoothstep(0.0, 0.05, up);
	float top = 1.0 - smoothstep(0.42 + 0.4 * broad, 0.78 + 0.22 * broad, up);
	float ends = end_fade > 0.0 ? smoothstep(0.0, end_fade, UV2.x) * smoothstep(0.0, end_fade, 1.0 - UV2.x) : 1.0;
	float wisp = smoothstep(0.18, 0.72, body + 0.42 * (1.0 - up));
	// Gathering and dissolving eat it through its own noise, thin parts first.
	float gathered = smoothstep(0.0, 0.3, presence * 1.3 - (1.0 - body) * 0.9 - 0.1 * up);
	float scene = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float behind = -view.z / view.w + VERTEX.z;
	float soft = smoothstep(0.0, soft_metres, behind) * smoothstep(0.35, 2.2, -VERTEX.z);
	// Seen edge on (the rim of a ring from outside) a sheet would be a line: let it thin away there.
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	soft *= smoothstep(0.03, 0.3, abs(dot(face, normalize(VERTEX))));
	// Never brighter than pale cloud at noon: the hour's light keeps its hue and loses what is over that.
	vec3 lit = light * gain;
	lit /= max(1.0, max(lit.r, max(lit.g, lit.b)) / 0.8);
	ALBEDO = colour * (lit + own_light) * (0.8 + 0.34 * fine);
	ALPHA = density * wisp * foot * top * ends * gathered * soft;
}
