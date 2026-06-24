### скрипт player.gd ###
extends RigidBody2D

var on_planet  = false
var in_warp = false
var inside_tiled_body = false

#не игровые значения - усилено для тестов
var max_acceleration = 10000.0  # Ускорение (пиксели/с²) # было 500 
var max_speed = 200000.0  # Максимальная скорость (пиксели/с) # было 10000


var friction = 1.0  # Коэффициент трения (1.0 — без трения)
var target_rotation = 0.0  # Изначальный угол (0 — вертикальное положение)
var rotation_speed = 50.0   # Скорость возвращения к изначальному углу
var target_rotation_speed: float = 1.0
var previous_position = Vector2.ZERO  # Позиция на предыдущем кадре
var is_alive = true
var current_health = 100
var max_health = 100


# === параметры кислорода (расход из рюкзака) ===
var oxygen_consumption_rate: float = 1.0      # единиц O₂ в секунду
var max_breath_hold_time: float = 60.0        # секунд задержки дыхания
var breath_hold_damage_rate: float = 2.0     # урона в секунду после исчерпания
var breath_hold_timer: float = 0.0



#Переменные для инерции инструмента
var current_tool_angle = 0.0  # Текущий угол поворота инструмента
var tool_rotation_speed = 5.0  # Максимальная скорость поворота инструмента (рад/с)
var current_tool_position = Vector2.ZERO  # Текущая позиция инструмента
var tool_position_speed = 10.0  # Скорость сглаживания позиции инструмента (пикс/с)
var tool_cooldown = 0.0  # Кулдаун для использования инструмента (сек)
var tool_cooldown_duration = 0.2  # Длительность кулдауна (сек)

@onready var inventory: Control
var is_inventory_open: bool = false
@onready var interactable_area: Area2D
@onready var interact_label: Label
var closest_interactable = null

var is_map_open : bool = false
var is_crafting_open : bool = false

@onready var tool_area: Area2D = $ToolArea
@onready var tool_collision_shape: CollisionShape2D = $ToolArea/CollisionShape2D  # Ссылка на форму коллизии
@onready var tool_sprite: Sprite2D = $ToolSprite



@onready var building_placer: Node2D = $BuildingPlacer
var hovered_tile_info: Dictionary = {}
var last_hovered_body: Node = null



@onready var root = Global.root
@onready var game_world_scene = Global.root.get_node("game_world_scene")
@onready var space_scene: Node2D = game_world_scene.get_node_or_null("SpaceScene")
@onready var chunk_manager = space_scene.get_node_or_null("ChunkManager")
var chunk_size = Global.chunk_size  # Размер чанка


signal player_spawned
signal player_died



# ==================== ПАРАМЕТРЫ БРОНИ ====================

const BASE_RAD_LIMIT = 5.0
const BASE_TEMP_MIN = -5.0
const BASE_TEMP_MAX = 35.0

var total_armor: float = 0.0          # Суммарная защита от всех частей
var is_sealed: bool = false           # Герметичность (true, если весь костюм sealed)
var is_accelerating: bool = false

var radioactivity_limit: float = 0.0
var current_radiation: float = 0.0

var safe_temp_min: float = 0.0
var safe_temp_max: float = 0.0
var env_temp: float = 0.0
var internal_temp: float = 22.0     # внутренняя температура костюма
var target_internal_temp: float = 22.0     # к чему костюм пытается стремиться

var thermal_coeff: float = 0.2      # коэффициент преобразования градусов тепла в единицы энергии
var k_passive: float = 0.1          # теплопроводность костюма
var k_active: float = 0.25
var thermal_capacity: float = 20.0
# ======================================================






# ====================== GRAPPLING HOOK (ФИЗИЧЕСКАЯ ЦЕПЬ) ======================

const DEBUG_GRAPPLE_DETAILED: bool = true

var hook_body: RigidBody2D = null
var grapple_anchor_body = null
var chain_segments: Array[RigidBody2D] = []

var grappling_hook_active: bool = false
var grapple_state: String = "idle"

var rope_visual: Line2D = null
var rope_length_target: float = 0.0
var retract_cooldown: float = 0.0

const MAX_GRAPPLE_RANGE: float = 750.0
const GRAPPLE_SPEED: float = 120.0
const SEGMENT_LENGTH: float = 16.0
const MIN_SEGMENT_DIST: float = 4.0
const MAX_SEGMENT_DIST: float = 22.0
const RETRACT_INTERVAL: float = 0.1

# ==================== СТРОГИЕ ОГРАНИЧЕНИЯ + ЗАЩИТА ОТ NAN/INF ====================
const HARD_MAX_DIST: float = 36.0
const MAX_SEGMENT_SPEED: float = 1450.0
const POSITION_CORRECTION_FACTOR: float = 3.0
const MAX_IMPULSE_TRANSFER_RATIO: float = 0.5
const ROPE_STIFFNESS: float = 320.0
const ROPE_STIFFNESS_PROGRESSIVE: float = 1000.0
const REPULSION_STIFFNESS: float = 100.0
const ROPE_DAMPING: float = 32.0
const MAX_IMPULSE: float = 3000
const CONSTRAINT_ITERATIONS: int = 14

var debug_grapple: bool = true
var grapple_input_timer: float = 0.0
const DOUBLE_TAP_WINDOW: float = 0.28

@onready var rope_container: Node = space_scene if is_instance_valid(space_scene) else get_tree().current_scene




func _ready():
	
	
	inventory = $Inventory
	inventory.name = "Inventory"
	interactable_area = $InteractableArea
	interact_label = $InteractLabel
	interact_label.visible = false
	
	linear_velocity = Vector2.ZERO
	gravity_scale = 0 # Отключаем гравитацию
	angular_damp = 1.0  # гашение поворота
	set_sleeping(false) # Убедись, что физика активна
	current_health = max_health
	add_to_group("players")
	emit_signal("player_spawned")
	
	z_index = 30
	mass = 100  # 100кг
	#print("Родитель персонажа:", get_parent().name)
	#tool_area.monitoring = true  # Включаем обнаружение пересечений
	#tool_area.monitorable = false  # Отключаем физическое взаимодействие с другими Area2D
	tool_area.collision_mask = 3  # Включаем обнаружение layer 1 (bodies) и layer 2 (detection areas для фона)
	tool_sprite.visible = false  # Изначально скрыт
	current_tool_angle = 0.0  # Инициализируем угол инструмента
	current_tool_position = Vector2.ZERO  # Инициализируем позицию инструмента
	
	
	total_armor = 0.0
	is_sealed = false
	radioactivity_limit = BASE_RAD_LIMIT
	safe_temp_min = BASE_TEMP_MIN
	safe_temp_max = BASE_TEMP_MAX
	
	internal_temp = 22.0
	target_internal_temp = 22.0
	
	
	call_deferred("spawn_test_tool")  # Спавним тестовый инструмент рядом с игроком для подбора
	call_deferred("spawn_test_welder")
	call_deferred("spawn_test_grinder")
	call_deferred("spawn_test_weapon")
	call_deferred("spawn_armor")
	call_deferred("spawn_test_oxygen_cylinder")
	call_deferred("spawn_test_battery")
	call_deferred("spawn_test_construction_resources")
	
# Создаём визуал верёвки
	rope_visual = Line2D.new()
	rope_visual.name = "RopeVisual"
	rope_visual.width = 5.0
	rope_visual.default_color = Color(0.65, 0.45, 0.25, 0.95)
	rope_visual.z_index = 25
	add_child(rope_visual)
	add_to_group("grapple_hook")







func _physics_process(delta):
	
	if inventory:
		inventory.auto_refill_oxygen(delta)
		inventory.auto_refill_energy(delta)
	
	
	
	### Плавно возвращаем угол к target_rotation
	var angle_diff = wrapf(target_rotation - rotation, -PI, PI)
	apply_torque_impulse(angle_diff * 100000 * delta)  # странный коэффициент, но именно так работает с игроком. с мобами по-другому
	
	### проверяем гаситель инерции
	if Input.is_action_pressed("ui_damper_on"):
		friction = 0.9
	else:
		friction = 0.995
		
	#Обработка поворота желаемого угла на Q и E
	if Input.is_action_pressed("rotate_left"):  # Q
		target_rotation -= target_rotation_speed * delta
	if Input.is_action_pressed("rotate_right"):  # E
		target_rotation += target_rotation_speed * delta
		
	### Определяем направление движения
	var direction = Vector2.ZERO # Вектор направления на основе ввода
	if Input.is_action_pressed("move_up"):
		direction.y -= 1  # Вверх
	if Input.is_action_pressed("move_down"):
		direction.y += 1  # Вниз
	if Input.is_action_pressed("move_left"):
		direction.x -= 1  # Влево
	if Input.is_action_pressed("move_right"):
		direction.x += 1  # Вправо
	
	if direction.length() > 0:
		direction = direction.normalized() # Нормализуем направление
		# Поворачиваем направление движения относительно желаемого угла (facing) игрока
		direction = direction.rotated(target_rotation)
		accelerate(direction, delta) # Увеличиваем скорость в направлении ввода
		is_accelerating = true
	else:
		linear_velocity *= friction # Применяем только трение, если нет ввода
		if linear_velocity.length() < 0.1: # Останавливаем микроскопическое движение
			linear_velocity = Vector2.ZERO
		is_accelerating = false
		#print("linear velocity: ", linear_velocity)

	# Постоянное использование инструмента при зажатии кнопки
	if Input.is_action_pressed("use_tool") and tool_cooldown <= 0.0:
		if inventory and inventory.active_quick_slot >= 0:
			var active_item = inventory.get_quick_access_item(inventory.active_quick_slot)
			if active_item and inventory:
				inventory.use_quick_access_item(inventory.active_quick_slot)  # Вызываем непрерывно
				# Устанавливаем кулдаун из предмета
				if "use_cooldown" in active_item:
					tool_cooldown = active_item.use_cooldown
				else:
					tool_cooldown = tool_cooldown_duration
			
	if tool_cooldown > 0.0:
		tool_cooldown -= delta  # Уменьшаем кулдаун
	update_tool_orientation()  # Обновляем ориентацию инструмента и луча за мышкой
	
	
	
	var overlapping = interactable_area.get_overlapping_bodies()
	closest_interactable = null
	var min_dist = INF
	
	for body in overlapping:
		# <<< полностью игнорируем свои grapple-части >>>
		if body.is_in_group("grapple_hook") or body == self:
			continue
			
		if body.is_in_group("interactable"):
			var dist = global_position.distance_to(body.global_position)
			if dist < min_dist:
				min_dist = dist
				closest_interactable = body
	
	if closest_interactable:
		# Показываем подсказку
		interact_label.visible = true
		interact_label.text = "Press F to loot"
		interact_label.global_position = closest_interactable.global_position + Vector2(-32, -48)  # Над мобом
		interact_label.z_index = 10
	else:
		interact_label.visible = false
	
	# === ЧУВСТВИТЕЛЬНОСТЬ К ТЕМПЕРАТУРЕ ===
	if not on_planet:
		if space_scene and space_scene.has_method("get_current_temperature_at_position"):
			env_temp = space_scene.get_current_temperature_at_position(global_position)
		else:
			env_temp = -100.0  # fallback
	else:
		# Заглушка для планет (посадка ещё не реализована)
		# В будущем: planet.avg_temperature + широта + суточный цикл
		env_temp = 15.0 + sin(Time.get_unix_time_from_system()) * 8.0
	
	# Урон от экстремальной температуры (если броня не защищает)
	if env_temp < safe_temp_min or env_temp > safe_temp_max:
		var deviation: float = max(safe_temp_min - env_temp, env_temp - safe_temp_max)
		var damage: float = deviation * 0.1 * delta  # 0.1 ед. урона в секунду на каждый градус отклонения
		#take_damage(damage)
	
	handle_oxygen_consumption(delta)
	handle_energy_consumption(delta)
	update_hovered_tile_info()
	
	# ====================== GRAPPLING HOOK UPDATE ======================
	handle_grapple_input(delta)
	update_physical_grapple(delta)
	# ===================================================================











func _input(event):
	if event.is_action_pressed("interact"):  # "F" по умолчанию
		if closest_interactable:
			closest_interactable.interact_with_inventory(inventory)  # inventory - $Inventory игрока



func accelerate(direction, delta):
	var current_speed = linear_velocity.length()  # Вычисляем текущую скорость
	var accel_multiplier = max(0, 1 - current_speed / max_speed)  # Коэффициент уменьшения ускорения
	linear_velocity += direction * max_acceleration * accel_multiplier * friction * delta






#
#
#
#
#
func die():
	is_alive = false
	##Global.player_manager.clear_player() ОЧИСТКА ГЛОБАЛЬНОЙ ПЕРЕМЕННОЙ ИГРОКА НА БУДУЩЕЕ
	emit_signal("player_died")

func respawn():
	is_alive = true
	current_health = max_health
	emit_signal("player_spawned")
	
func take_damage(amount):
	current_health -= amount
	current_health = clamp(current_health, 0, max_health)
	if current_health == 0:
		die()








func use_tool(item: Item):
	
	
	
	if is_inventory_open:
		return
	
	
	#dct print(root.log_string, "Player.use_tool: Вызван с предметом = ", item.name if item else "null")
	
	# === строительство === ( Welder и любые будущие строительные инструменты) ===
	if item.name == "Welder":   # можно будет расширить на "Wrench", "Screwdriver" и т.д.
		if tool_cooldown > 0.0:
			return
		
		var mouse_pos = get_global_mouse_position()
		var target_body = null
		var target_cell = Vector2i.ZERO
		const MAX_BUILD_DISTANCE = 24.0
		
		## 1. Пробуем через overlapping (на случай готовых блоков)
		#var overlapping = tool_area.get_overlapping_bodies()
		#for body in overlapping:
			#if body.has_method("construct_tile"):
				#target_body = body
				#target_cell = body.world_to_tile_cell(tool_area.global_position)
				#print(root.log_string, "   → найдено через overlapping, cell = ", target_cell)
				#break
		#
		
		var min_dist = INF
		for body in get_tree().get_nodes_in_group("rigid_bodies"):
			if not body.has_method("construct_tile"):
				continue
				
			var dist = mouse_pos.distance_to(body.global_position)
			if dist < min_dist and dist < MAX_BUILD_DISTANCE:
				min_dist = dist
				target_body = body
		
		if target_body:
			target_cell = target_body.world_to_tile_cell(mouse_pos)
			#print(root.log_string, "   → вызываем construct_tile...")
			if target_body.construct_tile(target_cell, item, inventory):
				print(root.log_string, "   → строительство запущено!")
				tool_cooldown = item.use_cooldown
				return
			else:
				print(root.log_string, "   → construct_tile вернул false")
		else:
			print(root.log_string, "   → рядом нет TiledBody")
		return  # Welder больше ничего не делает
	
	# === РАЗБОРКА ===
	elif item.name == "Grinder":
		if tool_cooldown > 0.0:
			return
		
		var mouse_pos = get_global_mouse_position()
		var target_body = null
		const MAX_BUILD_DISTANCE = 24.0
		
		var min_dist = INF
		for body in get_tree().get_nodes_in_group("rigid_bodies"):
			if not body.has_method("deconstruct_tile"):
				continue
				
			var dist = mouse_pos.distance_to(body.global_position)
			if dist < min_dist and dist < MAX_BUILD_DISTANCE:
				min_dist = dist
				target_body = body
		
		if target_body:
			var target_cell = target_body.world_to_tile_cell(mouse_pos)
			if target_body.deconstruct_tile(target_cell, item, inventory):
				print(root.log_string, "   → Разборка успешна!")
				tool_cooldown = item.use_cooldown
				return
			else:
				print(root.log_string, "   → deconstruct_tile вернул false")
		else:
			print(root.log_string, "   → рядом нет TiledBody для разборки")
		return
	
	var overlapping_bodies = tool_area.get_overlapping_bodies() # Получаем overlapping bodies (для физических коллизий)
	#var overlapping_areas = tool_area.get_overlapping_areas()  # Получаем overlapping areas (для detection areas фона)
	var unique_colliders = {}
	
	var filtered_bodies = []
	for body in overlapping_bodies:
		if not body.is_in_group("grapple_hook") and body != self:
			filtered_bodies.append(body)
	overlapping_bodies = filtered_bodies
	
	for body in overlapping_bodies:  # Changed: Добавляем bodies в unique_colliders
		if body.has_method("destroy_tiles") or body.has_method("take_damage") or (body.name == "BackgroundBody" and body.get_parent() and body.get_parent().has_method("destroy_tiles")):
			unique_colliders[body] = true
	
	#for area in overlapping_areas:  # Changed: Добавляем parents areas (detection_area) в unique_colliders
		#var parent = area.get_parent()
		#if parent and (parent.has_method("destroy_tiles") or parent.has_method("take_damage")):
			#unique_colliders[parent] = true

	
	if unique_colliders.size() > 0:
		for collider in unique_colliders.keys():
			if collider == self:  # Добавлена проверка
				continue
			# определяем target_collider и target_tile_map для обработки background
			var target_collider = collider
			var target_tile_map = null
			var is_background = false
			
			if collider.has_method("destroy_tiles"):  # Проверяем, является ли collider астероидом
				target_tile_map = collider.get_node("TileMapLayer")
			elif collider.name == "BackgroundBody" and collider.get_parent() and collider.get_parent().has_method("destroy_tiles"):
				target_collider = collider.get_parent()
				target_tile_map = collider.get_node("BackgroundTileMapLayer")
				is_background = true
				
			if target_tile_map: # обобщенный блок для destroy_tiles (foreground или background)
				var capsule_shape = tool_collision_shape.shape as CapsuleShape2D
				var capsule_radius = capsule_shape.radius
				var capsule_height = capsule_shape.height
				var cells = []
				# Примерное покрытие области капсулы: проверяем точки вдоль и поперёк капсулы
				var steps = 3  # Количество точек для проверки (можно настроить)
				for i in range(-steps, steps + 1):
					for j in range(-steps, steps + 1):
						var offset = Vector2(i * capsule_radius / steps, j * (capsule_height / 2) / steps)
						var local_offset = offset.rotated(tool_area.rotation)  # Учитываем поворот
						var point = tool_collision_shape.global_position + local_offset
						var local_point = collider.to_local(point)  - target_tile_map.position
						local_point /= target_tile_map.scale
						var cell = target_tile_map.local_to_map(local_point)
						if not cells.has(cell):  # Избегаем дублирования
							cells.append(cell)
				if cells.size() > 0:
					target_collider.destroy_tiles(cells, item.damage)  # Передаём все тайлы и урон инструмента
					#print("Player: use_tool: Добываем тайлы ", cells, " с помощью инструмента ", item.name)
				#else:
					#print("Player: use_tool: Нет тайлов в зоне инструмента ", item.name)
			elif collider.has_method("take_damage"):
				var capsule_shape = tool_collision_shape.shape as CapsuleShape2D
				var capsule_radius = capsule_shape.radius
				var capsule_height = capsule_shape.height
				# Примерное покрытие области капсулы: проверяем точки вдоль и поперёк капсулы
				var steps = 1  # Количество точек для проверки (можно настроить)
				for i in range(-steps, steps + 1):
					for j in range(-steps, steps + 1):
						var offset = Vector2(i * capsule_radius / steps, j * (capsule_height / 2) / steps)
						var local_offset = offset.rotated(tool_area.rotation)  # Учитываем поворот
						var point = tool_collision_shape.global_position + local_offset
						var local_point = collider.to_local(point)  - collider.position
						collider.take_damage(item.damage)
						#print(root.log_string, "Player: use_tool: наносим урон помощью инструмента ", item.name)
			#else:
				#print(root.log_string, "Player: use_tool: Объект ", collider.name, " не поддерживает destroy_tiles")
	
	#else:
		#print("Player: use_tool: Нет объектов в зоне действия инструмента")







func use_weapon(ammo_item: Item): # создание item_scene с типом AMMO
	if is_inventory_open:
		return
	var mouse_pos = get_global_mouse_position()
	var direction = (mouse_pos - global_position).normalized()
	var item_scene = load("res://item_scene.tscn").instantiate() # Укажите правильный путь к item_scene.tscn
	var muzzle_offset = 16.0  # Расстояние от спрайта оружия до точки спавна пули (пиксели)
	var spawn_position = tool_sprite.global_position + direction * muzzle_offset
	var current_parent_scene = get_parent()
	item_scene.configure_item_type(Item.Type.AMMO, ammo_item.name)  # Настраиваем как AMMO с именем оружия
	item_scene.global_position = spawn_position
	item_scene.linear_velocity = direction * ammo_item.ammo_start_speed + linear_velocity  # Скорость пули 2000, плюс скорость игрока
	item_scene.rotation = direction.angle()
	item_scene.ammo_activated = true
	current_parent_scene.add_child(item_scene)
	print(root.log_string, "Player: use_weapon: Выстрел из ", item_scene.name, " в направлении ", direction)






func get_backpack() -> Item:
	if not inventory or not is_instance_valid(inventory):
		return null
	var item = inventory.get_item(33)
	if item and item.current_type == Item.Type.ARMOR:
		return item
	return null

func handle_oxygen_consumption(delta: float):
	if on_planet:
		# Заглушка: планеты ещё не реализованы
		breath_hold_timer = 0.0
		return
	
	var backpack = get_backpack()
	var has_usable_oxygen = false
	
	if backpack and "current_oxygen" in backpack and backpack.current_oxygen > 0.0:
		var consumed = oxygen_consumption_rate * delta
		backpack.current_oxygen -= consumed
		if backpack.current_oxygen < 0.0:
			backpack.current_oxygen = 0.0
		has_usable_oxygen = true
	
		#print("O2 consumed this frame: ", consumed, " | total remaining: ", backpack.current_oxygen)
	
	if has_usable_oxygen:
		breath_hold_timer = 0.0
	else:
		breath_hold_timer += delta
		if breath_hold_timer > max_breath_hold_time:
			take_damage(breath_hold_damage_rate * delta)



func handle_energy_consumption(delta: float):
	var backpack = get_backpack()
	
	if not backpack or not "current_energy" in backpack or not is_sealed:
		internal_temp = lerp(internal_temp, env_temp, 0.15 * delta)
		return
	
	var consumption = 0.0
	# 1. Базовое потребление
	consumption += backpack.get("base_power_consumption")
	
	# 2. Потребление на движение (только в космосе)
	if is_accelerating and not on_planet:
		var move_factor = clamp(linear_velocity.length() / 800.0, 0.0, 3.0)
		consumption += backpack.get("base_power_consumption") * \
							backpack.get("movement_power_multiplier") * move_factor
	
	# 3. Терморегуляция
	var thermal_power = calculate_thermal_power(delta)
	consumption += abs(thermal_power) * thermal_coeff
	
	backpack.current_energy -= consumption * delta
	if backpack.current_energy < 0.0:
		backpack.current_energy = 0.0
		
	update_internal_temperature(delta, thermal_power, backpack)


func calculate_thermal_power(delta: float) -> float:
	var backpack = get_backpack()
	if not backpack:
		return 0.0
	
	var safe_min = backpack.get("safe_temp_min") #точки равновесия 
	var safe_max = backpack.get("safe_temp_max")
	
	# 1. Feedforward — сколько нужно, чтобы компенсировать пассивную утечку ПРИ target
	var passive_at_target = (env_temp - target_internal_temp) * k_passive
	
	# 2. Feedback — исправляем текущее отклонение
	var error = target_internal_temp - internal_temp
	var feedback = error * k_active
	
	# 3. Суммарная требуемая мощность
	var required_power = -passive_at_target + feedback
	
	# 4. Ограничение по возможностям рюкзака
	var max_heating = (target_internal_temp - safe_min) * k_passive
	var max_cooling = (safe_max - target_internal_temp) * k_passive
	
	if required_power > 0:
		required_power = min(required_power, max_heating)
	else:
		required_power = max(required_power, -max_cooling)
	
	return required_power



func update_internal_temperature(delta: float, thermal_power: float, backpack: Item):
	if not backpack or backpack.current_energy <= 0.0:
		# Нет энергии или костюма — температура стремится к окружающей
		internal_temp = lerp(internal_temp, env_temp, k_passive * delta)
		return
	
	if  not is_sealed:
		internal_temp = lerp(internal_temp, env_temp, k_passive * 3 * delta)
		return

	var passive_flow = (env_temp - internal_temp) * k_passive   # коэффициент теплопроводности костюма
	var net_heat = passive_flow + thermal_power
	
	internal_temp += (net_heat / thermal_capacity) * delta


func spawn_test_tool():
	var item = Global.configure_item(Item.Type.TOOL, "Drill")
	item.quantity = 1
	if inventory.add_item(item):
		print(root.log_string, "Player: Тестовый инструмент 'Drill' добавлен в инвентарь")
	else:
		print(root.log_string, "Player: ОШИБКА — не удалось добавить Drill в инвентарь")




func spawn_test_welder():
	var welder = Global.configure_item(Item.Type.TOOL, "Welder")
	welder.quantity = 1
	if inventory.add_item(welder):
		print(root.log_string, "Player: Тестовый Welder добавлен в инвентарь")
	else:
		print(root.log_string, "Player: ОШИБКА — не удалось добавить Welder")

func spawn_test_grinder():
	var wrench = Global.configure_item(Item.Type.TOOL, "Grinder")
	wrench.quantity = 1
	if inventory.add_item(wrench):
		print(root.log_string, "Player: Тестовый Grinder добавлен в инвентарь")
	else:
		print(root.log_string, "Player: ОШИБКА — не удалось добавить Wrench")


func spawn_test_weapon():
	var item = Global.configure_item(Item.Type.WEAPON, "Pistol")
	item.quantity = 1
	if inventory.add_item(item):
		print(root.log_string, "Player: Тестовое оружие 'Pistol' добавлено в инвентарь")
	else:
		print(root.log_string, "Player: ОШИБКА — не удалось добавить Pistol в инвентарь")




func spawn_armor():
	var armor_pieces = [
		"Standard suit: helmet",
		"Standard suit: upper",
		"Standard suit: lower",
		"Standard suit: backpack"
	]
	
	var added_count = 0
	for piece_name in armor_pieces:
		var item = Global.configure_item(Item.Type.ARMOR, piece_name)
		item.quantity = 1
		
		if inventory.add_item(item):
			added_count += 1
		else:
			print(root.log_string, "Player: Не удалось добавить броню: ", piece_name)
	
	print(root.log_string, "Player: Стандартный комплект брони добавлен в инвентарь (", added_count, "/4 предметов)")




func spawn_test_oxygen_cylinder():
	var cylinder = Global.configure_item(Item.Type.CONSUM_BAR, "OxygenCylinder")
	cylinder.current_capacity = 7500.0          # частично заполненный для теста
	cylinder.quantity = 1
	
	if inventory.add_item(cylinder):
		print(root.log_string, "Player: Тестовый кислородный баллон (7500/10000 O₂) добавлен в инвентарь")
	else:
		print(root.log_string, "Player: ОШИБКА — не удалось добавить OxygenCylinder")

func spawn_test_battery():
	var battery = Global.configure_item(Item.Type.CONSUM_BAR, "Battery")
	battery.current_capacity = 3500.0   # частично заряжена (из 5000) для теста
	battery.quantity = 1
	
	if inventory.add_item(battery):
		print(root.log_string, "Player: Тестовая батарея (3500/5000 энергии) добавлена в инвентарь")
	else:
		print(root.log_string, "Player: ОШИБКА — не удалось добавить Battery")



func spawn_test_construction_resources():
	# Основные материалы для iron_wall (6 IronPlate + 2 IronIngot на 1 блок)
	var iron_plates = Global.configure_item(Item.Type.PART, "IronPlate")
	iron_plates.quantity = 80          # хватит на ~13 стен
	inventory.add_item(iron_plates)
	
	var iron_ingots = Global.configure_item(Item.Type.MATERIAL, "IronIngot")
	iron_ingots.quantity = 30          # с запасом
	inventory.add_item(iron_ingots)
	
	# Дополнительные материалы (на будущее, когда добавишь другие блоки)
	var copper_ingots = Global.configure_item(Item.Type.MATERIAL, "CopperIngot")
	copper_ingots.quantity = 20
	inventory.add_item(copper_ingots)
	
	var glass_plates = Global.configure_item(Item.Type.PART, "GlassPlate")
	glass_plates.quantity = 15
	inventory.add_item(glass_plates)
	
	print(root.log_string, "Player: Тестовые ресурсы для строительства добавлены!")
	print(root.log_string, "   → IronPlate x80, IronIngot x30, CopperIngot x20, GlassPlate x15")





func update_tool_orientation():
	if not inventory:
		print("Player: update_tool_orientation: Инвентарь не найден!")
		return
	var active_item = inventory.get_quick_access_item(inventory.active_quick_slot)
	if active_item:
		if active_item.current_type == Item.Type.TOOL or active_item.current_type == Item.Type.WEAPON:
			if active_item.icon:
				var mouse_pos = get_global_mouse_position()
				var direction = (mouse_pos - global_position).normalized()
				var local_dir = direction.rotated(-rotation)  # Компенсация поворота персонажа
				tool_sprite.texture = active_item.icon
				tool_sprite.scale = Vector2(0.5, 0.5)
				tool_sprite.visible = true
				
				#отзеркаливание инструмента
				if tool_sprite.position.x < 0:
					tool_sprite.flip_v = true 
				else: tool_sprite.flip_v = false 
				
				# Инерция поворота инструмента
				var target_angle = local_dir.angle()
				var angle_diff = fmod(target_angle - current_tool_angle + PI, 2 * PI) - PI
				current_tool_angle += angle_diff * tool_rotation_speed * get_physics_process_delta_time()
				
				
				# Инерция позиции инструмента
				var target_position = local_dir * 12
				current_tool_position = current_tool_position.lerp(target_position, tool_position_speed *
																	 get_physics_process_delta_time())
				
				tool_sprite.position = current_tool_position
				tool_sprite.rotation = current_tool_angle
				tool_area.position = current_tool_position # Позиция Area2D с компенсацией
				tool_area.rotation = current_tool_angle  # Поворот области с инерцией
				#print("Player: update_tool_orientation(): Отображаем инструмент: ", active_item.name)
			else: disable_tool()
				#print("Player: update_tool_orientation(): У инструмента ", active_item.name, " нет иконки!")

		else: disable_tool()
			#print("Player: update_tool_orientation(): Активный предмет ", active_item.name, " не является инструментом!")

	else: disable_tool()
		#print("Player: Нет активного предмета в слоте ", inventory.active_quick_slot)


func disable_tool():
	tool_sprite.visible = false
	tool_sprite.texture = null  # Очищаем текстуру
	tool_area.position = Vector2.ZERO  # Скрываем луч, если нет инструмента
	tool_area.rotation = 0.0
	current_tool_angle = 0.0
	current_tool_position = Vector2.ZERO





func update_hovered_tile_info():
	var mouse_world = get_global_mouse_position()
	
	# 1. Основной поиск через физику (ловит foreground + background с коллизией)
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsPointQueryParameters2D.new()
	query.position = mouse_world
	query.collide_with_bodies = true
	query.collision_mask = 3          # 1 (foreground) + 2 (background)
	var results = space_state.intersect_point(query, 32)
	
	var best_body: Node = null
	var min_dist = INF
	
	for result in results:
		var collider = result.collider
		var body = collider
		if collider is CollisionShape2D or collider is Area2D:
			body = collider.get_parent()
		if body is RigidBody2D and body.is_in_group("rigid_bodies") and body.has_method("get_tile_info_at_world_pos"):
			var dist = mouse_world.distance_to(body.global_position)
			if dist < min_dist:
				min_dist = dist
				best_body = body
	
	# 2. Fallback — ищем по группе (ловит blueprint'ы без коллизии)
	if not best_body:
		var closest_dist = INF
		for body in get_tree().get_nodes_in_group("rigid_bodies"):
			if body.has_method("get_tile_info_at_world_pos"):
				var dist = mouse_world.distance_to(body.global_position)
				if dist < closest_dist and dist < 500:   # ~15 клеток
					closest_dist = dist
					best_body = body
	
	if best_body:
		hovered_tile_info = best_body.get_tile_info_at_world_pos(mouse_world)
	else:
		hovered_tile_info.clear()
	
	# Передаём в HUD
	if Global.hud and Global.hud.has_method("update_tile_tooltip"):
		Global.hud.update_tile_tooltip(hovered_tile_info, mouse_world)






# ====================== GRAPPLING HOOK ======================
# ====================== ПОМОЩНИКИ ДЛЯ ЗАЩИТЫ ОТ NAN/INF ======================
func _is_valid_float(f: float) -> bool:
	return is_finite(f)

func _is_valid_vec2(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)

func _emergency_detach_if_broken():
	if not grappling_hook_active:
		return
	if not is_instance_valid(hook_body):
		detach_grapple()
		return
	
	var bodies: Array[Node] = [self]
	bodies.append_array(chain_segments)
	bodies.append(hook_body)
	
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var pos = body.global_position if body != self else global_position
		if not _is_valid_vec2(pos):
			print(root.log_string, "🚨 GRAPPLE EMERGENCY DETACH: NaN/Inf position detected!")
			detach_grapple()
			return


# ====================== INPUT & FIRE ======================
func handle_grapple_input(delta: float):
	if on_planet: return
	if Input.is_action_just_pressed("jump"):
		if grapple_input_timer > 0.0 and grapple_input_timer < DOUBLE_TAP_WINDOW:
			if grappling_hook_active:
				detach_grapple()
			grapple_input_timer = 0.0
		else:
			if not grappling_hook_active and grapple_state == "idle":
				fire_grapple()
			grapple_input_timer = DOUBLE_TAP_WINDOW
	grapple_input_timer = max(0.0, grapple_input_timer - delta)


func fire_grapple():
	detach_grapple()
	
	var mouse_pos = get_global_mouse_position()
	var direction = (mouse_pos - global_position).normalized()
	
	hook_body = RigidBody2D.new()
	hook_body.name = "GrappleHook"
	hook_body.gravity_scale = 0
	hook_body.mass = 1.8
	hook_body.linear_damp = 0.0
	hook_body.angular_damp = 0.0
	hook_body.collision_layer = 0
	hook_body.collision_mask = 1 | 2
	hook_body.custom_integrator = true
	hook_body.can_sleep = false
	hook_body.sleeping = false
	
	hook_body.custom_integrator = true
	hook_body.set_script(load("res://resources/chain_segment.gd"))
	hook_body.call_deferred("set", "player", self)
	
	rope_container.add_child(hook_body)
	
	var hook_col = CollisionShape2D.new()
	hook_col.shape = CircleShape2D.new()
	hook_col.shape.radius = 14
	hook_body.add_child(hook_col)
	
	hook_body.global_position = global_position + direction * 32
	hook_body.linear_velocity = direction * GRAPPLE_SPEED + linear_velocity * 0.4
	
	hook_body.add_to_group("grapple_hook")
	hook_body.add_collision_exception_with(self)
	
	var first_seg = _create_segment()
	first_seg.global_position = global_position + direction * 12
	first_seg.linear_velocity = linear_velocity * 0.6 + direction * (GRAPPLE_SPEED * 0.3)
	chain_segments.append(first_seg)
	
	grappling_hook_active = true
	grapple_state = "shooting"
	rope_length_target = 60.0
	
	if debug_grapple:
		print(root.log_string, "🔥 GRAPPLE FIRED (ultra-safe version)")


func _create_segment() -> RigidBody2D:
	var seg = RigidBody2D.new()
	seg.name = "ChainSegment_" + str(chain_segments.size())
	seg.gravity_scale = 0
	seg.mass = 0.65
	seg.linear_damp = 0.0
	seg.angular_damp = 0.0
	seg.collision_layer = 0 #1
	seg.collision_mask = 0 #1 | 2
	seg.custom_integrator = true
	seg.can_sleep = false
	seg.sleeping = false
	
	# Прикрепляем скрипт с _integrate_forces
	seg.set_script(load("res://resources/chain_segment.gd"))
	seg.call_deferred("set", "player", self)
	
	rope_container.add_child(seg)
	
	var col = CollisionShape2D.new()
	col.shape = RectangleShape2D.new()
	col.shape.extents = Vector2(7, SEGMENT_LENGTH / 2)
	seg.add_child(col)
	
	seg.add_to_group("grapple_hook")
	seg.add_collision_exception_with(self)
	if is_instance_valid(hook_body): seg.add_collision_exception_with(hook_body)
	return seg


# ====================== MAIN UPDATE ======================
func update_physical_grapple(delta: float):
	if not grappling_hook_active or not is_instance_valid(hook_body):
		if rope_visual: rope_visual.visible = false
		return
	
	_emergency_detach_if_broken()
	
	if grapple_state == "shooting":
		_extend_chain_if_needed()
		_enforce_chain_lengths(delta)
		_check_hit()
		update_rope_visual()
		
		if global_position.distance_to(hook_body.global_position) > MAX_GRAPPLE_RANGE:
			detach_grapple()
	
	elif grapple_state == "hooked":
		_enforce_chain_lengths(delta)
		update_rope_visual()
		
		if Input.is_action_pressed("jump"):
			retract_chain(delta)
		retract_cooldown = max(0.0, retract_cooldown - delta)


# ====================== ENFORCE + HARD SAFEGUARDS ======================
func _enforce_chain_lengths(delta: float):
	if chain_segments.is_empty(): return
	
	_emergency_detach_if_broken()
	
	var bodies: Array[Node] = [self]
	bodies.append_array(chain_segments)
	bodies.append(hook_body)
	
	debug_print_chain_state("BEFORE enforce")
	
	
	for pass_num in range(4):
		# Forward pass
		for iter in CONSTRAINT_ITERATIONS:
			for i in range(bodies.size() - 1):
				var a = bodies[i]
				var b = bodies[i + 1]
				if is_instance_valid(a) and is_instance_valid(b):
					_apply_spring_between(a, b, delta)
		
		# Backward pass (критично для длинных цепей)
		for iter in CONSTRAINT_ITERATIONS:
			for i in range(bodies.size() - 2, -1, -1):
				var a = bodies[i]
				var b = bodies[i + 1]
				if is_instance_valid(a) and is_instance_valid(b):
					_apply_spring_between(a, b, delta)
	
	# 2. ЖЁСТКАЯ КОРРЕКЦИЯ
	_hard_position_correction(bodies)
	_clamp_all_velocities(bodies)
	
	_emergency_detach_if_broken()
	debug_print_chain_state("AFTER enforce")


func _apply_spring_between(body_a: Node, body_b: Node, delta: float):
	if not is_instance_valid(body_a) or not is_instance_valid(body_b):
		return
	
	var pos_a = body_a.global_position if body_a != self else global_position
	var pos_b = body_b.global_position if body_b != self else global_position
	
	if not _is_valid_vec2(pos_a) or not _is_valid_vec2(pos_b):
		return
	
	var to_b = pos_b - pos_a
	var dist = to_b.length()
	if dist < 1.0 or not _is_valid_float(dist):
		return
	
	
	var dir = to_b / dist
	
	var vel_a = body_a.linear_velocity if body_a != self else linear_velocity
	var vel_b = body_b.linear_velocity if body_b != self else linear_velocity
	
	# === ПРОГРЕССИВНАЯ СИЛА НАТЯЖЕНИЯ ===
	var stretch = dist - SEGMENT_LENGTH
	var spring_force = stretch * ROPE_STIFFNESS
	if stretch > 0.0:
		var extra_stretch = max(0.0, dist - MAX_SEGMENT_DIST)
		spring_force += extra_stretch * ROPE_STIFFNESS_PROGRESSIVE * 3.0
	
	var repulsion_force = 0.0
	if dist < MIN_SEGMENT_DIST:
		repulsion_force = (MIN_SEGMENT_DIST - dist) * REPULSION_STIFFNESS
	
	var rel_vel = (vel_b - vel_a).dot(dir)
	var damp_force = -rel_vel * ROPE_DAMPING
	
	var total_force = spring_force - repulsion_force + damp_force
	
	# ====================== СУПЕР-ДИАГНОСТИКА ======================
	if debug_grapple:
		var is_player_link = (body_a == self or body_b == self)
		if Engine.get_physics_frames() % 5 == 0:  # каждые 5 кадров, чтобы не спамило
			var link_type = "PLAYER↔SEG0" if is_player_link else "SEG↔SEG"
			print("🔥 %s | dist=%.1f | stretch=%.1f | spring=%.1f | total_force=%.1f | impulse≈%.1f" % [
				link_type, dist, stretch, spring_force, total_force, total_force * delta * 0.85
			])
	# ============================================================
	
	# Жёсткий лимит импульса (чтобы не улетать в бесконечность)
	var impulse = total_force * delta

	## Закон сохранения импульса (не больше 50% своей скорости)
	#var max_transfer_a = vel_a.length() * MAX_IMPULSE_TRANSFER_RATIO
	#var max_transfer_b = vel_b.length() * MAX_IMPULSE_TRANSFER_RATIO
	#var max_transfer = min(max_transfer_a, max_transfer_b)
	#impulse = clamp(impulse, -max_transfer, max_transfer)
	#impulse = clamp(impulse, -MAX_IMPULSE, MAX_IMPULSE)
	
	if stretch > 0.0:  # когда верёвка тянется
		impulse = clamp(impulse, -MAX_IMPULSE, MAX_IMPULSE)
	else:
		# только при сжатии оставляем консервативное ограничение
		var max_transfer = min(vel_a.length(), vel_b.length()) * 3.0
		impulse = clamp(impulse, -max_transfer, max_transfer)
	
	
	var force_a = dir * impulse
	var force_b = -dir * impulse
	
	if body_a == self:
		apply_central_impulse(force_a)
	else:
		body_a.apply_central_impulse(force_a)
	
	if body_b == self:
		apply_central_impulse(force_b)
	elif body_b == hook_body:
		body_b.apply_central_impulse(force_b * 0.95)
	else:
		body_b.apply_central_impulse(force_b)








func _hard_position_correction(bodies: Array[Node]):
	for pass_idx in range(1): # один проход
		for i in range(bodies.size() - 1):
			var a = bodies[i]
			var b = bodies[i + 1]
			if not is_instance_valid(a) or not is_instance_valid(b): continue
			
			var pa = a.global_position if a != self else global_position
			var pb = b.global_position if b != self else global_position
			
			if not _is_valid_vec2(pa) or not _is_valid_vec2(pb):
				continue
			
			var dist = pa.distance_to(pb)
			if not _is_valid_float(dist) or dist < 1.0: continue
			
			var dir = (pb - pa).normalized()
			if not _is_valid_vec2(dir): continue
			
			var excess = dist - SEGMENT_LENGTH
			if abs(excess) < 0.3: continue
			
			var correction = dir * excess * POSITION_CORRECTION_FACTOR
			
			# Игрок тянем сильнее
			if a == self:
				apply_central_impulse(-correction)
			else:
				a.apply_central_impulse(-correction)
			
			if b == self:
				apply_central_impulse(correction)
			elif b == hook_body:
				b.apply_central_impulse(correction)
			else:
				b.apply_central_impulse(correction)


func _clamp_all_velocities(bodies: Array[Node]):
	for body in bodies:
		if not is_instance_valid(body): continue
		if body == self:
			linear_velocity = linear_velocity.limit_length(MAX_SEGMENT_SPEED)
		elif body == hook_body:
			body.linear_velocity = body.linear_velocity.limit_length(MAX_SEGMENT_SPEED * 1.2) 
		else:
			body.linear_velocity = body.linear_velocity.limit_length(MAX_SEGMENT_SPEED)


# ====================== ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ======================
func _extend_chain_if_needed():
	if chain_segments.is_empty() or not is_instance_valid(hook_body): return
	var last = chain_segments[-1]
	var dist = last.global_position.distance_to(hook_body.global_position)
	if dist > SEGMENT_LENGTH + 4.0 and _is_valid_float(dist):
		var new_seg = _create_segment()
		var t = 0.4
		new_seg.global_position = last.global_position.lerp(hook_body.global_position, t)
		new_seg.linear_velocity = last.linear_velocity.lerp(hook_body.linear_velocity, t)
		chain_segments.append(new_seg)
		rope_length_target += SEGMENT_LENGTH


func retract_chain(delta: float):
	if retract_cooldown > 0.0 or chain_segments.is_empty():
		return
	
	var first_seg = chain_segments[0]
	if not is_instance_valid(first_seg):
		return
	
	var dist = global_position.distance_to(first_seg.global_position)
	
	if dist > SEGMENT_LENGTH * 0.55:
		var pull_dir = (first_seg.global_position - global_position).normalized()
		# Тянем обе стороны
		apply_central_impulse(pull_dir * 8500.0 * delta)      # игрок → цепь
		first_seg.apply_central_impulse(-pull_dir * 6200.0 * delta) # цепь → игрок
	
	# Удаляем сегмент даже если он остался один
	if dist < SEGMENT_LENGTH * 1.3:
		first_seg.queue_free()
		chain_segments.pop_front()
		retract_cooldown = RETRACT_INTERVAL
		rope_length_target = max(rope_length_target - SEGMENT_LENGTH * 0.9, SEGMENT_LENGTH * 0.8)
		
		

func _check_hit():
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	query.shape = hook_body.get_child(0).shape
	query.transform = hook_body.global_transform
	query.collision_mask = 1 | 2
	query.exclude = [self.get_rid()]
	for seg in chain_segments:
		if is_instance_valid(seg): query.exclude.append(seg.get_rid())
	
	var results = space_state.intersect_shape(query, 1)
	if results.size() > 0:
		var collider = results[0].collider
		if collider is RigidBody2D and collider.is_in_group("rigid_bodies") and collider != self:
			hook_to_body(collider, hook_body.global_position)


func hook_to_body(body: RigidBody2D, hit_point: Vector2):
	grapple_state = "hooked"
	grapple_anchor_body = body
	rope_length_target = global_position.distance_to(hit_point)
	
	var attach_joint = PinJoint2D.new()
	attach_joint.softness = 0.04
	attach_joint.node_a = hook_body.get_path()
	attach_joint.node_b = body.get_path()
	attach_joint.global_position = hit_point
	rope_container.add_child(attach_joint)


func detach_grapple():
	grappling_hook_active = false
	grapple_state = "idle"
	grapple_anchor_body = null
	
	for seg in chain_segments:
		if is_instance_valid(seg): seg.queue_free()
	chain_segments.clear()
	
	if is_instance_valid(hook_body):
		hook_body.queue_free()
	hook_body = null
	
	if rope_visual:
		rope_visual.clear_points()
		rope_visual.visible = false


func update_rope_visual():
	if not rope_visual or not is_instance_valid(hook_body): return
	rope_visual.visible = true
	rope_visual.clear_points()
	rope_visual.add_point(Vector2.ZERO)
	for seg in chain_segments:
		if is_instance_valid(seg):
			rope_visual.add_point(to_local(seg.global_position))
	rope_visual.add_point(to_local(hook_body.global_position))
	
	var total_dist = global_position.distance_to(hook_body.global_position)
	rope_visual.width = 5.0 * clamp(total_dist / (rope_length_target if rope_length_target > 0 else 100.0), 0.7, 1.2)


# ====================== ДЕБАГ ======================
func debug_print_chain_state(prefix: String = ""):
	if not debug_grapple:
		return
	
	var frame = Engine.get_physics_frames()
	print(root.log_string + "🔍 GRAPPLE DEBUG [F" + str(frame) + "] " + prefix)
	
	if not is_instance_valid(hook_body):
		print("  → Hook body invalid!")
		return
	
	print("  → State: " + grapple_state + " | Segments: " + str(chain_segments.size()))
	
	var bodies: Array[Node] = [self]
	bodies.append_array(chain_segments)
	bodies.append(hook_body)
	
	for i in range(bodies.size() - 1):
		var a = bodies[i]
		var b = bodies[i + 1]
		if not is_instance_valid(a) or not is_instance_valid(b):
			print("  → [" + str(i) + "→" + str(i+1) + "] INVALID BODY!")
			continue
		
		var pos_a = a.global_position if a != self else global_position
		var pos_b = b.global_position if b != self else global_position
		var dist = pos_a.distance_to(pos_b)
		
		var status = ""
		if not _is_valid_float(dist):
			status = " 🔥 NAN/INF!"
		elif dist > MAX_SEGMENT_DIST + 2:
			status = " 🔥 СЛИШКОМ ДАЛЕКО!"
		elif dist < MIN_SEGMENT_DIST - 1:
			status = " 💥 СЛИШКОМ БЛИЗКО!"
		elif abs(dist - SEGMENT_LENGTH) > 4:
			status = " ⚠️  deviation"
		
		print("    [" + str(i) + "→" + str(i+1) + "] dist = " + str(dist) + status)
	
	print("  ─────────────────────────────────────────────")

###____________________КОНЕЦ СКРИПТА____________________###
