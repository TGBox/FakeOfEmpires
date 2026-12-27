shader_type canvas_item;

// Covers what the player has not discovered (black) or cannot see right now
// (dimmed). The texture holds 0, 1 or 2 out of 255 for every tile.

uniform sampler2D vision : filter_linear;
uniform float dimming = 0.42;

void fragment() {
	float known = texture(vision, UV).r * 255.0;
	float alpha = mix(1.0, dimming, smoothstep(0.25, 0.85, known));
	alpha = mix(alpha, 0.0, smoothstep(1.15, 1.8, known));
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
