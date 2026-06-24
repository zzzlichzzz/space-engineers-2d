### скрипт space_scene.gd ###

extends Node2D

@export var player_scene: PackedScene  # Префаб игрока (перенесено)
@export var spawn_position: Vector2 = Vector2(0, 0)  # Временная заглушка (перенесено)

@onready var root = Global.root
@onready var chunk_manager = null  # Ссылка на ChunkManager (теперь child space_scene)
@onready var galaxy_manager = Global.galaxy_manager  # Глобальная ссылка (изменено: через Global)

var chunk_size = Global.chunk_size
var region_size = Global.region_size

var player: Node2D = null 
var camera: Camera2D = null 

var star: Node2D = null
var binary_star: Node2D = null
var planets: Array = []

var star_color: Color = Color.WHITE  # Перенесено
var parallax_bg: Node2D = null  # Перенесено
var bg_offset = Vector2(0,0)  # Перенесено
var camera_prev_pos = Vector2.ZERO  # Перенесено

signal world_ready(spawn_position: Vector2)  # Перенесено
signal player_spawned  # Перенесено

const MIRRORING_SIZE = 3072.0  # Перенесено
const NUM_STARS_PER_LAYER = 2000  # Перенесено
const NUM_DUST_CLOUDS = 200  # Перенесено


var current_region_data: Dictionary = {}
var current_star_data: Dictionary = {}
var current_binary_data: Dictionary = {}



var parallax_layers: Array[Node2D] = []
var layer_offsets: Dictionary = {}  # Node2D layer -> Vector2 offset
var star_texture: Texture2D = preload("res://Textures/bg_star.png")


func _ready():
	# Перенесённая логика инициализации космоса
	chunk_manager = Global.chunk_manager
	create_starfield()  # Перенесено (функция для фона)
	update_region(Vector2(0, 0))  # Перенесено: начальный регион
	emit_signal("world_ready", spawn_position)  # Перенесено
	self.name = "SpaceScene"
	z_index = 0
	
	
func _physics_process(delta):
	# Перенесённая логика parallax и фона
	if parallax_bg:
		if camera == null:
			camera = get_viewport().get_camera_2d()
			
		if camera:
			# Смещение позиции parallax_bg в сторону камеры, чтобы центр камеры был центром фона
			var camera_center = camera.global_position
			
			
			
			parallax_bg.global_position = camera_center # Центрирование на камере
			parallax_bg.scale = Vector2(1.0 / camera.zoom.x, 1.0 / camera.zoom.y)
			
			var camera_velocity = camera_prev_pos - camera_center
			var local_velocity = parallax_bg.to_local(camera_center + camera_velocity) - parallax_bg.to_local(camera_center)
			
			if abs(camera_velocity.x) > region_size * 0.1 or abs(camera_velocity.y) > region_size * 0.1:
				local_velocity = Vector2.ZERO
				# print(root.log_string, "space_scene: региональный телепорт обнаружен — звёздный фон компенсирован")
			
			var half_mirror = MIRRORING_SIZE / 2.0
			
			for layer in parallax_layers:
				if layer is Node2D and layer.has_meta("motion_scale"):
					var motion_scale: Vector2 = layer.get_meta("motion_scale")
					
					for sprite in layer.get_children():
						if sprite is Sprite2D:
							
							#защита от телепортации камеры
							#if camera_velocity.x > 100000 or camera_velocity.y > 100000:
								#camera_velocity = 0
							sprite.position += camera_velocity * motion_scale
							
							var wrapped_x = fmod( fmod(sprite.position.x + half_mirror, MIRRORING_SIZE) + MIRRORING_SIZE, MIRRORING_SIZE ) - half_mirror
							var wrapped_y = fmod( fmod(sprite.position.y + half_mirror, MIRRORING_SIZE) + MIRRORING_SIZE, MIRRORING_SIZE ) - half_mirror
							# Применяем итоговую позицию (перезапись каждый кадр)
							sprite.position = Vector2(wrapped_x, wrapped_y)
				
				
				if not layer_offsets.has(layer): continue
				var motion: Vector2 = layer.get_meta("motion_scale")
				layer_offsets[layer] += local_velocity * motion
				
				var rect = layer.get_node_or_null("ProceduralStars")
				if rect and rect.material is ShaderMaterial:
					var mat = rect.material as ShaderMaterial
					mat.set_shader_parameter("offset", layer_offsets[layer])
				
				
				
				
				
				
			var layer_bg = parallax_bg.get_node("LayerBG")
			if layer_bg:
				var region_center = Vector2(0,0)
				var dist = camera_center.distance_to(region_center)
				var max_dist = region_size / 2.0
				var tint_factor = 0.5 - clamp(dist / max_dist, 0.0, 0.5)
				layer_bg.modulate = Global.bg_dark_color.lerp(star_color, tint_factor)
				
				var dust_tint_factor = 0.5 - clamp(dist / max_dist, 0.0, 0.5)
				var layer_dust = parallax_bg.get_node("LayerDust")
				if layer_dust:
					layer_dust.modulate = Color.WHITE.lerp(star_color, dust_tint_factor)
				
				var layer_slow_dust = parallax_bg.get_node("LayerSlowDust")
				if layer_slow_dust:
					layer_slow_dust.modulate = Color.WHITE.lerp(star_color, 2 * dust_tint_factor)
			camera_prev_pos = camera_center

# Перенесённая функция спавна игрока
func spawn_player():
	print(root.log_string, "space_scene: spawn_player: начинаем спавн игрока...")
	player = player_scene.instantiate()
	add_child(player)
	player.global_position = spawn_position
	Global.set_player(player)
	chunk_manager.player = player
	#call_deferred("emit_signal", "player_spawned", player) #отказ от сигналов
	#Global.emit_signal("player_spawned", player)
	
	if Global.hud:  # Добавлено: прямой вызов установки игрока в HUD после спавна
		Global.hud.set_player(player)
	else:
		print("WARNING! space_scene: spawn_player: Global.hud не найден!")
	
	
	var camera = Global.camera
	camera.target = player
	
	# Корректировка региона и позиции перед расчётом чанка (аналогично _physics_process в ChunkManager)
	#вообще спавн на старте игры не должен быть за пределами региона, но пусть будет проверка на всякий случай
	var region_edge = chunk_manager.region_size / 2
	var direction = Vector2(0, 0)
	
	if spawn_position.x > region_edge:
		direction.x = 1
		spawn_position.x -= chunk_manager.region_size
	elif spawn_position.x < -region_edge:
		direction.x = -1
		spawn_position.x += chunk_manager.region_size
	if spawn_position.y > region_edge:
		direction.y = 1
		spawn_position.y -= chunk_manager.region_size
	elif spawn_position.y < -region_edge:
		direction.y = -1
		spawn_position.y += chunk_manager.region_size
	
	if direction != Vector2(0, 0):
		chunk_manager.player_region += direction
		chunk_manager.handle_region_transition(direction)
		print(root.log_string, "space_scene: spawn_player: Корректировка региона на старте: ", chunk_manager.player_region, " Новая позиция: ", spawn_position)
	
	
	var start_chunk_key = Vector2(floor(spawn_position.x / chunk_manager.chunk_size), 
									floor(spawn_position.y / chunk_manager.chunk_size))
	chunk_manager.player_region = Vector2(0, 0)  # Начальный регион
	
	if start_chunk_key.x <= - chunk_manager.chunks_per_region_axis or start_chunk_key.x >= chunk_manager.chunks_per_region_axis or \
		start_chunk_key.y <= - chunk_manager.chunks_per_region_axis or start_chunk_key.y >= chunk_manager.chunks_per_region_axis:
		print(root.log_string, "WARNING: spawn_player: стартовая позиция вне границ региона, корректируем на центр")
		start_chunk_key = Vector2(chunk_manager.chunks_per_region_axis / 2, chunk_manager.chunks_per_region_axis / 2)
		spawn_position = (start_chunk_key - Vector2(chunk_manager.chunks_per_region_axis / 2, chunk_manager.chunks_per_region_axis / 2)) * chunk_manager.chunk_size
	
	chunk_manager.player_chunk = start_chunk_key
	var composite_key = {"region_key": chunk_manager.player_region, "chunk_key": start_chunk_key}
	var chunk_data = chunk_manager.create_or_load_chunk(composite_key)
	if chunk_data:
		add_child(chunk_data["chunk"])  # add to scene
		chunk_manager.loaded_chunks[composite_key] = chunk_data["chunk"]
		for obj in chunk_data["objects"]:
			add_child(obj)
		chunk_manager.loaded_objects[composite_key] = chunk_data["objects"]
		print(root.log_string, "space_scene: Стартовый чанк добавлен: ", chunk_data["chunk"].name)
	else:
		print(root.log_string, "ERROR: Не удалось создать стартовый чанк!")
		
	#print("space_scene: Игрок прикреплен к чанку: ", start_chunk_key)
	#print("space_scene: Игрок заспавнен: ", player.name)
	# Передаём персонажа в сигнал
	#print("space_scene: Сигнал player_spawned отправлен")
	chunk_manager.update_chunks()
	print(root.log_string, "space_scene: Игрок заспавнен в позиции:", spawn_position)
	print(root.log_string, "space_scene: spawn_player: После chunk_manager.update_chunks(), загружено чанков: ", chunk_manager.loaded_chunks.size())
	
	# === TEMP DEBUG FOR ENGINES / THRUST / PILOT SEAT TESTING ===
	# Automatically spawns a fully "constructed" test ship (7x7 background + center captain_seat + 5 engines per side on E/S/W + 4 on N (center front omitted for access) = 19 total)
	# right after player. The generator simulates place_blueprint + full phase progression to COMPLETED so all
	# internal state (placed_structures with orientation/phase/occupied, tile phases, mass, ThrustManager.rebuild etc.) is correct.
	call_deferred("_spawn_debug_test_ship_for_thrust")
	


	


# Перенесённые функции: update_region, spawn_star, spawn_planet, generate_parallax_background, _input, handle_mouse_click и т.д.
func update_region(new_region_key: Vector2) -> void:
	# Удаляем старые объекты региона
	if star:
		star.queue_free()
		star = null  #  сброс ссылки после удаления
	if binary_star:
		binary_star.queue_free()
		binary_star = null  #  сброс ссылки после удаления
	for planet in planets:
		planet.queue_free()
	planets.clear()
	
	# Получаем данные нового региона
	var region_data = galaxy_manager.get_region_data(new_region_key)
	
	
	# === СОХРАНЯЕМ ДАННЫЕ РЕГИОНА ДЛЯ РАСЧЁТА ТЕМПЕРАТУРЫ === # в будущем можно брать и другие данные
	current_region_data = region_data.duplicate(true)
	
	# Безопасное присвоение (null → пустой словарь)
	var star_data = region_data.get("star")
	current_star_data = star_data if star_data is Dictionary else {}
	
	var binary_data = region_data.get("binary_star")
	current_binary_data = binary_data if binary_data is Dictionary else {}
	
	
	
	# Спавним новые объекты региона (аналогично _ready)
	if region_data["star"]:
		star = spawn_star(region_data["star"])
		if region_data["binary_star"] != null:
			binary_star = spawn_star(region_data["binary_star"])
			binary_star.parent_star = star
			# Устанавливаем позицию бинарной звезды на орбите вокруг главной
			binary_star.global_position = star.global_position + Vector2(cos(region_data["binary_star"]["initial_angle"]), sin(region_data["binary_star"]["initial_angle"])) * region_data["binary_star"]["orbital_radius"]
			# Устанавливаем ссылку на главную звезду для орбитальной логики
			binary_star.orbital_radius = region_data["binary_star"]["orbital_radius"]
			binary_star.orbital_period = region_data["binary_star"]["orbital_period"]
			binary_star.initial_angle = region_data["binary_star"]["initial_angle"]
			print(root.log_string, "space_scene: Бинарная звезда заспавнена: ", region_data["binary_star"]["type"], " size:", region_data["binary_star"]["size"])
	
	
	for planet_data in region_data["planets"]:
		var planet_inst = spawn_planet(planet_data)
		planets.append(planet_inst)
		
		# Добавлено: спавн лун для планеты
		if planet_data.has("moons"):
			for moon_data in planet_data["moons"]:
				var moon_inst = spawn_moon(moon_data, planet_inst)
				# Добавляем луну в planets для компаса (если нужно, иначе отдельный массив)
				planets.append(moon_inst)
	
	# Обновляем фон на основе новой звезды
	if star:
		star_color = get_bg_star_color(star.size)
		if binary_star:
			var color1 = get_bg_star_color(star.size)
			var color2 = get_bg_star_color(binary_star.size)
			star_color = color1.lerp(color2, 0.5)  # Средний цвет для бинарной системы
	else:
		star_color = Global.bg_dark_color
	print(root.log_string, "space_scene: Регион обновлён на: ", new_region_key, " с планетами: ", planets.size())
	
	galaxy_manager.preload_asteroids_around(new_region_key, 1)
	galaxy_manager.preload_regions_around(new_region_key, 7)



func create_starfield():
	star_color = Color.WHITE
	
	if star:
		star_color = get_bg_star_color(star.size)
		if binary_star:
			var color1 = get_bg_star_color(star.size)
			var color2 = get_bg_star_color(binary_star.size)
			star_color = color1.lerp(color2, 0.5)  # Средний цвет для бинарной системы
		
	parallax_bg = Node2D.new()
	add_child(parallax_bg)
	parallax_bg.z_index = -2000  # Обеспечивает отрисовку позади всех других узлов
	
	var half_size: float = MIRRORING_SIZE / 2.0
	
	
	# Слой 1: Базовый темно-синий фон (очень медленный параллакс)
	var layer_bg = Node2D.new()
	layer_bg.name = "LayerBG"
	layer_bg.z_index = parallax_bg.z_index +10
	parallax_bg.add_child(layer_bg)
	layer_bg.set_meta("motion_scale", Vector2(0.0001, 0.0001))
	parallax_layers.append(layer_bg)
	
	var tex = load("res://Textures/bg_gray.png")
	var tex_size = tex.get_size()
	# расчет количества тайлов для повторения текстуры (с запасом для seamless)
	var num_tiles_x = ceil(MIRRORING_SIZE / tex_size.x) + 2
	var num_tiles_y = ceil(MIRRORING_SIZE / tex_size.y) + 2
	# создаем сетку для tiling фона
	for i in range(-num_tiles_x / 2, num_tiles_x / 2 + 1):
		for j in range(-num_tiles_y / 2, num_tiles_y / 2 + 1):
			var bg_sprite = Sprite2D.new()
			layer_bg.add_child(bg_sprite)
			bg_sprite.texture = tex
			bg_sprite.position = Vector2(i * tex_size.x, j * tex_size.y)
			var bg_sprite_basic_scale = bg_sprite.scale
			bg_sprite.scale = bg_sprite_basic_scale * 1.01 #перекрыте мерцающих границ
			bg_sprite.centered = false
	
	# Слои 2-4: Звёздные поля с разным параллаксом (лёгкий эффект глубины)
	#var star_motion_scales = [0.000005, 0.00001, 0.00002]  # Прогрессивно быстрее для ближних звёзд
	#for i in range(star_motion_scales.size()):
		#var layer_stars = Node2D.new()
		#layer_stars.z_index = parallax_bg.z_index +20 + (i * 10)
		#parallax_bg.add_child(layer_stars)
		#layer_stars.set_meta("motion_scale", Vector2(star_motion_scales[i], star_motion_scales[i]))
		#
		#var num_stars = NUM_STARS_PER_LAYER + randi_range(-20, 20)  # Вариация 80-120
		#for j in range(num_stars):
			#var star_sprite = Sprite2D.new()
			#layer_stars.add_child(star_sprite)
			#star_sprite.texture = load("res://Textures/bg_star.png")
			#star_sprite.position = Vector2(randf() * MIRRORING_SIZE - half_size, randf() * MIRRORING_SIZE - half_size)
			#
			## Разный размер и цвет (имитация реальных звёзд)
			#var star_size = randf_range(100_000.0, 500_000.0)  # Диапазон для красных-жёлтых-белых
			#var base_scale = randf_range(0.005, 0.01)  # Маленькие далёкие звёзды
			#star_sprite.scale = Vector2(base_scale, base_scale) * (star_size / 200_000.0)
			#
			#star_sprite.modulate = get_bg_star_color(star_size)
			#star_sprite.rotation = randf() * TAU  # Случайный поворот для разнообразия
	var star_motion_scales = [0.000025, 0.00005, 0.0001]
	var grid_scales = [12.0, 15.0, 18.0]      # дальние — плотнее
	var thresholds = [0.97, 0.96, 0.95]
	var star_scales = [16.0, 14.0, 12.0]       # дальние звезды получают небольшое увеличение размера для  компенсации grid_scales
	
	for i in range(3):
		var layer = Node2D.new()
		layer.name = "LayerStars" + str(i)
		layer.z_index = parallax_bg.z_index + 20 + i * 15
		parallax_bg.add_child(layer)
		layer.set_meta("motion_scale", Vector2(-star_motion_scales[i], -star_motion_scales[i]))
		
		parallax_layers.append(layer)
		layer_offsets[layer] = Vector2.ZERO
		
		var rect = ColorRect.new()
		rect.name = "ProceduralStars"
		rect.size = Vector2(MIRRORING_SIZE, MIRRORING_SIZE)
		rect.position = Vector2(-half_size, -half_size)
		rect.color = Color.TRANSPARENT
		
		var mat = ShaderMaterial.new()
		mat.shader = preload("res://resources/starfield.gdshader")
		rect.material = mat
		
		layer.add_child(rect)
		
		# Настраиваем параметры под слой
		mat.set_shader_parameter("mirroring_size", MIRRORING_SIZE)
		mat.set_shader_parameter("grid_scale", grid_scales[i])
		mat.set_shader_parameter("brightness_threshold", thresholds[i])
		mat.set_shader_parameter("star_scale", star_scales[i])
		mat.set_shader_parameter("star_texture", star_texture)
		mat.set_shader_parameter("offset", Vector2.ZERO)
	# print(root.log_string, "space_scene: Звёздный фон с параллаксом создан (", star_motion_scales.size(), " слоёв звёзд)")
	
	
	
	# Облака пыли (двигаются на порядок быстрее, motion_scale = 0.003)
	var dust_motion_scale = 0.01
	var layer_dust = Node2D.new()
	layer_dust.name = "LayerDust"
	layer_dust.z_index = parallax_bg.z_index + 100
	parallax_bg.add_child(layer_dust)
	layer_dust.set_meta("motion_scale", Vector2(dust_motion_scale, dust_motion_scale))
	
	for j in range(NUM_DUST_CLOUDS):
		var dust_sprite = Sprite2D.new()
		layer_dust.add_child(dust_sprite)
		dust_sprite.texture = load("res://Textures/bg_dust.png")  # Предполагаемая текстура для облаков пыли
		dust_sprite.position = Vector2(randf() * MIRRORING_SIZE - half_size, randf() * MIRRORING_SIZE - half_size)
		
		# Разный размер и прозрачность для разнообразия
		var base_scale = randf_range(0.1, 1.0)  # Большие облака по сравнению со звездами
		dust_sprite.scale = Vector2(base_scale, base_scale)
		dust_sprite.modulate = Color(1.0, 1.0, 1.0, randf_range(0.2, 0.4))  # Полупрозрачные, сероватые
		dust_sprite.rotation = randf() * TAU  # Случайный поворот
	parallax_layers.append(layer_dust)
	
	
	# медленный слой пыли с подкрашиванием под цвет звезды региона
	var slow_dust_motion_scale = 0.001  # Более медленный, чем основной слой пыли
	var layer_slow_dust = Node2D.new()
	layer_slow_dust.name = "LayerSlowDust"
	layer_slow_dust.z_index = parallax_bg.z_index + 120
	parallax_bg.add_child(layer_slow_dust)
	layer_slow_dust.set_meta("motion_scale", Vector2(slow_dust_motion_scale, slow_dust_motion_scale))
	
	for j in range(NUM_DUST_CLOUDS):
		var dust_sprite = Sprite2D.new()
		layer_slow_dust.add_child(dust_sprite)
		dust_sprite.texture = load("res://Textures/bg_dust.png")
		dust_sprite.position = Vector2(randf() * MIRRORING_SIZE - half_size, randf() * MIRRORING_SIZE - half_size)
		
		
		# Разный размер (немного больший для "дальних" облаков) и прозрачность
		var base_scale = randf_range(0.5, 1.0)
		dust_sprite.scale = Vector2(base_scale, base_scale)
		var alpha = randf_range(0.2, 0.4)
		dust_sprite.modulate = Color(1.0, 1.0, 1.0, alpha)
		dust_sprite.rotation = randf() * TAU
	parallax_layers.append(layer_slow_dust)
	
	# print(root.log_string, "space_scene: Звёздный фон с параллаксом создан (", star_motion_scales.size(), " слоёв звёзд)")
	# вывод о новом слое
	# print(root.log_string, "space_scene: Звёздный фон с параллаксом создан (", star_motion_scales.size(), " слоёв звёзд + 2 слоя пыли)")



func get_bg_star_color(star_size: float) -> Color:
	if star_size < 150_000:
		return Color(0.95, 0.45, 0.35).lerp(Color(1.0, 0.6, 0.4), clamp((star_size - 100_000) / 50_000.0, 0.0, 1.0))
	elif star_size < 225_000:
		return Color(1.0, 0.6, 0.4).lerp(Color(1.0, 0.92, 0.65), clamp((star_size - 225_000) / 75_000.0, 0.0, 1.0))
	elif star_size < 300_000:
		return Color(1.0, 0.92, 0.65).lerp(Color(0.98, 0.98, 1.0), clamp((star_size - 300_000) / 75_000.0, 0.0, 1.0))
	elif star_size < 400_000:
		return Color(0.98, 0.98, 1.0).lerp(Color(0.82, 0.90, 1.0), clamp((star_size - 400_000) / 100_000.0, 0.0, 1.0))
	else: # blue
		return Color(0.82, 0.90, 1.0).lerp(Color(0.65, 0.80, 1.0), clamp((star_size - 500_000) / 100_000.0, 0.0, 1.0))








func spawn_star(star_data: Dictionary) -> Node2D:
	var star_scene = preload("res://star_node.tscn")
	var star_inst = star_scene.instantiate()
	star_inst.star_type = star_data["type"]
	star_inst.size = star_data["size"]
	star_inst.mass = star_data["mass"]
	star_inst.global_position = Vector2(0, 0)  # Центр региона
	add_child(star_inst)
	print(root.log_string, "space_scene: Звезда заспавнена: ", star_data["type"], "size:", star_data["size"] )
	return star_inst




# Спавн планеты
func spawn_planet(planet_data: Dictionary) -> Node2D:
	var planet_scene = preload("res://planet_marker_node.tscn")
	var planet_inst = planet_scene.instantiate()
	planet_inst.planet_type = planet_data["type"]
	planet_inst.hue = planet_data["hue"]
	planet_inst.size = planet_data["size"]
	planet_inst.orbital_radius = planet_data["orbital_radius"]
	planet_inst.orbital_period = planet_data["orbital_period"]
	planet_inst.initial_angle = planet_data["initial_angle"]
	planet_inst.star_node = star
	# Начальная позиция: на орбите вокруг звезды
	if star:
		planet_inst.global_position = star.global_position + (
			Vector2( cos(planet_data["initial_angle"]), sin(planet_data["initial_angle"])) * planet_data["orbital_radius"]
																)
	add_child(planet_inst)
	print(root.log_string, "space_scene: Планета заспавнена: ", planet_data["type"])
	return planet_inst




# Новая функция spawn_moon (аналогична spawn_planet, но с parent=planet)
func spawn_moon(moon_data: Dictionary, parent_planet: Node2D) -> Node2D:
	var moon_scene = preload("res://planet_marker_node.tscn")  # Используем тот же prefab
	var moon_inst = moon_scene.instantiate()
	moon_inst.planet_type = moon_data["type"]  # Обычно "rocky"
	moon_inst.size = moon_data["size"]
	moon_inst.orbital_radius = moon_data["orbital_radius"]
	moon_inst.orbital_period = moon_data["orbital_period"]
	moon_inst.initial_angle = moon_data["initial_angle"]
	moon_inst.orbital_parent = parent_planet  # Устанавливаем родительский объект (планета)
	moon_inst.star_node = parent_planet.star_node
	
	
	# Начальная позиция: на орбите вокруг планеты
	moon_inst.global_position = parent_planet.global_position + (
		Vector2(cos(moon_data["initial_angle"]), sin(moon_data["initial_angle"])) * moon_data["orbital_radius"]
		)
	
	add_child(moon_inst)  # Добавляем в сцену (не child планеты, чтобы орбита была независимой)
	print(root.log_string, "space_scene: Луна заспавнена для планеты: ", moon_data["type"])
	return moon_inst



func get_planets() -> Array: #функция для компаса
	return planets





func get_current_temperature_at_position(pos: Vector2) -> float:
	"""Рассчитывает температуру космоса по данным региона (без всяких свойств узла)"""
	const SUN_SIZE: float = 250000.0
	const SUN_TEMP: float = 5772.0
	
	var total_flux_factor: float = 0.0
	
	# Главная звезда
	if current_star_data and not current_star_data.is_empty() and star:
		var star_size: float = current_star_data["size"]
		var star_temp: float = current_star_data["temp"]
		var R_ratio: float = star_size / SUN_SIZE
		var lum: float = pow(R_ratio, 2.0) * pow(star_temp / SUN_TEMP, 4.0)
		var dist: float = pos.distance_to(star.global_position)
		if dist < 1.0: dist = 1.0
		var r_AU: float = dist / Global.AU
		total_flux_factor += lum / pow(r_AU, 2.0)
	
	# Бинарная звезда
	if current_binary_data and not current_binary_data.is_empty() and binary_star:
		var bin_size: float = current_binary_data["size"]
		var bin_temp: float = current_binary_data["temp"]
		var R_ratio: float = bin_size / SUN_SIZE
		var lum: float = pow(R_ratio, 2.0) * pow(bin_temp / SUN_TEMP, 4.0)
		var dist: float = pos.distance_to(binary_star.global_position)
		if dist < 1.0: dist = 1.0
		var r_AU: float = dist / Global.AU
		total_flux_factor += lum / pow(r_AU, 2.0)
	
	if total_flux_factor <= 0.0:
		return -270.0  # глубокий космос
	
	var t_kelvin: float = 255.0 * pow(total_flux_factor, 0.25)
	return t_kelvin - 273.0


# Для перехода на планету: в planet_marker.gd изменить на вызов Global.game_world_scene.switch_to_planet(planet_data)


# === TEMP DEBUG HOOK (called via call_deferred from spawn_player) ===
# One-time spawn of the thrust test ship (now randomized grid/engines/chair). The real work + awaits happen inside the generator.
func _spawn_debug_test_ship_for_thrust():
	await get_tree().create_timer(0.45).timeout
	var gen_script = preload("res://debug_test_ship_generator.gd")
	var gen = gen_script.new()   # .gd script (extends Node), not a PackedScene — use .new(), not .instantiate()
	add_child(gen)
	# Generator self-queues free after doing its job (and waits internally for readiness).


###____________________КОНЕЦ СКРИПТА____________________###
