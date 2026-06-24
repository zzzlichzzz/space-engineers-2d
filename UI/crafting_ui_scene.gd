extends Control

@onready var root = Global.root
@onready var background = $Background
@onready var recipe_grid = $RecipeGrid   # GridContainer для рецептов (создашь в сцене)

var inventory: Inventory
var player: Node2D

var queue_container: HBoxContainer = null
var queue_slots: Array[Control] = []          # 5 ячеек очереди

var tab_buttons: Array[Button] = []
var recipe_buttons: Array[Button] = []
var recipe_tabs: Array[Control] = []          # 4 вкладки
var recipe_grids: Array[GridContainer] = []   # по одной сетке на вкладку
var current_category: int = 0
var columns = 8
var progress_bar: ColorRect = null
var quantity_bg : TextureRect

var selected_recipe: Dictionary = {}
var selected_result: String = ""
var selected_button: Button = null   # для подсветки выбранного рецепта

var quantity_edit: LineEdit
var craft_button: Button
var requirements_container: HBoxContainer

var crafting_paused: bool = false
var pause_start_time: int = 0

var plus_button: Button = null
var minus_button: Button = null



const CATEGORIES = ["Materials", "Parts", "Tools", "Consums"]




@onready var slot_bg_texture     = preload("res://UI/ui_textures/cell_bg.png")
@onready var slot_frame_texture  = preload("res://UI/ui_textures/cell_rect.png")

# Иконки вкладок
@onready var materials_normal  = preload("res://UI/ui_textures/Materials_button.png")
@onready var materials_active  = preload("res://UI/ui_textures/Materials_button_pressed.png")
@onready var parts_normal      = preload("res://UI/ui_textures/Parts_button.png")
@onready var parts_active      = preload("res://UI/ui_textures/Parts_button_pressed.png")
@onready var tools_normal      = preload("res://UI/ui_textures/Tools_button.png")
@onready var tools_active      = preload("res://UI/ui_textures/Tools_button_pressed.png")
@onready var consumables_normal = preload("res://UI/ui_textures/Consums_button.png")
@onready var consumables_active = preload("res://UI/ui_textures/Consums_button_pressed.png")

@onready var plus_normal  = preload("res://UI/ui_textures/tiny_button.png")     # ← подставь свои пути
@onready var plus_pressed = preload("res://UI/ui_textures/tiny_button_pressed.png")
@onready var minus_normal = preload("res://UI/ui_textures/tiny_button.png")
@onready var minus_pressed= preload("res://UI/ui_textures/tiny_button_pressed.png")

@onready var craft_normal = preload("res://UI/ui_textures/craft_button.png")
@onready var craft_pressed = preload("res://UI/ui_textures/craft_button_pressed.png")

@onready var quantity_bg_texture = preload("res://UI/ui_textures/quantity_edit_bg.png")

@onready  var main_font = Global.main_custom_font
var spaced_font: FontVariation = null


func _ready():
	mouse_filter = MOUSE_FILTER_PASS
	visible = false
	
	if background:
		background.mouse_filter = MOUSE_FILTER_STOP
		
	custom_minimum_size = Vector2(720, 520)
	size = Vector2(720, 520)
	
	
	#spaced_font = FontVariation.new()
	#spaced_font.base_font = main_font
	#spaced_font.spacing_glyph = -3
	
	
	create_crafting_queue()
	create_recipe_tabs()
	create_craft_ui_elements()
	call_deferred("position_elements")
	
	visibility_changed.connect(_on_visibility_changed)
	add_to_group("crafting_window")






func initialize(set_inventory: Inventory, set_player: Node2D):
	inventory = set_inventory
	player = set_player
	call_deferred("position_elements")
	call_deferred("create_recipe_ui")   # заглушка, позже заполнишь рецептами
	call_deferred("update_recipes_ui")




func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	var window_size = Vector2(720, 520)  # запасной размер
	
	if background is TextureRect and background.texture:
		window_size = background.texture.get_size()
		#print("CraftingUI: размер взят из текстуры Background → ", window_size)
	else:
		print(root.log_string, "WARNING! CraftingUI: Background не является TextureRect или текстура не задана")
	
	custom_minimum_size = window_size
	size = window_size
	
	
	if background:
		background.position = Vector2.ZERO
		background.size = window_size
		
	
	position = Vector2(
	(screen_size.x - window_size.x) / 2,
	screen_size.y - window_size.y - 160
	)
	
	
	# очередь крафта — сверху по центру
	if queue_container:
		queue_container.position = Vector2(48, 36)
	
	
	
	var y = 128
	
	# Ячейки сырья — слева
	if requirements_container:
		requirements_container.position = Vector2(48, y)
	
	
	
	var base_x = 48 + 380
	# Строка количества — сразу справа от ячеек
	if quantity_edit:
		quantity_edit.position = Vector2(base_x, y + 16)   # 320 = примерная ширина 4-5 ячеек
	
	if quantity_bg:
			quantity_bg.position = quantity_edit.position + Vector2(8,0)
	
	# Кнопка — справа от строки
	if craft_button:
		craft_button.position = Vector2(base_x + 80, y + 8)
	
	if minus_button:
		minus_button.position = Vector2(base_x - 28, y + 36) # ниже слева
	
	if plus_button:
		plus_button.position = Vector2(base_x - 28, y )# выше слева
	
	
	
	# область рецептов
	var recipe_area = background.get_node_or_null("RecipeArea")
	if recipe_area:
		recipe_area.position = Vector2(48, 215)
		recipe_area.size = Vector2(window_size.x - 96, window_size.y - 190)
	
	# кнопки вкладок — справа
	var button_container = background.get_node_or_null("TabButtons")
	if button_container:
		button_container.position = Vector2(window_size.x - 32, 180)
		button_container.size = Vector2(48, window_size.y - 190)
	
	
	for grid in recipe_grids:
		if grid:
			grid.size = recipe_area.size - Vector2(20, 20)
	
	
	
	
	var craft_panel = background.get_node_or_null("CraftPanel")
	if craft_panel:
		craft_panel.position = Vector2(48, 120)           # сразу под очередью
		craft_panel.size = Vector2(window_size.x - 96, 80)
		
		# Строка ввода количества (слева от кнопки)
		var qty = craft_panel.get_meta("quantity_edit")
		if qty:
			qty.position = Vector2(20, 24)
			qty.size = Vector2(80, 32)
		
		# Кнопка "Добавить в очередь" (справа)
		var btn = craft_panel.get_meta("craft_button")
		if btn:
			btn.position = Vector2(craft_panel.size.x - 200, 24)
			btn.size = Vector2(180, 32)
		
		# Панель требуемых ресурсов (слева, под строкой)
		var req = craft_panel.get_meta("requirements")
		if req:
			req.position = Vector2(20, 64)
			req.size = Vector2(300, 80)








func _process(_delta):
	if crafting_paused:
		return
	
	if not queue_slots[0].has_meta("queued_recipe") or not queue_slots[0].has_meta("start_time"):
		progress_bar.visible = false
		return
	
	var start = queue_slots[0].get_meta("start_time")
	var duration = queue_slots[0].get_meta("craft_time", 4000.0)
	var elapsed = (Time.get_ticks_msec() - start) / duration
	
	if elapsed >= 1.0:
		progress_bar.size.x = 64
		try_finish_crafting()
	else:
		progress_bar.size.x = 64 * elapsed
		






func create_crafting_queue():
	queue_container = HBoxContainer.new()
	queue_container.name = "QueueContainer"
	queue_container.add_theme_constant_override("separation", 4)
	background.add_child(queue_container)
	
	for i in range(columns):
		var button = Button.new()                     # ← делаем как слот в инвентаре
		button.custom_minimum_size = Vector2(64, 64)
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover",  StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus",  StyleBoxEmpty.new())
		
		# фон
		var bg = TextureRect.new()
		bg.texture = slot_bg_texture
		bg.size = Vector2(64, 64)
		bg.position = Vector2(0, 0)
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button.add_child(bg)
		
		# рамка
		var frame = TextureRect.new()
		frame.texture = slot_frame_texture
		frame.size = Vector2(64, 64)
		frame.position = Vector2(0, 0)
		frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button.add_child(frame)
		
		# иконка (пока пустая)
		var icon = TextureRect.new()
		icon.expand = true
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(48, 48)
		icon.position = Vector2(8, 8)
		button.add_child(icon)
		
		var qty_label = Label.new()
		qty_label.name = "QuantityLabel"
		qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		qty_label.size = Vector2(64, 64)
		qty_label.position = Vector2(-2, -2)
		qty_label.add_theme_font_override("font", main_font)
		qty_label.add_theme_font_size_override("font_size", 16)
		qty_label.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
		qty_label.add_theme_color_override("font_color_shadow", Color(0,0,0,0.9))
		qty_label.visible = false
		button.add_child(qty_label)
		
		button.gui_input.connect(_on_queue_slot_gui_input.bind(button))
		
		queue_container.add_child(button)
		queue_slots.append(button)   # сохраняем ссылку на кнопку
	
	progress_bar = ColorRect.new()
	progress_bar.color = Color(0.7, 0.9, 1.0, 0.5)
	progress_bar.size = Vector2(0, 6)
	progress_bar.position = Vector2(48, 36 + 58)   # под первой ячейкой
	progress_bar.visible = false
	background.add_child(progress_bar)











func create_recipe_tabs():
	# контейнер для вкладок (справа)
	var button_container = VBoxContainer.new()
	button_container.name = "TabButtons"
	button_container.alignment = BoxContainer.ALIGNMENT_CENTER
	background.add_child(button_container)
	
	var icons_normal = [materials_normal, parts_normal, tools_normal, consumables_normal]
	var icons_active = [materials_active, parts_active, tools_active, consumables_active]
	
	
	# область рецептов (под очередью)
	var recipe_area = Control.new()
	recipe_area.name = "RecipeArea"
	background.add_child(recipe_area)
	
	for i in 4:
		# кнопка вкладки
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(48, 48)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		
		btn.icon = icons_normal[i]
		btn.pressed.connect(_on_tab_pressed.bind(i))
		button_container.add_child(btn)
		tab_buttons.append(btn)
		
		# таб с сеткой рецептов
		var tab = Control.new()
		tab.visible = (i == 0)
		recipe_area.add_child(tab)
		recipe_tabs.append(tab)
		
		var grid = GridContainer.new()
		grid.columns = columns
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		tab.add_child(grid)
		recipe_grids.append(grid)
	
	# заполняем заглушками
	update_tab_icons(0)
	update_recipes_ui()





func create_craft_ui_elements():
	# 1. Контейнер для ячеек сырья (слева)
	requirements_container = HBoxContainer.new()
	requirements_container.name = "RequirementsContainer"
	requirements_container.add_theme_constant_override("separation", 8)
	background.add_child(requirements_container)
	
	# 2. Строка ввода количества
	quantity_edit = LineEdit.new()
	quantity_edit.name = "QuantityEdit"
	quantity_edit.text = "1"
	quantity_edit.custom_minimum_size = Vector2(64, 32)
	quantity_edit.add_theme_font_override("font", main_font)
	quantity_edit.add_theme_font_size_override("font_size", 16)
	quantity_edit.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
	quantity_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT          # ← цифры справа
	quantity_edit.caret_blink = true
	quantity_edit.max_length = 4
	
	quantity_edit.text_changed.connect(_on_quantity_text_changed) # Запрещаем всё, кроме цифр
	quantity_edit.text_changed.connect(_update_requirements_panel)
	quantity_edit.z_index = 1050
	
	quantity_edit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	quantity_edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	quantity_edit.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	
	
	quantity_bg = TextureRect.new()
	quantity_bg.texture = quantity_bg_texture
	quantity_bg.z_index = 1000
	background.add_child(quantity_bg)
	
	
	background.add_child(quantity_edit)
	
	
	
	# 3. Кнопка
	craft_button = Button.new()
	craft_button.name = "CraftButton"
	craft_button.text = "Создать"
	craft_button.custom_minimum_size = Vector2(60, 32)
	craft_button.icon = craft_normal
	craft_button.expand_icon = false
	craft_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	craft_button.add_theme_font_override("font", main_font)
	craft_button.add_theme_font_size_override("font_size", 20)
	craft_button.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
	
	
	craft_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	craft_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	craft_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	craft_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	craft_button.button_down.connect(func(): craft_button.icon = craft_pressed)
	craft_button.button_up.connect(func(): craft_button.icon = craft_normal)
	
	craft_button.pressed.connect(_on_craft_button_pressed)
	
	background.add_child(craft_button)
	
	#кнопки + и −
	minus_button = Button.new()
	minus_button.name = "MinusButton"
	minus_button.text = " - "
	minus_button.custom_minimum_size = Vector2(32, 32)
	minus_button.icon = minus_normal
	minus_button.expand_icon = true
	
	minus_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	minus_button.add_theme_font_override("font", main_font)
	minus_button.add_theme_font_size_override("font_size", 20)
	minus_button.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
	
	minus_button.add_theme_stylebox_override("normal",   StyleBoxEmpty.new())
	minus_button.add_theme_stylebox_override("hover",    StyleBoxEmpty.new())
	minus_button.add_theme_stylebox_override("pressed",  StyleBoxEmpty.new())
	minus_button.button_down.connect(func(): minus_button.icon = minus_pressed)
	minus_button.button_up.connect(  func(): minus_button.icon = minus_normal)
	minus_button.pressed.connect(_on_minus_pressed)
	background.add_child(minus_button)
	
	
	
	plus_button = Button.new()
	plus_button.name = "MinusButton"
	plus_button.text = " + "
	plus_button.custom_minimum_size = Vector2(32, 32)
	plus_button.icon = plus_normal
	plus_button.expand_icon = true
	
	plus_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	plus_button.add_theme_font_override("font", main_font)
	plus_button.add_theme_font_size_override("font_size", 20)
	plus_button.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
	
	plus_button.add_theme_stylebox_override("normal",   StyleBoxEmpty.new())
	plus_button.add_theme_stylebox_override("hover",    StyleBoxEmpty.new())
	plus_button.add_theme_stylebox_override("pressed",  StyleBoxEmpty.new())
	plus_button.button_down.connect(func(): plus_button.icon = plus_pressed)
	plus_button.button_up.connect(  func(): plus_button.icon = plus_normal)
	plus_button.pressed.connect(_on_plus_pressed)
	background.add_child(plus_button)






func update_tab_icons(active_idx: int):
	var icons_normal = [materials_normal, parts_normal, tools_normal, consumables_normal]
	var icons_active = [materials_active, parts_active, tools_active, consumables_active]
	
	for i in tab_buttons.size():
		tab_buttons[i].icon = icons_active[i] if i == active_idx else icons_normal[i]








func update_recipes_ui():
	var grid = recipe_grids[current_category]
	if not grid: return
	
	# очищаем
	for child in grid.get_children():
		child.queue_free()
	recipe_buttons.clear()
	
	var total_slots = columns * 3
	
	for i in total_slots:
		var button = Button.new()
		button.custom_minimum_size = Vector2(64, 64)
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover",  StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus",  StyleBoxEmpty.new())
		
		# фон + рамка
		var bg = TextureRect.new()
		bg.texture = slot_bg_texture
		bg.size = Vector2(64, 64)
		bg.position = Vector2(0, 0)
		button.add_child(bg)
		
		var frame = TextureRect.new()
		frame.texture = slot_frame_texture
		frame.size = Vector2(64, 64)
		frame.position = Vector2(0, 0)
		button.add_child(frame)
		
		# пустая иконка
		var icon = TextureRect.new()
		icon.expand = true
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(48, 48)
		icon.position = Vector2(8, 8)
		button.add_child(icon)
		
		grid.add_child(button)
		recipe_buttons.append(button)
	
	# 3. Заполняем рецептами
	var recipe_index = 0
	for recipe in Global.crafting_recipes:
		if recipe.get("category") != CATEGORIES[current_category]: continue
		if recipe_index >= recipe_buttons.size(): break
			
		var button = recipe_buttons[recipe_index]
		var result_item = Global.configure_item(recipe.result_type, recipe.result)
		var icon = button.get_child(2)
		icon.texture = result_item.icon
		
		var qty_label = Label.new()
		qty_label.text = str(recipe.result_quantity)
		qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		qty_label.size = Vector2(64, 64)
		qty_label.position = Vector2(-2, -2)
		qty_label.add_theme_font_override("font", main_font)
		qty_label.add_theme_font_size_override("font_size", 16)  # Уже есть
		qty_label.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
		button.add_child(qty_label)
		
		button.set_meta("recipe", recipe)
		button.pressed.connect(_select_recipe.bind(recipe, button))
		
		recipe_index += 1








func _select_recipe(recipe: Dictionary, button: Button):
	selected_recipe = recipe
	selected_result = recipe.result
	selected_button = button
	
	# Подсветка выбранной кнопки
	for b in recipe_buttons:
		b.modulate = Color(1,1,1) if b != button else Color(1.0, 1.2, 1.3, 1.0)
	
	_update_requirements_panel()









func _update_requirements_panel():
	for child in requirements_container.get_children():
		child.queue_free()
	
	if selected_recipe.is_empty():
		return
	
	var qty = int(quantity_edit.text) if quantity_edit.text.is_valid_int() else 1
	qty = clamp(qty, 1, 999)
	
	for ing in selected_recipe.ingredients:
		var needed = ing.quantity * qty
		
		var item = Global.get_item_by_name(ing.item)
		
		
		var slot = Button.new()
		slot.custom_minimum_size = Vector2(64, 64)
		slot.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		slot.add_theme_stylebox_override("hover",  StyleBoxEmpty.new())
		slot.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		slot.add_theme_stylebox_override("focus",  StyleBoxEmpty.new())
		
		var bg = TextureRect.new()
		bg.texture = slot_bg_texture
		bg.size = Vector2(64, 64)
		bg.position = Vector2(0, 0)
		slot.add_child(bg)
		
		var frame = TextureRect.new()
		frame.texture = slot_frame_texture
		frame.size = Vector2(64, 64)
		frame.position = Vector2(0, 0)
		slot.add_child(frame)
		
		
		var icon = TextureRect.new()
		icon.texture = item.icon
		icon.expand = true
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(48, 48)
		icon.position = Vector2(8, 8)
		slot.add_child(icon)
		
		var label = Label.new()
		label.text = str(needed)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		label.size = Vector2(64, 64)
		label.position = Vector2(-2, 2)
		label.add_theme_font_override("font", main_font)
		label.add_theme_font_size_override("font_size", 16)  # Уже есть
		label.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
		label.add_theme_color_override("font_color_shadow", Color(0,0,0,0.9))
		slot.add_child(label)
		
		requirements_container.add_child(slot)
		
		
		# подсветка красным, если ресурса не хватает
		var has = 0
		for inv_item in inventory.items:
			if inv_item and inv_item.name == ing.item:
				has += inv_item.quantity
		if has < needed:
			slot.modulate = Color(1.0, 0.4, 0.4, 1.0)   # красный оттенок
		else:
			slot.modulate = Color(1, 1, 1, 1)
		
		# === Обновляем состояние кнопки "Создать" ===
	if craft_button:
		var can_craft = can_craft_selected_recipe()
		craft_button.disabled = not can_craft
		
		if not can_craft:
			craft_button.modulate = Color(1.0, 0.4, 0.4, 0.8)  # красный оттенок
		else:
			craft_button.modulate = Color(1, 1, 1, 1)


func can_craft_selected_recipe() -> bool:
	if selected_recipe.is_empty() or not inventory:
		return false
	
	var qty = int(quantity_edit.text) if quantity_edit.text.is_valid_int() else 1
	qty = clamp(qty, 1, 999)
	
	for ing in selected_recipe.ingredients:
		var needed = ing.quantity * qty
		var has = 0
		for item in inventory.items:
			if item and item.name == ing.item:
				has += item.quantity
		if has < needed:
			return false
	return true


func _on_plus_pressed():
	var val = int(quantity_edit.text) if quantity_edit.text.is_valid_int() else 1
	
	# Модификаторы
	if Input.is_key_pressed(KEY_CTRL):
		val += 100
	elif Input.is_key_pressed(KEY_SHIFT):
		val += 10
	else:
		val += 1
	
	val = clamp(val, 1, 9999)          # можно поднять верхний предел, если нужно
	quantity_edit.text = str(val)
	quantity_edit.caret_column = quantity_edit.text.length()
	_update_requirements_panel()







func _on_minus_pressed():
	var val = int(quantity_edit.text) if quantity_edit.text.is_valid_int() else 1
	
	if Input.is_key_pressed(KEY_CTRL):
		val -= 100
	elif Input.is_key_pressed(KEY_SHIFT):
		val -= 10
	else:
		val -= 1
	
	val = clamp(val, 1, 9999)
	quantity_edit.text = str(val)
	quantity_edit.caret_column = quantity_edit.text.length()
	_update_requirements_panel()






func _on_craft_button_pressed():
	if selected_recipe.is_empty(): return
	
	var qty = int(quantity_edit.text) if quantity_edit.text.is_valid_int() else 1
	qty = clamp(qty, 1, 999)
	
	# Проверка ресурсов на всё количество
	var can_craft = true
	for ing in selected_recipe.ingredients:
		var needed = ing.quantity * qty
		var has = 0
		for item in inventory.items:
			if item and item.name == ing.item:
				has += item.quantity
		if has < needed:
			can_craft = false
			break
	
	if not can_craft:
		print(root.log_string, "Crafting: Недостаточно ресурсов на ", qty, " шт.")
		return
	
	# Потребляем ресурсы
	for ing in selected_recipe.ingredients:
		var needed = ing.quantity * qty
		for i in range(inventory.items.size()):
			if needed <= 0: break
			var item = inventory.items[i]
			if item and item.name == ing.item:
				var take = min(needed, item.quantity)
				item.quantity -= take
				needed -= take
				if item.quantity <= 0:
					inventory.items[i] = null
	
	# Добавляем в очередь (с возможностью стака)
	for r in range(qty):
		_add_one_to_queue(selected_recipe)
	
	inventory.inventory_ui.create_inventory_ui()
	update_recipes_ui()
	_update_requirements_panel()


func _add_one_to_queue(recipe: Dictionary):
	for slot in queue_slots:
		var icon_node = slot.get_child(2)
		var qty_label = slot.get_node("QuantityLabel")
		
		# Если уже есть такой же предмет — стакаем
		if icon_node.texture != null and slot.has_meta("queued_recipe"):
			var existing = slot.get_meta("queued_recipe")
			if existing.result == recipe.result:
				var current_qty = slot.get_meta("queued_quantity", 1)
				var max_stack = Global.configure_item(recipe.result_type, recipe.result).max_stack_size
				if current_qty < max_stack:
					slot.set_meta("queued_quantity", current_qty + 1)
					qty_label.text = str(current_qty + 1)
					qty_label.visible = true
					return   # стакировали
		
		# Иначе ищем пустой слот
		if icon_node.texture == null:
			var result_item = Global.configure_item(recipe.result_type, recipe.result)
			icon_node.texture = result_item.icon
			
			slot.set_meta("queued_recipe", recipe)
			slot.set_meta("queued_quantity", 1)
			qty_label.text = "1"
			qty_label.visible = true
		
			# Запускаем таймер только если это первый слот
			if queue_slots[0] == slot:
				slot.set_meta("start_time", Time.get_ticks_msec())
				slot.set_meta("craft_time", recipe.get("craft_time", 4.0) * 1000)
				progress_bar.visible = true
				progress_bar.size.x = 0
			return
	
	print(root.log_string, "Crafting: Очередь переполнена!")



#func _on_recipe_pressed(recipe: Dictionary):
	#if not inventory:
		#return
	#
	## 1. Проверяем, хватает ли ресурсов
	#var can_craft = true
	#for ing in recipe.ingredients:
		#var needed = ing.quantity
		#var has = 0
		#
		#for item in inventory.items:
			#if item and item.name == ing.item:
				#has += item.quantity
		#
		#if has < needed:
			#can_craft = false
			#break
	#
	#if not can_craft:
		#print(root.log_string, "Crafting: Недостаточно ресурсов для ", recipe.result)
		#return
	#
	## 2. Потребляем ресурсы
	#for ing in recipe.ingredients:
		#var needed = ing.quantity
		#for i in range(inventory.items.size()):
			#if needed <= 0:
				#break
			#var item = inventory.items[i]
			#if item and item.name == ing.item:
				#var take = min(needed, item.quantity)
				#item.quantity -= take
				#needed -= take
				#if item.quantity <= 0:
					#inventory.items[i] = null
	#
	## 3. Добавляем результат в первый свободный слот очереди
	#var added = false
	#for slot in queue_slots:
		#var icon = slot.get_child(2)           # третий ребёнок — иконка
		#if icon.texture == null:               # слот пустой
			#var result_item = Global.configure_item(recipe.result_type, recipe.result)
			#icon.texture = result_item.icon
			#
			## сохраняем данные рецепта в слоте (для будущего таймера крафта)
			#slot.set_meta("queued_recipe", recipe)
			#slot.set_meta("queued_quantity", recipe.result_quantity)
			#
			#if queue_slots[0] == slot:
				#slot.set_meta("start_time", Time.get_ticks_msec())
				#slot.set_meta("craft_time", recipe.get("craft_time", 4.0) * 1000)
				#progress_bar.visible = true
				#progress_bar.size.x = 0
			#added = true
			#break
	#
	#if not added:
		#print(root.log_string, "Crafting: Очередь переполнена!")
		#return
	#
	## Обновляем инвентарь и рецепты
	#inventory.inventory_ui.create_inventory_ui()
	#update_recipes_ui()
#
#





func _on_queue_slot_gui_input(event: InputEvent, slot: Button):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if not slot.has_meta("queued_recipe"):
			return
		
		var recipe = slot.get_meta("queued_recipe")
		var qty = slot.get_meta("queued_quantity", 1)
		
		# проверка места в инвентаре перед возвратом
		var can_return = true
		for ing in recipe.ingredients:
			var returned_item = Global.configure_item(Item.Type.RESOURCE, ing.item)
			returned_item.quantity = ing.quantity * qty
			if not inventory.can_add_item(returned_item):
				can_return = false
				break
		
		if not can_return:
			print(root.log_string, "Crafting: Нет места в инвентаре для возврата ресурсов!")
			return
		
		# Возвращаем ресурсы
		for ing in recipe.ingredients:
			var returned_item = Global.configure_item(Item.Type.RESOURCE, ing.item)
			returned_item.quantity = ing.quantity * qty
			inventory.add_item(returned_item)
		
		# Очищаем слот
		slot.get_child(2).texture = null
		slot.get_node("QuantityLabel").visible = false
		slot.remove_meta("queued_recipe")
		slot.remove_meta("queued_quantity")
		slot.remove_meta("start_time")
		slot.remove_meta("craft_time")
		
		# Если это был первый слот — прячем прогресс
		if slot == queue_slots[0]:
			progress_bar.visible = false
		
		inventory.inventory_ui.create_inventory_ui()








func _on_tab_pressed(idx: int):
	current_category = idx
	for i in recipe_tabs.size():
		recipe_tabs[i].visible = (i == idx)
	update_tab_icons(idx)
	update_recipes_ui()   # обновляем содержимое




func try_finish_crafting():
	var slot = queue_slots[0]
	
	if not slot.has_meta("queued_recipe"):
		progress_bar.visible = false
		return
	
	var recipe = slot.get_meta("queued_recipe")
	var quantity = slot.get_meta("queued_quantity", 1)
	
	var result_item = Global.configure_item(recipe.result_type, recipe.result)
	result_item.quantity = recipe.get("result_quantity", 1)
	
	# Пытаемся добавить в инвентарь
	if inventory.add_item(result_item):
		# Уменьшаем количество в слоте
		var new_qty = quantity - 1
		if new_qty <= 0:
			shift_queue()                        # полностью убираем слот
		else:
			slot.set_meta("queued_quantity", new_qty)
			slot.get_node("QuantityLabel").text = str(new_qty)
			slot.set_meta("start_time", Time.get_ticks_msec())
			progress_bar.size.x = 0
			# Таймер остаётся тем же — продолжаем крафтить следующий
	else:
		# Нет места → оставляем в первой ячейке (готовым)
		progress_bar.size.x = 64





func shift_queue():
	# сдвигаем всё влево
	for i in range(queue_slots.size() - 1):
		var current = queue_slots[i]
		var next_slot = queue_slots[i + 1]
		
		var current_icon = current.get_child(2)
		var next_icon = next_slot.get_child(2)
		
		current_icon.texture = next_icon.texture
		
		# копируем данные
		if next_slot.has_meta("queued_recipe"):
			current.set_meta("queued_recipe", next_slot.get_meta("queued_recipe"))
			current.set_meta("queued_quantity", next_slot.get_meta("queued_quantity"))
			if i == 0:
				current.set_meta("start_time", Time.get_ticks_msec())
				current.set_meta("craft_time", next_slot.get_meta("craft_time", 4.0) * 1000)
		else:
			current.remove_meta("queued_recipe")
			current.remove_meta("queued_quantity")
		
		var qty_label = current.get_node("QuantityLabel")
		if current.has_meta("queued_quantity"):
			qty_label.text = str(current.get_meta("queued_quantity"))
			qty_label.visible = true
		else:
			qty_label.visible = false
		#  новый первый слот получает новый start_time
		if i == 0 and current.has_meta("queued_recipe"):
			current.set_meta("start_time", Time.get_ticks_msec())
			current.set_meta("craft_time", current.get_meta("queued_recipe").get("craft_time", 4.0) * 1000)
			progress_bar.visible = true
			progress_bar.size.x = 0
	
	# очищаем последний слот
	var last = queue_slots.back()
	last.get_child(2).texture = null
	last.get_node("QuantityLabel").visible = false
	last.remove_meta("queued_recipe")
	last.remove_meta("queued_quantity")
	last.remove_meta("start_time")
	last.remove_meta("craft_time")
	
	# если после сдвига первая ячейка пустая — прячем прогресс
	if not queue_slots[0].has_meta("start_time"):
		progress_bar.visible = false
	
	inventory.inventory_ui.create_inventory_ui()





func _on_visibility_changed():
	if visible:
		# окно открылось
		update_tab_icons(current_category)
		
		for i in recipe_tabs.size():
			recipe_tabs[i].visible = (i == current_category)
		
		update_recipes_ui()          # гарантируем свежий список рецептов
		quantity_edit.text = "1"     # сбрасываем количество
		if not quantity_edit.is_connected("text_changed", _update_requirements_panel):
			quantity_edit.text_changed.connect(_update_requirements_panel)
		_update_requirements_panel() # очищаем панель сырья
		
	else:
		# окно закрылось — полностью сбрасываем активный рецепт
		selected_recipe = {}
		selected_button = null
		#current_category = 0         # возвращаемся на первую вкладку (удобно)
		
		# очищаем панель сырья
		for child in requirements_container.get_children():
			child.queue_free()
		
		update_tab_icons(current_category)







func _on_quantity_text_changed(new_text: String):
	# Удаляем всё, что не является цифрой
	var filtered = ""
	for c in new_text:
		if c.is_valid_int():
			filtered += c
	
	# Если после фильтрации текст изменился → применяем отфильтрованный
	if filtered != new_text:
		quantity_edit.text = filtered
		# Курсор в конец
		quantity_edit.caret_column = filtered.length()
	
	# Дополнительно: не даём ввести пустую строку или ведущие нули (опционально)
	if filtered == "":
		quantity_edit.text = "1"
		quantity_edit.caret_column = 1
	_update_requirements_panel()



func pause_crafting_timer():
	if not queue_slots[0].has_meta("start_time"):
		return
	crafting_paused = true
	pause_start_time = Time.get_ticks_msec()
	set_process(false)          # полностью выключаем _process







func resume_crafting_timer():
	if not crafting_paused:
		return
	crafting_paused = false
	
	# компенсируем время паузы
	if queue_slots[0].has_meta("start_time"):
		var paused_ms = Time.get_ticks_msec() - pause_start_time
		var new_start = queue_slots[0].get_meta("start_time") + paused_ms
		queue_slots[0].set_meta("start_time", new_start)
	
	pause_start_time = 0
	set_process(true)
	
	# сразу обновляем прогресс-бар (чтобы не было «прыжка» на один кадр)
	_process(0.0)
