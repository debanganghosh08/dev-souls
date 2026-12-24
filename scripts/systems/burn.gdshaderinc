// How a figure and what it holds burn away, shared by every shader that has the instance uniforms `fade` and `heat`.
// `left` is how far a point still is from going: the rim is a thin hot line, red behind it, charred before that.
// The colours are deep on purpose: the tonemapper bleaches anything bright and orange to cream.

vec3 burn_rim(float left) {
	return vec3(1.0, 0.34, 0.055) * smoothstep(0.016, 0.0, left) * 1.7 + vec3(0.85, 0.09, 0.008) * exp(-left * 34.0) * 0.8;
}

float burn_char(float left) {
	return mix(0.05, 1.0, smoothstep(0.0, 0.2, left));
}

// The cracks of a boss in its second rage: `off` is the distance from the middle of a vein, `where` thins them out.
vec3 burn_veins(float off, float where, float heat_now) {
	return (vec3(1.0, 0.33, 0.05) * smoothstep(0.02, 0.0, off) * 2.0 + vec3(0.85, 0.08, 0.006) * smoothstep(0.09, 0.0, off) * 0.7) * where * heat_now;
}
