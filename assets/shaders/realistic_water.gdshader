shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.06, 0.36, 0.48, 0.94);
uniform vec4 deep_color : source_color = vec4(0.02, 0.12, 0.28, 0.98);
uniform vec4 sky_horizon : source_color = vec4(0.42, 0.62, 0.80, 1.0);
uniform vec4 sky_zenith : source_color = vec4(0.08, 0.28, 0.62, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.90, 0.68, 1.0);
uniform vec3 sun_dir = vec3(-0.48, 0.56, -0.68);
uniform float wave_speed = 0.62;
uniform float wave_scale = 0.20;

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
	return noise(p * 1.0 + vec2(t * 0.55, t * 0.32)) * 0.52
		+ noise(p * 2.2 - vec2(t * 0.42, -t * 0.65)) * 0.30
		+ noise(p * 4.5 + vec2(-t * 0.85, t * 0.45)) * 0.18;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 0.14 + TIME * 1.2) * 0.12 + cos(world_pos.z * 0.18 + TIME * 0.9) * 0.09;
	VERTEX.y += w;
	world_pos.y += w;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 uv_w = world_pos.xz * wave_scale;
	float eps = 0.14;
	float h0 = water_h(uv_w, t);
	float hx = water_h(uv_w + vec2(eps, 0.0), t);
	float hz = water_h(uv_w + vec2(0.0, eps), t);

	vec3 n_ws = normalize(vec3((h0 - hx) * 1.8, 1.0, (h0 - hz) * 1.8));
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float ndv = clamp(dot(n_ws, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.6);

	vec3 refl_dir = reflect(-view_dir, n_ws);
	vec3 sky_refl = mix(sky_horizon.rgb, sky_zenith.rgb, clamp(refl_dir.y * 1.6, 0.0, 1.0));
	float sun_dot = max(dot(refl_dir, normalize(sun_dir)), 0.0);
	float sun_glint = pow(sun_dot, 96.0) * 1.15 + pow(sun_dot, 18.0) * 0.16;

	float shore_dist = max(0.0, -world_pos.z - 98.0);
	float shallow_t = clamp(shore_dist / 26.0, 0.0, 1.0);
	vec3 water_col = mix(shallow_color.rgb, deep_color.rgb, shallow_t);

	// Crisp animated shoreline foam band
	float foam_wave = sin(shore_dist * 1.6 - TIME * 2.0 + h0 * 3.2);
	float foam = smoothstep(0.68, 0.96, foam_wave) * (1.0 - smoothstep(0.0, 8.5, shore_dist)) * 0.55;

	vec3 final_col = mix(water_col, sky_refl, clamp(fresnel * 0.58 + 0.08, 0.0, 0.68));
	final_col += sun_color.rgb * sun_glint;
	final_col = mix(final_col, vec3(0.84, 0.90, 0.94), foam);

	ALBEDO = final_col;
	EMISSION = final_col * 0.18;  // Keeps crisp teal depth regardless of sun grazing angle
	ROUGHNESS = mix(0.14, 0.45, foam);
	METALLIC = 0.08;
	SPECULAR = 0.55;
	ALPHA = 0.96;
}
