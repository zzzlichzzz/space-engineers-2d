###скрипт Chunk_manager.gd - создает чанки космоса
### принадлежит узлу game_world_scene, который создается при создании мира

extends Node

@onready var root = Global.root
@onready var galaxy_manager = Global.galaxy_manager



var chunk_size = Global.chunk_size  # 10000 (1\5 игровой а.е.)
var region_size = Global.region_size  # для тестов установлен как 20*chunk_size, должен быть 1250*chunk_size (1 игровой световой год)
var chunks_per_region_axis = region_size / chunk_size  #количество чанков по оси в регионе
var chunks_offset = Vector2(floor(chunks_per_region_axis / 2), floor(chunks_per_region_axis / 2))
var render_distance = 2  # Сколько чанков загружать вокруг текущего (например, 1 = 3x3 сетка)

var base_seed: int = 0  # Seed мира


var max_asteroid_count = 1 #максимальное количество астероидов в чанке
var max_mob_count = 5


var loaded_chunks = {}  # Словарь загруженных чанков; ключ: {region_key: Vector2, chunk_key: Vector2}, значение: чанк
var loaded_objects = {}  # Словарь объектов в чанках (ключ: {region_key: Vector2, chunk_key: Vector2}, значение: массив объектов)
var player_chunk : Vector2 = Vector2(0, 0)  # Текущий чанк игрока
var player_region: Vector2 = Vector2(0, 0)  # Текущий регион игрока
var objects_cache  = {}  # Ключ: {region_key: Vector2, chunk_key: Vector2}, Значение: сохраненные данные

var last_update_time = 0.0
var update_interval = 1.0  # Обновлять чанки не чаще, чем раз в 1 секунду

var player: Node2D = null
var game_world_scene = null
var space_scene: Node2D = null

signal chunk_loaded(composite_key: Dictionary, chunk: Node2D, objects: Array)



# Настройки асинхронной загрузки
var use_async_loading = true  # Переключатель синхронной/асинхронной загрузки
var loading_queue = []  # Очередь чанков для загрузки
var chunk_loading_thread: Thread = null
var mutex = Mutex.new()  # Для синхронизации доступа к loading_queue

var preloaded_chunks = {}  # Аналогично loaded_chunks, но для предзагруженных
var preloaded_objects = {}  # Аналогично loaded_objects



func _ready():
	loaded_objects.clear()
	game_world_scene = get_parent()
	if game_world_scene == null:
		print("ChunkManager: _ready: сцена игрового мира не найдена!")
	#print("ChunkManager: кэш очищен при старте")
	base_seed = Global.world_seed
	print(root.log_string, "ChunkManager: World seed: ", base_seed)
	
	chunk_loading_thread = Thread.new()  # Инициализируем поток
	
	galaxy_manager = game_world_scene.get_node("GalaxyManager")


func _physics_process(_delta):
	if Global.is_player_transitioning:
		return
	
	if space_scene == null:
		space_scene = game_world_scene.current_scene
		if space_scene == null:
			print(root.log_string, "ChunkManager: _physics_process: space_scene всё ещё null! Возможно, не добавлена в game_world_scene.")
	
	if not player or not is_instance_valid(player) :
		#print("ChunkManager: _physics_process: игрок не найден!")
		player = Global.get_player()
		if not player or not is_instance_valid(player):
			print(root.log_string, "ChunkManager: _physics_process: Player не найден в  Global, повторяю запрос...")
			return
	
	if player and player.on_planet:
		# Игрок на поверхности — не обновляем его чанк, но продолжаем работу для остальных объектов
		update_ghost_data()
		return
	
	# Определяем позицию игрока, текущий чанк и регион
	var region_edge = region_size / 2
	var direction = Vector2(0, 0)
	
	var need_adjust = true
	while need_adjust:
		need_adjust = false
		
		if player.global_position.x > region_edge:
			direction.x += 1
			player.global_position.x -= region_size
			need_adjust = true
		elif player.global_position.x < -region_edge:
			direction.x -= 1
			player.global_position.x += region_size
			need_adjust = true
		
		if player.global_position.y > region_edge:
			direction.y += 1
			player.global_position.y -= region_size
			need_adjust = true
		elif player.global_position.y < -region_edge:
			direction.y -= 1
			player.global_position.y += region_size
			need_adjust = true
	
	# всегда срабатывает при direction != 0, чтобы избежать нестабильности
	if direction != Vector2(0, 0):
		player_region += direction
		
		handle_region_transition(direction)
		print(root.log_string, "ChunkManager: _physics_process: Переход в регион: ", player_region, " Телепортация: ", player.global_position)
		last_update_time = Time.get_ticks_msec() / 1000.0
	
	# Обновляем чанки, если игрок перешел в новый чанк
	var current_chunk = Vector2(floor(player.global_position.x / chunk_size),
								 floor(player.global_position.y / chunk_size)) + chunks_offset
	if current_chunk != player_chunk:
		player_chunk = current_chunk
		#print("ChunkManager: обновляем чанки")
		update_chunks()		
		last_update_time = Time.get_ticks_msec() / 1000.0
	
	update_ghost_data()
	
	if loading_queue.size() > 0:
		if chunk_loading_thread == null or not chunk_loading_thread.is_alive():
			if chunk_loading_thread and chunk_loading_thread.is_started():
				chunk_loading_thread.wait_to_finish()
			chunk_loading_thread = Thread.new()
			chunk_loading_thread.start(Callable(self, "_thread_load_chunks"))
	
	
	sort_celestial_bodies()


func handle_region_transition(direction: Vector2):
	
	if space_scene == null:
		return
	
	# Убедимся, что текущий регион полностью сгенерирован синхронно перед переходом
	galaxy_manager.get_region_data(player_region, true)
	
	
	#корректировка позиций 
	var shift = Vector2(direction.x * region_size, direction.y * region_size)
	#обрабатываем все preloaded, конвертируем те, что стали текущим регионом
	var keys_to_convert = []
	for composite_key in preloaded_chunks.keys():
		if composite_key["region_key"] == player_region:
			keys_to_convert.append(composite_key)
		else:
			#Корректируем позиции оставшихся preloaded
			var chunk = preloaded_chunks[composite_key]
			chunk.position -= shift
			for obj in preloaded_objects[composite_key]:
				obj.global_position -= shift
				obj.ghost_offset -= shift
	
	for composite_key in keys_to_convert:
		# выгружаем призраки
		for ghost_obj in preloaded_objects[composite_key]:
			ghost_obj.queue_free()
		preloaded_objects.erase(composite_key)
		# загружаем реальные объекты с сохраненными данными из призраков
		var real_objects = []
		var asteroid_scene = preload("res://tiled_body_scene.tscn")
		var mob_scene = preload("res://mob_scene.tscn")
		if objects_cache.has(composite_key):
			for data in objects_cache[composite_key]:
				var obj
				if data["type"] == "asteroid":
					obj = asteroid_scene.instantiate()
					obj.global_position = data["position"]
					obj.linear_velocity = data["linear_velocity"]
					obj.angular_velocity = data["angular_velocity"]
					obj.rotation = data["rotation"]
					obj.tile_count = data["tile_count"]
					obj.is_restored = true
					# ВАЖНО: вместо call_deferred, сохраняем tiles для обработки в _ready
					obj.saved_tiles = data["tiles"]
					obj.add_to_group("rigid_bodies")
				elif data["type"] == "mob":
					obj = mob_scene.instantiate()
					obj.global_position = data["position"]
					obj.rotation = data["rotation"]
					obj.linear_velocity = data["linear_velocity"]
					obj.angular_velocity = data["angular_velocity"]
					obj.current_vision_angle = data["current_vision_angle"]
					obj.target_vision_angle = data["target_vision_angle"]
					obj.wander_target_pos = data["wander_target_pos"]
					obj.state = data["state"]
					obj.state_timer = data["state_timer"]
					obj.state_duration = data["state_duration"]
					obj.mob_type = data["mob_type"]
					obj.add_to_group("mobs")
				if obj:
					space_scene.add_child(obj)
					real_objects.append(obj)
			objects_cache.erase(composite_key) #стираем кэш после восстановления реальных объектов
		else:
			# Если кэша нет, генерируем реальные объекты (хотя для предзагруженных должен быть кэш)
			real_objects = create_objects_for_chunk(composite_key,Vector2.ZERO)
		loaded_objects[composite_key] = real_objects
		# Корректируем позицию чанка
		var chunk = preloaded_chunks[composite_key]
		chunk.position -= shift
		loaded_chunks[composite_key] = chunk
		preloaded_chunks.erase(composite_key)
		preloaded_objects.erase(composite_key)
	
	
	
	space_scene.update_region(player_region) # обновление данных региона в space_scene (центрирование вокруг новой звезды в 0,0 и замена объектов)
	galaxy_manager.preload_regions_around(player_region, 8) # предзагрузка регионов вокруг нового центра для корректной генерации данных
	
	var camera = get_viewport().get_camera_2d()
	if camera:
		camera.global_position -= shift  # Телепортируем камеру вместе с игроком
		# Опционально: сброс smoothing, если включено (чтобы избежать задержки)

func update_chunks():
	
	if space_scene == null:
		return

	#в будущем функцию надо адаптировать чтобы она учитывала не только игрока, но и установку зон выхода из варпа
	#чтобы при достижении конца маршрута в варпе корабль появлялся в уже прогруженной зоне
	if player.on_planet or player.in_warp:
		return
	# Загружаем чанки в радиусе видимости
	var chunks_to_load = []
	for dx in range(-render_distance, render_distance + 1):
		for dy in range(-render_distance, render_distance + 1):
			var chunk_x = int(player_chunk.x + dx)
			var chunk_y = int(player_chunk.y + dy)
			var region_dx = 0
			var region_dy = 0
			if chunk_x < 0:
				region_dx = -1
				chunk_x += int(chunks_per_region_axis)
			elif chunk_x >= chunks_per_region_axis:
				region_dx = 1
				chunk_x -= int(chunks_per_region_axis)
			if chunk_y < 0:
				region_dy = -1
				chunk_y += int(chunks_per_region_axis)
			elif chunk_y >= chunks_per_region_axis:
				region_dy = 1
				chunk_y -= int(chunks_per_region_axis)
			
			# Пропускаем если сдвиг больше 1 (для perf, только adjacent)
			if abs(region_dx) > 1 or abs(region_dy) > 1:
				continue
			
			if chunk_x < 0 or chunk_x >= chunks_per_region_axis or chunk_y < 0 or chunk_y >= chunks_per_region_axis:
				continue
			var chunk_key = Vector2(chunk_x, chunk_y)
			var region_key = player_region + Vector2(region_dx, region_dy)
			var composite_key = {"region_key": region_key, "chunk_key": chunk_key}
			
			var is_preloaded = region_key != player_region
			
			if not (preloaded_chunks.has(composite_key) if is_preloaded else loaded_chunks.has(composite_key)):
				#print(root.log_string, "ChunkManager: update_chunks(): Загружаем чанк: ", composite_key)
				chunks_to_load.append(composite_key)
			#else:
				#print("ChunkManager: чанк уже загружен: x:", composite_key.x, " y: ", composite_key.y)
	
	
	 # Загружаем чанки с приоритетом для player_chunk
	if use_async_loading:
		var player_composite_key = {"region_key":player_region, "chunk_key": player_chunk}
		# Приоритетная загрузка player_chunk, если он ещё не загружен
		if not loaded_chunks.has(player_composite_key):
			queue_chunks_for_loading([player_composite_key], true)
			chunks_to_load.erase(player_composite_key)
		queue_chunks_for_loading(chunks_to_load, false)
	else:
		for composite_key in chunks_to_load:
			mutex.lock()
			var chunk_data = create_or_load_chunk(composite_key)
			if chunk_data:
				space_scene.add_child(chunk_data["chunk"])
				for obj in chunk_data["objects"]:
					space_scene.add_child(obj)
					
					
				var is_preloaded = composite_key["region_key"] != player_region
				if is_preloaded:
					preloaded_chunks[composite_key] = chunk_data["chunk"]
					preloaded_objects[composite_key] = chunk_data["objects"]
				else:
					loaded_chunks[composite_key] = chunk_data["chunk"]
					loaded_objects[composite_key] = chunk_data["objects"]
				#print(root.log_string, "ChunkManager: Sync добавлен чанк: ", chunk_data["chunk"].name)
			mutex.unlock()
		
		
	# Выгружаем чанки, которые вышли из радиуса
	var chunks_to_remove = []
	for composite_key in loaded_chunks.keys():
		var rel_region = composite_key["region_key"] - player_region
		var rel_x = composite_key["chunk_key"].x + rel_region.x * chunks_per_region_axis - player_chunk.x
		var rel_y = composite_key["chunk_key"].y + rel_region.y * chunks_per_region_axis - player_chunk.y
		if abs(rel_x) > render_distance or abs(rel_y) > render_distance:
			chunks_to_remove.append(composite_key)
			
	for composite_key in chunks_to_remove:
		#print("ChunkManager: update_chunks(): выгружаем чанк ", composite_key)
		unload_chunk(composite_key)
	
	var preloaded_to_remove = []
	for composite_key in preloaded_chunks.keys():
		var rel_region = composite_key["region_key"] - player_region
		var rel_x = composite_key["chunk_key"].x + rel_region.x * chunks_per_region_axis - player_chunk.x
		var rel_y = composite_key["chunk_key"].y + rel_region.y * chunks_per_region_axis - player_chunk.y
		if abs(rel_x) > render_distance or abs(rel_y) > render_distance:
			preloaded_to_remove.append(composite_key)
	for composite_key in preloaded_to_remove:
		unload_preloaded_chunk(composite_key)
	
	#print("ChunkManager: Всего загружено чанков: ", loaded_chunks.size())

				

func unload_preloaded_chunk(composite_key):
	mutex.lock()
	if not preloaded_chunks.has(composite_key):
		mutex.unlock()
		return
	# Удаляем объекты-призраки
	if preloaded_objects.has(composite_key):
		for obj in preloaded_objects[composite_key]:
			if is_instance_valid(obj):
				obj.queue_free()
		preloaded_objects.erase(composite_key)
	# Удаляем чанк
	var chunk = preloaded_chunks[composite_key]
	if is_instance_valid(chunk):
		chunk.queue_free()
	preloaded_chunks.erase(composite_key)
	# Кэш остается для будущей загрузки
	mutex.unlock()




func update_ghost_data():
	for composite_key in preloaded_objects.keys():
		for obj in preloaded_objects[composite_key]:
			if "associated_data" in obj and obj.associated_data:
				if obj.is_in_group("rigid_bodies"):
					obj.associated_data["position"] = obj.global_position - obj.ghost_offset
					obj.associated_data["linear_velocity"] = obj.linear_velocity
					obj.associated_data["angular_velocity"] = obj.angular_velocity
					obj.associated_data["rotation"] = obj.rotation
					obj.associated_data["tiles"] = obj.tile_map.get_used_cells() if is_instance_valid(obj.tile_map) else []
				elif obj.is_in_group("mobs"):
					obj.associated_data["position"] = obj.global_position - obj.ghost_offset
					obj.associated_data["rotation"] = obj.rotation
					obj.associated_data["linear_velocity"] = obj.linear_velocity
					obj.associated_data["angular_velocity"] = obj.angular_velocity
					obj.associated_data["current_vision_angle"] = obj.current_vision_angle
					obj.associated_data["target_vision_angle"] = obj.target_vision_angle
					obj.associated_data["wander_target_pos"] = obj.wander_target_pos
					obj.associated_data["state"] = obj.state
					obj.associated_data["state_timer"] = obj.state_timer
					obj.associated_data["state_duration"] = obj.state_duration


func _exit_tree():
	# Очищаем поток при выходе
	if chunk_loading_thread and chunk_loading_thread.is_started():
		chunk_loading_thread.wait_to_finish()






func queue_chunks_for_loading(chunks_to_load: Array, priority: bool = false):
	mutex.lock()
	for composite_key in chunks_to_load:
		if not loading_queue.has(composite_key) and not loaded_chunks.has(composite_key):
			if priority:
				loading_queue.push_front(composite_key) # Add to front for immediate loading
			else:
				loading_queue.append(composite_key)
	#print(root.log_string, "ChunkManager: queue_chunks_for_loading: добавлено в очередь: ", chunks_to_load.size(), " чанков")
	mutex.unlock()
	#
	if loading_queue.size() > 0:
		if chunk_loading_thread == null or not chunk_loading_thread.is_alive():
			if chunk_loading_thread and chunk_loading_thread.is_started():
				chunk_loading_thread.wait_to_finish()
			chunk_loading_thread = Thread.new()
			# подключение сигнала перед запуском потока
			chunk_loading_thread.start(Callable(self, "_thread_load_chunks"))
			# Подключение обработчика сигнала (один раз)
			if not is_connected("chunk_loaded", Callable(self, "_on_chunk_loaded")):
				connect("chunk_loaded", Callable(self, "_on_chunk_loaded"))
				
				
				


func _thread_load_chunks():
	while true:
		mutex.lock()
		if loading_queue.size() == 0:
			mutex.unlock()
			break  # Выходим из потока, если очередь пуста
		var composite_key = loading_queue.pop_front()
		#print(root.log_string, "ChunkManager: _thread_load_chunks: загрузка чанка в потоке: ", composite_key)
		mutex.unlock()
		
		# Загружаем чанк в потоке
		var chunk_data = create_or_load_chunk(composite_key)
		#chunk.call_deferred("add_to_scene", self)  # Добавляем чанк в сцену через основной поток
		if chunk_data:  # добавлена проверка на успешную загрузку (error-handling)
			#print(root.log_string, "ChunkManager: Thread создал чанк с ", chunk_data["objects"].size(), " объектами")
			call_deferred("emit_signal", "chunk_loaded", composite_key, chunk_data["chunk"], chunk_data["objects"])
		else:
			print(root.log_string, "ChunkManager: _thread_load_chunks: Ошибка загрузки чанка: ", composite_key)
		
	#print("ChunkManager: _thread_load_chunks: поток загрузки завершён")

func _on_chunk_loaded(composite_key: Dictionary, chunk: Node2D, objects: Array) -> void:
	var region_key = composite_key["region_key"]
	var is_preloaded = region_key != player_region
	
	if not (preloaded_chunks.has(composite_key) if is_preloaded else loaded_chunks.has(composite_key)):
		space_scene.add_child(chunk)
		
		for obj in objects:
			space_scene.add_child(obj)
		
		if is_preloaded:
			preloaded_chunks[composite_key] = chunk
			preloaded_objects[composite_key] = objects
			
			# Сбор тайлов после _ready (после add_child всех объектов)
			for obj in objects:
				if obj.is_in_group("rigid_bodies") and obj.has_meta("associated_data"):
					var data = obj.get_meta("associated_data")
					data["tiles"] = obj.tile_map.get_used_cells() if is_instance_valid(obj.tile_map) else []
		else:
			loaded_chunks[composite_key] = chunk
			loaded_objects[composite_key] = objects


#ВКЛЮЧАЕТ И ЗАГРУЗКУ СУЩЕСТВУЮЩИХ И СОЗДАНИЕ НОВЫХ ЧАНКОВ
func create_or_load_chunk(composite_key):
	var region_key = composite_key["region_key"]
	var chunk_key = composite_key["chunk_key"]
	
	var chunk = Node2D.new()
	chunk.name = "Chunk_r%d_r%d_c%d_c%d" % [int(region_key.x), int(region_key.y), int(chunk_key.x), int(chunk_key.y)]
	
	
	var is_preloaded = region_key != player_region
	var offset_position = (region_key - player_region) * region_size if is_preloaded else Vector2.ZERO
	chunk.position = (chunk_key - chunks_offset) * chunk_size + offset_position
	chunk.set_meta("chunk_region_key", region_key)
	
	# Добавляем Area2D для отслеживания объектов
	var area = Area2D.new()
	area.name = "ChunkArea"
	var collision_shape = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.extents = Vector2(chunk_size / 2, chunk_size / 2)
	collision_shape.shape = shape
	area.add_child(collision_shape)
	chunk.add_child(area)

	# Подключаем сигналы Area2D
	area.connect("body_entered", Callable(self, "_on_chunk_body_entered").bind(composite_key))
	area.connect("body_exited", Callable(self, "_on_chunk_body_exited").bind(composite_key))

	# для предзагруженных чанков создаем "призраки" объектов (копии с ghost поведением)
	var objects = []
	var position_offset = Vector2.ZERO
	if is_preloaded:
		var dir = region_key - player_region
		position_offset = dir * region_size
		# Создаем призраки: экземпляры с ghost скриптом или флагом is_ghost=true
		# Предполагаем, что в сценах asteroid/mob есть флаг is_ghost - пока не реализовано, по сути призраки полностью аналогичны реальным объектам, с разницей только в определении позиций и своего региона
		var ghost_objects = create_objects_for_chunk(composite_key, position_offset, true)
		for obj in ghost_objects:
			if obj.has_method("set_ghost_mode"):
				obj.set_ghost_mode(true)
			objects.append(obj)
	else:
		objects = create_objects_for_chunk(composite_key)
	
	return {"key": composite_key, "chunk": chunk, "objects": objects}





func create_objects_for_chunk(composite_key, position_offset: Vector2 = Vector2.ZERO, is_ghost: bool = false) -> Array:
	var region_key = composite_key["region_key"]
	var chunk_key = composite_key["chunk_key"]
	var objects = []
	var asteroid_scene = preload("res://tiled_body_scene.tscn")
	var mob_scene = preload("res://mob_scene.tscn")
	
	var region_data = galaxy_manager.get_region_data(region_key, true)
	
	# Восстанавливаем астероиды и мобов из кэша
	if objects_cache.has(composite_key):
		for data in objects_cache[composite_key]:
			var obj
			if data["type"] == "asteroid":
				obj = asteroid_scene.instantiate()
				obj.global_position = data["position"] + position_offset
				obj.linear_velocity = data["linear_velocity"]
				obj.angular_velocity = data["angular_velocity"]
				obj.rotation = data["rotation"]
				obj.is_restored = true
				obj.foreground_saved = data["foreground_tiles"]
				obj.background_saved = data["background_tiles"]
				if data.has("structures") and data["structures"].size() > 0:
					obj.call_deferred("restore_structures", data["structures"])
				obj.add_to_group("rigid_bodies")
				
				
			elif data["type"] == "mob":
				obj = mob_scene.instantiate()
				obj.global_position = data["position"] + position_offset
				obj.rotation = data["rotation"]
				obj.linear_velocity = data["linear_velocity"]
				obj.angular_velocity = data["angular_velocity"]
				obj.current_vision_angle = data["current_vision_angle"]
				obj.target_vision_angle = data["target_vision_angle"]
				obj.wander_target_pos = data["wander_target_pos"]
				obj.state = data["state"]
				obj.state_timer = data["state_timer"]
				obj.state_duration = data["state_duration"]
				obj.mob_type = data["mob_type"]
				obj.add_to_group("mobs")
				#print(root.log_string, "ChunkManager: create_objects_for_chunk(): восстановлен моб в позиции: ", mob.position)
			if obj:
				if is_ghost:
					obj.set_meta("associated_data", data)
					obj.set_meta("ghost_offset", position_offset)
					obj.set_meta("is_ghost", true)
				objects.append(obj)
				#объекты добавляются в func update_chunks через chunk_data
			
			#print(root.log_string, "ChunkManager: create_objects_for_chunk(): восстановлен чанк ", composite_key, " с ", objects.size(), " объектами из кэша")
		
		if not is_ghost:
			objects_cache.erase(composite_key)
	
	
	# Генерация новых объектов
	else:
		var rng = RandomNumberGenerator.new()
		var seed_value = base_seed + int(region_key.x) + int(region_key.y)*10 + int(chunk_key.x)*100 + int(chunk_key.y)*1000
		rng.seed = hash(seed_value)
		
		if region_data["factions"].has("miners"):
			pass
		if region_data["factions"].has("pirates"):
			pass
		if region_data["points_of_interest"].any(func(p): return p["type"] == "asteroid_field"):
			pass
		
		
		var asteroid_count = 0
		var mob_count = 0
		asteroid_count = region_data.get("chunk_asteroids", {}).get(chunk_key, 0)
		
		if asteroid_count > 0:
			asteroid_count = rng.randi_range(1, max_asteroid_count)
			#print(root.log_string, "ChunkManager: create_objects_for_chunk(): Новый чанк ", composite_key, " seed: ", seed_value, " poss: ", asteroid_possibility)
			#print(root.log_string, "chunk_manager: create_objects_for_chunk(): создаем чанк с астероидом: ", composite_key) 
			var asteroid_positions = []
			#print(root.log_string, "ChunkManager: create_objects_for_chunk(): Спавним ", asteroid_count, " астероидов в ", composite_key)
			var chunk_center = (chunk_key - chunks_offset) * chunk_size + position_offset
			for i in range(asteroid_count):
				var asteroid = asteroid_scene.instantiate()
				asteroid.global_position = chunk_center + Vector2(rng.randf_range(-chunk_size/2, chunk_size/2),
																	rng.randf_range(-chunk_size/2, chunk_size/2))
				asteroid.tile_count = rng.randi_range(50, 500)
				#устанавливаем флаг для генерации в _ready
				asteroid.need_generate = true
				asteroid.linear_velocity = Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
				asteroid.angular_velocity = rng.randf_range(-0.1, 0.1)
				asteroid.add_to_group("rigid_bodies")
				if is_ghost:
					asteroid.set_meta("is_ghost", true)
				objects.append(asteroid)
				asteroid_positions.append(asteroid.global_position)
			
			
			#генерация мобов вблизи астероидов
			mob_count = rng.randi_range(0, max_mob_count)
			for i in range(mob_count):
				if asteroid_positions.size() > 0:
					var asteroid_pos = asteroid_positions[rng.randi_range(0, asteroid_positions.size() - 1)]
					var angle = rng.randf_range(0, 2 * PI)
					var distance = rng.randf_range(800, 1200)
					var mob = mob_scene.instantiate()
					mob.global_position = asteroid_pos + Vector2(cos(angle) * distance, sin(angle) * distance)
					mob.linear_velocity = Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
					mob.angular_velocity = rng.randf_range(-0.1, 0.1)
					mob.add_to_group("mobs")
					objects.append(mob)
					#print("ChunkManager: create_objects_for_chunk(): создан моб в позиции: ", mob.position)
		#else:
			#print(root.log_string, "chunk_manager: create_objects_for_chunk(): создаем пустой чанк: ", chunk.name) 
		
		#print("ChunkManager: create_objects_for_chunk: создан новый чанк: ", composite_key, " с ", asteroid_count, " астероидами и ", mob_count, " мобами")
		
		
		
		# если призраки и кэш не существовал, создаем кэш из сгенерированных объектов
		if is_ghost:
			objects_cache[composite_key] = []
			for obj in objects:
				var data = {}
				if obj.is_in_group("rigid_bodies"):
					var foreground_used_cells = obj.tile_map.get_used_cells() if is_instance_valid(obj.tile_map) else []
					var background_used_cells = obj.background_tile_map.get_used_cells() if is_instance_valid(obj.background_tile_map) else []
					var foreground_tiles = []
					for cell in foreground_used_cells:
						foreground_tiles.append({
							"cell": cell,
							"source_id": obj.tile_map.get_cell_source_id(cell),
							"atlas_coords": obj.tile_map.get_cell_atlas_coords(cell),
							"alt": obj.tile_map.get_cell_alternative_tile(cell),
							"health": obj.tile_health.get(cell, 0.0)
						})
					var background_tiles = []
					for cell in background_used_cells:
						background_tiles.append({
							"cell": cell,
							"source_id": obj.background_tile_map.get_cell_source_id(cell),
							"atlas_coords": obj.background_tile_map.get_cell_atlas_coords(cell),
							"alt": obj.background_tile_map.get_cell_alternative_tile(cell),
							"health": obj.background_tile_health.get(cell, 0.0)
						})
						
						
					data = {
						"type": "asteroid",
						"position": obj.global_position - position_offset,
						"linear_velocity": obj.linear_velocity,
						"angular_velocity": obj.angular_velocity,
						"rotation": obj.rotation,
						"tile_count": obj.tile_count,
						"foreground_tiles": foreground_tiles,
						"background_tiles": background_tiles,
						"is_restored": true
					}
				elif obj.is_in_group("mobs"):
					data = {
						"type": "mob",
						"position": obj.global_position - position_offset,
						"rotation": obj.rotation,
						"linear_velocity": obj.linear_velocity,
						"angular_velocity": obj.angular_velocity,
						"current_vision_angle": obj.current_vision_angle,
						"target_vision_angle": obj.target_vision_angle,
						"wander_target_pos": obj.wander_target_pos,
						"state": obj.state,
						"state_timer": obj.state_timer,
						"state_duration": obj.state_duration,
						"mob_type": obj.mob_type
					}
				if data:
					objects_cache[composite_key].append(data)
					obj.set_meta("associated_data", data)
					obj.set_meta("ghost_offset", position_offset)
	
	return objects



func _on_chunk_body_entered(body: Node, composite_key: Dictionary):
	if body.is_in_group("rigid_bodies") or body.is_in_group("mobs") or body == player:
		mutex.lock()
		loaded_objects[composite_key] = loaded_objects.get(composite_key, [])
		if not loaded_objects[composite_key].has(body):
			loaded_objects[composite_key].append(body)
			#print("ChunkManager: объект ", body.name, " вошел в чанк ", chunk_key)
		mutex.unlock()


# Обработчик выхода объекта из чанка
func _on_chunk_body_exited(body: Node, composite_key: Dictionary):
	if body.is_in_group("rigid_bodies") or body.is_in_group("mobs") or body == player:
		mutex.lock()
		if loaded_objects.has(composite_key):
			loaded_objects[composite_key].erase(body)
			#print("ChunkManager: объект ", body.name, " вышел из чанка ", chunk_key)
		mutex.unlock()



#region загрузка-выгрузка чанков


	
	## Пример: добавляем планету в чанк с координатами (1, 1)
	#if chunk_key == Vector2(1, 1):
		#var planet_marker = Node2D.new()
		#planet_marker.name = "PlanetMarker"
		#planet_marker.position = Vector2(500, 500)  # Позиция внутри чанка
		#chunk.add_child(planet_marker)
		## Прикрепляем скрипт к маркеру (можно сделать через отдельный префаб)
		#planet_marker.set_script(load("res://planet_marker.gd"))




##ЗАМЕТКА: скрипт planet_marker.gd - 
##маркер лучше сделать отдельной сценой с узлом и привязанным скриптом
#extends Node2D
#
#func _input(event):
	#if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		#var distance = Global.player.global_position.distance_to(global_position)
		#if distance < 100:  # Если игрок близко к маркеру
			## Сохраняем позицию игрока перед переходом
			#Global.player_last_position = Global.player.global_position
			#get_tree().change_scene_to_file("res://PlanetScene.tscn")  # Переход на сцену планеты
			#print("Переход на планету!")





func unload_chunk(composite_key):
	mutex.lock()
	if not loaded_chunks.has(composite_key):
		mutex.unlock()
		return
	# Удаляем чанк
	var chunk = loaded_chunks[composite_key]
	var objects_data = []
		# Сохраняем состояние астероидов
	for obj in loaded_objects.get(composite_key, []):
		if is_instance_valid(obj) and obj != player:
			if obj.is_in_group("rigid_bodies"):
				var foreground_used_cells = obj.tile_map.get_used_cells() if is_instance_valid(obj.tile_map) else []
				var background_used_cells = obj.background_tile_map.get_used_cells() if is_instance_valid(obj.background_tile_map) else []
				if foreground_used_cells.size() == 0 and background_used_cells.size() == 0:  # не сохраняем пустые астероиды
					obj.queue_free()
					continue
					
				# собираем полные данные для foreground_tiles
				var foreground_tiles = []
				for cell in foreground_used_cells:
					foreground_tiles.append({
						"cell": cell,
						"source_id": obj.tile_map.get_cell_source_id(cell),
						"atlas_coords": obj.tile_map.get_cell_atlas_coords(cell),
						"alt": obj.tile_map.get_cell_alternative_tile(cell),
						"health": obj.tile_health.get(cell, 0.0),  # Используем get с default
						"phase": obj.tile_phase.get(cell, TileResource.Phase.COMPLETED),
						"block_name": obj.tile_block_names.get(cell, "regolith"),
					})
				
				# собираем полные данные для background_tiles
				var background_tiles = []
				for cell in background_used_cells:
					background_tiles.append({
						"cell": cell,
						"source_id": obj.background_tile_map.get_cell_source_id(cell),
						"atlas_coords": obj.background_tile_map.get_cell_atlas_coords(cell),
						"alt": obj.background_tile_map.get_cell_alternative_tile(cell),
						"health": obj.background_tile_health.get(cell, 0.0),
						"phase": obj.background_tile_phase.get(cell, TileResource.Phase.COMPLETED),
						"block_name": obj.background_tile_block_names.get(cell, "regolith"),
					})
				
				var current_object_data = {
					"type": "asteroid", # добавляем тип объекта
					"position": obj.global_position,
					"linear_velocity": obj.linear_velocity,
					"angular_velocity": obj.angular_velocity,
					"rotation": obj.rotation,  # Добавляем текущий угол поворота
					"tile_count": obj.tile_count,
					"foreground_tiles": foreground_tiles,
					"background_tiles": background_tiles,
					"structures": obj.save_structures() if obj.has_method("save_structures") else [],
					"is_restored": true  # Сохраняем тайлы
					}
				objects_data.append(current_object_data)
				
			elif obj.is_in_group("mobs"):  #сохраняем мобов
				var current_object_data = {
					"type": "mob",
					"position": obj.global_position,
					"rotation": obj.rotation,
					"linear_velocity": obj.linear_velocity,
					"angular_velocity": obj.angular_velocity,
					"current_vision_angle": obj.current_vision_angle,
					"target_vision_angle": obj.target_vision_angle,
					"wander_target_pos": obj.wander_target_pos,
					"state": obj.state,
					"state_timer": obj.state_timer,
					"state_duration": obj.state_duration,
					"mob_type": obj.mob_type
				}
				objects_data.append(current_object_data)
			#print(root.log_string, "ChunkManager: unload_chunk: удаляем объект: ", obj.name)
			obj.call_deferred("queue_free")
	#chunk_cache[composite_key] = objects_data
	objects_cache[composite_key] = objects_data
		
	chunk.queue_free()
	loaded_chunks.erase(composite_key)
	loaded_objects.erase(composite_key)
	#print(root.log_string, "ChunkManager: unload_chunk: чанк выгружен и сохранён: ", chunk.name)
	mutex.unlock()
#endregion

func sort_celestial_bodies():
	var celestial_bodies = get_tree().get_nodes_in_group("celestial_bodies")
	if celestial_bodies.is_empty():
		return
	
	# Получаем центр камеры (как в других скриптах)
	var viewport = get_viewport()
	var camera = viewport.get_camera_2d()
	var camera_center = camera.global_position if camera else player.global_position
	
	# Создаём массив пар {body: Node2D, distance: float}
	var body_distances = []
	for body in celestial_bodies:
		var distance = body.global_position.distance_to(camera_center)
		body_distances.append({"body": body, "distance": distance})
	
	# Сортируем по расстоянию descending (дальние сначала)
	body_distances.sort_custom(func(a, b): return a["distance"] > b["distance"])
	
	# Присваиваем z_index: дальние получают низкий z_index (рисуются позади)
	var base_z = -100  # Базовый отрицательный слой, чтобы не конфликтовать с другими объектами
	for i in range(body_distances.size()):
		var body = body_distances[i]["body"]
		body.z_index = (base_z + i) * 10
			
			




# Полная очистка тела из всех структур ChunkManager при переходе на поверхность планеты
# Гарантирует, что тело из сцены поверхности больше никогда не обрабатывается космическими чанками
func unregister_body_from_space(body: Node):
	if not is_instance_valid(body):
		return
	
	mutex.lock()
	
	# Удаляем из loaded_objects
	for comp_key in loaded_objects.keys():
		if body in loaded_objects[comp_key]:
			loaded_objects[comp_key].erase(body)
	
	# Удаляем из preloaded_objects
	for comp_key in preloaded_objects.keys():
		if body in preloaded_objects[comp_key]:
			preloaded_objects[comp_key].erase(body)
	
	# Если тело было в objects_cache — тоже чистим
	for comp_key in objects_cache.keys():
		var data_list = objects_cache[comp_key]
		for i in range(data_list.size() - 1, -1, -1):
			if data_list[i].get("position") == body.global_position or \
				(data_list[i].has("type") and data_list[i]["type"] == "asteroid" and body.is_in_group("rigid_bodies")):
				data_list.remove_at(i)
	
	if body == player:
		print(root.log_string, "ChunkManager: Игрок покинул космическую сцену.")
		player_chunk = Vector2.ZERO
	
	if body is RigidBody2D:
		body.set_sleeping(false)
	
	mutex.unlock()
	
	print(root.log_string, "ChunkManager: unregister_body_from_space — тело выведено из космической сцены: ", body.name if body else "unknown")

###____________________КОНЕЦ СКРИПТА____________________###
