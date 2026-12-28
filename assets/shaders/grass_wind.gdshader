shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.20, 0.32, 0.12, 1.0);
uniform vec4 tip_color : source_color = vec4(0.46, 0.58, 0.24, 1.0);
uniform vec4 dry_tint : source_color = vec4(0.50, 0.46, 0.22, 1.0);
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.65;
uniform vec3 sun_dir = vec3(-0.48, 0.42, -0.76);
uniform float fade_start = 52.0;
uniform float fade_end = 94.0;

varying float v_height;
varying float v_dry;
varying float v_fade;

void vertex() {
	v_height = clamp(UV.y, 0.0, 1.0);
	vec3 inst_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = fract(sin(dot(inst_origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	v_dry = smoothstep(0.58, 0.98, h);

	float dist = distance(CAMERA_POSITION_WORLD, inst_origin);
	v_fade = 1.0 - smoothstep(fade_start, fade_end, dist);

	float gust = sin(TIME * wind_speed + inst_origin.x * 0.24 + inst_origin.z * 0.19) * 0.65
		+ cos(TIME * wind_speed * 1.9 + inst_origin.x * 0.55 - inst_origin.z * 0.41) * 0.35;
	float bend = v_height * v_height;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.55 * bend;
	VERTEX *= mix(0.0, 1.0, v_fade);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	if (v_fade < 0.03) {
		discard;
	}
	vec3 col = mix(base_color.rgb, tip_color.rgb, smoothstep(0.0, 0.95, v_height));
	col = mix(col, dry_tint.rgb, v_dry * 0.38 * v_height);
	// Soft ground-matched hemisphere bounce eliminates harsh black triangles!
	ALBEDO = col;
	EMISSION = col * 0.24;
	ROUGHNESS = mix(0.90, 0.68, v_height);
	SPECULAR = 0.16;
}
