shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert;
#include "res://scripts/visual/painted.gdshaderinc"

// Fallen leaves. Each leaf is one MultiMesh instance lying on the ground or heaped in a pile.
// Where they land and tumble is LeafField's business (on the CPU, so a scattered pile stays
// scattered); this draws each as one of fifty photographed dry leaves -- its colour, its outline,
// its normal map and its roughness, from the atlas in art/leaves -- cupped or curled, paler
// underneath, and adds the moment-to-moment life: a leaf near a body lifts and flutters as it
// passes, and every leaf stirs a little in the breeze.
//
// INSTANCE_CUSTOM.rgb tints each leaf. Its alpha is which leaf of the atlas it is (the whole
// part of alpha x leaf_count) and how it curls (the fraction).

uniform vec4 pushers[16];
uniform int pusher_count = 0;
uniform float flutter = 0.3;
// The atlas (tools/pack_leaves.py). Colour, with alpha the outline; and red and green the
// normal's x and y, blue the roughness. Rows of slots: the first broad_count leaves take two
// slots each, the rest are narrow and take one.
uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_detail : filter_linear_mipmap, repeat_disable;
uniform float leaf_count = 50.0;
uniform float broad_count = 20.0;
uniform vec2 atlas_slots = vec2(16.0, 5.0);
// The side of a leaf's sheet in metres, unscaled (LeafField.SHEET).
uniform float sheet = 0.26;
// How far a leaf's own tilt, rather than the ground's, decides how the light falls on it.
uniform float tilt : hint_range(0.0, 1.0) = 0.55;
// How deep the veins and wrinkles of the normal map are.
uniform float vein_depth : hint_range(0.0, 3.0) = 1.0;
uniform float sheen : hint_range(0.0, 1.0) = 0.35;

varying vec3 tint;
varying vec2 map_uv;
varying float curl;
// The leaf's own right and tip-ward directions, in the world: the normal map's x and y.
varying vec3 leaf_right;
varying vec3 leaf_tip;

void vertex() {
	tint = painted(INSTANCE_CUSTOM.rgb);
	float which = INSTANCE_CUSTOM.a * leaf_count;
	float leaf = min(floor(which), leaf_count - 1.0);
	curl = which - leaf;
	float narrow = step(broad_count, leaf);
	float slot = mix(leaf * 2.0, broad_count + leaf, narrow);
	// Tip at the top of its slot (or its two).
	map_uv = (vec2(mod(slot, atlas_slots.x), floor(slot / atlas_slots.x))
			+ vec2(UV.x * (2.0 - narrow), 1.0 - UV.y)) / atlas_slots;
	leaf_right = normalize(MODEL_MATRIX[0].xyz);
	leaf_tip = -normalize(MODEL_MATRIX[2].xyz);
	// A narrow leaf's sheet is half as wide.
	VERTEX -= MODEL_MATRIX[0].xyz * (UV.x - 0.5) * sheet * 0.5 * narrow;
	vec3 root = MODEL_MATRIX[3].xyz;
	// How far this vertex is from the leaf's middle: the edges move, the middle stays put.
	float edge = length(VERTEX - root);
	// Some lie cupped, some curl their ends up as they dry, a few arch over.
	vec3 leaf_up = normalize(MODEL_MATRIX[1].xyz);
	float size = length(MODEL_MATRIX[1].xyz);
	float ends = (UV.y - 0.5) * 2.0;
	float sides = (UV.x - 0.5) * 2.0;
	VERTEX += leaf_up * size * (ends * ends * (curl - 0.35) * 0.05 + sides * sides * (0.6 - curl) * 0.03);
	float stir = 0.0;
	vec3 shove = vec3(0.0);
	for (int i = 0; i < pusher_count; i++) {
		vec3 away = root - pushers[i].xyz;
		float above = abs(away.y);
		away.y = 0.0;
		float dist = length(away);
		float radius = pushers[i].w + 0.4;
		if (dist < radius && above < 2.0) {
			float strength = 1.0 - dist / radius;
			stir = max(stir, strength);
			shove += (dist > 0.001 ? away / dist : vec3(1.0, 0.0, 0.0)) * strength * 0.12;
		}
	}
	float phase = TIME * 13.0 + root.x * 3.1 + root.z * 2.3;
	float breeze = sin(TIME * 2.1 + root.x * 0.8 + root.z * 0.6) * 0.015;
	VERTEX.y += edge * (sin(phase) * stir * flutter + breeze) + stir * 0.08;
	VERTEX += shove;
}

void fragment() {
	vec4 leaf = texture(leaf_albedo, map_uv);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 detail = texture(leaf_detail, map_uv).rgb;
	// Lifted a little, so the darkest of the photographs is a dark leaf and not a black hole.
	vec3 color = (leaf.rgb * 1.1 + vec3(0.025, 0.03, 0.015)) * tint;
	// The underside is paler and duller.
	if (!FRONT_FACING) {
		color = mix(color, vec3(dot(color, vec3(0.33))), 0.3) * 1.12;
	}
	ALBEDO = color;
	ROUGHNESS = detail.b;
	SPECULAR = sheen;
	// Its veins and wrinkles, from the normal map, laid along the leaf.
	vec2 bump = (detail.rg * 2.0 - 1.0) * vein_depth;
	vec3 own = normalize(NORMAL + mat3(VIEW_MATRIX) * (leaf_right * bump.x + leaf_tip * bump.y));
	// Lit partly as the ground under it, on both sides, so a leaf seen edge-on or from below is
	// not a black sliver; partly by its own tilt, so a heap of them is not one flat colour.
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	if (dot(own, up) < 0.0) {
		own = reflect(own, up);
	}
	NORMAL = normalize(mix(up, own, tilt));
}
