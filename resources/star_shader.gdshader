shader_type canvas_item;
render_mode blend_add; // Аддитивный блендинг для свечения

uniform float heat_intensity : hint_range(0.0, 1.0) = 0.5;
uniform float overclock_boost : hint_range(0.0, 1.0) = 0.0;
uniform float glow_strength : hint_range(0.5, 3.0) = 1.5;

uniform float inner_radius : hint_range(0.05, 0.6) = 0.25;
uniform float max_width : hint_range(0.05, 0.6) = 0.28;

uniform float flame_speed : hint_range(0.5, 6.0) = 2.0;
uniform float pulse_speed : hint_range(1.0, 10.0) = 5.0;
uniform float pulse_amount : hint_range(0.0, 0.2) = 0.07;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.4;

// Цвета теперь будут прилетать из GDScript!
uniform vec4 color_core : source_color = vec4(1.0, 0.95, 0.5, 1.0);
uniform vec4 color_mid  : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform vec4 color_tip  : source_color = vec4(0.7, 0.1, 0.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.71, 9.21);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	COLOR = vec4(0.0);

	if (heat_intensity >= 0.001) {
		vec2 uv = (UV - 0.5) * 2.0;
		float dist = length(uv);
		float angle = atan(uv.y, uv.x);
		float t = TIME;

		float ca = cos(angle);
		float sa = sin(angle);

		// Тот самый красивый шум, я его не трогал
		float n1 = fbm(vec2(
			ca * 3.0 + sa * 2.0 + sin(t * 0.3) * 0.5,
			sa * 3.0 - ca * 2.0 + dist * 5.0 - t * flame_speed
		));
		float n2 = fbm(vec2(
			ca * 5.0 - sa * 3.0 + 47.0,
			sa * 5.0 + ca * 3.0 + dist * 3.5 - t * flame_speed * 1.35 + 31.0
		));
		float flame = mix(n1, n2, 0.35);

		float pulse = 1.0 + pulse_amount * sin(t * pulse_speed);

		float width = max_width * heat_intensity;
		// Убрали переменную 'up', теперь радиус идеально ровный по кругу
		float outer_r = inner_radius + width * pulse;
		outer_r += flame * width * 0.55;

		float inner_mask = smoothstep(inner_radius - 0.04, inner_radius + 0.03, dist);
		float outer_mask = 1.0 - smoothstep(outer_r * 0.7, outer_r, dist);
		float aura = clamp(inner_mask * outer_mask, 0.0, 1.0);

		float edge_dist = (dist - inner_radius) * 18.0;
		float edge_glow = exp(-(edge_dist * edge_dist)) * heat_intensity;

		float ct = clamp(
			(dist - inner_radius) / max(outer_r - inner_radius, 0.001),
			0.0, 1.0
		);
		
		vec3 col_a = mix(color_core.rgb, color_mid.rgb, clamp(ct / 0.35, 0.0, 1.0));
		vec3 col_b = mix(color_mid.rgb, color_tip.rgb, clamp((ct - 0.35) / 0.65, 0.0, 1.0));
		vec3 col = mix(col_a, col_b, step(0.35, ct));

		col = mix(col, col * vec3(1.0, 0.4, 0.2), heat_intensity * 0.3);
		col *= 0.75 + 0.5 * flame;
		col += color_core.rgb * edge_glow * 0.7;

		float warmth = sin(t * 1.7 + angle * 3.0) * 0.12 + 0.88;
		col.g *= warmth;

		col = mix(col, col + vec3(0.35, 0.28, 0.18), overclock_boost);

		float alpha = (aura + edge_glow * 0.5) * heat_intensity;
		alpha *= (1.0 - flicker_amount + flicker_amount * flame);
		alpha *= glow_strength;
		alpha *= 1.0 + overclock_boost * 0.5;
		alpha = clamp(alpha, 0.0, 1.0);

		// Убрали прибавление искр к итоговому цвету
		COLOR = vec4(col, alpha);
	}
}