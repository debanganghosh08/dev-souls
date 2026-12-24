shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Cut hay: stalks lying over one another down the side of a stack. UV is metres round and metres down it, COLOR.r how
// weathered the place is, COLOR.g 1 on the loose stalks that stick out.

uniform vec3 straw : source_color = vec3(0.50, 0.425, 0.30);
uniform vec3 old : source_color = vec3(0.33, 0.305, 0.265);
uniform vec3 gap : source_color = vec3(0.10, 0.078, 0.052);

varying float down;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// one layer of stalks, turned by `a`: x how high its stalk stands, y the stalk's own number
vec2 stalks(vec2 p, float a, float across) {
	p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
	p.x += noise(p * vec2(3.0, 2.2)) * 0.05;
	float n = floor(p.x * across);
	float piece = p.y * 3.1 + hash(vec2(n, 3.0)) * 9.0;
	float own = hash(vec2(n, floor(piece)));
	float side = abs(fract(p.x * across) - 0.5) * 2.0;
	return vec2((1.0 - side * side) * step(0.55, own) * (0.45 + 0.55 * own), own);
}

void fragment() {
	float near = clamp(1.0 + VERTEX.z / 22.0, 0.0, 1.0);
	vec2 p = UV;
	float h = 0.0;
	float own = 0.5;
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		vec2 s = stalks(p + k * 1.73, (hash(vec2(k, 1.0)) - 0.5) * 1.5, 62.0 + k * 13.0);
		float lies = s.x * (0.55 + 0.11 * k);
		if (lies > h) {
			h = lies;
			own = s.y;
		}
	}
	// handfuls, as they were forked up
	float hand = noise(p * vec2(13.0, 3.6) + noise(p * 4.0) * 2.0);
	float broad = noise(p * 2.3) * 0.6 + noise(p * 6.1) * 0.4;
	h = mix(0.62, h, 0.25 + 0.75 * near);
	vec3 c = mix(straw, old, clamp(COLOR.r * 0.75 + (broad - 0.5) * 0.9, 0.0, 1.0));
	c *= mix(0.45, 1.3, mix(0.5, own, near)) * mix(0.8, 1.12, broad) * mix(0.55, 1.25, hand);
	c = mix(gap, c, smoothstep(0.0, 0.55, h));
	c = mix(c, mix(straw, old, COLOR.r) * mix(0.45, 1.25, COLOR.b), COLOR.g);
	// a wisp is lit as the side it lies on, whichever way its one triangle faces
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float bump = (h * 0.014 * near + hand * 0.05) * (1.0 - COLOR.g);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	NORMAL = normalize(max(abs(det), 1e-9) * n - sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2) * 0.8);
	ALBEDO = c;
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
	BACKLIGHT = c * 0.12;
	AO = mix(0.55, 1.0, smoothstep(0.0, 0.5, h));
	AO_LIGHT_AFFECT = 0.3;
}
