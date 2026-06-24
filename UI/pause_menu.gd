###скрипт pause_menu.gd

extends Control

##залаем кнопки этого меню
@onready var continue_button = $continue_button
@onready var exit_button = $exit_button
@onready var save_button = $save_button
@onready var load_button = $load_button
@onready var background = $ColorRect

@onready var main_button_mormal = preload("res://UI/ui_textures/menu_button_main.png")
@onready var main_button_pressed = preload("res://UI/ui_textures/menu_button_pressed.png")

var main_font = Global.main_custom_font

func _ready() -> void:
	
	main_font = Global.main_custom_font
	if main_font:
		print("PauseMenu: Применяем шрифт: ", main_font.resource_path)
	else:
		print("PauseMenu: Шрифт не найден — используется системный fallback")
	
	self.z_index = 3000
	continue_button.z_index = 2950
	exit_button.z_index = 2950
	save_button.z_index = 2950
	load_button.z_index = 2950
	background.z_index = 2945
	
	#background.mouse_filter = MOUSE_FILTER_IGNORE
	#
	#mouse_filter = MOUSE_FILTER_STOP
	#process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	continue_button.pressed.connect(_on_continue_button_pressed)
	exit_button.pressed.connect(_on_exit_button_pressed)
	if Global.root.has_node("game_world_scene"):
		var game_world_scene = Global.root.get_node("game_world_scene")
	
	
	continue_button.mouse_filter = MOUSE_FILTER_STOP
	exit_button.mouse_filter = MOUSE_FILTER_STOP
	save_button.mouse_filter = MOUSE_FILTER_STOP
	load_button.mouse_filter = MOUSE_FILTER_STOP
	
	continue_button.text = "Продолжить"
	continue_button.add_theme_font_override("font", main_font)
	continue_button.add_theme_font_size_override("font_size", 24)
	continue_button.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0) )

	
	continue_button.icon = main_button_mormal
	continue_button.expand_icon = false
	continue_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	continue_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	continue_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	continue_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	continue_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	continue_button.button_down.connect(func(): continue_button.icon = main_button_pressed)
	continue_button.button_up.connect(func(): continue_button.icon = main_button_mormal)
	
	
	
	exit_button.text = "Выйти в меню"
	exit_button.add_theme_font_override("font", main_font)
	exit_button.add_theme_font_size_override("font_size", 24)
	exit_button.add_theme_color_override("font_color",  Color(0.761, 0.795, 0.825, 1.0) )
	
	exit_button.icon = main_button_mormal
	exit_button.expand_icon = false
	exit_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	exit_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	exit_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	exit_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	exit_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	exit_button.button_down.connect(func(): exit_button.icon = main_button_pressed)
	exit_button.button_up.connect(func(): exit_button.icon = main_button_mormal)
	
	
	
	
	
	save_button.text = "Сохранить игру"
	save_button.add_theme_font_override("font", main_font)
	save_button.add_theme_font_size_override("font_size", 24)
	save_button.add_theme_color_override("font_color",  Color(0.761, 0.795, 0.825, 1.0) )
	
	
	save_button.icon = main_button_mormal
	save_button.expand_icon = false
	save_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	save_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	save_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	save_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	save_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	save_button.button_down.connect(func(): save_button.icon = main_button_pressed)
	save_button.button_up.connect(func(): save_button.icon = main_button_mormal)
	
	
	
	
	load_button.text = "Загрузить игру"
	load_button.add_theme_font_override("font", main_font)
	load_button.add_theme_font_size_override("font_size", 24)
	load_button.add_theme_color_override("font_color",  Color(0.761, 0.795, 0.825, 1.0) )
	
	load_button.icon = main_button_mormal
	load_button.expand_icon = false
	load_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	load_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	load_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	load_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	load_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	load_button.button_down.connect(func(): load_button.icon = main_button_pressed)
	load_button.button_up.connect(func(): load_button.icon = main_button_mormal)
	
	
	get_tree().root.connect("size_changed", Callable(self, "position_elements"))
	call_deferred("position_elements")	# центрируем меню при открытии и при ресайзе окна
	
	
	
	print("PauseMenu report: Меню паузы загружено")




#ПЕРЕХВАТЫВАЕТ СЛИШКОМ РАНО, КНОПКИ САМОГО МЕНЮ ПЕРЕСТАЮТ РАБОТАТЬ
#func _input(event):	# перехват клавиш и мыши, чтобы хоткеи (инвентарь, крафт, строительство и т.д.) не срабатывали поверх паузы
	#if event is InputEventMouseButton or event is InputEventKey:
		#get_viewport().set_input_as_handled()





func position_elements():	# НОВАЯ ФУНКЦИЯ — адаптивное центрирование (вызывается по size_changed)
	var screen_size = get_viewport().get_visible_rect().size
	
	# Берём реальный размер меню из ColorRect (как задано в сцене дизайнером)
	var menu_size := Vector2(400, 300)
	if background and background.size != Vector2.ZERO:
		menu_size = background.size
	
	# Смещаем Control так, чтобы центр меню совпал с центром экрана.
	# Теперь работает даже если в сцене меню начинается в (0,0) своим углом.
	position = (screen_size - menu_size) / 2.0
	size = menu_size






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
