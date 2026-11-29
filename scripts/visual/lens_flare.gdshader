shader_type spatial;
// The summer sun's glare (PostProcess): looking towards the sun, a bright bloom round it, a
// streak across, and a chain of faint coloured rings strung back through the middle of the
// picture, as a camera's lens throws them. Only where the sun itself can be seen: behind a cliff,
// a tree or the edge of the picture it fades away.
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
// The way to the sun, in the world, and how strong the glare is (PlayerCamera sets both).
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float strength = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

// Whether the sky is what is drawn at `uv`: nothing nearer than the far distance there.
float sky_at(vec2 uv, mat4 inv_projection) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	float d = textureLod(depth_map, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return step(1500.0, -view.z / view.w);
}

void fragment() {
	vec3 toward = (VIEW_MATRIX * vec4(sun_direction, 0.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * vec4(toward, 1.0);
	if (strength <= 0.0 || toward.z > -0.05 || clip.w <= 0.0) {
		discard;
	}
	vec2 sun = clip.xy / clip.w * 0.5 + 0.5;
	// How much of the sun shows: a few looks round where it is.
	vec2 pixel = 1.0 / VIEWPORT_SIZE;
	float seen = 0.0;
	for (int k = 0; k < 9; k++) {
		vec2 offset = vec2(float(k % 3) - 1.0, float(k / 3) - 1.0) * pixel * 14.0;
		seen += sky_at(sun + offset, INV_PROJECTION_MATRIX);
	}
	seen /= 9.0;
	// Fading as it nears the edge of the picture, and gone a little way past it.
	vec2 inside = min(sun + 0.15, 1.15 - sun);
	seen *= smoothstep(0.0, 0.25, min(inside.x, inside.y));
	if (seen <= 0.001) {
		discard;
	}
	float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	vec2 off = (SCREEN_UV - sun) * vec2(aspect, 1.0);
	float d = length(off);
	vec3 warm = vec3(1.0, 0.86, 0.6);
	vec3 light = warm * (exp(-d * 7.0) * 0.5 + exp(-d * 30.0) * 1.1);
	// A streak across, thin and long.
	light += warm * exp(-abs(off.y) * 140.0) * exp(-abs(off.x) * 2.6) * 0.45;
	// The rings, on the line from the sun through the middle and out the other side.
	vec2 line = vec2(0.5) - sun;
	float spots[4] = float[](0.55, 0.95, 1.35, 1.8);
	float sizes[4] = float[](0.05, 0.025, 0.08, 0.04);
	vec3 tints[4] = vec3[](vec3(0.6, 0.9, 1.0), vec3(1.0, 0.7, 0.45), vec3(0.65, 1.0, 0.7),
			vec3(0.9, 0.6, 1.0));
	for (int k = 0; k < 4; k++) {
		vec2 at = (SCREEN_UV - (sun + line * spots[k])) * vec2(aspect, 1.0);
		float r = length(at) / sizes[k];
		float ring = smoothstep(1.0, 0.85, r) * (0.35 + 0.65 * smoothstep(0.4, 1.0, r));
		light += tints[k] * ring * 0.09;
	}
	ALBEDO = light * strength * seen;
	ALPHA = 1.0;
}
