### скрипт hud.gd ###
### дочерний UIManager, который дочерний root_node ###

extends CanvasLayer

@onready var root = Global.root
@onready var health_bar = $HealthBar
@onready var health_label = $HealthLabel
@onready var quick_menu = $QuickMenu
@export var inventory_ui_scene : PackedScene
@export var quick_access_ui_scene: PackedScene
@export var map_ui_scene: PackedScene
@export var crafting_ui_scene: PackedScene
@export var suit_ui_scene: PackedScene
@export var building_ui_scene: PackedScene

var inventory: Inventory
var player : Node2D = null

var quick_access_scene: Control = null # Экземпляр сцены панели быстрого доступа
var inventory_ui: Control = null  # Экземпляр сцены инвентаря
var map_ui: Control = null
var crafting_ui: Control = null
var suit_ui: Control = null

var inventory_button: Button = null
var map_button: Button = null
var crafting_button: Button = null

var is_inventory_open = false
var is_map_open = false
var is_crafting_open = false

var building_ui: Control = null
var is_building_ui_open = false
var building_button: Button = null



@onready var inventory_icon_closed = preload("res://UI/ui_textures/Inventory_button.png")
@onready var inventory_icon_open   = preload("res://UI/ui_textures/Inventory_button_pressed.png")

@onready var map_icon_closed = preload("res://UI/ui_textures/Map_button.png")
@onready var map_icon_open   = preload("res://UI/ui_textures/Map_button_pressed.png")

@onready var crafting_icon_closed = preload("res://UI/ui_textures/Crafting_button.png")
@onready var crafting_icon_open   = preload("res://UI/ui_textures/Crafting_button_pressed.png")

@onready var building_icon_closed = preload("res://UI/ui_textures/Building_button.png")
@onready var building_icon_open   = preload("res://UI/ui_textures/Building_button_pressed.png")


func _ready():
	visible = false
	layer = 1000
		# Создаём сцену инвентаря один раз при запуске
	inventory_ui = inventory_ui_scene.instantiate()
	inventory_ui.name = "InventoryUI" # Явно задаём имя
	inventory_ui.z_index = 1000
	inventory_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(inventory_ui)
	inventory_ui.visible = false # Скрываем по умолчанию
	#print("HUD: Создан узел InventoryUI с именем:", inventory_ui.name)
	
	quick_access_scene = quick_access_ui_scene.instantiate()
	quick_access_scene.name = "quick_access_scene" # Явно задаём имя
	quick_access_scene.z_index = 900
	quick_access_scene.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(quick_access_scene)
	quick_access_scene.visible = false # Скрываем по умолчанию
	#print("HUD: Создан узел QuickAccessBar с именем:", quick_access_scene.name)
	
	
	map_ui = map_ui_scene.instantiate()  # инстанциация сцены карты
	map_ui.name = "MapUI"  # задаём имя
	map_ui.z_index = 1100  # z_index выше, аналогично inventory_ui
	map_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(map_ui)  # добавляем в HUD
	map_ui.visible = false  # скрываем по умолчанию
	
	
	crafting_ui = crafting_ui_scene.instantiate()
	crafting_ui.name = "CraftingUI"
	crafting_ui.z_index = 1150
	crafting_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(crafting_ui)
	crafting_ui.visible = false
	
	
	suit_ui = suit_ui_scene.instantiate()
	suit_ui.name = "SuitUI"
	suit_ui.z_index = 850
	suit_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(suit_ui)
	suit_ui.visible = false
	
	
	
	building_ui = building_ui_scene.instantiate()
	building_ui.name = "BuildingUI"
	building_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	building_ui.z_index = 1200
	add_child(building_ui)
	building_ui.visible = false
	
	
	
	# === КНОПКА ИНВЕНТАРЯ СПРАВА ===
	inventory_button = Button.new()
	inventory_button.name = "InventoryToggleButton"
	inventory_button.custom_minimum_size = Vector2(64, 64)   # квадратная кнопка
	inventory_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inventory_button.expand_icon = true
	inventory_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	inventory_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	inventory_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	inventory_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	inventory_button.z_index = 950
	inventory_button.connect("pressed", Callable(self, "_on_inventory_button_pressed"))
	add_child(inventory_button)
	print("hud: _ready(): кнопка инвентаря создана")
	update_inventory_button_icon()
	
	
	### === КНОПКА КАРТЫ ===
	map_button = Button.new()
	map_button.name = "MapToggleButton"
	map_button.custom_minimum_size = Vector2(64, 64)
	map_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_button.expand_icon = true
	map_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	map_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	map_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	map_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	map_button.z_index = 950
	map_button.connect("pressed", Callable(self, "_on_map_button_pressed"))
	add_child(map_button)
	update_map_button_icon()
	
	crafting_button = Button.new()
	crafting_button.name = "CraftingToggleButton"
	crafting_button.custom_minimum_size = Vector2(64, 64)
	crafting_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crafting_button.expand_icon = true
	crafting_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	crafting_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	crafting_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	crafting_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	crafting_button.z_index = 950
	crafting_button.connect("pressed", Callable(self, "_on_crafting_button_pressed"))
	add_child(crafting_button)
	update_crafting_button_icon()
	
	
	# === КНОПКА СТРОИТЕЛЬСТВА (слева) ===
	building_button = Button.new()
	building_button.name = "BuildingToggleButton"
	building_button.custom_minimum_size = Vector2(64, 64)
	building_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	building_button.expand_icon = true
	building_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	building_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	building_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	building_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	building_button.z_index = 950
	building_button.connect("pressed", Callable(self, "_on_building_button_pressed"))
	add_child(building_button)
	update_building_button_icon()
	
	
	
	_setup_tile_tooltip()
	
	
	# === ПОДКЛЮЧЕНИЕ СИГНАЛА СТРОИТЕЛЬСТВА ===
	if not building_ui.blueprint_selected.is_connected(_on_blueprint_selected):
		building_ui.blueprint_selected.connect(_on_blueprint_selected)
		print(root.log_string, "HUD: сигнал blueprint_selected успешно подключён")
	
	
	
	update_menu_visibility(false)
	
	
	
	
	if Global.settings_manager:
		call_deferred("update_ui_scale")
	else:
		print("WARNING! hud: _ready(): Global.settings_manager не найден!")
	#Global.connect("player_spawned", Callable(self, "_on_player_spawned")) #отказ от сигналов - работают через жопу
	Global.hud = self  # установка глобальной ссылки на HUD для прямых вызовов из других скриптов
	position_elements()  # вызов позиционирования элементов при инициализации
	get_tree().root.connect("size_changed", Callable(self, "position_elements"))
	
	print("Кнопка финальная позиция: ", inventory_button.global_position)
	print("HUD visible: ", visible, " | кнопка visible: ", inventory_button.visible)




func _on_blueprint_selected(blueprint: TileResource):
	if not blueprint:
		return
	print(root.log_string, "HUD: blueprint_selected → ", blueprint.display_name)
	
	if player and player.has_node("BuildingPlacer"):
		player.building_placer.activate_build_mode(blueprint)
	else:
		print(root.log_string, "HUD: ОШИБКА! player.building_placer не найден!")



func update_inventory_button_icon():
	if not inventory_button:
		return
		
	if is_inventory_open:
		inventory_button.icon = inventory_icon_open
		inventory_button.tooltip_text = "Закрыть инвентарь"
	else:
		inventory_button.icon = inventory_icon_closed
		inventory_button.tooltip_text = "Открыть инвентарь"



func update_map_button_icon():
	if not map_button: return
	
	if is_map_open:
		map_button.icon = map_icon_open
		map_button.tooltip_text = "Закрыть карту"
	else:
		map_button.icon = map_icon_closed
		map_button.tooltip_text = "Открыть карту"



func update_crafting_button_icon():
	if not crafting_button: return
	
	if is_crafting_open:
		crafting_button.icon = crafting_icon_open
		crafting_button.tooltip_text = "Закрыть крафт"
	else:
		crafting_button.icon = crafting_icon_closed
		crafting_button.tooltip_text = "Открыть крафт"




func update_building_button_icon():
	if not building_button: return
	if is_building_ui_open:
		building_button.icon = building_icon_open
		building_button.tooltip_text = "Закрыть строительство"
	else:
		building_button.icon = building_icon_closed
		building_button.tooltip_text = "Открыть строительство"

func _on_building_button_pressed():
	if Global.ui_manager:
		Global.ui_manager.toggle_building_ui()
		update_building_button_icon()
	else:
		print(root.log_string, "WARNING! hud: building_button: Global.ui_manager не найден!")







func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	
	# Фиксированные позиции для health_bar и health_label (верхний левый угол)
	if health_bar:
		health_bar.position = Vector2(5, 5)
	if health_label:
		health_label.position = Vector2(10, 7)
	
	# Позиционирование quick_menu (предполагаем, что это панель или кнопка; размещаем внизу по центру)
	if quick_menu:
		quick_menu.position = Vector2(screen_size.x / 2 - quick_menu.size.x / 2, screen_size.y - quick_menu.size.y)
	
	# Вызов позиционирования для quick_access_scene (уже имеет свою функцию)
	if quick_access_scene:
		quick_access_scene.position_elements()
	
	# Для inventory_ui и map_ui позиционирование вызывается при открытии или инициализации, но для безопасности вызываем здесь (если visible)
	if inventory_ui and inventory_ui.visible:
		inventory_ui.position_elements()
	if map_ui and map_ui.visible:
		map_ui.position_elements() 
	if crafting_ui and crafting_ui.visible:
		crafting_ui.position_elements()
	if suit_ui:
		suit_ui.position_elements()
		
		
	
# Кнопка инвентаря — правая сторона экрана (вертикально по центру)
	if inventory_button:
		inventory_button.position = Vector2(
			screen_size.x - inventory_button.size.x - 16,
			screen_size.y / 6 - inventory_button.size.y / 2
		)
		
	###  КНОПКА КАРТЫ ===
	if map_button:
		map_button.position = Vector2(
			screen_size.x - inventory_button.size.x - 16,
			screen_size.y / 6 - map_button.size.y / 2 + 160 # 64 размер кнопки и 16 отступ между
		)
	
	if crafting_button:
		crafting_button.position = Vector2(
			screen_size.x - crafting_button.size.x - 16,
			screen_size.y / 6 - crafting_button.size.y / 2 + 80   # выше инвентаря
		)

	if building_button:
		building_button.position = Vector2(
			16,  # левый край
			screen_size.y / 2 - building_button.size.y / 2 - 100  # чуть выше центра
		)




func update_ui_scale():
	if not Global.settings_manager:
		print("WARNING! HUD: update_ui_scale(): settings_manager не найден")
		return
	var scale_val = Global.settings_manager.ui_scale
	
	if health_bar:
		health_bar.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): health_bar не найден")
	if health_label:
		health_label.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): health_label не найден")
	if quick_menu:
		quick_menu.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): quick_menu не найден")
	if inventory_ui:
		inventory_ui.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): inventory_ui не найден")
	if quick_access_scene:
		quick_access_scene.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale():quick_access_scene не найден")
	if map_ui:  # масштабируем карту, если существует
		map_ui.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): map_ui не найден")  # предупреждение
	if crafting_ui:
		crafting_ui.scale = Vector2(scale_val, scale_val)
	if suit_ui:
		suit_ui.scale = Vector2(scale_val, scale_val)
	
	if inventory_button:
		inventory_button.scale = Vector2(scale_val, scale_val)
	if map_button:
		if map_button: map_button.scale = Vector2(scale_val, scale_val)
	if crafting_button:
		crafting_button.scale = Vector2(scale_val, scale_val)
	
	position_elements()
	
	
	
	position_elements()








func set_player(player_instance: Node2D):
	print(root.log_string, "HUD: set_player: player получен")
	player = player_instance  # Сохраняем ссылку на игрока
	if not player:
		print(root.log_string, "HUD: set_player: WARNING! player не установлен!")
	inventory = player.get_node("Inventory")
	print(root.log_string,"Inventory: ",  inventory)
	
	if inventory:
		#print("HUD: Инвентарь найден:", inventory)
		inventory.inventory_ui = inventory_ui
		inventory.quick_access_scene = quick_access_scene # Добавляем ссылку на quick_access_scene в inventory
		inventory_ui.initialize(inventory, player)
		quick_access_scene.initialize(inventory, player) # Инициализируем панель
	else:
		print("WARNING! HUD: _on_player_spawned: Инвентарь не найден!")
	
	map_ui.initialize(player)
	suit_ui.initialize(player)
	var died_callable = Callable(self, "_on_player_died")
	player.connect("player_died", Callable(self, "_on_player_died"))
	visible = true
	update_menu_visibility(true)
	update_health()
	
	# Добавлено: Вывод координат расположения элементов HUD для отладки
	#print("HUD: Позиция health_bar: ", health_bar.global_position if health_bar else "health_bar не найден")
	#print("HUD: Позиция health_label: ", health_label.global_position if health_label else "health_label не найден")
	#print("HUD: Позиция quick_menu: ", quick_menu.global_position if quick_menu else "quick_menu не найден")
	#print("HUD: Позиция inventory_ui: ", inventory_ui.global_position if inventory_ui else "inventory_ui не найден")
	#print("HUD: Позиция quick_access_scene: ", quick_access_scene.global_position if quick_access_scene else "quick_access_scene не найден")
	#print("HUD: Позиция map_ui: ", map_ui.global_position if map_ui else "map_ui не найден")
#
#





func _on_player_died():
	is_inventory_open = false
	is_map_open = false
	##Global.player_manager.clear_player() ОЧИСТКА ГЛОБАЛЬНОЙ ПЕРЕМЕННОЙ ИГРОКА НА БУДУЩЕЕ
	update_menu_visibility(false)








func reset_hud():
	player = null
	inventory = null
	is_inventory_open = false
	is_map_open = false
	is_crafting_open = false
	visible = false
	
	if inventory_ui:
		inventory_ui.queue_free()
		inventory_ui = inventory_ui_scene.instantiate()
		inventory_ui.name = "InventoryUI" # Явно задаём имя
		add_child(inventory_ui)
		inventory_ui.visible = false # Скрываем по умолчанию
		
	if quick_access_scene:
		quick_access_scene.queue_free()
		quick_access_scene = quick_access_ui_scene.instantiate()
		quick_access_scene.name = "quick_access_scene" # Явно задаём имя
		add_child(quick_access_scene)
		quick_access_scene.visible = false # Скрываем по умолчанию
	
	if map_ui:  # Новый код: переинстанцируем карту аналогично inventory_ui
		map_ui.queue_free()
		map_ui = map_ui_scene.instantiate()
		map_ui.name = "MapUI"
		add_child(map_ui)
		map_ui.visible = false
	
	if crafting_ui:                                      # ← CRAFTING
		crafting_ui.queue_free()
		crafting_ui = crafting_ui_scene.instantiate()
		crafting_ui.name = "CraftingUI"
		add_child(crafting_ui)
		crafting_ui.visible = false
	
	if suit_ui:
		suit_ui.queue_free()
		suit_ui = suit_ui_scene.instantiate()
		suit_ui.name = "SuitUI"
		add_child(suit_ui)
		suit_ui.visible = false
	
	if building_ui:
		building_ui.queue_free()
		building_ui = building_ui_scene.instantiate()
		building_ui.name = "BuildingUI"
		add_child(building_ui)
		building_ui.visible = false
	is_building_ui_open = false
	
	
	update_menu_visibility(false)
	#print("HUD: Состояние сброшено")






func update_menu_visibility(set_visibility):
	# Показываем меню, если игрок присутствует, иначе скрываем
	visible = set_visibility
	quick_menu.visible = set_visibility
	quick_access_scene.visible = set_visibility
	inventory_ui.visible = is_inventory_open and set_visibility
	map_ui.visible = is_map_open and set_visibility
	crafting_ui.visible = is_crafting_open and set_visibility
	suit_ui.visible = set_visibility   # костюм всегда виден вместе с HUD
	building_ui.visible = is_building_ui_open and set_visibility
	
	if inventory_button: update_inventory_button_icon()
	if map_button: update_map_button_icon()
	if crafting_button:  update_crafting_button_icon()
	
	if set_visibility: position_elements()
	
	var tooltip = get_node_or_null("TileTooltip")
	if tooltip and tooltip is PanelContainer and tooltip.name == "TileTooltip":
		tooltip.visible = false
	
	# Вывод координат расположения элементов после обновления видимости для отладки
	#print("HUD: update_menu_visibility: Позиция quick_menu: ", quick_menu.global_position if quick_menu else "quick_menu не найден")
	#print("HUD: update_menu_visibility: Позиция quick_access_scene: ", quick_access_scene.global_position if quick_access_scene else "quick_access_scene не найден")
	#print("HUD: update_menu_visibility: Позиция inventory_ui: ", inventory_ui.global_position if inventory_ui else "inventory_ui не найден")
	#print("HUD: update_menu_visibility: Позиция map_ui: ", map_ui.global_position if map_ui else "map_ui не найден")
#


func update_health():
	if player:
		health_bar.max_value = player.max_health
		health_bar.value = player.current_health  
		health_label.text = "HP: %d/%d" % [player.current_health, player.max_health]




func _setup_tile_tooltip():
	var tooltip = PanelContainer.new()
	tooltip.name = "TileTooltip"
	tooltip.visible = false
	tooltip.z_index = 1600
	tooltip.modulate.a = 0.95
	add_child(tooltip)
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.08, 0.95)
	style.border_color = Color(0.7, 0.8, 1.0, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)          # ← ИСПРАВЛЕНО
	tooltip.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", 6)
	tooltip.add_child(vbox)
	
	# --- Название ---
	var name_lbl = Label.new()
	name_lbl.name = "NameLabel"
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	vbox.add_child(name_lbl)
	
	# --- Здоровье ---
	var health_lbl = Label.new()
	health_lbl.name = "HealthLabel"
	health_lbl.add_theme_font_size_override("font_size", 14)
	vbox.add_child(health_lbl)
	
	# --- Описание ---
	var desc_lbl = Label.new()
	desc_lbl.name = "DescriptionLabel"
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc_lbl.custom_minimum_size.x = 280
	vbox.add_child(desc_lbl)
	
	# --- Ресурсы (Grid) ---
	var req_grid = GridContainer.new()
	req_grid.name = "RequirementsGrid"
	req_grid.columns = 1
	req_grid.add_theme_constant_override("h_separation", 8)
	req_grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(req_grid)
	
	# Сохраняем ссылки
	tooltip.set_meta("vbox", vbox)
	tooltip.set_meta("name_label", name_lbl)
	tooltip.set_meta("health_label", health_lbl)
	tooltip.set_meta("desc_label", desc_lbl)
	tooltip.set_meta("req_grid", req_grid)
	
	print(root.log_string, "HUD: TileTooltip успешно создан")
	
	Global.hud_tile_tooltip = tooltip  # для быстрого доступа из player (опционально)




func update_tile_tooltip(info: Dictionary, mouse_world: Vector2):
	var tooltip = get_node_or_null("TileTooltip")
	if not tooltip:
		return
	
	if info.is_empty() or (is_inventory_open or is_map_open or is_crafting_open or is_building_ui_open):
		tooltip.visible = false
		return
	
	var vbox = tooltip.get_meta("vbox")
	var name_lbl = tooltip.get_meta("name_label")
	var health_lbl = tooltip.get_meta("health_label")
	var desc_lbl = tooltip.get_meta("desc_label")
	var req_grid = tooltip.get_meta("req_grid")
	
	# Очистка старых ресурсов
	for child in req_grid.get_children():
		child.queue_free()
	
	var is_struct = info.get("is_structure", false)
	name_lbl.text = info.get("display_name", "Unknown")
	
	var health_label_text = "Прочность" if is_struct else "Здоровье"
	health_lbl.text = "%s: %.0f / %.0f" % [health_label_text, info.get("health", 0), info.get("max_health", 100)]
	desc_lbl.text = info.get("description", "")
	
	# Ресурсы строительства
	if not info.get("is_natural", true) and info.get("requirements", []).size() > 0:
		var title = Label.new()
		title.text = "Требуется для постройки:"
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
		req_grid.add_child(title)
		
		for req in info["requirements"]:
			var line = Label.new()
			var percent = ""
			if req.needed > 0:
				percent = " (%.0f%%)" % (float(req.invested) / req.needed * 100)
			line.text = "%s: %d/%d%s" % [req.item_name, req.invested, req.needed, percent]
			line.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9) if req.invested >= req.needed else Color(1.0, 0.7, 0.4))
			req_grid.add_child(line)
	
	# === ИСПРАВЛЕННОЕ ПОЗИЦИОНИРОВАНИЕ (самое простое и надёжное) ===
	var screen_pos = get_viewport().get_mouse_position()   # ← HUD — CanvasLayer, поэтому mouse уже в экранных координатах
	
	# Показываем tooltip чуть правее и выше курсора
	tooltip.global_position = screen_pos + Vector2(24, -tooltip.size.y - 20)
	
	# Не вылезать за пределы экрана
	var viewport_size = get_viewport().get_visible_rect().size
	tooltip.global_position = Vector2(
		viewport_size.x - tooltip.size.x - 20,
		viewport_size.y - tooltip.size.y - 20
	)
	
	tooltip.visible = true






func _on_inventory_button_pressed():
	if Global.ui_manager:
		Global.ui_manager.toggle_inventory()   # обычный инвентарь игрока (без цели)
		update_inventory_button_icon()
	else:
		print(root.log_string, "WARNING! hud: inventory_button: Global.ui_manager не найден!")




func _on_map_button_pressed():
	if Global.ui_manager:
		Global.ui_manager.toggle_map()
		update_map_button_icon()
	else:
		print(root.log_string, "WARNING! hud: map_button: Global.ui_manager не найден!")



func _on_crafting_button_pressed():
	if Global.ui_manager:
		Global.ui_manager.toggle_crafting()
		update_crafting_button_icon()
	else:
		print(root.log_string, "WARNING! hud: crafting_button: Global.ui_manager не найден!")


#
#
#func _process(_delta) :
	#if player:
		#update_health()
	#print(visible, quick_menu.visible, inventory_ui.visible)


###____________________КОНЕЦ СКРИПТА____________________######
