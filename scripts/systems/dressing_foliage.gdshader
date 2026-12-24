shader_type spatial;
// Plant cards for LevelDressing (G-SCATTER). The Poly Haven plant glTFs ship their cut-out as a separate
// <name>_alpha PNG that no glTF material references, so the imported material draws solid cards. This
// reads it: alpha scissor (opaque pass, depth written), alpha-to-coverage softening where MSAA is on,
// both faces lit, light let through the leaf. `tint` is per MultiMeshInstance, so one mesh serves a green
// set and a dead one; every plant also shifts a little in value by where it stands.
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alpha_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float scissor = 0.35;
uniform float backlight = 0.3;
uniform float vary = 0.16;
uniform float saturation = 0.72;
instance uniform vec3 tint : source_color = vec3(1.0);
// 0..1 rain (W-WEATHER, project.godot [shader_globals]).
global uniform float wetness;

varying float shade;

void vertex() {
	vec2 at = MODEL_MATRIX[3].xz;
	shade = 1.0 + (fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 2.0 * vary;
}

void fragment() {
	vec3 raw = texture(albedo_tex, UV).rgb;
	vec3 base = mix(vec3(dot(raw, vec3(0.299, 0.587, 0.114))), raw, saturation) * tint * shade;
	vec3 arm = texture(arm_tex, UV).rgb;
	ALBEDO = base * (1.0 - 0.18 * wetness);
	ALPHA = texture(alpha_tex, UV).r;
	ALPHA_SCISSOR_THRESHOLD = scissor;
	ALPHA_ANTIALIASING_EDGE = 0.35;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(alpha_tex, 0));
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	AO = arm.r;
	ROUGHNESS = arm.g * (1.0 - 0.4 * wetness);
	METALLIC = 0.0;
	SPECULAR = 0.25;
	BACKLIGHT = base * backlight;
}
