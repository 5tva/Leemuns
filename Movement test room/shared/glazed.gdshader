shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Shiny glazed tile. Whatever looks like this is slippery.
#include "painted.gdshaderinc"

uniform vec3 sheen : source_color = vec3(0.85, 0.93, 1.0);

void vertex() {
	COLOR = mixed(COLOR);
}

void fragment() {
	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = painted(COLOR, UV);
	EMISSION = sheen * grazing * 0.35;
	ROUGHNESS = 0.18;
	SPECULAR = 0.7;
}
