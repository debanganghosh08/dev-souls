shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/human.gdshaderinc"
// Cloth and leather. The inside of a sleeve or a hood is the same cloth, darker.
uniform float fuzz : hint_range(0.0, 1.0) = 0.35;
// how far, in metres, a torn edge (UV2.x is the distance to it) has worn back in tongues and threads
uniform float fray : hint_range(0.0, 0.2) = 0.05;
// a cloak: nothing hangs below this height, and its lower part stirs
uniform float hem : hint_range(0.0, 2.0) = 0.0;
uniform float sway : hint_range(0.0, 0.1) = 0.0;
// rags: how much of the cloth is worn through, and from which height down
uniform float holes : hint_range(0.0, 1.0) = 0.0;
uniform float holes_top : hint_range(0.0, 2.0) = 0.96;
// bone: how black the places are that no light was baked into, sockets and the inside of a cage
uniform float hollow : hint_range(0.0, 1.0) = 0.0;
// metal that has lain in the ground: no polish left
uniform float matt : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	rest = CUSTOM0;
	if (sway > 0.0) {
		float loose = smoothstep(1.35, 0.4, rest.y);
		float gust = sin(TIME * 1.7 + rest.x * 5.0) * 0.6 + sin(TIME * 2.9 + rest.x * 11.0 + rest.y * 4.0) * 0.4;
		// the figures are built in hundredths of a metre
		VERTEX += NORMAL * gust * loose * sway * 0.01;
	}
}

void fragment() {
	if (abs(rest.x) < tucked.x && rest.y > tucked.y && rest.y < tucked.z) {
		discard;
	}
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	float torn = hem > 0.0 ? min(UV2.x, max(rest.y - hem, 0.0)) : UV2.x;
	if (torn < 0.2) {
		float along = rest.x * 1.0 + rest.z * 0.8;
		float bite = noise3(vec3(rest.xz * 26.0, 3.0)) * 0.62 + noise3(vec3(along * 160.0, rest.y * 14.0, 9.0)) * 0.38;
		if (torn < bite * bite * fray * 1.7) {
			discard;
		}
	}
	if (holes > 0.0 && rest.y < holes_top) {
		float worn = noise3(rest.xyz * vec3(13.0, 6.5, 13.0) + 4.0) + noise3(rest.xyz * vec3(90.0, 22.0, 90.0)) * 0.16;
		float gap = 1.02 - holes * 0.42 * smoothstep(holes_top, holes_top - 0.26, rest.y) - worn;
		if (gap < 0.0) {
			discard;
		}
		torn = min(torn, gap * 0.35);
	}
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 col = texture(albedo_map, UV).rgb * tint * lift;
	col *= mix(0.78, 1.18, n.x) * mix(0.92, 1.08, n.y);
	float low = smoothstep(mud_line, 0.0, rest.y);
	float dirt = clamp(smoothstep(0.66 - low * 0.62, 1.0 - low * 0.42, n.x * 0.7 + n.y * 0.4) + low * low * 0.35, 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.55, 1.15, n.y) * mix(0.75, 1.0, n.x), dirt);
	col *= mix(0.62, 1.0, smoothstep(0.0, fray + 0.02, torn));
	float wet = damp * mix(0.6, 1.0, n.x);
	col *= mix(1.0, 0.5, wet);
	float light = mix(1.0, rest.w, shade);
	col *= mix(vec3(1.0), mix(vec3(0.10, 0.075, 0.055), vec3(1.0), smoothstep(0.08, 0.62, rest.w)), hollow);
	float inside = FRONT_FACING ? 1.0 : 0.62;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ALBEDO = (col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.45) * inside;
	AO = light * orm.r * inside;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(mix(orm.g, 0.97, max(dirt * 0.7, matt)), 0.3, wet * 0.8);
	SPECULAR = 0.3;
	// mud on a breastplate does not shine
	METALLIC = orm.b * (1.0 - max(dirt * 0.85, matt));
	// loose fibres catch the light along the edge of wool
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO *= (1.0 + edge * fuzz * 1.6) * charred(n);
	EMISSION = burning(n);
}
