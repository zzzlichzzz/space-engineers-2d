# скрипт map_ui.gd
extends Control

@onready var root = Global.root
@onready var galaxy_tab = Control.new()
@onready var region_tab = Control.new()
@onready var planet_tab = Control.new()

@onready var background = $Background
@onready var frame = $Frame

@onready var main_font = Global.main_custom_font

var galaxy_manager = null
var current_scene = null
var game_world = null


var map_size = Vector2(650, 650)
var window_size = Vector2(700, 700)



var galaxy_viewport: Control
var galaxy_grid: GridContainer
var is_dragging_galaxy = false
var drag_start_pos_galaxy: Vector2
var map_start_pos_galaxy: Vector2




# Переменные для региона
var region_viewport: Control
var region_map_image: Control  # Контейнер для карты региона (1250x1250)
var viewport_size = Vector2(625, 625)
var image_size = Vector2(5000, 5000)
var is_dragging_region = false
var drag_start_pos: Vector2
var map_start_pos: Vector2
var mouse_pos: Vector2
var current_region_key: Vector2 = Vector2(0, 0)  # current_region_key берётся из game_world, здесь дефолт
var last_update_key: Vector2 = Vector2.ZERO # проверка на смену региона


var player: Node2D
var player_marker: Sprite2D


# === АСИНХРОННАЯ ЗАГРУЗКА ГАЛАКТИКИ ===
var is_galaxy_loading: bool = false
var galaxy_cell_queue: Array[Vector2] = []
var current_galaxy_cell_index: int = 0
const GALAXY_BATCH_SIZE: int = 100   # подбери под свой ПК (100–250)
var galaxy_reg_highlight: Sprite2D = null


# === АСИНХРОННАЯ ОТРИСОВКА АСТЕРОИДОВ ===
var asteroid_queue: Array = []
var ast_img: Image = null
var ast_color: Color = Color(1.0, 0.8, 0.0, 0.3)
const AST_BATCH_SIZE: int = 1250 




# === ИКОНКИ ДЛЯ ВКЛАДОК ===
@onready var galaxy_normal  = preload("res://UI/ui_textures/Map_button.png")
@onready var galaxy_active  = preload("res://UI/ui_textures/Map_button_pressed.png")
@onready var region_normal  = preload("res://UI/ui_textures/Region_button.png")
@onready var region_active  = preload("res://UI/ui_textures/Region_button_pressed.png")
@onready var planet_normal  = preload("res://UI/ui_textures/Planet_button.png")
@onready var planet_active  = preload("res://UI/ui_textures/Planet_button_pressed.png")


var tab_buttons: Array[Button] = []
var tabs: Array[Control] = []


#  Для тултипа объектов региона
var tooltip_panel: PanelContainer = null
var tooltip_label: Label = null
var tooltip_visible: bool = false
var tooltip_object: Node = null
var tooltip_offset: Vector2 = Vector2(10, 10)
var tooltip_start_time: int = 0

var orbit_planet_containers: Array[Control] = []
var orbit_moon_containers: Array[Control] = []
var orbit_moon_rings: Array[Line2D] = []
var orbit_binary_container: Control = null

var MIN_PLANET_INTERACTION_SIZE: float = 16.0


var zoom_level: float = 1.0
var min_zoom: float = 0.125
var max_zoom: float = 2.0
var zoom_step: float = 1.1
var snap_threshold: float = 0.01
var snap_levels: Array[float] = [ 0.125, 0.25, 0.5, 1.0, 2.0]
var scalable_lines: Array[Line2D] = []


var space_scene = null  # Set in initialize()
var planet_map_sprites: Array[Sprite2D] = []  # Parallel to space_scene.planets
var binary_map_sprite: Sprite2D = null




func _ready():
	# Установка размера окна
	custom_minimum_size = window_size
	size = window_size
	background.z_index = 1100
	frame.z_index = 1200
	
	# Изначально скрыто
	visible = false
	
	var map_container = Control.new()
	add_child(map_container)
	map_container.position = Vector2(0, 0)
	map_container.size = Vector2(window_size.x - 64, window_size.y)  # Пространство слева для карт, 150px для кнопок справа
	map_container.z_index = 1110  # Чтобы поверх background
	
	# Добавляем вкладки (контейнеры с картами) в map_container
	map_container.add_child(galaxy_tab)
	map_container.add_child(region_tab)
	map_container.add_child(planet_tab)
	
	for tab in [galaxy_tab, region_tab, planet_tab]:
		tab.size_flags_horizontal = Control.SIZE_FILL | Control.SIZE_EXPAND
		tab.size_flags_vertical = Control.SIZE_FILL | Control.SIZE_EXPAND
	self.tabs = [galaxy_tab, region_tab, planet_tab] # Сохраняем ссылки на вкладки для дальнейшего использования
	
	# Изначально показываем только первую вкладку
	galaxy_tab.visible = true
	region_tab.visible = false
	planet_tab.visible = false
	
	
	
	# контейнер для кнопок переключения вкладок справа по центру
	var button_container = VBoxContainer.new()
	add_child(button_container)
	button_container.position = Vector2(window_size.x - 32, 0)
	button_container.size = Vector2(64, window_size.y)
	button_container.alignment = BoxContainer.ALIGNMENT_CENTER
	button_container.z_index = 1120  # Чтобы кнопки поверх background и map_container
	
	# Сохраняем ссылки на кнопки, чтобы потом менять иконки
	var tab_buttons: Array[Button] = []

	# Создаём кнопки
	for i in 3:
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(48, 48)     # фиксированный размер
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		btn.z_index = 1150
		btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		
		btn.pressed.connect(_on_tab_pressed.bind(i))
		button_container.add_child(btn)
		tab_buttons.append(btn)

	# Сохраняем массив кнопок в переменную класса
	self.tab_buttons = tab_buttons
	
	
	
	
	
	# Инициализация для region_tab
	region_viewport = Control.new()
	region_tab.add_child(region_viewport)
	region_viewport.name = "RegionViewport"
	region_viewport.custom_minimum_size = viewport_size
	region_viewport.size = viewport_size
	region_viewport.position = (map_container.size - viewport_size) / 2 + Vector2(32,0) # Центрирование в map_container (x=0, y=37.5)
	region_viewport.mouse_filter = MOUSE_FILTER_STOP  # Чтобы захватывать input
	region_viewport.clip_contents = true
	
	
	region_map_image = Control.new()
	region_viewport.add_child(region_map_image)
	region_map_image.name = "RegionMapImage"
	region_map_image.custom_minimum_size = image_size
	region_map_image.size = image_size
	region_map_image.position = - (image_size - viewport_size) / 2  # Изначально центрировано (-312.5, -312.5)
	
	
	
	# инициализация сетки для галактики (вызывается в update_map_ui, но здесь готовим контейнер)
	galaxy_viewport = Control.new()
	galaxy_tab.add_child(galaxy_viewport)
	galaxy_viewport.name = "GalaxyViewport"
	galaxy_viewport.custom_minimum_size = viewport_size
	galaxy_viewport.size = viewport_size
	galaxy_viewport.position = (map_container.size - viewport_size) / 2 + Vector2(32, 0)
	galaxy_viewport.mouse_filter = MOUSE_FILTER_STOP
	galaxy_viewport.clip_contents = true
	
	galaxy_grid = GridContainer.new()
	galaxy_viewport.add_child(galaxy_grid)
	galaxy_grid.name = "GalaxyGrid"
	galaxy_grid.size_flags_horizontal = 0
	galaxy_grid.size_flags_vertical = 0
	# позиция будет установлена в update_map_ui (центрирование)
	
	
	# маркер для позиции игрока
	player_marker = Sprite2D.new()
	player_marker.texture = load("res://Textures/player_marker.png")
	player_marker.scale = Vector2(0.5, 0.5)  #
	player_marker.z_index = 3  # Выше всего
	player_marker.visible = false  # Изначально скрыт
	region_map_image.add_child(player_marker)
	
	
	# === ИНДИКАТОР ЗАГРУЗКИ ГАЛАКТИКИ ===
	var loading_label = Label.new()
	loading_label.name = "GalaxyLoadingLabel"
	loading_label.text = "Загрузка карты галактики..."
	loading_label.add_theme_font_override("font", main_font)
	loading_label.add_theme_font_size_override("font_size", 24)
	loading_label.add_theme_color_override("font_color", Color(0.761, 0.795, 0.825, 1.0))
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.z_index = 1300
	loading_label.visible = false
	galaxy_viewport.add_child(loading_label)
	loading_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)  # центрируется автоматически
	
	
	# Инициализация тултипа (аналогично inventory_ui.gd)
	tooltip_label = Label.new()
	tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	tooltip_label.custom_minimum_size = Vector2(240, 0)
	tooltip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tooltip_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	
	# Настраиваем внешний вид текста (чтобы был видимым)
	tooltip_label.add_theme_font_override("font", main_font)
	tooltip_label.add_theme_font_size_override("font_size", 16)
	tooltip_label.add_theme_color_override("font_color", Color.WHITE)
	
	# Создаём PanelContainer
	tooltip_panel = PanelContainer.new()
	add_child(tooltip_panel)
	tooltip_panel.visible = false
	tooltip_panel.z_index = 1300
	tooltip_panel.add_child(tooltip_label)
	
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.1, 0.1, 0.1, 0.9)
	panel_style.border_color = Color(0.8, 0.8, 0.8, 1.0)
	panel_style.set_border_width_all(2)
	tooltip_panel.add_theme_stylebox_override("panel", panel_style)













func initialize(set_player: Node2D):
	player = set_player
	current_scene = player.get_parent()
	game_world = current_scene.get_parent()
	galaxy_manager = game_world.get_node("GalaxyManager")
	space_scene = game_world.get_node("SpaceScene")
	
	if game_world:
		current_region_key = game_world.chunk_manager.player_region
	position_elements()
	# Получаем текущий индекс и обновляем соответственно
	var idx = get_current_tab_idx()
	update_tab_icons(idx)
	match idx:
		0:
			update_galaxy_map()
		1:
			update_region_map()
		2:
			pass  # Для планеты, если нужно, добавьте update_planet_map()




# Функция для получения цвета звезды (скопирована/адаптирована из game_world_scene.gd get_bg_star_color)
# для звезды типа солнца условно star_size = 250 000
func get_star_color(star_size: float) -> Color:
	if star_size < 150_000:
		return Color(1.12, 0.12, 0.19, 1.0).lerp(Color(1.0, 0.45, 0.1, 1.0), clamp((star_size - 100_000) / 50_000.0, 0.0, 1.0))
		
	elif star_size < 225_000:
		return Color(1.0, 0.45, 0.1, 1.0).lerp(Color(1.0, 0.84, 0.20, 1.0), clamp((star_size - 150_000) / 75_000.0, 0.0, 1.0))
		
	elif star_size < 300_000:
		return Color(1.0, 0.84, 0.20, 1.0).lerp(Color(0.98, 0.98, 1.0), clamp((star_size - 225_000) / 75_000.0, 0.0, 1.0))
		
	elif star_size < 400_000:
		return Color(0.98, 0.98, 1.0).lerp(Color(0.5, 0.85, 1.0, 1.0), clamp((star_size - 300_000) / 100_000.0, 0.0, 1.0))
	else: #blue
		return Color(0.5, 0.85, 1.0, 1.0).lerp(Color(0.0, 0.74, 0.98, 1.0), clamp((star_size - 400_000) / 100_000.0, 0.0, 1.0))





func get_orbit_color(temp: float) -> Color:
	
	if temp <= -235:
		return Color(0.3, 0.3, 0.3, 0.8)  # Черный (ну почти)
	elif temp < -185:
		var t_norm = (temp + 235) / 50.0 
		return Color(0.3, 0.3, 0.3, 0.8).lerp(Color(0.4, 0.4, 0.4, 0.4), t_norm)  # Серый к черному
	elif temp < -135:
		var t_norm = (temp + 185) / 50.0 
		return Color(0.4, 0.4, 0.4, 0.4).lerp(Color(0.5, 0, 0.5, 0.4), t_norm)  # Фиолетовый к серому
	elif temp < -85:
		var t_norm = (temp + 135) / 50.0 
		return Color(0.5, 0, 0.5, 0.4).lerp(Color(0, 0, 1, 0.4), t_norm)  # Голубой к фиолетовому
	elif temp < -35:
		var t_norm = (temp + 85) / 50.0 
		return Color(0, 0, 1, 0.4).lerp(Color(0, 1, 1, 0.4), t_norm)  # Бирюзовый к голубому
	elif temp < 15:
		var t_norm = (temp + 35) / 50.0 
		return Color(0, 1, 1, 0.4).lerp(Color(0, 1, 0, 0.4), t_norm)  # Зеленый к бирюзовому
	elif temp <= 65:
		var t_norm = (temp - 15) / 50.0
		return Color(0, 1, 0, 0.4).lerp(Color(1, 1, 0, 0.4), t_norm)  # Зеленый к желтому
	elif temp <= 115:
		var t_norm = (temp - 65) / 50.0
		return Color(1, 1, 0, 0.4).lerp(Color(1, 0.5, 0, 0.4), t_norm)  # Желтый к оранжевому
	elif temp <= 165:
		var t_norm = (temp - 115) / 50.0
		return Color(1, 0.5, 0, 0.4).lerp(Color(1, 0, 0, 0.4), t_norm)  # Оранжевый к красному
	elif temp <= 215:
		var t_norm = (temp - 165) / 50.0
		return Color(1, 0, 0, 0.4).lerp(Color(1.0, 0.6, 0.6, 0.4), t_norm)  # Красный к розовому
	elif temp <= 265:
		var t_norm = (temp - 215) / 50.0
		return Color(1.0, 0.6, 0.6, 0.4).lerp(Color(1.0, 1.0, 1.0, 0.8), t_norm)  # Розоый к белому
	else:
		return Color(1.0, 1.0, 1.0, 0.8)  # Белый






func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	position = (screen_size - window_size) / 2  # Центрирование окна на экране




func _show_galaxy_loading(enable: bool):
	var label = galaxy_viewport.get_node_or_null("GalaxyLoadingLabel")
	if label:
		label.visible = enable



func update_tab_icons(active_idx: int):
	for i in tab_buttons.size():
		var btn = tab_buttons[i]
		match i:
			0: # Галактика
				btn.icon = galaxy_active if i == active_idx else galaxy_normal
			1: # Регион
				btn.icon = region_active if i == active_idx else region_normal
			2: # Планета
				btn.icon = planet_active if i == active_idx else planet_normal






func get_current_tab_idx() -> int:
	# NEW: Определяем текущую активную вкладку по видимости
	for i in tabs.size():
		if tabs[i].visible:
			return i
	return 0  # Дефолт на галактику







func update_map_ui():
	var grid = galaxy_grid
	if not grid:
		return
	
	if is_galaxy_loading:
		return  # уже грузим
	
	# сохраняем позицию и размер до очистки
	var old_position = grid.position
	var old_size = grid.size
	
	# очистка
	for child in grid.get_children():
		child.queue_free()
	
	
	galaxy_reg_highlight = Sprite2D.new()
	galaxy_reg_highlight.name = "GalaxyHighlightFrame"
	galaxy_reg_highlight.texture = load("res://UI/ui_textures/map_current_region.png")
	galaxy_reg_highlight.z_index = 1150
	galaxy_reg_highlight.visible = false
	galaxy_grid.add_child(galaxy_reg_highlight)
	
	
	
	# === НАСТРОЙКИ СЕТКИ ===
	var grid_radius = 32
	var grid_size = 2 * grid_radius + 1
	var cell_size = 16
	var separation = 1
	
	grid.columns = grid_size
	grid.add_theme_constant_override("h_separation", separation)
	grid.add_theme_constant_override("v_separation", separation)
	
	var total_size = grid_size * cell_size + (grid_size - 1) * separation
	grid.custom_minimum_size = Vector2(total_size, total_size)
	grid.size = grid.custom_minimum_size
	
	# позиционирование
	if old_size == Vector2.ZERO or old_size != grid.size:
		grid.position = (galaxy_viewport.size - grid.size) / 2
	else:
		grid.position = old_position
	
	# === ПОДГОТОВКА ОЧЕРЕДИ ===
	galaxy_cell_queue.clear()
	for y in range(-grid_radius, grid_radius + 1):
		for x in range(-grid_radius, grid_radius + 1):
			var region_key = Vector2(x, y) + current_region_key
			galaxy_cell_queue.append(region_key)
	
	current_galaxy_cell_index = 0
	is_galaxy_loading = true
	
	# показываем индикатор загрузки
	_show_galaxy_loading(true)
	grid.visible = false





func update_galaxy_map():
	update_map_ui()




func _position_highlight_frame():
	if not galaxy_reg_highlight or not galaxy_reg_highlight.texture:
		return
	
	var cell_size := 16
	var separation := 1
	var cell_total := cell_size + separation
	var grid_radius := 32
	
	# Центральная ячейка всегда на координатах (32, 32) в сетке
	var center_offset = Vector2(grid_radius, grid_radius) * cell_total + Vector2(cell_size / 2.0, cell_size / 2.0)
	
	galaxy_reg_highlight.position = center_offset
	
	# Масштаб рамки (подгони под свой вкус)
	var tex_size = galaxy_reg_highlight.texture.get_size()
	var desired_size = cell_size * 1.45   # 1.3–1.6 — подбери, чтобы рамка красиво обхватывала ячейку
	galaxy_reg_highlight.scale = Vector2(desired_size / tex_size.x, desired_size / tex_size.y)






func create_galaxy_cell(region_key: Vector2) -> Control:
	var cell_size := 16
	
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(cell_size, cell_size)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	# фон
	var bg_rect = ColorRect.new()
	bg_rect.color = Global.bg_dark_color
	bg_rect.size = Vector2(cell_size, cell_size)
	bg_rect.z_index = 0
	cell.add_child(bg_rect)
	
	if galaxy_manager and galaxy_manager.regions_data.has(region_key):
		var data = galaxy_manager.regions_data[region_key]
		if data["star"] != null:
			var star_sprite = Sprite2D.new()
			star_sprite.texture = load("res://Textures/bg_star.png")
			star_sprite.modulate = get_star_color(data["star"]["size"])
			
			var fixed_diameter = float(cell_size) * 1.2
			var tex_width = star_sprite.texture.get_width()
			star_sprite.scale = Vector2(fixed_diameter / tex_width, fixed_diameter / tex_width)
			star_sprite.position = Vector2(cell_size / 2.0, cell_size / 2.0)
			
			cell.add_child(star_sprite)
			add_second_star(cell, data, cell_size)
	else:
		var gray_rect = ColorRect.new()
		gray_rect.color = Color(0.3, 0.3, 0.3, 1.0)
		gray_rect.size = Vector2(cell_size, cell_size)
		cell.add_child(gray_rect)
	
	return cell



# Функция для обновления карты региона
func update_region_map():
	
	zoom_level = 1.0
	region_map_image.scale = Vector2(zoom_level, zoom_level)
	#region_map_image.position = - (image_size * zoom_level - viewport_size) / 2
	center_region_map_on_player()
	
	current_region_key = game_world.chunk_manager.player_region
	# Сохраняем маркер игрока перед очисткой
	if player_marker and player_marker.get_parent() == region_map_image:
		region_map_image.remove_child(player_marker)  # Удаляем маркер из детей, чтобы не queue_free()
		
		
	# Очистка предыдущих детей в region_map_image
	for child in region_map_image.get_children():
		child.queue_free()
	
	orbit_planet_containers.clear()
	orbit_moon_containers.clear()
	orbit_moon_rings.clear()
	orbit_binary_container = null
	
	
	var bg_rect = ColorRect.new()
	bg_rect.color = Global.bg_dark_color
	bg_rect.size = image_size
	bg_rect.z_index = -10  # Фон ниже всего
	region_map_image.add_child(bg_rect)
	
	
	#for world_obj in space_scene.planets:
	 #var obj_data = {}  # Extract data from world_obj (e.g., world_obj.planet_type, size, etc.)
	 ## Or fetch from galaxy_manager if needed
	 #var container = create_orbit_container(star_pos, 0)  # Dummy radius; update pos later
	 #var sprite = create_planet_sprite(obj_data, container)  # Or moon if type check
	 #container.add_child(sprite)
	 #planet_map_sprites.append(sprite)
	 #orbit_planet_containers.append(container)  # If still using for rings/tooltips
	 ## For moons, check if world_obj.orbital_parent and create sub-container if needed
	
	
	
	if galaxy_manager:
		var data = galaxy_manager.get_region_data(current_region_key)
		
		
		
		if data["star"] != null:
			# Создаём спрайт звезды
			
			# Вместо простого Sprite2D создаём Node2D аналогично star_node
			var star_node = Node2D.new()
			star_node.position = image_size / 2  # Центр карты
			
			# Основной sprite
			var sprite = Sprite2D.new()
			sprite.texture = load("res://Textures/Space_bodies/star_mainbody.png")
			var base_color = get_star_color(data["star"]["size"])
			sprite.modulate = base_color
			star_node.add_child(sprite)
			
			# Масштаб: аналогично star_node, но в масштабе карты (size / 2500)
			var map_size = data["star"]["size"] / 2500.0
			var base_scale = Vector2(map_size / sprite.texture.get_width(), map_size / sprite.texture.get_height())
			sprite.scale = base_scale
			
			# GlowLight (PointLight2D)
			var glow_light = PointLight2D.new()
			glow_light.texture = load("res://Textures/Space_bodies/star_glow.png")
			glow_light.energy = 2 + (data["star"]["size"] / 1_000_000.0) * 0.5
			glow_light.shadow_enabled = true
			
			var warmer_color = make_warmer_color(data["star"]["size"], base_color, 0.25) 
			glow_light.color = warmer_color
			glow_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
			glow_light.shadow_filter_smooth = 2.0
			glow_light.scale = Vector2(1.5, 1.5)
			glow_light.texture_scale = 1.5
			sprite.add_child(glow_light)
			
			# Corona (Sprite2D) с шейдером
			var corona = Sprite2D.new()
			corona.texture = load("res://Textures/Space_bodies/star_glow_corona.png")
			corona.scale = Vector2(2.5, 2.5) # Делаем холст шире
			
			var corona_mat = ShaderMaterial.new()
			# ВНИМАНИЕ: Укажи правильный путь до файла .gdshader!
			corona_mat.shader = load("res://resources/star_shader.gdshader")
			
			var core_color = make_cooler_color(data["star"]["size"], base_color, 0.4)
			var tip_color = make_warmer_color(data["star"]["size"], base_color, 0.5)
			
			corona_mat.set_shader_parameter("color_core", core_color)
			corona_mat.set_shader_parameter("color_mid", base_color)
			corona_mat.set_shader_parameter("color_tip", tip_color)
			corona_mat.set_shader_parameter("inner_radius", 0.20)
			corona_mat.set_shader_parameter("max_width", 0.3)
			
			corona.material = corona_mat
			sprite.add_child(corona)
			
			# CoreGlow (Sprite2D с аддитивным blend)
			var core_glow = Sprite2D.new()
			core_glow.texture = load("res://Textures/Space_bodies/star_glow.png")
			core_glow.scale = Vector2(0.6, 0.6)
			core_glow.modulate = make_cooler_color(data["star"]["size"], base_color, 0.5)
			var core_mat = CanvasItemMaterial.new()
			core_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			core_glow.material = core_mat
			sprite.add_child(core_glow)
			
			## Backup (Sprite2D)
			#var backup = Sprite2D.new()
			#backup.texture = load("res://Textures/bg_star.png")
			#backup.modulate = base_color
			#star_node.add_child(backup)
			
			
			core_glow.z_index = 1
			glow_light.z_index = -2
			corona.z_index = -1
			
			
			# Оборачиваем в Control для захвата мыши
			var star_container = Control.new()
			star_container.name = "StarContainer"
			star_container.mouse_filter = Control.MOUSE_FILTER_STOP
			star_container.custom_minimum_size = Vector2(map_size * 2, map_size * 2)  # Увеличенный размер для удобного наведения
			star_container.position = image_size / 2 - star_container.custom_minimum_size / 2
			star_container.add_child(star_node)
			star_node.position = star_container.custom_minimum_size / 2  # Центрируем Node2D внутри контейнера
			region_map_image.add_child(star_container)
			
			# Устанавливаем метаданные
			star_container.set_meta("info_type", "star")
			star_container.set_meta("data", data["star"])
			
			
			# Подключаем сигналы
			star_container.mouse_entered.connect(_on_object_mouse_entered.bind(star_container))
			star_container.mouse_exited.connect(_on_object_mouse_exited)
			
			
			
			# Для binary_star аналогично, с позицией
			if data.has("binary_star") and data["binary_star"] != null:
				
				
				
				
				var orbit_ring = Line2D.new()
				orbit_ring.default_color = Color(0.8, 0.8, 0.8, 0.4)  # Светлое полупрозрачное кольцо
				orbit_ring.width = 1.0
				orbit_ring.position = image_size / 2  # Центр главной звезды
				var points = []
				var segments = 64  # Кол-во сегментов для круга
				var orbit_radius = data["binary_star"]["orbital_radius"] / 2500.0
				for i in range(segments + 1):
					var angle = (i / float(segments)) * 2 * PI
					points.append(Vector2(cos(angle), sin(angle)) * orbit_radius)
				orbit_ring.points = points
				orbit_ring.z_index = -3  # Ниже звезд, выше фона
				region_map_image.add_child(orbit_ring)
				
				orbit_ring.set_meta("base_width", 1.0)
				scalable_lines.append(orbit_ring)
				
				
				
				var binary_node = Node2D.new()
				var binary_offset = Vector2(
					cos(data["binary_star"]["initial_angle"]),
					sin(data["binary_star"]["initial_angle"])
				) * (data["binary_star"]["orbital_radius"] / 2500.0)
				binary_node.position = image_size / 2 + binary_offset
				
				# Повторяем структуру для binary (аналогично главной, но с её size)
				var binary_sprite = Sprite2D.new()
				binary_sprite.texture = load("res://Textures/Space_bodies/star_mainbody.png")
				var binary_base_color = get_star_color(data["binary_star"]["size"])
				binary_sprite.modulate = binary_base_color
				binary_node.add_child(binary_sprite)
				
				var binary_map_size = data["binary_star"]["size"] / 2500.0
				var binary_base_scale = Vector2(binary_map_size / binary_sprite.texture.get_width(), binary_map_size / binary_sprite.texture.get_height())
				binary_sprite.scale = binary_base_scale
				
				
				
				
				# GlowLight для binary
				var binary_glow_light = PointLight2D.new()
				binary_glow_light.texture = load("res://Textures/Space_bodies/star_glow.png")
				binary_glow_light.energy = 2 + (data["binary_star"]["size"] / 1_000_000.0) * 0.5
				binary_glow_light.shadow_enabled = true
				var binary_warmer_color = make_warmer_color(data["binary_star"]["size"], binary_base_color, 0.25)
				binary_glow_light.color = binary_warmer_color
				binary_glow_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
				binary_glow_light.shadow_filter_smooth = 2.0
				binary_glow_light.scale = Vector2(1.5, 1.5)
				binary_glow_light.texture_scale = 1.5
				#binary_glow_light.range_layer_min = -200
				#binary_glow_light.range_layer_max = 200
				binary_sprite.add_child(binary_glow_light)
				
				# Corona для binary с шейдером
				var binary_corona = Sprite2D.new()
				binary_corona.texture = load("res://Textures/Space_bodies/star_glow_corona.png")
				binary_corona.scale = Vector2(2.5, 2.5) # Делаем холст шире
				
				var bin_corona_mat = ShaderMaterial.new()
				# ВНИМАНИЕ: Укажи правильный путь до файла .gdshader!
				bin_corona_mat.shader = load("res://resources/star_shader.gdshader")
				
				var bin_core_color = make_cooler_color(data["binary_star"]["size"], binary_base_color, 0.4)
				var bin_tip_color = make_warmer_color(data["binary_star"]["size"], binary_base_color, 0.5)
				
				bin_corona_mat.set_shader_parameter("color_core", bin_core_color)
				bin_corona_mat.set_shader_parameter("color_mid", binary_base_color)
				bin_corona_mat.set_shader_parameter("color_tip", bin_tip_color)
				bin_corona_mat.set_shader_parameter("inner_radius", 0.20)
				bin_corona_mat.set_shader_parameter("max_width", 0.3)
				
				binary_corona.material = bin_corona_mat
				binary_sprite.add_child(binary_corona)
				
				# CoreGlow для binary
				var binary_core_glow = Sprite2D.new()
				binary_core_glow.texture = load("res://Textures/Space_bodies/star_glow.png")
				binary_core_glow.scale = Vector2(0.6, 0.6)
				binary_core_glow.modulate = make_cooler_color(data["binary_star"]["size"], binary_base_color, 0.5)
				var binary_core_mat = CanvasItemMaterial.new()
				binary_core_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				binary_core_glow.material = binary_core_mat
				binary_sprite.add_child(binary_core_glow)
				
				## Backup для binary
				#var binary_backup = Sprite2D.new()
				#binary_backup.texture = load("res://Textures/bg_star.png")
				#binary_backup.modulate = binary_base_color
				#binary_node.add_child(binary_backup)
				
				binary_core_glow.z_index = 1
				binary_glow_light.z_index = -2
				binary_corona.z_index = -1
				
				
				# Оборачиваем в Control для захвата мыши
				var binary_container = Control.new()
				binary_container.name = "BinaryStarContainer"
				binary_container.mouse_filter = Control.MOUSE_FILTER_STOP
				binary_container.custom_minimum_size = Vector2(binary_map_size * 2, binary_map_size * 2)  # Увеличенный размер
				binary_container.position = image_size / 2 + binary_offset - binary_container.custom_minimum_size / 2
				binary_container.add_child(binary_node)
				binary_node.position = binary_container.custom_minimum_size / 2  # Центрируем
				region_map_image.add_child(binary_container)
				
				orbit_binary_container = binary_container
				
				# Метаданные для бинарной звезды
				binary_container.set_meta("info_type", "star")  # То же, что и для главной, или "binary_star" если нужно отличать
				binary_container.set_meta("data", data["binary_star"])
				
				# Сигналы
				binary_container.mouse_entered.connect(_on_object_mouse_entered.bind(binary_container))
				binary_container.mouse_exited.connect(_on_object_mouse_exited)
			
			
			
			
			
			
			
			# Добавляем планеты
			for planet_data in data["planets"]:
				var planet_sprite = Sprite2D.new()
				
				# Текстура и цвет по типу (как в planet_marker_node.gd)
				match planet_data["type"]:
					"rocky":
						planet_sprite.texture = load("res://Textures/Space_bodies/placeholder.png")
						planet_sprite.modulate = Color.WHITE
					"gas":
						planet_sprite.texture = load("res://Textures/Space_bodies/gas_placeholder.png")
						# Как в planet_marker: случайный hue
						var hue = planet_data["hue"] if planet_data.has("hue") else randf()  # Используем planet_data["hue"], fallback randf()
						planet_sprite.modulate = Color.from_hsv(hue, 0.8, 1)
				
				
				# Масштаб в пикселях карты
				var planet_map_diameter = planet_data["size"] / 2500.0
				var planet_tex_width = planet_sprite.texture.get_width()
				var planet_scale = planet_map_diameter / planet_tex_width
				planet_sprite.scale = Vector2(planet_scale, planet_scale)
				
				# Позиция: центр + орбитальная позиция на основе initial_angle (масштабированная)
				var planet_offset = Vector2(
					cos(planet_data["initial_angle"]),
					sin(planet_data["initial_angle"])
				) * (planet_data["orbital_radius"] / 2500.0)
				planet_sprite.position = image_size / 2 + planet_offset
				planet_sprite.z_index = 1  # Ниже звезд, но выше фона
				
				
				
				var planet_orbit_ring = Line2D.new()
				var orbit_color = get_orbit_color(planet_data["avg_temperature"])
				planet_orbit_ring.default_color = orbit_color #Color(0.8, 0.8, 0.8, 0.3)
				planet_orbit_ring.width = 1.0
				planet_orbit_ring.position = image_size / 2
				var planet_points = []
				var planet_segments = 64
				var planet_orbit_radius = planet_data["orbital_radius"] / 2500.0
				for i in range(planet_segments + 1):
					var angle = (i / float(planet_segments)) * 2 * PI
					planet_points.append(Vector2(cos(angle), sin(angle)) * planet_orbit_radius)
				planet_orbit_ring.points = planet_points
				planet_orbit_ring.z_index = -3
				region_map_image.add_child(planet_orbit_ring)
				
				planet_orbit_ring.set_meta("base_width", 1.0)
				scalable_lines.append(planet_orbit_ring)
				
				# Оборачиваем в Control
				var planet_container = Control.new()
				planet_container.name = "PlanetContainer"
				planet_container.mouse_filter = Control.MOUSE_FILTER_STOP
				var interaction_size = max(planet_map_diameter * 2, MIN_PLANET_INTERACTION_SIZE)
				planet_container.custom_minimum_size = Vector2(interaction_size, interaction_size)
				planet_container.position = image_size / 2 + planet_offset - planet_container.custom_minimum_size / 2
				planet_container.add_child(planet_sprite)
				planet_sprite.position = planet_container.custom_minimum_size / 2  # Центрируем
				region_map_image.add_child(planet_container)
				
				orbit_planet_containers.append(planet_container)
				
				
				
				var interaction_circle = Line2D.new()
				interaction_circle.default_color = orbit_color  # Используем цвет орбиты для кружка
				interaction_circle.width = 1.0
				interaction_circle.position = planet_container.custom_minimum_size / 2  # Центрируем относительно контейнера (позиция планеты)
				var circle_points = []
				var circle_segments = 32
				var circle_radius = interaction_size / 2  # Радиус равен половине размера зоны
				var planet_center = planet_container.position + planet_container.custom_minimum_size / 2
				
				for i in range(circle_segments + 1):
					var angle = (i / float(circle_segments)) * 2 * PI
					circle_points.append(Vector2(cos(angle), sin(angle)) * circle_radius)
				interaction_circle.points = circle_points
				interaction_circle.z_index = 2  # Выше планеты для видимости
				planet_container.add_child(interaction_circle)
				
				interaction_circle.set_meta("base_width", 1.0)
				scalable_lines.append(interaction_circle)
				
				
				
				# Метаданные
				planet_container.set_meta("info_type", "planet")
				planet_container.set_meta("data", planet_data)
				
				# Сигналы
				planet_container.mouse_entered.connect(_on_object_mouse_entered.bind(planet_container))
				planet_container.mouse_exited.connect(_on_object_mouse_exited)
				
				
				
				
				
				
				if planet_data.has("moons"):
					for moon_data in planet_data["moons"]:
						# Отрисовка орбиты луны (круг вокруг планеты)
						var moon_orbit = Line2D.new()
						moon_orbit.default_color = Color(0.5, 0.5, 0.5, 0.4)  # Серый для лунных орбит
						moon_orbit.width = 0.5
						moon_orbit.points = create_circle_points(32, moon_data["orbital_radius"] / 2500.0)
						moon_orbit.position = planet_center
						region_map_image.add_child(moon_orbit)
						orbit_moon_rings.append(moon_orbit)
						
						moon_orbit.set_meta("base_width", 1.0)
						scalable_lines.append(moon_orbit)
						
						
						
						
						
						
						# Контейнер для луны (спрайт + тултип)
						var moon_map_diameter = moon_data["size"] / 2500.0
						
						var moon_cont = Control.new()
						var moon_interaction_size = max(moon_map_diameter * 2, MIN_PLANET_INTERACTION_SIZE / 2 )
						moon_cont.custom_minimum_size = Vector2(moon_interaction_size, moon_interaction_size)
						
						
						
						
						# Начальная позиция луны относительно планеты
						var moon_angle = moon_data["initial_angle"]
						var moon_offset = Vector2(cos(moon_angle), sin(moon_angle)) * (moon_data["orbital_radius"] / 2500.0)
						moon_cont.position = planet_center + moon_offset - moon_cont.custom_minimum_size / 2
						
						region_map_image.add_child(moon_cont)
						
						# Спрайт луны
						var moon_sprite = Sprite2D.new()
						moon_sprite.texture = preload("res://Textures/Space_bodies/placeholder.png")  # Текстура луны
						moon_sprite.scale = Vector2(moon_map_diameter / moon_sprite.texture.get_width(), moon_map_diameter / moon_sprite.texture.get_height())
						moon_sprite.position = moon_cont.custom_minimum_size / 2
						moon_cont.add_child(moon_sprite)
						
						# Тултип для луны
						moon_cont.set_meta("info_type", "moon")
						moon_cont.set_meta("data", moon_data)
						moon_cont.connect("mouse_entered", _on_object_mouse_entered.bind(moon_cont))
						moon_cont.connect("mouse_exited", _on_object_mouse_exited)
						
						# Добавляем в массив для обновления позиций (расширяем orbit_planet_containers на sub-moons)
						orbit_moon_containers.append(moon_cont)
						
						
						# ──────────────── Визуальный индикатор зоны взаимодействия (как у планет) ────────────────
						var moon_interaction_circle = Line2D.new()
						moon_interaction_circle.default_color = Color(0.6, 0.9, 1.0, 0.4)   # светло-голубой / циан, полупрозрачный
						# Можно взять тот же цвет, что и орбита луны:
						# moon_interaction_circle.default_color = Color(0.5, 0.5, 0.5, 0.4)
						
						moon_interaction_circle.width = 0.5
						moon_interaction_circle.position = moon_cont.custom_minimum_size / 2   # центр относительно контейнера
						moon_interaction_circle.z_index = 2   # чуть выше самой луны
						
						var moon_circle_points = []
						var moon_circle_segments = 32
						var moon_circle_radius = moon_interaction_size / 2.0
						
						for i in range(moon_circle_segments + 1):
							var angle = (i / float(moon_circle_segments)) * 2 * PI
							moon_circle_points.append(Vector2(cos(angle), sin(angle)) * moon_circle_radius)

						moon_interaction_circle.points = moon_circle_points
						moon_cont.add_child(moon_interaction_circle)
						
						moon_interaction_circle.set_meta("base_width", 1.0)
						scalable_lines.append(moon_interaction_circle)
				
		
		
		
		
		
		
		var old_sprite = region_map_image.get_node_or_null("ast_sprite")
		if old_sprite:
			region_map_image.remove_child(old_sprite)
			old_sprite.queue_free()
		
		
		var ast_sprite = Sprite2D.new()
		ast_sprite.name = "ast_sprite"
		ast_sprite.position = Vector2(2500, 2500)
		ast_sprite.z_index = -5
		ast_sprite.scale = Vector2(4.0, 4.0)  # ×4 для покрытия 5000×5000 из 1250×1250
		ast_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ast_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		
		
		
		ast_img = Image.create(1250, 1250, false, Image.FORMAT_RGBA8)
		var ast_tex = ImageTexture.create_from_image(ast_img)
		ast_sprite.texture = ast_tex
		
		asteroid_queue.clear()
		if data.has("chunk_asteroids") and not data["chunk_asteroids"].is_empty():
			asteroid_queue = data["chunk_asteroids"].keys().duplicate()  # Копируем ключи для обработки
		
		
		region_map_image.add_child(ast_sprite)
		
		
		# Добавляем маркер игрока обратно после обновления карты
		if player_marker:
			region_map_image.add_child(player_marker)  # Добавляем маркер обратно
			player_marker.visible = true  # Показываем маркер
		
		
		
	else:
		print(root.log_string, "MapUI: update_region_map: GalaxyManager not found!")
		
	last_update_key = current_region_key






func add_second_star(cell: Control, data: Dictionary, cell_size: int):
	if data.has("binary_star") and data["binary_star"] != null:
		var second_star_sprite = Sprite2D.new()
		second_star_sprite.texture = load("res://Textures/bg_star.png")
		var color = get_star_color(data["binary_star"]["size"])
		second_star_sprite.modulate = color
		
		# Меньший размер: 0.7 от основной
		var fixed_diameter = cell_size * 0.7  # Примерно, адаптировано под cell_size
		var tex_width = second_star_sprite.texture.get_width()
		var fixed_scale = fixed_diameter / tex_width
		second_star_sprite.scale = Vector2(fixed_scale, fixed_scale)
		
		# Смещение: напр. вправо-вниз
		second_star_sprite.position = Vector2(cell_size / 2 + cell_size / 4, 
												cell_size / 2 + cell_size / 4)
		second_star_sprite.z_index = 2  # На уровне первой звезды
		
		cell.add_child(second_star_sprite)






func create_circle_points(segments: int, radius: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	for i in range(segments + 1):
		var angle = 2 * PI * i / segments
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points







func update_orbital_positions():
	var data = galaxy_manager.get_region_data(current_region_key)
	if not data.has("generation_time"):
		return  # Если нет времени генерации, пропускаем (для старых регионов)
	
	var gen_time: int = data["generation_time"]
	var t: float = Time.get_unix_time_from_system() - gen_time  # CHANGED: Исправлено на правильный метод Godot 4 для получения unix time
	
	# Обновление бинарной звезды
	if orbit_binary_container:
		#var rel_pos = (space_scene.binary_star.global_position - space_scene.star.global_position) / map_scale
		#orbit_binary_container.position = star_pos + rel_pos  # Or direct to sprite.position
		
		var bin_data = orbit_binary_container.get_meta("data")
		var period = bin_data["orbital_period"]
		if period > 0:
			var angle = bin_data["initial_angle"] + (fmod(t, period) / period) * 2 * PI
			var offset = Vector2(cos(angle), sin(angle)) * (bin_data["orbital_radius"] / 2500.0)
			orbit_binary_container.position = image_size / 2 + offset - orbit_binary_container.custom_minimum_size / 2
	
	
	
	## Update planets/moons
	 #for i in space_scene.planets.size():
		  #if i < planet_map_sprites.size():
				#var world_obj = space_scene.planets[i]
				#var parent_pos = space_scene.star.global_position
				#if world_obj.orbital_parent:  # Moon
					 #parent_pos = world_obj.orbital_parent.global_position
				#var rel_pos = (world_obj.global_position - parent_pos) / map_scale
				#orbit_planet_containers[i].position = star_pos + rel_pos  # Adjust for moon parent if sub-containers
				## Update rings if dynamic: redraw Line2D points based on current orbital_radius
	
	
	# Обновление планет
	for i in range(data["planets"].size()):
		var pl_data = data["planets"][i]
		var cont = orbit_planet_containers[i]
		var period = pl_data["orbital_period"]
		if period > 0:
			var angle = pl_data["initial_angle"] + (fmod(t, period) / period) * 2 * PI
			var offset = Vector2(cos(angle), sin(angle)) * (pl_data["orbital_radius"] / 2500.0)
			cont.position = image_size / 2 + offset - cont.custom_minimum_size / 2
			var planet_center = cont.position + cont.custom_minimum_size / 2
			
			
			
			
			if pl_data.has("moons"):
				for j in range(pl_data["moons"].size()):
					var moon_data = pl_data["moons"][j]
					
					var moon_idx = 0
					for k in range(i):
						moon_idx += data["planets"][k]["moons"].size() if data["planets"][k].has("moons") else 0
					moon_idx += j
					
					if moon_idx < orbit_moon_containers.size():
						var moon_cont = orbit_moon_containers[moon_idx]
						var moon_period = moon_data["orbital_period"]
						if moon_period > 0:
							var moon_angle = moon_data["initial_angle"] + (fmod(t, moon_period) / moon_period) * 2 * PI
							var moon_offset = Vector2(cos(moon_angle), sin(moon_angle)) * (moon_data["orbital_radius"] / 2500.0)
							moon_cont.position = planet_center + moon_offset - moon_cont.custom_minimum_size / 2
					
					if moon_idx < orbit_moon_rings.size():
						orbit_moon_rings[moon_idx].position = planet_center







func _process(delta):
	if region_tab.visible and player:
		
		if player_marker and  player_marker.visible:
			# Получаем позицию игрока относительно центра региона (0,0 в мире -> image_size/2 на карте)
			var player_pos = player.global_position / 2500.0  # NEW: Масштаб 10k units/px
			player_marker.position = image_size / 2 + player_pos
			player_marker.rotation = player.rotation
			player_marker.scale = Vector2(0.5, 0.5) / zoom_level # компенсация зума
		
		current_region_key = game_world.chunk_manager.player_region
		
		if current_region_key != last_update_key:
			update_region_map()
		
		update_orbital_positions()
		
		
		
		
		
		
		# Логика проверки наведения на спрайты звезд/планет и показа тултипа
		var mouse_pos = get_global_mouse_position()
		
		# Проверка задержки и показа тултипа
		if tooltip_object and not tooltip_visible:
			if Time.get_ticks_msec() - tooltip_start_time > 400:  # Задержка 0.4 секунды
				tooltip_visible = true
				var obj_data = tooltip_object.get_meta("data")
				var text = ""
				if obj_data:  # Проверка на наличие данных
					match tooltip_object.get_meta("info_type"):
						"star":
							text = "Star\nType: %s\nDiameter: %.0f km\nMass: %.1f solar masses\nTemperature: %.0f K" % [
								obj_data["type"],
								obj_data["size"],
								obj_data["mass"],
								obj_data["temp"],
							]
						
						
						
						"planet":
							text = "Planet\nType: %s\nClass: %s\nDiameter: %.0f km\nOrbital Radius: %.2f AU\nAvg Temperature: %.0f °C\nRotation Period: %.0f hours\nOrbital Year: %.0f earth days" % [
								obj_data["type"], 
								obj_data["class"],
								(2 * obj_data["size"] / PI) if obj_data["type"] == "rocky" else obj_data["size"], # Условный расчёт диаметра
								obj_data["orbital_radius"] / Global.AU,
								obj_data["avg_temperature"],
								obj_data["axial_period_game_hours"],
								obj_data["orbital_period_earth_days"],
								]
							
							if obj_data["type"] == "rocky":
								text += "\nEquator Length: %.0f km" % obj_data["equator_length"]
								text += "\nHas Atmosphere: %s" % ("Yes" if obj_data["has_atmosphere"] else "No")
							
							text += "\nMass: %.2f %s" % [obj_data["mass"], "M_Earth" if obj_data["type"] == "rocky" else "M_Jup"]
							
							if obj_data["type"] == "gas":
								text += "\nHue: %.2f\nAxial Rotation Speed: %.2f" % [obj_data["hue"], obj_data["axial_rotation_speed"]]
							
							text += "\nMoons: %d" % obj_data["moons"].size()
							
							
							
						"moon":
							text = "Moon\nType: %s\nClass: %s\nDiameter: %.0f km\nOrbital Radius: %.2f km\nAvg Temperature: %.0f °C\nRotation Period: %.0f hours\nOrbital Period: %.0f earth days" % [
								obj_data["type"], 
								obj_data["class"],
								obj_data["size"],
								obj_data["orbital_radius"],
								obj_data["avg_temperature"],
								obj_data["axial_period_game_hours"],
								obj_data["orbital_period_earth_days"],
							]
							text += "\nMass: %.2f M_Earth" % obj_data["mass"]
				
				
				
				
				else:  # Если данных нет, выводим ошибку
					text = "Error: No data available for this object"
				tooltip_label.text = text
				tooltip_panel.visible = true
				
				# Принудительно обновляем размер панели после установки текста (на случай задержки)
				tooltip_panel.queue_redraw()  # Или call_deferred("_update_tooltip_size")
				
				# Позиционирование (как раньше)
				var proposed_pos = mouse_pos + tooltip_offset
				var screen_size = get_viewport().get_visible_rect().size
				
				if proposed_pos.x + tooltip_panel.size.x > screen_size.x:
					proposed_pos.x = mouse_pos.x - tooltip_panel.size.x - tooltip_offset.x
				if proposed_pos.y + tooltip_panel.size.y > screen_size.y:
					proposed_pos.y = mouse_pos.y - tooltip_panel.size.y - tooltip_offset.y
				
				tooltip_panel.global_position = proposed_pos
				tooltip_panel.custom_minimum_size = tooltip_label.get_minimum_size() + Vector2(16, 12)  # чуть меньше отступов
				tooltip_panel.size = tooltip_panel.custom_minimum_size
		
		
		
		
		
		
		
		
		
		
# === АСИНХРОННАЯ ЗАГРУЗКА ГАЛАКТИКИ ===
	if is_galaxy_loading:
		var added = 0
		while added < GALAXY_BATCH_SIZE and current_galaxy_cell_index < galaxy_cell_queue.size():
			var key = galaxy_cell_queue[current_galaxy_cell_index]
			var cell = create_galaxy_cell(key)
			galaxy_grid.add_child(cell)
			current_galaxy_cell_index += 1
			added += 1
		
		if current_galaxy_cell_index >= galaxy_cell_queue.size():
			is_galaxy_loading = false
			_show_galaxy_loading(false)
			galaxy_grid.visible = true
			
			_position_highlight_frame()
			if galaxy_reg_highlight: galaxy_reg_highlight.visible = true
			
			print(root.log_string, "Galaxy map loaded (", galaxy_cell_queue.size(), " cells)")
	
	
	# Асинхронная обработка астероидов для региона
	if asteroid_queue.size() > 0 and ast_img != null:
		var processed = 0
		var ast_sprite = region_map_image.get_node_or_null("ast_sprite")
		
		while processed < AST_BATCH_SIZE and asteroid_queue.size() > 0:
			var chunk_key = asteroid_queue.pop_front()
			if chunk_key != null:
				ast_img.set_pixel(int(chunk_key.x), int(chunk_key.y), ast_color)
			processed += 1
		
		if processed > 0 and ast_sprite != null:
			ast_sprite.texture.update(ast_img)
	
		# Обновляем текстуру после батча (для визуализации прогрузки)
		
		# Если очередь пуста, очищаем ресурсы (опционально)
		if asteroid_queue.size() == 0:
			ast_img = null  # Сброс, чтобы не обрабатывать заново
			print(root.log_string, "MapUI: Асинхронная отрисовка астероидов завершена для региона: ", current_region_key)






func _input(event):
	mouse_pos = get_global_mouse_position()
	
	# ==================== ГАЛАКТИКА ====================
	if galaxy_tab.visible:
		var viewport_rect = galaxy_viewport.get_global_rect()
		
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				# Начинаем драг ТОЛЬКО если кликнули внутри viewport
				if viewport_rect.has_point(mouse_pos):
					is_dragging_galaxy = true
					drag_start_pos_galaxy = event.global_position
					map_start_pos_galaxy = galaxy_grid.position
			else:
				# Отпускаем ВСЕГДА, если был драг (даже если курсор уже снаружи)
				if is_dragging_galaxy:
					is_dragging_galaxy = false
		
		elif event is InputEventMouseMotion and is_dragging_galaxy:
			# Двигаем всегда, пока флаг активен
			var delta = event.global_position - drag_start_pos_galaxy
			var new_pos = map_start_pos_galaxy + delta
			
			var grid_size = galaxy_grid.size
			var vp_size = galaxy_viewport.size
			
			var min_pos = Vector2(min(0.0, vp_size.x - grid_size.x), min(0.0, vp_size.y - grid_size.y))
			var max_pos = Vector2(max(0.0, vp_size.x - grid_size.x), max(0.0, vp_size.y - grid_size.y))
			
			new_pos = Vector2(
				clamp(new_pos.x, min_pos.x, max_pos.x),
				clamp(new_pos.y, min_pos.y, max_pos.y)
			)
			
			galaxy_grid.position = new_pos
	
	
	# ==================== РЕГИОН ====================
	if region_tab.visible:
		var viewport_rect = region_viewport.get_global_rect()
		
		# ── Колесо мыши ────────────────────────────────────────
		if event is InputEventMouseButton:
			if viewport_rect.has_point(mouse_pos):
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					if event.pressed:
						_handle_zoom(zoom_step)
				elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					if event.pressed:
						_handle_zoom(1.0 / zoom_step)
			
			
		# ── Перетаскивание левой кнопкой ───────────────────────
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if viewport_rect.has_point(mouse_pos):
					is_dragging_region = true
					drag_start_pos = event.global_position
					map_start_pos = region_map_image.position
			else: # отпустили (released)
				if is_dragging_region:
					is_dragging_region = false
		
		
		# ── Движение мыши при активном драге ───────────────────
		elif event is InputEventMouseMotion and is_dragging_region:
			var delta = event.global_position - drag_start_pos
			var new_pos = map_start_pos + delta
			
			# Динамический clamp с учётом zoom (как в _handle_zoom)
			var effective_size = image_size * zoom_level
			
			var min_pos = Vector2(
				min(0, viewport_size.x - effective_size.x),
				min(0, viewport_size.y - effective_size.y)
				)
			var max_pos = Vector2(
				max(0, viewport_size.x - effective_size.x),
				max(0, viewport_size.y - effective_size.y)
				)
			
			new_pos = Vector2(
				clamp(new_pos.x, min_pos.x, max_pos.x),
				clamp(new_pos.y, min_pos.y, max_pos.y)
				)
			
			region_map_image.position = new_pos

	
	




func _handle_zoom(factor: float):
	var zoom_center = region_viewport.get_local_mouse_position()
	var old_scale = region_map_image.scale.x
	
	zoom_level *= factor
	zoom_level = clamp(zoom_level, min_zoom, max_zoom)
	
	# Прилипание к уровням 1× и 2×
	for snap in snap_levels:
		if abs(zoom_level - snap) < snap_threshold:
			zoom_level = snap
			break
	
	var new_scale = Vector2(zoom_level, zoom_level)
	var map_local_pos = (zoom_center - region_map_image.position) / old_scale
	region_map_image.scale = new_scale
	region_map_image.position = zoom_center - map_local_pos * zoom_level

	# Сдвиг карты, чтобы курсор оставался на том же месте
	var effective_size = image_size * zoom_level
	
	var min_pos = Vector2(
		min(0, viewport_size.x - effective_size.x),
		min(0, viewport_size.y - effective_size.y)
	)
	var max_pos = Vector2(
		max(0, viewport_size.x - effective_size.x),
		max(0, viewport_size.y - effective_size.y)
	)
	
	region_map_image.position.x = clamp(region_map_image.position.x, min_pos.x, max_pos.x)
	region_map_image.position.y = clamp(region_map_image.position.y, min_pos.y, max_pos.y)
	
	if effective_size.x <= viewport_size.x:
		region_map_image.position.x = (viewport_size.x - effective_size.x) / 2
	if effective_size.y <= viewport_size.y:
		region_map_image.position.y = (viewport_size.y - effective_size.y) / 2
	
	
	var line_scale_factor = 1.0 / zoom_level
	
	for line in scalable_lines:
		if is_instance_valid(line):
			line.width = line.get_meta("base_width", 1.0) * line_scale_factor




func center_region_map_on_player():
	if not player or not region_map_image or not is_instance_valid(player):
		return
	
	# Позиция игрока на карте (в координатах region_map_image)
	var player_map_pos = image_size / 2.0 + (player.global_position / 2500.0)
	
	# Центр viewport'а
	var viewport_center = viewport_size / 2.0
	
	# Вычисляем позицию карты так, чтобы игрок был в центре экрана
	var target_position = viewport_center - player_map_pos * zoom_level
	
	# Ограничиваем, чтобы карта не уходила за пределы
	var effective_size = image_size * zoom_level
	var min_pos = Vector2(
		min(0, viewport_size.x - effective_size.x),
		min(0, viewport_size.y - effective_size.y)
	)
	var max_pos = Vector2(
		max(0, viewport_size.x - effective_size.x),
		max(0, viewport_size.y - effective_size.y)
	)
	
	region_map_image.position = Vector2(
		clamp(target_position.x, min_pos.x, max_pos.x),
		clamp(target_position.y, min_pos.y, max_pos.y)
	)
	
	# Если карта меньше viewport — полностью центрируем
	if effective_size.x <= viewport_size.x:
		region_map_image.position.x = (viewport_size.x - effective_size.x) / 2.0
	if effective_size.y <= viewport_size.y:
		region_map_image.position.y = (viewport_size.y - effective_size.y) / 2.0
	
	print(root.log_string, "MapUI: Карта региона центрирована на игроке (", player.global_position, ")")







# функция для обработки нажатия кнопок переключения вкладок
func _on_tab_pressed(idx: int):
	var tabs = [galaxy_tab, region_tab, planet_tab]
	for i in tabs.size():
		tabs[i].visible = (i == idx)
	
	update_tab_icons(idx)          # ← обновляем иконки
	
	if idx == 0:
		current_region_key = game_world.chunk_manager.player_region
		update_galaxy_map()
	elif idx == 1:
		current_region_key = game_world.chunk_manager.player_region
		update_region_map()




# Функции для цветов (скопированы из star_node.gd)
func make_warmer_color(star_size: float, col: Color, strength: float = 0.15) -> Color:  # Изменено: весь body функции заменён на версию из star_node.gd
	var warmth_factor = 1.0 - strength  # Фактор <1 для сдвига в тёплую сторону
	var min_size = 100_000.0  # Минимальный размер для обработки (как в lerp red)
	var effective_size = star_size * warmth_factor  # использование size (требует доступа к size, предположим доступен в контексте)
	
	# Изменение: обработка ниже минимума — экстраполируем в deep red
	if effective_size < min_size:
		var deep_red = Color(0.8, 0.1, 0.1, 1.0)  # Более тёмный/глубокий красный для экстра-тёплого
		var norm = clamp((min_size - effective_size) / min_size, 0.0, 1.0)  # Нормализация для lerp
		return get_star_color(min_size).lerp(deep_red, norm)  # От базового red к deep red
	
	# Основная логика: получаем "тёплый" цвет через get_star_color с effective_size
	var warmer_col = get_star_color(effective_size)
	
	# Сохраняем снижение насыщенности для мягкости (как раньше)
	var h = warmer_col.h
	var s = clamp(warmer_col.s * (1.0 - strength * 0.3), 0.4, 1.0)
	var v = warmer_col.v
	
	return Color.from_hsv(h, s, v, col.a)  # col.a для сохранения альфы, хотя обычно 1.0



func make_cooler_color(star_size: float, col: Color, strength: float = 0.15) -> Color:  # Изменено: весь body функции заменён на версию из star_node.gd
	var cool_factor = 1.0 + strength  # Фактор >1 для сдвига в холодную сторону
	var max_size = 500_000.0  # Максимальный размер для обработки (как в lerp blue)
	var effective_size = star_size * cool_factor  # NEW: использование size (требует доступа к size, предположим доступен в контексте)
	
	# обработка выше максимума — экстраполирьуем в deep blue
	if effective_size > max_size:
		var deep_blue = Color(0.1, 0.5, 1.0, 1.0)  # Более глубокий синий для extra-hot
		var norm = clamp((effective_size - max_size) / max_size, 0.0, 1.0)  # Нормализация для lerp
		return get_star_color(max_size).lerp(deep_blue, norm)  # От базового blue к deep blue
	
	# Основная логика: получаем "холодный" цвет через get_star_color с effective_size
	var cooler_col = get_star_color(effective_size)
	
	# Снижение насыщенности для мягкости (как в warmer)
	var h = cooler_col.h
	var s = clamp(cooler_col.s * (1.0 - strength * 0.3), 0.4, 1.0)
	var v = cooler_col.v
	
	return Color.from_hsv(h, s, v, col.a * 1)  # Alpha=0.7 для полупрозрачности свечения (но в вызове col.a *1, скорректировать если нужно)


func _on_object_mouse_entered(obj: Control):
	tooltip_object = obj
	tooltip_start_time = Time.get_ticks_msec()
	tooltip_visible = false
	tooltip_panel.visible = false

func _on_object_mouse_exited():
	tooltip_visible = false
	tooltip_panel.visible = false
	tooltip_object = null
	tooltip_start_time = 0
	


###____________________КОНЕЦ СКРИПТА____________________###
