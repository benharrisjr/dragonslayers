shader_type spatial;
// Rain and snow (Weather), one part of it per material:
//   0  falling   a raindrop's streak, upright and turned to the camera; or a snowflake
//   1  ring      a ripple spreading where a drop landed, lying on the ground or the water
//   2  splash    a few droplets jumping up out of it, turned to the camera
//   3  settled   a flake lying where it landed, fading away
// The landed ones carry when they landed (x) and how long they last (y) in their custom data,
// against `now`, the weather's own clock.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform int part = 0;
uniform bool snow = false;
uniform float now = 0.0;
// Dimmed at night, as the world round it is.
uniform float brightness = 1.0;

varying float age;
varying float seed;

void vertex() {
	age = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.001);
	seed = INSTANCE_CUSTOM.z;
	vec3 origin = MODEL_MATRIX[3].xyz;
	if (part == 0 && !snow) {
		// Upright, turned about the vertical to face the camera.
		vec3 toward = INV_VIEW_MATRIX[3].xyz - origin;
		toward.y = 0.0;
		toward = normalize(toward + vec3(0.0001, 0.0, 0.0));
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
				vec4(toward, 0.0), vec4(origin, 1.0));
	} else if (part == 0 || part == 2) {
		// Facing the camera, at the instance's own size.
		float size = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(normalize(INV_VIEW_MATRIX[0]) * size,
				normalize(INV_VIEW_MATRIX[1]) * size, normalize(INV_VIEW_MATRIX[2]) * size,
				vec4(origin, 1.0));
		if (part == 2) {
			// Stood on the ground it splashed from.
			VERTEX.y += 0.2;
		}
	}
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 tint = snow ? vec3(0.97, 0.98, 1.0) : vec3(0.78, 0.86, 0.95);
	float alpha = 0.0;
	if (part == 0) {
		if (snow) {
			alpha = smoothstep(1.0, 0.25, length(p)) * 0.95;
		} else {
			// Thin, brightest in the middle, fading at both ends.
			alpha = (1.0 - abs(p.x)) * (1.0 - p.y * p.y) * 0.6;
		}
	} else if (part == 1) {
		// A thin ring spreading out and fading; a second, slower one inside it.
		float t = clamp(age, 0.0, 1.0);
		float r = length(p);
		float edge = mix(0.15, 0.95, sqrt(t));
		float ring = smoothstep(0.09, 0.0, abs(r - edge))
				+ smoothstep(0.07, 0.0, abs(r - edge * 0.55)) * 0.5;
		alpha = ring * (1.0 - t) * 0.6 * step(age, 1.0) * step(0.0, age);
	} else if (part == 2) {
		// Four or five droplets flung up and out on arcs, over the first half of the ring's life.
		float t = clamp(age * 1.9, 0.0, 1.0);
		vec2 q = vec2(p.x, -p.y);
		for (int k = 0; k < 5; k++) {
			float side = (float(k) - 2.0) / 2.0 + (seed - 0.5) * 0.3;
			float jump = 0.8 + fract(seed * 7.0 + float(k) * 0.37) * 0.5;
			vec2 drop = vec2(side * 0.75 * t, -0.95 + jump * 3.2 * t - 3.4 * t * t);
			alpha += smoothstep(0.11, 0.03, length(q - drop));
		}
		alpha *= (1.0 - t) * step(age * 1.9, 1.0) * step(0.0, age) * 0.85;
	} else {
		// A flake on the ground, going as it nears the end of its time.
		float t = clamp(age, 0.0, 1.0);
		float r = length(p) / mix(1.0, 0.4, t);
		alpha = smoothstep(1.0, 0.3, r) * (1.0 - smoothstep(0.55, 1.0, t)) * step(0.0, age) * 0.95;
	}
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = tint * brightness;
	// Thin: it is laid over the picture in linear light, where a little white goes a long way.
	ALPHA = clamp(alpha, 0.0, 1.0) * 0.6;
}
