shader_type spatial;
// Scanned rock for LevelDressing (G-SCATTER). The Poly Haven scans used here are sunlit desert stone, far
// warmer than this valley: `saturation` and `tint` grey them, and `moss` lays the ground's own colour on
// whatever faces the sky (in world space, so a tilted or sunk piece still wears it on top), which is most
// of what makes a dropped-in boulder look as if it has always lain there.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform vec3 moss_color : source_color = vec3(0.33, 0.35, 0.17);
uniform float moss = 0.0;
uniform float moss_from = 0.5;
uniform float ao_amount = 1.0;
// 0..1 rain (W-WEATHER, project.godot [shader_globals]).
global uniform float wetness;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 scan = texture(albedo_tex, UV).rgb;
	float grey = dot(scan, vec3(0.299, 0.587, 0.114));
	vec3 base = mix(vec3(grey), scan, saturation) * tint;
	vec3 orm = texture(orm_tex, UV).rgb;
	// The scan's own light and dark break the moss line up, so it is never a clean contour.
	float cover = smoothstep(moss_from, moss_from + 0.3, normalize(world_normal).y + (grey - 0.3) * 0.6) * moss;
	// Rain darkens and polishes what looks up; the underside of an overhang stays dry.
	float rained = wetness * smoothstep(-0.25, 0.45, normalize(world_normal).y);
	ALBEDO = mix(base, moss_color * (0.55 + grey * 1.2), cover) * (1.0 - 0.36 * rained);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	AO = mix(1.0, orm.r, ao_amount);
	ROUGHNESS = mix(orm.g, 1.0, cover) * (1.0 - 0.45 * rained);
	METALLIC = 0.0;
	SPECULAR = 0.35;
}
