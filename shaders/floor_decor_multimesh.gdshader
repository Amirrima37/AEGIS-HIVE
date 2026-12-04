shader_type canvas_item;

// shaders/floor_decor_multimesh.gdshader
// Instanced MultiMesh shader for Stratum 0 (FloorDecor) atlas regions and deterministic wear.

varying vec4 v_custom;
varying vec4 v_tint;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	// Fragment COLOR already includes a sample at the unmodified UV.
	v_tint = COLOR;
}

void fragment() {
	vec2 atlas_uv = v_custom.xy + UV * v_custom.z;
	vec4 tex = texture(TEXTURE, atlas_uv);
	float wear = clamp(v_custom.w, 0.75, 1.15);
	COLOR = vec4(tex.rgb * wear, tex.a) * v_tint;
}
