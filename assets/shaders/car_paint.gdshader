shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 paint_color : source_color = vec4(0.68, 0.06, 0.08, 1.0);
uniform float metallic_amt = 0.84;
uniform float flake_scale = 110.0;
uniform float flake_strength = 0.26;
uniform float roughness_base = 0.14;

varying vec3 obj_pos;
varying vec3 world_pos;

float hash31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}

void vertex() {
	obj_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cell = floor(obj_pos * flake_scale);
	float flk = hash31(cell);
	float sparkle = smoothstep(0.70, 0.99, flk) * flake_strength;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.6);

	// Subtle orange-peel clearcoat micro-variation + road-dust lower-panel AO!
	float peel = hash31(floor(obj_pos * 42.0)) - 0.5;
	float dust = mix(0.80, 1.0, smoothstep(0.18, 0.62, max(0.0, world_pos.y)));

	// Dual-layer automotive metallic flip tone + glossy mirror clearcoat
	vec3 deep = paint_color.rgb * 0.54;
	vec3 flip = mix(paint_color.rgb, paint_color.rgb * vec3(1.34, 1.14, 1.16), fresnel * 0.72);
	ALBEDO = (mix(deep, flip, clamp(ndv * 0.72 + 0.28, 0.0, 1.0)) + vec3(sparkle * 0.40)) * dust;
	METALLIC = clamp(metallic_amt + sparkle * 0.16, 0.0, 0.98);
	ROUGHNESS = clamp(roughness_base - sparkle * 0.06 + peel * 0.025, 0.06, 0.28);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.032;
	SPECULAR = 0.92;
}
