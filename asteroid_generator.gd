### asteroid_generator.gd - скрипт генератора формы, прикреплённый к узлу AsteroidGenerator (дочерний от tiled_body_scene) ###
extends Node

var root = Global.root

var parent: RigidBody2D = null
var tile_map: TileMapLayer = null
var tile_health: Dictionary = {}  # Хранит здоровье каждого тайла (ключ: Vector2i, значение: float)
var default_tile_health: float = 100.0
var tile_size: Vector2 = Vector2.ZERO
var player: Node2D = null

const NEIGHBORS = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
var yield_count = 60 #количество обработок за шаг чтобы не лагало

var flag_ready = false


func _ready():
	pass

func _process(_delta):
	if flag_ready == true:
		return
		
		
	if not player or not is_instance_valid(player):
		#print(root.log_string, "asteroid_generator: _process: Player не найден в  Global, повторяю запрос...")
		player = Global.get_player()
		if not player or not is_instance_valid(player):
			print(root.log_string, "WARNING! asteroid_generator: _process: игрок не найден!")
			return

	if owner == player.owner:
		print(root.log_string, "asteroid_generator: _process: игрок в одном чанке с незавершенным астероидом! ускоряем генерацию!")
		yield_count = 300
	else:
		yield_count = 30
	pass


func generate_random_shape(tile_count: int) -> void:
	# await ready - УДАЛЕНО: это не требовалось, т.к. вызов теперь после _ready
	#print("asteroid_generator: generate_random_shape: начинаем генерацию астероида...")
	parent = get_parent()
	
	#if not parent.is_node_ready():
		#await parent.ready
	tile_map = parent.tile_map
	tile_health = parent.tile_health
	default_tile_health = parent.default_tile_health
	tile_size = parent.tile_size
	
	
	# if parent.is_restored: УДАЛЕНО: проверка перемещена в _ready tiled_body_scene
		# print("asteroid_generator: generate_random_shape: астероид восстановлен, отменяем генерацию")
		# return
	if not tile_map:
		#print(root.log_string, "asteroid_generator: generate_random_shape: tile_map пуст!")
		tile_map = parent.get_node("TileMapLayer")
		if not tile_map:
			print(root.log_string, "asteroid_generator: generate_random_shape: tile_map всё ещё null после ожидания!")
			return
	
	#print(root.log_string, "asteroid_generator: generate_random_shape: меняем имя астероиду ", parent.name) 
	parent.name = "generated_asteroid"+ str(randi())
	#print(root.log_string, "asteroid_generator: generate_random_shape: новое имя: ", parent.name) 
	#Используем Dictionary как set для быстрого поиска (O(1) вместо O(N) в Array.has())
	var cells_set: Dictionary = {}
	var cells = []
	var filled_cells = []
	var center = Vector2i(0, 0)
	var radius = int(sqrt(tile_count / PI)) + 1  # Примерный радиус для ядра
	
	# Task queue for asynchronous processing
	var tasks = []
	
	# Шаг 1: Генерация цельного ядра
	
	tasks.append(func():
		#var start_time_1 = Time.get_ticks_msec()
		#print(root.log_string, "Начинаем генерацию астероида ", parent.name, "Шаг 1")
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				var cell = Vector2i(x, y)
				if center.distance_to(cell) <= radius:
					cells_set[cell] = true
				if (x * y) % yield_count == 0:
					await get_tree().create_timer(0.0).timeout  # Yield to next frame
		#print(root.log_string, "Шаг 1 для ", parent.name, " выполнен за ", Time.get_ticks_msec() - start_time_1, " ms")
		return cells_set
	)
	
	# Шаг 2: Добавление неровностей на поверхности
	tasks.append(func():
		#var start_time_2 = Time.get_ticks_msec()
		#print(root.log_string, "Начинаем генерацию астероида ", parent.name, "Шаг 2")
		#Кэшируем edge_cells как Dictionary для O(1) операций, и обновляем инкрементально вместо полного пересчета каждый раз
		var edge_cells_set: Dictionary = get_edge_cells(cells_set)
		for i in range(tile_count * 2):
			if edge_cells_set.size() > 0:
				var edge_cells_array = edge_cells_set.keys()
				var random_edge = edge_cells_array[randi() % edge_cells_array.size()]
				var neighbors = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
				var offset = neighbors[randi() % neighbors.size()]
				var new_cell = random_edge + offset
				if not cells_set.has(new_cell):
					cells_set[new_cell] = true
					
					
					#Инкрементальное обновление edge_cells_set
					#Удаляем new_cell если он был в edge (но он новый, так что нет), добавляем если стал edge
					update_edge_cells_after_add(new_cell, cells_set, edge_cells_set)
					# Проверяем соседей random_edge, возможно удалить если больше не edge
					update_edge_cells_after_add(random_edge, cells_set, edge_cells_set)
					#edge_cells = get_edge_cells(cells)  # Обновляем граничные клетки
				
				
				if i % yield_count == 0:  # Yield every 10 iterations
					await get_tree().create_timer(0.0).timeout
		#print(root.log_string, "Шаг 2 для ", parent.name, " выполнен за ", Time.get_ticks_msec() - start_time_2, " ms")
		return cells
		)
	
	# Шаг 3: Сглаживание поверхности
	tasks.append(func():
		#var start_time_3 = Time.get_ticks_msec()
		#print(root.log_string, "Начинаем генерацию астероида ", parent.name, "Шаг 3")
		var potential_cells = get_neighbor_cells(cells_set.keys())
		filled_cells = []
		for cell in potential_cells:
			var count = 0
			for offset in NEIGHBORS:
				if cells_set.has(cell + offset):
					count += 1
			if count >= 3:
				filled_cells.append(cell)
			if potential_cells.find(cell) % yield_count == 0:
				await get_tree().create_timer(0.0).timeout
		#print(root.log_string, "Шаг 3 для ", parent.name, " выполнен за ", Time.get_ticks_msec() - start_time_3, " ms")
		return filled_cells
	)
	
	# Шаг 4: Set tiles
	
	
	tasks.append(func():
		#var start_time_4 = Time.get_ticks_msec()
		#print(root.log_string, "Начинаем генерацию астероида ", parent.name, "Шаг 4")
		for cell in filled_cells:
			cells_set[cell] = true
		var all_cells = cells_set.keys()
		
		for cell in all_cells:
			var atlas_coords = Vector2i(1, 1)
			tile_map.set_cell(cell, 0, atlas_coords)
			if all_cells.find(cell) % yield_count == 0:
				await get_tree().create_timer(0.0).timeout
		#print(root.log_string, "Шаг 4 для ", parent.name, " выполнен за ", Time.get_ticks_msec() - start_time_4, " ms")
		return all_cells
		)
	
	# Шаг 5: Обновление коллизий и массы
	tasks.append(func():
		#var start_time_5 = Time.get_ticks_msec()
		#print(root.log_string, "Начинаем генерацию астероида ", parent.name, " Шаг 5")
		parent.tile_count = cells_set.size()  # Include smoothed cells
		
		# Инициализируем здоровье для всех тайлов
		var used_cells = tile_map.get_used_cells()
		for cell in used_cells:
			tile_health[cell] = default_tile_health
		
		parent.call_deferred("split_into_clusters")
		#print(root.log_string, "Шаг 5 для ", parent.name, " выполнен за ", Time.get_ticks_msec() - start_time_5, " ms")
		)
	
	# Process tasks asynchronously
	for task in tasks:
		var result = await task.call()
		if result is Dictionary:
			cells_set = result
		elif result is Array:  # Store filled_cells from smoothing task
			if task == tasks[2]:
				filled_cells = result
			elif task == tasks[3]:
				pass  # Не нужно, так как уже обновили в шаге 4
		#await get_tree().create_timer(0.0).timeout  # Yield between tasks
	print(root.log_string, "asteroid_generator: generate_random_shape: завершена генерация астероида: ", parent.name, "Позиция: x ", parent.global_position.x,", y ", parent.global_position.y )
	#print(root.log_string, "asteroid_generator: generate_random_shape: коллизия и маска астероида: ", parent.collision_layer, ", ", parent.collision_mask)
	
	if parent.get_meta("is_ghost", false):
		var data = parent.get_meta("associated_data")
		if data:
			data["tiles"] = tile_map.get_used_cells()
			data["tile_count"] = tile_map.get_used_cells().size()
	
	
	flag_ready = true








# Вспомогательная функция для поиска граничных клеток
func get_edge_cells(cells_set: Dictionary) -> Dictionary:
	var edge_cells_set: Dictionary = {}
	for cell in cells_set:
		var neighbors = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for offset in neighbors:
			var neighbor = cell + offset
			if not cells_set.has(neighbor):
				edge_cells_set[cell] = true
				break
	return edge_cells_set


#Для инкрементального обновления edge_cells_set после добавления новой клетки
func update_edge_cells_after_add(new_cell: Vector2i, cells_set: Dictionary, edge_cells_set: Dictionary) -> void:
	# Проверяем, является ли new_cell теперь edge
	var neighbors = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var is_edge = false
	for offset in neighbors:
		var neighbor = new_cell + offset
		if not cells_set.has(neighbor):
			is_edge = true
			break
	if is_edge:
		edge_cells_set[new_cell] = true
	else:
		edge_cells_set.erase(new_cell)  # Если был, но теперь не edge
	
	# Обновляем соседей new_cell: они могут стать/перестать быть edge
	for offset in neighbors:
		var neighbor = new_cell + offset
		if cells_set.has(neighbor):
			var neighbor_is_edge = false
			for n_offset in neighbors:
				var n_neighbor = neighbor + n_offset
				if not cells_set.has(n_neighbor):
					neighbor_is_edge = true
					break
			if neighbor_is_edge:
				edge_cells_set[neighbor] = true
			else:
				edge_cells_set.erase(neighbor)

func get_neighbor_cells(cells: Array):
	# Находим соседние незанятые ячейки
	var neighbors: Array = []
	for cell in cells:
		for offset in NEIGHBORS:
			var neighbor = cell + offset
			if not neighbor in cells and not neighbor in neighbors:
				neighbors.append(neighbor)
	return neighbors

###____________________КОНЕЦ СКРИПТА____________________###
