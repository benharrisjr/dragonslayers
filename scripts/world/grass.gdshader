shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert, specular_disabled;

// Long summer grass, in the look of BinbunGrass (supplied with the project's assets): each tuft
// is one soft clump of blades painted in a texture (one of four in an atlas), turned to face the
// camera, cut out with an ordered dither, and coloured from a palette by a noise laid over the
// world, so a field shades in broad patches of light and dark green rather than tuft by tuft.
//
// What is kept from the grass before it (after Toadile's MIT "Grass with Screen-Space
// Displacement"): the gusts rolling across the field from a scrolled noise, the bending and
// darkening away from whatever pushes through it (handed over every frame by GrassField as
// position and radius, up to 16), and the shrinking away in the distance instead of popping.
//
// A tuft stands on its root and leans back towards the camera rather than turning to face it
// fully, so from the game's high view it is seen nearly whole without lying flat on the ground.
// A tuft that has been cut is the same tuft scaled down to stubble, so it barely moves.
// UV.x runs across the quad, UV.y from 0 at the root to 1 at the tip. INSTANCE_CUSTOM carries
// each tuft's tint.

uniform vec4 pushers[16];
uniform int pusher_count = 0;
// How far a tuft at full height is pushed over by a body standing right on it, in metres.
uniform float push = 1.1;

uniform sampler2D shape_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D color_noise : filter_linear, repeat_enable;
uniform sampler2D color_gradient : source_color, filter_linear, repeat_disable;
// Metres the colour noise covers before it repeats.
uniform float color_scale = 100.0;
// Where the shape's soft edge is cut, dithered between these.
uniform float alpha_cut_start = 0.22;
uniform float alpha_cut_end = 0.45;
// How wide a tuft is before its own scale (GrassField.TUFT_WIDTH).
uniform float tuft_width = 1.1;
// How much bigger the clump is drawn than the tuft's own size: the painted clump fills only
// the middle of its square, with a soft margin round it.
uniform float clump_scale = 1.6;
// How far a tuft leans from upright towards facing the camera.
uniform float lean_to_camera = 0.55;

uniform sampler2D wind_noise : filter_linear, repeat_enable;
uniform vec2 wind_direction = vec2(0.8, 0.6);
// Metres across one gust.
uniform float wind_scale = 24.0;
uniform float wind_speed = 0.05;
uniform float wind_strength = 0.35;

// Tufts past fade_start shrink, and are gone by fade_end.
uniform float fade_start = 55.0;
uniform float fade_end = 80.0;

varying float height;
varying vec3 tint;
varying float pressed;
varying vec2 tile;
varying float flip;
varying vec3 root_at;

float bayer4(vec2 frag) {
	int x = int(mod(frag.x, 4.0));
	int y = int(mod(frag.y, 4.0));
	int matrix[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(matrix[x + y * 4]) / 16.0;
}

void vertex() {
	height = UV.y;
	tint = INSTANCE_CUSTOM.rgb;
	vec3 root = MODEL_MATRIX[3].xyz;
	root_at = root;
	float seed = fract(root.x * 0.137 + root.z * 0.711) * 97.0;
	// Which of the four clumps, and whether it is drawn mirrored.
	float pick = floor(fract(seed * 0.618) * 4.0);
	tile = vec2(mod(pick, 2.0), floor(pick / 2.0)) * 0.5;
	flip = fract(seed * 0.377) < 0.5 ? 1.0 : 0.0;
	// How wide and how tall this tuft is: tall 1 for full grass, small once it has been cut.
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	float bend = height * height;

	// Gusts: the noise scrolls across the world along the wind, so a wave of bending runs over
	// a field, and each tuft also flutters on its own.
	vec2 gust_at = root.xz / wind_scale - wind_direction * TIME * wind_speed;
	float gust = texture(wind_noise, gust_at).r;
	float flutter = sin(TIME * 2.7 + seed * 6.3) * 0.06;
	vec2 blown = wind_direction * (gust * gust * 1.6 + 0.15) * wind_strength
			+ vec2(flutter, flutter * 0.6);
	vec3 offset = vec3(blown.x, 0.0, blown.y);

	pressed = 0.0;
	for (int i = 0; i < pusher_count; i++) {
		vec3 away = root - pushers[i].xyz;
		float above = abs(away.y);
		away.y = 0.0;
		float dist = length(away);
		float radius = pushers[i].w;
		if (dist < radius && above < 2.5) {
			float strength = 1.0 - dist / radius;
			vec3 direction = dist > 0.001 ? away / dist : vec3(1.0, 0.0, 0.0);
			offset += direction * strength * push;
			offset.y -= strength * push * 0.55;
			pressed = max(pressed, strength);
		}
	}

	// Shrinking into the distance, from the camera.
	float distance_away = length(root - CAMERA_POSITION_WORLD);
	float shown = 1.0 - smoothstep(fade_start, fade_end, distance_away);

	// Across the view, and up -- leaning back towards the camera.
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, lean_to_camera));
	// The mesh is one quad, TUFT_WIDTH across; its corners are put back across the view.
	float side = (UV.x - 0.5) * 2.0;
	VERTEX = root + (right * side * 0.5 * tuft_width * wide + up * height * tall) * clump_scale * shown;
	VERTEX += offset * bend * tall * shown;
}

void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, flip), 1.0 - UV.y);
	float shape = texture(shape_atlas, tile + clamp(uv, 0.002, 0.998) * 0.5).r;
	float alpha = clamp((shape - alpha_cut_start) / (alpha_cut_end - alpha_cut_start), 0.0, 1.0);
	if (step(bayer4(FRAGCOORD.xy) + 0.01, alpha) < 0.5) {
		discard;
	}
	// The field's colour where this tuft stands, from the palette; darker down at the roots and
	// where it is pressed down, and each tuft a little its own.
	float patch = texture(color_noise, root_at.xz / color_scale).r;
	vec3 color = texture(color_gradient, vec2(clamp(patch, 0.02, 0.98), 0.5)).rgb;
	ALBEDO = color * tint * mix(0.55, 0.95, smoothstep(0.0, 0.7, height)) * (1.0 - pressed * 0.12);
	// Lit as if it were the ground it stands on, on both sides, so a patch shades like a field
	// rather than a thousand little cards.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
