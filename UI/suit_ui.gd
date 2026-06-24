### скрипт suit_ui.gd ###
### UI костюма — левый нижний угол экрана ###
### Отображает: энергию, кислород (прогресс-бары), радиацию (градиент белый→зелёный), температуру (генерируемый градиент как в map_ui) ###

extends Control

@onready var root = Global.root
@onready var main_font = Global.main_custom_font

var player: Node2D = null

# Основные узлы
var background: ColorRect
var energy_bar: ProgressBar
var energy_value_label: Label
var oxygen_bar: ProgressBar
var oxygen_value_label: Label

var rad_gradient: TextureRect
var rad_fill: ColorRect
var rad_protection_marker: ColorRect   # ← вертикальная линия посередине (уровень защиты)
var rad_value_label: Label

var temp_gradient: TextureRect
var temp_current_label: Label
var temp_internal_label: Label
var safe_min_indicator: ColorRect
var safe_max_indicator: ColorRect
var temp_indicator: ColorRect
var int_temp_indicator: ColorRect
var safe_min_label: Label
var safe_max_label: Label

# === ИНДИКАТОР ДЫХАНИЯ СПРАВА ===
var breath_hold_bar: ProgressBar
var breath_hold_label: Label


const TEMP_SCALE_MIN: float = -273.0
const TEMP_SCALE_MAX: float = 273.0
const TEMP_BAR_WIDTH: float = 260.0
const TEMP_BAR_HEIGHT: float = 10.0

const BAR_HEIGHT = 10
const PANEL_WIDTH = 380
const PANEL_HEIGHT = 150   # стало компактнее

const SAFE_COLOR = Color(0.0, 1.0, 0.0, 0.95)
const CURRENT_COLOR = Color(1.0, 0.35, 0.0, 1.0)
const INTERNAL_COLOR = Color(0.5, 0.85, 1.0, 1.0)

const ENERGY_COLOR: Color = Color(1.0, 0.85, 0.0, 0.95)   # жёлтый
const OXYGEN_COLOR: Color = Color(0.0, 0.65, 1.0, 0.95)   # синий



func _ready():
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	size = custom_minimum_size
	
	# === ОСНОВНОЙ ФОН ПАНЕЛИ ===
	var background = TextureRect.new()
	background.texture = preload("res://UI/ui_textures/suit_ui_bg.png")
	background.stretch_mode = TextureRect.STRETCH_KEEP
	background.size = size
	background.z_index = -10
	add_child(background)
	
	# === ОДНА ОБЩАЯ РАМКА ДЛЯ ВСЕХ ШКАЛ ===
	var scale_frame = TextureRect.new()
	scale_frame.texture = preload("res://UI/ui_textures/suit_ui_bg_upper.png")
	scale_frame.stretch_mode = TextureRect.STRETCH_KEEP
	scale_frame.size = size
	scale_frame.z_index = 0
	add_child(scale_frame)
	
	# === РУЧНОЕ ПОЗИЦИОНИРОВАНИЕ НАДПИСЕЙ === заменены на иконки
	#var title_energy = create_title_label("ENERGY")
	#title_energy.position = Vector2(14, 10)
	#add_child(title_energy)
	#
	#var title_oxygen = create_title_label("OXYGEN")
	#title_oxygen.position = Vector2(14, 36)
	#add_child(title_oxygen)
	#
	#var title_rad = create_title_label("RADIATION")
	#title_rad.position = Vector2(14, 62)
	#add_child(title_rad)
	#
	#var title_temp = create_title_label("TEMPERATURE")
	#title_temp.position = Vector2(14, 92)
	#add_child(title_temp)
	
	# === VBox ТОЛЬКО ДЛЯ КОНТЕНТА ===
	var main_vbox = VBoxContainer.new()
	main_vbox.position = Vector2(48, 14)
	main_vbox.size = Vector2(260, 130)
	main_vbox.add_theme_constant_override("separation", 12)
	add_child(main_vbox)
	
	# === ENERGY ===
	var energy_row = create_stat_row(ENERGY_COLOR)
	energy_bar = energy_row.get_child(0)
	energy_value_label = energy_row.get_child(1)
	main_vbox.add_child(energy_row)
	
	
	
	# === OXYGEN ===
	var oxygen_container = HBoxContainer.new()
	oxygen_container.add_theme_constant_override("separation", 8)
	
	# Основная шкала кислорода
	oxygen_bar = ProgressBar.new()
	oxygen_bar.custom_minimum_size = Vector2(200, BAR_HEIGHT)
	oxygen_bar.max_value = 100.0
	oxygen_bar.value = 0.0
	oxygen_bar.show_percentage = false
	oxygen_bar.add_theme_stylebox_override("background", StyleBoxFlat.new())
	var oxygen_fill_style = StyleBoxFlat.new()
	oxygen_fill_style.bg_color = OXYGEN_COLOR
	oxygen_bar.add_theme_stylebox_override("fill", oxygen_fill_style)
	oxygen_container.add_child(oxygen_bar)
	
	# Малая шкала дыхания (сразу после кислорода)
	breath_hold_bar = ProgressBar.new()
	breath_hold_bar.custom_minimum_size = Vector2(24, BAR_HEIGHT)
	breath_hold_bar.max_value = 1.0
	breath_hold_bar.value = 0.0
	breath_hold_bar.show_percentage = false
	var breath_style = StyleBoxFlat.new()
	breath_style.bg_color = Color(0.0, 0.65, 1.0, 0.95)
	breath_hold_bar.add_theme_stylebox_override("fill", breath_style)
	oxygen_container.add_child(breath_hold_bar)
	
	# Суммарное значение (кислород + дыхание)
	oxygen_value_label = Label.new()
	oxygen_value_label.add_theme_font_override("font", main_font)
	oxygen_value_label.add_theme_font_size_override("font_size", 14)
	oxygen_value_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	oxygen_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	oxygen_value_label.custom_minimum_size = Vector2(68, BAR_HEIGHT)
	oxygen_container.add_child(oxygen_value_label)
	
	main_vbox.add_child(oxygen_container)
	
	
	
	# === RADIATION ===
	var rad_row = create_rad_row()
	main_vbox.add_child(rad_row)
	
	# === TEMPERATURE ===
	var temp_row = create_temp_row()
	main_vbox.add_child(temp_row)
	
	position_elements()

# ====================== ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ======================


func create_stat_row(fill_color: Color) -> HBoxContainer:
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	
	var bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(200, BAR_HEIGHT)
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", StyleBoxFlat.new())
	
	var fill_style = StyleBoxFlat.new()
	fill_style.bg_color = fill_color
	bar.add_theme_stylebox_override("fill", fill_style)
	
	box.add_child(bar)
	
	var val_lbl = Label.new()
	val_lbl.add_theme_font_override("font", main_font)
	val_lbl.add_theme_font_size_override("font_size", 14)
	val_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.custom_minimum_size = Vector2(68, BAR_HEIGHT)
	box.add_child(val_lbl)
	
	return box




func create_title_label(text: String) -> Label:
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", main_font)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.88, 0.92))
	return lbl




func create_rad_row() -> HBoxContainer:
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	
	var rad_container = Control.new()
	rad_container.custom_minimum_size = Vector2(200, BAR_HEIGHT + 8)
	box.add_child(rad_container)
	
	rad_gradient = TextureRect.new()
	rad_gradient.size = Vector2(200, BAR_HEIGHT)
	rad_gradient.position = Vector2(0, 2)
	rad_gradient.z_index = 5
	generate_rad_gradient()
	rad_container.add_child(rad_gradient)
	
	rad_fill = ColorRect.new()
	rad_fill.color = Color(0.0, 0.85, 0.0, 0.9)
	rad_fill.size = Vector2(0, BAR_HEIGHT)
	rad_fill.position = Vector2(0, 2)
	rad_fill.z_index = 10
	rad_container.add_child(rad_fill)
	
	rad_protection_marker = ColorRect.new()
	rad_protection_marker.color = Color(1.0, 1.0, 1.0, 0.85)
	rad_protection_marker.size = Vector2(2, BAR_HEIGHT + 6)
	rad_protection_marker.position = Vector2(100, -1)
	rad_protection_marker.z_index = 15
	rad_container.add_child(rad_protection_marker)
	
	rad_value_label = Label.new()
	rad_value_label.add_theme_font_override("font", main_font)
	rad_value_label.add_theme_font_size_override("font_size", 14)
	rad_value_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	rad_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rad_value_label.custom_minimum_size = Vector2(68, BAR_HEIGHT)
	box.add_child(rad_value_label)
	
	return box







func create_temp_row() -> HBoxContainer:
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	
	var temp_container = Control.new()
	temp_container.custom_minimum_size = Vector2(240, 48)
	temp_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(temp_container)
	
	temp_gradient = TextureRect.new()
	temp_gradient.size = Vector2(TEMP_BAR_WIDTH, TEMP_BAR_HEIGHT)
	temp_gradient.position = Vector2(0, 6)
	temp_gradient.z_index = 5
	generate_temp_gradient()
	temp_container.add_child(temp_gradient)
	
	var left_lbl = Label.new()
	left_lbl.text = "-273"
	left_lbl.add_theme_font_override("font", main_font)
	left_lbl.add_theme_font_size_override("font_size", 12)
	left_lbl.position = Vector2(-6, 28)
	temp_container.add_child(left_lbl)
	
	var right_lbl = Label.new()
	right_lbl.text = "+273"
	right_lbl.add_theme_font_override("font", main_font)
	right_lbl.add_theme_font_size_override("font_size", 12)
	right_lbl.position = Vector2(TEMP_BAR_WIDTH - 26, 28)
	temp_container.add_child(right_lbl)
	
	safe_min_indicator = create_indicator(SAFE_COLOR)
	safe_max_indicator = create_indicator(SAFE_COLOR)
	safe_min_indicator.z_index = 15
	safe_max_indicator.z_index = 15
	temp_indicator = create_indicator(CURRENT_COLOR, true)
	int_temp_indicator = create_indicator(INTERNAL_COLOR, true)
	
	temp_indicator.z_index = 15
	int_temp_indicator.z_index = 16
	temp_container.add_child(safe_min_indicator)
	temp_container.add_child(safe_max_indicator)
	temp_container.add_child(temp_indicator)
	temp_container.add_child(int_temp_indicator)
	
	
	temp_current_label = Label.new()
	temp_current_label.add_theme_font_override("font", main_font)
	temp_current_label.add_theme_font_size_override("font_size", 12)
	temp_current_label.add_theme_color_override("font_color", CURRENT_COLOR)
	temp_container.add_child(temp_current_label)
	
	temp_internal_label = Label.new()
	temp_internal_label.add_theme_font_override("font", main_font)
	temp_internal_label.add_theme_font_size_override("font_size", 12)
	temp_internal_label.add_theme_color_override("font_color", INTERNAL_COLOR)
	temp_container.add_child(temp_internal_label)
	
	
	
	safe_min_label = create_temp_value_label()
	safe_max_label = create_temp_value_label()
	temp_container.add_child(safe_min_label)
	temp_container.add_child(safe_max_label)
	
	return box

func create_indicator(col: Color, is_current: bool = false) -> ColorRect:
	var ind = ColorRect.new()
	ind.color = col
	ind.size = Vector2(3, 16) if not is_current else Vector2(5, 18)
	ind.position = Vector2(0, 3)
	return ind

func create_temp_value_label() -> Label:
	var lbl = Label.new()
	lbl.add_theme_font_override("font", main_font)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", SAFE_COLOR)
	return lbl

# ====================== ГРАДИЕНТЫ ======================
func generate_rad_gradient():
	var img = Image.create(200, BAR_HEIGHT, false, Image.FORMAT_RGBA8)
	for x in 200:
		var t = float(x) / 199.0
		var c = Color(1.0, 1.0, 1.0).lerp(Color(0.0, 1.0, 0.0), t)
		for y in BAR_HEIGHT:
			img.set_pixel(x, y, c)
	rad_gradient.texture = ImageTexture.create_from_image(img)

func generate_temp_gradient():
	var img = Image.create(TEMP_BAR_WIDTH, TEMP_BAR_HEIGHT, false, Image.FORMAT_RGBA8)
	for x in int(TEMP_BAR_WIDTH):
		var t = float(x) / (TEMP_BAR_WIDTH - 1)
		var temp_val = TEMP_SCALE_MIN + (TEMP_SCALE_MAX - TEMP_SCALE_MIN) * t
		var c = get_orbit_color(temp_val)
		for y in int(TEMP_BAR_HEIGHT):
			img.set_pixel(x, y, c)
	temp_gradient.texture = ImageTexture.create_from_image(img)

func get_orbit_color(temp: float) -> Color:   # точная копия из map_ui
	if temp <= -235: return Color(0.2, 0.2, 0.2, 0.9)
	elif temp < -185: return Color(0.2, 0.2, 0.2, 0.9).lerp(Color(0.4, 0.4, 0.4, 0.6), (temp + 235) / 50.0)
	elif temp < -135: return Color(0.4, 0.4, 0.4, 0.6).lerp(Color(0.5, 0.0, 0.5, 0.6), (temp + 185) / 50.0)
	elif temp < -85:  return Color(0.5, 0.0, 0.5, 0.6).lerp(Color(0.0, 0.0, 1.0, 0.6), (temp + 135) / 50.0)
	elif temp < -35:  return Color(0.0, 0.0, 1.0, 0.6).lerp(Color(0.0, 1.0, 1.0, 0.6), (temp + 85) / 50.0)
	elif temp < 15:   return Color(0.0, 1.0, 1.0, 0.6).lerp(Color(0.0, 1.0, 0.0, 0.6), (temp + 35) / 50.0)
	elif temp <= 65:  return Color(0.0, 1.0, 0.0, 0.6).lerp(Color(1.0, 1.0, 0.0, 0.6), (temp - 15) / 50.0)
	elif temp <= 115: return Color(1.0, 1.0, 0.0, 0.6).lerp(Color(1.0, 0.5, 0.0, 0.6), (temp - 65) / 50.0)
	elif temp <= 165: return Color(1.0, 0.5, 0.0, 0.6).lerp(Color(1.0, 0.0, 0.0, 0.6), (temp - 115) / 50.0)
	elif temp <= 215: return Color(1.0, 0.0, 0.0, 0.6).lerp(Color(1.0, 0.6, 0.6, 0.8), (temp - 165) / 50.0)
	elif temp <= 265: return Color(1.0, 0.6, 0.6, 0.8).lerp(Color(1.0, 1.0, 1.0, 0.9), (temp - 215) / 50.0)
	else: return Color(1.0, 1.0, 1.0, 0.9)






# ====================== ПОЗИЦИОНИРОВАНИЕ ======================
func position_elements():
	var screen_size = get_viewport().get_visible_rect().size
	position = Vector2(10, screen_size.y - PANEL_HEIGHT - 5)






# ====================== ИНИЦИАЛИЗАЦИЯ И ОБНОВЛЕНИЕ ======================
func initialize(set_player: Node2D):
	player = set_player
	print("SuitUI: initialize — игрок подключён")
	update_suit_ui()





func _process(_delta):
	if player and is_instance_valid(player):
		update_suit_ui()





func update_suit_ui():
	if not player: return
	
	var backpack = player.get_backpack() if player.has_method("get_backpack") else null
	
	# === ЭНЕРГИЯ И КИСЛОРОД ИЗ РЮКЗАКА ===
	var max_energy_val: float = backpack.max_energy if backpack else 0.0
	var current_energy_val: float = backpack.current_energy if backpack else 0.0
	var max_oxygen_val: float = backpack.max_oxygen if backpack else 0.0
	var current_oxygen_val: float = backpack.current_oxygen if backpack else 0.0
	
	
	# ENERGY
	energy_bar.max_value = max(1.0, max_energy_val)
	energy_bar.value = clamp(current_energy_val, 0.0, max_energy_val)
	energy_value_label.text = "%.0f / %.0f" % [current_energy_val, max_energy_val]
	
	# OXYGEN
	oxygen_bar.max_value = max(1.0, max_oxygen_val)
	oxygen_bar.value = clamp(current_oxygen_val, 0.0, max_oxygen_val)
	
	var remaining_breath: float = max(0.0, player.max_breath_hold_time - player.breath_hold_timer)
	# === ИНДИКАТОР ДЫХАНИЯ ===
	var breath_ratio: float = 0.0
	if player.max_breath_hold_time > 0:
		breath_ratio = clamp(remaining_breath / player.max_breath_hold_time, 0.0, 1.0)
	
	breath_hold_bar.value = breath_ratio
	
	var breath_color = Color(0.0, 0.65, 1.0, 0.95)
	if breath_ratio < 0.1: breath_color = Color(1.0, 0.6, 0.0, 0.95)
	if breath_ratio < 0.3: breath_color = Color(1.0, 0.1, 0.1, 0.95)
	breath_hold_bar.get_theme_stylebox("fill").bg_color = breath_color
	
	var effective_current: float = current_oxygen_val + remaining_breath
	var effective_max: float = max_oxygen_val + player.max_breath_hold_time
	oxygen_value_label.text = "%.0f / %.0f" % [effective_current, effective_max]
	
	
	
	# RADIATION (середина = уровень защиты костюма)
	var rad_limit = max(1.0, player.radioactivity_limit)
	var display_max = rad_limit * 2.0
	var rad_cur = clamp(player.current_radiation, 0.0, display_max)
	
	var fill_ratio = rad_cur / display_max
	rad_fill.size.x = fill_ratio * 200.0
	
	# Маркер защиты костюма (ровно посередине)
	rad_protection_marker.position.x = 100.0   # 200 / 2
	
	rad_value_label.text = "%.1f / %.1f" % [player.current_radiation, rad_limit]
	
	# TEMPERATURE
	var t_min = player.safe_temp_min
	var t_max = player.safe_temp_max
	var t_current = player.env_temp
	var t_internal = player.internal_temp
	
	var norm = func(t: float) -> float:
		return clamp((t - TEMP_SCALE_MIN) / (TEMP_SCALE_MAX - TEMP_SCALE_MIN), 0.0, 1.0)
	
	var pos_min = norm.call(t_min) * TEMP_BAR_WIDTH
	var pos_max = norm.call(t_max) * TEMP_BAR_WIDTH
	var pos_cur = norm.call(t_current) * TEMP_BAR_WIDTH
	var pos_int = norm.call(t_internal) * TEMP_BAR_WIDTH
	
	safe_min_indicator.position.x = pos_min - 1
	safe_max_indicator.position.x = pos_max - 1
	temp_indicator.position.x = pos_cur - 2
	int_temp_indicator.position.x = pos_int - 2
	
	temp_current_label.text = "%.0f °C" % t_current
	temp_current_label.position = Vector2(pos_cur - temp_current_label.size.x / 2 + 14, -8)
	
	temp_internal_label.text = "%.0f °C" % t_internal
	temp_internal_label.position = Vector2(pos_int - temp_internal_label.size.x / 2 - 18, -8)
	
	safe_min_label.text = "%.0f" % t_min
	safe_min_label.position = Vector2(pos_min - 16, 24) #
	safe_max_label.text = "%.0f" % t_max
	safe_max_label.position = Vector2(pos_max - 8, 24)

###____________________КОНЕЦ СКРИПТА____________________####
