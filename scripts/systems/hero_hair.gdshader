shader_type spatial;
render_mode cull_disabled;
#define OWN_LIGHT
#include "res://scripts/systems/human.gdshaderinc"
// Hair seen close (W23-A, tools/humans/hero_hair.py): cards with many fine hairs on each. What is thinner than a pixel is drawn
// in a share of the pixels, another share every frame: the engine's smoothing over time (FSR2 in the game) makes it soft.
// Its two lights: a narrow pale one near the root's side and a wide one of its own colour nearer the tip; and it glows
// at the rim when the sun is behind. UV2.x: how dense; CUSTOM0: x 0 or 1 by turns down
// the rows of a card and y how far a smooth line would lie beside the straight piece between two rows (so the hairs on it bend
// though it does not), z the height at rest, w how deep it lies in the whole.
uniform vec2 soft = vec2(0.12, 0.62); // how dense a hair must be to be drawn at all, and always
uniform float still : hint_range(0.0, 1.0) = 0.0; // 1: the share stays the same, for views without smoothing over time
uniform float roots : hint_range(0.0, 1.0) = 0.36; // how dark the roots are
uniform float gloss : hint_range(0.0, 2.0) = 1.0;
uniform float own_light : hint_range(0.0, 1.0) = 0.85; // how much its lights have of its own colour: black hair shines paler
// the paler hairs among the others, and how much paler the tips are
uniform vec3 pale : source_color = vec3(0.85, 0.42, 0.2);
uniform float pale_much : hint_range(0.0, 1.0) = 0.5;
uniform float tips : hint_range(0.0, 1.0) = 0.42;
uniform float glow : hint_range(0.0, 1.0) = 0.35;
// metres at which this level comes in and goes out (0: never), over a sixth of that way; two levels share the grain between them,
// so nothing is seen through
uniform float comes = 0.0;
uniform float goes = 0.0;
// below the neck it is drawn as much nearer, in metres: what lies on a cape or a full sleeve is whole, not half sunk into its folds
uniform float over_cloth : hint_range(0.0, 0.1) = 0.032;
// under a hat: the height at rest above which no hair is drawn, and by how many metres it is pressed to the head below that
uniform float hat = 9.0;
uniform float pressed : hint_range(0.0, 0.06) = 0.0;
// under a cape or shawl: the height at rest below which it lies beneath the cloth and is not drawn, each hair a little higher or lower
uniform float cape = -9.0;
varying flat float away;
varying flat float afar; // 1 where a card is thinner than a pixel: there the hair is drawn fuller, or it shrinks and greys as she walks away
uniform float fuller : hint_range(0.0, 0.05) = 0.014; // metres
varying vec3 strand;
varying float deep;

void vertex() {
	rest = CUSTOM0;
	float metre = 1.0 / length(MODEL_MATRIX[0].xyz); // the figures are kept in hundredths
	VERTEX -= NORMAL * pressed * metre * smoothstep(1.40, 1.56, rest.z);
	away = distance(CAMERA_POSITION_WORLD, NODE_POSITION_WORLD + vec3(0.0, 1.4, 0.0));
	afar = smoothstep(14.0, 32.0, away);
	VERTEX += NORMAL * fuller * metre * afar * smoothstep(1.25, 1.45, rest.z);
}

void fragment() {
	if (rest.z > hat || rest.z < cape + 0.03 * fract(sin(floor(UV.x * 330.0) * 12.9898) * 43758.5453)) {
		discard;
	}
	vec2 uv = vec2(UV.x + rest.y * rest.x * (1.0 - rest.x), UV.y);
	vec2 inside = (floor(UV.x * 12.0) + vec2(0.01, 0.99)) / 12.0; // never into the strip beside it
	uv.x = clamp(uv.x, inside.x, inside.y);
	vec4 tex = textureGrad(albedo_map, uv, dFdx(UV), dFdy(UV));
	if (fade > 0.001 && gone(dirt_noise(vec3(UV.x * 1.7, rest.z, UV.y * 0.6))) < fade * 1.05) {
		discard;
	}
	float frame = floor(mod(TIME * 60.0, 64.0)) * (1.0 - still);
	float grain = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy) + vec2(37.0, 17.0) + 5.588238 * frame, vec2(0.06711056, 0.00583715))));
	if ((comes > 0.0 && (away / comes - 1.0) * 6.0 + 0.5 < grain) || (goes > 0.0 && (away / goes - 1.0) * 6.0 + 0.5 >= grain)) {
		discard;
	}
	vec2 size = vec2(textureSize(albedo_map, 0));
	vec2 dx = dFdx(UV) * size;
	vec2 dy = dFdy(UV) * size;
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	float dense = tex.a * UV2.x * (1.0 + 0.30 * lod) * (1.0 + 2.0 * afar);
	float share = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy) + 5.588238 * (frame + 23.0), vec2(0.06711056, 0.00583715))));
	if (UV2.x < 3.0 && (dense - soft.x) / (soft.y - soft.x) <= share) { // the closed hair under the curls is whole
		discard;
	}
	// where two cards cross no line is seen: each hair lies a little higher or lower than the card
	float loose = UV2.x < 3.0 ? smoothstep(0.0, 0.2, UV.y) * float(floor(UV.x * 12.0) != 10.0) : 0.0; // not the finest, which lie on skin
	float lies = over_cloth * smoothstep(1.50, 1.43, rest.z);
	vec4 at = PROJECTION_MATRIX * vec4(VERTEX.xy, VERTEX.z + lies + loose * (0.0005 - (1.0 - tex.g) * 0.007 - tex.r * 0.004 - share * 0.002), 1.0);
	DEPTH = at.z / at.w;
	tex.g = mix(tex.g, 0.22, 0.75 * step(3.0, UV2.x) * (1.0 - afar)); // the closed one is only a depth, without stripes
	float light = mix(1.0, rest.w, shade);
	vec3 col = mix(tint, pale, clamp(((tex.r - 0.35) * 1.3 + UV2.y) * pale_much + UV.y * tips, 0.0, 1.0));
	col *= mix(1.0 - roots, 1.0, smoothstep(0.0, 0.5, UV.y));
	ALBEDO = col * lift * (0.26 + 1.5 * tex.g) * mix(0.36, 1.0, clamp(light * light, 0.0, 1.3)) * charred(vec2(0.5));
	strand = normalize(BINORMAL + NORMAL * (tex.g - 0.5) * 0.4);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // the way out of the head, on both faces of a card
	}
	deep = clamp(light, 0.0, 1.0);
	AO = deep;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = clamp((nl + 0.35) / 1.35, 0.0, 1.0);
	float along = dot(strand, LIGHT);
	float kajiya = sqrt(max(1.0 - along * along, 0.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit * mix(1.0, kajiya, 0.5) / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float a = dot(normalize(strand + NORMAL * 0.12), h);
	float b = dot(normalize(strand - NORMAL * 0.18), h);
	float first = pow(max(1.0 - a * a, 0.0), 90.0);
	float second = pow(max(1.0 - b * b, 0.0), 14.0);
	float seen = clamp(nl * 0.8 + 0.25, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * seen * gloss * deep * (mix(vec3(0.5), ALBEDO * 2.5, own_light) * first * 0.09 + ALBEDO * second * 0.60);
	float rim = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * rim * glow / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 back = mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), 0.5);
		DIFFUSE_LIGHT += back * bounce * (1.0 - lit * ATTENUATION) / PI;
	}
}
