shader_type canvas_item;

uniform float pulse_speed = 6.0;
uniform float min_alpha = 0.35;

void fragment() {
	float p = 0.5 + 0.5 * sin(TIME * pulse_speed);
	COLOR.a *= mix(min_alpha, 1.0, p);
}
