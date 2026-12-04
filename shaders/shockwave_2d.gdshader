// MIT License
// Based on GDQuest/godot-shaders (shockwave.gdshader)
// Copyright (c) 2020-present GDQuest
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, subject to the MIT License terms.

shader_type canvas_item;
render_mode blend_mix;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float ring_width : hint_range(0.02, 0.35) = 0.14;
uniform float displacement_amount : hint_range(0.0, 0.08) = 0.025;
uniform vec4 ring_color : source_color = vec4(0.42, 0.88, 1.0, 0.85);
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 2.0;
	if (dist > 1.0) {
		discard;
	}

	// Expanding torus wave mask
	float radius = clamp(progress, 0.001, 1.0);
	float edge_inner = smoothstep(radius - ring_width, radius, dist);
	float edge_outer = 1.0 - smoothstep(radius, radius + ring_width * 0.55, dist);
	float mask = edge_inner * edge_outer;

	// Displace screen UVs radially along the shockwave ring
	vec2 dir = dist > 0.0001 ? normalize(centered) : vec2(0.0);
	vec2 displacement_uv = SCREEN_UV - dir * mask * displacement_amount * fade_alpha;
	vec4 bg = texture(screen_texture, displacement_uv);

	float ring_alpha = clamp(mask * fade_alpha, 0.0, 1.0);
	vec3 final_rgb = mix(bg.rgb, ring_color.rgb, ring_alpha * ring_color.a);
	COLOR = vec4(final_rgb, ring_alpha);
}
