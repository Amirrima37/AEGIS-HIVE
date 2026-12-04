// MIT License
// Adapted for 2D isometric canvas_item from GDQuest/godot-shaders (force_field.gdshader)
// Copyright (c) 2020-present GDQuest
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, subject to the MIT License terms.

shader_type canvas_item;
render_mode blend_mix;

uniform vec4 shield_color : source_color = vec4(0.20, 0.78, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.65, 0.94, 1.0, 1.0);
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.2;
uniform float edge_intensity : hint_range(0.0, 2.5) = 1.25;
uniform float center_intensity : hint_range(0.0, 1.0) = 0.14;
uniform float pattern_scale : hint_range(2.0, 40.0) = 14.0;
uniform float pattern_scroll_speed = 0.15;
uniform float scanline_frequency = 0.65;
uniform float scanline_width : hint_range(0.01, 0.4) = 0.08;
uniform float scanline_intensity : hint_range(0.0, 1.5) = 0.45;
uniform float pulse_speed = 2.4;
uniform float flash_intensity : hint_range(0.0, 1.0) = 0.0;

float hex_grid_edge(vec2 p) {
	vec2 q = vec2(p.x * 1.1547005, p.y + p.x * 0.5773503);
	vec2 pi = floor(q);
	vec2 pf = fract(q);
	float v = mod(pi.x + pi.y, 3.0);
	float ca = step(1.0, v);
	float cb = step(2.0, v);
	vec2 ma = step(pf.xy, pf.yx);
	float e = dot(ma, 1.0 - pf.yx + ca * (pf.x + pf.y - 1.0) + cb * (pf.yx - 2.0 * pf.xy));
	return smoothstep(0.0, 0.12, e);
}

void fragment() {
	vec2 centered = UV * 2.0 - vec2(1.0);
	float dist = length(centered);
	if (dist > 1.0) {
		discard;
	}

	// 2D radial Fresnel rim matching GDQuest force_field energy shell
	float rim = pow(clamp(dist, 0.0, 1.0), fresnel_power) * edge_intensity;
	float outer_border = smoothstep(0.93, 0.985, dist) * (1.0 - smoothstep(0.985, 1.0, dist));

	// Scrolling hex energy pattern
	vec2 hex_uv = centered * pattern_scale + vec2(0.0, -TIME * pattern_scroll_speed);
	float hex_lines = 1.0 - hex_grid_edge(hex_uv);

	// Sweeping vertical scanline
	float uv_offset = mod(-TIME * scanline_frequency, 2.0) - 1.0;
	float scanline = smoothstep(0.5 - scanline_width, 0.5, UV.y + uv_offset)
		* (1.0 - smoothstep(0.5, 0.5 + scanline_width, UV.y + uv_offset));

	float pulse = 0.90 + 0.10 * sin(TIME * pulse_speed);
	float energy = (center_intensity + rim + outer_border * 0.95 + hex_lines * 0.22 + scanline * scanline_intensity) * pulse;
	energy = clamp(energy + flash_intensity * 0.65, 0.0, 1.0);

	vec3 col = mix(shield_color.rgb, rim_color.rgb, clamp(rim * 0.6 + outer_border + flash_intensity * 0.7, 0.0, 1.0));
	COLOR = vec4(col, energy * shield_color.a * COLOR.a);
}
