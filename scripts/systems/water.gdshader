shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Water (W14; rewritten G-LIGHT). No texture and no normal map, so it can never be a missing asset (D-005).
// Three layers of gradient noise with analytic slopes make the surface normal, and the small ones fade with
// distance so far water is a calm sheet and not a crawl of white lines. What lies under the surface is read
// from the screen, bent by the ripple and absorbed with depth, so a bank slides into the dark instead of
// ending at an edge. A broken line of foam sits where the water is a hand deep.

uniform vec3 shallow_colour : source_color = vec3(0.17, 0.25, 0.23);
uniform vec3 deep_colour : source_color = vec3(0.022, 0.048, 0.058);
uniform float depth_fade = 2.6;        // metres of water over which the bed disappears
uniform float wave_scale = 0.55;       // middle ripples per metre
uniform float wave_speed = 0.22;
uniform float wave_strength = 0.26;
uniform float surface_roughness = 0.06;
uniform float edge_softness = 0.35;    // metres of fade where the water meets the ground
uniform float refraction = 0.035;
uniform float foam_depth = 0.32;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.45;
// The dry disc (S0-W3): no fragment is drawn within dry_radius metres (world XZ) of dry_centre. Only the
// sea plane sets it (Water._cut_dry_disc): the plane lies under the whole Vale and showed through the
// holes in its terrain. 0, the default every river and pool keeps, cuts nothing.
uniform vec2 dry_centre = vec2(0.0, 0.0);
uniform float dry_radius = 0.0;
// Godot 4 removed the built-in DEPTH_TEXTURE: it is a uniform with a hint now.
uniform sampler2D depth_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_buffer : hint_screen_texture, filter_linear_mipmap, repeat_disable;

varying vec3 world_pos;

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy) * 2.0 - 1.0;
}

// Gradient noise with its slope: x = value, yz = d/dp (Quilez).
vec3 gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	vec2 ga = hash22(i);
	vec2 gb = hash22(i + vec2(1.0, 0.0));
	vec2 gc = hash22(i + vec2(0.0, 1.0));
	vec2 gd = hash22(i + vec2(1.0, 1.0));
	float va = dot(ga, f);
	float vb = dot(gb, f - vec2(1.0, 0.0));
	float vc = dot(gc, f - vec2(0.0, 1.0));
	float vd = dot(gd, f - vec2(1.0, 1.0));
	float v = va + u.x * (vb - va) + u.y * (vc - va) + u.x * u.y * (va - vb - vc + vd);
	vec2 d = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.x * u.y * (ga - gb - gc + gd)
			+ du * (u.yx * (va - vb - vc + vd) + vec2(vb, vc) - va);
	return vec3(v, d);
}

float behind(vec2 uv, mat4 inv_projection) {
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, texture(depth_buffer, uv).r, 1.0);
	return -view.z / view.w;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (dry_radius > 0.0 && distance(world_pos.xz, dry_centre) < dry_radius) {
		discard;
	}
	vec2 p = world_pos.xz;
	float t = TIME * wave_speed;
	float dist = length(VERTEX);
	// Swell, ripple, glitter, skin: each turned from the last so no two share an axis. All but the swell are drawn
	// out along their crests (`along`), because wind makes ridges; round noise at one size reads as brush strokes.
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	mat2 back = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	vec2 q = turn * p;
	vec2 w = back * p;
	vec2 along = vec2(1.0, 0.42);
	vec3 swell = gnoise(p * wave_scale * 0.31 + vec2(t * 0.8, t * 0.5));
	vec3 mid = gnoise(q * along * wave_scale * 1.9 - vec2(t * 1.3, t * 0.4));
	float near_mid = 1.0 - smoothstep(30.0, 160.0, dist);
	float near_fine = 1.0 - smoothstep(10.0, 55.0, dist);
	float near_skin = 1.0 - smoothstep(3.0, 20.0, dist);
	vec2 slope = swell.yz * 0.13 + ((mid.yz * along) * turn) * 0.24 * mix(0.3, 1.0, near_mid);
	if (near_fine > 0.0) {
		vec3 fine = gnoise(w * along * wave_scale * 5.3 + vec2(-t * 2.3, t * 1.1));
		slope += ((fine.yz * along) * back) * 0.26 * near_fine;
	}
	if (near_skin > 0.0) {
		vec3 skin = gnoise(p * wave_scale * 14.0 + vec2(t * 3.1, -t * 3.7) + mid.yz * 0.4);
		slope += skin.yz * 0.15 * near_skin;
	}
	slope *= wave_strength;
	vec3 n_world = normalize(vec3(-slope.x, 1.0, -slope.y));
	if (!FRONT_FACING) {
		n_world = -n_world;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float surface = -VERTEX.z;
	float under = max(0.0, behind(SCREEN_UV, INV_PROJECTION_MATRIX) - surface);
	// Bend the view of the bed by the ripple; never sample something standing in front of the water.
	vec2 bent = SCREEN_UV + slope * refraction * clamp(under, 0.0, 1.0) * clamp(12.0 / max(1.0, dist), 0.0, 1.0);
	float under_bent = behind(bent, INV_PROJECTION_MATRIX) - surface;
	if (under_bent < 0.05) {
		bent = SCREEN_UV;
		under_bent = under;
	}
	// Water depth, not the length of the slanted ray, is what sets the colour: a grazing view of a shallow
	// ford would otherwise be black.
	float up = clamp(dot(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), vec3(0.0, 1.0, 0.0)), 0.12, 1.0);
	float depth_m = under_bent * mix(up, 1.0, 0.25);
	vec3 passes = exp(-depth_m / max(0.05, depth_fade) * vec3(2.6, 1.7, 1.5));
	vec3 bed = textureLod(screen_buffer, bent, 0.0).rgb;
	vec3 body = mix(shallow_colour, deep_colour, 1.0 - exp(-depth_m / max(0.05, depth_fade)));

	float shore = under * up;
	float foam = 0.0;
	if (shore < foam_depth && dist < 140.0) {
		float foam_noise = gnoise(p * 2.3 + vec2(t * 0.7, -t * 0.5)).x + 0.6 * gnoise(p * 6.1 - vec2(t, t * 0.3)).x;
		foam = (1.0 - smoothstep(0.0, foam_depth, shore)) * smoothstep(-0.05, 0.35, foam_noise) * foam_amount
				* (1.0 - smoothstep(60.0, 140.0, dist));
	}

	ALBEDO = mix(body * (1.0 - passes), vec3(0.62, 0.64, 0.62), foam);
	EMISSION = bed * passes * (1.0 - foam);
	ROUGHNESS = clamp(surface_roughness + 0.05 * (1.0 - near_fine) + 0.12 * smoothstep(20.0, 300.0, dist) + foam * 0.6, 0.02, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ALPHA = clamp(shore / max(0.02, edge_softness), 0.0, 1.0);
}
