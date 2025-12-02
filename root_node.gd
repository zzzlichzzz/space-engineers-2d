### СКРИПТ root_node.gd - корневого узла, управляющего инициализацией всех других узлов

extends Node

var log_string: String

#var loading_screen: Control = null
signal loading_complete
#
#
#
#
#
func _ready() -> void:
	var frame = Engine.get_frames_drawn()
	var time = Time.get_ticks_msec()
	var seconds = time / 1000.0
	log_string = "[Frame: %d, Time: %.3f s] " % [frame, seconds]
	print(log_string, "Root: Загрузка игры...")
	initialize_game()
	emit_signal("loading_complete")
	print(log_string,"Root: Игра загружена")  

func _process (_delta):
	var frame = Engine.get_frames_drawn()
	var time = Time.get_ticks_msec()
	var seconds = time / 1000.0
	log_string = "[Frame: %d, Time: %.3f s] " % [frame, seconds]



#
# Загружаем настройки игры и инициализируем начальные узлы
func initialize_game():
	print(log_string, "Root: Инициализация...")
	Global.settings_manager.load_default_settings()
	Global.scene_manager.load_main_menu()
	print(log_string, "Root: Инициализация завершена")
	## Показываем загрузочный экран
#

###____________________КОНЕЦ СКРИПТА____________________###
