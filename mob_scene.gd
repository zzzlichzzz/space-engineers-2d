### скрипт mob_scene.gd ### основной скрипт для всех мобов и npc

extends RigidBody2D

@onready var collision: CollisionShape2D = $CollisionShape2D
@onready var mob_sprite: Sprite2D = $Sprite2D
@onready var mob_inventory: Control = $MobInventory
@onready var vision_area: Area2D = $VisionArea2D #зона прямой видимости (конус)
@onready var vision_shape: CollisionShape2D = $VisionArea2D/CollisionShape2D
@onready var proximity_area: Area2D = $ProximityArea2D #зона для перехода в спящий режим
@onready var search_area: Area2D = $SearchArea2D #поиск ближайших объектов (астероиды для слизней, в будущем - поиск предметов и объектов для взаимодействий)

@onready var root = Global.root

var on_planet  = false
var in_warp = false
var inside_tiled_body = false




#параметры состояний и поведения
enum MobType { ASTEROID_SLUG }
enum MobState { IDLE, WANDER, FLEE, CHASE, ATTACK, SLEEP, EAT, DEAD, DORMANT }
var mob_type: MobType = MobType.ASTEROID_SLUG
var state: MobState = MobState.IDLE
var rng = RandomNumberGenerator.new()

var chunk_manager: Node = null
var chunk_size: float = Global.chunk_size  # Размер чанка из Global
var player_ref: Node2D = null  # Ссылка на игрока для FLEE

var wander_speed: float = 50.0  # Скорость движения в состоянии WANDER
var vision_range: float = 500.0  # Дальность зоны обзора
var vision_angle: float = deg_to_rad(80.0)  # Угол обзора (80 градусов)

var debug_draw: bool = true

var state_timer: float = 0.0  # Таймер для смены состояния
var state_duration: float = 0.0  # Длительность текущего состояния
var look_timer: float = 0.0  # Таймер для смены точки обзора
var look_interval: float = 10.0  # Интервал смены точки обзора (секунды)

var current_direction: Vector2 = Vector2.ZERO  # Текущее направление для текстуры и обзора
var current_vision_angle: float = 0.0  # Текущий угол зоны обзора
var target_vision_angle: float = 0.0  # Целевой угол зоны обзора
var vision_rotation_speed: float = 1.0  # Скорость поворота зоны обзора (рад/с)
var target_rotation: float = 0.0  # Целевой угол моба (0 — вертикально)
var rotation_speed: float = 5.0  # Скорость возврата к целевому углу

var wander_target_pos: Vector2 = Vector2.ZERO  # Целевая точка для движения
var wander_stop_distance: float = 20.0  # Дистанция для остановки
var wander_brake_distance: float = 100.0  # Дистанция для начала торможения

var search_radius: float = 10000.0  # Радиус поиска астероида
var nearby_asteroids: Array[Node2D] = []
var asteroid_wander_radius: float = 1000.0  # Радиус точки WANDER от астероида
var wander_min_radius: float = 1000.0  # Минимальный радиус для точки WANDER
var wander_max_radius: float = 2000.0  # Максимальный радиус для точки WANDER
var max_acceleration: float = 200.0  # Максимальное ускорение (пикс/с²)
var max_brake_acceleration: float = 100.0  # Максимальное торможение (пикс/с²)


var flee_speed: float = 750.0  # Скорость для FLEE (быстрее, чем WANDER)
var current_health: float = 50.0 # Добавлено: здоровье моба
var max_health: float = 50.0
var tool_cooldown: float = 0.0 # Добавлено: кулдаун для инструмента
var tool_cooldown_duration: float = 0.5

@onready var death_timer: Timer = $DeathTimer

func _ready():
	gravity_scale = 0  # Отключаем гравитацию
	linear_damp = 0.01
	angular_damp = 3.0
	rng.randomize()
	
	#Настройка таймера на удаление после смерти
	death_timer.wait_time = 60.0  # 60 секунд до удаления
	death_timer.one_shot = true
	death_timer.timeout.connect(_on_death_timer_timeout)
	
# Настраиваем SearchArea2D
	if search_area:
		var search_shape = search_area.get_node("CollisionShape2D")
		if search_shape and search_shape.shape is CircleShape2D:
			search_shape.shape.radius = search_radius
		search_area.body_entered.connect(_on_search_area_body_entered)
		search_area.body_exited.connect(_on_search_area_body_exited)
	else:
		print(root.log_string, "WARNING! mob_scene: _ready: SearchArea2D не найден!")


	if not is_in_group("mobs"):
		add_to_group("mobs")
	if state == MobState.DEAD:
		add_to_group("interactable")
	
	configure_vision_cone()
	configure_mob_type()
	

	#начальное направление и угол
	current_direction = Vector2.DOWN
	target_vision_angle = current_direction.angle()
	current_vision_angle = target_vision_angle
	vision_area.rotation = current_vision_angle
	set_state(MobState.DORMANT)
	vision_area.body_entered.connect(_on_vision_area_body_entered)
	proximity_area.body_entered.connect(_on_proximity_area_body_entered)
	proximity_area.body_exited.connect(_on_proximity_area_body_exited)

	for b in proximity_area.get_overlapping_bodies():
		if b.is_in_group("players"):
			_on_proximity_area_body_entered(b)
			#print("MobScene: _ready: моб заспавнен рядом с игроком")
		elif b.is_in_group("rigid_bodies"):
			_on_search_area_body_entered(b)






func _on_search_area_body_entered(body: Node2D):
	if body.is_in_group("rigid_bodies"):
		if not nearby_asteroids.has(body):
			nearby_asteroids.append(body)
			#print(root.log_string, "mob_scene: _on_search_area_body_entered: обнаружен астероид: ", body.name, 
				#", collision_layer: ", body.collision_layer)


func _on_search_area_body_exited(body: Node2D):
	if body.is_in_group("rigid_bodies"):
		nearby_asteroids.erase(body)
		#print(root.log_string, "mob_scene: _on_search_area_body_exited: астероид вышел из зоны: ", body.name)







func configure_mob_type():
	match mob_type:
		MobType.ASTEROID_SLUG:
			collision.scale = collision.scale / 2 
			wander_speed = 40.0  # Слизни медленнее
			flee_speed = 75.0  # Но убегают быстрее
			vision_range = 400.0  # Меньший радиус обзора
			vision_angle = deg_to_rad(140.0)  # Чуть шире угол обзора
			wander_min_radius = 500.0  # Ближе к астероиду
			wander_max_radius = 1000.0  # Меньший радиус для WANDER
			configure_vision_cone()  # Обновляем конус с новым радиусом и углом
			# Добавлено: Добавляем предмет "Slime" в инвентарь
			if mob_inventory:
				var item = Global.configure_item(Item.Type.RESOURCE, "Slime")
				mob_inventory.add_item(item)


#настройка конуса обзора с ConvexPolygonShape2D
func configure_vision_cone():
	var shape = ConvexPolygonShape2D.new()
	var points = []
	var segments = 16  # Количество сегментов для аппроксимации конуса
	var half_angle = vision_angle / 2.0
	points.append(Vector2.ZERO)  # Начало конуса в позиции моба
	for i in range(segments + 1):
		var angle = lerp(-half_angle, half_angle, float(i) / segments)
		var point = Vector2(cos(angle), sin(angle)) * vision_range
		points.append(point)
	vision_shape.shape = shape
	vision_shape.shape.points = points






#универсальная функция для движения и торможения
func apply_movement(direction: Vector2, speed: float, delta: float, brake: bool = false):
	var target_velocity = direction * speed
	var acceleration = max_brake_acceleration if brake else max_acceleration
	var velocity_diff = target_velocity - linear_velocity
	var force = velocity_diff.clamp(Vector2(-acceleration * delta, -acceleration * delta), Vector2(acceleration * delta, acceleration * delta))
	apply_central_force(force / delta)  # Делим на delta для корректной физики
	if linear_velocity.length() > speed and not brake:
		linear_velocity = linear_velocity.normalized() * speed











#установка состояния
func set_state(new_state: MobState):
	state = new_state
	match state:
		
		MobState.IDLE:
			state_duration = rng.randf_range(5.0, 15.0)  # Случайная длительность IDLE
			wander_target_pos = Vector2.ZERO
			if mob_sprite:
				mob_sprite.update_direction(current_direction)
		
		MobState.WANDER:
			state_duration = rng.randf_range(5.0, 15.0)
			#выбираем новую целевую точку
			if mob_type == MobType.ASTEROID_SLUG:
				wander_target_pos = find_slug_wander_target()
			else:
				wander_target_pos = find_free_wander_target()

			if wander_target_pos != Vector2.ZERO:
				#print(root.log_string, "mob_scene: set_state: найдена точка для брождения, текущий статус: ", state)
				current_direction = (wander_target_pos - position).normalized()
				target_vision_angle = current_direction.angle()
				target_rotation = current_direction.angle()
				if mob_sprite:
					mob_sprite.update_direction(current_direction)
			else:
				# Если не нашли свободную точку, переходим в IDLE
				#print(root.log_string, "mob_scene: set_state: не удалось найти точку для брождения, текущий статус: ", state)
				set_state(MobState.IDLE)
		
		MobState.FLEE:
			state_duration = rng.randf_range(10.0, 15.0)  # Короткое бегство
			if player_ref:
				wander_target_pos = find_flee_target()
				if wander_target_pos != Vector2.ZERO:
					current_direction = (wander_target_pos - position).normalized()
					target_vision_angle = current_direction.angle()
					target_rotation = current_direction.angle()
					if mob_sprite:
						mob_sprite.update_direction(current_direction)
			else:
				set_state(MobState.IDLE)
		
		MobState.DORMANT:
			state_duration = INF  # Бесконечное состояние, пока игрок не появится
			wander_target_pos = Vector2.ZERO
			set_physics_process(false)  # Отключаем физику для оптимизации
			if mob_sprite:
				mob_sprite.update_direction(current_direction)
		
		MobState.DEAD:
			state_duration = INF  # Бесконечное состояние
			wander_target_pos = Vector2.ZERO
			angular_damp = 0.0
			if mob_sprite:
				mob_sprite.set_dead_sprite()
			# Настройка таймера на удаление после смерти
			death_timer.start()
			add_to_group("interactable")
	#print(root.log_string, "mob_scene: set_state: смена поведения, текущий статус: ", state)

func _on_death_timer_timeout():
	if mob_inventory and Global.ui_manager.hud.inventory_ui.target_inventory == mob_inventory:
		Global.ui_manager.hud.inventory_ui.target_inventory = null
		Global.ui_manager.hud.is_inventory_open = false  # Закрыть инвентарь если открыт
		Global.ui_manager.hud.inventory_ui.visible = false
		Global.ui_manager.hud.inventory_ui.create_inventory_ui()
	queue_free()  # Удаляем моба после истечения таймера

func _physics_process(delta):
	state_timer += delta
	look_timer += delta


	#плавный поворот зоны обзора
	var vision_angle_diff = fmod(target_vision_angle - current_vision_angle + PI, 2 * PI) - PI
	current_vision_angle += vision_angle_diff * vision_rotation_speed * delta
	vision_area.rotation = current_vision_angle

	#Смена состояния по истечении времени
	if state_timer >= state_duration:
		state_timer = 0.0
		if state == MobState.IDLE:
			set_state(MobState.WANDER)
		else:
			set_state(MobState.IDLE)
		#print(root.log_string, "mob_scene: _physics_process: смена поведения...")
		
	

	#Обновление поведения в зависимости от состояния
	match state:
		MobState.IDLE:
			apply_movement(Vector2.ZERO, 0.0, delta, true)  # Торможение
			if look_timer >= look_interval:
				update_look_direction()
				look_timer = 0.0 + randf_range(0.0, 5.0)
		MobState.WANDER:
			if wander_target_pos != Vector2.ZERO:
				var to_target = wander_target_pos - position
				var distance = to_target.length()
				if distance < wander_stop_distance:
					#print(root.log_string, "mob_scene: _physics_process: достигнута конечная точка брождения, смена поведения...")
					set_state(MobState.IDLE)
				else:
					#плавный возврат угла моба к целевому
					
					var direction = to_target.normalized()
					var angle_diff = fmod(target_rotation - rotation + PI, 2 * PI) - PI
					var speed_factor = 1.0
					if distance < wander_brake_distance:
						speed_factor = distance / wander_brake_distance
					apply_movement(direction, wander_speed * speed_factor, delta)
					apply_torque_impulse(angle_diff * 30 * delta)
					
					current_direction = direction
					target_vision_angle = direction.angle()
					target_rotation = direction.angle()
					if mob_sprite:
						mob_sprite.update_direction(direction)
		MobState.FLEE:
			if wander_target_pos != Vector2.ZERO and player_ref:
				var to_target = wander_target_pos - position
				var distance = to_target.length()
				if distance < wander_stop_distance:
					set_state(MobState.IDLE)
				else:
					var direction = to_target.normalized()
					var angle_diff = fmod(target_rotation - rotation + PI, 2 * PI) - PI
					var speed_factor = 1.0
					if distance < wander_brake_distance:
						speed_factor = distance / wander_brake_distance
					apply_movement(direction, flee_speed * speed_factor, delta)
					apply_torque_impulse(angle_diff * 30 * delta)
					current_direction = direction
					target_vision_angle = direction.angle()
					target_rotation = direction.angle()
					if mob_sprite:
						mob_sprite.update_direction(direction)
		MobState.DORMANT:
			pass  # Ничего не делаем, физика отключена
		MobState.DEAD:
			pass












#region поиск пути



func find_flee_target() -> Vector2:
	if not player_ref:
		print(root.log_string, "WARNING! mob_scene: find_flee_target: player_ref не установлен")
		return Vector2.ZERO

	var space_state = get_world_2d().direct_space_state
	var max_attempts = 100
	
	var player_pos = player_ref.global_position
	var away_direction = (position - player_pos).normalized()
	for i in range(max_attempts):
		var angle = rng.randf_range(-PI/4, PI/4)  # Небольшое отклонение
		var radius = rng.randf_range(wander_min_radius, wander_max_radius) * 3
		var pos = position + away_direction.rotated(angle) * radius
		

		var query = PhysicsPointQueryParameters2D.new()
		query.position = pos
		var collisions = space_state.intersect_point(query)
		if collisions.is_empty():
			return pos
	return Vector2.ZERO



func find_slug_wander_target() -> Vector2:
	#print(root.log_string, "mob_scene: find_slug_wander_target: my collision_layer: ", collision_layer)
	#print(root.log_string, "mob_scene: find_slug_wander_target: player collision_layer: ", 
		#Global.current_player.collision_layer if Global.current_player else "null")
	#print(root.log_string, "mob_scene: find_slug_wander_target: nearby asteroids: ", nearby_asteroids.size())
	
	var nearest_asteroid = null
	var min_distance = INF
	for body in nearby_asteroids:
		if body.is_in_group("rigid_bodies"):
			var asteroid_pos = body.global_position
			if body.custom_center_of_mass:
				asteroid_pos += body.custom_center_of_mass
			else:
				body.update_collisions()
				print(root.log_string, "mob_scene: find_slug_wander_target: WARNING: no custom_center_of_mass for ", body.name)
			var distance = global_position.distance_to(asteroid_pos)
			#print(root.log_string, "mob_scene: find_slug_wander_target: asteroid: ", body.name, 
				#" in group rigid_bodies: ", body.is_in_group("rigid_bodies"), 
				#" collision_layer: ", body.collision_layer, 
				#" distance: ", distance)
			if distance < min_distance:
				min_distance = distance
				nearest_asteroid = body
	
	if not nearest_asteroid:
		print(root.log_string, "WARNING! mob_scene: find_slug_wander_target: астероидов не обнаружено. ",
			"Позиция моба: ", global_position, " радиус поиска: ", search_radius)
		return Vector2.ZERO

	var max_attempts = 10
	var asteroid_center = nearest_asteroid.global_position
	if nearest_asteroid.has_meta("custom_center_of_mass"):
		asteroid_center += nearest_asteroid.get_meta("custom_center_of_mass", Vector2.ZERO)
	
	#print(root.log_string, "mob_scene: find_slug_wander_target: центр ближайшего астероида: ", 
		#asteroid_center, " , имя астероида: ", nearest_asteroid.name)
	
	var space_state = get_world_2d().direct_space_state
	for i in range(max_attempts):
		var angle = rng.randf_range(0, 2 * PI)
		var radius = rng.randf_range(asteroid_wander_radius, asteroid_wander_radius * 4)
		var pos = asteroid_center + Vector2(cos(angle), sin(angle)) * radius
		
		var query_point = PhysicsPointQueryParameters2D.new()
		query_point.position = pos
		query_point.collision_mask = 1  # Только астероиды
		query_point.collide_with_bodies = true
		query_point.collide_with_areas = false
		var point_collisions = space_state.intersect_point(query_point)
		if point_collisions.is_empty():
			#print(root.log_string, "mob_scene: find_slug_wander_target: новая точка для wander: ", pos)
			return pos
		#else:
			#print(root.log_string, "mob_scene: find_slug_wander_target: точка занята: ", pos, 
				#" collisions: ", point_collisions.size())
	
	print(root.log_string, "mob_scene: find_slug_wander_target: не удалось найти свободную точку после ", 
		max_attempts, " попыток")
	return Vector2.ZERO


func find_free_wander_target() -> Vector2:

	var space_state = get_world_2d().direct_space_state
	var max_attempts = 10
	
	for i in range(max_attempts):
		var angle = rng.randf_range(0,2*PI)
		var radius = rng.randf_range(wander_min_radius, wander_max_radius)
		var pos = global_position + Vector2(cos(angle), sin(angle)) * radius
		
		var query = PhysicsPointQueryParameters2D.new()
		query.position = pos
		var collisions = space_state.intersect_point(query)
		if collisions.is_empty():
			return pos
	return Vector2.ZERO

# обновление направления взгляда
func update_look_direction():
	var angle = rng.randf_range(0, 2 * PI)
	current_direction = Vector2(cos(angle), sin(angle))
	target_vision_angle = current_direction.angle()
	#уведомляем спрайт о новом направлении
	if mob_sprite:
		mob_sprite.update_direction(current_direction)


#endregion





#функция для пересчёта координат тела в локальные координаты родительского чанка



# обработка входа объектов в зону обзора
func _on_vision_area_body_entered(body: Node2D):
	if state != MobState.DEAD and body.is_in_group("players"):
		if mob_type == MobType.ASTEROID_SLUG:
			player_ref = body
			set_state(MobState.FLEE)
	#print(root.log_string, "MobScene: _on_vision_area_body_entered: игрок вошел в зону видимости")


# обработка входа игрока в зону близости
func _on_proximity_area_body_entered(body: Node2D):
	if body.is_in_group("players") and state == MobState.DORMANT:
		set_physics_process(true)  # Включаем физику
		set_state(MobState.IDLE)  # Переходим в IDLE
		#print((root.log_string, "MobScene: _on_proximity_area_body_entered: игрок вошел в зону активации")

# обработка выхода игрока из зоны близости
func _on_proximity_area_body_exited(body: Node2D):
	if body.is_in_group("players"):
		var overlapping = proximity_area.get_overlapping_bodies() #проверяем все оставшиеся в зоне тела
		var has_player = false
		for b in overlapping:
			if b.is_in_group("players"): #для нескольких игроков - если кто-то все еще в зоне
				has_player = true
				break
		if not has_player and state != MobState.DEAD:
			set_state(MobState.DORMANT)
			#print((root.log_string, "MobScene: _on_proximity_area_body_entered: игрок вышел из зоны")



func try_use_tool():
	if tool_cooldown > 0.0:
		return
	if mob_inventory:
		for i in range(mob_inventory.max_items):
			var item = mob_inventory.get_item(i)
			if item and item.current_type == Item.Type.TOOL:
				mob_inventory.use_item(i)
				tool_cooldown = tool_cooldown_duration
				break



func use_tool(item: Item):
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var shape = CircleShape2D.new()
	shape.radius = 20.0 # Радиус действия инструмента
	query.shape = shape
	query.transform = Transform2D(0, global_position)
	query.collision_mask = 1 # Слой астероидов
	var collisions = space_state.intersect_shape(query)
	for collision in collisions:
		var collider = collision.collider
		if collider.has_method("destroy_tiles"):
			var cells = []
			var local_point = collider.to_local(global_position) - collider.tile_map.position
			var cell = collider.tile_map.local_to_map(local_point)
			cells.append(cell)
			collider.destroy_tiles(cells, item.damage)
			#print(root.log_string, "mob_scene: use_tool: Моб использует инструмент ", item.name, " на тайл ", cell)


func take_damage(amount: float):
	current_health -= amount
	current_health = clamp(current_health, 0, max_health)
	#print(root.log_string, "mob_scene: take_damage: наносим урон, ", current_health)
	if current_health <= 0 and not state == MobState.DEAD:
		print(root.log_string, "mob_scene: take_damage: моб убит: ", name)
		set_state(MobState.DEAD)

func _input(event):
	if state == MobState.DEAD and event.is_action_pressed("ui_interact"): # Предполагается, что "ui_interact" — это клавиша (например, "E")
		var overlapping_bodies = proximity_area.get_overlapping_bodies()
		for body in overlapping_bodies:
			if body.is_in_group("players"):
				interact_with_inventory(body.get_node("Inventory"))
				break

func interact_with_inventory(player_inventory: Node):
	if state == MobState.DEAD and mob_inventory:
		Global.ui_manager.toggle_inventory(mob_inventory)


##временная функция для дебага
#func _draw():
	#if debug_draw and state in [MobState.WANDER, MobState.FLEE]:
		#if wander_target_pos != Vector2.ZERO:
			#var target = wander_target_pos
			#draw_line(Vector2.ZERO, target - position, Color(1, 0, 0, 0.5), 2.0)  # Красная линия к цели
			#draw_circle(target - position, 5.0, Color(0, 1, 0))  # Зелёная точка на цели
			#draw_line(Vector2.ZERO, current_direction * 50, Color(0, 0, 1, 0.5), 2.0)  # Синяя линия направления взгляда
#

###____________________КОНЕЦ СКРИПТА____________________###
