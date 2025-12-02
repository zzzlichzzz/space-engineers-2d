# Global.gd
extends Node


var AU = 500000 #игровая астрономическая единица
var LY = 25*AU #игровой световой год

var tile_size = 32
var chunk_size = 10000
var region_size = 20*chunk_size #размер для тестов. должен быть равен LY


var max_space_flight_speed = 10000
var max_run_speed = 100
var max_ground_vehicle_speed = 500
var max_air_flight_speed = 1000


var small_planet_diameter = 2*chunk_size
var planet_diameter = 4*chunk_size
var gas_giant_diameter = 20*chunk_size
var min_star_diameter = 20*chunk_size
var max_star_diameter = 200*chunk_size




var scene_manager: Node = null
var ui_manager: Node = null
var settings_manager: Node = null
var world_manager: Node = null
var ui_layer: Node = null
var debug: Node = null
var chunk_manager : Node = null
var root = null
var hud = null







var current_player: Node2D = null
var player_last_position = Vector2(0, 0)
var world_seed: int = 0  # Seed мира для procedural gen (0 = random)

func _ready():
	# Инициализация ссылок в root_node
	root = get_tree().get_root().get_node("root_node")
	scene_manager = root.get_node("SceneManager")
	settings_manager = root.get_node("SettingsManager")
	ui_manager = root.get_node("UIManager")
	ui_layer = ui_manager.get_node("UI_layer")
	world_manager = root.get_node("WorldManager")
	debug = ui_layer.get_node("Debug")
	hud = ui_layer.get_node("HUD")


func set_player(player_instance: Node2D) -> void:
	current_player = player_instance
	print(root.log_string, "Global: Игрок установлен:", current_player)
	
func get_player() -> Node2D:
	return current_player
	
func clear_player() -> void:
	current_player = null
	print(root.log_string, "PlayerManager: Игрок очищен")
	
	
	
static func configure_item(item_type: Item.Type, specific_name: String = "") -> Item:
	var item = Item.new()
	item.current_type = item_type
	item.name = specific_name if specific_name != "" else _get_default_name(item_type)
	
	# Настройка параметров предмета в зависимости от типа и имени
	match item_type:
		
		
		Item.Type.RESOURCE:
			item.damage = 0.0  # Ресурсы не наносят урон
			match item.name:
				"IronOre":
					item.icon = preload("res://items_textures/item_basalt.png")
					item.description = "Кусок железной руды"
					item.mass = 100.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"CopperOre":
					item.icon = preload("res://items_textures/item_basalt.png")
					item.description = "Кусок медной руды"
					item.mass = 100.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Basalt":
					item.icon = preload("res://items_textures/item_basalt.png")
					item.description = "Кусок базальта"
					item.mass = 100.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Slime":
					item.icon = preload("res://items_textures/item_slime.png")
					item.description = "Липкая"
					item.mass = 5.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				_:
					item.icon = preload("res://items_textures/item_basalt.png")
					item.description = "Ошибка: Неизвестный ресурс"
					item.mass = 1.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
		
		
		Item.Type.TOOL:
			item.name = specific_name if specific_name != "" else "GenericTool"
			match item.name:
				"Drill":
					item.damage = 30.0
					item.description = "Механический бур для ручной добычи ресурсов"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 5.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"LaserCutter":
					item.damage = 50.0
					item.description = "Соблюдайте технику безопасности!"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 6.0
					item.collision_params = { "shape": "Capsule", "radius": 8.0, "height": 16.0 }
				_:
					item.damage = 0.0
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
		
		
		Item.Type.WEAPON:
			item.name = specific_name if specific_name != "" else "GenericWeapon"
			match item.name:
				"Pistol":
					item.damage = 40.0
					item.description = "Стреляет"
					item.icon = preload("res://items_textures/item_pistol.png")
					item.mass = 4.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
					item.ammo_item = "Small_blast"  # задаём ammo_item для Pistol
				_:
					item.damage = 20.0
					item.description = "Ошибка: Неизвестное оружие"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
					item.ammo_item = ""
		
		
		Item.Type.CONSUM:
			item.name = specific_name if specific_name != "" else "GenericConsum"
			match item.name:
				"Bondage":
					item.damage = 0.0
					item.description = "Лечит"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				_:
					item.damage = 0.0
					item.description = "Ошибка: Неизвестный предмет"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
		Item.Type.PLACEABLE:
			item.name = specific_name if specific_name != "" else "GenericPlaceable"
			match item.name:
				"Platform":
					item.damage = 0.0
					item.description = "Сам не знаю для чего это"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Rectangle", "extents": Vector2(10.0, 10.0) }
				_:
					item.damage = 0.0
					item.description = "Ошибка: Неизвестный объект"
					item.icon = preload("res://items_textures/item_drill.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Rectangle", "extents": Vector2(10.0, 10.0) }
		Item.Type.AMMO:
			item.name = specific_name if specific_name != "" else "GenericAmmo"
			match item.name:
				"Small_blast":
					item.damage = 30.0
					item.ammo_start_speed = 2000.0
					item.description = "Это выстрел. Его не должно быть в инвентаре..."
					item.icon = preload("res://items_textures/ammo_blast.png")
					item.mass = 0.1
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
				_:
					item.damage = 0.0
					item.ammo_start_speed = 10.0
					item.description = "Ошибка: Неизвестный снаряд"
					item.icon = preload("res://items_textures/ammo_blast.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Rectangle", "extents": Vector2(10.0, 10.0) }
	
	return item

static func _get_default_name(item_type: Item.Type) -> String:
	# Вспомогательная функция для задания имени по умолчанию
	match item_type:
		Item.Type.TOOL:
			return "GenericTool"
		Item.Type.WEAPON:
			return "GenericWeapon"
		Item.Type.CONSUM:
			return "GenericConsum"
		Item.Type.PLACEABLE:
			return "GenericPlaceable"
		Item.Type.AMMO:
			return "GenericAmmo"
		_:
			return "UnknownItem"
	
	
###____________________КОНЕЦ СКРИПТА____________________####
