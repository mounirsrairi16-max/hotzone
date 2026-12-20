shader_type sky;
// Realistic war-game sky: a deep zenith-to-pale-horizon gradient, a flat
// layer of broken clouds with lit edges and shaded bases, sun disc + halo,
// and an atmospheric haze band that melts into the fog at the horizon.
// Code-only: no textures, so it adds no size to the game. It is rendered
// once into the radiance cubemap (static, no TIME), so it is cheap on mobile.

uniform vec3 sky_top : source_color = vec3(0.15, 0.34, 0.66);
uniform vec3 sky_horizon : source_color = vec3(0.74, 0.78, 0.82);
uniform vec3 horizon_tint : source_color = vec3(1.0, 0.86, 0.70);
uniform vec3 ground_color : source_color = vec3(0.50, 0.48, 0.44);
uniform vec3 cloud_light : source_color = vec3(0.94, 0.94, 0.93);
uniform vec3 cloud_dark : source_color = vec3(0.50, 0.52, 0.56);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_scale = 1.0;
uniform float cloud_sharpness : hint_range(0.05, 1.5) = 0.5;
uniform vec2 cloud_offset = vec2(0.0, 0.0);
uniform vec3 sun_color_tint : source_color = vec3(1.0, 0.86, 0.68);
uniform float sun_glow = 0.5;
uniform float sun_disc_size = 0.9;
uniform float haze = 0.5;
uniform float horizon_curve = 0.35;
uniform float gradient_power = 2.2;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.55;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(13.7, 7.3);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : vec3(0.0, 0.5, -0.8);
	float sun_dot = clamp(dot(dir, sun_dir), 0.0, 1.0);
	float toward_sun = clamp(dot(normalize(dir.xz + vec2(0.0001)), normalize(sun_dir.xz + vec2(0.0001))), 0.0, 1.0);
	toward_sun = pow(toward_sun, 3.0);

	// Base gradient: deep zenith fading to a pale horizon.
	float t = clamp(pow(1.0 - up, gradient_power + horizon_curve * 2.0), 0.0, 1.0);
	vec3 col = mix(sky_top, sky_horizon, t);
	// Warm scatter on the horizon toward the sun.
	col = mix(col, col * horizon_tint * 1.06, toward_sun * (1.0 - smoothstep(0.0, 0.32, up)) * 0.8);

	// Clouds: a flat layer projected on a plane high above the ground.
	vec2 uv = dir.xz / (dir.y + 0.14) * 1.15 * cloud_scale + cloud_offset;
	float n = fbm(uv);
	float thr = 1.0 - cloud_cover;
	float cov = smoothstep(thr, thr + cloud_sharpness, n);
	// Melt the layer into the horizon haze.
	cov *= smoothstep(0.015, 0.20, dir.y);
	// Fake self-shadow: compare to a sample shifted toward the sun.
	vec2 sun_uv = normalize(sun_dir.xz + vec2(0.0001)) * 0.35;
	float n2 = fbm(uv + sun_uv);
	float lit = clamp(0.5 + (n - n2) * 3.4 + toward_sun * 0.22, 0.0, 1.0);
	vec3 ccol = mix(cloud_dark, cloud_light, lit);
	ccol = mix(ccol, sun_color_tint, sun_dot * sun_dot * 0.4);
	col = mix(col, ccol, cov * 0.92);

	// Sun: soft disc + wide halo (hidden behind thick cloud).
	float disc = smoothstep(cos(radians(sun_disc_size)), cos(radians(sun_disc_size * 0.55)), sun_dot);
	float halo = pow(sun_dot, 48.0) * 1.1 + pow(sun_dot, 8.0) * 0.3;
	vec3 sun_col = LIGHT0_ENABLED ? (LIGHT0_COLOR * min(LIGHT0_ENERGY, 3.0)) : vec3(1.0);
	col += sun_color_tint * halo * sun_glow * (0.35 + 0.65 * (1.0 - cov * 0.8));
	col += sun_col * disc * 8.0 * (1.0 - cov * 0.9);

	// Atmospheric haze band above the horizon.
	float hz = exp(-up * (9.0 - haze * 5.0));
	col = mix(col, mix(sky_horizon, sun_color_tint, toward_sun * 0.5) * 1.03, hz * haze);

	// Below the horizon: ground haze.
	if (dir.y < 0.0) {
		col = mix(col, ground_color, smoothstep(0.0, -0.12, dir.y) * 0.85);
	}
	COLOR = col;
}
