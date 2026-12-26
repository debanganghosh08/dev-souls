shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/human.gdshaderinc"
// Teeth, gums and tongue (W23-A, heroine.mouth): UV.x says which, the light fails quickly behind the lips.
uniform vec3 tooth : source_color = vec3(0.86, 0.82, 0.74);
uniform vec3 gum : source_color = vec3(0.62, 0.27, 0.26);

void vertex() {
	rest = CUSTOM0;
}

void fragment() {
	if (fade > 0.001 && gone(dirt_noise(rest.xyz)) < fade * 1.05) {
		discard;
	}
	vec3 col = mix(tooth, gum, clamp(UV.x + smoothstep(0.75, 1.0, UV.y) * 0.5 * (1.0 - step(0.5, UV.x)), 0.0, 1.0));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = col * rest.w;
	AO = rest.w;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.25;
	SPECULAR = 0.4;
	SSS_STRENGTH = 0.1;
}
