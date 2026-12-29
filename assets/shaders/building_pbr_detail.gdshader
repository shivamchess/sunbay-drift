shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Breaks up flat "plastic" GLB textures with world-space procedural fBM grit,
// micro-normal relief, ground-contact AO gradient, damp rain streaks, true matte
// stone/concrete roughness, reflective architectural glass, and HDR night windows!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mr_tex : filter_linear_mipmap, repeat_enable;
uniform bool has_albedo = true;
uniform bool has_normal = false;
uniform bool has_mr = false;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float glass_mode = 0.0;        // 1.0 for glass skyscrapers (dark reflective curtain wall!)
uniform float night_factor = 0.0;      // 0=day, 0.55=sunset, 1.0=night
uniform float wetness = 0.22;          // damp coastal streaks & subtle vertical sheen
uniform float ao_height = 4.6;         // base-of-building contact darkening height (meters)
uniform float micro_strength = 0.34;   // procedural grit breakup

varying vec3 world_pos;
varying vec3 world_nrm;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = vnoise(p) * 0.55;
	v += vnoise(p * 2.17 + vec2(5.2, 1.3)) * 0.30;
	v += vnoise(p * 4.71 - vec2(2.7, 8.4)) * 0.15;
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 alb = has_albedo ? texture(albedo_tex, UV).rgb * tint.rgb : tint.rgb;
	vec3 mr = has_mr ? texture(mr_tex, UV).rgb : vec3(1.0, 0.78, 0.02);
	float tex_rough = mr.g;
	float tex_metal = mr.b;

	// Choose triplanar projection UV on walls vs roofs so noise never stretches!
	vec3 an = abs(world_nrm);
	vec2 puv = (an.y > 0.65) ? world_pos.xz : ((an.x > an.z) ? world_pos.zy : world_pos.xy);
	float macro = fbm(puv * 0.18);
	float micro = fbm(puv * 1.65 + 11.4);
	float grit = vnoise(puv * 6.8 - 3.7);

	// Vertical rain-streak grime & weathering on vertical facades
	float wall_mask = clamp(1.0 - an.y, 0.0, 1.0);
	float streak = fbm(vec2((an.x > an.z ? world_pos.z : world_pos.x) * 0.55, world_pos.y * 0.09));
	float damp_streak = smoothstep(0.56, 0.84, streak) * wall_mask * wetness;

	// Ground-level Ambient Occlusion & luminance crevice darkening
	float ground_ao = mix(0.62, 1.0, smoothstep(0.0, ao_height, max(0.0, world_pos.y)));
	float luma = dot(alb, vec3(0.299, 0.587, 0.114));
	float crevice_ao = mix(0.68, 1.0, smoothstep(0.08, 0.52, luma));

	// Break up smooth pastel plastic tone & add architectural contrast
	vec3 weathered = alb * mix(0.84, 1.12, macro) * mix(0.90, 1.08, micro);
	weathered *= mix(1.0, 0.76, damp_streak * 0.85);
	weathered *= ground_ao * crevice_ao;
	weathered = mix(weathered, weathered * vec3(0.95, 0.94, 0.92), micro_strength * (1.0 - grit) * 0.35);

	// Subtle procedural micro-bump normal layered on top of original GLB normal map
	vec3 base_nrm = has_normal ? texture(normal_tex, UV).rgb : vec3(0.5, 0.5, 1.0);
	float gx = vnoise(puv * 5.2 + vec2(0.08, 0.0)) - vnoise(puv * 5.2 - vec2(0.08, 0.0));
	float gy = vnoise(puv * 5.2 + vec2(0.0, 0.08)) - vnoise(puv * 5.2 - vec2(0.0, 0.08));
	vec3 det_nrm = clamp(base_nrm + vec3(gx, gy, 0.0) * (0.28 * micro_strength * (1.0 - glass_mode * 0.85)), 0.0, 1.0);

	// Detect dark/cool window regions for realistic specular glass & glowing night interiors!
	float cool_glass = clamp((alb.b - alb.r) * 4.5 + (0.34 - luma) * 2.2, 0.0, 1.0);
	float win_mask = smoothstep(0.35, 0.72, cool_glass) * wall_mask;

	float final_rough = mix(clamp(tex_rough * 1.18 + 0.14, 0.78, 0.96), 0.10, win_mask * 0.82);
	float final_metal = mix(clamp(tex_metal * 0.35, 0.0, 0.18), 0.42, win_mask * 0.7);
	float clearcoat = win_mask * 0.85 + damp_streak * 0.35;

	// Glass curtain-wall skyscraper override (replaces pale baby-blue plastic back walls!)
	if (glass_mode > 0.5 && wall_mask > 0.45) {
		float pane_x = abs(fract((an.x > an.z ? world_pos.z : world_pos.x) * 0.38) - 0.5);
		float pane_y = abs(fract(world_pos.y * 0.27) - 0.5);
		float mullion = max(smoothstep(0.42, 0.48, pane_x), smoothstep(0.41, 0.47, pane_y));
		float tint_var = hash21(floor(vec2((an.x > an.z ? world_pos.z : world_pos.x) * 0.38, world_pos.y * 0.27)));
		vec3 glass_col = mix(vec3(0.06, 0.12, 0.19), vec3(0.14, 0.24, 0.34), tint_var) * ground_ao;
		vec3 alu_col = vec3(0.18, 0.20, 0.23) * ground_ao;
		weathered = mix(mix(weathered, glass_col, 0.78), alu_col, mullion * 0.88);
		final_rough = mix(0.06, 0.52, mullion);
		final_metal = mix(0.76, 0.65, mullion);
		clearcoat = mix(1.0, 0.15, mullion);
		win_mask = max(win_mask, (1.0 - mullion) * step(0.42, tint_var));
	}

	// Emissive warm/cool lit interior windows at sunset & night (feeds ACES bloom!)
	float win_cell = hash21(floor(puv * vec2(0.42, 0.31)));
	float lit_room = step(0.54, win_cell) * win_mask * smoothstep(0.18, 0.85, night_factor);
	vec3 room_col = mix(vec3(1.0, 0.76, 0.44), vec3(0.72, 0.86, 1.0), step(0.84, win_cell));
	EMISSION = room_col * lit_room * (0.95 + 1.35 * night_factor);

	ALBEDO = weathered;
	NORMAL_MAP = det_nrm;
	NORMAL_MAP_DEPTH = mix(0.95, 0.25, glass_mode * 0.65);
	ROUGHNESS = clamp(mix(final_rough, 0.28, damp_streak * 0.55), 0.05, 0.98);
	METALLIC = clamp(final_metal, 0.0, 0.92);
	SPECULAR = mix(0.38, 0.90, max(win_mask, glass_mode));
	CLEARCOAT = clamp(clearcoat, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = 0.08;
}
