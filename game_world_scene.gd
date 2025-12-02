### СКРИПТ game_world_scene.gd - корневой узел игрового мира
extends Node2D

@export var player_scene: PackedScene  # Префаб игрока
@export var spawn_position: Vector2 = Vector2(0, 0) #ВРЕМЕННАЯ ЗАГЛУШКА

@onready var root = Global.root
@onready var chunk_manager = $ChunkManager # Ссылка на менеджер чанков

var player: Node2D = null

signal world_ready(spawn_position: Vector2)# Сигнал о завершении генерации мира
signal player_spawned

#
#
#
#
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
	print(root.log_string, "game_world_scene: Сцена игрового мира загружена.")
	if player != null:
		print(root.log_string, "game_world_scene: Игрок уже заспавнен, повторного спавна не будет.")
		return
	emit_signal("world_ready", spawn_position)
	call_deferred("spawn_player")
	
	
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







func spawn_player():
	print(root.log_string, "game_world_scene: spawn_player: начинаем спавн игрока...")
	player = player_scene.instantiate()
	var start_chunk_key = Vector2(floor(spawn_position.x / chunk_manager.chunk_size), 
									floor(spawn_position.y / chunk_manager.chunk_size))
	chunk_manager.player_region = Vector2(0, 0)  # Начальный регион
	
	if start_chunk_key.x < 0 or start_chunk_key.x >= chunk_manager.chunks_per_region_axis or \
		start_chunk_key.y < 0 or start_chunk_key.y >= chunk_manager.chunks_per_region_axis:
		print(root.log_string, "WARNING: spawn_player: стартовая позиция вне границ региона, корректируем на центр")
		start_chunk_key = Vector2(chunk_manager.chunks_per_region_axis / 2, chunk_manager.chunks_per_region_axis / 2)
		spawn_position = (start_chunk_key - Vector2(chunk_manager.chunks_per_region_axis / 2, chunk_manager.chunks_per_region_axis / 2)) * chunk_manager.chunk_size
	
	chunk_manager.player_chunk = start_chunk_key
	var composite_key = {"region_key": chunk_manager.player_region, "chunk_key": start_chunk_key}
	var chunk_data = chunk_manager.create_or_load_chunk(composite_key)
	if chunk_data:
		add_child(chunk_data["chunk"])  # ДОБАВЛЕНО: add to scene
		chunk_manager.loaded_chunks[composite_key] = chunk_data["chunk"]  # ДОБАВЛЕНО
		for obj in chunk_data["objects"]:
			add_child(obj)  # ДОБАВЛЕНО
		chunk_manager.loaded_objects[composite_key] = chunk_data["objects"]  # ДОБАВЛЕНО
		print(root.log_string, "game_world_scene: Стартовый чанк добавлен: ", chunk_data["chunk"].name)  # ДОБАВЛЕНО
	else:
		print(root.log_string, "ERROR: Не удалось создать стартовый чанк!")
		
	add_child(player)
	player.global_position = spawn_position# Локальная позиция относительно чанка
	Global.set_player(player)
	chunk_manager.player = player
	#print("game_world_scene: Игрок прикреплен к чанку: ", start_chunk_key)
	#print("game_world_scene: Игрок заспавнен: ", player.name)
	call_deferred("emit_signal", "player_spawned", player)  # Передаём персонажа в сигнал
	#print("game_world_scene: Сигнал player_spawned отправлен")
	chunk_manager.update_chunks()
	print(root.log_string, "game_world_scene: Игрок заспавнен в позиции:", spawn_position)
	print(root.log_string, "game_world_scene: spawn_player: После chunk_manager.update_chunks(), загружено чанков: ", chunk_manager.loaded_chunks.size())
	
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

#
#
#
func _input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		handle_mouse_click()
		#print ("game_world_scene: Нажата левая кнопка мыши")
	

func handle_mouse_click():
	pass
	#var mouse_pos = get_global_mouse_position()
	#var player_pos = player.global_position
	#var render_distance = Global.settings_manager.render_distance
		#
		## Находим ближайший астероид
	#var nearby_asteroids = []
	#for chunk_key in chunk_manager.loaded_chunks.keys():
		#var chunk = chunk_manager.loaded_chunks[chunk_key]
		#for asteroid in chunk.get_children():
			#if asteroid.is_in_group("rigid_bodies"):
				#var distance = mouse_pos.distance_to(asteroid.global_position)
				#if distance < render_distance:
					##print ("distance < min_distance")
					#nearby_asteroids.append(asteroid)
	#
	#for asteroid in nearby_asteroids:  # Если клик достаточно близко к астероиду
		#var tile_map = asteroid.tile_map
		#var local_pos = asteroid.tile_map.to_local(mouse_pos)  # Преобразуем глобальную позицию клика в локальные координаты TileMapLayer
		#var cell = asteroid.tile_map.local_to_map(local_pos) # Получаем ячейку в локальных координатах
			#
		## Проверяем, есть ли тайл в этой ячейке
		#if tile_map.get_cell_source_id(cell) != -1:
			##print("тайл присутствует")
			## Получаем глобальные координаты тайла
			#var tile_local_pos = tile_map.map_to_local(cell)  # Локальные координаты тайла
			#var tile_global_pos = tile_map.to_global(tile_local_pos)  # Глобальные координаты
			#var distance_to_tile = player_pos.distance_to(tile_global_pos)
				##print("Расстояние до тайла:", distance_to_tile)
				## Если расстояние до тайла меньше 100 единиц, добываем его
			#if distance_to_tile < 100:
				#print("game_world_scene: handle_mouse_click: Добываем тайл")
				#var tile_manager = asteroid.get_node("TileManager") 
				#tile_manager.destroy_tiles([cell])
				#break

###____________________КОНЕЦ СКРИПТА____________________###
