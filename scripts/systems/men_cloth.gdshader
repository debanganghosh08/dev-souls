shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/systems/human.gdshaderinc"
// What the men of tools/build_men.py wear (W30): human_dress.gdshader without its patterns and borders, and with what only rags,
// cloaks and the dead need: a torn edge, holes, a cloak cut off at a height, and its stirring. All of that is 0 for the living.
// how far, in metres, a torn edge (UV2.y is the distance to it) has worn back in tongues and threads
uniform float seams : hint_range(0.0, 1.0) = 0.0;
uniform float fray : hint_range(0.0, 0.2) = 0.0;
uniform float hem : hint_range(0.0, 2.0) = 0.0;
uniform float sway : hint_range(0.0, 0.1) = 0.0;
uniform float holes : hint_range(0.0, 1.0) = 0.0;
uniform float holes_top : hint_range(0.0, 2.0) = 0.96;
uniform float grain = 1.0; // repeats of the cloth in half a metre
uniform float fuzz : hint_range(0.0, 2.0) = 0.35;
uniform float gloss : hint_range(0.0, 1.0) = 0.3;
// metres this layer stands back behind what is worn over it, and what the inside of a skirt stands back behind its front
uniform float under : hint_range(-0.1, 0.2) = 0.0;
uniform float inside_back : hint_range(0.0, 0.5) = 0.0;
// how much a hanging hem stirs, in metres
uniform float stir : hint_range(0.0, 0.05) = 0.008;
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
	if (sway > 0.0) {
		float loose = smoothstep(1.35, 0.4, rest.y);
		float gust = sin(TIME * 1.7 + rest.x * 5.0) * 0.6 + sin(TIME * 2.9 + rest.x * 11.0 + rest.y * 4.0) * 0.4;
		VERTEX += NORMAL * gust * loose * sway * 0.01;
	}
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
	float torn = hem > 0.0 ? min(UV2.y, max(rest.y - hem, 0.0)) : UV2.y;
	if (fray > 0.0 && torn < 0.2) {
		float bite = noise3(vec3(rest.xz * 26.0, 3.0)) * 0.62 + noise3(vec3((rest.x + rest.z * 0.8) * 160.0, rest.y * 14.0, 9.0)) * 0.38;
		if (torn < bite * bite * fray * 1.7) {
			discard;
		}
	} else if (hem > 0.0 && rest.y < hem) {
		discard;
	}
	if (holes > 0.0 && rest.y < holes_top) {
		float worn = noise3(rest.xyz * vec3(13.0, 6.5, 13.0) + 4.0) + noise3(rest.xyz * vec3(90.0, 22.0, 90.0)) * 0.16;
		float gap = 1.02 - holes * 0.42 * smoothstep(holes_top, holes_top - 0.26, rest.y) - worn;
		if (gap < 0.0) {
			discard;
		}
		torn = min(torn, gap * 0.35);
	}
	vec2 uv = UV * grain;
	vec3 orm = texture(orm_map, uv).rgb;
	// a thread that is finer than a few points of the picture would only make waves: there the cloth is plain
	float points = 1.0 / (THREADS * max(max(length(dFdx(uv)), length(dFdy(uv))), 1e-6));
	float weave = smoothstep(2.2, 7.0, points);
	vec3 thread = mix(textureLod(albedo_map, uv, 8.0).rgb, texture(albedo_map, uv).rgb, mix(0.25, 1.0, weave)) * lift;
	float rough = orm.g;
	float metal = orm.b;
	vec3 col = thread * tint;
	col *= mix(0.90, 1.08, n.x);
	float low = smoothstep(mud_line, 0.0, rest.y);
	float dirt = clamp(smoothstep(0.66 - low * 0.62, 1.0 - low * 0.42, n.x * 0.7 + n.y * 0.4) + low * low * 0.35, 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.55, 1.15, n.y), dirt);
	col *= mix(0.70, 1.0, smoothstep(0.0, 0.005 + fray, torn)); // the turned edge
	// a line of stitches holds it, two fingers from the edge
	float seam = seams * smoothstep(0.0016, 0.0006, abs(UV2.y - 0.016)) * smoothstep(0.35, 0.5, abs(fract(UV2.x * 160.0) - 0.5) * 1.4) * smoothstep(3.5, 1.5, length(VERTEX));
	col *= 1.0 - 0.45 * seam;
	float wet = damp * mix(0.6, 1.0, n.x);
	col *= mix(1.0, 0.5, wet);
	float light = mix(1.0, rest.w, shade);
	float inside = FRONT_FACING ? 1.0 : 0.55;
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
