##скрипт compass_node.gd - создает стрелки вокруг игрока, указывающие на ближайшие астероиды

extends Node2D

@onready var player = get_parent() # Путь к персонажу
@onready var detection_area = player.get_node("ActiveArea")
@export var max_arrows: int = 5 # Максимальное количество стрелок
@export var detection_radius: float = 25000.0 # Радиус обнаружения

var arrows: Array = []
var orbit_radius = 32

func _ready():
	## Создаем пул стрелок
	for i in range(max_arrows):
		var arrow = $Compass_arrow.duplicate() 
		add_child(arrow)
		arrow.hide()
		arrows.append(arrow)
	$Compass_arrow.hide()

func _process(_delta):
	var nearby_bodies = get_nearby_rigidbodies() # Получаем все RigidBody2D в радиусе
	nearby_bodies.sort_custom(
		func(a, b): return sort_by_distance(a, b)
		) # Сортируем по расстоянию
	
	## Обновляем стрелки
	for i in range(arrows.size()):
		if i < nearby_bodies.size() and nearby_bodies[i]:
				var target = nearby_bodies[i]
				if target.custom_center_of_mass != null:
					var target_com = target.to_global(target.custom_center_of_mass)# или (target.global_position)
					var arrow = arrows[i]
					arrow.show() # Показываем стрелку
					# Направляем стрелку на цель
					var direction = (target_com - player.global_position).normalized() 
					arrow.global_rotation = direction.angle() 
					# Позиционируем стрелку около игрока
					arrow.global_position = player.global_position + (direction * orbit_radius)
				# Добавляем цветовую индикацию расстояния
					var distance = player.global_position.distance_to(target_com)
					arrow.modulate = get_distance_color(distance) 
		else:
				arrows[i].hide() # Скрываем неиспользуемые стрелки

func get_nearby_rigidbodies() -> Array:
	var bodies = []
	var areas = detection_area.get_overlapping_areas()
	for area in areas:
		var body = area.get_parent()
		if body is RigidBody2D and body.is_in_group("rigid_bodies"):
			bodies.append(body)
	return bodies

func sort_by_distance(a, b) -> bool:
	var dist_a = player.global_position.distance_to(a.global_position)
	var dist_b = player.global_position.distance_to(b.global_position)
	return dist_a < dist_b

## Пример градиента цвета от зеленого (близко) к красному (далеко)
func get_distance_color(distance: float) -> Color:
	var t = clamp(distance / detection_radius, 0.0, 1.0)
	var start_color = Color.WHITE
	var end_color = Color.WHITE
	end_color.a = 0.0    
	return start_color.lerp(end_color, t)

###____________________КОНЕЦ СКРИПТА____________________###
