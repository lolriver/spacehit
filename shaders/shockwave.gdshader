shader_type canvas_item;

// Screen-space chromatic shockwave distortion (derived from godot-effects-lab MIT pattern).
// Only active when visible; zero screen-texture overhead when idle.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
// xy = center in screen UV, z = elapsed age (seconds), w = active (1.0) or idle (0.0)
uniform vec4 waves[4];
uniform float speed = 0.85;
uniform float thickness = 0.075;
uniform float force = 0.032;
uniform float chroma = 0.65;
uniform float lifetime = 1.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.x > 0.0 ? (SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x) : 1.7778;
	vec2 offset = vec2(0.0);
	float shine = 0.0;

	for (int i = 0; i < 4; i++) {
		if (waves[i].w < 0.5) {
			continue;
		}
		vec2 delta = uv - waves[i].xy;
		delta.x *= aspect;
		float dist = length(delta);
		float radius = waves[i].z * speed;
		float x = clamp((dist - radius) / thickness, -1.0, 1.0);
		float profile = sin(x * 3.14159265) * (1.0 - x * x);
		float fade = 1.0 - smoothstep(0.0, lifetime, waves[i].z);
		vec2 dir = delta / max(dist, 0.0001);
		dir.x /= aspect;
		offset += dir * profile * force * fade;
		shine += (1.0 - abs(x)) * step(abs(x), 0.999) * fade;
	}

	vec2 uv_r = clamp(uv - offset * (1.0 + chroma), vec2(0.001), vec2(0.999));
	vec2 uv_g = clamp(uv - offset, vec2(0.001), vec2(0.999));
	vec2 uv_b = clamp(uv - offset * (1.0 - chroma), vec2(0.001), vec2(0.999));
	float r = texture(screen_texture, uv_r).r;
	float g = texture(screen_texture, uv_g).g;
	float b = texture(screen_texture, uv_b).b;
	COLOR = vec4(vec3(r, g, b) + vec3(0.18, 0.65, 1.0) * shine * 0.09, 1.0);
}
