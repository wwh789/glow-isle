shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Hand-painted fluffy leaf-card foliage shader (BOTW / Ghibli radial normal dome shading)
uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_leaf_cards = true;

uniform vec3 top_color : source_color = vec3(0.93, 0.91, 0.31);     // #ece94f glowing lemon sunlit crown
uniform vec3 mid_color : source_color = vec3(0.60, 0.68, 0.26);     // #99ad42 warm olive mid leaves
uniform vec3 deep_color : source_color = vec3(0.24, 0.43, 0.31);    // #3d6e4f cool emerald underside
uniform float flutter_amount = 0.055;
uniform bool enable_occlusion_fade = true;
uniform vec3 player_pos = vec3(0.0, 0.0, 0.0);
uniform vec3 camera_pos = vec3(0.0, 14.0, 14.0);

varying vec3 v_world_pos;
varying vec3 v_dome_normal;
varying float v_local_y;

float bayer4(vec2 frag_coord) {
	int x = int(mod(frag_coord.x, 4.0));
	int y = int(mod(frag_coord.y, 4.0));
	int idx = y * 4 + x;
	const float m[16] = float[16](
		0.0/16.0, 8.0/16.0, 2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0, 6.0/16.0,
		3.0/16.0, 11.0/16.0, 1.0/16.0, 9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0, 5.0/16.0
	);
	return m[idx];
}

void vertex() {
	v_local_y = VERTEX.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(wp.x * 0.85 + wp.z * 0.65 - TIME * 2.3) * flutter_amount;
	float flutter = cos(wp.x * 2.1 - wp.z * 1.8 - TIME * 3.7) * flutter_amount * 0.4;
	VERTEX.x += sway + flutter;
	VERTEX.z += sway * 0.55;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// NORMAL is pre-baked as smooth radial dome normal pointing outward from bush/canopy center!
	v_dome_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (use_leaf_cards) {
		vec4 leaf = texture(foliage_tex, UV);
		ALPHA = leaf.a;
		ALPHA_SCISSOR_THRESHOLD = 0.42;

		if (enable_occlusion_fade) {
			vec3 seg = (player_pos + vec3(0.0, 1.0, 0.0)) - camera_pos;
			float seg_len = length(seg);
			if (seg_len > 0.1) {
				vec3 dir = seg / seg_len;
				vec3 to_frag = v_world_pos - camera_pos;
				float proj = dot(to_frag, dir);
				if (proj > 1.0 && proj < seg_len - 0.6) {
					vec3 closest = camera_pos + dir * proj;
					float perp = length(v_world_pos - closest);
					if (perp < 2.6) {
						float fade = smoothstep(0.95, 2.6, perp);
						if (fade < bayer4(FRAGCOORD.xy)) {
							discard;
						}
					}
				}
			}
		}

		float sun_dot = dot(v_dome_normal, normalize(vec3(-0.38, 0.86, -0.34)));
		float crown_t = clamp(sun_dot * 0.52 + 0.52 + (leaf.g - 0.68) * 0.48, 0.0, 1.0);
		vec3 col = mix(deep_color, mid_color, smoothstep(0.18, 0.50, crown_t));
		col = mix(col, top_color, smoothstep(0.56, 0.86, crown_t));
		col *= mix(vec3(0.84), vec3(1.12), leaf.rgb);
		ALBEDO = col;
	} else {
		float sun_dot = dot(v_dome_normal, normalize(vec3(-0.38, 0.86, -0.34)));
		float crown_t = clamp(sun_dot * 0.55 + 0.48, 0.0, 1.0);
		vec3 col = mix(deep_color, mid_color, smoothstep(0.22, 0.54, crown_t));
		col = mix(col, top_color, smoothstep(0.64, 0.90, crown_t));
		ALBEDO = col;
	}
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float step_lit = smoothstep(0.04, 0.38, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += mix(vec3(0.36, 0.56, 0.50) * 0.62, vec3(0.98), step_lit) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += smoothstep(0.0, 0.45, ndl) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
