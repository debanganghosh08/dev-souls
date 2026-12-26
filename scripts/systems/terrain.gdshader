shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Four surfaces blended by slope and height (see terrain_material.gd for why one shader, not four
// materials). Grass, mud and gravel only appear on gentle ground, so they are mapped planar in world XZ;
// rock lives on steep faces, so it alone is triplanar. Normal maps perturb the WORLD normal along each
// projection's own axes and the result is converted to view space, which keeps the planar and triplanar
// layers in one frame without mesh tangents. The day/night cycle grades colour; what is done here is
// spatial variation only, so no two hectares of the vale look alike (W21-E).
//
// W21-E, the owner's "completely pixelated ... repeating stripes ... one flat green" footage. A 2 m tile
// repeated across a 1024 m field is a stripe generator: every directional feature in the texture lines up
// with every other copy of itself along world X and Z. Three things break it, all in this file:
//   1. Tile breaking (Quilez's "texture repetition" blend): a low-frequency noise picks one of eight
//      ROTATED, offset and slightly rescaled copies of the planar UV per region, and the two neighbouring
//      copies are blended across the region edge. Rotation is the part that kills stripes; an offset alone
//      keeps every feature pointing the same way. Costs one extra fetch per map on the planar layers.
//   2. Macro variation: two octaves of value noise (~60 m and ~16 m) multiply every layer's albedo by
//      1 +- macro_variation, so distant ground is mottled instead of one flat value. ALU only.
//   3. Grass tint variation: grass_tint is still the base, but it is swung between a dry (warm, yellower)
//      and a lush (cooler, greener) multiplier by a ~30 m noise, so the field reads as living ground with
//      patches rather than a mown lawn. Both multipliers sit near luminance 1.0: hue is theirs,
//      brightness is the macro's. ALU only.
// Mud and gravel are now only fetched where their weight is non-zero (the branches are spatially
// coherent), so flat open grass costs 6 fetches where it used to cost 9.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

// 256 x 256 white noise, one texel a lattice point (TerrainMaterial.noise_texture). The ground reads a dozen or
// more octaves of noise a pixel and hashing the four corners of each was a large part of its cost.
uniform sampler2D noise_tex : filter_linear, repeat_enable, hint_default_black;

uniform float uv_scale = 0.5;          // tiles per metre: 0.5 -> one tile every 2 m
uniform float grass_slope_deg = 20.0;  // below this: pure grass (or mud when low)
uniform float gravel_slope_deg = 28.0; // grass -> gravel band
uniform float rock_slope_deg = 36.0;   // gravel -> rock band
uniform float mud_height = -3.4;       // world y under which the wet mud ring begins
uniform float mud_blend = 1.8;
global uniform float wetness;         // 0..1 rain on the ground (W-WEATHER, project.godot [shader_globals])
uniform float normal_strength = 0.8;
// Multiplied into the grass layer's albedo only (not mud, gravel or rock). The shared ground texture is a
// dry aerial grass, and in the Vale the flat ground is meant to read as living meadow between the blades,
// so the owner's "the starting area is not the desert area" is a colour problem as much as a density one.
uniform vec3 grass_tint : source_color = vec3(1.0);
uniform float grass_saturation : hint_range(0.0, 1.0) = 0.5;
// Under the blades there is shade and wet earth, so close by the soil is darker than the field that stands on it;
// from canopy_start to canopy_end, where the blades themselves run out, it takes the colour of their tips instead.
uniform vec3 grass_soil : source_color = vec3(0.82, 0.86, 0.80);
uniform vec3 grass_canopy = vec3(1.12, 1.30, 1.42);
// Mud and gravel seen from across the water: weeds and damp the texture cannot show at that size.
uniform vec3 bare_far = vec3(0.66, 0.70, 0.62);
uniform float canopy_start = 26.0;
uniform float canopy_end = 58.0;
// W21-E knobs. All scales are in METRES (not tiles, not uv units) so none of them can quietly be a
// multiple of the tile: a region or a noise cell that is exactly n tiles wide lines up with the grid it
// is meant to hide. tile_break_metres <= 0 turns the tile breaking off (one sample per map, as before).
uniform float tile_break_metres = 9.0;  // size of one rotation region: a few tiles, never one, never thirty
// G-LIGHT: past far_start metres every layer is read from a copy far_scale times larger, because from there a
// 2 m tile is a honeycomb. rock_strata darkens beds of rock along tilted contour lines, and rock_relief bends
// the rock normal with metre-sized noise so a smooth heightfield face still catches light like broken stone.
uniform float far_start = 14.0;
uniform float far_end = 46.0;
uniform float far_scale = 0.17;
uniform float edge_noise_deg = 9.0;     // how raggedly grass gives way to gravel and rock
uniform float rock_strata : hint_range(0.0, 1.0) = 0.5;
uniform float rock_relief : hint_range(0.0, 2.0) = 0.9;
uniform vec3 rock_tint : source_color = vec3(0.78, 0.79, 0.82);
uniform float rock_lift = 1.5;           // and its brightness: dry stone gives back a quarter of the light, wet earth a tenth
uniform float rock_grey = 0.62;         // how far cliff stone is taken from the scan's brown to the grey of the scanned rocks beside it
uniform vec3 moss_tint : source_color = vec3(0.30, 0.36, 0.24);
uniform float macro_metres = 61.0;      // the slow brightness mottle; a second octave sits at 0.27x
uniform float macro_variation = 0.12;   // +- fraction of albedo the mottle may move
uniform float tint_metres = 31.0;       // size of a dry or lush patch of grass
uniform vec3 grass_tint_dry : source_color = vec3(1.08, 0.99, 0.84);
uniform vec3 grass_tint_lush : source_color = vec3(0.92, 1.02, 1.06);
// The old road, as up to eight segments of the valley polyline (x1, z1, x2, z2). Within road_half metres
// of the line the ground is worn to bare gravel, fading out over road_feather. The grass layer already
// thins along the same line (data/grass/zones_vale.json), but thin grass over green ground is not a road:
// the owner played it and reported "the game has no roads", which was the honest reading. road_count 0
// leaves every area that defines no road looking exactly as it did.
uniform vec4 road_segments[8];
uniform int road_count = 0;
uniform float road_half = 2.5;
uniform float road_feather = 4.0;

// W-GATES biomes: up to six circles of ground with a look of their own (the ash island, the marsh, the pale
// island, the stack the Between stands on), from the area file's material.biomes. Inside a circle the flat
// ground is pulled to `tint` (its texture kept as light and dark), rock is multiplied by `rock`, and three
// effects can be switched on: ember (glowing cracks in burnt ground), snow (lies wherever stone leans back)
// and wet (a dark sheen). biome_count 0 costs one comparison and leaves every pixel exactly as it was.
uniform vec4 biome_circle[6];  // x, z, radius, feather
uniform vec4 biome_tint[6];    // rgb the flat ground is pulled to, a = how far (0..1)
uniform vec4 biome_rock[6];    // rgb multiplier on rock, a = how grey the rock is first made (0..1)
uniform vec4 biome_fx[6];      // ember, snow, wet, unused
uniform int biome_count = 0;
uniform vec3 ember_colour : source_color = vec3(1.0, 0.30, 0.05);
uniform float ember_energy = 3.2;
uniform vec3 snow_colour : source_color = vec3(0.62, 0.65, 0.70);

float road_weight(vec2 p) {
	if (road_count <= 0) {
		return 0.0;
	}
	float best = 1.0e9;
	for (int i = 0; i < road_count; i++) {
		vec2 a = road_segments[i].xy;
		vec2 b = road_segments[i].zw;
		vec2 ab = b - a;
		float len2 = max(0.0001, dot(ab, ab));
		float t = clamp(dot(p - a, ab) / len2, 0.0, 1.0);
		best = min(best, distance(p, a + ab * t));
	}
	return 1.0 - smoothstep(road_half, road_half + road_feather, best);
}

// Hoskins' sin-free hash: no precision cliff on large world coordinates, no sin() in the inner loop.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Smooth value noise in [0, 1], one cell per unit of p.
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	// The filter does the four corners and both mixes in one read.
	return textureLod(noise_tex, (i + f + 0.5) / 256.0, 0.0).r;
}

// Copy number `k` of the planar UV: rotated by k golden angles (eight copies before the cycle repeats,
// none of them axis-aligned), rescaled by up to +-10 %, and offset. `cs` returns (cos, sin) so the
// normal sampled at the rotated UV can be turned back into the world frame.
vec2 variant_uv(vec2 uv, float k, out vec2 cs, out float scale) {
	float angle = k * 2.399963;
	cs = vec2(cos(angle), sin(angle));
	scale = 1.0 + 0.1 * sin(k * 1.7);
	vec2 offset = sin(vec2(3.0, 7.0) * k);
	return vec2(cs.x * uv.x - cs.y * uv.y, cs.y * uv.x + cs.x * uv.y) * scale + offset;
}

// The compressed maps carry x and y only (BC5, tools/pack_textures.py).
vec3 unpack(vec4 n) {
	vec2 xy = n.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// A tangent-space normal read at a UV rotated by +angle lives in the rotated frame; R(-angle) puts its
// xy back along world X and Z, which is what the planar tangent frame below expects.
vec3 unrotate(vec3 n, vec2 cs) {
	return vec3(cs.x * n.x + cs.y * n.y, -cs.y * n.x + cs.x * n.y, n.z);
}

// Copy k of a planar layer, all three maps.
void read_copy(sampler2D albedo_tex, sampler2D normal_tex, sampler2D rough_tex, vec2 uv, vec2 dx, vec2 dy, float k,
		out vec3 albedo, out vec3 normal, out float rough) {
	vec2 cs;
	float scale;
	vec2 at = variant_uv(uv, k, cs, scale);
	vec2 gx = vec2(cs.x * dx.x - cs.y * dx.y, cs.y * dx.x + cs.x * dx.y) * scale;
	vec2 gy = vec2(cs.x * dy.x - cs.y * dy.y, cs.y * dy.x + cs.x * dy.y) * scale;
	albedo = textureGrad(albedo_tex, at, gx, gy).rgb;
	normal = unrotate(unpack(textureGrad(normal_tex, at, gx, gy)), cs);
	rough = textureGrad(rough_tex, at, gx, gy).r;
}

// One planar layer: albedo, tangent normal and roughness at `uv`. With tile breaking on, two rotated
// copies are read and blended by `index` (a low-frequency noise times eight): the integer part picks the
// pair, the fraction mixes them, and the mix is nudged by the albedo difference so the seam hides in
// whichever copy is darker (Quilez). Normal and roughness reuse the albedo's mix weight, so bumps and
// shine always belong to the same copy as the colour under them.
void planar_layer(sampler2D albedo_tex, sampler2D normal_tex, sampler2D rough_tex, vec2 uv, float index,
		out vec3 albedo, out vec3 normal, out float rough) {
	if (tile_break_metres <= 0.0) {
		albedo = texture(albedo_tex, uv).rgb;
		normal = unpack(texture(normal_tex, uv));
		rough = texture(rough_tex, uv).r;
		return;
	}
	float k = floor(index);
	float f = fract(index);
	// Gradients of the unbroken uv, turned with each copy: the copies jump where `index` crosses a whole number,
	// and a gradient taken across the jump reads the smallest mip and draws the seam it is meant to hide.
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	// Most of a region is one copy and nothing else; only the band between two reads both.
	bool use_a = f < 0.78;
	bool use_b = f > 0.22;
	vec3 albedo_a = vec3(0.0);
	vec3 albedo_b = vec3(0.0);
	vec3 normal_a = vec3(0.0, 0.0, 1.0);
	vec3 normal_b = vec3(0.0, 0.0, 1.0);
	float rough_a = 1.0;
	float rough_b = 1.0;
	if (use_a) {
		read_copy(albedo_tex, normal_tex, rough_tex, uv, dx, dy, k, albedo_a, normal_a, rough_a);
	}
	if (use_b) {
		read_copy(albedo_tex, normal_tex, rough_tex, uv, dx, dy, k + 1.0, albedo_b, normal_b, rough_b);
	}
	float w = use_b ? 1.0 : 0.0;
	if (use_a && use_b) {
		w = smoothstep(0.32, 0.68, f - 0.1 * (albedo_a.r + albedo_a.g + albedo_a.b - albedo_b.r - albedo_b.g - albedo_b.b));
	}
	albedo = mix(albedo_a, albedo_b, w);
	normal = mix(normal_a, normal_b, w);
	rough = mix(rough_a, rough_b, w);
}

// The planar layer at both scales, blended by distance. Close ground never pays for the far copy.
void ground_layer(sampler2D albedo_tex, sampler2D normal_tex, sampler2D rough_tex, vec2 uv, float index, float far,
		out vec3 albedo, out vec3 normal, out float rough) {
	if (far < 0.99) {
		planar_layer(albedo_tex, normal_tex, rough_tex, uv, index, albedo, normal, rough);
	} else {
		albedo = vec3(0.0);
		normal = vec3(0.0, 0.0, 1.0);
		rough = 1.0;
	}
	if (far > 0.01) {
		vec2 uv_far = uv * far_scale + vec2(0.37, 0.71);
		albedo = mix(albedo, texture(albedo_tex, uv_far).rgb, far);
		normal = mix(normal, unpack(texture(normal_tex, uv_far)), far);
		rough = mix(rough, texture(rough_tex, uv_far).r, far);
	}
}

// Footpaths (footpaths.gd): how bare feet have worn the ground, one texel per half metre of the whole area. trod_size 0
// is an area nobody has walked.
uniform sampler2D trod_map : filter_linear, repeat_disable;
uniform float trod_size = 0.0;

float trodden(vec2 p) {
	if (trod_size <= 0.0) {
		return 0.0;
	}
	// The edge wanders: grass holds on in tufts, and the earth breaks out past the line in others.
	vec2 stray = vec2(vnoise(p / 1.3 + 3.7), vnoise(p / 1.3 + 47.1)) - 0.5;
	float w = texture(trod_map, (p + stray * 0.7) / trod_size + 0.5).r;
	return smoothstep(0.12, 0.72, w + (vnoise(p / 0.45 + 11.0) - 0.5) * 0.5 * step(0.01, w));
}

float vnoise3(vec3 p) {
	// Three crossed planes instead of a true 3D lattice: continuous in the world, a third of the hashes.
	return (vnoise(p.xy + 3.7) + vnoise(p.yz + 17.3) + vnoise(p.zx + 31.9)) / 3.0;
}

float ridged(vec2 p) {
	float n = 1.0 - abs(vnoise(p) * 2.0 - 1.0);
	return n * n;
}

vec2 plate_centre(vec2 cell) {
	uvec2 u = uvec2(ivec2(cell) + 32768) * uvec2(1597334673u, 3812015801u);
	uint h = (u.x ^ u.y) * 1597334673u;
	return vec2(float(h & 0xffffu), float(h >> 16u)) / 65535.0 * 0.8 + 0.1;
}

// Distance from p to the nearest border between two cells of a scattered lattice: a cracked crust.
float plate_edge(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	vec2 nearest = vec2(0.0);
	float best = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 r = vec2(float(i), float(j));
			r += plate_centre(cell + r) - f;
			float d = dot(r, r);
			if (d < best) {
				best = d;
				nearest = r;
			}
		}
	}
	float edge = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 r = vec2(float(i), float(j));
			r += plate_centre(cell + r) - f;
			vec2 apart = r - nearest;
			if (dot(apart, apart) > 0.0001) {
				edge = min(edge, dot(0.5 * (nearest + r), normalize(apart)));
			}
		}
	}
	return edge;
}

// xy: slope of the ridged field along world x and z. z: its height, 0 in the bottom of a gully.
vec3 gully(vec3 p, float metres) {
	vec2 q = (p.xz + vec2(p.y, -p.y) * 0.22) / metres;
	q += (vnoise(q * 0.6 + 9.1) - 0.5) * 1.2;
	float e = 0.12;
	float c = ridged(q);
	return vec3((ridged(q + vec2(e, 0.0)) - c) / e, (ridged(q + vec2(0.0, e)) - c) / e, c) * vec3(0.35, 0.35, 1.0);
}

// Height of wind-blown snow at p, 0..1: swells some nine metres long with finer ripples lying across the wind.
float snow_height(vec2 p, float fine) {
	vec2 along = vec2(p.x * 0.82 + p.y * 0.57, p.y * 0.82 - p.x * 0.57);
	float bend = vnoise(p / 6.0 + 63.0) * 1.6;
	float swell = vnoise(vec2(along.x / 5.0, along.y / 11.0) + 27.0) * 0.75 + vnoise(p / 2.1 + 14.0) * 0.25;
	return swell * 0.8 + ridged(vec2(along.x / 0.55 + bend, along.y / 2.6)) * 0.2 * fine;
}

// xy: slope of the blown snow along world x and z. z: its height.
vec3 snow_field(vec2 p, float far) {
	float fine = 1.0 - far;
	float e = 0.09 + far * 0.5;
	float c = snow_height(p, fine);
	return vec3(snow_height(p + vec2(e, 0.0), fine) - c, snow_height(p + vec2(0.0, e), fine) - c, 0.0) / e * 0.55 + vec3(0.0, 0.0, c);
}

// One face of the triplanar stone: adds its share of both albedos and the roughness, returns the normal.
vec3 rock_face(vec2 uv, vec2 uv_big, float share, float far, inout vec3 near_sum, inout vec3 far_sum, inout float rough_sum) {
	near_sum += texture(rock_albedo, uv).rgb * share;
	far_sum += texture(rock_albedo, uv_big).rgb * share;
	rough_sum += texture(rock_rough, uv).r * share;
	return mix(unpack(texture(rock_normal, uv)), vec3(0.0, 0.0, 1.0), far) + unpack(texture(rock_normal, uv_big)) * vec3(1.4, 1.4, 0.0);
}

varying vec3 world_pos;
varying vec3 world_normal;
// x: how far down in a joint between blocks, y: the lean of the plain slope under the blocks
varying vec2 crag;

// Which bed of rock a point lies in: tilted, bent, each a few metres thick. The cliffs step in and out along the same
// beds that the stone is shaded by.
float bed_at(vec3 w) {
	return w.y * 0.42 + w.x * 0.05 + (vnoise(w.xz / 23.0) - 0.5) * 5.0 + (vnoise3(w / 3.1) - 0.5) * 1.6;
}

vec3 hash33(vec3 q) {
	q = fract(q * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yxx) * q.zyx);
}

// How far a cliff stands out here, in metres, and how deep in a joint. Blocks as the rock splits: wider than tall,
// each set a little forward or back of its neighbours, on beds that do the same.
vec2 cliff_out(vec3 w) {
	float bed = bed_at(w);
	float step_in = fract(bed);
	float ledge = mix(hash12(vec2(floor(bed), 3.0)), hash12(vec2(floor(bed) + 1.0, 3.0)), smoothstep(0.8, 1.0, step_in));
	vec3 q = vec3(w.x, w.y * 1.35, w.z) / 3.3 + (vnoise3(w / 2.7) - 0.5) * 0.5;
	vec3 i = floor(q);
	vec3 f = q - i;
	float d1 = 9.0;
	float d2 = 9.0;
	float own = 0.0;
	for (int n = 0; n < 27; n++) {
		vec3 g = vec3(float(n % 3), float((n / 3) % 3), float(n / 9)) - 1.0;
		vec3 h = hash33(i + g + 57.0);
		vec3 r = g + h - f;
		float d = dot(r, r);
		if (d < d1) {
			d2 = d1;
			d1 = d;
			own = h.y;
		} else {
			d2 = min(d2, d);
		}
	}
	float seam = 1.0 - smoothstep(0.0, 0.24, sqrt(d2) - sqrt(d1));
	return vec2((ledge - 0.5) * 1.1 + (own - 0.5) * 1.0 - seam * 0.4 + (vnoise3(w / 0.9) - 0.5) * 0.25, seam);
}

// The far ground (Terrain._build_far) is one coarse mesh of the whole world under the same material: it drops out
// of sight inside this circle (x, z, radius), where the streamed chunks stand. Radius 0 is an ordinary chunk.
instance uniform vec3 far_hole = vec3(0.0);

void vertex() {
	if (far_hole.z > 0.0) {
		VERTEX.y -= distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz, far_hole.xy) < far_hole.z ? 300.0 : 1.5;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	crag = vec2(0.0, world_normal.y);
	if (UV2.x > 0.0) { // terrain_cliff.gd's fine cells
		vec3 n = world_normal;
		vec2 here = cliff_out(world_pos);
		if (!IN_SHADOW_PASS) {
			vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001));
			vec3 b = cross(n, t);
			float dt = (cliff_out(world_pos + t * 0.4).x - here.x) / 0.4;
			float db = (cliff_out(world_pos + b * 0.4).x - here.x) / 0.4;
			world_normal = normalize(n - (t * dt + b * db) * UV2.x);
			crag.x = here.y * UV2.x;
		}
		// chunks are neither turned nor scaled
		VERTEX += n * here.x * UV2.x;
		world_pos += n * here.x * UV2.x;
	}
}

void fragment() {
	vec3 n_geo = normalize(world_normal);
	// a ledge on a cliff is still cliff: its lean counts for less than that of the slope it is on
	float slope = degrees(acos(clamp(mix(crag.y, n_geo.y, 0.18), -1.0, 1.0)));
	// What the triangle itself does: normals are smoothed over metres, and at a brow they call a wall half flat. Grass and
	// snow, laid on from above, would run down it in streaks.
	vec3 n_face = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
	n_face *= sign(n_face.y + 0.00001);
	float sheer = n_face.y;
	slope = max(slope, degrees(acos(clamp(sheer, 0.0, 1.0))) - 9.0);
	float view_dist = length(VERTEX);
	float far = smoothstep(far_start, far_end, view_dist);
	if (slope > 8.0) {
		slope += ((vnoise(world_pos.xz / 9.0 + 5.1) - 0.5) + 0.6 * (vnoise(world_pos.xz / 2.3 + 71.0) - 0.5)) * edge_noise_deg
				* smoothstep(8.0, 18.0, slope);
	}
	float w_rock = smoothstep(gravel_slope_deg, rock_slope_deg, slope);
	float w_gravel = smoothstep(grass_slope_deg, gravel_slope_deg, slope) * (1.0 - w_rock);
	float w_mud = (1.0 - smoothstep(mud_height, mud_height + mud_blend, world_pos.y)) * (1.0 - w_rock - w_gravel);
	float w_grass = max(0.0, 1.0 - w_rock - w_gravel - w_mud);
	float w_sum = max(0.0001, w_rock + w_gravel + w_mud + w_grass);
	w_rock /= w_sum;
	w_gravel /= w_sum;
	w_mud /= w_sum;
	w_grass /= w_sum;

	// The road eats into whatever is under it, grass first: a track runs over flat ground, and a wagon
	// never wore a path up a cliff, so it fades out as the slope turns to rock.
	float w_road = road_weight(world_pos.xz) * (1.0 - w_rock);
	w_grass = max(0.0, w_grass - w_road);
	w_mud = max(0.0, w_mud - w_road * 0.5);
	// A footpath is beaten earth with a little grit in it, not gravel.
	float w_trod = trodden(world_pos.xz) * (1.0 - w_rock) * (1.0 - w_road);
	w_grass *= 1.0 - w_trod;
	w_gravel *= 1.0 - w_trod * 0.6;
	w_mud += w_trod * 0.8;
	w_gravel += w_trod * 0.2;
	w_sum = max(0.0001, w_rock + w_gravel + w_mud + w_grass + w_road);
	w_rock /= w_sum;
	w_gravel /= w_sum;
	w_mud /= w_sum;
	w_grass /= w_sum;
	w_road /= w_sum;

	// The noises, in metres. Each scale is offset so no two share a cell grid.
	vec2 p = world_pos.xz;
	float index = vnoise(p / max(0.01, tile_break_metres)) * 8.0;
	float n_macro = vnoise(p / macro_metres + vec2(7.3, 2.9)) * 0.65
		+ vnoise(p / (macro_metres * 0.27) + vec2(41.7, 13.1)) * 0.35;
	float n_tint = vnoise(p / tint_metres + vec2(19.4, 57.8));
	float macro = 1.0 + macro_variation * (n_macro * 2.0 - 1.0);
	vec3 tint = grass_tint * mix(grass_tint_dry, grass_tint_lush, n_tint);

	vec2 uv = p * uv_scale;
	vec3 albedo = vec3(0.0);
	float rough = 0.0;
	// Planar layers share one tangent frame: +X is the texture's u, +Z its v.
	vec3 nm_planar = vec3(0.0);
	vec3 layer_albedo;
	vec3 layer_normal;
	float layer_rough;
	if (w_grass > 0.001) {
		ground_layer(grass_albedo, grass_normal, grass_rough, uv, index, far, layer_albedo, layer_normal, layer_rough);
		// The photo is a dry, yellow field; pull it most of the way to grey before the tint decides its hue.
		albedo += mix(vec3(dot(layer_albedo, vec3(0.3, 0.59, 0.11))), layer_albedo, grass_saturation) * tint
				* mix(grass_soil, grass_canopy, smoothstep(canopy_start, canopy_end, view_dist)) * w_grass;
		rough += layer_rough * w_grass;
		nm_planar += layer_normal * w_grass;
	}
	if (w_mud > 0.001) {
		ground_layer(mud_albedo, mud_normal, mud_rough, uv, index, far, layer_albedo, layer_normal, layer_rough);
		albedo += layer_albedo * mix(vec3(1.0), bare_far, far) * mix(vec3(1.0), vec3(0.80, 0.76, 0.66), w_trod) * w_mud;
		rough += layer_rough * w_mud;
		nm_planar += layer_normal * w_mud;
	}
	float w_gravel_road = w_gravel + w_road;
	if (w_gravel_road > 0.001) {
		ground_layer(gravel_albedo, gravel_normal, gravel_rough, uv, index, far, layer_albedo, layer_normal, layer_rough);
		albedo += layer_albedo * mix(vec3(1.0), bare_far, far) * w_gravel_road;
		rough += layer_rough * w_gravel_road;
		// As before W21-E the road's share of the gravel normal is left out: a worn track is flatter than scree.
		nm_planar += layer_normal * w_gravel;
	}
	vec3 n_world = n_geo + (vec3(1.0, 0.0, 0.0) * nm_planar.x + vec3(0.0, 0.0, 1.0) * nm_planar.y) * normal_strength;

	if (w_rock > 0.001) {
		// Triplanar, and a face that turns away is not read at all: most stone needs one or two of the three.
		vec3 bw = max(pow(abs(normalize(mix(n_geo, n_face, 0.6))), vec3(5.0)) - 0.02, vec3(0.0));
		bw /= max(0.0001, bw.x + bw.y + bw.z);
		// Close: 2.5 m of stone per tile. Far and always underneath: the same stone 18 m wide, for big forms.
		vec3 q = world_pos * uv_scale * 0.8;
		vec3 qf = world_pos * uv_scale * 0.11 + 0.31;
		vec3 rock_near = vec3(0.0);
		vec3 rock_far = vec3(0.0);
		float rock_r = 0.0;
		vec3 rock_perturb = vec3(0.0);
		if (bw.x > 0.0) {
			vec3 nx = rock_face(q.zy, qf.zy, bw.x, far, rock_near, rock_far, rock_r);
			rock_perturb += vec3(0.0, nx.y, nx.x) * bw.x;
		}
		if (bw.y > 0.0) {
			vec3 ny = rock_face(q.xz, qf.xz, bw.y, far, rock_near, rock_far, rock_r);
			rock_perturb += vec3(ny.x, 0.0, ny.y) * bw.y;
		}
		if (bw.z > 0.0) {
			vec3 nz = rock_face(q.xy, qf.xy, bw.z, far, rock_near, rock_far, rock_r);
			rock_perturb += vec3(nz.x, nz.y, 0.0) * bw.z;
		}
		rock_perturb = rock_perturb * normal_strength;
		float far_lum = dot(rock_far, vec3(0.333));
		vec3 rock = mix(rock_near * clamp(0.45 + far_lum * 2.2, 0.5, 1.5), rock_far, far * 0.8);
		// Beds: contour lines tilted and bent, each a few metres thick, darker in the joints between them.
		float bed = bed_at(world_pos);
		float joint = abs(fract(bed) - 0.5) * 2.0;
		float bed_tone = hash12(vec2(floor(bed), 7.0));
		rock *= mix(1.0, (0.72 + 0.5 * bed_tone) * mix(1.0, 0.45, smoothstep(0.80, 0.98, joint)), rock_strata);
		// Gullies: ridged noise stretched down the slope, so faces read as weathered runs and not as dimples.
		vec3 g0 = gully(world_pos, 13.0);
		vec3 g1 = gully(world_pos + 40.0, 5.1);
		// From across the valley the gully crests are thin bright worms on the hills: let them sink away with distance.
		float calm = 1.0 - 0.8 * smoothstep(45.0, 220.0, view_dist);
		g0 = vec3(g0.xy * calm, mix(0.42, g0.z, calm));
		vec3 relief = g0 * 1.0 + g1 * 0.55 * (1.0 - 0.6 * far) * calm;
		rock_perturb -= vec3(relief.x, (fract(bed) - 0.5) * 0.5 * rock_strata, relief.y) * rock_relief;
		rock *= mix(1.0, 0.55 + 0.7 * g0.z, 0.6 * rock_relief);
		rock = mix(rock, vec3(1.0, 0.985, 0.95) * dot(rock, vec3(0.3, 0.59, 0.11)) * 1.25, rock_grey) * rock_lift;
		rock *= rock_tint * (1.0 - 0.55 * crag.x);
		// Moss and lichen hold on where the stone leans back.
		float moss = smoothstep(0.62, 0.95, n_geo.y + (vnoise(world_pos.xz / 11.0) - 0.5) * 0.35 + (vnoise(world_pos.xz / 1.9) - 0.5) * 0.35);
		rock = mix(rock, moss_tint * (0.35 + far_lum * 1.6), moss * 0.6);
		albedo += rock * w_rock;
		rough += rock_r * w_rock;
		n_world = mix(n_world, n_geo + rock_perturb, w_rock);
	}

	// W-GATES biomes. Circles do not overlap in the data; where two ever do, the later one wins by its weight.
	vec3 emission = vec3(0.0);
	float bio_wet = 0.0;
	for (int i = 0; i < biome_count; i++) {
		float bio = 1.0 - smoothstep(biome_circle[i].z - biome_circle[i].w, biome_circle[i].z, distance(p, biome_circle[i].xy));
		if (bio <= 0.0) {
			continue;
		}
		float lum = dot(albedo, vec3(0.3, 0.59, 0.11));
		vec3 toned = mix(biome_tint[i].rgb * (0.5 + 2.0 * lum), mix(albedo, vec3(lum), biome_rock[i].a) * biome_rock[i].rgb, w_rock);
		albedo = mix(albedo, toned, bio * biome_tint[i].a);
		vec3 fx = biome_fx[i].xyz * bio;
		if (fx.y > 0.0) {
			// Snow lies where the ground leans back, drifts by a slow noise, and never on a wall.
			// The lean is read half from the rock's own relief, and broken by flecks, or the snow line
			// would be the edges of the terrain's triangles.
			float lean = mix(n_geo.y, normalize(n_world).y, 0.5);
			float fleck = vnoise3(world_pos * vec3(1.0, 1.6, 1.0) / 0.9) * 0.6 + vnoise3(world_pos * vec3(1.0, 1.6, 1.0) / 0.35) * 0.4;
			float lie = smoothstep(0.6, 0.8, lean + (vnoise(p / 6.3 + 3.3) - 0.5) * 0.25 + (fleck - 0.5) * 0.45 * (1.0 - smoothstep(0.85, 0.97, n_geo.y)))
					* smoothstep(0.42, 0.74, min(n_geo.y, mix(sheer, n_geo.y, 0.4) + 0.04) + (fleck - 0.5) * 0.55 * (1.0 - smoothstep(0.85, 0.97, sheer)));
			float drift = smoothstep(0.30, 0.48, vnoise(p / 17.0 + 21.0) * 0.55 + vnoise(p / 3.7 + 5.0) * 0.45 + w_rock * 0.25);
			float snow = fx.y * lie * mix(drift, 1.0, w_rock) * (1.0 - 0.7 * w_trod);
			// Blown snow: long swells and the wind's ripples across them, lit as shapes, blue where they are hollow.
			vec3 blown = snow_field(p, far);
			albedo = mix(albedo, snow_colour * mix(vec3(0.62, 0.72, 0.90), vec3(1.04), blown.z), snow);
			rough = mix(rough, 0.62 + 0.25 * blown.z, snow);
			n_world = mix(n_world, n_geo - vec3(blown.x, 0.0, blown.y), snow * 0.85);
		}
		if (fx.x > 0.0) {
			// Burnt crust: plates with broken edges at two sizes. Heat comes up in patches, so most cracks are
			// dead and dark, some glow, and the hottest are pale at the heart and redden the crust beside them.
			vec2 q = p + (vec2(vnoise(p / 5.0 + 40.0), vnoise(p / 5.0 + 80.0)) - 0.5) * 3.0
					+ (vec2(vnoise(p / 0.9 + 11.0), vnoise(p / 0.9 + 57.0)) - 0.5) * 0.7;
			float big = plate_edge(q / 6.5) * 6.5;
			float small = plate_edge(q / 1.7 + 31.0) * 1.7;
			float heat = smoothstep(0.42, 0.72, vnoise(p / 21.0 + 60.0) * 0.65 + vnoise(p / 6.0 + 13.0) * 0.35);
			float ground = fx.x * (1.0 - w_rock) * smoothstep(-11.0, -8.0, world_pos.y);
			float gape = 0.03 + 0.13 * heat * vnoise(p / 2.1 + 90.0);
			float core = max(1.0 - smoothstep(gape * 0.4, gape, big), (1.0 - smoothstep(0.008, 0.04, small)) * smoothstep(0.55, 0.8, vnoise(p / 3.3 + 25.0)) * heat * 0.55);
			float spill = exp(-big * 3.2) * 0.16 + exp(-big * 11.0) * 0.3;
			float breathe = 0.72 + 0.28 * sin(TIME * 0.7 + vnoise(p / 9.0) * 12.0);
			float dead = max(1.0 - smoothstep(0.02, 0.16, big), 0.6 * (1.0 - smoothstep(0.0, 0.07, small)));
			albedo *= 1.0 - 0.75 * dead * ground;
			vec3 hot = mix(ember_colour, vec3(1.0, 0.62, 0.22), core * core * heat);
			emission += (hot * core * ember_energy + ember_colour * vec3(1.0, 0.6, 0.5) * spill) * heat * ground * breathe;
		}
		bio_wet = max(bio_wet, fx.z);
	}
	// Ground a hand above the water line is wet: darker and smoother.
	float wet = 1.0 - smoothstep(mud_height - 1.7, mud_height - 0.9, world_pos.y + (vnoise(world_pos.xz / 1.7) - 0.5) * 0.4);
	// A wet biome (the marsh) shines the same way wherever it is not rock.
	// ...but a hill standing out of it has drained.
	wet = max(wet, bio_wet * (1.0 - w_rock) * (1.0 - smoothstep(mud_height + 0.5, mud_height + 2.6, world_pos.y)));
	// Rain (W-WEATHER) wets everything, rock too, in patches that soak first. Dry costs one comparison.
	if (wetness > 0.0) {
		wet = max(wet, wetness * (0.5 + 0.3 * vnoise(world_pos.xz / 2.3)));
	}
	ALBEDO = albedo * macro * mix(1.0, 0.52, wet);
	ROUGHNESS = clamp(mix(rough, rough * 0.58, wet), 0.36, 1.0);
	EMISSION = emission;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n_world), 0.0)).xyz);
}
