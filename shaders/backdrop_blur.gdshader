shader_type canvas_item;

// Smooth screen-space Gaussian blur + dark monochrome dim for modal overlays.
// Uses a 5x5 weighted kernel so it looks smooth on GL Compatibility as well as Forward+.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur_radius : hint_range(0.0, 10.0) = 4.5;
uniform vec4 dim_color : source_color = vec4(0.03, 0.03, 0.035, 0.56);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * blur_radius;
	vec3 sum = vec3(0.0);
	float total = 0.0;

	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float w = exp(-float(x * x + y * y) / 4.5);
			vec2 uv = clamp(SCREEN_UV + vec2(float(x), float(y)) * px, vec2(0.0), vec2(1.0));
			sum += texture(screen_texture, uv).rgb * w;
			total += w;
		}
	}

	vec3 blurred = sum / total;
	vec3 final_col = mix(blurred, dim_color.rgb, dim_color.a);
	COLOR = vec4(final_col, 1.0);
}
