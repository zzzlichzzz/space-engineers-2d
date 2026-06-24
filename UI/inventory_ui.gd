### скрипт inventory_ui.gd - скрипт интерфейса ###
### сцена инвентаря которая создается через HUD ###

extends Control

@onready var root = Global.root
@onready var inventory_grid = $InventoryGrid
@onready var target_grid = $TargetGrid
@onready var equipment_grid = $EquipmentGrid
@onready var target_equipment_grid = $TargetEquipmentGrid
var special_grid: GridContainer
@onready var background = $Background
@onready var target_background = $TargetBackground
@onready var drag_preview = $DragPreview

var cell_texture = preload("res://UI/ui_textures/cell_rect.png")
var cell_bg_texture = preload("res://UI/ui_textures/cell_bg.png")
var cell_bg_texture_darken = preload("res://UI/ui_textures/cell_bg_darken.png")

var inventory: Node  # Инвентарь игрока
var target_inventory: Node = null  # Инвентарь цели (моб/сундук)
var player: Node2D
var dragged_index: int = -1 # Индекс перетаскиваемого слота
var dragged_from_player: bool = true  # Флаг, из какого инвентаря перетаскивается предмет
var drag_mode: String = "full"  # "full", "half"
var is_dragging = false
var mouse_pos = null
var game_world_scene: Node2D = null

var player_inv_rect: Rect2
var target_inv_rect: Rect2

var button_offset = 4 #расстояние между кнопками в инвентаре
var tooltip_start_time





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
	tooltip_start_time = 0
	
	
	# === ГРИД ДЛЯ СЛОТОВ 34 И 35 ===
	special_grid = GridContainer.new()
	special_grid.name = "SpecialGrid"
	special_grid.mouse_filter = MOUSE_FILTER_PASS
	add_child(special_grid)
	
	
	
	if not drag_preview.has_node("QuantityLabel"):
		var qty_label = Label.new()
		qty_label.name = "QuantityLabel"
		qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		qty_label.size = Vector2(48, 48)
		qty_label.position = Vector2(0, 0)
		qty_label.add_theme_font_size_override("font_size", 22)
		qty_label.add_theme_color_override("font_color", Color(1, 1, 1))
		qty_label.add_theme_color_override("font_color_shadow", Color(0, 0, 0, 1))
		qty_label.add_theme_constant_override("shadow_offset_x", 2)
		qty_label.add_theme_constant_override("shadow_offset_y", 2)
		qty_label.add_theme_constant_override("shadow_outline_size", 3)
		drag_preview.add_child(qty_label)
	
	
	
	
	
	
	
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
		
		
		
		special_grid.custom_minimum_size = Vector2(140, 68)
		special_grid.add_theme_constant_override("h_separation", button_offset)
		special_grid.add_theme_constant_override("v_separation", button_offset)
		special_grid.columns = 2
		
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
		
		
		special_grid.custom_minimum_size = Vector2(140, 68)
		special_grid.add_theme_constant_override("h_separation", button_offset)
		special_grid.add_theme_constant_override("v_separation", button_offset)
		special_grid.columns = 2








func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	var margin = 24.0
	#print("InventoryUI: position_elements(): screen_size =", screen_size)
	
	var texture_size = background.texture.get_size()
	var window_width = texture_size.x  # Ширина одного окна (примерно)
	var window_height = texture_size.y  # Высота одного окна
	
	
	
	
	position = Vector2(0,0)
	var inventory_offset = Vector2(screen_size.x - window_width - margin - 24.0 , margin + 42 )
	
	background.position = inventory_offset
	background.size = Vector2(window_width, window_height)
	
	equipment_grid.position = inventory_offset + Vector2(margin, margin*2)
	equipment_grid.size = Vector2(160, 128)
	
	inventory_grid.position = inventory_offset + Vector2(margin, window_height / 2)
	inventory_grid.size = Vector2(336, 404)
	
	special_grid.position = equipment_grid.position + Vector2(68, 3 * 68)
	special_grid.size = Vector2(136, 68)
	
	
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
		_hide_tooltip()
		return
	
	# === Ищем, над каким слотом сейчас курсор ===
	var hovered_item: Item = null
	
	for grid in [inventory_grid, equipment_grid, special_grid, target_grid, target_equipment_grid]:
		for button in grid.get_children():
			if button.get_global_rect().has_point(mouse_pos):
				var slot_index = button.get_meta("slot_index")
				var inv_node = inventory if button.get_meta("is_player") else target_inventory
				if inv_node:
					hovered_item = inv_node.get_item(slot_index)
				break
		if hovered_item: break
	
	# === Логика задержки ===
	if hovered_item:
			
			
			
		if tooltip_item != hovered_item:
			# Новый предмет — запускаем таймер
			tooltip_item = hovered_item
			tooltip_start_time = Time.get_ticks_msec()   # запоминаем момент наведения
			tooltip_visible = false
			tooltip_panel.visible = false
			
		elif tooltip_visible == false:
			# Уже наводим на тот же предмет — проверяем задержку
			if Time.get_ticks_msec() - tooltip_start_time > 400:  # 400 мс = 0.4 секунды
				tooltip_visible = true
				tooltip_label.text = (
					"Название: %s\n" % hovered_item.name +
					"Тип: %s\n" % Item.Type.keys()[hovered_item.current_type] +
					"Описание: %s\n" % hovered_item.description +
					"Урон: %s\n" % hovered_item.damage +
					"Масса: %s\n" % hovered_item.mass
				)
				# для CONSUM_BAR показываем ёмкость
				if hovered_item.current_type == Item.Type.CONSUM_BAR:
					tooltip_label.text += "Ёмкость: %.0f / %.0f %s\n" % [
						hovered_item.current_capacity,
						hovered_item.max_capacity,
						hovered_item.capacity_unit
					]
					
				tooltip_label.text += "Количество: %d / %d" % [hovered_item.quantity, hovered_item.max_stack_size]
				
				tooltip_panel.visible = true
				
		# Обновляем позицию тултипа
		if tooltip_visible:
			var proposed_pos = mouse_pos + tooltip_offset
			var screen_size = get_viewport().get_visible_rect().size
			
			if proposed_pos.x + tooltip_panel.size.x > screen_size.x:
				proposed_pos.x = mouse_pos.x - tooltip_panel.size.x - tooltip_offset.x
			if proposed_pos.y + tooltip_panel.size.y > screen_size.y:
				proposed_pos.y = mouse_pos.y - tooltip_panel.size.y - tooltip_offset.y
			
			tooltip_panel.global_position = proposed_pos
			
	else:
		_hide_tooltip()








func _hide_tooltip():
	tooltip_visible = false
	tooltip_panel.visible = false
	tooltip_item = null
	tooltip_start_time = 0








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
	for child in inventory_grid.get_children():   child.queue_free()
	for child in equipment_grid.get_children():   child.queue_free()
	for child in target_grid.get_children():      child.queue_free()
	for child in target_equipment_grid.get_children(): child.queue_free()
	for child in special_grid.get_children():     child.queue_free()
	
	
	
	for child in get_children():
		if child is Label:
			child.queue_free()
	
	
	
	# Добавляем предметы для инвентаря игрока
	for i in range(34):
		var button = create_slot_button(inventory, i, true, false)
		
		if i < 30:
			inventory_grid.add_child(button)
		else: # Снаряжение
			equipment_grid.add_child(button)
		#button.connect("gui_input", Callable(self, "_on_button_gui_input").bind(item))
	
	
	# === ОТОБРАЖЕНИЕ ОБЩЕЙ БРОНИ ===
	if inventory and player:
		var armor_label = Label.new()
		armor_label.text = "%.1f" % player.total_armor
		armor_label.add_theme_font_override("font", Global.main_custom_font)
		armor_label.add_theme_font_size_override("font_size", 16)
		armor_label.add_theme_color_override("font_color", Color(0.9, 0.9, 1.0))
		#armor_label.add_theme_color_override("font_color_shadow", Color(0,0,0,0.7))
		#armor_label.add_theme_constant_override("shadow_offset_x", 1)
		#armor_label.add_theme_constant_override("shadow_offset_y", 1)
		
		# Позиция: под equipment_grid, сдвинуто вправо на ~40–60 px (под иконку)
		var label_pos = equipment_grid.position + Vector2(80, 280)   # 68х4 высота грида
		armor_label.position = label_pos
		
		## Чтобы текст не обрезался и был читаем
		#armor_label.size = Vector2(80, 30)
		#armor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		
		add_child(armor_label)
	
	for i in [34, 35]:
		var button = create_slot_button(inventory, i, true)
		special_grid.add_child(button)
	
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
	position_elements()








func create_slot_button(inv: Node, slot_index: int, is_player: bool, mirror: bool = false) -> Button:
	var button = Button.new()
	button.set_meta("slot_index", slot_index)
	button.set_meta("is_player", is_player)
	
	# Фон и рамка (без изменений)
	var texture_rect_bg = TextureRect.new()
	texture_rect_bg.texture = cell_bg_texture
	texture_rect_bg.size = Vector2(64, 64)
	texture_rect_bg.position = Vector2(0, 0)
	texture_rect_bg.z_index = 0
	button.add_child(texture_rect_bg)
	
	var texture_rect = TextureRect.new()
	texture_rect.texture = cell_texture
	texture_rect.size = Vector2(64, 64)
	texture_rect.position = Vector2(0, 0)
	texture_rect.z_index = 1
	button.add_child(texture_rect)
	
	# Иконка
	var icon_rect = TextureRect.new()
	icon_rect.expand = true
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size = Vector2(48, 48)
	icon_rect.position = Vector2(8, 8)
	icon_rect.z_index = 2
	button.add_child(icon_rect)
	
	var item = inv.get_item(slot_index)
	if item and item.icon:
		icon_rect.texture = item.icon
		button.mouse_filter = MOUSE_FILTER_STOP
		
		# === количество в ячейке ===
		if item.quantity > 1:
			var quantity_label = Label.new()
			quantity_label.text = str(item.quantity)
			quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			quantity_label.size = Vector2(56, 56)
			quantity_label.position = Vector2(4, 4)
			quantity_label.add_theme_font_size_override("font_size", 18)
			quantity_label.add_theme_color_override("font_color", Color(1,1,1))
			quantity_label.add_theme_color_override("font_color_shadow", Color(0,0,0,1))
			quantity_label.add_theme_constant_override("shadow_offset_x", 1)
			quantity_label.add_theme_constant_override("shadow_offset_y", 1)
			quantity_label.z_index = 4
			button.add_child(quantity_label)
			
		# === шкала заполнения для CONSUM_BAR ===
		if item.current_type == Item.Type.CONSUM_BAR and item.max_capacity > 0.0:
			# Фон шкалы
			var bar_bg = ColorRect.new()
			bar_bg.color = Color(0.15, 0.15, 0.15, 0.9)
			bar_bg.size = Vector2(48, 6)
			bar_bg.position = Vector2(8, 8 + 48 - 6)   # прямо под иконкой
			bar_bg.z_index = 5
			button.add_child(bar_bg)
			
			# Заполнение
			var fill_ratio = clamp(item.current_capacity / item.max_capacity, 0.0, 1.0)
			var fill_bar = ColorRect.new()
			fill_bar.color = Color(0.2, 0.8, 1.0, 1.0)   # голубой (можно менять под тип)
			fill_bar.size = Vector2(48 * fill_ratio, 6)
			fill_bar.position = Vector2(8, 8 + 48 - 6)
			fill_bar.z_index = 6
			button.add_child(fill_bar)
		
	else:
		texture_rect_bg.texture = cell_bg_texture_darken
		
	button.custom_minimum_size = Vector2(64, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	return button










func _input(event):
	if event is InputEventMouseButton:
		mouse_pos = get_global_mouse_position()

		# ==================== ОТПУСКАНИЕ ЛЮБОЙ КНОПКИ ====================
		if not event.pressed and is_dragging and dragged_index != -1:
			var quick_access_scene = null
			if inventory:
				quick_access_scene = inventory.quick_access_scene

			if not quick_access_scene:
				var source_inv = inventory if dragged_from_player else target_inventory
				source_inv.drop_item(dragged_index)
				_clear_drag_preview()
				return

			var dropped_on_quick_access = false
			if dragged_from_player:
				for button in quick_access_scene.quick_access_grid.get_children():
					if button.get_global_rect().has_point(mouse_pos):
						var slot_index = button.get_meta("quick_slot_index")
						inventory.assign_to_quick_access(dragged_index, slot_index)
						dropped_on_quick_access = true
						break

			if not dropped_on_quick_access:
				var in_inv_area = player_inv_rect.has_point(mouse_pos) or (target_inventory and target_inv_rect.has_point(mouse_pos))
				
				if in_inv_area:
					# === ИЩЕМ, КУДА ПЕРЕТАСКИВАЕМ ===
					var target_index = -1
					var target_is_player = true

					for button in inventory_grid.get_children():
						if button.get_global_rect().has_point(mouse_pos):
							target_index = button.get_meta("slot_index")
							break
					if target_index == -1:
						for button in equipment_grid.get_children():
							if button.get_global_rect().has_point(mouse_pos):
								target_index = button.get_meta("slot_index")
								break
					if target_index == -1 and target_inventory:
						for button in target_grid.get_children():
							if button.get_global_rect().has_point(mouse_pos):
								target_index = button.get_meta("slot_index")
								target_is_player = false
								break
					if target_index == -1 and target_inventory:
						for button in target_equipment_grid.get_children():
							if button.get_global_rect().has_point(mouse_pos):
								target_index = button.get_meta("slot_index")
								target_is_player = false
								break
					# === поиск по специальным слотам 34 и 35 ===
					if target_index == -1:
						for button in special_grid.get_children():
							if button.get_global_rect().has_point(mouse_pos):
								target_index = button.get_meta("slot_index")
								target_is_player = true
								break

					# === ЕСЛИ ПОПАЛИ В СЛОТ И ЭТО НЕ ТОТ ЖЕ САМЫЙ ===
					if target_index != -1 and (target_index != dragged_index or dragged_from_player != target_is_player):
						var source_inv = inventory if dragged_from_player else target_inventory
						var target_inv = inventory if target_is_player else target_inventory


						# ========= ФИЛЬТР СПЕЦИАЛЬНЫХ СЛОТОВ 34/35 ============
						if target_is_player and (target_index == 34 or target_index == 35):
							var source_item = source_inv.items[dragged_index]
							var allowed = false
							
							if target_index == 34:  # Батарея
								allowed = source_item and source_item.current_type == Item.Type.CONSUM_BAR and source_item.name == "Battery"
							elif target_index == 35:  # Кислородный баллон
								allowed = source_item and source_item.current_type == Item.Type.CONSUM_BAR and source_item.name == "OxygenCylinder"
							
							if allowed:
								# обмен
								var temp = target_inv.items[target_index]
								target_inv.items[target_index] = source_inv.items[dragged_index]
								source_inv.items[dragged_index] = temp
							
							else:
								print(root.log_string, "InventoryUI: Нельзя положить этот предмет в этот слот! (только ", 
									  "Battery" if target_index == 34 else "OxygenCylinder", ")")
							
							_clear_drag_preview()
							return


						# ====================== ЗАЩИТА ======================
						if target_is_player and target_index >= 30 and target_index <= 33:
							# 1. Перетаскиваем ЧТО-ТО в слот экипировки → всегда через assign_to_equipment
							var equip_index = target_index - 30
							source_inv.assign_to_equipment(dragged_index, equip_index)

						elif dragged_from_player and dragged_index >= 30 and target_is_player and target_index < 30:
							# 2. Снимаем броню (перетаскиваем ИЗ слота экипировки на обычный слот)
							var old_equip = source_inv.items[dragged_index]
							var old_target = target_inv.items[target_index]
							
							# Делаем обмен
							target_inv.items[target_index] = old_equip
							source_inv.items[dragged_index] = old_target
							
							# Проверяем, можно ли оставить обычный предмет в слоте экипировки
							var new_in_equip = source_inv.items[dragged_index]
							var equip_index = dragged_index - 30
							
							if new_in_equip != null and (new_in_equip.current_type != Item.Type.ARMOR or new_in_equip.armor_placing_idx != equip_index + 1):
								# Нельзя — откатываем обмен
								source_inv.items[dragged_index] = old_equip
								target_inv.items[target_index] = old_target
								print(root.log_string, "InventoryUI: Нельзя положить этот предмет в слот экипировки!")
							else:
								# Всё ок — оставляем
								pass

						else:
							# 3. Обычное перемещение внутри инвентаря
							var temp = target_inv.items[target_index]
							target_inv.items[target_index] = source_inv.items[dragged_index]
							source_inv.items[dragged_index] = temp
							
							# Пересчёт статов игрока после любого изменения экипировки
						if inventory and ((dragged_from_player and dragged_index >= 30 and dragged_index <= 33) or 
										  (target_is_player and target_index >= 30 and target_index <= 33)):
							inventory.recalculate_armor_stats()

				else:
					# === ДРОП ЗА ПРЕДЕЛАМИ ИНВЕНТАРЯ ===
					var source_inv = inventory if dragged_from_player else target_inventory
					match drag_mode:
						"full": source_inv.drop_stack(dragged_index)
						"half": source_inv.drop_half(dragged_index)
						"one":  source_inv.drop_item(dragged_index)

			_clear_drag_preview()
			return

		# ==================== НАЖАТИЕ КНОПКИ ====================
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				drag_mode = "half" if event.shift_pressed else "full"
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				drag_mode = "one"
			else:
				return




			# === Запуск перетаскивания ===
			var found = false
			for grid in [inventory_grid, equipment_grid]:
				for button in grid.get_children():
					if button.get_global_rect().has_point(mouse_pos):
						var slot_index = button.get_meta("slot_index")
						var item = inventory.get_item(slot_index)
						if item:
							_start_drag(slot_index, true, item)
							found = true
							break
				if found: break
			
			if not found:
				for button in special_grid.get_children():
					if button.get_global_rect().has_point(mouse_pos):
						var slot_index = button.get_meta("slot_index")
						var item = inventory.get_item(slot_index)
						if item:
							_start_drag(slot_index, true, item)
							found = true
							break
			
			if not found and target_inventory:
				for grid in [target_grid, target_equipment_grid]:
					for button in grid.get_children():
						if button.get_global_rect().has_point(mouse_pos):
							var slot_index = button.get_meta("slot_index")
							var item = target_inventory.get_item(slot_index)
							if item:
								_start_drag(slot_index, false, item)
								found = true
								break
					if found: break



# Вспомогательные функции
func _start_drag(slot_index: int, from_player: bool, item: Item):
	dragged_index = slot_index
	dragged_from_player = from_player
	drag_preview.texture = item.icon
	
	var display_quantity : int = item.quantity
	match drag_mode:
		"full":
			display_quantity = item.quantity
		"half":
			display_quantity = item.quantity / 2
		"one":
			display_quantity = 1
	
	var qty_label = drag_preview.get_node("QuantityLabel")
	qty_label.text = str(display_quantity) if display_quantity > 1 else ""
	qty_label.visible = display_quantity > 1
	
	drag_preview.visible = true
	drag_preview.z_index = 1250
	is_dragging = true

func _clear_drag_preview():
	drag_preview.visible = false
	drag_preview.texture = null
	var qty_label = drag_preview.get_node("QuantityLabel")
	qty_label.text = ""
	qty_label.visible = false
	
	is_dragging = false
	dragged_index = -1
	dragged_from_player = true     # ← сброс на дефолт
	drag_mode = "full"
	
	tooltip_visible = false
	tooltip_panel.visible = false
	mouse_pos = null
	
	create_inventory_ui()
	if inventory and inventory.quick_access_scene:
		inventory.quick_access_scene.update_quick_access_ui()


###____________________КОНЕЦ СКРИПТА____________________####
