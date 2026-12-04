shader_type canvas_item;

// shaders/aerial_catenary.gdshader
// GPU-based catenary aerial cable bundle mesh & wind sway shader for MultiMeshInstance2D.
// Encodes per-span geometry in INSTANCE_CUSTOM: (dx, dy, sag_px, width_px).

uniform float wind_speed : hint_range(0.1, 8.0) = 2.2;
uniform float wind_amplitude : hint_range(0.0, 15.0) = 3.5;

varying vec4 v_span;
varying vec4 v_color;

void vertex() {
	v_span = INSTANCE_CUSTOM;
	v_color = COLOR;

	float t = UV.x;
	vec2 delta = INSTANCE_CUSTOM.xy;
	float sag = INSTANCE_CUSTOM.z;
	float half_w = max(0.5, INSTANCE_CUSTOM.w * 0.5);

	// Fallback if used on a plain Line2D/Sprite instead of MultiMesh ribbon
	if (dot(delta, delta) < 0.001) {
		float span_factor = 4.0 * UV.x * (1.0 - UV.x);
		float wave = sin(TIME * wind_speed + VERTEX.x * 0.04 + VERTEX.y * 0.02);
		VERTEX.y += wave * wind_amplitude * span_factor;
	} else {
		vec2 center_pt = delta * (t - 0.5);
		float parabola = 4.0 * t * (1.0 - t);
		float wave = sin(TIME * wind_speed + (MODEL_MATRIX[3].x + center_pt.x) * 0.035 + (MODEL_MATRIX[3].y + center_pt.y) * 0.02);
		center_pt.y += sag * parabola + wave * wind_amplitude * parabola;

		vec2 tangent = vec2(delta.x, delta.y + 4.0 * sag * (1.0 - 2.0 * t));
		float tlen = max(0.001, length(tangent));
		vec2 normal = vec2(-tangent.y, tangent.x) / tlen;
		VERTEX = center_pt + normal * (VERTEX.y * half_w);
	}
}

void fragment() {
	vec3 base_col = v_color.rgb;
	// Soft cylindrical specular ridge & steel clamp bands along bundled span
	float profile = 1.0 - abs(UV.y * 2.0 - 1.0);
	float clamp_band = step(0.92, fract(UV.x * 5.0 + 0.04)) * step(0.06, UV.x) * step(UV.x, 0.94);
	vec3 shaded = base_col * (0.78 + 0.35 * profile);
	shaded = mix(shaded, vec3(0.45, 0.48, 0.52), clamp_band * 0.75);
	COLOR = vec4(shaded, v_color.a);
}
