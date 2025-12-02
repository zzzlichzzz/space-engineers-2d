### СКРИПТ game_settings.gd - Узел для хранения и управления настройками игры

extends Node

@onready var root = Global.root

@export var chunk_size: int = 16  # Размер чанка в блоках
@export var tyle_size: int = 32  # Размер блока в пикселях
@export var world_width: int = 40  # Ширина мира в чанках
@export var world_height: int = 20  # Высота мира в чанках
@export var render_distance: int = 2000  # Радиус прогрузки В ПИКСЕЛЯХ
@export var chunk_render_distance: int = 5  # Радиус прогрузки В ЧАНКАХ

@export var render_distance_squared = render_distance * render_distance
@export var chunk_pixel_size = chunk_size * tyle_size
@export var world_pixel_width = world_width * chunk_pixel_size
@export var world_pixel_height = world_height * chunk_pixel_size

@export var sound_volume = 1.0
@export var music_volume = 1.0

var ui_scale: float = 1.0
var resolutions: Array[Vector2] = [Vector2(800, 600), Vector2(1024, 768), Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]
var current_resolution: Vector2
var fullscreen: bool = false
var config = ConfigFile.new()




func _ready():
	if not is_node_ready():
		current_resolution = DisplayServer.window_get_size()
		call_deferred("load_and_apply_settings")
		print (root.log_string, "game_settings: _ready: настройки загружены")


func load_and_apply_settings():
	load_settings()
	apply_screen_settings()


func apply_screen_settings():
	if not OS.has_feature("editor"): # Не менять размер в редакторе
		DisplayServer.window_set_size(current_resolution)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	update_ui_scale()


func update_ui_scale():
	var screen_size = DisplayServer.window_get_size()
	var base_size = Vector2(1920, 1080)
	ui_scale = clamp(min(screen_size.x / base_size.x, screen_size.y / base_size.y), 0.5, 2.0) # Ограничиваем масштаб
	if Global.ui_manager and is_instance_valid(Global.ui_manager):
		Global.ui_manager.update_ui_scale()
	else:
		print(root.log_string, "GameSettings: update_ui_scale(): ui_manager не найден")





func save_settings():
	config.set_value("Screen", "resolution_width", current_resolution.x)
	config.set_value("Screen", "resolution_height", current_resolution.y)
	config.set_value("Screen", "fullscreen", fullscreen)
	config.set_value("Audio", "sound_volume", sound_volume)
	config.set_value("Audio", "music_volume", music_volume)
	for action in InputMap.get_actions():
		var events = InputMap.action_get_events(action)
		if events.size() > 0:
			config.set_value("Controls", action, events[0].as_text())
	config.save("user://settings.cfg")





func load_settings():
	var err = config.load("user://settings.cfg")
	if err != OK:
		load_default_settings()
		return
	current_resolution = Vector2(config.get_value("Screen", "resolution_width", 1920), config.get_value("Screen", "resolution_height", 1080))
	fullscreen = config.get_value("Screen", "fullscreen", false)
	sound_volume = config.get_value("Audio", "sound_volume", 1.0)
	music_volume = config.get_value("Audio", "music_volume", 1.0)
	for action in InputMap.get_actions():
		var key_text = config.get_value("Controls", action, null)
		if key_text:
			var scancode = OS.find_keycode_from_string(key_text)
			var event = InputEventKey.new()
			event.physical_keycode = scancode
			InputMap.action_erase_events(action)
			InputMap.action_add_event(action, event)








# Загрузка настроек по умолчанию
func load_default_settings():
	sound_volume = 0.8
	music_volume = 0.8
	current_resolution = DisplayServer.window_get_size()
	fullscreen = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	print(root.log_string, "Game settings: load_default_settings: настройки по умолчанию загружены")

###____________________КОНЕЦ СКРИПТА____________________###
