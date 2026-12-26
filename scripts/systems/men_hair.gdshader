shader_type spatial;
render_mode cull_disabled;
#define OWN_LIGHT
#include "res://scripts/systems/human.gdshaderinc"
// Hair and beards of the men (W30, tools/humans/men_hair.py): hero_hair.gdshader for hair of a few centimetres. The cards lie a
// millimetre or two off the skin, so they are pushed about in depth by far less, and there is only one level of them.
// UV2.x: how dense, y: each card's own shade; CUSTOM0.w: how deep it lies in the whole.
uniform vec2 soft = vec2(0.14, 0.62); // how dense a hair must be to be drawn at all, and always
uniform float still : hint_range(0.0, 1.0) = 0.0; // 1: the share stays the same, for views without smoothing over time
uniform float roots : hint_range(0.0, 1.0) = 0.36; // how dark the roots are
uniform float gloss : hint_range(0.0, 2.0) = 1.0;
// the paler hairs among the others, and how much paler the tips are
uniform vec3 pale : source_color = vec3(0.85, 0.42, 0.2);
uniform float pale_much : hint_range(0.0, 1.0) = 0.5;
uniform float tips : hint_range(0.0, 1.0) = 0.25;
uniform float glow : hint_range(0.0, 1.0) = 0.35;
uniform float loose : hint_range(0.0, 1.0) = 0.12; // how far its hairs lie one over the other, 1 being 13 mm
varying vec3 strand;
varying float deep;

void vertex() {
	rest = CUSTOM0;
}

void fragment() {
	vec4 tex = texture(albedo_map, UV);
	if (fade > 0.001 && gone(dirt_noise(rest.xyz)) < fade * 1.05) {
		discard;
	}
	vec2 size = vec2(textureSize(albedo_map, 0));
	vec2 dx = dFdx(UV) * size;
	vec2 dy = dFdy(UV) * size;
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	float dense = tex.a * UV2.x * (1.0 + 0.10 * lod);
	float frame = floor(mod(TIME * 60.0, 64.0)) * (1.0 - still);
	float share = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy) + 5.588238 * frame, vec2(0.06711056, 0.00583715))));
	if (UV2.x < 3.0 && (dense - soft.x) / (soft.y - soft.x) <= share) { // the closed hair under the curls is whole
		discard;
	}
	// where two cards cross no line is seen: each hair lies a little higher or lower than the card
	float free = UV2.x < 3.0 ? smoothstep(0.0, 0.2, UV.y) * float(floor(UV.x * 12.0) != 10.0) : 0.0; // not the finest, which lie on skin
	vec4 at = PROJECTION_MATRIX * vec4(VERTEX.xy, VERTEX.z + free * loose * (0.004 - (1.0 - tex.g) * 0.007 - tex.r * 0.004 - share * 0.002), 1.0);
	DEPTH = at.z / at.w;
	tex.g = mix(tex.g, 0.22, 0.75 * step(3.0, UV2.x)); // the closed one is only a depth, without stripes
	float light = mix(1.0, rest.w, shade);
	vec3 col = mix(tint, pale, clamp(((tex.r - 0.35) * 1.3 + UV2.y) * pale_much + UV.y * tips, 0.0, 1.0));
	col *= mix(1.0 - roots, 1.0, smoothstep(0.0, 0.26, UV.y));
	ALBEDO = col * lift * (0.26 + 1.5 * tex.g) * mix(0.5, 1.0, clamp(light, 0.0, 1.2)) * charred(vec2(0.5));
	strand = normalize(BINORMAL * sign(dot(BINORMAL, -(VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz) + 0.0001) + NORMAL * (tex.g - 0.5) * 0.4);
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
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * seen * gloss * deep * (mix(vec3(0.5), ALBEDO * 2.5, 0.85) * first * 0.09 + ALBEDO * second * 0.60);
	float rim = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * rim * glow / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 back = mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), 0.5);
		DIFFUSE_LIGHT += back * bounce * (1.0 - lit * ATTENUATION) / PI;
	}
}
