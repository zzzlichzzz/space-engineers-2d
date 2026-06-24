@tool
extends Resource
class_name StructureResource

## Ресурс для описания многоблочных структур (солнечные панели, двигатели, реакторы и т.д.)
## Размещаются по системе тайлов на TiledBody, но используют отдельную механику коллизий и поведения.

@export var structure_name: String = "new_structure"
@export var display_name: String = "Новая структура"
@export var description: String = ""

## Размер в тайлах (ширина x высота). Якорь обычно в (0,0) — верхний левый или центр.
@export var size: Vector2i = Vector2i(2, 1)

## Смещение якоря относительно верхнего-левого угла bounding box (0,0 = верхний левый)
@export var anchor_offset: Vector2i = Vector2i(0, 0)

## Относительные клетки, которые занимает структура (относительно anchor cell)
## Пример для 2x1 горизонтальной панели: [Vector2i(0,0), Vector2i(1,0)]
##
## ВАЖНО: После StructureResource.new() нельзя делать прямое присваивание `foo = [...]`.
## Нужно использовать .assign([...]) — иначе Godot 4 выдаёт ошибку типизированного массива.
@export var occupied_cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]

## Фазы строительства (аналог TileResource.Phase)
enum Phase {
	BLUEPRINT,
	CONSTRUCTING,
	COMPLETED
}

## Визуальные данные по фазам (для будущей поддержки tile-based частей или общей текстуры)
## Пока используем fallback на default_blueprint + modulate
@export var phase_data: Dictionary = {
	Phase.BLUEPRINT: {
		"modulate": Color(0.4, 0.6, 1.0, 0.55),
		"z_index_offset": 10,
		"has_collision": false,
		"is_operational": false
	},
	Phase.CONSTRUCTING: {
		"modulate": Color(1.0, 0.85, 0.4, 1.0),
		"z_index_offset": 15,
		"has_collision": true,
		"is_operational": false
	},
	Phase.COMPLETED: {
		"modulate": Color.WHITE,
		"z_index_offset": 5,
		"has_collision": true,
		"is_operational": true
	}
}

## Требования к постройке (точно как у TileResource)
@export var build_requirements: Array[Dictionary] = [
	# {"item_name": "IronPlate", "quantity": 10},
	# {"item_name": "GlassPlate", "quantity": 4},
]

@export var build_time: float = 15.0
@export var max_health: float = 250.0
@export var mass: float = 800.0   # общая масса структуры

@export var required_tool: String = "Welder"

## Категория для меню строительства (должна совпадать с CATEGORIES в building_ui_scene.gd)
@export var category: String = "Электричество"

## Специфические свойства структуры (для солнечной панели и т.п.)
@export var provides_power: float = 0.0   # кВт в готовом состоянии
@export var is_rotatable: bool = true
@export var custom_data: Dictionary = {}

## Вспомогательные методы (аналог TileResource)

func get_phase_visual(phase: int) -> Dictionary:
	return phase_data.get(phase, phase_data[StructureResource.Phase.COMPLETED])

func get_occupied_cells(anchor: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for rel in occupied_cells:
		result.append(anchor + rel)
	return result

# ====================== РОТАЦИЯ СТРУКТУР (Phase 1: < > при строительстве) ======================
# orientation: 0 = North (0°), 1 = East (90°), 2 = South (180°), 3 = West (270°)
# Все повороты — по часовой стрелке (стандарт для 2D).

func _rotate_vec2i(v: Vector2i, orientation: int) -> Vector2i:
	match orientation % 4:
		0: return v
		1: return Vector2i(-v.y, v.x)   # 90° CW
		2: return Vector2i(-v.x, -v.y)  # 180°
		3: return Vector2i(v.y, -v.x)   # 270° CW
	return v

func get_occupied_cells_rotated(anchor: Vector2i, orientation: int = 0) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for rel in occupied_cells:
		var rotated_rel = _rotate_vec2i(rel, orientation)
		result.append(anchor + rotated_rel)
	return result

func get_rotated_local_offset(base_offset: Vector2, orientation: int) -> Vector2:
	# Поворачивает локальное смещение (например, seat_offset или nozzle_offset) относительно ориентации структуры
	match orientation % 4:
		0: return base_offset
		1: return Vector2(-base_offset.y, base_offset.x)
		2: return Vector2(-base_offset.x, -base_offset.y)
		3: return Vector2(base_offset.y, -base_offset.x)
	return base_offset

func get_bounding_rect_rotated(anchor: Vector2i, orientation: int = 0) -> Rect2i:
	# Для Phase 1 можно использовать обычный get_bounding_rect + поворот точек, но для простоты
	# пока оставляем старый bounding rect (центр всё равно считается по геометрии).
	# При необходимости — доработаем.
	return get_bounding_rect(anchor)

func get_bounding_rect(anchor: Vector2i) -> Rect2i:
	var min_x = 999999
	var min_y = 999999
	var max_x = -999999
	var max_y = -999999
	for rel in occupied_cells:
		var c = anchor + rel
		min_x = min(min_x, c.x)
		min_y = min(min_y, c.y)
		max_x = max(max_x, c.x)
		max_y = max(max_y, c.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


# ====================== ВИЗУАЛЬНОЕ ПОЗИЦИОНИРОВАНИЕ (для якорной клетки) ======================
# anchor-ячейка — это "один конкретный тайл", относительно которого структура
# поворачивается и центрируется. Этот метод возвращает правильное смещение
# для Sprite (с centered = true), чтобы после поворота визуал был привязан именно к ней.

func get_visual_sprite_local_position(orientation: int) -> Vector2:
	"""
	Универсальный расчёт sprite.position (локальная позиция внутри rotated container).

	Возвращает НЕповёрнутый вектор от центра якорной клетки до центра структуры
	(для orientation=0, т.е. как в occupied_cells).
	Контейнер (или preview) поворачивается на orientation * PI/2 — вектор автоматически
	орбитит вокруг якоря. 

	Это правильная модель: anchor cell center = pivot, container.rotation = угол,
	sprite.position = base_offset (этот метод), sprite.rotation=0, centered=true.

	anchor_offset пока не влияет (все текущие структуры используют rel (0,0) как якорь).
	Работает для любых размеров: 1x1, 2x1, 3x2 и т.д.
	"""
	var tile: float = Global.tile_size

	var bounds: Rect2i = get_bounding_rect(Vector2i.ZERO)
	var size_pixels: Vector2 = Vector2(bounds.size) * tile

	# Вектор от центра якорной клетки до центра структуры (в model space orientation 0)
	var half_structure: Vector2 = size_pixels / 2.0
	var half_tile: Vector2 = Vector2(tile, tile) / 2.0
	var unrot_center_offset: Vector2 = half_structure - half_tile

	# orientation param принимается для совместимости, но offset base — всегда один.
	# Поворот применяется извне через rotation контейнера/коллизии.
	return unrot_center_offset

func get_required_items() -> Array:
	var items = []
	for req in build_requirements:
		if req.has("item_name"):
			items.append(Global.get_item_by_name(req.item_name))
	return items

func get_drop_items() -> Array[Dictionary]:
	# Для будущей разборки — возвращаем требования (упрощённо)
	return build_requirements.duplicate()

###____________________КОНЕЦ СКРИПТА structure_resource.gd____________________###
