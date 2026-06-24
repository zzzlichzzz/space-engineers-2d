#### СКРИПТ world_render.gd - Узел, отвечающий за визуализацию мира
#
extends Node
#
##@onready var world_generator = Global.world_manager.get_node("WorldGenerator")
##@onready var ast_generator = Global.world_manager.get_node("Ast_Generator")
##@onready var world_data = Global.world_manager.get_node("WorldData")
#
###@onready var tile_size : Vector2 = settings_manager.tile_size ## в найтройках это величина int, а не векторная
#@onready var chunk_size = Global.settings_manager.chunk_size
#@onready var world_width = Global.settings_manager.world_width
#@onready var world_height = Global.settings_manager.world_height
#
#@onready var render_distance = Global.settings_manager.render_distance
#
#@onready var root = Global.root
#
#
#var player: Node2D = null
##var world_root = null 
##var main_tile_map = null
#var ChunkNode : Node2D = null
#var is_rendering_enabled: bool = false  # Флаг для включения/отключения рендера
#
#signal world_ready()
#
####
####
####
#
func _ready():
	pass
	#var game_world = null
	#if Global.root.has_node("game_world_scene"):
		#game_world = Global.root.get_node("game_world_scene")
	#if game_world:
		#_connect_to_world(game_world)
	#else:
		## Если game_world_scene ещё не создана, ждём её появления
		#Global.root.child_entered_tree.connect(_on_child_entered_tree)
#
#func _on_child_entered_tree(node: Node):
	#if node.name == "game_world_scene":
		#_connect_to_world(node)
#
#func _connect_to_world(game_world: Node):
	#if game_world.has_signal("world_ready"):
		#game_world.world_ready.connect(_on_world_ready)
		##print("WorldRender report: Подключён к сигналу world_ready")
	#game_world.tree_exiting.connect(_on_world_exiting)
#
#
##
##
##
##
#func _on_world_exiting():
	##print("WorldRender: game_world_scene уничтожена, отключаем рендер")
	#is_rendering_enabled = false
	#player = null
#
#
##
##
##
##
#func _on_world_ready(spawn_position: Vector2):
	##print("WorldRender report: Получен сигнал world_ready")
	#player = Global.root.get_node_or_null("game_world_scene/player")
	#if player:
		##print("WorldRender report: Игрок найден")
		#is_rendering_enabled = true
	#else:
		#print(root.log_string, "WARNING! WorldRender: _on_world_ready: Игрок не найден")
#
#
##
##
##
##
#func _process(_delta):
	#if is_rendering_enabled and player:
		#for asteroid in get_tree().get_nodes_in_group("rigid_bodies"):
			#var distance = player.global_position.distance_to(asteroid.global_position)
			#asteroid.visible = distance <= render_distance
			#asteroid.set_physics_process(distance <= render_distance)
			##print ("видимость астероида", asteroid.name, " : ",asteroid.visible)
#
##func initialize_render():
	##world_generator.connect("world_ready", Callable(self, "_on_world_ready"))
	##print("World render report: рендер готов")
####
####
####
##func _on_world_ready(_spawn_position: Vector2) -> void:
	##world_root = world_manager.get_node("actual_world")
	##main_tile_map = world_root.get_node("main_tile_map")
	###ChunkNode = world_root.get_scene("Chunk")
####
####
####
##func _process(delta: float) -> void:
	##if world_root != null and main_tile_map != null and root.player:
		##var player_pos = root.player.global_position
		##var player_chunk = Vector2(
			##int(player_pos.x / chunk_size),
			##int(player_pos.y / chunk_size)
			##)
			###print("игрок находится в чанке ", player_chunk)
		##update_chunks(player_chunk)
	##else: pass
####
####
####
##func update_chunks(player_chunk: Vector2):
	##for chunk in world_root.get_children():
		##if chunk is ChunkNode:
			##var distance = chunk.chunk_position.distance_to(player_chunk)
			##if distance <= render_distance:
				##if chunk.status != "active":
					##chunk.set_status("active")
				##else:
					##if chunk.status != "inactive":
						##chunk.set_status("inactive")
#
#####____________________КОНЕЦ СКРИПТА____________________###
#
#
#
#####____________________ПРИМЕР КОДА ДЛЯ ПЛАНЕТ____________________###
#
##func _process(delta):
	##if player:
		##var player_chunk = get_chunk_from_position(player.global_position)
		##for x in range(player_chunk.x - view_distance, player_chunk.x + view_distance + 1):
			##for y in range(player_chunk.y - view_distance, player_chunk.y + view_distance + 1):
				##load_chunk(Vector2i(x, y))
##
##func get_chunk_from_position(pos: Vector2) -> Vector2i:
	##return Vector2i(int(pos.x / (chunk_size * tile_size.x)), int(pos.y / (chunk_size * tile_size.y)))
##
##func load_chunk(chunk_pos: Vector2i):
	### Здесь будет логика загрузки чанка, например, создание TileMap для этого чанка
	##print("Загружаем чанк: ", chunk_pos)
	### Пример: if not chunk_exists(chunk_pos): create_chunk(chunk_pos)
