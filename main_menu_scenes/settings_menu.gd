###settings_menu.gd - скрипт settings_menu_scene - сцена создается динамически через scene_manager

extends Control

@onready var scene_manager = Global.scene_manager
@onready var root = Global.root

@onready var apply_button: TextureButton = $ApplyButton
@onready var back_button: TextureButton = $BackButton

@onready var resolution_dropdown: OptionButton = $TabContainer/Screen/ResolutionDropdown
@onready var fullscreen_checkbox: CheckButton = $TabContainer/Screen/FullscreenCheckbox
@onready var sound_slider: HSlider = $TabContainer/Audio/SoundSlider
@onready var music_slider: HSlider = $TabContainer/Audio/MusicSlider
@onready var controls_vbox: VBoxContainer = $TabContainer/Controls/ControlsVBox

var current_remap_action: String = ""
var remap_actions: Array[String] = ["ui_cancel", "ui_toggle_inventory"]  # Добавьте здесь все действия из InputMap, которые нужно remap (например, "move_left", "jump" и т.д., если они определены в проекте)

func _ready():
	print(root.log_string, "SettingsMenu: _ready(): загружаем сцену настроек...")
	visible = true
	#if Global.settings_manager:
		#scale = Vector2(Global.settings_manager.ui_scale, Global.settings_manager.ui_scale)
		#print("SettingsMenu: _ready(): Применен масштаб, ui_scale =", Global.settings_manager.ui_scale)
	#else:
		#print("SettingsMenu: _ready(): settings_manager не найден")
	#
	# Проверяем и задаём размеры для всех элементов
	for node in [resolution_dropdown, fullscreen_checkbox, apply_button, back_button, sound_slider, music_slider, controls_vbox]:
		if node and is_instance_valid(node):
			node.position = Vector2(0, 0) # Сбрасываем позицию
			#node.modulate = Color(1, 1, 1, 1)
			if node is TextureButton and node.texture_normal is Texture2D:
				var texture_size = node.texture_normal.get_size()
				if node.size == Vector2(0,0) or node.size != texture_size:
					node.size = texture_size
					#print("SettingsMenu: Установлен размер %s из texture_normal: %s" % [node.name, texture_size])
			elif node is Control and node.size == Vector2(0,0):
				node.size = Vector2(200, 40) # Запасной размер
				print(root.log_string, "SettingsMenu: Установлен запасной размер для %s: %s" % [node.name, node.size])
		else:
			print(root.log_string, "SettingsMenu: Ошибка - узел %s не найден" % node.name if node else "null")
	
	# Настройки экрана
	if resolution_dropdown:
		resolution_dropdown.clear()
		for res in Global.settings_manager.resolutions:
			resolution_dropdown.add_item("%dx%d" % [res.x, res.y])
		var current_idx = Global.settings_manager.resolutions.find(Global.settings_manager.current_resolution)
		if current_idx != -1:
			resolution_dropdown.select(current_idx)
	else:
		print(root.log_string, "SettingsMenu: _ready(): resolution_dropdown не найден")
	
	if fullscreen_checkbox:
		fullscreen_checkbox.button_pressed = Global.settings_manager.fullscreen
	else:
		print(root.log_string, "SettingsMenu: _ready(): fullscreen_checkbox не найден")
	
	# Настройки звука
	if sound_slider:
		sound_slider.value = Global.settings_manager.sound_volume
	else:
		print(root.log_string, "SettingsMenu: _ready(): sound_slider не найден")
	if music_slider:
		music_slider.value = Global.settings_manager.music_volume
	else:
		print(root.log_string, "SettingsMenu: _ready(): music_slider не найден")
	
	# Настройки управления (динамическое создание)
	if controls_vbox:
		for action in remap_actions:
			var hbox = HBoxContainer.new()
			var label = Label.new()
			label.text = action.capitalize() + ":"
			var button = Button.new()
			var events = InputMap.action_get_events(action)
			button.text = events[0].as_text() if events.size() > 0 else "None"
			button.connect("pressed", Callable(self, "_start_remap").bind(action, button))
			hbox.add_child(label)
			hbox.add_child(button)
			controls_vbox.add_child(hbox)
	else:
		print(root.log_string, "SettingsMenu: _ready(): controls_vbox не найден")
	
	# Подключение кнопок
	if apply_button:
		apply_button.connect("pressed", Callable(self, "_on_apply_pressed"))
	else:
		print(root.log_string, "SettingsMenu: _ready(): apply_button не найден")
	if back_button:
		back_button.connect("pressed", Callable(self, "_on_back_pressed"))
	else:
		print(root.log_string, "SettingsMenu: _ready(): back_button не найден")
	
	position_elements()
	print(root.log_string, "SettingsMenu: _ready(): сцена настроек готова")

func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	#print("SettingsMenu: position_elements(): screen_size =", screen_size)
	var spacing = 20.0 # Отступ между элементами
	var margin = 20.0# Отступ от краев экрана
	
	# Позиционируем TabContainer в центре экрана
	var tab_container_width = 600.0# Фиксированная ширина TabContainer
	var tab_container_height = 400.0# Фиксированная высота TabContainer
	if $TabContainer:
		$TabContainer.size = Vector2(tab_container_width, tab_container_height)
		$TabContainer.position = Vector2(
			(screen_size.x - tab_container_width) / 2,
			(screen_size.y - tab_container_height) / 2
		)
		#print("SettingsMenu: TabContainer positioned at position: %s, size: %s" % [$TabContainer.position, $TabContainer.size])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - TabContainer не найден")
	
	# Позиционируем элементы во вкладке Screen
	var screen_vbox_width = tab_container_width - 2 * margin
	var screen_start_y = margin
	if resolution_dropdown and is_instance_valid(resolution_dropdown):
		resolution_dropdown.size.x = screen_vbox_width
		resolution_dropdown.position = Vector2(
			margin,
			screen_start_y
		)
		#print("SettingsMenu: %s positioned at position: %s, size: %s" % [resolution_dropdown.name, resolution_dropdown.position, resolution_dropdown.size])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - resolution_dropdown не найден")
	
	if fullscreen_checkbox and is_instance_valid(fullscreen_checkbox):
		fullscreen_checkbox.size.x = screen_vbox_width
		fullscreen_checkbox.position = Vector2(
			margin,
			screen_start_y + (resolution_dropdown.size.y + spacing) if resolution_dropdown else screen_start_y
		)
		#print("SettingsMenu: %s positioned at position: %s, size: %s" % [fullscreen_checkbox.name, fullscreen_checkbox.position, fullscreen_checkbox.size])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - fullscreen_checkbox не найден")
	
	# Позиционируем элементы во вкладке Audio
	var audio_start_y = margin
	if sound_slider and is_instance_valid(sound_slider):
		sound_slider.size.x = screen_vbox_width
		sound_slider.position = Vector2(
			margin,
			audio_start_y
		)
		#print("SettingsMenu: %s positioned at position: %s, size: %s" % [sound_slider.name, sound_slider.position, sound_slider.size])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - sound_slider не найден")
	
	if music_slider and is_instance_valid(music_slider):
		music_slider.size.x = screen_vbox_width
		music_slider.position = Vector2(
			margin,
			audio_start_y + (sound_slider.size.y + spacing) if sound_slider else audio_start_y
		)
		#print("SettingsMenu: %s positioned at position: %s, size: %s" % [music_slider.name, music_slider.position, music_slider.size])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - music_slider не найден")
	
	# Позиционируем элементы во вкладке Controls
	if controls_vbox and is_instance_valid(controls_vbox):
		controls_vbox.size.x = screen_vbox_width
		controls_vbox.position = Vector2(
			margin,
			margin
		)
		for hbox in controls_vbox.get_children():
			if hbox is HBoxContainer:
				hbox.size.x = screen_vbox_width
				for child in hbox.get_children():
					if child is Button or child is Label:
						child.size.x = screen_vbox_width / 2 - spacing / 2
		#print("SettingsMenu: %s positioned at position: %s, size: %s" % [controls_vbox.name, controls_vbox.position, controls_vbox.size])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - controls_vbox не найден")
	
	# Позиционируем кнопки Apply и Back
	if apply_button and is_instance_valid(apply_button):
		var button_width = apply_button.size.x
		var button_height = apply_button.size.y
		apply_button.position = Vector2(
			margin,
			(screen_size.y - button_height - margin)
		)
		#print("SettingsMenu: %s positioned at position: %s, size: %s, global_position: %s" % [apply_button.name, apply_button.position, apply_button.size, apply_button.global_position])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - apply_button не найден")
	
	if back_button and is_instance_valid(back_button):
		var button_width = back_button.size.x
		var button_height = back_button.size.y
		back_button.position = Vector2(
			(screen_size.x - button_width - margin),
			(screen_size.y - button_height - margin)
		)
		print(root.log_string, "SettingsMenu: %s positioned at position: %s, size: %s, global_position: %s" % [back_button.name, back_button.position, back_button.size, back_button.global_position])
	else:
		print(root.log_string, "SettingsMenu: position_elements(): Ошибка - back_button не найден")
		
		
	# Настройки экрана
	if resolution_dropdown:
		resolution_dropdown.clear()
		for res in Global.settings_manager.resolutions:
			resolution_dropdown.add_item("%dx%d" % [res.x, res.y])
		var current_idx = Global.settings_manager.resolutions.find(Global.settings_manager.current_resolution)
		if current_idx != -1:
			resolution_dropdown.select(current_idx)
	else:
		print(root.log_string, "SettingsMenu: _ready(): resolution_dropdown не найден")
		
	if fullscreen_checkbox:
		fullscreen_checkbox.button_pressed = Global.settings_manager.fullscreen
	else:
		print(root.log_string, "SettingsMenu: _ready(): fullscreen_checkbox не найден")
		
		
	# Настройки звука
	if sound_slider:
		sound_slider.value = Global.settings_manager.sound_volume
	else:
		print(root.log_string, "SettingsMenu: _ready(): sound_slider не найден")
	if music_slider:
		music_slider.value = Global.settings_manager.music_volume
	else:
		print(root.log_string, "SettingsMenu: _ready(): music_slider не найден")
	
	# Настройки управления (динамическое создание)
	if controls_vbox:
		for action in remap_actions:
			var hbox = HBoxContainer.new()
			var label = Label.new()
			label.text = action.capitalize() + ":"
			var button = Button.new()
			var events = InputMap.action_get_events(action)
			button.text = events[0].as_text() if events.size() > 0 else "None"
			button.connect("pressed", Callable(self, "_start_remap").bind(action, button))
			hbox.add_child(label)
			hbox.add_child(button)
			controls_vbox.add_child(hbox)
		
	else:
		print(root.log_string, "SettingsMenu: _ready(): controls_vbox не найден")
	# Подключение кнопок
	apply_button.connect("pressed", Callable(self, "_on_apply_pressed"))
	back_button.connect("pressed", Callable(self, "_on_back_pressed"))

func _start_remap(action: String, button: Button):
	current_remap_action = action
	button.text = "Press key..."

func _input(event):
	if current_remap_action != "" and event is InputEventKey and event.pressed:
		InputMap.action_erase_events(current_remap_action)
		InputMap.action_add_event(current_remap_action, event)
		# Обновляем текст кнопки
		for hbox in controls_vbox.get_children():
			var btn = hbox.get_child(1)
			if btn.text == "Press key...":
				btn.text = event.as_text()
				break
		current_remap_action = ""

func _on_apply_pressed():
	var selected_idx = resolution_dropdown.selected
	if selected_idx != -1:
		Global.settings_manager.current_resolution = Global.settings_manager.resolutions[selected_idx]
	Global.settings_manager.fullscreen = fullscreen_checkbox.button_pressed
	Global.settings_manager.sound_volume = sound_slider.value
	Global.settings_manager.music_volume = music_slider.value
	Global.settings_manager.apply_screen_settings()
	Global.settings_manager.save_settings()

func _on_back_pressed():
	if Global.scene_manager:
		scene_manager.load_main_menu()
		print(root.log_string, "SettingsMenu: _on_back_pressed(): Возврат в главное меню")
	else:
		print(root.log_string, "SettingsMenu: _on_back_pressed(): Ошибка - scene_manager не найден")
