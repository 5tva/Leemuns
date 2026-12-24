shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;

// 0 shows the whole view, 1 leaves only a small window in the middle.
uniform float closed = 0.0;
uniform float blink = 0.0;

varying vec3 direction;

void vertex() {
	// The mesh is a ball around the eyes, so its own vertices give the angle from straight ahead.
	direction = normalize(VERTEX);
}

void fragment() {
	float angle = degrees(acos(clamp(-normalize(direction).z, -1.0, 1.0)));
	float window = mix(70.0, 24.0, closed);
	float edge = smoothstep(window, window + 14.0, angle) * step(0.01, closed);
	ALBEDO = vec3(0.0);
	ALPHA = max(edge, blink);
}
