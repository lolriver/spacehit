shader_type canvas_item;

// Procedural 2D gas giant / exoplanet with atmospheric rim glow and tilted ring
uniform vec4 base_color : source_color = vec4(0.08, 0.35, 0.55, 1.0);
uniform vec4 band_color : source_color = vec4(0.20, 0.75, 0.90, 1.0);
uniform vec4 atmosphere_color : source_color = vec4(0.10, 0.88, 1.0, 1.0);
uniform vec4 ring_color : source_color = vec4(0.45, 0.85, 1.0, 0.55);
uniform vec2 light_dir = vec2(-0.65, -0.55);
uniform float spin_phase = 0.0;
uniform float ring_tilt = 0.32;
uniform float has_ring : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.35;
	float r = length(p);

	vec3 out_col = vec3(0.0);
	float out_alpha = 0.0;

	// Outer atmospheric halo (fades cleanly to zero before quad edge)
	float halo = exp(-max(r - 0.55, 0.0) * 5.2) * 0.38 * (1.0 - smoothstep(0.85, 1.15, r));
	out_col += atmosphere_color.rgb * halo;
	out_alpha = max(out_alpha, halo);

	// Planet sphere (radius 0.58 inside UV quad so ring & glow fit cleanly)
	float sphere_r = 0.58;
	bool on_planet = r < sphere_r;
	float planet_mask = 1.0 - smoothstep(sphere_r - 0.02, sphere_r + 0.01, r);

	// Tilted ring projection
	float cos_t = cos(ring_tilt);
	float sin_t = sin(ring_tilt);
	vec2 rp = vec2(p.x * cos_t - p.y * sin_t, p.x * sin_t + p.y * cos_t);
	vec2 ring_uv = vec2(rp.x, rp.y * 3.4);
	float ring_r = length(ring_uv);
	float ring_band = smoothstep(0.68, 0.74, ring_r) * (1.0 - smoothstep(1.02, 1.08, ring_r));
	float ring_gap = 1.0 - smoothstep(0.84, 0.87, ring_r) * (1.0 - smoothstep(0.89, 0.92, ring_r)) * 0.65;
	float ring_detail = 0.75 + 0.25 * sin(ring_r * 48.0);
	float ring_alpha = ring_band * ring_gap * ring_detail * ring_color.a * has_ring;

	// Front half of ring overlaps planet; back half sits behind planet
	bool ring_in_front = rp.y > 0.0;

	if (ring_alpha > 0.001 && !ring_in_front && !on_planet) {
		out_col = mix(out_col, ring_color.rgb, ring_alpha);
		out_alpha = max(out_alpha, ring_alpha);
	}

	if (planet_mask > 0.001) {
		vec2 sp = p / sphere_r;
		float z = sqrt(max(1.0 - dot(sp, sp), 0.0));
		vec3 normal = normalize(vec3(sp, z));
		vec3 ldir = normalize(vec3(light_dir, 0.55));
		float ndotl = max(dot(normal, ldir), 0.0);
		float rim = pow(1.0 - max(normal.z, 0.0), 2.4);

		// Spherical longitudes for planetary bands + storm swirls
		float lon = atan(sp.x, z) * 1.4 + spin_phase;
		float lat = sp.y * 5.0;
		float n = vnoise(vec2(lon * 2.2, lat * 1.6)) * 0.6 + vnoise(vec2(lon * 4.5, lat * 3.2)) * 0.4;
		float stripes = 0.5 + 0.5 * sin(lat * 2.8 + n * 3.2);

		vec3 surface = mix(base_color.rgb, band_color.rgb, stripes);
		vec3 lit = surface * (0.14 + ndotl * 0.92) + atmosphere_color.rgb * rim * (0.45 + 0.55 * ndotl);

		out_col = mix(out_col, lit, planet_mask);
		out_alpha = max(out_alpha, planet_mask * 0.92);
	}

	if (ring_alpha > 0.001 && ring_in_front) {
		out_col = mix(out_col, ring_color.rgb * 1.15, ring_alpha);
		out_alpha = max(out_alpha, ring_alpha);
	}

	COLOR = vec4(out_col, clamp(out_alpha, 0.0, 1.0));
}
