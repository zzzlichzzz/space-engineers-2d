### скрипт item_resource.gd - Ресурс для хранения данных о предмете ###

###лучше сюда постепенно перенести логику, связанную с выбором параметров предмета

extends Resource

class_name Item

enum Type {RESOURCE, TOOL, WEAPON, CONSUM, PLACEABLE, AMMO}
var collision_params: Dictionary = {}  # Хранит тип формы и параметры (например, { "shape": "Circle", "radius": 8.0 })

@export var name: String = "Item"
@export var description: String = "Описание предмета"
@export var icon: Texture2D
@export var current_type: Type = Type.RESOURCE

@export var damage: float = 0.0
@export var mass: float = 0.0
var ammo_item: String = ""  # строка для имени снаряда для оружия
var ammo_start_speed: float = 0.0



###____________________КОНЕЦ СКРИПТА____________________###
