### скрипт quick_access_scene.gd - скрипт панеди быстрого доступа ###
### сцена создается через HUD ###


extends Control

@onready var quick_access_grid = $QuickAccessGrid
@onready var background = $Background
var cell_texture = preload("res://UI/ui_textures/cell_qap.png")
var cell_bg_texture = preload("res://UI/ui_textures/cell_qap_bg.png")
var cell_bg_texture_darken = preload("res://UI/ui_textures/cell_qap_bg_darken.png")

var inventory: Inventory
var player: Node2D
var button_offset = 8
var active_slot: int = -1 # Индекс активного слота (-1 = нет активного)


func _ready():
	
	mouse_filter = MOUSE_FILTER_STOP
	quick_access_grid.mouse_filter = MOUSE_FILTER_PASS
	quick_access_grid.add_theme_constant_override("h_separation", button_offset)
	quick_access_grid.add_theme_constant_override("v_separation", button_offset)
	quick_access_grid.columns = 10
	
		# Сбрасываем anchors и offsets
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = 0.0
	offset_right = 0.0
	offset_top = 0.0
	offset_bottom = 0.0
	background.anchor_left = 0.0
	background.anchor_right = 0.0
	background.anchor_top = 0.0
	background.anchor_bottom = 0.0
	background.offset_left = 0.0
	background.offset_right = 0.0
	background.offset_top = 0.0
	background.offset_bottom = 0.0
	background.z_index = 800

	position_elements()

func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	var margin = 20.0
	# Используем размер текстуры фона
	var panel_size = Vector2(10 * 64 + 9 * button_offset + 2 * margin, 64 + 2 * margin)
	if background is TextureRect and background.texture:
		var texture_size = background.texture.get_size()
		if texture_size != Vector2(0, 0):
			panel_size = texture_size
			#print("QuickAccessUI: position_elements: Используется размер текстуры фона: %s" % panel_size)
		else:
			print("QuickAccessUI: position_elements: Текстура фона не задана, используется расчётный размер: %s" % panel_size)
	else:
		print("QuickAccessUI: position_elements: Background не является TextureRect, используется расчётный размер: %s" % panel_size)
	
	# Позиционируем панель внизу по центру
	background.position = Vector2(0, 0)
	background.size = panel_size
	size = panel_size
	position = Vector2(
		(screen_size.x - panel_size.x) / 2,
		screen_size.y - panel_size.y - margin / 4
	)
	quick_access_grid.position = Vector2(margin + 64, margin + 12)
	quick_access_grid.size = Vector2(panel_size.x - 2 * margin, 64)
	
	#print("QuickAccessUI: position_elements: positioned at position: %s, size: %s" % [position, size])
	#print("QuickAccessUI: position_elements: quick_access_grid positioned at position: %s, size: %s" % [quick_access_grid.position, quick_access_grid.size])
	## Добавлено: Вывод координат расположения элементов quick_access_scene для отладки
	#print("QuickAccessUI: position_elements: Позиция background: ", background.global_position)
	#print("QuickAccessUI: position_elements: Позиция quick_access_grid: ", quick_access_grid.global_position)
	#print("QuickAccessUI: position_elements: Общая позиция панели: ", position)

func initialize(set_inventory: Inventory, set_player: Node2D):
	inventory = set_inventory
	player = set_player
	#print("QuickAccessUI: initialize: Инициализация с инвентарём:", inventory)
	call_deferred("update_quick_access_ui")

func update_quick_access_ui():
	if not inventory:
		print("QuickAccessUI: initialize: инвентарь не найден!")
		return
	# Очищаем старую сетку
	for child in quick_access_grid.get_children():
		quick_access_grid.remove_child(child)
		child.queue_free()


	# Создаём кнопки для 10 слотов
	for i in range(10):
		var button = Button.new()
		button.set_meta("quick_slot_index", i)
		
		
		# Создаём TextureRect для фона
		var texture_rect_bg = TextureRect.new()
		texture_rect_bg.texture = cell_bg_texture
		texture_rect_bg.expand = true
		texture_rect_bg.size = Vector2(64, 64)
		texture_rect_bg.position = Vector2(0, 0) #смещение рамки для корректного позиционирования
		texture_rect_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_rect_bg.z_index = 990
		button.add_child(texture_rect_bg)
		
		# Создаём TextureRect для рамки
		var texture_rect = TextureRect.new()
		texture_rect.texture = cell_texture
		texture_rect.expand = true
		texture_rect.size = Vector2(64, 64)
		texture_rect.position = Vector2(0, 0) #смещение рамки для корректного позиционирования
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_rect.z_index = 1000
		
		# Подсветка для активного слота
		if i == inventory.active_quick_slot:
			texture_rect.modulate = Color(0.6, 0.7, 1, 1) # голубая подсветка
			#print("QuickAccessUI: update_quick_access_ui: Подсвечиваем слот ", i, " как активный")
		else:
			texture_rect.modulate = Color(1, 1, 1, 1) # Обычный цвет
		button.add_child(texture_rect)
		
		var icon_rect = TextureRect.new()
		icon_rect.expand = true
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.size = Vector2(48, 48)
		icon_rect.position = Vector2(8, 8)
		icon_rect.z_index = 1050
		button.add_child(icon_rect)

		
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		
		
		var item = inventory.get_quick_access_item(i)
		if item and item.icon:
			icon_rect.texture = item.icon
			button.mouse_filter = MOUSE_FILTER_PASS
			#print("QuickAccessUI:  update_quick_access_ui: Установлена иконка для слота ", i, ": ", item.name)
		else:
			texture_rect_bg.texture = cell_bg_texture_darken
		
		
		button.custom_minimum_size = Vector2(64, 64)
		button.size_flags_horizontal = Control.SIZE_FILL
		button.size_flags_vertical = Control.SIZE_FILL
		button.focus_mode = Control.FOCUS_NONE
		
		
		
		quick_access_grid.add_child(button)
		button.connect("gui_input", Callable(self, "_on_button_gui_input").bind(i))

	#print("QuickAccessUI:  update_quick_access_ui: Интерфейс обновлён, кнопок:", quick_access_grid.get_child_count())






func _on_button_gui_input(event: InputEvent, slot_index: int):
	
	if Global.ui_manager and Global.ui_manager.is_paused:
		return
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var crafting_windows = get_tree().get_nodes_in_group("crafting_window")
			if not crafting_windows.is_empty() and crafting_windows[0].visible:
				return
			if player and is_instance_valid(player):
				inventory.set_active_quick_slot(slot_index)
				player.update_tool_orientation()
			else:
				print("QuickAccessUI: Игрок не найден для обновления инструмента")
			
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:  # Добавляем pressed для правой кнопки
			if inventory.quick_access_slots[slot_index] != -1:
				print("QuickAccessUI: _on_button_gui_input: Очистка слота", slot_index)
				inventory.quick_access_slots[slot_index] = -1
				if inventory.active_quick_slot == slot_index:
					inventory.set_active_quick_slot(-1)
				
				update_quick_access_ui()
				if inventory.inventory_ui:
					inventory.inventory_ui.create_inventory_ui()




func set_active_slot(slot_index: int):
	if slot_index >= 0 and slot_index < 10:
		inventory.active_quick_slot = slot_index
		update_quick_access_ui()
		#print("QuickAccessUI: set_active_slot: Активный слот установлен:", slot_index)
		if player and is_instance_valid(player):
			player.update_tool_orientation()
		else:
			print("QuickAccessUI: Игрок не найден для обновления инструмента")
  # Обновляем инструмент игрока
	else:
		inventory.active_slot = -1
		update_quick_access_ui()
		#print("QuickAccessUI: set_active_slot: Активный слот сброшен")
	if player and is_instance_valid(player):
		player.update_tool_orientation()
	else:
		print("QuickAccessUI: Игрок не найден для обновления инструмента")

###____________________КОНЕЦ СКРИПТА____________________####
