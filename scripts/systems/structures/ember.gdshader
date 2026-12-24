shader_type spatial;
// Live coals: a black crust that lets the heat out through its cracks, grey with ash where it lies open to the sky and
// red where one coal shelters another. Deep colours only: the tonemapper bleaches bright orange to cream. It lights
// nothing itself; that is FireLight's job.

uniform float strength = 1.0;

varying vec3 at;
varying vec3 up;

vec3 cell(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

// x: distance from the nearest crack, y: a number of that lump's own
vec2 lumps(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float own = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 h = cell(i + g);
				vec3 r = g + h - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					own = h.x;
				} else {
					d2 = min(d2, d);
				}
			}
		}
	}
	return vec2(sqrt(d2) - sqrt(d1), own);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 big = lumps(at * 5.5);
	vec2 fine = lumps(at * 19.0 + 7.0);
	float sky = smoothstep(0.1, 0.85, normalize(up).y);
	// every lump breathes in its own time
	float breath = 0.72 + 0.28 * sin(TIME * (0.5 + big.y * 0.9) + big.y * 40.0);
	float hot = (0.18 + 0.82 * big.y * big.y) * breath * mix(1.0, 0.35, sky);
	float crack = smoothstep(0.13, 0.0, big.x) + smoothstep(0.1, 0.0, fine.x) * 0.5;
	float skin = smoothstep(0.8, 0.0, fine.x) * 0.34;
	float ash = sky * smoothstep(0.25, 0.8, fine.y);
	float near = clamp(1.0 + VERTEX.z / 14.0, 0.0, 1.0);
	vec3 crust = vec3(0.022, 0.018, 0.017) * mix(0.55, 1.35, big.y);
	ALBEDO = mix(crust, vec3(0.24, 0.22, 0.21), ash * 0.6);
	// every lump is a little rounded between its cracks
	float h = (smoothstep(0.0, 0.3, big.x) * 0.012 + smoothstep(0.0, 0.3, fine.x) * 0.0035) * near;
	vec3 n = normalize(NORMAL);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	NORMAL = normalize(max(abs(det), 1e-9) * n - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * 0.8);
	ROUGHNESS = 0.96;
	SPECULAR = 0.15;
	float heat_now = hot * (crack + skin * (1.0 - ash));
	EMISSION = (vec3(0.95, 0.075, 0.006) * heat_now * 1.45 + vec3(1.0, 0.30, 0.035) * heat_now * heat_now * 0.4) * strength;
}
