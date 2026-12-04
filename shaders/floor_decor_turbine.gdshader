shader_type canvas_item;

// shaders/floor_decor_turbine.gdshader
// Instanced MultiMesh GPU animation shader for recessed 3D turbine fan pits (8-frame strip).

varying vec4 v_custom;
varying vec4 v_tint;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	// Fragment COLOR already includes a sample at the unmodified UV.
	v_tint = COLOR;
}

void fragment() {
	float speed = max(0.2, v_custom.r);
	float phase = v_custom.g;
	float wear = clamp(v_custom.b, 0.75, 1.15);
	float frame = floor(fract(TIME * speed + phase) * 8.0);
	vec2 strip_uv = vec2((frame + UV.x) / 8.0, UV.y);
	vec4 tex = texture(TEXTURE, strip_uv);
	COLOR = vec4(tex.rgb * wear, tex.a) * v_tint;
}
