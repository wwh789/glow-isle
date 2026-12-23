shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.80, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.54, 0.12, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.45;
uniform float arc_flip : hint_range(-1.0, 1.0) = 1.0;
uniform float glow_energy : hint_range(0.5, 3.0) = 1.24;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;

void fragment() {
	// u: sweep direction along the crescent (0 = swing start, 1 = leading blade tip)
	float u = arc_flip > 0.0 ? UV.x : (1.0 - UV.x);
	// v: radial blade thickness (0 = inner wispy trailing wake, 1 = razor-sharp outer cutting edge)
	float v = UV.y;

	// Flowing anime/ARPG motion sweep: leading tip zips ahead, trailing wake chases behind
	float head = smoothstep(0.0, 0.50, progress) * 1.15;
	float tail = smoothstep(0.20, 1.0, progress) * 1.06;
	float head_mask = 1.0 - smoothstep(head - 0.14, head, u);
	float tail_mask = smoothstep(tail - 0.26, tail + 0.04, u);
	float sweep_mask = head_mask * tail_mask;

	// Taper softly into razor tips at crescent ends
	float tip_taper = sin(clamp(u, 0.0, 1.0) * 3.14159265);
	tip_taper = pow(max(tip_taper, 0.0), 0.46);

	// Distinct 3-band stylized blade profile (prevents white washout under bright sunlight!):
	// 1. Razor-bright white-tinted cutting rim at outer edge (v: 0.78..0.97)
	// 2. Vivid saturated chroma body (v: 0.34..0.82)
	// 3. Layered painterly wind-streak wake (v: 0.0..0.46)
	float outer_rim = smoothstep(0.76, 0.95, v);
	float chroma_body = smoothstep(0.24, 0.72, v);
	float outer_soft = 1.0 - smoothstep(0.95, 1.0, v);
	float wake = pow(clamp(v, 0.0, 1.0), 1.35);

	// Animated radial + longitudinal speed streaks for painterly cel feel
	float rib = 0.72 + 0.28 * sin(v * 28.0 - progress * 9.0 + sin(u * 10.0) * 1.5);
	float flow = 0.80 + 0.20 * sin(u * 24.0 - progress * 16.0);
	float streak = rib * flow;

	// Hot leading edge glint right at advancing blade tip
	float tip_hot = smoothstep(head - 0.22, head - 0.03, u) * head_mask * smoothstep(0.45, 0.95, v);

	// Smooth end-of-life fade
	float end_fade = 1.0 - smoothstep(0.68, 1.0, progress);

	vec3 deep_edge = edge_color.rgb * 0.78;
	vec3 col = mix(deep_edge, edge_color.rgb, chroma_body);
	col = mix(col, core_color.rgb, clamp(outer_rim * 0.90 + tip_hot * 0.55, 0.0, 1.0));

	float alpha = sweep_mask * tip_taper * (wake * 0.68 * streak + outer_rim * 0.82) * outer_soft * end_fade * opacity;

	ALBEDO = col * glow_energy;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
