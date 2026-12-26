shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/knight.gdshaderinc"
// A cape that hangs and moves (W23-D). cape_sway.gd says which way the lower end is carried, in the mesh's own space;
// how far a point goes follows from how far below the collar it rests, so the cloth swings from the shoulders like a
// hung thing and keeps its length. UV2.y is the distance to the hem and COLOR.a that to the side, for tears and border.
uniform vec3 band_colour : source_color = vec3(0.4, 0.3, 0.15);
uniform float band : hint_range(0.0, 0.2) = 0.0;
uniform float band_sheet = 3.0;
uniform float torn : hint_range(0.0, 0.4) = 0.0;
// fire along the hem, metres high
uniform float embers : hint_range(0.0, 0.5) = 0.0;
uniform vec3 lining : source_color = vec3(1.0);
// where the end of the cape is carried, as a slope: metres aside for each metre it hangs down
instance uniform vec3 swing = vec3(0.0);
// one metre straight up, as this mesh counts
instance uniform vec3 up_metre = vec3(0.0, 0.0, 0.01);
instance uniform float flutter : hint_range(0.0, 1.0) = 0.15;

const float SHOULDER = 1.46;
const float SIDE = 0.25;

void vertex() {
	rest = CUSTOM0;
	sheet = floor(UV2.x);
	float drop = max(SHOULDER - rest.y, 0.0);
	float loose = drop * drop / (drop + 0.30);
	float metre = length(up_metre);
	float slope = min(length(swing) / max(metre, 0.00001), 1.4);
	VERTEX += swing * loose * (1.0 / (1.0 + 0.45 * slope)) + up_metre * loose * slope * slope * 0.36;
	// waves run down the cloth; the edges are looser than the middle
	float edge = 1.0 - smoothstep(0.0, 1.0, COLOR.a) * 0.55;
	float wave = sin(TIME * (2.1 + 7.0 * flutter) - drop * 7.0 + rest.x * 5.0) * 0.6 + sin(TIME * (3.4 + 9.0 * flutter) - drop * 11.0 - rest.x * 9.0) * 0.4;
	VERTEX += NORMAL * metre * wave * loose * edge * (0.012 + 0.075 * flutter);
	NORMAL = normalize(NORMAL + up_metre / metre * cos(TIME * (2.1 + 7.0 * flutter) - drop * 7.0 + rest.x * 5.0) * loose * flutter * 0.35);
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	bool cloth = UV2.y < 0.9995;
	float side = COLOR.a * SIDE;
	float hem = UV2.y;
	if (cloth && torn > 0.0) {
		float x = UV.x * 0.13;
		float bite = noise3(vec3(x * 15.0, 1.0, 3.0)) * 0.66 + noise3(vec3(x * 60.0, rest.y * 5.0, 9.0)) * 0.24 + noise3(vec3(x * 420.0, rest.y * 18.0, 2.0)) * 0.10;
		float eaten = bite * bite * bite * torn * 2.3;
		float flank = noise3(vec3(rest.y * 11.0, 5.0, sign(rest.x))) * noise3(vec3(rest.y * 60.0, x * 40.0, 7.0)) * torn * 0.14 * smoothstep(1.35, 0.8, rest.y);
		// a few holes above it
		float hole = noise3(vec3(x * 34.0, rest.y * 21.0, 21.0)) + 0.25 * noise3(vec3(x * 190.0, rest.y * 90.0, 4.0));
		if (hem < eaten || side < flank || hole > 1.32 - torn * 0.9 * smoothstep(1.15, 0.55, rest.y)) {
			discard;
		}
		hem -= eaten;
	}
	float border = cloth ? min(hem, side) : 1.0;
	Stuff s = stuff_at(UV, sheet);
	vec3 own = straight(COLOR.rgb);
	if (band > 0.0 && border < band) {
		float along = side < hem ? UV.y : UV.x;
		// two cords with a strip of needlework between them
		float across = border / band;
		if (across < 0.20 || across > 0.80) {
			s = stuff_at(vec2(along * 2.0, across < 0.20 ? across * 5.0 : (across - 0.80) * 5.0), band_sheet);
			s.metal *= 0.55;
			own = band_colour;
		} else {
			Stuff work = stuff_at(vec2(along * 1.4, across * 0.72), 1.0);
			s = Stuff(work.colour, work.bend, 0.62, 0.25, 0.0);
			own = mix(own, band_colour, smoothstep(0.5, 0.25, work.colour.r));
			s.colour = vec3(0.75);
		}
	}
	float inside = FRONT_FACING ? 1.0 : 0.55;
	vec3 col = s.colour * own * tint * lift * (FRONT_FACING ? vec3(1.0) : lining);
	col *= mix(0.72, 1.16, n.x) * mix(0.92, 1.08, n.y);
	float low = smoothstep(mud_line, 0.0, rest.y);
	float dirt = clamp(smoothstep(0.60 - low * 0.55, 1.0 - low * 0.40, n.x * 0.7 + n.y * 0.4) + low * low * 0.35, 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.55, 1.1, n.y), dirt * 0.8);
	if (cloth && torn > 0.0) {
		col *= mix(0.55, 1.0, smoothstep(0.0, 0.045, hem));
	}
	float light = mix(1.0, rest.w, shade);
	NORMAL_MAP = vec3(s.bend, 1.0);
	NORMAL_MAP_DEPTH = bump;
	float wet = damp * mix(0.6, 1.0, n.x);
	ALBEDO = (col * mix(1.0, 0.5, wet) * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.4) * inside * charred(n);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO *= 1.0 + rim * 0.6 * (1.0 - s.metal);
	AO = light * inside;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(mix(s.rough, 0.95, dirt * 0.7), 0.35, wet * 0.7);
	SPECULAR = 0.3;
	METALLIC = s.metal * (1.0 - dirt * 0.8);
	vec3 fire = vec3(0.0);
	if (cloth && embers > 0.0) {
		// stitches of ember up from the hem, and the edge itself still burning
		float line = abs(noise3(vec3(rest.x * 9.0, rest.y * 5.0, rest.z * 9.0)) - 0.5);
		float up = smoothstep(embers, 0.0, hem);
		float thread = smoothstep(0.030, 0.0, line) * step(0.35, fract((UV.x + UV.y) * 1.6)) * up;
		float edge_fire = smoothstep(0.020, 0.0, hem) * (0.4 + 0.6 * n.y);
		float breath = 0.65 + 0.35 * sin(TIME * 1.6 + rest.x * 12.0 + n.x * 6.0);
		fire = glow_colour * (thread * 1.6 + edge_fire * 2.2) * breath * glowing;
	}
	EMISSION = burning(n) + fire * inside + glow_colour * s.fire * glowing * float(!cloth);
}
