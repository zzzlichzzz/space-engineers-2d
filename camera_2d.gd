### СКРИПТ camera_2d.gd 

extends Camera2D

# Ссылка на персонажа
@export var target: Node2D = null
@onready var game_world_scene = get_parent()

@onready var root = Global.root
@onready var screen_size = DisplayServer.window_get_size()


@export var follow_speed: float = 0.05  # Коэффициент пропорциональности скорости (меньше — плавнее)
@export var rotation_speed: float = 0.05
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


#
#
#
#
#
func _ready() :
	ignore_rotation = false
	screen_size = DisplayServer.window_get_size()
	comfort_zone = screen_size.x / 4
	
	if game_world_scene and game_world_scene.has_signal("player_spawned"):
		game_world_scene.connect("player_spawned", Callable(self, "_on_world_ready"))
		#print("Camera2D: _ready: Подключён сигнал player_spawned")
	else:
		print(root.log_string, "Camera2D: _ready: Ошибка — не удалось найти game_world_scene или сигнал player_spawned")	
	zoom = Vector2(target_zoom, target_zoom)


func _physics_process(delta):
	if target and is_instance_valid(target):
		update_position(delta)
		update_zoom(delta)
		update_rotation(delta)
	else:
		print(root.log_string, "Camera2D: _physics_process: Цель не установлена или недействительна")






func update_position(delta):
	if not target or not is_instance_valid(target):
		return
	var predicted_target_pos = target.global_position + target.linear_velocity * delta * 2
	var desired_position = predicted_target_pos
	var direction = desired_position - global_position
	var distance = direction.length()
	
	if distance >= 2*screen_size.x or distance >= 2*screen_size.y:
		position = target.global_position
		
	# Адаптивная скорость следования, увеличивается плавно при превышении зоны комфорта
	var adaptive_follow_speed = follow_speed
	if distance > comfort_zone:
		# Плавное увеличение скорости для догонки (пропорционально превышению)
		var overshoot_factor = (distance - comfort_zone) / comfort_zone
		adaptive_follow_speed += follow_speed * overshoot_factor  # Добавляем прирост, чтобы камера быстрее догоняла
	
	global_position = global_position.lerp(desired_position, adaptive_follow_speed)
	last_target_pos = target.global_position
	update_target_zoom(target.linear_velocity)


func update_zoom(delta):
	# Плавное изменение масштаба к целевому значению
	var current_zoom = zoom.x  # Текущий масштаб (берем x, так как x и y одинаковы)
	var zoom_difference = target_zoom - current_zoom
	var adaptive_zoom_speed = zoom_speed * (1.0 + abs(zoom_difference))
	var zoom_acceleration = zoom_difference * adaptive_zoom_speed
	
	# Добавляем инерцию к изменению масштаба
	current_zoom_velocity += zoom_acceleration * delta
	current_zoom_velocity = clamp(current_zoom_velocity, -zoom_speed, zoom_speed)	
	current_zoom_velocity *= (1.0 - friction * delta) # Применяем затухание к скорости масштабирования
	# Обновляем масштаб
	current_zoom += current_zoom_velocity * delta
	current_zoom = clamp(current_zoom, min_zoom, max_zoom)
	zoom = Vector2(current_zoom, current_zoom)




func update_target_zoom(target_velocity: Vector2):
	# Учитываем направление ускорения относительно направления к игроку
	var speed = target.linear_velocity.length()
	var speed_factor = speed / comfort_zone
	target_zoom = clamp(lerp(1.0, min_zoom, speed_factor), min_zoom, max_zoom)



func update_rotation(delta):
	var desired_rotation = target.target_rotation  # Контр-поворот относительно фактического поворота игрока
	rotation = lerp_angle(rotation, desired_rotation, rotation_speed)

# Дополнительная функция для ручного управления масштабом (опционально)
func set_target_zoom(new_zoom: float):
	target_zoom = clamp(new_zoom, min_zoom, max_zoom)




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
