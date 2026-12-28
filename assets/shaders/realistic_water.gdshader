shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.05, 0.38, 0.48, 0.94);
uniform vec4 deep_color : source_color = vec4(0.015, 0.11, 0.26, 0.98);
uniform vec4 sky_horizon : source_color = vec4(0.62, 0.72, 0.84, 1.0);
uniform vec4 sky_zenith : source_color = vec4(0.12, 0.34, 0.68, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.92, 0.74, 1.0);
uniform vec3 sun_dir = vec3(-0.48, 0.42, -0.76);
uniform float wave_speed = 0.58;
uniform float wave_scale = 0.22;
uniform float shore_z = -99.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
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

float water_h(vec2 p, float t) {
	float h = noise(p * 0.9 + vec2(t * 0.48, t * 0.28)) * 0.48;
	h += noise(p * 2.1 - vec2(t * 0.38, -t * 0.60)) * 0.28;
	h += noise(p * 4.4 + vec2(-t * 0.78, t * 0.44)) * 0.16;
	h += noise(p * 8.6 + vec2(t * 0.92, -t * 0.55)) * 0.08;
	return h;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 0.12 + TIME * 1.15) * 0.11 + cos(world_pos.z * 0.17 + TIME * 0.95) * 0.085;
	float w2 = sin((world_pos.x + world_pos.z) * 0.28 + TIME * 1.7) * 0.04;
	VERTEX.y += w + w2;
	world_pos.y += w + w2;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 uv_w = world_pos.xz * wave_scale;
	float eps = 0.11;
	float h0 = water_h(uv_w, t);
	float hx = water_h(uv_w + vec2(eps, 0.0), t);
	float hz = water_h(uv_w + vec2(0.0, eps), t);

	vec3 n_ws = normalize(vec3((h0 - hx) * 2.1, 1.0, (h0 - hz) * 2.1));
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float ndv = clamp(dot(n_ws, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 4.0);

	vec3 refl_dir = reflect(-view_dir, n_ws);
	vec3 sky_refl = mix(sky_horizon.rgb, sky_zenith.rgb, clamp(refl_dir.y * 1.8, 0.0, 1.0));
	float sun_dot = max(dot(refl_dir, normalize(sun_dir)), 0.0);
	float sun_glint = pow(sun_dot, 160.0) * 2.4 + pow(sun_dot, 28.0) * 0.28;

	float shore_dist = max(0.0, shore_z - world_pos.z);
	float shallow_t = clamp(shore_dist / 28.0, 0.0, 1.0);
	vec3 water_col = mix(shallow_color.rgb, deep_color.rgb, shallow_t);

	// Soft animated coastal surf foam rolling onto sand
	float foam_wave = sin(shore_dist * 1.5 - TIME * 1.8 + h0 * 3.8);
	float foam_edge = (1.0 - smoothstep(0.0, 9.0, shore_dist));
	float foam = smoothstep(0.55, 0.94, foam_wave) * foam_edge * 0.62;
	float surf_line = (1.0 - smoothstep(0.0, 1.8, shore_dist)) * (0.45 + 0.25 * h0);
	foam = clamp(foam + surf_line, 0.0, 0.85);

	vec3 final_col = mix(water_col, sky_refl, clamp(fresnel * 0.72 + 0.12, 0.0, 0.82));
	final_col += sun_color.rgb * sun_glint;
	vec3 foam_col = mix(vec3(0.45, 0.52, 0.62), vec3(0.92, 0.95, 0.97), clamp(sun_dir.y * 2.5 + 0.35, 0.15, 1.0));
	final_col = mix(final_col, foam_col, foam);

	ALBEDO = final_col;
	EMISSION = final_col * 0.14;
	ROUGHNESS = mix(0.08, 0.58, foam);
	METALLIC = 0.06;
	SPECULAR = 0.72;
	ALPHA = mix(0.84, 0.98, smoothstep(0.0, 3.8, shore_dist));
}
