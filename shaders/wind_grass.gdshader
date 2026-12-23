shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Ultra-dense camera-anchored GPU silky grass carpet matching Ghibli / Elvia aesthetic
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D splat_map : filter_linear, repeat_disable;

uniform vec2 cam_focus_xz = vec2(0.0, 12.0);
uniform vec2 patch_size = vec2(32.0, 26.0);
uniform float world_size = 120.0;
uniform float height_min = -4.0;
uniform float height_range = 8.0;

uniform vec3 grass_sun : source_color = vec3(0.49, 0.61, 0.30);      // rich warm-olive meadow root
uniform vec3 grass_tip : source_color = vec3(0.69, 0.74, 0.35);      // #b0bd59 painterly sunlit tips
uniform vec3 grass_crest : source_color = vec3(0.81, 0.85, 0.43);    // golden wind-wave highlight
uniform vec3 grass_shade : source_color = vec3(0.30, 0.49, 0.37);    // #4c7d5e cool misty valley shade

uniform vec3 player_pos = vec3(0.0, 0.0, 0.0);
uniform float wind_strength = 0.32;
uniform float cloud_strength = 0.72;

varying float v_height_t;
varying float v_gust;
varying float v_cloud;
varying float v_cell_var;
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
	return smoothstep(0.46, 0.60, fbm(uv));
}

void vertex() {
	// Torus-wrap each instance around camera focus while keeping every blade 100% locked in world XZ!
	vec2 inst_xz = INSTANCE_CUSTOM.xy;
	float base_scale = INSTANCE_CUSTOM.z;
	float yaw = INSTANCE_CUSTOM.w;

	vec2 half_p = patch_size * 0.5;
	vec2 rel = mod(inst_xz - cam_focus_xz + half_p, patch_size) - half_p;
	vec2 world_xz = cam_focus_xz + rel;

	// Deterministic world-space jitter so wrapped grass looks organic & never gridded
	float j1 = hash21(floor(world_xz * 3.17));
	float j2 = hash21(floor(world_xz * 3.17) + vec2(17.3, 9.1));
	world_xz += (vec2(j1, j2) - 0.5) * 0.24;
	v_cell_var = j1;

	vec2 map_uv = clamp((world_xz + world_size * 0.5) / world_size, 0.0, 1.0);
	vec4 h_samp = textureLod(height_map, map_uv, 0.0);
	vec4 splat = textureLod(splat_map, map_uv, 0.0);

	float wy = height_min + h_samp.r * height_range;
	v_world_base = vec3(world_xz.x, wy, world_xz.y);

	// Smoothly clear dirt roads, Elvia Town plaza, and outer world rim
	float road_clear = 1.0 - smoothstep(0.16, 0.44, splat.r);
	float plaza_clear = 1.0 - smoothstep(0.04, 0.22, splat.g);
	float rim_clear = 1.0 - smoothstep(53.0, 56.5, max(abs(world_xz.x), abs(world_xz.y)));
	float density = road_clear * plaza_clear * rim_clear;

	// Cloud shadow mask synced with terrain_meadow.gdshader
	float cloud = sample_cloud_shadow(world_xz);
	v_cloud = cloud;

	// Slight organic height reduction inside deep cloud shade (keeps occasional tall sunlit flecks!)
	float shade_trim = mix(1.0, 0.72 + step(0.82, j2) * 0.32, cloud * cloud_strength);
	float final_scale = base_scale * density * shade_trim * (0.82 + j2 * 0.38);

	// Rotate local tuft around Y and scale cleanly
	float cy = cos(yaw);
	float sy = sin(yaw);
	vec3 local_v = VERTEX * vec3(final_scale * 1.08, final_scale, final_scale * 1.08);
	vec3 rot_v = vec3(
		local_v.x * cy - local_v.z * sy,
		local_v.y,
		local_v.x * sy + local_v.z * cy
	);

	// UV.y = 0 at top in Godot image coords -> flip so v_height_t = 0 at ground root, 1 at silky tip!
	v_height_t = clamp(1.0 - UV.y, 0.0, 1.0);
	float bend = v_height_t * v_height_t;

	// Cohesive painterly diagonal wind sweep (leaning gracefully like reference!)
	float wave1 = sin(world_xz.x * 0.24 + world_xz.y * 0.18 - TIME * 2.35);
	float wave2 = sin(world_xz.x * 0.58 - world_xz.y * 0.36 - TIME * 3.9) * 0.34;
	float gust = wave1 + wave2;
	v_gust = gust * 0.5 + 0.5;

	// Persistent soft diagonal wind lean (-X, -Z) + animated gust ripple
	vec3 wind_off = vec3(
		(-0.22 + gust * wind_strength) * bend * final_scale,
		-abs(gust) * 0.05 * bend * final_scale,
		(-0.12 + gust * wind_strength * 0.58) * bend * final_scale
	);

	// Interactive parting as hero walks or jumps through grass
	vec2 to_blade = world_xz - player_pos.xz;
	float dist = length(to_blade);
	float dy = abs(wy - player_pos.y);
	if (dist < 1.25 && dist > 0.001 && dy < 1.35) {
		float push = (1.0 - dist / 1.25) * 0.58 * bend;
		vec2 push_dir = to_blade / dist;
		wind_off.x += push_dir.x * push;
		wind_off.z += push_dir.y * push;
		wind_off.y -= push * 0.38;
	}

	VERTEX = vec3(world_xz.x, wy - 0.05, world_xz.y) + rot_v + wind_off;

	// Inherit smooth terrain normal so grass seamlessly blends into the rolling hillside!
	vec2 tn_xz = h_samp.gb * 2.0 - 1.0;
	float tn_y = sqrt(max(0.1, 1.0 - dot(tn_xz, tn_xz)));
	NORMAL = normalize(vec3(tn_xz.x, tn_y, tn_xz.y));
}

void fragment() {
	vec4 tex = texture(grass_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;

	// Seamless ground-to-tip painterly gradient matching reference screenshot
	vec3 col = mix(grass_sun, grass_tip, smoothstep(0.12, 0.88, v_height_t));
	col = mix(col, grass_crest, smoothstep(0.55, 0.96, v_gust) * v_height_t * 0.52);
	// Multiply soft per-blade painterly value variation from texture & world jitter
	col *= mix(vec3(0.84), vec3(1.10), tex.rgb) * mix(0.92, 1.07, v_cell_var);

	// Sync cool misty sage-emerald cloud shadow with terrain_meadow.gdshader
	vec3 shade_col = mix(col * vec3(0.56, 0.78, 0.70), grass_shade * mix(0.90, 1.15, v_height_t), 0.52);
	col = mix(col, shade_col, v_cloud * cloud_strength);

	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 shadow_col = vec3(0.36, 0.56, 0.50);
		// Real shadows from bushes, trees & hero blend softly into misty sage-teal!
		DIFFUSE_LIGHT += mix(shadow_col * 0.64, vec3(0.96), ATTENUATION) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR / PI;
	}
}
