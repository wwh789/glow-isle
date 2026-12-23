shader_type spatial;
render_mode specular_disabled;

uniform vec3 albedo_color : source_color = vec3(1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest;
uniform bool use_texture = false;
uniform sampler2D smooth_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_smooth_tex = false;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rim_color : source_color = vec3(1.0, 0.96, 0.82);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.18;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	vec3 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_tex, UV).rgb;
	} else if (use_smooth_tex) {
		base *= texture(smooth_albedo_tex, UV * uv_scale).rgb;
	}
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(base, rim_color, fresnel * rim_strength);

	ALBEDO = mix(col, vec3(1.0), hit_flash);
	EMISSION = vec3(1.0, 0.98, 0.92) * hit_flash * 1.2;
	ROUGHNESS = roughness_val;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float cel = smoothstep(0.04, 0.28, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += mix(vec3(0.44, 0.48, 0.56) * 0.45, vec3(0.95), cel) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += smoothstep(0.0, 0.45, ndl) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
