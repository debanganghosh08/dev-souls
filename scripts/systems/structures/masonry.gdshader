shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// The one surface shader of the structure kit: walls, dressed stone, plaster, roofs and timber (G-KIT).
//
// Mapping. A face is projected along its own normal in WORLD space (u along the wall, v down it), so two
// wall modules standing side by side continue the same courses and no seam shows, whatever their yaw. It is one
// projection per face, not a triplanar blend, so each map is fetched once. Turned surfaces (round towers,
// pillars) and timber carry their own UVs in texture units instead.
//
// Vertex colour, written by kit_skin.gd: r = tone of this one stone or board (0.5 neutral), g = height of the
// piece's origin above its site's floor, which puts the damp band on the ground and not on every upper storey,
// b = metres below the top of the piece / 8, a = which texture set and mapping (kit_skin.gd's modes, 0 to 3) with
// the extra moss packed into the fraction. No instance uniform: a village holds more pieces than their buffer.
// In a MultiMesh INSTANCE_CUSTOM.x adds how much higher this copy stands than the first.
//
// Fetches: 3 for the surface, 3 of one small noise. Everything else is arithmetic.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dressed_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dressed_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform float tile = 2.0;            // metres one copy of the masonry image covers
uniform float dressed_tile = 1.6;    // the same for the single-stone / timber set
uniform float normal_strength = 1.0;
uniform float dressed_normal_strength = 1.0;
uniform vec3 tint = vec3(1.0);
uniform vec3 dressed_tint = vec3(1.0);
uniform float saturation = 0.6;
uniform float dressed_saturation = 0.4;
uniform float rough = 0.9;
uniform float macro = 0.32;
uniform float moss = 0.6;
uniform float damp = 0.8;
uniform float streaks = 0.45;
uniform float wear = 0.5;
uniform vec3 moss_dark = vec3(0.035, 0.045, 0.018);
uniform vec3 moss_light = vec3(0.115, 0.125, 0.050);
uniform vec3 soil = vec3(0.070, 0.055, 0.040);

// Share of the sun a face in shade still gets back from the lit ground and walls around it. Without it shaded
// stone sat at a fifth of the brightness of sunlit stone; it follows the sun, so nights stay dark.
uniform float bounce = 0.13;
// 0..1 rain on the stone (W-WEATHER, project.godot [shader_globals]). Dry leaves every pixel as it was.
global uniform float wetness;
// The snowed-in island: x, z and radius as in the area's `biomes` (tests/test_ragged_rock.gd holds them together).
// Snow lies on whatever looks at the sky from above `snow_from` metres, so roofs and wall tops wear it and the
// floor of a hall, which looks up just the same, does not.
uniform vec3 snow_land = vec3(-840.0, 230.0, 160.0);
uniform float snow_from = 1.7;
// The burnt island, held the same way: soot climbs its walls and ash lies where moss would.
uniform vec3 ash_land = vec3(832.0, -560.0, 150.0);

varying vec3 v_world;
varying vec3 v_normal;
varying vec2 v_uv;
varying flat vec3 v_t;
varying flat vec3 v_b;
varying flat float v_own;
varying float v_height;
varying flat float v_mode;
varying flat float v_moss;
// 1 for a piece of a buried room (green of nought, see kit_context.gd): no sun comes back to it and little grows.
varying flat float v_deep;
varying flat float v_snow;
varying flat float v_ash;

vec2 own_shift(float tone) {
	return fract(vec2(tone * 7.31, tone * 13.17));
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_normal = n;
	vec3 ax = normalize(MODEL_MATRIX[0].xyz);
	vec3 t = abs(n.y) > 0.9 ? normalize(ax - n * dot(ax, n)) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 b = cross(n, t);
	float packed = COLOR.a * 4.0;
	v_mode = min(floor(packed), 3.0);
	v_moss = max(1.0 - (packed - v_mode) / 0.97, 0.0);
	bool dressed = v_mode > 0.5 && v_mode < 2.5;
	bool own_uv = v_mode < 1.5;
	// Flat, so a bevel takes the projection of one of its two faces whole instead of a smear between them.
	v_t = t;
	v_b = b;
	v_own = own_uv ? 1.0 : 0.0;
	v_uv = UV * (dressed ? dressed_tile : tile);
	v_deep = COLOR.g < 0.002 ? 1.0 : 0.0;
	v_height = v_world.y - MODEL_MATRIX[3].y + (1.0 - v_deep) * (COLOR.g * 32.0 - 24.0 + INSTANCE_CUSTOM.x);
	v_snow = (1.0 - v_deep) * (1.0 - smoothstep(snow_land.z - 25.0, snow_land.z, distance(MODEL_MATRIX[3].xz, snow_land.xy)));
	v_ash = 1.0 - smoothstep(ash_land.z - 25.0, ash_land.z, distance(MODEL_MATRIX[3].xz, ash_land.xy));
	NORMAL = normalize(NORMAL);
	TANGENT = normalize(t * mat3(MODEL_MATRIX));
	BINORMAL = normalize(b * mat3(MODEL_MATRIX));
}

void fragment() {
	bool dressed = v_mode > 0.5 && v_mode < 2.5;
	float scale = dressed ? dressed_tile : tile;
	vec2 v_map = v_own > 0.5 ? v_uv : vec2(dot(v_world, v_t), -dot(v_world, v_b));
	vec2 uv = v_map / scale;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 col;
	vec3 nm;
	float cavity = 1.0;
	if (dressed) {
		// Every stone reads its own patch of the image, so a row of them is not one long slab.
		vec2 shift = own_shift(COLOR.r);
		if (v_mode < 1.5) {
			shift = vec2(0.0);
		}
		col = textureGrad(dressed_albedo, uv + shift, dx, dy).rgb;
		nm = textureGrad(dressed_normal, uv + shift, dx, dy).rgb;
		col = mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, dressed_saturation) * dressed_tint;
	} else {
		col = textureGrad(albedo_tex, uv, dx, dy).rgb;
		nm = textureGrad(normal_tex, uv, dx, dy).rgb;
		cavity = textureGrad(ao_tex, uv, dx, dy).r;
		col = mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, saturation) * tint;
	}

	// Pale mortar and the odd white stone are held down: they glare in low sun and give the repeat away.
	float pale = dot(col, vec3(0.3, 0.6, 0.1));
	col /= 1.0 + 1.7 * max(pale - 0.2, 0.0);

	vec3 gn = normalize(v_normal);
	float broad = texture(noise_tex, v_map * 0.083 + 0.37).r;
	float fine = texture(noise_tex, v_map * 0.61).r;
	float run = texture(noise_tex, vec2(v_map.x * 0.55, v_map.y * 0.035 + 0.6)).r;
	float upright = 1.0 - smoothstep(0.25, 0.7, abs(gn.y));

	// Tone: slow patches across a whole wall, warm to cold, then each stone's own.
	col *= 1.0 + macro * (broad - 0.5) * 2.0 + 0.22 * (fine - 0.5);
	col *= mix(vec3(1.05, 1.0, 0.93), vec3(0.95, 1.0, 1.05), broad);
	col *= mix(0.74, 1.26, COLOR.r);

	// Wet foot of the wall, ragged along its top edge, with soil splashed on the lowest hand's breadth.
	float ragged = v_height + (fine - 0.5) * 0.9 + (broad - 0.5) * 1.1;
	float foot = damp * (1.0 - smoothstep(0.3, 0.8, -gn.y)); // a ceiling has no foot
	float wet = (1.0 - smoothstep(0.1, 1.7, ragged)) * foot;
	float splash = (1.0 - smoothstep(-0.05, 0.38, v_height + (fine - 0.5) * 0.5)) * foot * (1.0 - 0.6 * v_deep);
	col *= 1.0 - 0.38 * wet;
	col = mix(col, soil * (0.6 + 0.8 * fine), splash * 0.75);

	// Rain runs dark lines down from the top of a wall and loses them two metres on.
	float below = COLOR.b * 8.0;
	float streak = smoothstep(0.48, 0.72, run) * exp(-below * 0.55) * upright * streaks;
	col *= 1.0 - streak;

	// Moss: level faces first, then joints, then wherever it is wet. The noise decides, not a gradient.
	float level = smoothstep(0.35, 0.9, gn.y);
	float grow = 0.05 + level * 0.45 + wet * 0.55 + v_moss * 0.5 + (1.0 - cavity) * 0.3 + (broad - 0.5) * 1.1 + (fine - 0.5) * 0.9;
	float mossy = smoothstep(0.42, 0.78, grow) * moss * (1.0 - 0.85 * v_deep) * (1.0 - 0.8 * v_snow);
	col = mix(col, mix(mix(moss_dark, moss_light, fine * 0.8 + 0.4 * (cavity - 0.4)), vec3(0.05, 0.047, 0.05), v_ash), mossy);

	// Soot: heavy and ragged at the foot, in tongues above it, thin at the top.
	if (v_ash > 0.0) {
		float tongue = smoothstep(0.25, 0.75, run + (broad - 0.5) * 0.7 - v_height * 0.06);
		col = mix(col, vec3(0.030, 0.027, 0.026) * (0.7 + 0.6 * fine), v_ash * clamp(0.38 + 0.5 * tongue, 0.0, 0.88) * (1.0 - 0.5 * v_deep));
	}

	// Worn arrises: the bevels are the only places where the normal turns fast, so curvature finds them.
	float turn = length(fwidth(v_normal)) / max(length(fwidth(v_world)), 0.0005);
	float near = 1.0 - smoothstep(12.0, 40.0, length(VERTEX));
	float edge = smoothstep(5.0, 22.0, turn) * near * wear * (0.35 + 0.65 * fine) * (1.0 - mossy) * (1.0 - 0.7 * wet);
	col = mix(col, col * 1.3 + 0.006, edge);

	// Rain: whatever looks at the sky is soaked, an upright wall less and in patches, a ceiling and a buried
	// room not at all.
	float rained = wetness * (1.0 - v_deep) * mix(0.4, 1.0, smoothstep(0.0, 0.6, gn.y)) * (1.0 - smoothstep(0.3, 0.8, -gn.y)) * (0.65 + 0.7 * broad);
	col *= 1.0 - 0.36 * rained;

	// Snow: thick on the flat, thinner down a pitch, where the slates' own relief breaks its edge.
	float snowed = 0.0;
	if (v_snow > 0.0) {
		float lies = gn.y + (broad - 0.5) * 0.5 + (fine - 0.5) * 0.35 + (cavity - 0.7) * 0.25;
		snowed = v_snow * smoothstep(0.42, 0.62, lies) * smoothstep(snow_from, snow_from + 0.5, v_height);
		col = mix(col, vec3(0.62, 0.65, 0.70) * (0.92 + 0.16 * fine), snowed);
	}

	ALBEDO = col;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = (dressed ? dressed_normal_strength : normal_strength) * (1.0 - 0.45 * mossy) * (1.0 - 0.75 * snowed);
	ROUGHNESS = clamp(rough + 0.12 * (fine - 0.5) - 0.32 * wet * (1.0 - mossy) - 0.42 * rained * (1.0 - 0.6 * mossy) - 0.12 * streak + 0.1 * mossy + 0.3 * snowed, 0.3, 1.0);
	SPECULAR = 0.32;
	// Mild on the ambient, plain on the sun: a wall in shade has to stay readable.
	AO = mix(1.0, cavity, 0.4);
	AO_LIGHT_AFFECT = 0.6;
}

void light() {
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		lit += (1.0 - v_deep) * bounce * (0.7 + 0.3 * dot(NORMAL, VIEW)); // leans on the eye, so relief still reads in the shade
	}
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
	float shine = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), mix(90.0, 6.0, ROUGHNESS));
	SPECULAR_LIGHT += shine * (1.05 - ROUGHNESS) * 0.35 * lit * SPECULAR_AMOUNT * LIGHT_COLOR / PI;
}
