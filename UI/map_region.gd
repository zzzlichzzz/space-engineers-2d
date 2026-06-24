extends Control
class_name MapRegion

signal show_tooltip(node)
signal hide_tooltip()

var region_viewport: Control
var map_image: Control
var player_marker: Sprite2D
var ast_sprite: Sprite2D

var viewport_size = Vector2(625, 625)
var image_size = Vector2(5000, 5000)

var is_dragging = false
var drag_start_pos: Vector2
var map_start_pos: Vector2
var zoom_level: float = 1.0

var current_region_key = Vector2.ZERO
var manager = null
var player: Node2D = null
var ui_root: MapUI = null

# Орбитальные массивы
var orbit_planet_containers: Array = []
var orbit_moon_containers: Array = []
var orbit_moon_rings: Array = []
var orbit_binary_container: Control = null
var scalable_lines: Array = []

var asteroid_queue: Array = []
var ast_img: Image = null

func _init():
	region_viewport = Control.new()
	region_viewport.custom_minimum_size = viewport_size
	region_viewport.size = viewport_size
	region_viewport.position = Vector2(32, 37.5)
	region_viewport.mouse_filter = MOUSE_FILTER_STOP
	region_viewport.clip_contents = true
	add_child(region_viewport)
	
	map_image = Control.new()
	map_image.custom_minimum_size = image_size
	map_image.size = image_size
	region_viewport.add_child(map_image)
	
	player_marker = Sprite2D.new()
	player_marker.texture = preload("res://Textures/player_marker.png")
	player_marker.scale = Vector2(0.5, 0.5)
	player_marker.z_index = 3
	player_marker.visible = false

func initialize(_manager, _player, _ui_root):
	manager = _manager
	player = _player
	ui_root = _ui_root

func update_map(region_key: Vector2):
	current_region_key = region_key
	zoom_level = 1.0
	map_image.scale = Vector2.ONE
	
	if player_marker.get_parent(): map_image.remove_child(player_marker)
	for child in map_image.get_children(): child.queue_free()
	
	orbit_planet_containers.clear()
	orbit_moon_containers.clear()
	orbit_moon_rings.clear()
	scalable_lines.clear()
	orbit_binary_container = null
	
	var bg = ColorRect.new()
	bg.color = Global.bg_dark_color
	bg.size = image_size
	bg.z_index = -10
	map_image.add_child(bg)
	
	var data = manager.get_region_data(current_region_key)
	if data and data["star"]:
		_build_star_visuals(data["star"], image_size / 2, "star")
		
		if data.has("binary_star") and data["binary_star"]:
			var offset = Vector2(cos(data["binary_star"]["initial_angle"]), sin(data["binary_star"]["initial_angle"])) * (data["binary_star"]["orbital_radius"] / 2500.0)
			orbit_binary_container = _build_star_visuals(data["binary_star"], image_size / 2 + offset, "star")
			_draw_orbit(image_size / 2, data["binary_star"]["orbital_radius"], Color(0.8, 0.8, 0.8, 0.4))
			
		for p_data in data["planets"]:
			_build_planet(p_data)
			
		_setup_asteroids(data)
	
	map_image.add_child(player_marker)
	player_marker.visible = true
	_center_on_player()

# ================= ОПТИМИЗИРОВАННАЯ ОТРИСОВКА =================
func _build_star_visuals(data: Dictionary, pos: Vector2, t_type: String) -> Control:
	var cont = Control.new()
	var map_size = data["size"] / 2500.0
	cont.custom_minimum_size = Vector2(map_size * 2, map_size * 2)
	cont.position = pos - cont.custom_minimum_size / 2
	cont.mouse_filter = Control.MOUSE_FILTER_STOP
	cont.set_meta("info_type", t_type)
	cont.set_meta("data", data)
	
	cont.mouse_entered.connect(func(): emit_signal("show_tooltip", cont))
	cont.mouse_exited.connect(func(): emit_signal("hide_tooltip"))
	
	var node = Node2D.new()
	node.position = cont.custom_minimum_size / 2
	
	var sprite = Sprite2D.new()
	sprite.texture = preload("res://Textures/Space_bodies/star_mainbody.png")
	var c = ui_root.get_star_color(data["size"])
	sprite.modulate = c
	sprite.scale = Vector2(map_size / sprite.texture.get_width(), map_size / sprite.texture.get_height())
	
	var light = PointLight2D.new()
	light.texture = preload("res://Textures/Space_bodies/star_glow.png")
	light.energy = 2 + (data["size"] / 1_000_000.0) * 0.5
	light.color = ui_root.adjust_temp_color(c, data["size"], 0.25, false)
	light.scale = Vector2(1.5, 1.5)
	light.z_index = -2
	
	var corona = Sprite2D.new()
	corona.texture = preload("res://Textures/Space_bodies/star_glow_corona.png")
	corona.scale = Vector2(2.5, 2.5)
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://resources/star_shader.gdshader")
	mat.set_shader_parameter("color_core", ui_root.adjust_temp_color(c, data["size"], 0.4, true))
	mat.set_shader_parameter("color_mid", c)
	mat.set_shader_parameter("color_tip", ui_root.adjust_temp_color(c, data["size"], 0.5, false))
	mat.set_shader_parameter("inner_radius", 0.20)
	corona.material = mat
	corona.z_index = -1
	
	var core = Sprite2D.new()
	core.texture = preload("res://Textures/Space_bodies/star_glow.png")
	core.scale = Vector2(0.6, 0.6)
	core.modulate = ui_root.adjust_temp_color(c, data["size"], 0.5, true)
	core.material = CanvasItemMaterial.new()
	core.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	core.z_index = 1
	
	sprite.add_child(light)
	sprite.add_child(corona)
	sprite.add_child(core)
	node.add_child(sprite)
	cont.add_child(node)
	map_image.add_child(cont)
	return cont

func _build_planet(p_data: Dictionary):
	var offset = Vector2(cos(p_data["initial_angle"]), sin(p_data["initial_angle"])) * (p_data["orbital_radius"] / 2500.0)
	var pos = image_size / 2 + offset
	var diam = p_data["size"] / 2500.0
	
	var c_color = ui_root.get_orbit_color(p_data["avg_temperature"])
	_draw_orbit(image_size / 2, p_data["orbital_radius"], c_color)
	
	var cont = Control.new()
	cont.custom_minimum_size = Vector2(max(diam * 2, 16), max(diam * 2, 16))
	cont.position = pos - cont.custom_minimum_size / 2
	cont.mouse_filter = Control.MOUSE_FILTER_STOP
	cont.set_meta("info_type", "planet")
	cont.set_meta("data", p_data)
	cont.mouse_entered.connect(func(): emit_signal("show_tooltip", cont))
	cont.mouse_exited.connect(func(): emit_signal("hide_tooltip"))
	
	var spr = Sprite2D.new()
	spr.texture = preload("res://Textures/Space_bodies/placeholder.png") if p_data["type"] == "rocky" else preload("res://Textures/Space_bodies/gas_placeholder.png")
	spr.modulate = Color.WHITE if p_data["type"] == "rocky" else Color.from_hsv(p_data.get("hue", randf()), 0.8, 1)
	var sc = diam / spr.texture.get_width()
	spr.scale = Vector2(sc, sc)
	spr.position = cont.custom_minimum_size / 2
	spr.z_index = 1
	cont.add_child(spr)
	
	var circle = _create_circle(cont.custom_minimum_size / 2, cont.custom_minimum_size.x / 2, c_color)
	cont.add_child(circle)
	map_image.add_child(cont)
	orbit_planet_containers.append(cont)
	
	if p_data.has("moons"):
		for m_data in p_data["moons"]: _build_moon(m_data, pos, cont.custom_minimum_size / 2)

func _build_moon(m_data, parent_pos, center_offset):
	var diam = m_data["size"] / 2500.0
	var offset = Vector2(cos(m_data["initial_angle"]), sin(m_data["initial_angle"])) * (m_data["orbital_radius"] / 2500.0)
	
	var orbit = _draw_orbit(parent_pos, m_data["orbital_radius"], Color(0.5, 0.5, 0.5, 0.4), 0.5)
	orbit_moon_rings.append(orbit)
	
	var cont = Control.new()
	cont.custom_minimum_size = Vector2(max(diam * 2, 8), max(diam * 2, 8))
	cont.position = parent_pos + offset - cont.custom_minimum_size / 2
	cont.mouse_filter = Control.MOUSE_FILTER_STOP
	cont.set_meta("info_type", "moon")
	cont.set_meta("data", m_data)
	cont.mouse_entered.connect(func(): emit_signal("show_tooltip", cont))
	cont.mouse_exited.connect(func(): emit_signal("hide_tooltip"))
	
	var spr = Sprite2D.new()
	spr.texture = preload("res://Textures/Space_bodies/placeholder.png")
	var sc = diam / spr.texture.get_width()
	spr.scale = Vector2(sc, sc)
	spr.position = cont.custom_minimum_size / 2
	cont.add_child(spr)
	
	cont.add_child(_create_circle(cont.custom_minimum_size/2, cont.custom_minimum_size.x/2, Color(0.6, 0.9, 1.0, 0.4), 0.5))
	map_image.add_child(cont)
	orbit_moon_containers.append(cont)

func _draw_orbit(pos: Vector2, radius_real: float, color: Color, width: float = 1.0) -> Line2D:
	var l = _create_circle(pos, radius_real / 2500.0, color, width)
	l.z_index = -3
	map_image.add_child(l)
	return l

func _create_circle(pos: Vector2, radius: float, color: Color, width: float = 1.0) -> Line2D:
	var l = Line2D.new()
	l.default_color = color
	l.width = width
	l.position = pos
	l.set_meta("base_width", width)
	var pts = PackedVector2Array()
	for i in 65: pts.append(Vector2(cos(i * 2 * PI / 64), sin(i * 2 * PI / 64)) * radius)
	l.points = pts
	scalable_lines.append(l)
	return l

# ================= АСТЕРОИДЫ И ПРОЦЕСС =================
func _setup_asteroids(data):
	ast_sprite = Sprite2D.new()
	ast_sprite.position = Vector2(2500, 2500)
	ast_sprite.z_index = -5
	ast_sprite.scale = Vector2(4, 4)
	ast_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ast_img = Image.create(1250, 1250, false, Image.FORMAT_RGBA8)
	ast_sprite.texture = ImageTexture.create_from_image(ast_img)
	map_image.add_child(ast_sprite)
	
	asteroid_queue.clear()
	if data.has("chunk_asteroids"): asteroid_queue = data["chunk_asteroids"].keys().duplicate()

func _process(_delta):
	if not visible: return
	
	# 1. Позиция игрока
	if player and player_marker.visible:
		player_marker.position = image_size / 2.0 + (player.global_position / 2500.0)
		player_marker.rotation = player.rotation
		player_marker.scale = Vector2(0.5, 0.5) / zoom_level
		
	var data = manager.get_region_data(current_region_key)
	if data and data.has("generation_time"):
		var t = Time.get_unix_time_from_system() - data["generation_time"]
		
		# 2. Обновление Бинарной Звезды
		if orbit_binary_container:
			var bin = orbit_binary_container.get_meta("data")
			if bin["orbital_period"] > 0:
				var angle = bin["initial_angle"] + (fmod(t, bin["orbital_period"]) / bin["orbital_period"]) * 2 * PI
				var offset = Vector2(cos(angle), sin(angle)) * (bin["orbital_radius"] / 2500.0)
				orbit_binary_container.position = image_size / 2.0 + offset - orbit_binary_container.custom_minimum_size / 2.0
				
		# 3. Обновление Планет и их Лун
		var moon_global_idx = 0  # Сквозной индекс для массивов лун
		
		for i in range(orbit_planet_containers.size()):
			var p = data["planets"][i]
			var cont = orbit_planet_containers[i]
			
			# Двигаем планету
			if p["orbital_period"] > 0:
				var p_angle = p["initial_angle"] + (fmod(t, p["orbital_period"]) / p["orbital_period"]) * 2 * PI
				var p_offset = Vector2(cos(p_angle), sin(p_angle)) * (p["orbital_radius"] / 2500.0)
				cont.position = image_size / 2.0 + p_offset - cont.custom_minimum_size / 2.0
				
			# Вычисляем точный центр контейнера планеты для лун
			var planet_center = cont.position + cont.custom_minimum_size / 2.0
			
			# Двигаем луны этой планеты
			if p.has("moons"):
				for m_data in p["moons"]:
					if moon_global_idx < orbit_moon_containers.size():
						var m_cont = orbit_moon_containers[moon_global_idx]
						if m_data["orbital_period"] > 0:
							var m_angle = m_data["initial_angle"] + (fmod(t, m_data["orbital_period"]) / m_data["orbital_period"]) * 2 * PI
							var m_offset = Vector2(cos(m_angle), sin(m_angle)) * (m_data["orbital_radius"] / 2500.0)
							m_cont.position = planet_center + m_offset - m_cont.custom_minimum_size / 2.0
							
					# Двигаем кольцо орбиты луны (оно должно следовать за планетой)
					if moon_global_idx < orbit_moon_rings.size():
						orbit_moon_rings[moon_global_idx].position = planet_center
						
					moon_global_idx += 1
					
	# 4. Асинхронная отрисовка астероидов
	if asteroid_queue.size() > 0 and ast_img:
		for i in 1250:
			if asteroid_queue.is_empty(): break
			var k = asteroid_queue.pop_front()
			ast_img.set_pixel(int(k.x), int(k.y), Color(1.0, 0.8, 0.0, 0.3))
		ast_sprite.texture.update(ast_img)

# ================= УПРАВЛЕНИЕ И ЗУМ =================
func _input(event):
	if not visible: return
	var rect = region_viewport.get_global_rect()
	var mouse_pos = get_global_mouse_position()
	
	if event is InputEventMouseButton:
		if rect.has_point(mouse_pos):
			if event.button_index == MOUSE_BUTTON_LEFT:
				is_dragging = event.pressed
				if is_dragging:
					drag_start_pos = event.global_position
					map_start_pos = map_image.position
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed: _handle_zoom(1.1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed: _handle_zoom(1.0 / 1.1)
			
	elif event is InputEventMouseMotion and is_dragging:
		var new_pos = map_start_pos + (event.global_position - drag_start_pos)
		var eff = image_size * zoom_level
		var min_p = Vector2(min(0, viewport_size.x - eff.x), min(0, viewport_size.y - eff.y))
		map_image.position = new_pos.clamp(min_p, Vector2.ZERO)

func _handle_zoom(factor: float):
	var z_center = region_viewport.get_local_mouse_position()
	var old_sc = map_image.scale.x
	zoom_level = clamp(zoom_level * factor, 0.125, 2.0)
	
	for s in [0.125, 0.25, 0.5, 1.0, 2.0]:
		if abs(zoom_level - s) < 0.01: zoom_level = s
		
	var loc_pos = (z_center - map_image.position) / old_sc
	map_image.scale = Vector2(zoom_level, zoom_level)
	map_image.position = z_center - loc_pos * zoom_level
	
	var eff = image_size * zoom_level
	map_image.position = map_image.position.clamp(Vector2(min(0, viewport_size.x - eff.x), min(0, viewport_size.y - eff.y)), Vector2.ZERO)
	
	for l in scalable_lines: if is_instance_valid(l): l.width = l.get_meta("base_width", 1.0) / zoom_level

func _center_on_player():
	if not player: return
	var p_pos = image_size / 2.0 + (player.global_position / 2500.0)
	var t_pos = viewport_size / 2.0 - p_pos * zoom_level
	var eff = image_size * zoom_level
	map_image.position = t_pos.clamp(Vector2(min(0, viewport_size.x - eff.x), min(0, viewport_size.y - eff.y)), Vector2.ZERO)
