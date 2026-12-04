shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D colony_frame : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec3 effect_strength = vec3(0.0);
uniform float effect_time = 0.0;
uniform vec2 world_origin = vec2(0.0);
uniform vec2 world_span_x = vec2(1.0, 0.0);
uniform vec2 world_span_y = vec2(0.0, 1.0);
uniform vec2 quake_origin = vec2(0.0);
uniform float quake_progress = 0.0;

float hash_cell(vec2 cell) {
	vec3 value = fract(vec3(cell.xyx) * 0.1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float noise_at(vec2 point) {
	vec2 cell = floor(point);
	vec2 edge = fract(point);
	edge = edge * edge * (3.0 - 2.0 * edge);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), edge.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), edge.x),
		edge.y
	);
}

float cloud_density(vec2 point) {
	mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	return noise_at(point) * 0.54
		+ noise_at(turn * point * 2.13 + 19.7) * 0.29
		+ noise_at(turn * point * 4.29 + 7.3) * 0.17;
}

float rain_field(vec2 point, vec2 density, float speed, float seed, float softness) {
	float wind = 0.25 + 0.09 * sin(effect_time * 1.8 + seed);
	vec2 field = vec2(point.x - point.y * wind, point.y) * density;
	field.y -= effect_time * speed;
	vec2 cell = floor(field);
	vec2 sample_in_cell = fract(field);
	float shape = hash_cell(cell + seed);
	float x = mix(0.08, 0.92, shape);
	float tip = mix(0.42, 0.94, hash_cell(cell * 1.71 + seed));
	float length = mix(0.10, 0.40, hash_cell(cell * 0.71 - seed));
	float width = mix(0.014, 0.035, shape);
	float profile = 1.0 - smoothstep(width * 0.25, width + softness, abs(sample_in_cell.x - x));
	float tail = smoothstep(tip - length, tip - length * 0.26, sample_in_cell.y);
	float head = 1.0 - smoothstep(tip - 0.018, tip, sample_in_cell.y);
	return profile * tail * head * smoothstep(0.22, 0.83, hash_cell(cell * 2.1 + 4.0));
}

void fragment() {
	vec2 world = world_origin + world_span_x * SCREEN_UV.x + world_span_y * SCREEN_UV.y;
	vec3 scene = texture(colony_frame, SCREEN_UV).rgb;
	vec3 image = scene;

	if (max(effect_strength.x, effect_strength.y) > 0.0) {
		vec2 wind = vec2(-effect_time * 0.28, effect_time * 0.095);
		float cloud = cloud_density(world * vec2(0.0024, 0.0040) + wind);
		float broad = smoothstep(0.25, 0.76, cloud);

		if (effect_strength.y > 0.0) {
			float ion = effect_strength.y;
			float luma = dot(image, vec3(0.2126, 0.7152, 0.0722));
			vec3 overcast = mix(vec3(luma), image, 0.69) * vec3(0.57, 0.65, 0.81);
			overcast = mix(overcast, vec3(0.25, 0.27, 0.33), broad * 0.19);
			// Leave room for the white flash reflected by structures beneath the discharge.
			float lit = smoothstep(0.59, 0.95, luma);
			image = mix(image, mix(overcast, image * vec3(0.91, 0.93, 1.0), lit * 0.85), ion);
		}

		if (effect_strength.x > 0.0) {
			float acid = effect_strength.x;
			float wash = smoothstep(0.27, 0.79, cloud);
			float luma = dot(image, vec3(0.2126, 0.7152, 0.0722));
			vec3 wet = mix(vec3(luma), image, 0.82) * vec3(0.58, 0.64, 0.58);
			wet += smoothstep(0.50, 0.89, luma) * vec3(0.18, 0.20, 0.15);
			vec3 vapor = mix(vec3(0.24, 0.28, 0.23), vec3(0.46, 0.48, 0.32), wash);
			wet = mix(wet, vapor, 0.09 + wash * 0.32);

			vec2 optical = vec2(UV.x * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, UV.y);
			float far_rain = rain_field(optical, vec2(59.0, 15.0), 22.0, 8.3, 0.033);
			float mid_rain = rain_field(optical, vec2(37.0, 10.0), 15.0, 19.7, 0.018);
			float near_rain = rain_field(optical, vec2(17.0, 6.0), 11.5, 33.5, 0.035);
			float curtain = mix(0.40, 1.14, wash);
			wet = mix(wet, vec3(0.61, 0.70, 0.53), min(0.56, (far_rain * 0.30 + mid_rain * 0.57) * curtain));
			wet = mix(wet, vec3(0.69, 0.74, 0.52), near_rain * 0.27);
			image = mix(image, wet, acid);
		}
	}

	if (effect_strength.z > 0.0) {
		vec2 delta = world - quake_origin;
		float distance_from_break = length(delta * vec2(1.0, 1.77));
		float rolling = cloud_density(world * vec2(0.005, 0.009) - vec2(quake_progress, 0.0));
		float edge = distance_from_break - (70.0 + quake_progress * 1620.0) + (rolling - 0.5) * 450.0;
		float front = smoothstep(-480.0, -64.0, edge) * (1.0 - smoothstep(32.0, 205.0, edge));
		float airborne = (1.0 - smoothstep(-110.0, 35.0, edge)) * 0.21;
		float opacity = (front * 0.66 + airborne) * smoothstep(0.17, 0.84, rolling) * effect_strength.z;
		vec3 rock_dust = mix(vec3(0.31, 0.28, 0.24), vec3(0.64, 0.58, 0.49), rolling);
		image = mix(image, rock_dust, opacity);
	}

	COLOR = vec4(image, 1.0);
}
