@tool
extends Resource
class_name TileResource

## Основные данные о строящемся блоке
@export var block_name: String = "new_block"          # уникальный идентификатор
@export var display_name: String = "Новый блок"
@export var description: String = ""


## === поля для природных тайлов ===
@export var drop_item: String = ""                  # что выпадает при разрушении
@export var is_natural: bool = true
@export var is_ore: bool = false
@export var generation_probability: float = 0.0     # для выбора руды в генераторе


## Фазы строительства
enum Phase {
	BLUEPRINT,      # только чертёж (полупрозрачный каркас)
	CONSTRUCTING,   # в процессе (можно показывать прогресс)
	COMPLETED       # полностью готовый блок
}

@export var max_health: float = 100.0
@export var mass_per_tile: float = 1000.0  # можно переопределять Global.mass_per_tile

## какой инструмент нужен для строительства
@export var required_tool: String = "Welder"   # "Welder", "Wrench", "Screwdriver" и т.д.


## Визуалы и поведение для каждой фазы
@export var phase_data: Dictionary = {
	 Phase.BLUEPRINT: {
		"source_id": 0,                     # source_id из вашего TileSet
		"atlas_coords": Vector2i(0, 0),     # координаты в атласе для чертежа
		"modulate": Color(0.4, 0.6, 1.0, 0.6),  # полупрозрачный синий
		"z_index_offset": 0,
		"is_operational": false,
		"has_collision": false,             # чертежи обычно не коллидируют
	},
	Phase.CONSTRUCTING: {
		"source_id": 0,
		"atlas_coords": Vector2i(0, 1),
		"modulate": Color(1.0, 0.8, 0.4, 1.0),
		"z_index_offset": 5,
		"is_operational": false,
		"has_collision": true,
		# Можно добавить "progress_frames" если хочешь анимированный прогресс
	},
	Phase.COMPLETED: {
		"source_id": 0,
		"atlas_coords": Vector2i(1, 1),
		"modulate": Color.WHITE,
		"z_index_offset": 0,
		"is_operational": true,
		"has_collision": true,
	}
}

## Что нужно для постройки (как в Space Engineers)
@export var build_requirements: Array[Dictionary] = [
	# Пример:
	# {"item_name": "IronPlate", "quantity": 4},
	# {"item_name": "GlassPlate", "quantity": 2},
]

## Время строительства (в секундах) — можно сделать 0 для мгновенных блоков
@export var build_time: float = 8.0

## Дополнительные свойства готового блока
@export var category: String = "structure"  # "structure", "wall", "floor", "machine", "thruster" и т.д.
@export var is_solid: bool = true
@export var provides_power: float = 0.0
@export var storage_capacity: int = 0
@export var is_thruster: bool = false
@export var custom_data: Dictionary = {}   # для любых специфических параметров

## Вспомогательные методы
func get_phase_visual(phase: int) -> Dictionary:
	return phase_data.get(phase, phase_data[TileResource.Phase.COMPLETED])

func get_source_id(phase: Phase = Phase.COMPLETED) -> int:
	return get_phase_visual(phase).get("source_id", 0)

func get_atlas_coords(phase: Phase = Phase.COMPLETED) -> Vector2i:
	return get_phase_visual(phase).get("atlas_coords", Vector2i(1, 1))

func get_drop_item() -> String:
	return drop_item


func get_required_items() -> Array:
	var items = []
	for req in build_requirements:
		if req.has("item_name"):
				items.append(Global.get_item_by_name(req.item_name))
	return items
