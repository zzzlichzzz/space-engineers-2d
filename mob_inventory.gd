### скрипт mob_inventory.gd - скрипт инвентаря мобов и npc ###
### объект инвентаря моба является дочерним mob_scene ###

extends Control

class_name MobInventory

@onready var root = Global.root

var items: Array[Item] = []
var max_items: int = 10
var max_equip_items: int = 0
var mob: Node = null
var game_world_scene: Node2D = null
var item_scene = preload("res://item_scene.tscn")  # Предзагрузка сцены dropped item

func _ready():
	items.resize(max_items) # Задаём размер массива
	for i in range(max_items):
		items[i] = null # Инициализируем все слоты как пустые
	mob = get_parent()
	if mob:
		game_world_scene = mob.get_parent()  # Инициализация сцены мира
		if not game_world_scene:
			print(root.log_string, "MobInventory: _ready: Предупреждение: game_world_scene не найден!")
	else:
		print(root.log_string, "MobInventory: _ready: ошибка инициализации: моб не найден!")


func add_item(item: Item) -> bool:
	for i in range(max_items):
		if items[i] == null: # Если слот пуст
			items[i] = item
			#print(root.log_string, "MobInventory: Добавлен предмет: ", item.name, " в слот ", i)
			return true
	#print(root.log_string, "MobInventory: Инвентарь полон, нельзя добавить предмет: ", item.name)
	return false

func remove_item(index: int) -> bool:
	if index >= 0 and index < max_items and items[index] != null:
		var item = items[index]
		items[index] = null
		#print(root.log_string, "MobInventory: Удалён предмет: ", item.name, " из слота ", index)
		return true
	return false

func get_items() -> Array[Item]:
	return items

func get_item(index: int) -> Item:
	if index >= 0 and index < max_items:
		return items[index]
	return null

func pickup_item(item_instance: Node2D) -> bool:
	var item = Item.new()
	item.name = item_instance.item_name
	item.description = item_instance.item_description
	item.current_type = item_instance.current_type
	item.damage = item_instance.damage
	item.icon = item_instance.icon
	var added = add_item(item)
	if added:
		item_instance.queue_free()
		#print(root.log_string, "MobInventory: Подобран предмет: ", item.name)
	return added

func drop_item(index: int):
	var item = get_item(index)
	if not item:
		print(root.log_string, "WARNING! MobInventory: drop_item: Предмет не найден в слоте ", index)
		return
	
	if not mob:
		print(root.log_string, "WARNING! MobInventory: drop_item: Моб не инициализирован!")
		return
	
	if not game_world_scene:
		game_world_scene = mob.get_parent()
		if not game_world_scene:
			print(root.log_string, "WARNING! MobInventory: drop_item: game_world_scene не найден!")
			return
	
	# Создаём экземпляр dropped item
	var item_instance = item_scene.instantiate()
	item_instance.configure_item_type(item.current_type, item.name)
	
	# Добавляем в мир и настраиваем позицию/скорость
	game_world_scene.add_child(item_instance)
	item_instance.global_position = mob.global_position + Vector2(32, 0)
	item_instance.linear_velocity = mob.linear_velocity 
	item_instance.apply_impulse(Vector2(100, 0))
	
	# Удаляем из инвентаря
	remove_item(index)
	
	## Предотвращение моментального подбора обратно
	#item_instance.set_deferred("monitoring", false)
	#await get_tree().create_timer(0.2).timeout
	#item_instance.set_deferred("monitoring", true)
	#
	#print(root.log_string, "MobInventory: drop_item: Выброшен предмет '%s' из слота %d в мир" % [item.name, index])
	
func use_item(index: int):
	var item = get_item(index)
	if item:
		match item.current_type:
			Item.Type.RESOURCE:
				print(root.log_string, "MobInventory: Это ресурс ", item.name, " - нельзя использовать как инструмент")
			Item.Type.TOOL:
				#print(root.log_string, "MobInventory: Активируем инструмент ", item.name)
				mob.use_tool(item)  # Вызываем метод использования инструмента на мобу
			Item.Type.CONSUM:
				# Пример логики для расходников (например, здоровье)
				if item.name == "HealthPotion":
					mob.current_health = min(mob.current_health + 20, mob.max_health)
					#print(root.log_string, "MobInventory: Использован ", item.name, ", здоровье моба: ", mob.current_health)
					remove_item(index)


###____________________КОНЕЦ СКРИПТА____________________###
