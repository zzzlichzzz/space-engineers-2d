### скрипт item_resource.gd - Ресурс для хранения данных о предмете ###

###лучше сюда постепенно перенести логику, связанную с выбором параметров предмета
@tool
extends Resource

class_name Item

enum Type {
	RESOURCE,
	MATERIAL, ALLOY,
	PART, COMPONENT,
	TOOL, WEAPON,
	CONSUM,
	PLACEABLE,
	AMMO,
	ARMOR,
	CONSUM_BAR,
	}
var collision_params: Dictionary = {}  # Хранит тип формы и параметры (например, { "shape": "Circle", "radius": 8.0 })

@export var name: String = "Item"
@export var description: String = "Описание предмета"
@export var icon: Texture2D
@export var current_type: Type = Type.RESOURCE


@export var damage: float = 0.0
@export var use_cooldown: float = 0.3

@export var mass: float = 0.0
@export var ammo_item: String = ""  # строка для имени снаряда для оружия
@export var ammo_start_speed: float = 0.0

@export var quantity: int = 1  # Текущее количество в слоте
@export var max_stack_size: int = 1  # Максимум в стеке (перезаписывается в Global)




###========== параметры для снаряжения ==========###

@export var max_integrity: float = 100.0 # процент прочности
@export var current_integrity: float = 100.0

@export var armor_placing_idx: int = 0  # индекс расположения, 0 - свободное расположение
@export var is_sealed: bool = false
@export var has_craft: bool = false
# 1 - шлем
# 2 - основной
# 3 - "штаны"
# 4 - рюкзак - именно от него зависит энергия и кислород. параметры брони, герметичности и сопротивлений не учитываются



# запас энергии, кислорода, сопротивление радиации, min\max температуры
# сопротивление радиации и температуре выбирается по минимальному значению из надетого снаряжения

@export var armor: float = 0.0 # броня суммируется 

@export var max_energy: float = 0.0
@export var current_energy: float = 0.0

@export var max_oxygen: float = 0.0
@export var current_oxygen: float = 0.0

@export var radioactivity_limit: float = 5.0 # условно мкЗв/ч

@export var safe_temp_min: float = -50.0 # надо проверить генерацию планет на числа
@export var safe_temp_max: float = 50.0

@export var base_power_consumption: float = 1.0          # базовый расход в секунду
@export var movement_power_multiplier: float  = 1.0       # множитель при движении
@export var max_power_output: float  = 1.0               # максимальная мощность системы



###========== параметры для CONSUM_BAR (новое!) ==========###
# Нестакающийся предмет со шкалой (батарейки, кислородные баллоны и т.д.)
@export var max_capacity: float = 0.0      # максимальная ёмкость (например 10000 O₂)
@export var current_capacity: float = 0.0  # текущее заполнение
@export var capacity_unit: String = ""     # единица измерения ("O₂", "Энергия", "%" и т.д.)



###____________________КОНЕЦ СКРИПТА____________________###
