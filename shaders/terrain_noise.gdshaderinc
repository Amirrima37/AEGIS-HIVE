float rock_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float rock_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 w = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(rock_hash(i), rock_hash(i + vec2(1, 0)), w.x),
		mix(rock_hash(i + vec2(0, 1)), rock_hash(i + vec2(1, 1)), w.x),
		w.y
	);
}

float rock_grain(vec2 p) {
	vec2 footprint = fwidth(p);
	return (rock_noise(p) - 0.5) * (1.0 - smoothstep(0.4, 1.4, max(footprint.x, footprint.y)));
}
