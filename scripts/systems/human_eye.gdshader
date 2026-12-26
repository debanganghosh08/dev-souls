shader_type spatial;
render_mode cull_back;
#define OWN_LIGHT
#include "res://scripts/systems/human.gdshaderinc"
// A living eye (W23-A): the lid throws its shade on the ball, and a small sharp window of light stands on it wherever
// there is light at all, in the place a painter would put it.
uniform float lid : hint_range(0.0, 1.0) = 0.55;
varying float spark;

void vertex() {
	rest = CUSTOM0;
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float shaded = 1.0 - lid * smoothstep(0.02, 0.42, up) - lid * 0.35 * smoothstep(-0.10, -0.40, up);
	ALBEDO = texture(albedo_map, UV).rgb * tint * lift * shaded * charred(n);
	vec3 back = reflect(-VIEW, NORMAL);
	spark = smoothstep(0.955, 0.975, dot(back, normalize(vec3(-0.30, 0.50, 0.81)))) + 0.25 * smoothstep(0.975, 0.990, dot(back, normalize(vec3(0.34, -0.22, 0.91))));
	ROUGHNESS = 0.10;
	SPECULAR = 0.5;
	EMISSION = burning(n);
}

void light() {
	float nl = clamp((dot(NORMAL, LIGHT) + 0.35) / 1.35, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * nl / PI;
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (pow(clamp(dot(NORMAL, h), 0.0, 1.0), 600.0) * 0.8 + spark * 0.26) * SPECULAR_AMOUNT;
	if (LIGHT_IS_DIRECTIONAL) {
		SPECULAR_LIGHT += LIGHT_COLOR * spark * 0.08;
		DIFFUSE_LIGHT += LIGHT_COLOR * bounce * (1.0 - nl * ATTENUATION) / PI;
	}
}
