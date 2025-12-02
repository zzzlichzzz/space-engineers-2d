### скрипт tiled_body_scene - основной скрипт для всех динамических объектов с системой тайлов (астероиды, корабли и т.д.) ###
extends RigidBody2D 

@onready var root = Global.root
@onready var game_world_scene = Global.root.get_node("game_world_scene")
@onready var chunk_manager = game_world_scene.get_node("ChunkManager")
@onready var previous_position = position
@onready var ast_generator = null

var on_planet  = false
var in_warp = false



var tile_map = null
var mass_per_tile: float = 1000.0
var tile_size: Vector2  # Размер тайла
var tile_count = null
var custom_center_of_mass = null
var custom_center_of_mass_global = null
var chunk_size = Global.chunk_size

var player: Node2D = null
var is_restored: bool = false  # Флаг для восстановленных астероидов
var need_generate: bool = false  # Флаг для новых астероидов, требующих генерации (новое)
var saved_tiles: Array = []  # Для хранения tiles при восстановлении (новое)
var is_generating = false
var item_scene = preload("res://item_scene.tscn")

var tile_health: Dictionary = {}  # Хранит здоровье каждого тайла (ключ: Vector2i, значение: float)
var default_tile_health: float = 100.0  # Базовое здоровье тайла

var proximity_area: Area2D = null  # Для мониторинга близости
var collision_shapes: Array = []  # Массив для хранения сгенерированных shapes
var collisions_enabled: bool = false  # Флаг для отслеживания состояния коллизий

signal tile_destroyed(tile_type: int)
signal node_ready
var _is_ready: bool = false

#
#
#
#
#
func _ready():
	print(root.log_string, "tiled_body_scene: _ready: спавним астероид...")
	gravity_scale = 0 # Отключаем гравитацию
	linear_damp = 0.01
	angular_damp = 0.01
	
	tile_map = TileMapLayer.new()
	tile_map.name = "TileMapLayer"
	add_child(tile_map)
	
	var tile_set = preload("res://tile_sets/tile_set_basalt.tres")
	var layer_count = null
	if tile_set:
		
		layer_count = tile_set.get_custom_data_layers_count()
		tile_set.add_custom_data_layer(layer_count)
		var drop_item_layer = layer_count
		tile_set.set_custom_data_layer_name(drop_item_layer, "drop_item")
		tile_set.set_custom_data_layer_type(drop_item_layer, TYPE_STRING)
		

		layer_count = tile_set.get_custom_data_layers_count()
		tile_set.add_custom_data_layer(layer_count)
		var tile_health_layer = layer_count
		tile_set.set_custom_data_layer_name(tile_health_layer, "tile_health")
		tile_set.set_custom_data_layer_type(tile_health_layer, TYPE_FLOAT)
		
		
		
		
		
		var source_id = 0  # Предполагаем, что все тайлы используют source_id = 0
		if tile_set.get_source(source_id) is TileSetAtlasSource:
			var atlas_source: TileSetAtlasSource = tile_set.get_source(source_id)
			for i in atlas_source.get_tiles_count():
				var tile_id: Vector2i = atlas_source.get_tile_id(i)
				var tile_data: TileData = atlas_source.get_tile_data(tile_id, 0)  # alternative_id = 0
				if tile_data:
					tile_data.set_custom_data("drop_item", "basalt")
				else:
					# Если tile_data отсутствует, создаём его (на случай пустых тайлов)
					var new_tile = TileData.new()
					new_tile.set_custom_data("drop_item", "basalt")
					atlas_source.set_tile_data(tile_id, 0, new_tile)
		
	
	
	tile_map.tile_set = tile_set
	if not tile_map.tile_set:
		print(root.log_string, "tiled_body_scene: _ready: Ошибка: TileSet не задан в TileMapLayer!")
		queue_free()
		return

	
	var parent = get_parent()
	add_to_group("rigid_bodies")	
	tile_map.collision_enabled = false # Отключаем статические коллизии TileMapLayer
	tile_size = tile_map.tile_set.tile_size # Получаем размер тайла из TileSet

	#если тело не создается с нуля, а восстанавливается при загрузке, у него сразу есть узел зоны близости
	if proximity_area:
		for b in proximity_area.get_overlapping_bodies():
			if b.is_in_group("players") or b.is_in_group("mobs") or b.is_in_group("rigid_bodies") or b.is_in_group("items"):
				_on_proximity_entered(b)
				print(root.log_string, "Tiled_body_scene: _ready: тело заспавнено рядом с другим телом")
	

	
	#запускаем генерацию или восстановление после полной готовности
	if is_restored:
		restore_tiles(saved_tiles)
	elif need_generate:
		generate_random_shape(tile_count)
	_is_ready = true
	node_ready.emit()



func ensure_ready() -> void:
	if _is_ready:
		return
	if not is_inside_tree():
		await tree_entered
	await node_ready




func _on_proximity_entered(body: Node2D):
	if body == self:
		return

	# Активируем детальные коллизии при приближении
	if body.is_in_group("rigid_bodies") or body.is_in_group("mobs") or body.is_in_group("items") or body.is_in_group("players") or body == player:  # Фильтр на релевантные тела
		if not collisions_enabled:  # Проверяем, не включены ли уже коллизии
			toggle_collisions(true)
			collisions_enabled = true
			#print("tiled_body_scene: _on_proximity_entered: Proximity entered by: ", body.name,
			#		" - Enabling collisions for ", name, ", overlapping bodies: ", proximity_area.get_overlapping_bodies())
					
					
func _on_proximity_exited(body: Node2D):
	if body == self:
		return
	# Деактивируем, если нет других тел в area
	if body.is_in_group("rigid_bodies") or body.is_in_group("mobs") or body.is_in_group("items") or body.is_in_group("players") or body == player:
		var overlapping = proximity_area.get_overlapping_bodies()
		var has_relevant_bodies = false
		for body_body in overlapping:
			if (body_body.is_in_group("rigid_bodies") or body_body.is_in_group("mobs") or body_body == player) and body_body != self:
				has_relevant_bodies = true
				break
		#print("tiled_body_scene: _on_proximity_exited: Proximity exited by: ", body.name, ", overlapping bodies: ", overlapping,
		#		", global_position: ", global_position, ", proximity_area position: ", proximity_area.global_position)
		if not has_relevant_bodies:
			toggle_collisions(false)
			collisions_enabled = false
			#print("tiled_body_scene: _on_proximity_exited: No more overlapping bodies - Disabling collisions for ", name)
		#else:
			#print("tiled_body_scene: _on_proximity_exited: Relevant bodies still overlapping: ", overlapping)
					
					
func toggle_collisions(enable: bool):
	if not collisions_enabled == enable:
		for shape in collision_shapes:
			shape.disabled = not enable
			#print("tiled_body_scene: toggle_collisions: Setting CollisionShape2D ", shape.name, " disabled to ", shape.disabled)
		collisions_enabled = enable
		
	#print("tiled_body_scene: toggle_collisions: Toggling collisions to ", enable, " for ", name, ", collision layer: ", collision_layer, ", collision mask: ", collision_mask)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, global_transform)
	#print("tiled_body_scene: toggle_collisions:  collisions_enabled currently: ", collisions_enabled)


#
#
#
func _physics_process(_delta):
	if not _is_ready or not tile_map:  # Ждём полной готовности (синхронная проверка, без await, чтобы не нарушать процесс)
		return
	if not player:
		player = Global.get_player()
		return
	if player and is_instance_valid(player):
		var distance_to_player = global_position.distance_to(player.global_position)
		var max_distance = chunk_manager.chunk_size * (chunk_manager.render_distance + 1)
		if distance_to_player > max_distance:
			set_sleeping(true)
			return
		else:
			if sleeping:
				set_sleeping(false)

#
#
#
func generate_random_shape(tile_count: int) -> void:
	await ensure_ready()
	
	is_generating = true
	ast_generator = $AsteroidGenerator
	#print("tiled_body_scene: generate_random_shape: начинаем генерацию астероида...")
	await ast_generator.generate_random_shape(tile_count)
	if not ast_generator:
		print("WARNING! tiled_body_scene: generate_random_shape: ast_generator не найден!")
		queue_free()
		return
	
	is_generating = false
	if not tile_map:
		print("WARNING! tiled_body_scene: generate_random_shape: tile_map не найден после генерации!")
		queue_free()
		return
	if tile_map.get_used_cells().size() == 0:
		print("WARNING! tiled_body_scene: generate_random_shape: tile_map пуст после генерации!")
		queue_free()
		return
	update_collisions()
	
		# Проверка близких тел после генерации
	if proximity_area and proximity_area.get_overlapping_bodies().size() == 0:
		toggle_collisions(false)
		collisions_enabled = false
	#	print("tiled_body_scene: generate_random_shape: No nearby bodies detected - disabling collisions for ", name)
	#else: print("tiled_body_scene: generate_random_shape: найдены коллизии после генерации:,", proximity_area.get_overlapping_bodies())
	#print("tiled_body_scene: generate_random_shape:  collisions_enabled currently: ", collisions_enabled)

#
#
#
func split_into_clusters():
	await ensure_ready()
	var parent = get_parent()
	var used_cells = tile_map.get_used_cells()  # Получаем все ячейки с тайлами
	if used_cells.size() == 0:
		print (root.log_string, "WARNING! Tiled_body_scene: split_into_clusters: все клетки пустые!")
		queue_free() # Удаляем объект, если нет тайлов
		return
		
	var clusters = []
	var visited = []
	
	# Находим все кластеры с помощью Flood Fill
	for cell in used_cells:
		if cell in visited:
			continue
		var cluster = flood_fill(cell, used_cells, visited)
		if cluster.size() > 0:
			clusters.append(cluster)
			
	# Если кластер только один, ничего не делаем
	if clusters.size() <= 1:
		#print ("Tiled_body_scene: split_into_clusters: обновляем коллизию для единичного кластера у ", name)
		update_collisions()  # Обновляем коллизии даже для одного кластера
		return
		##print ("Rigid body report: астероид цельный")

	##print("Rigid body report: Найдено кластеров: ", clusters.size())
	
	# Создаём новый RigidBody2D для каждого кластера
	var old_health = tile_health.duplicate()  # Копируем здоровье перед разделением


	var first_cluster = true
	for cluster in clusters:
		if cluster.size() == 0:
			continue
			
		if first_cluster: # Первый кластер оставляем в текущем RigidBody2D
			tile_map.clear()
			var new_health = {}
			for cell in cluster:
				var atlas_coords = Vector2i(1, 1)
				tile_map.set_cell(cell, 0, atlas_coords)
				new_health[cell] = old_health.get(cell, default_tile_health)
			tile_health = new_health
			tile_count = tile_map.get_used_cells().size()
			update_collisions()
			#set_sleeping(false)
			first_cluster = false
			
		else:
			## Создаём новый RigidBody2D для остальных кластеров
			var new_body = duplicate()
			new_body.tile_count = cluster.size()
			new_body.position = position
			new_body.linear_velocity = linear_velocity
			new_body.angular_velocity = angular_velocity
			new_body.need_generate = false
			new_body.is_restored = false
			parent.add_child(new_body) 
			#print("Tiled_body_scene: split_into_clusters: Новый кластер добавлен в ", parent.name)
			new_body.tile_map.clear() #очищаем старые тайлы
			var new_body_health = {}

			#создаем новые тайлы
			for cell in cluster:
				#var relative_cell = cell - center_cell
				var atlas_coords = Vector2i(1, 1)
				new_body.tile_map.set_cell(cell, 0, atlas_coords)
				new_body_health[cell] = old_health.get(cell, default_tile_health)
				#print("Устанавливаем ячейку ", relative_cell, " для оригинальной ячейки ", cell)

			for child in new_body.get_children():
				if child is Area2D:
					child.queue_free()
					#print("Tiled_body_scene: split_into_clusters: proximity_area нового тела удалена")
					#new_body.proximity_area = child
					#print("Tiled_body_scene: split_into_clusters: proximity_area задана новому телу")
					break
			new_body.tile_health = new_body_health
			#new_body.collision_shapes.clear()
			#new_body.collisions_enabled = false
			new_body.tile_count = new_body.tile_map.get_used_cells().size()
			#new_body.set_sleeping(false)
			new_body.update_collisions()

#
#
#
#
func flood_fill(start_cell: Vector2i, used_cells: Array, visited: Array) -> Array:
	var cluster = []
	var to_visit = [start_cell]
	visited.append(start_cell)
	
	while to_visit.size() > 0:
		var cell = to_visit.pop_front()
		cluster.append(cell)
		
		var neighbors = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for offset in neighbors:
			var neighbor = cell + offset
			if neighbor in used_cells and not neighbor in visited:
				to_visit.append(neighbor)
				visited.append(neighbor)
				
	return cluster



func merge_polygons(polygons: Array) -> Array:
	var polygons_to_remove = []
	var index_to_remove = {}
	var max_iter = 1000
	var iter = 0
	
	while true:
		polygons_to_remove = []
		index_to_remove = {}
		
		for i in polygons.size():
			if index_to_remove.get(i, false):
				continue
			var a = polygons[i]
			
			for j in range(i + 1, polygons.size()):
				if index_to_remove.get(j, false):
					continue
				var b = polygons[j]
				
				var merged = Geometry2D.merge_polygons(a, b)
				if merged.size() == 1:
					polygons[j] = merged[0]
					polygons_to_remove.append(a)
					index_to_remove[i] = true
					break
		
		if polygons_to_remove.is_empty():
			break
		
		for poly in polygons_to_remove:
			var idx = polygons.find(poly)
			if idx != -1:
				polygons.remove_at(idx)
		
		iter += 1
		
	if iter >= max_iter:
		print(root.log_string, "WARNING! tiled_body_scene: merge_polygons: Достигнут лимит итераций — возможны несмёрженные polygons")
	return polygons



#region Коллизии и пересчет



func update_collisions():
	await ensure_ready()
	# Очищаем старые shapes
	for shape in collision_shapes:
		shape.queue_free()
	collision_shapes.clear()
	# Генерируем новые
	if tile_map.get_used_cells().size() > 0:
		sync_position()
		create_collision()
		calculate_mass()
		
		
		if not proximity_area:
			#print("tiled_body_scene: update_collisions: ошибка обновления: proximity_area не найдена")
			create_proximity_area()
		else:
			proximity_area.position = custom_center_of_mass
			proximity_area.get_child(0).shape.radius = calculate_bounding_radius()
			#print("tiled_body_scene: update_collisions: ошибка обновления: custom_center_of_mass не найден")
			#print("tiled_body_scene: update_collisions: Updated proximity area for ", name, ", position: ", proximity_area.position, ", radius: ", proximity_area.get_child(0).shape.radius)

			proximity_area.collision_layer = 1
			proximity_area.collision_mask = 1
			#print("tiled_body_scene: update_collisions: Updated proximity area for ", name,
			#		", position: ", proximity_area.position, ", radius: ", proximity_area.get_child(0).shape.radius,
			#		", signals: ", proximity_area.body_entered.get_connections())
		# Синхронизируем физическое состояние
	else:
		print(root.log_string, "tiled_body_scene: update_collisions: ошибка обновления в ", self.name, ": tile_map пуст!", "Позиция: x ", global_position.x,", y ", global_position.y )
		queue_free()
		return
#		print("WARNING! tiled_body_scene: update_collisions: критическая ошибка обновления: tile_map все еще пуст!")
		


func sync_position():
	# Пересчитываем центр масс
	var new_center_of_mass = calculate_center_of_mass() #центр в локальных координактах тела - он же локальный вектор смещения относительно центра тела
	var global_offset = to_global(new_center_of_mass) - global_position #вектор смещения в глобальных координатах
	position += global_offset
	tile_map.position -= new_center_of_mass #КОЛЛИЗИИ ЭТО ДОЧЕРНИЕ ТЕЛА ТАЙЛМАПА, ОНИ ПЕРЕМЕЩАЮТСЯ ВМЕСТЕ С НИМ
	
	# Синхронизируем физическое состояние
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, global_transform)


#### рассчитываем массу объекта
func calculate_mass(): #подфункция update_collisions
	var _tile_count = tile_map.get_used_cells().size()
	if _tile_count == 0:
		print(root.log_string, "WARNING! Tiled_body_scene: calculate_mass: tile_map не содержит ячеек для ", name)
		return
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, global_transform)
	mass = _tile_count * mass_per_tile
	custom_center_of_mass = calculate_center_of_mass()
	custom_center_of_mass_global = to_global(custom_center_of_mass)





### рассчитываем центр масс объекта
func calculate_center_of_mass() -> Vector2: #подфункция calculate_mass
	var used_cells = tile_map.get_used_cells()  # Получаем все занятые ячейки
	if used_cells.size() == 0:
		print (root.log_string, "WARNING! Tiled_body_scene: calculate_center_of_mass: тело не имеет тайлов!")
		return Vector2.ZERO
		
	var sum = Vector2.ZERO
	for cell in used_cells:
		var local_pos = tile_map.position + tile_map.map_to_local(cell)  # Локальная позиция тайла
		# print("Ячейка: ", cell, " -> Локальная позиция: ", local_pos)
		sum += local_pos
	var center = sum / used_cells.size()
	#print("Сумма позиций: ", sum, " Количество ячеек: ", used_cells.size())
	#print("func calculate_center_of_mass() : sum / used_cells.size(): ", center )
	return center  # Средняя позиция — центр масс




func create_collision(): #подфункция update_collisions
	if not tile_map: return
	
	var used_cells = tile_map.get_used_cells()
	if used_cells.is_empty():
		print(root.log_string, "WARNING! Tiled_body_scene: create_collision: Нет ячеек для создания коллизий в ", name)
		queue_free()
		return
	
	# Удаляем старые коллизии
	for child in get_children():
		if child is CollisionShape2D and not child.get_parent() is Area2D:  # Исключаем proximity shape
			child.queue_free()
	
	# Очищаем collision_shapes
	collision_shapes.clear()
	
	# Создаём polygons для каждого тайла (как rects)
	var polygons = []
	for cell in used_cells:
		var x = cell.x
		var y = cell.y
		var tile_offset = tile_map.position
		var points = [
			tile_offset + Vector2(x * tile_size.x, y * tile_size.y),
			tile_offset + Vector2((x + 1) * tile_size.x, y * tile_size.y),
			tile_offset + Vector2((x + 1) * tile_size.x, (y + 1) * tile_size.y),
			tile_offset + Vector2(x * tile_size.x, (y + 1) * tile_size.y)
		]
		polygons.append(points)
	
	# Мержим polygons в минимальное количество
	var merged_polygons = merge_polygons(polygons)
	
	# Для каждого merged, decomposим на convex и добавляем CollisionShape2D
	for poly in merged_polygons:
		var convex_parts = Geometry2D.decompose_polygon_in_convex(poly)
		for convex in convex_parts:
			var shape = ConvexPolygonShape2D.new()
			shape.points = convex  # Используем points вместо polygon
			var collision_shape = CollisionShape2D.new()
			collision_shape.shape = shape
			add_child(collision_shape)
			collision_shapes.append(collision_shape)  # Сохраняем для toggle_collisions
	#print(root.log_string, "tiled_body_scene: create_collision: добавляем коллизии для ", name, ", слой: ", collision_layer, ", маска: ", collision_mask)





func create_proximity_area(): #подфункция update_collisions
	if proximity_area:
		#print("tiled_body_scene: create_proximity_area: proximity_area найдена, удаляем: ", proximity_area.name)
		proximity_area.queue_free()
	#else: print("tiled_body_scene: create_proximity_area:  proximity_area не найдена, создаем новую")
	proximity_area = Area2D.new()
	var proximity_shape = CollisionShape2D.new()
	proximity_shape.shape = CircleShape2D.new()
	proximity_shape.shape.radius = calculate_bounding_radius()
	proximity_area.add_child(proximity_shape)
	add_child(proximity_area)
	proximity_area.body_entered.connect(_on_proximity_entered)
	proximity_area.body_exited.connect(_on_proximity_exited)
	proximity_area.collision_layer = 1
	proximity_area.collision_mask = 1
	
	# Устанавливаем позицию только после расчета центра масс
	if tile_map and tile_map.get_used_cells().size() > 0:
		proximity_area.position = custom_center_of_mass
	else:
		proximity_area.position = Vector2.ZERO
	#print("tiled_body_scene: setup_proximity_area: Proximity area setup for ", name, " at position: ", proximity_area.position)
	
	for b in proximity_area.get_overlapping_bodies():
		if b.is_in_group("players"):
			_on_proximity_entered(b)
			print(root.log_string, "Tiled_body_scene: _ready: тело заспавнено рядом с игроком")




func calculate_bounding_radius() -> float: #подфункция create_proximity_area
	# Простой расчет: max расстояние от центра до края тайлов
	var used_cells = tile_map.get_used_cells()
	if used_cells.is_empty():
		return 0.0
	var center = custom_center_of_mass
	var max_dist = 0.0
	for cell in used_cells:
		var cell_pos = tile_map.position + tile_map.map_to_local(cell)
		var dist = center.distance_to(cell_pos) + tile_size.x / 2.0  # + половина тайла для safety
		if dist > max_dist:
			max_dist = dist
	return max_dist * 1.3  # +30% buffer
	
	
	
	
#endregion
#
#
#
#
#
func restore_tiles(tiles: Array):
	await ensure_ready()
	if not tile_map:
		tile_map = $TileMapLayer
		if not tile_map:
			#print(root.log_string, "WARNING! tiled_body_scene: restore_tiles: tile_map все еще null!")
			#print("Путь к узлу: ", get_path())
			#print("Дочерние узлы: ", get_children())
			return
			
			
	tile_map.clear()  # Очищаем текущую карту перед восстановлением
	tile_health.clear()  # Очищаем здоровье перед восстановлением
	for cell in tiles:
		tile_map.set_cell(cell, 0, Vector2i(1, 1))  # Восстанавливаем тайлы
		tile_health[cell] = default_tile_health  # Инициализируем здоровье для восстановленных тайлов
	#var restored_count = tile_map.get_used_cells().size()
	#print("tiled_body_scene: restore_tiles: восстановлено ", tiles.size(), " тайлов, применено: ", restored_count, " для ", name)
	update_collisions()  # ВАЖНО: убрано call_deferred, т.к. теперь после _ready
	#print("tiled_body_scene: restore_tiles: восстановлено ", tiles.size(), " тайлов для ", name, ", коллизии обновлены")


#region разрушение тайлов
#
#
#
#
##### метод для добычи тайла
func destroy_tiles(cells_to_destroy: Array, damage: float = 0.0):
	await ensure_ready()
	if not tile_map or cells_to_destroy.size() == 0:
		return
	#print(root.log_string, "tiled_body_scene: destroy_tiles: Добываем тайл: ", cells_to_destroy)


	# Здесь можно добавить эффект частиц
	
	var _flag_tile_destroyed = false
	for cell in cells_to_destroy:
		var tile_data = tile_map.get_cell_tile_data(cell)
		if tile_data and tile_health.has(cell):
			tile_health[cell] -= damage
			#print("Tile at ", cell, " health after: ", tile_health[cell])



			if tile_health[cell] <= 0:
				_flag_tile_destroyed = true  # Устанавливаем флаг
				var tile_local_pos = tile_map.map_to_local(cell)  # Получаем локальную позицию тайла относительно RigidBody2D
				var tile_offset_in_rb = tile_map.position + tile_local_pos  # Полный offset тайла относительно RigidBody2D
				var tile_pos_in_rb_rotated = tile_offset_in_rb.rotated(rotation)  # Вращаем offset
				var tile_global_pos = global_position + tile_pos_in_rb_rotated
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Глобальная позиция тайла: ", tile_map.to_global(tile_local_pos))
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Позиция астероида: ", position)
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Позиция TileMapLayer: ", tile_map.position)
				var dropped_item = tile_data.get_custom_data("drop_item") #находим имя выпадающего предмета
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Уничтожен тайл с выпадением ", dropped_item)

				## Создаем выпадающий предмет
				var item_instance = item_scene.instantiate()
				item_instance.configure_item_type(Item.Type.RESOURCE, dropped_item)
				item_instance.linear_velocity = linear_velocity
				game_world_scene.add_child(item_instance)
				item_instance.global_position = tile_global_pos
				tile_map.set_cell(cell, -1)  # -1 означает удаление тайла
				tile_health.erase(cell)
				emit_signal("tile_destroyed", 1)
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Предмет ", dropped_item, "заспавнен в позиции: ", item_instance.global_position)

	var used_cells = tile_map.get_used_cells()
	#print(root.log_string, "Оставшиеся тайлы: ", used_cells.size(), " ячеек: ", used_cells)
	if used_cells.size() == 0:
		#print(root.log_string, "Все тайлы удалены, удаляем объект")
		queue_free()  # Удаляем RigidBody2D
		return
	
	if _flag_tile_destroyed: 
		update_collision_after_destruction() # Обновляем коллизии и проверяем на разламывание
	#else:
		#print(root.log_string, "tiled_body_scene: destroy_tiles: Damage applied, no tile destroyed - skipping collision update for ", name)

#
#
func update_collision_after_destruction(): #подфункция destroy_tiles
	var used_cells = tile_map.get_used_cells()
	
	# кластеры разъединились, разделяем
	var clusters = []
	var visited = []
	for cell in used_cells:
		if cell in visited:
			continue
		var cluster = flood_fill(cell, used_cells, visited)
		if cluster.size() > 0:
			clusters.append(cluster)
	
	split_into_clusters()  # Полное разделение, если кластеров больше одного
	#print("tiled_body_scene: update_collision_after_destruction: Splitting into ", clusters.size(), " clusters for ", name)
#endregion

###____________________КОНЕЦ СКРИПТА____________________###
