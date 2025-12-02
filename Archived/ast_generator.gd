### скрипт ast_generator ###
extends Node

@onready var player: Node2D = null  # Ссылка на узел игрока
@export var min_distance: float = 5000.0  # Мин. расстояние до ближайшего объекта
@export var spawn_distance: float = 1000.0  # Расстояние от игрока для спавна
#@export var spawn_interval: float = 2.0  # Интервал спавна в секундах
@onready var game_world_scene = get_parent()
@onready var chunk_manager = get_parent().get_node("ChunkManager")

var tiled_body_scene = preload("res://tiled_body_scene.tscn")  # Префаб RigidBody2D



var time_since_last_spawn: float = 0.0
var spawn_interval = 2.0  # Интервал спавна в секундах





func _ready () :
	#print ("ast_generator: Генератор астероидов готов")
	if game_world_scene and game_world_scene.has_signal("player_spawned"):
		game_world_scene.connect("player_spawned", Callable(self, "_on_world_ready"))
		#print("ast_generator: Подключён сигнал player_spawned")
		
func _on_world_ready(player_instance: Node2D):
	#print("ast_generator: Получен сигнал player_spawned")
	player = player_instance  # Устанавливаем персонажа как цель
	
func _process(delta):
	#time_since_last_spawn += delta
	#if time_since_last_spawn >= spawn_interval and should_generate():
	if player:
		time_since_last_spawn += delta
		if time_since_last_spawn >= spawn_interval and should_generate():
			print ("ast_generator: _process: Генератор создает астероид")
			generate_new_object()
			time_since_last_spawn = 0.0
		#else:
			#print("генерация не требуется")
	else:
		print ("ast_generator: _process: игрок не найден!")

func should_generate():
	### Проверяем расстояние до ближайшего объекта
	var nearest_distance = INF
	for body in get_tree().get_nodes_in_group("rigid_bodies"):
		var dist = player.global_position.distance_to(body.global_position)
		nearest_distance = min(nearest_distance, dist)
	#print ("nearest_distance: ", nearest_distance)
	return nearest_distance > min_distance
	

func generate_new_object():
	var player_chunk_key = chunk_manager.get_player_chunk()
	var asteroid = tiled_body_scene.instantiate() # Создаём новый RigidBody2D
	
	var chunk = chunk_manager.loaded_chunks.get(player_chunk_key)
	if not chunk:
		chunk_manager.queue_chunks_for_loading([player_chunk_key])
	
	if not chunk:
		return
	else:
		asteroid.position = Vector2(randf_range(0, chunk_manager.chunk_size),
								randf_range(0, chunk_manager.chunk_size))
		chunk.add_child(asteroid)
		asteroid.add_to_group("rigid_bodies")  # Добавляем в группу
		print ("ast_generator: generate_new_object: астероид создан")
		asteroid.tile_count = randi_range(50, 500)  # Передаём количество тайлов
		asteroid.call_deferred("generate_random_shape", asteroid.tile_count) # Генерируем случайную форму
	
	##задаем начальное движение астероиду
	asteroid.linear_velocity = Vector2(randf_range(-50, 50), randf_range(-50, 50) )
	asteroid.angular_velocity = randf_range(-45.0, 45.0)
###____________________КОНЕЦ СКРИПТА____________________###
