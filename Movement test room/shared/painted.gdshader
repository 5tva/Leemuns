shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "painted.gdshaderinc"

void vertex() {
	COLOR = mixed(COLOR);
}

void fragment() {
	ALBEDO = painted(COLOR, UV);
}
