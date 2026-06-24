shader_type canvas_item;

uniform sampler2D mask : source_color, filter_linear;

uniform vec2 num_tiles;                    // ← новое: ширина и высота в тайлах
uniform float max_occlusion_dist : hint_range(1.0, 50.0) = 8.0;   // сколько тайлов = полная тень
uniform float step_size_tiles : hint_range(0.05, 1.0) = 0.15;     // точность (меньше = точнее, но дороже)
uniform float shadow_strength = 2.5;

void fragment() {
    vec4 mask_color = texture(mask, UV);
    if (mask_color.r < 0.5) {
        COLOR = vec4(0.0);                  // пустая клетка — без тени
    } else
		{

	    // 16 направлений (omnidirectional AO)
	    vec2 dirs[16] = vec2[](
	        vec2(1.0, 0.0),
	        normalize(vec2(1.0, 0.4142)),
	        normalize(vec2(1.0, 1.0)),
	        normalize(vec2(0.4142, 1.0)),
	        vec2(0.0, 1.0),
	        normalize(vec2(-0.4142, 1.0)),
	        normalize(vec2(-1.0, 1.0)),
	        normalize(vec2(-1.0, 0.4142)),
	        vec2(-1.0, 0.0),
	        normalize(vec2(-1.0, -0.4142)),
	        normalize(vec2(-1.0, -1.0)),
	        normalize(vec2(-0.4142, -1.0)),
	        vec2(0.0, -1.0),
	        normalize(vec2(0.4142, -1.0)),
	        normalize(vec2(1.0, -1.0)),
	        normalize(vec2(1.0, -0.4142))
	    );

	    float min_dist_tiles = max_occlusion_dist;

for (int d = 0; d < 16; d++) {
    vec2 dir = normalize(dirs[d]);
    vec2 step_uv = dir * (step_size_tiles / num_tiles);   // num_tiles = vec2(width, height) в тайлах

    float dist = 0.0;                         // ← начинаем с первого шага
    vec2 pos = UV;                              // первый sample

    for (int i = 0; i < 180; i++) {
		dist += step_size_tiles;
		pos += step_uv;
		if (dist > max_occlusion_dist) break;

        if (pos.x < 0.0 || pos.x > 1.0 || pos.y < 0.0 || pos.y > 1.0) {
            min_dist_tiles = min(min_dist_tiles, dist);   // свет с края
            break;
        }

        if (texture(mask, pos).r < 0.5) {
            min_dist_tiles = min(min_dist_tiles, dist);
            break;
        }

    }
}


	    float occlusion = min_dist_tiles / max_occlusion_dist;      // 0 = на свету, 1 = глубоко внутри
	    float shadow    = clamp(occlusion, 0.0, 1.0) * shadow_strength;

	    COLOR = vec4(shadow, shadow, shadow, 1.0);
	}
}