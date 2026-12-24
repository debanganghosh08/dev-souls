shader_type spatial;
render_mode cull_disabled;
// Every weapon, shield and hand light built by tools/build_arms.py (C-ARMS): colour, normal and occlusion-roughness-
// metal sheets from the glb. One surface for the player's hand and for everyone else's: the instance uniforms are the
// ones cast.gdshader and human.gdshaderinc have, so what fades, bruises or heats a figure works on what it holds.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D glow_map : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec3 glow_colour : source_color = vec3(1.0, 0.36, 0.09);
uniform float glow : hint_range(0.0, 20.0) = 0.0;
uniform float bump : hint_range(0.0, 3.0) = 1.0;
// a sky seen in worn steel is dimmer than a real one: some of the metal answers the light as a plain surface would
uniform float polish : hint_range(0.0, 1.0) = 0.78;
// a whole flat of scratched steel must not go white when it happens to catch the sun
uniform float sun_on_steel : hint_range(0.0, 1.0) = 0.6;
// what the ground and the air throw back into the side away from the sun, as on the people who hold these
uniform float bounce : hint_range(0.0, 0.5) = 0.10;
#include "res://scripts/systems/burn.gdshaderinc"
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform float hurt : hint_range(0.0, 1.0) = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0;
global uniform float wetness;

varying vec3 rest;

void vertex() {
	rest = VERTEX;
}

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

void fragment() {
	vec3 burn = vec3(0.0);
	float black = 1.0;
	if (fade > 0.001) {
		float gone = noise3(rest * 13.0) * 0.6 + noise3(rest * 60.0) * 0.4;
		if (gone < fade * 1.05) {
			discard;
		}
		burn = burn_rim(gone - fade * 1.05);
		black = burn_char(gone - fade * 1.05);
	}
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 col = texture(albedo_map, UV).rgb;
	float wet = wetness * (1.0 - orm.b) * 0.8;
	ALBEDO = col * mix(1.0, 0.62, wet) * (1.0 + hurt * 0.35) * black;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(orm.g, 0.24, wetness * 0.6);
	METALLIC = orm.b * polish;
	SPECULAR = 0.4;
	if (heat > 0.001) {
		burn += burn_veins(abs(noise3(rest * 21.0) - 0.5), smoothstep(0.36, 0.62, noise3(rest * 6.0 + 5.0)), heat);
	}
	EMISSION = burn + glow_colour * texture(glow_map, UV).r * glow;
}

// Burley and GGX as the engine has them, and the sun thrown back by the ground (see human.gdshaderinc).
void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = clamp(nl, 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	vec3 h = normalize(VIEW + LIGHT);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float graze = 2.0 * lh * lh * ROUGHNESS - 0.5;
	float burley = (1.0 + graze * pow(1.0 - nv, 5.0)) * (1.0 + graze * pow(1.0 - lit, 5.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit * burley * (1.0 - METALLIC) / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		float high = 0.45 + 0.55 * clamp((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * vec3(1.0, 0.95, 0.86) * bounce * high * (0.75 - 0.35 * up) * (1.0 - lit * ATTENUATION) * (1.0 - 0.6 * METALLIC) / PI;
	}
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float g = 0.5 / max(mix(2.0 * lit * nv, lit + nv, a), 0.0001);
	vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
	vec3 fresnel = f0 + (clamp(50.0 * f0.g, METALLIC, 1.0) - f0) * pow(1.0 - lh, 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lit * (a * a / (PI * d * d)) * g * fresnel * SPECULAR_AMOUNT * mix(1.0, sun_on_steel, METALLIC);
}
