shader_type canvas_item;

uniform vec3 concrete_tone = vec3(1.0);
uniform vec3 lamp_tone = vec3(1.0, 0.79, 0.53);
uniform float light_level : hint_range(0.0, 1.0) = 1.0;
uniform float window_mask_strength : hint_range(0.0, 1.0) = 1.0;
uniform float repair_passes : hint_range(0.0, 3.0) = 0.0;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV);
	float luma = dot(paint.rgb, vec3(0.2126, 0.7152, 0.0722));
	// The original art has warm, near-white lamp pixels and neutral concrete.
	float window = smoothstep(0.55, 0.83, luma)
		* smoothstep(0.035, 0.14, paint.r - paint.b)
		* (1.0 - smoothstep(0.10, 0.23, paint.r - paint.g))
		* (1.0 - smoothstep(0.83, 0.93, UV.y))
		* window_mask_strength;
	vec3 concrete = paint.rgb * concrete_tone;
	if (repair_passes > 0.0) {
		vec2 panel = vec2(UV.x, UV.y - 0.23 * UV.x);
		float repaired = 0.0;
		for (int i = 0; i < 3; i++) {
			float row = float(i);
			vec2 local = abs(panel - vec2(0.48 + 0.035 * row, 0.51 + 0.07 * row));
			float plate = (1.0 - smoothstep(0.054, 0.061, local.x))
				* (1.0 - smoothstep(0.013, 0.017, local.y));
			repaired = max(repaired, plate * step(row + 1.0, repair_passes));
		}
		concrete = mix(concrete, vec3(luma) * vec3(1.13, 1.19, 1.21),
			repaired * smoothstep(0.15, 0.34, luma) * (1.0 - window) * 0.37);
	}
	vec3 unlit = vec3(luma * 0.36) * concrete_tone;
	vec3 lit = mix(paint.rgb, lamp_tone, 0.25);
	COLOR = vec4(mix(concrete, mix(unlit, lit, light_level), window), paint.a) * sprite_tint;
}
