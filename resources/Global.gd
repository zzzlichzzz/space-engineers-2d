# Global.gd
extends Node


var AU = 500000 #игровая астрономическая единица
var LY = 25*AU #игровой световой год
var D = 40000
var bg_dark_color: Color = Color(0.08, 0.10, 0.18)

var tile_size = 32
var chunk_size = 10000
var planetary_chunk_size = 1000
var region_size = LY # 20*chunk_size #размер для тестов. должен быть равен LY

#игровой (земной) день = 24 реальных минуты
#игровой месяц = 3 игровых дня 
#игровой год = 12*3 = 36 игровых дней т.е. 36*24 = 864 реальных минуты

var max_space_flight_speed = 10000
var max_run_speed = 100
var max_ground_vehicle_speed = 500
var max_air_flight_speed = 1000


var satellite_diameter = 2*chunk_size
var planet_diameter = 4*chunk_size
var gas_giant_diameter = 8*chunk_size
var min_star_diameter = 10*chunk_size
var max_star_diameter = 50*chunk_size




var scene_manager: Node = null
var ui_manager: Node = null
var settings_manager: Node = null

var ui_layer: Node = null
var debug: Node = null
var galaxy_manager: Node = null
var chunk_manager : Node = null
var game_world_scene: Node = null

var root = null
var hud = null
var building_placer = null

var main_custom_font_base = load("res://resources/ocrabeckerrus_lat.otf") as FontFile
var main_custom_font = null


var current_player: Node2D = null
var player_last_position = Vector2(0, 0)
var is_player_transitioning: bool = false

var world_seed: int = 0  # Seed мира для procedural gen (0 = random)
var camera: Node = null
var hud_tile_tooltip = null




enum PlayerLocation {
	 SPACE,
	 PLANET_SURFACE
}

var player_location: PlayerLocation = PlayerLocation.SPACE
var current_planet_data: Dictionary = {}   # данные планеты, на которой сейчас игрок (если есть)

signal player_location_changed(old_location: PlayerLocation, new_location: PlayerLocation, planet_data: Dictionary)

signal player_spawned(player_instance: Node2D)


#var block_types: Dictionary = {
	#"regolith": {"source_id": 0, "atlas_coords": Vector2i(1, 1), "health": 50.0, "drop": "Regolith", "probability": 0.0, "is_ore": false,},
	#"snow": {"source_id": 1, "atlas_coords": Vector2i(1, 1), "health": 50.0, "drop": "Snow", "probability": 0.0, "is_ore": false,},
	#"ice": {"source_id": 2, "atlas_coords": Vector2i(1, 1), "health": 100.0, "drop": "Ice", "probability": 0.0, "is_ore": false,},
	#"antracite": {"source_id": 3, "atlas_coords": Vector2i(1, 1), "health": 100.0, "drop": "Antracite", "probability": 0.0, "is_ore": false,},
	#"peridotite": {"source_id": 4, "atlas_coords": Vector2i(1, 1), "health": 100.0, "drop": "Peridotite", "probability": 0.0, "is_ore": false,},
	#"iron_ore": {"source_id": 5, "atlas_coords": Vector2i(1, 1), "health": 150.0, "drop": "IronOre", "probability": 0.6, "is_ore": true,},
	#"copper_ore": {"source_id": 6, "atlas_coords": Vector2i(1, 1), "health": 120.0, "drop": "CopperOre", "probability": 0.4, "is_ore": true,},
	#"nickel_ore": {"source_id": 7, "atlas_coords": Vector2i(1, 1), "health": 150.0, "drop": "NickelOre", "probability": 0.3, "is_ore": true,},
	#"iron_wall": {"source_id": 8, "atlas_coords": Vector2i(1, 1), "health": 250.0, "drop": "IronIngot", "probability": 0.0, "is_ore": false,},
	#}

# ====================== СИСТЕМА СТРОИТЕЛЬСТВА ======================
var tile_resources: Dictionary = {}  # String (block_name) → TileResource

# === СТРУКТУРЫ (многоблочные объекты на тайловой сетке) ===
# String (structure_name) → StructureResource
var structure_resources: Dictionary = {}



static var item_stack_sizes: Dictionary = {
	Item.Type.RESOURCE: 4, #сырые ресурсы занимают много места. пустая порода и всё такое
	Item.Type.MATERIAL: 32,
	Item.Type.ALLOY: 32,
	Item.Type.PART: 16,
	Item.Type.COMPONENT: 16,
	Item.Type.TOOL: 1,
	Item.Type.WEAPON: 1,
	Item.Type.CONSUM: 16,
	Item.Type.PLACEABLE: 1,
	Item.Type.AMMO: 32,
	Item.Type.ARMOR: 1,
	Item.Type.CONSUM_BAR: 1,
}








# ====================== СИСТЕМА КРАФТА ======================
static var crafting_recipes: Array[Dictionary] = [
	
	# === MATERIALS ===
	{
		"result": "IronIngot",
		"result_type": Item.Type.MATERIAL,
		"result_quantity": 1,
		"ingredients": [{"item": "IronOre", "quantity": 2}],
		"category": "Materials",
		"craft_time": 3.0
	},
	{
		"result": "CopperIngot",
		"result_type": Item.Type.MATERIAL,
		"result_quantity": 1,
		"ingredients": [{"item": "CopperOre", "quantity": 2}],
		"category": "Materials",
		"craft_time": 3.0
	},
	{
		"result": "NickelIngot",
		"result_type": Item.Type.MATERIAL,
		"result_quantity": 1,
		"ingredients": [{"item": "NickelOre", "quantity": 2}],
		"category": "Materials",
		"craft_time": 4.0
	},
	{
		"result": "GlassIngot",
		"result_type": Item.Type.MATERIAL,
		"result_quantity": 1,
		"ingredients": [{"item": "Peridotite", "quantity": 2}],
		"category": "Materials",
		"craft_time": 4.0
	},
	# === PARTS ===
	{
		"result": "IronPlate",
		"result_type": Item.Type.PART,
		"result_quantity": 2,
		"ingredients": [{"item": "IronIngot", "quantity": 1}],
		"category": "Parts",
		"craft_time": 2.0
	},
	{
		"result": "GlassPlate",
		"result_type": Item.Type.PART,
		"result_quantity": 2,
		"ingredients": [{"item": "GlassIngot", "quantity": 1}],
		"category": "Parts",
		"craft_time": 4.0
	},
	
	
	
	{
		"result": "Drill",
		"result_type": Item.Type.TOOL,
		"result_quantity": 1,
		"ingredients": [
			{"item": "IronPlate", "quantity": 3},
			{"item": "IronIngot", "quantity": 2}
		],
		"category": "Tools",
		"craft_time": 8.0
},
	
	
	
	
	# === CONSUM ===
	{
		"result": "EmptyCylinder",
		"result_type": Item.Type.CONSUM,
		"result_quantity": 2,
		"ingredients": [{"item": "IronPlate", "quantity": 1}],
		"category": "Consums",
		"craft_time": 2.0
	},
	{
		"result": "OxygenCylinder",
		"result_type": Item.Type.CONSUM_BAR,
		"result_quantity": 2,
		"ingredients": [{"item": "IronPlate", "quantity": 1}],
		"category": "Consums",
		"craft_time": 2.0
	},
	{
		"result": "Battery",
		"result_type": Item.Type.CONSUM_BAR,
		"result_quantity": 2,
		"ingredients": [{"item": "IronPlate", "quantity": 1}],
		"category": "Consums",
		"craft_time": 4.0
	},
]








func _ready():
	
	# Инициализация ссылок в root_node
	root = get_tree().get_root().get_node("root_node")
	scene_manager = root.get_node("SceneManager")
	settings_manager = root.get_node("SettingsManager")
	ui_manager = root.get_node("UIManager")
	ui_layer = ui_manager.get_node("UI_layer")
	debug = ui_layer.get_node("Debug")
	hud = ui_layer.get_node("HUD")
	


	main_custom_font = FontVariation.new()
	main_custom_font.base_font = main_custom_font_base
	main_custom_font.spacing_glyph = -3
	
	
	if main_custom_font:
		print("Global: Шрифт успешно загружен: ", main_custom_font.resource_path)
	else:
		print("Global: ОШИБКА ЗАГРУЗКИ ШРИФТА! Используется fallback")
		main_custom_font = ThemeDB.fallback_font
	_register_all_tiles()
	_register_structures()


func _register_all_tiles():
	tile_resources.clear()
	
	# 1. Природные тайлы (мигрируем из block_types)
	var natural_data = {
		"regolith":   {"source_id": 0, "atlas_coords": Vector2i(1,1), "health": 50.0,  "drop": "Regolith",   "prob": 0.0, "ore": false},
		"snow":       {"source_id": 1, "atlas_coords": Vector2i(1,1), "health": 50.0,  "drop": "Snow",       "prob": 0.0, "ore": false},
		"ice":        {"source_id": 2, "atlas_coords": Vector2i(1,1), "health": 100.0, "drop": "Ice",        "prob": 0.0, "ore": false},
		"antracite":  {"source_id": 3, "atlas_coords": Vector2i(1,1), "health": 100.0, "drop": "Antracite",  "prob": 0.0, "ore": false},
		"peridotite": {"source_id": 4, "atlas_coords": Vector2i(1,1), "health": 100.0, "drop": "Peridotite", "prob": 0.0, "ore": false},
		"iron_ore":   {"source_id": 5, "atlas_coords": Vector2i(1,1), "health": 150.0, "drop": "IronOre",    "prob": 0.6, "ore": true},
		"copper_ore": {"source_id": 6, "atlas_coords": Vector2i(1,1), "health": 120.0, "drop": "CopperOre",  "prob": 0.4, "ore": true},
		"nickel_ore": {"source_id": 7, "atlas_coords": Vector2i(1,1), "health": 150.0, "drop": "NickelOre",  "prob": 0.3, "ore": true},
	}
	
	for block_name in natural_data:
		var info = natural_data[block_name]
		var tr = TileResource.new()
		tr.block_name = block_name
		tr.display_name = block_name.capitalize().replace("_", " ")
		tr.description = "Природный блок" if info.ore == false else "Руда"
		tr.max_health = info.health
		tr.drop_item = info.drop
		tr.is_natural = true
		tr.is_ore = info.ore
		tr.generation_probability = info.prob
		
		# COMPLETED фаза (для природных тайлов)
		tr.phase_data[TileResource.Phase.COMPLETED] = {
			"source_id": info.source_id,
			"atlas_coords": info.atlas_coords,
			"modulate": Color.WHITE,
			"z_index_offset": 0,
			"is_operational": true,
			"has_collision": true,
		}
		tile_resources[block_name] = tr
	
	# 2. Строящиеся блоки (существующий код)
	_register_buildable_tiles()   # железная стена и всё, что добавите позже
	
	print(root.log_string, "Global: Зарегистрировано ", tile_resources.size(), " тайлов (природные + строящиеся)")







func _register_buildable_tiles():
	# Пример регистрации (потом можно грузить из папки ресурсов)
	var iron_wall = TileResource.new()
	iron_wall.block_name = "iron_wall"
	iron_wall.display_name = "Железная стена"
	iron_wall.description = "Прочная конструкционная стена"
	iron_wall.is_natural = false
	iron_wall.max_health = 300.0
	iron_wall.mass_per_tile = 200.0
	iron_wall.build_time = 10.0
	iron_wall.required_tool = "Welder"
	iron_wall.category = "Корпус"
	
	iron_wall.build_requirements.assign([
		{"item_name": "IronPlate", "quantity": 6},
		{"item_name": "IronIngot", "quantity": 2}
		])
	# Настраиваем визуалы фаз
	iron_wall.phase_data[TileResource.Phase.BLUEPRINT] = {
		"source_id": 8,
		"atlas_coords": Vector2i(4, 1),
		"has_collision": false
	}
	iron_wall.phase_data[TileResource.Phase.CONSTRUCTING] = {
		"source_id": 8,
		"atlas_coords": Vector2i(7, 1),
		"has_collision": true
	}
	iron_wall.phase_data[TileResource.Phase.COMPLETED] = {
		"source_id": 8,
		"atlas_coords": Vector2i(1, 1),
		"has_collision": true
	}
	
	tile_resources["iron_wall"] = iron_wall
	
	# === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
	# Добавляй сюда остальные блоки (steel_wall, thruster, solar_panel и т.д.)
	# в будущем сделаем автозагрузку из папки "res://Buildables/"
	# === НОВАЯ ВЕРСИЯ ===
	# Строящиеся тайлы остаются здесь. Многоблочные структуры (solar_panel и др.) регистрируются отдельно в _register_structures()
	print(root.log_string, "Global: Зарегистрировано ", tile_resources.size(), " строящихся тайлов (TileResource)")


func get_tile_resource(block_name: String) -> TileResource:
	if tile_resources.has(block_name):
		return tile_resources[block_name]
	push_warning("TileResource не найден: " + block_name)
	return null








# ====================== РЕГИСТРАЦИЯ МНОГОБЛОЧНЫХ СТРУКТУР ======================
func _register_structures():
	structure_resources.clear()
	
	# === СОЛНЕЧНАЯ ПАНЕЛЬ (пример многоблочной структуры 2x1) ===
	var solar = StructureResource.new()
	solar.structure_name = "solar_panel"
	solar.display_name = "Солнечная панель"
	solar.description = "Преобразует солнечный свет в энергию. Требует свободного пространства и ориентации к свету."
	solar.size = Vector2i(2, 1)
	solar.anchor_offset = Vector2i(0, 0)
	
	# === ПРЕДЫДУЩАЯ ВЕРСИЯ (ломается в Godot 4 с типизированными массивами) ===
	# solar.occupied_cells = [Vector2i(0, 0), Vector2i(1, 0)]
	#
	# === НОВАЯ ВЕРСИЯ ===
	# Для @export var occupied_cells: Array[Vector2i] после .new() нужно использовать .assign()
	solar.occupied_cells.assign([Vector2i(0, 0), Vector2i(1, 0)])
	
	solar.build_time = 12.0
	solar.max_health = 180.0
	solar.mass = 650.0
	solar.required_tool = "Welder"
	solar.category = "Электричество"
	solar.provides_power = 4.5   # условные единицы
	solar.is_rotatable = true
	
	solar.build_requirements.assign([
		{"item_name": "IronPlate", "quantity": 8},
		{"item_name": "GlassPlate", "quantity": 6},
		{"item_name": "CopperIngot", "quantity": 3}
	])
	
	# Визуалы фаз (используются BuildingPlacer + TiledBody для preview и размещения)
	# Используем реальные текстуры солнечной панели из Textures/structures_textures/
	solar.phase_data[StructureResource.Phase.BLUEPRINT] = {
		"modulate": Color(1.0, 1.0, 1.0, 0.85),
		"z_index_offset": 12,
		"has_collision": false,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/solar_panel_1x2_blueprint.png")
	}
	solar.phase_data[StructureResource.Phase.CONSTRUCTING] = {
		"modulate": Color(1.0, 0.95, 0.8, 1.0),
		"z_index_offset": 18,
		"has_collision": true,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/solar_panel_1x2_construct.png")
	}
	solar.phase_data[StructureResource.Phase.COMPLETED] = {
		"modulate": Color.WHITE,
		"z_index_offset": 8,
		"has_collision": true,
		"is_operational": true,
		"texture": preload("res://Textures/structures_textures/solar_panel_1x2.png")
	}
	
	structure_resources["solar_panel"] = solar
	
	# === СОЛНЕЧНАЯ ПАНЕЛЬ 3x2 (для теста разных размеров структур) ===
	var solar_3x2 = StructureResource.new()
	solar_3x2.structure_name = "solar_panel_3x2"
	solar_3x2.display_name = "Солнечная панель 3×2"
	solar_3x2.description = "Большая солнечная панель для теста ротации структур разных размеров."
	solar_3x2.size = Vector2i(3, 2)
	solar_3x2.anchor_offset = Vector2i(0, 0)
	solar_3x2.occupied_cells.assign([Vector2i(0,0), Vector2i(1,0), Vector2i(2,0), Vector2i(0,1), Vector2i(1,1), Vector2i(2,1)])
	solar_3x2.build_time = 20.0
	solar_3x2.max_health = 280.0
	solar_3x2.mass = 1200.0
	solar_3x2.required_tool = "Welder"
	solar_3x2.category = "Электричество"
	solar_3x2.is_rotatable = true
	
	solar_3x2.build_requirements.assign([
		{"item_name": "IronPlate", "quantity": 18},
		{"item_name": "GlassPlate", "quantity": 12},
		{"item_name": "CopperIngot", "quantity": 6}
	])
	
	# Пока используем те же текстуры (для теста логики размера и ротации)
	solar_3x2.phase_data[StructureResource.Phase.BLUEPRINT] = {
		"modulate": Color(1.0, 1.0, 1.0, 0.85),
		"z_index_offset": 12,
		"has_collision": false,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/solar_panel_1x2_blueprint.png")
	}
	solar_3x2.phase_data[StructureResource.Phase.CONSTRUCTING] = {
		"modulate": Color(1.0, 0.95, 0.8, 1.0),
		"z_index_offset": 18,
		"has_collision": true,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/solar_panel_1x2_construct.png")
	}
	solar_3x2.phase_data[StructureResource.Phase.COMPLETED] = {
		"modulate": Color.WHITE,
		"z_index_offset": 8,
		"has_collision": true,
		"is_operational": true,
		"texture": preload("res://Textures/structures_textures/solar_panel_1x2.png")
	}
	
	structure_resources["solar_panel_3x2"] = solar_3x2
	
	# === КАПИТАНСКОЕ КРЕСЛО (Phase 1 — сидение, поворот при строительстве) ===
	var seat = StructureResource.new()
	seat.structure_name = "captain_seat"
	seat.display_name = "Капитанское кресло"
	seat.description = "Позволяет управлять кораблём. Персонаж следует за точкой сидения, управление переключается на корабль."
	seat.size = Vector2i(1, 1)
	seat.anchor_offset = Vector2i(0, 0)
	seat.occupied_cells.assign([Vector2i(0, 0)])
	seat.build_time = 8.0
	seat.max_health = 120.0
	seat.mass = 180.0
	seat.required_tool = "Welder"
	seat.category = "Мебель"
	seat.is_rotatable = true
	
	# В Phase 1 кресло не требует никаких предметов для использования.
	# TODO (будущее): "капитанский пропуск" / ключ-карта / особый костюм
	seat.build_requirements.assign([
		{"item_name": "IronPlate", "quantity": 6},
		{"item_name": "GlassPlate", "quantity": 2}
	])
	
	seat.custom_data = {
		"is_pilot_seat": true,
		"seat_offset": Vector2(0, 0),      # локальное смещение точки сидения относительно якоря
		"exit_offset": Vector2(0, -48)     # куда выталкивать персонажа при выходе
	}
	
	seat.phase_data[StructureResource.Phase.BLUEPRINT] = {
		"modulate": Color(1.0, 1.0, 1.0, 0.85),
		"z_index_offset": 12,
		"has_collision": false,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/captain_seat_blueprint.png")
	}
	seat.phase_data[StructureResource.Phase.CONSTRUCTING] = {
		"modulate": Color(1.0, 0.95, 0.8, 1.0),
		"z_index_offset": 18,
		"has_collision": true,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/captain_seat_construct.png")
	}
	seat.phase_data[StructureResource.Phase.COMPLETED] = {
		"modulate": Color.WHITE,
		"z_index_offset": 8,
		"has_collision": true,
		"is_operational": true,
		"texture": preload("res://Textures/structures_textures/captain_seat.png")
	}
	
	structure_resources["captain_seat"] = seat
	
	# === ДВИГАТЕЛЬ 1x2 (Phase 1 — объект + поворот, тяга в следующих фазах) ===
	var engine = StructureResource.new()
	engine.structure_name = "engine_1x2"
	engine.display_name = "Двигатель 1×2"
	engine.description = "Векторный двигатель. Может работать в любом направлении (в т.ч. как RCS). 45° отклонения вектора (фантастика)."
	engine.size = Vector2i(2, 1)
	engine.anchor_offset = Vector2i(0, 0)
	engine.occupied_cells.assign([Vector2i(0, 0), Vector2i(1, 0)])
	engine.build_time = 15.0
	engine.max_health = 220.0
	engine.mass = 400.0
	engine.required_tool = "Welder"
	engine.category = "Двигательная система"
	engine.is_rotatable = true
	
	# Энергия/топливо пока полностью отсутствуют — двигатель всегда работает.
	engine.build_requirements.assign([
		{"item_name": "IronPlate", "quantity": 14},
		{"item_name": "CopperIngot", "quantity": 6},
		{"item_name": "IronIngot", "quantity": 4}
	])
	
	engine.custom_data = {
		"is_engine": true,
		"max_thrust": 5_000_000.0, #до странности большое число, но пока так
		"max_gimbal_deg": 20.0,
		"nozzle_offset": Vector2(0, 16)
	}
	
	engine.phase_data[StructureResource.Phase.BLUEPRINT] = {
		"modulate": Color(1.0, 1.0, 1.0, 0.85),
		"z_index_offset": 12,
		"has_collision": false,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/engine_1x2_blueprint.png")
	}
	engine.phase_data[StructureResource.Phase.CONSTRUCTING] = {
		"modulate": Color(1.0, 0.95, 0.8, 1.0),
		"z_index_offset": 18,
		"has_collision": true,
		"is_operational": false,
		"texture": preload("res://Textures/structures_textures/engine_1x2_construct.png")
	}
	engine.phase_data[StructureResource.Phase.COMPLETED] = {
		"modulate": Color.WHITE,
		"z_index_offset": 8,
		"has_collision": true,
		"is_operational": true,
		"texture": preload("res://Textures/structures_textures/engine_1x2.png")
	}
	
	structure_resources["engine_1x2"] = engine
	
	print(root.log_string, "Global: Зарегистрировано ", structure_resources.size(), " многоблочных структур")


func get_structure_resource(struct_name: String) -> StructureResource:
	if structure_resources.has(struct_name):
		return structure_resources[struct_name]
	push_warning("StructureResource не найден: " + struct_name)
	return null


# Активная версия (поддержка только тайлов пока; структуры через get_building_structures)
func get_building_blueprints() -> Array[TileResource]:
	var blueprints: Array[TileResource] = []
	blueprints.assign(tile_resources.values())
	return blueprints


# Новая функция для получения структур (для BuildingUI и Placer)
func get_building_structures() -> Array[StructureResource]:
	var structs: Array[StructureResource] = []
	structs.assign(structure_resources.values())
	return structs


func set_player(player_instance: Node2D) -> void:
	current_player = player_instance
	print(root.log_string, "Global: Игрок установлен:", current_player)
	emit_signal("player_spawned", player_instance)
	
func get_player() -> Node2D:
	return current_player
	
func clear_player() -> void:
	current_player = null
	print(root.log_string, "PlayerManager: Игрок очищен")


func set_player_location(new_location: PlayerLocation, planet_data: Dictionary = {}):
	var old = player_location
	player_location = new_location
	current_planet_data = planet_data.duplicate(true)
	emit_signal("player_location_changed", old, new_location, planet_data)




static func configure_item(item_type: Item.Type, specific_name: String = "") -> Item:
	var item = Item.new()
	item.current_type = item_type
	item.name = specific_name if specific_name != "" else _get_default_name(item_type)
	
	# Настройка параметров предмета в зависимости от типа и имени
	match item_type:
		
		#============================== RAWS ==============================#
		
		Item.Type.RESOURCE:
			item.damage = 0.0  # Ресурсы не наносят урон
			match item.name:
				
				"Ice":
					item.icon = preload("res://Textures/items_textures/raws/item_ice.png")
					item.description = "Плотный водяной лед - растопить и профильтровать."
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Snow":
					item.icon = preload("res://Textures/items_textures/raws/item_snow.png")
					item.description = "Рассыпчатая структура из замерзшей воды"
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"IronOre":
					item.icon = preload("res://Textures/items_textures/raws/item_iron_ore.png")
					item.description = "Железо - дешевый доступный металл"
					item.mass = 150.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"NickelOre":
					item.icon = preload("res://Textures/items_textures/raws/item_nickel_ore.png")
					item.description = "Никель - основной компонент сплавов"
					item.mass = 150.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"CopperOre":
					item.icon = preload("res://Textures/items_textures/raws/item_copper_ore.png")
					item.description = "Медь - хороший проводник электричества"
					item.mass = 120.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Antracite":
					item.icon = preload("res://Textures/items_textures/raws/item_antracite.png")
					item.description = "Углеродистая порода, основа астероидов C-типа"
					item.mass = 100.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Peridotite":
					item.icon = preload("res://Textures/items_textures/raws/item_peridotite.png")
					item.description = "Кремнесодержащая порода, основа астероидов S-типа"
					item.mass = 100.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Regolith":
					item.icon = preload("res://Textures/items_textures/raws/item_regolith.png")
					item.description = "Куча колючей космической пыли"
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				"Slime":
					item.icon = preload("res://Textures/items_textures/item_slime.png")
					item.description = "Липкая и текучая"
					item.mass = 5.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				_:
					item.icon = preload("res://Textures/items_textures/raws/item_antracite.png")
					item.description = "Ошибка: Неизвестный ресурс"
					item.mass = 1.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
		
		#============================== MATERIALS ==============================#
		
		Item.Type.MATERIAL:
			item.name = specific_name if specific_name != "" else "GenericTool"
			match item.name:
				
				"IronIngot":
					item.description = "Чушка железа"
					item.icon = preload("res://Textures/items_textures/materials/ingot_iron.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"NickelIngot":
					item.description = "Это никель."
					item.icon = preload("res://Textures/items_textures/materials/ingot_nickel.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"CopperIngot":
					item.description = "Брусок чистой меди"
					item.icon = preload("res://Textures/items_textures/materials/ingot_copper.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"GlassIngot":
					item.description = "Заготовка из стекла"
					item.icon = preload("res://Textures/items_textures/materials/ingot_glass.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"CarbonPowder":
					item.description = "Чистый углерод"
					item.icon = preload("res://Textures/items_textures/materials/powder_carbon.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
		
		#============================== ALLOYS ==============================#
		
		Item.Type.ALLOY:
			item.name = specific_name if specific_name != "" else "GenericTool"
			match item.name:
				
				"":
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"":
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"":
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"":
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"":
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
		
		#============================== PARTS ==============================#
		
		Item.Type.PART:
			item.name = specific_name if specific_name != "" else "GenericTool"
			match item.name:
				
				"IronPlate":
					item.description = "Плоская железная пластина"
					item.icon = preload("res://Textures/items_textures/parts/part_iron_plate.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"IronTube":
					item.description = "Это труба"
					item.icon = preload("res://Textures/items_textures/parts/part_iron_tube.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"IronFrame":
					item.description = "Прочная рама"
					item.icon = preload("res://Textures/items_textures/parts/part_iron_frame.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"GlassPlate":
					item.description = "Лист стекла, подойдет для окна"
					item.icon = preload("res://Textures/items_textures/parts/part_glass_plate.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
		
		#============================== COMPONENTS ==============================#
		
		Item.Type.COMPONENT:
			item.name = specific_name if specific_name != "" else "GenericTool"
			match item.name:
				
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
		
		#============================== TOOLS ==============================#
		
		Item.Type.TOOL:
			item.name = specific_name if specific_name != "" else "GenericTool"
			match item.name:
				
				"Drill":
					item.damage = 30.0
					item.use_cooldown = 0.25
					item.description = "Механический бур для ручной добычи ресурсов"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 5.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				"LaserCutter":
					item.damage = 50.0
					item.description = "Соблюдайте технику безопасности!"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 6.0
					item.collision_params = { "shape": "Capsule", "radius": 8.0, "height": 16.0 }
				"Welder":
					item.damage = 0.0
					item.use_cooldown = 0.5
					item.description = "Сварочный аппарат. Используется для строительства и ремонта блоков."
					item.icon = preload("res://Textures/items_textures/item_welder.png")
					item.mass = 7.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 14.0 }
				"Grinder":
					item.damage = 30.0
					item.use_cooldown = 0.7
					item.description = "Для распила сваренных констукций."
					item.icon = preload("res://Textures/items_textures/item_grinder.png")
					item.mass = 6.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
				_:
					item.damage = 0.0
					item.description = "Ошибка: Неизвестный инструмент"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
		
		#============================== WEAPONS ==============================#
		
		Item.Type.WEAPON:
			item.name = specific_name if specific_name != "" else "GenericWeapon"
			match item.name:
				
				"Pistol":
					item.damage = 40.0
					item.description = "Стреляет"
					item.icon = preload("res://Textures/items_textures/item_pistol.png")
					item.mass = 4.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
					item.ammo_item = "Small_blast"  # задаём ammo_item для Pistol
				_:
					item.damage = 20.0
					item.description = "Ошибка: Неизвестное оружие"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 1.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
					item.ammo_item = ""
		
		#============================== CONSUMABLES ==============================#
		
		Item.Type.CONSUM:
			item.name = specific_name if specific_name != "" else "GenericConsum"
			match item.name:
				
				"Bondage":
					item.damage = 0.0
					item.description = "Лечит"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				
				"EmptyCylinder":
					item.description = "Пустой кислородный баллон. Требует заправки."
					item.icon = preload("res://Textures/items_textures/consum/empty_cylinder.png")
					item.mass = 15.0
					item.collision_params = { "shape": "Capsule", "radius": 8.0, "height": 16.0 }
			
				_:
					item.damage = 0.0
					item.description = "Ошибка: Неизвестный предмет"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 50.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
		
		#============================== PACABLES ==============================#
		
		Item.Type.PLACEABLE:
			item.name = specific_name if specific_name != "" else "GenericPlaceable"
			match item.name:
				
				"Platform":
					item.damage = 0.0
					item.description = "Сам не знаю для чего это"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Rectangle", "extents": Vector2(10.0, 10.0) }
				_:
					item.damage = 0.0
					item.description = "Ошибка: Неизвестный объект"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Rectangle", "extents": Vector2(10.0, 10.0) }
		
		#============================== AMMO ==============================#
		
		Item.Type.AMMO:
			item.name = specific_name if specific_name != "" else "GenericAmmo"
			match item.name:
				
				"Small_blast":
					item.damage = 30.0
					item.ammo_start_speed = 2000.0
					item.description = "Это выстрел. Его не должно быть в инвентаре..."
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 0.1
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
				_:
					item.damage = 0.0
					item.ammo_start_speed = 10.0
					item.description = "Ошибка: Неизвестный снаряд"
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Rectangle", "extents": Vector2(10.0, 10.0) }
		
		#============================== ARMOR ==============================#
		
		Item.Type.ARMOR:
			item.name = specific_name if specific_name != "" else "GenericArmor"
			match item.name:
				
				
				
				"Standard suit: helmet":
					item.armor = 4.0
					item.is_sealed = true
					item.description = "Легкий шлем"
					item.icon = preload("res://Textures/items_textures/armor/standard_suit/Standard_suit_helmet.png")
					item.mass = 10.0
					item.armor_placing_idx = 1
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.radioactivity_limit = 25.0  # условно мкЗв/ч
					item.safe_temp_min = - 50.0
					item.safe_temp_max = 50.0
				
				"Standard suit: upper":
					item.armor = 8.0
					item.is_sealed = true
					item.description = "Легкий скафандр, верхняя чать"
					item.icon = preload("res://Textures/items_textures/armor/standard_suit/Standard_suit_upper.png")
					item.mass = 20.0
					item.armor_placing_idx = 2
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.radioactivity_limit = 25.0
					item.safe_temp_min = - 50.0
					item.safe_temp_max = 50.0
					
				"Standard suit: lower":
					item.armor = 8.0
					item.is_sealed = true
					item.description = "Легкий скафандр, нижняя чать"
					item.icon = preload("res://Textures/items_textures/armor/standard_suit/Standard_suit_lower.png")
					item.mass = 20.0
					item.armor_placing_idx = 3
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.radioactivity_limit = 25.0
					item.safe_temp_min = - 50.0
					item.safe_temp_max = 50.0
					
				"Standard suit: backpack":
					item.armor = 2.0
					item.is_sealed = true
					item.has_craft = false
					item.description = "Легкий шлем"
					item.icon = preload("res://Textures/items_textures/armor/standard_suit/Standard_suit_backback.png")
					item.mass = 10.0
					item.armor_placing_idx = 4
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.max_energy = 10000.0
					item.current_energy = 10000.0
					item.max_oxygen = 10000.0
					item.current_oxygen = 10000.0
				
					item.base_power_consumption = 2.0          # базовый расход в секунду
					item.movement_power_multiplier = 1.5       # множитель при движении
				
				
				
				"Survival suit: helmet":
					item.armor = 4.0
					item.is_sealed = true
					item.description = "Шлем спасательного костюма. Хорошая защищенность от среды"
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 15.0
					item.armor_placing_idx = 1
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.radioactivity_limit = 100.0  # условно мкЗв/ч
					item.safe_temp_min = - 100.0
					item.safe_temp_max = 100.0
				
				"Survival suit: upper":
					item.armor = 8.0
					item.is_sealed = true
					item.description = "Спасательный костюм, верхняя чать. Хорошая защищенность от среды"
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 30.0
					item.armor_placing_idx = 2
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.radioactivity_limit = 100.0
					item.safe_temp_min = - 100.0
					item.safe_temp_max = 100.0
					
				"Survival suit: lower":
					item.armor = 8.0
					item.is_sealed = true
					item.description = "Спасательный костюм, нижняя чать. Хорошая защищенность от среды"
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 30.0
					item.armor_placing_idx = 3
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.radioactivity_limit = 100.0
					item.safe_temp_min = - 100.0
					item.safe_temp_max = 100.0
					
				"Survival suit: backpack":
					item.armor = 2.0
					item.is_sealed = true
					item.has_craft = true
					item.description = "Рюкзак спасательного костюма. Встроеннуая крафт-станция, запас энергии и воздуха"
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 20.0
					item.armor_placing_idx = 4
					item.collision_params = { "shape": "Capsule", "radius": 3.0, "height": 8.0 }
					
					item.max_energy = 40000.0
					item.current_energy = 40000.0
					item.max_oxygen = 40000.0
					item.current_oxygen = 40000.0
				
					item.base_power_consumption = 3.0          # базовый расход в секунду
					item.movement_power_multiplier = 2.0       # множитель при движении
				
				
				_:
					item.damage = 0.0
					item.ammo_start_speed = 10.0
					item.description = "Ошибка: Неизвестный снаряд"
					item.icon = preload("res://Textures/items_textures/ammo_blast.png")
					item.mass = 200.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
				
		
		#============================== CONSUM_BAR ==============================#
		
		Item.Type.CONSUM_BAR:
			item.name = specific_name if specific_name != "" else "GenericConsumBar"
			match item.name:
				"OxygenCylinder":
					item.description = "Заполненный кислородный баллон (10000 ед. O₂)"
					item.icon = preload("res://Textures/items_textures/consum/oxygen_cylinder.png") # замени на свою текстуру
					item.mass = 20.0
					item.collision_params = { "shape": "Capsule", "radius": 8.0, "height": 16.0 }
					item.max_capacity = 10000.0
					item.current_capacity = 10000.0
					item.capacity_unit = "O₂"
				
				"Battery":
					item.description = "Энергетическая батарея"
					item.icon = preload("res://Textures/items_textures/consum/battery.png")
					item.mass = 5.0
					item.collision_params = { "shape": "Capsule", "radius": 6.0, "height": 12.0 }
					item.max_capacity = 5000.0
					item.current_capacity = 5000.0
					item.capacity_unit = "Энергия"
				
				_:
					item.description = "Ошибка: Неизвестный CONSUM_BAR"
					item.icon = preload("res://Textures/items_textures/item_drill.png")
					item.mass = 10.0
					item.collision_params = { "shape": "Circle", "radius": 8.0 }
					item.max_capacity = 100.0
					item.current_capacity = 0.0
					item.capacity_unit = "ед."
		
		
		
	item.max_stack_size = item_stack_sizes.get(item_type, 1)
	item.quantity = 1  # По умолчанию 1 (при pickup/drop)
	
	
	return item







#
#static func configure_block(block_name: String) -> Dictionary:
	#if block_types.has(block_name):
		#return block_types[block_name]
	#else:
		#return {"health": 100.0, "drop_item": "Antracite", "atlas_coords": Vector2i(1, 1)}  # Изменено: Дефолт на antracite
#



static func get_item_by_name(item_name: String) -> Item:
	var priority = [
		Item.Type.RESOURCE,
		Item.Type.PART,
		Item.Type.MATERIAL,
		Item.Type.ALLOY,
		Item.Type.COMPONENT,
		Item.Type.TOOL,
		Item.Type.WEAPON,
		Item.Type.CONSUM,
		Item.Type.PLACEABLE,
		Item.Type.AMMO
	]
	
	for t in priority:
		var item = configure_item(t, item_name)
		# === ИСПРАВЛЕНИЕ: теперь пропускаем «неизвестный» для данного типа ===
		if item and item.name == item_name and not item.description.begins_with("Ошибка:"):
			return item
	
	# Если ничего не нашли — последний fallback
	return configure_item(Item.Type.RESOURCE, item_name)





# === ПРЕДЫДУЩАЯ ВЕРСИЯ get_building_blueprints (оригинал, закомментирована) ===
# func get_building_blueprints() -> Array[TileResource]:
# 	var blueprints: Array[TileResource] = []
# 	blueprints.assign(tile_resources.values())
# 	return blueprints
# 
# 
# 
# 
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
