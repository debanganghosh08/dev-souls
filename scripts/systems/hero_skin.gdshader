shader_type spatial;
render_mode cull_back, sss_mode_skin;
#define OWN_LIGHT
#include "res://scripts/systems/human.gdshaderinc"
// The skin of a woman seen close (W23-A, tools/build_heroes.py). One set of sheets serves them all; what is hers alone are
// the colours below. `paint`: R uneven tone, G lips, B redness, A freckles; `form`: R dark of the lids, G scalp, B hollows,
// A roughness. Light goes a little way through: the red of it farther, most where she is thin (ears, nostrils, fingers).
uniform sampler2D paint_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D form_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D micro_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brow_map : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black;
uniform vec3 skin : source_color = vec3(0.86, 0.66, 0.57);
uniform vec3 flush : source_color = vec3(0.80, 0.36, 0.32);
uniform float blush : hint_range(0.0, 1.0) = 0.4;
uniform vec3 lips : source_color = vec3(0.66, 0.27, 0.28);
uniform float lip_much : hint_range(0.0, 1.0) = 0.85;
uniform vec3 lid : source_color = vec3(0.16, 0.08, 0.07);
uniform float lid_much : hint_range(0.0, 1.0) = 0.7;
uniform vec3 hair : source_color = vec3(0.3, 0.12, 0.05);
uniform vec3 brow : source_color = vec3(0.24, 0.12, 0.07);
uniform float brow_row = 0.0;
uniform float brow_rows = 4.0; // how many brows lie on the sheet
uniform float brow_dense = 1.18;
uniform float scalp_from : hint_range(0.0, 0.9) = 0.0; // how thick the hairs must stand before their colour shows on the skin
uniform float brow_dry : hint_range(0.0, 1.0) = 0.0; // dark hairs neither glow nor shine like skin
uniform float lid_dry : hint_range(0.0, 1.0) = 0.0; // and so does the paint about her eyes
uniform float brow_much : hint_range(0.0, 1.0) = 0.9;
uniform float freckles : hint_range(0.0, 1.0) = 0.0;
uniform vec3 freckle : source_color = vec3(0.55, 0.30, 0.19);
uniform float unevenness : hint_range(0.0, 2.0) = 1.0;
uniform float micro : hint_range(0.0, 2.0) = 0.5;
uniform float micro_tiles = 13.0;
uniform float scatter : hint_range(0.0, 1.0) = 0.28;
uniform float gloss : hint_range(0.0, 2.0) = 1.0;
uniform float tight : hint_range(0.3, 1.4) = 0.62; // how narrow the finer of the two glints is; on a sharp cheekbone a narrow one draws a white thread
// metres by which neck, breast and limbs stand back behind whatever is worn over them; face and hands never do
uniform float under : hint_range(0.0, 0.1) = 0.0;
varying float thin;
varying float wet;
varying float dry;
varying float scalp; // under the hair, in its shadow
varying float inner; // 1: inside the lids, where no light comes from behind

void vertex() {
	rest = CUSTOM0;
	inner = step(UV2.x, -1.5);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (under > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		POSITION.z = depth_behind(PROJECTION_MATRIX, view, under * smoothstep(1.635, 1.60, rest.y) * smoothstep(0.530, 0.508, abs(rest.x))) * POSITION.w;
	}
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz * 1.7);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	vec4 p = texture(paint_map, UV);
	vec4 f = texture(form_map, UV);
	vec3 col = skin * (1.0 + (p.r - 0.5) * unevenness);
	col = mix(col, col * vec3(1.05, 0.95, 0.93), clamp((0.5 - p.r) * 2.0 * unevenness, 0.0, 1.0));
	col = mix(col, flush, p.b * blush);
	col = mix(col, col * freckle * 1.5, p.a * freckles);
	col = mix(col, lips * (0.90 + (p.r - 0.5) * 1.2), p.g * lip_much);
	col = mix(col, lid, f.r * lid_much);
	col = mix(col, hair * mix(0.45, 0.28, f.g), clamp((f.g - scalp_from) / (scalp_from > 0.0 ? 0.25 : 0.85), 0.0, 1.0));
	float hairs = 0.0;
	vec2 at = UV2;
	if (at.x > 0.0 && at.x < 1.0 && at.y > 0.0 && at.y < 1.0) {
		float b = texture(brow_map, vec2(at.x, (at.y * 0.96 + 0.02 + brow_row) / brow_rows)).r;
		col = mix(col, brow, clamp(b * brow_dense, 0.0, 1.0) * brow_much);
		hairs = smoothstep(0.05, 0.45, b) * brow_dry;
	}
	hairs = max(hairs, smoothstep(0.05, 0.5, f.r) * lid_dry);
	vec3 fine = texture(micro_map, UV * vec2(micro_tiles * 2.0, micro_tiles)).rgb;
	vec3 broad = texture(normal_map, UV).rgb;
	float near = smoothstep(4.0, 1.2, length(VERTEX));
	NORMAL_MAP = vec3(broad.xy + (fine.xy - 0.5) * micro * near * (1.0 - p.g * 0.5) * (1.0 - f.g) * (1.0 - hairs), broad.z);
	NORMAL_MAP_DEPTH = bump * (1.0 - 0.85 * smoothstep(0.06, 0.25, f.r) * lid_dry); // a lid lies folded: closed, its pores would be drawn long
	float light = mix(1.0, rest.w, shade);
	ALBEDO = (col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.25) * mix(1.0, f.b, 0.5) * charred(n);
	AO = light * f.b;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = clamp(mix(f.a, 1.0, f.g), 0.08, 1.0);
	wet = p.g;
	dry = hairs;
	scalp = f.g;
	thin = clamp(p.b * 0.0 + smoothstep(0.55, 0.62, p.b) * smoothstep(0.2, 0.6, -UV2.x), 0.0, 1.0); // ears and nostrils, never a hand
	SPECULAR = 0.42 * (1.0 - f.g) * (1.0 - hairs);
	SSS_STRENGTH = scatter * (1.0 - f.g) * (1.0 - hairs);
	EMISSION = burning(n);
}

float lobe(float nh, float nl, float nv, float rough) {
	float a = rough * rough;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	return a * a / (PI * d * d) * 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
}

void light() {
	vec3 sun = LIGHT_COLOR * eased(LIGHT_COLOR, ALBEDO, LIGHT_IS_DIRECTIONAL);
	float nl = dot(NORMAL, LIGHT);
	float lit = clamp(nl, 0.0, 1.0);
	float open = mix(1.0, smoothstep(-0.3, 0.4, dot(VIEW, LIGHT)), inner);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	vec3 h = normalize(VIEW + LIGHT);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	// the edge of the shadow is red, then nothing
	vec3 wide = vec3(0.36, 0.13, 0.08);
	vec3 soft = clamp((vec3(nl) + wide) / (1.0 + wide), 0.0, 1.0);
	soft = soft * mix(soft, vec3(1.0), 0.45) * (1.0 - 0.4 * scalp);
	DIFFUSE_LIGHT += sun * ATTENUATION * open * soft / PI;
	float through = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += sun * mix(ATTENUATION, 1.0, 0.3) * thin * (through * 0.9 + 0.12) * vec3(1.0, 0.28, 0.16) / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		float high = 0.45 + 0.55 * clamp((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y, 0.0, 1.0);
		vec3 back = mix(sun, vec3(dot(sun, vec3(0.2126, 0.7152, 0.0722))), 0.65);
		DIFFUSE_LIGHT += back * vec3(1.0, 0.95, 0.88) * bounce * (1.0 - 0.6 * scalp) * high * (0.75 - 0.35 * up) * (1.0 - lit * ATTENUATION) / PI;
	}
	float fresnel = 0.032 + 0.968 * pow(1.0 - lh, 5.0);
	float shine = 0.72 * lobe(nh, lit, nv, min(ROUGHNESS * 1.22, 1.0)) + 0.28 * lobe(nh, lit, nv, min(ROUGHNESS * mix(tight, 0.62, wet), 1.0));
	SPECULAR_LIGHT += sun * ATTENUATION * lit * shine * fresnel * gloss * (1.0 - dry) * (1.0 - scalp) * (1.0 - 0.15 * wet) * SPECULAR_AMOUNT;
}
