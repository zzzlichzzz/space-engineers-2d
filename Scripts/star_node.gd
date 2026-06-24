### скрипт star_node.gd ###

extends Node2D
var star_type: String = "yellow"
var size: float = 1000.0  # Диаметр из Global


@onready var sprite: Sprite2D = $Sprite2D
@onready var player = Global.get_player()

@onready var glow_light = sprite.get_node("GlowLight")


var backup : Sprite2D
var corona : Sprite2D
var core_glow : Sprite2D

var base_scale: Vector2
var log_timer: Timer

var bodies_in_grav: Array = []


var mass: float = 1.0  # масса звезды в единицах Солнца
var orbital_radius: float = 0.0
var orbital_period: float = 0.0
var initial_angle: float = 0.0
var orbital_angle: float = 0.0
var parent_star: Node2D = null  # ссылка на центр орбиты (для binary - primary star)




func _ready():
	base_scale = Vector2(size / sprite.texture.get_width(), size / sprite.texture.get_height())
	sprite.scale = base_scale
	self.scale = Vector2(1, 1)
	
	orbital_angle = initial_angle  # инициализация угла
	if parent_star:
		global_position = parent_star.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius  # CHANGED: начальная позиция на орбите
	else:
		global_position = Vector2(0, 0)

	sprite.texture = preload("res://Textures/Space_bodies/star_mainbody.png")
	var base_color = get_star_color(size)
	sprite.modulate = base_color
	print("StarNode: size = ", size, " → modulate = ", sprite.modulate)

	




	glow_light.texture = preload("res://Textures/Space_bodies/star_glow.png") # Текстура градиента
	glow_light.energy = 2 + (size / 250_000.0) * 0.5
	glow_light.shadow_enabled = true
	var warmer_color = make_warmer_color(base_color, 0.25)
	glow_light.color = warmer_color
	glow_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	glow_light.shadow_filter_smooth = 2.0
	
	glow_light.scale = Vector2(1.5, 1.5)
	glow_light.texture_scale = 1.5
	glow_light.range_layer_min = -200
	glow_light.range_layer_max = 200
	
	
	
	
	
	# Corona (отдельный спрайт для шейдера)
	corona = Sprite2D.new()
	corona.name = "Corona"
	corona.texture = preload("res://Textures/Space_bodies/star_glow_corona.png")
	
	# УВЕЛИЧИВАЕМ холст спрайта в 2.5 раза, чтобы пламени было где рисоваться
	corona.scale = Vector2(2.5, 2.5) 
	
	var corona_mat = ShaderMaterial.new()
	corona_mat.shader = preload("res://resources/star_shader.gdshader") # Проверь путь!
	
	var core_color = make_cooler_color(base_color, 0.4) 
	var tip_color = make_warmer_color(base_color, 0.5)  
	
	corona_mat.set_shader_parameter("color_core", core_color)
	corona_mat.set_shader_parameter("color_mid", base_color)
	corona_mat.set_shader_parameter("color_tip", tip_color)
	
	# Т.к. мы увеличили scale спрайта, радиус звезды внутри шейдера должен стать меньше (0.2 вместо 0.25)
	corona_mat.set_shader_parameter("inner_radius", 0.20) 
	corona_mat.set_shader_parameter("max_width", 0.3)
	
	corona.material = corona_mat
	sprite.add_child(corona)

	
	
	backup = Sprite2D.new()
	backup.name = "Backup_star"
	backup.texture = preload("res://Textures/bg_star.png")
	backup.modulate = base_color
	add_child(backup)
	
	
	
	
# добавление центрального свечения (CoreGlow) поверх основного тела
	core_glow = Sprite2D.new()
	core_glow.name = "CoreGlow"
	core_glow.texture = preload("res://Textures/Space_bodies/star_glow.png")  # Та же текстура, что у glow_light
	core_glow.scale = Vector2(0.6, 0.6)  # Масштаб меньше, чтобы уместиться в центре и оставить края основного цвета
	core_glow.modulate = make_cooler_color(base_color, 0.5)  # Холоднее цвет, с alpha=0.7 в функции для прозрачности

	# настройка blending для аддитивного свечения
	var core_mat = CanvasItemMaterial.new()
	core_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	core_glow.material = core_mat

	sprite.add_child(core_glow)

	add_to_group("celestial_bodies")

	var gravity_well = Area2D.new()  # Новая зона гравитации для звезды
	var gravity_well_collision = CollisionShape2D.new()  # Коллайдер для зоны
	gravity_well_collision.shape = CircleShape2D.new()  # Круглый шейп
	gravity_well_collision.shape.radius = size / 2
	gravity_well.connect("body_entered", Callable(self, "_on_body_entered_grav"))  # Сигнал входа в зону
	gravity_well.connect("body_exited", Callable(self, "_on_body_exited_grav"))  # Сигнал выхода из зоны
	
	gravity_well.add_child(gravity_well_collision)  # Добавление коллайдера в зону
	add_child(gravity_well)  # Добавление зоны в ноду звезды







	log_timer = Timer.new()
	add_child(log_timer)
	log_timer.timeout.connect(log_positions)
	log_timer.wait_time = 10.0
	log_timer.autostart = true
	print("StarNode: _ready called. Timer created and started.")
	log_timer.one_shot = false
	log_timer.start()
	print("StarNode: Spawn size: ", size, ", Texture size: ", sprite.texture.get_size(), ", Base scale: ", base_scale)
	if Engine.get_frames_drawn() % 600 == 0:  # Лог раз в 10 сек (при 60 FPS)
		log_positions()




func log_positions():
	#if player:
		#var viewport = get_viewport()
		#var camera = viewport.get_camera_2d()
		#var zoom_factor = Vector2(1, 1)
		#if camera:
			#zoom_factor = camera.zoom
		#print("Log: Player pos: ", player.global_position)
		#print("Log: Camera pos: ", camera.global_position if camera else "No camera")
		#print("Log: Camera zoom: ", zoom_factor)
		#print("Log: Star pos: ", global_position)
		#print("Log: Sprite global pos: ", sprite.global_position)
		#print("Log: Sprite scale: ", sprite.scale)
		#
		#var camera_center = camera.global_position if camera else player.global_position
		#var distance = global_position.distance_to(camera_center)
		#print("Log: Distance: ", distance)
		#var direction = (global_position - camera_center).normalized()
		#print("Log: Direction: ", direction)
		#var viewport_size = viewport.get_visible_rect().size
		#var effective_size = viewport_size / zoom_factor
		#var half_size = effective_size / 2
		#var screen_dist = INF
		#if abs(direction.x) > 0.0001:
			#var tx = half_size.x / abs(direction.x)
			#screen_dist = min(screen_dist, tx)
		#if abs(direction.y) > 0.0001:
			#var ty = half_size.y / abs(direction.y)
			#screen_dist = min(screen_dist, ty)
		#if screen_dist == INF:
			#screen_dist = min(half_size.x, half_size.y)
		#print("Log: Screen Dist: ", screen_dist)
		#var max_dist = Global.region_size / 2
		#print("Log: Max Dist (half region): ", max_dist)
		#var dist_norm = clamp(distance / max_dist, 0, 1)
		#print("Log: Dist Norm: ", dist_norm)
		#var scale_factor = 1 / (1 + 0.01 * distance)
		#print("Log: Scale Factor: ", scale_factor)
		#var apparent_distance = dist_norm * screen_dist
		#var apparent_pos = camera_center + direction * apparent_distance
		#print("Log: Apparent Pos: ", apparent_pos)
		#print("Log: Apparent Distance: ", apparent_distance)
		#print("Log: Expected Sprite Local Pos: ", apparent_pos - global_position)
		#print("Log: Effective Sprite Size: ", sprite.scale * sprite.texture.get_size())
	#else:
		#print("StarNode: log_positions: Player is null.")
	pass





func get_star_type(s: float) -> String:
	if s < 150_000: return "red"
	elif s < 225_000: return "orange"
	elif s < 300_000: return "yellow"
	elif s < 400_000: return "white"
	else: return "blue"







func get_star_color(star_size: float) -> Color:
	if star_size < 150_000:
		return Color(1.12, 0.12, 0.19, 1.0).lerp(Color(1.0, 0.45, 0.1, 1.0), clamp((star_size - 100_000) / 50_000.0, 0.0, 1.0))
		
	elif star_size < 225_000:
		return Color(1.0, 0.45, 0.1, 1.0).lerp(Color(1.0, 0.84, 0.20, 1.0), clamp((star_size - 150_000) / 75_000.0, 0.0, 1.0))
		
	elif star_size < 300_000:
		return Color(1.0, 0.84, 0.20, 1.0).lerp(Color(0.98, 0.98, 1.0), clamp((star_size - 225_000) / 75_000.0, 0.0, 1.0))
		
	elif star_size < 400_000:
		return Color(0.98, 0.98, 1.0).lerp(Color(0.5, 0.85, 1.0, 1.0), clamp((star_size - 300_000) / 100_000.0, 0.0, 1.0))
	else: #blue
		return Color(0.5, 0.85, 1.0, 1.0).lerp(Color(0.0, 0.74, 0.98, 1.0), clamp((star_size - 400_000) / 100_000.0, 0.0, 1.0))







func make_warmer_color(col: Color, strength: float = 0.15) -> Color:  # Изменено: весь body функции заменён на версию из star_node.gd
	var warmth_factor = 1.0 - strength  # Фактор <1 для сдвига в тёплую сторону
	var min_size = 100_000.0  # Минимальный размер для обработки (как в lerp red)
	var effective_size = size * warmth_factor  # NEW: использование size (требует доступа к size, предположим доступен в контексте)
	
	# Изменение: обработка ниже минимума — экстраполируем в deep red
	if effective_size < min_size:
		var deep_red = Color(0.8, 0.1, 0.1, 1.0)  # Более тёмный/глубокий красный для экстра-тёплого
		var norm = clamp((min_size - effective_size) / min_size, 0.0, 1.0)  # Нормализация для lerp
		return get_star_color(min_size).lerp(deep_red, norm)  # От базового red к deep red
	
	# Основная логика: получаем "тёплый" цвет через get_star_color с effective_size
	var warmer_col = get_star_color(effective_size)
	
	# Сохраняем снижение насыщенности для мягкости (как раньше)
	var h = warmer_col.h
	var s = clamp(warmer_col.s * (1.0 - strength * 0.3), 0.4, 1.0)
	var v = warmer_col.v
	
	return Color.from_hsv(h, s, v, col.a)  # col.a для сохранения альфы, хотя обычно 1.0











# функция для "холодного" цвета (выше температура → сдвиг к blue/white)
func make_cooler_color(col: Color, strength: float = 0.15) -> Color:  # Изменено: весь body функции заменён на версию из star_node.gd
	var cool_factor = 1.0 + strength  # Фактор >1 для сдвига в холодную сторону
	var max_size = 500_000.0  # Максимальный размер для обработки (как в lerp blue)
	var effective_size = size * cool_factor  # NEW: использование size (требует доступа к size, предположим доступен в контексте)
	
	# обработка выше максимума — экстраполируем в deep blue
	if effective_size > max_size:
		var deep_blue = Color(0.1, 0.5, 1.0, 1.0)  # Более глубокий синий для extra-hot
		var norm = clamp((effective_size - max_size) / max_size, 0.0, 1.0)  # Нормализация для lerp
		return get_star_color(max_size).lerp(deep_blue, norm)  # От базового blue к deep blue
	
	# Основная логика: получаем "холодный" цвет через get_star_color с effective_size
	var cooler_col = get_star_color(effective_size)
	
	# Снижение насыщенности для мягкости (как в warmer)
	var h = cooler_col.h
	var s = clamp(cooler_col.s * (1.0 - strength * 0.3), 0.4, 1.0)
	var v = cooler_col.v
	
	return Color.from_hsv(h, s, v, col.a * 1)  # Alpha=0.7 для полупрозрачности свечения










func _physics_process(delta):
	#
	
	
	if parent_star:
		orbital_angle += (2 * PI / orbital_period) * delta  # CHANGED: обновление угла для орбитального движения
		global_position = parent_star.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius
	
	
	if core_glow and glow_light and corona and backup:
		core_glow.z_index = z_index + 1  # Поверх основного тела
		glow_light.z_index = z_index -2
		corona.z_index = z_index -1
		backup.z_index = z_index -10
	
	
	if player:
		var viewport = get_viewport()
		var camera = viewport.get_camera_2d()
		var camera_center = camera.global_position if camera else player.global_position
		
		var distance = global_position.distance_to(camera_center)
		var viewport_size = viewport.get_visible_rect().size
		var zoom_factor = Vector2(1, 1)
		if camera:
			zoom_factor = camera.zoom
		var effective_size = viewport_size / zoom_factor
		var half_size = effective_size / 2 # половина видимой зоны экрана
		
		
		# Видимость всегда true для звёзд
		sprite.visible = true  # Для звёзд видимы с края региона
		
		var max_dist = Global.region_size / 4 # максимальная дистанция до звезды, если больше - уходит за край экрана
						# /4 потому что Global.region_size это полный размер региона, т.е. /2 это расстояние от центра до границы, и еще раз /2 для расстояния в половину дистанции от центра до границы 
		
		if distance > 0:
			var direction = (global_position - camera_center).normalized()
			#var abs_dir_x = abs(direction.x)
			#var abs_dir_y = abs(direction.y)
			#
			##var p: float = 4.0
			##var term_x = 0.0
			##var term_y = 0.0
			##if abs_dir_x > 0.0001:
				##term_x = pow(abs_dir_x / half_size.x, p)
			##if abs_dir_y > 0.0001:
				##term_y = pow(abs_dir_y / half_size.y, p)
			##var screen_dist = INF
			##if term_x + term_y > 0:
				##screen_dist = 1 / pow(term_x + term_y, 1.0 / p)
			##else:
				##screen_dist = min(half_size.x, half_size.y)
				#
			#
			#var screen_dist = INF  # Добавлено: точный расчёт расстояния до края экрана (ray-rectangle intersection)
			#if abs_dir_x > 0.0001:  # Добавлено
				#var tx = half_size.x / abs_dir_x  # Добавлено
				#screen_dist = min(screen_dist, tx)  # Добавлено
			#if abs_dir_y > 0.0001:  # Добавлено
				#var ty = half_size.y / abs_dir_y  # Добавлено
				#screen_dist = min(screen_dist, ty)  # Добавлено
			#if screen_dist == INF:  # Добавлено
				#screen_dist = min(half_size.x, half_size.y)  # Добавлено
			
			var screen_radius = (half_size.x + half_size.y) / 2.0
			var screen_dist = screen_radius
			
			
			var k = 2.0 / max_dist
			var g = 1 - 1.0 / (1 + k * distance)
			var g_max = 1 - 1.0 / (1 + k * max_dist)
			var dist_norm = g / g_max if g_max > 0 else 0
			
			
			var scale_factor: float
			if distance < size/4:
				scale_factor = 0.5
			else:
				scale_factor = 0.5 / (1 + 0.02 * (distance - size/4))
			
			var apparent_distance = dist_norm * screen_dist * 1.2
			var apparent_pos = camera_center + direction * apparent_distance
			
			
			sprite.position = apparent_pos - global_position
			sprite.scale = base_scale * scale_factor / zoom_factor.x
			
			
			#
			#
			backup.position = sprite.position
			backup.rotation = camera.rotation
			var fixed_screen_diameter: float = 32.0
			var texture_width = backup.texture.get_width()
			var fixed_scale = fixed_screen_diameter / texture_width
			var backup_scale_factor = 1 / (1 + 0.000001 * distance)
			backup.scale = Vector2(fixed_scale, fixed_scale) * backup_scale_factor / zoom_factor.x
			
			
		else:
		# Точно на позиции: сброс
			sprite.scale = base_scale
			sprite.position = Vector2.ZERO
			
			# Changed: Сброс для backup
			backup.position = Vector2.ZERO
			var fixed_screen_diameter: float = 32.0
			var texture_width = backup.texture.get_width()
			var fixed_scale = fixed_screen_diameter / texture_width
			backup.scale = Vector2(fixed_scale, fixed_scale) / zoom_factor.x
			
			
			
	else:
		#print("StarNode: _process: Player is null.")
		player = Global.get_player()
	
	
	for body in bodies_in_grav:
		var dir_to_center = (global_position - body.global_position).normalized()  # Направление к центру звезды
		var dist = global_position.distance_to(body.global_position)  # Расстояние до тела
		var max_r = size # максимальный радиус действия
		if dist <= max_r and dist > 0:
			var accel_mag = 320.0 * mass * (1 - dist / max_r)  # базовая сила притяжения
			body.apply_central_force(dir_to_center * accel_mag * body.mass)  # Применение силы


func _on_body_entered_grav(body):  # Функция входа в грав-зону (как у планеты)
	if body is RigidBody2D:
		bodies_in_grav.append(body)  # Добавление тела в массив


func _on_body_exited_grav(body):  # Функция выхода из грав-зоны (как у планеты)
	if body is RigidBody2D:
		bodies_in_grav.erase(body)  # Удаление тела из массива950мс


###____________________КОНЕЦ СКРИПТА____________________####
