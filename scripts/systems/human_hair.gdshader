shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
#include "res://scripts/systems/human.gdshaderinc"
#include "res://scripts/systems/face.gdshaderinc"
// Strands are cut out, never blended: they keep their place in the depth buffer and take shadows.
uniform float cut : hint_range(0.0, 1.0) = 0.4;
// 1 = brushed and shining
uniform float sheen : hint_range(0.0, 1.0) = 0.0;
// how far the light strands of the sheet stand out, in metres, so that a head of hair does not shine like a helmet
uniform float strands : hint_range(0.0, 0.01) = 0.003;

void vertex() {
	rest = CUSTOM0;
	// the figures are built in hundredths of a metre
	VERTEX += NORMAL * face_swell(CUSTOM0.xyz) * 0.01;
}

void fragment() {
	vec4 tex = texture(albedo_map, UV);
	float light = mix(1.0, rest.w, shade);
	ALBEDO = tex.rgb * tint * lift * mix(1.0, light, 0.6);
	// a beard is a few skins one over the other; UV2.x says how thin this one has got
	ALPHA = tex.a * UV2.x;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_map, 0));
	if (fade > 0.001 && gone(dirt_noise(rest.xyz)) < fade * 1.05) {
		discard;
	}
	AO = light;
	AO_LIGHT_AFFECT = 0.4;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float high = dot(tex.rgb, vec3(0.33)) * strands;
	vec3 across = dFdx(VERTEX);
	vec3 up = dFdy(VERTEX);
	vec3 a = cross(up, NORMAL);
	vec3 b = cross(NORMAL, across);
	float area = dot(across, a);
	vec3 slope = sign(area) * (dFdx(high) * a + dFdy(high) * b);
	NORMAL = normalize(max(abs(area), 1e-9) * NORMAL - slope);
	ROUGHNESS = 0.72 - 0.24 * sheen;
	SPECULAR = 0.25 + 0.20 * sheen;
}
