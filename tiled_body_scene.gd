### скрипт tiled_body_scene - основной скрипт для всех динамических объектов с системой тайлов (астероиды, корабли и т.д.) ###
extends RigidBody2D 

# Подгружаем для доступа к enum Phase у структур (solar_panel и др.)
const StructureResource = preload("res://resources/structure_resource.gd")

@onready var root = Global.root
@onready var game_world_scene = Global.root.get_node("game_world_scene")
@onready var chunk_manager = game_world_scene.get_node("ChunkManager")
@onready var previous_position = position
@onready var ast_generator = null

# ====================== ОТЛАДКА ВЕКТОРОВ (ThrustManager + layered impulses) ======================
@export var debug_draw_thrust_vectors: bool = true   # ВКЛЮЧЕНО СРАЗУ — визуализация балансеров (linear + rot: green ROT + "max XX%" caps, purple net, gray axes, zeros for near)
@export var debug_thrust_log: bool = false           # Подробный лог расчётов в консоль (включается при отладке). Toggle in inspector (Local or Remote tab) on the TiledBody root of the ship. Also mirrored to child ThrustManager.

@onready var thrust_manager = $ThrustManager if has_node("ThrustManager") else null

var force_collisions_enabled: bool = false

var current_scene: Node2D = null

var on_planet: bool  = false
var in_warp: bool = false
var is_split: bool = false



var tile_map : TileMapLayer = null
var background_tile_map : TileMapLayer = null
var decor_tile_map : TileMapLayer = null
var bg_decor_tile_map : TileMapLayer = null

var tile_health: Dictionary = {}  # Хранит здоровье каждого тайла (ключ: Vector2i, значение: float)
var background_tile_health: Dictionary = {}
var tile_block_names: Dictionary = {}           # Vector2i → block_name (foreground)
var background_tile_block_names: Dictionary = {} # Vector2i → block_name (background)

var tile_phase: Dictionary = {}
var background_tile_phase: Dictionary = {}
var tile_construction: Dictionary = {}          # Vector2i → Dictionary { "item_name": int_quantity, ... }
var background_tile_construction: Dictionary = {}

# === СТРУКТУРЫ (многоблочные, отдельная механика от тайлов) ===
# anchor_cell (Vector2i) → Dictionary { "resource": StructureResource, "phase": int, "occupied": Array[Vector2i], "health": float, "visual": Node, "collision_shape": CollisionShape2D }
var placed_structures: Dictionary = {}

# === PILOTING STATE (для ThrustManager — направление кресла и кто пилотирует) ===
var current_pilot_seat_anchor: Vector2i = Vector2i.ZERO
var current_pilot_player: Node = null


var mass_per_tile: float = 1000.0
var tile_size: Vector2  # Размер тайла
var tile_count = null
var custom_center_of_mass = null
var custom_center_of_mass_global = null
var fg_center_of_mass: Vector2 = Vector2.ZERO
var bg_center_of_mass: Vector2 = Vector2.ZERO
var chunk_size = Global.chunk_size

var player: Node2D = null
var is_restored: bool = false  # Флаг для восстановленных астероидов
var need_generate: bool = false  # Флаг для новых астероидов, требующих генерации (новое)
var foreground_saved: Array = []  # массив диктов для foreground_tiles
var background_saved: Array = []  # массив диктов для background_tiles
var is_generating = false
var item_scene = preload("res://item_scene.tscn")

# === ВИЗУАЛ ДВИГАТЕЛЕЙ === надо будет переставить в другой скрипт чтоб не мусорить тайловое тело
var engine_nozzle_texture: Texture2D = preload("res://Textures/structures_textures/engine_1x2_nozzle.png")  # ИЗМЕНЕНО: замени на свою текстуру сопла
var engine_fire_texture: Texture2D   = preload("res://Textures/structures_textures/engine_1x2_jet.png")
var engine_particle_texture: Texture2D   = preload("res://Textures/structures_textures/engine_1x2_jet_particle.png")



var proximity_area: Area2D = null  # Для мониторинга близости
var collision_shapes: Array = []  # Массив для хранения сгенерированных shapes
var background_collision_shapes: Array = [] # Массив для коллизий фона
var collisions_enabled: bool = false  # Флаг для отслеживания состояния коллизий


var background_body: RigidBody2D = null #RigidBody2D для фона
var background_body_rid = null

var lighting_node: Node2D = null

signal tile_destroyed(tile_type: int)
signal node_ready
var _is_ready: bool = false
var is_background_only: bool = false

var directions = ["north", "south", "east", "west", "northeast", "northwest", "southeast", "southwest"]
var offsets = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
const COLLISION_CHUNK_SIZE: int = 8 # Размер чанка для мерджа коллизий (максимальный размер одного ConvexPolygonShape2D)


# ==================== РЕГУЛЯРНЫЙ АПДЕЙТ ТЕНЕЙ ====================
var lighting_refresh_timer: float = 0.0
const LIGHTING_REFRESH_INTERVAL: float = 5.0   # каждые 5 секунд
#опять костыли, но баг имеет ннепонятное происхождение, а лечится всего лишь одним апдейтом



###==================== ОТЛАДКА PROXIMITY ====================###
var debug_proximity: bool = false #переключение print и сбора данных






func get_collision_chunk_coord(cell: Vector2i) -> Vector2i:
	# Правильное floor division — обязательно для отрицательных координат!
	return Vector2i(
		int(floor(float(cell.x) / COLLISION_CHUNK_SIZE)),
		int(floor(float(cell.y) / COLLISION_CHUNK_SIZE))
	)

# Разбивает список клеток на чанки 8×8
func divide_into_collision_chunks(cells: Array) -> Array:
	if cells.is_empty():
		return []
	
	var chunk_dict: Dictionary = {}  # Vector2i(chunk_key) → Array[Vector2i]
	
	for cell in cells:
		var key = get_collision_chunk_coord(cell)
		if not chunk_dict.has(key):
			chunk_dict[key] = []
		chunk_dict[key].append(cell)
	
	return chunk_dict.values()







func _debug_body_full_info(body: Node) -> String:
	if not is_instance_valid(body):
		return "NULL (body freed)"
	
	var path = body.get_path() if body.is_inside_tree() else "<not in tree>"
	var class_name_ = body.get_class()
	var groups = body.get_groups()
	var groups_str = str(groups) if groups.size() > 0 else "[]"
	
	# Рекурсивно строим "дерево" вверх до ближайшего RigidBody2D / Area2D
	var tree_path = ""
	var current = body
	while current:
		tree_path = current.name + " (" + current.get_class() + ") ← " + tree_path
		if current is RigidBody2D or current is Area2D or current == self:
			break
		current = current.get_parent()
	
	return "→ %s | Path: %s | Type: %s | Groups: %s | Tree: %s" % [
		body.name, 
		path, 
		class_name_, 
		groups_str, 
		tree_path.rstrip(" ← ")
	]


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:

	# === ПРИМЕНЕНИЕ ТЯГИ (внутри RigidBody во время physics step) ===
	if thrust_manager and thrust_manager.has_method("get_pending_engine_forces"):
		# Двигатели (основное тело)
		#var engine_forces = thrust_manager.get_pending_engine_forces()
		#
		
		# === ЛОГИРОВАНИЕ ПРИМЕНЕНИЯ СИЛ ===
		#if engine_forces.size() > 0:
			#print("=== INTEGRATE_FORCES [Frame ", Engine.get_physics_frames(), "] ===")
			#print("  body mass = ", mass, " | total_mass ≈ ", mass + (background_body.mass if background_body else 0))
			#var total_f: Vector2 = Vector2.ZERO
			#for data in engine_forces:
				#total_f += data.force
				#print("    apply_force | force=", data.force, " | local_pos=", data.local_pos)
			#print("  TOTAL engine force = ", total_f, " | len=", total_f.length())
		
		#for data in engine_forces:
			#state.apply_force(data.force, data.local_pos)

		var layered: Dictionary = thrust_manager.get_pending_layered_impulses() if thrust_manager.has_method("get_pending_layered_impulses") else {}
		
		var fg_imp = layered.get("fg_impulse", Vector2.ZERO)
		if fg_imp.length() > 0.001:
			#print("  → state.apply_impulse(fg) = ", fg_imp, " len=", fg_imp.length())
			state.apply_central_impulse(fg_imp)
		
		var fg_tor = layered.get("fg_torque_impulse", 0.0)
		#print("  [TORQUE CHECK] fg_torque_impulse = ", fg_tor)   # ← добавь эту строку
		if abs(fg_tor) > 0.001:                                   # ← временно снизил порог
				#print("  → state.apply_torque_impulse(fg) = ", fg_tor)
				state.apply_torque_impulse(fg_tor)

		## NOTE: bg импульсы обрабатываются в скрипте фонового RigidBody
	
	if background_body_rid == null:
		return
	
	if is_background_only:  # проверка флага для реверса синхронизации
		pass
		#var bg_transform = PhysicsServer2D.body_get_state(background_body_rid, PhysicsServer2D.BODY_STATE_TRANSFORM)  # получаем transform фона
		#PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, bg_transform)
	# Принудительно применяем состояние основного тела к фону (изменено: используем PhysicsServer для точной синхронизации в physics thread)
	
	#else:
		#PhysicsServer2D.body_set_state(background_body_rid, PhysicsServer2D.BODY_STATE_TRANSFORM, state.transform)



func _ready():
	current_scene = game_world_scene.current_scene
	process_priority = 95
	#print(root.log_string, "tiled_body_scene: _ready: спавним астероид...")
	gravity_scale = 0 # Отключаем гравитацию
	linear_damp = 0.01
	angular_damp = 0.01
	
	
	if is_split:
		background_body = get_node("BackgroundBody")
		background_body_rid = background_body.get_rid()
		
	
	else:
		initialize_background_body()
	
	center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	
	var tile_set = preload("res://tile_sets/tile_set_main.tres").duplicate()  # дублируем TileSet, чтобы не модифицировать оригинальный ресурс
	tile_set.tile_size = Vector2(64, 64)  # устанавливаем размер тайла в мире на 32x32 для масштабирования текстуры
	
	
	
	
	tile_map = TileMapLayer.new()
	tile_map.name = "TileMapLayer"
	tile_map.tile_set = tile_set
	tile_map.scale = Vector2(0.5, 0.5)
	tile_map.collision_enabled = false # Отключаем статические коллизии TileMapLayer
	tile_map.z_index = 50
	add_child(tile_map)
	
	
	
	# Создание фонового слоя
	background_tile_map = TileMapLayer.new()  # слой для задней стенки
	background_tile_map.name = "BackgroundTileMapLayer"
	background_tile_map.tile_set = tile_set
	background_tile_map.scale = Vector2(0.5, 0.5)
	background_tile_map.collision_enabled = false
	background_tile_map.z_index = 20  # Ниже основного слоя
	background_tile_map.modulate = Color(0.4, 0.4, 0.45, 1.0)  # Modulate в черный оттенок (затемнение)
	background_body.add_child(background_tile_map)  # Добавляем как ребенка
	
	
	# Создаем 8 отдельных декоративных слоев для каждого направления (новое)
	
	
	for i in range(8):
		decor_tile_map = TileMapLayer.new()
		decor_tile_map.name = "DecorTileMapLayer_" + directions[i]
		decor_tile_map.tile_set = tile_set
		decor_tile_map.scale = Vector2(0.5, 0.5) # масштабируем весь TileMapLayer на 0.5 для сжатия текстур до 32x32
		decor_tile_map.collision_enabled = false
		
		if directions[i] in ["northeast", "northwest", "southeast", "southwest"]:
			decor_tile_map.z_index = 145   # диагонали ниже
		else:
			decor_tile_map.z_index = 150
		add_child(decor_tile_map)
		#print(root.log_string, "tiled_body_scene: _ready: Создан декоративный слой: ", decor_tile_map.name)

	for i in range(8):
		bg_decor_tile_map = TileMapLayer.new()
		bg_decor_tile_map.name = "BackgroundDecorTileMapLayer_" + directions[i]
		bg_decor_tile_map.tile_set = tile_set
		bg_decor_tile_map.scale = Vector2(0.5, 0.5)
		bg_decor_tile_map.collision_enabled = false
		if directions[i] in ["northeast", "northwest", "southeast", "southwest"]:
			bg_decor_tile_map.z_index = 115
		else:
			bg_decor_tile_map.z_index = 120
		bg_decor_tile_map.modulate = Color(0.4, 0.4, 0.45, 1)  # Modulate в черный оттенок
		background_body.add_child(bg_decor_tile_map)
		#print(root.log_string, "tiled_body_scene: _ready: Создан фоновый декоративный слой: ", bg_decor_tile_map.name)
	
	
	tile_size = Vector2(32, 32)
	#tile_size = tile_map.tile_set.tile_size # Получаем размер тайла из TileSet
	
	if not is_split:
		# добавляем узел для системы освещения
		lighting_node = Node2D.new()
		lighting_node.name = "LightingNode"
		add_child(lighting_node)
		lighting_node.set_script(preload("res://Scripts/tiled_body_lighting.gd"))  # Устанавливаем отдельный скрипт
		lighting_node.init(self)  # Инициализируем с ссылкой на родителя
	else:
		lighting_node = get_node("LightingNode")
	
	var drop_item_layer = tile_set.get_custom_data_layer_by_name("drop_item")
	if drop_item_layer == -1:
		tile_set.add_custom_data_layer()
		drop_item_layer = tile_set.get_custom_data_layers_count() - 1
		tile_set.set_custom_data_layer_name(drop_item_layer, "drop_item")
		tile_set.set_custom_data_layer_type(drop_item_layer, TYPE_STRING)
	
	
	
	var tile_health_layer = tile_set.get_custom_data_layer_by_name("tile_health")
	if tile_health_layer == -1:
		tile_set.add_custom_data_layer()
		tile_health_layer = tile_set.get_custom_data_layers_count() - 1
		tile_set.set_custom_data_layer_name(tile_health_layer, "tile_health")
		tile_set.set_custom_data_layer_type(tile_health_layer, TYPE_FLOAT)
	
	
	
	
	
	if not tile_map.tile_set:
		print(root.log_string, "tiled_body_scene: _ready: Ошибка: TileSet не задан в TileMapLayer!")
		queue_free()
		return
	
	
	var parent = get_parent()
	add_to_group("rigid_bodies")
	
	
	# create_proximity_area() нельзя вызывать здесь т.к. еще не пройден процесс генерации формы и нету данных для работы функции
	#если тело не создается с нуля, а восстанавливается при загрузке, у него сразу есть узел зоны близости
	if proximity_area:
		for b in proximity_area.get_overlapping_bodies():
			if b != self and b != background_body and (b.is_in_group("players") or b.is_in_group("mobs") or b.is_in_group("rigid_bodies") or b.is_in_group("items")):
				_on_proximity_entered(b)
				print(root.log_string, "Tiled_body_scene: _ready: тело заспавнено рядом с другим телом")
				if debug_proximity:
					print("INITIAL OVERLAP in _ready(): ", _debug_body_full_info(b))
	
	
	#запускаем генерацию или восстановление после полной готовности
	if is_restored:
		restore_tiles(foreground_saved, background_saved)
	elif need_generate:
		generate_random_shape(tile_count)
	
	setup_collision_layers()
	
	_is_ready = true
	node_ready.emit()
	
	# Инициализация ThrustManager (логический узел, уже присутствует в сцене)
	call_deferred("_ready_thrust_manager")




func initialize_background_body() -> void:
	# Создание отдельного RigidBody2D для фона
	background_body = RigidBody2D.new()
	background_body.name = "BackgroundBody"
	add_child(background_body)
	
	background_body.set_script(load("res://Scripts/tiled_body_background.gd"))  # changed: путь подкорректируй под свой проект
	background_body.main_body = self
	
	background_body.gravity_scale = 0
	background_body.linear_damp = 0.01
	background_body.angular_damp = 0.01
	background_body.collision_layer = 2  # Отдельный слой для фона
	background_body.collision_mask = 2   # Маска только для взаимодействия с другими фонами
	background_body_rid = background_body.get_rid() #Сохраняем RID для быстрого доступа в _integrate_forces



func ensure_ready() -> void:
	if _is_ready:
		return
	if not is_inside_tree():
		await tree_entered
	await node_ready

func _is_relevant_proximity_body(body: Node2D) -> bool:
	if not is_instance_valid(body) or body == self or body == background_body:
		return false
	return body.is_in_group("rigid_bodies") or \
			body.is_in_group("mobs") or \
			body.is_in_group("items") or \
			body.is_in_group("players") or \
			body.is_in_group("grapple_hook") or \
			body == player


func _on_proximity_entered(body: Node2D):
	if body == self or body == background_body:
		return
	
	if debug_proximity:
		print("=== PROXIMITY ENTERED ===")
		print(_debug_body_full_info(body))
		print("   Overlapping bodies now: ", proximity_area.get_overlapping_bodies().size())
		print("")
	
	
	# Активируем детальные коллизии при приближении
	if _is_relevant_proximity_body(body):  # Фильтр на релевантные тела
		if not collisions_enabled:  # Проверяем, не включены ли уже коллизии
			toggle_collisions(true)
			collisions_enabled = true
			#print("tiled_body_scene: _on_proximity_entered: Proximity entered by: ", body.name,
			#		" - Enabling collisions for ", name, ", overlapping bodies: ", proximity_area.get_overlapping_bodies())
					



func _on_proximity_exited(body: Node2D):
	if body == self or body == background_body:
		return
	
	if force_collisions_enabled:
		return
	
	if debug_proximity:
		print("=== PROXIMITY EXITED ===")
		print(_debug_body_full_info(body))
	
	
	
	# Деактивируем, если нет других тел в area
	var has_relevant_bodies = false
	var overlapping = proximity_area.get_overlapping_bodies()
	for body_body in overlapping:
		if _is_relevant_proximity_body(body_body):
			has_relevant_bodies = true
			break
				#break
		
	if debug_proximity:
		print("   Remaining relevant bodies: ", "YES" if has_relevant_bodies else "NONE")
	
	if not has_relevant_bodies:
		toggle_collisions(false)
		collisions_enabled = false
		if debug_proximity:
			print("→ Disabled collisions - no relevant bodies left")




func _apply_collision_state():
	var target_disabled = not collisions_enabled
	
	for shape_dict in collision_shapes:
		if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
			shape_dict["node"].set_deferred("disabled", target_disabled)
	
	for shape_dict in background_collision_shapes:
		if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
			shape_dict["node"].set_deferred("disabled", target_disabled)
	
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		var col_shape = data.get("collision_shape")
		if col_shape and is_instance_valid(col_shape):
			col_shape.set_deferred("disabled", target_disabled)
	
	
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, global_transform)





func toggle_collisions(enable: bool):
	
	if force_collisions_enabled and not enable:
		return
	
	if collisions_enabled == enable:
		return
	
	collisions_enabled = enable
	call_deferred("_apply_collision_state")
	
	if debug_proximity:
		print("toggle_collisions → ", "ENABLED" if enable else "DISABLED", 
			  " | shapes: ", collision_shapes.size(), " | bg: ", background_collision_shapes.size())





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
	
		
	#  добавляем двунаправленную синхронизацию через усреднение скоростей после симуляции физики
	if background_body:
		
		## NOTE: синхронизация скоростей происходит внутри tiled_body_background.gd
		
		
		# Взвешенное усреднение линейной скорости по массам для передачи импульсов от коллизий фона к основному телу
		var total_mass = mass + background_body.mass
		var average_lv = (linear_velocity * mass + background_body.linear_velocity * background_body.mass) / total_mass
		linear_velocity = average_lv
		background_body.linear_velocity = average_lv
		
		# Усреднение угловой скорости (простое, без учета момента инерции для упрощения)
		var average_av = (angular_velocity + background_body.angular_velocity) / 2
		angular_velocity = average_av
		background_body.angular_velocity = average_av
		
		# Принудительная коррекция позиции и ротации фона (как child) для предотвращения дрейфа без использования RemoteTransform2D
		background_body.position = Vector2.ZERO
		background_body.rotation = 0
		
		
		
	
	lighting_refresh_timer += _delta
	if lighting_refresh_timer >= LIGHTING_REFRESH_INTERVAL:
		lighting_refresh_timer = 0.0
		
		if lighting_node and is_instance_valid(lighting_node):
			lighting_node.update_lighting()
			if debug_proximity:
				print("--- FORCED LIGHTING REFRESH for ", name, " ---")

	# === THRUST DEBUG OVERLAY (child at high z) ===
	# Use a dedicated child Node2D "ThrustDebugOverlay" with high z_index (4096).
	# Drawing happens in its own _draw (via attached proper script ThrustDebugOverlay.gd).
	# This puts vectors/coms/line/net ABOVE all body children (tiles, structures, decor, collisions)
	# WITHOUT raising the body's own z_index (preserves correct structure vs shadow shader layering).
	# Body _draw no longer does thrust debug drawing.
	update_thrust_debug_overlay()
	_update_engine_visuals(_delta)
	
	
	
	
	
	
	
	if debug_proximity and proximity_area and Engine.get_frames_drawn() % 120 == 0:
		print("--- PROXIMITY DUMP for ", name, " (", collisions_enabled, ") ---")
		
		var overlapping = proximity_area.get_overlapping_bodies()
		for b in overlapping:
			if b != self and b != background_body:
				print(_debug_body_full_info(b))
		
		var active_count = 0
		for shape_dict in collision_shapes:
			if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
				if not shape_dict["node"].disabled:
					active_count += 1
		print("   Real active collision shapes: ", active_count, " / ", collision_shapes.size())
		
		print("--- END DUMP ---")



func setup_collision_layers() -> void:
	# Foreground (основное тело)
	collision_layer = 1
	collision_mask  = 1
	
	# Background (фон)
	if background_body:
		background_body.collision_layer = 2
		background_body.collision_mask  = 2
	
	#print(root.log_string, "setup_collision_layers: layers applied for ", name)




func generate_random_shape(tile_count: int) -> void:
	await ensure_ready()
	
	is_generating = true
	ast_generator = $AsteroidGenerator
	#print("tiled_body_scene: generate_random_shape: начинаем генерацию астероида...")
	await ast_generator.generate_random_shape(tile_count)
	if not ast_generator:
		print(root.log_string, "WARNING! tiled_body_scene: generate_random_shape: ast_generator не найден!")
		queue_free()
		return
	
	is_generating = false
	if not tile_map:
		print(root.log_string, "WARNING! tiled_body_scene: generate_random_shape: tile_map не найден после генерации!")
		queue_free()
		return
	if tile_map.get_used_cells().size() == 0:
		print(root.log_string, "WARNING! tiled_body_scene: generate_random_shape: tile_map пуст после генерации!")
		queue_free()
		return
	#print(root.log_string, "tiled_body_scene: generate_random_shape: Перед apply_edge_tiles(), used_cells: ", tile_map.get_used_cells().size())
	apply_edge_tiles()
	apply_background_edge_tiles()
	
	#await update_collisions()
	await update_body_after_tile_change([], true)
		# Проверка близких тел после генерации
	#if proximity_area and proximity_area.get_overlapping_bodies().size() == 0:
		#toggle_collisions(false)
		#collisions_enabled = false
	#	print("tiled_body_scene: generate_random_shape: No nearby bodies detected - disabling collisions for ", name)
	#else: print("tiled_body_scene: generate_random_shape: найдены коллизии после генерации:,", proximity_area.get_overlapping_bodies())
	#print("tiled_body_scene: generate_random_shape:  collisions_enabled currently: ", collisions_enabled)




func _debug_print_full_hierarchy(node: Node, indent: int = 0) -> void:
	var prefix: String = "  ".repeat(indent)
	var check_class_name: String = node.get_class()
	print(prefix + "• " + node.name + "  [" + check_class_name + "]")
	
	for child in node.get_children():
		_debug_print_full_hierarchy(child, indent + 1)





func _cleanup_duplicated_structure_visuals(body: Node) -> void:
	var to_free: Array[Node] = []
	
	for child in body.get_children():
		# Проверяем сам узел
		if _is_likely_structure_visual(child):
			to_free.append(child)
			continue
		
		# Проверяем детей (на случай, если контейнер переименовался)
		for sub in child.get_children():
			if _is_likely_structure_visual(sub):
				to_free.append(sub)
	
	for node in to_free:
		if is_instance_valid(node):
			node.queue_free()
	
	if to_free.size() > 0:
		print("[SPLIT CLEANUP] Удалено ", to_free.size(), " дубликатов визуалов структур")


func _is_likely_structure_visual(node: Node) -> bool:
	if not node is Node2D:
		return false
	# Ищем характерные маркеры структуры
	if node.name.begins_with("Structure_"):
		return true
	for c in node.get_children():
		if c.name == "Nozzle" or c.name == "Fire":
			return true
		if c is Sprite2D:
			for gc in c.get_children():
				if gc.name == "Nozzle" or gc.name == "Fire":
					return true
	return false




#
#
#
func split_into_clusters(clusters: Array = []):
	await ensure_ready()
	var parent = get_parent()
	var foreground_cells = tile_map.get_used_cells()
	var background_cells = background_tile_map.get_used_cells()
	print(root.log_string, "LOG: split_into_clusters: Found ", clusters.size(), " clusters for body ", name)
	
	if clusters.is_empty(): #если функция не получила готового списка, ищем с нуля
		
		var structure_occupied_cells: Array[Vector2i] = []
		for data_dict in placed_structures.values():
			var occ: Array = data_dict.get("occupied", [])
			for c in occ:
				if not structure_occupied_cells.has(c):
					structure_occupied_cells.append(c)
		
		var all_cells_for_split: Array[Vector2i] = []
		var seen_cells: Dictionary = {}
		for arr in [foreground_cells, background_cells, structure_occupied_cells]:
			for cell in arr:
				if not seen_cells.has(cell):
					seen_cells[cell] = true
					all_cells_for_split.append(cell)
		
		var used_cells = all_cells_for_split
		
		if used_cells.size() == 0:
			print (root.log_string, "WARNING! Tiled_body_scene: split_into_clusters: все клетки пустые!")
			queue_free() # Удаляем объект, если нет тайлов
			return
			
		var visited: Dictionary = {}
		var used_dict: Dictionary = {}
		
		# Находим все кластеры с помощью Flood Fill
		for cell in used_cells:
			used_dict[cell] = true
			
		for cell in used_cells:
			if cell in visited:  # проверка через Dictionary
				continue
			var cluster = flood_fill(cell, used_dict, visited)
			if cluster.size() > 0:
				clusters.append(cluster)
			
			# Если кластер только один, ничего не делаем
			if clusters.size() <= 1:
				print ("Tiled_body_scene: split_into_clusters: обновляем коллизию для единичного кластера у ", name)
				## Применяем автотайлинг для единственного кластера
				print (root.log_string, "Tiled_body_scene: split_into_clusters: ложный вызов, получен только один кластер")
				return
				##print ("Rigid body report: астероид цельный")

		##print("Rigid body report: Найдено кластеров: ", clusters.size())
	
	
	#clusters.sort_custom(func(a, b): return a.size() > b.size()) #сортируем чтобы первый кластер всегда был самым крупным телом
	
	
	
	var old_health = tile_health.duplicate()  # Копируем здоровье перед разделением
	var old_background_health = background_tile_health.duplicate()
	var old_tile_block_names = tile_block_names.duplicate()
	var old_background_tile_block_names = background_tile_block_names.duplicate()
	var old_tile_phase = tile_phase.duplicate()
	var old_background_tile_phase = background_tile_phase.duplicate()
	var old_tile_construction = tile_construction.duplicate(true)
	var old_background_tile_construction = background_tile_construction.duplicate(true)
	
	var fg_tile_data: Dictionary = {}
	for cell in tile_map.get_used_cells():
		fg_tile_data[cell] = [
			tile_map.get_cell_source_id(cell),
			tile_map.get_cell_atlas_coords(cell),
			tile_map.get_cell_alternative_tile(cell)
		]
	var bg_tile_data: Dictionary = {}
	for cell in background_tile_map.get_used_cells():
		bg_tile_data[cell] = [
			background_tile_map.get_cell_source_id(cell),
			background_tile_map.get_cell_atlas_coords(cell),
			background_tile_map.get_cell_alternative_tile(cell)
		]
	
	
	# ====================== mapping структур по кластерам ======================
	# === строим mapping структур по кластерам (структуры атомарны и "склеивают" свои ячейки) ===
	
	var cluster_sets: Array[Dictionary] = []
	for cl in clusters:
		var s: Dictionary = {}
		for c in cl:
			s[c] = true
		cluster_sets.append(s)
	
	var structure_cluster_map: Dictionary = {}  # anchor -> cluster_index
	var original_structure_data: Dictionary = {}  # anchor -> полная копия данных
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		original_structure_data[anchor] = data.duplicate(true)   # ← глубокая копия
		
		
		var occ: Array = data.get("occupied", [])
		if occ.is_empty():
			continue
		var found_idx = -1
		# сначала ищем по anchor
		for i in range(cluster_sets.size()):
			if cluster_sets[i].has(anchor):
				found_idx = i
				break
		# если не нашли — проверяем любую занятую ячейку
		if found_idx == -1:
			for i in range(cluster_sets.size()):
				for c in occ:
					if cluster_sets[i].has(c):
						found_idx = i
						break
				if found_idx != -1:
					break
		if found_idx != -1:
			structure_cluster_map[anchor] = found_idx
		else:
			print(root.log_string, "WARNING: structure ", anchor, " не назначена ни одному кластеру при сплите!")
	
	
	var first_cluster = true
	var cluster_index = 0  # для сопоставления структур с кластерами
	
	
	for cluster in clusters:
		if cluster.size() == 0:
			print(root.log_string, " Tiled_body_scene: split_into_clusters: нулевой размер кластера")
			cluster_index += 1
			continue
		
		
		if first_cluster: # Первый кластер оставляем в текущем RigidBody2D
			
			#полная очистка данных 
			tile_map.clear()
			background_tile_map.clear()
			decor_tile_map.clear()
			bg_decor_tile_map.clear()
			for i in range(8):
				var deco_layer = get_node("DecorTileMapLayer_" + directions[i])
				var bg_deco_layer = get_node("BackgroundBody/BackgroundDecorTileMapLayer_" + directions[i])
				deco_layer.clear()
				bg_deco_layer.clear()
			
			
			# === ИЗМЕНЕНО: фильтруем metadata тайлов + удаляем "чужие" структуры ===
			var new_health = {}
			var new_background_health = {}
			var new_block_names = {}
			var new_phases = {}
			var new_constructions = {}
			var new_bg_block_names = {}
			var new_bg_phases = {}
			var new_bg_constructions = {}
			
			for cell in cluster:
				if foreground_cells.has(cell):
					var data = fg_tile_data[cell]
					tile_map.set_cell(cell, data[0], data[1], data[2])
					new_health[cell] = old_health[cell]
					if tile_block_names.has(cell):
						new_block_names[cell] = tile_block_names[cell]
					if tile_phase.has(cell):
						new_phases[cell] = tile_phase[cell]
					if tile_construction.has(cell):
						new_constructions[cell] = tile_construction[cell].duplicate(true)
				if background_cells.has(cell):
					var data = bg_tile_data[cell]
					background_tile_map.set_cell(cell, data[0], data[1], data[2])
					new_background_health[cell] = old_background_health[cell]
					if background_tile_block_names.has(cell):
						new_bg_block_names[cell] = background_tile_block_names[cell]
					if background_tile_phase.has(cell):
						new_bg_phases[cell] = background_tile_phase[cell]
					if background_tile_construction.has(cell):
						new_bg_constructions[cell] = background_tile_construction[cell].duplicate(true)
			
			tile_health = new_health
			background_tile_health = new_background_health
			tile_block_names = new_block_names
			tile_phase = new_phases
			tile_construction = new_constructions
			background_tile_block_names = new_bg_block_names
			background_tile_phase = new_bg_phases
			background_tile_construction = new_bg_constructions
			
			# Удаляем структуры, которые не принадлежат этому кластеру (используем mapping)
			var anchors_to_remove: Array[Vector2i] = []
			for anchor in placed_structures.keys():
				if structure_cluster_map.get(anchor, -1) != cluster_index:
					anchors_to_remove.append(anchor)
			for anchor in anchors_to_remove:
				remove_structure(anchor)  # автоматически чистит visual, collision, nozzle/fire, pilot state и rebuild_engines
			
			if thrust_manager and thrust_manager.has_method("rebuild_engines"):
				thrust_manager.rebuild_engines()
			
			tile_count = tile_map.get_used_cells().size() + background_tile_map.get_used_cells().size()
			apply_edge_tiles()
			apply_background_edge_tiles()
			
			
			
			
			
			
			# Передаем отколовшиеся кластеры в update_collisions для удаления их коллизий
			var off_clusters = clusters.duplicate()
			off_clusters.remove_at(clusters.find(cluster))
			
			
			update_body_after_tile_change([], true)
			late_update_lighting(10)
			
			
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
			new_body.is_split = true
			parent.add_child(new_body)
			
			
			## ИЗМЕНЕНО: полное логирование иерархии ДЛЯ ОБОИХ ТЕЛ при сплите (по запросу)
			#print(root.log_string, "=== HIERARCHY LOG: ORIGINAL BODY (self) right after new_body created ===")
			#_debug_print_full_hierarchy(self)
			#
			#print(root.log_string, "=== HIERARCHY LOG: NEW_BODY immediately after duplicate() ===")
			#_debug_print_full_hierarchy(new_body)
			#
			## === DETAILED LOGGING FOR SPLIT NEW_BODY COLLISION REMOVAL (CHANGED) ===
			#print(root.log_string, "=== SPLIT NEW_BODY START: collision cleanup for ", new_body.name, " (cluster size=", cluster.size(), ") ===")
			#print(root.log_string, "SPLIT NEW_BODY: duplicate created. is_split=", new_body.is_split)
			#
			
			# Полная очистка старых коллизий и proximity
			for child in new_body.get_children():
				if child is CollisionShape2D:
					child.queue_free()
			if new_body.background_body:
				for child in new_body.background_body.get_children():
					if child is CollisionShape2D:
						child.queue_free()
			
			new_body.collision_shapes.clear()
			new_body.background_collision_shapes.clear()
			
			
			new_body.tile_map = new_body.get_node("TileMapLayer")
			new_body.background_tile_map = new_body.get_node("BackgroundBody/BackgroundTileMapLayer")
			new_body.background_body.set_script(load("res://Scripts/tiled_body_background.gd"))
			new_body.background_body.main_body = new_body
			new_body.background_body_rid = new_body.background_body.get_rid()
			
			# Сброс позиций и центров
			new_body.tile_map.position = Vector2.ZERO
			new_body.background_tile_map.position = Vector2.ZERO
			new_body.collision_shapes = []
			new_body.background_collision_shapes = []
			
			if not new_body.tile_map or not new_body.background_tile_map:
				print(root.log_string, " ERROR: TileMapLayer not found in duplicated body!")
				new_body.queue_free()
				cluster_index += 1
				continue
			
			# === копируем словари и тайлы ===
			# Фильтрация по тайлам кластера (которые остаются у нового тела) происходит ОДНОВРЕМЕННО
			# с обработкой самих тайлов в цикле ниже. Используем old_ копии, чтобы не зависеть от порядка мутации.
			new_body.tile_health = {}
			new_body.background_tile_health = {}
			new_body.tile_block_names = {}
			new_body.background_tile_block_names = {}
			new_body.tile_phase = {}
			new_body.background_tile_phase = {}
			new_body.tile_construction = {}
			new_body.background_tile_construction = {}
			
			## === очищаем скопированные визуалы структур из duplicate() и selectively восстанавливаем только свои ===
			#for child in new_body.get_children():
				#if child.name.begins_with("Structure_") or child.name == "Nozzle" or child.name == "Fire":
					#child.queue_free()
			
			# ИЗМЕНЕНО: используем существующую рекурсивную функцию вместо простого цикла
			# (она глубже ищет Structure_ / Nozzle / Fire даже во вложенных узлах)
			_cleanup_duplicated_structure_visuals(new_body)
			
			## ИЗМЕНЕНО: логирование иерархии ПОСЛЕ очистки структур (чтобы видеть, что осталось)
			#print(root.log_string, "=== HIERARCHY LOG: NEW_BODY after structure visual cleanup ===")
			#_debug_print_full_hierarchy(new_body)
			
			
			
			
			new_body.placed_structures = {}
			new_body.current_pilot_seat_anchor = Vector2i.ZERO
			new_body.current_pilot_player = null
			
			var new_lighting = new_body.get_node("LightingNode")
			for child in new_lighting.get_children():
				new_lighting.remove_child(child)
				child.free()
			new_lighting.init(new_body)
			
			new_body.tile_map.clear()
			new_body.background_tile_map.clear()
			
			for i in range(8):
				new_body.get_node_or_null("DecorTileMapLayer_" + directions[i]).clear()
				new_body.get_node_or_null("BackgroundBody/BackgroundDecorTileMapLayer_" + directions[i]).clear()
			
			# Копируем только клетки кластера + их данные (фильтрация + обработка тайлов — одновременно)
			for cell in cluster:
				if foreground_cells.has(cell):
					var data = fg_tile_data[cell]
					new_body.tile_map.set_cell(cell, data[0], data[1], data[2])
					new_body.tile_health[cell] = old_health[cell]
					new_body.tile_block_names[cell] = old_tile_block_names.get(cell)
					new_body.tile_phase[cell] = old_tile_phase.get(cell, TileResource.Phase.COMPLETED)
					if old_tile_construction.has(cell):
						new_body.tile_construction[cell] = old_tile_construction[cell].duplicate(true)
				if background_cells.has(cell):
					var data = bg_tile_data[cell]
					new_body.background_tile_map.set_cell(cell, data[0], data[1], data[2])
					new_body.background_tile_health[cell] = old_background_health[cell]
					new_body.background_tile_block_names[cell] = old_background_tile_block_names.get(cell)
					new_body.background_tile_phase[cell] = old_background_tile_phase.get(cell, TileResource.Phase.COMPLETED)
					if old_background_tile_construction.has(cell):
						new_body.background_tile_construction[cell] = old_background_tile_construction[cell].duplicate(true)
			
			# === миграция структур, принадлежащих этому кластеру ===
			var structs_for_this: Array[Vector2i] = []
			for anch in structure_cluster_map.keys():
				if structure_cluster_map[anch] == cluster_index:
					structs_for_this.append(anch)
			
			for anchor in structs_for_this:
				var orig_data: Dictionary = original_structure_data[anchor]   # ← ИСПРАВЛЕНО (было placed_structures)
				var res: StructureResource = orig_data.get("resource")
				if not res:
					continue
				var phase: int = orig_data.get("phase", StructureResource.Phase.COMPLETED)
				var orientation: int = orig_data.get("orientation", 0)
				var health_val: float = orig_data.get("health", res.max_health)
				var constr: Dictionary = orig_data.get("construction", {}).duplicate(true)
				var occ: Array[Vector2i] = orig_data.get("occupied", []).duplicate()
				
				# создаём визуал и коллизию заново на new_body
				var visual = new_body._create_structure_visual(anchor, res, phase, orientation)
				var col_shape = new_body._create_structure_collision(anchor, res, phase, orientation)
				
				var new_data: Dictionary = {
					"anchor": anchor,
					"resource": res,
					"phase": phase,
					"occupied": occ,
					"orientation": orientation,
					"health": health_val,
					"visual": visual,
					"collision_shape": col_shape,
					"construction": constr
				}
				
				# engine-специфичные ссылки на nozzle/fire (они создаются внутри _create_structure_visual)
				if phase == StructureResource.Phase.COMPLETED and res.custom_data.get("is_engine", false):
					if visual and is_instance_valid(visual):
						for sp in visual.get_children():
							if sp is Sprite2D:
								var nozzle = sp.get_node_or_null("Nozzle")
								if nozzle:
									new_data["nozzle"] = nozzle
									var fire = nozzle.get_node_or_null("Fire")
									if fire:
										new_data["fire"] = fire
								break
				
				new_body.placed_structures[anchor] = new_data
			
			
			for anchor in new_body.placed_structures.keys():
				var data = new_body.placed_structures[anchor]
				if data.get("phase") == StructureResource.Phase.COMPLETED:
					var fire: Sprite2D = data.get("fire")
					if fire:
						fire.visible = false
						fire.modulate.a = 0.0
						fire.scale.x = 0.05
			
			new_body.tile_count = new_body.tile_map.get_used_cells().size() + new_body.background_tile_map.get_used_cells().size()
			
			# явно очищаем скопированную proximity_area (Area2D), которую duplicate() принёс с оригинала
			for child in new_body.get_children():
				if child is Area2D:
					var is_old_proximity = false
					if child.name == "ProximityArea":
						is_old_proximity = true
					elif child.get_child_count() > 0:
						var ch = child.get_child(0)
						if ch is CollisionShape2D and ch.shape is CircleShape2D:
							is_old_proximity = true
					if is_old_proximity:
						child.queue_free()
						if new_body.debug_proximity:
							print("SPLIT NEW_BODY: removed duplicated proximity Area2D child")
			
			new_body.proximity_area = null   # сбрасываем var перед create
			new_body.create_proximity_area()
			
			new_body.apply_edge_tiles()
			new_body.apply_background_edge_tiles()
			
			
			print(root.log_string, "SPLIT NEW_BODY: Edge tiles applied. Calling STANDARD update_body_after_tile_change([], true) for FULL collision rebuild (FG+BG+structures)")
			
			new_body.update_body_after_tile_change([], true)
			
			new_body.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
			new_body.center_of_mass = new_body.calculate_total_center_of_mass()
			
			# Пересчитываем массу ещё раз (на всякий случай) и будим тело
			new_body.calculate_mass()
			new_body.sleeping = false
			PhysicsServer2D.body_set_state(new_body.get_rid(), PhysicsServer2D.BODY_STATE_SLEEPING, false)
			
			# Переприменяем скорости после полной инициализации физики
			new_body.linear_velocity = linear_velocity
			new_body.angular_velocity = angular_velocity
			
			# === ThrustManager ===
			if new_body.thrust_manager:
				if new_body.thrust_manager.has_method("set_tiled_body"):
					new_body.thrust_manager.set_tiled_body(new_body)
				
				if new_body.thrust_manager.has_method("rebuild_engines"):
					new_body.thrust_manager.rebuild_engines()
				
				print("[SPLIT] new_body thrust_manager engines after rebuild = ", new_body.thrust_manager.engines.size())
			
			
			new_body.late_update_lighting(10)
			
			print(root.log_string, "=== SPLIT NEW_BODY END: Created new cluster body ", new_body.name,
					" with ", new_body.tile_map.get_used_cells().size(), " foreground tiles and ",
					new_body.background_tile_map.get_used_cells().size(), " background tiles. Collisions fully rebuilt via standard path. ===")
		
		cluster_index += 1








func flood_fill(start_cell: Vector2i, used_dict: Dictionary, visited: Dictionary) -> Array:
	var cluster = []
	var to_visit = [start_cell]
	visited[start_cell] = true
	
	while to_visit.size() > 0:
		var cell = to_visit.pop_front()
		cluster.append(cell)
		
		var neighbors = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for offset in neighbors:
			var neighbor = cell + offset
			if used_dict.has(neighbor) and not visited.has(neighbor):
				to_visit.append(neighbor)
				visited[neighbor] = true
				
	return cluster




#region Коллизии и пересчет










func update_collisions(expanded_affected: Array = [], off_clusters: Array = [], skip_sync: bool = false):
	await ensure_ready()
	
	# === SPLIT MODE: удаляем все коллизии, принадлежащие отколовшимся кластерам ===
	var off_cells_set: Dictionary = {}
	if not off_clusters.is_empty():
		print("SPLIT MODE: Removing collisions for ", off_clusters.size(), " off-clusters")
		for cluster in off_clusters:
			for cell in cluster:
				off_cells_set[cell] = true
	
	if expanded_affected.is_empty() and off_clusters.is_empty():  # полный пересчет
		print("=== FULL COLLISION REBUILD for ", name, " ===")
		for shape_dict in collision_shapes:
			if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
				shape_dict["node"].queue_free()
		collision_shapes.clear()
		
		for shape_dict in background_collision_shapes:
			if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
				shape_dict["node"].queue_free()
		background_collision_shapes.clear()
	
	else:
		# ====================== СТРОГАЯ ЧАНКОВАЯ ЛОГИКА ======================
		var affected_chunks: Dictionary = {}
		for cell in expanded_affected:
			var key = get_collision_chunk_coord(cell)
			affected_chunks[key] = true
		
		var chunks_to_rebuild = affected_chunks.duplicate()
		
		#print("CHUNK UPDATE for ", name)
		#print("  → initial affected cells: ", expanded_affected.size())
		#print("  → affected chunks: ", affected_chunks.keys())
		
		# Удаляем шейпы по чанкам ИЛИ по off_clusters
		var removed_fg = 0
		var new_collision_shapes = []
		for shape_dict in collision_shapes:
			var should_remove = false
			for cell in shape_dict.get("cells", []):
				if chunks_to_rebuild.has(get_collision_chunk_coord(cell)) or off_cells_set.has(cell):
					should_remove = true
					break
			if should_remove:
				if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
					shape_dict["node"].queue_free()
				removed_fg += 1
			else:
				new_collision_shapes.append(shape_dict)
		collision_shapes = new_collision_shapes
		
		var removed_bg = 0
		var new_background_collision_shapes = []
		for shape_dict in background_collision_shapes:
			var should_remove = false
			for cell in shape_dict.get("cells", []):
				if chunks_to_rebuild.has(get_collision_chunk_coord(cell)) or off_cells_set.has(cell):
					should_remove = true
					break
			if should_remove:
				if shape_dict.has("node") and is_instance_valid(shape_dict["node"]):
					shape_dict["node"].queue_free()
				removed_bg += 1
			else:
				new_background_collision_shapes.append(shape_dict)
		background_collision_shapes = new_background_collision_shapes
		
		#print("  → Removed ", removed_fg, " FG shapes + ", removed_bg, " BG shapes")
		
		# Собираем клетки только из затронутых чанков
		var cells_to_rebuild: Array[Vector2i] = []
		for chunk_key in chunks_to_rebuild.keys():
			var min_x = chunk_key.x * COLLISION_CHUNK_SIZE
			var min_y = chunk_key.y * COLLISION_CHUNK_SIZE
			for x in range(min_x, min_x + COLLISION_CHUNK_SIZE):
				for y in range(min_y, min_y + COLLISION_CHUNK_SIZE):
					var cell = Vector2i(x, y)
					if tile_map.get_cell_source_id(cell) != -1 or background_tile_map.get_cell_source_id(cell) != -1:
						cells_to_rebuild.append(cell)
		
		expanded_affected = cells_to_rebuild
		#print("  → Rebuilding ", cells_to_rebuild.size(), " cells from ", chunks_to_rebuild.size(), " chunks")
	
	# ====================== СОЗДАНИЕ НОВЫХ КОЛЛИЗИЙ ======================
	if tile_map.get_used_cells().size() > 0 or background_tile_map.get_used_cells().size() > 0:
		await create_collision(expanded_affected)
		
		setup_collision_layers()
		
		call_deferred("_apply_collision_state")
		
		if not proximity_area:
			create_proximity_area()
		else:
			proximity_area.position = center_of_mass
			proximity_area.get_child(0).shape.radius = calculate_bounding_radius()
	
	if tile_map.get_used_cells().size() == 0 and \
		background_tile_map.get_used_cells().size() == 0 and \
		placed_structures.is_empty():
		
		queue_free()
		return
	
	
	await late_update_lighting(10)






func shape_overlaps_rect(shape_node: CollisionShape2D, rect: Rect2) -> bool: # Проверяет, пересекается ли ConvexPolygonShape2D с Rect2
	
	if not shape_node.shape is ConvexPolygonShape2D:
		return false
	var poly = shape_node.shape.points
	rect = rect.grow(0.01)
	var rect_poly = [
		rect.position,                                       # top-left
		rect.position + Vector2(0, rect.size.y),            # bottom-left
		rect.position + rect.size,                           # bottom-right
		rect.position + Vector2(rect.size.x, 0)             # top-right
	]
	return Geometry2D.intersect_polygons(rect_poly, poly).size() > 0



func _get_cell_center_local(cell: Vector2i) -> Vector2:
	"""Logical center of a tile cell in body local space (consistent grid with structures/anchors).
	Used for accurate CoM. Matches tile_size=32 grid centers at .5 offsets."""
	var ts = Global.tile_size
	return (Vector2(cell) + Vector2(0.5, 0.5)) * ts

#### рассчитываем массу объекта
func calculate_total_center_of_mass() -> Vector2:
	var sum = Vector2.ZERO
	var total_mass = 0.0
	var mass_per = mass_per_tile
	
	# Foreground tiles - use logical centers for correct CoM (no more bottom-right bias)
	for cell in tile_map.get_used_cells():
		var local_pos = _get_cell_center_local(cell)
		sum += local_pos * mass_per
		total_mass += mass_per
	
	# Background tiles - centers
	for cell in background_tile_map.get_used_cells():
		var local_pos = _get_cell_center_local(cell)
		sum += local_pos * mass_per
		total_mass += mass_per
	
	# === Добавляем вклад структур ===
	# Центр масс каждой структуры — с учётом orientation (как в визуале и в thrust_engine local_pos).
	# Раньше rotated engines давали com с ошибкой, из-за чего балансер для A/D думал, что com "вперёд".
	for anchor in placed_structures:
		var data = placed_structures[anchor]
		var structure_res: StructureResource = data.get("resource")
		if not structure_res:
			continue
		
		var struct_mass = structure_res.mass
		if struct_mass <= 0:
			continue
		
		var ori: int = data.get("orientation", 0)
		var tile_size = Global.tile_size
		var tile_center = Vector2(anchor) * tile_size + Vector2(tile_size * 0.5, tile_size * 0.5)
		var center_offset = Vector2.ZERO
		if structure_res.has_method("get_visual_sprite_local_position"):
			center_offset = structure_res.get_visual_sprite_local_position(0)
		var rotated_center = center_offset
		if structure_res.has_method("get_rotated_local_offset"):
			rotated_center = structure_res.get_rotated_local_offset(center_offset, ori)
		var structure_center_local = tile_center + rotated_center
		
		sum += structure_center_local * struct_mass
		total_mass += struct_mass
	
	return sum / total_mass if total_mass > 0 else Vector2.ZERO


# ====================== LAYERED CENTER OF MASS (для 4-stage thrust balancing) ======================
# Эти методы нужны ThrustManager'у для корректной работы с двумя независимыми RigidBody (foreground + background).
# fg и bg имеют свои центры масс; unified_com — взвешенное среднее, которое мы используем на этапе 1 балансировки.

func calculate_fg_center_of_mass() -> Vector2:
	"""Центр масс только foreground (тайлы + структуры на основном слое).
	Используем логические центры ячеек (cell + 0.5) * tile_size для тайлов — это исправляет
	смещение com к правому нижнему углу тайла. Структуры используют тот же подход + поворот."""
	var sum = Vector2.ZERO
	var total_mass = 0.0
	var mass_per = mass_per_tile
	
	for cell in tile_map.get_used_cells():
		var local_pos = _get_cell_center_local(cell)
		sum += local_pos * mass_per
		total_mass += mass_per
	
	# Структуры считаем принадлежащими "основному" телу (foreground)
	for anchor in placed_structures:
		var data = placed_structures[anchor]
		var structure_res: StructureResource = data.get("resource")
		if not structure_res or structure_res.mass <= 0:
			continue
		var ori: int = data.get("orientation", 0)
		# Consistent with thrust_engine local_pos and visual container + sprite.position + rotation
		var tile_size = Global.tile_size
		var tile_center = Vector2(anchor) * tile_size + Vector2(tile_size * 0.5, tile_size * 0.5)
		var center_offset = Vector2.ZERO
		if structure_res.has_method("get_visual_sprite_local_position"):
			center_offset = structure_res.get_visual_sprite_local_position(0)
		var rotated_center = center_offset
		if structure_res.has_method("get_rotated_local_offset"):
			rotated_center = structure_res.get_rotated_local_offset(center_offset, ori)
		var structure_center_local = tile_center + rotated_center
		sum += structure_center_local * structure_res.mass
		total_mass += structure_res.mass
	
	return sum / total_mass if total_mass > 0 else Vector2.ZERO


func calculate_bg_center_of_mass() -> Vector2:
	"""Центр масс только background слоя (только тайлы фона)."""
	var sum = Vector2.ZERO
	var total_mass = 0.0
	var mass_per = mass_per_tile
	
	for cell in background_tile_map.get_used_cells():
		var local_pos = _get_cell_center_local(cell)
		sum += local_pos * mass_per
		total_mass += mass_per
	
	return sum / total_mass if total_mass > 0 else Vector2.ZERO


func get_layered_coms() -> Dictionary:
	"""Возвращает все три центра для ThrustManager и отладки."""
	var fg = calculate_fg_center_of_mass()
	var bg = calculate_bg_center_of_mass()
	
	var fg_mass = tile_map.get_used_cells().size() * mass_per_tile
	var bg_mass = background_tile_map.get_used_cells().size() * mass_per_tile
	var struct_mass = 0.0
	for anchor in placed_structures:
		var res = placed_structures[anchor].get("resource")
		if res:
			struct_mass += res.mass
	
	var total = fg_mass + bg_mass + struct_mass
	var unified = (fg * (fg_mass + struct_mass) + bg * bg_mass) / total if total > 0 else Vector2.ZERO
	
	return {
		"fg": fg,
		"bg": bg,
		"unified": unified,
		"fg_mass": fg_mass + struct_mass,
		"bg_mass": bg_mass
	}



func _ready_thrust_manager():
	if thrust_manager and thrust_manager.has_method("set_tiled_body"):
		thrust_manager.set_tiled_body(self)
		# if debug_thrust_log:
		# 	print("TiledBody._ready_thrust_manager: thrust_manager attached, debug_thrust_log=", debug_thrust_log)
	# Первая сборка списка двигателей произойдёт при первом размещении или после calculate_mass


func calculate_mass() -> void:
	var fg_count = tile_map.get_used_cells().size()
	var bg_count = background_tile_map.get_used_cells().size()
	
	var tile_mass = fg_count * mass_per_tile + bg_count * mass_per_tile
	
	# Добавляем массу всех структур
	var structure_mass = 0.0
	for anchor in placed_structures:
		var data = placed_structures[anchor]
		var structure_res: StructureResource = data.get("resource")
		if structure_res:
			structure_mass += structure_res.mass
	
	mass = max(tile_mass + structure_mass, 1.0)
	background_body.mass = bg_count * mass_per_tile
	is_background_only = (fg_count == 0 and structure_mass == 0)
	
	# Устанавливаем настоящий центр масс движка
	center_of_mass = calculate_total_center_of_mass()
	
	# Для отладки / старого кода (можно убрать позже)
	custom_center_of_mass = Vector2.ZERO
	custom_center_of_mass_global = global_position




# ====================== ЕДИНЫЙ ОБНОВЛЯТОР ======================
func update_body_after_tile_change(affected_cells: Array = [], full_rebuild: bool = false) -> void:
	await ensure_ready()
	
	if tile_map.get_used_cells().is_empty() and \
		background_tile_map.get_used_cells().is_empty() and \
		placed_structures.is_empty():
		
		queue_free()
		return
	
	# 1. Обновляем декоративные края (визуал)
	apply_edge_tiles()
	apply_background_edge_tiles()
	
	# 2. Пересчитываем массу и центр масс (используем встроенный COM Godot 4.6)
	calculate_mass()
	
	if thrust_manager and thrust_manager.has_method("reset_balancer_state"):
		thrust_manager.reset_balancer_state()
	
	# 3. Обновляем коллизии
	if full_rebuild or affected_cells.is_empty():
		await update_collisions([], [], true)  # полный rebuild
	else:
		await update_collisions(affected_cells)
	setup_collision_layers()
	
	
	# 4. Proximity area и освещение
	_update_proximity_area()
	late_update_lighting(8)
	
	# 5. Финальная синхронизация физического состояния
	call_deferred("_apply_collision_state")
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, global_transform)
	sleeping = false
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_SLEEPING, false)
	#print(root.log_string, "update_body_after_tile_change: тело обновлено (affected: ", affected_cells.size(), ", full: ", full_rebuild, ")")





func create_collision(expanded_affected: Array = []):
	if not tile_map: 
		print("[COLLISION] create_collision: tile_map == null — выходим")
		return
	
	#print("[COLLISION] create_collision вызван. FG used: ", tile_map.get_used_cells().size(), " | BG used: ", background_tile_map.get_used_cells().size())
	
	var fg_cells: Array[Vector2i] = []
	var bg_cells: Array[Vector2i] = []

	if expanded_affected.is_empty():
		# Полный пересчёт
		for cell in tile_map.get_used_cells():
			var tr = get_tile_resource_at(cell, false)
			if tr == null or tr.get_phase_visual(tile_phase.get(cell, TileResource.Phase.COMPLETED)).get("has_collision", true):  
				fg_cells.append(cell)
		for cell in background_tile_map.get_used_cells():
			var tr = get_tile_resource_at(cell, true)
			if tr == null or tr.get_phase_visual(background_tile_phase.get(cell, TileResource.Phase.COMPLETED)).get("has_collision", true):  
				bg_cells.append(cell)
	else:
		# Partial — только клетки из затронутых чанков
		for cell in expanded_affected:
			if tile_map.get_cell_source_id(cell) != -1:
				var tr = get_tile_resource_at(cell, false)
				if tr and tr.get_phase_visual(tile_phase.get(cell, TileResource.Phase.COMPLETED)).get("has_collision", true):
					fg_cells.append(cell)
			if background_tile_map.get_cell_source_id(cell) != -1:
				var tr = get_tile_resource_at(cell, true)
				if tr and tr.get_phase_visual(background_tile_phase.get(cell, TileResource.Phase.COMPLETED)).get("has_collision", true):
					bg_cells.append(cell)
	
	# Разбиваем на чанки 8x8 и обрабатываем каждый отдельно
	if fg_cells.size() > 0:
		var chunks = divide_into_collision_chunks(fg_cells)
		#print("FG chunks to process: ", chunks.size(), " (total cells: ", fg_cells.size(), ")")
		for chunk_cells in chunks:
			var shapes = await process_collision_chunks(chunk_cells, Vector2.ZERO, true)  # ← ИЗМЕНЕНО!
			for shape_dict in shapes:
				var shape = shape_dict["node"]
				shape.debug_color = Color(0.0, 1.0, 0.0, 0.5)
				add_child(shape)
				collision_shapes.append(shape_dict)
	
	if bg_cells.size() > 0:
		#print("[COLLISION] create_collision: Processing BACKGROUND cells for body=", name, " | bg_cells=", bg_cells.size(), " | background_body valid=", is_instance_valid(background_body))  # CHANGED
		var chunks = divide_into_collision_chunks(bg_cells)
		#print("[COLLISION]   → BG divided into ", chunks.size(), " chunks")  # CHANGED
		for chunk_cells in chunks:
			var shapes = await process_collision_chunks(chunk_cells, Vector2.ZERO, true)
			#print("[COLLISION]     chunk produced ", shapes.size(), " shapes")  # CHANGED
			for shape_dict in shapes:
				var shape = shape_dict["node"]
				shape.debug_color = Color(0.0, 0.5, 1.0, 0.5)
				if is_instance_valid(background_body):  # CHANGED
					background_body.add_child(shape)
					background_collision_shapes.append(shape_dict)
				else:
					print("[COLLISION]     ERROR: background_body is invalid! Cannot add BG collision shape")  # CHANGED
		#print("[COLLISION] create_collision: Finished BACKGROUND. Total background_collision_shapes now=", background_collision_shapes.size())







# Асинхронная функция для обработки коллизий в одном чанке 16x16
func process_collision_chunks(chunk_cells: Array, tile_offset: Vector2, is_foreground: bool) -> Array:
	if chunk_cells.is_empty():
		return []
	
	#print("Processing chunk with ", chunk_cells.size(), " cells (foreground: ", is_foreground, ")")
	
	var polygons = []
	for cell in chunk_cells:
		var x = cell.x
		var y = cell.y
		var points = [
			tile_offset + Vector2(x * tile_size.x, y * tile_size.y),
			tile_offset + Vector2((x + 1) * tile_size.x, y * tile_size.y),
			tile_offset + Vector2((x + 1) * tile_size.x, (y + 1) * tile_size.y),
			tile_offset + Vector2(x * tile_size.x, (y + 1) * tile_size.y)
		]
		polygons.append({"points": points, "cells": [cell]})
	
	var merged_polygons = await merge_polygons(polygons, false)
	
	var shapes = []
	for poly in merged_polygons:
		var convex_parts = Geometry2D.decompose_polygon_in_convex(poly["points"])
		for convex in convex_parts:
			var shape = ConvexPolygonShape2D.new()
			shape.points = convex
			var collision_shape = CollisionShape2D.new()
			collision_shape.shape = shape
			collision_shape.z_index = 1000
			shapes.append({"node": collision_shape, "cells": poly["cells"]})
	
	#print("  → Created ", shapes.size(), " merged shapes in this chunk")
	return shapes







func merge_polygons(polygons: Array, use_dirty_flag: bool = false) -> Array:  # Изменено: принимает массив словарей {"points":, "cells":}
	#print(root.log_string, "tiled_body_scene: merge_polygons: Starting with ", polygons.size(), " polygons")
	polygons.sort_custom(func(a, b): return a["points"][0].x < b["points"][0].x)  # Изменено: сортировка по points
	var merged = []
	var max_iter = 500
	var iter = 0
	var initial_count = polygons.size()
	
	while not polygons.is_empty() and iter < max_iter * initial_count:
		var current = polygons.pop_front()
		var i = 0
		while i < polygons.size():
			var other = polygons[i]
			var union = Geometry2D.merge_polygons(current["points"], other["points"])  # Изменено: доступ к points
			if union.size() == 1:
				current = {"points": union[0], "cells": current["cells"] + other["cells"]}  # Изменено: объединяем cells при мерж
				polygons.remove_at(i)
				i = 0  # Restart to check for more merges
				#print(root.log_string, "tiled_body_scene: merge_polygons: Merged two polygons, remaining: ", polygons.size())
			else:
				i += 1
			iter += 1
		merged.append(current)
	
	if iter >= max_iter * initial_count:
		print(root.log_string, "WARNING! merge_polygons: Лимит итераций, возможны несмёрженные")
		return merged + polygons  # Изменено: но polygons уже словари
	#print(root.log_string, "tiled_body_scene: merge_polygons: Completed with ", merged.size(), " merged polygons")
	return merged
	


func create_proximity_area():
	if proximity_area and is_instance_valid(proximity_area):
		proximity_area.queue_free()
		proximity_area = null
	
	
	# всегда сканируем всех детей и удаляем ЛЮБЫЕ старые/скопированные proximity area
	# (это решает проблему после duplicate() при сплите — старый Area2D от оригинала больше не остаётся)
	for child in get_children():
		if child is Area2D:
			var is_proximity = false
			if child.name == "ProximityArea":
				is_proximity = true
			elif child.get_child_count() > 0:
				var ch = child.get_child(0)
				if ch is CollisionShape2D and ch.shape is CircleShape2D:
					is_proximity = true
			if is_proximity:
				child.queue_free()
				if debug_proximity:
					print("create_proximity_area: removed old/duplicated proximity area from ", name)
	
	
	
	proximity_area = Area2D.new()
	proximity_area.name = "ProximityArea"
	var proximity_shape = CollisionShape2D.new()
	proximity_shape.shape = CircleShape2D.new()
	proximity_shape.shape.radius = calculate_bounding_radius()
	proximity_area.add_child(proximity_shape)
	add_child(proximity_area)
	proximity_area.body_entered.connect(_on_proximity_entered)
	proximity_area.body_exited.connect(_on_proximity_exited)
	proximity_area.collision_layer = 4
	proximity_area.collision_mask = 3
	
	proximity_area.position = center_of_mass
	
	print(root.log_string, "create_proximity_area: Proximity area created for ", name)
	
	for b in proximity_area.get_overlapping_bodies():
		if b.is_in_group("players"):
			_on_proximity_entered(b)




func _update_proximity_area() -> void:
	if not proximity_area:
		create_proximity_area()
		return
	proximity_area.position = center_of_mass
	proximity_area.get_child(0).shape.radius = calculate_bounding_radius()



func calculate_bounding_radius() -> float:
	# Простой расчет: максимальное расстояние от center_of_mass до края тайлов
	var foreground_cells = tile_map.get_used_cells()
	var background_cells = background_tile_map.get_used_cells()
	var all_cells = foreground_cells + background_cells
	var used_cells = []
	
	for cell in all_cells:
		if not used_cells.has(cell):
			used_cells.append(cell)
	
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		var occ: Array = data.get("occupied", [])
		for c in occ:
			if not used_cells.has(c):
				used_cells.append(c)
	
	
	if used_cells.is_empty():
		return 0.0
	
	# Используем встроенный center_of_mass (Godot 4.6+)
	var center = center_of_mass
	var max_dist = 0.0
	for cell in used_cells:
		# tile_map.position всегда ZERO после рефакторинга
		var cell_pos = tile_map.map_to_local(cell) * tile_map.scale
		var dist = center.distance_to(cell_pos) + tile_size.x / 2.0
		if dist > max_dist:
			max_dist = dist
	var eff_dist = (max_dist * 1.3) + tile_size.x
	return eff_dist
	
	
	
	
#endregion




func save_structures() -> Array[Dictionary]:
	var saved: Array[Dictionary] = []
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		var res: StructureResource = data.get("resource")
		if not res:
			continue
		
		saved.append({
			"anchor": anchor,
			"structure_name": res.structure_name,
			"phase": data.get("phase", StructureResource.Phase.COMPLETED),
			"orientation": data.get("orientation", 0),
			"health": data.get("health", res.max_health),
			"construction": data.get("construction", {}).duplicate()
		})
	return saved


func restore_structures(struct_data: Array[Dictionary]):
	for s in struct_data:
		var anchor: Vector2i = s.get("anchor", Vector2i.ZERO)
		var structure_name: String = s.get("structure_name", "")
		var res: StructureResource = Global.get_structure_resource(structure_name)
		if not res:
			print(root.log_string, "restore_structures: неизвестная структура ", structure_name)
			continue
		
		var phase = s.get("phase", StructureResource.Phase.COMPLETED)
		var orientation = s.get("orientation", 0)
		var health = s.get("health", res.max_health)
		var construction = s.get("construction", {}).duplicate()
		
		# Создаём визуал и коллизию
		var visual = _create_structure_visual(anchor, res, phase, orientation)
		var col_shape = _create_structure_collision(anchor, res, phase, orientation)
		
		var new_data = {
			"anchor": anchor,
			"resource": res,
			"phase": phase,
			"orientation": orientation,
			"health": health,
			"visual": visual,
			"collision_shape": col_shape,
			"construction": construction,
			"occupied": res.get_occupied_cells_rotated(anchor, orientation)
		}
		
		# Восстанавливаем ссылки на nozzle/fire для двигателей
		if phase == StructureResource.Phase.COMPLETED and res.custom_data.get("is_engine", false):
			if visual and is_instance_valid(visual):
				for sp in visual.get_children():
					if sp is Sprite2D:
						var nozzle = sp.get_node_or_null("Nozzle")
						if nozzle:
							new_data["nozzle"] = nozzle
							var fire = nozzle.get_node_or_null("Fire")
							if fire:
								new_data["fire"] = fire
						break
		
		placed_structures[anchor] = new_data
	
	# После восстановления структур пересчитываем массу и двигатели
	calculate_mass()
	if thrust_manager and thrust_manager.has_method("rebuild_engines"):
		thrust_manager.rebuild_engines()


#
#
#
#
#
func restore_tiles(foreground_data: Array, background_data: Array):
	await ensure_ready()
	if not tile_map:
		tile_map = TileMapLayer.new()
		tile_map.name = "TileMapLayer"
		add_child(tile_map)
		tile_map.tile_set = preload("res://tile_sets/tile_set_main.tres")
			
			
	tile_map.clear()  # Очищаем текущую карту перед восстановлением
	background_tile_map.clear()
	tile_block_names.clear()
	background_tile_block_names.clear()
	tile_health.clear()  # Очищаем здоровье перед восстановлением
	background_tile_health.clear()
	tile_phase.clear()
	background_tile_phase.clear()
	
	
	for i in range(8):
		var deco_layer = get_node("DecorTileMapLayer_" + directions[i])
		var bg_deco_layer = get_node("BackgroundBody/BackgroundDecorTileMapLayer_" + directions[i])
		deco_layer.clear()
		bg_deco_layer.clear()
	
	
	
	
	# восстанавливаем foreground_tiles
	for tile_dict in foreground_data:
		var cell = tile_dict["cell"]
		tile_map.set_cell(cell, tile_dict["source_id"], tile_dict["atlas_coords"], tile_dict["alt"])
		tile_block_names[cell] = tile_dict.get("block_name", "regolith")
		tile_health[cell] = tile_dict.get("health", 100.0)
		tile_phase[cell] = tile_dict.get("phase", TileResource.Phase.COMPLETED)
	
	# восстанавливаем background_tiles
	for tile_dict in background_data:
		var cell = tile_dict["cell"]
		background_tile_map.set_cell(cell, tile_dict["source_id"], tile_dict["atlas_coords"], tile_dict["alt"])
		background_tile_block_names[cell] = tile_dict.get("block_name", "regolith")
		background_tile_health[cell] = tile_dict.get("health", 100.0)
		background_tile_phase[cell] = tile_dict.get("phase", TileResource.Phase.COMPLETED)
		
		
	apply_edge_tiles()
	apply_background_edge_tiles()
	lighting_node.update_lighting()
	#var restored_count = tile_map.get_used_cells().size()
	#print("tiled_body_scene: restore_tiles: восстановлено ", tiles.size(), " тайлов, применено: ", restored_count, " для ", name)
	#update_collisions()  # убрано call_deferred, т.к. теперь после _ready
	update_body_after_tile_change([], true)
	#print("tiled_body_scene: restore_tiles: восстановлено ", tiles.size(), " тайлов для ", name, ", коллизии обновлены")


#region разрушение тайлов



func apply_damage_at_world_position(world_pos: Vector2, damage: float):
	if not _is_ready:
		print(root.log_string, "  [DAMAGE] Body not ready, skipping")
		return
	
	#print(root.log_string, "  [DAMAGE] Incoming world_pos: ", world_pos)
	#print(root.log_string, "  [DAMAGE] Body global_pos: ", global_position, " | rotation: ", rotation)
	
	# Проверка структур
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		var col_shape: CollisionShape2D = data.get("collision_shape")
		
		if col_shape and is_instance_valid(col_shape) and not col_shape.disabled:
			var shape_local_pos = col_shape.to_local(world_pos)
			
			#print(root.log_string, "  [DAMAGE] Checking structure ", anchor, 
				  #" | shape_local_pos=", shape_local_pos)
			
			if col_shape.shape is RectangleShape2D:
				var half_size = col_shape.shape.size * 0.5
				var rect = Rect2(-half_size, col_shape.shape.size)
				
				var inside = rect.has_point(shape_local_pos)
				#print(root.log_string, "    → Inside rect? ", inside, " | rect=", rect)
				
				if inside:
					#print(root.log_string, "    ✓ HIT STRUCTURE ", anchor)
					_damage_structure(anchor, damage)
					return
	
	# Если структура не найдена
	if not tile_map:
		print(root.log_string, "  [DAMAGE] No tile_map, skipping")
		return
	
	var local_pos = to_local(world_pos)
	local_pos -= tile_map.position
	local_pos /= tile_map.scale
	var cell = tile_map.local_to_map(local_pos)
	
	#print(root.log_string, "  [DAMAGE] No structure hit. Calculated cell=", cell, 
		  #" | local_pos=", local_pos)
	#
	destroy_tiles([cell], damage)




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
	var _flag_tile_destroyed = false
	var damaged_structures: Dictionary = {}   # anchor → true (чтобы не дамажить одну структуру несколько раз за кадр)



	# Здесь можно добавить эффект частиц
	
	
	for cell in cells_to_destroy:
		
		var structure_data = _get_structure_at_cell(cell)
		if structure_data:
			var anchor: Vector2i = structure_data.get("anchor", Vector2i.ZERO)
			if anchor != Vector2i.ZERO and not damaged_structures.has(anchor):
				damaged_structures[anchor] = true
				_damage_structure(anchor, damage)
			continue
		
		var tile_data = tile_map.get_cell_tile_data(cell)
		if tile_data and tile_health.has(cell):
			tile_health[cell] -= damage
			#print("Tile at ", cell, " health after: ", tile_health[cell])
			if tile_health[cell] <= 0:
				_flag_tile_destroyed = true
				
				var tile_local_pos = tile_map.map_to_local(cell) * tile_map.scale  # Получаем локальную позицию тайла относительно RigidBody2D
				var tile_offset_in_rb = tile_map.position + tile_local_pos  # Полный offset тайла относительно RigidBody2D
				var tile_pos_in_rb_rotated = tile_offset_in_rb.rotated(rotation)  # Вращаем offset
				var tile_global_pos = global_position + tile_pos_in_rb_rotated
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Destroying foreground tile at: ", cell)
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Глобальная позиция тайла: ", tile_map.to_global(tile_local_pos))
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Позиция астероида: ", position)
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Позиция TileMapLayer: ", tile_map.position)
				
				var tr = get_tile_resource_at(cell)
				var dropped_item = tr.drop_item if tr else "Regolith" #находим имя выпадающего предмета
				
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Уничтожен тайл с выпадением ", dropped_item)

				## Создаем выпадающий предмет
				var item_instance = item_scene.instantiate()
				item_instance.configure_item_type(Item.Type.RESOURCE, dropped_item)
				item_instance.linear_velocity = linear_velocity
				current_scene.add_child(item_instance)
				item_instance.global_position = tile_global_pos
				
				# === УДАЛЯЕМ ТАЙЛ И ВСЕ МЕТАДАННЫЕ ===
				tile_map.set_cell(cell, -1)  # -1 означает удаление тайла
				tile_health.erase(cell)
				tile_block_names.erase(cell)          
				tile_phase.erase(cell)                
				tile_construction.erase(cell)
				emit_signal("tile_destroyed", 1)
				update_local_edges(cell, true)
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Tile removed from tile_map at: ", cell)
				#print(root.log_string, "tiled_body_scene: destroy_tiles: Предмет ", dropped_item, "заспавнен в позиции: ", item_instance.global_position)
		
		
		
		else:  # Если основной разрушен, применяем дамаг к фону
			if background_tile_map.get_cell_source_id(cell) != -1:
				tile_data = background_tile_map.get_cell_tile_data(cell)
				if tile_data and background_tile_health.has(cell):
					background_tile_health[cell] -= damage
					if background_tile_health[cell] <= 0:
						_flag_tile_destroyed = true
						var tile_local_pos = background_tile_map.map_to_local(cell) * background_tile_map.scale  # Получаем локальную позицию тайла относительно RigidBody2D
						var tile_offset_in_rb = background_tile_map.position + tile_local_pos  # Полный offset тайла относительно RigidBody2D
						var tile_pos_in_rb_rotated = tile_offset_in_rb.rotated(rotation)  # Вращаем offset
						var tile_global_pos = global_position + tile_pos_in_rb_rotated
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Destroying background tile at: ", cell)
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Глобальная позиция тайла: ", tile_map.to_global(tile_local_pos))
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Позиция астероида: ", position)
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Позиция TileMapLayer: ", tile_map.position)
						
						var tr = get_tile_resource_at(cell, true)
						var dropped_item = tr.drop_item if tr else "Regolith" #находим имя выпадающего предмета
						
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Уничтожен фоновый тайл с выпадением ", dropped_item)

						## Создаем выпадающий предмет
						var item_instance = item_scene.instantiate()
						item_instance.configure_item_type(Item.Type.RESOURCE, dropped_item)
						item_instance.linear_velocity = linear_velocity
						current_scene.add_child(item_instance)
						item_instance.global_position = tile_global_pos
						
						# === УДАЛЯЕМ ТАЙЛ И ВСЮ МЕТАДАННЫЕ (background) ===
						background_tile_map.set_cell(cell, -1)  # -1 означает удаление тайла
						background_tile_health.erase(cell)
						background_tile_block_names.erase(cell)
						background_tile_phase.erase(cell)
						background_tile_construction.erase(cell)
						
						
						emit_signal("tile_destroyed", 1)
						update_local_edges(cell, false)
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Tile removed from background_tile_map at: ", cell)
						#print(root.log_string, "tiled_body_scene: destroy_tiles: Предмет ", dropped_item, "заспавнен в позиции: ", item_instance.global_position)


	var foreground_used = tile_map.get_used_cells()
	var background_used = background_tile_map.get_used_cells()
	var all_used = foreground_used + background_used
	var unique_all = []
	for cell in all_used:
		if not unique_all.has(cell):
			unique_all.append(cell)
	#print(root.log_string, "tiled_body_scene: destroy_tiles: Оставшиеся тайлы: ", unique_all.size())
	if unique_all.size() == 0 and placed_structures.is_empty():
		print(root.log_string, "Все тайлы и структуры удалены, удаляем объект")
		queue_free()  # Удаляем RigidBody2D
		return
	
	if _flag_tile_destroyed: 
		 # Обновляем коллизии и проверяем на разламывание
		update_collision_after_destruction(cells_to_destroy)
		#update_body_after_tile_change(cells_to_destroy)
		late_update_lighting(20)
		#print(root.log_string, "tiled_body_scene: destroy_tiles: Tile destroyed, calling update_collision_after_destruction")
	#else:
		#print(root.log_string, "tiled_body_scene: destroy_tiles: Damage applied, no tile destroyed - skipping collision update for ", name)


func _damage_structure(anchor: Vector2i, damage: float):
	print(root.log_string, "  [DAMAGE] >>> _damage_structure called! anchor=", anchor, " damage=", damage)
	
	if not placed_structures.has(anchor):
		print(root.log_string, "  [DAMAGE] ERROR: anchor not in placed_structures!")
		return
	
	var data = placed_structures[anchor]
	var current_health = data.get("health", 0.0)
	var new_health = current_health - damage
	
	print(root.log_string, "    Health: ", current_health, " → ", new_health)
	
	data["health"] = new_health
	
	if new_health <= 0.0:
		print(root.log_string, "    STRUCTURE DESTROYED → remove_structure(", anchor, ")")
		remove_structure(anchor)


func update_local_edges(cell: Vector2i, is_foreground: bool):
	# Local update for decorative edges around a destroyed cell
	var target_tile_map = tile_map if is_foreground else background_tile_map
	var prefix = "" if is_foreground else "Background"
	var base_path = "" if is_foreground else "BackgroundBody/"
	
	# Step 1: Clear decos that were set by this (now destroyed) cell on its former empty neighbors
	for i in range(8):
		var p = cell + offsets[i]
		var deco_layer = get_node_or_null(base_path + prefix + "DecorTileMapLayer_" + directions[i])
		if deco_layer:
			deco_layer.set_cell(p, -1)  # Clear the deco set by this cell
	
	# Step 2: Add new decos on the now empty cell from its current neighbors
	for i in range(8):
		var neighbor = cell + offsets[i]
		var neighbor_source = target_tile_map.get_cell_source_id(neighbor)  # Получаем source_id соседа
		
		if neighbor_source != -1:  # Neighbor still has tile
			var offset_from_neighbor = -offsets[i]
			var opposite_i = offsets.find(offset_from_neighbor)
			if opposite_i != -1:
				var opp_dir = directions[opposite_i]
				var deco_layer = get_node_or_null(base_path + prefix + "DecorTileMapLayer_" + opp_dir)
				if deco_layer:
					var coords = direction_to_coords(opp_dir)
					var source_id = deco_layer.get_cell_source_id(cell)  # Новое: проверяем существующую декорацию
					if source_id == -1 or neighbor_source < source_id:
						deco_layer.set_cell(cell, neighbor_source, coords)  # Set deco on empty cell



#
#
func update_collision_after_destruction(affected_cells: Array): #подфункция destroy_tiles
	#расширяем affected_cells на соседей для проверки connectivity
	print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Starting for affected cells: ", affected_cells)
	var expanded_affected = affected_cells.duplicate()
	for cell in affected_cells:
		for offset in offsets:  # Добавляем соседей разрушенных клеток
			var neighbor = cell + offset
			if not expanded_affected.has(neighbor) and (tile_map.get_cell_source_id(neighbor) != -1 or background_tile_map.get_cell_source_id(neighbor) != -1):
				expanded_affected.append(neighbor)
	print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Expanded affected cells: ", expanded_affected)
	
	
	var foreground_cells = tile_map.get_used_cells()
	var background_cells = background_tile_map.get_used_cells()
	var all_cells = foreground_cells + background_cells
	var unique_used = []
	
	for cell in all_cells:
		if not unique_used.has(cell):
			unique_used.append(cell)
	
	
	for data_dict in placed_structures.values():
		var occ: Array = data_dict.get("occupied", [])
		for c in occ:
			if not unique_used.has(c):
				unique_used.append(c)
	
	print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Unique used cells for clustering: ", unique_used.size)
	
	var clusters = []
	var visited: Dictionary = {}
	var used_dict: Dictionary = {}
	for cell in unique_used:
		used_dict[cell] = true
		
	for cell in unique_used:
		if cell in visited:
			continue
		var cluster = flood_fill(cell, used_dict, visited)
		if cluster.size() > 0:
			clusters.append(cluster)
	print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Found clusters: ", clusters.size())
	
	
	if clusters.size() > 1:  # разделяем только если локально обнаружены множественные кластеры
		split_into_clusters(clusters)  # передаем clusters для обработки только затронутых
		print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Multiple clusters detected, calling split_into_clusters")
	else:
		update_body_after_tile_change(expanded_affected) # обновляем тело
		print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Single cluster, calling update_collisions")
	print(root.log_string, "tiled_body_scene: update_collision_after_destruction: Completed")
#endregion




func apply_edge_tiles():
	await ensure_ready()
	if is_generating:
		return
	if not tile_map:
		return

	# Очищаем все декоративные слои
	for dir in directions:
		var deco_layer = get_node_or_null("DecorTileMapLayer_" + dir)
		if deco_layer:
			deco_layer.clear()

	var used_cells = tile_map.get_used_cells()

	for cell in used_cells:
		var current_source = tile_map.get_cell_source_id(cell)  # Получаем source_id текущей клетки
		for i in range(8):
			var neighbor = cell + offsets[i]
			var neighbor_source = tile_map.get_cell_source_id(neighbor)  # Получаем source_id соседа
			if neighbor_source == -1 or neighbor_source > current_source:  # устанавливаем если пусто или не приоритетный тип
				var deco_layer = get_node("DecorTileMapLayer_" + directions[i])
				var coords = direction_to_coords(directions[i])  # Получаем coords из атласа для этого направления
				var existing_source = deco_layer.get_cell_source_id(neighbor)
				if existing_source == -1 or current_source > existing_source:
					deco_layer.set_cell(neighbor, current_source, coords)  # Устанавливаем на позиции пустых соседей cell
				else:
					deco_layer.set_cell(neighbor, existing_source, coords) # избыточно, но должно решать баг с неправильной расстановкой





func direction_to_coords(direction: String) -> Vector2i:
	match direction:
		"north": return Vector2i(1, 0)  # Декорация для нижнего края (поскольку north empty значит нижний край виден)
		"south": return Vector2i(1, 2)  # Верхний край
		"east": return Vector2i(2, 1)   # Правый край
		"west": return Vector2i(0, 1)   # Левый край
		"northeast": return Vector2i(2, 0)  # Нижний-левый угол (адаптировано для диагонали)
		"northwest": return Vector2i(0, 0)  # Нижний-правый угол
		"southeast": return Vector2i(2, 2)  # Верхний-левый угол
		"southwest": return Vector2i(0, 2)  # Верхний-правый угол
	return Vector2i(1, 1)  # Default



# функция для применения декора к фону (аналог apply_edge_tiles)
func apply_background_edge_tiles():
	await ensure_ready()
	if not background_tile_map:
		return

	# Очищаем все фоновые декоративные слои
	for dir in directions:
		var bg_deco_layer = get_node_or_null("BackgroundBody/BackgroundDecorTileMapLayer_" + dir)
		if bg_deco_layer:
			bg_deco_layer.clear()

	var used_cells = background_tile_map.get_used_cells()
	for cell in used_cells:
		var current_source = background_tile_map.get_cell_source_id(cell)  # Получаем source_id текущей клетки
		for i in range(8):
			var neighbor = cell + offsets[i]
			var neighbor_source = background_tile_map.get_cell_source_id(neighbor)  # Получаем source_id соседа
			if neighbor_source == -1 or neighbor_source < current_source:  # Если сосед пустой или другой тип, добавляем декорацию для этого направления
				var bg_deco_layer = get_node("BackgroundBody/BackgroundDecorTileMapLayer_" + directions[i])
				var coords = direction_to_coords(directions[i])  # Получаем coords из атласа для этого направления
				var existing_source = bg_deco_layer.get_cell_source_id(neighbor)
				if existing_source == -1 or current_source < neighbor_source:
						bg_deco_layer.set_cell(neighbor, current_source, coords)  # Устанавливаем на позиции cell + offset (наложение)



func late_update_lighting(ticks: int):
	await ensure_ready()
	if is_generating:
		while is_generating: # Ждём, пока генерация полностью закончится
			await get_tree().physics_frame
	#блять какой же это кривой костыль, но он работает
	for i in range(ticks):
		await get_tree().physics_frame
	
	lighting_node.update_lighting()







func refresh_tile_visual(cell: Vector2i, is_background: bool = false) -> void:
	var target_map = background_tile_map if is_background else tile_map
	var target_phase_dict = background_tile_phase if is_background else tile_phase
	var target_names = background_tile_block_names if is_background else tile_block_names
	
	var block_name = target_names.get(cell)
	if not block_name:
		return
	
	var tr: TileResource = Global.get_tile_resource(block_name)
	if not tr:
		return
	
	var phase = target_phase_dict.get(cell, TileResource.Phase.COMPLETED)
	var visual = tr.get_phase_visual(phase)
	
	# Принудительно применяем визуал
	target_map.set_cell(cell, visual["source_id"], visual["atlas_coords"])
	
	#var td = target_map.get_cell_tile_data(cell)
	#if td and visual.has("modulate"):
		#td.modulate = visual["modulate"]
	
	# print(root.log_string, "refresh_tile_visual: ", block_name, " cell=", cell, " phase=", phase)




#region Строительство


func get_snap_position(world_pos: Vector2) -> Vector2:
	if not is_instance_valid(tile_map):
		return world_pos

	var local_pos = to_local(world_pos)
	local_pos -= tile_map.position
	local_pos /= tile_map.scale
	
	var cursor_cell = tile_map.local_to_map(local_pos)

	# 1. Если тело полностью пустое — первый блок можно ставить куда угодно
	if tile_map.get_used_cells().is_empty() and background_tile_map.get_used_cells().is_empty():
		var snapped = tile_map.map_to_local(cursor_cell) * tile_map.scale + tile_map.position
		return to_global(snapped)

	# 2. Ищем все пустые клетки, которые примыкают хотя бы одной стороной к существующему блоку
	# Кандидаты: пустые foreground-клетки, примыкающие к любой структуре (foreground + background)
	var candidates: Array[Vector2i] = []
	for used_cell in tile_map.get_used_cells():
		for offset in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var candidate = used_cell + offset
			if tile_map.get_cell_source_id(candidate) == -1 and not candidates.has(candidate):
				candidates.append(candidate)
	
	# Дополнительно: клетки, где есть background, но нет foreground (можно ставить foreground поверх background)
	for bg_cell in background_tile_map.get_used_cells():
		if tile_map.get_cell_source_id(bg_cell) == -1:
			for offset in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
				var candidate = bg_cell + offset
				if tile_map.get_cell_source_id(candidate) == -1 and not candidates.has(candidate):
					candidates.append(candidate)

	if candidates.is_empty():
		return world_pos  # ничего не нашли
	
	# 3. Среди кандидатов выбираем ближайший к курсору
	var best_cell = candidates[0]
	var best_dist = INF

	for candidate in candidates:
		var cell_center = tile_map.map_to_local(candidate) * tile_map.scale + tile_map.position
		var dist = to_global(cell_center).distance_to(world_pos)
		if dist < best_dist:
			best_dist = dist
			best_cell = candidate

	const MAX_ATTACH_SNAP_DIST: float = 80.0
	
	if best_dist > MAX_ATTACH_SNAP_DIST:
		return world_pos

	var snapped = tile_map.map_to_local(best_cell) * tile_map.scale + tile_map.position
	return to_global(snapped)



func world_to_tile_cell(world_pos: Vector2) -> Vector2i:
	if not is_instance_valid(tile_map):
		return Vector2i.ZERO
	
	var local = to_local(world_pos)
	local -= tile_map.position
	local /= tile_map.scale
	return tile_map.local_to_map(local)





func place_blueprint(cell: Vector2i, blueprint: TileResource) -> bool:
	await ensure_ready()
	
	#print(root.log_string, "=== TiledBody.place_blueprint START ===", blueprint.block_name, " cell=", cell)
	
	# === Независимая проверка слоёв ===
	# Сначала пытаемся поставить на фон, если там пусто.
	# Если фон занят — пытаемся поставить на основной слой.
	var bg_free = background_tile_map.get_cell_source_id(cell) == -1
	var main_free = not _is_main_layer_occupied(cell)
	
	var target_map: TileMapLayer
	var target_names: Dictionary
	var target_health: Dictionary
	var target_phase_dict: Dictionary
	var target_construction: Dictionary
	var is_background: bool
	
	if bg_free:
		# Предпочитаем фон
		target_map = background_tile_map
		target_names = background_tile_block_names
		target_health = background_tile_health
		target_phase_dict = background_tile_phase
		target_construction = background_tile_construction
		is_background = true
	elif main_free:
		# Дополнительная защита: даже если _is_main_layer_occupied каким-то образом пропустил,
		# явно проверяем структуры перед размещением тайла на основном слое.
		if _get_structure_at_cell(cell):
			print(root.log_string, "place_blueprint: клетка занята структурой (солнечная панель и т.п.) — размещение тайла запрещено")
			return false
		
		target_map = tile_map
		target_names = tile_block_names
		target_health = tile_health
		target_phase_dict = tile_phase
		target_construction = tile_construction
		is_background = false
	else:
		print(root.log_string, "place_blueprint: и фон, и основной слой заняты в этой клетке!")
		return false
	
	if not _is_valid_connected_position(cell, is_background):
		print(root.log_string, "TiledBody: нельзя разместить — блок не примыкает к конструкции!")
		return false
	
	var phase = TileResource.Phase.BLUEPRINT
	var visual = blueprint.get_phase_visual(phase)
	
	target_map.set_cell(cell, visual["source_id"], visual["atlas_coords"])
	target_names[cell] = blueprint.block_name
	target_health[cell] = 1
	target_phase_dict[cell] = phase
	target_construction[cell] = {}  # Инициализируем прогресс строительства # пока ничего не вложено
	
	#print(root.log_string, "place_blueprint: УСПЕШНО записана фаза BLUEPRINT в cell=", cell, 
		  #" | background=", is_background, 
		  #" | target_phase_dict.has(cell)=", target_phase_dict.has(cell),
		  #" | значение фазы=", target_phase_dict[cell])
	
	
	#var td = target_map.get_cell_tile_data(cell)
	#if td and visual.has("modulate"):
		#td.modulate = visual["modulate"]

	apply_edge_tiles()
	apply_background_edge_tiles()
	refresh_tile_visual(cell, is_background)
	#call_deferred("update_collisions", [cell])
	update_body_after_tile_change([cell])
	late_update_lighting(10)

	var layer_name = "background" if is_background else "foreground"
	#print(root.log_string, "TiledBody: размещён чертёж ", blueprint.display_name, " в клетке ", cell, " (", layer_name, ")")
	return true


func _is_valid_connected_position(cell: Vector2i, is_background: bool = false) -> bool:
	# Самопроверка клетки зависит от слоя, на который мы пытаемся поставить.
	# Это позволяет ставить фоновые блоки в тех же клетках, где уже есть структуры/тайлы на основном слое.
	if is_background:
		# При размещении на фоне — проверяем только саму фоновую клетку
		if background_tile_map.get_cell_source_id(cell) != -1:
			return false
	else:
		# При размещении на основном слое — основной слой (включая структуры) не должен быть занят
		if _is_main_layer_occupied(cell):
			return false
	
	# Если тело полностью пустое — первый блок можно ставить куда угодно
	if tile_map.get_used_cells().is_empty() and background_tile_map.get_used_cells().is_empty() and placed_structures.is_empty():
		return true
	
	# Проверяем соседей — можно прилипать и к фону, и к переднему слою, и к структурам
	# (независимо от того, на какой слой мы сами ставим)
	for offset in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var neighbor = cell + offset
		if tile_map.get_cell_source_id(neighbor) != -1 or background_tile_map.get_cell_source_id(neighbor) != -1:
			return true
		if _get_structure_at_cell(neighbor) != null:
			return true
	return false






func construct_tile(cell: Vector2i, tool_item: Item, player_inventory: Inventory) -> bool:
	await ensure_ready()
	
	print(root.log_string, "TiledBody.construct_tile: cell=", cell, " tool=", tool_item.name)
	
	# === ПРИОРИТЕТ СТРОИТЕЛЬСТВА ===
	# 1. Незавершённый фон (высший приоритет)
	# 2. Незавершённый передний план
	# 3. Незавершённая структура
	#
	# Готовые блоки на переднем плане НЕ должны блокировать строительство структур над ними.

	var bg_has_blueprint = background_tile_map.get_cell_source_id(cell) != -1
	var fg_has_blueprint = tile_map.get_cell_source_id(cell) != -1
	var structure_data = _get_structure_at_cell(cell)
	
	# Проверяем фон только если он требует строительства
	if bg_has_blueprint:
		var bg_phase = background_tile_phase.get(cell, TileResource.Phase.COMPLETED)
		if bg_phase != TileResource.Phase.COMPLETED:
			var target_phase = background_tile_phase
			var target_construction = background_tile_construction
			var target_names = background_tile_block_names
			var target_health = background_tile_health
			
			var block_name = target_names.get(cell)
			var blueprint = Global.get_tile_resource(block_name)
			if not blueprint:
				print(root.log_string, "   → фоновая клетка пустая или blueprint не найден")
				return false
			
			return _do_construct_tile_logic(cell, blueprint, tool_item, player_inventory, 
				background_tile_map, target_phase, target_construction, target_names, target_health, true)
	
	# Проверяем передний план только если он требует строительства
	if fg_has_blueprint:
		var fg_phase = tile_phase.get(cell, TileResource.Phase.COMPLETED)
		if fg_phase != TileResource.Phase.COMPLETED:
			var target_phase = tile_phase
			var target_construction = tile_construction
			var target_names = tile_block_names
			var target_health = tile_health
			
			var block_name = target_names.get(cell)
			var blueprint = Global.get_tile_resource(block_name)
			if not blueprint:
				print(root.log_string, "   → клетка пустая")
				return false
			
			return _do_construct_tile_logic(cell, blueprint, tool_item, player_inventory,
				tile_map, target_phase, target_construction, target_names, target_health, false)
	
	# Структуры проверяем в последнюю очередь (или когда нет незавершённых тайлов)
	if structure_data:
		var struct_phase = structure_data.get("phase", StructureResource.Phase.COMPLETED)
		if struct_phase != StructureResource.Phase.COMPLETED:
			return _construct_structure(cell, structure_data, tool_item, player_inventory)
	
	print(root.log_string, "   → клетка пустая или всё уже построено")
	return false
	

	

	
	
	#var current_phase = target_phase.get(cell, TileResource.Phase.COMPLETED)
	#if current_phase == TileResource.Phase.COMPLETED:
		#print(root.log_string, "   → блок уже готов")
		#return false
	#
	#var requirements = blueprint.build_requirements
	#var anything_changed = false
	#
	#var progress: Dictionary = target_construction.get(cell, {})
	#if progress == null:
		#progress = {}
		#target_construction[cell] = progress
	#
	#
	## === РАСХОД РЕСУРСОВ ИЗ ИНВЕНТАРЯ ИГРОКА ===	
	#for req in requirements:
		#var item_name = req.item_name
		#var needed = req.quantity
		#var already = progress.get(item_name, 0)
		#var still_needed = needed - already
		#
		#if still_needed <= 0:
			#continue
		#
		## Ищем в инвентаре игрока
		#for i in range(player_inventory.items.size()):
			#var inv_item = player_inventory.items[i]
			#if inv_item and inv_item.name == item_name and inv_item.quantity > 0:
				#progress[item_name] = already + 1
				#inv_item.quantity -= 1
				#anything_changed = true
				#print(root.log_string, "   → вложено 1 × ", item_name)
				#break
	#
	#if not anything_changed:
		#print(root.log_string, "   → в инвентаре нет нужных ресурсов")
		#return false
	#
	## Проверяем, готов ли блок
	#var is_complete = true
	#for req in requirements:
		#if progress.get(req.item_name, 0) < req.quantity:
			#is_complete = false
			#break
		#
		#
	##call_deferred("update_collisions", [cell])
	#update_body_after_tile_change([cell])
	#late_update_lighting(5)
	#
	#
	#var new_phase = TileResource.Phase.COMPLETED if is_complete else TileResource.Phase.CONSTRUCTING
	#target_phase[cell] = new_phase
	#
	## === ПРИМЕНЕНИЕ ВИЗУАЛА ===
	#var visual = blueprint.get_phase_visual(new_phase)
	#target_map.set_cell(cell, visual["source_id"], visual["atlas_coords"])
	#
	#
	#
	## === ОБНОВЛЕНИЕ ЗДОРОВЬЯ ===
	#var max_h = blueprint.max_health
	#if is_complete:
		#target_health[cell] = max_h
	#else:
		## Промежуточное здоровье (от 1 до ~80% от max_health)
		#var total_needed = 0
		#var total_invested = 0
		#for req in requirements:
			#total_needed += req.quantity
			#total_invested += progress.get(req.item_name, 0)
		#var progress_ratio = float(total_invested) / total_needed if total_needed > 0 else 0.0
		#target_health[cell] = 1.0 + (max_h - 1.0) * progress_ratio * 0.8   # 80% здоровья на полной постройке
	#
	#
	#
	#
	#
	#
	#refresh_tile_visual(cell, is_background)
	##var td = target_map.get_cell_tile_data(cell)
	##if td and visual.has("modulate"):
		##td.modulate = visual["modulate"]
	#
	#print(root.log_string, "   → фаза изменена на ", "COMPLETED" if is_complete else "CONSTRUCTING", 
		  #" | слой=", "foreground" if is_foreground else "background")
	#
	#
	#
	#return true


# === Общая логика строительства обычного тайла (фон или передний план) ===
func _do_construct_tile_logic(cell: Vector2i, blueprint: TileResource, tool_item: Item, player_inventory: Inventory,
		target_map: TileMapLayer, target_phase: Dictionary, target_construction: Dictionary,
		target_names: Dictionary, target_health: Dictionary, is_background: bool) -> bool:

	if target_map.get_cell_source_id(cell) == -1:
		print(root.log_string, "   → клетка пустая")
		return false
	
	var block_name = target_names.get(cell)
	if not block_name:
		print(root.log_string, "   → blueprint не найден")
		return false
	
	# === ПРОВЕРКА ИНСТРУМЕНТА ===
	if tool_item.name != blueprint.required_tool:
		print(root.log_string, "   → нужен ", blueprint.required_tool, ", а в руке ", tool_item.name)
		return false
	
	#var current_phase = target_phase.get(cell, TileResource.Phase.COMPLETED)
	#if current_phase == TileResource.Phase.COMPLETED:
	#	print(root.log_string, "   → блок уже готов")
	#	return false
	
	var requirements = blueprint.build_requirements
	var anything_changed = false
	
	var progress: Dictionary = target_construction.get(cell, {})
	if progress == null:
		progress = {}
		target_construction[cell] = progress
	
	# === РАСХОД РЕСУРСОВ ===
	for req in requirements:
		var item_name = req.item_name
		var needed = req.quantity
		var already = progress.get(item_name, 0)
		var still_needed = needed - already
		
		if still_needed <= 0:
			continue
		
		for i in range(player_inventory.items.size()):
			var inv_item = player_inventory.items[i]
			if inv_item and inv_item.name == item_name and inv_item.quantity > 0:
				progress[item_name] = already + 1
				player_inventory.remove_item(i)
				anything_changed = true
				print(root.log_string, "   → вложено 1 × ", item_name)
				break
	
	if not anything_changed:
		print(root.log_string, "   → в инвентаре нет нужных ресурсов")
		return false
	
	# Проверяем завершение
	var is_complete = true
	for req in requirements:
		if progress.get(req.item_name, 0) < req.quantity:
			is_complete = false
			break
	
	update_body_after_tile_change([cell])
	late_update_lighting(5)
	
	var new_phase = TileResource.Phase.COMPLETED if is_complete else TileResource.Phase.CONSTRUCTING
	target_phase[cell] = new_phase
	
	var visual = blueprint.get_phase_visual(new_phase)
	target_map.set_cell(cell, visual["source_id"], visual["atlas_coords"])
	
	# Обновление здоровья
	var max_h = blueprint.max_health
	if is_complete:
		target_health[cell] = max_h
	else:
		var total_needed = 0
		var total_invested = 0
		for req in requirements:
			total_needed += req.quantity
			total_invested += progress.get(req.item_name, 0)
		var progress_ratio = float(total_invested) / total_needed if total_needed > 0 else 0.0
		target_health[cell] = 1.0 + (max_h - 1.0) * progress_ratio * 0.8
	
	return true


# === ВНУТРЕННЯЯ ЛОГИКА СТРОИТЕЛЬСТВА СТРУКТУР ===
func _construct_structure(cell: Vector2i, structure_data: Dictionary, tool_item: Item, player_inventory: Inventory) -> bool:
	var structure: StructureResource = structure_data.get("resource")
	if not structure:
		print(root.log_string, "   → структура повреждена (нет ресурса)")
		return false
	
	var current_phase = structure_data.get("phase", StructureResource.Phase.COMPLETED)
	if current_phase == StructureResource.Phase.COMPLETED:
		print(root.log_string, "   → структура уже готова")
		return false
	
	if tool_item.name != structure.required_tool:
		print(root.log_string, "   → нужен ", structure.required_tool, ", а в руке ", tool_item.name)
		return false
	
	var progress: Dictionary = structure_data.get("construction", {})
	if progress == null:
		progress = {}
		structure_data["construction"] = progress
	
	var requirements = structure.build_requirements
	var anything_changed = false
	
	for req in requirements:
		var item_name = req.item_name
		var needed = req.quantity
		var already = progress.get(item_name, 0)
		var still_needed = needed - already
		
		if still_needed <= 0:
			continue
		
		for i in range(player_inventory.items.size()):
			var inv_item = player_inventory.items[i]
			if inv_item and inv_item.name == item_name and inv_item.quantity > 0:
				progress[item_name] = already + 1
				player_inventory.remove_item(i)
				anything_changed = true
				print(root.log_string, "   → вложено 1 × ", item_name, " в структуру")
				break
	
	if not anything_changed:
		print(root.log_string, "   → в инвентаре нет нужных ресурсов для структуры")
		return false
	
	# Проверяем, завершено ли строительство
	var is_complete = true
	for req in requirements:
		if progress.get(req.item_name, 0) < req.quantity:
			is_complete = false
			break
	
	# обновляем health структуры пропорционально вложенным ресурсам (как у тайлов)
	var total_needed: int = 0
	var total_invested: int = 0
	for req in requirements:
		total_needed += req.quantity
		total_invested += progress.get(req.item_name, 0)
	var progress_ratio = float(total_invested) / total_needed if total_needed > 0 else 0.0
	if is_complete:
		structure_data["health"] = structure.max_health
	else:
		structure_data["health"] = max(1.0, structure.max_health * progress_ratio * 0.85)  # ~85% на финальной стадии
	
	
	var new_phase = StructureResource.Phase.COMPLETED if is_complete else StructureResource.Phase.CONSTRUCTING
	
	if new_phase != current_phase:
		structure_data["phase"] = new_phase
		
		# Пересоздаём визуал структуры под новую фазу
		var old_visual = structure_data.get("visual")
		if old_visual and is_instance_valid(old_visual):
			old_visual.queue_free()
		
		# Находим настоящий anchor этой структуры (ключ в словаре)
		var actual_anchor: Vector2i = structure_data.get("anchor", cell)
		
		var orientation = structure_data.get("orientation", 0)
		var new_visual = _create_structure_visual(actual_anchor, structure, new_phase, orientation)
		structure_data["visual"] = new_visual
		
		# Обновляем коллизию — прямой ребёнок тела. Ссылка только для cleanup при удалении структуры.
		var old_col = structure_data.get("collision_shape")
		if old_col and is_instance_valid(old_col):
			old_col.queue_free()
			structure_data["collision_shape"] = null
		
		var new_col = _create_structure_collision(actual_anchor, structure, new_phase, orientation)
		if new_col:
			structure_data["collision_shape"] = new_col
		
		print(root.log_string, "   → структура перешла в фазу: ", "ГОТОВА" if is_complete else "СТРОИТСЯ")
		
		# Пересчитываем центр масс тела (на случай если масса структуры зависит от фазы в будущем)
		calculate_mass()
		
		if thrust_manager and thrust_manager.has_method("rebuild_engines"):
			thrust_manager.rebuild_engines()
	
	late_update_lighting(5)
	return true







func deconstruct_tile(cell: Vector2i, tool_item: Item, player_inventory: Inventory) -> bool:
	await ensure_ready()
	
	print(root.log_string, "=== TiledBody.deconstruct_tile START === cell=", cell, " | tool=", tool_item.name if tool_item else "null")
	
	
	var structure_data = _get_structure_at_cell(cell)
	if structure_data:
		return _deconstruct_structure(cell, structure_data, tool_item, player_inventory)
	
	# Определяем слой (foreground имеет приоритет)
	var is_background = false
	var target_map: TileMapLayer = tile_map
	var target_names: Dictionary = tile_block_names
	var target_health: Dictionary = tile_health
	var target_phase: Dictionary = tile_phase
	var target_construction: Dictionary = tile_construction
	
	var block_name = tile_block_names.get(cell)
	if not block_name:
		block_name = background_tile_block_names.get(cell)
		if block_name:
			is_background = true
			target_map = background_tile_map
			target_names = background_tile_block_names
			target_health = background_tile_health
			target_phase = background_tile_phase
			target_construction = background_tile_construction
		else:
			print(root.log_string, "deconstruct_tile: клетка пустая")
			return false
	
	var tr: TileResource = get_tile_resource_at(cell, is_background)
	if not tr or tr.is_natural:
		print(root.log_string, "deconstruct_tile: нельзя разбирать природный/неизвестный блок")
		return false
	
	var current_health = target_health.get(cell, tr.max_health)
	var max_h = tr.max_health
	
	# === ИНИЦИАЛИЗАЦИЯ РАЗБОРКИ (первый удар по готовому блоку) ===
	if not target_construction.has(cell) or target_construction[cell].is_empty():
		target_construction[cell] = {}
		var requirements = tr.build_requirements if "build_requirements" in tr else []
		for req in requirements:
			target_construction[cell][req.item_name] = req.quantity
		print(root.log_string, "deconstruct_tile: ИНИЦИАЛИЗИРОВАНА разборка. Осталось вернуть: ", target_construction[cell])
	
	var progress: Dictionary = target_construction[cell]
	var recovered_something = false
	
	# === 1. Пытаемся вернуть ОДИН ресурс ===
	for item_name in progress.keys():
		if progress[item_name] > 0:
			var returned_item = Global.get_item_by_name(item_name)
			if returned_item:
				returned_item.quantity = 1
				
				# КРИТИЧНАЯ ПРОВЕРКА НА МЕСТО В ИНВЕНТАРЕ
				if not player_inventory.can_add_item(returned_item):
					print(root.log_string, "deconstruct_tile: НЕТ МЕСТА в инвентаре для ", item_name, "! Разборка приостановлена.")
					return false  # ← НИЧЕГО НЕ МЕНЯЕМ В БЛОКЕ
				
				# Место есть — добавляем
				if player_inventory.add_item(returned_item):
					progress[item_name] -= 1
					recovered_something = true
					print(root.log_string, "   → Извлечено 1 × ", item_name, " (осталось: ", progress[item_name], ")")
					if progress[item_name] <= 0:
						progress.erase(item_name)
					break
				else:
					print(root.log_string, "deconstruct_tile: add_item вернул false несмотря на can_add_item")
					return false
	
	# Если ничего не извлекли — выходим (инвентарь забит)
	if not recovered_something:
		return false
	
	
	# === 2. ПРОПОРЦИОНАЛЬНОЕ ОБНОВЛЕНИЕ ЗДОРОВЬЯ ===
	var total_required: int = 0
	var remaining: int = 0
	var requirements = tr.build_requirements if "build_requirements" in tr else []
	for req in requirements:
		total_required += req.quantity
	
	for qty in progress.values():
		remaining += qty
	
	var health_ratio = float(remaining) / total_required if total_required > 0 else 0.0
	target_health[cell] = max(1.0, tr.max_health * health_ratio)
	
	print(root.log_string, "   → Прогресс разборки: ", remaining, "/", total_required, " | health = ", target_health[cell])
	
	
	
	# === 3. Проверяем, можно ли полностью удалить блок ===
	var all_returned = progress.is_empty()
	if all_returned:
		# Финальный удар — блок полностью разобран
		target_map.set_cell(cell, -1)
		target_names.erase(cell)
		target_health.erase(cell)
		target_phase.erase(cell)
		target_construction.erase(cell)
		
		# Обновляем края
		if is_background:
			apply_background_edge_tiles()
			update_local_edges(cell, false)
		else:
			apply_edge_tiles()
			update_local_edges(cell, true)
		
		call_deferred("update_collision_after_destruction", [cell])
		late_update_lighting(10)
		
		# Если тело полностью пустое — удаляем RigidBody
		if tile_map.get_used_cells().is_empty() and background_tile_map.get_used_cells().is_empty():
			print(root.log_string, "deconstruct_tile: тело полностью разобрано → queue_free")
			queue_free()
		
		print(root.log_string, "deconstruct_tile: БЛОК ПОЛНОСТЬЮ РАЗОБРАН И УДАЛЁН")
		return true
	
	# === Промежуточное обновление (блок ещё жив) ===
	refresh_tile_visual(cell, is_background)
	if is_background:
		apply_background_edge_tiles()
	else:
		apply_edge_tiles()
	
	#call_deferred("update_collisions", [cell])
	update_body_after_tile_change([cell])
	late_update_lighting(8)
	
	print(root.log_string, "deconstruct_tile: Промежуточная разборка ", block_name, " (здоровье=", target_health[cell], ")")
	return true




func _deconstruct_structure(cell: Vector2i, structure_data: Dictionary, tool_item: Item, player_inventory: Inventory) -> bool:
	var structure: StructureResource = structure_data.get("resource")
	if not structure:
		print(root.log_string, "   → структура повреждена (нет ресурса)")
		return false
	
	# Находим настоящий anchor
	var anchor: Vector2i = structure_data.get("anchor", Vector2i.ZERO)
	if anchor == Vector2i.ZERO:
		print(root.log_string, "   → в структуре нет поля 'anchor'")
		
	#for a in placed_structures.keys():
		#if is_same(placed_structures[a], structure_data):
			#anchor = a
			#break
	#if anchor == Vector2i.ZERO:
		#print(root.log_string, "   → не удалось найти anchor структуры (is_same не сработал)")
		#return false
	
	var phase = structure_data.get("phase", StructureResource.Phase.COMPLETED)
	var progress: Dictionary = structure_data.get("construction", {})
	if progress == null:
		progress = {}
		structure_data["construction"] = progress
	
	var requirements = structure.build_requirements
	var anything_returned = false
	
	# BLUEPRINT или пустой construction — сразу удаляем (отмена размещения)
	if phase == StructureResource.Phase.BLUEPRINT or progress.is_empty():
		remove_structure(anchor)
		print(root.log_string, "   → структура (чертеж/пустая) удалена")
		late_update_lighting(5)
		return true
	
	# Пытаемся вернуть ОДИН ресурс (точно как в deconstruct_tile для тайлов)
	for item_name in progress.keys():
		if progress[item_name] > 0:
			var returned_item = Global.get_item_by_name(item_name)
			if returned_item:
				returned_item.quantity = 1
				
				if not player_inventory.can_add_item(returned_item):
					print(root.log_string, "   → НЕТ МЕСТА в инвентаре для ", item_name, " из структуры")
					return false
				
				if player_inventory.add_item(returned_item):
					progress[item_name] -= 1
					anything_returned = true
					print(root.log_string, "   → возвращено 1 × ", item_name, " из структуры (осталось: ", progress[item_name], ")")
					if progress[item_name] <= 0:
						progress.erase(item_name)
					break
				else:
					print(root.log_string, "   → add_item вернул false")
					return false
	
	if not anything_returned:
		return false
	
	# Обновляем health структуры пропорционально оставшимся ресурсам
	var total_needed: int = 0
	var remaining: int = 0
	for req in requirements:
		total_needed += req.quantity
	for qty in progress.values():
		remaining += qty
	
	var health_ratio = float(remaining) / total_needed if total_needed > 0 else 0.0
	structure_data["health"] = max(1.0, structure.max_health * health_ratio)
	
	# Если всё вернули — полностью удаляем структуру
	if progress.is_empty():
		remove_structure(anchor)
		print(root.log_string, "   → структура полностью разобрана и удалена")
	else:
		print(root.log_string, "   → промежуточная разборка структуры")
	
	late_update_lighting(5)
	return true





#endregion





func get_tile_resource_at(cell: Vector2i, is_background: bool = false) -> TileResource:
	if is_background:
		var name = background_tile_block_names.get(cell)
		return Global.get_tile_resource(name) if name else null
	else:
		var name = tile_block_names.get(cell)
		return Global.get_tile_resource(name) if name else null




# ====================== HOVER INFO (TOOLTIP) ======================


func get_tile_info_at_world_pos(world_pos: Vector2) -> Dictionary:
	await ensure_ready()
	if not tile_map or not is_instance_valid(tile_map):
		return {}
	
	var local_pos = to_local(world_pos)
	local_pos -= tile_map.position
	local_pos /= tile_map.scale
	var cell = tile_map.local_to_map(local_pos)
	
	return get_tile_info_at_cell(cell)


## Публичный метод для внешних систем (например, grappling hook)
## Возвращает true, если в данной мировой позиции (или в радиусе вокруг неё) есть тайл с активной коллизией.
func has_constructible_content(cell: Vector2i) -> bool:
	# Проверяет, есть ли в этой клетке что-то, требующее строительства.
	# Структуры и тайлы (в т.ч. фон) проверяются независимо.

	# 1. Проверяем структуру
	var structure_data = _get_structure_at_cell(cell)
	if structure_data:
		var phase = structure_data.get("phase", StructureResource.Phase.COMPLETED)
		if phase != StructureResource.Phase.COMPLETED:
			return true
		# Если структура уже готова — продолжаем проверять тайлы под ней

	# 2. Проверяем тайлы (фон или передний план)
	var is_fg = tile_map.get_cell_source_id(cell) != -1
	var is_bg = not is_fg and background_tile_map.get_cell_source_id(cell) != -1
	if not (is_fg or is_bg):
		return false

	var target_phase = tile_phase if is_fg else background_tile_phase
	var phase = target_phase.get(cell, TileResource.Phase.COMPLETED)
	return phase != TileResource.Phase.COMPLETED


func has_deconstructible_content(cell: Vector2i) -> bool:
	# Проверяет, есть ли в этой клетке готовый НЕ-природный тайл (foreground или background).
	# Структуры (placed_structures) пока не поддерживаются разборкой — deconstruct_tile их игнорирует.
	
	var structure_data = _get_structure_at_cell(cell)
	if structure_data:
		return true
	
	var block_name = tile_block_names.get(cell)
	if block_name:
		var tr: TileResource = Global.get_tile_resource(block_name)
		if tr and not tr.is_natural:
			return true
	
	block_name = background_tile_block_names.get(cell)
	if block_name:
		var tr: TileResource = Global.get_tile_resource(block_name)
		if tr and not tr.is_natural:
			return true
	
	return false


func has_collision_at_world_position(world_pos: Vector2, check_radius: float = 0.0) -> bool:
	var local_pos = to_local(world_pos)
	
	var cells_to_check: Array[Vector2i] = []
	
	# Основная клетка
	var main_cell = tile_map.local_to_map(local_pos)
	cells_to_check.append(main_cell)
	
	# Если нужен радиус — добавляем соседние клетки
	if check_radius > 0.0:
		var tile_size = Global.tile_size
		var cell_steps = int(ceil(check_radius / float(tile_size)))
		
		for x in range(-cell_steps, cell_steps + 1):
			for y in range(-cell_steps, cell_steps + 1):
				if x == 0 and y == 0:
					continue
				var cell = main_cell + Vector2i(x, y)
				if not cells_to_check.has(cell):
					cells_to_check.append(cell)
	
	# Проверяем foreground
	for cell in cells_to_check:
		if tile_map.get_cell_source_id(cell) != -1:
			var tr = get_tile_resource_at(cell, false)
			if tr:
				var phase = tile_phase.get(cell, TileResource.Phase.COMPLETED)
				if tr.get_phase_visual(phase).get("has_collision", true):
					return true
	
	# Проверяем background
	for cell in cells_to_check:
		if background_tile_map.get_cell_source_id(cell) != -1:
			var tr = get_tile_resource_at(cell, true)
			if tr:
				var phase = background_tile_phase.get(cell, TileResource.Phase.COMPLETED)
				if tr.get_phase_visual(phase).get("has_collision", true):
					return true
	
	# Проверяем структуры (многоблочные объекты с собственной коллизией)
	for cell in cells_to_check:
		var sdata = _get_structure_at_cell(cell)
		if sdata:
			var sres: StructureResource = sdata.get("resource")
			if sres:
				var sphase = sdata.get("phase", StructureResource.Phase.COMPLETED)
				var svis = sres.get_phase_visual(sphase)
				if svis.get("has_collision", false):
					return true
	
	return false


func get_tile_info_at_cell(cell: Vector2i) -> Dictionary:
	# === ПРИОРИТЕТ: СТРУКТУРА > ТАЙЛ ===
	# Проверяем сначала структуры (многоблочные объекты)
	var structure_data = _get_structure_at_cell(cell)
	if structure_data:
		var sres: StructureResource = structure_data.get("resource")
		if sres:
			var sphase = structure_data.get("phase", StructureResource.Phase.COMPLETED)
			var svis = sres.get_phase_visual(sphase)
			
			var info: Dictionary = {
				"cell": cell,
				"block_name": sres.structure_name,
				"display_name": sres.display_name,
				"description": sres.description,
				"health": structure_data.get("health", sres.max_health),
				"max_health": sres.max_health,
				"phase": sphase,
				"is_background": false,
				"is_natural": false,
				"is_structure": true,
				"structure_name": sres.structure_name,
				"requirements": [],
				"construction_progress": 0.0
			}
			
			# Строительные требования структуры
			var construction = structure_data.get("construction", {})
			for req in sres.build_requirements:
				var item_name = req.item_name
				var needed = req.quantity
				var invested = construction.get(item_name, 0)
				info["requirements"].append({
					"item_name": item_name,
					"needed": needed,
					"invested": invested
				})
			
			if sres.build_requirements.size() > 0:
				var total_needed = 0
				var total_invested = 0
				for r in info["requirements"]:
					total_needed += r.needed
					total_invested += r.invested
				if total_needed > 0:
					info["construction_progress"] = float(total_invested) / total_needed
			
			return info
	
	# Защита от "призрачных" тайлов (если нет структуры)
	if tile_map.get_cell_source_id(cell) == -1 and background_tile_map.get_cell_source_id(cell) == -1:
		return {}
	
	# Приоритет: foreground → background
	var info: Dictionary = {
		"cell": cell,
		"block_name": "",
		"display_name": "",
		"description": "",
		"health": 0.0,
		"max_health": 100.0,
		"phase": TileResource.Phase.COMPLETED,
		"is_background": false,
		"is_natural": true,
		"is_structure": false,
		"requirements": [],      
		"construction_progress": 0.0
	}
	
	# 1. Foreground
	var block_name = tile_block_names.get(cell)
	var target_health = tile_health
	var target_phase = tile_phase
	var target_construction = tile_construction
	var is_bg = false
	
	if not block_name:
		# 2. Background
		block_name = background_tile_block_names.get(cell)
		if block_name:
			target_health = background_tile_health
			target_phase = background_tile_phase
			target_construction = background_tile_construction
			is_bg = true
		else:
			return {}
	
	var tr: TileResource = Global.get_tile_resource(block_name)
	if not tr:
		return info
	
	info["block_name"] = block_name
	info["display_name"] = tr.display_name if tr.display_name else block_name
	info["description"] = tr.description if "description" in tr else ""
	info["health"] = target_health.get(cell, tr.max_health)
	info["max_health"] = tr.max_health
	info["phase"] = target_phase.get(cell, TileResource.Phase.COMPLETED)
	info["is_background"] = is_bg
	info["is_natural"] = tr.is_natural if "is_natural" in tr else true
	
	# === РЕСУРСЫ ДЛЯ ВСЕХ НЕ-ПРИРОДНЫХ БЛОКОВ (включая blueprint и completed) ===
	if not info["is_natural"]:
		var construction_dict = target_construction.get(cell, {})
		var reqs = tr.build_requirements if "build_requirements" in tr else []
		
		for req in reqs:
			var item_name = req.item_name
			var needed = req.quantity
			var invested = construction_dict.get(item_name, 0)
			info["requirements"].append({
				"item_name": item_name,
				"needed": needed,
				"invested": invested
			})
		
		if reqs.size() > 0:
			var total_needed = 0
			var total_invested = 0
			for r in info["requirements"]:
				total_needed += r.needed
				total_invested += r.invested
			if total_needed > 0:
				info["construction_progress"] = float(total_invested) / total_needed
	
	return info


# ====================== ПОДДЕРЖКА МНОГОБЛОЧНЫХ СТРУКТУР ======================
# Структуры (solar_panel и др.) размещаются на слое основных блоков (foreground координаты),
# но имеют собственную визуализацию и коллизию, не участвующую в чанковой системе тайлов.
# Это позволяет им иметь произвольную форму и механики без ломки существующего tile collision.

# Проверяет занятость на "основном" слое (foreground тайлы + структуры).
# Фоновый слой считается отдельным и не блокирует размещение на основном слое.
func _is_main_layer_occupied(cell: Vector2i) -> bool:
	if tile_map.get_cell_source_id(cell) != -1:
		return true
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		var occupied: Array = data.get("occupied", [])
		if cell in occupied:
			return true
	return false

# Оставляем старое имя для совместимости со структурами и другими местами
func _is_cell_occupied(cell: Vector2i) -> bool:
	return _is_main_layer_occupied(cell) or background_tile_map.get_cell_source_id(cell) != -1


# Возвращает данные структуры, которая занимает клетку (или null)
func _get_structure_at_cell(cell: Vector2i):
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		var occupied: Array = data.get("occupied", [])
		if cell in occupied:
			return data
	return null


# Проверка подключения для структур (примыкает к любому тайлу или другой структуре)
func _is_valid_connected_for_structure(anchor: Vector2i, occupied: Array[Vector2i]) -> bool:
	# Если тело пустое — можно ставить первую структуру
	if tile_map.get_used_cells().is_empty() and background_tile_map.get_used_cells().is_empty() and placed_structures.is_empty():
		return true
	
	# Проверяем соседей каждой занятой клетки
	for cell in occupied:
		for offset in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var n = cell + offset
			if _is_cell_occupied(n):  # уже учитывает и тайлы и структуры
				return true
	return false


# Создаёт визуал структуры.
# КРИТИЧНО: anchor-ячейка — это точка, относительно которой структура поворачивается и центрируется на сетке.
func _create_structure_visual(anchor: Vector2i, structure: StructureResource, phase: int, orientation: int = 0) -> Node2D:
	var container = Node2D.new()
	container.name = "Structure_" + structure.structure_name + "_" + str(anchor)
	container.z_index = 30 + structure.get_phase_visual(phase).get("z_index_offset", 10)
	
	var vis = structure.get_phase_visual(phase)
	
	var sprite = Sprite2D.new()
	var custom_tex = vis.get("texture")
	if custom_tex:
		sprite.texture = custom_tex
	else:
		sprite.texture = preload("res://Textures/building_icons/default_blueprint.png")
	sprite.modulate = vis.get("modulate", Color.WHITE)
	sprite.centered = true
	
	# Получаем повёрнутые относительные смещения клеток (относительно (0,0))
	var rotated_rel: Array[Vector2i] = []
	for rel in structure.occupied_cells:
		rotated_rel.append(structure._rotate_vec2i(rel, orientation))
	
	# Bounding box в повёрнутых координатах
	var min_x = 0
	var min_y = 0
	var max_x = 0
	var max_y = 0
	for c in rotated_rel:
		min_x = min(min_x, c.x)
		min_y = min(min_y, c.y)
		max_x = max(max_x, c.x)
		max_y = max(max_y, c.y)
	
	var rot_cells_w = max_x - min_x + 1
	var rot_cells_h = max_y - min_y + 1
	
	var rot_w = rot_cells_w * Global.tile_size
	var rot_h = rot_cells_h * Global.tile_size
	
	var tex_to_use = custom_tex if custom_tex else preload("res://Textures/building_icons/default_blueprint.png")
	var tex_size = tex_to_use.get_size() if tex_to_use else Vector2(64, 64)
	
	# Для вертикальных ориентаций (90/270) меняем местами ширину и высоту масштабирования
	if orientation % 2 == 1:
		sprite.scale = Vector2(rot_h / tex_size.x, rot_w / tex_size.y)
	else:
		sprite.scale = Vector2(rot_w / tex_size.x, rot_h / tex_size.y)
	
	# Контейнер ставим в центр якорной клетки — rotation происходит вокруг неё.
	var tile_center: Vector2 = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
	container.position = tile_center
	
	# sprite.position — смещение от центра якоря до центра структуры (в model space).
	# Сам поворот визуала (и коллизии) — через container.rotation.
	sprite.position = structure.get_visual_sprite_local_position(orientation)
	
	container.add_child(sprite)
	container.rotation = orientation * PI / 2.0
	
	# === визуал двигателя (сопло + огонь) ===
	if phase == StructureResource.Phase.COMPLETED and structure.custom_data.get("is_engine", false):
		var nozzle = Sprite2D.new()
		nozzle.name = "Nozzle"
		nozzle.texture = engine_nozzle_texture
		nozzle.centered = true
		nozzle.z_index = -1                    # поверх тела двигателя
		# Позиция в локальных координатах sprite (уже с учётом его scale)
		nozzle.position = Vector2(0,0)      # подбери под свою модель
		sprite.add_child(nozzle)
		if placed_structures.has(anchor):
			placed_structures[anchor]["nozzle"] = nozzle
		
		var fire = Sprite2D.new()
		fire.name = "Fire"
		fire.texture = engine_fire_texture
		fire.centered = false
		fire.z_index = -1
		fire.position = Vector2(48,-32)
		nozzle.add_child(fire)
		if placed_structures.has(anchor):
			placed_structures[anchor]["fire"] = fire
	
	add_child(container)
	return container


# Создаёт отдельную коллизию структуры (прямоугольник), НЕ добавляет в collision_shapes тайлов
func _create_structure_collision(anchor: Vector2i, structure: StructureResource, phase: int, orientation: int = 0) -> CollisionShape2D:
	var vis = structure.get_phase_visual(phase)
	if not vis.get("has_collision", false):
		return null
	
	# === СТРУКТУРНАЯ КОЛЛИЗИЯ — ПРЯМОЙ СИБЛИНГ ОСНОВНЫХ КОЛЛИЗИЙ ТЕЛА ===
	# Добавляется как прямой ребёнок TiledBody (как и все остальные CollisionShape2D основного слоя).
	# Это гарантирует, что физика коллизии полностью участвует в RigidBody2D,
	# персонаж и другие объекты корректно с ней взаимодействуют,
	# и трансформ коллизии правильно учитывается при повороте/движении всего тела.
	#
	# В placed_structures хранится только ссылка ("collision_shape"), чтобы при удалении
	# структуры можно было безопасно queue_free именно эту коллизию.
	
	# Размер коллизии берём в model space (как у спрайта при orientation=0).
	# Коллизия просто копирует поворот структуры через cs.rotation = angle.
	# Без дополнительных манипуляций с углом для размера прямоугольника
	# (повёрнутые occupied_cells для размера убраны — это была причина "всегда горизонтальной").
	var bounds: Rect2i = structure.get_bounding_rect(Vector2i.ZERO)
	var model_size: Vector2 = Vector2(bounds.size) * Global.tile_size
	
	var shape = RectangleShape2D.new()
	shape.size = model_size
	
	var cs = CollisionShape2D.new()
	cs.shape = shape
	cs.debug_color = Color(0.2, 0.8, 1.0, 0.4)
	
	# Позиция и поворот рассчитываются явно:
	# центр якорной клетки + повёрнутый вектор до центра структуры.
	var tile_center: Vector2 = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
	var base_offset: Vector2 = structure.get_visual_sprite_local_position(0)
	var angle: float = orientation * PI / 2.0
	
	cs.position = tile_center + base_offset.rotated(angle)
	cs.rotation = angle
	cs.disabled = not collisions_enabled
	
	add_child(cs)
	
	return cs


# Основной метод размещения чертежа структуры (вызывается из BuildingPlacer)
# orientation: 0-3 (0 = 0°, 1 = 90° CW и т.д.)
func place_structure_blueprint(anchor: Vector2i, structure: StructureResource, orientation: int = 0) -> bool:
	await ensure_ready()
	
	#print(root.log_string, "=== TiledBody.place_structure_blueprint START ===", structure.structure_name, " anchor=", anchor, " orientation=", orientation)
	
	var occupied = []
	if structure.is_rotatable:
		occupied = structure.get_occupied_cells_rotated(anchor, orientation)
	else:
		occupied = structure.get_occupied_cells(anchor)
	
	# Проверка занятости — структуры живут на основном слое (не конфликтуют с чисто фоновыми стенами)
	for cell in occupied:
		if _is_main_layer_occupied(cell):
			print(root.log_string, "place_structure: клетка ", cell, " уже занята на основном слое!")
			return false
	
	if not _is_valid_connected_for_structure(anchor, occupied):
		print(root.log_string, "place_structure: структура не примыкает к существующей постройке!")
		return false
	
	var phase = StructureResource.Phase.BLUEPRINT
	var vis_data = structure.get_phase_visual(phase)
	
	# Сохраняем данные
	placed_structures[anchor] = {
		"anchor": anchor,
		"resource": structure,
		"phase": phase,
		"occupied": occupied,
		"orientation": orientation,   # 0-3 — критично для двигателей и кресла
		"health": 1.0,
		"visual": null,
		"collision_shape": null,
		"construction": {}  # для будущего вложения ресурсов
	}
	
	# Создаём визуал (отдельный от tile_map)
	var visual = _create_structure_visual(anchor, structure, phase, orientation)
	placed_structures[anchor]["visual"] = visual
	
	# Коллизия создаётся как прямой ребёнок тела (сиблинг остальных коллизий).
	# Ссылка сохраняется только для очистки при уничтожении структуры.
	var col = _create_structure_collision(anchor, structure, phase, orientation)
	if col:
		placed_structures[anchor]["collision_shape"] = col
	
	late_update_lighting(10)
	
	# Пересчитываем массу и центр масс с учётом новой структуры
	calculate_mass()
	
	# Уведомляем ThrustManager — список двигателей мог измениться
	if thrust_manager and thrust_manager.has_method("rebuild_engines"):
		thrust_manager.rebuild_engines()
	
	#print(root.log_string, "TiledBody: размещена СТРУКТУРА ", structure.display_name, " anchor=", anchor, " cells=", occupied.size())
	return true


# ====================== PILOT SEAT HELPERS (Phase 1) ======================
func get_pilot_seat_world_pos(anchor: Vector2i) -> Vector2:
	var data = placed_structures.get(anchor)
	if not data:
		return Vector2.ZERO
	var res: StructureResource = data.get("resource")
	if not res or not res.custom_data.get("is_pilot_seat", false):
		return Vector2.ZERO
	
	var orientation = data.get("orientation", 0)
	var seat_offset = res.custom_data.get("seat_offset", Vector2.ZERO)
	
	# Используем правильный расчёт: центр якорной клетки + повёрнутое смещение
	var tile_center = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
	var rotated_offset = res.get_rotated_local_offset(seat_offset, orientation) if res.has_method("get_rotated_local_offset") else seat_offset
	
	return to_global(tile_center + rotated_offset)


# ====================== PILOT SEAT MOUNT/UNMOUNT ======================
func mount_player_to_seat(player: Node, anchor: Vector2i) -> bool:
	var data = placed_structures.get(anchor)
	if not data:
		return false
	var res: StructureResource = data.get("resource")
	if not res or not res.custom_data.get("is_pilot_seat", false):
		return false
	if data.get("phase", 0) != StructureResource.Phase.COMPLETED:
		return false
	
	var seat_offset = res.custom_data.get("seat_offset", Vector2.ZERO)
	var orientation = data.get("orientation", 0)
	
	var tile_center = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
	var rotated_offset = res.get_rotated_local_offset(seat_offset, orientation) if res.has_method("get_rotated_local_offset") else seat_offset
	
	var seat_local = tile_center + rotated_offset
	var seat_local_rotation = orientation * PI / 2.0   # локальный поворот самого кресла относительно тела
	
	# Сообщаем игроку, что он теперь пилотирует (передаём и позицию, и локальный угол кресла)
	if player.has_method("mount_to_seat"):
		player.mount_to_seat(self, anchor, seat_local, seat_local_rotation)

	# Запоминаем на теле, какое кресло пилотируется (нужно менеджеру для "направления кресла")
	current_pilot_seat_anchor = anchor
	current_pilot_player = player
	
	force_collisions_enabled = true
	toggle_collisions(true)

	return true
	
	return false


func unmount_player(player: Node, anchor: Vector2i = Vector2i.ZERO) -> bool:
	if not player.has_method("unmount_from_seat"):
		return false
	
	# Пытаемся получить exit_offset из структуры, если anchor известен
	var exit_offset = Vector2(0, -48)
	if anchor != Vector2i.ZERO:
		var data = placed_structures.get(anchor)
		if data:
			var res: StructureResource = data.get("resource")
			if res:
				var raw_exit = res.custom_data.get("exit_offset", Vector2(0, -48))
				var orientation = data.get("orientation", 0)
				exit_offset = res.get_rotated_local_offset(raw_exit, orientation) if res.has_method("get_rotated_local_offset") else raw_exit
	
	player.unmount_from_seat(exit_offset)

	# Очистка состояния пилота
	if current_pilot_seat_anchor == anchor or current_pilot_player == player:
		current_pilot_seat_anchor = Vector2i.ZERO
		current_pilot_player = null
		force_collisions_enabled = false

	return true


# ====================== PILOT INPUT (вызывается из player.gd пока игрок сидит) ======================
func receive_pilot_input(local_thrust: Vector2, yaw_input: float, damper: bool, delta: float):
	"""Получает ввод от пилота (относительно кресла). Передаёт в ThrustManager."""
	if not thrust_manager or engines_are_empty_for_thrust():
		# if debug_thrust_log:
		# 	print("TiledBody.receive_pilot_input: skipped (no thrust_manager or no engines). local_thrust=", local_thrust)
		return
	# Text log for pilot input forwarding is commented out to clean console output.
	# if (debug_thrust_log or (thrust_manager and thrust_manager.has_method("_log_enabled") and thrust_manager._log_enabled())) and (local_thrust.length_squared() > 0.0001 or abs(yaw_input) > 0.01):
	# 	print("TiledBody.receive_pilot_input: forwarding to thrust_manager. local_thrust=", local_thrust, " yaw=", yaw_input)

	var chair_forward = Vector2(0, -1)
	if current_pilot_seat_anchor != Vector2i.ZERO and placed_structures.has(current_pilot_seat_anchor):
		var data = placed_structures[current_pilot_seat_anchor]
		var res: StructureResource = data.get("resource")
		var ori = data.get("orientation", 0)
		if res:
			# Используем ТОЧНО тот же поворот, что и для позиции/occupied двигателя (get_rotated_local_offset).
			# Это гарантирует правильное позиционирование "forward" кресла относительно его ori,
			# consistent с тем, как вычисляется thrust vector в двигателе.
			chair_forward = res.get_rotated_local_offset(Vector2(0, -1), ori) if res.has_method("get_rotated_local_offset") else Vector2(0, -1)
			# Quick fix to match the +90° CCW added to engines' base_facing (so manager understands engines' corrected directions).
			# This makes "W" (forward per chair "right") produce desired that aligns with west engine (0,2) etc.
			chair_forward = chair_forward.rotated( PI / 2.0 )

	if thrust_manager.has_method("process_pilot_input"):
		thrust_manager.process_pilot_input(local_thrust, yaw_input, damper, chair_forward, delta)


func engines_are_empty_for_thrust() -> bool:
	if thrust_manager and "engines" in thrust_manager:
		return thrust_manager.engines.is_empty()
	return true


# Удаление структуры (для будущего grinder/deconstruct)
func remove_structure(anchor: Vector2i):
	if not placed_structures.has(anchor):
		return
	
	var data = placed_structures[anchor]
	var was_pilot_seat = false
	var res = data.get("resource")
	if res and res.custom_data.get("is_pilot_seat", false):
		was_pilot_seat = true
	
	if data.get("visual") and is_instance_valid(data["visual"]):
		data["visual"].queue_free()
	if data.get("collision_shape") and is_instance_valid(data["collision_shape"]):
		data["collision_shape"].queue_free()
	
	# удаляем визуал двигателя
	if data.get("nozzle") and is_instance_valid(data["nozzle"]):
		data["nozzle"].queue_free()
	if data.get("fire") and is_instance_valid(data["fire"]):
		data["fire"].queue_free()
	
	placed_structures.erase(anchor)
	
	# Если удалили кресло пилота — принудительно высаживаем игрока, если он в нём сидел
	if was_pilot_seat:
		# Ищем игрока среди детей (или через Global)
		for child in get_children():
			if child.has_method("unmount_from_seat") and child.get("is_piloting"):
				# Простая проверка, что игрок сидел именно в этом якоре
				if child.get("piloted_seat_anchor") == anchor:
					child.unmount_from_seat()

	# Очищаем состояние пилотирования на теле
	if current_pilot_seat_anchor == anchor:
		current_pilot_seat_anchor = Vector2i.ZERO
		current_pilot_player = null
	
	# Пересчитываем массу и центр масс
	calculate_mass()
	
	if thrust_manager and thrust_manager.has_method("rebuild_engines"):
		thrust_manager.rebuild_engines()
	
	print(root.log_string, "TiledBody: структура удалена с anchor=", anchor)


func update_thrust_debug_overlay():
	"""Manage dedicated high-z child for thrust debug (red vectors + coms + cyan ideal line + yellow net + gray cross + green ROT + purple rot-net + max% labels).
	- Child uses proper script (ThrustDebugOverlay.gd) for reliable _draw.
	- High z only on the child (never on body) so structures stay below shadow shader as before.
	- Vectors now render above all body textures/children.
	Called every physics frame + explicitly after thrust allocation (includes rotation prep: linear exclude, near-zero, max_p limits by qty/dist)."""
	if debug_draw_thrust_vectors:
		# Make sure body z is normal (previous experiments may have left it high, breaking structure-shadow order)
		if z_index >= 4096:
			z_index = 0
		var ov = get_node_or_null("ThrustDebugOverlay")
		if not ov or not is_instance_valid(ov):
			ov = Node2D.new()
			ov.name = "ThrustDebugOverlay"
			ov.z_index = 4096
			add_child(ov)
			ov.set_script(preload("res://ThrustDebugOverlay.gd"))
		ov.queue_redraw()
	else:
		var ov = get_node_or_null("ThrustDebugOverlay")
		if ov and is_instance_valid(ov):
			ov.queue_free()
		# Safety: if a previous run left the body itself at high z (affecting structure <-> shadow order), reset it.
		if z_index >= 4096:
			z_index = 0




func _update_engine_visuals(delta: float) -> void:
	if not thrust_manager or thrust_manager.engines.is_empty():
		return
	
	for anchor in placed_structures.keys():
		var data = placed_structures[anchor]
		if data.get("phase") != StructureResource.Phase.COMPLETED:
			continue
		
		var res: StructureResource = data.get("resource")
		if not res or not res.custom_data.get("is_engine", false):
			continue
		
		var nozzle: Sprite2D = data.get("nozzle")
		var fire: Sprite2D   = data.get("fire")
		if not nozzle:
			continue
		
		# Находим ThrustEngine
		var engine: ThrustEngine = null
		for e in thrust_manager.engines:
			if e.anchor == anchor:
				engine = e
				break
		if not engine:
			continue
		
		var gimbal: float = engine.current_gimbal
		var power: float  = engine.current_power
		
		# === NOZZLE: плавный доворот ===
		var target_rot = gimbal
		nozzle.rotation = lerp_angle(nozzle.rotation, target_rot, delta * 4.0)
		
		# === FIRE ===
		if fire:
			fire.visible = true
			# thrust_dir в локальных координатах nozzle (уже повёрнут)
			var thrust_offset = Vector2(48, -32)    # направление "вниз" от сопла (подбери под арт)
			
			# Смещение на полблока + лёгкий jitter
			var jitter = Vector2(randf_range(-2.8, 2.8), randf_range(-2.8, 2.8))
			fire.position = fire.position.lerp(thrust_offset + jitter, delta * 14.0)
			
			# Масштабирование ширины (и длины) теперь происходит от точки выхода
			var target_w = 0.05 + power
			fire.scale.x = lerp(fire.scale.x, target_w, delta * 10.0)
			
			# Лёгкое "дёрганье" (только позиция + альфа, rotation убираем)
			var target_alpha = clamp(power, 0.0, 1.0)
			fire.modulate.a = lerp(fire.modulate.a, (target_alpha * 0.75) + randf_range(-0.25, 0.25), delta * 12.0)
			fire.visible = fire.modulate.a > 0.01
		
		if power > 0.25 and nozzle:
			# Вылетаем с вероятностью ~1 раз в 3–4 кадра при полной тяге
			if randf() < power * 0.02: # чем меньше значение тем реже спавн
				_spawn_jet_particle(nozzle, power)
		
		if nozzle:
			for child in nozzle.get_children():
				if child.has_meta("velocity"):
					var vel = child.get_meta("velocity")
					child.global_position += vel * delta
					child.modulate.a = lerp(child.modulate.a, 0.0, delta * child.get_meta("fade_speed"))
					
					if child.modulate.a < 0.01:
						child.queue_free()





func _spawn_jet_particle(nozzle: Sprite2D, power: float) -> void:
	# Создаём маленькую частицу (можно заменить на свою текстуру)
	var p = Sprite2D.new()
	p.texture = engine_particle_texture
	p.centered = true
	p.z_index = -2
	
	# Случайный размер 0.1 – 0.4
	var size = randf_range(0.05, 0.2)
	p.scale = Vector2(size, size)
	
	# Стартовая позиция — чуть впереди сопла
	p.position = Vector2( 64, randf_range(-16, 16) )
	nozzle.add_child(p)
	
	
	var world_dir = nozzle.global_transform.basis_xform(Vector2.RIGHT)
	var speed = 2000 + randf_range(-250, 250)
	var world_velocity = world_dir * speed * (0.75 + power * 0.5)
	
	# Сохраняем данные для движения
	p.set_meta("velocity", world_velocity)
	p.set_meta("life", randf_range(0.18, 0.32))
	p.set_meta("fade_speed", randf_range(2.5, 4.0))
	
	# Удаляем через короткое время
	get_tree().create_timer(p.get_meta("life")).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free()
	)






func _draw():
	# Thrust debug drawing moved to dedicated high-z child "ThrustDebugOverlay" (see update_thrust_debug_overlay + ThrustDebugOverlay.gd).
	# This keeps body z_index untouched (fixes structures appearing above shadow shader) and ensures vectors are drawn
	# above all body children/textures via the child's own z_index + its script _draw.
	if debug_draw_thrust_vectors:
		pass
	# (body has no other custom _draw content)

###____________________КОНЕЦ СКРИПТА____________________###
