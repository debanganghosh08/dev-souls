shader_type spatial;
render_mode cull_back, sss_mode_skin;
#define OWN_LIGHT
#include "res://scripts/systems/human.gdshaderinc"
// The skin of the men (W30, tools/build_men.py), lit as hero_skin.gdshader lights hers. One set of sheets serves every head:
// `paint`: R uneven tone, G lips, B redness, A freckles; `form`: R dark of the lids, B hollows, A roughness; `hairs`: R how far
// inside the hairline (0.5 = on it, 80 mm to each end), G how thick a beard grows, B single short hairs, A the lines of age.
// The hands are the body's own and keep its sheet (`albedo_map`), of which only the unevenness is taken.
uniform float of_body : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D paint_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D form_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hairs_map : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black;
uniform sampler2D old_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D micro_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brow_map : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black;
uniform vec3 skin : source_color = vec3(0.75, 0.55, 0.45);
uniform vec3 flush : source_color = vec3(0.62, 0.28, 0.22);
uniform float blush : hint_range(0.0, 1.0) = 0.45;
uniform vec3 lips : source_color = vec3(0.50, 0.25, 0.225);
uniform float lip_much : hint_range(0.0, 1.0) = 0.62;
uniform vec3 lid : source_color = vec3(0.20, 0.11, 0.09);
uniform float lid_much : hint_range(0.0, 1.0) = 0.45;
uniform vec3 hair : source_color = vec3(0.2, 0.14, 0.09);
uniform float cropped : hint_range(0.0, 1.0) = 0.8; // how dark the scalp is with the roots of his hair; 0: bald
uniform float shaved : hint_range(0.0, 1.0) = 0.25; // the shadow of his beard; 1: the ground under a full one
uniform vec3 brow : source_color = vec3(0.16, 0.11, 0.08);
uniform float brow_row = 0.0;
uniform float brow_much : hint_range(0.0, 1.0) = 0.9;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float freckles : hint_range(0.0, 1.0) = 0.0;
uniform vec3 freckle : source_color = vec3(0.55, 0.30, 0.19);
uniform float unevenness : hint_range(0.0, 2.0) = 1.15;
uniform float micro : hint_range(0.0, 2.0) = 0.6;
uniform float micro_tiles = 13.0;
uniform float scatter : hint_range(0.0, 1.0) = 0.22;
uniform float gloss : hint_range(0.0, 2.0) = 0.9;
uniform float hooded : hint_range(0.0, 1.0) = 0.0;
// metres by which neck and forearms stand back behind whatever is worn over them; face and hands never do
uniform float under : hint_range(0.0, 0.1) = 0.0;
varying float thin;
varying float wet;
varying float inner; // 1: inside the lids, where no light comes from behind

void vertex() {
	rest = CUSTOM0;
	inner = step(UV2.x, -1.5);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (under > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		POSITION.z = depth_behind(PROJECTION_MATRIX, view, under * smoothstep(1.625, 1.59, rest.y) * smoothstep(0.62, 0.58, abs(rest.x))) * POSITION.w;
	}
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz * 1.7);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	vec4 p = vec4(0.5, 0.0, 0.25, 0.0);
	vec4 f = vec4(0.0, 0.0, 1.0, 0.52);
	vec4 h = vec4(0.0);
	vec3 col = skin;
	vec3 broad;
	if (of_body > 0.5) {
		vec3 near_ = texture(albedo_map, UV).rgb;
		vec3 far_ = textureLod(albedo_map, UV, 3.0).rgb;
		col *= clamp(near_ / max(far_, vec3(0.02)), vec3(0.7), vec3(1.12));
		broad = texture(normal_map, UV).rgb;
	} else {
		p = texture(paint_map, UV);
		f = texture(form_map, UV);
		h = texture(hairs_map, UV);
		broad = mix(texture(normal_map, UV).rgb, texture(old_map, UV).rgb, age);
	}
	col *= 1.0 + (p.r - 0.5) * unevenness;
	col = mix(col, col * vec3(1.05, 0.95, 0.93), clamp((0.5 - p.r) * 2.0 * unevenness, 0.0, 1.0));
	col = mix(col, flush, p.b * blush);
	col = mix(col, col * freckle * 1.5, p.a * freckles);
	col = mix(col, lips * (0.80 + (p.r - 0.5) * 1.2), p.g * lip_much);
	col = mix(col, lid, f.r * lid_much);
	col *= 1.0 - 0.32 * h.a * age;
	// roots: each hair for itself where they are seen, all together a tone
	float scalp = smoothstep(-0.02, 0.10, h.r - 0.5 + (h.b - 0.45) * 0.13) * cropped;
	float chin = clamp(h.g * (0.55 + 0.75 * h.b), 0.0, 1.0) * shaved;
	chin = mix(chin, 1.0 - pow(1.0 - chin, 3.5), smoothstep(0.75, 0.9, shaved)); // under a full beard no skin is seen
	float roots = 1.0 - (1.0 - scalp * (0.975 + 0.025 * h.b)) * (1.0 - chin * (0.55 + 0.45 * shaved));
	col = mix(col, hair * mix(0.55, 0.34, scalp), roots * step(of_body, 0.5));
	vec2 at = UV2;
	if (at.x > 0.0 && at.x < 1.0 && at.y > 0.0 && at.y < 1.0) {
		float b = texture(brow_map, vec2(at.x, (at.y * 0.96 + 0.02 + brow_row) * 0.25)).r;
		b = smoothstep(0.06, 0.62, b);
		col = mix(col, brow, clamp(b * (0.62 + 0.75 * h.b), 0.0, 1.0) * brow_much); // hair by hair
	}
	float dirt = clamp(smoothstep(0.45, 0.85, n.x * 0.7 + n.y * 0.4), 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.55, 1.15, n.y), dirt);
	vec3 fine = texture(micro_map, UV * vec2(micro_tiles * 2.0, micro_tiles)).rgb;
	float near = smoothstep(4.0, 1.2, length(VERTEX));
	NORMAL_MAP = vec3(broad.xy + (fine.xy - 0.5) * micro * near * (1.0 - p.g * 0.5) * (1.0 - roots), broad.z);
	NORMAL_MAP_DEPTH = bump;
	float light = mix(1.0, rest.w, shade) * (1.0 - 0.45 * hooded * smoothstep(1.64, 1.74, rest.y));
	ALBEDO = (col * lift * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.25) * mix(1.0, f.b, 0.5) * charred(n);
	AO = light * f.b;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = clamp(mix(f.a, 0.95, max(roots, dirt * 0.8)), 0.08, 1.0);
	wet = mix(p.g, 1.0 / 0.15, roots); // hair roots have no shine of skin (see light)
	ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.55), p.g); // a man's lips are dry
	thin = clamp(smoothstep(0.55, 0.62, p.b) * smoothstep(0.2, 0.6, -UV2.x), 0.0, 1.0) * step(of_body, 0.5); // ears and nostrils, never a hand
	SPECULAR = 0.42 * (1.0 - roots * 0.8);
	SSS_STRENGTH = scatter * (1.0 - roots);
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
	soft = soft * mix(soft, vec3(1.0), 0.45);
	DIFFUSE_LIGHT += sun * ATTENUATION * open * soft / PI;
	float through = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += sun * mix(ATTENUATION, 1.0, 0.3) * thin * (LIGHT_IS_DIRECTIONAL ? through * 0.7 + 0.06 : through * 0.12) * vec3(1.0, 0.28, 0.16) / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		float high = 0.45 + 0.55 * clamp((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y, 0.0, 1.0);
		vec3 back = mix(sun, vec3(dot(sun, vec3(0.2126, 0.7152, 0.0722))), 0.65);
		DIFFUSE_LIGHT += back * vec3(1.0, 0.95, 0.88) * bounce * high * (0.75 - 0.35 * up) * (1.0 - lit * ATTENUATION) / PI;
	}
	float fresnel = 0.032 + 0.968 * pow(1.0 - lh, 5.0);
	float shine = 0.72 * lobe(nh, lit, nv, min(ROUGHNESS * 1.22, 1.0)) + 0.28 * lobe(nh, lit, nv, ROUGHNESS * 0.62);
	SPECULAR_LIGHT += sun * ATTENUATION * lit * shine * fresnel * gloss * (1.0 - 0.15 * wet) * SPECULAR_AMOUNT;
}
