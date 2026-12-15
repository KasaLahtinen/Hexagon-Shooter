shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D icon_tex : source_color;
uniform vec4 tint_color : source_color = vec4(1.0);
uniform float beat_pulse = 0.0;
uniform float is_powerup = 0.0;

void fragment() {
	vec4 tex = texture(icon_tex, UV);
	if (tex.a < 0.08) {
		discard;
	}

	vec2 px = vec2(1.0 / 256.0) * 5.0;
	float a_l = texture(icon_tex, UV - vec2(px.x, 0.0)).a;
	float a_r = texture(icon_tex, UV + vec2(px.x, 0.0)).a;
	float a_u = texture(icon_tex, UV - vec2(0.0, px.y)).a;
	float a_d = texture(icon_tex, UV + vec2(0.0, px.y)).a;

	vec2 grad = vec2(a_r - a_l, a_d - a_u);
	vec3 bevel_n = normalize(vec3(-grad.x * 2.2, -grad.y * 2.2, 1.0));
	vec3 light_dir = normalize(vec3(-0.55, -0.65, 0.72));
	float ndl = clamp(dot(bevel_n, light_dir), 0.0, 1.0);
	float spec = pow(clamp(dot(bevel_n, normalize(light_dir + vec3(0.0, 0.0, 1.0))), 0.0, 1.0), 14.0);

	vec3 tinted = tex.rgb * tint_color.rgb;
	float shade = mix(0.42, 1.18, ndl);
	ALBEDO = tinted * shade + vec3(1.0) * (spec * 0.35);
	METALLIC = 0.45;
	ROUGHNESS = 0.25;
	EMISSION = tinted * (0.28 + beat_pulse * 0.12 + is_powerup * 0.15);
}
