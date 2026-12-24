shader_type particles;
// The fall of the rain (W-WEATHER). Drops are born in a box over the camera and fall straight along `fall`
// (gravity and wind already in it: a drop is at its end speed long before it is seen). Where one meets the
// height field under it (roofs, ground, water: GPUParticlesCollisionHeightField3D) it ends and a splash is
// born at the surface, not where the step of the simulation happened to leave the drop.

uniform vec3 extents = vec3(14.0, 1.0, 14.0);
uniform vec3 fall = vec3(0.0, -15.0, 0.0);
uniform float vary = 0.22;
uniform float stretch = 0.022;

float rand(inout uint seed) {
	seed = seed * uint(747796405) + uint(2891336453);
	uint word = ((seed >> ((seed >> uint(28)) + uint(4))) ^ seed) * uint(277803737);
	return float((word >> uint(22)) ^ word) / 4294967295.0;
}

void start() {
	uint seed = NUMBER * uint(7919) + RANDOM_SEED + INDEX;
	vec3 at = (vec3(rand(seed), rand(seed), rand(seed)) * 2.0 - 1.0) * extents;
	float speed = 1.0 + (rand(seed) * 2.0 - 1.0) * vary;
	VELOCITY = fall * speed;
	CUSTOM = vec4(rand(seed), 0.0, 0.0, 0.0);
	// The streak's length is the way a drop goes in one exposure.
	float len = length(VELOCITY) * stretch;
	TRANSFORM = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, len, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4((EMISSION_TRANSFORM * vec4(at, 1.0)).xyz, 1.0));
	COLOR = vec4(1.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	if (COLLIDED) {
		mat4 hit = mat4(1.0);
		hit[3].xyz = TRANSFORM[3].xyz + COLLISION_NORMAL * (COLLISION_DEPTH + 0.02);
		emit_subparticle(hit, vec3(0.0), vec4(1.0), vec4(0.0), FLAG_EMIT_POSITION);
		ACTIVE = false;
	}
}
