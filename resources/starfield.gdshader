shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec2 offset = vec2(0.0);
uniform float mirroring_size = 3072.0;
uniform float grid_scale : hint_range(5.0, 200.0) = 30.0;
uniform float brightness_threshold : hint_range(0.5, 0.995) = 0.96;
uniform float star_scale : hint_range(5.0, 20.0) = 10.0;     // основной твик размера
uniform float twinkle_speed : hint_range(0.0, 30.0) = 8.0;
uniform sampler2D star_texture : filter_linear, repeat_disable;

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 rotate(vec2 v, float a) {
    float s = sin(a);
    float c = cos(a);
    
    // Вариант 1 — самый читаемый (два столбца)
    mat2 rot = mat2(
        vec2( c,  s),   // первый столбец
        vec2(-s,  c)    // второй столбец
    );
    return rot * v;
}

vec3 get_bg_star_color(float size) {
    if (size < 150000.0) {
        return mix(vec3(0.95, 0.45, 0.35), vec3(1.0, 0.6, 0.4), clamp((size - 100000.0)/50000.0, 0.0, 1.0));
    } else if (size < 225000.0) {
        return mix(vec3(1.0, 0.6, 0.4), vec3(1.0, 0.92, 0.65), clamp((size - 225000.0)/75000.0, 0.0, 1.0));
    } else if (size < 300000.0) {
        return mix(vec3(1.0, 0.92, 0.65), vec3(0.98, 0.98, 1.0), clamp((size - 300000.0)/75000.0, 0.0, 1.0));
    } else if (size < 400000.0) {
        return mix(vec3(0.98, 0.98, 1.0), vec3(0.82, 0.90, 1.0), clamp((size - 400000.0)/100000.0, 0.0, 1.0));
    } else {
        return mix(vec3(0.82, 0.90, 1.0), vec3(0.65, 0.80, 1.0), clamp((size - 500000.0)/100000.0, 0.0, 1.0));
    }
}

void fragment() {
    vec2 local_pos = UV * mirroring_size + offset;
    vec2 cell = floor(local_pos / grid_scale);
    vec2 fract_pos = fract(local_pos / grid_scale);

    float is_star = step(brightness_threshold, hash12(cell));
	COLOR = vec4(0.0);

    if (is_star > 0.0) {
        //float star_size = 100000.0 + hash12(cell + vec2(13.7)) * 400000.0;
        float star_size_raw = hash12(cell + vec2(13.7));           // 0..1
        float biased = pow(star_size_raw, 3.0);                    // сильно смещает к 0
        float star_size = 100000.0 + biased * 400000.0;
		
        vec3 star_col = get_bg_star_color(star_size);

        //уменьшаем видимый масштаб ярких звёзд
        float base_scale_rand = 0.005 + hash12(cell + vec2(7.3)) * 0.005;
        float scale_compression = 1.0;
        if (star_size > 300000.0) {
            scale_compression = 0.4 + 0.6 * (400000.0 - star_size) / 100000.0;
            scale_compression = clamp(scale_compression, 0.25, 1.0);
        }

        float effective_scale = base_scale_rand * (star_size / 200000.0);

        float half_size = star_scale * effective_scale;

        vec2 delta = fract_pos - 0.5;
        float rot = hash12(cell + vec2(31.4)) * 6.283185307;
        delta = rotate(delta, rot);

        if (abs(delta.x) <= half_size && abs(delta.y) <= half_size) {
            vec2 sample_uv = (delta / half_size) * 0.5 + 0.5;
            vec4 tex = texture(star_texture, sample_uv);

            //float twinkle = 0.75 + 0.25 * sin(TIME * twinkle_speed * (hash12(cell + vec2(99.0)) * 6.28 + 1.0));

            COLOR = vec4(tex.rgb * star_col, tex.a * is_star);
        }
    }
}