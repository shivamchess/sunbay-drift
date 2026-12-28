shader_type sky;

uniform float time_of_day : hint_range(0.0, 24.0) = 17.2;
uniform vec3 sun_dir = vec3(-0.62, 0.24, -0.75);
uniform float cloud_speed = 0.015;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.04;
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sdir = normalize(sun_dir);
	float sun_h = clamp(sdir.y, -0.5, 1.0);

	// Atmospheric blend factors: day vs sunset/dawn vs night
	float day_t = smoothstep(-0.04, 0.34, sun_h);
	float sunset_t = smoothstep(-0.18, 0.08, sun_h) * (1.0 - smoothstep(0.18, 0.52, sun_h));
	float night_t = 1.0 - smoothstep(-0.16, 0.06, sun_h);

	// Zenith & horizon gradients
	vec3 zenith = mix(vec3(0.018, 0.032, 0.085), vec3(0.12, 0.36, 0.72), day_t);
	zenith = mix(zenith, vec3(0.18, 0.24, 0.48), sunset_t * 0.75);
	vec3 horizon = mix(vec3(0.05, 0.08, 0.16), vec3(0.56, 0.72, 0.88), day_t);
	horizon = mix(horizon, vec3(0.92, 0.48, 0.24), sunset_t * 0.90);

	float elev = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(elev, 0.58));

	// Mie forward atmospheric scattering around sun disc
	float mu = max(dot(dir, sdir), 0.0);
	vec3 scatter_col = mix(vec3(1.0, 0.52, 0.22), vec3(1.0, 0.94, 0.80), day_t);
	col += scatter_col * (pow(mu, 8.0) * 0.32 * (0.4 + sunset_t * 0.9));
	col += vec3(1.0, 0.95, 0.84) * smoothstep(0.9975, 0.9993, mu) * 2.2 * (1.0 - night_t);

	// Pinpoint twinkling night stars (3D cell hash prevents horizon stretching)
	if (night_t > 0.2 && dir.y > 0.04) {
		vec3 sp = dir * 115.0;
		vec3 sc = floor(sp);
		vec3 sf = fract(sp) - 0.5;
		float st = fract(sin(dot(sc, vec3(127.1, 311.7, 74.7))) * 43758.5453);
		if (st > 0.985) {
			float d = length(sf);
			float tw = 0.75 + 0.25 * sin(TIME * 2.4 + st * 80.0);
			col += vec3(0.86, 0.91, 1.0) * smoothstep(0.32, 0.05, d) * night_t * 0.95 * tw;
		}
	}

	// Volumetric-style layered FBM clouds lit by sun/sunset
	if (dir.y > 0.03) {
		vec2 cuv = dir.xz / (dir.y + 0.18) * 1.35 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.45);
		float c = fbm(cuv);
		float density = smoothstep(0.46, 0.78, c) * smoothstep(0.03, 0.22, dir.y);
		float light_sample = fbm(cuv + sdir.xz * 0.14);
		float self_lit = clamp(1.0 - (light_sample - c) * 2.4, 0.25, 1.0);
		vec3 cloud_dark = mix(vec3(0.06, 0.09, 0.16), vec3(0.48, 0.54, 0.64), day_t);
		cloud_dark = mix(cloud_dark, vec3(0.46, 0.28, 0.34), sunset_t * 0.75);
		vec3 cloud_lit = mix(vec3(0.14, 0.18, 0.28), vec3(0.98, 0.96, 0.92), day_t);
		cloud_lit = mix(cloud_lit, vec3(1.0, 0.64, 0.34), sunset_t * 0.92);
		vec3 ccol = mix(cloud_dark, cloud_lit, self_lit) + scatter_col * pow(mu, 6.0) * 0.35;
		col = mix(col, ccol, density * 0.82);
	}

	COLOR = col;
}
