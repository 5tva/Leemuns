shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The floor and everything painted on it. `shade` is a picture of the soft shadows that the
// obstacles throw on the floor, seen from above and made by tools/build_room.gd.
uniform sampler2D shade : filter_linear_mipmap, repeat_disable;
uniform sampler2D strokes : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 size = vec2(42.0, 30.0);

varying vec2 place;
varying vec2 comb;

void vertex() {
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	place = at / size + 0.5;
	comb = at / 2.1 + 0.12 * vec2(sin(at.y * 0.55), cos(at.x * 0.47));
}

void fragment() {
	float open = texture(shade, place).r;
	// Broad strokes for far away and fine ones for close up.
	float brush = (texture(strokes, comb).r - 0.5) * 0.5 + (texture(strokes, comb.yx * 0.23).r - 0.5) * 0.45;
	ALBEDO = COLOR.rgb * (1.0 + brush * COLOR.a) * open;
}
