### скрипт player.gd ###
extends RigidBody2D

var on_planet  = false
var in_warp = false
var inside_tiled_body = false


var max_acceleration = 500.0  # Ускорение (пиксели/с²)
var max_speed = 10000.0  # Максимальная скорость (пиксели/с)
var friction = 1.0  # Коэффициент трения (1.0 — без трения)
var target_rotation = 0.0  # Изначальный угол (0 — вертикальное положение)
var rotation_speed = 50.0   # Скорость возвращения к изначальному углу
var target_rotation_speed: float = 1.0
var previous_position = Vector2.ZERO  # Позиция на предыдущем кадре
var is_alive = true
var current_health = 100
var max_health = 100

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

@onready var tool_area: Area2D = $ToolArea
@onready var tool_collision_shape: CollisionShape2D = $ToolArea/CollisionShape2D  # Ссылка на форму коллизии
@onready var tool_sprite: Sprite2D = $ToolSprite

@onready var root = Global.root
@onready var game_world_scene = Global.root.get_node("game_world_scene")
@onready var chunk_manager = game_world_scene.get_node("ChunkManager")
var chunk_size = Global.chunk_size  # Размер чанка


signal player_spawned
signal player_died





func _ready():
	
	
	inventory = $Inventory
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
	
	
	
	#print("Родитель персонажа:", get_parent().name)
	#tool_area.monitoring = true  # Включаем обнаружение пересечений
	#tool_area.monitorable = false  # Отключаем физическое взаимодействие с другими Area2D
	tool_area.collision_mask = 1  # Предполагаем, что астероиды на слое 1 (default physics layer)
	tool_sprite.visible = false  # Изначально скрыт
	current_tool_angle = 0.0  # Инициализируем угол инструмента
	current_tool_position = Vector2.ZERO  # Инициализируем позицию инструмента
	
	
	
	
	
	spawn_test_tool()  # Спавним тестовый инструмент рядом с игроком для подбора
	spawn_test_weapon()

func _physics_process(delta):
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
		# Новое: Поворачиваем направление движения относительно желаемого угла (facing) игрока
		direction = direction.rotated(target_rotation)
		accelerate(direction, delta) # Увеличиваем скорость в направлении ввода
	else:
		linear_velocity *= friction # Применяем только трение, если нет ввода
		if linear_velocity.length() < 0.1: # Останавливаем микроскопическое движение
			linear_velocity = Vector2.ZERO
		#print("linear velocity: ", linear_velocity)

	# Постоянное использование инструмента при зажатии кнопки
	if Input.is_action_pressed("use_tool")  and tool_cooldown <= 0.0:
		if inventory and inventory.active_quick_slot >= 0:
			var active_item = inventory.get_quick_access_item(inventory.active_quick_slot)
			if active_item and inventory:
				inventory.use_quick_access_item(inventory.active_quick_slot)  # Вызываем непрерывно
				tool_cooldown = tool_cooldown_duration  # Устанавливаем кулдаун
			
	if tool_cooldown > 0.0:
		tool_cooldown -= delta  # Уменьшаем кулдаун
	update_tool_orientation()  # Обновляем ориентацию инструмента и луча за мышкой



	var overlapping = interactable_area.get_overlapping_bodies()
	closest_interactable = null
	var min_dist = INF
	for body in overlapping:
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
	var overlapping_bodies = tool_area.get_overlapping_bodies()
	if overlapping_bodies.size() > 0:
		for collider in overlapping_bodies:
			if collider == self:  # Добавлена проверка
				continue
			if collider.has_method("destroy_tiles"):  # Проверяем, является ли collider астероидом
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
						var local_point = collider.to_local(point)  - collider.tile_map.position
						var cell = collider.tile_map.local_to_map(local_point)
						if not cells.has(cell):  # Избегаем дублирования
							cells.append(cell)
				if cells.size() > 0:
					collider.destroy_tiles(cells, item.damage)  # Передаём все тайлы и урон инструмента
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
	var muzzle_offset = 28.0  # Расстояние от спрайта оружия до точки спавна пули (пиксели)
	var spawn_position = tool_sprite.global_position + direction * muzzle_offset
	
	item_scene.configure_item_type(Item.Type.AMMO, ammo_item.name)  # Настраиваем как AMMO с именем оружия
	item_scene.global_position = spawn_position
	item_scene.linear_velocity = direction * ammo_item.ammo_start_speed + linear_velocity  # Скорость пули 2000, плюс скорость игрока
	item_scene.rotation = direction.angle()
	item_scene.ammo_activated = true
	game_world_scene.add_child(item_scene)
	# print(root.log_string, "Player: use_weapon: Выстрел из ", item.name, " в направлении ", direction)

func spawn_test_tool():
	var item_scene = preload("res://item_scene.tscn")
	var tool_instance = item_scene.instantiate()
	
	if not game_world_scene:
		print("player.gd: spawn_test_tool: game_world_scene не найдена!")
		tool_instance.queue_free()
		return
	
	tool_instance.configure_item_type(Item.Type.TOOL, "Drill")
	game_world_scene.add_child(tool_instance)
	tool_instance.position = position + Vector2(32, 0)
	tool_instance.linear_velocity = linear_velocity
	tool_instance.apply_impulse(Vector2(-100, 0))
	

func spawn_test_weapon():
	var item_scene = preload("res://item_scene.tscn")
	var tool_instance = item_scene.instantiate()
	
	if not game_world_scene:
		print("player.gd: spawn_test_tool: game_world_scene не найдена!")
		tool_instance.queue_free()
		return
		
	tool_instance.configure_item_type(Item.Type.WEAPON, "Pistol")
	game_world_scene.add_child(tool_instance)
	tool_instance.position = position + Vector2(64, 0)
	tool_instance.linear_velocity = linear_velocity
	tool_instance.apply_impulse(Vector2(-100, 0))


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

###____________________КОНЕЦ СКРИПТА____________________###
