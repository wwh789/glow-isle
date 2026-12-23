shader_type spatial;
render_mode blend_mix;

uniform vec3 albedo_color : source_color = vec3(0.32, 0.85, 0.68);
uniform float alpha_val : hint_range(0.0, 1.0) = 0.78;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rim_color : source_color = vec3(0.84, 1.0, 0.94);

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 col = mix(albedo_color, rim_color, fresnel * 0.45);
	ALBEDO = mix(col, vec3(1.0), hit_flash);
	ALPHA = clamp(alpha_val + fresnel * 0.16 + hit_flash * 0.22, 0.0, 1.0);
	EMISSION = mix(albedo_color * 0.08, vec3(1.0), hit_flash);
	ROUGHNESS = 0.25;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float cel = smoothstep(0.05, 0.32, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += mix(vec3(0.45, 0.55, 0.58) * 0.45, vec3(0.92), cel) * LIGHT_COLOR / PI;
		vec3 h = normalize(LIGHT + VIEW);
		float spec = smoothstep(0.92, 0.96, max(dot(NORMAL, h), 0.0)) * ATTENUATION;
		SPECULAR_LIGHT += spec * 0.35 * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += smoothstep(0.0, 0.45, ndl) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
