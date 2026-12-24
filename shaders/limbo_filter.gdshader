shader_type canvas_item;

// Unified Limbo-style color filter applied over the entire game world (below HUD).
// Tweak these values in the Inspector on Main/LimboFilter/FilterRect.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float saturation : hint_range(0.0, 1.0) = 0.14;
uniform float contrast : hint_range(0.5, 2.0) = 1.18;
uniform float brightness : hint_range(-0.5, 0.5) = -0.02;
uniform vec4 tint : source_color = vec4(0.84, 0.89, 0.94, 1.0);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.58;
uniform float vignette_softness : hint_range(0.1, 1.5) = 0.72;

void fragment() {
	vec4 col = texture(screen_texture, SCREEN_UV);

	// Desaturate toward luminance for a cold monochrome Limbo mood.
	float luma = dot(col.rgb, vec3(0.299, 0.587, 0.114));
	vec3 graded = mix(vec3(luma), col.rgb, saturation);

	// Contrast and brightness adjustment.
	graded = (graded - 0.5) * contrast + 0.5 + brightness;
	graded *= tint.rgb;

	// Soft radial vignette to frame the cave silhouette.
	vec2 centered = SCREEN_UV - vec2(0.5);
	float dist = length(centered * vec2(1.18, 1.0));
	float vignette = smoothstep(vignette_softness, 0.16, dist);
	graded *= mix(1.0 - vignette_strength, 1.0, vignette);

	COLOR = vec4(clamp(graded, 0.0, 1.0), 1.0);
}
