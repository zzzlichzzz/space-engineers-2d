shader_type canvas_item;

uniform float signed_angle;

void fragment() {
    vec2 uv = UV - vec2(0.5);
    float r2 = dot(uv, uv);
	
	float inner_radius_sq = 0.24;
	float outer_radius_sq = 0.25;
	float mask = 1.0 - smoothstep(inner_radius_sq, outer_radius_sq, r2);
	
	
    if (r2 > outer_radius_sq) {
        COLOR = vec4(0.0, 0.0, 0.0, 0.0);
      } 
	else {
    float z = sqrt(0.25 - r2);
    vec3 normal = normalize(vec3(uv.x, uv.y, z));
    vec3 light_dir = normalize(vec3(sin(signed_angle), 0.0, cos(signed_angle)));
    float ndotl = max(0.0, dot(normal, light_dir));
    float shadow_intensity = 1.0 - ndotl;  // Интенсивность тени: 1 в тени, 0 на свету
   COLOR = vec4(0.0, 0.0, 0.0, shadow_intensity * 0.95 * mask);  // Чёрный цвет с альфой для полупрозрачной тени (0.7 - сила тени, подкорректируйте)
	}
}