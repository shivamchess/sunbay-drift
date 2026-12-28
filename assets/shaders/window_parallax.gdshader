shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 glass_tint : source_color = vec4(0.10, 0.18, 0.26, 1.0);
uniform float night_factor = 0.0;
uniform float floors = 14.0;
uniform float cols = 8.0;
uniform float seed_offset = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 puv = vec2(abs(wnrm.x) > 0.5 ? wpos.z : wpos.x, wpos.y);
	vec2 cell = floor(puv * vec2(0.32, 0.28));
	vec2 local = fract(puv * vec2(0.32, 0.28));

	float mullion = step(0.08, local.x) * step(local.x, 0.92) * step(0.12, local.y) * step(local.y, 0.88);
	float rnd = h2(cell + seed_offset);
	float lit = step(0.56, rnd) * night_factor;
	vec3 warm = mix(vec3(1.0, 0.82, 0.54), vec3(0.76, 0.88, 1.0), h2(cell * 1.7 + 9.2));

	// Subtle interior depth darkening near ceiling/sides
	float room_depth = smoothstep(0.12, 0.50, local.y) * smoothstep(0.05, 0.30, min(local.x, 1.0 - local.x));
	vec3 room_col = mix(glass_tint.rgb * 0.45, warm * (0.45 + 0.55 * room_depth), lit);

	// Crisp sky reflection on glass panes
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = pow(1.0 - clamp(dot(normalize(wnrm), vdir), 0.0, 1.0), 3.0);
	vec3 refl = mix(vec3(0.45, 0.56, 0.72), vec3(0.86, 0.62, 0.42), 0.35) * (0.35 + 0.65 * fres);

	ALBEDO = mix(vec3(0.12, 0.14, 0.17), mix(room_col, refl, 0.48 * (1.0 - lit * 0.65)), mullion);
	EMISSION = warm * lit * mullion * room_depth * 0.85;
	ROUGHNESS = mix(0.52, 0.08, mullion);
	METALLIC = mix(0.65, 0.35, mullion);
	SPECULAR = 0.88;
}
