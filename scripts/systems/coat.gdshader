shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// The hide of a beast built by tools/build_beasts.py. COLOR is its coat, CUSTOM0 the resting place in metres (w: how long
// the hair is there), CUSTOM1.xyz the way the hair lies at rest, TANGENT the same way carried along by the bones. Drawn
// once as the hide itself, and close by again in a few shells standing further and further out, of which only the hairs
// are kept (coat_look.gd). `hair` 0 makes it hoof, claw, horn and nose; `wet_eye` an eye.

uniform float shell : hint_range(0.0, 1.0) = 0.0;
uniform float hair : hint_range(0.0, 1.0) = 1.0;
uniform float wet_eye : hint_range(0.0, 1.0) = 0.0;
uniform float lift : hint_range(0.3, 3.0) = 0.62;
// how much of its colour the coat keeps: the sun of the vale is warm enough to turn any brown orange
uniform float dye : hint_range(0.0, 1.5) = 0.62;
uniform float grime : hint_range(0.0, 1.0) = 0.35;
uniform vec3 grime_colour : source_color = vec3(0.21, 0.175, 0.135);
// hairs to the metre
uniform float dense = 260.0;
uniform vec3 eye_colour : source_color = vec3(1.0, 0.6, 0.2);
uniform float eye_glow : hint_range(0.0, 8.0) = 0.0;
#include "res://scripts/systems/burn.gdshaderinc"
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform float hurt : hint_range(0.0, 1.0) = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0;

varying vec4 rest;
varying vec3 lie;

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

void vertex() {
	rest = CUSTOM0;
	lie = CUSTOM1.xyz;
	if (shell > 0.0) {
		// the figure is scaled several times over between here and the world
		float metre = 1.0 / max(length(MODEL_MATRIX[1].xyz), 0.0001);
		VERTEX += (NORMAL * shell * 0.62 + normalize(TANGENT) * shell * shell * 0.85) * rest.w * metre;
	}
}

void fragment() {
	// a wing, the skin round an eye: no hair grows there
	float hairy = hair * smoothstep(0.0006, 0.0025, rest.w);
	if (shell > 0.0 && hairy < 0.05) {
		discard;
	}
	vec3 p = rest.xyz;
	vec3 way = normalize(lie + vec3(0.0001));
	float near = clamp(1.0 + VERTEX.z / 16.0, 0.0, 1.0);
	float broad = noise3(p * 7.0) * 0.6 + noise3(p * 17.0) * 0.4;
	float fine = noise3(p * 55.0);
	float gone = broad * 0.75 + fine * 0.25;
	if (fade > 0.001 && (shell > 0.0 || gone < fade * 1.05)) {
		discard;
	}
	// drawn out along the way it lies: locks, and the hairs in them
	float along = dot(p, way);
	vec3 across = p - way * along;
	float lock = noise3(across * dense * 0.22 + way * along * 16.0);
	float strand = noise3(across * dense + way * along * 34.0);
	if (shell > 0.0 && noise3(p * dense) * 0.72 + lock * 0.4 < mix(0.42, 0.86, shell)) {
		discard;
	}
	vec3 coat = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * lift;
	coat = mix(vec3(dot(coat, vec3(0.3, 0.55, 0.15))), coat, dye);
	coat *= mix(0.78, 1.2, broad);
	// dark at the root, paler where the light gets at the tips
	coat *= mix(1.0, mix(0.62, 1.32, lock * 0.55 + strand * 0.45 * mix(0.4, 1.0, near)) * mix(0.8, 1.22, shell), hairy);
	float low = smoothstep(0.42, 0.0, p.y);
	float dirt = clamp(smoothstep(0.72 - low * 0.55, 1.0 - low * 0.3, broad * 0.7 + fine * 0.4), 0.0, 1.0) * grime;
	coat = mix(coat, grime_colour * 0.7 * mix(0.7, 1.2, fine), dirt * (1.0 - wet_eye));

	// the locks stand out of the hide
	float h = (lock * 0.0035 + strand * 0.0011 * near) * hairy;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(max(abs(det), 1e-9) * n - grad * mix(0.3, 0.8, near));

	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	coat = mix(coat, coat * 1.5 + 0.012, edge * 0.55 * hairy);
	ROUGHNESS = mix(mix(0.5, 0.82, hairy), 0.06, wet_eye);
	SPECULAR = mix(mix(0.45, 0.28, hairy), 0.7, wet_eye);
	// light comes a little way through hair, and a long way through a wing
	BACKLIGHT = coat * (0.35 * hairy + 1.6 * (hair - hairy));
	AO = mix(1.0, mix(0.62, 1.0, max(shell, lock)), hairy * near);
	AO_LIGHT_AFFECT = 0.35;
	ALBEDO = coat * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt;

	vec3 glow = eye_colour * eye_glow * wet_eye;
	if (heat > 0.001) {
		glow += burn_veins(abs(noise3(p * 9.0) - 0.5), smoothstep(0.36, 0.62, noise3(p * 2.7 + 5.0)), heat);
	}
	if (fade > 0.001) {
		glow += burn_rim(gone - fade * 1.05);
		ALBEDO *= burn_char(gone - fade * 1.05);
	}
	EMISSION = glow;
}
