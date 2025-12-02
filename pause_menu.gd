###скрипт pause_menu.gd

extends Control

##залаем кнопки этого меню
@onready var continue_button = $continue_button
@onready var exit_button = $exit_button


func _ready() -> void:
	print("PauseMenu report: Меню паузы загружено")
	continue_button.pressed.connect(_on_continue_button_pressed)
	exit_button.pressed.connect(_on_exit_button_pressed)
	if Global.root.has_node("game_world_scene"):
		var game_world_scene = Global.root.get_node("game_world_scene")

func _exit_tree() -> void:
	continue_button.pressed.disconnect(_on_continue_button_pressed)
	exit_button.pressed.disconnect(_on_exit_button_pressed)

func _on_continue_button_pressed() -> void:
	print("PauseMenu report: Кнопка 'Продолжить' нажата")
	print ("scene_manager.current_scene: ", Global.scene_manager.current_scene.name )
	Global.ui_manager.close_pause_menu()
		
func _on_exit_button_pressed() -> void:
	print("PauseMenu report: Кнопка 'Выход' нажата")
	get_tree().paused = false
	Global.ui_manager.close_pause_menu()
	Global.scene_manager.load_main_menu()


###____________________КОНЕЦ СКРИПТА____________________###
