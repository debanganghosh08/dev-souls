shader_type spatial;
render_mode cull_back;
#include "res://scripts/systems/human.gdshaderinc"
#include "res://scripts/systems/face.gdshaderinc"
uniform float scatter : hint_range(0.0, 1.0) = 0.22;
// 1 = under a hood: UV2.x then holds the light that is left there
uniform float hooded : hint_range(0.0, 1.0) = 0.0;
// metres by which neck, breast and arms stand back behind whatever is worn over them; face and hands never do
uniform float under : hint_range(0.0, 0.1) = 0.0;
// an arm in a long sleeve is not drawn from the shoulder to here, in metres of the resting figure; 0 = bare
uniform float sleeved = 0.0;
// where the hair begins the skin takes its colour (a = how much): UV2.y is the way to the hair in metres
uniform vec4 hairline : source_color = vec4(0.0);
// over nose and cheeks
uniform float freckles : hint_range(0.0, 1.0) = 0.0;

float freckle(vec3 p) {
	vec2 q = p.xy * 230.0 + sin(p.yx * 700.0) * 0.35;
	vec2 cell = floor(q);
	vec3 r = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5453);
	float dot_ = smoothstep(0.14 + 0.18 * r.z, 0.04, length(q - cell - 0.22 - 0.56 * r.xy)) * step(0.55, fract(r.z * 7.3));
	float where = smoothstep(0.085, 0.030, abs(p.x)) * smoothstep(1.688, 1.712, p.y) * smoothstep(1.775, 1.735, p.y) * smoothstep(0.10, 0.14, p.z);
	return dot_ * where * smoothstep(1.2, 0.5, fwidth(q.x) + fwidth(q.y));
}

void vertex() {
	rest = CUSTOM0;
	// the figures are built in hundredths of a metre
	VERTEX += NORMAL * face_swell(CUSTOM0.xyz) * 0.01;
	// once a shader names POSITION the engine leaves it to it: it must be said for everybody, in the shadow pass too
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (under > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
		POSITION.z = depth_behind(PROJECTION_MATRIX, view, under * smoothstep(1.635, 1.60, rest.y) * smoothstep(0.530, 0.508, abs(rest.x))) * POSITION.w;
	}
}

void fragment() {
	vec2 n = dirt_noise(rest.xyz * 1.7);
	if (fade > 0.001 && gone(n) < fade * 1.05) {
		discard;
	}
	if (sleeved > 0.0 && abs(rest.x) > 0.25 && abs(rest.x) < sleeved) {
		discard;
	}
	if (nose_at.x > 0.5) {
		NORMAL = face_normal(NORMAL, VERTEX, face_swell(rest.xyz));
	}
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 col = texture(albedo_map, UV).rgb * tint * lift;
	if (hairline.a > 0.0) {
		float root = smoothstep(0.019, 0.005, UV2.y + (n.y - 0.5) * 0.008) * smoothstep(1.70, 1.73, rest.y);
		col = mix(col, hairline.rgb, root * hairline.a);
	}
	if (freckles > 0.0) {
		col *= mix(vec3(1.0), vec3(0.74, 0.55, 0.42), freckle(rest.xyz) * freckles);
	}
	// dirt sits in the creases and blotches, thinner than on cloth
	float dirt = clamp(smoothstep(0.42, 0.85, n.x * 0.75 + n.y * 0.3 + (1.0 - rest.w) * 0.25), 0.0, 1.0) * grime * 0.6;
	col = mix(col, col * grime_colour * 2.2, dirt);
	float light = mix(1.0, mix(rest.w, min(rest.w, UV2.x), hooded), shade);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ALBEDO = (col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt) * mix(1.0, light, 0.4) * charred(n);
	AO = light * orm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(mix(orm.g, 0.85, dirt), 0.25, damp * 0.7);
	SPECULAR = 0.42;
	SSS_STRENGTH = scatter;
	EMISSION = burning(n);
}
