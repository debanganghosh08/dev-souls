shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/knight.gdshaderinc"
// Plate, mail, leather and cloth of a suit of armour: one draw for a whole piece.

void vertex() {
	rest = CUSTOM0;
	sheet = floor(UV2.x);
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	Stuff s = stuff_at(UV, sheet);
	vec3 col = s.colour * straight(COLOR.rgb) * tint * lift;
	// where plates rub and hands take hold the metal is bright; where nothing reaches, it is not
	float worn = COLOR.a * smoothstep(0.15, 0.75, n.x * 0.6 + n.y * 0.5) * s.metal;
	float deep = 1.0 - rest.w;
	col *= mix(0.80, 1.12, n.x);
	col = mix(col, col * 1.25 + 0.10 * straight(COLOR.rgb) + 0.05, worn * 0.8);
	float low = smoothstep(mud_line, 0.0, rest.y);
	float dirt = clamp(smoothstep(0.62 - low * 0.45, 1.0 - low * 0.35, n.x * 0.62 + n.y * 0.38 + deep * 0.16) + low * low * 0.3, 0.0, 1.0) * grime * (1.0 - worn);
	// mud and soot stay on metal only where nothing wipes them off
	dirt *= mix(1.0, mix(0.10, 0.75, max(smoothstep(0.12, 0.55, deep), low * 0.7)), s.metal);
	col = mix(col, grime_colour * mix(0.45, 1.0, n.y), dirt * 0.8);
	float light = mix(1.0, rest.w, shade);
	float inside = FRONT_FACING ? 1.0 : 0.45;
	NORMAL_MAP = vec3(s.bend, 1.0);
	NORMAL_MAP_DEPTH = bump;
	float wet = damp * mix(0.6, 1.0, n.x);
	ALBEDO = (col * mix(1.0, 0.6, wet * (1.0 - s.metal)) * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.45) * inside * charred(n);
	AO = light * inside;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(mix(mix(s.rough - 0.08 * worn - polish * s.metal * 0.12, 0.92, dirt * 0.8), 0.25, wet * 0.7), 0.12, 1.0);
	SPECULAR = 0.4;
	METALLIC = s.metal * (1.0 - dirt * 0.8);
	EMISSION = burning(n) + glow_colour * s.fire * glowing * inside * (0.80 + 0.20 * sin(TIME * 1.9 + rest.x * 9.0 + rest.y * 7.0));
}
