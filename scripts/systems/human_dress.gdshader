shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/human.gdshaderinc"
// The dresses of tools/build_women.py (W23-A): cloth that tiles by the metre, a woven pattern in a second colour, a
// border along the hem, and a skirt that hangs. What a file of that tool carries is said in its header.
uniform float grain = 1.0; // repeats of the cloth in half a metre
uniform float fuzz : hint_range(0.0, 2.0) = 0.35;
uniform float gloss : hint_range(0.0, 1.0) = 0.3;
uniform sampler2D pattern_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float pattern = 0.0; // repeats in half a metre; 0 = plain
uniform vec3 second : source_color = vec3(1.0);
uniform sampler2D trim_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float trim_row = -1.0;
uniform float trim_wide : hint_range(0.0, 0.2) = 0.04;
uniform vec3 trim_colour : source_color = vec3(1.0);
uniform vec3 trim_ground : source_color = vec3(0.2);
uniform float trim_metal : hint_range(0.0, 1.0) = 0.0;
// metres this layer stands back behind what is worn over it, and what the inside of a skirt stands back behind its front
uniform float under : hint_range(-0.1, 0.2) = 0.0;
uniform float inside_back : hint_range(0.0, 0.5) = 0.0;
// how much a hanging hem stirs, in metres
uniform float stir : hint_range(0.0, 0.05) = 0.008;
const float ROWS = 8.0;
const float THREADS = 64.0; // in one repeat of a cloth

vec3 unfold(vec2 e) {
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	if (n.z < 0.0) {
		n.xy = (1.0 - abs(n.yx)) * mix(vec2(-1.0), vec2(1.0), step(vec2(0.0), n.xy));
	}
	return normalize(n);
}

// from the standing figure's own axes (x left, y up, z ahead) to those of its mesh, which lies on its back
vec3 lie(vec3 p) {
	return vec3(p.x, -p.z, p.y);
}

void vertex() {
	rest = CUSTOM0;
	vec3 fall = CUSTOM2.xyz;
	float len = length(fall);
	if (len > 0.002) {
		// the legs carry the point this vertex is held by; from there it is the world that says where down is
		mat3 turn = mat3(MODEL_MATRIX);
		vec3 held = (MODEL_MATRIX * vec4(VERTEX - (NORMAL * CUSTOM1.x + TANGENT * CUSTOM1.y + BINORMAL * CUSTOM1.z) * 0.01, 1.0)).xyz;
		float big = length(turn[0]);
		vec3 side = turn * lie(vec3(fall.x, 0.0, fall.z)) * 0.01;
		vec3 at = held + side + vec3(0.0, fall.y * big * 0.01, 0.0);
		float gust = sin(TIME * 1.3 + rest.x * 7.0 + held.x) * 0.6 + sin(TIME * 2.3 + rest.z * 9.0 + held.z) * 0.4;
		at.xz += normalize(side.xz + vec2(0.0001)) * gust * stir * max(-fall.y, 0.0) * 2.0;
		float ground = MODEL_MATRIX[3].y + 0.012 + 0.02 * smoothstep(0.1, 0.0, rest.y);
		float over = ground - at.y;
		if (over > 0.0) {
			at.y = ground + 0.02 * over;
			at.xz += normalize(side.xz + vec2(0.0001)) * over * 0.55;
		}
		VERTEX = transpose(turn) * (at - MODEL_MATRIX[3].xyz) / (big * big);
		NORMAL = normalize(mix(NORMAL, lie(unfold(vec2(CUSTOM1.w, CUSTOM2.w))), smoothstep(0.02, 0.14, -fall.y)));
		TANGENT = normalize(TANGENT - NORMAL * dot(TANGENT, NORMAL));
		BINORMAL = cross(NORMAL, TANGENT);
	}
	// once a shader names POSITION the engine leaves it to it: it must be said for everybody, in the shadow pass too
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float away = -dot(normalize(MODELVIEW_NORMAL_MATRIX * NORMAL), normalize(view));
		POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
		POSITION.z = depth_behind(PROJECTION_MATRIX, view, under + inside_back * smoothstep(-0.02, -0.40, away)) * POSITION.w;
	}
}

void fragment() {
	if (abs(rest.x) < tucked.x && rest.y > tucked.y && rest.y < tucked.z) {
		discard;
	}
	// behind a neckline the inside of the cloth would stand up as a dark sliver over the shoulder
	if (!FRONT_FACING && UV2.y < 0.05 && rest.y > 1.47 && rest.y < 1.615 && abs(rest.x) < 0.19) {
		discard;
	}
	vec2 n = dirt_noise(rest.xyz);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	vec2 uv = UV * grain;
	vec3 orm = texture(orm_map, uv).rgb;
	// a thread that is finer than a few points of the picture would only make waves: there the cloth is plain
	float points = 1.0 / (THREADS * max(max(length(dFdx(uv)), length(dFdy(uv))), 1e-6));
	float weave = smoothstep(2.2, 7.0, points);
	vec3 thread = mix(textureLod(albedo_map, uv, 8.0).rgb, texture(albedo_map, uv).rgb, mix(0.25, 1.0, weave)) * lift;
	float rough = orm.g;
	float metal = orm.b;
	vec3 colour = tint;
	if (pattern > 0.0) {
		float woven = texture(pattern_map, UV * pattern).r;
		colour = mix(tint, second, woven * 0.92);
		rough -= woven * 0.12;
	}
	vec3 col = thread * colour;
	float high = 0.0;
	if (trim_row >= 0.0 && UV2.y < trim_wide) {
		float v = clamp(UV2.y / trim_wide, 0.02, 0.98);
		vec3 sewn = texture(trim_map, vec2(UV2.x / (trim_wide * 16.0), (trim_row + 1.0 - v) / ROWS), -0.6).rgb;
		col = mix(col, thread * trim_ground, sewn.g);
		col = mix(col, trim_colour * mix(0.62, 1.08, sewn.b), sewn.r);
		rough = mix(rough, mix(0.62, 0.36, trim_metal), sewn.r);
		metal = mix(metal, trim_metal, sewn.r);
		high = sewn.b * sewn.r * 0.0016;
	}
	col *= mix(0.90, 1.08, n.x);
	float low = smoothstep(mud_line, 0.0, rest.y);
	float dirt = clamp(smoothstep(0.66 - low * 0.62, 1.0 - low * 0.42, n.x * 0.7 + n.y * 0.4) + low * low * 0.35, 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.55, 1.15, n.y), dirt);
	col *= mix(0.70, 1.0, smoothstep(0.0, 0.005, UV2.y)); // the turned edge
	float wet = damp * mix(0.6, 1.0, n.x);
	col *= mix(1.0, 0.5, wet);
	float light = mix(1.0, rest.w, shade);
	float inside = FRONT_FACING ? 1.0 : 0.55;
	if (high > 0.0) {
		vec3 across = dFdx(VERTEX);
		vec3 up = dFdy(VERTEX);
		vec3 a = cross(up, NORMAL);
		vec3 b = cross(NORMAL, across);
		float area = dot(across, a);
		NORMAL = normalize(max(abs(area), 1e-9) * NORMAL - sign(area) * (dFdx(high) * a + dFdy(high) * b));
	}
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = bump * weave;
	ALBEDO = (col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.45) * inside;
	AO = light * orm.r * inside;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(mix(mix(rough, 0.97, dirt * 0.7), 0.3, wet * 0.8), 0.05, 1.0);
	SPECULAR = gloss;
	METALLIC = metal * (1.0 - dirt * 0.85);
	// the pile of wool and velvet catches the light along the edge
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO *= (1.0 + edge * fuzz * 1.5) * charred(n);
	EMISSION = burning(n);
}
