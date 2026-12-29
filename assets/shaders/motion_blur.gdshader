shader_type canvas_item;

// Speed-reactive radial directional motion blur for high-speed driving (clean sharp center!)
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength = 0.0;  // 0.0 idle .. 0.42 at 180 km/h

void fragment() {
	vec2 center = vec2(0.5, 0.5);
	vec2 dir = SCREEN_UV - center;
	float dist = length(dir);
	float edge_mask = smoothstep(0.16, 0.68, dist) * blur_strength;

	if (edge_mask < 0.002) {
		COLOR = texture(screen_tex, SCREEN_UV);
	} else {
		vec3 sum = vec3(0.0);
		vec2 step_uv = dir * edge_mask * 0.042;
		const float weights[5] = float[](0.30, 0.24, 0.19, 0.15, 0.12);
		for (int i = 0; i < 5; i++) {
			vec2 suv = clamp(SCREEN_UV - step_uv * float(i), vec2(0.001), vec2(0.999));
			sum += texture(screen_tex, suv).rgb * weights[i];
		}
		COLOR = vec4(sum, 1.0);
	}
}
