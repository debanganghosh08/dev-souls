shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The one surface every enemy and every named or unnamed villager of C-CAST wears. The models are flat
// colour without textures; CastLook bakes a colour and a material class per part into the vertices
// (COLOR.rgb is sRGB, COLOR.a the class) and the resting position in metres into CUSTOM0, so weave, dirt,
// rust and scratches are drawn in the pose the body rests in and never swim over a moving limb.

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 grime_colour : source_color = vec3(0.16, 0.13, 0.10);
uniform float grime : hint_range(0.0, 1.0) = 0.45;
uniform float damp : hint_range(0.0, 1.0) = 0.1;
uniform float rust : hint_range(0.0, 1.0) = 0.3;
uniform float rim : hint_range(0.0, 1.0) = 0.35;
uniform float lift : hint_range(0.5, 2.5) = 1.5;
uniform float bump : hint_range(0.0, 2.0) = 1.0;
uniform float eye_glow : hint_range(0.0, 8.0) = 0.0;
uniform vec3 eye_colour : source_color = vec3(1.0, 0.55, 0.2);
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform float hurt : hint_range(0.0, 1.0) = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0;

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 p = rest;
	float broad = noise3(p * 4.3) * 0.6 + noise3(p * 11.0) * 0.4;
	float fine = noise3(p * 46.0);
	if (fade > 0.001) {
		float gone = broad * 0.75 + fine * 0.25;
		if (gone < fade * 1.05) {
			discard;
		}
	}
	// a multisampled edge can carry a colour a hair below zero, and pow() of that is a white hole
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint * lift;
	// nothing in this valley was dyed lately
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.64);
	float kind = COLOR.a;
	float metal = step(0.9, kind);
	float skin = step(0.15, kind) * step(kind, 0.35);
	float leather = step(0.4, kind) * step(kind, 0.6);
	float bone = step(0.65, kind) * step(kind, 0.85);
	float cloth = step(kind, 0.12);
	float near = clamp(1.0 - (-VERTEX.z) / 14.0, 0.0, 1.0);

	// height field for the bump: weave on cloth, pores on leather, dents on iron
	float weave = (sin(p.y * 420.0) * 0.5 + sin((p.x + p.z) * 420.0) * 0.5) * smoothstep(0.55, 0.9, near);
	float h = broad * 0.010 + fine * 0.0022 + cloth * weave * 0.0009 + bone * fine * 0.003;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * n - grad * bump * mix(0.35, 1.0, near));

	vec3 col = base * mix(0.72, 1.22, broad) * mix(0.9, 1.1, fine);
	col *= 1.0 + cloth * weave * 0.09;
	// worn, paler edges of cloth and leather high on the body, soaked and muddy toward the boots
	float low = smoothstep(0.75, 0.0, p.y);
	float dirt = clamp(smoothstep(0.62 - low * 0.5, 0.95 - low * 0.35, broad * 0.75 + fine * 0.35) * 1.2, 0.0, 1.0) * grime;
	col = mix(col, grime_colour * mix(0.7, 1.2, fine), dirt * mix(1.0, 0.45, skin));
	float rusted = metal * rust * smoothstep(0.42, 0.78, broad * 0.7 + fine * 0.4);
	col = mix(col, vec3(0.115, 0.052, 0.026) * mix(0.6, 1.4, fine), rusted);
	float wet = damp * mix(0.7, 1.0, smoothstep(0.3, 0.7, broad));
	col *= mix(1.0, 0.55, wet);

	METALLIC = metal * mix(0.8, 0.15, clamp(rusted + dirt, 0.0, 1.0));
	float rough = mix(mix(mix(0.94, 0.55, skin), 0.68, leather), 0.42 + broad * 0.22, metal);
	rough = mix(rough, 0.85, bone);
	rough = mix(rough, 0.95, clamp(dirt + rusted, 0.0, 1.0) * 0.8);
	ROUGHNESS = mix(rough, 0.22, wet * 0.85);
	SPECULAR = mix(0.35, 0.6, wet);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	RIM = rim;
	RIM_TINT = 0.55;
	// the soft edge that keeps a dark figure off dark ground: a little extra albedo, so it still needs light
	col = mix(col, col * 1.6 + vec3(0.035, 0.037, 0.04), edge * rim);
	ALBEDO = col * (1.0 + hurt * 0.4) + vec3(0.085, 0.02, 0.012) * hurt;

	float cracks = smoothstep(0.055, 0.0, abs(noise3(p * 9.0) - 0.5)) * smoothstep(0.3, 0.7, noise3(p * 2.7 + 5.0));
	vec3 glow = vec3(1.0, 0.30, 0.07) * cracks * heat * 2.6;
	if (fade > 0.001) {
		float gone = broad * 0.75 + fine * 0.25;
		glow += vec3(1.0, 0.62, 0.25) * smoothstep(0.09, 0.0, gone - fade * 1.05) * 1.4;
	}
	// class 0.5 of a part named Eye is painted as bone by CastLook with a pure black colour
	glow += eye_colour * eye_glow * step(length(COLOR.rgb), 0.02) * bone;
	// at night the edge alone still tells a body from the bank behind it
	glow += (base + 0.02) * edge * rim * 0.22;
	EMISSION = glow;
}
