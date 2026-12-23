shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 root_color : source_color = vec3(0.20, 0.39, 0.25);   // #336340 deep meadow root
uniform vec3 mid_color : source_color = vec3(0.46, 0.65, 0.27);    // #75A645 lush grass body
uniform vec3 tip_color : source_color = vec3(0.71, 0.80, 0.36);    // #B5CC5C sunlit wind crest
uniform vec3 player_pos = vec3(0.0, 0.0, 0.0);
uniform float wind_strength = 0.30;
uniform float cloud_strength = 0.46;

varying float v_height_t;
varying float v_gust;
varying vec3 v_world_base;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_height_t = clamp(UV.y, 0.0, 1.0);
	float bend_weight = v_height_t * v_height_t;

	// Diagonal sweeping Ghibli wind wave
	float wave1 = sin(v_world_base.x * 0.22 + v_world_base.z * 0.16 - TIME * 2.55);
	float wave2 = sin(v_world_base.x * 0.52 - v_world_base.z * 0.34 - TIME * 4.2) * 0.35;
	float gust = wave1 + wave2;
	v_gust = gust * 0.5 + 0.5;

	vec3 world_offset = vec3(
		gust * wind_strength * bend_weight,
		-abs(gust) * 0.06 * bend_weight,
		gust * wind_strength * 0.65 * bend_weight
	);

	// Soft interactive parting when hero walks through grass
	vec2 to_blade = v_world_base.xz - player_pos.xz;
	float dist = length(to_blade);
	float dy = abs(v_world_base.y - player_pos.y);
	if (dist < 1.35 && dist > 0.001 && dy < 1.4) {
		float push = (1.0 - dist / 1.35) * 0.55 * bend_weight;
		vec2 push_dir = to_blade / dist;
		world_offset.x += push_dir.x * push;
		world_offset.z += push_dir.y * push;
		world_offset.y -= push * 0.35;
	}

	vec3 local_offset = (inverse(MODEL_MATRIX) * vec4(world_offset, 0.0)).xyz;
	VERTEX += local_offset;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 col = mix(root_color, mid_color, smoothstep(0.0, 0.55, v_height_t));
	col = mix(col, tip_color, smoothstep(0.45, 1.0, v_height_t));
	col = mix(col, tip_color * 1.12, smoothstep(0.62, 0.98, v_gust) * v_height_t * 0.42);
	col *= mix(vec3(0.90), vec3(1.06), COLOR.rgb);

	vec2 cloud_uv = v_world_base.xz * 0.032 + vec2(TIME * 0.018, TIME * 0.011);
	float cloud = smoothstep(0.38, 0.68, value_noise(cloud_uv) * 0.65 + value_noise(cloud_uv * 2.1) * 0.35);
	col = mix(col, col * vec3(0.48, 0.65, 0.62), cloud * cloud_strength);

	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 shadow_col = vec3(0.34, 0.50, 0.46);
		DIFFUSE_LIGHT += mix(shadow_col * 0.36, vec3(0.90), ATTENUATION) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR / PI;
	}
}
