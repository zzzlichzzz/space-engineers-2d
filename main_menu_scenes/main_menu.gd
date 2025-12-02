### СКРИПТ main_menu.gd - Скрипт для узла главного меню

extends Control

@onready var root = get_tree().get_root().get_node("root_node")
#@onready var game_manager = root.get_node("GameManager")
@onready var scene_manager = root.get_node("SceneManager")
#@onready var game_settings = root.get_node("GameSettings")
#@onready var WorldGenerator = world_manager.get_node("WorldGenerator")

# Ссылки на кнопки
@onready var new_world_button = $new_world_button
@onready var load_game_button = $load_button
@onready var settings_button = $settings_button
#@onready var multiplayer_button = $multiplayer_button
@onready var exit_button = $exit_button

#var loading_screen: Control = null
signal loading_complete



func _ready() -> void:
	for button in [new_world_button, load_game_button, settings_button, exit_button]:
		if button and is_instance_valid(button):
			if button.has_signal("pressed"):
				if button == new_world_button:
					button.connect("pressed", Callable(self, "_on_new_world_button_pressed"))
				elif button == load_game_button:
					button.connect("pressed", Callable(self, "_on_load_game_button_pressed"))
				elif button == settings_button:
					button.connect("pressed", Callable(self, "_on_settings_button_pressed"))
				elif button == exit_button:
					button.connect("pressed", Callable(self, "_on_exit_button_pressed"))
		else:
			print(root.log_string, "Main menu: _ready: - кнопка %s не найдена" % button.name if button else "null")
	
	if Global.settings_manager:
		pass
	else:
		print(root.log_string, "MainMenu: _ready: settings_manager не найден")

	position_buttons()
	#print("Main menu: _ready: главное меню готово")



func position_buttons():
	var screen_size = get_viewport().get_visible_rect().size
	#print("Main menu: position_buttons(): screen_size =", screen_size)
	var spacing = 20.0 # Отступ между кнопками, компенсируем масштаб
	var margin = 20.0 # Отступ от краев экрана, компенсируем масштаб
	
	# Позиционируем основные кнопки в центре по вертикали и горизонтали
	var center_total_height = 0.0
	if new_world_button and is_instance_valid(new_world_button):
		center_total_height += new_world_button.size.y
	if load_game_button and is_instance_valid(load_game_button):
		center_total_height += load_game_button.size.y + spacing
	var center_start_y = (screen_size.y - center_total_height) / 2
	
	if new_world_button and is_instance_valid(new_world_button):
		var button_width = new_world_button.size.x
		var button_height = new_world_button.size.y
		new_world_button.position = Vector2(
			(screen_size.x - button_width) / 2,
			center_start_y
		)
		#print("Main menu: %s positioned at position: %s, size: %s, global_position: %s" % [new_world_button.name, new_world_button.position, new_world_button.size, new_world_button.global_position])
	else:
		print(root.log_string, "Main menu: position_buttons(): Ошибка - new_world_button не найдена")
	
	if load_game_button and is_instance_valid(load_game_button):
		var button_width = load_game_button.size.x
		var button_height = load_game_button.size.y
		load_game_button.position = Vector2(
			(screen_size.x - button_width) / 2,
			center_start_y + (new_world_button.size.y + spacing) if new_world_button else center_start_y
		)
		#print("Main menu: %s positioned at position: %s, size: %s, global_position: %s" % [load_game_button.name, load_game_button.position, load_game_button.size, load_game_button.global_position])
	
	# Кнопка настроек слева внизу
	if settings_button and is_instance_valid(settings_button):
		var button_width = settings_button.size.x
		var button_height = settings_button.size.y
		settings_button.position = Vector2(
			margin,
			(screen_size.y - button_height - margin)
		)
		#print("Main menu: %s positioned at position: %s, size: %s, global_position: %s" % [settings_button.name, settings_button.position, settings_button.size, settings_button.global_position])
	
	# Кнопка выход справа внизу
	if exit_button and is_instance_valid(exit_button):
		var button_width = exit_button.size.x
		var button_height = exit_button.size.y
		exit_button.position = Vector2(
			(screen_size.x - button_width - margin),
			(screen_size.y - button_height - margin)
		)
		#print("Main menu: %s positioned at position: %s, size: %s, global_position: %s" % [exit_button.name, exit_button.position, exit_button.size, exit_button.global_position])

## Обработка нажатия кнопки "Новая игра"
func _on_new_world_button_pressed() -> void:
	print(root.log_string, "Main menu: New world button pressed...")
	## Удаляем старую сцену (главное меню)
	#scene_manager.initialize_world()
	#WorldGenerator.generate_world_data()
	#loading_screen = preload("res://LoadingScreen.tscn").instantiate()
	#add_child(loading_screen)
	#loading_screen.show()
	var world_settings_scene = preload("res://main_menu_scenes/world_settings_scene.tscn")
	scene_manager.load_scene(world_settings_scene)



## Обработка нажатия кнопки "Загрузить игру"
func _on_load_button_pressed() -> void:
	print(root.log_string, "Main menu: Load game button pressed.")
  ## Здесь будет реализована логика загрузки сохраненной игры



## Обработка нажатия кнопки "Настройки"
func _on_settings_button_pressed() -> void:
	Global.ui_manager.open_settings_menu()
	print(root.log_string, "Main menu: Settings button pressed.")
  ## Здесь будет открываться меню настроек



## Обработка нажатия кнопки "Сетевая игра"
#func _on_multiplayer_button_pressed() -> void:
  #print("Multiplayer button pressed.")
  ## Здесь будет реализована логика сетевой игры


func _exit_tree() -> void:
	if new_world_button and is_instance_valid(new_world_button) and new_world_button.is_connected("pressed", Callable(self, "_on_new_world_button_pressed")):
		new_world_button.disconnect("pressed", Callable(self, "_on_new_world_button_pressed"))
	if load_game_button and is_instance_valid(load_game_button) and load_game_button.is_connected("pressed", Callable(self, "_on_load_game_button_pressed")):
		load_game_button.disconnect("pressed", Callable(self, "_on_load_game_button_pressed"))
	if settings_button and is_instance_valid(settings_button) and settings_button.is_connected("pressed", Callable(self, "_on_settings_button_pressed")):
		settings_button.disconnect("pressed", Callable(self, "_on_settings_button_pressed"))
	if exit_button and is_instance_valid(exit_button) and exit_button.is_connected("pressed", Callable(self, "_on_exit_button_pressed")):
		exit_button.disconnect("pressed", Callable(self, "_on_exit_button_pressed"))


## Обработка нажатия кнопки "Выход"
func _on_exit_button_pressed() -> void:
	get_tree().quit()
	print(root.log_string, "Main menu: Exit button pressed.")

###____________________КОНЕЦ СКРИПТА____________________###
