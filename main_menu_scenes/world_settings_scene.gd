### СКРИПТ world_settings_scene.gd - Скрипт настройки мира - сцена создается после нажатия "новая игра"

extends Control

@onready var root = get_tree().get_root().get_node("root_node")
@onready var scene_manager = root.get_node("SceneManager")

# Ссылки на кнопки
@onready var create_world_button = $create_world_button
@onready var back_button = $back_button
@onready var seed_edit: LineEdit = $SeedEdit  # Предполагаем, что добавил UI элемент

#var loading_screen: Control = null
#signal loading_complete

func _ready() -> void:
	for button in [create_world_button, back_button]:
		if button and is_instance_valid(button):
			button.position = Vector2(0, 0) # Сбрасываем позицию
			#button.modulate = Color(1, 1, 1, 1)
			if button is TextureButton and button.texture_normal is Texture2D:
				var texture_size = button.texture_normal.get_size()
				if button.size == Vector2(0,0) or button.size != texture_size:
					button.size = texture_size
					#print("WorldSettings: _ready: Установлен размер %s из texture_normal: %s" % [button.name, texture_size])
			elif button.size == Vector2(0,0):
				button.size = Vector2(200, 40) # Запасной размер
				print("WorldSettings: _ready: Установлен запасной размер для %s: %s" % [button.name, button.size])
			if button.has_signal("pressed"):
				if button == create_world_button:
					button.connect("pressed", Callable(self, "_on_new_world_button_pressed"))
				elif button == back_button:
					button.connect("pressed", Callable(self, "_on_back_button_pressed"))
		else:
			print("WorldSettings: Ошибка - кнопка %s не найдена" % button.name if button else "null")
	
	if seed_edit:
		seed_edit.text = ""  # Пусто = random
		
	position_buttons()
	#print("WorldSettings: _ready(): сцена настройки мира готова")

func position_buttons():
	var screen_size = get_viewport().get_visible_rect().size
	var margin = 20.0 # Фиксированный отступ
	var spacing = 20.0 # Фиксированный отступ между кнопками
	#print("WorldSettings: position_buttons(): screen_size =", screen_size)
	
	# Позиционируем create_world_button в центре
	if create_world_button and is_instance_valid(create_world_button):
		var button_width = create_world_button.size.x
		var button_height = create_world_button.size.y
		create_world_button.position = Vector2(
			(screen_size.x - button_width) / 2,
			(screen_size.y - button_height) / 2
		)
		#print("WorldSettings: %s positioned at position: %s, size: %s, global_position: %s" % [create_world_button.name, create_world_button.position, create_world_button.size, create_world_button.global_position])
	else:
		print(root.log_string, "WorldSettings: position_buttons(): Ошибка - create_world_button не найдена")
	
	# Позиционируем back_button внизу справа
	if back_button and is_instance_valid(back_button):
		var button_width = back_button.size.x
		var button_height = back_button.size.y
		back_button.position = Vector2(
			screen_size.x - button_width - margin,
			screen_size.y - button_height - margin
		)
		#print("WorldSettings: %s positioned at position: %s, size: %s, global_position: %s" % [back_button.name, back_button.position, back_button.size, back_button.global_position])
	else:
		print(root.log_string, "WorldSettings: position_buttons(): Ошибка - back_button не найдена")

## Обработка нажатия кнопки "Новая игра"
func _on_new_world_button_pressed() -> void:
	if seed_edit and seed_edit.text.strip_edges() != "":
		Global.world_seed = hash(seed_edit.text)  # Hash строки для int seed
	else:
		Global.world_seed = randi()  # Random seed
	print(root.log_string, "World seed установлен: ", Global.world_seed)
	
	scene_manager.load_game_world()
	print(root.log_string, "New world button pressed...")
	
	#loading_screen = preload("res://LoadingScreen.tscn").instantiate()
	#add_child(loading_screen)
	#loading_screen.show()
	
func _on_back_button_pressed()  -> void:
	scene_manager.load_main_menu()

func _exit_tree() -> void:
	## отключаем сигналы при закрытии меню
	create_world_button.disconnect("pressed", Callable(self, "_on_new_world_button_pressed"))
	back_button.disconnect("pressed", Callable(self, "_on_back_button_pressed"))


###____________________КОНЕЦ СКРИПТА____________________###
