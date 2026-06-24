### скрипт player.gd ###
extends RigidBody2D

const StructureResource = preload("res://resources/structure_resource.gd")

var on_planet  = false
var in_warp = false
var inside_tiled_body = false
# ЗАГОТОВКА НА БУДУЩЕЕ (не использовать в текущей механике кораблей!):
# Когда у персонажа под ногами появляется фоновый тайл корабля И относительная скорость к этому тайлу минимальна,
# inside_tiled_body = true → переключаем управление с реактивного ранца (jetpack) на "ходьбу по полу".
# Это отдельная большая механика (анимации ходьбы, коллизии с фоном, гравитация "вниз" относительно корабля и т.д.).
# Реализуем в отдельном проходе. Сейчас только комментируем для понимания архитектуры.

# === PILOT SEAT / SITTING (Phase 1) ===
var is_piloting: bool = false
var piloted_body: Node = null          # TiledBody
var piloted_seat_anchor: Vector2i = Vector2i.ZERO
var piloted_seat_local_pos: Vector2 = Vector2.ZERO     # тело-local позиция точки сидения
var piloted_seat_local_rotation: float = 0.0           # локальный поворот кресла относительно тела (0, PI/2, PI, 3*PI/2)

#не игровые значения - усилено для тестов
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
var closest_pilot_body = null
var closest_pilot_anchor: Vector2i = Vector2i.ZERO

var is_map_open : bool = false
var is_crafting_open : bool = false

@onready var tool_area: Area2D = $ToolArea
@onready var tool_collision_shape: CollisionShape2D = $ToolArea/CollisionShape2D  # Ссылка на форму коллизии
@onready var tool_sprite: Sprite2D = $ToolSprite

@onready var body_collision_shape: CollisionShape2D = $CollisionShape2D  # Основная коллизия персонажа (капсула)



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
# ВАЖНО: когда is_piloting == true (персонаж сидит в кресле пилота), grappling hook ДОЛЖЕН БЫТЬ ПОЛНОСТЬЮ ОТКЛЮЧЁН.
# Это требование пользователя: "крюк должен быть строго отключен если персонаж сидит".
# Реализуем в коде mount/unmount + guard'ы в handle_grapple_input / fire_grapple.

const DEBUG_GRAPPLE_DETAILED: bool = false

var hook_body: RigidBody2D = null
var grapple_anchor_body = null
var chain_segments: Array[RigidBody2D] = []

var grappling_hook_active: bool = false
var grapple_state: String = "idle"

#var rope_visual: Line2D = null
var rope_length_target: float = 0.0
var retract_cooldown: float = 0.0

var grapple_capture_timer: float = 0.0   # защита от рывка в момент захвата (особенно важно для лёгких предметов)
var grapple_hooked_rest_dist: float = 0.0  # расстояние последний_сегмент → точка_зацепа на момент стабилизации после захвата (для компенсации искусственного stretch)

var grapple_hook_relative_rotation: float = 0.0  # сохранённый угол крюка относительно тела в момент зацепа

var grapple_anchor_local_pos: Vector2 = Vector2.ZERO

# === ВТОРИЧНАЯ ВИЗУАЛЬНАЯ ВЕРЁВКА (детальная прорисовка, другой цвет, НЕ ВЛИЯЕТ НА ФИЗИКУ) ===
var secondary_rope_visual: Line2D = null
var hook_sprite: Sprite2D = null   # спрайт головки крюка для управления поворотом
var visual_points_per_segment: int = 7


const GRAPPLE_MASS: float = 0.5
const GRAPPLE_SPEED: float = 2000.0
const SEGMENT_LENGTH: float = 8.0
const MAX_CHAIN_SEGMENTS: int = 50
const SEGMENT_MASS: float = 0.1
const MIN_SEGMENT_DIST: float = 2.0
const MAX_SEGMENT_DIST: float = 16.0
const RETRACT_INTERVAL: float = 0.1
const AUTO_DETACH_DISTANCE: float = 8.0


# ==================== СТРОГИЕ ОГРАНИЧЕНИЯ + ЗАЩИТА ОТ NAN/INF ====================
const HARD_MAX_DIST: float = SEGMENT_LENGTH * 4
const POSITION_CORRECTION_FACTOR: float = 250.0
const ROPE_STIFFNESS: float = 5.0
const REPULSION_STIFFNESS: float = 0.001

const ROPE_DAMPING: float = 0.01 # чем меньше тем сильнее гашение
#const LATERAL_DAMP_FACTOR: float = 0.1
const STRETCH_DAMPING_COEFF: float = 5.0
const HOOK_DAMP_MULTIPLIER: float = 50.0

const MAX_IMPULSE: float = 20000.0
#const MAX_GRAPPLE_IMPULSE: float = 2000.0
const CONSTRAINT_ITERATIONS: int = 4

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
	
	
	if not on_planet and collision_layer != 1:
		collision_layer = 1
		collision_mask = 1 | 2 | 3
	
	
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
	#rope_visual = Line2D.new()
	#rope_visual.name = "RopeVisual"
	#rope_visual.width = 2.0
	#rope_visual.default_color = Color(0.33, 0.22, 0.11, 0.01)
	#rope_visual.z_index = 25
	#rope_container.add_child(rope_visual)
	add_to_group("grapple_hook")
	
	# === ВТОРИЧНАЯ ВИЗУАЛЬНАЯ ВЕРЁВКА (детальная прорисовка, другой цвет, НЕ ВЛИЯЕТ НА ФИЗИКУ) ===
	secondary_rope_visual = Line2D.new()
	secondary_rope_visual.name = "SecondaryRopeVisual"
	secondary_rope_visual.width = 1.0
	secondary_rope_visual.default_color = Color(0.65, 0.48, 0.28, 0.95)  # другой, чуть светлее оттенок верёвки
	secondary_rope_visual.z_index = 24  # чуть ниже основной верёвки
	rope_container.add_child(secondary_rope_visual)





func _physics_process(delta):
	
	if inventory:
		inventory.auto_refill_oxygen(delta)
		inventory.auto_refill_energy(delta)
	
	
	
	# === PILOTING GATE — личное управление отключено, следуем за креслом ===
	if is_piloting:
		if not is_instance_valid(piloted_body):
			# Защита: тело исчезло — принудительно высаживаем
			if body_collision_shape:
				body_collision_shape.disabled = false
			is_piloting = false
			piloted_body = null
			return
		
		var target_world = piloted_body.to_global(piloted_seat_local_pos)
		global_position = target_world
		
		# Важно: камера следует за target_rotation.
		# При сидении мы хотим, чтобы игрок (и камера) поворачивались
		# в соответствии с углом **кресла**, а не только всего тела.
		# Поэтому комбинируем rotation тела + локальный поворот кресла.
		var combined_rotation = piloted_body.rotation + piloted_seat_local_rotation
		
		target_rotation = combined_rotation
		rotation = combined_rotation

		# === УПРАВЛЕНИЕ КОРАБЛЁМ ИЗ КРЕСЛА (WASD относительно ориентации кресла, Q/E — рысканье) ===
		# Передаём локальный ввод (относительно кресла) в тело. ThrustManager сам разберётся с направлениями и балансом.
		if piloted_body and piloted_body.has_method("receive_pilot_input"):
			var local_thrust = Vector2.ZERO
			if Input.is_action_pressed("move_up"):
				local_thrust.y -= 1   # "вперёд" по креслу
			if Input.is_action_pressed("move_down"):
				local_thrust.y += 1
			if Input.is_action_pressed("move_left"):
				local_thrust.x -= 1
			if Input.is_action_pressed("move_right"):
				local_thrust.x += 1

			var yaw = 0.0
			if Input.is_action_pressed("rotate_left"):   # Q
				yaw += 1
			if Input.is_action_pressed("rotate_right"):  # E
				yaw -= 1
			# Q/E signs swapped (compared to older version) so ship yaw matches pilot expectation (not mirrored).

			var damper = Input.is_action_pressed("ui_damper_on")

			# NOTE: do NOT normalize local_thrust here for piloting.
			# Diagonal inputs (e.g. W+D) must preserve full magnitude (up to sqrt(2)).
			# This, together with projected capacity in _allocate_for_translation,
			# ensures engine thrust vector lengths (powers) do not get cut in half
			# on combined linear commands.

			piloted_body.receive_pilot_input(local_thrust, yaw, damper, delta)

		return  # Полностью отключаем личное движение, ускорение, grapple и т.д.
	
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
	closest_pilot_body = null
	closest_pilot_anchor = Vector2i.ZERO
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
		
		# === Поиск кресла пилота на TiledBody ===
		if body.has_method("get_pilot_seat_world_pos"):
			for anchor in body.placed_structures.keys():
				var sdata = body.placed_structures[anchor]
				var sres = sdata.get("resource")
				if sres and sres.custom_data.get("is_pilot_seat", false) and sdata.get("phase", 0) == StructureResource.Phase.COMPLETED:
					var seat_world = body.get_pilot_seat_world_pos(anchor)
					var d = global_position.distance_to(seat_world)
					if d < min_dist and d < 80.0:
						min_dist = d
						closest_pilot_body = body
						closest_pilot_anchor = anchor
	
	# Показываем подсказку (приоритет отдаём пилотскому креслу, если оно ближе)
	if closest_pilot_body:
		interact_label.visible = true
		interact_label.text = "Press F to sit"
		interact_label.global_position = closest_pilot_body.get_pilot_seat_world_pos(closest_pilot_anchor) + Vector2(-32, -48)
		interact_label.z_index = 10
	elif closest_interactable:
		interact_label.visible = true
		interact_label.text = "Press F to loot"
		interact_label.global_position = closest_interactable.global_position + Vector2(-32, -48)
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
		if is_piloting:
			# Выход из кресла по F
			if piloted_body and piloted_body.has_method("unmount_player"):
				piloted_body.unmount_player(self, piloted_seat_anchor)
			else:
				unmount_from_seat()
			return
		
		# === Сидение в кресло пилота ===
		if closest_pilot_body and closest_pilot_body.has_method("mount_player_to_seat"):
			closest_pilot_body.mount_player_to_seat(self, closest_pilot_anchor)
			return
		
		# Общий интеракт (инвентари, мобы и т.д.)
		# Защищаемся от TiledBody, которые могут оказаться в closest_interactable в некоторых случаях
		if closest_interactable and closest_interactable.has_method("interact_with_inventory"):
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


# ====================== PILOT SEAT MOUNT/UNMOUNT (Phase 1) ======================
func mount_to_seat(body: Node, anchor: Vector2i, seat_local: Vector2, seat_local_rot: float = 0.0):
	is_piloting = true
	piloted_body = body
	piloted_seat_anchor = anchor
	piloted_seat_local_pos = seat_local
	piloted_seat_local_rotation = seat_local_rot
	
	# Важно: сразу перемещаем персонажа на позицию кресла.
	# Раньше это происходило только в следующем _physics_process внутри piloting gate,
	# из-за чего снап камеры срабатывал на старую позицию.
	if body and is_instance_valid(body):
		global_position = body.to_global(seat_local)
		linear_velocity = Vector2.ZERO   # гасим инерцию при посадке
	
	# Отключаем коллизию персонажа, пока он "внутри" корабля
	if body_collision_shape:
		body_collision_shape.disabled = true
	
	# Жёсткий снап через viewport — обнуляем всю инерцию камеры в момент посадки
	var cam = get_viewport().get_camera_2d()
	if cam and cam.has_method("hard_snap_position_to_target"):
		cam.hard_snap_position_to_target()
	
	print(root.log_string if "root" in self else "", "Player: сел в кресло пилота (anchor=", anchor, ")")

func unmount_from_seat(exit_offset: Vector2 = Vector2(0, -48)):
	if not is_piloting:
		return
	
	var body = piloted_body
	var was_piloting = is_piloting
	
	is_piloting = false
	piloted_body = null
	piloted_seat_anchor = Vector2i.ZERO
	piloted_seat_local_pos = Vector2.ZERO
	piloted_seat_local_rotation = 0.0
	
	# Включаем коллизию обратно
	if body_collision_shape:
		body_collision_shape.disabled = false
	
	# Позиция при выходе
	if body and is_instance_valid(body):
		var exit_world = body.to_global(exit_offset)
		global_position = exit_world
		linear_velocity = body.linear_velocity + (exit_offset.normalized() * 120) if exit_offset.length() > 0 else body.linear_velocity
	else:
		linear_velocity += Vector2(0, -120).rotated(rotation)
	
	# Жёсткий снап через viewport при выходе
	var cam = get_viewport().get_camera_2d()
	if cam and cam.has_method("hard_snap_position_to_target"):
		cam.hard_snap_position_to_target()
	
	if was_piloting:
		print("Player: покинул кресло пилота")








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
				
			var cell = body.world_to_tile_cell(mouse_pos)
			
			# Проверяем, есть ли здесь что-то, что можно строить (тайл или структура)
			var has_constructible = false
			if body.has_method("has_constructible_content"):
				has_constructible = body.has_constructible_content(cell)
			else:
				# Fallback: хотя бы есть тайл в blueprint/constructing фазе
				var is_fg = body.tile_map.get_cell_source_id(cell) != -1 if body.tile_map else false
				var is_bg = not is_fg and body.background_tile_map.get_cell_source_id(cell) != -1 if body.background_tile_map else false
				if is_fg or is_bg:
					has_constructible = true
			
			if not has_constructible:
				continue
			
			# Считаем дистанцию до центра клетки на теле (гораздо лучше, чем до центра тела)
			var cell_center_local = body.tile_map.map_to_local(cell) * body.tile_map.scale + body.tile_map.position
			var cell_center_world = body.to_global(cell_center_local)
			var dist = mouse_pos.distance_to(cell_center_world)
			
			if dist < min_dist and dist < MAX_BUILD_DISTANCE:
				min_dist = dist
				target_body = body
				target_cell = cell
		
		if target_body:
			if target_body.construct_tile(target_cell, item, inventory):
				print(root.log_string, "   → строительство запущено!")
				tool_cooldown = item.use_cooldown
				return
			else:
				print(root.log_string, "   → construct_tile вернул false")
		else:
			print(root.log_string, "   → рядом нет TiledBody с чем-то для строительства")
		return  # Welder больше ничего не делает
	
	# === РАЗБОРКА ===
	elif item.name == "Grinder":
		if tool_cooldown > 0.0:
			return
		
		var mouse_pos = get_global_mouse_position()
		var target_body = null
		var target_cell = Vector2i.ZERO
		const MAX_DECONSTRUCT_DISTANCE = 24.0
		
		var min_dist = INF
		for body in get_tree().get_nodes_in_group("rigid_bodies"):
			if not body.has_method("deconstruct_tile"):
				continue
				
			var cell = body.world_to_tile_cell(mouse_pos)   # CHANGED: клетку определяем сразу (как в Welder)
			
			# CHANGED: проверяем наличие deconstructible контента (зеркало has_constructible_content)
			var has_deconstructible = false
			if body.has_method("has_deconstructible_content"):
				has_deconstructible = body.has_deconstructible_content(cell)
			else:
				# Fallback на случай старой версии TiledBody
				var block_name = body.tile_block_names.get(cell) if body.get("tile_block_names") != null else null
				if not block_name:
					block_name = body.background_tile_block_names.get(cell) if body.get("background_tile_block_names") != null else null
				if block_name:
					var tr = Global.get_tile_resource(block_name)
					if tr and not tr.is_natural:
						has_deconstructible = true
			
			if not has_deconstructible:
				continue
			
			var cell_center_local = body.tile_map.map_to_local(cell) * body.tile_map.scale + body.tile_map.position
			var cell_center_world = body.to_global(cell_center_local)
			var dist = mouse_pos.distance_to(cell_center_world)
			
			if dist < min_dist and dist < MAX_DECONSTRUCT_DISTANCE:
				min_dist = dist
				target_body = body
				target_cell = cell
		
		if target_body:
			if target_body.deconstruct_tile(target_cell, item, inventory):
				print(root.log_string, "   → Разборка успешна!")
				tool_cooldown = item.use_cooldown
				return
			else:
				print(root.log_string, "   → deconstruct_tile вернул false")
		else:
			print(root.log_string, "   → рядом нет TiledBody с чем-то для разборки")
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
	iron_plates.quantity = 180          # хватит на ~13 стен
	inventory.add_item(iron_plates)
	
	var iron_ingots = Global.configure_item(Item.Type.MATERIAL, "IronIngot")
	iron_ingots.quantity = 60          # с запасом
	inventory.add_item(iron_ingots)
	
	# Дополнительные материалы (на будущее, когда добавишь другие блоки)
	var copper_ingots = Global.configure_item(Item.Type.MATERIAL, "CopperIngot")
	copper_ingots.quantity = 40
	inventory.add_item(copper_ingots)
	
	var glass_plates = Global.configure_item(Item.Type.PART, "GlassPlate")
	glass_plates.quantity = 30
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




func prepare_for_planet_transition():
	"""Вызывается перед переходом на поверхность — очищаем всё, что завязано на космос"""
	on_planet = true
	in_warp = false
	
	# Отключаем grapple
	if grappling_hook_active:
		detach_grapple()
	
	# Очищаем визуалы верёвки
	if secondary_rope_visual:
		secondary_rope_visual.clear_points()
		secondary_rope_visual.visible = false

	# Сбрасываем ссылки на space_scene (они больше не актуальны)
	space_scene = null
	chunk_manager = null






# ====================== ЭФФЕКТИВНАЯ СКОРОСТЬ ДЛЯ КАМЕРЫ ======================
func get_effective_linear_velocity() -> Vector2:
	if is_piloting and is_instance_valid(piloted_body):
		return piloted_body.linear_velocity
	return linear_velocity

func get_effective_global_rotation() -> float:
	if is_piloting and is_instance_valid(piloted_body):
		return piloted_body.rotation + piloted_seat_local_rotation
	return rotation





func handle_grapple_input(delta):
	pass

func update_physical_grapple(delta):
	pass

func detach_grapple():
	pass


























































## ====================== GRAPPLING HOOK ======================
## ====================== ПОМОЩНИКИ ДЛЯ ЗАЩИТЫ ОТ NAN/INF ======================
#func _is_valid_float(f: float) -> bool:
	#return is_finite(f)
#
#func _is_valid_vec2(v: Vector2) -> bool:
	#return is_finite(v.x) and is_finite(v.y)
#
#func _emergency_detach_if_broken():
	#if not grappling_hook_active:
		#return
	#if not is_instance_valid(hook_body):
		#detach_grapple()
		#return
	#
	#var bodies: Array[Node] = [self]
	#bodies.append_array(chain_segments)
	#bodies.append(hook_body)
	#
	#for body in bodies:
		#if not is_instance_valid(body):
			#continue
		#var pos = body.global_position if body != self else global_position
		#if not _is_valid_vec2(pos):
			#print(root.log_string, "🚨 GRAPPLE EMERGENCY DETACH: NaN/Inf position detected!")
			#detach_grapple()
			#return
#
#
## ====================== INPUT & FIRE ======================
#func handle_grapple_input(delta: float):
	#if on_planet: return
	#if Input.is_action_just_pressed("jump"):
		#if grapple_input_timer > 0.0 and grapple_input_timer < DOUBLE_TAP_WINDOW:
			#if grappling_hook_active:
				#detach_grapple()
			#grapple_input_timer = 0.0
		#else:
			#if not grappling_hook_active and grapple_state == "idle":
				#fire_grapple()
			#grapple_input_timer = DOUBLE_TAP_WINDOW
	#grapple_input_timer = max(0.0, grapple_input_timer - delta)
#
#
#func fire_grapple():
	#if is_piloting:
		#print("Player: grappling disabled while piloting")
		#return
	#detach_grapple()
	#
	#var mouse_pos = get_global_mouse_position()
	#var direction = (mouse_pos - global_position).normalized()
	#
	#hook_body = RigidBody2D.new()
	#hook_body.name = "GrappleHook"
	#hook_body.gravity_scale = 0
	#hook_body.mass = GRAPPLE_MASS
	#hook_body.linear_damp = 20.0
	#hook_body.angular_damp = 0.1
	#hook_body.collision_layer = 1
	#hook_body.collision_mask = 1 | 2 # 0 чтоб не отскакивал от того к чему должен цепляться
	#hook_body.custom_integrator = true
	#hook_body.can_sleep = false
	#hook_body.sleeping = false
	#
	#
	#var sprite = Sprite2D.new()
	#sprite.name = "HookSprite"
	#sprite.texture = load("res://Textures/hook_body.png")
	#sprite.z_index = 30
	#hook_body.add_child(sprite)
	#
	#hook_sprite = sprite   # сохраняем ссылку для управления поворотом
	#
	## Начальный поворот спрайта при выстреле — строго по направлению движения
	#if direction.length() > 0.01:
		#sprite.rotation = direction.angle()
	#
	#
	#
	#hook_body.custom_integrator = true
	#hook_body.set_script(load("res://resources/chain_segment.gd"))
	#hook_body.call_deferred("set", "player", self)
	#
	#rope_container.add_child(hook_body)
	#
	#var hook_col = CollisionShape2D.new()
	#hook_col.shape = CircleShape2D.new()
	#hook_col.shape.radius = 12
	#hook_body.add_child(hook_col)
	#
	#hook_body.global_position = global_position + direction * 32
	#hook_body.linear_velocity = direction * GRAPPLE_SPEED + linear_velocity
	#
	#hook_body.add_to_group("grapple_hook")
	#hook_body.add_collision_exception_with(self)
	#
	#var first_seg = _create_segment()
	#first_seg.global_position = global_position + direction * 12
	#first_seg.linear_velocity = linear_velocity * 0.6 + direction * (GRAPPLE_SPEED * 0.3)
	#chain_segments.append(first_seg)
	#
	#grappling_hook_active = true
	#grapple_state = "shooting"
	#rope_length_target = 60.0
	#
	#if DEBUG_GRAPPLE_DETAILED:
		#print(root.log_string, "🔥 GRAPPLE FIRED (ultra-safe version)")
#
#
#func _create_segment() -> RigidBody2D:
	#var seg = RigidBody2D.new()
	#seg.name = "ChainSegment_" + str(chain_segments.size())
	#seg.gravity_scale = 0
	#seg.mass = SEGMENT_MASS
	#seg.linear_damp = 2.5
	#seg.angular_damp = 0.1
	#seg.collision_layer = 1
	#seg.collision_mask = 1 | 2
	#seg.z_index = 100
	#seg.custom_integrator = true
	#seg.can_sleep = false
	#seg.sleeping = false
	#
	## Прикрепляем скрипт с _integrate_forces
	#seg.set_script(load("res://resources/chain_segment.gd"))
	#seg.call_deferred("set", "player", self)
	#
	#rope_container.add_child(seg)
	#
	#var col = CollisionShape2D.new()
	#col.shape = CircleShape2D.new()
	#col.shape.radius = 2.0
	#seg.add_child(col)
	#
	#seg.add_to_group("grapple_hook")
	#seg.add_collision_exception_with(self)
#
	#if is_instance_valid(hook_body):
		#seg.add_collision_exception_with(hook_body)
		#hook_body.add_collision_exception_with(seg)
	#
	#
	#return seg
#
#
## ====================== MAIN UPDATE ======================
#func update_physical_grapple(delta: float):
	##if not grappling_hook_active or not is_instance_valid(hook_body):
		##if rope_visual: rope_visual.visible = false
		##return
	#
	#
	#if grapple_state == "shooting":
		#_check_hit()
	#
	#if grapple_state == "hooked":
		## Дополнительная защита: если тело за которое зацепились пропало (подобрали предмет / уничтожили тайлы),
		## сразу выходим из hooked, чтобы не падать и не оставаться в некорректном состоянии.
		#if not is_instance_valid(grapple_anchor_body) or grapple_anchor_body.is_queued_for_deletion():
			#detach_grapple()
		#else:
			#update_grapple_anchor()
	#
	#_extend_chain_if_needed(delta)
	##_enforce_hard_max_distances()
	#_enforce_chain_lengths(delta)
	#
	##update_rope_visual()
	#update_secondary_rope_visual()
	#update_hook_sprite_rotation()
		#
	#if Input.is_action_pressed("jump"):
		#retract_chain(delta)
	#retract_cooldown = max(0.0, retract_cooldown - delta)
	#
	#if grappling_hook_active and grapple_state != "hooked" and chain_segments.is_empty() and is_instance_valid(hook_body):
		#var dist_to_hook = global_position.distance_to(hook_body.global_position)
		#if dist_to_hook < AUTO_DETACH_DISTANCE:
			#detach_grapple()
			#if DEBUG_GRAPPLE_DETAILED:
				#print(root.log_string, "🔄 AUTO DETACH: hook returned close to player (dist=%.1f)" % dist_to_hook)
			#return
#
#
## ====================== ENFORCE + HARD SAFEGUARDS ======================
#func _enforce_chain_lengths(delta: float):
	#if not is_instance_valid(hook_body):
		#return
	#
	#
	#var bodies: Array[Node] = [self]
	#bodies.append_array(chain_segments)
	#bodies.append(hook_body)
	#
	#if DEBUG_GRAPPLE_DETAILED:
		#debug_print_chain_state("BEFORE enforce")
		#debug_log_applied_forces()
	#
	#for pass_num in range(4):
		#for iter in CONSTRAINT_ITERATIONS:
			#for i in range(bodies.size() - 1):
				#var a = bodies[i]
				#var b = bodies[i + 1]
				#if is_instance_valid(a) and is_instance_valid(b):
					#_apply_spring_between(a, b, delta)
		##_damp_lateral_curvature(bodies, delta)
	#
	## Жёсткая коррекция и лимит скорости
	##_hard_position_correction(bodies)
	##_enforce_hard_max_distances()
	##hook_body.linear_velocity *= 0.995 # заебал разбалтываться, ублюдок
	##_clamp_all_velocities(bodies)
	#
	#if DEBUG_GRAPPLE_DETAILED:
		#debug_print_chain_state("AFTER enforce")
#
#
#
#
#
#
## ====================== СТРОГОЕ ОГРАНИЧЕНИЕ ДЛИНЫ СЕГМЕНТОВ ======================
##func _enforce_hard_max_distances():
	##if not grappling_hook_active or not is_instance_valid(hook_body):
		##return
	##
	##var prev_pos: Vector2 = global_position  # игрок — нулевой узел
		##
	##var all_bodies: Array[Node] = [self]
	##all_bodies.append_array(chain_segments)
	##if is_instance_valid(hook_body):
		##all_bodies.append(hook_body)
	##
	##for i in range(1, all_bodies.size()):
		##var body = all_bodies[i]
		##if not is_instance_valid(body):
			##continue
		##
		### === ИСКЛЮЧЕНИЕ ДЛЯ ЗАЦЕПЛЕННОГО КРЮКА === 
		### === ИСКЛЮЧЕНИЕ ДЛЯ КРЮКА: телепортация только при достижении лимита сегментов ===
		##if body == hook_body and (grapple_state == "hooked" or chain_segments.size() < MAX_CHAIN_SEGMENTS):
				##prev_pos = body.global_position  # просто передаём актуальную позицию дальше (хотя крюк последний)
				##continue
		##
		##
		##var curr_pos: Vector2 = body.global_position
		##var dist = prev_pos.distance_to(curr_pos)
		##
		##if dist > 4 *  MAX_SEGMENT_DIST and _is_valid_float(dist) and dist > 1.0:
			##var dir = (curr_pos - prev_pos).normalized()
			##var target_pos = prev_pos + dir * 4 * MAX_SEGMENT_DIST
			##body.global_position = target_pos # Телепортируем ТОЛЬКО текущий узел к предыдущему
			##
			##
			### === ГАШЕНИЕ СКОРОСТИ (чтобы не растягивало сразу снова) ===
			##var vel: Vector2 = body.linear_velocity
			##var radial_vel = vel.dot(dir)
			##if radial_vel > 0.0:
				##vel -= dir * radial_vel * 0.95  # почти полностью убираем растяжение
			##body.linear_velocity = vel * 0.95  # общее торможение
			##
			##
			##curr_pos = target_pos # Теперь используем новую позицию для следующего звена
		##prev_pos = curr_pos # всегда обновляем prev_pos актуальной позицией текущего тела
#
#
#
#
#
#
#func _apply_spring_between(body_a: Node, body_b: Node, delta: float):
	#if not is_instance_valid(body_a) or not is_instance_valid(body_b):
		#return
	#
	#var pos_a = body_a.global_position if body_a != self else global_position
	#var pos_b = body_b.global_position if body_b != self else global_position
	#
	#if not _is_valid_vec2(pos_a) or not _is_valid_vec2(pos_b):
		#return
	#
	#var to_b = pos_b - pos_a
	#var dist = to_b.length()
	#if dist < 0.1 or not _is_valid_float(dist):
		#return
	#
	#var dir = to_b / dist
	#var vel_a = body_a.linear_velocity if body_a != self else linear_velocity
	#var vel_b = body_b.linear_velocity if body_b != self else linear_velocity
	#
	#
	#var rel_vel_vec = vel_b - vel_a
	#var rel_vel_axial = rel_vel_vec.dot(dir)   # только осевая скорость
	#var perp_component = rel_vel_vec - rel_vel_axial * dir
	#
	#var stretch = dist - SEGMENT_LENGTH
	#var total_force_vec: Vector2 = Vector2.ZERO
	#
	#var allowed_stretch = SEGMENT_LENGTH * 2
	##var stretch_force_coef = max(0.0,(abs(stretch)-allowed_stretch) / allowed_stretch)
	## Spring (натяжение)
	#
	##пространство между SEGMENT_LENGTH и SEGMENT_LENGTH/4 - безопасная зона с нулевым действием сил растяжения/сжатия
	##внутри этого пространства должно работать ТОЛЬКО дэмпфирование
	#
	##ослабление натяжения если тела сближаются - предотпращаем разгон
	#var tension_multiplier: float = 1.0
	#if rel_vel_axial <= 0.0:  # узлы сближаются → вдвое слабее
		#tension_multiplier = 0.5
	#
	#if stretch > allowed_stretch: 
		#var axial_force = stretch * ROPE_STIFFNESS # * tension_multiplier * stretch_force_coef
		#total_force_vec += dir * axial_force
	#
	## Repulsion (отталкивание при сильном сжатии)
	#if stretch < -SEGMENT_LENGTH/4 and rel_vel_axial < -SEGMENT_LENGTH/4:
		#if rel_vel_axial < 0.0:  # только когда сближаются
			#var brake_force = -rel_vel_axial * stretch * REPULSION_STIFFNESS
			#total_force_vec += dir * brake_force
	#
	#
	#
	#
	##Демпфирование — строго против моментальной (относительной) скорости
	#
	##больше не используется
	##var axial_damp = -rel_vel_axial * delta
	##var lateral_damp = -perp_component * LATERAL_DAMP_FACTOR * delta
	##var damping_vec = dir * axial_damp + lateral_damp
	#
	## Ограничение демпинга: импульс ≤ половины того, что нужно для гашения текущей относительной скорости
	##var rel_speed = rel_vel_vec.length()
	##if rel_speed > 0.01:
		##var max_damp_force_this_frame = (rel_speed * 0.5) / delta
		##damping_vec = damping_vec.limit_length(max_damp_force_this_frame)
	##
	##total_force_vec += damping_vec
	#
	#
	#
	#
	## Дополнительное демпфирование растяжения (особенно для хука)
	##if stretch > 0.0:
		##var separating_vel = max(0.0, rel_vel_axial)
		##var extra_stretch_damp = -separating_vel * stretch * STRETCH_DAMPING_COEFF
		##if is_instance_valid(hook_body) and (body_a == hook_body or body_b == hook_body):
			##extra_stretch_damp *= HOOK_DAMP_MULTIPLIER
			##total_force_vec += dir * extra_stretch_damp
	#
	## Ограничение импульса
	#var impulse = total_force_vec * delta
	#var current_max_impulse = MAX_IMPULSE
	##if body_a == hook_body or body_b == hook_body:
		##current_max_impulse = MAX_GRAPPLE_IMPULSE
	#impulse = impulse.limit_length(current_max_impulse)  # clamp как вектор
	#
	#
	#
	#
	## ====================== СУПЕР-ДИАГНОСТИКА (восстановлено из player_archive.gd) ======================
	#if DEBUG_GRAPPLE_DETAILED and Engine.get_physics_frames() % 5 == 0:
		#var link_type = "PLAYER↔SEG0" if (body_a == self or body_b == self) else "SEG↔SEG"
		#var total_force_mag = total_force_vec.length()
		#var impulse_mag = (total_force_vec * delta * 0.5).length()
		#print("🔥 %s | dist=%.1f | stretch=%.1f | tension=%.2f | brake=%.2f | total_force=%.2f | impulse≈%.2f" % [
			#link_type, dist, stretch,
			#(stretch * ROPE_STIFFNESS) if stretch > 0 else 0.0,
			#((-rel_vel_axial) * (-stretch) * REPULSION_STIFFNESS) if (stretch < 0 and rel_vel_axial < 0) else 0.0,
			##damping_vec.length(),
			#total_force_mag,
			#impulse_mag
		#])
	##
	#
	#
	## ====================== ПРИМЕНЕНИЕ СИЛ ======================
	#var force_a = impulse  * 0.5 # сила распределяется поровну на оба тела
	#var force_b = -impulse  * 0.5 # в противоположные стороны по действию
	#
	## Специальные исключения (игрок и хук обрабатываются отдельно)
	##if body_a == self or body_a == hook_body:
		##force_a = Vector2.ZERO
	##if body_b == self or body_b == hook_body:
		##force_b = Vector2.ZERO
	#
	## Применяем
	#if body_a == self:
		#apply_central_impulse(force_a)
	#else:
		#body_a.pending_impulse += force_a
		#body_a.linear_velocity *= 0.9999 #  мелкий дэмпинг + защита от нестабильности чисел
	#
	#if body_b == self:
		#apply_central_impulse(force_b)
	#else:
		#body_b.pending_impulse += force_b
		#body_b.linear_velocity *= 0.9999
#
#
#
#
#
#
#
#
##func _hard_position_correction(bodies: Array[Node]):
	##for i in range(bodies.size() - 1):
		##var a = bodies[i]
		##var b = bodies[i + 1]
		##if not is_instance_valid(a) or not is_instance_valid(b): continue
		##
		##var pa = a.global_position if a != self else global_position
		##var pb = b.global_position if b != self else global_position
		##var dist = pa.distance_to(pb)
		##if dist < 1.0 or not _is_valid_float(dist): continue
		##
		##var excess = dist - SEGMENT_LENGTH
		##if abs(excess) < 0.3: continue
		##
		##var dir = (pb - pa).normalized()
		##var correction = dir * excess * POSITION_CORRECTION_FACTOR
	##
	### ====================== ИСКЛЮЧЕНИЕ ДЛЯ ИГРОКА ======================
		##if a == self:
			##apply_central_impulse(correction * 0.005)
		##else:
			##a.pending_impulse += correction
		##
		##if b == self:
			##apply_central_impulse(-correction * 0.005)
		##elif b == hook_body:
			##b.pending_impulse += -correction * 10.0
		##else:
			##b.pending_impulse += -correction
		### ===================================================================
#
#
#
##func _clamp_all_velocities(bodies: Array[Node]):
	##for body in bodies:
		##if not is_instance_valid(body): continue
		##if body == self:
			##linear_velocity = linear_velocity.limit_length(MAX_SEGMENT_SPEED)
		##elif body == hook_body:
			##body.linear_velocity = body.linear_velocity.limit_length(MAX_SEGMENT_SPEED * 1.2) 
		##else:
			##body.linear_velocity = body.linear_velocity.limit_length(MAX_SEGMENT_SPEED)
#
#
#
## ====================== ТРЁХТОЧЕЧНОЕ ГАШЕНИЕ БОКОВОЙ СКОРОСТИ ======================
## Берёт каждую тройку узлов A-B-C и сильно гасит скорость центрального узла B,
## которая направлена перпендикулярно прямой A-C.
## Это очень эффективно убирает «хлыст» и боковые колебания верёвки.
#func _damp_lateral_curvature(bodies: Array[Node], delta: float):
	#if bodies.size() < 3:
		#return
	#
	#for i in range(1, bodies.size() - 1):           # центральный узел B
		#var A = bodies[i - 1]
		#var B = bodies[i]
		#var C = bodies[i + 1]
		#
		#if not is_instance_valid(A) or not is_instance_valid(B) or not is_instance_valid(C):
			#continue
		#
		#var pa = A.global_position if A != self else global_position
		#var pb = B.global_position if B != self else global_position
		#var pc = C.global_position if C != self else global_position
		#
		#if not _is_valid_vec2(pa) or not _is_valid_vec2(pb) or not _is_valid_vec2(pc):
			#continue
		#
		#var ac = pc - pa
		#if ac.length() < 2.0 or not _is_valid_float(ac.length()):   # слишком короткий отрезок — пропускаем
			#continue
		#
		#var dir_ac = ac / ac.length()
		#
		## Текущая скорость центрального узла B
		#var vel_b = B.linear_velocity if B != self else linear_velocity
		#
		## Разбиваем скорость B на параллельную и перпендикулярную компоненты относительно A-C
		#var vel_parallel = vel_b.dot(dir_ac) * dir_ac
		#var vel_perp     = vel_b - vel_parallel
		#if vel_perp.length() < 0.5:  # слишком маленькая — пропускаем
			#continue
		#
		### === ГЛАВНОЕ ГАШЕНИЕ ===
		##var damp_factor = min(LATERAL_DAMP_FACTOR * delta, 0.95) # max 95% за один кадр
		##var damp_impulse = -vel_perp * damp_factor
		##
		### Применяем импульс (с защитой от NaN)
		##if _is_valid_vec2(damp_impulse):
			##if B == self:
				##apply_central_impulse(damp_impulse)
			##else:
				##B.pending_impulse += damp_impulse
#
#
#
#
## ====================== ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ======================
#func _extend_chain_if_needed(delta: float):
	#if grapple_state == "idle" or not is_instance_valid(hook_body): return
	#if Input.is_action_pressed("jump"):
		#return
	#
	## Не создаём новые сегменты, если лимит уже достигнут
	#if chain_segments.size() >= MAX_CHAIN_SEGMENTS:
		#return
	#
	#var dist_to_next: float = 0.0
	#var next_body: Node = null
	#
	#
	#if chain_segments.is_empty():
		## Первый сегмент ещё не создан — смотрим на крюк
		#dist_to_next = global_position.distance_to(hook_body.global_position)
		#next_body = hook_body
	#else:
		## Уже есть сегменты — смотрим ТОЛЬКО на первый сегмент
		#var first_seg = chain_segments[0]
		#if not is_instance_valid(first_seg):
			#return
		#dist_to_next = global_position.distance_to(first_seg.global_position)
		#next_body = first_seg
	#
	#
	#
	#if dist_to_next > SEGMENT_LENGTH * 2.0 and _is_valid_float(dist_to_next):
		#var new_seg = _create_segment()
		#var t = 0.4
		#
		#new_seg.global_position = global_position.lerp(next_body.global_position, t)
		#
		#
		#
		#
		## === РАСПРЕДЕЛЁННОЕ ГАШЕНИЕ ПО ВСЕЙ ЦЕПИ ===
		#var total_mass = mass  # игрок
		#for seg in chain_segments:
			#if is_instance_valid(seg):
				#total_mass += seg.mass
		#if is_instance_valid(hook_body):
			#total_mass += hook_body.mass
		#
		#var velocity_loss = 0.45  # сколько % скорости теряем на новый сегмент
		#
		## Гасим игрока
		#linear_velocity *= (1.0 - velocity_loss * (mass / total_mass))
		#
		## Гасим все существующие сегменты
		#for seg in chain_segments:
			#if is_instance_valid(seg):
				#seg.linear_velocity *= (1.0 - velocity_loss * (seg.mass / total_mass))
		#
		## Гасим крюк
		#if is_instance_valid(hook_body):
			#hook_body.linear_velocity *= (1.0 - velocity_loss * (hook_body.mass / total_mass))
		 #
		#
		#
		#
		#
		##новый сегмент получает часть кинетической энергии от других тел
		#if chain_segments.is_empty():
			#new_seg.linear_velocity = linear_velocity + hook_body.linear_velocity * 0.5
			##тела, передавшие энергию новому сегменту, должны потерять эту часть энергии
			#next_body.linear_velocity -= next_body.linear_velocity * 0.1
		#else:
			#new_seg.linear_velocity = linear_velocity + chain_segments[0].linear_velocity * 0.5
			#next_body.linear_velocity -= next_body.linear_velocity * 0.6 # сегмент теряет слегка больше, чем передает
		#
		 #
		#
		#chain_segments.push_front(new_seg) #новый сегмент между игроком и уже старым первым сегментом должен быть в начале массика, чтобы перенимать на себя роль первого
		#rope_length_target += SEGMENT_LENGTH
#
#
#func retract_chain(delta: float):
	#if retract_cooldown > 0.0 or chain_segments.is_empty():
		#return
	#
	#var pull_strength = 2000.0
	#
	#if not chain_segments.is_empty():
		#var first_seg = chain_segments[0]
		#if not is_instance_valid(first_seg):
			#return
		#
		#var dist = global_position.distance_to(first_seg.global_position)
		#
		#if dist > SEGMENT_LENGTH:
			#var pull_dir = (first_seg.global_position - global_position).normalized()
			## Тянем обе стороны
			#apply_central_impulse(pull_dir * pull_strength * delta)      # игрок → цепь
			#first_seg.linear_velocity = first_seg.linear_velocity * 0.5 # гасим сегмент чтоб он не болтался вокруг игрока
			#first_seg.apply_central_impulse(-pull_dir * pull_strength * 2 * delta) # цепь → игрок
			#
			#
		## Удаляем сегмент даже если он остался один
		#if dist < SEGMENT_LENGTH * 1.5:
			#first_seg.queue_free()
			#chain_segments.pop_front()
			#retract_cooldown = RETRACT_INTERVAL
			#rope_length_target = max(rope_length_target - SEGMENT_LENGTH, SEGMENT_LENGTH)
	#
	## === СЛУЧАЙ 2: Нет сегментов — прямое соединение игрок ↔ hook ===
	#elif is_instance_valid(hook_body):
		#var dist = global_position.distance_to(hook_body.global_position)
		#if dist > 28.0:
			#var pull_dir = (hook_body.global_position - global_position).normalized()
			#apply_central_impulse(pull_dir * pull_strength * 1.35 * delta)
			#hook_body.apply_central_impulse(-pull_dir * pull_strength * 0.9 * delta)
			#
			## Если совсем близко — полностью убираем grapple
			#if dist < 48.0:
				#detach_grapple()
				#return
		#
		#retract_cooldown = RETRACT_INTERVAL * 0.6
#
#
#
#
#
#func _check_hit():
	#if not is_instance_valid(hook_body) or grapple_state != "shooting":
		#return
	#
	#var space_state = get_world_2d().direct_space_state
	#
	## === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
	## Фиксированный радиус 36px. На высокой скорости крюк проскакивал мимо мелких целей.
	#
	## === НОВАЯ ВЕРСИЯ ===
	## Динамический радиус + дополнительный raycast вперёд для быстрых крюков.
	#var speed = hook_body.linear_velocity.length()
	#var base_radius = 28.0
	#var speed_bonus = clamp(speed / 800.0, 0.0, 2.5)   # чем быстрее — тем больше "зона захвата"
	#var detect_radius = base_radius + speed_bonus * 22.0
	#
	#var detect_shape = CircleShape2D.new()
	#detect_shape.radius = detect_radius
	#
	#var query = PhysicsShapeQueryParameters2D.new()
	#query.shape = detect_shape
	#query.transform = hook_body.global_transform
	#query.collision_mask = 1 | 2
	#query.exclude = [self.get_rid()]
	#for seg in chain_segments:
		#if is_instance_valid(seg):
			#query.exclude.append(seg.get_rid())
	#
	#var results = space_state.intersect_shape(query, 4)
	#
	#for result in results:
		#var collider = result.collider
		#if collider is RigidBody2D and collider != self and not collider.is_in_group("grapple_hook"):
			#hook_to_body(collider, hook_body.global_position)
			#return
	#
	## Дополнительный "протыкающий" луч для очень быстрых и маленьких целей
	#if speed > 600.0:
		#var ray_query = PhysicsRayQueryParameters2D.new()
		#ray_query.from = hook_body.global_position
		#ray_query.to = hook_body.global_position + hook_body.linear_velocity.normalized() * min(speed * 0.012, 120.0)
		#ray_query.collision_mask = 1 | 2
		#ray_query.exclude = [self.get_rid()]
		#
		#var ray_result = space_state.intersect_ray(ray_query)
		#if ray_result and ray_result.collider is RigidBody2D:
			#var c = ray_result.collider
			#if not c.is_in_group("grapple_hook") and (c.is_in_group("rigid_bodies") or c.is_in_group("items") or c.is_in_group("mobs")):
				#hook_to_body(c, ray_result.position)
#
	## === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
	## Только один центральный луч. При касании под углом или по углам/рёбрам крюк часто отскакивал без зацепления.
#
	## === НОВАЯ ВЕРСИЯ ===
	## Два дополнительных луча под углом ±28° к направлению движения — лучше ловит касательные и угловые попадания.
	#if speed > 450.0:
		#var vel_dir = hook_body.linear_velocity.normalized()
		#var angle_offset = 0.49  # ~28 градусов в радианах
		#
		#for sign in [-1.0, 1.0]:
			#var angled_dir = vel_dir.rotated(sign * angle_offset)
			#var angled_query = PhysicsRayQueryParameters2D.new()
			#angled_query.from = hook_body.global_position
			#angled_query.to = hook_body.global_position + angled_dir * min(speed * 0.011, 95.0)
			#angled_query.collision_mask = 1 | 2
			#angled_query.exclude = [self.get_rid()]
			#
			#var angled_result = space_state.intersect_ray(angled_query)
			#if angled_result and angled_result.collider is RigidBody2D:
				#var c = angled_result.collider
				#if not c.is_in_group("grapple_hook") and (c.is_in_group("rigid_bodies") or c.is_in_group("items") or c.is_in_group("mobs")):
					#hook_to_body(c, angled_result.position)
					#return
#
## === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
## Зацепление происходило только из _check_hit() через intersect_shape
#
## === НОВАЯ ВЕРСИЯ ===
## Новый вход для зацепления — по реальному контакту из цепочки (вызывается из chain_segment.gd)
#func _on_grapple_contact(body: RigidBody2D, contact_pos: Vector2):
	#if grapple_state != "shooting" or not is_instance_valid(hook_body):
		#return
	#if not body or not is_instance_valid(body):
		#return
	#if grapple_anchor_body != null:
		#return   # уже зацеплены
	#
	## Пока просто используем существующую логику зацепления
	#hook_to_body(body, contact_pos)
#
#func hook_to_body(body: RigidBody2D, hit_point: Vector2):
	#grapple_state = "hooked"
	#grapple_anchor_body = body
	#grapple_anchor_local_pos = body.to_local(hit_point)
	#rope_length_target = global_position.distance_to(hit_point) + 8.0   # небольшой запас, чтобы не было мгновенного рывка
	#
	#grapple_capture_timer = 0.18   # 180мс "мягкого" захвата — сильно снижаем передачу силы в первые кадры
	#grapple_hooked_rest_dist = 0.0   # сбросим, чтобы заново замерить после нового захвата
#
	## Фиксируем угол поворота крюка относительно тела в момент зацепа
	#if is_instance_valid(hook_body) and is_instance_valid(body):
		#grapple_hook_relative_rotation = hook_body.rotation - body.rotation
	#
	## === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
	## При зацеплении не гасили скорость крюка → он мог отлететь или дёргаться
	#
	## === НОВАЯ ВЕРСИЯ ===
	## При захвате лёгких предметов не трогаем их скорость через крюк вообще.
	## Просто жёстко гасим сам крюк.
	#if is_instance_valid(hook_body):
		#hook_body.linear_velocity *= 0.08
		#hook_body.angular_velocity *= 0.05
	#
	#if is_instance_valid(hook_body):
		#hook_body.collision_layer = 1
		#hook_body.collision_mask = 1 | 2
	#
	#print(root.log_string, "GRAPPLE: hooked (physics attempt) at local pos ", grapple_anchor_local_pos, " on ", body.name)
#
#
#
#func update_grapple_anchor():
	#
	## === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
	## Просто возвращались из функции, если тело пропадало.
	## Из-за этого состояние оставалось "hooked" с мёртвой ссылкой.
	#
	## === НОВАЯ ВЕРСИЯ ===
	## Проверяем, что тело, за которое зацепились, всё ещё существует.
	## Если предмет подобрали или тайловое тело уничтожили — выходим из hooked.
	#if grapple_state != "hooked" or not is_instance_valid(hook_body):
		#return
	#
	#if not is_instance_valid(grapple_anchor_body) or grapple_anchor_body.is_queued_for_deletion():
		#detach_grapple()
		#return
	#
	#grapple_capture_timer = max(0.0, grapple_capture_timer - get_physics_process_delta_time())
	#
	#var target_pos = grapple_anchor_body.to_global(grapple_anchor_local_pos)
	## === Проверка существования коллизии на точке зацепа ===
	## Для тайловых тел приоритет отдаём прямой проверке по тайлам (гораздо точнее физического запроса).
	## Для обычных предметов такую проверку не делаем вообще (из-за возможной неточности точки зацепа на скорости).
	#if grapple_capture_timer <= 0.0 and not grapple_anchor_body.is_in_group("items"):
		#var has_collision := true
		#
		#if grapple_anchor_body.has_method("has_collision_at_world_position"):
			## Для тайловых тел — точная проверка по тайлам + небольшой радиус (8px),
			## чтобы не отваливаться при копании рядом с точкой зацепа.
			#has_collision = grapple_anchor_body.has_collision_at_world_position(target_pos, 8.0)
		#elif Engine.get_physics_frames() % 6 == 0:
			## Для прочих тел — физический запрос (реже)
			#has_collision = _attachment_point_has_collision(target_pos, 8.0)
		#
		#if not has_collision:
			#detach_grapple()
			#return
	#
	#
	#
	#
	## Жёсткая фиксация — крюк больше не физическое тело, а точка на цели
	#hook_body.global_position = target_pos
	#hook_body.linear_velocity = grapple_anchor_body.linear_velocity if grapple_anchor_body is RigidBody2D else Vector2.ZERO
	#
	## === Жёсткая фиксация угла крюка ===
	## Угол фиксируется относительно тела в момент зацепа и поддерживается.
	#if is_instance_valid(grapple_anchor_body):
		#var desired_rotation = grapple_anchor_body.rotation + grapple_hook_relative_rotation
		#hook_body.rotation = desired_rotation
		#hook_body.angular_velocity = 0.0
		#
		#if is_instance_valid(hook_sprite):
			#hook_sprite.rotation = 0.0   # спрайт выровнен относительно тела
	#
	## === ПРЯМАЯ ПЕРЕДАЧА СИЛЫ С КРЮКА НА ТЕЛО ===
	#if is_instance_valid(hook_body) and "pending_impulse" in hook_body:
		#var force_on_hook = hook_body.pending_impulse
		#if force_on_hook.length_squared() > 0.01:
			#if grapple_anchor_body is RigidBody2D:
				#grapple_anchor_body.apply_impulse(force_on_hook, grapple_anchor_local_pos)
			## Сбрасываем, чтобы крюк не получал эту силу (он и так жёстко зафиксирован)
			#hook_body.pending_impulse = Vector2.ZERO
	#
	## === Передача натяжения троса (fallback / дополнительная модель) ===
	#var last_point = global_position
	#if chain_segments.size() > 0 and is_instance_valid(chain_segments[-1]):
		#last_point = chain_segments[-1].global_position
	#
	#var to_hook = target_pos - last_point
	#var dist = to_hook.length()
	#
	#var tension_dir = to_hook / max(dist, 0.001)   # вдоль верёвки, от узла к точке зацепа на теле
	#
	## Фиксируем rest distance один раз, когда capture grace period заканчивается
	#if grapple_capture_timer <= 0.0 and grapple_hooked_rest_dist <= 0.01:
		#grapple_hooked_rest_dist = dist
	#
	#var rest = max(grapple_hooked_rest_dist, SEGMENT_LENGTH)
	#var stretch = max(0.0, dist - rest)
	#
	#var tension = stretch * 16.0
	#
	## Усиливаем только при реальном активном отлёте
	#var rel_vel = (grapple_anchor_body.linear_velocity - linear_velocity).dot(tension_dir) if grapple_anchor_body is RigidBody2D else 0.0
	#if rel_vel < -25.0:
		#tension += abs(rel_vel) * 0.6
	#
	#var impulse = tension_dir * tension
	#
	#var scaled_impulse := Vector2.ZERO
	#if grapple_anchor_body is RigidBody2D:
		#var target_mass = max(grapple_anchor_body.mass, 1.0)
		#
		## Для лёгких предметов сильно снижаем передаваемую силу, чтобы не разгоняло
		#var mass_factor = clamp(180.0 / target_mass, 0.12, 1.6)
		#scaled_impulse = impulse * mass_factor
		#
		## Ограничение по "максимальному ускорению" для очень лёгких объектов
		#var max_accel = 1000.0
		#var max_imp_for_mass = max_accel * target_mass * 0.1
		#scaled_impulse = scaled_impulse.limit_length(max_imp_for_mass)
		#
		## В первые ~0.18с после захвата — сильно режем силу (главная защита от разгона предметов)
		#if grapple_capture_timer > 0.0:
			#scaled_impulse *= 0.1   # почти без рывка в момент захвата
		#
		### === ЛОГИРОВАНИЕ СКОРОСТИ КРЮКА ПОСЛЕ ЗАХВАТА ===
		##if  Engine.get_physics_frames() % 4 == 0:
			##var hook_spd = hook_body.linear_velocity.length()
			##var target_spd = grapple_anchor_body.linear_velocity.length()
			##print(root.log_string, "GRAPPLE [HOOKED] hook_spd=%.1f | target_spd=%.1f | impulse=%.1f | capture_timer=%.2f" % [
				##hook_spd, target_spd, scaled_impulse.length(), grapple_capture_timer
			##])
		##
		## Сила в точку зацепления
		#grapple_anchor_body.apply_impulse(-scaled_impulse, grapple_anchor_local_pos)
#
#
## === Проверка коллизии на точке зацепа ===
## Используется в первую очередь для тайловых тел: тело может оставаться живым,
## но коллизия в конкретной точке (где был зацеп) может исчезнуть после выкапывания тайлов.
#func _attachment_point_has_collision(world_pos: Vector2, radius: float = 8.0) -> bool:
	#if not is_instance_valid(grapple_anchor_body):
		#return false
	#
	#var space_state = get_world_2d().direct_space_state
	#
	## Радиус 6 по умолчанию — небольшой запас на неточность точки зацепа
	#var shape = CircleShape2D.new()
	#shape.radius = radius
	#
	#var query = PhysicsShapeQueryParameters2D.new()
	#query.shape = shape
	#query.transform = Transform2D(0.0, world_pos)
	#query.collide_with_bodies = true
	#query.exclude = [self.get_rid(), hook_body.get_rid() if is_instance_valid(hook_body) else RID()]
	#
	#var results = space_state.intersect_shape(query, 6)
	#
	#for res in results:
		#if res.collider == grapple_anchor_body:
			#return true
	#
	#return false
#
#
#func detach_grapple():
	#grappling_hook_active = false
	#grapple_state = "idle"
	#grapple_anchor_body = null
	#grapple_anchor_local_pos = Vector2.ZERO
	#grapple_capture_timer = 0.0
	#grapple_hooked_rest_dist = 0.0
	#grapple_hook_relative_rotation = 0.0
	#
	#for seg in chain_segments:
		#if is_instance_valid(seg): seg.queue_free()
	#chain_segments.clear()
	#
	#if is_instance_valid(hook_body):
		#hook_body.queue_free()
	#hook_body = null
	#
	##if rope_visual:
		##rope_visual.clear_points()
		##rope_visual.visible = false
	#
	#if secondary_rope_visual:
		#secondary_rope_visual.clear_points()
		#secondary_rope_visual.visible = false
	#
	#hook_sprite = null
#
##func update_rope_visual():
	##if not rope_visual or not is_instance_valid(hook_body): 
		##if rope_visual: rope_visual.visible = false
		##return
	##
	##rope_visual.visible = true
	##rope_visual.clear_points()
	##
	### Теперь Line2D находится в мировом пространстве → используем to_local относительно него
	##rope_visual.add_point(rope_visual.to_local(global_position))
	##for seg in chain_segments:
		##if is_instance_valid(seg):
			##rope_visual.add_point(rope_visual.to_local(seg.global_position))
	##rope_visual.add_point(rope_visual.to_local(hook_body.global_position))
	##
	##var total_dist = global_position.distance_to(hook_body.global_position)
	##rope_visual.width = 2.0 * clamp(total_dist / (rope_length_target if rope_length_target > 0 else 100.0), 0.1, 1.2)
#
#
#
#func update_secondary_rope_visual():
	#if not secondary_rope_visual or not grappling_hook_active or not is_instance_valid(hook_body):
		#if secondary_rope_visual:
			#secondary_rope_visual.visible = false
		#return
	#
	#secondary_rope_visual.visible = true
	#secondary_rope_visual.clear_points()
	#
	## Контрольные точки теперь в мировом пространстве
	#var control_points: Array[Vector2] = [secondary_rope_visual.to_local(global_position)]
	#
	#for seg in chain_segments:
		#if is_instance_valid(seg):
			#control_points.append(secondary_rope_visual.to_local(seg.global_position))
	#
	#if is_instance_valid(hook_body):
		#control_points.append(secondary_rope_visual.to_local(hook_body.global_position))
	#
	#if control_points.size() < 2:
		#return
	#
	## === Catmull-Rom spline (остальной код без изменений) ===
	#var smooth_points: Array[Vector2] = []
	#const STEPS_PER_SEGMENT = 6
	#const ROPE_SPLINE_TENSION: float = 0.01
	#
	#for i in range(control_points.size() - 1):
		#var p0 = control_points[max(0, i - 1)]
		#var p1 = control_points[i]
		#var p2 = control_points[i + 1]
		#var p3 = control_points[min(control_points.size() - 1, i + 2)]
		#
		#for step in range(STEPS_PER_SEGMENT + 1):
			#var t = float(step) / STEPS_PER_SEGMENT
			#var t2 = t * t
			#var t3 = t2 * t
			#
			#var pos = 0.5 * (
				#(2.0 * p1) +
				#(-p0 + p2) * t +
				#(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				#(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			#)
			#pos = p1.lerp(pos, 1.0 - ROPE_SPLINE_TENSION)
			#smooth_points.append(pos)
	#
	#if smooth_points.size() > 0:
		#smooth_points[-1] = control_points[-1]
	#
	#for p in smooth_points:
		#secondary_rope_visual.add_point(p)
	#
	#var total_dist = global_position.distance_to(hook_body.global_position)
	## Значительно уменьшили толщину троса (было 3.1)
	#secondary_rope_visual.width = 0.75 * clamp(total_dist / max(rope_length_target, 80.0), 0.5, 0.95)
#
#
#func update_hook_sprite_rotation():
	#if not is_instance_valid(hook_sprite) or not is_instance_valid(hook_body):
		#return
	#
	#if not grappling_hook_active:
		#hook_sprite.rotation = 0
		#return
	#
	#if grapple_state == "shooting":
		## При выстреле спрайт смотрит строго по направлению движения крюка
		#if hook_body.linear_velocity.length() > 5.0:
			#hook_sprite.rotation = hook_body.linear_velocity.angle()
	#
	#elif grapple_state == "hooked":
		## При зацепе ориентацией управляет update_grapple_anchor (и тело, и спрайт)
		## Здесь ничего не трогаем, чтобы не было конфликта
		#pass
	#
	#else:
		## Свободное состояние — болтается по текущему физическому повороту крюка
		#hook_sprite.rotation = hook_body.rotation
#
#
#
#
#
## ====================== ДЕБАГ ======================
#func debug_print_chain_state(prefix: String = ""):
	#if not DEBUG_GRAPPLE_DETAILED:
		#return
	#
	#var frame = Engine.get_physics_frames()
	#print(root.log_string + "🔍 GRAPPLE DEBUG [F" + str(frame) + "] " + prefix)
	#
	#if not is_instance_valid(hook_body):
		#print("  → Hook body invalid!")
		#return
	#
	#print("  → State: " + grapple_state + " | Segments: " + str(chain_segments.size()))
	#
	#var bodies: Array[Node] = [self]
	#bodies.append_array(chain_segments)
	#bodies.append(hook_body)
	#
	#for i in range(bodies.size() - 1):
		#var a = bodies[i]
		#var b = bodies[i + 1]
		#if not is_instance_valid(a) or not is_instance_valid(b):
			#print("  → [" + str(i) + "→" + str(i+1) + "] INVALID BODY!")
			#continue
		#
		#var pos_a = a.global_position if a != self else global_position
		#var pos_b = b.global_position if b != self else global_position
		#var dist = pos_a.distance_to(pos_b)
		#
		#var status = ""
		#if not _is_valid_float(dist):
			#status = " 🔥 NAN/INF!"
		#elif dist > MAX_SEGMENT_DIST + 2:
			#status = " 🔥 СЛИШКОМ ДАЛЕКО!"
		#elif dist < MIN_SEGMENT_DIST - 1:
			#status = " 💥 СЛИШКОМ БЛИЗКО!"
		#elif abs(dist - SEGMENT_LENGTH) > 4:
			#status = " ⚠️  deviation"
		#
		#print("    [" + str(i) + "→" + str(i+1) + "] dist = " + str(dist) + status)
	#
	#print("  ─────────────────────────────────────────────")
#
#
#
#
#
## ====================== ДЕБАГ СИЛ (запрос к движку) ======================
#func debug_log_applied_forces():
	#if not DEBUG_GRAPPLE_DETAILED or Engine.get_physics_frames() % 1 != 0:
		#return
	#
	#var bodies: Array[Node] = [self]
	#bodies.append_array(chain_segments)
	#if is_instance_valid(hook_body):
		#bodies.append(hook_body)
	#
	#print("🔧 FORCES DEBUG [F" + str(Engine.get_physics_frames()) + "]")
	#for i in range(bodies.size()):
		#var body = bodies[i]
		#if not is_instance_valid(body):
			#continue
		#var pos = body.global_position if body != self else global_position
		#var vel = body.linear_velocity if body != self else linear_velocity
		#print("  [%d] %s | pos=%.1f,%.1f | vel=%.1f,%.1f" % [
			#i, body.name if body != self else "PLAYER",
			#pos.x, pos.y, vel.x, vel.y
		#])


###____________________КОНЕЦ СКРИПТА____________________###
