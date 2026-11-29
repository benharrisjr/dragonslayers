shader_type sky;

// The sky over the world: a gradient from the horizon up that runs through day, sunset and night
// with the sun's height, two layers of drifting cloud laid over it, stars at night, and the sun
// and the moon as discs with a glow round them. Adapted from a sky shader supplied with the
// project's assets; what is different:
//   - the sun's way comes from DayNight (sun_direction), not the first directional light: the
//     world has two (the sun and the moon) and only one is on at a time, so LIGHT0 would be the
//     moon all night and the sky would think it was day;
//   - `overcast` (spring's rain) thickens the cloud, greys every colour and hides the sun, moon
//     and stars;
//   - the colours are the ones DayNight's procedural sky used, so the haze and the light the
//     world was tuned to still match the sky behind them;
//   - a few clamps had their arguments the wrong way round.

group_uniforms Sky;
uniform vec4 sky_day : source_color = vec4(0.35, 0.55, 0.85, 1.0);
uniform vec4 horizon_day : source_color = vec4(0.72, 0.82, 0.9, 1.0);
uniform vec4 horizon_sunset : source_color = vec4(1.0, 0.56, 0.32, 1.0);
uniform vec4 sky_sunset : source_color = vec4(0.2, 0.26, 0.5, 1.0);
uniform vec4 horizon_night : source_color = vec4(0.1, 0.14, 0.27, 1.0);
uniform vec4 sky_night : source_color = vec4(0.03, 0.05, 0.14, 1.0);
uniform vec4 ground_day : source_color = vec4(0.28, 0.3, 0.28, 1.0);
uniform vec4 ground_night : source_color = vec4(0.03, 0.04, 0.08, 1.0);
uniform float horizon_exponent = 2.0;
// The way to the sun (DayNight.sun_direction); the moon is opposite it.
uniform vec3 sun_direction = vec3(0.0, 0.8, 0.6);
// 0 under an open sky, 1 under rain clouds.
uniform float overcast : hint_range(0.0, 1.0) = 0.0;

group_uniforms Clouds;
uniform sampler2D cloud_tex_01 : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_tex_02 : filter_linear_mipmap, repeat_enable;
uniform vec4 cloud_color : source_color = vec4(0.95, 0.95, 0.97, 1.0);
uniform vec2 cloud_tiling = vec2(1.0);
uniform vec2 wind_speed = vec2(0.12, 0.07);
uniform float cloud_density : hint_range(0.0, 5.0, 0.1) = 0.8;
uniform float cloud_depth = 2.0;
uniform float cloud_shape_exponent = 2.0;
uniform float cloud_occlude_exponent = 1.0;

group_uniforms Stars;
uniform sampler2D night_noise_01 : filter_linear, repeat_enable;
uniform sampler2D night_noise_02 : filter_linear, repeat_enable;

group_uniforms Sun;
uniform float sun_scale = 0.04;
uniform float sun_strength = 6.0;
uniform vec4 sun_color : source_color = vec4(1.0, 0.92, 0.55, 1.0);

group_uniforms Moon;
uniform float moon_scale = 0.025;
uniform float moon_strength = 4.0;
uniform vec4 moon_color : source_color = vec4(0.7, 0.76, 0.9, 1.0);

float plane_intersection(vec3 origin, vec3 normal, vec3 ray_start, vec3 ray_dir) {
	return dot(origin - ray_start, normal) / dot(ray_dir, normal);
}

float get_cloud_height(sampler2D tex, vec2 uv, float density) {
	float height = texture(tex, uv).r;
	height = clamp((height - (1.0 - density)) / density, 0.0, 1.0);
	return pow(height, cloud_shape_exponent);
}

void sky() {
	vec3 sun_dir = normalize(sun_direction);
	float blend = sun_dir.y;
	float density = mix(cloud_density, 1.6, overcast);
	// The cloud layer is a plane overhead; a ray towards it meets it at t.
	float t = plane_intersection(vec3(0.0, 1.0, 0.0), vec3(0.0, -1.0, 0.0), vec3(0.0), EYEDIR);

	float cloud_value = 0.0;
	if (t >= 0.0) {
		vec3 wind = vec3(wind_speed.x, 0.0, wind_speed.y) * TIME * 0.1;
		vec3 tiling = vec3(cloud_tiling.x, 1.0, cloud_tiling.y) * 0.2;
		vec3 cloud_pos1 = EYEDIR * t * tiling + wind;
		vec3 cloud_pos2 = EYEDIR * t * tiling + wind * 0.5;
		float height1 = get_cloud_height(cloud_tex_01, cloud_pos1.xz, density);
		float height2 = get_cloud_height(cloud_tex_02, cloud_pos2.xz, density);
		// Looked up again a little further along the ray, by how thick the cloud is there: a
		// cheap parallax that gives the cloud some depth.
		cloud_pos1 += EYEDIR * height1 * cloud_depth * 0.1;
		cloud_pos2 += EYEDIR * height2 * cloud_depth * 0.1;
		height1 = get_cloud_height(cloud_tex_01, cloud_pos1.xz, density);
		height2 = get_cloud_height(cloud_tex_02, cloud_pos2.xz, density);
		cloud_value = min(height1, height1 * height2);
		cloud_value = mix(cloud_value, max(cloud_value, 0.85), overcast);
		cloud_value *= smoothstep(0.0, 0.12, EYEDIR.y);
	}

	float sun_distance = clamp(1.0 - distance(EYEDIR, sun_dir) - pow(cloud_value, cloud_occlude_exponent), 0.0, 1.0);
	float sun_disc = smoothstep(1.0 - sun_scale, 1.0, sun_distance);
	float sun_glow = clamp(pow(sun_distance, 4.0) * 0.07, 0.0, 1.0);
	vec3 sun = sun_color.rgb * sun_strength * max(sun_disc, sun_glow);

	float moon_distance = clamp(1.0 - distance(EYEDIR, -sun_dir) - pow(cloud_value, cloud_occlude_exponent * 2.0), 0.0, 1.0);
	float moon_disc = smoothstep(1.0 - moon_scale, 1.0, moon_distance);
	float moon_glow = clamp(pow(moon_distance, 8.0) * 0.07, 0.0, 1.0);
	vec3 moon = moon_color.rgb * moon_strength * max(moon_disc, moon_glow);

	vec2 star_uv = (EYEDIR / (1.0 - abs(t) * 0.05)).xz;
	float night_noise = texture(night_noise_02, star_uv).r;
	float stars = smoothstep(0.955, 0.985, texture(night_noise_01, star_uv * 1.5).r);
	float night_blend = clamp(-blend * 3.0, 0.0, 1.0);
	stars = clamp(stars - cloud_value * 2.0, 0.0, 1.0) * night_blend * (1.0 - overcast) + night_noise * 0.01;

	vec3 horizon_color = mix(horizon_sunset.rgb, horizon_day.rgb, clamp(blend * 2.5, 0.0, 1.0));
	horizon_color = mix(horizon_night.rgb, horizon_color, pow(clamp(1.0 + blend * 2.5, 0.0, 1.0), 4.0));
	vec3 sky_night_mix = sky_night.rgb * (night_noise * 0.5 + 0.5);
	vec3 sky_color = mix(sky_sunset.rgb, sky_day.rgb, clamp(blend * 2.5, 0.0, 1.0));
	sky_color = mix(sky_night_mix, sky_color, clamp(pow(1.0 + blend * 2.5, 4.0), 0.0, 1.0));

	// Under rain clouds, all of it a flat grey, as light as the day is.
	float day = smoothstep(-0.1, 0.25, blend);
	vec3 grey = mix(vec3(0.05, 0.06, 0.08), vec3(0.56, 0.59, 0.64), day);
	horizon_color = mix(horizon_color, grey * 1.15, overcast);
	sky_color = mix(sky_color, grey, overcast);

	vec3 sky = mix(sky_color, horizon_color, pow(1.0 - abs(EYEDIR.y), horizon_exponent));
	// Clouds lit by the day, dim at night, warm at sunset.
	vec3 lit_cloud = cloud_color.rgb * mix(0.12, 1.0, day);
	lit_cloud = mix(lit_cloud, lit_cloud * vec3(1.0, 0.72, 0.55), clamp(1.0 - abs(blend - 0.06) / 0.24, 0.0, 1.0) * 0.6);
	lit_cloud = mix(lit_cloud, grey * 1.05, overcast * 0.8);
	sky = mix(sky, lit_cloud, pow(cloud_value, 0.8));
	sky += stars;

	// Below the horizon: the ground's colour, as the procedural sky had it.
	vec3 ground = mix(ground_night.rgb, ground_day.rgb, day);
	sky = mix(sky, mix(ground, horizon_color, clamp(EYEDIR.y + 1.0, 0.0, 1.0) * 0.6),
			smoothstep(0.0, -0.08, EYEDIR.y));

	float above = clamp(pow(EYEDIR.y + 1.0, 16.0), 0.0, 1.0);
	sky += (sun + moon) * above * (1.0 - overcast);
	COLOR = sky;
}
