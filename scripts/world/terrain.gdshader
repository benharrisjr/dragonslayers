shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/visual/painted.gdshaderinc"

// The ground and its cliffs. Colour is per-vertex, baked by ChunkMesher; this textures it.
// Everything is procedural -- there are no texture images -- and tinted by the vertex colours,
// so every biome and season keeps its own palette.
//
//  - Ground: two scales of mottling and a fine speckle across the top.
//  - Wall: rock strata -- noise-warped ledges with cracks -- darkening towards the foot.
//  - Relief: every one of them has a height too, and the light falls on its slopes (bumped).
//  - Edges: the ground's colour hangs a ragged lip over the top of every wall, a strip of
//    the plateau along the lip wears to dirt, rubble gathers at the foot.
//
// What the mesher hands over per vertex (see ChunkMesher.build):
//  COLOR    own colour; alpha marks ground that keeps tracks: 1 snow, 0.5 sand.
//  CUSTOM0  the other side's colour: on a wall the ground above it, on the ground the rock.
//  UV       wall: metres along it (unused: see wall_pattern), height above its foot. Ground: on a lip (x), at a foot (y).
//  UV2      wall: depth below its lip, y = 1. Ground: x = 1 on a ramp; y from 0.2 to 0.45
//           across a bullnose, from its inner edge to its crest and on over (0 elsewhere).
//
// Snow and sand keep the tracks of whatever walks through them (GroundTrails): footprints
// pressed in, a ridge of what each pushed aside round it, a trough ploughed through snow, and
// snow melted to the wet ground by fire. They are relief like the rest -- cut into the surface's
// height, so the sun lights one side of a print and shades the other -- and colour: packed snow
// is duller and bluer, sand turned over is darker. See `trail` below for how they are stored.
// Snow itself lies in a blanket: drifted into soft mounds, banked up against the foot of cliffs
// and glinting; sand is rippled by the wind until something walks across it.

// Winter: ground whose COLOR.a is 1 is under snow.
uniform bool snowy = false;
uniform bool trails_on = false;
// A layer for every tile of ground with marks on it; which layers each tile is on (the one it
// is being marked on now, and the one before that, each plus one; 0 for none); and how long each
// layer has been in use, in the time a print takes to fill in.
uniform sampler2DArray trails : filter_linear, repeat_disable;
uniform sampler2D trail_tiles : filter_nearest, repeat_disable;
uniform float trail_age[64];
// As GroundTrails has them.
const float TRAIL_PIXEL = 0.0625;
const float TRAIL_PITCH = 255.0;
const float TRAIL_TILE_PIXELS = 256.0;
const float TRAIL_LEVELS = 4.0;
// How fast melted snow comes back, against how fast a print fills in.
const float TRAIL_MELT_RATE = 1.0 / 3.0;
// Close to neutral: the scene's colour grade turns any blue in it into a strong blue.
uniform vec3 trodden_color = vec3(0.56, 0.59, 0.67);
// How deep a full print is cut and how high its ridge stands, in metres: snow, then sand.
uniform vec2 print_depth = vec2(0.26, 0.09);
uniform vec2 print_ridge = vec2(0.07, 0.03);
// How much more than true the tracks' slopes catch the light.
uniform float groove = 2.4;
// How high the snow drifts, and how deep it is over the ground it has melted from, in metres.
uniform float drift = 0.22;
uniform float snow_depth = 0.14;
// What shows where fire has melted the snow away: wet, dark ground.
uniform vec3 melted_color = vec3(0.28, 0.26, 0.2);

// How strongly each texture shows through its tint.
uniform float ground_detail : hint_range(0.0, 1.0) = 0.13;
uniform float wall_detail : hint_range(0.0, 1.0) = 0.5;
// Metres of ground colour hanging over the top of a wall, on average.
uniform float lip_depth = 0.32;
// How far in from a lip the dirt rim reaches, as a share of a quadrant (1 m).
uniform float rim_width : hint_range(0.0, 1.0) = 0.6;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.6;
// Height of the rubble band at a wall's foot, in metres.
uniform float foot_height = 0.45;
// A third of the metres between the cross joints in a cliff's columns.
uniform float ledge_spacing = 0.6;

// How deep the textures are cut, over and above true: 0 is flat.
uniform float relief : hint_range(0.0, 4.0) = 1.0;

// The worn paths over the whole map (PathNetwork): 1 down the middle of one.
uniform sampler2D paths : filter_linear, repeat_disable, hint_default_black;
uniform float paths_span = 512.0;
uniform vec3 path_color = vec3(0.5, 0.41, 0.31);

// A painted grass texture (GroundNoise.GRASS), on grassy ground: one repeat every
// `grass_metres`, and a second, larger and turned, laid over it so the repeat does not show.
// Taken as how the ground varies around its own colour (its colours over `grass_mean`, its
// average), so a biome's grass and the seasons still colour it; `grass_own_colour` takes that
// much of the texture's own colours instead.
uniform sampler2D grass_texture : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool grass_textured = false;
uniform vec3 grass_mean = vec3(0.28, 0.437, 0.109);
uniform float grass_metres = 22.0;
uniform float grass_own_colour : hint_range(0.0, 1.0) = 0.2;
uniform float grass_strength : hint_range(0.0, 1.5) = 1.0;
uniform float grass_hue : hint_range(0.0, 1.0) = 0.5;

// The textures noise is read from (GroundNoise): a random number at every texel, three layers of
// noise ready made, and stones.
const float LATTICE = 256.0;
uniform sampler2D lattice : filter_linear, repeat_enable;
const float CELLS = 64.0;
const float CELL_TEXELS = 16.0;
uniform sampler2D layered : filter_linear_mipmap, repeat_enable;
// Stones' cells to the metre.
const float STONES = 3.6;
uniform sampler2D stones : filter_linear_mipmap, repeat_enable;
// log2 of the metres a pixel covers, for this pixel.
float metres_per(vec3 p) {
	vec3 a = dFdx(p);
	vec3 b = dFdy(p);
	return 0.25 * log2(max(dot(a, a) * dot(b, b), 1e-16));
}

varying vec3 world_position;
varying vec4 other_color;
// For the comic light (comic.gdshaderinc), which bends its tones by it; plain lighting takes it as
// the normal itself.
#define RELIEF
varying vec3 relief_normal;
uniform bool relief_is_normal = true;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	other_color = CUSTOM0;
}

float hash(vec2 p) {
	// Wrapped, or the finest detail runs out of float digits across the map and turns to blocks.
	p = mod(p, 289.0);
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Noise worked out in full, where it is magnified so far that the texture's steps would show.
float exact_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float noise(vec2 p) {
	// The lattice is in a texture: one read, where working out its four corners took most of the
	// time the ground did.
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return textureLod(lattice, (mod(i, LATTICE) + u + 0.5) / LATTICE, 0.0).r;
}

// Three layers of noise. `stretch`: how many of its cells there are to the metre.
float fbm(vec2 at, float stretch, float metres_lod) {
	// The mip is worked out from where the pixel is, once, not from each of these.
	return textureLod(layered, at * stretch / CELLS, metres_lod + log2(stretch * CELL_TEXELS)).r;
}

// How much of a detail `frequency` to the metre still shows: gone before it is finer than the
// pixels, which would make it shimmer.
float visible(vec2 at, float frequency) {
	vec2 w = fwidth(at);
	return 1.0 - smoothstep(0.2, 0.55, max(w.x, w.y) * frequency);
}

vec3 grass_paint(vec2 at, float metres) {
	vec3 near = texture(grass_texture, at / grass_metres).rgb;
	vec2 turned = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at / (grass_metres * 2.37) + 0.31;
	vec3 far = texture(grass_texture, turned).rgb;
	return mix(near, far, smoothstep(0.3, 0.7, fbm(at, 0.045, metres)));
}

// The ground's texture, as a brightness around 1.
// `grass`: how much it is grass, which grows in tufts, rather than rock, sand or snow.
float ground_pattern(vec2 at, float grass, float metres, out float height) {
	float patches = fbm(at, 0.16, metres) - 0.5;
	float mottle = fbm(at, 1.9, metres) - 0.5;
	float total = patches * 1.1 + mottle * 0.9;
	height = mottle * 0.07;
	float near = visible(at, 9.0);
	if (near > 0.0) {
		// Small tufts, a few scuffs on bare ground, and a grain finer still. The scuffs are only
		// a shade, not cut in: sunk into the ground they showed as hard-edged dents.
		float bend = noise(at * 0.8) * 2.5;
		float blades = noise(vec2(at.x * 11.0 + bend, at.y * 4.5)) - 0.5;
		float fleck = smoothstep(0.62, 0.8, noise(at * 6.5 + vec2(bend, 0.0)));
		total += (blades * 0.8 * grass - fleck * 0.16 * (1.0 - grass)) * near;
		float grain = (noise(at * 23.0) - 0.5) * visible(at, 23.0);
		total += grain * 0.55;
		height += blades * mix(0.012, 0.035, grass) * near + grain * 0.006;
	}
	return 1.0 + total * ground_detail * 2.0;
}

// Trodden dirt: packed earth, grit and small stones, each with its own shade and a dark edge.
float dirt_pattern(vec2 at, float metres, out float height) {
	float lumps = fbm(at, 1.1, metres) - 0.5;
	float value = 0.95 + lumps * 0.35;
	height = lumps * 0.1;
	float near = visible(at, 5.0);
	if (near > 0.0) {
		// Each stone by how far out from its edge this is (x), its size (y) and its shade (z).
		vec3 stone = textureLod(stones, at * STONES / CELLS, metres + log2(STONES * CELL_TEXELS)).rgb;
		float body = 1.0 - smoothstep(-0.05, 0.0, stone.x);
		float ring = 1.0 - smoothstep(0.0, 0.1, stone.x) - body;
		value += (body * (0.1 + 0.16 * stone.z) - ring * 0.2) * near;
		// Each stone a low dome in a shallow socket.
		float out_from = (stone.x + stone.y) / stone.y;
		float dome = sqrt(max(1.0 - out_from * out_from, 0.0));
		height += (dome * 0.05 - ring * 0.015) * near;
		float crumbs = (noise(at * 9.0) - 0.5) * visible(at, 9.0);
		value += crumbs * 0.16;
		height += crumbs * 0.02;
		float grit = smoothstep(0.68, 0.76, noise(at * 19.0));
		value -= grit * 0.15 * visible(at, 19.0);
	}
	return value;
}

// A cliff face: rock split into upright columns and flutes, as weather leaves it, not courses of
// stone. It is read from where the point is in the world and nothing else -- above all not from
// how far along its own piece of wall it is -- so it runs unbroken round every corner, across
// the short pieces a rounded corner is made of, and from one chunk to the next.
//
// The upright lines come for free: whatever depends only on x and z is the same all the way up,
// on a wall facing any way. A slow lean with height keeps them from being ruled.
float wall_pattern(vec3 p, float metres, out float height) {
	// How the columns lean and wander on the way up.
	vec2 lean = vec2(noise(vec2(p.x * 0.31 + p.z * 0.23, p.y * 0.22)),
			noise(vec2(p.z * 0.29 - p.x * 0.19 + 31.0, p.y * 0.22))) - 0.5;
	vec2 q = p.xz + lean * 0.7;
	// Broad columns, each its own shade, standing a little proud of or behind the next.
	float column = fbm(q, 0.55, metres) - 0.5;
	// Crevices between them: where the wall crosses a contour of the noise.
	float side = noise(q * 0.85 + 11.0) - 0.5;
	float split = abs(side);
	float crevice = 1.0 - smoothstep(0.0, 0.045, split);
	// Narrower flutes and upright grain within a column.
	float flute = abs(noise(q * 2.6 + 3.0) - 0.5);
	float furrow = (1.0 - smoothstep(0.0, 0.07, flute)) * visible(q, 2.6);
	float grain = (noise(q * 7.0) - 0.5) * visible(q, 7.0);
	grain += (noise(q * 19.0) - 0.5) * 0.5 * visible(q, 19.0);
	// A few level cross joints, so a tall face is not one curtain. The rock either side of a
	// crevice breaks at different heights, so they never line up into courses.
	float row = (p.y + step(0.0, side) * 0.9) / (ledge_spacing * 3.0);
	float joint = (1.0 - smoothstep(0.0, 0.05, fract(row))) * step(0.5, hash(vec2(floor(row), 5.1)));
	joint *= visible(vec2(p.y), 1.0 / ledge_spacing);
	height = column * 0.14 - crevice * 0.07 - furrow * 0.03 + grain * 0.015 - joint * 0.03;
	return 1.0 + (column * 0.7 + grain * 0.14 - crevice * 0.55 - furrow * 0.2 - joint * 0.3) * wall_detail;
}


// The marks on one layer at a place in its tile: how trodden, how melted, how heaped up (0 to
// 1). A layer holds how deep each mark would have been when the layer was first used; less how
// far marks have filled in since, that is how deep it is now.
vec3 trail_layer(vec2 uv, float layer) {
	if (layer < 0.5) {
		return vec3(0.0);
	}
	float age = trail_age[int(layer) - 1];
	vec3 then = texture(trails, vec3(uv, layer - 1.0)).rgb * TRAIL_LEVELS;
	return clamp(then - age * vec3(1.0, TRAIL_MELT_RATE, 1.0), 0.0, 1.0);
}

// The tracks at a point on the ground.
vec3 trail(vec2 at) {
	vec2 point = at / TRAIL_PIXEL - 0.5;
	vec2 tile = floor(point / TRAIL_PITCH);
	vec2 layers = texelFetch(trail_tiles, ivec2(tile), 0).rg * 255.0;
	// A tile's last row and column are the next one's first, so this never reads outside it.
	vec2 uv = (point - tile * TRAIL_PITCH + 0.5) / TRAIL_TILE_PIXELS;
	return max(trail_layer(uv, layers.x), trail_layer(uv, layers.y));
}

// The normal of a surface with `height` metres of relief on it, from how that and the position
// change across the screen: no tangents needed, whichever way the surface lies.
vec3 bumped(vec3 normal, vec3 position, float height) {
	vec3 across = dFdx(position);
	vec3 down = dFdy(position);
	vec3 a = cross(down, normal);
	vec3 b = cross(normal, across);
	float area = dot(across, a);
	vec3 slope = sign(area) * (dFdx(height) * a + dFdy(height) * b);
	return normalize(abs(area) * normal - slope);
}

void fragment() {
	float height = 0.0;
	vec3 color = COLOR.rgb;
	float rough = 0.95;
	bool wall = UV2.y > 0.5;
	float metres = metres_per(world_position);
	if (wall) {
		// Everything on the face is placed by where it is in the world, so nothing changes at
		// the joins between one piece of wall and the next. `slice` is a way across the face
		// for the patterns that need two directions: it shifts with height, so it works on a
		// wall facing any way.
		vec2 flat_at = world_position.xz;
		vec2 slice = flat_at + world_position.y * vec2(0.83, 0.37);
		float above_foot = UV.y;
		float below_lip = UV2.x;
		float dirt_height = 0.0;
		vec3 rock = color * wall_pattern(world_position, metres, height);
		// Darker towards the foot, where less light reaches.
		rock *= mix(0.72, 1.0, smoothstep(0.0, 1.2, above_foot));
		// Rubble at the foot: dirt blending up the wall a little.
		float rubble = 1.0 - smoothstep(0.0, foot_height, above_foot + (noise(flat_at * 3.0) - 0.5) * 0.3);
		rock = mix(rock, color * 0.8 * dirt_pattern(slice, metres, dirt_height), rubble * 0.5);
		height = mix(height, dirt_height, rubble * 0.5);
		// The lip: the ground above hangs over the top of the wall in a ragged fringe, with a
		// dark band of shadow under it.
		float reach = lip_depth * (0.35 + 1.3 * fbm(flat_at, 2.2, metres));
		float lip = 1.0 - smoothstep(reach - 0.03, reach + 0.03, below_lip);
		float shadow = smoothstep(reach, reach + 0.05, below_lip) * (1.0 - smoothstep(reach + 0.05, reach + 0.35, below_lip));
		rock *= 1.0 - shadow * 0.3;
		vec3 hanging = other_color.rgb * ground_pattern(slice, 1.0, metres, dirt_height) * 0.88;
		color = mix(rock, hanging, lip);
		// The lip stands proud of the rock.
		height = mix(height, dirt_height + 0.06, lip);
	} else {
		vec2 at = world_position.xz;
		float grassy = smoothstep(0.02, 0.16, COLOR.g - max(COLOR.r * 0.9, COLOR.b));
		float pattern = ground_pattern(at, grassy, metres, height);
		if (grass_textured && grassy > 0.0) {
			vec3 paint = grass_paint(at, metres);
			// Brightness from the texture in full; its shifts of hue at half, and held in, or its
			// little blue would swing the ground to teal wherever it is a shade more.
			vec3 weights = vec3(0.3, 0.59, 0.11);
			float lightness = dot(paint, weights) / dot(grass_mean, weights);
			vec3 hue = clamp((paint / max(dot(paint, weights), 0.001))
					/ (grass_mean / dot(grass_mean, weights)), vec3(0.75), vec3(1.3));
			vec3 shift = lightness * mix(vec3(1.0), hue, grass_hue);
			vec3 painted = mix(color * mix(vec3(1.0), shift, grass_strength), paint,
					grass_own_colour);
			// The texture has broad patches of its own: the noise keeps only its finer half.
			color = mix(color * pattern, painted * (1.0 + (pattern - 1.0) * 0.5), grassy);
		} else {
			color *= pattern;
		}
		float worn_path = texture(paths, at / paths_span).r;
		float dirt_height = 0.0;
		// Worked out only where any of it shows: most of the ground is neither edge nor path.
		float pebbly = worn_path > 0.01 || UV.x > 0.01 || UV.y > 0.01 ? dirt_pattern(at, metres, dirt_height) : 1.0;
		vec3 dirt = mix(COLOR.rgb, other_color.rgb, 0.6) * pebbly;
		float ragged = (fbm(at, 1.4, metres) - 0.5) * 0.6;
		// The strip along a cliff's top, worn down to dirt.
		float rim = smoothstep(1.0 - rim_width, 1.0 - rim_width + 0.25, UV.x + ragged);
		color = mix(color, dirt, rim * rim_strength);
		height = mix(height, dirt_height, rim * rim_strength);
		// Rubble scattered at a cliff's foot.
		float foot = smoothstep(0.55, 0.85, UV.y + ragged);
		color = mix(color, dirt * 0.85, foot * 0.6);
		height = mix(height, dirt_height, foot * 0.6);
		// A worn path: trodden earth, its edge ragged, a little of the ground showing through.
		if (worn_path > 0.01) {
			// Ragged at every scale: wandering, then bites out of it, then crumbs.
			float edge = worn_path + (fbm(at, 0.9, metres) - 0.5) * 0.5 + (fbm(at, 4.5, metres) - 0.5) * 0.28;
			edge += (noise(at * 15.0) - 0.5) * 0.14 * visible(at, 15.0);
			float tread = smoothstep(0.42, 0.5, edge);
			float wear = smoothstep(0.42, 0.95, edge);
			vec3 earth = mix(path_color, COLOR.rgb * 0.8, 0.3) * pebbly;
			earth *= 0.8 + 0.2 * smoothstep(0.42, 0.62, edge);
			earth *= 1.0 + 0.06 * wear;
			// A dark line where it is trodden below the ground beside it.
			color *= 1.0 - 0.22 * smoothstep(0.3, 0.42, edge) * (1.0 - tread);
			color = mix(color, earth, tread * 0.95);
			// Trodden down below the ground beside it.
			height = mix(height, dirt_height - 0.05, tread);
		}
		// A cliff top's bullnose: the same turf that hangs down the face under it, and laid
		// out the same way, so the edge is one thing from the plateau over the round and down
		// onto the rock. It comes in from the ground's own look at the bullnose's inner edge.
		float nose = clamp((UV2.y - 0.2) / 0.25, 0.0, 1.0);
		if (nose > 0.0) {
			float turf_height = 0.0;
			vec2 slice = at + world_position.y * vec2(0.83, 0.37);
			vec3 turf = COLOR.rgb * ground_pattern(slice, 1.0, metres, turf_height) * 0.88;
			float over = smoothstep(0.0, 1.0, nose);
			color = mix(color, turf, over);
			height = mix(height, turf_height + 0.06, over);
		}
	}
	// Snow and sand, and the tracks in them.
	float tracks = 0.0;
	bool snow = snowy && COLOR.a > 0.75 && !wall;
	bool sand = COLOR.a > 0.25 && COLOR.a <= 0.75 && !wall;
	if (snow || sand) {
		vec2 at = world_position.xz;
		float fine = visible(at, 9.0);
		// What a foot left behind it is lumpy, where the ground round it is smooth.
		float crumbs = (noise(at * 13.0) - 0.5) * fine;
		// Marks are a little ragged, not the smooth blobs they are stored as.
		float speck = noise(at * 31.0);
		vec2 ragged = vec2(speck - 0.5, crumbs);
		vec3 marks = trails_on ? trail(at + ragged * 0.03 * fine) : vec3(0.0);
		float trodden = marks.r;
		float heaped = marks.b * (1.0 - trodden);
		// Darker where the ground closes in round it: the foot of a print's walls.
		float walls = trodden * (1.0 - trodden) * 4.0;
		if (snow) {
			float melted = marks.g > 0.02 ? smoothstep(0.1, 0.8, marks.g + (fbm(at, 2.6, metres) - 0.5) * 0.3) : 0.0;
			// The blanket: drifts, deeper against the foot of a cliff, a soft bank down to
			// where it has melted.
			float mounds = fbm(at, 0.22, metres) - 0.5;
			float lying = mounds * drift + UV.y * 0.12 - melted * snow_depth;
			// Snow smooths over what the ground under it is rough with.
			height *= 0.35;
			// Lifted towards white: snow is the brightest thing the sun lights.
			color = min(color * (1.1 + mounds * 0.1), vec3(1.0));
			// Glints, where a crystal faces the sun.
			float glint = smoothstep(0.86, 0.93, speck) * visible(at, 31.0);
			color += glint * 0.1 * (1.0 - trodden);
			rough -= glint * 0.5;
			tracks = -trodden * print_depth.x + heaped * print_ridge.x;
			tracks += crumbs * (trodden * 0.03 + heaped * 0.05);
			// Packed down, snow is duller and bluer, and its walls are in their own shade.
			color = mix(color, color * trodden_color, trodden * 0.9);
			color *= 1.0 - walls * 0.14;
			color *= 1.0 + heaped * 0.05;
			// Slush at the melting edge, then the ground.
			float slush = melted * (1.0 - melted) * 4.0;
			color = mix(color, color * vec3(0.7, 0.74, 0.8), slush * 0.5);
			color = mix(color, melted_color * (0.85 + crumbs * 0.3), smoothstep(0.45, 0.75, melted));
			rough = mix(rough, 0.45, smoothstep(0.45, 0.75, melted));
			tracks = mix(tracks, 0.0, smoothstep(0.45, 0.75, melted)) + lying;
		} else {
			// The wind's ripples, which a foot rubs out.
			float bend = fbm(at, 0.3, metres) * 5.0;
			float ripple = sin((at.x * 0.8 + at.y * 0.45) * 9.0 + bend * 6.0);
			float calm = smoothstep(0.35, 0.6, fbm(at, 0.09, metres));
			float untouched = 1.0 - max(trodden, marks.b);
			tracks = ripple * 0.006 * calm * untouched * visible(at, 2.0);
			tracks += -trodden * print_depth.y + heaped * print_ridge.y;
			tracks += crumbs * (trodden * 0.012 + heaped * 0.02);
			// Sand turned over is damper and darker than the dry sand on top.
			color *= 1.0 - trodden * 0.2 - walls * 0.1;
			color *= 1.0 + heaped * 0.04;
			// Scorched where fire has stood on it.
			color = mix(color, color * vec3(0.5, 0.46, 0.42), smoothstep(0.1, 0.8, marks.g) * 0.6);
		}
	}
	relief_normal = bumped(NORMAL, VERTEX, height * relief + tracks * groove);
	if (relief_is_normal) {
		NORMAL = relief_normal;
	}
	// Painted above in colours as they look (the vertex colours are, and every threshold and
	// mix was chosen that way); handed over in linear light.
	ALBEDO = painted(color);
	ROUGHNESS = rough;
}
