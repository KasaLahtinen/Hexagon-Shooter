shader_type canvas_item;

uniform float beat_pulse = 0.0;
uniform float is_powerup = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.08) {
		discard;
	}

	// 4-tap alpha gradient for sculpted 3D bevel shading
	vec2 px = TEXTURE_PIXEL_SIZE * 5.0;
	float a_l = texture(TEXTURE, UV - vec2(px.x, 0.0)).a;
	float a_r = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
	float a_u = texture(TEXTURE, UV - vec2(0.0, px.y)).a;
	float a_d = texture(TEXTURE, UV + vec2(0.0, px.y)).a;

	vec2 grad = vec2(a_r - a_l, a_d - a_u);
	vec3 bevel_n = normalize(vec3(-grad.x * 2.2, -grad.y * 2.2, 1.0));
	vec3 light_dir = normalize(vec3(-0.55, -0.65, 0.72));
	float ndl = clamp(dot(bevel_n, light_dir), 0.0, 1.0);
	float spec = pow(clamp(dot(bevel_n, normalize(light_dir + vec3(0.0, 0.0, 1.0))), 0.0, 1.0), 14.0);

	vec3 tinted = tex.rgb * COLOR.rgb;
	float shade = mix(0.42, 1.18, ndl);
	float boost = 1.0 + beat_pulse * 0.10 + is_powerup * 0.12;
	vec3 final_rgb = tinted * shade * boost + vec3(1.0) * (spec * 0.42);

	COLOR = vec4(final_rgb, tex.a * COLOR.a);
}
