shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float glint : hint_range(0.0, 1.0) = 1.0; // of the lamps themselves
#define GLINT glint
#include "res://scripts/systems/human.gdshaderinc"
#include "res://scripts/systems/face.gdshaderinc"
// Brows and lashes of the women (W23-A): too fine to be cut out, so they are laid over the skin softly. They are
// drawn a little nearer than they are, or the skin's own triangles would eat half a brow.
uniform float nearer : hint_range(0.0, 0.02) = 0.006;
uniform float shine : hint_range(0.0, 1.0) = 0.15;
uniform float dense : hint_range(0.0, 2.0) = 1.0;
// towards the nose a brow fades in up to here, in metres from the middle of the face
uniform float inner : hint_range(0.0, 0.05) = 0.0;

void vertex() {
	rest = CUSTOM0;
	VERTEX += NORMAL * face_swell(CUSTOM0.xyz) * 0.01;
	// once a shader names POSITION the engine leaves it to it: it must be said for everybody, in the shadow pass too
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
		POSITION.z = depth_behind(PROJECTION_MATRIX, view, -nearer) * POSITION.w;
	}
}

void fragment() {
	vec4 tex = texture(albedo_map, UV, -0.7);
	if (fade > 0.001 && gone(dirt_noise(rest.xyz)) < fade * 1.05) {
		discard;
	}
	float light = mix(1.0, rest.w, shade);
	ALBEDO = tex.rgb * tint * lift * mix(1.0, light, 0.5);
	ALPHA = clamp(tex.a * dense, 0.0, 1.0) * mix(1.0, smoothstep(inner - 0.017, inner, abs(rest.x)), step(0.001, inner) * 0.75);
	AO = light;
	AO_LIGHT_AFFECT = 0.4;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.8;
	SPECULAR = shine;
}
