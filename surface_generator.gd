### surface_generator.gd — генератор примитивной поверхности планеты
### Создаёт сетку планетарных чанков 1000×1000.
### Пока каждый чанк — это просто цветной квадрат со случайным цветом на основе данных планеты.

extends Node

@onready var root = Global.root

var chunk_size: int = 1000
var map_width: float = 0.0
var map_height: float = 0.0

var chunks_grid: Array = []
var chunks_to_generate: Array = []   # очередь чанков для генерации
var generation_in_progress: bool = false
var chunks_per_frame: int = 1       # сколько чанков создавать за кадр (можно менять)


func generate_planet_surface(planet_data: Dictionary, width: float, height: float, p_chunk_size: int = 1000):
	map_width = width
	map_height = height
	chunk_size = p_chunk_size
	
	print(root.log_string, "SurfaceGenerator: Начинаем генерацию поверхности (батчами)...")
	
	_clear_previous_chunks()
	
	var chunks_x = int(ceil(map_width / chunk_size))
	var chunks_y = int(ceil(map_height / chunk_size))
	
	chunks_grid.clear()
	chunks_grid.resize(chunks_y)
	
	# Заполняем очередь на генерацию
	chunks_to_generate.clear()
	for y in range(chunks_y):
		chunks_grid[y] = []
		chunks_grid[y].resize(chunks_x)
		for x in range(chunks_x):
			chunks_to_generate.append({"x": x, "y": y, "planet_data": planet_data})
	
	generation_in_progress = true
	set_process(true)


func _process(delta):
	if not generation_in_progress or chunks_to_generate.is_empty():
		if generation_in_progress:
			generation_in_progress = false
			set_process(false)
			print(root.log_string, "SurfaceGenerator: Генерация поверхности завершена. Чанков: ", chunks_grid.size() * chunks_grid[0].size())
		return
	
	var processed = 0
	while processed < chunks_per_frame and chunks_to_generate.size() > 0:
		var task = chunks_to_generate.pop_front()
		var chunk = _create_planet_chunk(task.x, task.y, 0, 0, task.planet_data)
		add_child(chunk)
		chunks_grid[task.y][task.x] = chunk
		processed += 1


func _clear_previous_chunks():
	for child in get_children():
		if child.name.begins_with("PlanetChunk_"):
			child.queue_free()


func _create_planet_chunk(chunk_x: int, chunk_y: int, total_x: int, total_y: int, planet_data: Dictionary) -> Node2D:
	var chunk = Node2D.new()
	chunk.name = "PlanetChunk_%d_%d" % [chunk_x, chunk_y]
	chunk.position = Vector2(chunk_x * chunk_size, chunk_y * chunk_size)
	
	var color_rect = ColorRect.new()
	color_rect.name = "Visual"
	color_rect.size = Vector2(chunk_size, chunk_size)
	
	var hue = planet_data.get("hue", 0.35)
	var rand_val = (chunk_x * 0.09 + chunk_y * 0.11) * 0.6
	var final_hue = fmod(hue + rand_val, 1.0)
	
	var color = Color.from_hsv(final_hue, 0.55 + randf() * 0.35, 0.45 + randf() * 0.45, 1.0)
	color_rect.color = color
	chunk.add_child(color_rect)
	
	var border = ReferenceRect.new()
	border.size = Vector2(chunk_size, chunk_size)
	border.border_color = Color(0.15, 0.15, 0.15, 0.7)
	border.border_width = 2
	chunk.add_child(border)
	
	return chunk


func get_chunk_at_world_pos(world_pos: Vector2) -> Node2D:
	var cx = int(floor(world_pos.x / chunk_size))
	var cy = int(floor(world_pos.y / chunk_size))
	if cy >= 0 and cy < chunks_grid.size() and cx >= 0 and cx < chunks_grid[cy].size():
		return chunks_grid[cy][cx]
	return null


# Заготовка на будущее (обновление видимых чанков вокруг игрока)
func update_visible_chunks(around_position: Vector2, render_distance: int = 2):
	pass

###____________________КОНЕЦ СКРИПТА____________________###
