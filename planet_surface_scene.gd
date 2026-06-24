### planet_surface_scene.gd — корневой скрипт сцены поверхности планеты
### Отвечает за управление планетарными чанками, спавн игрока,
### будущую гравитацию, атмосферу и переход между поверхностью и космосом.

extends Node2D

@export var player_scene: PackedScene

@onready var root = Global.root
@onready var surface_generator = $SurfaceGenerator

var planet_data: Dictionary = {}
var planet_size: float = 18000.0          # диаметр планеты в "км" (пикселях)
var map_width: float = 0.0                # ширина карты = 2 * диаметр (длина экватора)
var map_height: float = 0.0               # высота карты = диаметр
var chunk_size: int = 1000                # размер одного планетарного чанка

var chunks: Array = []
var chunks_to_generate: Array = []   # очередь чанков для генерации
var generation_in_progress: bool = false


var player: Node2D = null
var player_spawn_pos: Vector2 = Vector2.ZERO

var is_surface_active: bool = false

signal surface_ready
signal player_spawned_on_surface(player_instance: Node2D)


func _ready():
	add_to_group("planet_surface")
	z_index = 1000
	process_priority = 10
	
	print(root.log_string, "planet_surface_scene: Сцена поверхности планеты загружена.")


# Основной метод инициализации поверхности. Вызывается из game_world_scene при переходе
func generate_surface_from_planet_data(data: Dictionary):
	planet_data = data.duplicate(true)
	
	if planet_data.has("size") and planet_data["size"] > 0:
		planet_size = planet_data["size"]
	else:
		planet_size = 18000.0
	
	# === Логика карты 1x2 ===
	# Высота = диаметр планеты
	# Ширина = 2 × диаметр (упрощённая длина экватора для 2D)
	map_height = planet_size
	map_width = planet_size * 2.0
	
	print(root.log_string, "planet_surface_scene: Генерация поверхности планеты типа '", 
		planet_data.get("type", "unknown"), "'")
	print(root.log_string, "planet_surface_scene: Размер = ", planet_size, 
		" → карта ", map_width, "x", map_height, " px (соотношение 1:2)")
	
	if surface_generator and surface_generator.has_method("generate_planet_surface"):
		surface_generator.generate_planet_surface(planet_data, map_width, map_height, chunk_size)
	else:
		print(root.log_string, "WARNING! planet_surface_scene: SurfaceGenerator не найден или нет метода generate_planet_surface")
	
	# Точка спавна игрока (пока ближе к "северу" для визуального удобства)
	player_spawn_pos = Vector2(map_width * 0.5, map_height * 0.25)
	
	is_surface_active = true
	emit_signal("surface_ready")
	
	print(root.log_string, "planet_surface_scene: Поверхность готова. Позиция игрока в: ", player_spawn_pos)


func spawn_player_on_surface():
	if not is_surface_active:
		print(root.log_string, "WARNING! planet_surface_scene: Поверхность ещё не сгенерирована!")
		return
	
	player = Global.get_player()
	
	if player:
		player.global_position = player_spawn_pos
		player.on_planet = true
		player.in_warp = false
		
		if player is RigidBody2D:
			player.linear_velocity = Vector2.ZERO
			player.angular_velocity = 0.0
		
		emit_signal("player_spawned_on_surface", player)
		print(root.log_string, "planet_surface_scene: Игрок заспавнен на поверхности в позиции: ", player_spawn_pos)
	else:
		print(root.log_string, "ERROR! planet_surface_scene: Global.get_player() вернул null!")


func get_player_spawn_position() -> Vector2:
	return player_spawn_pos


func _physics_process(_delta):
	if not is_surface_active:
		return
	
	# TODO: планетарная гравитация, обновление чанков, проверка выхода за границы карты
	pass


# Заготовка для будущего возврата в космос
func exit_to_space():
	print(root.log_string, "planet_surface_scene: Запрос на выход в космос (пока не реализован)")

###____________________КОНЕЦ СКРИПТА____________________###
