### скрипт inventory.gd - скрипт инвентаря персонажа ###
### объект инвентаря дочерний объекту персонажа ###

extends Control
class_name Inventory

@onready var root = Global.root

var items: Array[Item] = []
var max_items: int = 34 # Максимальное количество слотов
var max_equip_items: int = 4
var quick_access_slots: Array[int] = [-1, -1, -1, -1, -1, -1, -1, -1, -1, -1] # 10 слотов
var inventory_ui: Node  # Ссылка на InventoryUI
var quick_access_scene: Control
var active_quick_slot: int = -1  # Активный слот быстрого доступа (по умолчанию 0)
var player : Node = null
var game_world_scene: Node2D = null
var item_scene = preload("res://item_scene.tscn")  # Предзагрузка сцены dropped item

func _ready():
	items.resize(max_items) # Задаём размер массива
	for i in range(max_items):
		items[i] = null # Инициализируем все слоты как пустые
	quick_access_slots.resize(10)
	player = get_parent()
	if player:
		game_world_scene = player.get_parent()  # Инициализация сцены мира
		if not game_world_scene:
			print(root.log_string, "Inventory: _ready: Предупреждение: game_world_scene не найден!")
	else:
		print(root.log_string, "Inventory: _ready: ошибка инициализации: игрок не найден!")
	if quick_access_scene:  # Синхронизируем начальный активный слот
		quick_access_scene.update_quick_access_ui()

func add_item(item: Item):
	for i in range(max_items):
		if items[i] == null: # Если слот пуст
			items[i] = item
			#print("player.inventory: Добавлен предмет: ", item.name, " в слот ", i)
			if inventory_ui:
				inventory_ui.create_inventory_ui()  # Прямой вызов
			return true
	#print("player.inventory: Инвентарь полон, нельзя добавить предмет: ", item.name)
	return false



func remove_item(index: int):
	if index >= 0 and index < max_items and items[index] != null:
		var item = items[index]
		items[index] = null
		#print("player.inventory: Удалён предмет: ", item.name, " из слота ", index)
		for i in range(quick_access_slots.size()):
			if quick_access_slots[i] == index:
				quick_access_slots[i] = -1
				#print("Inventory: Очищен слот быстрого доступа ", i, " из-за удаления предмета из инвентаря")
				if active_quick_slot == i:
					set_active_quick_slot(-1)  # Сбрасываем активный слот через метод
		if inventory_ui:
				inventory_ui.create_inventory_ui()  # Прямой вызов
		if quick_access_scene:
			quick_access_scene.update_quick_access_ui()


func get_items() -> Array[Item]:
	return items

func get_item(index: int) -> Item:
	if index >= 0 and index < max_items:
		return items[index]
	return null
	



func pickup_item(item_instance: Node2D) -> bool:
	var item = Global.configure_item(item_instance.current_type, item_instance.item_name)
	if item_instance.has_method("get_custom_properties"):  # Пример: Если в будущем добавим метод для уникальных свойств
		var custom_props = item_instance.get_custom_properties()
		for prop in custom_props:
			if item.has_property(prop):  # Проверяем, есть ли такое свойство в Item
				item.set(prop, custom_props[prop])
			else:
				print(root.log_string, "WARNING! Inventory: pickup_item: Неизвестное свойство '%s' в item_instance" % prop)
	# Проверяем, удалось ли создать предмет
	if not item:
		print(root.log_string, "WARNING! Inventory: pickup_item: Не удалось создать предмет: ", item_instance.item_name)
		return false
	
	var added = add_item(item)
	if added:
		item_instance.queue_free()
		#print(root.log_string, "Inventory: pickup_item: Подобран предмет '%s' с массой %.1f" % [item.name, item.mass])
	return added



func drop_item(index: int):
	var item = get_item(index)
	if not item:
		print(root.log_string, "WARNING! Inventory: drop_item: Предмет не найден в слоте ", index)
		return
	
	if not player:
		print(root.log_string, "WARNING! Inventory: drop_item: Игрок не инициализирован!")
		return
	
	if not game_world_scene:
		game_world_scene = player.get_parent()
		if not game_world_scene:
			print(root.log_string, "WARNING! Inventory: drop_item: game_world_scene не найден!")
			return
	
	# Создаём экземпляр dropped item
	var item_instance = item_scene.instantiate()
	# Устанавливаем имя предмета для логики
	item_instance.configure_item_type(item.current_type, item.name)
	
	# Добавляем в мир и настраиваем позицию/скорость
	game_world_scene.add_child(item_instance)
	item_instance.global_position = player.global_position + Vector2(32, 0) # Появляется рядом с игроком
	item_instance.linear_velocity = player.linear_velocity 
	item_instance.apply_impulse(Vector2(100, 0))
	
	# Удаляем из инвентаря (это обновит UI и quick access автоматически)
	self.remove_item(index)
	
	## Предотвращение моментального подбора обратно (закомментировано, как в оригинале)
	item_instance.set_deferred("monitoring", false)
	await get_tree().create_timer(0.2).timeout
	item_instance.set_deferred("monitoring", true)
	
	#print(root.log_string, "Inventory: drop_item: Выброшен предмет '%s' из слота %d в мир" % [item.name, index])




func assign_to_quick_access(inventory_index: int, slot_index: int) -> bool:
	if inventory_index < 0 or inventory_index >= max_items or items[inventory_index] == null:
		print(root.log_string, "Inventory: Нельзя назначить предмет, индекс:", inventory_index)
		return false
	if slot_index < 0 or slot_index >= quick_access_slots.size():
		print(root.log_string, "Inventory: Неверный слот быстрого доступа:", slot_index)
		return false
		
	# Очищаем предыдущий слот, где этот предмет уже назначен
	for i in range(quick_access_slots.size()):
		if quick_access_slots[i] == inventory_index and i != slot_index:
			quick_access_slots[i] = -1
			#print("Inventory: Предмет удалён из предыдущего слота быстрого доступа:", i)
	
		
	# Назначаем предмет в новый слот
	quick_access_slots[slot_index] = inventory_index
	#print("Inventory: Назначен предмет в быстрый слот ", slot_index, "из инвентаря ", inventory_index)
	if inventory_ui:
		inventory_ui.create_inventory_ui()
		if quick_access_scene:
			quick_access_scene.update_quick_access_ui() # Обновляем UI (если есть ссылка)
		else:
			print(root.log_string, "Inventory: quick_access_scene не найден для обновления!")
	return true



func assign_to_equipment(inventory_index: int, equip_index: int) -> bool:
	if inventory_index < 0 or inventory_index >= max_items or items[inventory_index] == null:
		print(root.log_string, "Inventory: Нельзя назначить предмет в снаряжение, индекс:", inventory_index)
		return false
	if equip_index < 0 or equip_index >= max_equip_items:
		print(root.log_string, "Inventory: Неверный слот снаряжения:", equip_index)
		return false
	
	
	var item = items[inventory_index]
	## Проверка типа предмета (будущая логика)
	#if item.current_type != Item.Type.TOOL: # Предположим, только инструменты в снаряжение
		#print("Inventory: Нельзя экипировать ", item.name, " - требуется тип TOOL")
		#return false
	
	# Обмен предметами
	var equip_slot = 30 + equip_index
	var temp_item = items[equip_slot]
	items[equip_slot] = item
	items[inventory_index] = temp_item
	#print("Inventory: Обмен предметами: ", item.name, " в слот снаряжения ", equip_slot)
	# Обновляем характеристики (будущая логика)
	#apply_equipment_effects(item, equip_index)
	
	if inventory_ui:
		inventory_ui.create_inventory_ui()
	return true




#func apply_equipment_effects(item: Item, equip_index: int):
	## Пример логики изменения характеристик
	#if item and player:
		#match equip_index:
			#0: # Предположим, слот 0 - шлем
				#player.max_health += 10 # Пример: +10 к здоровью
				#print("Inventory: Экипирован шлем ", item.name, ", здоровье +10")
			#1: # Слот 1 - броня
				#player.defense += 5 # Пример: +5 к защите
				#print("Inventory: Экипирована броня ", item.name, ", защита +5")
			#2: # Слот 2 - оружие
				#player.attack += 15 # Пример: +15 к атаке
				#print("Inventory: Экипировано оружие ", item.name, ", атака +15")
			#3: # Слот 3 - аксессуар
				#player.speed += 2 # Пример: +2 к скорости
				#print("Inventory: Экипирован аксессуар ", item.name, ", скорость +2")
#
#


func set_active_quick_slot(slot_index: int):
	if slot_index < 0 or slot_index >= quick_access_slots.size():
		slot_index = -1  # Сбрасываем на -1, если индекс некорректный
		print(root.log_string, "Inventory: Некорректный индекс слота: ", slot_index)
	active_quick_slot = slot_index
	if quick_access_scene:
		quick_access_scene.update_quick_access_ui()  # Обновляем UI панели
	else:
		print(root.log_string, "Inventory: quick_access_scene не инициализирован!")
	if player:
		player.update_tool_orientation()  # Обновляем инструмент игрока
	else:
		print(root.log_string, "Inventory: Игрок не инициализирован!")
	#print("Inventory: Активный слот быстрого доступа установлен на: ", slot_index)




func _input(event):
	if event is InputEventKey and event.pressed:
		if not player:
			player = get_parent()
			if not player:
				print(root.log_string, "Inventory: _input: ошибка инициализации: игрок не родитель персонажа!")
			return
		# Обработка клавиш 0–9 (с учётом нумерации с 0)
		for i in range(10):
			if event.is_action_pressed("quick_slot_" + str(i + 1)):
				#print("Inventory: _input: Нажата клавиша для слота ", i)
				set_active_quick_slot(i)
				break
	
func get_quick_access_item(slot_index: int) -> Item:
	if slot_index < 0 or slot_index >= quick_access_slots.size():
		return null
	var inventory_index = quick_access_slots[slot_index]
	if inventory_index != -1:
		return get_item(inventory_index)
	return null

func use_quick_access_item(slot_index: int):
	var item = get_quick_access_item(slot_index)
	if item:
		# print("Используем предмет:", item.name, "из слота", slot_index)
		match item.current_type:
			Item.Type.RESOURCE:
				print(root.log_string, "Inventory: Это ресурс ", item.name, " - нельзя использовать как инструмент")
			Item.Type.TOOL:
				#print("Inventory: use_quick_access_item: Активируем инструмент ", item.name)
				player.use_tool(item)
			Item.Type.WEAPON:
				#print("Inventory: use_quick_access_item: Активируем инструмент ", item.name)
				if item.ammo_item != "":
					var ammo_item = Global.configure_item(Item.Type.AMMO, item.ammo_item)
					player.use_weapon(ammo_item)  # Вызываем метод использования инструмента на игроке
				else:
					print(root.log_string, "Inventory: Ошибка: Оружие ", item.name, " не имеет назначенного снаряда")
		#else: - кажется это не работает с методом match
			#print("Inventory: Слот быстрого доступа ", slot_index, " пуст")
##print("Используем предмет:", item.name, "из слота", slot_index)
		## Пример логики использования
		#if item.name == "HealthPotion":
			#player.current_health = min(player.current_health + 20, player.max_health)
		#var inventory_index = quick_access_slots[slot_index]
		#items[inventory_index] = null
		#quick_access_slots[slot_index] = -1
		#if inventory_ui:
			#inventory_ui.create_inventory_ui()
			#inventory_ui.update_quick_access_ui()


###____________________КОНЕЦ СКРИПТА____________________######
