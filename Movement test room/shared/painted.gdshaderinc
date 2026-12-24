// The lemur's own style for everything around him: soft shading painted on the points, with
// combed brush strokes over it. The points' alpha says how strongly the strokes show.
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D strokes : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float strength = 1.0;

vec4 mixed(vec4 color) {
	return vec4(color.rgb * tint, color.a * strength * 2.0);
}

vec3 painted(vec4 color, vec2 uv) {
	return color.rgb * (1.0 + (texture(strokes, uv).r - 0.5) * color.a);
}
