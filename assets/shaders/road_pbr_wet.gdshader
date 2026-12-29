shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec4 tint : source_color = vec4(0.36, 0.37, 0.40, 1.0);
uniform float puddle_amount = 0.18;
uniform float normal_scale = 0.76;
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
	vec2 wuv = world_pos.xz * 0.65 * uv_scale;
	vec3 alb = texture(albedo_tex, wuv).rgb * tint.rgb;
	vec3 nrm = texture(normal_tex, wuv).rgb;
	float rgh = texture(rough_tex, wuv).r;

	// Surface imperfections: macro patch aging, aggregate grit, subtle tar cracks & oil stains!
	float macro = fbm(world_pos.xz * 0.08);
	float grit = fbm(world_pos.xz * 0.52 + 14.0);
	float crack_n = abs(vnoise(world_pos.xz * 0.85 + vec2(fbm(world_pos.xz * 0.35) * 1.4)) - 0.5);
	float crack = 1.0 - smoothstep(0.008, 0.024, crack_n);
	float oil_n = fbm(world_pos.xz * 0.19 - vec2(11.3, 6.7));
	float oil = smoothstep(0.73, 0.81, oil_n);

	// Tire-wear longitudinal track darkening across lanes
	float tire_x = smoothstep(0.18, 0.0, abs(fract((world_pos.x + 32.0) / 64.0 + 0.5) - 0.5) - 0.04);
	float tire_z = smoothstep(0.18, 0.0, abs(fract((world_pos.z + 24.0) / 60.0 + 0.5) - 0.5) - 0.04);
	float wear = max(tire_x, tire_z) * 0.14;

	alb *= mix(0.82, 1.12, macro) * mix(0.88, 1.08, grit);
	alb = mix(alb, alb * 0.48, crack * 0.62);
	alb = mix(alb, vec3(0.11, 0.12, 0.14), oil * 0.55);
	alb *= (1.0 - wear);

	// Subtle damp rain puddles
	float puddle_n = fbm(world_pos.xz * 0.24 + vec2(4.2, -9.1)) * (0.62 + 0.38 * fbm(world_pos.xz * 0.09));
	float puddle = smoothstep(0.66 - puddle_amount * 0.34, 0.72 - puddle_amount * 0.34, puddle_n) * step(0.01, puddle_amount);
	alb = mix(alb, alb * 0.58, puddle);

	vec3 vdir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fres = pow(1.0 - clamp(vdir.y, 0.0, 1.0), 3.2);
	vec3 puddle_refl = sky_refl_tint.rgb * (0.20 + 0.44 * fres);

	ALBEDO = mix(alb, mix(alb, puddle_refl, 0.26), puddle);
	NORMAL_MAP = mix(nrm, vec3(0.5, 0.5, 1.0), puddle * 0.78);
	NORMAL_MAP_DEPTH = normal_scale + crack * 0.25;
	float base_rgh = clamp(rgh * 0.94, 0.66, 0.95);
	base_rgh = mix(base_rgh, 0.34, oil * 0.65);
	ROUGHNESS = mix(base_rgh, 0.13, puddle);
	METALLIC = mix(0.01, 0.12, max(puddle, oil * 0.5));
	SPECULAR = mix(0.40, 0.84, max(puddle, oil * 0.6));
}
