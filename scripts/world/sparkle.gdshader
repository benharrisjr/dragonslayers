shader_type spatial;
// One glint off a gem (Gem.sparkles): a four-pointed star of light, facing the camera, that
// swells and fades over its short life (the particle's colour carries how bright it is now).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	// Turned to face the camera, keeping the particle's own size.
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float arms = exp(-abs(p.x) * 22.0) * exp(-abs(p.y) * 2.6)
			+ exp(-abs(p.y) * 22.0) * exp(-abs(p.x) * 2.6);
	float core = exp(-dot(p, p) * 18.0);
	float light = (arms + core * 1.5) * COLOR.a;
	ALBEDO = mix(tint, vec3(1.0), 0.6) * min(light * 1.6, 2.0);
	ALPHA = clamp(light, 0.0, 1.0);
}
