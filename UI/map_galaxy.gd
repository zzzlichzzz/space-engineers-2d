extends Control
class_name MapGalaxy

signal show_tooltip(node)
signal hide_tooltip()

var galaxy_viewport: Control
var galaxy_grid: GridContainer
var loading_label: Label
var galaxy_reg_highlight: Sprite2D

var is_dragging = false
var drag_start_pos: Vector2
var map_start_pos: Vector2

var is_loading: bool = false
var cell_queue: Array[Vector2] = []
var current_cell_index: int = 0
const BATCH_SIZE: int = 100
var current_region_key = Vector2.ZERO

var manager = null
var ui_root: MapUI = null

func _init():
	galaxy_viewport = Control.new()
	galaxy_viewport.custom_minimum_size = Vector2(625, 625)
	galaxy_viewport.size = Vector2(625, 625)
	galaxy_viewport.position = Vector2(32, 37.5)
	galaxy_viewport.mouse_filter = MOUSE_FILTER_STOP
	galaxy_viewport.clip_contents = true
	add_child(galaxy_viewport)
	
	galaxy_grid = GridContainer.new()
	galaxy_viewport.add_child(galaxy_grid)
	
	loading_label = Label.new()
	loading_label.text = "Загрузка карты галактики..."
	loading_label.add_theme_font_size_override("font_size", 24)
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	loading_label.visible = false
	galaxy_viewport.add_child(loading_label)

func initialize(_manager, _ui_root):
	manager = _manager
	ui_root = _ui_root

func update_map(region_key: Vector2):
	current_region_key = region_key
	if is_loading: return
	
	var old_pos = galaxy_grid.position
	for child in galaxy_grid.get_children():
		child.queue_free()
		
	galaxy_reg_highlight = Sprite2D.new()
	galaxy_reg_highlight.texture = load("res://UI/ui_textures/map_current_region.png")
	galaxy_reg_highlight.z_index = 1150
	galaxy_reg_highlight.visible = false
	galaxy_grid.add_child(galaxy_reg_highlight)
	
	galaxy_grid.columns = 65
	galaxy_grid.add_theme_constant_override("h_separation", 1)
	galaxy_grid.add_theme_constant_override("v_separation", 1)
	
	var total_size = 65 * 16 + 64 * 1
	galaxy_grid.custom_minimum_size = Vector2(total_size, total_size)
	galaxy_grid.size = galaxy_grid.custom_minimum_size
	
	galaxy_grid.position = (galaxy_viewport.size - galaxy_grid.size) / 2 if old_pos == Vector2.ZERO else old_pos
	
	cell_queue.clear()
	for y in range(-32, 33):
		for x in range(-32, 33):
			cell_queue.append(Vector2(x, y) + current_region_key)
			
	current_cell_index = 0
	is_loading = true
	loading_label.visible = true
	galaxy_grid.visible = false

func _process(_delta):
	if is_loading:
		var added = 0
		while added < BATCH_SIZE and current_cell_index < cell_queue.size():
			galaxy_grid.add_child(_create_cell(cell_queue[current_cell_index]))
			current_cell_index += 1
			added += 1
			
		if current_cell_index >= cell_queue.size():
			is_loading = false
			loading_label.visible = false
			galaxy_grid.visible = true
			_position_highlight()

func _create_cell(key: Vector2) -> Control:
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(16, 16)
	
	var bg = ColorRect.new()
	bg.color = Global.bg_dark_color if manager and manager.regions_data.has(key) else Color(0.3, 0.3, 0.3)
	bg.size = Vector2(16, 16)
	cell.add_child(bg)
	
	if manager and manager.regions_data.has(key) and manager.regions_data[key]["star"] != null:
		var data = manager.regions_data[key]
		var star = Sprite2D.new()
		star.texture = load("res://Textures/bg_star.png")
		star.modulate = ui_root.get_star_color(data["star"]["size"])
		var sc = (16.0 * 1.2) / star.texture.get_width()
		star.scale = Vector2(sc, sc)
		star.position = Vector2(8, 8)
		cell.add_child(star)
		
		if data.has("binary_star") and data["binary_star"] != null:
			var bin = Sprite2D.new()
			bin.texture = load("res://Textures/bg_star.png")
			bin.modulate = ui_root.get_star_color(data["binary_star"]["size"])
			var bsc = (16.0 * 0.7) / bin.texture.get_width()
			bin.scale = Vector2(bsc, bsc)
			bin.position = Vector2(12, 12)
			cell.add_child(bin)
			
	return cell

func _position_highlight():
	if galaxy_reg_highlight:
		galaxy_reg_highlight.position = Vector2(32, 32) * 17 + Vector2(8, 8)
		var sc = (16 * 1.45) / galaxy_reg_highlight.texture.get_width()
		galaxy_reg_highlight.scale = Vector2(sc, sc)
		galaxy_reg_highlight.visible = true

func _input(event):
	if not visible: return
	var rect = galaxy_viewport.get_global_rect()
	
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and rect.has_point(get_global_mouse_position()):
			is_dragging = true
			drag_start_pos = event.global_position
			map_start_pos = galaxy_grid.position
		elif not event.pressed:
			is_dragging = false
			
	elif event is InputEventMouseMotion and is_dragging:
		var new_pos = map_start_pos + (event.global_position - drag_start_pos)
		var min_p = Vector2(min(0, galaxy_viewport.size.x - galaxy_grid.size.x), min(0, galaxy_viewport.size.y - galaxy_grid.size.y))
		galaxy_grid.position = new_pos.clamp(min_p, Vector2.ZERO)
