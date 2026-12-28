shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 paint_color : source_color = vec4(0.68, 0.06, 0.08, 1.0);
uniform float metallic_amt = 0.78;
uniform float flake_scale = 85.0;
uniform float flake_strength = 0.22;
uniform float roughness_base = 0.18;

varying vec3 obj_pos;

float hash31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}

void vertex() {
	obj_pos = VERTEX;
}

void fragment() {
	vec3 cell = floor(obj_pos * flake_scale);
	float flk = hash31(cell);
	float sparkle = smoothstep(0.72, 0.99, flk) * flake_strength;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.8);

	// Dual-layer automotive metallic flip tone + clearcoat
	vec3 deep = paint_color.rgb * 0.62;
	vec3 flip = mix(paint_color.rgb, paint_color.rgb * vec3(1.28, 1.12, 1.12), fresnel * 0.65);
	ALBEDO = mix(deep, flip, clamp(ndv * 0.75 + 0.25, 0.0, 1.0)) + vec3(sparkle * 0.35);
	METALLIC = clamp(metallic_amt + sparkle * 0.2, 0.0, 1.0);
	ROUGHNESS = clamp(roughness_base - sparkle * 0.08, 0.08, 0.35);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.055;
	SPECULAR = 0.85;
}
