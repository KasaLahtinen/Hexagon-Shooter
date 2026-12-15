shader_type canvas_item;

uniform float beat_pulse = 0.0;
uniform float health_ratio = 1.0;
uniform float is_focus = 0.0;
uniform float flash_amount = 0.0;
uniform float ring_emphasis = 1.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 base = COLOR;

	// Crisp local-UV neon border
	float edge_x = smoothstep(0.36, 0.5, abs(UV.x - 0.5));
	float edge_y = smoothstep(0.32, 0.5, abs(UV.y - 0.5));
	float edge = max(edge_x, edge_y);

	// Smooth diagonal glass sheen in local UV
	float sheen_wave = sin((UV.x + UV.y) * 5.0 - TIME * 2.8);
	float sheen = pow(max(0.0, sheen_wave), 10.0) * 0.22;

	// Dark translucent interior that dims smoothly as health drops, with crisp HDR luminous rim
	float interior_alpha = mix(0.28, 0.58, health_ratio);
	float rim_hdr = (1.05 + beat_pulse * 0.14) + is_focus * (0.28 + 0.08 * sin(TIME * 7.0));

	vec3 interior_col = (base.rgb * mix(0.35, 0.85, health_ratio) + sheen * base.rgb) * ring_emphasis;
	vec3 rim_col = mix(base.rgb, vec3(1.0), 0.25 + is_focus * 0.20) * rim_hdr * mix(0.72, 1.0, ring_emphasis);

	vec3 final_rgb = mix(interior_col, rim_col, edge);
	float final_alpha = mix(interior_alpha, 0.96, edge);

	// Damage/match/shift flash
	final_rgb = mix(final_rgb, flash_color.rgb * 1.6, clamp(flash_amount, 0.0, 1.0));
	final_alpha = mix(final_alpha, 1.0, clamp(flash_amount, 0.0, 1.0));

	COLOR = vec4(final_rgb, final_alpha * base.a);
}
