shader_type sky;
// Dev Souls sky (W21). ProceduralSkyMaterial's gradient, ground and sun halo written out by hand so a cloud
// layer and a star field can sit on top of them. The uniform names are the ProceduralSkyMaterial property
// names DayNightCycle used to write (sky_top_color, sky_horizon_color, sky_curve, ground_*, sun_angle_max in
// DEGREES, sun_curve), so data/daynight.json keeps its meaning and the old halo tests still describe it.
// Clouds: domain-warped value-noise FBM on a dome projection, drifting with TIME, computed in the
// half-resolution pass (a quarter of the fragments) and composited over the sky in the full pass. Thin
// edges take cloud_color, thick cores cloud_shade, and the lights' discs bleed into thin cloud near them.
// Stars: two layers of one hash per cell of a direction-space grid and a faint galaxy band, scaled by star_alpha
// (already in the profile), hidden where cloud is. The moon is a lit ball with a face, not a disc. Both colours and the cover come from the profile per hour, so night clouds are near-black
// instead of a static grey glowing over a dark dome.
render_mode use_half_res_pass;

uniform vec3 sky_top_color : source_color = vec3(0.29, 0.34, 0.41);
uniform vec3 sky_horizon_color : source_color = vec3(0.59, 0.61, 0.63);
uniform float sky_curve : hint_range(0.01, 1.0) = 0.15;
uniform vec3 ground_bottom_color : source_color = vec3(0.17, 0.18, 0.19);
uniform vec3 ground_horizon_color : source_color = vec3(0.53, 0.55, 0.57);
uniform float ground_curve : hint_range(0.01, 1.0) = 0.02;
// Halo around each sky light, in degrees like ProceduralSkyMaterial.sun_angle_max.
uniform float sun_angle_max : hint_range(0.0, 90.0) = 10.0;
uniform float sun_curve : hint_range(0.01, 1.0) = 0.35;

uniform float sun_scatter : hint_range(0.0, 1.0) = 0.16;

uniform float cloud_cover : hint_range(0.0, 1.0) = 0.55;
uniform vec3 cloud_color : source_color = vec3(0.72, 0.74, 0.76);
uniform vec3 cloud_shade : source_color = vec3(0.46, 0.48, 0.52);
// Noise tiles across the dome; higher = smaller clouds.
uniform float cloud_scale : hint_range(0.1, 4.0) = 0.9;
// Width of the density ramp from clear to solid; small = hard-edged cumulus, large = soft overcast.
uniform float cloud_softness : hint_range(0.01, 1.0) = 0.35;
// Noise units per second. The dome spans about 2 / cloud_dome units, so 0.008 crosses it in ~8 real minutes.
uniform vec2 cloud_wind = vec2(0.008, 0.004);
// Added to EYEDIR.y before dividing: 0 is a flat plane (infinite stretch at the horizon), larger bends the
// layer into a dome so the horizon shows smaller, calmer clouds.
uniform float cloud_dome : hint_range(0.05, 1.0) = 0.25;
uniform float cloud_horizon_fade : hint_range(0.01, 0.5) = 0.12;
// How much of a sky light's disc colour bleeds into thin cloud facing it (silver lining).
uniform float cloud_sun_glow : hint_range(0.0, 1.0) = 0.25;

uniform float star_alpha : hint_range(0.0, 1.0) = 0.0;
uniform float star_density : hint_range(10.0, 200.0) = 60.0;
// Fraction of grid cells that hold no star: 0.985 leaves about one cell in seventy.
uniform float star_cutoff : hint_range(0.9, 1.0) = 0.985;
uniform vec3 star_color : source_color = vec3(0.55, 0.6, 0.7);
// The faint band of the galaxy: brightness, and the pole it wheels round.
uniform float galaxy_strength : hint_range(0.0, 1.0) = 0.42;
uniform vec3 galaxy_pole = vec3(0.62, 0.35, -0.70);

// 1 while the first sky light is the moon (DayNightCycle hides the sun then), 0 by day.
uniform float moon_up : hint_range(0.0, 1.0) = 0.0;
// Bigger than life (the real one is a quarter of a degree) so its face reads on a screen.
uniform float moon_radius_deg : hint_range(0.2, 5.0) = 1.7;
uniform vec3 moon_face : source_color = vec3(0.93, 0.92, 0.86);
uniform float moon_bright : hint_range(0.0, 4.0) = 1.25;
// Angle of the sunlight on it, in degrees: 0 full, 90 half, 180 new.
uniform float moon_phase_deg : hint_range(0.0, 180.0) = 48.0;
// Lightning (W-WEATHER): written by Weather alone, 0 but for the half second of a flash. It lights the cloud
// from inside, unevenly, and lifts the open sky a little.
uniform float flash : hint_range(0.0, 2.0) = 0.0;

// Integer hashes. Hashes built on fract() of floats came out different for the same lattice corner when the
// compiler folded the +1 of a neighbouring cell another way, and a straight edge ran across the clouds.
uint mix_bits(uint h) {
	h = (h ^ (h >> 16u)) * 0x45d9f3bu;
	h = (h ^ (h >> 16u)) * 0x45d9f3bu;
	return h ^ (h >> 16u);
}

float hash21(ivec2 p) {
	return float(mix_bits(uint(p.x) * 1597334677u ^ uint(p.y) * 3812015801u) >> 8u) / 16777215.0;
}

float hash31(ivec3 p, uint salt) {
	return float(mix_bits(uint(p.x) * 1597334677u ^ uint(p.y) * 3812015801u ^ uint(p.z) * 2798796415u ^ salt * 1974387937u) >> 8u) / 16777215.0;
}

float value_noise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = p - floor(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + ivec2(1, 0));
	float c = hash21(i + ivec2(0, 1));
	float d = hash21(i + ivec2(1, 1));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Octaves, each turned about 37 degrees from the last so no grid line survives the sum; normalised to 0..1
// with its mass around 0.5.
float fbm(vec2 p, int octaves) {
	float v = 0.0;
	float amp = 0.5;
	float total = 0.0;
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < octaves; i++) {
		v += amp * value_noise(p);
		total += amp;
		p = turn * p * 2.03 + vec2(17.1, 9.7);
		amp *= 0.5;
	}
	return v / total;
}

// Cloud density before the threshold: a slow field bends the detail so banks have fronts and tails.
float cloud_field(vec2 p, int octaves) {
	vec2 bend = vec2(fbm(p * 0.7 + vec2(3.1, 8.2), 3), fbm(p * 0.7 + vec2(11.7, 1.4), 3)) - 0.5;
	return fbm(p * 1.6 + bend * 1.7, octaves);
}

// ProceduralSkyMaterial's disc + halo for one light: solid disc inside the light's own size, then a falloff
// out to halo_rad shaped by sun_curve.
vec3 light_disc(vec3 sky, vec3 eye, bool enabled, vec3 dir, vec3 col, float energy, float size, float halo_rad) {
	if (!enabled) {
		return sky;
	}
	float angle = acos(clamp(dot(dir, eye), -1.0, 1.0));
	if (angle < size) {
		return col * energy;
	}
	if (angle < size + halo_rad) {
		float c = (angle - size) / halo_rad;
		return mix(col * energy, sky, clamp(1.0 - pow(1.0 - c, 1.0 / sun_curve), 0.0, 1.0));
	}
	return sky;
}

vec3 light_glow(vec3 eye, bool enabled, vec3 dir, vec3 col, float energy) {
	if (!enabled) {
		return vec3(0.0);
	}
	return col * energy * pow(max(dot(eye, dir), 0.0), 8.0);
}

// One layer of stars: a cell of a direction-space grid holds at most one. Most are dim, a few are bright, and
// they run from ember to blue-white.
vec3 star_layer(vec3 eye, float density, float cutoff, float size) {
	vec3 d = eye * density;
	vec3 cell = floor(d);
	ivec3 id = ivec3(cell);
	float h = hash31(id, 0u);
	if (h < cutoff) {
		return vec3(0.0);
	}
	vec3 rnd = vec3(hash31(id, 1u), hash31(id, 2u), hash31(id, 3u));
	// Pulled onto the sphere, or most would sit inside or outside it and never be seen.
	vec3 centre = normalize(cell + 0.5 + (rnd - 0.5) * 0.6) * density;
	float star = 1.0 - smoothstep(0.0, size, length(d - centre));
	float bright = 0.25 + 1.9 * pow(rnd.z, 5.0);
	float twinkle = 0.82 + 0.18 * sin(TIME * (1.5 + rnd.x * 2.5) + rnd.y * 40.0);
	vec3 tint = mix(vec3(1.0, 0.80, 0.62), vec3(0.78, 0.88, 1.0), smoothstep(0.1, 0.7, rnd.y));
	return tint * star * star * bright * twinkle;
}

vec3 night_sky(vec3 eye) {
	vec3 stars = star_layer(eye, star_density, star_cutoff, 0.14) + star_layer(eye.zxy, star_density * 2.3, star_cutoff, 0.22) * 0.45;
	vec3 pole = normalize(galaxy_pole);
	float off = dot(eye, pole);
	float band = exp(-off * off * 22.0);
	if (band > 0.02 && galaxy_strength > 0.0) {
		vec3 side = normalize(cross(pole, vec3(0.0, 1.0, 0.0)));
		vec2 along = vec2(atan(dot(eye, cross(pole, side)), dot(eye, side)) * 2.2, off * 4.0);
		float dust = fbm(along * 2.4, 4);
		float rift = smoothstep(0.42, 0.62, fbm(along * 1.7 + vec2(9.0, 2.0), 3)) * exp(-off * off * 160.0);
		stars += vec3(0.62, 0.66, 0.82) * galaxy_strength * band * dust * dust * (1.0 - 0.75 * rift);
	}
	return stars;
}

// The moon's face over `sky`: a lit ball with dark seas, its night side left just darker than the sky.
vec3 moon_disc(vec3 sky, vec3 eye, vec3 dir) {
	float radius = radians(moon_radius_deg);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), dir) + vec3(0.0001, 0.0, 0.0));
	vec2 uv = vec2(dot(eye, side), dot(eye, cross(dir, side))) / sin(radius);
	float r = length(uv);
	if (dot(eye, dir) <= 0.0 || r > 1.0) {
		return sky;
	}
	vec3 n = vec3(uv, sqrt(max(0.0, 1.0 - r * r)));
	float phase = radians(moon_phase_deg);
	float lit = smoothstep(-0.06, 0.30, dot(n, normalize(vec3(sin(phase), 0.22 * sin(phase), cos(phase)))));
	float seas = smoothstep(0.42, 0.66, fbm(uv * 1.7 + vec2(4.3, 7.9), 4));
	float craters = fbm(uv * 7.0 + vec2(1.3, 5.1), 3);
	vec3 face = moon_face * moon_bright * (1.0 - 0.42 * seas) * (0.82 + 0.3 * craters);
	return mix(sky, mix(sky * 0.8, face, lit), 1.0 - smoothstep(0.94, 1.0, r));
}

void sky() {
	if (AT_HALF_RES_PASS) {
		// Cloud layer only. Below the horizon there is nothing to draw.
		if (EYEDIR.y <= 0.0) {
			COLOR = vec3(0.0);
			ALPHA = 0.0;
		} else {
			vec2 p = EYEDIR.xz / (EYEDIR.y + cloud_dome) * cloud_scale + cloud_wind * TIME;
			float n = cloud_field(p, 6);
			float threshold = mix(0.72, 0.28, cloud_cover);
			float cloud = smoothstep(threshold, threshold + cloud_softness, n);
			// Shade by looking a little way toward the sun: thick that way means this bit is in shadow.
			vec2 sunward = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001)) * 0.16;
			float shade = clamp(0.55 + (cloud_field(p + sunward, 3) - n) * 2.6 + cloud * 0.35, 0.0, 1.0);
			vec3 glow = light_glow(EYEDIR, LIGHT0_ENABLED, LIGHT0_DIRECTION, LIGHT0_COLOR, LIGHT0_ENERGY)
					+ light_glow(EYEDIR, LIGHT1_ENABLED, LIGHT1_DIRECTION, LIGHT1_COLOR, LIGHT1_ENERGY)
					+ light_glow(EYEDIR, LIGHT2_ENABLED, LIGHT2_DIRECTION, LIGHT2_COLOR, LIGHT2_ENERGY)
					+ light_glow(EYEDIR, LIGHT3_ENABLED, LIGHT3_DIRECTION, LIGHT3_COLOR, LIGHT3_ENERGY);
			vec3 col = mix(cloud_color, cloud_shade, shade) + glow * cloud_sun_glow * (1.0 - cloud);
			if (flash > 0.0) {
				col += flash * vec3(0.72, 0.78, 1.0) * (0.25 + 0.75 * smoothstep(0.35, 0.75, cloud_field(p * 0.37 + 3.1, 3)));
			}
			COLOR = col;
			ALPHA = cloud * smoothstep(0.0, cloud_horizon_fade, EYEDIR.y);
		}
	} else {
		float v_angle = acos(clamp(EYEDIR.y, -1.0, 1.0));
		float c = 1.0 - v_angle / (PI * 0.5);
		vec3 sky = mix(sky_horizon_color, sky_top_color, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
		// Light scattered forward by the haze: a wide warm bloom of sky round the sun, strongest when it is low.
		if (LIGHT0_ENABLED) {
			float toward = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
			float low = 1.0 - smoothstep(0.0, 0.7, LIGHT0_DIRECTION.y);
			sky += LIGHT0_COLOR * sun_scatter * min(LIGHT0_ENERGY, 6.0) * (0.10 * pow(toward, 5.0) + 0.16 * pow(toward, 40.0)) * mix(0.45, 1.0, low);
		}
		float halo = radians(sun_angle_max);
		if (star_alpha > 0.001 && EYEDIR.y > 0.0) {
			sky += star_color * night_sky(EYEDIR) * star_alpha * smoothstep(0.0, 0.2, EYEDIR.y);
		}
		if (moon_up > 0.5 && LIGHT0_ENABLED) {
			float ring = pow(max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0), 900.0) * 0.20 + pow(max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0), 60.0) * 0.05;
			sky += LIGHT0_COLOR * ring;
			sky = moon_disc(sky, EYEDIR, LIGHT0_DIRECTION);
		} else {
			sky = light_disc(sky, EYEDIR, LIGHT0_ENABLED, LIGHT0_DIRECTION, LIGHT0_COLOR, LIGHT0_ENERGY, LIGHT0_SIZE, halo);
		}
		sky = light_disc(sky, EYEDIR, LIGHT1_ENABLED, LIGHT1_DIRECTION, LIGHT1_COLOR, LIGHT1_ENERGY, LIGHT1_SIZE, halo);
		sky = light_disc(sky, EYEDIR, LIGHT2_ENABLED, LIGHT2_DIRECTION, LIGHT2_COLOR, LIGHT2_ENERGY, LIGHT2_SIZE, halo);
		sky = light_disc(sky, EYEDIR, LIGHT3_ENABLED, LIGHT3_DIRECTION, LIGHT3_COLOR, LIGHT3_ENERGY, LIGHT3_SIZE, halo);
		c = (v_angle - PI * 0.5) / (PI * 0.5);
		vec3 ground = mix(ground_horizon_color, ground_bottom_color, clamp(1.0 - pow(1.0 - c, 1.0 / ground_curve), 0.0, 1.0));
		sky += flash * vec3(0.10, 0.11, 0.15);
		// The drawn sea ends 3.8 km out, a degree or so short of the level: the sky comes down to meet it, or a strip
		// of ground colour lies between the two like a second horizon.
		vec3 col = mix(ground, sky, smoothstep(-0.07, -0.04, EYEDIR.y));
		COLOR = mix(col, HALF_RES_COLOR.rgb, HALF_RES_COLOR.a);
	}
}
