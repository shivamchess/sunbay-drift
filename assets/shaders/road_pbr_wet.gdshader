shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D planar_refl : source_color, filter_linear, repeat_disable;
uniform float has_planar = 0.0;
uniform float rain_amount = 0.42;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec4 tint : source_color = vec4(0.32, 0.33, 0.36, 1.0);
uniform float puddle_amount = 0.28;
uniform float normal_scale = 0.92;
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

	// Surface imperfections: macro patch aging, aggregate grit, tar cracks & oil stains
	float macro = fbm(world_pos.xz * 0.08);
	float grit = fbm(world_pos.xz * 0.58 + 14.0);
	float crack_n = abs(vnoise(world_pos.xz * 0.85 + vec2(fbm(world_pos.xz * 0.35) * 1.4)) - 0.5);
	float crack = 1.0 - smoothstep(0.008, 0.025, crack_n);
	float oil_n = fbm(world_pos.xz * 0.19 - vec2(11.3, 6.7));
	float oil = smoothstep(0.72, 0.80, oil_n);

	// Tire-wear longitudinal track darkening across lanes
	float tire_x = smoothstep(0.18, 0.0, abs(fract((world_pos.x + 32.0) / 64.0 + 0.5) - 0.5) - 0.04);
	float tire_z = smoothstep(0.18, 0.0, abs(fract((world_pos.z + 24.0) / 60.0 + 0.5) - 0.5) - 0.04);
	float wear = max(tire_x, tire_z) * 0.16;

	alb *= mix(0.80, 1.12, macro) * mix(0.86, 1.10, grit);
	alb = mix(alb, alb * 0.44, crack * 0.68);
	alb = mix(alb, vec3(0.09, 0.10, 0.12), oil * 0.60);
	alb *= (1.0 - wear);

	// Damp porous halo + real glossy rain puddles with rippling wind/drop distortion!
	float puddle_n = fbm(world_pos.xz * 0.22 + vec2(4.2, -9.1)) * (0.62 + 0.38 * fbm(world_pos.xz * 0.09));
	float damp_halo = smoothstep(0.56 - puddle_amount * 0.32, 0.66 - puddle_amount * 0.32, puddle_n) * step(0.01, puddle_amount);
	float puddle = smoothstep(0.64 - puddle_amount * 0.34, 0.70 - puddle_amount * 0.34, puddle_n) * step(0.01, puddle_amount);

	// Animated rain-drop ripples inside puddles
	vec2 rcell = floor(world_pos.xz * 1.4);
	vec2 rloc = fract(world_pos.xz * 1.4) - 0.5;
	float rphase = fract(TIME * 0.95 + hash21(rcell));
	float ripple = sin((length(rloc) - rphase * 0.55) * 42.0) * smoothstep(0.55, 0.0, abs(length(rloc) - rphase * 0.55) * 4.5) * (1.0 - rphase) * rain_amount;
	float rip_x = ripple * rloc.x * 0.06;
	float rip_z = ripple * rloc.y * 0.06;

	alb = mix(alb, alb * 0.68, damp_halo * 0.65);
	alb = mix(alb, alb * 0.46, puddle);

	vec3 vdir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fres = pow(1.0 - clamp(vdir.y, 0.0, 1.0), 3.0);
	vec3 puddle_refl = sky_refl_tint.rgb * (0.24 + 0.46 * fres);

	// Sample real-time planar reflection SubViewport right inside wet street puddles (zero extra render pass!)
	if (has_planar > 0.5 && puddle > 0.02) {
		vec2 puv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(rip_x, rip_z) + vec2(nrm.x - 0.5, nrm.y - 0.5) * 0.018;
		puv = clamp(puv, vec2(0.002), vec2(0.998));
		vec3 pr = texture(planar_refl, puv).rgb;
		puddle_refl = mix(puddle_refl, pr, 0.82);
	}

	ALBEDO = mix(alb, mix(alb, puddle_refl, 0.58 * (0.45 + 0.55 * fres)), puddle);
	EMISSION = puddle_refl * puddle * fres * 0.24;
	vec3 rip_nrm = vec3(0.5 + rip_x * 3.0, 0.5 + rip_z * 3.0, 1.0);
	NORMAL_MAP = mix(nrm, rip_nrm, puddle * 0.86);
	NORMAL_MAP_DEPTH = normal_scale + crack * 0.30;
	float base_rgh = clamp(rgh * 0.96, 0.72, 0.97);
	base_rgh = mix(base_rgh, 0.42, damp_halo * 0.65);
	base_rgh = mix(base_rgh, 0.26, oil * 0.72);
	ROUGHNESS = mix(base_rgh, 0.045, puddle);
	METALLIC = mix(0.01, 0.28, max(puddle, oil * 0.4));
	SPECULAR = mix(0.38, 0.94, max(puddle, damp_halo * 0.5));
	CLEARCOAT = clamp(puddle * 0.95 + damp_halo * 0.32, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.24, 0.04, puddle);
}
