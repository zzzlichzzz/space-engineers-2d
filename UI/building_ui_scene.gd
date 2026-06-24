### building_ui.gd (Building_ui_scene.tscn) ###

extends Control

@onready var root = Global.root
@onready var background = $Background

var inventory: Inventory  # ссылка на инвентарь игрока (для проверки ресурсов)
var player: Node2D
var content_area: Control

# === ТАБЫ ===
var tab_buttons: Array[Button] = []
var blueprint_grids: Array[GridContainer] = []   # по одной сетке на вкладку
var current_category: int = 0

# === ВЫБРАННЫЙ БЛОК ===
# Может быть TileResource (одиночный блок) или StructureResource (многоблочная структура типа solar_panel)
var selected_blueprint = null
var selected_button: Button = null

# === UI ЭЛЕМЕНТЫ ===
var requirements_container: HBoxContainer
var build_button: Button
var blueprint_name_label: Label
var description_label: Label

# === ИКОНКИ ТАБОВ (создай в UI/ui_textures/) ===
# Полный список запланированных разделов меню строительства (рабочая шпаргалка).
# Закомментированные строки — это оперативно доступный список будущих вкладок.
@onready var icons_normal = [
	preload("res://UI/ui_textures/building_tabs/hull_normal.png"),      # 0: Корпус
	preload("res://UI/ui_textures/building_tabs/furniture_normal.png"), # 1: Мебель
	preload("res://UI/ui_textures/building_tabs/electricity_normal.png"), # 2: Электричество (solar_panel и генераторы)
	preload("res://UI/ui_textures/building_tabs/ventilation_normal.png"), # 3: Вентиляция
	# === ЗАПЛАНИРОВАННЫЕ РАЗДЕЛЫ (оставлены закомментированными для быстрого подключения) ===
	#preload("res://UI/ui_textures/building_tabs/heating_normal.png"),
	#preload("res://UI/ui_textures/building_tabs/water_normal.png"),
	#preload("res://UI/ui_textures/building_tabs/propulsion_normal.png"),
	#preload("res://UI/ui_textures/building_tabs/production_normal.png"),
	#preload("res://UI/ui_textures/building_tabs/storage_normal.png"),
	#preload("res://UI/ui_textures/building_tabs/weapons_normal.png"),
	preload("res://UI/ui_textures/building_tabs/propulsion_normal.png"), # 4: Двигательная система (временная иконка)
]
@onready var icons_active = [
	preload("res://UI/ui_textures/building_tabs/hull_pressed.png"),
	preload("res://UI/ui_textures/building_tabs/furniture_pressed.png"),
	preload("res://UI/ui_textures/building_tabs/electricity_pressed.png"), # 2: Электричество
	preload("res://UI/ui_textures/building_tabs/ventilation_pressed.png"), # 3: Вентиляция
	# === ЗАПЛАНИРОВАННЫЕ РАЗДЕЛЫ (иконки) ===
	#preload("res://UI/ui_textures/building_tabs/heating_pressed.png"),
	#preload("res://UI/ui_textures/building_tabs/water_pressed.png"),
	#preload("res://UI/ui_textures/building_tabs/propulsion_pressed.png"),
	#preload("res://UI/ui_textures/building_tabs/production_pressed.png"),
	#preload("res://UI/ui_textures/building_tabs/storage_pressed.png"),
	#preload("res://UI/ui_textures/building_tabs/weapons_pressed.png"),
	preload("res://UI/ui_textures/building_tabs/propulsion_pressed.png"), # 4: Двигательная система (временная иконка)
]

const CATEGORIES = [
	"Корпус",
	"Мебель",
	"Электричество",   # для solar_panel и будущих генераторов/батарей
	"Вентиляция",
	"Двигательная система",   # engine_1x2 и будущие двигатели (Phase 1+)
	# === ЗАПЛАНИРОВАННЫЕ РАЗДЕЛЫ МЕНЮ СТРОИТЕЛЬСТВА (оперативный список) ===
	#"Отопление",
	#"Водоснабжение",
	#"Производство",
	#"Хранение",
	#"Вооружение"
]

@onready var slot_bg_texture    = preload("res://UI/ui_textures/cell_bg.png")
@onready var slot_frame_texture = preload("res://UI/ui_textures/cell_rect.png")
@onready var main_font = Global.main_custom_font

# Для размещения (будет использоваться в будущем)
# Сигнал теперь поддерживает и TileResource, и StructureResource
signal blueprint_selected(blueprint)  # untyped для совместимости со структурами

func _ready():
	mouse_filter = MOUSE_FILTER_PASS
	visible = false
	
	create_tab_buttons()
	create_blueprint_grid()
	create_info_panel()
	
	visibility_changed.connect(_on_visibility_changed)
	add_to_group("building_window")

func initialize(set_inventory: Inventory, set_player: Node2D):
	inventory = set_inventory
	player = set_player
	current_category = 0
	call_deferred("update_blueprints_ui")
	call_deferred("position_elements")

# ====================== ТАБЫ ======================
func create_tab_buttons():
	var tab_container = VBoxContainer.new()
	tab_container.name = "TabButtons"
	tab_container.alignment = BoxContainer.ALIGNMENT_CENTER
	background.add_child(tab_container)
	tab_container.position = Vector2(20, 80)
	tab_container.add_theme_constant_override("separation", 4)
	
	for i in CATEGORIES.size():
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(48, 48)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		
		btn.icon = icons_normal[i]
		btn.tooltip_text = CATEGORIES[i]
		btn.pressed.connect(_on_tab_pressed.bind(i))
		tab_container.add_child(btn)
		tab_buttons.append(btn)

func _on_tab_pressed(idx: int):
	current_category = idx
	for i in blueprint_grids.size():
		blueprint_grids[i].get_parent().visible = (i == idx)
	update_tab_icons(idx)
	update_blueprints_ui()

func update_tab_icons(active_idx: int):
	for i in tab_buttons.size():
		tab_buttons[i].icon = icons_active[i] if i == active_idx else icons_normal[i]

# ====================== СЕТКА БЛОКОВ ======================
func create_blueprint_grid():
	content_area = Control.new()
	content_area.name = "ContentArea"
	content_area.z_index = 20
	background.add_child(content_area)
	
	for i in CATEGORIES.size():
		var tab = Control.new()
		tab.visible = (i == 0)
		content_area.add_child(tab)
		
		var grid = GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		tab.add_child(grid)
		blueprint_grids.append(grid)

func update_blueprints_ui():
	# гарантируем, что нужная вкладка видима
	for i in blueprint_grids.size():
		blueprint_grids[i].get_parent().visible = (i == current_category)
	# Очищаем все гриды
	for grid in blueprint_grids:
		for child in grid.get_children():
			child.queue_free()
	
	# === ПРЕДЫДУЩАЯ ВЕРСИЯ: только TileResource ===
	# var all_blueprints = [] 
	# if Global.has_method("get_building_blueprints"):
	# 	all_blueprints = Global.get_building_blueprints()
	#
	# === НОВАЯ ВЕРСИЯ: поддержка и TileResource, и StructureResource (для solar_panel и др.) ===
	var all_buildables: Array = []
	if Global.has_method("get_building_blueprints"):
		all_buildables.append_array(Global.get_building_blueprints())
	if Global.has_method("get_building_structures"):
		all_buildables.append_array(Global.get_building_structures())
	
	var grid = blueprint_grids[current_category]
	var total_slots = 15
	
	
	var idx = 0
	for blueprint in all_buildables:
		if blueprint.category != CATEGORIES[current_category]:
			continue
		if idx >= total_slots:
			break
		
		var button = create_blueprint_button(blueprint)
		grid.add_child(button)
		idx += 1
		
	for i in range(idx, total_slots):
		var empty_button = create_blueprint_button(null)
		grid.add_child(empty_button)



func create_blueprint_button(blueprint) -> Button:  # TileResource | StructureResource | null
	var button = Button.new()
	button.custom_minimum_size = Vector2(64, 64)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	
	# Фон + рамка
	var bg = TextureRect.new()
	bg.texture = slot_bg_texture
	bg.size = Vector2(64, 64)
	button.add_child(bg)
	
	var frame = TextureRect.new()
	frame.texture = slot_frame_texture
	frame.size = Vector2(64, 64)
	button.add_child(frame)
	
	# Иконка (используем preview из TileResource или fallback)
	var icon = TextureRect.new()
	icon.expand = true
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(48, 48)
	icon.position = Vector2(8, 8)
	
	# Можно добавить blueprint.get_phase_visual(TileResource.Phase.BLUEPRINT)["atlas_coords"] позже
	icon.texture = preload("res://Textures/building_icons/default_blueprint.png") # ← замени
	button.add_child(icon)
	
	button.set_meta("blueprint", blueprint)
	button.pressed.connect(_select_blueprint.bind(blueprint, button))
	
	if blueprint:
		# Сейчас иконки в TileResource ещё нет, поэтому всегда дефолт
		# (позже можно добавить @export var icon: Texture2D в TileResource.gd)
		icon.texture = preload("res://Textures/building_icons/default_blueprint.png")
		button.set_meta("blueprint", blueprint)
		button.pressed.connect(_select_blueprint.bind(blueprint, button))
	else:
		icon.modulate = Color(1, 1, 1, 0.3)
	
	return button

func _select_blueprint(blueprint, button: Button):  # поддержка StructureResource + TileResource
	selected_blueprint = blueprint
	selected_button = button
	
	# Подсветка
	for b in blueprint_grids[current_category].get_children():
		b.modulate = Color(1,1,1) if b != button else Color(1.2, 1.2, 1.4, 1.0)
	
	_update_info_panel()

# ====================== ПАНЕЛЬ ИНФО ======================
func create_info_panel():
	var info_panel = PanelContainer.new()
	info_panel.name = "InfoPanel"
	background.add_child(info_panel)
	
	# Отключаем стандартное затенение/фон PanelContainer
	info_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	
	var vbox = VBoxContainer.new()
	info_panel.add_child(vbox)
	
	blueprint_name_label = Label.new()
	blueprint_name_label.add_theme_font_override("font", main_font)
	blueprint_name_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(blueprint_name_label)
	
	description_label = Label.new()
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	description_label.add_theme_font_override("font", main_font)
	description_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(description_label)
	
	# Требования
	requirements_container = HBoxContainer.new()
	requirements_container.name = "Requirements"
	requirements_container.add_theme_constant_override("separation", 8)
	vbox.add_child(requirements_container)
	
	# Кнопка «Выбрать для размещения»
	build_button = Button.new()
	build_button.text = "Выбрать для размещения"
	build_button.custom_minimum_size = Vector2(180, 36)
	build_button.add_theme_font_override("font", main_font)
	build_button.pressed.connect(_on_build_button_pressed)
	background.add_child(build_button)

func _update_info_panel():
	if not selected_blueprint:
		blueprint_name_label.text = ""
		description_label.text = ""
		for child in requirements_container.get_children():
			child.queue_free()
		build_button.disabled = true
		return
	
	blueprint_name_label.text = selected_blueprint.display_name
	description_label.text = selected_blueprint.description
	
	# Очищаем старые требования
	for child in requirements_container.get_children():
		child.queue_free()
	
	for req in selected_blueprint.build_requirements:
		var item = Global.get_item_by_name(req.item_name)
		if not item:
			continue
		
		var slot = create_requirement_slot(item, req.quantity)
		requirements_container.add_child(slot)
	
	build_button.disabled = false

func create_requirement_slot(item: Item, needed: int) -> Control:
	var slot = Button.new()
	slot.custom_minimum_size = Vector2(64, 64)
	slot.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	slot.add_theme_stylebox_override("hover",  StyleBoxEmpty.new())
	slot.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	slot.add_theme_stylebox_override("focus",  StyleBoxEmpty.new())
	
	# Фон
	var bg = TextureRect.new()
	bg.texture = slot_bg_texture
	bg.size = Vector2(64, 64)
	bg.position = Vector2(0, 0)
	slot.add_child(bg)
	
	# Рамка
	var frame = TextureRect.new()
	frame.texture = slot_frame_texture
	frame.size = Vector2(64, 64)
	frame.position = Vector2(0, 0)
	slot.add_child(frame)
	
	# Иконка
	var icon = TextureRect.new()
	icon.texture = item.icon
	icon.expand = true
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(48, 48)
	icon.position = Vector2(8, 8)
	slot.add_child(icon)
	
	# Количество
	var label = Label.new()
	label.text = str(needed)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.size = Vector2(64, 64)
	label.position = Vector2(-2, 2)
	label.add_theme_font_override("font", main_font)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
	label.add_theme_color_override("font_color_shadow", Color(0,0,0,0.9))
	slot.add_child(label)
	
	# Проверка наличия (подсветка красным если не хватает)
	var has = 0
	if inventory:
		for inv_item in inventory.items:
			if inv_item and inv_item.name == item.name:
				has += inv_item.quantity
	if has < needed:
		slot.modulate = Color(1.0, 0.4, 0.4, 1.0)
	
	return slot

func _on_build_button_pressed():
	#print(root.log_string, "BuildingUI: _on_build_button_pressed вызван! selected_blueprint = ", selected_blueprint)
	if selected_blueprint:
		emit_signal("blueprint_selected", selected_blueprint)
		#print(root.log_string, "BuildingUI: сигнал blueprint_selected ЭМИТТИРОВАН")
		if player and player.has_node("BuildingPlacer"):
			player.building_placer.activate_build_mode(selected_blueprint)
		else:
			print(root.log_string, "BuildingUI: ОШИБКА! player.building_placer не найден!")

func _on_visibility_changed():
	if visible:
		current_category = 0
		update_blueprints_ui()
		_update_info_panel()
		position_elements()
		update_tab_icons(current_category)
	else:
		selected_blueprint = null
		selected_button = null

# ====================== ПОЗИЦИОНИРОВАНИЕ ======================
func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	var window_size = Vector2(520, 720)
	
	if background is TextureRect and background.texture:
		window_size = background.texture.get_size()
		#print("BuildingUI: размер взят из текстуры Background → ", window_size)
	else:
		print(root.log_string, "WARNING! BuildingUI: Background не является TextureRect или текстура не задана")
	
	
	size = window_size
	custom_minimum_size = window_size
	
	if background:
		background.position = Vector2.ZERO
		background.size = window_size
	
	if content_area:
		content_area.position = Vector2(44, 100)
		content_area.size = Vector2(360, 480)
		
		for tab in content_area.get_children():
			if tab is Control:
				tab.size = content_area.size
				for child in tab.get_children():
					if child is GridContainer:
						child.size = content_area.size - Vector2(20, 20)
	
	# === Главное окно — выровнено по вертикали как инвентарь (не по центру) ===
	position = Vector2(40, 66)   # тот же верхний отступ, что у инвентаря
	
	
	# === Вкладки СПРАВА, слегка выходящие за фон (как в crafting) ===
	var tab_container = background.get_node_or_null("TabButtons")
	if tab_container:
		tab_container.position = Vector2(window_size.x - 28, 140)
	
	
	# === Панель описания + требования (центрирована и поднята) ===
	var info_panel = background.get_node_or_null("InfoPanel")
	if info_panel:
		info_panel.position = Vector2((window_size.x - 380) / 2, 440)
		info_panel.size = Vector2(380, 90)
	
	# Кнопка «Выбрать для размещения»
	if build_button:
		build_button.position = Vector2((window_size.x /2 - build_button.size.x / 2), (window_size.y - 60) )
	
###____________________КОНЕЦ building_ui.gd____________________###
