shader_type canvas_item;

uniform sampler2D band_textures[8];
uniform float hue; // REMOVED: speeds и time (статично, без движения)

vec3 hsv2rgb(vec3 c) {
    vec3 rgb = clamp(abs(mod(c.x * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
    rgb = rgb * rgb * (3.0 - 2.0 * rgb);
    return c.z * mix(vec3(1.0), rgb, c.y);
}

// NEW: добавлена функция rgb2hsv для извлечения HSV из базовой текстуры
vec3 rgb2hsv(vec3 c) {
    vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));

    float d = q.x - min(q.w, q.y);
    float e = 1.0e-10;
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
    vec4 base = texture(TEXTURE, UV);
    
    if (base.a == 0.0) {
        COLOR = vec4(0.0);
    } else {
        // CHANGED: теперь используем цвет базовой текстуры, конвертируем в HSV, применяем hue и фиксированную насыщенность, сохраняем value для видимости текстуры
        vec3 base_hsv = rgb2hsv(base.rgb);
        base_hsv.x = hue;
        base_hsv.y = 0.85;
        vec3 color = hsv2rgb(base_hsv);
        
        for (int i = 0; i < 8; i++) {
            vec4 band = texture(band_textures[i], UV);  // CHANGED: статичный UV без сдвига (полосы на фиксированных позициях)
            
            if (band.a > 0.0) {
                float value_mod = 1.0 - band.r * 0.25;
                vec3 darkened = color * value_mod;
                color = mix(color, darkened, band.a * 0.4);
            }
        }
        
        COLOR = vec4(color, base.a);
    }
}