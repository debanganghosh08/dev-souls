shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/human.gdshaderinc"
// The draped wardrobe (W28, tools/build_drape.py): cloth with its own folds, seams and stitches baked into one sheet an
// outfit, a fine weave tiled over it by the metre (UV2), and two colours that the outfit names. Tangent, normal and
// binormal are the ones the sheet was baked in (tools/humans/drape_net.py), so it needs no turning round.
uniform sampler2D mask_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 second : source_color = vec3(1.0);
uniform int printed = 0; // 1 dots, 2 fine stripes, 3 broad stripes across, 4 small dots: printed on the dyed cloth by the metre, not on its binding
uniform vec3 print_tint : source_color = vec3(1.0);
uniform vec4 lining : source_color = vec4(0.0); // what is seen of its inside, if it is lined in a colour of its own
uniform float weave_tile = 0.05; // metres
uniform float weave : hint_range(0.0, 2.0) = 0.5;
uniform float rough : hint_range(0.0, 1.0) = 0.82;
uniform float second_rough : hint_range(0.0, 1.0) = 0.82;
uniform float gloss : hint_range(0.0, 1.0) = 0.25;
uniform float fuzz : hint_range(0.0, 2.0) = 0.35;
uniform float under : hint_range(-0.1, 0.2) = 0.045;

void vertex() {
	rest = CUSTOM0;
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
		// w: how many centimetres a layer lies before the one under it, over 1
		POSITION.z = depth_behind(PROJECTION_MATRIX, view, under - (rest.w - 1.0) * 0.01) * POSITION.w;
	}
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	vec3 mask = texture(mask_map, UV).rgb;
	float own_light = mix(1.0, mask.r, shade);
	vec2 tile = UV2 / weave_tile;
	vec3 fine = texture(weave_map, tile).rgb * 2.0 - 1.0;
	vec3 bent = texture(normal_map, UV).rgb;
	bent.xy = bent.xy * 2.0 - 1.0;
	bent.xy = bent.xy * bump + fine.xy * weave;
	NORMAL_MAP = vec3(clamp(bent.xy, vec2(-1.0), vec2(1.0)) * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	vec3 col = mix(tint, second, mask.g);
	if (printed > 0) {
		bool dots = printed == 1 || printed == 4;
		vec2 at = UV2 / (printed == 1 ? 0.022 : printed == 4 ? 0.0125 : printed == 2 ? 0.009 : 0.030);
		vec2 cell = vec2(fract(at.x + 0.5 * mod(floor(at.y), 2.0)), fract(at.y)) - 0.5;
		float far = dots ? length(cell) - 0.17 : abs(printed == 2 ? fract(at.x) - 0.5 : cell.y) - (printed == 2 ? 0.14 : 0.20);
		float soft = max(fwidth(printed == 3 ? at.y : at.x), 0.02);
		float plain = dots ? 0.091 : printed == 2 ? 0.28 : 0.40; // of the cloth: from afar the print is one even colour
		col = mix(col, print_tint, mix(1.0 - smoothstep(-soft, soft, far), plain, smoothstep(0.35, 1.0, soft)) * (1.0 - mask.g));
	}
	col *= 1.0 - 0.34 * mask.b;
	bool lined = !FRONT_FACING && lining.a > 0.5;
	if (lined) {
		col = lining.rgb;
	}
	// dyed cloth is a little deeper where light goes back and forth between folds
	col = mix(col * col / max(max(col.r, max(col.g, col.b)), 0.05), col, mix(0.45, 1.0, own_light));
	col *= mix(0.965, 1.02, n.x);
	float low = smoothstep(mud_line, 0.0, rest.y);
	float dirt = clamp(smoothstep(0.66 - low * 0.62, 1.0 - low * 0.42, n.x * 0.7 + n.y * 0.4) + low * low * 0.35, 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.55, 1.15, n.y), dirt);
	float wet = damp * mix(0.6, 1.0, n.x);
	col *= mix(1.0, 0.5, wet);
	float inside = FRONT_FACING || lined ? 1.0 : 0.82;
	ALBEDO = (col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, own_light, 0.55) * inside;
	AO = own_light * inside;
	AO_LIGHT_AFFECT = 0.45;
	ROUGHNESS = clamp(mix(mix(mix(rough, second_rough, mask.g), 0.97, dirt * 0.7), 0.3, wet * 0.8), 0.05, 1.0);
	SPECULAR = gloss;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO *= (1.0 + edge * fuzz) * charred(n);
	EMISSION = burning(n);
}
