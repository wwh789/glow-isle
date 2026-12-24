shader_type spatial;
render_mode specular_disabled;

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 world_min = vec2(-60.0, -108.0);
uniform float world_size = 168.0;

// Palette sampled directly from reference Ghibli / Elvia meadow + Pelican-Town lawn & creek
uniform vec3 grass_sun : source_color = vec3(0.49, 0.61, 0.30);      // warm sunlit olive base
uniform vec3 grass_bright : source_color = vec3(0.64, 0.71, 0.34);   // golden sunlit slope
uniform vec3 grass_shade : source_color = vec3(0.30, 0.49, 0.37);    // #4c7d5e cool misty sage valley
uniform vec3 grass_deep : source_color = vec3(0.24, 0.41, 0.32);     // woodland shadow floor
uniform vec3 road_color : source_color = vec3(0.78, 0.70, 0.53);     // warm sandy country road
uniform vec3 road_edge : source_color = vec3(0.63, 0.57, 0.41);
uniform vec3 plaza_color : source_color = vec3(0.74, 0.68, 0.57);    // warm pastoral cobblestones
uniform vec3 bank_sand : source_color = vec3(0.68, 0.61, 0.46);      // sunlit creek pebbles
uniform vec3 riverbed_col : source_color = vec3(0.22, 0.40, 0.42);   // cool wet stream bed
uniform float cloud_strength = 0.72;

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
		p *= 2.04;
		amp *= 0.5;
	}
	return v;
}

float sample_cloud_shadow(vec2 wxz) {
	vec2 uv = wxz * 0.036 + vec2(TIME * 0.012, TIME * 0.008);
	float n = fbm(uv);
	return smoothstep(0.46, 0.60, n);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 map_uv = clamp((v_world_pos.xz - world_min) / world_size, 0.0, 1.0);
	vec4 splat = texture(splat_map, map_uv);

	// Painterly diagonal brush strokes aligned with grass wind slant
	vec2 stroke_uv = vec2(v_world_pos.x * 1.15 - v_world_pos.z * 0.65, v_world_pos.x * 0.35 + v_world_pos.z * 0.45);
	float stroke_n = fbm(stroke_uv * 1.6);
	float patch_n = fbm(v_world_pos.xz * 0.09);
	float elev = clamp((v_world_pos.y + 1.2) / 3.2, 0.0, 1.0);
	float slope_sun = clamp(dot(v_world_normal, normalize(vec3(-0.42, 0.86, -0.32))), 0.0, 1.0);

	vec3 meadow = mix(grass_shade, grass_sun, smoothstep(0.14, 0.68, elev * 0.52 + patch_n * 0.62));
	meadow = mix(meadow, grass_bright, smoothstep(0.55, 0.88, patch_n * 0.65 + slope_sun * 0.42));
	meadow = mix(meadow, grass_deep, splat.b * 0.62);
	meadow *= mix(0.92, 1.07, stroke_n);

	// Organic feathered country dirt road & farm garden earth
	float road_mask = smoothstep(0.24, 0.78, splat.r + (stroke_n - 0.5) * 0.24);
	float pebble = value_noise(v_world_pos.xz * 2.6);
	vec3 road = mix(road_edge, road_color, smoothstep(0.26, 0.82, splat.r));
	road *= mix(0.91, 1.06, pebble);
	vec3 col = mix(meadow, road, road_mask);

	// Pelican-Town winding cobblestone lanes & small flowerbed/terrace stonework
	float cobble_mask = smoothstep(0.22, 0.68, splat.g + (pebble - 0.5) * 0.14);
	if (cobble_mask > 0.01) {
		vec2 cell = v_world_pos.xz * 1.05;
		// Offset odd rows slightly like handcrafted brick/cobblestone paving
		float row_id = floor(cell.y);
		cell.x += mod(row_id, 2.0) * 0.46;
		vec2 tile = fract(cell);
		float mortar = smoothstep(0.05, 0.12, tile.x) * smoothstep(0.05, 0.12, tile.y)
			* smoothstep(0.05, 0.12, 1.0 - tile.x) * smoothstep(0.05, 0.12, 1.0 - tile.y);
		float stone_var = hash21(floor(cell));
		vec3 stone = plaza_color * mix(0.84, 1.08, stone_var);
		stone = mix(plaza_color * 0.66, stone, mortar);
		col = mix(col, stone, cobble_mask);
	}

	// Pebbled creek bank & wet sunken stream bed (splat.a)
	float creek_mask = smoothstep(0.08, 0.78, splat.a);
	if (creek_mask > 0.01) {
		float bank_peb = value_noise(v_world_pos.xz * 4.2);
		vec3 bank = bank_sand * mix(0.82, 1.12, bank_peb);
		float depth_t = smoothstep(0.32, 0.86, splat.a);
		vec3 bed = mix(bank, riverbed_col * mix(0.85, 1.10, bank_peb), depth_t);
		col = mix(col, bed, creek_mask);
	}

	// Dramatic sweeping cool sage-emerald cloud shadow
	float cloud = sample_cloud_shadow(v_world_pos.xz) * (1.0 - cobble_mask * 0.55);
	vec3 cloud_shaded = mix(col * vec3(0.54, 0.76, 0.68), grass_shade * 1.02, 0.45);
	col = mix(col, cloud_shaded, cloud * cloud_strength);

	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(0.06, 0.34, ndl) * ATTENUATION;
		vec3 shadow_col = vec3(0.36, 0.56, 0.50);
		DIFFUSE_LIGHT += mix(shadow_col * 0.64, vec3(0.95), lit) * LIGHT_COLOR / PI;
	} else {
		float lit = smoothstep(0.0, 0.45, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
	}
}
