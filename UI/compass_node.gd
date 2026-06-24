##скрипт compass_node.gd - создает стрелки вокруг игрока, указывающие на ближайшие астероиды

extends Node2D

@onready var player = get_parent() # Путь к персонажу
@onready var detection_area = player.get_node("ActiveArea")
@export var max_arrows: int = 5 # Максимальное количество стрелок
@export var detection_radius: float = 25000.0 # Радиус обнаружения
@export var max_planet_markers: int = 5 # Максимальное количество маркеров для планет

var arrows: Array = []
var planet_markers: Array = []
var orbit_radius = 32
var orbit_radius_planet = 48

func _ready():
	z_index = 1200
	## Создаем пул стрелок
	for i in range(max_arrows):
		var arrow = $Compass_arrow.duplicate() 
		add_child(arrow)
		arrow.z_index = 1200
		arrow.hide()
		arrows.append(arrow)
	$Compass_arrow.hide()
	
	for i in range(max_planet_markers):
		var marker = $Planet_marker.duplicate() if has_node("Planet_marker") else $Compass_arrow.duplicate()  # Заглушка: используй стрелку, если нет маркера
		add_child(marker)
		marker.z_index = 1200
		marker.hide()
		planet_markers.append(marker)
	if has_node("Planet_marker"):
		$Planet_marker.hide()

func _process(_delta):
	var nearby_bodies = get_nearby_rigidbodies() # Получаем все RigidBody2D в радиусе
	#print("Compass: found ", nearby_bodies.size(), " bodies | first = ", nearby_bodies[0].name if nearby_bodies.size() > 0 else "none")
	nearby_bodies.sort_custom(
		func(a, b): return sort_by_distance(a, b)
		) # Сортируем по расстоянию
	
	## Обновляем стрелки
	for i in range(arrows.size()):
		if i < nearby_bodies.size() and nearby_bodies[i]:
			var target = nearby_bodies[i]
			# используем встроенный center_of_mass RigidBody2D (custom mode)
			# вместо устаревшего custom_center_of_mass, который был Vector2.ZERO
			var target_com = target.to_global(target.center_of_mass)
			var arrow = arrows[i]
			arrow.show()
			# Направляем стрелку на цель
			var player_pos = player.global_position
			var direction = (target_com - player_pos).normalized()
			arrow.global_rotation = direction.angle()
			arrow.global_position = player_pos + (direction * orbit_radius)
			# Добавляем цветовую индикацию расстояния
			var distance = player.global_position.distance_to(target_com)
			arrow.modulate = get_distance_color(distance) 
		else:
			arrows[i].hide() # Скрываем неиспользуемые стрелки


# Обновляем маркеры для планет
	var planets = get_planets()  # Получаем все планеты в текущем регионе
	#print(Global.root.log_string, "player: Compass: process: Planets found: ", planets.size())  # ДОБАВЛЕНО: Лог количества планет в компасе
	
	#if planets.size() > 0:
		#print(Global.root.log_string, "Compass: Planet positions: ")  # ДОБАВЛЕНО: Лог позиций планет
		#for planet in planets:
		#	print(Global.root.log_string, " - ", planet.name, " at ", planet.global_position)
	
	
	planets.sort_custom(
		func(a, b): return sort_by_distance(a, b)
	)  # Сортируем по расстоянию
	
	for i in range(planet_markers.size()):
		if i < planets.size() and planets[i]:
			var target = planets[i]
			var marker = planet_markers[i]
			marker.show()
			var direction = (target.global_position - player.global_position).normalized()
			marker.global_rotation = direction.angle()
			marker.global_position = player.global_position + (direction * orbit_radius_planet)
			var distance = player.global_position.distance_to(target.global_position)
			marker.modulate = get_planet_distance_color(distance)  # Отдельная функция для цвета планет
		else:
			planet_markers[i].hide()





func get_nearby_rigidbodies() -> Array:
	var bodies: Array = []
	
	# 1. Основной способ — overlapping (быстрый, когда layers настроены)
	var overlapping_bodies = detection_area.get_overlapping_bodies()	
	for body in overlapping_bodies:
		if not is_instance_valid(body) or not body is RigidBody2D:
			continue
			
		# Основное тело (foreground)
		if body.is_in_group("rigid_bodies"):
			bodies.append(body)
		# background_body (для тел, которые пока только фон)
		elif body.get_parent() and body.get_parent() is RigidBody2D and body.get_parent().is_in_group("rigid_bodies"):
			bodies.append(body.get_parent())
	
	# 2. Fallback — поиск по группе (гарантированно видит все тела)
	if bodies.is_empty():
		var all_rigid = get_tree().get_nodes_in_group("rigid_bodies")
		for body in all_rigid:
			if not is_instance_valid(body) or body == player:
				continue
			var dist = player.global_position.distance_to(body.global_position)
			if dist < detection_radius:
				bodies.append(body)
	
	
	# Убираем дубликаты
	var unique: Array = []
	for b in bodies:
		if not unique.has(b):
			unique.append(b)
	
	return unique



func get_planets() -> Array:
	var game_world = player.get_parent()  # game_world_scene
	if game_world and game_world.has_method("get_planets"):  # Если добавишь метод, иначе напрямую
		return game_world.planets
	return []





func sort_by_distance(a, b) -> bool:
	var dist_a = player.global_position.distance_to(a.global_position)
	var dist_b = player.global_position.distance_to(b.global_position)
	return dist_a < dist_b



func get_distance_color(distance: float) -> Color:
	var t = clamp(distance / detection_radius, 0.0, 1.0)
	var start_color = Color.WHITE
	var end_color = Color.WHITE
	end_color.a = 0.0    
	return start_color.lerp(end_color, t)


func get_planet_distance_color(distance: float) -> Color:
	var planet_detection_radius = Global.region_size / 2.0  # Радиус для планет — половина региона
	var t = clamp(distance / planet_detection_radius, 0.0, 1.0)
	var start_color = Color.BLUE
	var end_color = Color.BLUE
	end_color.a = 0.0
	return start_color.lerp(end_color, t)

###____________________КОНЕЦ СКРИПТА____________________###
