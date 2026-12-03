shader_type canvas_item;
render_mode blend_add;

// Radial hyperspace speed-lines & damage/overdrive border pulse (pure procedural, no screen_texture needed)
uniform vec4 pulse_color : source_color = vec4(1.0, 0.08, 0.55, 1.0);
uniform float boost_amount : hint_range(0.0, 1.0) = 0.0;
uniform float danger_amount : hint_range(0.0, 1.0) = 0.0;
uniform float fx_time = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(0.85, 1.25));
	vec2 safe_c = (abs(centered.x) + abs(centered.y)) < 0.0001 ? vec2(0.0001, 0.0) : centered;
	float angle = atan(safe_c.y, safe_c.x);

	// Procedural radial speed streaks around outer rim
	float ray_a = pow(0.5 + 0.5 * sin(angle * 34.0 + fx_time * 9.0), 8.0);
	float ray_b = pow(0.5 + 0.5 * sin(angle * 53.0 - fx_time * 14.0), 10.0);
	float rays = (ray_a + ray_b * 0.7) * smoothstep(0.32, 0.78, dist);

	float edge_glow = smoothstep(0.38, 0.85, dist);

	vec3 boost_col = pulse_color.rgb * (rays * 0.35 + edge_glow * 0.22) * boost_amount;
	vec3 dmg_col = vec3(1.0, 0.12, 0.18) * edge_glow * 0.55 * danger_amount;

	vec3 final_col = boost_col + dmg_col;
	float alpha = clamp(max(boost_amount * (rays * 0.4 + edge_glow * 0.2), danger_amount * edge_glow * 0.5), 0.0, 0.85);
	COLOR = vec4(final_col, alpha);
}
