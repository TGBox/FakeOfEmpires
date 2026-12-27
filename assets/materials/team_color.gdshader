shader_type canvas_item;

// The sprites are drawn for the blue player. This turns every clearly blue
// pixel into the colour of another player.

uniform vec3 team_color : source_color = vec3(0.8, 0.12, 0.1);

void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	float other = max(pixel.r, pixel.g);
	float blueness = smoothstep(0.12, 0.3, (pixel.b - other) / max(pixel.b, 0.01));
	COLOR.rgb = mix(COLOR.rgb, team_color * pixel.b * 1.15 + vec3(pixel.r * 0.6), blueness);
}
