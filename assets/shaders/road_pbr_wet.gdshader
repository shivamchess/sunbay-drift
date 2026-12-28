shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec4 tint : source_color = vec4(0.38, 0.39, 0.42, 1.0);
uniform float puddle_amount = 0.16;
uniform float normal_scale = 0.72;
uniform vec4 sky_refl_tint : source_color = vec4(0.58, 0.68, 0.82, 1.0);

varying vec3 world_pos;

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
	v += vnoise(p * 2.13 + 7.4) * 0.30;
	v += vnoise(p * 4.57 - 3.1) * 0.15;
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Crisp grainy world-space tarmac (no stretched UVs across long avenues!)
	vec2 wuv = world_pos.xz * 0.65 * uv_scale;
	vec3 alb = texture(albedo_tex, wuv).rgb * tint.rgb;
	vec3 nrm = texture(normal_tex, wuv).rgb;
	float rgh = texture(rough_tex, wuv).r;

	// Subtle macro tonal breakup kills repetition without pale blobs
	float macro = fbm(world_pos.xz * 0.08);
	float grit = fbm(world_pos.xz * 0.48 + 14.0);
	alb *= mix(0.84, 1.12, macro);
	alb *= mix(0.88, 1.08, grit);

	// Small realistic damp rain-puddle patches (not huge shiny ovals!)
	float puddle_n = fbm(world_pos.xz * 0.24 + vec2(4.2, -9.1)) * (0.6 + 0.4 * fbm(world_pos.xz * 0.09));
	float puddle = smoothstep(0.66 - puddle_amount * 0.35, 0.72 - puddle_amount * 0.35, puddle_n) * step(0.01, puddle_amount);
	alb = mix(alb, alb * 0.56, puddle);

	vec3 vdir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fres = pow(1.0 - clamp(vdir.y, 0.0, 1.0), 3.2);
	vec3 puddle_refl = sky_refl_tint.rgb * (0.20 + 0.42 * fres);

	ALBEDO = mix(alb, mix(alb, puddle_refl, 0.24), puddle);
	NORMAL_MAP = mix(nrm, vec3(0.5, 0.5, 1.0), puddle * 0.78);
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = mix(clamp(rgh * 0.96, 0.68, 0.95), 0.14, puddle);
	METALLIC = mix(0.01, 0.10, puddle);
	SPECULAR = mix(0.38, 0.80, puddle);
}
