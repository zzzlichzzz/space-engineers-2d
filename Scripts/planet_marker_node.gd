### скрипт planet_marker_node.gd ###

extends Node2D

@onready var root = Global.root

var planet_type: String = "rocky"
var hue: float = 0.0
var gas_shader_time: float = 0.0

var size: float = 0.0  # Диаметр
var orbital_radius: float = 100000.0  # Расстояние от звезды, генерируется
var orbital_period: float = 51840.0  # В секундах (14.4 часов = 14.4*3600)
var orbital_angle: float = 0.0  # Текущий угол
var initial_angle: float = 0.0  # Текущий угол
var axial_rotation_speed: float = 0.0   # NEW

var star_node: Node2D = null # переменная для ссылки на звезду (передаётся при спавне)

var orbital_parent: Node2D = null

@onready var sprite: Sprite2D = $Sprite2D  # Child для текстуры планеты
@onready var area: Area2D = $Area2D  # Child для триггера
@onready var player = Global.get_player()


var current_suppression : float = 0.0
const SUPPRESSION_SMOOTHING : float = 6.0     # чем выше — тем быстрее реакция



#ШЕЙДЕР ГАЗОВЫХ ПОЛОС НЕ РАБОТАЕТ, ТЕКСТУРЫ НЕ ИСПОЛЬЗУЮТСЯ. ПЛАНЕТА ОТОБРАЖАЕТСЯ ЧЕРЕЗ СТАРУЮ ТЕКСТУРУ СО СТАТИЧНЫМИ ПОЛОСАМИ
var gas_line_textures: Array[Texture2D] = [
	preload("res://Textures/Space_bodies/gas_line_1.png"),
	preload("res://Textures/Space_bodies/gas_line_2.png"),
	preload("res://Textures/Space_bodies/gas_line_3.png"),
	preload("res://Textures/Space_bodies/gas_line_4.png"),
	preload("res://Textures/Space_bodies/gas_line_5.png"),
	preload("res://Textures/Space_bodies/gas_line_6.png"),
	preload("res://Textures/Space_bodies/gas_line_7.png"),
	preload("res://Textures/Space_bodies/gas_line_8.png"),
]


var bodies_in_grav: Array = []


var shadow_sprite: Sprite2D

var base_scale: Vector2













func _ready():
	
	if size <= 0:
		print("Planet size is not set! Using fallback value.")
		size = 18000.0   # разумный дефолт на случай ошибки
	
	sprite.texture = preload("res://Textures/Space_bodies/placeholder.png")
	
	# Устанавливаем размер из Global по типу

	base_scale = Vector2(size / sprite.texture.get_width(), size / sprite.texture.get_height())
	sprite.scale = base_scale
	self.scale = Vector2(1, 1)
	
	
	# Текстура по типу (заглушка)
	match planet_type:
		
		"rocky":
			sprite.texture = preload("res://Textures/Space_bodies/placeholder.png")
		
		"gas":
			sprite.texture = preload("res://Textures/Space_bodies/gas_placeholder.png") # это белый круг
	
	
	
	
	if planet_type == "gas":
		var gas_material = ShaderMaterial.new()
		gas_material.shader = preload("res://resources/gas_lines.gdshader")  # NEW: предполагаем, что шейдер создан
		
		# Установка uniform текстур полос
		for i in range(8):
			gas_material.set_shader_parameter("band_textures[" + str(i) + "]", gas_line_textures[i])
		
		# Установка скоростей (дифференциальные)
		for i in range(8):
			var speed_mult = 0.72 + 0.56 * (float(i) / 7.0)
			gas_material.set_shader_parameter("speeds[" + str(i) + "]", axial_rotation_speed * speed_mult)
		
		# Установка hue для цвета полос
		gas_material.set_shader_parameter("hue", hue)
		
		sprite.material = gas_material
	
	
	
	# Триггер: круглый коллайдер радиусом size/2 + буфер для входа
	#var landing_area = area.get_node("CollisionShape2D")
	#landing_collision.shape = CircleShape2D.new()
	#landing_collision.shape.radius = size / 2 + 100  # Буфер для接近
	#area.connect("body_entered", Callable(self, "_on_body_entered"))
	
	var gravity_well = Area2D.new()
	var gravity_well_collision = CollisionShape2D.new()
	gravity_well_collision.shape = CircleShape2D.new()
	gravity_well_collision.shape.radius = size / 2
	gravity_well.connect("body_entered", Callable(self, "_on_body_entered_grav")) #подключение сигнала входа для гравитации
	gravity_well.connect("body_exited", Callable(self, "_on_body_exited_grav"))
	
	gravity_well.add_child(gravity_well_collision)
	add_child(gravity_well)
	
	
	# Начальный угол рандомный
	orbital_angle = initial_angle
	if star_node:
		global_position = star_node.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius
	
	
	if orbital_parent:
		global_position = orbital_parent.global_position + Vector2(cos(initial_angle), sin(initial_angle)) * orbital_radius
	
	
	
	add_to_group("celestial_bodies")
	
	
	shadow_sprite = Sprite2D.new()
	shadow_sprite.texture = preload("res://Textures/Space_bodies/planet_shadow.png")  # Используем ту же текстуру или круглую маску
	shadow_sprite.scale = base_scale
	add_child(shadow_sprite)
	
	
	var shader_mat = ShaderMaterial.new()
	shader_mat.shader = preload("res://resources/planet_phase.gdshader")
	shadow_sprite.material = shader_mat
	
	randomize()
	
	# Создаём зону перехода на поверхность планеты (отдельная от гравитационного колодца)
	# Эта зона реагирует на вход игрока/тел и инициирует переподчинение к сцене поверхности
	#
	#var transition_area = Area2D.new()
	#transition_area.name = "PlanetTransitionArea"
	#transition_area.collision_layer = 0
	#transition_area.collision_mask = 1
	#transition_area.monitoring = true
	#transition_area.monitorable = false
	#var transition_collision = CollisionShape2D.new()
	#var transition_shape = CircleShape2D.new()
	#transition_shape.radius = size / 8.0  # Зона посадки
	#transition_collision.shape = transition_shape
	#transition_area.add_child(transition_collision)
	#transition_area.connect("body_entered", Callable(self, "_on_transition_body_entered"))
	#add_child(transition_area)
	
	# Здесь можно хранить ссылку на pre-instantiated сцену поверхности планеты (для п.1)
	# planet_surface_scene = preload(...).instantiate()  # не добавляем в дерево до перехода
	# planet_surface_scene.set_meta("planet_data", { "type": planet_type, "size": size, "hue": hue, ... })









func _physics_process(delta):
	if Global.is_player_transitioning:
		print(root.log_string, "planet_marker_node: _physics_process: is_player_transitioning = ", Global.is_player_transitioning)
		return
		
	if not player or not is_instance_valid(player):
		player = Global.get_player()
		if not player:
			print(root.log_string, "planet_marker_node: _physics_process: ERROR! Player could not befound ")
			return
	
	if player and is_instance_valid(player) and not player.on_planet:
		var dist = global_position.distance_to(player.global_position)
		var landing_radius = size / 6.0   # радиус зоны посадки
		#if dist < 100_000:
			#print(root.log_string, "dist to player = ", dist)
		if dist < landing_radius:
			_try_initiate_transition()
	
	# Орбита: обновляем позицию вокруг звезды
	if star_node:
		orbital_angle += (2 * PI / orbital_period) * delta  # Угловая скорость
		global_position = star_node.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius
		
		sprite.look_at(star_node.global_position)
	
	if orbital_parent:
		orbital_angle += (2 * PI / orbital_period) * delta  # Угловая скорость
		global_position = orbital_parent.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius
		sprite.look_at(orbital_parent.global_position)
	
	if star_node:
		sprite.look_at(star_node.global_position)
	
	if planet_type == "gas":
		gas_shader_time += delta  # NEW: аккумулируем время
		sprite.material.set_shader_parameter("time", gas_shader_time)
		
	
	
	
	if player:
		var viewport = get_viewport()
		var camera = viewport.get_camera_2d()
		var camera_center = camera.global_position if camera else player.global_position
		
		var distance = global_position.distance_to(camera_center)
		var viewport_size = viewport.get_visible_rect().size
		var zoom_factor = Vector2(1, 1)
		if camera:
			zoom_factor = camera.zoom
		var effective_size = viewport_size / zoom_factor
		var half_size = effective_size / 2
		
		# видимость с пределом в 2 AU (дальше не отображается)
		var max_dist = 2 * Global.AU
		sprite.visible = true
		
		if distance > 0:
			var direction = (global_position - camera_center).normalized()
			## Используем p-norm для smoother границы экрана, чтобы избежать резких скачков в углах
			## p=4 дает rounded rectangle
			
			#var p: float = 4.0
			#var abs_dir_x = abs(direction.x)
			#var abs_dir_y = abs(direction.y)
			#var term_x = 0.0
			#var term_y = 0.0
			#if abs_dir_x > 0.0001:
				#term_x = pow(abs_dir_x / half_size.x, p)
			#if abs_dir_y > 0.0001:
				#term_y = pow(abs_dir_y / half_size.y, p)
			#var screen_dist = INF
			#if term_x + term_y > 0:
				#screen_dist = 1.05 / pow(term_x + term_y, 1.0 / p)
			#else:
				#screen_dist = min( 0.9* half_size.x, 0.9* half_size.y)
			
			var screen_radius = (half_size.x + half_size.y) / 2.0
			var screen_dist = screen_radius * 1.05
			
			
			# Подгоняем k чтобы соответствовать примеру (dist_norm=0.8 на distance=1 AU)
			var au = Global.AU
			var k = 3.0 / au  # Вычислено для dist_norm=0.8 на d=1 AU, max=5 AU
			
			var g = 1 - 1.0 / (1 + k * distance)
			var g_max = 1 - 1.0 / (1 + k * max_dist)
			var dist_norm = g / g_max if g_max > 0 else 0
			
			
			
			#var dist_norm = clamp(distance / max_dist, 0, 1)
			var scale_factor: float
			if distance < size/4: # фиксированный масштаб 50% для расстояний меньше 10000
				scale_factor = 0.5
			else: # масштабирование начинается с 50% и уменьшается дальше без скачка
				scale_factor = 0.5 / (1 + 0.007 * (distance - size/4))
			var apparent_distance = dist_norm * screen_dist
			var apparent_pos = camera_center + direction * apparent_distance
			
			
			
			var raw_suppression = 0.0
			
			for body in get_tree().get_nodes_in_group("celestial_bodies"):
				if body == self: continue
			
				var dist = global_position.distance_to(body.global_position)
				if dist > 180_000: continue                     # дальние тела почти не влияют
				# сила влияния падает ~ 1 / dist^1.6–2.0
				var falloff = 1.0 / (1.0 + pow(dist / 35000.0, 1.7))
				raw_suppression += falloff

			# Ограничиваем общее влияние
			raw_suppression = clamp(raw_suppression, 0.0, 2.2)

			# Плавное изменение (избегаем дёрганий)
			current_suppression = move_toward(
				current_suppression,
				raw_suppression,
				delta * SUPPRESSION_SMOOTHING
				)

			# Применяем
			var final_scale_multiplier = lerp(1.0, 0.28, current_suppression)
			scale_factor *= final_scale_multiplier
			
			
			
			
			
			sprite.position = apparent_pos - global_position
			sprite.scale = base_scale * scale_factor / zoom_factor.x
			
			shadow_sprite.rotation = sprite.rotation
			shadow_sprite.position = sprite.position
			shadow_sprite.scale = sprite.scale
			
			
			
			
			var sun_dir = (star_node.global_position - global_position).normalized()
			var obs_dir = (camera_center - global_position).normalized()
			var dot = sun_dir.dot(obs_dir)
			var cross = sun_dir.y * obs_dir.x - sun_dir.x * obs_dir.y
			var signed_angle = atan2(cross, dot)
			shadow_sprite.material.set_shader_parameter("signed_angle", abs(signed_angle) )
			
	else:
		#print("PlanetMarker: _process: Player is null.")
		player = Global.get_player()
	
	
	
	#эффект гравитации для RigidBody2D в зоне
	for body in bodies_in_grav:
		var dir_to_center = (global_position - body.global_position).normalized()
		var dist = global_position.distance_to(body.global_position)
		var max_r = size
		if dist <= max_r and dist > 0:
			var accel_mag = 160.0 * (1 - dist / max_r)
			body.apply_central_force(dir_to_center * accel_mag * body.mass)









func _on_body_entered_grav(body): # для входа в гравитационную зону
	if body is RigidBody2D:
		bodies_in_grav.append(body)






func _on_body_exited_grav(body): # для выхода из гравитационной зоны
	if body is RigidBody2D:
		bodies_in_grav.erase(body)



func _try_initiate_transition():
	if not Global.game_world_scene or not Global.game_world_scene.has_method("initiate_planet_transition"):
		push_warning("planet_marker_node: Global.game_world_scene не готов или нет initiate_planet_transition")
		return
		
	var planet_data = {
		"type": planet_type,
		"size": size,
		"hue": hue,
		"class": "earthlike" if planet_type == "rocky" else "giant"
		}
		
	Global.game_world_scene.initiate_planet_transition(self, planet_data, player, true)


#func _on_transition_body_entered(body):
	#
	#print(root.log_string, ">>> [TRANSITION AREA] body_entered сработал! body = ", body, "body type: ", body.get_class(), " | groups: ", body.get_groups())
	#
	#if body.is_in_group("grapple_hook") and not body == player:
		#return
	## Реакция на вход в зону перехода (п.2)
	## Переподчиняем тело к сцене поверхности планеты (если она уже сгенерирована и прикреплена)
	#if not body or not is_instance_valid(body):
		#print(root.log_string, ">>> [TRANSITION AREA] Тело невалидно, выходим")
		#return
	#
	## Получаем ссылку на game_world_scene для управления суб-сценами
	#var game_world = get_tree().get_first_node_in_group("game_world")  # или Global.game_world_scene
	#print(root.log_string, ">>> [TRANSITION AREA] game_world = ", game_world)
	#if not game_world or not game_world.has_method("initiate_planet_transition"):
		#print(root.log_string if "root" in self else "", "WARNING: game_world_scene не имеет initiate_planet_transition")
		#return
	#
	#print(root.log_string, ">>> [TRANSITION AREA] Всё ок, вызываем initiate_planet_transition")
	#
	## Передаём данные планеты для генерации поверхности (п.1)
	#var planet_data = {
		#"type": planet_type,
		#"size": size,
		#"hue": hue,
		#"orbital_radius": orbital_radius,
		#"avg_temperature": 15.0,  # TODO: брать из galaxy_manager если нужно
		#"class": "earthlike" if planet_type == "rocky" else "giant"
	#}
	#
	#if body.is_in_group("players") or body == player:
		## Для игрока: переключаем основную сцену на поверхность, космос становится фоновым (п.3)
		#game_world.initiate_planet_transition(self, planet_data, body, true)  # true = player transition
	#else:
		## Для других тел (астероиды, мобы и т.д.): просто переподчиняем к сцене поверхности
		#game_world.initiate_planet_transition(self, planet_data, body, false)
	#
	#print(root.log_string if "root" in self else "", "PlanetMarker: тело вошло в зону перехода: ", body.name if body else "unknown")


###____________________КОНЕЦ СКРИПТА____________________####
