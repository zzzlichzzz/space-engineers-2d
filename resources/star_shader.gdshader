shader_type canvas_item;

uniform float glow_intensity : hint_range(0.0, 2.0) = 1.0;
uniform float noise_scale : hint_range(1.0, 20.0) = 5.0;
uniform float time_scale : hint_range(0.0, 1.0) = 0.2;
uniform float prominence_strength : hint_range(0.0, 1.0) = 0.5;
uniform float polar_strength : hint_range(0.0, 1.0) = 0.4;
uniform float time;
uniform vec3 glow_color = vec3(1.0);


const float FBM_NORM = 0.875; // 0.5 + 0.25 + 0.125
const float BASE_RADIUS = 0.45; // Меньше 0.707, чтобы на краю UV glow падал до 0 без искажения
const float PROM_START = 0.4; // Начало зоны искажения (аналогично 0.6, но пропорционально уменьшено)
const float PROM_END = 0.707; // Конец зоны (аналогично 0.85, уменьшено до области внутри UV)


// функция шума для снижения артефактов (value noise с fbm для размытия сетки)
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i + vec2(0.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// функция fbm (fractional brownian motion) с 3 октавами для сглаживания артефактов сетки
float fbm(vec2 p) {
	float res = 0.0;
	float amp = 0.5;
	float freq = 1.0;
	for (int i = 0; i < 3; i++) {
		res += amp * noise(p * freq);
		amp *= 0.5;
		freq *= 2.0;
	}
	return res / FBM_NORM;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 center = vec2(0.5);
	vec2 dir = UV - center;
	float theta = atan(dir.y, dir.x);
	float polar_warp_n = fbm(vec2(theta * 8.0, time * time_scale * 0.3)); // Нормализован, *5 для больше вариаций по углу
	float warp_n = fbm(UV * noise_scale * 0.6 + vec2(0.0, time * time_scale * 0.6)) * 1.2; // Нормализован аналогично
	float dist = distance(UV, center);
	dist -= (warp_n + polar_warp_n * polar_strength) * prominence_strength * 3.0 * smoothstep(PROM_START, PROM_END, dist); // Эффект сильнее на краю (0.6-0.85 радиуса)
	dist = max(dist, 0.0); // Не даём отрицательному
	
	float radial_glow = (1.0 - smoothstep(0.0, BASE_RADIUS, dist)) * glow_intensity;
	// использование fbm вместо простого noise для снижения видимых квадратов; нормализация к диапазону 0-1, затем *0.25
	float n = fbm(UV * noise_scale + vec2(time * time_scale, 0.0)) / 1.75 * 0.8 * (1.0 + prominence_strength * 1.5); // /1.75 ≈ сумма амплитуд (0.5+0.25+0.125=0.875, но для нормализации к 0-1)
	
	float glow = radial_glow + n;
	float toned_glow = glow / (1.0 + glow);
	COLOR = vec4(glow_color * toned_glow, base.a);
}