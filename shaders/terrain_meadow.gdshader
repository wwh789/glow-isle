shader_type spatial;
render_mode specular_disabled;

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform float world_size = 120.0;

uniform vec3 grass_sun : source_color = vec3(0.54, 0.69, 0.28);      // sunlit warm meadow green
uniform vec3 grass_bright : source_color = vec3(0.67, 0.78, 0.34);   // #ABC757 sunny ridge
uniform vec3 grass_shade : source_color = vec3(0.24, 0.42, 0.28);    // #3D6B47 cool emerald valley
uniform vec3 grass_deep : source_color = vec3(0.18, 0.32, 0.23);     // #2E523B woodland shade
uniform vec3 road_color : source_color = vec3(0.76, 0.68, 0.49);     // warm sandy dirt road
uniform vec3 road_edge : source_color = vec3(0.60, 0.53, 0.36);
uniform vec3 plaza_color : source_color = vec3(0.68, 0.63, 0.52);
uniform float cloud_strength = 0.46;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 map_uv = clamp((v_world_pos.xz + world_size * 0.5) / world_size, 0.0, 1.0);
	vec4 splat = texture(splat_map, map_uv);

	// Painterly meadow dapple & rolling elevation shading
	float patch_n = fbm(v_world_pos.xz * 0.085);
	float brush_n = fbm(v_world_pos.xz * 0.52);
	float elev = clamp((v_world_pos.y + 1.1) / 3.4, 0.0, 1.0);
	float slope_sun = clamp(dot(v_world_normal, normalize(vec3(-0.45, 0.85, -0.35))), 0.0, 1.0);

	vec3 meadow = mix(grass_shade, grass_sun, smoothstep(0.16, 0.76, elev * 0.62 + patch_n * 0.58));
	meadow = mix(meadow, grass_bright, smoothstep(0.60, 0.92, patch_n * 0.65 + slope_sun * 0.4));
	meadow = mix(meadow, grass_deep, splat.b * 0.62);
	meadow *= mix(0.93, 1.05, brush_n);

	// Warm sandy country dirt road with organic feathered edges
	float road_mask = smoothstep(0.20, 0.76, splat.r + (brush_n - 0.5) * 0.24);
	float pebble = value_noise(v_world_pos.xz * 2.4);
	vec3 road = mix(road_edge, road_color, smoothstep(0.26, 0.82, splat.r));
	road *= mix(0.90, 1.06, pebble);
	vec3 col = mix(meadow, road, road_mask);

	// Elvia Town warm cobblestone plaza
	float plaza_mask = smoothstep(0.25, 0.72, splat.g);
	if (plaza_mask > 0.01) {
		vec2 cell = v_world_pos.xz * 0.65;
		vec2 tile = fract(cell);
		float mortar = smoothstep(0.03, 0.08, tile.x) * smoothstep(0.03, 0.08, tile.y)
			* smoothstep(0.03, 0.08, 1.0 - tile.x) * smoothstep(0.03, 0.08, 1.0 - tile.y);
		float stone_var = hash21(floor(cell));
		vec3 stone = plaza_color * mix(0.86, 1.06, stone_var);
		stone = mix(plaza_color * 0.68, stone, mortar);
		col = mix(col, stone, plaza_mask);
	}

	// Drifting Ghibli cloud shadows sweeping diagonally across the valley
	vec2 cloud_uv = v_world_pos.xz * 0.032 + vec2(TIME * 0.018, TIME * 0.011);
	float cloud = smoothstep(0.38, 0.68, fbm(cloud_uv));
	col = mix(col, col * vec3(0.48, 0.65, 0.62), cloud * cloud_strength);

	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(0.08, 0.36, ndl) * ATTENUATION;
		vec3 shadow_col = vec3(0.34, 0.50, 0.46);
		DIFFUSE_LIGHT += mix(shadow_col * 0.34, vec3(0.88), lit) * LIGHT_COLOR / PI;
	} else {
		float lit = smoothstep(0.0, 0.45, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
	}
}
