shader_type spatial;
// Depth of field for one pane (PostProcess): the scene behind this full-screen quad, blurred by
// how far each pixel is from the distance the camera is focused at -- the player. In the summer's
// daytime the distance shimmers in the heat as well: what is far off wavers, as if seen through
// the air rising off hot ground.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
// Metres from the camera to what it is looking at, set every frame by PlayerCamera.
uniform float focus_distance = 15.0;
// Metres either side of that still sharp, and over how many beyond it the blur comes in.
uniform float focus_range = 6.0;
uniform float far_ramp = 40.0;
uniform float near_ramp = 4.0;
// The widest blur, in pixels on a picture 1080 tall, and how much of it is near (in front).
uniform float max_radius = 6.0;
uniform float near_share = 0.6;
// The heat: 0 none, 1 a hot summer's day (PlayerCamera sets it). How far off it starts and is
// at its strongest, and how far a pixel is pushed at most, as a share of the picture's height.
uniform float heat = 0.0;
uniform float heat_from = 18.0;
uniform float heat_full = 80.0;
uniform float heat_push = 0.0035;

const int TAPS = 16;
const float GOLDEN = 2.39996323;

void vertex() {
	// Straight onto the screen, whatever the camera is doing.
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_projection) {
	float d = textureLod(depth_map, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return -view.z / view.w;
}

// How blurred a point this far away is: 0 sharp, 1 the most.
float blur_at(float z) {
	float near_edge = focus_distance - focus_range;
	float far_edge = focus_distance + focus_range;
	if (z > far_edge) {
		return smoothstep(far_edge, far_edge + far_ramp, z);
	}
	return (1.0 - smoothstep(near_edge - near_ramp, near_edge, z)) * near_share;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float scale = VIEWPORT_SIZE.y / 1080.0;
	float reach = max_radius * scale;
	float depth = linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float radius = blur_at(depth) * reach;
	// Heat: rising ripples, mostly up and down, faster and finer the further off.
	float haze = heat * smoothstep(heat_from, heat_full, depth);
	vec2 centre = SCREEN_UV;
	if (haze > 0.001) {
		vec2 at = SCREEN_UV * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float rise = TIME * 1.6;
		vec2 wave = vec2(noise(at * vec2(34.0, 60.0) + vec2(0.0, rise * 3.0)) - 0.5,
				noise(at * vec2(22.0, 48.0) + vec2(17.0, rise * 2.3)) - 0.5);
		centre += wave * vec2(0.35, 1.0) * heat_push * haze * 2.0;
	}
	if (radius < 0.5 && haze < 0.02) {
		discard;
	}
	vec2 pixel = 1.0 / VIEWPORT_SIZE;
	vec3 sum = textureLod(screen, centre, 0.0).rgb;
	float total = 1.0;
	for (int i = 0; i < TAPS; i++) {
		float r = sqrt((float(i) + 0.5) / float(TAPS)) * radius;
		float angle = float(i) * GOLDEN;
		vec2 uv = centre + vec2(cos(angle), sin(angle)) * r * pixel;
		// A tap counts as far as its own blur reaches here, so something sharp in front of a
		// blurred background does not smear out over it.
		float own = blur_at(linear_depth(uv, INV_PROJECTION_MATRIX)) * reach;
		float weight = clamp(own - r + 1.0, 0.0, 1.0);
		sum += textureLod(screen, uv, 0.0).rgb * weight;
		total += weight;
	}
	ALBEDO = sum / total;
	ALPHA = max(clamp(radius - 0.5, 0.0, 1.0), smoothstep(0.02, 0.1, haze));
}
