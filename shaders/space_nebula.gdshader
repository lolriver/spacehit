shader_type canvas_item;

// Procedural 3-octave FBM deep-space nebula (zero textures, mobile GL-Compatibility fast)
uniform vec4 bg_color : source_color = vec4(0.012, 0.014, 0.038, 1.0);
uniform vec4 nebula_color_a : source_color = vec4(0.04, 0.28, 0.48, 1.0);
uniform vec4 nebula_color_b : source_color = vec4(0.32, 0.06, 0.45, 1.0);
uniform vec4 nebula_core : source_color = vec4(0.15, 0.65, 0.85, 1.0);
uniform float scroll_offset = 0.0;
uniform float density : hint_range(0.0, 2.0) = 1.0;
uniform float boost_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float high_quality : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.52;
	val += amp * noise2d(p);
	p = p * 2.04 + vec2(3.7, 1.9);
	amp *= 0.5;
	val += amp * noise2d(p);
	if (high_quality > 0.5) {
		p = p * 2.03 + vec2(-2.1, 4.3);
		amp *= 0.5;
		val += amp * noise2d(p);
	}
	return val;
}

void fragment() {
	// Aspect-corrected UVs for 720x1280 portrait
	vec2 uv = vec2(UV.x * 0.5625, UV.y) * 3.2;
	vec2 q_uv = uv - vec2(0.0, scroll_offset * 0.35);
	float n1 = fbm(q_uv);
	float n2 = fbm(q_uv * 1.45 + vec2(n1 * 0.85, -scroll_offset * 0.22));

	float cloud_a = smoothstep(0.28, 0.82, n1) * density;
	float cloud_b = smoothstep(0.36, 0.88, n2) * density;
	float core_mask = smoothstep(0.62, 0.95, n1 * n2 * 1.65);

	vec3 col = bg_color.rgb;
	col += nebula_color_a.rgb * cloud_a * 0.55;
	col += nebula_color_b.rgb * cloud_b * 0.52;
	col += nebula_core.rgb * core_mask * (0.45 + boost_intensity * 0.45);

	// Subtle side vignette to frame gameplay action in center lane
	float edge_dist = abs(UV.x - 0.5) * 2.0;
	col *= 1.0 - smoothstep(0.6, 1.15, edge_dist) * 0.35;

	// Boost overdrive energetic rim pulse
	col += nebula_core.rgb * smoothstep(0.55, 1.0, edge_dist) * boost_intensity * 0.16;

	COLOR = vec4(col, 1.0);
}
