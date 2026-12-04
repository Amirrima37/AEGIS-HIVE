shader_type canvas_item;
render_mode unshaded;

#include "terrain_noise.gdshaderinc"

uniform float layer_elevation;
uniform vec2 terrain_offset;
uniform int biome_style = 0;
uniform vec3 dark_ground = vec3(0.38, 0.37, 0.35);
uniform vec3 light_ground = vec3(0.59, 0.54, 0.46);
varying vec4 tile_tint;
varying vec2 world_point;

void vertex() {
	tile_tint = COLOR;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 mask = texture(TEXTURE, UV);
	vec2 surface = world_point + terrain_offset;
	vec2 grit_space = vec2(surface.x + surface.y * 0.48, surface.y * 1.65);
	float broad = rock_noise(vec2(surface.x * 0.0028, surface.y * 0.0062));
	float drifts = rock_noise(vec2(surface.x * 0.008, surface.y * 0.020));
	float plate = rock_noise(grit_space * 0.028);
	float fine = rock_grain(grit_space * 0.18);
	float gravel = rock_grain(grit_space * 0.065);
	float dust = smoothstep(0.35, 0.70, broad * 0.65 + drifts * 0.35);
	if (biome_style == 2) {
		dust = smoothstep(0.53, 0.76, drifts * 0.75 + broad * 0.25);
	} else if (biome_style == 4) {
		dust = smoothstep(0.37, 0.56, rock_noise(vec2(surface.x * 0.004, surface.y * 0.014)));
	} else if (biome_style == 5) {
		float dunes = sin(surface.y * 0.026 + surface.x * 0.004 + broad * 5.0) * 0.5 + 0.5;
		dust = smoothstep(0.22, 0.82, dunes * 0.72 + drifts * 0.28);
	}
	vec3 stone = mix(dark_ground, light_ground, dust);
	float erosion = rock_noise(vec2(grit_space.x * 0.027, grit_space.y * 0.080));
	stone += (plate - 0.50) * 0.090 + fine * 0.076 + gravel * 0.052 + (erosion - 0.5) * 0.045;
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0) - abs(UV.y * 2.0 - 1.0);
	float exposure = smoothstep(0.01, 0.25, edge + (gravel + plate - 0.45) * 0.11);
	if (mask.b > 0.80 && mask.r > 0.80 && mask.g < 0.20) {
		float ripple = sin(surface.y * 0.078 + drifts * 8.0 + TIME * 0.7);
		stone = mix(vec3(0.15, 0.30, 0.33), vec3(0.34, 0.52, 0.52), drifts * 0.68 + ripple * 0.09);
	} else if (mask.b > 0.80 && mask.r < 0.20) {
		float seams = abs(sin(grit_space.x * 0.046 + grit_space.y * 0.031 + drifts * 4.0 + plate * 0.9));
		float vein = smoothstep(0.58, 0.92, seams) * (0.36 + 0.64 * erosion);
		vec3 oxide = mix(vec3(0.35, 0.24, 0.20), vec3(0.60, 0.39, 0.29), plate);
		stone = mix(stone, oxide, exposure * (0.22 + vein * 0.75));
		stone += smoothstep(0.79, 0.95, erosion) * vein * exposure * 0.12;
	} else if (mask.r > 0.80 && mask.g > 0.80 && mask.b < 0.20) {
		vec2 prisms = vec2(grit_space.x * 0.095 + grit_space.y * 0.056, grit_space.y * 0.105);
		vec2 fragment_id = floor(prisms);
		vec2 sliver = fract(prisms) - vec2(0.27 + rock_hash(fragment_id) * 0.46, 0.50);
		float facet = rock_hash(fragment_id + vec2(37.0, 9.0));
		float shape = 1.0 - abs(sliver.x) * (3.4 + facet * 2.0) - abs(sliver.y) * 3.2;
		float flakes = step(0.47, facet) * smoothstep(-0.15, 0.12, shape);
		float seam = smoothstep(0.48, 0.70, rock_noise(prisms * vec2(0.23, 0.60)));
		stone = mix(stone, vec3(0.35, 0.32, 0.41), exposure * (0.23 + seam * 0.53));
		float face = smoothstep(-0.065, 0.09, sliver.x + sliver.y * 0.34);
		stone += vec3(0.19, 0.18, 0.25) * flakes * (0.32 + face * 0.68) * seam * exposure;
	} else if (mask.g > 0.80 && mask.r < 0.20) {
		stone = mix(stone, vec3(0.23, 0.25, 0.27), 0.58);
	} else if (!(mask.r > 0.80 && mask.g < 0.20 && mask.b < 0.20)) {
		stone = mask.rgb + fine * 0.04;
	}
	float depth = clamp(-layer_elevation * 0.13, 0.0, 0.31);
	vec3 haze = vec3(0.33, 0.38, 0.39);
	float drifting_dust = smoothstep(0.40, 0.76, rock_noise(surface * 0.004 + vec2(TIME * 0.035, 0.0)));
	float air = depth * (0.53 + drifting_dust * 0.62);
	if (biome_style == 6) {
		haze = vec3(0.52, 0.48, 0.41);
		air = min(0.32, air + drifting_dust * 0.16);
	}
	COLOR = vec4(mix(stone * (1.0 - depth * 0.65), haze, air), mask.a) * tile_tint;
}
