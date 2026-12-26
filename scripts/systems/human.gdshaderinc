// What the textured people of tools/build_humans.py wear (C-BODY): photographed cloth, leather and skin from the
// glb, with the valley's dirt drawn over it. CUSTOM0.xyz is the resting place of the vertex in metres, so dirt and
// wear never swim over a moving limb; CUSTOM0.w is the light baked for the dressed figure (folds, hood, armpits).
// Instance uniforms are the ones cast.gdshader has, so whatever fades or burns a figure works on these too.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float lift : hint_range(0.2, 3.0) = 1.0;
uniform float bump : hint_range(0.0, 3.0) = 1.0;
uniform vec3 grime_colour : source_color = vec3(0.21, 0.175, 0.135);
uniform float grime : hint_range(0.0, 1.0) = 0.45;
// height in metres below which the road has got into the cloth
uniform float mud_line : hint_range(0.0, 2.0) = 0.62;
uniform float damp : hint_range(0.0, 1.0) = 0.0;
uniform float shade : hint_range(0.0, 1.0) = 0.85;
// how much of the sun comes back off the ground and the air into a figure's own shadow side
uniform float bounce : hint_range(0.0, 0.5) = 0.08;
// how far light creeps round the edge into the shadow, and in what colour
uniform float wrap : hint_range(0.0, 0.6) = 0.1;
uniform vec3 wrap_colour : source_color = vec3(1.0);
// what another garment covers is not drawn, so it cannot come through: nearer the middle than x, between y and z
uniform vec3 tucked = vec3(0.0);
#include "res://scripts/systems/burn.gdshaderinc"
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform float hurt : hint_range(0.0, 1.0) = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0;

varying vec4 rest;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// x broad blotches, y fine grain
vec2 dirt_noise(vec3 p) {
	return vec2(noise3(p * 5.1) * 0.6 + noise3(p * 13.0) * 0.4, noise3(p * 55.0) * 0.6 + noise3(p * 140.0) * 0.4);
}

float gone(vec2 n) {
	return n.x * 0.75 + n.y * 0.25;
}

vec3 burning(vec2 n) {
	vec3 glow = vec3(0.0);
	if (heat > 0.001) {
		glow = burn_veins(abs(noise3(rest.xyz * 9.0) - 0.5), smoothstep(0.36, 0.62, noise3(rest.xyz * 2.7 + 5.0)), heat);
	}
	if (fade > 0.001) {
		glow += burn_rim(gone(n) - fade * 1.05);
	}
	return glow;
}

// how black the fire has made it
float charred(vec2 n) {
	return fade > 0.001 ? burn_char(gone(n) - fade * 1.05) : 1.0;
}

// Where a point stands in the depth buffer when it is drawn as if it were `by` metres further off: what is worn under
// something else never comes through it. Only for cameras; a shadow map asks nobody who is on top.
float depth_behind(mat4 projection, vec3 view, float by) {
	vec4 far = projection * vec4(view * (1.0 + by / max(length(view), 0.05)), 1.0);
	return far.z / far.w;
}

// Burley and GGX as the engine has them, and two things more: light that wraps a little round the edge, and the sun
// thrown back by the ground. The second is asked of the sun alone and not of its shadow map, so somebody standing
// against the light keeps a face; by night, with no sun, it is nothing.
#ifndef OWN_LIGHT
#ifndef GLINT
#define GLINT 1.0
#endif
void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = clamp(nl, 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	vec3 h = normalize(VIEW + LIGHT);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float graze = 2.0 * lh * lh * ROUGHNESS - 0.5;
	float burley = (1.0 + graze * pow(1.0 - nv, 5.0)) * (1.0 + graze * pow(1.0 - lit, 5.0));
	float soft = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 round = mix(wrap_colour * soft, vec3(1.0), lit) * soft;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(round, vec3(lit * burley), lit) / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		float high = 0.45 + 0.55 * clamp((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y, 0.0, 1.0);
		// what comes back has been over grass and stone: most of the evening red is out of it
		vec3 back = mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), 0.65);
		DIFFUSE_LIGHT += back * vec3(1.0, 0.97, 0.9) * bounce * high * (0.75 - 0.35 * up) * (1.0 - lit * ATTENUATION) / PI;
	}
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float g = 0.5 / max(mix(2.0 * lit * nv, lit + nv, a), 0.0001);
	vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
	vec3 fresnel = f0 + (clamp(50.0 * f0.g, METALLIC, 1.0) - f0) * pow(1.0 - lh, 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lit * (a * a / (PI * d * d)) * g * fresnel * SPECULAR_AMOUNT * GLINT;
}
#endif

// The world is exposed for dark earth and grass: at noon the sun stands at 2.4, where pale skin burns out to white.
// Skin takes less of what is over SUN_FULL, the paler the more; lamps, moon and evening sun are not touched.
uniform float sun_ease : hint_range(0.0, 2.0) = 0.9;
const float SUN_FULL = 0.9;

float eased(vec3 light, vec3 albedo, bool sun) {
	const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
	float over = sun ? max(dot(light, LUMA) / PI - SUN_FULL, 0.0) : 0.0;
	return 1.0 / (1.0 + over * sun_ease * smoothstep(0.04, 0.45, dot(albedo, LUMA)));
}
