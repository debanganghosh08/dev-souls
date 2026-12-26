// A face of one's own (face_shape.gd): the same head, with nose, cheeks, jaw and brow drawn in or let out along the
// skin. Whatever lies on the face (brows, beard) asks the same question and moves with it. Every number is -1..1.
// Places are measured from the tip of the nose in the resting figure, x to either side.
uniform vec2 nose_at = vec2(0.0); // its height and depth in metres; 0 = the head as it was built
uniform vec3 face_nose = vec3(0.0); // tip, bridge, wings
uniform vec4 face_side = vec4(0.0); // cheeks, cheekbones, jaw, chin
uniform float face_brow = 0.0;

float face_bell(vec3 q, vec3 at, vec3 wide) {
	vec3 d = (q - at) / wide;
	return exp(-dot(d, d));
}

// how far out of the built head this place stands, in metres
float face_swell(vec3 p) {
	if (nose_at.x < 0.5) {
		return 0.0;
	}
	vec3 q = vec3(abs(p.x), p.y - nose_at.x, p.z - nose_at.y);
	if (dot(q, q) > 0.032) {
		return 0.0;
	}
	float out_by = 0.0042 * face_nose.x * face_bell(q, vec3(0.0, 0.001, -0.004), vec3(0.013, 0.012, 0.014));
	out_by += 0.0036 * face_nose.y * face_bell(q, vec3(0.0, 0.022, -0.012), vec3(0.009, 0.012, 0.014));
	out_by += 0.0034 * face_nose.z * face_bell(q, vec3(0.014, -0.003, -0.016), vec3(0.008, 0.009, 0.010));
	out_by += 0.0075 * face_side.x * face_bell(q, vec3(0.046, -0.026, -0.052), vec3(0.022, 0.026, 0.034));
	out_by += 0.0050 * face_side.y * face_bell(q, vec3(0.056, 0.010, -0.050), vec3(0.018, 0.013, 0.026));
	out_by += 0.0080 * face_side.z * face_bell(q, vec3(0.058, -0.052, -0.088), vec3(0.028, 0.022, 0.036));
	out_by += 0.0075 * face_side.w * face_bell(q, vec3(0.0, -0.064, -0.030), vec3(0.022, 0.015, 0.022));
	out_by += 0.0042 * face_brow * face_bell(vec3(sqrt(q.x * q.x + 0.0001), q.yz), vec3(0.018, 0.064, -0.024), vec3(0.034, 0.010, 0.020));
	// the lips are two edges lying on each other, and would part: every head has them at this height
	float mouth = smoothstep(0.018, 0.007, abs(p.y - 1.680)) * smoothstep(0.046, 0.030, q.x) * smoothstep(-0.075, -0.055, q.z);
	return out_by * (1.0 - mouth);
}

// The normal of a surface that stands `h` metres out of the one it was given.
vec3 face_normal(vec3 n, vec3 at, float h) {
	vec3 across = dFdx(at);
	vec3 up = dFdy(at);
	vec3 a = cross(up, n);
	vec3 b = cross(n, across);
	float area = dot(across, a);
	vec3 slope = sign(area) * (dFdx(h) * a + dFdy(h) * b);
	return normalize(max(abs(area), 1e-9) * n - slope);
}
