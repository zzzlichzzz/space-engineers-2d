### скрипт inventory.gd - скрипт инвентаря персонажа ###
### объект инвентаря дочерний объекту персонажа ###

extends Control
class_name Inventory

@onready var root = Global.root

var items: Array[Item] = []
var max_items: int = 36 # Максимальное количество слотов
var max_equip_items: int = 4
var max_special_slots: int = 2
var quick_access_slots: Array[int] = [-1, -1, -1, -1, -1, -1, -1, -1, -1, -1] # 10 слотов
var inventory_ui: Node  # Ссылка на InventoryUI
var quick_access_scene: Control
var active_quick_slot: int = -1  # Активный слот быстрого доступа (по умолчанию 0)
var player : Node = null
var game_world_scene: Node2D = null
var item_scene = preload("res://item_scene.tscn")  # Предзагрузка сцены dropped item

const NORMAL_SLOTS: int = 30


# === СКОРОСТИ ЗАПОЛНЕНИЯ РЮКЗАКА ===
var oxygen_transfer_rate: float = 20.0   # единиц O₂ в секунду
var energy_transfer_rate: float = 50.0   # единиц энергии в секунду
var _last_refill_ui_update: float = 0.0    # ограничение обновлений инвентаря
const REFILL_UI_UPDATE_INTERVAL: float = 0.5  # 2 обновления в секунду


func is_stackable(item1: Item, item2: Item) -> bool:
	return item1.current_type == item2.current_type and \
			item1.name == item2.name and \
			item1.quantity < item1.max_stack_size
		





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







func add_item(new_item: Item) -> bool:
	if new_item == null or new_item.quantity <= 0:
		return false
	
	
	# === Автоматическое размещение в специализированные слоты ===
	if try_place_in_specialized_slot(new_item):
		return true
	
	# 1. Пытаемся стакировать в существующие слоты
	for i in range(NORMAL_SLOTS):
		var slot_item: Item = items[i]
		if slot_item != null and is_stackable(slot_item, new_item):
			var space_left: int = slot_item.max_stack_size - slot_item.quantity
			if space_left > 0:
				var amount_to_add: int = min(space_left, new_item.quantity)
				slot_item.quantity += amount_to_add
				new_item.quantity -= amount_to_add
				if new_item.quantity <= 0:
					if inventory_ui:
						inventory_ui.create_inventory_ui()
					return true
	
	# 2. Если осталось — ищем пустой слот
	if new_item.quantity > 0:
		while new_item.quantity > 0:
			var placed = false
			for i in range(NORMAL_SLOTS):
				if items[i] == null:
					var to_place = min(new_item.quantity, new_item.max_stack_size)
					var slot_item = new_item.duplicate()
					slot_item.quantity = to_place
					items[i] = slot_item
					new_item.quantity -= to_place
					placed = true
					break
			if not placed:
				if inventory_ui:
					inventory_ui.create_inventory_ui()
				return false
		if inventory_ui:
			inventory_ui.create_inventory_ui()
		return true
	
	# Очистка пустых слотов после расхода ресурсов
	for i in range(items.size()):
		if items[i] and items[i].quantity <= 0:
			items[i] = null
	
	
	# Нет места
	if inventory_ui:
		inventory_ui.create_inventory_ui()
	return false









func remove_item(index: int) -> bool:
	if index >= 0 and index < max_items and items[index] != null:
		
		if index >= 30 and index <= 33:
			# Здесь можно добавить логику снятия экипировки (удаление эффектов и т.д.)
			pass
		
		var item: Item = items[index]
		item.quantity -= 1
		if item.quantity <= 0:
			items[index] = null
			# Очищаем quick access
			for i in range(quick_access_slots.size()):
				if quick_access_slots[i] == index:
					quick_access_slots[i] = -1
					if active_quick_slot == i:
						set_active_quick_slot(-1)
		if inventory_ui:
			inventory_ui.create_inventory_ui()
		if quick_access_scene:
			quick_access_scene.update_quick_access_ui()
		return true
	
	# Очистка пустых слотов после расхода ресурсов
	for i in range(items.size()):
		if items[i] and items[i].quantity <= 0:
			items[i] = null
	
	if inventory_ui:
		inventory_ui.create_inventory_ui()
	if quick_access_scene:
		quick_access_scene.update_quick_access_ui()
	
	return false







func get_items() -> Array[Item]:
	return items






func get_item(index: int) -> Item:
	if index >= 0 and index < max_items:
		return items[index]
	return null
	








func pickup_item(item_instance: Node2D) -> bool:
	var item = Global.configure_item(item_instance.current_type, item_instance.item_name)
	item.quantity = item_instance.quantity if "quantity" in item_instance else 1
	
	
	if item.current_type == Item.Type.ARMOR and item.name.contains("backpack"):
		item.max_oxygen = item_instance.max_oxygen
		item.current_oxygen = item_instance.current_oxygen
		item.max_energy = item_instance.max_energy
		item.current_energy = item_instance.current_energy
	
	if item.current_type == Item.Type.CONSUM_BAR:
		item.max_capacity = item_instance.max_capacity
		item.current_capacity = item_instance.current_capacity
		item.capacity_unit = item_instance.capacity_unit
	
	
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





func drop_stack(index: int):
	var item: Item = get_item(index)
	if not item or item.quantity <= 0:
		return
	
	# Создаём dropped item с полным количеством
	var item_instance = item_scene.instantiate()
	item_instance.configure_item_type(item.current_type, item.name, item.quantity)
	
	
	game_world_scene.add_child(item_instance)
	item_instance.apply_instance_data(item)
	item_instance.global_position = player.global_position + Vector2(32, 0)
	item_instance.linear_velocity = player.linear_velocity 
	item_instance.apply_impulse(Vector2(100, 0))
	
	# Полностью очищаем слот
	items[index] = null
	
	# Очищаем quick access
	for i in range(quick_access_slots.size()):
		if quick_access_slots[i] == index:
			quick_access_slots[i] = -1
			if active_quick_slot == i:
				set_active_quick_slot(-1)
	
	# Защита от мгновенного подбора
	item_instance.set_deferred("monitoring", false)
	await get_tree().create_timer(0.2).timeout
	item_instance.set_deferred("monitoring", true)
	
	# Очистка пустых слотов после расхода ресурсов
	for i in range(items.size()):
		if items[i] and items[i].quantity <= 0:
			items[i] = null
	
	
	if inventory_ui:
		inventory_ui.create_inventory_ui()
	if quick_access_scene:
		quick_access_scene.update_quick_access_ui()








func drop_half(index: int):
	var item: Item = get_item(index)
	if not item or item.quantity <= 0:
		return
	
	if item.quantity == 1:
		drop_item(index)  # если 1 — просто дропаем как раньше
		return
	
	var half: int = item.quantity / 2
	
	# Создаём dropped item с половиной
	var item_instance = item_scene.instantiate()
	item_instance.configure_item_type(item.current_type, item.name, half)
	
	
	
	game_world_scene.add_child(item_instance)
	item_instance.apply_instance_data(item)
	item_instance.global_position = player.global_position + Vector2(32, 0)
	item_instance.linear_velocity = player.linear_velocity 
	item_instance.apply_impulse(Vector2(100, 0))
	
	# Уменьшаем в инвентаре
	item.quantity -= half
	if item.quantity <= 0:
		items[index] = null
		for i in range(quick_access_slots.size()):
			if quick_access_slots[i] == index:
				quick_access_slots[i] = -1
				if active_quick_slot == i:
					set_active_quick_slot(-1)
	
	item_instance.set_deferred("monitoring", false)
	await get_tree().create_timer(0.2).timeout
	item_instance.set_deferred("monitoring", true)
	
	# Очистка пустых слотов после расхода ресурсов
	for i in range(items.size()):
		if items[i] and items[i].quantity <= 0:
			items[i] = null
	
	
	if inventory_ui:
		inventory_ui.create_inventory_ui()
	if quick_access_scene:
		quick_access_scene.update_quick_access_ui()










func drop_item(index: int):
	var item: Item = get_item(index)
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
	
	# Создаём экземпляр dropped item (только 1 единица)
	var item_instance = item_scene.instantiate()
	item_instance.configure_item_type(item.current_type, item.name)
	
	
	# Добавляем в мир и настраиваем позицию/скорость
	game_world_scene.add_child(item_instance)
	item_instance.apply_instance_data(item)
	item_instance.global_position = player.global_position + Vector2(32, 0)
	item_instance.linear_velocity = player.linear_velocity 
	item_instance.apply_impulse(Vector2(100, 0))
	
	# Уменьшаем стек в инвентаре (по 1)
	item.quantity -= 1
	if item.quantity <= 0:
		items[index] = null
		# Очищаем quick access
		for i in range(quick_access_slots.size()):
			if quick_access_slots[i] == index:
				quick_access_slots[i] = -1
				if active_quick_slot == i:
					set_active_quick_slot(-1)
	
	## Предотвращение моментального подбора обратно
	item_instance.set_deferred("monitoring", false)
	await get_tree().create_timer(0.2).timeout
	item_instance.set_deferred("monitoring", true)
	
	# Очистка пустых слотов после расхода ресурсов
	for i in range(items.size()):
		if items[i] and items[i].quantity <= 0:
			items[i] = null
	
	# Обновляем UI
	if inventory_ui:
		inventory_ui.create_inventory_ui()
	if quick_access_scene:
		quick_access_scene.update_quick_access_ui()
	
	
	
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
	## Проверка типа предмета
		
	if item.current_type != Item.Type.ARMOR:
		print(root.log_string, "Inventory: Нельзя экипировать %s — это не броня (ARMOR)" % item.name)
		return false
	
	var required_placing_idx = equip_index + 1  # 0→1 (helmet), 1→2 (upper), 2→3 (lower), 3→4 (backpack)
	if item.armor_placing_idx != required_placing_idx:
		print(root.log_string, "Inventory: Неверный слот для брони! %s требует индекс %d, а слот %d ожидает %d" % 
				[item.name, item.armor_placing_idx, equip_index, required_placing_idx])
		return false
		
		
	var equip_slot = 30 + equip_index
	var old_item = items[equip_slot]
	
	# === Меняем предметы ===
	items[equip_slot] = item
	items[inventory_index] = old_item
	
	# Пересчитываем защитные параметры
	recalculate_armor_stats()
	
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
			var crafting_windows = get_tree().get_nodes_in_group("crafting_window")
			if not crafting_windows.is_empty() and crafting_windows[0].visible:
				break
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








func can_add_item(new_item: Item) -> bool:
	if new_item == null or new_item.quantity <= 0:
		return false
	
	var remaining = new_item.quantity
	
	# 1. Пытаемся стакировать
	for i in range(NORMAL_SLOTS):
		var slot_item = items[i]
		if slot_item and is_stackable(slot_item, new_item):
			var space_left = slot_item.max_stack_size - slot_item.quantity
			if space_left > 0:
				var amount = min(space_left, remaining)
				remaining -= amount
				if remaining <= 0:
					return true
	
	# 2. Сколько пустых слотов нужно
	if remaining > 0:
		var needed_slots = 0
		var temp = remaining
		while temp > 0:
			needed_slots += 1
			temp -= min(temp, new_item.max_stack_size)
		
		var empty_slots = 0
		for i in range(NORMAL_SLOTS):
			if items[i] == null:
				empty_slots += 1
		
		return empty_slots >= needed_slots
	
	return true






func apply_equipment_effects(item: Item, equip_index: int):
	if not item or not player:
		return
	
	player.total_armor += item.armor
	player.radioactivity_limit = max(player.radioactivity_limit, item.radioactivity_limit)
	player.safe_temp_min = min(player.safe_temp_min, item.safe_temp_min)
	player.safe_temp_max = max(player.safe_temp_max, item.safe_temp_max)
	
	
	# Герметичность — только если все части костюма sealed
	# (простая логика: если надели sealed-часть — проверяем все)
	var all_sealed = true
	for i in range(4):
		var eq = get_item(30 + i)
		if eq and eq.current_type == Item.Type.ARMOR:
			if not eq.is_sealed:
				all_sealed = false
				break
	player.is_sealed = all_sealed
	
	#print(root.log_string, "Inventory: Применены эффекты %s (armor +%.1f)" % [item.name, item.armor])





func recalculate_armor_stats():
	if not player:
		return
	
	var total_armor_value: float = 0.0
	var min_rad = 999.0
	var worst_temp_min = -999.0   # самый высокий нижний порог (самая слабая холодозащита)
	var worst_temp_max = 999.0    # самый низкий верхний порог (самая слабая теплозащита)
	var all_sealed = true
	
	var num_body_pieces: int = 0   # только helmet/upper/lower
	
	for i in range(4):
		var item = get_item(30 + i)
		if item and item.current_type == Item.Type.ARMOR:
			total_armor_value += item.armor
			
			# Самый слабый параметр
			# Только 3 части тела влияют на rad/temp/sealed
			if i < 3:
				num_body_pieces += 1
				min_rad = min(min_rad, item.radioactivity_limit)
				worst_temp_min = max(worst_temp_min, item.safe_temp_min)
				worst_temp_max = min(worst_temp_max, item.safe_temp_max)
				if not item.is_sealed:
					all_sealed = false
	
	
	# ====================== ПРИМЕНЯЕМ ======================
	player.total_armor = total_armor_value
	
	
	# Rad / Temp / Sealed — ТОЛЬКО при ПОЛНОМ костюме
	if num_body_pieces == 3:
		player.radioactivity_limit = min_rad if min_rad < 999.0 else player.BASE_RAD_LIMIT
		player.safe_temp_min = worst_temp_min if worst_temp_min > -999.0 else player.BASE_TEMP_MIN
		player.safe_temp_max = worst_temp_max if worst_temp_max < 999.0 else player.BASE_TEMP_MAX
		player.is_sealed = all_sealed
	else:
		player.radioactivity_limit = player.BASE_RAD_LIMIT
		player.safe_temp_min = player.BASE_TEMP_MIN
		player.safe_temp_max = player.BASE_TEMP_MAX
		player.is_sealed = false
	
	
	#print(root.log_string, "Inventory: Пересчитана защита | Rad: %.1f | Temp: %.0f..%.0f | Sealed: %s" % 
	#		[player.radioactivity_limit, player.safe_temp_min, player.safe_temp_max, player.is_sealed])
	




func try_place_in_specialized_slot(new_item: Item) -> bool:
	if new_item == null or new_item.quantity <= 0:
		return false
	
	var target_slot := -1
	
	# === АВТО-ЭКИПИРОВКА БРОНИ (слоты 30-33) ===
	if new_item.current_type == Item.Type.ARMOR:
		if "armor_placing_idx" in new_item:
			var equip_index = new_item.armor_placing_idx - 1
			if equip_index >= 0 and equip_index < max_equip_items:
				target_slot = 30 + equip_index
	
	# === АВТО-РАЗМЕЩЕНИЕ РАСХОДНИКОВ ===
	elif new_item.current_type == Item.Type.CONSUM_BAR:
		match new_item.name:
			"Battery":
				target_slot = 34
			"OxygenCylinder":
				target_slot = 35
	
	# Если нашли подходящий свободный специализированный слот
	if target_slot != -1 and items[target_slot] == null:
		items[target_slot] = new_item
		
		if new_item.current_type == Item.Type.ARMOR:
			recalculate_armor_stats()
		
		# Обновляем UI
		if inventory_ui:
			inventory_ui.create_inventory_ui()
		if quick_access_scene:
			quick_access_scene.update_quick_access_ui()
		
		print(root.log_string, "Inventory: Авто-размещение %s → специализированный слот %d" % [new_item.name, target_slot])
		return true
	
	return false





func auto_refill_oxygen(delta: float):
	var tank = get_item(35)
	var backpack = get_item(33)
	
	if tank and tank.current_type == Item.Type.CONSUM_BAR and tank.name == "OxygenCylinder":
		if tank.current_capacity > 0 and backpack and "current_oxygen" in backpack:
			var transfer = min(oxygen_transfer_rate * delta, tank.current_capacity, backpack.max_oxygen - backpack.current_oxygen)
			if transfer > 0:
				tank.current_capacity -= transfer
				backpack.current_oxygen += transfer
				# Обновляем UI только если нужно (экономим FPS)
				_last_refill_ui_update -= delta
				if inventory_ui and inventory_ui.visible and _last_refill_ui_update <= 0.0:
					inventory_ui.create_inventory_ui()
					_last_refill_ui_update = REFILL_UI_UPDATE_INTERVAL



func auto_refill_energy(delta: float):
	var battery = get_item(34)
	var backpack = get_item(33)
	
	if battery and battery.current_type == Item.Type.CONSUM_BAR and battery.name == "Battery":
		if battery.current_capacity > 0 and backpack and "current_energy" in backpack:
			var transfer = min(energy_transfer_rate * delta, 
							 battery.current_capacity, 
							 backpack.max_energy - backpack.current_energy)
			if transfer > 0:
				battery.current_capacity -= transfer
				backpack.current_energy += transfer
				# Обновляем UI только если инвентарь открыт
				_last_refill_ui_update -= delta
				if inventory_ui and inventory_ui.visible and _last_refill_ui_update <= 0.0:
					inventory_ui.create_inventory_ui()
					_last_refill_ui_update = REFILL_UI_UPDATE_INTERVAL

###____________________КОНЕЦ СКРИПТА____________________######
