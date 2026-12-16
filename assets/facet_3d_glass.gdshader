shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(1.0, 0.2, 0.8, 1.0);
uniform float damage_level = 0.0;
uniform float beat_pulse = 0.0;
uniform float is_focus = 0.0;
uniform float flash_amount = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float crack_seed = 0.0;
uniform vec2 impact_uv = vec2(0.5, 0.72);
uniform float facet_aspect = 3.2;

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

void fragment() {
	float dmg = clamp(damage_level, 0.0, 1.0);
	vec3 col = base_color.rgb;
	vec3 albedo_out = col * 0.55;
	float metallic_out = 0.62;
	float roughness_out = 0.26;
	float specular_out = 0.65;
	vec3 emission_out = col * (0.16 + beat_pulse * 0.12 + is_focus * 0.28);

	if (dmg > 0.01) {
		float crit = smoothstep(0.45, 0.68, dmg);
		vec2 scale = vec2(facet_aspect, 1.0);
		vec2 p = UV * scale;
		vec2 imp = impact_uv * scale;
		float cell_freq = mix(1.05, 1.55, crit);
		vec2 q = p * cell_freq;
		vec2 iq = floor(q);
		vec2 fq = fract(q);

		// Pass 1: find closest Voronoi cell & vector mr1
		float f1 = 8.0;
		vec2 mr1 = vec2(0.0);
		vec2 best_g = vec2(0.0);
		vec2 best_cell = vec2(0.0);

		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 g = vec2(float(i), float(j));
				vec2 cell = iq + g;
				vec2 rnd = hash22(cell + vec2(crack_seed, crack_seed * 0.73));
				vec2 r = g + (0.18 + 0.64 * rnd) - fq;
				float d = dot(r, r);
				if (d < f1) {
					f1 = d;
					mr1 = r;
					best_g = g;
					best_cell = cell;
				}
			}
		}

		// Pass 2: true perpendicular bisector distance to all neighbor cells
		float edge_dist = 8.0;
		vec2 edge_dir = vec2(1.0, 0.0);
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 g = best_g + vec2(float(i), float(j));
				vec2 cell = iq + g;
				vec2 rnd = hash22(cell + vec2(crack_seed, crack_seed * 0.73));
				vec2 r = g + (0.18 + 0.64 * rnd) - fq;
				if (dot(mr1 - r, mr1 - r) > 0.0001) {
					float ed = dot(0.5 * (mr1 + r), normalize(r - mr1));
					if (ed < edge_dist) {
						edge_dist = ed;
						edge_dir = normalize(r - mr1);
					}
				}
			}
		}

		vec2 cell_rand = hash22(best_cell + vec2(crack_seed * 1.31, crack_seed * 0.57));
		vec2 shard_center = (best_cell + 0.5) / cell_freq;

		// 3 crisp, straight short impact-star ray segments radiating from impact_uv
		vec2 rel_imp = p - imp;
		float dist_imp = length(rel_imp);
		float ray_len = mix(0.42, 0.78, crit);
		float base_ang = crack_seed * 1.9;
		float ray_dist = 8.0;
		for (int k = 0; k < 3; k++) {
			float a = base_ang + float(k) * 2.0943951 + (cell_rand.x - 0.5) * 0.10;
			vec2 dir = vec2(cos(a), sin(a));
			float along = dot(rel_imp, dir);
			if (along > -0.02 && along < ray_len) {
				float perp_d = abs(dot(rel_imp, vec2(-dir.y, dir.x)));
				ray_dist = min(ray_dist, perp_d * 1.45);
			}
		}

		// Progressive coverage: localized ~55% impact cluster at 2/3 HP, full-facet at 1/3 HP
		float max_reach = mix(facet_aspect * 0.55, facet_aspect * 1.65, crit);
		float shard_dist = length(shard_center - imp) + (cell_rand.x - 0.5) * 0.18;
		float shatter_mask = 1.0 - smoothstep(max_reach * 0.68, max_reach, shard_dist);
		shatter_mask *= smoothstep(0.05, 0.24, dmg);

		float combined_dist = min(edge_dist, ray_dist);
		float crack_line = (1.0 - smoothstep(0.012, 0.038, combined_dist)) * shatter_mask;
		float glass_lip = (1.0 - smoothstep(0.024, 0.068, combined_dist)) * (1.0 - crack_line * 0.85) * (0.30 + 0.70 * clamp(dot(edge_dir, vec2(0.55, 0.83)), 0.0, 1.0)) * shatter_mask;

		// Restrained per-pane normal tilt + subtle crack-lip bevel
		vec2 shard_tilt = (cell_rand - vec2(0.5)) * mix(0.20, 0.36, crit) * shatter_mask;
		vec2 bevel_push = edge_dir * (glass_lip * 0.26);
		vec3 local_delta = vec3(shard_tilt.x + bevel_push.x, 0.0, shard_tilt.y + bevel_push.y);
		vec3 view_delta = (VIEW_MATRIX * (MODEL_MATRIX * vec4(local_delta, 0.0))).xyz;
		NORMAL = normalize(NORMAL + view_delta * (0.72 * shatter_mask));

		// Sleek cracked-glass optics: 85-90% smooth glossy colored panes + razor-thin dark splits + delicate lip glint
		float pane_tone = 0.84 + 0.28 * cell_rand.y;
		vec3 intact_albedo = col * mix(0.55, 0.42, dmg) * mix(1.0, pane_tone, shatter_mask);
		vec3 lip_albedo = mix(intact_albedo, vec3(0.90, 0.96, 1.0), 0.45);
		albedo_out = mix(intact_albedo, lip_albedo, glass_lip * 0.65);
		albedo_out = mix(albedo_out, intact_albedo * 0.22, crack_line * 0.88);

		metallic_out = mix(0.62, 0.42, clamp(crack_line + glass_lip * 0.5, 0.0, 1.0));
		roughness_out = mix(0.22, 0.52, clamp(glass_lip * 0.8 + crack_line * 0.6, 0.0, 1.0));
		specular_out = mix(0.68, 0.92, glass_lip);

		// Subtle danger sheen pulse at 1/3 HP + delicate one-sided lip catchlight
		float crit_pulse = crit * (0.5 + 0.5 * sin(TIME * 7.5 + crack_seed * 4.0));
		vec3 base_em = col * (0.16 + beat_pulse * 0.12 + is_focus * 0.28) * mix(1.0, 0.62, dmg) * mix(1.0, pane_tone, shatter_mask * 0.45);
		vec3 lip_glint = mix(col, vec3(0.95, 0.98, 1.0), 0.55) * glass_lip * (0.28 + crit * 0.22 + crit_pulse * 0.16);
		emission_out = base_em * (1.0 - crack_line * 0.85) + lip_glint;
	}

	float fl = clamp(flash_amount, 0.0, 1.0);
	albedo_out = mix(albedo_out, flash_color.rgb, fl * 0.65);
	emission_out = mix(emission_out, flash_color.rgb * 1.45, fl);

	ALBEDO = albedo_out;
	METALLIC = metallic_out;
	ROUGHNESS = roughness_out;
	SPECULAR = specular_out;
	EMISSION = emission_out;
}
