shader_type canvas_item;
// Object-space surface detail (texture moves and rotates with the object) for all machine geometry.
// Adds layered grime, pitting and rust bloom on top of the flat colours drawn by
// each object, while leaving bright emissive details (cyan rims, glowing seams) clean.

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 rust_tint : source_color = vec3(0.62, 0.27, 0.09);
uniform vec3 cold_tint : source_color = vec3(0.45, 0.55, 0.7);

varying vec2 wpos;

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float peak = max(c.r, max(c.g, c.b));
	float emissive = smoothstep(0.5, 0.75, peak);

	float big = texture(noise_tex, wpos / 520.0).r;
	float mid = texture(noise_tex, wpos / 110.0 + vec2(0.37, 0.11)).r;
	float fine = texture(noise_tex, wpos / 22.0 + vec2(0.71, 0.53)).r;
	float streak = texture(noise_tex, vec2(wpos.x / 14.0, wpos.y / 300.0) + vec2(0.2, 0.9)).r;

	vec3 d = c;
	// broad tonal variation + fine pitting
	d *= 0.72 + 0.42 * mid + 0.22 * (fine - 0.5);
	// rust bloom creeping over everything
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	float rust = smoothstep(0.52, 0.78, big * 0.55 + mid * 0.55);
	d = mix(d, rust_tint * (0.35 + lum * 1.4), rust * 0.45);
	// vertical weathering streaks
	d *= 0.92 + 0.14 * smoothstep(0.35, 0.8, streak);
	// faint cold sheen picked out by the fine noise (wet metal)
	d += cold_tint * smoothstep(0.78, 0.95, fine) * 0.05;

	COLOR.rgb = mix(d, c, emissive);
}
