shader_type canvas_item;

// Blends the ground textures along noisy borders. UV covers the whole map.

uniform sampler2D weights : filter_linear, repeat_disable;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D desert : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D water : source_color, filter_linear_mipmap, repeat_enable;
uniform float map_size = 96.0;

void fragment() {
	vec2 tile = UV * map_size;
	float detail = texture(grass, tile * 0.31).g + texture(desert, tile * 0.83).g - 1.1;
	vec2 wobble = vec2(texture(grass, tile * 0.07).g, texture(grass, tile * 0.07 + 0.5).g) - 0.5;
	vec3 weight = texture(weights, (tile + wobble * 2.5) / map_size).rgb;
	vec3 land = mix(
		texture(grass, tile / 5.0).rgb,
		texture(desert, tile / 5.0).rgb,
		smoothstep(0.38, 0.62, weight.g / max(weight.r + weight.g, 0.001) + detail * 0.5)
	);
	land *= 0.9 + 0.2 * texture(desert, tile / 23.0).g;
	vec3 sea = texture(water, tile / 6.0 + vec2(TIME * 0.012, TIME * 0.008)).rgb;
	sea = mix(sea, texture(water, tile / 3.7 - vec2(TIME * 0.01, 0.0)).rgb, 0.5);
	float shore = weight.b + detail * 0.12;
	sea = mix(sea * 1.35 + vec3(0.05, 0.1, 0.06), sea, smoothstep(0.5, 0.95, shore));
	vec3 color = mix(land, texture(desert, tile / 5.0).rgb * 0.92, smoothstep(0.12, 0.4, shore));
	color = mix(color, vec3(0.8, 0.88, 0.86), smoothstep(0.44, 0.49, shore) * 0.7);
	color = mix(color, sea, smoothstep(0.49, 0.53, shore));
	// Vertex colours hold the light on slopes; 0.5 is flat ground.
	COLOR = vec4(color * (0.4 + 1.2 * COLOR.r), 1.0);
}
