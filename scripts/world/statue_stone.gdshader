shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

// The stone a hero is turned to (PlayerStatue): grey, mottled lighter and darker, with fine
// specks and the odd dark vein. Worked out from where each point is on the model rather than
// from a texture, so it lies the same over a helmet, a cloak and a sword, and moves with the
// statue when that is pushed.

uniform vec3 stone_color : source_color = vec3(0.6, 0.6, 0.57);
uniform vec3 dark_color : source_color = vec3(0.37, 0.38, 0.39);
uniform float grain = 16.0;

varying vec3 at;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 p = at * grain;
	float mottle = noise(p) * 0.55 + noise(p * 2.6) * 0.3 + noise(p * 6.5) * 0.15;
	float speck = step(0.8, noise(p * 14.0));
	float vein = smoothstep(0.02, 0.0, abs(noise(p * 0.35 + vec3(3.7)) - 0.5));
	vec3 stone = mix(dark_color, stone_color, smoothstep(0.2, 0.8, mottle) * 0.55 + 0.45);
	stone = mix(stone, dark_color * 0.55, vein * 0.75);
	stone *= 1.0 - speck * 0.12;
	ALBEDO = stone;
	ROUGHNESS = 0.95;
}
