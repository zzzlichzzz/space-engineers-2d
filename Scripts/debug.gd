###  СКРИПТ debug.gd

extends CanvasLayer

var debug_labels = []  # Список меток для отображения
var is_active = false
var marker_scene = preload("res://Debug/DebugMarker.tscn")  # Загружаем сцену маркера
var com_marker_scene = preload("res://Debug/DebugComMarker.tscn")
var markers = {}  # Словарь: объект -> маркер
var com_markers = {}  # Словарь: объект -> маркер центра масс
var chunk_manager : Node = null
var player_chunk = Vector2i(0,0)
var player_region = Vector2i(0,0)

#
#
#
#
func _ready() :
	
	# Собираем все метки из VBoxContainer
	for child in $Control/VBoxContainer.get_children():
		if child is Label:
			debug_labels.append(child)
			##print("Debug report: label найден :", child.name)
	visible = false
	#get_tree().debug_collisions_hint = false
	

#
#
#
#
func _input(event):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F1:
			visible = not visible
			is_active = visible
			
			#print ("видимость дебага:", visible)
			#print ("видимость коллизий:", get_tree().debug_collisions_hint)


#
#
#
#
func _process(_delta):
	#print ("is_active в начале _process:", is_active)
	#print ("видимость коллизий в начале _process:", get_tree().debug_collisions_hint)
	#call_deferred("update_collisions")
	if is_active and Global.root.has_node("game_world_scene"):
		update_debug_info()
		#get_tree().debug_collisions_hint = true
	else:
		# Если дебаг выключен, скрываем маркеры
		clear_markers()
		#get_tree().debug_collisions_hint = false
	#call_deferred("update_collisions")
	#print ("is_active в конце _process:", is_active)
	#print ("видимость коллизий в конце _process:", get_tree().debug_collisions_hint)

func update_collisions():
	get_tree().debug_collisions_hint = is_active


#
#
#
#
func update_debug_info():
	var objects_in_view = get_objects_in_view()  # Получаем объекты в пределах экрана
	#print("Debug report: функция update_debug_info активна")
	var player = Global.get_player() 
	chunk_manager = Global.chunk_manager
	player_chunk = chunk_manager.player_chunk
	player_region = chunk_manager.player_region
	# Отображаем информацию об игроке в первой метке
	if player and debug_labels.size() > 0:
		# ИЗМЕНЕНО: используем player_chunk и player_region вместо вычисления current_chunk
		var vel = player.get_effective_linear_velocity() if player.has_method("get_effective_linear_velocity") else player.linear_velocity
		var chunk_name = "Chunk_r%d_r%d_c%d_c%d" % [
			int(player_region.x), int(player_region.y), 
			int(player_chunk.x), int(player_chunk.y)
		]
		
		debug_labels[0].text = "Игрок:\n"
		debug_labels[0].text += "Позиция: " + str(player.global_position) + "\n"
		debug_labels[0].text += "Скорость: " + str(vel) + "\n"
		debug_labels[0].text += "Регион: " + str(player_region) + "\n"
		debug_labels[0].text += "Чанк: " + chunk_name + "\n"
	
	# Остальная часть без изменений
	for i in range(1, debug_labels.size()):
		if i - 1 < objects_in_view.size():
			var obj = objects_in_view[i - 1]
			#debug_labels[i].text += "Тип: " + ("asteroid" if obj.is_in_group("rigid_bodies") else "mob") + "\n"
			debug_labels[i].text = "Объект: " + obj.name + "\n"
			debug_labels[i].text += "Позиция: " + str(obj.global_position) + "\n"
			debug_labels[i].text += "Тайлов: " + str(obj.tile_count if "tile_count" in obj else "N/A") + "\n"
			debug_labels[i].text += "Масса: " + str(obj.mass if "mass" in obj else "N/A")
		else:
			debug_labels[i].text = ""  # Очищаем метку, если объектов меньше
			
	update_markers(objects_in_view) # Обновляем маркеры

#
#
#
#
func get_objects_in_view():
	var camera = get_viewport().get_camera_2d()
	if not camera:
		print("Debug report: камера не найдена")
		return []
	var viewport_size = Vector2(get_viewport().size)
	var viewport_rect = Rect2(camera.global_position - viewport_size / (2 * camera.zoom), viewport_size / camera.zoom)  # Область экрана
	var objects = get_tree().get_nodes_in_group("rigid_bodies")  # Все объекты (например, астероиды)
	var in_view = []
	#print("Все объекты в группе rigid_bodies:", objects)
	
	for obj in objects:
		var tile_map = obj.get_node("TileMapLayer")
		if not tile_map:
			continue
		var used_cells = tile_map.get_used_cells()
		if used_cells.size() > 0:
			var min_pos = Vector2(INF, INF)
			var max_pos = Vector2(-INF, -INF)
			for cell in used_cells:
				var cell_pos = tile_map.to_global(tile_map.map_to_local(cell))
				min_pos.x = min(min_pos.x, cell_pos.x)
				min_pos.y = min(min_pos.y, cell_pos.y)
				max_pos.x = max(max_pos.x, cell_pos.x)
				max_pos.y = max(max_pos.y, cell_pos.y)
			## Примерная область объекта (зависит от его размера)
			var obj_rect = Rect2(min_pos, max_pos - min_pos)
			if viewport_rect.intersects(obj_rect):
				in_view.append(obj)
				#print ("Debug report: объект на экране: ", obj.name)
	return in_view
	



func update_markers(objects_in_view: Array):
	
	#var viewport_size = Vector2(get_viewport().size)
	#var viewport_offset = viewport_size / 2  # Смещение для центра viewport’а
	var camera = get_viewport().get_camera_2d()
	var objects_to_remove = []
	
	if not camera:
		print("Debug report: камера не найдена")
		return
	
	## Удаляем маркеры для объектов, которые больше не видны
	
	for obj in markers.keys():
		if not objects_in_view.has(obj):
			objects_to_remove.append(obj)
	for obj in objects_to_remove:
		markers[obj].queue_free()
		markers.erase(obj)
		if com_markers.has(obj):
			com_markers[obj].queue_free()
			com_markers.erase(obj)
		
		
	for obj in objects_in_view:
		if not markers.has(obj):
			var marker = marker_scene.instantiate() 
			add_child(marker) # Создаём новый маркер
			markers[obj] = marker
			#print("Создан маркер для объекта:", obj.name)
			
		## Обновляем позицию маркера
		var marker = markers[obj]
		var viewport_size = Vector2(get_viewport().size)
		# Преобразуем глобальную позицию объекта в экранные координаты
		var screen_pos = (obj.global_position - camera.global_position) * camera.zoom + viewport_size / 2
		#var screen_pos = camera.get_screen_center_position() + (obj.global_position - camera.global_position) * camera.zoom
		##screen_pos /= zoom #на будущее - для добавления масштабирования камеры
		#screen_pos += viewport_offset
		marker.position = screen_pos		
		##print("позиция маркера для", obj.name, ":", marker.position)
		
		if not com_markers.has(obj):
			var com_marker = com_marker_scene.instantiate()
			add_child(com_marker)
			com_markers[obj] = com_marker
			##print("Создан маркер центра масс для объекта:", obj.name)
			
		var com_marker = com_markers[obj]
		#print("Локальный центр масс для", obj.name, ":", local_center_of_mass)
		if not obj.custom_center_of_mass:
			return
		var global_center_of_mass = obj.to_global(obj.custom_center_of_mass)
		#print("Глобальный центр масс для", obj.name, ":", global_center_of_mass)
		var com_screen_pos = (global_center_of_mass - camera.global_position) * camera.zoom + viewport_size / 2
		##com_screen_pos /= zoom #на будущее - для добавления масштабирования камеры
		com_marker.position = com_screen_pos
		#print("позиция маркера центра масс для", obj.name, ":", com_marker.position)

func clear_markers():
	# Удаляем все маркеры
	for marker in markers.values():
		marker.queue_free()
	for com_marker in com_markers.values():
		com_marker.queue_free()
	markers.clear()
	com_markers.clear()

###____________________КОНЕЦ СКРИПТА____________________###
