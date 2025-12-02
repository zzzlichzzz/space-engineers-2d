### скрипт inventory_ui.gd - скрипт интерфейса ###
### сцена инвентаря которая создается через HUD ###

extends Control

@onready var root = Global.root
@onready var inventory_grid = $InventoryGrid
@onready var target_grid = $TargetGrid
@onready var equipment_grid = $EquipmentGrid
@onready var target_equipment_grid = $TargetEquipmentGrid
@onready var background = $Background
@onready var target_background = $TargetBackground
@onready var drag_preview = $DragPreview

var cell_texture = preload("res://ui_textures/cell_rect.png")
var cell_bg_texture = preload("res://ui_textures/cell_bg.png")

var inventory: Node  # Инвентарь игрока
var target_inventory: Node = null  # Инвентарь цели (моб/сундук)
var player: Node2D
var dragged_index: int = -1 # Индекс перетаскиваемого слота
var dragged_from_player: bool = true  # Флаг, из какого инвентаря перетаскивается предмет
var is_dragging = false
var mouse_pos = null
var game_world_scene: Node2D = null

var player_inv_rect: Rect2
var target_inv_rect: Rect2

var button_offset = 4 #расстояние между кнопками в инвентаре






#Узел и переменные для всплывающего окна
@onready var tooltip_panel = PanelContainer.new()
@onready var tooltip_label = Label.new()
var tooltip_visible: bool = false
var tooltip_item: Item = null
var tooltip_offset: Vector2 = Vector2(10, 10)  # Смещение всплывающего окна от курсора



func _ready():
	if not cell_texture or not cell_bg_texture:
		print(root.log_string, "WAGNING! InventoryUI: _ready: Текстуры cell_texture или cell_bg_texture не загружены!")
		return
	mouse_filter = MOUSE_FILTER_STOP
	inventory_grid.mouse_filter = MOUSE_FILTER_PASS
	drag_preview.visible = false
	drag_preview.z_index = 10
	target_background.visible = false
	target_equipment_grid.visible = false
	target_grid.visible = false
	
	
	add_child(tooltip_panel)
	tooltip_panel.visible = false
	tooltip_panel.z_index = 15  # Выше drag_preview
	tooltip_panel.add_child(tooltip_label)
		
		
	tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	tooltip_label.size = Vector2(300, 0)  # Фиксированная ширина, высота подстраивается
	tooltip_label.custom_minimum_size = Vector2(300, 0)
	tooltip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tooltip_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	tooltip_label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.1, 0.1, 0.1, 0.9)  # Полупрозрачный тёмный фон
	panel_style.border_color = Color(0.8, 0.8, 0.8, 1.0)  # Светлая рамка
	panel_style.set_border_width_all(2)
	tooltip_panel.add_theme_stylebox_override("panel", panel_style)

	update_inventory_size()
	position_elements()




func update_inventory_size():
	if background is TextureRect and background.texture:
		var texture_size = background.texture.get_size()
		# Минимальный размер фона для сетки 5x6 и верхней половины
		#var min_size = Vector2(336 + 64, 404 + 64 + 404) # 336 ширина (5*64 + 4*4), 404 высота сетки, 404 верхняя половина
		#if texture_size.x < min_size.x or texture_size.y < min_size.y:
			#texture_size = min_size
			#print("InventoryUI: update_inventory_size: Текстура фона слишком мала, используется минимальный размер: %s" % texture_size)
		custom_minimum_size = texture_size
		size = texture_size
		
		
		inventory_grid.custom_minimum_size = Vector2(336, 404) # 5x6 ячеек: 5*64 + 4*4, 6*64 + 5*4
		inventory_grid.add_theme_constant_override("h_separation", button_offset)
		inventory_grid.add_theme_constant_override("v_separation", button_offset)
		inventory_grid.columns = 6
		# Настройка грида экипировки
		equipment_grid.custom_minimum_size = Vector2(160, 128) # Пример для 2x2 слотов
		equipment_grid.add_theme_constant_override("h_separation", button_offset)
		equipment_grid.add_theme_constant_override("v_separation", button_offset)
		equipment_grid.columns = 1
		
		
		
		target_grid.custom_minimum_size = Vector2(336, 404)
		target_grid.add_theme_constant_override("h_separation", button_offset)
		target_grid.add_theme_constant_override("v_separation", button_offset)
		target_grid.columns = 6
		
		target_equipment_grid.custom_minimum_size = Vector2(160, 128)
		target_equipment_grid.add_theme_constant_override("h_separation", button_offset)
		target_equipment_grid.add_theme_constant_override("v_separation", button_offset)
		target_equipment_grid.columns = 1
		#print("InventoryUI: update_inventory_size: Установлены размеры: size =", size, ", grid_size =", inventory_grid.custom_minimum_size, ", columns =", inventory_grid.columns)
	else:
		var default_size = Vector2(400, 808) # Запасной размер
		custom_minimum_size = default_size
		size = default_size
		inventory_grid.custom_minimum_size = Vector2(336, 404)
		inventory_grid.add_theme_constant_override("h_separation", button_offset)
		inventory_grid.add_theme_constant_override("v_separation", button_offset)
		inventory_grid.columns = 5
		
		equipment_grid.custom_minimum_size = Vector2(160, 128)
		equipment_grid.add_theme_constant_override("h_separation", button_offset)
		equipment_grid.add_theme_constant_override("v_separation", button_offset)
		equipment_grid.columns = 1
		
		
		
		target_grid.custom_minimum_size = Vector2(336, 404)
		target_grid.add_theme_constant_override("h_separation", button_offset)
		target_grid.add_theme_constant_override("v_separation", button_offset)
		target_grid.columns = 5
		
		target_equipment_grid.custom_minimum_size = Vector2(160, 128)
		target_equipment_grid.add_theme_constant_override("h_separation", button_offset)
		target_equipment_grid.add_theme_constant_override("v_separation", button_offset)
		target_equipment_grid.columns = 1
		print(root.log_string, "WARNING! InventoryUI: update_inventory_size: Background не является TextureRect или текстура не задана, используется размер: %s" % size)



func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	var margin = 24.0
	#print("InventoryUI: position_elements(): screen_size =", screen_size)
	
	var texture_size = background.texture.get_size()
	var window_width = texture_size.x  # Ширина одного окна (примерно)
	var window_height = texture_size.y  # Высота одного окна
	
	position = Vector2(0,0)
	var inventory_offset = Vector2(screen_size.x - window_width - margin, margin)
	
	
	background.position = inventory_offset
	background.size = Vector2(window_width, window_height)
	
	equipment_grid.position = inventory_offset + Vector2(margin, margin*2)
	equipment_grid.size = Vector2(160, 128)
	
	inventory_grid.position = inventory_offset + Vector2(margin, window_height / 2)
	inventory_grid.size = Vector2(336, 404)

#print("InventoryUI: positioned at position: %s, size: %s" % [position, size])

	if target_inventory:
		target_background.position = Vector2(margin, margin)
		target_background.size = Vector2(window_width, window_height)
		
		target_equipment_grid.position = target_background.position + Vector2(margin, margin*2)
		target_equipment_grid.size = Vector2(160, 128)
		
		target_grid.position = target_background.position + Vector2(margin, window_height / 2)
		target_grid.size = Vector2(336, 404)
		
		target_background.visible = true
		target_equipment_grid.visible = true
		target_grid.visible = true
	
	else:
		target_background.visible = false
		target_equipment_grid.visible = false
		target_grid.visible = false

	call_deferred("_update_inv_rects")




func _update_inv_rects():
	player_inv_rect = background.get_global_rect()
	if target_inventory:
		target_inv_rect = target_background.get_global_rect()




func _process(_delta):
	mouse_pos = get_global_mouse_position()
	if is_dragging:
		drag_preview.global_position = mouse_pos - Vector2(16, 16)
		# Добавлено: Скрываем всплывающее окно во время перетаскивания
		tooltip_visible = false
		tooltip_panel.visible = false
		
	elif tooltip_visible and tooltip_item:
		var proposed_pos = mouse_pos + tooltip_offset
		var screen_size = get_viewport().get_visible_rect().size
		# Обновляем размер панели на основе содержимого
		tooltip_panel.size = Vector2(0, 0)
		tooltip_label.size.x = 300
		tooltip_panel.size = Vector2(300 + 16, tooltip_label.get_minimum_size().y + 16)  # + отступы
		
		# Корректируем позицию, чтобы не выходить за экран
		if proposed_pos.x + tooltip_panel.size.x > screen_size.x:
			proposed_pos.x = mouse_pos.x - tooltip_panel.size.x - tooltip_offset.x
		if proposed_pos.y + tooltip_panel.size.y > screen_size.y:
			proposed_pos.y = mouse_pos.y - tooltip_panel.size.y - tooltip_offset.y
		
		tooltip_panel.global_position = proposed_pos	
		#drag_preview.z_index = 10 # Подтверждаем, что z_index остаётся высоким




func initialize(set_inventory: Node, set_player: Node2D, set_target_inventory: Node = null):
	inventory = set_inventory
	player = set_player
	game_world_scene = player.get_parent()
	target_inventory = set_target_inventory  # Инвентарь цели
	if target_inventory:
		# Если есть цель, отображаем второй грид
		target_grid.visible = true
		target_background.visible = true
		if "max_equip_items" in target_inventory and target_inventory.max_equip_items > 0:
			target_equipment_grid.visible = true
		else:
			target_equipment_grid.visible = false
	else:
		target_grid.visible = false
		target_background.visible = false
		target_equipment_grid.visible = false
	#print("InventoryUI: Инициализация с инвентарём:", inventory)
	call_deferred("create_inventory_ui")  # Отложенный вызов
	call_deferred("position_elements")  # Обновляем позиции после инициализации








func create_inventory_ui():
	if inventory == null or not is_instance_valid(inventory):
		print(root.log_string, "WARNING! InventoryUI: create_inventory_ui(): Inventory не готов или не инициализирован!")
		return
	#print("InventoryUI: обновление интерфейса")
	
	# Очищаем старую сетку
	for child in inventory_grid.get_children():
		inventory_grid.remove_child(child)  # Удаляем узел немедленно
		child.queue_free()
	for child in equipment_grid.get_children():
		equipment_grid.remove_child(child)
		child.queue_free()
	# Очистка второго грида
	for child in target_grid.get_children():
		target_grid.remove_child(child)
		child.queue_free()
	
	# Добавляем предметы для инвентаря игрока
	for i in range(inventory.max_items):  # Обрабатываем все слоты, включая экипировку
		var button = create_slot_button(inventory, i, true, false)
		
		if i < inventory.max_items - inventory.max_equip_items: # Инвентарь
			inventory_grid.add_child(button)
		else: # Снаряжение
			equipment_grid.add_child(button)
		#button.connect("gui_input", Callable(self, "_on_button_gui_input").bind(item))
	
	# Если есть инвентарь цели, добавляем предметы в target_grid
	if target_inventory:
		var target_max_inv = target_inventory.max_items
		var target_max_equip = 0
		if "max_equip_items" in target_inventory:
			target_max_equip = target_inventory.max_equip_items
			
		for i in range(target_inventory.max_items):
			var button = create_slot_button(target_inventory, i, false, true)
			if i < target_max_inv - target_max_equip:
				target_grid.add_child(button)
			else:
				target_equipment_grid.add_child(button)

	#print("InventoryUI: create_inventory_ui: Интерфейс обновлён, кнопок: ", inventory_grid.get_child_count())



func create_slot_button(inv: Node, slot_index: int, is_player: bool, mirror: bool = false) -> Button:
	var button = Button.new()
	button.set_meta("slot_index", slot_index)
	button.set_meta("is_player", is_player)
	
	# Фон ячейки
	var texture_rect_bg = TextureRect.new()
	texture_rect_bg.texture = cell_bg_texture
	texture_rect_bg.size = Vector2(64, 64)
	texture_rect_bg.position = Vector2(0, 0)
	texture_rect_bg.z_index = 0
	texture_rect_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if mirror:
		texture_rect_bg.flip_h = true
	button.add_child(texture_rect_bg)
	
	# Рамка ячейки
	var texture_rect = TextureRect.new()
	texture_rect.texture = cell_texture
	texture_rect.size = Vector2(64, 64)
	texture_rect.position = Vector2(0, 0)
	texture_rect.z_index = 1
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	button.add_child(texture_rect)
	
	
	
	# Иконка предмета
	var icon_rect = TextureRect.new()
	icon_rect.expand = true
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size = Vector2(48, 48)
	icon_rect.position = Vector2(8, 8)
	icon_rect.z_index = 2 # выше рамки
	button.add_child(icon_rect)
	
	var item = inv.get_item(slot_index)
	if item and item.icon:
		icon_rect.texture = item.icon
		button.mouse_filter = MOUSE_FILTER_PASS
		button.connect("mouse_entered", Callable(self, "_on_slot_mouse_entered").bind(inv, slot_index))
		button.connect("mouse_exited", Callable(self, "_on_slot_mouse_exited"))
	else:
		var label = Label.new()
		label.text = "Пусто"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size = Vector2(64, 64)
		label.modulate = Color(1, 1, 1, 0.5)
		label.z_index = 2
		button.add_child(label)
		
		
	button.custom_minimum_size = Vector2(64, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	return button


func _on_slot_mouse_entered(inv: Node, slot_index: int):
	if is_dragging:
		return
	var item = inv.get_item(slot_index)
	if item:
		tooltip_item = item
		tooltip_visible = true
		tooltip_label.text = (
			"Название: %s\n" % item.name +
			"Тип: %s\n" % Item.Type.keys()[item.current_type] +
			"Описание: %s\n" % item.description +
			"Урон: %s\n" % item.damage +
			"Масса: %s" % item.mass
		)
		await get_tree().create_timer(0.2).timeout
		tooltip_panel.visible = true


func _on_slot_mouse_exited():
	tooltip_visible = false
	tooltip_panel.visible = false
	tooltip_item = null


func _input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		
		if not event.pressed:  # Кнопка отпущена
			if is_dragging and dragged_index != -1:
				#print("Позиция курсора: ", mouse_pos)
				#print("Область инвентаря: ", rect)
				var quick_access_scene = null
				if inventory:
					quick_access_scene = inventory.quick_access_scene
				if not quick_access_scene:
					print(root.log_string, "WARNING! InventoryUI: quick_access_scene не найден!")
					var source_inv = inventory if dragged_from_player else target_inventory
					source_inv.drop_item(dragged_index)
					drag_preview.visible = false
					drag_preview.texture = null
					is_dragging = false
					dragged_index = -1
					#Скрываем всплывающее окно
					tooltip_visible = false
					tooltip_panel.visible = false
					return
					
				var dropped_on_quick_access = false
				if dragged_from_player:
					# Проверяем, отпустили ли над слотом быстрого доступа
					for button in quick_access_scene.quick_access_grid.get_children():
						if button.get_global_rect().has_point(mouse_pos):
							var slot_index = button.get_meta("quick_slot_index")
							#print("InventoryUI: _input: Перетаскивание на слот быстрого доступа:", slot_index)
							inventory.assign_to_quick_access(dragged_index, slot_index)
							dropped_on_quick_access = true
							
							drag_preview.visible = false
							drag_preview.texture = null
							is_dragging = false
							dragged_index = -1
							create_inventory_ui()
							quick_access_scene.update_quick_access_ui()
							#Скрываем всплывающее окно
							tooltip_visible = false
							tooltip_panel.visible = false
							break
				
				
				if dropped_on_quick_access:
					pass
				
				else:
					var in_inv_area = player_inv_rect.has_point(mouse_pos) or (target_inventory and target_inv_rect.has_point(mouse_pos))
					if in_inv_area:
						#Перетаскивание внутри инвентаря: проверяем на другой слот
						var target_index = -1
						var target_is_player = true  # Флаг, в какой инвентарь падает предмет
					# Проверяем инвентарь
						for button in inventory_grid.get_children():
							if button.get_global_rect().has_point(mouse_pos):
								target_index = button.get_meta("slot_index")
								break
						# Проверяем снаряжение, если не найдено в инвентаре
						if target_index == -1:
							for button in equipment_grid.get_children():
								if button.get_global_rect().has_point(mouse_pos):
									target_index = button.get_meta("slot_index")
									break
						# Проверяем второй грид, если не найдено
						if target_index == -1 and target_inventory:
							for button in target_grid.get_children():
								if button.get_global_rect().has_point(mouse_pos):
									target_index = button.get_meta("slot_index")
									target_is_player = false  # Падает в инвентарь цели
									break
						# Добавлена проверка экипировки цели
						if target_index == -1 and target_inventory:
							for button in target_equipment_grid.get_children():
								if button.get_global_rect().has_point(mouse_pos):
									target_index = button.get_meta("slot_index")
									target_is_player = false
									break
								
								
								
						var source_inv = inventory if dragged_from_player else target_inventory
						var target_inv = inventory if target_is_player else target_inventory
						if target_index != -1 and (source_inv != target_inv or target_index != dragged_index):
							
							var temp_item = target_inv.items[target_index]
							target_inv.items[target_index] = source_inv.items[dragged_index]
							source_inv.items[dragged_index] = temp_item
							#print("InventoryUI: _input: Перемещён предмет из слота ", dragged_index, " в слот ", target_index)
							
						
							
							if dragged_from_player and target_is_player and dragged_index < 30 and target_index < 30: # Перемещение в инвентарь
								###Обновляем quick_access_slots, если предметы были назначены
								for i in range(inventory.quick_access_slots.size()):
									if inventory.quick_access_slots[i] == dragged_index:
										inventory.quick_access_slots[i] = target_index
										#print("InventoryUI: _input: Обновлён quick_access слот ", i, " на новый индекс ", target_index)
									elif inventory.quick_access_slots[i] == target_index:
										inventory.quick_access_slots[i] = dragged_index
										#print("InventoryUI: _input: Обновлён quick_access слот ", i, " на новый индекс ", dragged_index)

							elif target_is_player: # Перемещение в снаряжение
								var equip_index = target_index - 30
								#if inventory.assign_to_equipment(dragged_index, equip_index):
									#print("InventoryUI: _input: Экипирован предмет из слота ", dragged_index, " в слот снаряжения ", target_index)
								#else:
									#print("InventoryUI:_input:  Не удалось экипировать предмет в слот ", target_index)
							drag_preview.visible = false
							drag_preview.texture = null
							is_dragging = false
							dragged_index = -1
							create_inventory_ui()
							if quick_access_scene:
								quick_access_scene.update_quick_access_ui()
						else:
							drag_preview.visible = false
							drag_preview.texture = null
							is_dragging = false
							dragged_index = -1
							#print("InventoryUI: _input: Перетаскивание внутри инвентаря, но не на другой слот - отмена")
						# Скрываем всплывающее окно
						tooltip_visible = false
						tooltip_panel.visible = false
					
					
					if not in_inv_area:
						#print("InventoryUI: _input: Курсор за пределами инвентаря, выбрасываем предмет")
						var source_inv = inventory if dragged_from_player else target_inventory
						source_inv.drop_item(dragged_index)
				
					drag_preview.visible = false
					drag_preview.texture = null
					is_dragging = false
					dragged_index = -1
		
		
		
		
		
		
		
		if event.pressed:
			# Инициализация перетаскивания для инвентаря
			for button in inventory_grid.get_children():
				if button.get_global_rect().has_point(mouse_pos):
					var slot_index = button.get_meta("slot_index")
					var item = inventory.get_item(slot_index)
					if item:
						dragged_index = slot_index
						dragged_from_player = true  # Перетаскивание из инвентаря игрока
						#print("InventoryUI: _input: Нажата кнопка для предмета: ", item.name, " в слоте ", slot_index)
						drag_preview.texture = item.icon 
						drag_preview.visible = true
						is_dragging = true
					#set_drag_preview(preview) #не работает
						return  # Перетаскивание начато
						
			# Инициализация перетаскивания для снаряжения
			for button in equipment_grid.get_children():
				if button.get_global_rect().has_point(mouse_pos):
					var slot_index = button.get_meta("slot_index")
					var item = inventory.get_item(slot_index)
					if item:
						dragged_index = slot_index
						dragged_from_player = true  # Перетаскивание из инвентаря игрока
						#print("InventoryUI: _input: Нажата кнопка для предмета: ", item.name, " в слоте снаряжения ", slot_index)
						drag_preview.texture = item.icon
						drag_preview.visible = true
						is_dragging = true
						return
			
			# Инициализация перетаскивания для грида цели
			if target_inventory:
				for button in target_grid.get_children():
					if button.get_global_rect().has_point(mouse_pos):
						var slot_index = button.get_meta("slot_index")
						var item = target_inventory.get_item(slot_index)
						if item:
							dragged_index = slot_index
							dragged_from_player = false  # Перетаскивание из инвентаря цели
							#print("InventoryUI: _input: Нажата кнопка для предмета: ", item.name, " в слоте цели ", slot_index)
							drag_preview.texture = item.icon
							drag_preview.visible = true
							is_dragging = true
							return
							
							
				for button in target_equipment_grid.get_children():
					if button.get_global_rect().has_point(mouse_pos):
						var slot_index = button.get_meta("slot_index")
						var item = target_inventory.get_item(slot_index)
						if item:
							dragged_index = slot_index
							dragged_from_player = false
							drag_preview.texture = item.icon
							drag_preview.visible = true
							is_dragging = true
							return
		
			#Скрываем всплывающее окно
			tooltip_visible = false
			tooltip_panel.visible = false


###____________________КОНЕЦ СКРИПТА____________________####
