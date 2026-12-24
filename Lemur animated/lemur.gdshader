shader_type spatial;
// Player colours: fur_color (grey fur) and marking_color (all the black markings). White never changes.
uniform vec3 fur_color : source_color = vec3(0.553, 0.522, 0.502);
uniform vec3 marking_color : source_color = vec3(0.17, 0.155, 0.18);
uniform vec3 white_color : source_color = vec3(0.945, 0.922, 0.878);
uniform sampler2D fur_tex : filter_linear_mipmap_anisotropic, repeat_enable;

varying flat float kind;

void vertex() { kind = COLOR.a; }

void fragment() {
	float t = texture(fur_tex, UV).r - 0.5;
	vec3 shade = COLOR.rgb * 1.25;
	if (kind < 0.16) { ALBEDO = fur_color * shade.r * (1.0 + 0.95 * t); }
	else if (kind < 0.5) { ALBEDO = marking_color * shade.r * (1.0 + 1.1 * t); }
	else if (kind < 0.83) { ALBEDO = white_color * shade.r * (0.98 + 0.40 * t); }
	else { ALBEDO = shade; }
	ROUGHNESS = kind > 0.83 ? 0.35 : 0.95;
	SPECULAR = kind > 0.83 ? 0.5 : 0.1;
}
