shader_type spatial;
// Hung and stretched cloth of the kit: a washing line, a market awning, a sack. The weave, the stains and the
// faded folds are worked out here, so no image is needed. UV is in metres of cloth; COLOR.rgb is the dye and
// COLOR.a how freely that point swings in the wind (0 where it is tied).
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform float weather_wind;
global uniform float wetness;
uniform float threads = 260.0;

varying float swing;
varying vec3 dye;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	swing = COLOR.a;
	dye = COLOR.rgb;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.3 + at.x * 0.9 + at.z * 0.7;
	float gust = (sin(t) + 0.5 * sin(t * 2.3 + at.x * 3.0)) * 0.045 * clamp(weather_wind, 0.3, 2.5);
	VERTEX += NORMAL * gust * swing;
}

void fragment() {
	float seen = clamp(1.0 - fwidth(UV.x * threads) * 0.6, 0.0, 1.0);
	vec2 cell = UV * threads;
	float over = step(0.5, fract((floor(cell.x) + floor(cell.y)) * 0.5));
	vec2 round_ = abs(fract(cell) - 0.5) * 2.0;
	float thread = mix(1.0 - round_.x * round_.x, 1.0 - round_.y * round_.y, over);
	float slub = value_noise(vec2(UV.x * 9.0, UV.y * 180.0)) * 0.5 + value_noise(vec2(UV.x * 180.0, UV.y * 9.0)) * 0.5;
	float stain = value_noise(UV * 2.3 + 7.0) * 0.6 + value_noise(UV * 7.1) * 0.4;
	vec3 c = dye * mix(1.0, 0.72 + 0.42 * thread, seen) * (0.86 + 0.28 * slub);
	c *= mix(0.68, 1.08, smoothstep(0.18, 0.62, stain));
	ALBEDO = c * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.95, 0.6, wetness);
	SPECULAR = 0.2;
	BACKLIGHT = dye * 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
