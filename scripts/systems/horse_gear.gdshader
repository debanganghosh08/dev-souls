shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Saddle, straps, plates and cloth of the riding horse (tools/build_horse.py). COLOR is the piece's own colour; UV.x is
// how far inside its outline a point lies, so an edge is cut clean here however the hide under it is cut into triangles.

uniform vec3 tint : source_color = vec3(1.0);
uniform float rough = 0.6;
uniform float metal = 0.0;
uniform float weave = 0.0;
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX / max(length(inverse(MODEL_MATRIX)[1].xyz), 0.0001);
}

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	if (UV.x < 0.0 || hash(floor(at * 90.0)) < fade) {
		discard;
	}
	float grain = hash(floor(at * 420.0)) * 0.5 + hash(floor(at * 130.0)) * 0.5;
	float thread = mix(1.0, 0.82 + 0.3 * abs(sin(at.x * 900.0) * sin(at.z * 900.0 + at.y * 900.0)), weave);
	float rim = smoothstep(0.35, 0.0, UV.x);
	ALBEDO = COLOR.rgb * tint * mix(0.82, 1.12, grain) * thread * mix(1.0, 0.6, rim * (1.0 - metal));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = clamp(rough + (grain - 0.5) * 0.2, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = 0.45;
}
