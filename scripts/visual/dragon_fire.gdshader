shader_type spatial;
// The dragon's breath (FlameStream): a soft, ragged tongue of fire on a camera-facing quad, one
// for each particle, stretched along the way it flies while it flies fast (see `stretch`). Its
// colour comes from the particle (the emitter's colour ramp: white-yellow at the jaws, through
// orange and red, to dark smoke), its shape from a round falloff eaten into by scrolling noise,
// so no two are the same.
//
// Blended premultiplied: `additive` 1 adds light (the core, the embers), 0 lays it over what is
// behind like smoke, and in between is both -- flame that glows and still darkens as it turns to
// smoke. Faded out where it meets the ground or a wall (`soft_distance`), so a puff that reaches
// the floor does not end in a hard line across it.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha,
		skip_vertex_transform;

uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform float additive : hint_range(0.0, 1.0) = 1.0;
// How bright the fire is drawn: over 1 it glows (PostProcess).
uniform float intensity = 2.4;
// How much the noise eats into the round edge, and how fast it rolls through the puff.
uniform float ragged : hint_range(0.0, 1.5) = 0.7;
uniform float roll = 1.6;
uniform float noise_scale = 0.55;
// A white-hot middle to each puff, while the colour is still bright.
uniform float hot_core : hint_range(0.0, 1.0) = 0.5;
// Metres over which a puff fades out into whatever it meets.
uniform float soft_distance = 1.2;
// The quad's size (metres, before the particle's scale).
uniform float quad_size = 1.0;
// Over 1, each particle is drawn as a jet: a tongue of flame laid along the way it flies, its
// head at the particle and its tail trailing back toward the jaws, `stretch` times as long as
// it is wide while thrown at full speed, shortening as the air brakes it until, by `slowed_by`
// of its life, it is a plain puff. (The emitter aligns each particle's y to its velocity.)
uniform float stretch = 1.0;
uniform float slowed_by = 0.8;
// Where the fire comes from (each stream sets its own): a jet's tail never reaches back past it.
instance uniform vec3 mouth;

varying float seed;
// 1 at a jet's head, 0 at its tail.
varying float along;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float width = quad_size * length(MODEL_MATRIX[0].xyz);
	vec2 corner = VERTEX.xy / quad_size;
	vec3 at_view = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	along = corner.y + 0.5;
	seed = fract(float(INSTANCE_ID) * 0.6180339);
	if (stretch > 1.0) {
		float life = INSTANCE_CUSTOM.y / max(INSTANCE_CUSTOM.w, 0.0001);
		float speed = clamp(1.0 - life / slowed_by, 0.0, 1.0);
		float jet = width * (1.0 + (stretch - 1.0) * speed);
		jet = clamp(distance(at, mouth) + width * 0.5, width, max(jet, width));
		vec3 axis = mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz;
		axis = length(axis) > 0.0001 ? normalize(axis) : vec3(0.0, 1.0, 0.0);
		vec3 side = cross(axis, normalize(at_view));
		side = length(side) > 0.001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
		// The head a little ahead of the particle, the tail `jet` behind the head.
		VERTEX = at_view + axis * (width * 0.5 - (1.0 - along) * jet) + side * corner.x * width;
	} else {
		// Faces the camera, turned by the particle's own angle, as a particle billboard would.
		float turn = INSTANCE_CUSTOM.x;
		vec2 turned = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
		VERTEX = at_view + vec3(turned * width, 0.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 centred = UV * 2.0 - 1.0;
	// A jet is a tongue: full at the head, narrowing to a point at its tail.
	if (stretch > 1.0) {
		centred.x /= mix(0.3, 1.0, smoothstep(0.0, 0.75, along));
	}
	float out_from = length(centred);
	vec2 drift = vec2(seed * 7.3, seed * 3.1 - TIME * roll);
	float noise = texture(noise_texture, UV * noise_scale + drift).r;
	float detail = texture(noise_texture, UV * noise_scale * 2.3 - drift * 1.7).r;
	float shape = smoothstep(1.0, 0.2, out_from + (noise * 0.7 + detail * 0.3 - 0.5) * ragged);
	vec4 colour = COLOR;
	float alpha = clamp(shape * colour.a, 0.0, 1.0);
	if (stretch > 1.0) {
		alpha *= mix(0.45, 1.0, along);
	}

	// Soft where it meets the scene.
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 behind = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	behind.xyz /= behind.w;
	alpha *= clamp((VERTEX.z - behind.z) / soft_distance, 0.0, 1.0);

	// Bright fire burns white in the middle of the puff; smoke does not.
	float heat = max(colour.r, max(colour.g, colour.b));
	vec3 hue = mix(colour.rgb, vec3(1.0, 0.97, 0.85), hot_core * pow(shape, 3.0) * smoothstep(0.5, 1.0, heat));
	vec3 light = hue * mix(1.0, intensity, smoothstep(0.25, 0.7, heat));
	ALBEDO = light * alpha;
	ALPHA = alpha * (1.0 - additive);
}
