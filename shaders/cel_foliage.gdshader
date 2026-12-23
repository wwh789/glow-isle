shader_type spatial;
render_mode specular_disabled;

uniform vec3 top_color : source_color = vec3(0.77, 0.85, 0.42);     // #C5D66B
uniform vec3 mid_color : source_color = vec3(0.39, 0.64, 0.31);     // #64A34F
uniform vec3 deep_color : source_color = vec3(0.22, 0.36, 0.27);    // #385C45
uniform float flutter_amount = 0.07;
uniform bool enable_occlusion_fade = true;
uniform vec3 player_pos = vec3(0.0, 0.0, 0.0);
uniform vec3 camera_pos = vec3(0.0, 14.0, 14.0);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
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
	float sway = sin(wp.x * 0.7 + wp.z * 0.5 - TIME * 2.2) * flutter_amount;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.6;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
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

	float sun_dot = dot(v_world_normal, normalize(vec3(-0.45, 0.82, -0.35)));
	float crown_t = clamp(sun_dot * 0.55 + 0.5 + v_local_y * 0.12, 0.0, 1.0);
	vec3 col = mix(deep_color, mid_color, smoothstep(0.22, 0.52, crown_t));
	col = mix(col, top_color, smoothstep(0.62, 0.88, crown_t));

	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float step_lit = smoothstep(0.05, 0.35, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += mix(vec3(0.38, 0.50, 0.46) * 0.45, vec3(0.92), step_lit) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += smoothstep(0.0, 0.45, ndl) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
