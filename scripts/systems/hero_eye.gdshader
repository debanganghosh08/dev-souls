shader_type spatial;
render_mode cull_back;
#define OWN_LIGHT
#include "res://scripts/systems/human.gdshaderinc"
// An eye seen close (W23-A). UV runs from the middle of the iris, 1 at its rim: iris and pupil are drawn here, a little below
// the clear cornea, so they shift as one goes round her. CUSTOM0.w: the shade of the lids. `gaze`: where she looks, in the same measure.
uniform vec3 iris : source_color = vec3(0.36, 0.46, 0.42);
uniform vec3 iris_inner : source_color = vec3(0.52, 0.47, 0.30);
uniform vec3 white : source_color = vec3(0.74, 0.70, 0.685);
uniform float pupil : hint_range(0.1, 0.8) = 0.34;
uniform float shade_least : hint_range(0.0, 1.0) = 0.0; // the lids' shade turns with the ball: not darker than this, or a glance aside shows a smudge
uniform float deep : hint_range(0.0, 1.0) = 0.36;
instance uniform vec2 gaze = vec2(0.0);
varying float spark;

float fibre(float a, float r) {
	float s = 0.0;
	s += noise3(vec3(cos(a) * 9.0, sin(a) * 9.0, r * 1.3)) * 0.5;
	s += noise3(vec3(cos(a) * 24.0, sin(a) * 24.0, r * 2.1 + 7.0)) * 0.5;
	return s;
}

void vertex() {
	rest = CUSTOM0;
	rest.w = mix(shade_least, 1.0, rest.w);
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	vec2 p = UV - gaze;
	float r0 = length(p);
	// into the eye: bent at the cornea, down to the plane of the iris
	vec3 into = refract(-VIEW, NORMAL, 0.75);
	vec2 slip = vec2(dot(into, normalize(TANGENT)), dot(into, normalize(BINORMAL))) / max(-dot(into, NORMAL), 0.3);
	vec2 q = p + slip * deep * smoothstep(1.05, 0.55, r0);
	float r = length(q);
	float a = atan(q.y, q.x);
	float fib = fibre(a, r);
	vec3 ring = mix(iris_inner, iris, smoothstep(pupil + 0.02, pupil + 0.34, r + (fib - 0.5) * 0.22));
	ring *= 0.55 + 0.95 * fib;
	ring *= 1.0 - 0.82 * smoothstep(0.70, 0.99, r); // the dark rim
	ring *= mix(0.65, 1.25, smoothstep(-0.8, 0.9, dot(q, vec2(0.0, -1.0)) * sign(UV.y * 0.0 + 1.0)));
	float edge = max(fwidth(r), 0.02);
	ring = mix(vec3(0.004), ring, smoothstep(pupil - edge, pupil + edge * 1.5, r));
	float vein = smoothstep(0.60, 0.40, abs(noise3(vec3(UV * 2.6, 3.0)) - 0.5) * 9.0) * smoothstep(1.5, 2.6, r0);
	vec3 ball = mix(white, white * vec3(1.0, 0.66, 0.60), clamp(vein * 0.35 + 0.42 * smoothstep(1.6, 3.0, r0), 0.0, 1.0));
	float in_iris = smoothstep(1.05, 0.93, r0);
	float shaded = rest.w * mix(rest.w, 1.0, 0.45);
	ALBEDO = mix(ball * (1.0 - 0.30 * smoothstep(1.30, 1.0, r0)), ring, in_iris) * shaded * charred(n);
	AO = rest.w;
	AO_LIGHT_AFFECT = 0.4;
	vec3 back = reflect(-VIEW, NORMAL);
	spark = smoothstep(0.962, 0.976, dot(back, normalize(vec3(-0.30, 0.42, 0.85)))) * smoothstep(0.45, 0.8, rest.w);
	ROUGHNESS = 0.06;
	SPECULAR = 0.5;
	EMISSION = burning(n);
}

void light() {
	float nl = clamp((dot(NORMAL, LIGHT) + 0.35) / 1.35, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * nl * rest.w / PI;
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (pow(clamp(dot(NORMAL, h), 0.0, 1.0), 900.0) * 0.5 + spark * 0.42) * SPECULAR_AMOUNT;
	if (LIGHT_IS_DIRECTIONAL) {
		SPECULAR_LIGHT += LIGHT_COLOR * spark * 0.05;
		DIFFUSE_LIGHT += LIGHT_COLOR * bounce * (1.0 - nl * ATTENUATION) / PI;
	}
}
