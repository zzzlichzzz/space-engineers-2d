### СКРИПТ camera_2d.gd 

extends Camera2D

# Ссылка на персонажа
@export var target: Node2D = null
@onready var game_world_scene = get_parent()

@onready var root = Global.root
@onready var screen_size = DisplayServer.window_get_size()


@export var follow_speed: float = 0.4  # Коэффициент пропорциональности скорости (меньше — плавнее)
@export var rotation_speed: float = 0.05
@export var prediction_time: float = 5.0
@export var max_acceleration: float = 1000.0  # Максимальное ускорение камеры (пикселей/с²)
@export var friction: float = 0.2  # Коэффициент затухания инерции
@export var comfort_zone = 200.0  # Радиус зоны комфорта в пикселях: внутри неё камера движется медленно


@export var min_zoom: float = 0.5  # Минимальный масштаб
@export var max_zoom: float = 1.5  # Максимальный масштаб
@export var zoom_speed: float =0.1  # Скорость изменения масштаба
@export var zoom_acceleration_factor: float = 0.00005  # Влияние ускорения на масштаб
var target_zoom: float = 1.0  # Целевой масштаб
var current_zoom_velocity: float = 0.0  # Скорость изменения масштаба
var velocity: Vector2 = Vector2.ZERO  # Скорость камеры
var last_target_pos: Vector2 = Vector2.ZERO  # Последняя известная позиция игрока

var offset_history: Array[Vector2] = []
@export var history_size: int = 30


var last_position: Vector2 = Vector2.ZERO
var last_rotation: float = 0.0
var last_zoom: Vector2 = Vector2.ONE
var last_offset: Vector2 = Vector2.ZERO

var _force_position_snap: bool = false   # используется для мгновенного центрирования при телепорте игрока (посадка/выход из кресла)

#
#
#
#
#
func _ready() :
	ignore_rotation = false
	screen_size = DisplayServer.window_get_size()
	comfort_zone = screen_size.x / 16
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	#anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	#drag_horizontal_enabled = true
	#drag_vertical_enabled = true
	#drag_left_margin = 0.1
	#drag_right_margin = 0.1
	#drag_top_margin = 0.1
	#drag_bottom_margin = 0.1
	
	
	if game_world_scene and game_world_scene.has_signal("player_spawned"):
		game_world_scene.connect("player_spawned", Callable(self, "_on_world_ready"))
		#print("Camera2D: _ready: Подключён сигнал player_spawned")
	else:
		print(root.log_string, "Camera2D: _ready: Ошибка — не удалось найти game_world_scene или сигнал player_spawned")
	zoom = Vector2(target_zoom, target_zoom)


	last_position = global_position
	last_rotation = rotation
	last_zoom = zoom
	last_offset = offset




func _physics_process(delta):
	#print(root.log_string, "camera_2d: update_position: camera position check 1:   ", global_position)
	if target and is_instance_valid(target):
		
		update_position(delta)
		#print(root.log_string, "camera_2d: update_position: camera position check11:   ", global_position)
		update_zoom(delta)
		#print(root.log_string, "camera_2d: update_position: camera position check12:   ", global_position)
		
		
		
		## --- Проверка изменения позиции и логирование стека вызовов ---
		#var changed = false
		#
		#if global_position != last_position:
			#print(root.log_string, "Позиция камеры изменилась! Новая: ", global_position)
			#changed = true
			#
		##if rotation != last_rotation:
			##print(root.log_string, "Rotation изменился! Новый: ", rotation)
			##changed = true
		#if zoom != last_zoom:
			#print(root.log_string, "Zoom изменился! Новый: ", zoom)
			#changed = true
		#if offset != last_offset:
			#print(root.log_string, "Offset изменился! Новый: ", offset)
			#changed = true
		#
		#if changed:
			#var stack = get_stack()
			#print(root.log_string, "Стек вызовов при изменении: ", stack)
		#
		#last_position = global_position 
		#last_rotation = rotation
		#last_zoom = zoom
		#last_offset = offset
	
	
	else:
		print(root.log_string, "Camera2D: _physics_process: Цель не установлена или недействительна")
		
	


func update_position(delta):
	
	if not target or not is_instance_valid(target):
		return

	# Принудительный снап позиции (используется при посадке/выходе из кресла)
	# Делаем это в начале update_position, чтобы перекрыть все лерп/предсказания в этом кадре.
	if _force_position_snap:
		global_position = target.global_position
		_force_position_snap = false
		# rotation не трогаем — камера продолжит плавно доворачиваться по target_rotation
		# Обновляем last_target_pos, чтобы в следующем кадре не было рывка
		last_target_pos = target.global_position
		velocity = Vector2.ZERO
		offset_history.clear()
		return   # выходим, чтобы не применять обычную логику сглаживания в этом кадре

	#print(root.log_string, "camera_2d: update_position: camera position check 2:   ", global_position)
	# поворот относительно фактического поворота игрока
	var desired_rotation = target.target_rotation
	rotation = lerp_angle(rotation, desired_rotation, rotation_speed)
	
	#print(root.log_string, "camera_2d: update_position: camera position check 3:   ", global_position)
	
	var effective_velocity: Vector2 = target.linear_velocity
	if target.has_method("get_effective_linear_velocity"):
		effective_velocity = target.get_effective_linear_velocity()
	
	var predicted_target_pos = target.global_position + effective_velocity * prediction_time * delta
	var desired_position = predicted_target_pos
	var current_offset = desired_position - global_position
	
	
	
	#print(root.log_string, "camera_2d: update_position: camera position check 4:   ", global_position)
	offset_history.append(current_offset)
	if offset_history.size() > history_size:
		offset_history.pop_front()
	
	#print(root.log_string, "camera_2d: update_position: camera position check 5:   ", global_position)
	var average_offset = Vector2.ZERO
	if offset_history.size() > 0:
		for off in offset_history:
			average_offset += off
		average_offset /= offset_history.size()
	
	var direction = average_offset
	var distance = direction.length()
	
	#print(root.log_string, "camera_2d: update_position: camera position check 6:   ", global_position)
	if distance >= 2 * screen_size.x or distance >= 2*screen_size.y:
		global_position = target.global_position
		velocity = Vector2.ZERO
		offset_history.clear()
	
	#print(root.log_string, "camera_2d: update_position: camera position check 7:   ", global_position)
	# Адаптивная скорость следования, увеличивается плавно при превышении зоны комфорта
	var adaptive_follow_speed = follow_speed
	if distance > comfort_zone:
		# Плавное увеличение скорости для догонки (пропорционально превышению)
		var overshoot_factor = (distance - comfort_zone) / comfort_zone
		adaptive_follow_speed += follow_speed * overshoot_factor # Добавляем прирост, чтобы камера быстрее догоняла
		if adaptive_follow_speed < 0.1:
			adaptive_follow_speed = adaptive_follow_speed / 1.1
	global_position = global_position.lerp(desired_position, adaptive_follow_speed)
	#print(root.log_string, "camera_2d: update_position: camera position check 8:   ", global_position)
	last_target_pos = target.global_position
	update_target_zoom(effective_velocity)
	
	#print(root.log_string, "camera_2d: update_position: camera position: ", global_position, ", target position: ", target.global_position, ", camera rotation: ", rotation, ", target linear velocity: ", target.linear_velocity)


# Жёсткий снап позиции камеры через viewport.
# Полностью обнуляет инерцию и напрямую задаёт трансформ вьюпорта,
# чтобы в следующем кадре камера уже держала персонажа ровно в центре без сглаживания.
func hard_snap_position_to_target():
	if not target or not is_instance_valid(target):
		return

	var vp = get_viewport()
	if not vp:
		return

	# Полностью сбрасываем всю внутреннюю инерцию камеры
	velocity = Vector2.ZERO
	offset_history.clear()
	last_target_pos = target.global_position
	_force_position_snap = false

	# Прямой контроль трансформа вьюпорта — это самый надёжный способ
	# мгновенно центрировать камеру без остаточного сглаживания.
	var xform = vp.canvas_transform
	xform.origin = target.global_position
	vp.canvas_transform = xform

	# Синхронизируем позицию самой Camera2D ноды
	global_position = target.global_position
	force_update_transform()


# Мгновенно центрирует камеру по позиции цели (без затрагивания поворота).
# Используется при резких телепортах игрока (посадка/выход из кресла пилота).
func snap_position_to_target():
	if not target or not is_instance_valid(target):
		return
	
	global_position = target.global_position
	velocity = Vector2.ZERO
	offset_history.clear()
	last_target_pos = target.global_position
	_force_position_snap = true
	force_update_transform()


func update_zoom(delta):
	# Плавное изменение масштаба к целевому значению
	var current_zoom = zoom.x  # Текущий масштаб (берем x, так как x и y одинаковы)
	var zoom_difference = target_zoom - current_zoom
	var adaptive_zoom_speed = zoom_speed * (1.0 + abs(zoom_difference))
	var zoom_acceleration = zoom_difference * adaptive_zoom_speed
	#print(root.log_string, "camera_2d: update_position: camera position check 9:   ", global_position)
	# Добавляем инерцию к изменению масштаба
	current_zoom_velocity += zoom_acceleration * delta
	current_zoom_velocity = clamp(current_zoom_velocity, -zoom_speed, zoom_speed)
	current_zoom_velocity *= (1.0 - friction * delta) # Применяем затухание к скорости масштабирования
	#eprint(root.log_string, "camera_2d: update_position: camera position check10:   ", global_position)
	# Обновляем масштаб
	current_zoom += current_zoom_velocity * delta
	current_zoom = clamp(current_zoom, min_zoom, max_zoom)
	zoom = Vector2(current_zoom, current_zoom)




func update_target_zoom(target_velocity: Vector2):
	# Учитываем направление ускорения относительно направления к игроку
	var speed = target_velocity.length()
	var speed_factor = speed / comfort_zone
	target_zoom = clamp(lerp(1.0, min_zoom, speed_factor), min_zoom, max_zoom)




func _on_world_ready(player_instance: Node2D):
	#print("Camera2D report: Получен сигнал player_spawned")
	target = player_instance  # Устанавливаем персонажа как цель
	if target:
		global_position = target.global_position
		last_target_pos = global_position
		velocity = Vector2.ZERO
		#print("Camera2D report: Цель слежения установлена: ", target, " начальная позиция: ", global_position)
	else:
		print(root.log_string, "Camera2D: _on_world_ready: Ошибка при установке цели")
	
###____________________КОНЕЦ СКРИПТА____________________###
