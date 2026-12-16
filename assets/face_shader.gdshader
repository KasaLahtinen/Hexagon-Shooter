shader_type canvas_item;

uniform float beat_pulse = 0.0;
uniform float health_ratio = 1.0;
uniform float is_focus = 0.0;
uniform float flash_amount = 0.0;
uniform float ring_emphasis = 1.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float crack_seed = 0.0;
uniform vec2 impact_uv = vec2(0.5, 0.72);
uniform float facet_aspect = 3.2;

float hairline_dist(vec2 p, vec2 dir, float seed_val) {
	float along = dot(p, dir);
	vec2 perp_dir = vec2(-dir.y, dir.x);
	float d = abs(dot(p, perp_dir) + sin(along * 14.0 + seed_val) * 0.032);
	return mix(d, 10.0, step(along, -0.04));
}

void fragment() {
	vec4 base = COLOR;
	float damage = clamp(1.0 - health_ratio, 0.0, 1.0);

	// Crisp local-UV neon border
	float edge_x = smoothstep(0.36, 0.5, abs(UV.x - 0.5));
	float edge_y = smoothstep(0.32, 0.5, abs(UV.y - 0.5));
	float edge = max(edge_x, edge_y);

	// Smooth diagonal glass sheen in local UV
	float sheen_wave = sin((UV.x + UV.y) * 5.0 - TIME * 2.8);
	float sheen = pow(max(0.0, sheen_wave), 10.0) * 0.22;

	// Dark translucent interior that dims smoothly as health drops, with crisp HDR luminous rim
	float interior_alpha = mix(0.24, 0.58, health_ratio);
	float rim_hdr = (1.05 + beat_pulse * 0.14) + is_focus * (0.28 + 0.08 * sin(TIME * 7.0));
	float rim_notch = 1.0;

	if (damage > 0.05) {
		float notch_w = mix(0.14, 0.24, smoothstep(0.25, 0.65, damage));
		float notch_depth = mix(0.35, 0.85, smoothstep(0.25, 0.65, damage));
		float outer_mask = smoothstep(0.42, 0.50, UV.y - 0.5 + 0.5);
		rim_notch = 1.0 - notch_depth * smoothstep(notch_w, 0.0, abs(UV.x - impact_uv.x)) * outer_mask;
		float crit = smoothstep(0.45, 0.65, damage);
		float sputter = smoothstep(0.55, 0.82, 0.5 + 0.5 * sin(TIME * 21.0 + crack_seed * 9.0) * sin(TIME * 7.3 + crack_seed * 3.1));
		rim_hdr *= mix(1.0, 0.78, damage) * (1.0 - crit * sputter * 0.45);
	}

	vec3 interior_col = (base.rgb * mix(0.22, 0.85, health_ratio) + sheen * base.rgb) * ring_emphasis;
	vec3 rim_col = mix(base.rgb, vec3(1.0), 0.25 + is_focus * 0.20) * rim_hdr * rim_notch * mix(0.72, 1.0, ring_emphasis);

	if (damage > 0.05) {
		vec2 p = (UV - impact_uv) * vec2(facet_aspect, 1.0);
		float ang1 = 0.62 + sin(crack_seed * 2.7) * 0.35;
		float ang2 = -0.88 + cos(crack_seed * 3.9) * 0.35;
		vec2 d1 = normalize(vec2(cos(ang1), -abs(sin(ang1)) - 0.35));
		vec2 d2 = normalize(vec2(cos(ang2), -abs(sin(ang2)) - 0.25));

		float dist1 = hairline_dist(p, d1, crack_seed);
		float dist2 = hairline_dist(p, d2, crack_seed + 4.1);

		float h1 = (1.0 - smoothstep(0.035, 0.095, dist1)) * smoothstep(0.20, 0.35, damage);
		float h2 = (1.0 - smoothstep(0.035, 0.095, dist2)) * smoothstep(0.50, 0.65, damage);
		float hairline = clamp(max(h1, h2), 0.0, 1.0) * (1.0 - edge * 0.45);

		float dark_void = clamp(max(
			(1.0 - smoothstep(0.04, 0.11, dist1)) * smoothstep(0.20, 0.35, damage),
			(1.0 - smoothstep(0.04, 0.11, dist2)) * smoothstep(0.50, 0.65, damage)
		), 0.0, 1.0) * (1.0 - edge * 0.45);

		interior_col = mix(interior_col, vec3(0.02, 0.02, 0.04), dark_void * 0.82);
		interior_col = mix(interior_col, mix(base.rgb, vec3(1.0), 0.65) * ring_emphasis, hairline * 0.72);
		interior_alpha = clamp(interior_alpha + hairline * 0.24, 0.0, 0.96);
	}

	vec3 final_rgb = mix(interior_col, rim_col, edge);
	float final_alpha = mix(interior_alpha, 0.96, edge);

	// Damage/match/shift flash
	final_rgb = mix(final_rgb, flash_color.rgb * 1.6, clamp(flash_amount, 0.0, 1.0));
	final_alpha = mix(final_alpha, 1.0, clamp(flash_amount, 0.0, 1.0));

	COLOR = vec4(final_rgb, final_alpha * base.a);
}
