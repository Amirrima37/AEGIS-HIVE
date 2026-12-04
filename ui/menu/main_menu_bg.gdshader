shader_type canvas_item;
render_mode unshaded;

float random_cell(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 structures(vec3 sky, vec2 p, float depth, vec3 steel) {
	vec2 cell_size = vec2(0.22, 0.19) / depth;
	vec2 q = vec2(p.x + depth * 0.16, p.y + depth * 0.24 - p.x * depth * 0.12);
	vec2 id = floor(q / cell_size);
	vec2 local = fract(q / cell_size);
	float stagger = random_cell(vec2(id.y, depth));
	local.x = fract(local.x + stagger);
	float thickness = 0.11 + stagger * 0.19;
	float deck = 1.0 - smoothstep(thickness, thickness + 0.009, local.y);
	float pier = (1.0 - smoothstep(0.16, 0.17, local.x)) * step(0.47, random_cell(id));
	float solid = max(deck, pier);
	float light_edge = 1.0 - smoothstep(0.009, 0.035, local.y);
	float slots = step(0.86, fract(local.x * 13.0)) * step(0.6, random_cell(id));
	vec3 face = steel * (0.74 + 0.23 * random_cell(id + 19.0));
	face += steel * light_edge * 0.42;
	face += vec3(0.50, 0.28, 0.07) * slots * light_edge * 0.16;
	return mix(sky, face, solid * smoothstep(0.25, 0.78, p.y + abs(p.x - 0.27) * 0.17));
}

void fragment() {
	vec2 uv = UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = vec2(uv.x * aspect, uv.y);
	vec2 core = (uv - vec2(0.73, 0.41)) * vec2(aspect, 1.15);
	float radius = length(core);
	float pulse = 0.95 + 0.05 * sin(TIME * 0.45);
	float halo = exp(-radius * 8.5) * pulse;
	float ring = exp(-abs(radius - 0.096) * 100.0);
	vec3 color = mix(vec3(0.045, 0.061, 0.077), vec3(0.12, 0.17, 0.19), uv.y);
	color += halo * vec3(0.47, 0.59, 0.57);
	color += ring * vec3(0.15, 0.22, 0.22);
	color += exp(-radius * 44.0) * vec3(0.82, 0.81, 0.65);
	color = structures(color, p, 0.77, vec3(0.13, 0.16, 0.18));
	color = structures(color, vec2(p.x, p.y - 0.17), 1.20, vec3(0.08, 0.10, 0.12));
	color = structures(color, vec2(p.x, p.y - 0.32), 1.7, vec3(0.047, 0.057, 0.073));
	float grain = random_cell(floor(FRAGCOORD.xy)) - 0.5;
	float line = step(0.94, fract(FRAGCOORD.y * 0.22));
	vec2 grid = fract((uv - 0.01) * vec2(24.0, 15.0));
	float grid_line = max(step(grid.x, 0.015), step(grid.y, 0.022));
	color += grain * 0.026 + grid_line * vec3(0.012, 0.022, 0.024);
	color *= (1.0 - 0.09 * line) * (0.39 + 0.61 * smoothstep(0.05, 0.7, uv.x));
	COLOR = vec4(color, 1.0);
}
