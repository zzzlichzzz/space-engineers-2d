extends Control
class_name MapUI

@onready var root = Global.root
@onready var background = $Background
@onready var frame = $Frame
@onready var main_font = Global.main_custom_font

var window_size = Vector2(700, 700)

var galaxy_tab: MapGalaxy
var region_tab: MapRegion
var planet_tab: Control # Заглушка под будущую вкладку
var tabs: Array[Control] = []
var tab_buttons: Array[Button] = []

var player: Node2D
var game_world = null
var galaxy_manager = null

# === ИКОНКИ ДЛЯ ВКЛАДОК ===
@onready var galaxy_normal  = preload("res://UI/ui_textures/Map_button.png")
@onready var galaxy_active  = preload("res://UI/ui_textures/Map_button_pressed.png")
@onready var region_normal  = preload("res://UI/ui_textures/Region_button.png")
@onready var region_active  = preload("res://UI/ui_textures/Region_button_pressed.png")
@onready var planet_normal  = preload("res://UI/ui_textures/Planet_button.png")
@onready var planet_active  = preload("res://UI/ui_textures/Planet_button_pressed.png")

# === ТУЛТИП ===
var tooltip_panel: PanelContainer = null
var tooltip_label: Label = null
var tooltip_visible: bool = false
var tooltip_object: Control = null
var tooltip_offset: Vector2 = Vector2(10, 10)
var tooltip_start_time: int = 0

func _ready():
	custom_minimum_size = window_size
	size = window_size
	background.z_index = 1100
	frame.z_index = 1200
	visible = false
	
	var map_container = Control.new()
	map_container.size = Vector2(window_size.x - 64, window_size.y)
	map_container.z_index = 1110
	add_child(map_container)
	
	# Подключаем наши новые скрипты
	galaxy_tab = MapGalaxy.new()
	region_tab = MapRegion.new()
	planet_tab = Control.new()
	
	tabs = [galaxy_tab, region_tab, planet_tab]
	for tab in tabs:
		tab.size_flags_horizontal = Control.SIZE_FILL | Control.SIZE_EXPAND
		tab.size_flags_vertical = Control.SIZE_FILL | Control.SIZE_EXPAND
		map_container.add_child(tab)
		tab.visible = false
		
		# Подключаем сигналы от дочерних вкладок для тултипа
		if tab.has_signal("show_tooltip"):
			tab.connect("show_tooltip", _on_object_mouse_entered)
			tab.connect("hide_tooltip", _on_object_mouse_exited)
	
	galaxy_tab.visible = true
	
	_setup_buttons()
	_setup_tooltip()

func _setup_buttons():
	var button_container = VBoxContainer.new()
	button_container.position = Vector2(window_size.x - 32, 0)
	button_container.size = Vector2(64, window_size.y)
	button_container.alignment = BoxContainer.ALIGNMENT_CENTER
	button_container.z_index = 1120
	add_child(button_container)

	for i in 3:
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(48, 48)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		btn.z_index = 1150
		for state in ["normal", "hover", "pressed", "focus"]:
			btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		btn.pressed.connect(_on_tab_pressed.bind(i))
		button_container.add_child(btn)
		tab_buttons.append(btn)

func _setup_tooltip():
	tooltip_label = Label.new()
	tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	tooltip_label.custom_minimum_size = Vector2(240, 0)
	tooltip_label.add_theme_font_override("font", main_font)
	tooltip_label.add_theme_font_size_override("font_size", 16)
	
	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.z_index = 1300
	tooltip_panel.add_child(tooltip_label)
	
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.1, 0.1, 0.1, 0.9)
	panel_style.border_color = Color(0.8, 0.8, 0.8, 1.0)
	panel_style.set_border_width_all(2)
	tooltip_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(tooltip_panel)

func initialize(set_player: Node2D):
	player = set_player
	game_world = player.get_parent().get_parent()
	galaxy_manager = game_world.get_node("GalaxyManager")
	
	var screen_size = get_viewport().get_visible_rect().size
	position = (screen_size - window_size) / 2
	
	# Инициализируем вкладки
	galaxy_tab.initialize(galaxy_manager, self)
	region_tab.initialize(galaxy_manager, player, self)
	
	_on_tab_pressed(0)

func _on_tab_pressed(idx: int):
	for i in tabs.size():
		tabs[i].visible = (i == idx)
	
	for i in tab_buttons.size():
		match i:
			0: tab_buttons[i].icon = galaxy_active if i == idx else galaxy_normal
			1: tab_buttons[i].icon = region_active if i == idx else region_normal
			2: tab_buttons[i].icon = planet_active if i == idx else planet_normal
	
	if idx == 0: galaxy_tab.update_map(game_world.chunk_manager.player_region)
	elif idx == 1: region_tab.update_map(game_world.chunk_manager.player_region)

func _process(_delta):
	_update_tooltip_position()

func _update_tooltip_position():
	if tooltip_object and not tooltip_visible:
		if Time.get_ticks_msec() - tooltip_start_time > 400:
			tooltip_visible = true
			tooltip_panel.visible = true
			tooltip_label.text = _generate_tooltip_text(tooltip_object)
			tooltip_panel.queue_redraw()
			
	if tooltip_visible:
		var mouse_pos = get_global_mouse_position()
		var proposed_pos = mouse_pos + tooltip_offset
		var screen_size = get_viewport().get_visible_rect().size
		
		if proposed_pos.x + tooltip_panel.size.x > screen_size.x:
			proposed_pos.x = mouse_pos.x - tooltip_panel.size.x - tooltip_offset.x
		if proposed_pos.y + tooltip_panel.size.y > screen_size.y:
			proposed_pos.y = mouse_pos.y - tooltip_panel.size.y - tooltip_offset.y
			
		tooltip_panel.global_position = proposed_pos
		tooltip_panel.custom_minimum_size = tooltip_label.get_minimum_size() + Vector2(16, 12)
		tooltip_panel.size = tooltip_panel.custom_minimum_size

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

# Логика генерации текста вынесена сюда для чистоты
func _generate_tooltip_text(obj: Control) -> String:
	var data = obj.get_meta("data")
	if not data: return "Error: No data"
	
	match obj.get_meta("info_type"):
		"star":
			return "Star\nType: %s\nDiameter: %.0f km\nMass: %.1f solar masses\nTemperature: %.0f K" % [data["type"], data["size"], data["mass"], data["temp"]]
		"planet":
			var text = "Planet\nType: %s\nClass: %s\nDiameter: %.0f km\nOrbital Radius: %.2f AU\nAvg Temperature: %.0f °C\nRotation Period: %.0f hours\nOrbital Year: %.0f earth days" % [
				data["type"], data["class"], (2 * data["size"] / PI) if data["type"] == "rocky" else data["size"],
				data["orbital_radius"] / Global.AU, data["avg_temperature"], data["axial_period_game_hours"], data["orbital_period_earth_days"]
			]
			if data["type"] == "rocky":
				text += "\nEquator Length: %.0f km\nHas Atmosphere: %s" % [data["equator_length"], "Yes" if data["has_atmosphere"] else "No"]
			text += "\nMass: %.2f %s" % [data["mass"], "M_Earth" if data["type"] == "rocky" else "M_Jup"]
			if data["type"] == "gas":
				text += "\nHue: %.2f\nAxial Rotation Speed: %.2f" % [data["hue"], data["axial_rotation_speed"]]
			text += "\nMoons: %d" % data["moons"].size()
			return text
		"moon":
			return "Moon\nType: %s\nClass: %s\nDiameter: %.0f km\nOrbital Radius: %.2f km\nAvg Temperature: %.0f °C\nRotation Period: %.0f hours\nOrbital Period: %.0f earth days\nMass: %.2f M_Earth" % [
				data["type"], data["class"], data["size"], data["orbital_radius"], data["avg_temperature"], data["axial_period_game_hours"], data["orbital_period_earth_days"], data["mass"]
			]
	return ""

# Утилиты цветов вынесены в конец главного класса
func get_star_color(star_size: float) -> Color:
	if star_size < 150_000: return Color(1.12, 0.12, 0.19).lerp(Color(1.0, 0.45, 0.1), clamp((star_size - 100_000) / 50_000.0, 0.0, 1.0))
	elif star_size < 225_000: return Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.84, 0.20), clamp((star_size - 150_000) / 75_000.0, 0.0, 1.0))
	elif star_size < 300_000: return Color(1.0, 0.84, 0.20).lerp(Color(0.98, 0.98, 1.0), clamp((star_size - 225_000) / 75_000.0, 0.0, 1.0))
	elif star_size < 400_000: return Color(0.98, 0.98, 1.0).lerp(Color(0.5, 0.85, 1.0), clamp((star_size - 300_000) / 100_000.0, 0.0, 1.0))
	else: return Color(0.5, 0.85, 1.0).lerp(Color(0.0, 0.74, 0.98), clamp((star_size - 400_000) / 100_000.0, 0.0, 1.0))

func adjust_temp_color(base: Color, size: float, strength: float, cooler: bool) -> Color:
	var factor = 1.0 + strength if cooler else 1.0 - strength
	var limit = 500_000.0 if cooler else 100_000.0
	var eff_size = size * factor
	if (cooler and eff_size > limit) or (not cooler and eff_size < limit):
		var extreme = Color(0.1, 0.5, 1.0) if cooler else Color(0.8, 0.1, 0.1)
		return get_star_color(limit).lerp(extreme, clamp(abs(eff_size - limit) / limit, 0.0, 1.0))
	var c = get_star_color(eff_size)
	return Color.from_hsv(c.h, clamp(c.s * (1.0 - strength * 0.3), 0.4, 1.0), c.v, base.a)

# Возвращаем функцию расчета цвета орбиты в зависимости от температуры
func get_orbit_color(temp: float) -> Color:
	if temp <= -235: return Color(0.3, 0.3, 0.3, 0.8)
	elif temp < -185: return Color(0.3, 0.3, 0.3, 0.8).lerp(Color(0.4, 0.4, 0.4, 0.4), (temp + 235) / 50.0)
	elif temp < -135: return Color(0.4, 0.4, 0.4, 0.4).lerp(Color(0.5, 0, 0.5, 0.4), (temp + 185) / 50.0)
	elif temp < -85: return Color(0.5, 0, 0.5, 0.4).lerp(Color(0, 0, 1, 0.4), (temp + 135) / 50.0)
	elif temp < -35: return Color(0, 0, 1, 0.4).lerp(Color(0, 1, 1, 0.4), (temp + 85) / 50.0)
	elif temp < 15: return Color(0, 1, 1, 0.4).lerp(Color(0, 1, 0, 0.4), (temp + 35) / 50.0)
	elif temp <= 65: return Color(0, 1, 0, 0.4).lerp(Color(1, 1, 0, 0.4), (temp - 15) / 50.0)
	elif temp <= 115: return Color(1, 1, 0, 0.4).lerp(Color(1, 0.5, 0, 0.4), (temp - 65) / 50.0)
	elif temp <= 165: return Color(1, 0.5, 0, 0.4).lerp(Color(1, 0, 0, 0.4), (temp - 115) / 50.0)
	elif temp <= 215: return Color(1, 0, 0, 0.4).lerp(Color(1.0, 0.6, 0.6, 0.4), (temp - 165) / 50.0)
	elif temp <= 265: return Color(1.0, 0.6, 0.6, 0.4).lerp(Color(1.0, 1.0, 1.0, 0.8), (temp - 215) / 50.0)
	else: return Color(1.0, 1.0, 1.0, 0.8)
