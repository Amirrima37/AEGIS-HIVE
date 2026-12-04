shader_type canvas_item;
render_mode unshaded;

#include "terrain_noise.gdshaderinc"

uniform float stratum_offset;
uniform vec3 rock_tint = vec3(1.0);
varying vec4 face_light;
varying vec2 world_point;

void vertex() {
	face_light = COLOR;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float lateral = UV.x + stratum_offset;
	float bed = UV.y + (rock_noise(vec2(lateral * 0.007, 3.0)) - 0.5) * 13.0;
	float dark_shale = smoothstep(0.40, 0.68, rock_noise(vec2(lateral * 0.014, bed * 0.067)));
	vec3 stone = mix(vec3(0.37, 0.32, 0.28), vec3(0.29, 0.30, 0.30), dark_shale);
	float chalk = smoothstep(0.64, 0.80, sin(bed * 0.050 + 3.25));
	float iron = smoothstep(0.35, 0.67, sin(bed * 0.037 - 1.1));
	stone = mix(stone, vec3(0.54, 0.37, 0.29), iron * 0.74);
	stone = mix(stone, vec3(0.62, 0.58, 0.50), chalk * 0.84);
	float lamina = abs(sin(bed * 0.27 + rock_noise(vec2(lateral * 0.036, bed * 0.073)) * 1.4));
	float cracks = smoothstep(0.65, 0.85, rock_noise(vec2(world_point.x * 0.047, world_point.y * 0.008)));
	stone *= 0.79 + lamina * 0.21 - cracks * 0.14;
	stone += rock_grain(vec2(lateral * 0.26, bed * 0.43)) * 0.10;
	vec3 lit = stone * face_light.rgb * rock_tint;
	float depth_haze = smoothstep(90.0, 235.0, UV.y) * 0.27;
	COLOR = vec4(mix(lit, vec3(0.28, 0.31, 0.32), depth_haze), face_light.a);
}
