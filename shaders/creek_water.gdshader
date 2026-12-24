shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

// Sparkling sunlit Ghibli / Pelican-Town flowing creek water shader (UV.y flows NE -> SW!)
uniform vec3 shallow_col : source_color = vec3(0.36, 0.82, 0.89);
uniform vec3 deep_col : source_color = vec3(0.19, 0.60, 0.74);
uniform vec3 foam_col : source_color = vec3(0.95, 0.99, 1.0);
uniform float flow_speed = 0.45;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	float wave = sin(UV.y * 22.0 - TIME * 3.1 + UV.x * 5.0) * 0.024;
	VERTEX.y += wave;
}

void fragment() {
	float edge_dist = min(UV.x, 1.0 - UV.x);
	float center_t = smoothstep(0.04, 0.34, edge_dist);

	vec2 uv1 = vec2(UV.x * 4.8, UV.y * 2.4 - TIME * flow_speed);
	vec2 uv2 = vec2(UV.x * 8.2 + 1.3, UV.y * 4.2 - TIME * flow_speed * 1.48);
	float n1 = vnoise(uv1);
	float n2 = vnoise(uv2);
	float ripple = n1 * 0.58 + n2 * 0.42;

	// Painterly bank foam + dancing sunlit ripple streaks along the stream flow
	float bank_foam = smoothstep(0.22, 0.04, edge_dist + (n1 - 0.5) * 0.09);
	float stream_streak = smoothstep(0.66, 0.84, ripple) * center_t;

	vec3 col = mix(shallow_col, deep_col, center_t * 0.68);
	col = mix(col, foam_col, clamp(bank_foam * 0.78 + stream_streak * 0.62, 0.0, 0.90));

	ALBEDO = col;
	EMISSION = col * 0.24;
	ROUGHNESS = 0.20;
	SPECULAR = 0.50;
	ALPHA = clamp(mix(0.48, 0.88, smoothstep(0.0, 0.14, edge_dist)) + bank_foam * 0.16, 0.0, 0.92);
}
