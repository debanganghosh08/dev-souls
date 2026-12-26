// The player's suits of armour (W23-D, tools/build_armour.py). All of them are made of the same sixteen sheets, kept
// in two texture arrays; each vertex says which sheet (UV2.x), what colour (COLOR.rgb) and how worn (COLOR.a). Dirt,
// fire, fading and light are those of every other figure (human.gdshaderinc), with the same instance uniforms.
#include "res://scripts/systems/human.gdshaderinc"
uniform sampler2DArray layers_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layers_surface : filter_linear_mipmap_anisotropic, repeat_enable;
// how bright the fire in the cracks of burnt iron is
uniform vec3 glow_colour : source_color = vec3(1.0, 0.36, 0.08);
uniform float glowing : hint_range(0.0, 8.0) = 2.6;
uniform float polish : hint_range(0.0, 1.0) = 0.0;

varying flat float sheet;

struct Stuff {
	vec3 colour;
	vec2 bend;
	float rough;
	float metal;
	float fire;
};

Stuff stuff_at(vec2 uv, float which) {
	vec4 c = texture(layers_colour, vec3(uv, which));
	vec4 s = texture(layers_surface, vec3(uv, which));
	return Stuff(c.rgb, s.xy, s.z, s.w, c.a);
}

// colours are kept as they are seen; light wants them straight
vec3 straight(vec3 c) {
	return c * c * (c * 0.305306011 + 0.682171111) + c * 0.012522878;
}
