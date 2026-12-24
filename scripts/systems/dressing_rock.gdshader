shader_type spatial;
// Scanned rock for LevelDressing (G-SCATTER). The Poly Haven scans used here are sunlit desert stone, far
// warmer than this valley: `saturation` and `tint` grey them, and `moss` lays the ground's own colour on
// whatever faces the sky (in world space, so a tilted or sunk piece still wears it on top), which is most
// of what makes a dropped-in boulder look as if it has always lain there.
// Both sides are drawn: a scanned cliff is a shell with no back, and one that stands free of the hill was a
// scatter of shards hanging in the air from behind.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform vec3 moss_color : source_color = vec3(0.33, 0.35, 0.17);
uniform float moss = 0.0;
uniform float moss_from = 0.5;
uniform float ao_amount = 1.0;
// Where no moss grows: x, z and radius of the burnt island and of the snowed-in one, as in the area's
// `biomes` (tests/test_ragged_rock.gd holds the two together). Ash settles on the one, snow on the other.
uniform vec3 ash_land = vec3(832.0, -560.0, 150.0);
uniform vec3 snow_land = vec3(-840.0, 230.0, 160.0);
// 0..1 rain (W-WEATHER, project.godot [shader_globals]).
global uniform float wetness;

varying vec3 world_normal;
varying flat float ash;
varying flat float snow;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 at = MODEL_MATRIX[3].xz;
	ash = 1.0 - smoothstep(ash_land.z - 25.0, ash_land.z, distance(at, ash_land.xy));
	snow = 1.0 - smoothstep(snow_land.z - 25.0, snow_land.z, distance(at, snow_land.xy));
}

void fragment() {
	vec3 scan = texture(albedo_tex, UV).rgb;
	float grey = dot(scan, vec3(0.299, 0.587, 0.114));
	// The moss in the scan itself is dead on either island.
	vec3 base = mix(vec3(grey), scan, saturation * (1.0 - 0.9 * max(ash, snow))) * tint;
	vec3 orm = texture(orm_tex, UV).rgb;
	float up = normalize(world_normal).y * (FRONT_FACING ? 1.0 : -1.0);
	// The scan's own light and dark break the moss line up, so it is never a clean contour.
	float cover = smoothstep(moss_from, moss_from + 0.3, up + (grey - 0.3) * 0.6) * max(moss, max(ash * 0.8, snow));
	// The hollow side is earth the hill has grown over, not the scan mirrored in the dark.
	cover = FRONT_FACING ? cover : max(cover, 0.85);
	base *= 1.0 - 0.65 * ash;
	vec3 lies = mix(moss_color * (0.55 + grey * 1.2), vec3(0.05, 0.047, 0.05), ash);
	lies = mix(lies, vec3(0.62, 0.65, 0.70), snow);
	// Rain darkens and polishes what looks up; the underside of an overhang stays dry.
	float rained = wetness * smoothstep(-0.25, 0.45, up);
	ALBEDO = mix(base, lies, cover) * (1.0 - 0.36 * rained);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	AO = mix(1.0, orm.r, ao_amount) * (FRONT_FACING ? 1.0 : 0.85);
	ROUGHNESS = mix(orm.g, 1.0, cover) * (1.0 - 0.45 * rained);
	METALLIC = 0.0;
	SPECULAR = 0.35;
}
