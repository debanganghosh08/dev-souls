shader_type spatial;
render_mode cull_back;
#include "res://scripts/systems/human.gdshaderinc"
#include "res://scripts/systems/face.gdshaderinc"
uniform float scatter : hint_range(0.0, 1.0) = 0.22;
// 1 = under a hood: UV2.x then holds the light that is left there
uniform float hooded : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	rest = CUSTOM0;
	// the figures are built in hundredths of a metre
	VERTEX += NORMAL * face_swell(CUSTOM0.xyz) * 0.01;
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz * 1.7);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	if (nose_at.x > 0.5) {
		NORMAL = face_normal(NORMAL, VERTEX, face_swell(rest.xyz));
	}
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 col = texture(albedo_map, UV).rgb * tint * lift;
	// dirt sits in the creases and blotches, thinner than on cloth
	float dirt = clamp(smoothstep(0.42, 0.85, n.x * 0.75 + n.y * 0.3 + (1.0 - rest.w) * 0.25), 0.0, 1.0) * grime * 0.6;
	col = mix(col, col * grime_colour * 2.2, dirt);
	float light = mix(1.0, mix(rest.w, min(rest.w, UV2.x), hooded), shade);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ALBEDO = (col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.4) * charred(n);
	AO = light * orm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(mix(orm.g, 0.85, dirt), 0.25, damp * 0.7);
	SPECULAR = 0.42;
	SSS_STRENGTH = scatter;
	EMISSION = burning(n);
}
