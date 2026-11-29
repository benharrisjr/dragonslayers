shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// A pine's needles and its bark (PineTree). Each one's map gives how light each texel is (red), how
// high (green) and, on a fringe, where there is needle at all (alpha); the normal map gives the
// light something to catch. Colour runs from dark_color to light_color by that and by how far out
// on the tree it is (COLOR.r).

uniform sampler2D mat_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D mat_normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D fringe_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D fringe_normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 dark_color : source_color = vec3(0.1);
uniform vec3 light_color : source_color = vec3(0.5);
uniform vec3 bark_dark : source_color = vec3(0.1, 0.06, 0.04);
uniform vec3 bark_light : source_color = vec3(0.45, 0.31, 0.2);
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.86, 0.9, 0.96);
uniform float normal_depth = 1.2;
uniform float sway = 0.012;
// Under the comic look the needles' shades come in this many flat steps; 0 leaves them smooth.
uniform float shade_steps = 0.0;

#define RELIEF
varying vec3 relief_normal;
uniform bool relief_is_normal = true;

varying flat float tree;
varying float up;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	tree = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 437.5);
	float phase = tree * 6.28;
	float bend = VERTEX.y * VERTEX.y;
	VERTEX.x += (sin(TIME * 1.1 + phase) + 0.4 * sin(TIME * 2.7 + phase * 3.0)) * sway * bend;
	VERTEX.z += cos(TIME * 0.9 + phase) * sway * 0.7 * bend;
	// The needles' ends stir a little more than what they grow from.
	VERTEX += NORMAL * sin(TIME * 2.3 + phase + VERTEX.x * 40.0 + VERTEX.z * 31.0) * 0.0025
			* (UV2.x == 1.0 ? UV.y : 0.0);
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	bool fringe = UV2.x > 0.5 && UV2.x < 1.5;
	bool bark = UV2.x >= 1.5;
	// Which mip to use is worked out here, so that only the maps needed are read.
	vec2 across = dFdx(UV);
	vec2 down = dFdy(UV);
	vec4 texel;
	vec3 tilt;
	if (fringe) {
		vec2 at = vec2(UV.x, clamp(UV.y, 0.01, 0.99));
		texel = textureGrad(fringe_map, at, across, down);
		tilt = textureGrad(fringe_normal_map, at, across, down).xyz;
	} else if (bark) {
		texel = textureGrad(bark_map, UV, across, down);
		tilt = textureGrad(bark_normal_map, UV, across, down).xyz;
	} else {
		texel = textureGrad(mat_map, UV, across, down);
		tilt = textureGrad(mat_normal_map, UV, across, down).xyz;
	}
	if (fringe) {
		// What shows through from a distance is the average of needle and gap.
		if (texel.a < 0.42) {
			discard;
		}
		texel.rg /= max(texel.a, 0.4);
	}
	// Shaded as the surface it grows from, whichever side of it is seen.
	vec3 normal = FRONT_FACING ? NORMAL : -NORMAL;
	tilt = tilt * 2.0 - 1.0;
	tilt.xy *= bark ? normal_depth * 1.4 : normal_depth;
	relief_normal = normalize(TANGENT * tilt.x + BINORMAL * tilt.y + normal * max(tilt.z, 0.2));
	NORMAL = relief_is_normal ? relief_normal : normal;

	float light = texel.r * (0.45 + 0.75 * COLOR.r) + (COLOR.g - 0.5) * 0.16;
	if (shade_steps > 0.0) {
		float stepped = light * shade_steps;
		float edge = max(fwidth(stepped), 0.05);
		light = (floor(stepped) + smoothstep(0.5 - edge, 0.5 + edge, fract(stepped))) / shade_steps;
	}
	vec3 color = mix(bark ? bark_dark : dark_color, bark ? bark_light : light_color, clamp(light, 0.0, 1.0));
	color *= 0.82 + 0.36 * tree;
	color = mix(color, color * vec3(1.12, 1.0, 0.85), fract(tree * 7.0));
	// Snow lies on what faces up, the raised needles first, and not under the layer above.
	float lies = smoothstep(0.4, 0.75, up * 0.75 + texel.g * 0.5 + (COLOR.g - 0.5) * 0.3 - (1.0 - COLOR.r) * 0.35);
	color = mix(color, snow_color * (0.8 + 0.2 * texel.r), lies * snow * (bark ? 0.3 : 0.92));
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
