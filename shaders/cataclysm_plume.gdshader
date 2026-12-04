shader_type canvas_item;
render_mode unshaded;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float noise_at(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	vec4 keys = dot(cell, vec2(127.1, 311.7)) + vec4(0.0, 127.1, 311.7, 438.8);
	vec4 samples = fract(sin(keys) * 43758.5453);
	return mix(mix(samples.x, samples.y, blend.x), mix(samples.z, samples.w, blend.x), blend.y);
}

void fragment() {
	vec2 local = (UV - 0.5) * 2.0;
	float coarse = noise_at(UV * 4.7 + 37.0);
	float detail = noise_at(UV * 10.1 + 9.0);
	float grain = noise_at(UV * 22.0 + 1.4);
	float shape = length(local * vec2(0.91, 1.10)) + (coarse - 0.58) * 0.57 + (detail - 0.45) * 0.27;
	float opacity = (1.0 - smoothstep(0.23, 0.97, shape)) * mix(0.41, 1.0, detail * 0.68 + grain * 0.32);
	float shadow = mix(0.63, 1.14, coarse) * mix(1.09, 0.73, UV.y);
	COLOR = vec4(tint.rgb * shadow, tint.a * opacity);
}
