shader_type spatial;
// A cut gem: mirror-smooth facets that each flash white as they turn through the light, a glow
// from inside, and a bright rim where the stone turns away. Its own shader, so the comic look
// leaves it alone: a gem should glint, not be drawn in bands.
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec3 gem_color : source_color = vec3(0.25, 0.85, 0.35);
// The diamond is clear: see-through in the middle of a facet, bright at its edges.
uniform float clear = 0.0;
// How strongly it glows from inside, and how hard its facets flash.
uniform float inner_glow = 0.45;
uniform float flash = 3.2;

void fragment() {
	// Flat shaded, so each facet has one normal and flashes as a whole.
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	// The flashes: facets catching a light from over the viewer's shoulder, and a second from
	// the other side, so a spinning gem winks two or three times a turn.
	float key = pow(clamp(dot(n, normalize(vec3(0.5, 0.75, 0.45))), 0.0, 1.0), 48.0);
	float fill = pow(clamp(dot(n, normalize(vec3(-0.6, 0.35, 0.7))), 0.0, 1.0), 64.0) * 0.6;
	float rim = pow(1.0 - facing, 3.0);
	ALBEDO = gem_color * mix(0.6, 0.25, clear);
	METALLIC = 0.25;
	ROUGHNESS = 0.05;
	SPECULAR = 1.0;
	EMISSION = gem_color * (inner_glow * (0.6 + 0.4 * facing) + rim * 0.9)
			+ vec3(1.0) * (key + fill) * flash;
	if (clear > 0.0) {
		ALPHA = mix(1.0, 0.45 + 0.55 * rim + key, clear);
	}
}
