shader_type spatial;
// Twig-card material for TreeGen crowns. The albedo JPEG has no alpha channel, so the cut-out comes from the
// separate _alpha PNG (white = needle). ALPHA_SCISSOR, not alpha blend: hundreds of trees with ~1000 cards
// each would need per-card depth sorting and pay transparent overdraw on every fragment; a scissor cut-out
// writes depth in the prepass, sorts for free and casts correct shadows. cull_disabled makes each
// card double-sided so the crown does not vanish from behind.
// W21-D: alpha_to_coverage on top of the scissor (W21-B's handoff). The scissor's hard 0/1 edge is what
// crawled with speckle in the owner's frames; alpha-to-coverage turns the one-pixel band round the
// threshold into MSAA sample coverage and TAA settles it. ALPHA_ANTIALIASING_EDGE is NOT the scissor
// value: the engine adds the edge to the scissor threshold when both are set (so the feather sits just
// above the cut), and handing it 0.5 would put the feather at alpha 1.0 and hollow every crown to half
// coverage. ALPHA_TEXTURE_COORDINATE in texels lets the engine scale alpha back up on distant mips, which
// is what stops mipmapped needles thinning away with distance.
// G-TREES: the crown is lit as one soft mass, not as a fan of planes.
//  - NORMAL is not the card's: TreeGen stores "from the bough's root outward and up", and the back-face
//    flip the engine applies under cull_disabled is undone, so both faces of a card shade alike.
//  - light() is a wrapped Lambert plus light coming THROUGH the needles (strongest looking toward the sun),
//    and the sun's shadow is never total inside a crown: needles scatter. Without these the shaded half of
//    every tree was black.
//  - COLOR.r darkens toward the trunk (albedo and AO), COLOR.g varies each card, MODEL_MATRIX[3] (the
//    instance origin, as in grass.gdshader) varies each tree, COLOR.a thickens the needles of far cards.
//  - vertex(): boughs bob and tips flutter, a few centimetres, phase per tree. Object space, so every
//    detail level of a tree moves alike.
render_mode cull_disabled, specular_disabled, depth_draw_opaque, alpha_to_coverage;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D alpha_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float scissor : hint_range(0.0, 1.0) = 0.5;
// Added to `scissor` by the engine: the coverage feather is centred at scissor + aa_edge.
uniform float aa_edge : hint_range(0.0, 0.5) = 0.05;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.95;
// Photoscan green pulled toward grey: these are cold northern conifers, never lime.
uniform float saturation : hint_range(0.0, 1.5) = 0.72;
uniform float inner_dark : hint_range(0.0, 1.0) = 0.42;
uniform float tree_variation : hint_range(0.0, 0.5) = 0.16;
uniform float card_variation : hint_range(0.0, 0.5) = 0.14;
uniform float wrap : hint_range(0.0, 1.0) = 0.45;
uniform float transmission : hint_range(0.0, 2.0) = 0.55;
uniform vec3 transmission_tint : source_color = vec3(0.62, 0.78, 0.36);
uniform float shadow_floor : hint_range(0.0, 0.6) = 0.16;
uniform float wind_strength : hint_range(0.0, 3.0) = 1.0;
uniform float wind_speed : hint_range(0.0, 4.0) = 1.0;
// The weather's wind (W-WEATHER, project.godot [shader_globals]): 1 is the calm these trees were tuned in.
// It scales the sway only; the speed is a phase, and easing a phase makes every tree jump.
global uniform float weather_wind;
// The snowed-in island: x, z and radius as in the area's `biomes` (tests/test_ragged_rock.gd holds them together).
uniform vec3 snow_land = vec3(-840.0, 230.0, 160.0);

varying vec4 v_shade;
varying float v_tree;
varying float v_snow;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	v_tree = hash21(floor(origin.xz * 8.0));
	v_shade = COLOR;
	// Snow lies on the outer needles that look up, and more on some sprays than on others.
	v_snow = 1.0 - smoothstep(snow_land.z - 25.0, snow_land.z, distance(origin.xz, snow_land.xy));
	v_snow *= smoothstep(0.3, 0.95, normalize(MODEL_NORMAL_MATRIX * NORMAL).y + (COLOR.g - 0.5) * 0.7) * smoothstep(0.25, 0.8, COLOR.r);
	float phase = v_tree * 6.2831853 + origin.x * 0.05 + origin.z * 0.037;
	float t = TIME * wind_speed;
	float w = COLOR.b * sqrt(0.6 + 0.4 * weather_wind);
	float bob = sin(t * 0.9 + phase + VERTEX.y * 0.35) * 0.7 + sin(t * 2.3 + phase * 1.7 + VERTEX.x * 0.8) * 0.3;
	float flutter = sin(t * 5.1 + COLOR.g * 40.0 + phase);
	VERTEX.y += wind_strength * w * w * (0.045 * bob + 0.012 * flutter);
	VERTEX.xz += wind_strength * w * w * 0.02 * vec2(sin(t * 0.7 + phase), cos(t * 0.6 + phase * 1.3));
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, saturation) * tint;
	// Per tree: value, and a lean toward olive or toward blue-green. Per card: value, a few gone dull.
	float tv = v_tree * 2.0 - 1.0;
	float hue = fract(v_tree * 7.31) * 2.0 - 1.0;
	c *= 1.0 + tree_variation * tv;
	c *= mix(vec3(1.0), vec3(1.0 + 0.5 * hue, 1.0, 1.0 - 0.6 * hue), tree_variation);
	float cv = v_shade.g * 2.0 - 1.0;
	c *= 1.0 + card_variation * cv;
	c = mix(c, vec3(dot(c, vec3(0.3333))) * vec3(1.08, 0.98, 0.8), smoothstep(0.86, 1.0, v_shade.g) * 0.5);
	float shade = mix(inner_dark, 1.0, v_shade.r);
	ALBEDO = mix(c * shade, vec3(0.62, 0.65, 0.70), v_snow * 0.8);
	AO = mix(0.55, 1.0, v_shade.r);
	AO_LIGHT_AFFECT = 0.25;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALPHA = clamp(texture(alpha_tex, UV).r * (1.0 + v_shade.a * 4.0), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = scissor;
	ALPHA_ANTIALIASING_EDGE = aa_edge;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(alpha_tex, 0));
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float att = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		att = mix(shadow_floor, 1.0, att);
	}
	float toward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0);
	float through = transmission * (0.35 * clamp(-ndl + 0.3, 0.0, 1.0) + 0.65 * toward);
	DIFFUSE_LIGHT += (vec3(lit) + transmission_tint * through) * att * LIGHT_COLOR / PI;
}
