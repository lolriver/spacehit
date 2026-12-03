shader_type canvas_item;

// Procedural holographic tactical UI backdrop (pure math, zero textures, mobile GL-Compatibility fast)
uniform vec4 bg_color : source_color = vec4(0.012, 0.016, 0.045, 0.86);
uniform vec4 tint_color : source_color = vec4(0.0, 0.94, 1.0, 1.0);
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.22;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.14;
uniform float anim_speed : hint_range(0.0, 4.0) = 1.0;

void fragment() {
	vec2 uv = UV;
	// Subtle radial darkening toward corners to frame centered menu cards
	float edge = length((uv - vec2(0.5)) * vec2(0.95, 1.25));
	float vignette = smoothstep(0.25, 0.95, edge);

	vec3 col = bg_color.rgb * (1.0 - vignette * 0.32);

	// Fine tactical sci-fi grid (aspect compensated for 720x1280 portrait)
	if (grid_strength > 0.005) {
		vec2 grid_uv = vec2(uv.x * 16.0, uv.y * 28.44 - TIME * 0.18 * anim_speed);
		vec2 cell = abs(fract(grid_uv - 0.5) - 0.5) / max(fwidth(grid_uv), vec2(0.002));
		float line_mask = 1.0 - clamp(min(cell.x, cell.y), 0.0, 1.0);
		col += tint_color.rgb * line_mask * grid_strength * (0.38 + vignette * 0.45);
	}

	// Slow holographic sweep band
	float sweep_pos = fract(TIME * 0.14 * anim_speed) * 1.4 - 0.2;
	float sweep = exp(-pow((uv.y + uv.x * 0.22 - sweep_pos) * 7.0, 2.0)) * 0.12 * anim_speed;
	col += tint_color.rgb * sweep;

	// Subtle horizontal CRT/holo scanlines
	if (scanline_strength > 0.005) {
		float scan = 0.5 + 0.5 * sin(uv.y * 420.0 + TIME * 2.5 * anim_speed);
		col *= 1.0 - scanline_strength * 0.12 * scan;
	}

	float alpha = clamp(bg_color.a + vignette * 0.10, 0.0, 0.98);
	COLOR = vec4(col, alpha);
}
