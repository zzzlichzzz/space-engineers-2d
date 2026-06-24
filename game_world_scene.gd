### СКРИПТ game_world_scene.gd - корневой узел игрового мира
extends Node2D

@export var space_scene: PackedScene
@export var surface_scene: Node2D = null
@export var spawn_position: Vector2 = Vector2(0, 0) #ВРЕМЕННАЯ ЗАГЛУШКА

@onready var root = Global.root
@onready var chunk_manager = $ChunkManager # Ссылка на менеджер чанков
@onready var galaxy_manager = $GalaxyManager
@onready var camera = $Camera2D

var chunk_size = Global.chunk_size  # 10000 (1\5 игровой а.е.)
var region_size = Global.region_size  # для тестов установлен как 20*chunk_size, должен быть 1250*chunk_size (1 игровой световой год)


var player: Node2D = null

var star: Node2D = null  # Ссылка на звезду
var binary_star: Node2D = null # Ссылка на вторую звезду в бинарной системе
var planets: Array = []  # Массив маркеров планет

var star_color: Color = Color.WHITE
var parallax_bg: Node2D = null
var bg_offset = Vector2(0,0)
var camera_prev_pos  = Vector2.ZERO

signal world_ready(spawn_position: Vector2)# Сигнал о завершении генерации мира
signal player_spawned
var current_scene: Node2D = null
var current_environment: String = "space" # "space" | "planet" хранится именно в этом узле, чтобы быстро понимать контекст работы кода

var is_transitioning: bool = false


const MIRRORING_SIZE = 3072.0  # Размер зеркального повторения (должен быть большим для плавности при скоростях 1000+ px/s)
const NUM_STARS_PER_LAYER = 2000  # Количество звёзд на слой
const NUM_DUST_CLOUDS = 200




# Устанавливает позицию спавна перед созданием игрока
func set_spawn(new_position: Vector2, spawn_type: String = "space") -> void:
	spawn_position = new_position
	print(root.log_string, "game_world_scene: Установлена новая позиция спавна: ", spawn_position)
	# В будущем здесь можно добавить дополнительную логику в зависимости от spawn_type
	match spawn_type:
		"space":
			print(root.log_string, "game_world_scene: Тип спавна - космос")
			# Логика для спавна в космосе
			#chunk_manager.generate_space_chunks(spawn_position)
		"planet":
			print(root.log_string, "game_world_scene: Тип спавна - планета")
			# Логика для спавна на планете - невалидный пример
			#var planet = find_nearest_planet(spawn_position)
			#if planet:
				#spawn_position = planet.get_spawn_point()
			#else:
				#spawn_position = generate_planet(spawn_position)
		_:
			print(root.log_string, "game_world_scene: Неизвестный тип спавна: ", spawn_type)
	print(root.log_string, "game_world_scene: Установлена новая позиция спавна: ", spawn_position)

# Пример вызова перед спавном
#set_spawn(Vector2(1000, 500), "planet")  # Установить спавн на планете


#
#
#
#
func _ready() :
	Global.chunk_manager = chunk_manager
	Global.galaxy_manager = galaxy_manager
	Global.camera = camera
	Global.game_world_scene = self
	galaxy_manager.preload_regions_around(galaxy_manager.start_region_key)
	add_to_group("game_world")
	print(root.log_string, "game_world_scene: Сцена игрового мира загружена.")
	
	
	z_index = 0
	
	spawn_position = Vector2(0, 0) #заглушка, в будущем спавн будет рядом с планетами или сразу на поверхности
	galaxy_manager.preload_regions_around(Vector2(0, 0), 8)
	
	if space_scene:
		current_scene = space_scene.instantiate()  # инстанцирование космоса
		add_child(current_scene)  # добавление как child
		current_environment = "space"
	# Генерируем данные для стартового региона и корректируем spawn_position (например, около звезды, если есть)
		var start_region_data = galaxy_manager.get_region_data(Vector2(0, 0))
		
		
		var safe_distance = Global.D * 50
		var random_angle = randf() * TAU  # 0 … 2π
		
		if start_region_data["planets"].size() > 0:
			var candidate_planets: Array = []
			
			# Собираем только НЕ газовые гиганты
			for planet_data in start_region_data["planets"]:
				if planet_data["type"] != "gas":
					candidate_planets.append(planet_data)
			
			var target_planet: Dictionary = {}
			
			if not candidate_planets.is_empty(): # Есть хотя бы одна "нормальная" планета → берём случайную
				target_planet = candidate_planets[randi() % candidate_planets.size()]
				safe_distance = Global.D * 0.5
				#print(root.log_string, "game_world_scene: _ready → выбрана для спавна НЕ газовая планета: ", target_planet.planet_type)
			
			elif not start_region_data["planets"].is_empty(): # Все планеты — газовые → берём любую (fallback)
				target_planet = start_region_data["planets"][randi() % start_region_data["planets"].size()]
				safe_distance = Global.D * 5
				#print(root.log_string, "game_world_scene: _ready → ВСЕ планеты газовые → выбрана: ", target_planet.planet_type)
			
			else: # Теоретически не должно произойти, но на всякий случай
				print(root.log_string, "game_world_scene: _ready → planets массив пустой после спавна — странно")
			
			if target_planet:
				var planet_angle = target_planet["initial_angle"]  # Новое: извлечение угла из данных
				var planet_radius = target_planet["orbital_radius"]  # Новое: извлечение радиуса из данных
				var planet_pos = Vector2(cos(planet_angle), sin(planet_angle)) * planet_radius  # Новое: расчет позиции планеты на основе данных (звезда в (0,0))
				var offset = Vector2(cos(random_angle), sin(random_angle)) * safe_distance  # Изменено: offset от позиции планеты
				
				spawn_position = planet_pos + offset
				
				print(root.log_string, 
					"game_world_scene: _ready → спавн на планете '", target_planet["type"], 
					"' на расстоянии 0.5D = ", safe_distance, 
					 "   финальная позиция: ", spawn_position)
			
			else:
				# Очень редкий fallback — около звезды или центр региона
				var offset = Vector2(cos(random_angle), sin(random_angle)) * safe_distance
				spawn_position = Vector2(randf_range(-1500, 1500), randf_range(-1500, 1500)) + offset
				#print(root.log_string, "game_world_scene: _ready → критический fallback спавна (нет подходящих планет)")

		else:
			# Нет планет вообще → около звезды или центр (старое поведение)
			if start_region_data["star"]:
				var offset = Vector2(cos(random_angle), sin(random_angle)) * safe_distance
				spawn_position = Vector2(randf_range(-500, 500), randf_range(-500, 500)) + offset
			print(root.log_string, "game_world_scene: _ready → нет планет в стартовом регионе")
		print(root.log_string, "game_world_scene: Итоговая spawn_position: ", spawn_position)
		
		current_scene.spawn_position = spawn_position
		current_scene.spawn_player()
		
		emit_signal("world_ready", spawn_position)
	else:
		print(root.log_string, "game_world_scene: _ready: space_scene не найдена!")
	
	
	if player != null:
		print(root.log_string, "game_world_scene: Игрок уже заспавнен, повторного спавна не будет.")
		return
	emit_signal("world_ready", spawn_position)






# Основная функция для перехода на поверхность планеты
# Вызывается из planet_marker_node._on_transition_body_entered
func initiate_planet_transition(planet_marker: Node2D, planet_data: Dictionary, body: Node2D, is_player: bool = false):
	if not is_instance_valid(body):
		return
	
	if Global.is_player_transitioning: # защита от повторных вызовов
		return 
	Global.is_player_transitioning = true
	current_environment = "planet"
	
	print(root.log_string, "game_world_scene: Переход на поверхность планеты ", planet_data.get("type", "unknown"))
	
	if is_player and body.has_method("prepare_for_planet_transition"):
		body.prepare_for_planet_transition()
		Global.set_player_location(Global.PlayerLocation.PLANET_SURFACE, planet_data)
	
	if chunk_manager:
			if chunk_manager.has_method("unregister_body_from_space"):
				chunk_manager.unregister_body_from_space(body)
			else:
				# Fallback очистка
				for comp_key in chunk_manager.loaded_objects.keys():
					chunk_manager.loaded_objects[comp_key].erase(body)
				for comp_key in chunk_manager.preloaded_objects.keys():
					chunk_manager.preloaded_objects[comp_key].erase(body)
	
# === п.1: Создаём/получаем сцену поверхности по данным планеты (если ещё нет) ===
	
	if planet_marker.has_meta("planet_surface_scene"):
		surface_scene = planet_marker.get_meta("planet_surface_scene")
	else:
		# Используем реальную сцену planet_surface_scene.tscn + скрипты
		var packed = load("res://planet_surface_scene.tscn")
		surface_scene = packed.instantiate()
		surface_scene.z_index = 1000
		add_child(surface_scene)
		
		planet_marker.set_meta("planet_surface_scene", surface_scene)
		
		if surface_scene.has_method("generate_surface_from_planet_data"):
			surface_scene.call_deferred("generate_surface_from_planet_data", planet_data)
		
	# === п.2: Переподчиняем тело + ПОЛНАЯ очистка из космоса ===
	if is_instance_valid(body) and surface_scene:
		var old_parent = body.get_parent()
		if old_parent:
			old_parent.remove_child(body)
		
		
		
		surface_scene.add_child(body)
		
		
		
		#  Строгая изоляция коллизий — тела поверхности НЕ взаимодействуют с космическими телами
		# Меняем collision layers ТОЛЬКО при реальном переходе на поверхность
		# Слой 1-6 = космос, слой 7-12 = поверхность планеты
		if body is RigidBody2D:
			body.collision_layer = 8
			body.collision_mask = 8
			if body.has_method("toggle_collisions"):
				body.toggle_collisions(true)
			print(root.log_string, "game_world_scene: collision_layer = 4 (поверхность) для ", body.name)
	
		if is_player:
			Global.set_player(body)
			body.on_planet = true
	
	# === п.3: Игрок → поверхность становится основной, космос остаётся фоновым ===
	if is_player:
		if current_scene and current_scene != surface_scene:
			pass  # НЕ удаляем космос — он продолжает симулировать орбиты
		
		current_scene = surface_scene
		
		
		if camera and is_instance_valid(body):
			camera.target = body
			camera.global_position = body.global_position
		
		print(root.log_string, "game_world_scene: Игрок на поверхности. Космос работает на фоне")
	else:
		print(root.log_string, "game_world_scene: Тело перешло на поверхность (изоляция активна).")

		# TODO: В будущем — обновить HUD, убрать/изменить компас, переключить управление (jetpack → walking если inside_tiled_body)
	Global.is_player_transitioning = false




#func _on_sub_scene_player_spawned(player_instance: Node2D):  # Добавлено: метод для ретрансляции сигнала
	#emit_signal("player_spawned", player_instance)  # Добавлено: ретрансляция сигнала player_spawned
#



	
	###ВРЕМЕННАЯ ОТЛАДКА
	#await get_tree().create_timer(1.0).timeout  # Ждём 1 секунду после загрузки сцены
	#print("Проверка всех CollisionShape2D в сцене:")
	#var collision_nodes = get_tree().get_nodes_in_group("rigid_bodies")
	#var total_collisions = 0
	#var suspicious_collisions = 0
	
	
	#
	#for node in collision_nodes:
		#for child in node.get_children():
			#if child is CollisionShape2D:
				#total_collisions += 1
				#var extents = child.shape.extents
				#var global_pos = child.global_position
				#if extents.x > 1000 or extents.y > 1000:  # Фильтр на огромные коллизии
					#suspicious_collisions += 1
					#print("Найдена подозрительная коллизия: ", node.name, ", глобальная позиция ", global_pos, ", extents ", extents)
#
	#print("Итог проверки: всего коллизий: ", total_collisions, ", подозрительных (extents > 1000): ", suspicious_collisions)
	#if suspicious_collisions == 0:
		#print("Все коллизии в пределах нормы (extents <= 1000).")
#
	#if name == "player":
		#print("Проверка коллизий игрока:")
		#for child in get_children():
			#if child is CollisionShape2D:
				#print("Коллизия игрока: позиция ", child.global_position, ", extents ", child.shape.extents)





func switch_to_planet(planet_data: Dictionary):
	if current_scene:
		var player = Global.get_player()
		if player:
			current_scene.remove_child(player)  # удаление игрока из текущей подсцены
		current_scene.queue_free()
		current_environment = "planet"


func switch_to_space(planet_data: Dictionary):
	if current_scene:
		var player = Global.get_player()
		if player:
			current_scene.remove_child(player)  # удаление игрока из текущей подсцены
		current_scene.queue_free()
		current_environment = "space"
		
		






	###ВРЕМЕННАЯ ОТЛАДКА 
	#for child in player.get_children():
		#if child is CollisionShape2D:
			#var shape = child.shape
			#if shape is CapsuleShape2D:
				#print("Коллизия игрока (Capsule): радиус = ", shape.radius, ", высота = ", shape.height)
				#if shape.radius > 500 or shape.height > 1000:
					#print("Обнаружена подозрительная коллизия (Capsule) у игрока!")
					#
			#elif shape is RectangleShape2D:
				#print("Коллизия игрока (Rectangle): размеры = ", shape.extents)
				#if child.shape.extents.x > 1000 or child.shape.extents.y > 1000:
					#print("Обнаружена аномально большая коллизия у игрока!")
			#else:
				#print("Коллизия неизвестного типа: ", shape.get_class())

###____________________КОНЕЦ СКРИПТА____________________###
