shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.72, 0.71, 0.68, 1.0);
uniform float tile_scale = 0.28;
uniform float grime_strength = 0.44;

varying vec3 world_pos;

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * tile_scale;
	vec3 alb = texture(albedo_tex, uv).rgb * tint.rgb;
	vec3 nrm = texture(normal_tex, uv).rgb;
	float rgh = texture(rough_tex, uv).r;

	// Weathering blotches, expansion-joint AO grime, pebble grit micro-normal & damp spots
	float stain = vn(world_pos.xz * 0.14) * 0.58 + vn(world_pos.xz * 0.46 + 9.2) * 0.42;
	float grit = vn(world_pos.xz * 4.8 - 2.3);
	float joint_x = smoothstep(0.035, 0.0, abs(fract(world_pos.x * 0.35) - 0.5) - 0.465);
	float joint_z = smoothstep(0.035, 0.0, abs(fract(world_pos.z * 0.35) - 0.5) - 0.465);
	float joint = max(joint_x, joint_z);
	float damp = smoothstep(0.68, 0.78, vn(world_pos.xz * 0.22 - 5.1));

	alb *= mix(0.80, 1.08, stain) * mix(0.92, 1.06, grit);
	alb = mix(alb, alb * 0.50, joint * grime_strength);
	alb = mix(alb, alb * 0.64, damp * 0.52);

	float gx = vn(world_pos.xz * 5.6 + vec2(0.07, 0.0)) - vn(world_pos.xz * 5.6 - vec2(0.07, 0.0));
	float gz = vn(world_pos.xz * 5.6 + vec2(0.0, 0.07)) - vn(world_pos.xz * 5.6 - vec2(0.0, 0.07));
	ALBEDO = alb;
	NORMAL_MAP = clamp(nrm + vec3(gx, gz, 0.0) * 0.24, 0.0, 1.0);
	NORMAL_MAP_DEPTH = 0.52;
	ROUGHNESS = mix(clamp(rgh * 1.02 + 0.06, 0.78, 0.97), 0.24, damp * 0.65);
	SPECULAR = mix(0.32, 0.72, damp * 0.65);
	CLEARCOAT = damp * 0.42;
	CLEARCOAT_ROUGHNESS = 0.14;
}
