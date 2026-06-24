### СКРИПТ scene_manager.gd - Основной узел, контролирующий переколючение сцен

extends Node

@export var main_menu_scene: PackedScene
@export var game_world_scene: PackedScene
@export var world_settings_scene: PackedScene
@export var pause_menu_scene: PackedScene  # Префаб меню паузы
@export var settings_menu_scene: PackedScene

@onready var root = Global.root

signal scene_changed

var current_scene: Node = null
var overlay_scenes: Dictionary = {}  # Хранит оверлейные сцены по имени

func load_main_menu() :
	load_scene(main_menu_scene)

func load_game_world() :
	load_scene(game_world_scene)

# Загрузка новой основной сцены
func load_scene(new_scene: PackedScene) -> void:
	#print(root.log_string, "Scene manager: загрузка новой сцены...")
	remove_all_overlays()  # Удаляем все оверлеи перед загрузкой новой сцены
	if current_scene:
		#print(root.log_string, "Scene manager: Удаляем текущую сцену:", current_scene.name)
		current_scene.queue_free()  # Удаляем текущую сцену
		current_scene = null
	if new_scene:
		current_scene = new_scene.instantiate()
		if current_scene.has_signal("player_spawned"):
			current_scene.connect("player_spawned", Callable(Global.hud, "_on_player_spawned"))
			#print("Scene manager: Сигнал player_spawned подключён к HUD")
		emit_signal("scene_changed")
		Global.root.add_child(current_scene)
		#print(root.log_string, "Scene manager: Загружена новая сцена:", current_scene.name)
	##print("Scene manager report: Дети корневого узла::", get_tree().get_root().get_children())
	
	## Добавление оверлейной сцены
func add_overlay_scene(overlay_scene: PackedScene, overlay_name: String, parent_node: Node):
	if overlay_scenes.has(overlay_name):
		print(root.log_string, "WARNING! Scene Manager: Оверлейная сцена уже существует:", overlay_name)
		return
	var canvas_layer = CanvasLayer.new()
	canvas_layer.layer = 1  # Устанавливаем слой
	var instance = overlay_scene.instantiate()
	canvas_layer.add_child(instance)
	parent_node.add_child(canvas_layer)  # Добавляем в указанный узел (UILayer)
	overlay_scenes[overlay_name] = canvas_layer
	#print(root.log_string, "SceneManager: Добавлена оверлейная сцена:", overlay_name)

## Удаление оверлейной сцены по имени
func remove_overlay_scene(overlay_name: String):
	if overlay_scenes.has(overlay_name):
		var instance = overlay_scenes[overlay_name]
		instance.get_parent().remove_child(instance)
		instance.queue_free()
		overlay_scenes.erase(overlay_name)
		#print(root.log_string, "SceneManager: Удалена оверлейная сцена:", overlay_name)
	else:
		print(root.log_string, "WARNING! SceneManager: Оверлейная сцена не найдена:", overlay_name)

## Удаление всех оверлейных сцен
func remove_all_overlays():
	for overlay_name in overlay_scenes.keys():
		remove_overlay_scene(overlay_name)

###____________________КОНЕЦ СКРИПТА____________________###
