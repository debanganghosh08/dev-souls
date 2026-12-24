shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
#include "res://scripts/systems/human.gdshaderinc"
// Strands are cut out, never blended: they keep their place in the depth buffer and take shadows.
uniform float cut : hint_range(0.0, 1.0) = 0.4;

void vertex() {
	rest = CUSTOM0;
}

void fragment() {
	vec4 tex = texture(albedo_map, UV);
	float light = mix(1.0, rest.w, shade);
	ALBEDO = tex.rgb * tint * lift * mix(1.0, light, 0.6);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_map, 0));
	if (fade > 0.001 && gone(dirt_noise(rest.xyz)) < fade * 1.05) {
		discard;
	}
	AO = light;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
