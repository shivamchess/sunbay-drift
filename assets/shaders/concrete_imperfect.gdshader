shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.76, 0.75, 0.72, 1.0);
uniform float tile_scale = 0.28;
uniform float grime_strength = 0.36;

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

	// Weathering blotches, expansion-joint grime, subtle gum/scuff spots!
	float stain = vn(world_pos.xz * 0.14) * 0.6 + vn(world_pos.xz * 0.42 + 9.2) * 0.4;
	float joint_x = smoothstep(0.03, 0.0, abs(fract(world_pos.x * 0.35) - 0.5) - 0.47);
	float joint_z = smoothstep(0.03, 0.0, abs(fract(world_pos.z * 0.35) - 0.5) - 0.47);
	float joint = max(joint_x, joint_z);
	float damp = smoothstep(0.72, 0.80, vn(world_pos.xz * 0.22 - 5.1));

	alb *= mix(0.84, 1.08, stain);
	alb = mix(alb, alb * 0.62, joint * grime_strength);
	alb = mix(alb, alb * 0.72, damp * 0.45);

	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.22;
	ROUGHNESS = mix(clamp(rgh * 0.96, 0.72, 0.96), 0.36, damp * 0.5);
	SPECULAR = mix(0.32, 0.62, damp * 0.5);
}
