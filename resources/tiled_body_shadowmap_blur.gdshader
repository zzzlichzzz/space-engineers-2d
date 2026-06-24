shader_type canvas_item;
render_mode blend_mul;

uniform float blur_size : hint_range(0.5, 8.0) = 2.0;   // подберите под размер тайла в пикселях
uniform float shadow_strength = 10.0;


void fragment() {
	vec2 texel = 1.0 / vec2(textureSize(TEXTURE, 0));   // TEXTURE = viewport texture из 1-го прохода

	vec4 sum = vec4(0.0);
	const int r = 2;   // 5×5 box blur
	for (int x = -r; x <= r; x++) {
		for (int y = -r; y <= r; y++) {
			vec2 offset = vec2(float(x), float(y)) * texel * blur_size;  // Изменено: приведение int к float для конструктора vec2
			sum += texture(TEXTURE, UV + offset);
		}
	}
	float blurred_shadow = sum.r / 25.0 * shadow_strength;                // grayscale

	vec3 lit_color = vec3(1.0);
	vec3 shadow_color = vec3(0.08, 0.10, 0.18); // значение Global.bg_dark_color
	vec3 final = mix(lit_color, shadow_color, blurred_shadow);

	COLOR = vec4(final, 1.0);
}